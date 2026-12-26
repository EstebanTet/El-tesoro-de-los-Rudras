import 'dart:io';
import 'dart:typed_data';

import 'zip.dart';

final _table = Uint32List.fromList([
  for (var n = 0; n < 256; n++)
    () {
      var c = n;
      for (var k = 0; k < 8; k++) {
        c = c & 1 != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
      }
      return c;
    }(),
]);

int crc32(List<int> data, [int? length]) {
  var c = 0xFFFFFFFF;
  final n = length ?? data.length;
  for (var i = 0; i < n; i++) {
    c = _table[(c ^ data[i]) & 0xFF] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}

/// Applies IPS and BPS patches in memory, as RomPatch.kt. One that does not fit throws [FormatException].
abstract final class RomPatch {
  static const _most = 16 * 1024 * 1024;

  static Uint8List apply(Uint8List rom, Uint8List patch) {
    bool starts(String magic) => patch.length > magic.length && String.fromCharCodes(patch, 0, magic.length) == magic;
    try {
      if (starts('PATCH')) return _ips(rom, patch);
      if (starts('BPS1')) return _bps(rom, patch);
    } on RangeError {
      throw const FormatException('damaged patch');
    }
    throw const FormatException('unknown patch format');
  }

  static Uint8List _ips(Uint8List rom, Uint8List p) {
    var out = Uint8List.fromList(rom);
    var i = 5;
    int u16(int at) => p[at] << 8 | p[at + 1];
    while (true) {
      if (p[i] == 0x45 && p[i + 1] == 0x4F && p[i + 2] == 0x46) return out;
      final at = p[i] << 16 | u16(i + 1), size = u16(i + 3);
      i += 5;
      final end = at + (size > 0 ? size : u16(i));
      if (end > out.length) out = Uint8List(end)..setAll(0, out);
      if (size > 0) {
        out.setRange(at, end, p, i);
        i += size;
      } else {
        out.fillRange(at, end, p[i + 2]);
        i += 3;
      }
    }
  }

  static Uint8List _bps(Uint8List rom, Uint8List p) {
    void check(bool fine) {
      if (!fine) throw const FormatException('damaged patch');
    }

    var i = 4;
    int number() {
      var value = 0, shift = 1;
      while (true) {
        final x = p[i++];
        value += (x & 0x7F) * shift;
        if (x & 0x80 != 0) return value;
        shift <<= 7;
        value += shift;
        check(value <= 0x7FFFFFFF);
      }
    }

    int signed() {
      final n = number();
      return n & 1 != 0 ? -(n >> 1) : n >> 1;
    }

    int stored(int at) => p[at] | p[at + 1] << 8 | p[at + 2] << 16 | p[at + 3] << 24;
    final end = p.length - 12;
    check(end > 4 && crc32(p, p.length - 4) == stored(p.length - 4));
    if (number() != rom.length || crc32(rom) != stored(end)) throw const FormatException('patch made for another ROM');
    final size = number();
    check(size >= 1 && size <= _most);
    final metadata = number();
    i += metadata;
    final out = Uint8List(size);
    var o = 0, from = 0, back = 0;
    while (i < end) {
      final n = number(), length = (n >> 2) + 1;
      switch (n & 3) {
        case 0:
          out.setRange(o, o + length, rom, o);
        case 1:
          out.setRange(o, o + length, p, i);
          i += length;
        case 2:
          from += signed();
          out.setRange(o, o + length, rom, from);
          from += length;
        default:
          back += signed();
          for (var k = 0; k < length; k++) {
            out[o + k] = out[back++];  // it may overlap what is being written
          }
      }
      o += length;
    }
    check(o == size && crc32(out) == stored(end + 4));
    return out;
  }
}

enum Language {
  en('English'),
  es('Español'),
  ja('日本語');

  const Language(this.label);
  final String label;

  static Language? of(String? code) => values.where((l) => l.name == code).firstOrNull;

  /// Saves follow the ROM's name, the same as on Android.
  String get fileName => 'Rudra no Hihou [$name].sfc';
}

/// The versions of the game: RudraRom.kt.
abstract final class Roms {
  static const crcJapanese = 0x5D8CB7AC, crcSpanish = 0xA097D8B5;
  static const _header = 0xFFC0, _classes = 0x32EE0, _copier = 512;

  static Uint8List bare(Uint8List rom) => rom.length % 1024 == _copier ? Uint8List.sublistView(rom, _copier) : rom;

  static String _title(Uint8List rom) => rom.length < _header + 21 ? '' : String.fromCharCodes(rom, _header, _header + 21);

  static bool _named(Uint8List rom) => _title(rom).startsWith('RUDORA NO HIHOU') || _title(rom).startsWith('RUDRA AGTP');

  static bool isGame(Uint8List file) => _named(file) || file.length > _copier && _named(Uint8List.sublistView(file, _copier));

  static Language? languageOf(Uint8List rom) {
    final crc = crc32(rom);
    if (crc == crcSpanish) return Language.es;
    if (crc == crcJapanese) return Language.ja;
    if (!_title(rom).startsWith('RUDRA AGTP') || rom.length <= _classes) return null;
    return rom[_classes] == 0xE8 ? Language.es : Language.en;
  }

  static (Language, Uint8List)? _translated(Uint8List base, Uint8List patch) {
    for (final header in const [0, _copier]) {
      try {
        final out = RomPatch.apply(header == 0 ? base : (Uint8List(base.length + header)..setAll(header, base)), patch);
        if (out.length <= header) continue;
        final rom = Uint8List.sublistView(out, header);
        final language = languageOf(rom);
        if (language != null && language != Language.ja) return (language, rom);
      } on FormatException {
        continue;
      }
    }
    return null;
  }

  /// What [patches] give on the Japanese [rom], itself included.
  static Map<Language, Uint8List> versions(Uint8List rom, List<Uint8List> patches) {
    final found = {Language.ja: rom};
    for (final patch in patches) {
      final made = _translated(rom, patch);
      if (made == null) continue;
      final (language, out) = made;
      final other = found[language];
      if (other == null || crc32(out) == crcSpanish || language == Language.en && _title(out).compareTo(_title(other)) > 0) {
        found[language] = out;
      }
    }
    return found;
  }

  /// The game in [file], alone or inside a zip; null when it is not there.
  static Uint8List? read(File file) {
    if (file.lengthSync() > 16 * 1024 * 1024) return null;
    final bytes = file.readAsBytesSync();
    if (!file.path.toLowerCase().endsWith('.zip')) return isGame(bytes) ? bare(bytes) : null;
    try {
      final inside = Zip.open(bytes, (n) => RegExp(r'\.(sfc|smc)$', caseSensitive: false).hasMatch(n));
      return inside.values.where(isGame).map(bare).firstOrNull;
    } on FormatException {
      return null;
    }
  }

  /// Leaves in [into] a ROM for each language there is.
  static List<Language> prepare(Uint8List rom, String patches, Directory into) {
    into.createSync(recursive: true);
    final Map<Language, Uint8List> made;
    if (crc32(rom) == crcJapanese) {
      final files = Directory(patches).existsSync() ? Directory(patches).listSync().whereType<File>().toList() : <File>[];
      files.sort((a, b) => a.path.compareTo(b.path));
      made = versions(rom, [for (final f in files) f.readAsBytesSync()]);
    } else {
      made = {languageOf(rom) ?? Language.ja: rom};
    }
    for (final MapEntry(key: language, value: bytes) in made.entries) {
      final half = File('${into.path}/${language.fileName}.tmp')..writeAsBytesSync(bytes, flush: true);
      half.renameSync('${into.path}/${language.fileName}');
    }
    return made.keys.toList();
  }
}
