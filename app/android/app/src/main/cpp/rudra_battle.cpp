// What the game's own menu tells (things carried, what is worn, mantras), and what it knows of a
// battle and does not tell, for the bottom screen of Rudra no Hihou.
//
// $7E0800 holds how many there are of each of the 256 things, 240 for none. Their names are at
// $C3:0000, 8 kana each; the Spanish version keeps its own at $C3:4000, 13 letters each. At
// $C0:398B is where in bank $F0 each description is (with kanji in the original: not read).
// A character wears, from +$16: weapon, shield, armour, helmet and another.
//
// $7E0C00 characters and $7E0E00 enemies share a record of $80 bytes:
//   +$00  bit 7: in use         +$05  level
//   +$02  kinds (3 bytes)       +$08, +$0A  hit points, and the most
//   +$01  low 5 bits: class, its name at $C3:2EE0, 12 letters each
//   +$39  who it is: name at $C3:1608, 12 letters each. The first four are the player's to change
//         and are read from RAM: from $7E:09B4, 6 letters each, or $7E:FCD0, 8, in the Spanish one
//   +$40  element, one bit: 1 fire, 2 water, 4 thunder, 8 wind, 16 light, 32 dark
// The game's own sums ($C2:D241-D287): the opposite element does x1.5 (x2 a weapon), the same
// one half.
//
// $E3:0000 is the table the enemies come from, 255 of 50 bytes each; $C3:0808 their names, 8 letters. The
// translations show others, of 12 letters, at $C3:700C.
// $7E:E200 holds the mantras written, 32 bytes each: 6 letters (at +$1A in the original), +$06 element (only those that
// do harm have one), +$10 power, +$16 cost, +$18 what it does, +$19 bit 0: on everyone.
// $DC:BE97 turns what it does into a sentence, whose place in bank $F0 is in $C0:72F4.
//
// $7E:092F goes up as time passes; $E2:E700 turns it into the days the menu tells.
#include <algorithm>
#include <cstdint>
#include <string>

#include "battle_hands.h"
#include "faces.h"
#include "fighter_art.h"
#include "gear.h"
#include "mantra_names.h"
#include "menu_hands.h"
#include "rudra_text.h"

#include <sfc/sfc.hpp>

using namespace SuperFamicom;

namespace {

constexpr int kEnemies = 8, kKinds = 255, kMantras = 32, kPeople = 17;

uint8 rom(uint address) { return bus.read(address, 0); }

using rudra::accent;

// Letters of the translations; $2E stands for a space and $2D for a full stop in names. Empty when
// there is anything else: the Japanese ones.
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
    else if (c >= 0x20 && c <= 0x29) out += (char)('0' + c - 0x20);
    else if (c == 0x35) out += '\'';
    else if (c == 0x38) out += '-';
    else if (c == 0x7a) out += '.';
    else if (!c) break;
    else return "";
  }
  return out;
}

// The original's letters, one after another from $2A.
template <typename Read>
std::string kana(Read read, int size) {
  static const std::string kLetters =
      "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをん"
      "がぎぐげござじずぜぞだぢづでどばびぶべぼぱぴぷぺぽぁぃぅぇぉっゃゅょー"
      "アイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワヲン"
      "ガギグゲゴザジズゼゾダヂヅデドバビブベボパピプペポァィゥェォッャュョヴ";
  std::string out;
  for (int i = 0; i < size; ++i) {
    const int c = read(i);
    if (!c) break;
    if (c >= 0xe6) out += (char)('A' + c - 0xe6);
    else if (c >= 0x2a && (c - 0x2a) * 3 < (int)kLetters.size()) out += kLetters.substr((c - 0x2a) * 3, 3);
    else if (c >= 0x20 && c <= 0x29) out += (char)('0' + c - 0x20);
    else return "";
  }
  return out;
}

enum class Letters { kUnknown, kLatin, kKana };

template <typename Read>
std::string name(Letters letters, Read read, int size) {
  if (letters == Letters::kLatin) return text(read, size);
  return letters == Letters::kKana ? kana(read, size) : "";
}

// Told by a name that is known: Randigel, the fifth enemy.
Letters lettersOfNames() {
  const int c = rom(0xc30808 + 4 * 8);
  return c == 0xe6 + 'R' - 'A' ? Letters::kLatin : c == 0xa1 ? Letters::kKana : Letters::kUnknown;
}

