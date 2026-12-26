import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'rom.dart' show crc32;

/// Zips in memory: enough for the backups (.rudras) and for a ROM or a patch inside one.
abstract final class Zip {
  static const _most = 256 * 1024 * 1024;
  static const _local = 0x04034b50, _central = 0x02014b50, _end = 0x06054b50;

  static Uint8List pack(Map<String, List<int>> files) {
    final out = BytesBuilder(), index = BytesBuilder();
    Uint8List head(int length, void Function(ByteData) fill) {
      final b = ByteData(length);
      fill(b);
      return b.buffer.asUint8List();
    }

    for (final MapEntry(key: name, value: bytes) in files.entries) {
      final path = utf8.encode(name), sum = crc32(bytes), packed = ZLibEncoder(raw: true).convert(bytes), at = out.length;
      // From the version needed to the length of the name, both headers say the same.
      void common(ByteData b, int o) => b
        ..setUint16(o, 20, Endian.little)
        ..setUint16(o + 2, 0x800, Endian.little)
        ..setUint16(o + 4, 8, Endian.little)
        ..setUint32(o + 6, 0x5a210000, Endian.little)
        ..setUint32(o + 10, sum, Endian.little)
        ..setUint32(o + 14, packed.length, Endian.little)
        ..setUint32(o + 18, bytes.length, Endian.little)
        ..setUint16(o + 22, path.length, Endian.little);
      out
        ..add(head(30, (b) => common(b..setUint32(0, _local, Endian.little), 4)))
        ..add(path)
        ..add(packed);
      index
        ..add(head(46, (b) {
          common(b
            ..setUint32(0, _central, Endian.little)
            ..setUint16(4, 20, Endian.little), 6);
          b.setUint32(42, at, Endian.little);
        }))
        ..add(path);
    }
    final at = out.length, size = index.length;
    out
      ..add(index.takeBytes())
      ..add(head(22, (b) => b
        ..setUint32(0, _end, Endian.little)
        ..setUint16(8, files.length, Endian.little)
        ..setUint16(10, files.length, Endian.little)
        ..setUint32(12, size, Endian.little)
        ..setUint32(16, at, Endian.little)));
    return out.takeBytes();
  }

  /// The files that [wanted] says, by path. Throws [FormatException] when it is not a whole zip.
  static Map<String, Uint8List> open(Uint8List zip, [bool Function(String name)? wanted]) {
    final b = ByteData.sublistView(zip);
    var end = zip.length - 22;
    while (end >= 0 && b.getUint32(end, Endian.little) != _end) {
      end--;
    }
    if (end < 0) throw const FormatException('not a zip');
    final found = <String, Uint8List>{};
    var total = 0;
    try {
      var at = b.getUint32(end + 16, Endian.little);
      for (var n = b.getUint16(end + 10, Endian.little); n > 0; n--) {
        if (b.getUint32(at, Endian.little) != _central) throw const FormatException('damaged zip');
        int u16(int o) => b.getUint16(at + o, Endian.little);
        int u32(int o) => b.getUint32(at + o, Endian.little);
        final how = u16(10), sum = u32(16), packed = u32(20), size = u32(24), from = u32(42);
        final name = utf8.decode(Uint8List.sublistView(zip, at + 46, at + 46 + u16(28)), allowMalformed: true);
        at += 46 + u16(28) + u16(30) + u16(32);
        if (name.endsWith('/') || wanted != null && !wanted(name)) continue;
        if ((total += size) > _most) throw const FormatException('too big');
        final start = from + 30 + b.getUint16(from + 26, Endian.little) + b.getUint16(from + 28, Endian.little);
        final raw = Uint8List.sublistView(zip, start, start + packed);
        final bytes = switch (how) {
          0 => raw,
          8 => _inflate(raw, size),
          _ => throw const FormatException('unknown zip method'),
        };
        if (bytes.length != size || crc32(bytes) != sum) throw const FormatException('damaged zip');
        found[name] = bytes;
      }
    } on RangeError {
      throw const FormatException('damaged zip');
    }
    return found;
  }

  /// No more than it says it holds.
  static Uint8List _inflate(Uint8List raw, int size) {
    final out = BytesBuilder(copy: false);
    final filter = RawZLibFilter.inflateFilter(raw: true)..process(raw, 0, raw.length);
    while (true) {
      final part = filter.processed(end: true);
      if (part == null || part.isEmpty) break;
      out.add(part);
      if (out.length > size) throw const FormatException('damaged zip');
    }
    return out.takeBytes();
  }
}
