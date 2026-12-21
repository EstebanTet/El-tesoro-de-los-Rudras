import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'game_entry.dart';

/// ROM name -> RetroAchievements hash, written by the library (top engine)
/// and read by the bottom engine, which only knows the name RetroArch
/// reports in GET_STATUS. Both engines run in the same app, so a file in
/// the app support directory is shared.
class RomHashIndex {
  RomHashIndex._();

  static const fileName = 'rom_hashes.json';

  /// Names GET_STATUS may report for [g]: the file name without extension
  /// and, for zips, the ROM inside (which one RetroArch uses is unverified).
  static List<String> keysFor(GameEntry g) =>
      g.names.map((n) => n.trim().toLowerCase()).toSet().toList();

  static String? lookup(Map<String, String> index, String? gameName) {
    if (gameName == null) return null;
    final name = gameName.trim().toLowerCase();
    return index[name] ?? index[GameEntry.stripExtension(name)];
  }

  static Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/$fileName');

  static Future<void> write(Map<String, String> index) async {
    final f = await _file();
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(index), flush: true);
    await tmp.rename(f.path);
  }

  static Future<Map<String, String>> read() async {
    try {
      final f = await _file();
      if (!await f.exists()) return const {};
      final j = jsonDecode(await f.readAsString()) as Map;
      return j.map((k, v) => MapEntry('$k', '$v'));
    } catch (_) {
      return const {};
    }
  }
}
