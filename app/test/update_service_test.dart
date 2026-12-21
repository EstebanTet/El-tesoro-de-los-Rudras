import 'package:dsnes/core/app_config.dart';
import 'package:dsnes/core/update_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('compares versions', () {
    expect(UpdateService.isNewer('v0.2.0', '0.1.0'), isTrue);
    expect(UpdateService.isNewer('0.1.1', '0.1.0'), isTrue);
    expect(UpdateService.isNewer('v1.0', '0.9.9'), isTrue);
    expect(UpdateService.isNewer('v0.1.0', '0.1.0'), isFalse);
    expect(UpdateService.isNewer('0.0.9', '0.1.0'), isFalse);
    expect(UpdateService.isNewer('', '0.1.0'), isFalse);
    expect(UpdateService.clean('v0.2.0+5'), '0.2.0');
  });

  test('offers a newer release with its APK', () async {
    final s = UpdateService(
      installedVersion: () async => '0.1.0',
      fetchLatest: () async => {
        'tag_name': 'v0.2.0',
        'html_url': 'https://github.com/zhelon/DSnes/releases/tag/v0.2.0',
        'assets': [
          {'name': 'dsnes.apk', 'browser_download_url': 'https://example.org/dsnes.apk'},
        ],
      },
    );
    await s.check();
    expect(s.available.value?.version, '0.2.0');
    expect(s.available.value?.apkUrl, 'https://example.org/dsnes.apk');
  });

  test('takes the universal APK, not the arm64 app-store one', () {
    AppRelease rel(List<String> names) => AppRelease.fromJson({
      'tag_name': 'v0.8.0',
      'assets': [
        for (final n in names) {'name': n, 'browser_download_url': 'https://example.org/$n'},
      ],
    });
    expect(rel(['DSnes-v0.8.0_arm64-v8a.apk', 'DSnes-v0.8.0.apk']).apkUrl, 'https://example.org/DSnes-v0.8.0.apk');
    expect(rel(['DSnes-v0.8.0.apk', 'DSnes-v0.8.0_arm64-v8a.apk']).apkUrl, 'https://example.org/DSnes-v0.8.0.apk');
    expect(rel(['DSnes-v0.8.0_arm64-v8a.apk']).apkUrl, 'https://example.org/DSnes-v0.8.0_arm64-v8a.apk');
    expect(rel(['notes.txt']).apkUrl, isNull);
  });

  test('ignores the same version, prereleases and errors', () async {
    Future<void> expectNone(Future<Map<String, dynamic>?> Function() f) async {
      final s = UpdateService(installedVersion: () async => '0.2.0', fetchLatest: f);
      await s.check();
      expect(s.available.value, isNull);
    }

    await expectNone(() async => {'tag_name': 'v0.2.0'});
    await expectNone(() async => {'tag_name': 'v0.3.0', 'prerelease': true});
    await expectNone(() async => throw Exception('offline'));
  });

  test('keeps the release notes without the install section', () {
    final r = AppRelease.fromJson({
      'tag_name': 'v0.4.2',
      'body': '## What\'s new\r\n- **Advanced view** for Super Metroid.\r\n\r\n## Install\r\nDownload the APK.\r\nSHA-256: `abc`',
    });
    expect(r.notes, "## What's new\n- **Advanced view** for Super Metroid.");
  });

  test('a manual check says what it found', () async {
    UpdateService make(Future<Map<String, dynamic>?> Function() f) =>
        UpdateService(installedVersion: () async => '0.4.0', fetchLatest: f);

    final newer = make(() async => {'tag_name': 'v0.4.1'});
    expect(await newer.check(), UpdateCheck.newer);
    expect(newer.current.value, '0.4.0');
    expect(newer.checking.value, isFalse);
    expect(await make(() async => {'tag_name': 'v0.4.0'}).check(), UpdateCheck.upToDate);
    expect(await make(() async => throw Exception('offline')).check(), UpdateCheck.failed);
  });

  test('an update without an APK is not installed in the app', () async {
    final s = UpdateService();
    const r = AppRelease(version: '0.4.1', url: 'https://github.com/zhelon/DSnes/releases');
    expect(await s.install(r), UpdateInstall.failed);
    expect(s.progress.value, isNull);
  });

  test('theme setting defaults to dark and round-trips', () {
    expect(const AppConfig().lightTheme, isFalse);
    expect(AppConfig.decode(const AppConfig(lightTheme: true).encode()).lightTheme, isTrue);
  });
}
