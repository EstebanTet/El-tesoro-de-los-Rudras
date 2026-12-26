import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'rom.dart';
import 'store.dart';
import 'zip.dart';

/// The copies of this port (.rudras), the same ones as on Android: DsnesBackup.kt. The
/// settings are not in them: those of each device are different.
abstract final class Backup {
  static final _magic = ascii.encode('DSNESBK');
  static const _format = 1;

  static Map<String, String> _folders(Places at) => {'saves': at.saves, 'states': at.states, 'maps': at.maps};
  static final _state = RegExp(r'\.(state\d+|auto\d+|exit)$');

  static Uint8List make(Places at, {required String version, required Language? language}) {
    final files = <String, List<int>>{}, times = <String, int>{};
    for (final MapEntry(key: kind, value: folder) in _folders(at).entries) {
      for (final f in Directory(folder).listSync().whereType<File>()) {
        final name = f.uri.pathSegments.last;
        if (name.endsWith('.tmp') || name.endsWith('.before')) continue;
        files['$kind/$name'] = f.readAsBytesSync();
        times['$kind/$name'] = f.lastModifiedSync().millisecondsSinceEpoch;
      }
    }
    int count(String kind) => files.keys.where((k) => k.startsWith('$kind/')).length;
    files['manifest.json'] = utf8.encode(jsonEncode({
      'format': _format,
      'app': 'DSnes',
      'appVersion': version,
      'created': DateTime.now().millisecondsSinceEpoch,
      'saves': count('saves'),
      'states': files.keys.where((k) => k.startsWith('states/') && _state.hasMatch(k)).length,
      'settings': 0,
      'language': ?language?.name,
      'times': times,
    }));
    return Uint8List.fromList([..._magic, _format, 0, ...Zip.pack(files)]);
  }

  static bool isOne(Uint8List file) => file.length > 9 && String.fromCharCodes(file, 0, 7) == 'DSNESBK';

  /// The files by path; throws [FormatException] when it cannot be used here.
  static Map<String, Uint8List> open(Uint8List file) {
    if (!isOne(file) || file[7] > _format || file[8] != 0) throw const FormatException('not for this app');
    final files = Zip.open(Uint8List.sublistView(file, 9), _expected);
    if (manifest(files)['app'] != 'DSnes') throw const FormatException('not for this app');
    return files;
  }

  static bool _expected(String path) {
    final parts = path.split('/');
    return path == 'manifest.json' ||
        parts.length == 2 && const ['saves', 'states', 'maps', 'settings'].contains(parts[0]) &&
            parts[1].isNotEmpty && parts[1] != '.' && parts[1] != '..' && !parts[1].contains('\\');
  }

  static Map<String, dynamic> manifest(Map<String, Uint8List> files) {
    try {
      return jsonDecode(utf8.decode(files['manifest.json']!)) as Map<String, dynamic>;
    } on Object {
      throw const FormatException('no manifest');
    }
  }

  static DateTime? made(Map<String, Uint8List> files) =>
      switch (manifest(files)['created']) { final int ms => DateTime.fromMillisecondsSinceEpoch(ms), _ => null };

  /// The one it was played in: each has its own saves.
  static Language? language(Map<String, Uint8List> files) {
    final said = Language.of(manifest(files)['language'] as String?);
    if (said != null) return said;
    final settings = files['settings/GetStorage.gs'];
    final played = settings == null
        ? null
        : RegExp(r'gameLanguage\\?":\\?"(\w+)').firstMatch(utf8.decode(settings, allowMalformed: true))?.group(1);
    if (played != null) return Language.of(played);
    final named = {
      for (final k in files.keys)
        if (k.startsWith('states/') || k.startsWith('saves/')) RegExp(r'\[(\w+)]').firstMatch(k)?.group(1),
    }..remove(null);
    return named.length == 1 ? Language.of(named.single) : null;
  }

  /// Puts them here, with the game closed. What is here and not in the copy stays.
  static void restore(Places at, Map<String, Uint8List> files) {
    final times = manifest(files)['times'];
    for (final MapEntry(key: kind, value: folder) in _folders(at).entries) {
      for (final MapEntry(key: path, value: bytes) in files.entries) {
        if (!path.startsWith('$kind/')) continue;
        final file = SaveFile.write('$folder/${path.substring(kind.length + 1)}', bytes);
        final time = times is Map ? times[path] : null;
        if (time is int && time > 0) file.setLastModifiedSync(DateTime.fromMillisecondsSinceEpoch(time));
      }
    }
  }
}

/// The game's own save, as other emulators keep it: SaveFile.kt.
abstract final class SaveFile {
  static const size = 8192;

  /// All of it or nothing.
  static File write(String path, List<int> bytes) =>
      (File('$path.tmp')..writeAsBytesSync(bytes, flush: true)).renameSync(path);

  static Uint8List of(Uint8List file) {
    final bare = file.length % 1024 == 512 ? Uint8List.sublistView(file, 512) : file;
    if (bare.length < size || bare.length > 256 * 1024 || bare.length % size != 0) return file;
    bool rest(bool Function(int) same) {
      for (var i = size; i < bare.length; i++) {
        if (!same(i)) return false;
      }
      return true;
    }

    return rest((i) => bare[i] == bare.last) || rest((i) => bare[i] == bare[i % size]) ? Uint8List.sublistView(bare, 0, size) : file;
  }

  /// What is wrong with it, as a text's key; null when it is a save.
  static String? problem(Uint8List bytes) {
    if (Roms.isGame(bytes)) return 'emu_savefile_rom';
    if (bytes.length != size) return 'emu_savefile_wrong';
    return bytes.every((b) => b == bytes[0]) ? 'emu_savefile_empty' : null;
  }

  static void replace(String path, Uint8List bytes) {
    final old = File(path);
    if (old.existsSync()) old.copySync('$path.before');
    write(path, bytes);
  }
}
