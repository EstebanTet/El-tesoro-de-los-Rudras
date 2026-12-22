// The sides of the picture where the game has nothing more to show (battles, menus): olive stone
// and a blue window with a gem, in the style of the game's menus. Drawn here, nothing is taken
// from the game.
#pragma once
#include <algorithm>
#include <cstdint>
#include <cstdlib>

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

}  // namespace rudra
