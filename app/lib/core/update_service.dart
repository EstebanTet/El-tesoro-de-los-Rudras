import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:path_provider/path_provider.dart';

/// A newer DSnes release on GitHub.
class AppRelease {
  const AppRelease({required this.version, required this.url, this.apkUrl, this.notes = ''});

  /// Version without a leading "v", e.g. "0.2.0".
  final String version;

  /// Release page.
  final String url;

  /// The release's universal .apk asset, when it has one. The arm64 app-store
  /// build (`…_arm64-v8a.apk`) is only taken when it is the only APK.
  final String? apkUrl;

  /// What changed: the release notes up to their "Install" section.
  final String notes;

  /// Release notes without the install steps and checksum, which are for
  /// people downloading by hand.
  static String changes(String body) {
    final lines = body.replaceAll('\r', '').split('\n');
    final out = <String>[];
    for (final l in lines) {
      if (RegExp(r'^#+\s*Install', caseSensitive: false).hasMatch(l.trim())) break;
      out.add(l);
    }
    return out.join('\n').trim();
  }

  factory AppRelease.fromJson(Map<String, dynamic> j) {
    String? apk, storeApk;
    for (final a in (j['assets'] as List?) ?? const []) {
      final name = ((a as Map)['name'] as String? ?? '').toLowerCase();
      if (!name.endsWith('.apk')) continue;
      final url = a['browser_download_url'] as String?;
      if (name.endsWith('arm64-v8a.apk')) {
        storeApk ??= url;
      } else {
        apk ??= url;
      }
    }
    apk ??= storeApk;
    return AppRelease(
      version: UpdateService.clean(j['tag_name'] as String? ?? ''),
      url: j['html_url'] as String? ?? UpdateService.releasesPage,
      apkUrl: apk,
      notes: changes(j['body'] as String? ?? ''),
    );
  }
}

/// What a check found.
enum UpdateCheck { newer, upToDate, failed }

/// How an in-app update ended.
enum UpdateInstall { started, needsPermission, failed }

/// Checks whether GitHub has a newer release than the installed version, once
/// per start and from Settings, and downloads and installs its APK. Only the
/// public releases API and the release's APK are fetched; nothing about the
/// user is sent.
class UpdateService extends GetxService {
  UpdateService({this.fetchLatest, this.installedVersion});

  /// False in builds for app stores (`--dart-define=DSNES_NO_UPDATER=true`):
  /// those update DSnes themselves, so the app neither checks GitHub nor
  /// installs APKs. That build also drops REQUEST_INSTALL_PACKAGES (see
  /// android/app/build.gradle.kts). Also false in debug builds ("DSnes (Dev)",
  /// another application id): the release APK would install the released app
  /// instead of updating them.
  static const enabled = !kDebugMode && !bool.fromEnvironment('DSNES_NO_UPDATER');

  static const releasesPage = 'https://github.com/zhelon/DSnes/releases';
  static const _api = 'https://api.github.com/repos/zhelon/DSnes/releases/latest';
  static const _channel = MethodChannel('com.sebappz.dsnes/display');

  /// Test hooks.
  final Future<Map<String, dynamic>?> Function()? fetchLatest;
  final Future<String?> Function()? installedVersion;

  /// Newer release, null while unknown or up to date.
  final available = Rxn<AppRelease>();

  /// The user closed the message for this run.
  bool dismissed = false;

  /// Installed version, once known.
  final current = RxnString();

  /// A check is running.
  final checking = false.obs;

  /// Download progress (0-1) while an APK downloads, else null.
  final progress = RxnDouble();

  Future<UpdateCheck> check() async {
    checking.value = true;
    try {
      final installed = await (installedVersion ?? _installed)();
      current.value = installed;
      final json = await (fetchLatest ?? _fetch)();
      if (installed == null || json == null) return UpdateCheck.failed;
      if (json['draft'] == true || json['prerelease'] == true) return UpdateCheck.upToDate;
      final r = AppRelease.fromJson(json);
      if (!isNewer(r.version, installed)) return UpdateCheck.upToDate;
      available.value = r;
      return UpdateCheck.newer;
    } catch (_) {
      // Offline or rate-limited: try again later.
      return UpdateCheck.failed;
    } finally {
      checking.value = false;
    }
  }

  /// Downloads [r]'s APK and hands it to the system installer, which asks the
  /// user to confirm. Android first needs DSnes allowed to install apps: then
  /// its settings page opens and nothing is downloaded.
  Future<UpdateInstall> install(AppRelease r) async {
    final url = r.apkUrl;
    if (url == null || progress.value != null) return UpdateInstall.failed;
    try {
      if (await _channel.invokeMethod<bool>('canInstallApks') != true) {
        await _channel.invokeMethod<void>('openInstallPermission');
        return UpdateInstall.needsPermission;
      }
      progress.value = 0;
      final file = File('${(await getTemporaryDirectory()).path}/dsnes-update.apk');
      await _download(Uri.parse(url), file);
      await _channel.invokeMethod<void>('installApk', {'path': file.path});
      return UpdateInstall.started;
    } catch (_) {
      return UpdateInstall.failed;
    } finally {
      progress.value = null;
    }
  }

  Future<void> _download(Uri url, File file) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(url);
      req.headers.set(HttpHeaders.userAgentHeader, 'DSnes');
      final res = await req.close();
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}', uri: url);
      final total = res.contentLength;
      var got = 0;
      final sink = file.openWrite();
      try {
        await for (final chunk in res.timeout(const Duration(seconds: 30))) {
          sink.add(chunk);
          got += chunk.length;
          if (total > 0) progress.value = got / total;
        }
      } finally {
        await sink.close();
      }
      if (total > 0 && got != total) throw const HttpException('Incomplete download');
    } finally {
      client.close();
    }
  }

  /// Reads the installed version without asking GitHub.
  Future<void> loadVersion() async {
    try {
      current.value = await (installedVersion ?? _installed)();
    } catch (_) {}
  }

  static Future<String?> _installed() => _channel.invokeMethod<String>('appVersion');

  static Future<Map<String, dynamic>?> _fetch() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.getUrl(Uri.parse(_api));
      req.headers
        ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
        ..set(HttpHeaders.userAgentHeader, 'DSnes');
      final res = await req.close().timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final body = await res.transform(utf8.decoder).join();
      return jsonDecode(body) as Map<String, dynamic>;
    } finally {
      client.close();
    }
  }

  /// "v0.2.0" / "0.2.0+4" -> "0.2.0".
  static String clean(String v) =>
      v.trim().replaceFirst(RegExp(r'^[vV]'), '').split('+').first.split('-').first;

  /// Whether [latest] is a higher x.y.z than [current].
  static bool isNewer(String latest, String current) {
    List<int> parts(String v) =>
        [for (final p in clean(v).split('.')) int.tryParse(p) ?? 0];
    final a = parts(latest), b = parts(current);
    if (clean(latest).isEmpty) return false;
    for (var i = 0; i < 3; i++) {
      final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }
}
