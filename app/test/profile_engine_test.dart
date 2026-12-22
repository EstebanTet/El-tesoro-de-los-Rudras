import 'dart:typed_data';

import 'package:dsnes/core/memory/block_planner.dart';
import 'package:dsnes/profiles/game_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BlockPlanner', () {
    test('merges nearby ranges and splits far ones', () {
      final blocks = BlockPlanner.plan([
        (0x7E0010, 1),
        (0x7E0012, 2),
        (0x7E0030, 1),
        (0x7E1000, 1),
      ]);
      expect(blocks, [
        const MemoryBlock(0x7E0010, 0x21),
        const MemoryBlock(0x7E1000, 1),
      ]);
    });

    test('respects maxBlock', () {
      final blocks = BlockPlanner.plan([(0, 1), (10, 1)], maxBlock: 5);
      expect(blocks.length, 2);
    });
  });

  group('WatchedAddress', () {
    test('decoders', () {
      final b = Uint8List.fromList([0x34, 0x12, 0x01]);
      WatchedAddress w(Decoder d, {int size = 1, int? mask}) =>
          WatchedAddress(id: 'x', address: 0, decoder: d, size: size, mask: mask);
      expect(w(Decoder.u8).decode(b), 0x34);
      expect(w(Decoder.u16le, size: 2).decode(b), 0x1234);
      expect(w(Decoder.u24le, size: 3).decode(b), 0x011234);
      expect(w(Decoder.bcd, size: 2).decode(b), 1234);
      expect(w(Decoder.boolean).decode(Uint8List.fromList([0])), 0);
      expect(w(Decoder.u8, mask: 0x0f).decode(b), 0x4);
    });
  });

  test('decodeAll slices block reads', () {
      const p = GameProfile(
        watches: [
          WatchedAddress(id: 'a', address: 0x7E0010),
          WatchedAddress(id: 'b', address: 0x7E0012, decoder: Decoder.u16le, size: 2),
          WatchedAddress(id: 'c', address: null),
        ],
      );
      final block = p.blocks.single;
      final values = p.decodeAll({block: Uint8List.fromList([5, 0, 0x34, 0x12])});
    expect(values, {'a': 5, 'b': 0x1234, 'c': null});
  });

  test('array watches decode every element from one block', () {
    const w = WatchedAddress(
        id: 'px', address: 0x7E0100, decoder: Decoder.u16le, size: 2, count: 3, stride: 4);
    expect(w.span, 10);
    const p = GameProfile(
      watches: [w, WatchedAddress(id: 'todo', address: null)],
    );
    expect(p.blocks.single, const MemoryBlock(0x7E0100, 10));
    final data = Uint8List.fromList([1, 0, 9, 9, 2, 0, 9, 9, 0x34, 0x12]);
    final v = p.decodeAll({p.blocks.single: data});
    expect(v, {'px.0': 1, 'px.1': 2, 'px.2': 0x1234, 'todo': null});
  });
}
