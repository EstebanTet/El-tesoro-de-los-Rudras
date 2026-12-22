// What the player has seen of each scene that is not the world, and the doors gone through.
#pragma once

#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <map>
#include <string>
#include <vector>

namespace rudra {

struct Door {
  uint8_t x, y;
  uint16_t to;  // scene
};

struct Room {
  int w = 0, h = 0;
  std::vector<uint8_t> seen;  // a byte a block
  std::vector<Door> doors;
};

class RoomStore {
 public:
  void open(const std::string& path) {
    path_ = path;
    rooms_.clear();
    dirty_ = false;
    FILE* f = path.empty() ? nullptr : std::fopen(path.c_str(), "rb");
    if (!f) return;
    auto byte = [f] { return std::fgetc(f); };
    char head[4];
    if (std::fread(head, 1, 4, f) == 4 && std::equal(head, head + 4, kHead)) {
      for (int lo; (lo = byte()) != EOF;) {
        const int hi = byte();
        Room r;
        r.w = byte();
        r.h = byte();
        const int doors = byte();
        if (hi < 0 || r.w <= 0 || r.h <= 0 || doors < 0) break;
        std::vector<uint8_t> bits(((size_t)r.w * r.h + 7) / 8), d((size_t)doors * 4);
        if (std::fread(bits.data(), 1, bits.size(), f) != bits.size() ||
            std::fread(d.data(), 1, d.size(), f) != d.size()) break;
        r.seen.resize((size_t)r.w * r.h);
        for (size_t i = 0; i < r.seen.size(); ++i) r.seen[i] = bits[i >> 3] >> (i & 7) & 1;
        for (int i = 0; i < doors; ++i) {
          r.doors.push_back({d[i * 4], d[i * 4 + 1], (uint16_t)(d[i * 4 + 2] | d[i * 4 + 3] << 8)});
        }
        rooms_[lo | hi << 8] = std::move(r);
      }
    }
    std::fclose(f);
  }

  // The scene on screen now; blocks from (x0, y0) to (x1, y1) are being seen.
  const Room& look(int scene, int w, int h, int x0, int y0, int x1, int y1) {
    Room& r = rooms_[scene];
    if (r.w != w || r.h != h) {
      r = Room{w, h, std::vector<uint8_t>((size_t)w * h, 0), {}};
      dirty_ = true;
    }
    for (int y = std::max(0, y0); y <= std::min(h - 1, y1); ++y) {
      for (int x = std::max(0, x0); x <= std::min(w - 1, x1); ++x) {
        uint8_t& s = r.seen[(size_t)y * w + x];
        dirty_ |= !s;
        s = 1;
      }
    }
    return r;
  }

  void door(int scene, int x, int y, int to) {
    const auto it = rooms_.find(scene);
    if (it == rooms_.end() || x < 0 || y < 0 || x >= it->second.w || y >= it->second.h) return;
    auto& doors = it->second.doors;
    for (const Door& d : doors) {
      if (d.to == to && std::abs(d.x - x) <= 2 && std::abs(d.y - y) <= 2) return;
    }
    if (doors.size() >= 255) return;
    doors.push_back({(uint8_t)x, (uint8_t)y, (uint16_t)to});
    dirty_ = true;
  }

  const Room* find(int scene) const {
    const auto it = rooms_.find(scene);
    return it == rooms_.end() ? nullptr : &it->second;
  }

  void save() {
    if (!dirty_ || path_.empty()) return;
    const std::string tmp = path_ + ".tmp";
    FILE* f = std::fopen(tmp.c_str(), "wb");
    if (!f) return;
    std::fwrite(kHead, 1, 4, f);
    for (const auto& [scene, r] : rooms_) {
      const uint8_t head[5] = {(uint8_t)scene, (uint8_t)(scene >> 8), (uint8_t)r.w, (uint8_t)r.h, (uint8_t)r.doors.size()};
      std::fwrite(head, 1, 5, f);
      std::vector<uint8_t> bits((r.seen.size() + 7) / 8);
      for (size_t i = 0; i < r.seen.size(); ++i) bits[i >> 3] |= r.seen[i] << (i & 7);
      std::fwrite(bits.data(), 1, bits.size(), f);
      for (const Door& d : r.doors) {
        const uint8_t b[4] = {d.x, d.y, (uint8_t)d.to, (uint8_t)(d.to >> 8)};
        std::fwrite(b, 1, 4, f);
      }
    }
    const bool ok = !std::ferror(f);
    if (std::fclose(f) == 0 && ok && std::rename(tmp.c_str(), path_.c_str()) == 0) dirty_ = false;
    else std::remove(tmp.c_str());
  }

 private:
  static constexpr char kHead[4] = {'R', 'R', 'M', '1'};
  std::string path_;
  std::map<int, Room> rooms_;
  bool dirty_ = false;
};

}  // namespace rudra
