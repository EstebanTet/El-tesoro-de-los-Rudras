// What the game knows of a battle of Rudra no Hihou and does not tell.
//
// $7E0C00 characters and $7E0E00 enemies share a record of $80 bytes:
//   +$00  bit 7: in use         +$05  level
//   +$02  kinds (3 bytes)       +$08, +$0A  hit points, and the most
//   +$40  element, one bit: 1 fire, 2 water, 4 thunder, 8 wind, 16 light, 32 dark
// The game's own sums ($C2:D241-D287): the opposite element does x1.5 (x2 a weapon), the same
// one half.
//
// $E3:0000 is the table the enemies come from, 50 bytes each; $C3:0808 their names, 8 letters.
// $7E:E200 holds the mantras written, 32 bytes each: 6 letters, +$06 element (only those that
// do harm have one), +$10 power, +$16 cost, +$19 bit 0: on everyone.
#include <algorithm>
#include <cstdint>
#include <string>

#include <sfc/sfc.hpp>

using namespace SuperFamicom;

namespace {

constexpr int kEnemies = 8, kKinds = 215, kMantras = 32;

uint8 rom(uint address) { return bus.read(address, 0); }

// Letters of the translations. Empty when there is anything else: the Japanese ones.
template <typename Read>
std::string text(Read read, int size) {
  std::string out;
  for (int i = 0; i < size; ++i) {
    const int c = read(i);
    if (c >= 0xe6) out += (char)('A' + c - 0xe6);
    else if (c >= 0xcc) out += (char)('a' + c - 0xcc);
    else if (c == '.' || c == '-' || (c >= '0' && c <= '9')) out += (char)c;
    else if (!c) break;
    else return "";
  }
  return out;
}

// Kind of an enemy, by what is copied as is from the table; -1 when it is not one.
int kindOf(const uint8* e) {
  if (!(e[0] & 0x80)) return -1;
  for (int k = 0; k < kKinds; ++k) {
    const uint at = 0xe30000 + k * 50;
    bool same = true;
    for (int i = 0; i < 4 && same; ++i) same = rom(at + i) == e[2 + i];
    for (int i = 0; i < 6 && same; ++i) same = rom(at + 0x22 + i) == e[0x3a + i];
    if (same) return k;
  }
  return -1;
}

}  // namespace

// Lines of fields split by tabs: "e", name, level, hit points, the most, element for each
// enemy; "m", number, name, element, power, cost, on everyone (0 or 1) for each mantra that
// does harm. Empty out of battle.
std::string dsnes_rudra_battle() {
  std::string out;
  const uint8* w = cpu.wram;
  auto field = [&out](int v) { out += '\t'; out += std::to_string(v); };
  // The names are kana in the original: told by one whose name is known.
  const bool latin = rom(0xc30808 + 4 * 8) == 0xe6 + 'R' - 'A';
  for (int i = 0; i < kEnemies; ++i) {
    const uint8* e = w + 0xe00 + i * 0x80;
    const int kind = kindOf(e);
    const int hp = e[8] | e[9] << 8, most = e[10] | e[11] << 8;
    if (kind < 0 || !most || hp > most) continue;
    out += "e\t";
    if (latin) out += text([&](int n) { return rom(0xc30808 + kind * 8 + n); }, 8);
    field(e[5]);
    field(hp);
    field(most);
    field(e[0x40]);
    out += '\n';
  }
  if (out.empty()) return out;
  for (int i = 0; i < kMantras; ++i) {
    const uint8* m = w + 0xe200 + i * 32;
    if (!m[0] || !m[6]) continue;
    out += 'm';
    field(i + 1);
    out += '\t';
    if (latin) out += text([m](int n) { return m[n]; }, 6);
    field(m[6]);
    field(m[0x10]);
    field(m[0x16]);
    field(m[0x19] & 1);
    out += '\n';
  }
  return out;
}
