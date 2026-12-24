// g++ -std=c++17 -I.. world_signs_test.cpp -o t && ./t
#include <cassert>
#include <cstdio>

#include "../world_signs.h"

int main() {
  constexpr int w = 96, h = 96;
  std::vector<uint8_t> grid(w * h, 0), shown(w * h, 1), seen(w * h, 0);
  const uint8_t rules[4] = {1, 0, 1, 0x84};
  for (auto [x, y] : {std::pair{45, 53}, {46, 53}, {59, 12}, {59, 13}, {5, 5}, {80, 80}}) grid[y * w + x] = 1;
  shown[80 * w + 80] = 0;  // not seen yet
  seen[54 * w + 45] = 3;   // went in from below
  const auto s = rudra::worldSigns(w, h, grid.data(), rules, shown, seen, {{{5, 6}, 7}, {{59, 14}, 99}});
  assert(s.size() == 3);
  assert(s[0] == (rudra::Sign{5, 5, 7, false}));       // a name found while playing
  assert(s[1] == (rudra::Sign{59, 12, 15, false}));    // the game's list goes first
  assert(s[2] == (rudra::Sign{45, 53, 14, true}));
  puts("ok");
}
