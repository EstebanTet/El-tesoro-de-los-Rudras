// Rewind buffer and RAM cheats of the built-in emulator. No Android or core
// dependencies, so tests/play_tools_test.cpp can run on any computer.
#pragma once

#include <algorithm>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <deque>
#include <vector>

namespace dsnes_play {

// Newest state in full, older ones as the words that differ from the next
// newer one. The oldest go first when the differences pass [maxBytes].
class RewindBuffer {
 public:
  explicit RewindBuffer(size_t maxBytes) : maxBytes_(maxBytes) {}

  void push(const uint8_t* state, size_t size) {
    if (size != latest_.size()) {  // first state, or another game
      clear();
      latest_.assign(state, state + size);
      return;
    }
    diffs_.push_back(encode(state));
    bytes_ += diffs_.back().size() * sizeof(uint32_t);
    std::memcpy(latest_.data(), state, size);
    while (bytes_ > maxBytes_ && !diffs_.empty()) {
      bytes_ -= diffs_.front().size() * sizeof(uint32_t);
      diffs_.pop_front();
    }
  }

  // The newest state, or null when empty. Valid until the next call.
  const std::vector<uint8_t>* current() const { return latest_.empty() ? nullptr : &latest_; }

  // Steps back one state; false when already at the oldest.
  bool back() {
    if (diffs_.empty()) return false;
    apply(diffs_.back());
    bytes_ -= diffs_.back().size() * sizeof(uint32_t);
    diffs_.pop_back();
    return true;
  }

  void clear() {
    latest_.clear();
    diffs_.clear();
    bytes_ = 0;
  }

  size_t depth() const { return diffs_.size(); }
  size_t bytes() const { return bytes_; }

 private:
  // Runs of [words to skip, words that follow, those words xor-ed].
  using Diff = std::vector<uint32_t>;

  size_t words() const { return (latest_.size() + 3) / 4; }

  static uint32_t word(const uint8_t* p, size_t size, size_t i) {
    uint32_t v = 0;
    const size_t at = i * 4;
    std::memcpy(&v, p + at, size - at < 4 ? size - at : 4);
    return v;
  }

  Diff encode(const uint8_t* state) const {
    Diff d;
    const size_t n = words(), size = latest_.size();
    size_t i = 0;
    while (i < n) {
      const size_t start = i;
      while (i < n && word(state, size, i) == word(latest_.data(), size, i)) ++i;
      if (i == n) break;
      d.push_back((uint32_t)(i - start));
      const size_t count = d.size();
      d.push_back(0);
      for (; i < n; ++i) {
        const uint32_t x = word(state, size, i) ^ word(latest_.data(), size, i);
        if (x == 0) break;
        d.push_back(x);
        ++d[count];
      }
    }
    d.shrink_to_fit();
    return d;
  }

  void apply(const Diff& d) {
    const size_t size = latest_.size();
    size_t i = 0;
    for (size_t p = 0; p < d.size();) {
      i += d[p++];
      for (uint32_t count = d[p++]; count > 0; --count, ++i) {
        const uint32_t x = word(latest_.data(), size, i) ^ d[p++];
        const size_t at = i * 4;
        std::memcpy(latest_.data() + at, &x, size - at < 4 ? size - at : 4);
      }
    }
  }

  size_t maxBytes_;
  size_t bytes_ = 0;
  std::vector<uint8_t> latest_;
  std::deque<Diff> diffs_;
};

struct Cheat {
  uint32_t offset;  // from $7E0000, or the whole address of a byte of the ROM ($C00000 and up)
  uint16_t value;   // for the ROM, the byte that must be there in the high half
};

inline void applyCheats(const std::vector<Cheat>& cheats, uint8_t* wram, size_t size) {
  for (const Cheat& c : cheats) {
    if (c.offset < size) wram[c.offset] = (uint8_t)c.value;
  }
}

// Changes to the game's code, on the copy of the ROM the emulator runs. They go in when their
// cheat is on and come out when it is off.
class RomPatches {
 public:
  void forget() { on_.clear(); }  // another ROM was loaded

  void apply(const std::vector<Cheat>& cheats, uint8_t* rom, size_t size) {
    std::vector<Cheat> want;
    for (const Cheat& c : cheats) {
      if (c.offset >= kRom) want.push_back(c);
    }
    if (!rom || same(want)) return;
    for (const Cheat& c : on_) rom[at(c)] = (uint8_t)(c.value >> 8);
    on_.clear();
    // All or none: on a ROM that is not the one expected, half a change would hang the game.
    for (const Cheat& c : want) {
      if (at(c) >= size || rom[at(c)] != c.value >> 8) {
        refused_ = want;
        return;
      }
    }
    for (const Cheat& c : want) rom[at(c)] = (uint8_t)c.value;
    refused_.clear();
    on_ = want;
  }

 private:
  static constexpr uint32_t kRom = 0xC00000;
  static size_t at(const Cheat& c) { return c.offset - kRom; }
  static bool equal(const std::vector<Cheat>& a, const std::vector<Cheat>& b) {
    return a.size() == b.size() && std::equal(a.begin(), a.end(), b.begin(), [](const Cheat& x, const Cheat& y) {
      return x.offset == y.offset && x.value == y.value;
    });
  }
  bool same(const std::vector<Cheat>& want) const {
    return equal(want, on_) || (!want.empty() && on_.empty() && equal(want, refused_));
  }

  std::vector<Cheat> on_, refused_;
};

}  // namespace dsnes_play
