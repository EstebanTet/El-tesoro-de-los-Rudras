// The faces of the party, out of the player's ROM. The same in every version of the game.
//
// The portraits are those painted for the introduction, 32x48: eight at $F9:0000, four in a row, the
// first four of the old races and then Sion, Dune, Surlent and Riza; their colours at $F7:0101, 32
// bytes each. The other eleven are drawn on those in the same manner (faces_drawn.h).
//
// The other version is the figure of the game's menu: 16x24 pixels, one tile after another, and
// 24x32 that of class 5. Each has three frames and one lying down. Colours at $C0:CC30, 32 bytes a
// class. Of those, the head.
#pragma once
#include <algorithm>
#include <array>
#include <cstddef>
#include <cstdint>
#include <vector>

#include "faces_drawn.h"

namespace rudra {

constexpr int kFaces = 15;
constexpr int kFaceWidth = 128;  // of the picture, in pixels

namespace detail {

struct Dots {
  int w = 0, h = 0;
  std::vector<uint8_t> color;  // 0: nothing
  std::array<std::array<float, 3>, 62> palette{};
  int at(int x, int y) const { return x < 0 || y < 0 || x >= w || y >= h ? 0 : color[y * w + x]; }
};

template <typename TileAt>
Dots dots(const uint8_t* rom, int across, int down, uint32_t colors, TileAt tileAt) {
  Dots d{across * 8, down * 8, std::vector<uint8_t>(across * down * 64), {}};
  for (int k = 0; k < across * down; ++k) {
    const uint8_t* t = rom + tileAt(k);
    for (int i = 0; i < 64; ++i) {
      const int y = i >> 3, bit = 7 - (i & 7);
      d.color[(k / across * 8 + y) * d.w + k % across * 8 + (i & 7)] =
          (uint8_t)((t[y * 2] >> bit & 1) | (t[y * 2 + 1] >> bit & 1) << 1 | (t[y * 2 + 16] >> bit & 1) << 2 |
                    (t[y * 2 + 17] >> bit & 1) << 3);
    }
  }
  for (int i = 0; i < 16; ++i) {
    const int v = rom[colors + i * 2] | rom[colors + 1 + i * 2] << 8;
    for (int c = 0; c < 3; ++c) d.palette[i][c] = (v >> c * 5 & 31) * 255.f / 31;
  }
  return d;
}

// A square from the first row with something.
inline Dots head(const Dots& d, int n) {
  int top = 0;
  while (top < d.h - 1 && std::all_of(&d.color[top * d.w], &d.color[top * d.w] + d.w, [](uint8_t c) { return !c; })) ++top;
  Dots out{n, n, std::vector<uint8_t>(n * n), d.palette};
  for (int y = 0; y < n; ++y) {
    for (int x = 0; x < n; ++x) out.color[y * n + x] = (uint8_t)d.at(x + (d.w - n) / 2, y + top);
  }
  return out;
}

// Painted portrait of a class. Its background is colour 0 of the ROM's.
inline Dots portrait(const uint8_t* rom, int who) {
  static constexpr int kPainted = 4;
  const Drawn* mine = who < kPainted ? nullptr : &drawnFaces()[who - kPainted];
  const int n = mine ? mine->below : who + kPainted;
  const uint32_t at = 0x390000 + (n / 4 * 0x60 + n % 4 * 4) * 32;
  Dots d = dots(rom, 4, 6, 0x370101 + n * 32, [at](int k) { return at + (k % 4 + k / 4 * 16) * 32; });
  if (!mine) return d;
  if (mine->mirror) {
    for (int y = 0; y < d.h; ++y) std::reverse(&d.color[y * d.w], &d.color[y * d.w] + d.w);
  }
  for (const auto& [i, rgb] : mine->colors) {
    for (int c = 0; c < 3; ++c) d.palette[i][c] = (float)(rgb >> (16 - c * 8) & 255);
  }
  for (int y = 0; y < d.h; ++y) {
    for (int x = 0; x < d.w; ++x) {
      const char k = mine->rows[y][x];
      if (k != '.') d.color[y * d.w + x] = (uint8_t)(k <= '9' ? k - '0' : k <= 'Z' ? k - 'A' + 10 : k - 'a' + 36);
    }
  }
  return d;
}

}  // namespace detail

// RGBA, kFaceWidth wide; empty for a class with no figure.
inline std::vector<uint8_t> face(const uint8_t* rom, size_t size, int who, bool painted) {
  if (!rom || size < 0x392000 || who < 0 || who >= kFaces) return {};
  const bool big = who == 5;
  const uint32_t at = who < 5 ? 0x9c30 + who * 0x300 : big ? 0xab30 : 0xb130 + (who - 6) * 0x300;
  const detail::Dots d = painted ? detail::portrait(rom, who) : detail::head(
      detail::dots(rom, big ? 3 : 2, big ? 4 : 3, 0xcc30 + who * 32, [at](int k) { return at + k * 32; }), big ? 20 : 16);
  const int height = kFaceWidth * d.h / d.w;
  std::vector<uint8_t> out(kFaceWidth * height * 4);
  for (int y = 0; y < height; ++y) {
    for (int x = 0; x < kFaceWidth; ++x) {
      const int c = d.at(x * d.w / kFaceWidth, y * d.w / kFaceWidth);
      const bool solid = c || painted;
      uint8_t* o = &out[(y * kFaceWidth + x) * 4];
      for (int i = 0; solid && i < 3; ++i) o[i] = (uint8_t)d.palette[c][i];
      o[3] = solid ? 255 : 0;
    }
  }
  return out;
}

}  // namespace rudra
