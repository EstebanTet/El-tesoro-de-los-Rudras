/// SMRPG sprites decoded from the player's own ROM (USA, CRC
/// 1B8A0625; offsets below are into the headerless ROM file). Nothing from the game ships
/// with DSnes: the graphics are read from the ROM the library last started.
///
/// Format sources (file offsets):
/// - https://github.com/hugecrankhank/rando-forge/blob/807fd6e14e5bc3eac800fd5b7078d2cbf6f1af3f/v2/smrpg-art.js#L10-L60
///   (sprite → image pack → graphics and palette, animation pack, the first
///   mold drawn as an 8×8 tile grid or a list of 16×16 tiles);
/// - https://github.com/Super-Mario-RPG-Randomizer/smrpgpatchbuilder/blob/1802d009dd43b9d95abebbe95dc87ba113926366/src/smrpgpatchbuilder/management/commands/graphicsdisassembler.py#L126-L153
///   (the same sprite and image pack tables, Lazy Shell's layout).
///
/// Party sprites: the ids in [smrpgPartySprites] were matched by rendering
/// sprites 0-63 from the USA ROM; the pose is the one the game's menu shows
/// (characters 0 and 4 compared with the menu on the AYN Thor).
library;

import 'dart:typed_data';

/// Sprite id of each party member's menu pose, by index in
/// `smrpgCharacters`.
const smrpgPartySprites = [0, 7, 13, 25, 19];

/// Battle sprite of monster [id] (the enemy slot's monster id): sprite
/// id + 256, as Lazy Shell draws monsters:
/// https://github.com/Yakibomb/LAZYSHELL-UPDATED/blob/5b01120411ef802ba335c41d85a7b9b3698294e0/LAZYSHELL/Editor.Monsters/Monster.cs#L184
/// Checked against the USA ROM for Goomba (6), Spikey (1), K9 (16) and
/// Frogog (49), the enemies of battles on the AYN Thor.
int smrpgEnemySprite(int id) => id + 256;

/// A decoded sprite: [width] × [height] RGBA pixels.
class SmrpgSpriteImage {
  const SmrpgSpriteImage(this.width, this.height, this.rgba);

  final int width;
  final int height;
  final Uint8List rgba;
}

const _sprites = 0x250000; // 4 bytes each: image | palette shift, animation
const _images = 0x251800; // 4 bytes each: graphics pointer, palette pointer
const _animations = 0x252000; // 3-byte SNES pointers to animation packs
const _graphics = 0x280000;

