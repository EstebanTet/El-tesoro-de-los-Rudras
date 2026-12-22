// What the game's own menu tells (things carried, what is worn, mantras), and what it knows of a
// battle and does not tell, for the bottom screen of Rudra no Hihou.
//
// $7E0800 holds how many there are of each of the 256 things, 240 for none. The translations keep
// their names at $C3:4000, 13 letters each, and at $C0:398B where in bank $F0 each description is.
// A character wears, from +$16: weapon, shield, armour, helmet and another.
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

// Letters of the translations; '.' stands for a space and '-' for a full stop in names. Empty when
// there is anything else: the Japanese ones.
const char* accent(int c) {
  switch (c) {
    case 0xba: return "¿";
    case 0xbb: return "¡";
    case 0xbc: return "á";
    case 0xbd: return "é";
    case 0xbe: return "í";
    case 0xbf: return "ó";
    case 0xc0: return "ú";
    case 0xc2: return "ñ";
    case 0xc4: return "Á";
    case 0xc5: return "É";
    case 0xc7: return "Ó";
    case 0xca: return "Ñ";
  }
  return nullptr;
}

template <typename Read>
std::string text(Read read, int size) {
  std::string out;
  for (int i = 0; i < size; ++i) {
    const int c = read(i);
    if (c >= 0xe6) out += (char)('A' + c - 0xe6);
    else if (c >= 0xcc) out += (char)('a' + c - 0xcc);
    else if (const char* a = accent(c)) out += a;
    else if (c == '.') out += ' ';
    else if (c == '-') out += '.';
    else if (c >= '0' && c <= '9') out += (char)c;
    else if (!c) break;
    else return "";
  }
  return out;
}

std::string thing(int id) { return text([id](int n) { return rom(0xc34000 + id * 13 + n); }, 13); }

// What the game says of a thing. Its sentences have other marks than the names.
std::string about(int id) {
  const uint at = 0xf00000 | rom(0xc0398b + id * 2) | rom(0xc0398c + id * 2) << 8;
  std::string out;
  for (int i = 0; i < 160; ++i) {
    const int c = rom(at + i);
    if (!c) return out;
    if (c >= 0xe6) out += (char)('A' + c - 0xe6);
    else if (c >= 0xcc) out += (char)('a' + c - 0xcc);
    else if (const char* a = accent(c)) out += a;
    else if (c >= 0x20 && c <= 0x29) out += (char)('0' + c - 0x20);
    else if (c == 0x50 || c == 0x04) out += ' ';
    else if (c == 0x19) out += '.';
    else if (c == 0x1a) out += ',';
    else if (c == 0x1b) out += '?';
    else if (c == 0x1c) out += '!';
    else if (c == 0x36) out += ':';
    else if (c == 0x39 || c == 0x3a) out += '"';
    else if (c == 0x12) {  // the name of someone
      const uint name = 0xc31608 + rom(at + ++i) * 12;
      out += text([name](int n) { return rom(name + n); }, 12);
    }
  }
  return "";  // not a sentence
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

// Lines of fields split by tabs; nothing without a party.
//   "x"                                       this version's names cannot be read
//   "o", number, how many, name, description  a thing carried
//   "q", character, place, name, description  a thing worn (place 0 to 4, as above)
//   "m", number, name, element, power, cost, on everyone (0 or 1)   a mantra written
//   "e", name, level, hit points, the most, element                 an enemy: only in battle
extern "C" void dsnes_rudra_battle(std::string& out) {
  out.clear();
  const uint8* w = cpu.wram;
  auto field = [&out](int v) { out += '\t'; out += std::to_string(v); };
  bool party = false;
  for (int i = 0; i < 4; ++i) party |= (w[0xc00 + i * 0x80] & 0x80) != 0;
  if (!party) return;
  if (rom(0xc3400d) == 0xe6 && rom(0xc3400e) == 0xde) {  // "Aspirade", the first one
    for (int id = 1; id < 256; ++id) {
      const int count = w[0x800 + id];
      if (!count || count > 99) continue;
      out += 'o';
      field(id);
      field(count);
      out += '\t' + thing(id) + '\t' + about(id) + '\n';
    }
    for (int i = 0; i < 4; ++i) {
      const uint8* c = w + 0xc00 + i * 0x80;
      if (!(c[0] & 0x80)) continue;
      for (int place = 0; place < 5; ++place) {
        const int id = c[0x16 + place];
        if (!id) continue;
        out += 'q';
        field(i);
        field(place);
        out += '\t' + thing(id) + '\t' + about(id) + '\n';
      }
    }
  } else {
    out += "x\n";
  }
  // The names of enemies are kana in the original: told by one whose name is known.
  const bool latin = rom(0xc30808 + 4 * 8) == 0xe6 + 'R' - 'A';
  for (int i = 0; i < kMantras; ++i) {
    const uint8* m = w + 0xe200 + i * 32;
    if (!m[0]) continue;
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
}