// Aspirade, the first thing.
Letters lettersOfThings() {
  if (rom(0xc3400d) == 0xe6 && rom(0xc3400e) == 0xde) return Letters::kLatin;
  return rom(0xc30008) == 0x7b && rom(0xc30009) == 0x87 ? Letters::kKana : Letters::kUnknown;
}

// The hunter, the first class, starts with C in the Spanish version (Cazador) and H in the English.
bool spanish() { return lettersOfThings() == Letters::kLatin && rom(0xc32ee0) == 0xe6 + 'C' - 'A'; }

std::string thing(Letters letters, int id) {
  const bool latin = letters == Letters::kLatin;
  const int size = latin ? 13 : 8;
  const uint at = (latin ? 0xc34000 : 0xc30000) + id * size;
  return name(letters, [at](int n) { return rom(at + n); }, size);
}

std::string person(Letters letters, const uint8* w, int who) {
  if (who >= kPeople) return "";
  // The game's own code tells where the names given by the player are, and how long.
  if (who < 4 && rom(0xc02680) == 0x69 && rom(0xc02685) == 0xa9) {
    const int size = rom(0xc02686) + 1;
    const uint8* given = w + (rom(0xc02681) | rom(0xc02682) << 8) + who * size;
    if (size <= 8 && given[0]) return name(letters, [given](int n) { return given[n]; }, size);
  }
  return name(letters, [who](int n) { return rom(0xc31608 + who * 12 + n); }, 12);
}

// A sentence of the translations, told by its place in a list. They have other marks than names.
std::string sentence(uint list, int id) {
  const uint at = 0xf00000 | rom(list + id * 2) | rom(list + 1 + id * 2) << 8;
  std::string out;
  for (int i = 0; i < 160; ++i) {
    const int c = rom(at + i);
    if (!c) return out;
    if (c == 0x04) out += ' ';
    else if (c == 0x12) {  // the name of someone
      const uint name = 0xc31608 + rom(at + ++i) * 12;
      out += text([name](int n) { return rom(name + n); }, 12);
    } else {
      out += rudra::letter(c);
    }
  }
  return "";  // not a sentence
}

std::string about(Letters letters, int id) {
  return letters == Letters::kLatin ? sentence(0xc0398b, id) : "";
}

// What a mantra or a thing is about, to give the same colour to those alike: an element as above, or
enum Tone { kCure = 64, kEarth = 128, kHelp = 256, kHarm = 512, kVoid = 1024 };

// A mantra: by its element, or by the sentence that tells what it does. The same in every version.
int toneOfMantra(int element, int sentence) {
  if (element & 63) return element & 63;
  switch (sentence) {
    case 21: case 24: case 25: case 26: case 36: case 46: return kCure;
    case 8: return kEarth;
    case 9: case 10: case 11: case 12: case 17: case 27: case 28: case 30: case 31: case 37: case 38: case 39:
    case 40: case 41: case 42: case 43: case 57: return kHelp;
    case 13: case 14: case 15: case 16: case 19: case 20: case 23: case 34: case 35: case 63: return kHarm;
    case 1: case 22: case 32: case 33: case 45: return kVoid;
    default: return 0;
  }
}

// How strong a mantra is, in half stars from 1 to 10, and at what: 1 harm, 2 cure, 3 help, 4 hinder; 0 for those
// that just work or do not. +$14 tells which of the game's sums it goes through. Harm has six grades in the game:
// 10, 20, 35, 55, 80 and 110; what cures or changes someone goes up to about 60. Some have none of their own,
// and still do a little: half a star.
void strengthOf(const uint8* m, int sentence, int& at, int& halves) {
  const int power = m[0x10], sum = m[0x14] & 15;
  at = sum == 6 && sentence >= 1 && sentence <= 8 ? 1 : sum == 5 ? 2 : sum != 3 ? 0 : toneOfMantra(m[6], sentence) == kHarm ? 4 : 3;
  const int most = at == 1 ? 110 : 60;
  halves = !at ? 0 : std::max(1, std::min(10, (power * 10 + most / 2) / most));
}

