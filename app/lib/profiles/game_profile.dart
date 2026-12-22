import 'dart:convert';

import 'package:flutter/services.dart';

import '../core/memory/block_planner.dart';

/// How a watched value is turned from raw bytes into an int.
enum Decoder {
  /// Unsigned byte.
  u8,

  /// Unsigned 16-bit little-endian (SNES native order).
  u16le,

  /// Unsigned 24-bit little-endian (long pointers).
  u24le,

  /// 0 or 1: any non-zero byte is 1.
  boolean,

  /// Packed BCD (0x42 -> 42), little-endian over [WatchedAddress.size] bytes.
  bcd,
}

/// One value a profile reads from RAM.
///
/// [address] is null while it has not been confirmed: the engine skips it and
/// the widget shows a placeholder. [source] records where an address comes
/// from (RetroAchievements code notes, Data Crystal, TCRF, own RAM search).
///
/// With [count] > 1 it is an array (e.g. 22 player X positions): element i
/// is at `address + i * stride` and is published as value `"<id>.<i>"`.
class WatchedAddress {
  const WatchedAddress({
    required this.id,
    required this.address,
    this.size = 1,
    this.decoder = Decoder.u8,
    this.mask,
    this.count = 1,
    int? stride,
    this.todo,
    this.source,
  }) : stride = stride ?? size;

  final String id;
  final int? address;
  final int size;
  final Decoder decoder;

  /// Optional bit mask applied after decoding.
  final int? mask;

  /// Number of elements (1 = a single value).
  final int count;

  /// Bytes between elements; defaults to [size].
  final int stride;
  final String? todo;
  final String? source;

  bool get isConfirmed => address != null;

  bool get isArray => count > 1;

  /// Bytes covered by every element.
  int get span => stride * (count - 1) + size;

  /// Value keys this watch publishes.
  List<String> get keys =>
      isArray ? [for (var i = 0; i < count; i++) elementKey(id, i)] : [id];

  static String elementKey(String id, int i) => '$id.$i';

  int decode(Uint8List b) {
    var v = switch (decoder) {
      Decoder.u8 => b[0],
      Decoder.u16le => b[0] | (b[1] << 8),
      Decoder.u24le => b[0] | (b[1] << 8) | (b[2] << 16),
      Decoder.boolean => b.take(size).any((x) => x != 0) ? 1 : 0,
      Decoder.bcd => _bcd(b),
    };
    if (mask != null) v &= mask!;
    return v;
  }

  int _bcd(Uint8List b) {
    var v = 0;
    var mul = 1;
    for (var i = 0; i < size; i++) {
      v += ((b[i] & 0x0f) + ((b[i] >> 4) & 0x0f) * 10) * mul;
      mul *= 100;
    }
    return v;
  }

  factory WatchedAddress.fromJson(Map<String, dynamic> j) {
    final decoder = Decoder.values.firstWhere(
      (d) => d.name == j['decoder'],
      orElse: () => Decoder.u8,
    );
    final defaultSize = switch (decoder) {
      Decoder.u16le => 2,
      Decoder.u24le => 3,
      _ => 1,
    };
    return WatchedAddress(
      id: j['id'] as String,
      address: _parseInt(j['address']),
      size: (j['size'] as num?)?.toInt() ?? defaultSize,
      decoder: decoder,
      mask: _parseInt(j['mask']),
      count: (j['count'] as num?)?.toInt() ?? 1,
      stride: (j['stride'] as num?)?.toInt(),
      todo: j['todo'] as String?,
      source: j['source'] as String?,
    );
  }
}

/// What is read from the game's memory (`assets/profiles/rudra.json`).
class GameProfile {
  const GameProfile({required this.watches});

  static const asset = 'assets/profiles/rudra.json';

  static Future<GameProfile> load([AssetBundle? bundle]) async => GameProfile.fromJson(
      jsonDecode(await (bundle ?? rootBundle).loadString(asset)) as Map<String, dynamic>);

  final List<WatchedAddress> watches;

  /// Every value key, all null (unknown).
  Map<String, int?> get emptyValues => {
    for (final w in watches)
      for (final k in w.keys) k: null,
  };

  Iterable<WatchedAddress> get confirmed => watches.where((w) => w.isConfirmed);

  /// Reads planned for one poll: confirmed addresses merged into blocks.
  List<MemoryBlock> get blocks =>
      BlockPlanner.plan(confirmed.map((w) => (w.address!, w.span)));

  /// Slices the block reads into decoded values (null = unknown).
  Map<String, int?> decodeAll(Map<MemoryBlock, Uint8List?> reads) {
    final out = emptyValues;
    for (final w in confirmed) {
      for (final entry in reads.entries) {
        final block = entry.key;
        final data = entry.value;
        if (data == null) continue;
        final off = w.address! - block.start;
        if (off < 0 || off + w.span > data.length) continue;
        for (var i = 0; i < w.count; i++) {
          final o = off + i * w.stride;
          out[w.isArray ? WatchedAddress.elementKey(w.id, i) : w.id] = w.decode(
            Uint8List.sublistView(data, o, o + w.size),
          );
        }
        break;
      }
    }
    return out;
  }

  factory GameProfile.fromJson(Map<String, dynamic> j) => GameProfile(
    watches: ((j['watch'] as List?) ?? const [])
        .map((e) => WatchedAddress.fromJson((e as Map).cast<String, dynamic>()))
        .toList(),
  );
}

int? _parseInt(Object? v) {
  if (v == null) return null;
  if (v is num) return v.toInt();
  final s = v.toString().trim().replaceFirst(RegExp(r'^(0x|\$)'), '');
  if (s.isEmpty || s.toUpperCase() == 'TODO') return null;
  return int.tryParse(s, radix: 16);
}
