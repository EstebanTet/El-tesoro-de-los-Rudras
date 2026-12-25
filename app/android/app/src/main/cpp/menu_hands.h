// Does things in the game's own menu, out of sight, for the bottom screen, and then goes back to the
// moment before with only the party and the bag changed: wears and takes off, and casts a mantra.
//
// The menu: $7E:0BBD is the line, $7E:0BBE the page, $7E:0BC8 the screen (1 mantras, 3 what is worn)
// and $7E:0BB9 the character chosen. The things to wear are at $7E:1000, two bytes each: the number and how many.
// To take off is alone in the page before the first ($FF); a weapon can only be changed.
#pragma once

#include <algorithm>
#include <cstdint>
#include <vector>

#include "use_item.h"

namespace rudra {

class MenuHands {
 public:
  explicit MenuHands(const UseHost& host) : host_(host) {}

  // `what` does it and says whether it went well. False: nothing changes.
  template <typename What>
  bool run(int line, int slot, int screen, What what) {
    uint8_t* w = host_.wram();
    if (slot < 0 || slot > 3 || !(w[kParty + slot * 0x80] & 0x80)) return false;
    std::vector<uint8_t> before;
    if (!host_.save(before)) return false;
    for (int i = 0; i < 24; ++i) host_.run(0);  // a step being taken ends first: until then there is no menu
    tap(kX, 56);
    bool ok = go(kRow, line, kUp, kDown);
    if (ok) {
      tap(kA, 48);
      person(0, slot, 48);
      ok = at(kScreen) == screen && at(kWho) == slot && what();
    }
    w = host_.wram();
    const std::vector<uint8_t> party(w + kParty, w + kParty + kPartySize), bag(w + kBag, w + kBag + kBagSize);
    if (!host_.load(before) || !ok) return false;
    w = host_.wram();
    std::copy(party.begin(), party.end(), w + kParty);
    std::copy(bag.begin(), bag.end(), w + kBag);
    return true;
  }

  int at(int where) const { return host_.wram()[where]; }
  void tap(uint32_t button, int wait) {
    for (int i = 0; i < 4; ++i) host_.run(button);
    rest(wait);
  }
  void rest(int frames) { while (frames-- > 0) host_.run(0); }

  // Chooses someone with the hand, that is on another; there are no gaps.
  void person(int from, int to, int wait) {
    for (int i = std::min(from, to); i < std::max(from, to); ++i)
      if (at(kParty + i * 0x80) & 0x80) tap(from < to ? kDown : kUp, 12);
    tap(kA, wait);
  }
  // The line `n` of a list in pages of 8.
  bool line(int n) {
    return go(kPage, n / 8, kLeft, kRight) && go(kRow, n % 8, kUp, kDown);
  }
  // Follows the cursor; false when it does not go.
  bool go(int where, int wanted, uint32_t less, uint32_t more) {
    for (int i = 0; i < 40; ++i) {
      if (at(where) == wanted) return true;
      tap(at(where) < wanted ? more : less, 10);
    }
    return false;
  }

  static constexpr uint32_t kB = 1 << 0, kUp = 1 << 4, kDown = 1 << 5, kLeft = 1 << 6, kRight = 1 << 7, kA = 1 << 8, kX = 1 << 9;
  static constexpr int kParty = 0xc00, kPartySize = 0x200, kBag = 0x800, kBagSize = 0x118;
  static constexpr int kRow = 0xbbd, kPage = 0xbbe, kScreen = 0xbc8, kWho = 0xbb9;

 private:
  const UseHost& host_;
};

// Thing `id` on the character, in one of the five places (from +$16); 0 to take off what is there.
inline bool wear(const UseHost& host, int slot, int place, int id) {
  if (place < 0 || place > 4 || id < 0 || id > 255 || slot < 0 || slot > 3) return false;
  const int worn = MenuHands::kParty + slot * 0x80 + 0x16 + place;
  if (host.wram()[worn] == id || (!id && !place)) return false;
  MenuHands m(host);
  return m.run(3, slot, 3, [&] {
    if (!m.go(MenuHands::kRow, place, MenuHands::kUp, MenuHands::kDown)) return false;
    m.tap(MenuHands::kA, 48);
    if (!id) {
      if (!m.go(MenuHands::kPage, 0xff, MenuHands::kLeft, MenuHands::kLeft)) return false;
    } else {
      auto many = [&](int n) { return m.at(0x1001 + n * 2); };
      int n = 0;
      while (n < 256 && many(n) && many(n) <= 99 && m.at(0x1000 + n * 2) != id) ++n;
      if (n == 256 || !many(n) || many(n) > 99 || !m.line(n)) return false;
    }
    m.tap(MenuHands::kA, 48);
    if (m.at(worn) != id) return false;
    // The game puts the bag in order on leaving the menu.
    for (int i = 0; i < 3; ++i) m.tap(MenuHands::kB, 40);
    return true;
  });
}

// Whether a mantra can be cast out of a battle, as the menu tells it: those it writes in grey cannot.
inline bool castable(const uint8_t* mantra) {
  switch (mantra[0x17] & 0x3f) {
    case 0x13: case 0x1b: case 0x1e: case 0x1f: case 0x22: case 0x23: case 0x24: case 0x25: case 0x26: return true;
  }
  return false;
}

// The mantra of line `n`, said by a character for another, or for everyone if it is one of those.
inline bool cast(const UseHost& host, int n, int by, int on) {
  if (n < 0 || n > 31 || by < 0 || by > 3 || on < 0 || on > 3) return false;
  const uint8_t* mantra = host.wram() + 0xe200 + n * 32;
  const int points = MenuHands::kParty + by * 0x80 + 0x0c, before = host.wram()[points];
  if (!castable(mantra) || before < mantra[0x16] || !(host.wram()[MenuHands::kParty + on * 0x80] & 0x80)) return false;
  const bool everyone = mantra[0x19] & 1;
  MenuHands m(host);
  return m.run(1, by, 1, [&] {
    if (!m.line(n)) return false;
    m.tap(MenuHands::kA, 30);
    m.person(by, everyone ? by : on, 0);  // the hand starts on the one who says it
    for (int i = 0; i < 60 && m.at(points) == before; ++i) m.rest(1);
    if (m.at(points) == before) return false;
    m.rest(90);  // the points go up little by little
    return true;
  });
}

}  // namespace rudra
