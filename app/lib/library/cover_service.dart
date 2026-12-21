import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:get/get.dart';
import 'package:path_provider/path_provider.dart';

import 'cover_matcher.dart';
import 'game_entry.dart';
import 'library_bridge.dart';

/// Box art for the library grid.
///
/// Order: the cover the user chose → image next to the ROM ("Game.png") →
/// disk cache → libretro thumbnails by exact name → libretro thumbnails by
/// the closest title (index of the repo, cached 7 days). Misses are
/// remembered for 7 days too.
class CoverService extends GetxService {
  CoverService({this.bridge = const LibraryBridge()});

  final LibraryBridge bridge;
  final _memory = <String, Uint8List?>{};
  final _inFlight = <String, Future<Uint8List?>>{};
  Future<List<String>?>? _index;
  Directory? _dir;
  int _active = 0;
  final _waiting = <Completer<void>>[];

  static const _maxParallel = 4;
  static const _ttl = Duration(days: 7);
  static const _userAgent = 'DSnes (open-source SNES companion app)';

  Future<Uint8List?> cover(GameEntry g, {required bool download}) {
    final key = '${g.uri}|$download';
    if (_memory.containsKey(key)) return Future.value(_memory[key]);
    return _inFlight[key] ??= _load(g, download).then((v) {
      _memory[key] = v;
      _inFlight.remove(key);
      return v;
    });
  }

