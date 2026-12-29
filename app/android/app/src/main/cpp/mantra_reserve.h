// More mantras than the 32 the game has room for. Those left over wait here, with the notes of each saved
// game (notes.h), and change places with the ones in the list from the bottom screen.
#pragma once

#include <algorithm>
#include <array>
#include <cstdint>
#include <cstdio>
#include <vector>

#include "mantra_names.h"

namespace rudra {

class MantraReserve {
 public:
  static constexpr int kList = 0xe200, kEach = 32, kCount = 32, kRoom = 12;
  static constexpr int kFree = 4;
  static constexpr size_t kMost = 500;
  using One = std::array<uint8_t, kEach + kRoom>;  // as in the list, and its whole name

  void clear() { all_.clear(), had_ = 0, latest_ = -1; }
  const std::vector<One>& all() const { return all_; }

  // `latin`: names of twelve letters (the translations) instead of six.
  static int room(bool latin) { return latin ? kRoom : 6; }
  static bool used(const uint8_t* w, int n, bool latin) { return w[kList + n * kEach + (latin ? 0 : 0x1a)] != 0; }

  // Only while walking, as all of this. With `on` there is always a free place: the last one gives it up,
  // unless it has just been written.
  void tick(uint8_t* w, bool latin, bool on) {
    if (latin) mendNames(w);
    uint32_t has = 0;
    for (int n = 0; n < kCount; ++n) if (used(w, n, latin)) has |= 1u << n;
    if (const uint32_t come = has & ~had_; had_ && come) for (int n = 0; n < kCount; ++n) if (come >> n & 1) latest_ = n;
    // Written again, or an older moment: it is not in both.
    if (has != had_) {
      all_.erase(std::remove_if(all_.begin(), all_.end(), [&](const One& o) {
        for (int n = 0; n < kCount; ++n) if ((has >> n & 1) && same(take(w, n, latin), o, latin)) return true;
        return false;
      }), all_.end());
    }
    had_ = has;
    if (on && has == ~0u) keep(w, latest_ == kCount - 1 ? kCount - 2 : kCount - 1, latin);
  }

  // One from elsewhere: to the list, which keeps some places free to write new ones, or else here.
  void add(uint8_t* w, const One& one, bool latin) {
    int free = 0;
    for (int n = 0; n < kCount; ++n) free += !used(w, n, latin);
    if (all_.size() >= kMost) return;
    all_.push_back(one);
    if (free > kFree) back(w, (int)all_.size() - 1, latin);
  }

  // From the list to here.
  bool keep(uint8_t* w, int n, bool latin) {
    if (n < 0 || n >= kCount || !used(w, n, latin) || all_.size() >= kMost) return false;
    all_.push_back(take(w, n, latin));
    std::fill_n(w + kList + n * kEach, kEach, 0);
    std::fill_n(w + wholeName(n, latin), room(latin), 0);
    had_ &= ~(1u << n);
    return true;
  }

  // And back. False when there is no place.
  bool back(uint8_t* w, int i, bool latin) {
    if (i < 0 || i >= (int)all_.size()) return false;
    for (int n = 0; n < kCount; ++n) {
      if (used(w, n, latin)) continue;
      const One& o = all_[i];
      std::copy(o.begin(), o.begin() + kEach, w + kList + n * kEach);
      std::copy_n(o.begin() + kEach, room(latin), w + wholeName(n, latin));
      all_.erase(all_.begin() + i);
      return true;
    }
    return false;
  }

  bool drop(int i) {
    if (i < 0 || i >= (int)all_.size()) return false;
    all_.erase(all_.begin() + i);
    return true;
  }

  void write(FILE* f) const { for (const One& o : all_) std::fwrite(o.data(), 1, o.size(), f); }
  void read(FILE* f) {
    for (One o; all_.size() < kMost && std::fread(o.data(), 1, o.size(), f) == o.size();) {
      // Until 1.8.9 those that came from the places 17 to 32 brought something else as their whole name.
      if (o[0] >= 0xe6 && !std::equal(o.begin(), o.begin() + 6, o.begin() + kEach))
        std::copy_n(o.begin(), 6, o.begin() + kEach), std::fill(o.begin() + kEach + 6, o.end(), 0);
      all_.push_back(o);
    }
  }

 private:
  static One take(const uint8_t* w, int n, bool latin) {
    One o{};
    std::copy_n(w + kList + n * kEach, kEach, o.begin());
    std::copy_n(w + wholeName(n, latin), room(latin), o.begin() + kEach);
    return o;
  }
  static bool same(const One& a, const One& b, bool latin) {
    const int name = latin ? 0 : 0x1a;
    return std::equal(a.begin() + name, a.begin() + name + 6, b.begin() + name) && std::equal(a.begin() + kEach, a.end(), b.begin() + kEach);
  }

  std::vector<One> all_;
  uint32_t had_ = 0;  // places of the list that were taken
  int latest_ = -1;   // the one written last
};

}  // namespace rudra