// A thing: weapons have their element at $DC:6B9C, one every 18 bytes; those that are used are few.
int toneOfThing(int id) {
  if (id <= 104) return rom(0xdc6b9c + id * 18) & 63;
  if ((id >= 232 && id <= 235) || (id >= 241 && id <= 248) || id == 114) return kCure;
  return id == 236 ? kHelp : 0;
}

// Kind of an enemy, by what is copied as is from the table; -1 when it is not one.
int kindOf(const uint8* e) {
  if (!(e[0] & 0x80)) return -1;
  // Some have the same record: first the two of this battle's formation.
  for (int n = -2; n < kKinds; ++n) {
    const int k = n < 0 ? cpu.wram[0xa5a + n] : n;
    if (k >= kKinds) continue;
    const uint at = 0xe30000 + k * 50;
    bool same = true;
    for (int i = 0; i < 4 && same; ++i) same = rom(at + i) == e[2 + i];
    for (int i = 0; i < 6 && same; ++i) same = rom(at + 0x22 + i) == e[0x3a + i];
    if (same) return k;
  }
  return -1;
}

}  // namespace

// A character in the party. The console starts with noise in its memory, and no character has
// those numbers: the same rule is in rudra_panel.dart.
static bool member(const uint8* c) {
  const int hp = c[8] | c[9] << 8, most = c[10] | c[11] << 8;
  return (c[0] & 0x80) && c[5] >= 1 && c[5] <= 99 && most >= 1 && most <= 9999 && hp <= most;
}

extern "C" bool dsnes_rudra_spanish() { return spanish(); }

// Whether there is a game going on, and not the introduction.
extern "C" bool dsnes_rudra_party() {
  for (int i = 0; i < 4; ++i) if (member(cpu.wram + 0xc00 + i * 0x80)) return true;
  return false;
}

extern "C" int dsnes_rudra_members() {
  int n = 0;
  for (int i = 0; i < 4; ++i) n += member(cpu.wram + 0xc00 + i * 0x80);
  return n;
}

// Whose story it is: Sion, Dune, Surlent and Riza are the first four people of the game. 4 with several of
// them together, or the first of the party when there is none.
extern "C" int dsnes_rudra_story(int* day, int who[4], int level[4]) {
  int story = -1, first = -1;
  *day = rom(0xe2e700 + cpu.wram[0x92f]);
  for (int i = 0; i < 4; ++i) {
    const uint8* c = cpu.wram + 0xc00 + i * 0x80;
    who[i] = member(c) ? rudra::nameOf(c[1] & 0x1f, c[0x39]) : -1;
    level[i] = c[5];
    if (who[i] < 0) continue;
    if (first < 0) first = who[i];
    if (who[i] < 4) story = story < 0 ? who[i] : 4;
  }
  return story < 0 ? first : story;
}

extern "C" void dsnes_person_name(int who, std::string& out) { out = person(lettersOfNames(), cpu.wram, who); }

// Whether there is an enemy standing.
extern "C" bool dsnes_rudra_fighting() {
  for (int i = 0; i < kEnemies; ++i) {
    const uint8* e = cpu.wram + 0xe00 + i * 0x80;
    const int hp = e[8] | e[9] << 8, most = e[10] | e[11] << 8;
    if ((e[0] & 0x80) && hp && hp <= most && kindOf(e) >= 0) return true;
  }
  return false;
}

// The enemy standing in a place of the battle, 0 to 7: its kind, or -1, and its element.
extern "C" int dsnes_rudra_enemy(int i, int* element) {
  const uint8* e = cpu.wram + 0xe00 + i * 0x80;
  const int hp = e[8] | e[9] << 8, most = e[10] | e[11] << 8;
  *element = e[0x40];
  return (e[0] & 0x80) && hp && hp <= most ? kindOf(e) : -1;
}

// What it is: a mark each for beasts, plants... that some weapons look for. The low byte is the third of its record.
extern "C" int dsnes_enemy_type(int kind) {
  const int at = 0xe30000 + kind * 50;
  return rom(at) << 16 | rom(at + 1) << 8 | rom(at + 2);
}

