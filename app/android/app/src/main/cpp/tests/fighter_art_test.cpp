// g++ -std=c++17 -I.. fighter_art_test.cpp -o t && ./t
#include <cassert>
#include <cstdio>

#include "../fighter_art.h"

int main() {
  std::vector<uint8_t> w(0x20000);
  std::vector<uint8_t> tiles(512 * 32);
  auto tile = [&](int n) { return tiles.data() + (n & 511) * 32; };
  auto colour = [](int c) { return c == 128 + 2 * 16 + 1 ? 31 : 31 << 10; };  // palette 2, colour 1: red
  auto put = [&](int at, std::vector<int> bytes) { for (int b : bytes) w[at++] = (uint8_t)b; };
  // Nothing drawn, or not in the list.
  assert(rudra::fighterArt(w.data(), 1, tile, colour).rgba.empty());
  put(0x1600, {0x40, 0x23});  // one drawn
  put(0x1750 + 0x40, {0x40, 0x23});  // which is the second of the party
  put(0x2340, {0, 0, 0, 0, 0x00, 0x30, 0, 3, 0, 4, 0});
  w[0x162a + 3] = 2;
  put(0x3000, {1, 0, 0, 0, 1, 0x20, 40, 40, 0xff});  // a piece, and one that is not drawn
  tiles[5 * 32] = 0xc0;  // tile 1 + 4: two dots at the left of the first line
  const auto art = rudra::fighterArt(w.data(), 1, tile, colour);
  assert(art.w == 2 && art.h == 1);
  assert(art.rgba == std::vector<uint8_t>({255, 0, 0, 255, 255, 0, 0, 255}));
  assert(rudra::fighterArt(w.data(), 0, tile, colour).rgba.empty());
  // A list that never ends, and pieces that never end.
  put(0x1600, {0x00, 0x24});
  put(0x2400, {0x00, 0x24});
  assert(rudra::fighterArt(w.data(), 1, tile, colour).rgba.empty());
  put(0x1600, {0x40, 0x23});
  for (int i = 0x3000; i < 0x4000; ++i) w[i] = 0;
  rudra::fighterArt(w.data(), 1, tile, colour);
  std::puts("ok");
}
