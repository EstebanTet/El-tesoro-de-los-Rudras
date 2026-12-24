// The towns, caves... of the world, for the map of the panel: where they are and their names.
//
// In the map the doors are blocks that take somewhere else ($8400 in their rules, touch_play.h).
// Which place is behind each one was found by going in: the name the game writes then
// ($7E0B98), as its number in the list of 128. Those that did not open have none here.
#pragma once

#include <algorithm>
#include <cstdint>
#include <cstdlib>
#include <map>
#include <utility>
#include <vector>

namespace rudra {

struct Sign {
  int x = 0, y = 0;      // one of its blocks, near the middle
  int name = -1;         // -1: not known
  bool entered = false;
  bool operator==(const Sign& o) const { return x == o.x && y == o.y && name == o.name && entered == o.entered; }
};

// Column, row and name. The worlds of the different days share the coordinates.
inline constexpr uint8_t kSigns[][3] = {
    {46, 9, 92}, {31, 10, 70}, {31, 12, 34}, {59, 12, 15}, {48, 15, 71}, {24, 16, 36}, {78, 19, 62},
    {17, 21, 68}, {53, 23, 27}, {31, 25, 17}, {51, 26, 27}, {57, 27, 27}, {63, 28, 16}, {79, 37, 63},
    {17, 38, 18}, {55, 38, 72}, {41, 39, 33}, {66, 42, 65}, {47, 45, 25}, {8, 47, 69}, {36, 51, 73},
    {59, 51, 74}, {65, 51, 64}, {72, 51, 64}, {63, 52, 32}, {45, 53, 14}, {23, 54, 9}, {73, 55, 12},
    {60, 59, 64}, {48, 60, 30}, {21, 62, 21}, {37, 62, 7}, {59, 63, 56}, {86, 64, 13}, {83, 66, 28},
    {13, 71, 19}, {41, 71, 66}, {28, 72, 23}, {56, 72, 26}, {68, 72, 24}, {66, 73, 24}, {60, 75, 26},
    {20, 76, 22}, {52, 76, 11}, {77, 78, 75}, {67, 82, 31}, {45, 83, 41}, {22, 85, 92}, {14, 86, 29},
    {48, 86, 67},
};

// The places in the part of the map in `shown`. `seen` is MapStore's: bit 1, entered from there.
// `known`: names found while playing, by the block one went in from.
inline std::vector<Sign> worldSigns(int w, int h, const uint8_t* grid, const uint8_t* rules, const std::vector<uint8_t>& shown,
                                    const std::vector<uint8_t>& seen, const std::map<std::pair<int, int>, int>& known) {
  std::vector<Sign> out;
  std::vector<char> done((size_t)w * h, 0);
  auto door = [&](int x, int y) { return x >= 0 && y >= 0 && x < w && y < h && (rules[grid[y * w + x] * 2 + 1] & 0x84) == 0x84; };
  for (int i = 0; i < w * h; ++i) {
    if (done[i] || !door(i % w, i / w)) continue;
    std::vector<int> all{i};
    done[i] = 1;
    Sign s;
    bool visible = false;
    int sx = 0, sy = 0;
    for (size_t k = 0; k < all.size(); ++k) {
      const int x = all[k] % w, y = all[k] / w;
      sx += x;
      sy += y;
      visible |= shown[all[k]] != 0;
      for (const auto& t : kSigns) if (t[0] == x && t[1] == y) s.name = t[2];
      for (int v = y - 1; v <= y + 1; ++v) {
        for (int u = x - 1; u <= x + 1; ++u) {
          if (u < 0 || v < 0 || u >= w || v >= h) continue;
          s.entered |= (seen[v * w + u] & 2) != 0;
          if (door(u, v) && !done[v * w + u]) done[v * w + u] = 1, all.push_back(v * w + u);
        }
      }
    }
    if (!visible) continue;
    const int n = (int)all.size();
    const int best = *std::min_element(all.begin(), all.end(), [&](int a, int b) {
      auto far = [&](int c) { return std::abs(c % w * n - sx) + std::abs(c / w * n - sy); };
      return far(a) < far(b);
    });
    s.x = best % w;
    s.y = best / w;
    for (const auto& [at, name] : known) {
      if (s.name >= 0) break;
      for (int c : all) if (std::abs(c % w - at.first) + std::abs(c / w - at.second) <= 1) s.name = name;
    }
    out.push_back(s);
  }
  return out;
}

}  // namespace rudra