// As the game shows it.
extern "C" void dsnes_enemy_name(int kind, std::string& out) {
  const bool whole = lettersOfNames() == Letters::kLatin && rom(0xc3700c + 4 * 12) == 0xe6 + 'R' - 'A';  // Randigel again
  out = whole ? text([kind](int n) { return rom(0xc3700c + kind * 12 + n); }, 12)
              : name(lettersOfNames(), [kind](int n) { return rom(0xc30808 + kind * 8 + n); }, 8);
}

// The drawing of the enemy in a place, now (fighter_art.h). False when it has none.
extern "C" bool dsnes_fighter_art(int who, rudra::FighterArt& art) {
  // The four of the party, and then the enemies.
  if (who < 0 || who >= 4 + kEnemies || !(cpu.wram[0xc00 + who * 0x80] & 0x80)) return false;
  const auto& obj = ppufast.io.obj;
  art = rudra::fighterArt(cpu.wram, who, [&obj](int n) {
    const uint at = obj.tiledataAddress + (n & 0x100 ? (1 + obj.nameselect) << 12 : 0) + ((n & 0xff) << 4);
    return reinterpret_cast<const uint8*>(&ppufast.vram[at & 0x7ff0]);
  }, [](int c) { return (int)ppufast.cgram[c]; });
  return art.w > 0;
}

// A mantra as the game has it, and its whole name: see "m" below.
extern "C" void dsnes_mantra_line(const uint8_t* m, const uint8_t* whole, int number, char what, std::string& out) {
  const Letters names = lettersOfNames(), things = lettersOfThings();
  const uint8* called = m + (names == Letters::kKana ? 0x1a : 0);
  auto field = [&out](int v) { out += '\t'; out += std::to_string(v); };
  out += what;
  field(number);
  out += '\t';
  // The list has room for six letters. The translations write up to twelve, and keep them whole apart.
  const bool long_ = names == Letters::kLatin && std::equal(called, called + 6, whole);
  out += name(names, [&](int n) { return (long_ ? whole : called)[n]; }, long_ ? 12 : 6);
  field(m[6]);
  field(m[0x10]);
  field(m[0x16]);
  field(m[0x19] & 1);
  const int does = rom(0xdcbe97 + m[0x18]);
  out += '\t';
  if (things == Letters::kLatin && does) out += sentence(0xc072f4, does);
  field(toneOfMantra(m[6], does));
  field(rudra::castable(m));
  int at, halves;
  strengthOf(m, does, at, halves);
  field(at);
  field(halves);
  out += '\n';
}

