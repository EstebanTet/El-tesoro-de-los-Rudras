import 'dart:typed_data';

import 'package:dsnes/profiles/smrpg/smrpg_sprite_controller.dart';
import 'package:dsnes/profiles/smrpg/smrpg_sprites.dart';
import 'package:flutter_test/flutter_test.dart';

/// A blank 4 MiB image with sprite 0 laid out as the decoder expects: one
/// 3×3 grid mold whose top-left tile is solid colour 1 (pure red). No game
/// data.
Uint8List _fakeRom() {
  final rom = Uint8List(0x400000);
  void w16(int o, int v) {
    rom[o] = v & 0xFF;
    rom[o + 1] = v >> 8;
  }

  w16(0x250000, 0); // sprite 0: image 0, palette shift 0
  w16(0x250002, 1); // animation 1
  w16(0x251800, 0x0000); // image 0: graphics at 0x280000
  w16(0x251802, 0x3000); // palette at 0x253000
  w16(0x253000, 0x001F); // colour 1: red
  // Animation 1 at SNES E6:0000 (file 0x260000).
  rom[0x252003] = 0x00;
  rom[0x252004] = 0x00;
  rom[0x252005] = 0xE6;
  const pack = 0x260000;
  w16(pack + 2, 0x10); // sequences
  w16(pack + 4, 0x20); // molds
  rom[pack + 6] = 0; // no sequences
  rom[pack + 7] = 1; // one mold
  w16(pack + 0x20, 0x8000 | 0x30); // mold 0: grid at pack + 0x30
  rom[pack + 0x30] = 0; // 3×3, no high bits, no flips
  rom[pack + 0x31] = 1; // tile 1 top-left, the rest empty
  // Tile 1 (graphics + 0): bitplane 0 set on every row = colour 1.
  for (var y = 0; y < 8; y++) {
    rom[0x280000 + 2 * y] = 0xFF;
  }
  return rom;
}

void main() {
  test('decodes a grid mold into RGBA', () {
    final s = decodeSmrpgSprite(_fakeRom(), 0)!;
    expect((s.width, s.height), (8, 8));
    expect(s.rgba.sublist(0, 4), [255, 0, 0, 255]);
    expect(s.rgba.sublist(s.rgba.length - 4), [255, 0, 0, 255]);
  });

  test('rejects short or blank images', () {
    expect(decodeSmrpgSprite(Uint8List(0x1000), 0), isNull);
    expect(decodeSmrpgSprite(Uint8List(0x400000), 0), isNull);
    expect(decodeSmrpgSprite(_fakeRom(), 5000), isNull);
    // Sprite 1 has an empty entry, like the crystals beside Culex.
    expect(decodeSmrpgSprite(_fakeRom(), 1), isNull);
  });

  test('crc32 matches the IEEE check value', () {
    expect(crc32(Uint8List.fromList('123456789'.codeUnits)), 0xCBF43926);
  });
}
