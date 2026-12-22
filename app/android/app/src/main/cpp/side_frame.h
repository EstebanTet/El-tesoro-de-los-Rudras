// The sides of the picture where the game has nothing more to show (battles, menus): the moon and
// the tower of the game's introduction, taken from the player's ROM (rudra_stage.h). Until they are
// ready, olive stone and a blue window with a gem, in the style of the game's menus.
#pragma once
#include <algorithm>
#include <cstdint>
#include <cstdlib>
#include <vector>

namespace rudra {

// Colour of the point (x, y) of a strip `side` wide and `height` tall, x from its outer edge.
// RGBA from the low byte. `light` goes from 0 (black) to 15, as the console's own fades.
inline uint32_t sideFrame(int x, int y, int side, int height, int light) {
  struct Color { int r, g, b; };
  const auto mix = [](Color a, Color b, int t, int all) {
    return Color{a.r + (b.r - a.r) * t / all, a.g + (b.g - a.g) * t / all, a.b + (b.b - a.b) * t / all};
  };
  const Color shadow{0x18, 0x14, 0x20}, pale{0xc5, 0xc5, 0xb5};
  const int middle = height / 2, far = std::abs(y - middle);
  Color c;
  const int left = 7, right = side - 9, top = 14, bottom = height - 15;
  const int in = std::min({x - left, right - x, y - top, bottom - y});  // depth in the window
  const int gem = std::abs(2 * x - left - right) / 2 * 3 / 2 + far;
  if (x >= side - 1 || in == 0 || in == 3) {
    c = shadow;
  } else if (x == side - 2 || in == 1 || in == 2) {
    c = mix(pale, {0x7c, 0x7a, 0x70}, in == 2, 1);
  } else if (in > 3 && gem <= 14) {
    const bool lit = 2 * x < left + right;
    c = gem >= 13 ? Color{0xf2, 0xd4, 0x5c} : gem < 5 ? Color{0xa8, 0xf0, 0xcc}
        : y < middle ? (lit ? Color{0x58, 0xd8, 0x98} : Color{0x28, 0xa8, 0x70})
                     : (lit ? Color{0x20, 0x90, 0x60} : Color{0x10, 0x60, 0x44});
  } else if (in > 3) {
    c = mix({0x05, 0x05, 0x2e}, {0x21, 0x13, 0x7a}, y - top, bottom - top);
  } else {
    // Small cut stones, lighter half way down.
    const int row = y / 4, u = (x + (row & 1) * 4) % 8, v = y % 4;
    c = mix({0x94, 0x90, 0x62}, {0x4c, 0x4a, 0x2a}, far, middle + 1);
    const int d = v == 3 || u == 7 ? -18 : v == 0 || u == 0 ? 12 : 0;
    c = {c.r + d, c.g + d, c.b + d};
  }
  const auto out = [light](int v) { return (uint32_t)(std::clamp(v, 0, 255) * light / 15); };
  return 0xff000000u | out(c.b) << 16 | out(c.g) << 8 | out(c.r);
}

constexpr int kSideW = 44, kSideH = 224;

// The strip with the moon and the tower, x from the outer edge. `moon` and `tower` are frames of
// the introduction (RGBA from the low byte) with only that above row 130. Empty if they are not.
inline std::vector<uint32_t> composeSide(const std::vector<uint32_t>& moon, const std::vector<uint32_t>& tower,
                                         unsigned width, unsigned height) {
  std::vector<uint32_t> out((size_t)kSideW * kSideH);
  const auto pack = [](int r, int g, int b) { return 0xff000000u | (uint32_t)b << 16 | (uint32_t)g << 8 | (uint32_t)r; };
  for (int y = 0; y < kSideH; ++y) {
    for (int x = 0; x < kSideW; ++x) out[y * kSideW + x] = pack(4 + 40 * y / kSideH, 4 + 24 * y / kSideH, 16 + 58 * y / kSideH);
  }
  uint32_t seed = 7;
  const auto next = [&seed](uint32_t n) { return (seed = seed * 1103515245u + 12345u) / 65536 % n; };
  for (int i = 0; i < 34; ++i) {
    const uint32_t at = next(140) * kSideW + next(kSideW - 2);
    out[at] = i % 3 == 0 ? pack(230, 230, 255) : i % 3 == 1 ? pack(150, 150, 190) : pack(90, 90, 140);
  }
  // Puts what is lit in `from`, `w` wide, with its middle at (cx, cy).
  const auto put = [&](const std::vector<uint32_t>& from, int w, int cx, int cy) {
    const int step = (int)width / 256;
    if (step < 1 || height < 130 || from.size() < (size_t)width * height) return false;
    const auto lit = [](uint32_t c) { return std::max({c & 0xff, c >> 8 & 0xff, c >> 16 & 0xff}) > 24; };
    int x0 = 256, x1 = -1, y0 = 130, y1 = -1;
    for (int y = 0; y < 130; ++y) {
      for (int x = 0; x < 256; ++x) {
        if (!lit(from[(size_t)y * width + x * step])) continue;
        x0 = std::min(x0, x), x1 = std::max(x1, x), y0 = std::min(y0, y), y1 = std::max(y1, y);
      }
    }
    const int sw = x1 - x0 + 1, sh = y1 - y0 + 1;
    if (sw < 60 || sw > 120 || sh < 70) return false;  // not the picture expected
    const int h = sh * w / sw;
    for (int y = 0; y < h; ++y) {
      for (int x = 0; x < w; ++x) {
        const int px = cx - w / 2 + x, py = cy - h / 2 + y;
        if (px < 0 || px >= kSideW || py < 0 || py >= kSideH) continue;
        uint32_t& to = out[py * kSideW + px];
        int sum[3] = {};
        for (int s = 0; s < 16; ++s) {
          const int fx = x0 + (x * 8 + s % 4 * 2 + 1) * sw / (w * 8), fy = y0 + (y * 8 + s / 4 * 2 + 1) * sh / (h * 8);
          const uint32_t c = from[(size_t)fy * width + fx * step], use = lit(c) ? c : to;
          for (int i = 0; i < 3; ++i) sum[i] += use >> 8 * i & 0xff;
        }
        to = pack(sum[0] / 16, sum[1] / 16, sum[2] / 16);
      }
    }
    return true;
  };
  if (!put(moon, 40, 21, 44) || !put(tower, 62, 23, 176)) return {};
  for (int y = 0; y < kSideH; ++y) {
    out[y * kSideW + kSideW - 2] = pack(0xc5, 0xc5, 0xb5);
    out[y * kSideW + kSideW - 1] = pack(0x18, 0x14, 0x20);
  }
  return out;
}

// A point of that strip on a screen `height` tall, as lit as `light` (0 to 15).
inline uint32_t sidePoint(const std::vector<uint32_t>& strip, int x, int y, int height, int light) {
  const uint32_t c = strip[std::clamp(y + (kSideH - height) / 2, 0, kSideH - 1) * kSideW + x];
  return 0xff000000u | (c >> 16 & 0xff) * light / 15 << 16 | (c >> 8 & 0xff) * light / 15 << 8 | (c & 0xff) * light / 15;
}

}  // namespace rudra