// Lines of fields split by tabs; nothing without a party.
//   "x"                                       this version's names cannot be read
//   "o", number, how many, name, description, tone    a thing carried
//   "q", character, place, name, description, number  a thing worn (place 0 to 4, as above)
//   "d", days                                 those the menu says have passed
//   "c", character, name, class               one of the party
//   "m", number, name, element, power, cost, on everyone (0 or 1), what it does, tone, out of battles too (0 or 1), at what and how strong (strengthOf)   a mantra written
//   "z", the same                             one put aside (mantra_reserve.h)
//   "s", character, attack, strength, agility, speed, spirit, defence, magic defence   with what is worn
//   "g", character, place, number, 1 if not with the other hand's, and those seven   a thing carried that can be worn, or 0: without what is there
//   "b", place, number                        a thing where the battle lists it, from 0
//   "e", name, level, hit points, the most, element, place          an enemy: only in battle
//   "k", phase, character, row, page          the battle asks for something (battle_hands.h)
extern "C" void dsnes_rudra_battle(std::string& out) {
  out.clear();
  const uint8* w = cpu.wram;
  auto field = [&out](int v) { out += '\t'; out += std::to_string(v); };
  if (!dsnes_rudra_party()) return;
  const Letters names = lettersOfNames(), things = lettersOfThings();
  out += 'd';
  field(rom(0xe2e700 + w[0x92f]));
  out += '\n';
  if (things == Letters::kUnknown) out += "x\n";
  for (int id = 1; id < 256 && things != Letters::kUnknown; ++id) {
    const int count = w[0x800 + id];
    if (!count || count > 99) continue;
    out += 'o';
    field(id);
    field(count);
    out += '\t' + thing(things, id) + '\t' + about(things, id);
    field(toneOfThing(id));
    out += '\n';
  }
  for (int i = 0; i < 4; ++i) {
    const uint8* c = w + 0xc00 + i * 0x80;
    if (!member(c)) continue;
    const int kind = c[1] & 0x1f;
    out += 'c';
    field(i);
    out += '\t' + person(names, w, rudra::nameOf(kind, c[0x39])) + '\t';
    if (kind < kPeople) out += name(names, [kind](int n) { return rom(0xc32ee0 + kind * 12 + n); }, 12);
    field(rudra::faceOf(kind));
    out += '\n';
    for (int place = 0; place < 5 && things != Letters::kUnknown; ++place) {
      const int id = c[0x16 + place];
      if (!id) continue;
      out += 'q';
      field(i);
      field(place);
      out += '\t' + thing(things, id) + '\t' + about(things, id);
      field(id);
      out += '\n';
    }
    auto sums = [&](const uint8* worn) {
      const rudra::GearSums n = rudra::gearSums(rom, c, worn);
      for (int v : {n.attack, n.strength, n.agility, n.speed, n.spirit, n.defence, n.magic}) field(v);
      out += '\n';
    };
    out += 's';
    field(i);
    sums(c + 0x16);
    auto with = [&](int place, int id) {
      uint8 worn[5];
      std::copy(c + 0x16, c + 0x1b, worn);
      worn[place] = id;
      out += 'g';
      for (int v : {i, place, id, (int)(worn[1] && rudra::gearOf(rom, worn[0]).both)}) field(v);
      sums(worn);
    };
    for (int place = 0; place < 5; ++place) if (c[0x16 + place]) with(place, 0);
    for (int id = 1; id < rudra::kFirstUsed; ++id) {
      const int count = w[0x800 + id];
      const rudra::Gear g = rudra::gearOf(rom, id);
      if (count && count <= 99 && rudra::wears(c, g)) with(g.place, id);
    }
  }
  for (int i = 0; i < kMantras; ++i) {
    const uint8* m = w + 0xe200 + i * 32;
    if (m[names == Letters::kKana ? 0x1a : 0]) dsnes_mantra_line(m, w + rudra::wholeName(i, true), i + 1, 'm', out);
  }
  for (int i = 0; i < kEnemies; ++i) {
    const uint8* e = w + 0xe00 + i * 0x80;
    const int kind = kindOf(e);
    const int hp = e[8] | e[9] << 8, most = e[10] | e[11] << 8;
    if (kind < 0 || !most || hp > most) continue;
    std::string called;
    dsnes_enemy_name(kind, called);
    out += "e\t" + called;
    field(e[5]);
    field(hp);
    field(most);
    field(e[0x40]);
    field(i);
    out += '\n';
  }
  for (int i = 0; i < 24; ++i) {
    if (!w[0x900 + i]) continue;
    out += 'b';
    field(i);
    field(w[0x900 + i]);
    out += '\n';
  }
  const rudra::BattleMoment now = rudra::battleMoment(w, dsnes_rudra_fighting(), dsnes_rudra_members());
  if (!now.phase) return;
  out += 'k';
  for (int v : {now.phase, now.who, now.row, now.page}) field(v);
  out += '\n';
}

// Names of places: 128, on entering them one is written at $7E:0B98 as it is in the list.
namespace {
struct Places { uint at; int size; };
Places places() { return lettersOfThings() == Letters::kLatin ? Places{0xc36000, 24} : Places{0xc31008, 12}; }
}  // namespace

// The name written there now, or -1.
extern "C" int dsnes_place_shown() {
  const uint8* now = cpu.wram + 0xb98;
  const Places p = places();
  if (!now[0]) return -1;
  for (int k = 1; k < 128; ++k) {
    for (int i = 0; i < p.size; ++i) {
      const int c = rom(p.at + k * p.size + i);
      if (c != now[i]) break;
      if (!c || i == p.size - 1) return k;
    }
  }
  return -1;
}

extern "C" void dsnes_place_name(int k, std::string& out) {
  out.clear();
  if (k <= 0 || k >= 128) return;
  const Places p = places();
  for (int i = 0; i < p.size; ++i) {
    const int c = rom(p.at + k * p.size + i);
    if (!c) return;
    if (p.size == 12) {  // the original's: only the ones without drawings of whole words
      out = kana([&p, k](int n) { return rom(p.at + k * p.size + n); }, p.size);
      return;
    }
    out += c == 0x2e ? " " : rudra::letter(c);
  }
}
