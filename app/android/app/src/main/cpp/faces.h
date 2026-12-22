// The faces of the party, out of the player's ROM: made on the device, as they are or with their
// outlines redrawn. The same in Japanese and Spanish.
//
// The four who lead a story (classes 0 to 3) have a portrait in the introduction, beside the
// tower: 32x48 pixels, in the sheet of tiles at $F9:0000 from tile $60, 4 tiles each and 16 a row.
// Colours at $F7:0181, 32 bytes each.
//
// The rest only have the figure of the game's menu: 16x24 pixels, one tile after another, and
// 24x32 that of class 5. Each has three frames and one lying down. Colours at $C0:CC30, 32 bytes
// a class. Of those, the head.
#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <vector>

namespace rudra {

constexpr int kFaces = 15;
constexpr int kFaceWidth = 128;  // of the picture, in pixels; the height tells one kind from another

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

// Each colour takes the place where it weighs most, with those like it: curves instead of steps.
// `reach` in dots; `blend`, how different two colours can be and still melt.
inline void redraw(const Dots& d, int height, float reach, float blend, std::vector<uint8_t>& out) {
  float like[16][16];
  for (int a = 0; a < 16; ++a) {
    for (int b = 0; b < 16; ++b) {
      float far = 0;
      for (int c = 0; c < 3; ++c) far += (d.palette[a][c] - d.palette[b][c]) * (d.palette[a][c] - d.palette[b][c]);
      like[a][b] = a && b ? std::exp(-far / (blend * blend)) : a == b;
    }
  }
  const float step = (float)d.w / kFaceWidth;
  for (int y = 0; y < height; ++y) {
    for (int x = 0; x < kFaceWidth; ++x) {
      float sum[3] = {}, solid = 0;
      for (int s = 0; s < 4; ++s) {  // four points for each pixel
        const float px = (x + .25f + .5f * (s & 1)) * step - .5f, py = (y + .25f + .5f * (s >> 1)) * step - .5f;
        const int cx = (int)std::lround(px), cy = (int)std::lround(py);
        float weight[16] = {};
        for (int j = cy - 2; j <= cy + 2; ++j) {
          for (int i = cx - 2; i <= cx + 2; ++i) {
            if (i < 0 || j < 0 || i >= d.w || j >= d.h) continue;
            weight[d.at(i, j)] += std::exp(-((px - i) * (px - i) + (py - j) * (py - j)) / (2 * reach * reach));
          }
        }
        int best = 0;
        float most = -1;
        for (int a = 0; a < 16; ++a) {
          float v = 0;
          for (int b = 0; b < 16; ++b) v += like[a][b] * weight[b];
          if (v > most) most = v, best = a;
        }
        if (!best) continue;
        solid += 1;
        for (int b = 1; b < 16; ++b) {
          for (int c = 0; c < 3; ++c) sum[c] += like[best][b] * weight[b] / most * d.palette[b][c];
        }
      }
      uint8_t* o = &out[(y * kFaceWidth + x) * 4];
      for (int c = 0; c < 3; ++c) o[c] = (uint8_t)std::min(sum[c] / 4, 255.f);  // premultiplied
      o[3] = (uint8_t)(solid * 255 / 4);
    }
  }
}

}  // namespace detail

// RGBA, kFaceWidth wide; empty for a class with no figure.
inline std::vector<uint8_t> face(const uint8_t* rom, size_t size, int who, bool redrawn) {
  if (!rom || size < 0x392000 || who < 0 || who >= kFaces) return {};
  const bool portrait = who < 4;
  detail::Dots d;
  if (portrait) {
    d = detail::dots(rom, 4, 6, 0x370181 + who * 32,
                     [who](int k) { return 0x390000 + (0x60 + who * 4 + k % 4 + k / 4 * 16) * 32; });
  } else {
    const bool big = who == 5;
    const uint32_t at = who == 4 ? 0xa830 : big ? 0xab30 : 0xb130 + (who - 6) * 0x300;
    d = detail::head(detail::dots(rom, big ? 3 : 2, big ? 4 : 3, 0xcc30 + who * 32, [at](int k) { return at + k * 32; }),
                     big ? 20 : 16);
  }
  const int height = d.h * kFaceWidth / d.w;
  std::vector<uint8_t> out(kFaceWidth * height * 4);
  if (redrawn) {
    detail::redraw(d, height, portrait ? .6f : .55f, portrait ? 90 : 45, out);
    return out;
  }
  for (int y = 0; y < height; ++y) {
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
