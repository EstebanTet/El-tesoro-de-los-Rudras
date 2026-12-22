// More than nine of each thing, with a game that keeps the count in half a byte.
//
// What is left over goes to a reserve, and comes back as the things are used: the game always
// sees eight at most, so a shop or a chest never says there is no room. The reserve has to go
// with each save, state and rewind, so its number is written in the counts of three things that
// do not exist ($EE to $F0, "no use"), which the game saves with the rest. With the high bit on,
// a count means "none", so the game never shows them. A file tells what each number stands for.
#pragma once

#include <array>
#include <cstdint>
#include <cstdio>
#include <string>
#include <vector>

namespace rudra {

class Reserve {
 public:
  static constexpr int kFirst = 232, kKinds = 24, kMost = 90;  // things to use: 232 to 255
  using Extra = std::array<uint8_t, kKinds>;

  void open(const std::string& path) {
    path_ = path;
    known_.clear();
    FILE* f = path.empty() ? nullptr : std::fopen(path.c_str(), "rb");
    if (!f) return;
    Extra e;
    while (known_.size() < kNumbers && std::fread(e.data(), 1, e.size(), f) == e.size()) known_.push_back(e);
    std::fclose(f);
  }

  static bool real(int id) { return id >= kFirst && id < kFirst + kKinds && (id < 238 || id > 240); }

  // What is put away of each thing in this game; `counts` is $7E:0800.
  Extra extra(const uint8_t* counts) const {
    const int n = number(counts + 238);
    return n < 0 || n >= (int)known_.size() ? Extra{} : known_[n];
  }

  // After each frame. Without `on` nothing else is put away, but what was there comes back.
  void tick(uint8_t* counts, bool on) {
    Extra e = extra(counts);
    bool changed = false;
    for (int id = kFirst; id < kFirst + kKinds; ++id) {
      uint8_t &c = counts[id], &x = e[id - kFirst];
      if (!real(id) || c > 9) continue;
      if (c == 9 && on && x < kMost) { --c; ++x; changed = true; }
      else if (c && c < (on ? 8 : 9) && x) { ++c; --x; changed = true; }
    }
    if (!changed) return;
    const int n = find(e);
    if (n >= 0) return write(counts + 238, n);
    // No room for more numbers, or no file: as if nothing had happened.
    const Extra old = extra(counts);
    for (int i = 0; i < kKinds; ++i) if (real(kFirst + i)) counts[kFirst + i] += e[i] - old[i];
  }

 private:
  static constexpr size_t kNumbers = 1 << 14;
  static int check(int a, int b) { return (a * 3 + b * 5 + 0x2b) & 0x7f; }

  static int number(const uint8_t* at) {
    const int a = at[0] & 0x7f, b = at[1] & 0x7f;
    if (!(at[0] & at[1] & at[2] & 0x80) || (at[2] & 0x7f) != check(a, b)) return -1;
    return a | b << 7;
  }

  static void write(uint8_t* at, int n) {
    const int a = n & 0x7f, b = n >> 7;
    at[0] = 0x80 | a;
    at[1] = 0x80 | b;
    at[2] = 0x80 | check(a, b);
  }

  int find(const Extra& e) {
    for (size_t i = known_.size(); i-- > 0;) if (known_[i] == e) return (int)i;
    if (known_.size() >= kNumbers || path_.empty()) return -1;
    FILE* f = std::fopen(path_.c_str(), known_.empty() ? "wb" : "r+b");
    if (!f) return -1;
    const bool ok = std::fseek(f, (long)(known_.size() * e.size()), SEEK_SET) == 0 && std::fwrite(e.data(), 1, e.size(), f) == e.size();
    if (std::fclose(f) != 0 || !ok) return -1;
    known_.push_back(e);
    return (int)known_.size() - 1;
  }

  std::string path_;
  std::vector<Extra> known_;
};

}  // namespace rudra
