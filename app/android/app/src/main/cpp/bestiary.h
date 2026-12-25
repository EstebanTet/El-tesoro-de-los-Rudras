// The enemies met in this game, with their drawing, for the bottom screen.
//
// The drawings are the same for all the saves, in a file that only grows: a record for each kind.
//   kind, element, name of the place, part of it, width and height, 16 bits each, and a colour for each
//   dot, 15 bits, with bit 15 where there is something.
// Until 1.8.0 that file also told who had been met: that is what the element and the place were for.
#pragma once

#include <cstdint>
#include <cstdio>
#include <map>
#include <string>
#include <vector>

#include "fighter_art.h"

namespace rudra {

class Bestiary {
 public:
  struct Beast {
    int element = 0, place = -1, part = -1;
    FighterArt art;
  };

  void open(const std::string& path) {
    path_ = path;
    drawn_.clear();
    ++version_;
    FILE* f = path.empty() ? nullptr : std::fopen(path.c_str(), "rb");
    if (!f) return;
    std::vector<uint16_t> head(6), dots;
    while (read(f, head) && head[4] <= 256 && head[5] <= 256) {
      dots.resize(head[4] * head[5]);
      if (!read(f, dots)) break;
      Beast b{head[1], (int16_t)head[2], (int16_t)head[3], {head[4], head[5], {}}};
      for (const uint16_t c : dots) {
        for (int i = 0; i < 3; ++i) b.art.rgba.push_back((uint8_t)((c >> i * 5 & 31) * 255 / 31));
        b.art.rgba.push_back(c & 0x8000 ? 255 : 0);
      }
      drawn_[head[0]] = std::move(b);
    }
    std::fclose(f);
  }

  void clear() {
    all_.clear();
    ++version_;
  }

  // All those of the file, as it was until 1.8.0.
  void meetAll() { all_ = drawn_, ++version_; }

  void read(FILE* f) {
    int kind, element, place, part;
    while (std::fscanf(f, "%d %d %d %d", &kind, &element, &place, &part) == 4) {
      const auto it = drawn_.find(kind);
      all_[kind] = {element, place, part, it == drawn_.end() ? FighterArt() : it->second.art};
    }
  }

  void write(FILE* f) const {
    for (const auto& [kind, b] : all_) std::fprintf(f, "%d %d %d %d\n", kind, b.element, b.place, b.part);
  }

  // One that is standing in the battle. Its drawing comes later, and is kept the first time.
  void meet(int kind, int element, int place, int part, const FighterArt* art) {
    if (kind < 0) return;
    const auto met = all_.find(kind);
    const auto known = drawn_.find(kind);
    const bool drawn = known != drawn_.end() && known->second.art.w;
    if (met != all_.end() && (met->second.art.w || (!art && !drawn))) return;
    Beast& b = all_[kind];
    if (met == all_.end()) b.element = element, b.place = place, b.part = part;
    ++version_;
    if (drawn) b.art = known->second.art;
    if (drawn || !art) return;
    b.art = *art;
    drawn_[kind] = b;
    std::vector<uint16_t> out = {(uint16_t)kind, (uint16_t)b.element, (uint16_t)b.place, (uint16_t)b.part, (uint16_t)b.art.w, (uint16_t)b.art.h};
    for (size_t i = 0; i + 3 < b.art.rgba.size(); i += 4) {
      const uint8_t* c = &b.art.rgba[i];
      out.push_back(c[3] ? 0x8000 | (c[0] >> 3) | (c[1] >> 3) << 5 | (c[2] >> 3) << 10 : 0);
    }
    FILE* f = path_.empty() ? nullptr : std::fopen(path_.c_str(), "ab");
    if (!f) return;
    std::vector<uint8_t> bytes;
    for (const uint16_t v : out) bytes.push_back((uint8_t)v), bytes.push_back((uint8_t)(v >> 8));
    std::fwrite(bytes.data(), 1, bytes.size(), f);
    std::fclose(f);
  }

  const std::map<int, Beast>& all() const { return all_; }
  int version() const { return version_; }

 private:
  static bool read(FILE* f, std::vector<uint16_t>& to) {
    for (uint16_t& v : to) {
      const int low = std::fgetc(f), high = std::fgetc(f);
      if (high == EOF) return false;
      v = (uint16_t)(low | high << 8);
    }
    return true;
  }

  std::string path_;
  std::map<int, Beast> all_, drawn_;
  int version_ = 0;
};

}  // namespace rudra
