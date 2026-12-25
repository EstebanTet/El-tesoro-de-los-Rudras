// Uses a thing of the bag from the bottom screen: the game's own menu does it, out of sight,
// and then everything goes back to the moment before but the party and the bag.
#pragma once

#include <algorithm>
#include <cstdint>
#include <functional>
#include <vector>

namespace rudra {

struct UseHost {
  std::function<bool(std::vector<uint8_t>&)> save;
  std::function<bool(const std::vector<uint8_t>&)> load;
  std::function<void(uint32_t)> run;  // a frame with these buttons, neither seen nor heard
  std::function<uint8_t*()> wram;
};

// Thing `id` on the character in the `slot`-th place (0 to 3). False: it cannot be used now, and nothing changes.
inline bool useItem(const UseHost& host, int id, int slot) {
  constexpr uint32_t kUp = 1 << 4, kDown = 1 << 5, kLeft = 1 << 6, kRight = 1 << 7, kA = 1 << 8, kB = 1 << 0, kX = 1 << 9;
  constexpr int kBag = 0x900, kBagSize = 24, kRows = 8;
  constexpr int kParty = 0xc00, kPartySize = 0x200;
  uint8_t* w = host.wram();
  const uint8_t* place = std::find(w + kBag, w + kBag + kBagSize, (uint8_t)id);
  const int count = w[0x800 + id];
  if (id <= 0 || id > 255 || place == w + kBag + kBagSize || !count || count > 99) return false;
  const int at = (int)(place - w - kBag);
  if (slot < 0 || slot > 3 || !(w[kParty + slot * 0x80] & 0x80)) return false;
  int who = 0;  // in the menu there are no gaps
  for (int i = 0; i < slot; ++i) who += w[kParty + i * 0x80] >> 7;
  std::vector<uint8_t> before;
  if (!host.save(before)) return false;
  const std::vector<uint8_t> party(w + kParty, w + kParty + kPartySize);

  auto frames = [&](uint32_t buttons, int n) { while (n-- > 0) host.run(buttons); };
  auto tap = [&](uint32_t button, int wait) { frames(button, 4); frames(0, wait); };
  // Follows the cursor; false when it does not go.
  auto go = [&](int where, int wanted, uint32_t less, uint32_t more) {
    for (int i = 0; i < 24; ++i) {
      const int now = host.wram()[where];
      if (now == wanted) return true;
      tap(now < wanted ? more : less, 8);
    }
    return false;
  };
  auto spent = [&] { return host.wram()[0x800 + id] != count; };

  frames(0, 24);  // a step being taken ends first: until then there is no menu
  tap(kX, 56);                      // the menu
  if (!go(0xbbd, 0, kUp, kDown)) { host.load(before); return false; }
  tap(kA, 40);                      // things
  bool ok = go(0xbbe, at / kRows, kLeft, kRight) && go(0xbbd, at % kRows, kUp, kDown);
  if (ok) {
    tap(kA, 16);                    // this one,
    tap(kA, 24);                    // to be used
    if (!spent()) {
      for (int i = 0; i < who; ++i) tap(kDown, 8);  // another cursor, on the first one
      tap(kA, 0);
      for (int i = 0; i < 60 && !spent(); ++i) host.run(0);
    }
    if (spent()) {
      frames(0, 30);                // the points go up little by little
      // The last one: the game takes it out of the bag on leaving the menu.
      for (int i = 0; i < 3 && !(host.wram()[0x800 + id] & 0x7f); ++i) tap(kB, 40);
    }
  }
  w = host.wram();
  const std::vector<uint8_t> after(w + kParty, w + kParty + kPartySize);
  const std::vector<uint8_t> bag(w + 0x800, w + kBag + kBagSize);
  ok = ok && spent() && !std::equal(after.begin() + slot * 0x80, after.begin() + (slot + 1) * 0x80, party.begin() + slot * 0x80);
  if (!host.load(before)) return false;
  if (!ok) return false;
  w = host.wram();
  std::copy(after.begin(), after.end(), w + kParty);
  std::copy(bag.begin(), bag.end(), w + 0x800);
  return true;
}

}  // namespace rudra
