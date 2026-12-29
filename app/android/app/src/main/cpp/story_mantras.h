// The mantras of the other stories. A saved game holds the four, each with a list of its own, and one that begins
// has only the few of its character: from the bottom screen, those already learned can be brought to it.
//
// The saved game as the game has it in memory, at $7E:F000: the stories from $F282 on, $274 each. In a story, +$118
// is $FF until it is begun, and the names of its mantras are at +$1B4: 32 of six letters or, in the translations, 16 of
// twelve and the other 16 from $FCF0 on, $C0 for each story. The one being played is written there when it is saved.
#pragma once

#include <algorithm>
#include <array>
#include <cstdint>
#include <cstdio>
#include <vector>

#include "mantra_names.h"
#include "mantra_reserve.h"
#include "use_item.h"

namespace rudra {

using MantraName = std::array<uint8_t, MantraReserve::kRoom>;

struct StoryMantras {
  static constexpr int kStories = 4, kNow = 0xa25, kFirst = 0xf282, kEach = 0x274, kBegun = 0x118, kNames = 0x1b4, kRest = 0xfcf0, kRestEach = 0xc0;

  static int now(const uint8_t* w) { return w[kNow] & 3; }
  static uint8_t begun(const uint8_t* w, int story) { return w[kFirst + story * kEach + kBegun]; }
  // The last one is all zeros until it is saved for the first time.
  static bool played(const uint8_t* w, int story) { const uint8_t b = begun(w, story); return b && b != 0xff; }

  // The names of a story, as it was saved.
  static std::vector<MantraName> of(const uint8_t* w, int story, bool latin) {
    std::vector<MantraName> out;
    const int room = MantraReserve::room(latin);
    for (int n = 0; n < 32; ++n) {
      const uint8_t* at = w + (latin && n >= 16 ? kRest + story * kRestEach + (n - 16) * room : kFirst + story * kEach + kNames + n * room);
      const int size = (int)(std::find(at, at + room, 0) - at);
      if (!size || (latin && std::any_of(at, at + size, [](uint8_t c) { return c < 0xe6; }))) continue;
      MantraName name{};
      std::copy_n(at, size, name.begin());
      out.push_back(name);
    }
    return out;
  }

  // Those of the other stories that are neither in the list nor in the reserve.
  static std::vector<MantraName> others(const uint8_t* w, const MantraReserve& reserve, bool latin) {
    std::vector<MantraName> have, out;
    const int room = MantraReserve::room(latin);
    auto add = [&](const uint8_t* at) { std::copy_n(at, room, have.emplace_back(MantraName{}).begin()); };
    for (int n = 0; n < MantraReserve::kCount; ++n) if (MantraReserve::used(w, n, latin)) add(w + wholeName(n, latin));
    for (const auto& one : reserve.all()) add(one.data() + MantraReserve::kEach);
    for (int story = 0; story < kStories; ++story) {
      if (story == now(w) || !played(w, story)) continue;
      for (const MantraName& name : of(w, story, latin)) {
        if (std::find(have.begin(), have.end(), name) != have.end()) continue;
        have.push_back(name);
        out.push_back(name);
      }
    }
    return out;
  }

  // Until 1.9.4 the names of what was said in the battles fell on the room of a story ($7E:FF00, see kMantraNames),
  // and it began with scraps of them. Before a story begins there is nothing there.
  static void clean(uint8_t* w) {
    for (int story = 0; story < kStories; ++story) {
      if (begun(w, story) == 0xff) std::fill_n(w + kRest + story * kRestEach, kRestEach, 0);
    }
  }

  // The game itself makes them out of their names, as when it loads a story: `make` runs that over the list.
  template <typename Make>
  static std::vector<MantraReserve::One> made(const UseHost& host, const std::vector<MantraName>& names, bool latin, Make make) {
    constexpr int kList = MantraReserve::kList, kOne = MantraReserve::kEach;
    std::vector<MantraReserve::One> out;
    std::vector<uint8_t> before;
    if (!host.save(before)) return out;
    const int room = MantraReserve::room(latin), first = latin ? 0 : 0x1a;
    for (size_t from = 0; from < names.size(); from += 32) {
      if (!host.load(before)) return {};
      uint8_t* w = host.wram();
      for (int n = 0; n < 32; ++n) {
        const MantraName name = from + n < names.size() ? names[from + n] : MantraName{};
        std::copy_n(name.begin(), room, w + wholeName(n, latin));
      }
      if (!make()) break;
      w = host.wram();
      for (int n = 0; n < 32 && from + n < names.size(); ++n) {
        const MantraName& name = names[from + n];
        if (!std::equal(name.begin(), name.begin() + 6, w + kList + n * kOne + first)) continue;
        MantraReserve::One one{};
        std::copy_n(w + kList + n * kOne, kOne, one.begin());
        std::copy_n(name.begin(), room, one.begin() + kOne);
        out.push_back(one);
      }
    }
    if (!host.load(before)) return {};
    return out;
  }
};

// In which stories of a saved game the player has already answered.
class StoryAnswers {
 public:
  void clear() { all_ = 0; }
  bool has(int story) const { return all_ >> story & 1; }
  void add(int story) { all_ |= (uint8_t)(1 << story); }
  void write(FILE* f) const { std::fputc(all_, f); }
  void read(FILE* f) { const int c = std::fgetc(f); all_ = c < 0 ? 0 : (uint8_t)c; }

 private:
  uint8_t all_ = 0;
};

}  // namespace rudra