  /// Cached box art for a game [title] (ROM name without extension), as
  /// the library stored it. For the bottom engine, which has no library: it
  /// matches the running game by the name the emulator reports.
  static Future<Uint8List?> cachedFor(String title) async {
    try {
      final dir = '${(await getApplicationCacheDirectory()).path}/covers';
      final f = File('$dir/${_fnv(title)}.png');
      return await f.exists() ? await f.readAsBytes() : null;
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> _load(GameEntry g, bool download) async {
    final dir = await _cacheDir();
    final base = '${dir.path}/${_fnv(g.title)}';
    final hit = File('$base.png');
    final custom = await _customFile(g);
    if (await custom.exists()) {
      final b = await custom.readAsBytes();
      // Also cached, so the bottom screen finds it by title.
      if (!await hit.exists() || (await hit.length()) != b.length) {
        await hit.writeAsBytes(b, flush: true);
      }
      return b;
    }
    if (g.localCoverUri != null) {
      try {
        final b = await bridge.readBytes(g.localCoverUri!);
        if (b != null && b.isNotEmpty) {
          // Also cached, so the bottom screen finds it by title.
          await hit.writeAsBytes(b, flush: true);
          return b;
        }
      } catch (_) {}
    }
    if (await hit.exists()) return hit.readAsBytes();
    if (!download) return null;
    final miss = File('$base.none');
    if (await miss.exists() &&
        DateTime.now().difference(await miss.lastModified()) < _ttl) {
      return null;
    }

    final bytes = await libretro(g, CoverMatcher.boxarts);
    if (bytes != null) {
      await hit.writeAsBytes(bytes, flush: true);
    } else {
      await miss.writeAsString('');
    }
    return bytes;
  }

  /// A libretro thumbnail of [g] from [folder] (CoverMatcher.boxarts,
  /// titles or snaps): by exact name, else by the closest box-art title
  /// (the three folders use the same names).
  Future<Uint8List?> libretro(GameEntry g, String folder) async {
    for (final name in g.names) {
      final b = await _fetchFirst(CoverMatcher.urlsFor(name, folder: folder));
      if (b != null) return b;
    }
    final index = await (_index ??= _loadIndex());
    if (index == null) return null;
    for (final name in g.names) {
      final match = CoverMatcher.bestMatch(name, index);
      if (match != null) {
        final b = await _fetchFirst(CoverMatcher.urlsFor(match, folder: folder));
        if (b != null) return b;
      }
    }
    return null;
  }

  /// An image from any URL (RetroAchievements pictures), or null.
  Future<Uint8List?> download(Uri url) => _get(url, image: true);

  // ---- covers chosen by the user ----

  /// Kept in the app support directory, by game (content URI), so clearing
  /// the cache does not lose them.
  Future<File> _customFile(GameEntry g) async {
    final d = Directory('${(await getApplicationSupportDirectory()).path}/covers_custom');
    await d.create(recursive: true);
    return File('${d.path}/${_fnv(g.uri)}.png');
  }

  Future<bool> hasCustom(GameEntry g) async => (await _customFile(g)).exists();

  /// Uses [bytes] as the cover of [g] from now on.
  Future<void> setCustom(GameEntry g, Uint8List bytes) async {
    final b = await shrink(bytes);
    await (await _customFile(g)).writeAsBytes(b, flush: true);
    final base = '${(await _cacheDir()).path}/${_fnv(g.title)}';
    await File('$base.png').writeAsBytes(b, flush: true);
    _forget(g);
  }

  /// Back to the cover found automatically.
  Future<void> clearCustom(GameEntry g) async {
    final f = await _customFile(g);
    if (await f.exists()) await f.delete();
    final base = '${(await _cacheDir()).path}/${_fnv(g.title)}';
    for (final ext in ['png', 'none']) {
      final c = File('$base.$ext');
      if (await c.exists()) await c.delete();
    }
    _forget(g);
  }

  void _forget(GameEntry g) {
    _memory.removeWhere((k, _) => k.startsWith('${g.uri}|'));
    _inFlight.removeWhere((k, _) => k.startsWith('${g.uri}|'));
  }

  /// Same picture as PNG, at most [max] pixels on its longer side (photos
  /// from the gallery can be several megabytes).
  static Future<Uint8List> shrink(Uint8List bytes, {int max = 1024}) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final desc = await ui.ImageDescriptor.encoded(buffer);
    final w = desc.width, h = desc.height;
    final scale = w > h ? max / w : max / h;
    final codec = await desc.instantiateCodec(
      targetWidth: scale < 1 ? (w * scale).round() : w,
      targetHeight: scale < 1 ? (h * scale).round() : h,
    );
    final frame = await codec.getNextFrame();
    final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
    frame.image.dispose();
    codec.dispose();
    desc.dispose();
    buffer.dispose();
    if (png == null) throw const FormatException('not an image');
    return png.buffer.asUint8List();
  }

  Future<Uint8List?> _fetchFirst(List<Uri> urls) async {
    for (final u in urls) {
      final b = await _get(u, image: true);
      if (b != null) return b;
    }
    return null;
  }

  /// GET with a small concurrency limit; null on any failure.
  Future<Uint8List?> _get(Uri url, {bool image = false}) async {
    if (_active >= _maxParallel) {
      final c = Completer<void>();
      _waiting.add(c);
      await c.future;
    }
    _active++;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8)
      ..userAgent = _userAgent;
    try {
      final req = await client.getUrl(url);
      final res = await req.close().timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        await res.drain<void>();
        return null;
      }
      if (image && !(res.headers.contentType?.primaryType == 'image')) {
        await res.drain<void>();
        return null;
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in res) {
        builder.add(chunk);
      }
      return builder.takeBytes();
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
      _active--;
      if (_waiting.isNotEmpty) _waiting.removeAt(0).complete();
    }
  }

  /// Names of every box art in the repo (without ".png"), cached on disk.
  Future<List<String>?> _loadIndex() async {
    final file = File('${(await _cacheDir()).path}/index.txt');
    if (await file.exists() &&
        DateTime.now().difference(await file.lastModified()) < _ttl) {
      return (await file.readAsString()).split('\n').where((l) => l.isNotEmpty).toList();
    }
    final body = await _get(Uri.https(
        'api.github.com', '/repos/${CoverMatcher.repo}/git/trees/master', {'recursive': '1'}));
    if (body == null) return null;
    try {
      final tree = (jsonDecode(utf8.decode(body)) as Map)['tree'] as List;
      final names = <String>[];
      for (final e in tree) {
        final p = (e as Map)['path'] as String;
        if (p.startsWith('Named_Boxarts/') && p.endsWith('.png')) {
          names.add(p.substring('Named_Boxarts/'.length, p.length - 4));
        }
      }
      await file.writeAsString(names.join('\n'));
      return names;
    } catch (_) {
      return null;
    }
  }

  Future<Directory> _cacheDir() async {
    if (_dir != null) return _dir!;
    final d = Directory('${(await getApplicationCacheDirectory()).path}/covers');
    await d.create(recursive: true);
    return _dir = d;
  }

  /// Forgets misses so a new scan retries downloads.
  Future<void> clearMisses() async {
    _memory.removeWhere((_, v) => v == null);
    final d = await _cacheDir();
    await for (final f in d.list()) {
      if (f.path.endsWith('.none')) await f.delete();
    }
  }

  /// Stable FNV-1a hash for cache file names.
  static String _fnv(String s) {
    var h = 0x811c9dc5;
    for (final b in utf8.encode(s.toLowerCase())) {
      h ^= b;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return h.toRadixString(16).padLeft(8, '0');
  }
}
