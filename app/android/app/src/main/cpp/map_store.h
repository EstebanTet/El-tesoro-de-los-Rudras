// What the player has seen of each map of the world.
//
// Maps are told apart by their size and contents, not by a number: one with a few blocks
// changed (a door, a chest) is still the same.
#pragma once

#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <string>
#include <vector>

namespace rudra {

class MapStore {
 public:
  struct Map {
    int w = 0, h = 0;
    std::vector<uint8_t> grid;
    std::vector<uint8_t> seen;  // bit 0: seen; bit 1: a place entered
  };

  void clear() {
    maps_.clear();
    at_ = -1;
  }

  // Until 1.8.0 it was in a file of its own, the same for all the saves.
  void open(const std::string& path) {
    clear();
    FILE* f = std::fopen(path.c_str(), "rb");
    if (!f) return;
    read(f);
    std::fclose(f);
  }

  void read(FILE* f) {
    char head[4];
    if (std::fread(head, 1, 4, f) == 4 && std::equal(head, head + 4, kHead)) {
      uint8_t size[2];
      while (std::fread(size, 1, 2, f) == 2) {
        Map m;
        m.w = size[0];
        m.h = size[1];
        const size_t n = (size_t)m.w * m.h;
        m.grid.resize(n);
        m.seen.resize(n);
        if (!n || std::fread(m.grid.data(), 1, n, f) != n || std::fread(m.seen.data(), 1, n, f) != n) break;
        maps_.push_back(std::move(m));
      }
    }
  }

  // The map on screen now. Blocks from (x0, y0) to (x1, y1) are being seen.
  const Map& look(int w, int h, const uint8_t* grid, int x0, int y0, int x1, int y1) {
    if (at_ < 0 || !same(maps_[at_], w, h, grid)) {
      at_ = -1;
      for (size_t i = 0; i < maps_.size() && at_ < 0; ++i) {
        if (same(maps_[i], w, h, grid)) at_ = (int)i;
      }
      if (at_ < 0) {
        Map m;
        m.w = w;
        m.h = h;
        m.seen.assign((size_t)w * h, 0);
        maps_.push_back(std::move(m));
        at_ = (int)maps_.size() - 1;
      }
    }
    Map& m = maps_[at_];
    m.grid.assign(grid, grid + (size_t)w * h);
    for (int y = std::max(0, y0); y <= std::min(h - 1, y1); ++y) {
      for (int x = std::max(0, x0); x <= std::min(w - 1, x1); ++x) {
        m.seen[(size_t)y * w + x] |= 1;
      }
    }
    return m;
  }

  // The blocks to show: whole zones of the map, each once a quarter of it has been seen.
  static std::vector<uint8_t> shown(const Map& m) {
    constexpr int kZone = 16;  // about a screen
    std::vector<uint8_t> out((size_t)m.w * m.h, 0);
    for (int y0 = 0; y0 < m.h; y0 += kZone) {
      for (int x0 = 0; x0 < m.w; x0 += kZone) {
        const int y1 = std::min(m.h, y0 + kZone), x1 = std::min(m.w, x0 + kZone);
        int seen = 0;
        for (int y = y0; y < y1; ++y) for (int x = x0; x < x1; ++x) seen += m.seen[(size_t)y * m.w + x] & 1;
        const bool all = seen * 4 >= (y1 - y0) * (x1 - x0);
        for (int y = y0; y < y1; ++y) {
          for (int x = x0; x < x1; ++x) out[(size_t)y * m.w + x] = all || (m.seen[(size_t)y * m.w + x] & 1);
        }
      }
    }
    return out;
  }

  // The player went into a town, a cave... from (x, y) of the map looked at last.
  void enter(int x, int y) {
    if (at_ < 0) return;
    Map& m = maps_[at_];
    if (x < 0 || y < 0 || x >= m.w || y >= m.h) return;
    for (int v = std::max(0, y - 1); v <= std::min(m.h - 1, y + 1); ++v) {
      for (int u = std::max(0, x - 1); u <= std::min(m.w - 1, x + 1); ++u) {
        if (m.seen[(size_t)v * m.w + u] & 2) return;  // the same one, from its other side
      }
    }
    m.seen[(size_t)y * m.w + x] |= 2;
  }

  // Column and row of each place entered.
  static std::vector<uint8_t> places(const Map& m) {
    std::vector<uint8_t> out;
    for (size_t i = 0; i < m.seen.size(); ++i) {
      if (!(m.seen[i] & 2)) continue;
      out.push_back((uint8_t)(i % m.w));
      out.push_back((uint8_t)(i / m.w));
    }
    return out;
  }

  int current() const { return at_; }
  const Map* map() const { return at_ < 0 ? nullptr : &maps_[at_]; }
  size_t count() const { return maps_.size(); }

  void write(FILE* f) const {
    std::fwrite(kHead, 1, 4, f);
    for (const Map& m : maps_) {
      const uint8_t size[2] = {(uint8_t)m.w, (uint8_t)m.h};
      std::fwrite(size, 1, 2, f);
      std::fwrite(m.grid.data(), 1, m.grid.size(), f);
      std::fwrite(m.seen.data(), 1, m.seen.size(), f);
    }
  }

 private:
  static constexpr char kHead[4] = {'R', 'M', 'P', '2'};

  static bool same(const Map& m, int w, int h, const uint8_t* grid) {
    if (m.w != w || m.h != h) return false;
    const size_t n = m.grid.size();
    size_t other = 0;
    for (size_t i = 0; i < n; ++i) other += m.grid[i] != grid[i];
    return other * 50 <= n;  // up to 2 %
  }

  std::vector<Map> maps_;
  int at_ = -1;
};

}  // namespace rudra
