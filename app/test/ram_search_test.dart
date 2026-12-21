import 'dart:typed_data';

import 'package:dsnes/core/memory/ram_search.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List bytes(List<int> b) => Uint8List.fromList(b);

void main() {
  group('RamSearch 8-bit', () {
    test('changed / unchanged / increased / decreased', () {
      final s = RamSearch(base: 0x7E0000, width: SearchWidth.u8)
        ..start(bytes([1, 2, 3, 4]));
      expect(s.count, 4);

      expect(s.apply(SearchFilter.changed, bytes([1, 5, 2, 4])), 2);
      expect(s.candidates, [1, 2]);

      // From [_, 5, 2, _]: offset 1 goes up, offset 2 goes down.
      expect(s.apply(SearchFilter.increased, bytes([1, 6, 1, 4])), 1);
      expect(s.candidates, [1]);
      expect(s.lastValue(1), 6);
      expect(s.steps, 2);
    });

    test('decreased and unchanged', () {
      final s = RamSearch(base: 0, width: SearchWidth.u8)..start(bytes([9, 9, 9]));
      s.apply(SearchFilter.decreased, bytes([8, 9, 10]));
      expect(s.candidates, [0]);
      s.apply(SearchFilter.unchanged, bytes([8, 0, 0]));
      expect(s.candidates, [0]);
    });

    test('equal / not equal to value', () {
      final s = RamSearch(base: 0, width: SearchWidth.u8)..start(bytes([3, 3, 7, 3]));
      s.apply(SearchFilter.equalTo, bytes([3, 3, 7, 3]), value: 3);
      expect(s.candidates, [0, 1, 3]);
      s.apply(SearchFilter.notEqualTo, bytes([2, 3, 7, 3]), value: 3);
      expect(s.candidates, [0]);
    });

    test('value filters need a value', () {
      final s = RamSearch(base: 0, width: SearchWidth.u8)..start(bytes([1]));
      expect(() => s.apply(SearchFilter.equalTo, bytes([1])), throwsArgumentError);
    });

    test('remove and reset', () {
      final s = RamSearch(base: 0, width: SearchWidth.u8)..start(bytes([1, 2, 3]));
      s.remove(1);
      expect(s.candidates, [0, 2]);
      s.reset();
      expect(s.started, isFalse);
      expect(s.count, 0);
    });

    test('shorter snapshot drops out-of-range candidates', () {
      final s = RamSearch(base: 0, width: SearchWidth.u8)..start(bytes([1, 2, 3]));
      s.apply(SearchFilter.unchanged, bytes([1, 2]));
      expect(s.candidates, [0, 1]);
    });
  });

  group('RamSearch 16-bit', () {
    test('little-endian, unaligned offsets', () {
      // 0x0100 at offset 1 -> 0x0101.
      final s = RamSearch(base: 0, width: SearchWidth.u16le)
        ..start(bytes([0xAA, 0x00, 0x01, 0xBB]));
      expect(s.count, 3);
      s.apply(SearchFilter.equalTo, bytes([0xAA, 0x01, 0x01, 0xBB]), value: 0x0101);
      expect(s.candidates, [1]);
      expect(s.lastValue(1), 0x0101);
    });
  });

  group('PinnedAddress', () {
    test('exports a profile watch entry', () {
      const p = PinnedAddress(address: 0x7E0902, width: SearchWidth.u16le);
      expect(p.toWatchJson(), {
        'id': 'TODO',
        'address': '0x7E0902',
        'decoder': 'u16le',
        'todo': 'Describe what this value is',
        'source': 'DSnes RAM search (confirm before committing)',
      });
    });

    test('json round trip', () {
      const p = PinnedAddress(address: 0x7E0010, width: SearchWidth.u8);
      expect(PinnedAddress.fromJson(p.toJson()), p);
      expect(PinnedAddress.fromJson({'address': 1, 'width': 'nope'}), isNull);
    });
  });
}
