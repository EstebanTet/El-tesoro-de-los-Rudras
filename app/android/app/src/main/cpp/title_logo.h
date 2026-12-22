// The game's logo in Spanish: "Rudras" stays as the game draws it and the red "Treasure of the"
// becomes "El Tesoro de los", made with the letters of the picture itself.
#pragma once

#include <cstdint>
#include <vector>

namespace rudra {

inline int logoRed(uint32_t c) { return (c & 0xff) - ((c >> 8 & 0xff) + (c >> 16 & 0xff)) / 2; }

// Rows of the picture above the 216 that the places here count from.
inline unsigned logoTop(unsigned height) { return height > 216 ? (height - 216) / 2 : 0; }

// RGBA picture, `width` 256 (or a multiple) and 216 rows or more. False if the red letters
// are not there. Works while they fade in: only what is on the picture is used.
inline bool spanishTitle(std::vector<uint32_t>& p, unsigned width, unsigned height) {
  const unsigned top = logoTop(height);
  const unsigned s = width / 256;
  if (!s || width % 256 || height < top + 124 || p.size() < (size_t)width * height) return false;
  const auto at = [&](int x, int y) -> uint32_t& { return p[(size_t)(y + top) * width + x * s]; };
  // Strokes of T, r, e, f, t and h, and gaps between them.
  static constexpr int kInk[][2] = {{20, 80}, {21, 85}, {29, 80}, {35, 80}, {20, 68}, {51, 112}, {51, 103}, {62, 112}, {70, 112}, {70, 102}};
  static constexpr int kGap[][2] = {{12, 80}, {17, 80}, {33, 84}, {30, 100}, {55, 112}, {90, 80}, {66, 103}, {80, 93}};
  for (const auto& i : kInk) if (logoRed(at(i[0], i[1])) < 24) return false;
  for (const auto& i : kGap) if (logoRed(at(i[0], i[1])) > 8) return false;

  constexpr int kX0 = 6, kX1 = 88, kY0 = 66, kY1 = 121, kW = kX1 - kX0, kH = kY1 - kY0;
  std::vector<uint32_t> from((size_t)kW * kH), to((size_t)kW * kH, at(12, 92));
  for (int y = 0; y < kH; ++y) for (int x = 0; x < kW; ++x) from[(size_t)y * kW + x] = at(x + kX0, y + kY0);
  // Copies a piece; red letters may overlap, the brighter point stays.
  const auto put = [&](int x, int y, int w, int h, int dx, int dy) {
    for (int j = 0; j < h; ++j) for (int i = 0; i < w; ++i) {
      const uint32_t c = from[(size_t)(y + j - kY0) * kW + x + i - kX0];
      uint32_t& d = to[(size_t)(dy + j - kY0) * kW + dx + i - kX0];
      if (logoRed(c) > logoRed(d)) d = c;
    }
  };
  // The l is the stem of the h, without its arch.
  const auto l = [&](int dx, int dy) {
    put(68, 99, 3, 7, dx, dy);
    put(69, 106, 2, 11, dx + 1, dy + 7);
    put(68, 117, 4, 3, dx, dy + 18);
  };
  // The E: the T's stem, and its bar for the three arms.
  const auto e = [&](int dx, int dy) {
    put(19, 84, 4, 3, dx, dy + 17);
    put(20, 70, 2, 14, dx + 1, dy + 3);
    put(17, 67, 8, 2, dx, dy);
    put(24, 69, 1, 3, dx + 7, dy + 2);
    put(20, 75, 2, 2, dx + 3, dy + 9);
    put(20, 74, 1, 4, dx + 5, dy + 8);
    for (int i = 0; i < 2; ++i) put(20, 84, 2, 2, dx + 4 + 2 * i, dy + 18);
    put(20, 80, 1, 4, dx + 7, dy + 14);
  };
  e(10, 67);
  l(20, 66);
  put(16, 67, 10, 20, 28, 67);    // T
  put(34, 73, 9, 14, 38, 73);     // e
  put(51, 73, 9, 14, 46, 73);     // s
  put(40, 106, 8, 14, 55, 73);    // o
  put(27, 73, 7, 14, 64, 73);     // r
  put(40, 106, 8, 14, 72, 73);    // o
  put(40, 106, 8, 14, 35, 106);   // d
  l(40, 99);
  put(34, 73, 9, 14, 45, 106);    // e
  l(58, 99);
  put(40, 106, 8, 14, 63, 106);   // o
  put(51, 73, 9, 14, 71, 106);    // s
  for (int y = 0; y < kH; ++y) for (int x = 0; x < kW; ++x) {
    for (unsigned k = 0; k < s; ++k) (&at(x + kX0, y + kY0))[k] = to[(size_t)y * kW + x];
  }
  return true;
}

}  // namespace rudra
