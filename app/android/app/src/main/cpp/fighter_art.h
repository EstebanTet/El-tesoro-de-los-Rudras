// The drawing of someone in a battle, friend or enemy, as the game has it at that moment: made on the device out
// of its sprites, for the bottom screen.
//
// In a battle the game keeps a list of what it draws, which begins where $7E:1600 says. Each one:
//   +$00  the next                    +$07  colours: $7E:162A tells which ones the console has them in
//   +$04  its pieces, in bank $7E     +$09  first tile, 16 bits
//   +$06  bit 7: turned around        +$0B, +$0D  where, 16 bits each
// A piece has four bytes: tile, attributes (bits 7 and 6 turned, 5 not drawn, 4 of 16x16), column and row;
// $FF ends them. Which one is of whom: $7E:1750, one every $40 bytes, the four of the party and then the enemies.
#pragma once

#include <algorithm>
#include <cstdint>
#include <vector>

namespace rudra {

struct FighterArt {
  int w = 0, h = 0;
  std::vector<uint8_t> rgba;
};

// `tile` is where in video memory a tile of the sprites is, 32 bytes; `colour` one of the 256, 15 bits.
template <typename Tile, typename Colour>
FighterArt fighterArt(const uint8_t* wram, int who, Tile tile, Colour colour) {
  constexpr int kList = 0x1600, kWhose = 0x1750, kEach = 0x40, kSize = 256, kPieces = 128;
  auto word = [wram](int at) { return wram[at & 0xffff] | wram[(at + 1) & 0xffff] << 8; };
  const int one = word(kWhose + who * kEach);
  int at = word(kList);
  for (int i = 0; !one || at != one; ++i, at = word(at)) if (!at || i == 128) return {};
  const bool turned = wram[one + 6] & 0x80;
  const int look = (wram[0x162a + (wram[one + 7] & 15)] & 7) << 9 | (wram[one + 8] & 1) << 8, first = word(one + 9);
  std::vector<int> dots(kSize * kSize, -1);
  int x0 = kSize, y0 = kSize, x1 = -1, y1 = -1;
  int piece = word(one + 4);
  for (int i = 0; i < kPieces && wram[piece & 0xffff] != 0xff; ++i, piece += 4) {
    const int a = wram[(piece + 1) & 0xffff];
    if (a & 0x20) continue;
    const int size = a & 0x10 ? 16 : 8;
    const int name = (wram[piece & 0xffff] | look) + first;
    const int dx = (int8_t)wram[(piece + 2) & 0xffff], dy = (int8_t)wram[(piece + 3) & 0xffff];
    const int left = kSize / 2 + (turned ? -dx - size : dx), top = kSize / 2 + dy;
    const bool flip = turned != !!(a & 0x40), over = a & 0x80;
    for (int y = 0; y < size; ++y) {
      for (int x = 0; x < size; ++x) {
        const int px = left + x, py = top + y;
        if (px < 0 || py < 0 || px >= kSize || py >= kSize || dots[py * kSize + px] >= 0) continue;  // the first is above
        const int tx = flip ? size - 1 - x : x, ty = over ? size - 1 - y : y;
        const int n = (name & 0x100) | ((name + (ty >> 3) * 16) & 0xf0) | ((name + (tx >> 3)) & 15);
        const uint8_t* t = tile(n) + (ty & 7) * 2;
        const int bit = 7 - (tx & 7);
        const int c = (t[0] >> bit & 1) | (t[1] >> bit & 1) << 1 | (t[16] >> bit & 1) << 2 | (t[17] >> bit & 1) << 3;
        if (!c) continue;
        dots[py * kSize + px] = colour(128 + (name >> 9 & 7) * 16 + c);
        x0 = std::min(x0, px), x1 = std::max(x1, px), y0 = std::min(y0, py), y1 = std::max(y1, py);
      }
    }
  }
  if (x1 < x0) return {};
  FighterArt art{x1 - x0 + 1, y1 - y0 + 1, {}};
  art.rgba.reserve(art.w * art.h * 4);
  for (int y = y0; y <= y1; ++y) {
    for (int x = x0; x <= x1; ++x) {
      const int c = dots[y * kSize + x];
      for (int i = 0; i < 3; ++i) art.rgba.push_back(c < 0 ? 0 : (uint8_t)((c >> i * 5 & 31) * 255 / 31));
      art.rgba.push_back(c < 0 ? 0 : 255);
    }
  }
  return art;
}

}  // namespace rudra