/// Decodes the first frame of sprite [id], or null when [rom] does not hold
/// a sensible one (a different game, a hack that moved the data, ...).
SmrpgSpriteImage? decodeSmrpgSprite(Uint8List rom, int id) {
  if (rom.length < 0x400000 || id < 0 || id > 1023) return null;
  int u16(int o) => rom[o] | rom[o + 1] << 8;
  int s8(int v) => v >= 128 ? v - 256 : v;

  final so = _sprites + 4 * id;
  // An empty entry (image 0, animation 0) is a sprite the battle draws some
  // other way, like the four crystals beside Culex: decoding it gives a
  // 16×16 placeholder cross.
  if (u16(so) == 0 && u16(so + 2) == 0) return null;
  final image = u16(so) & 0x1FF;
  final paletteShift = (u16(so) >> 9) & 7;
  final animation = u16(so + 2);
  final io = _images + 4 * image;
  final g = u16(io);
  final gfx = _graphics + ((g & 0x0F) << 16) + (g & 0xFFF0);
  final palette = _sprites + u16(io + 2) + 30 * paletteShift;
  final ao = _animations + 3 * animation;
  final pack = (rom[ao] | rom[ao + 1] << 8 | rom[ao + 2] << 16) - 0xC00000;
  if (pack < _sprites || pack + 8 > rom.length) return null;
  if (gfx >= rom.length || palette + 30 > rom.length) return null;

  // Colour 0 is transparent; 15 BGR555 colours follow.
  final colours = [0, for (var i = 0; i < 15; i++) _rgba(u16(palette + 2 * i))];

  final sequences = u16(pack + 2);
  final molds = u16(pack + 4);
  final sequenceCount = rom[pack + 6];
  final moldCount = rom[pack + 7];
  if (moldCount == 0) return null;
  // The first sequence's first frame, else mold 0.
  var mold = 0;
  if (sequenceCount > 0) {
    final s = u16(pack + sequences);
    if (s != 0xFFFF && pack + s + 1 < rom.length && rom[pack + s] != 0) {
      mold = rom[pack + s + 1];
    }
  }
  if (mold >= moldCount) mold = 0;
  final m = u16(pack + molds + 2 * mold);

  final pixels = <(int, int, int)>[]; // x, y, colour index
  void tile(int t, int x0, int y0, bool hf, bool vf) {
    if (t <= 0) return;
    final o = gfx + (t - 1) * 32;
    if (o + 32 > rom.length) return;
    for (var y = 0; y < 8; y++) {
      for (var x = 0; x < 8; x++) {
        final b = 7 - x;
        final c =
            (rom[o + 2 * y] >> b & 1) |
            (rom[o + 2 * y + 1] >> b & 1) << 1 |
            (rom[o + 16 + 2 * y] >> b & 1) << 2 |
            (rom[o + 17 + 2 * y] >> b & 1) << 3;
        if (c != 0) {
          pixels.add((x0 + (hf ? 7 - x : x), y0 + (vf ? 7 - y : y), c));
        }
      }
    }
  }

  if (m & 0x8000 != 0) {
    // A grid of 8×8 tiles.
    final o = pack + (m & 0x7FFF);
    final f = rom[o];
    final w = const [3, 3, 4, 4][f & 3];
    final h = const [3, 4, 3, 4][f & 3];
    var high = 0;
    var t0 = o + 1;
    if (f & 8 != 0) {
      high = u16(o + 1);
      t0 = o + 3;
    }
    final hf = f & 0x40 != 0;
    final vf = f & 0x80 != 0;
    for (var k = 0; k < w * h; k++) {
      var cx = k % w;
      var cy = k ~/ w;
      if (hf) cx = w - 1 - cx;
      if (vf) cy = h - 1 - cy;
      final t = rom[t0 + k] + ((high >> k) & 1 != 0 ? 256 : 0);
      tile(t, cx * 8, cy * 8, hf, vf);
    }
  } else {
    // 16×16 tiles at their own offsets; type 2 entries repeat a sub-list.
    void list(int o, int? count, int dy, int dx, int depth) {
      for (var k = 0; (count == null || k < count) && k < 96; k++) {
        if (o + 5 > rom.length) return;
        final st = rom[o];
        if (st == 0) return;
        if (st & 3 == 2) {
          if (depth < 3) {
            list(
              pack + u16(o + 3),
              st >> 4,
              dy + s8(rom[o + 1]),
              dx + s8(rom[o + 2]),
              depth + 1,
            );
          }
          o += 5;
          continue;
        }
        final y0 = s8(rom[o + 1]) + dy;
        final x0 = s8(rom[o + 2]) + dx;
        final big = st & 1 != 0;
        final hf = st & 4 != 0;
        final vf = st & 8 != 0;
        o += 3;
        for (var q = 0; q < 4; q++) {
          if ((st >> (7 - q)) & 1 == 0) continue;
          var t = rom[o++];
          if (big) t |= rom[o++] << 8;
          var ox = (q & 1) * 8;
          var oy = (q >> 1) * 8;
          if (hf) ox = 8 - ox;
          if (vf) oy = 8 - oy;
          tile(t, x0 + ox, y0 + oy, hf, vf);
        }
      }
    }

    list(pack + m, null, 0, 0, 0);
  }
  if (pixels.isEmpty) return null;

  var minX = 1 << 30, minY = 1 << 30, maxX = -(1 << 30), maxY = -(1 << 30);
  for (final (x, y, _) in pixels) {
    if (x < minX) minX = x;
    if (x > maxX) maxX = x;
    if (y < minY) minY = y;
    if (y > maxY) maxY = y;
  }
  final w = maxX - minX + 1;
  final h = maxY - minY + 1;
  if (w > 256 || h > 256) return null;
  final out = Uint8List(w * h * 4);
  final view = ByteData.sublistView(out);
  for (final (x, y, c) in pixels) {
    view.setUint32(((y - minY) * w + x - minX) * 4, colours[c]);
  }
  return SmrpgSpriteImage(w, h, out);
}

/// BGR555 to opaque RGBA (big-endian 0xRRGGBBAA).
int _rgba(int w) {
  int c(int v) => (v * 255 + 15) ~/ 31;
  return c(w & 31) << 24 | c(w >> 5 & 31) << 16 | c(w >> 10 & 31) << 8 | 0xFF;
}
