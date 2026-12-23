// The figures of the party, out of the player's ROM: the other version of the painted faces that
// come with the app (assets/faces). The same in every version of the game.
//
// They are those of the game's menu: 16x24 pixels, one tile after another, and 24x32 that of class
// 5. Each has three frames and one lying down. Colours at $C0:CC30, 32 bytes a class. Of those, the
// head.
#pragma once
#include <algorithm>
#include <array>
#include <cstddef>
#include <cstdint>
#include <vector>

namespace rudra {

constexpr int kFaces = 15;
constexpr int kFaceWidth = 128;  // of the picture, in pixels, and its height

// Rostam and Huey, with Sion at the start, are made from the sheets of Foxy and Ture, and their names
// stay in the record until the game is loaded. Their number is that of their class.
constexpr int nameOf(int kind, int who) { return kind == 15 || kind == 16 ? kind : who; }

// Whose face a class has, or -1. Rostam and Huey are 15 and 16, and Surlent in their bodies 13 and
// 14: the same figures (table of the game at $C1:21B5).
constexpr int faceOf(int kind) { return kind < 0 || kind > 16 ? -1 : kind >= kFaces ? kind - 2 : kind; }

namespace detail {

struct Dots {
  int w = 0, h = 0;
  std::vector<uint8_t> color;  // 0: nothing
  std::array<std::array<float, 3>, 16> palette{};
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

}  // namespace detail

// RGBA, kFaceWidth wide; empty for a class with no figure.
inline std::vector<uint8_t> face(const uint8_t* rom, size_t size, int who) {
  if (!rom || size < 0xd000 || who < 0 || who >= kFaces) return {};
  const bool big = who == 5;
  const uint32_t at = who < 5 ? 0x9c30 + who * 0x300 : big ? 0xab30 : 0xb130 + (who - 6) * 0x300;
  const detail::Dots d = detail::head(
      detail::dots(rom, big ? 3 : 2, big ? 4 : 3, 0xcc30 + who * 32, [at](int k) { return at + k * 32; }), big ? 20 : 16);
  std::vector<uint8_t> out(kFaceWidth * kFaceWidth * 4);
  for (int y = 0; y < kFaceWidth; ++y) {
    for (int x = 0; x < kFaceWidth; ++x) {
      const int c = d.at(x * d.w / kFaceWidth, y * d.w / kFaceWidth);
      uint8_t* o = &out[(y * kFaceWidth + x) * 4];
      for (int i = 0; c && i < 3; ++i) o[i] = (uint8_t)d.palette[c][i];
      o[3] = c ? 255 : 0;
    }
  }
  return out;
}

}  // namespace rudra
