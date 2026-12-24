// What each thing to wear does and who can wear it, from the game's own tables.
//
// Weapons at $DC:6B97, 18 bytes each; the rest at $DC:5EF9, 14 each. Checked with the game's menu
// thing by thing: see docs/NOTAS.md. A character's kinds are the 16 bits at +$02.
#pragma once

#include <algorithm>
#include <cstdint>

namespace rudra {

constexpr int kLastWeapon = 104, kFirstWorn = 144, kFirstUsed = 232;

struct Gear {
  int place = -1;  // 0 weapon, 1 shield, 2 armour, 3 helmet, 4 another; -1 it is not worn
  int kinds = 0, attack = 0, defence = 0, magic = 0, up = 0, down = 0, from = 0;
  bool both = false;  // a weapon for both hands: not with a shield
};

// What the game's menu shows.
struct GearSums { int attack, strength, agility, speed, spirit, defence, magic; };

template <typename Rom>
Gear gearOf(Rom rom, int id) {
  Gear g;
  if (id >= 1 && id <= kLastWeapon) {
    const uint32_t at = 0xdc6b97 + id * 18;
    g.place = 0;
    g.kinds = rom(at) | rom(at + 1) << 8, g.both = rom(at - 1) & 0x40;
    g.up = rom(at + 10), g.down = rom(at + 11), g.attack = rom(at + 12), g.from = rom(at + 14);
  } else if (id >= kFirstWorn && id < kFirstUsed) {
    const uint32_t at = 0xdc5ef9 + id * 14;
    switch (rom(at - 1)) {
      case 0x40: g.place = 1; break;
      case 0x20: g.place = 2; break;
      case 0x10: g.place = 3; break;
      case 0x08: g.place = 4; break;
      default: return g;
    }
    g.kinds = rom(at) | rom(at + 1) << 8;
    g.up = rom(at + 7), g.down = rom(at + 8), g.defence = rom(at + 10), g.magic = rom(at + 11);
  }
  return g;
}

inline bool wears(const uint8_t* person, const Gear& g) {
  return g.place >= 0 && (g.kinds & (person[2] | person[3] << 8));
}

// What the character would have wearing these five.
template <typename Rom>
GearSums gearSums(Rom rom, const uint8_t* person, const uint8_t* worn) {
  int own[4], attack = -1, from = 0, defence = 0, magic = 0;
  for (int k = 0; k < 4; ++k) own[k] = person[0x10 + k];
  for (int i = 0; i < 5; ++i) {
    const Gear g = gearOf(rom, worn[i]);
    if (g.place < 0) continue;
    if (g.place == 0) attack = g.attack, from = g.from;
    defence += g.defence, magic += g.magic;
    // The low bits say which, and the two high ones how much.
    for (int k = 0; k < 4; ++k) {
      if (g.up >> k & 1) own[k] += 1 << (g.up >> 6);
      if (g.down >> k & 1) own[k] -= 1 << (g.down >> 6);
    }
  }
  for (int& v : own) v = std::max(0, std::min(255, v));
  const int strength = own[0], spirit = own[3];
  // With bare hands, 3 and the strength.
  attack = attack < 0 ? 3 + strength : attack + (from == 0x47 ? 2 * strength : from == 0x33 ? spirit : strength);
  return {attack, strength, own[1], own[2], spirit, defence + (strength + own[2]) / 4, magic + spirit / 2};
}

}  // namespace rudra
