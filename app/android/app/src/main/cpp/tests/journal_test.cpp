// g++ -std=c++17 -I.. journal_test.cpp -o t && ./t
#include <cassert>
#include <cstdio>
#include <cstring>

#include "../battle_hands.h"
#include "../journal.h"
#include "../reserve.h"
#include "../room_store.h"
#include "../rudra_text.h"

using namespace rudra;

template <typename Store>
static void save(const Store& store, const char* path) {
  FILE* f = std::fopen(path, "wb");
  store.write(f);
  std::fclose(f);
}

static void text() {
  auto say = [](std::string s, bool* asks) {
    std::vector<uint8_t> b;
    for (char c : s) {
      if (c >= 'a' && c <= 'z') b.push_back(0xcc + c - 'a');
      else if (c >= 'A' && c <= 'Z') b.push_back(0xe6 + c - 'A');
      else if (c == ' ') b.push_back(0x50);
      else b.push_back((uint8_t)c);
    }
    b.resize(200);
    return sentence(b.data(), 200, asks);
  };
  bool asks = false;
  assert(say("Hola\x04que tal\x06\x04otra cosa\x06", &asks) == "Hola que tal\notra cosa" && asks);
  assert(say("Guardar", &asks) == "Guardar" && !asks);
  assert(say("\x7f\x7f\x7f\x7f", &asks).empty());
  uint8_t endless[8];
  std::memset(endless, 0xcc, sizeof(endless));
  assert(sentence(endless, sizeof(endless), &asks).empty());
}

static void journal() {
  const char* path = "journal_test.tmp";
  std::remove(path);
  Journal j;
  j.open(path);
  j.at(1, 5, 6, -1);
  j.at(123, 5, 6, -1);
  assert(j.place().name == -1);
  j.at(123, 5, 6, 33);
  j.at(123, 5, 6, 105);
  assert(j.place().name == 33 && j.place().part == 105);
  j.at(130, 5, 6, 105);  // a room without a name
  j.settle();
  assert(j.place().name == 33 && j.place().part == -1);
  j.mantras({"IGNA"});
  j.say("Di IGNA, no Ig ni PV ni ÁBC");
  j.say("Di IGNA, no Ig ni PV ni ÁBC");
  {  // said again: the last one, not twice
    Journal again;
    for (const char* text : {"uno", "dos", "tres", "uno"}) again.say(text);
    assert(again.said().size() == 3 && again.said().back().text == "uno" && again.said().front().text == "dos");
    const int version = again.version();
    again.say("uno");
    assert(again.version() == version);
  }
  assert(j.said().size() == 1 && j.heard().size() == 1 && j.heard().count("IGNA"));
  j.at(1, 9, 9, 105);
  assert(j.place().name == -1);
  j.at(200, 9, 9, 105);  // still what was written on the way in
  assert(j.place().name == -1);
  save(j, path);
  Journal k;
  k.mantras({"IGNA"});
  k.open(path);
  k.at(130, -1, -1, -1);
  assert(k.place().name == 33 && k.said().size() == 1 && k.said()[0].place.name == 33);
  assert(k.entrances().at({5, 6}) == 33 && k.heard().at("IGNA").size() == 1);
  std::remove(path);
}

static void rooms() {
  const char* path = "rooms_test.tmp";
  std::remove(path);
  RoomStore s;
  s.open(path);
  s.look(300, 20, 10, -3, 2, 4, 5);
  s.door(300, 4, 5, 1);
  s.door(300, 5, 5, 1);
  s.door(999, 1, 1, 1);
  save(s, path);
  RoomStore t;
  t.open(path);
  const Room* r = t.find(300);
  assert(r && r->w == 20 && r->seen[2 * 20] && r->seen[5 * 20 + 4] && !r->seen[5 * 20 + 5] && r->doors.size() == 1);
  assert(!t.find(999));
  std::remove(path);
}

static void reserve() {
  const char* path = "reserve_test.tmp";
  std::remove(path);
  uint8_t counts[256];
  std::memset(counts, 0xf0, sizeof(counts));
  Reserve r;
  r.open(path);
  r.tick(counts, true);
  assert(counts[232] == 0xf0 && counts[238] == 0xf0);
  counts[232] = 9;
  r.tick(counts, true);
  assert(counts[232] == 8 && r.extra(counts)[0] == 1 && (counts[238] & counts[239] & counts[240] & 0x80));
  uint8_t before[256];
  std::memcpy(before, counts, sizeof(counts));
  ++counts[232];
  r.tick(counts, true);
  counts[232] -= 1;
  r.tick(counts, true);
  assert(counts[232] == 8 && r.extra(counts)[0] == 1);
  counts[232] = 7;
  r.tick(counts, false);
  assert(counts[232] == 8 && r.extra(counts)[0] == 0);
  Reserve again;  // an old save, in another run
  again.open(path);
  assert(again.extra(before)[0] == 1);
  Reserve none;
  none.open("");
  std::memset(counts, 0xf0, sizeof(counts));
  counts[233] = 9;
  none.tick(counts, true);
  assert(counts[233] == 9);
  std::remove(path);
}

static void hands() {
  BattleHands h;
  BattleMoment m{3, 0, 0, 0};
  h.choose(3, 2, 1);
  int frames = 0;
  uint32_t last = 0;
  bool accepted = false;
  while (h.busy() && ++frames < 500) {
    const uint32_t b = h.step(m, false);
    if (b && !last) {
      if (b == BattleHands::kRight) ++m.page;
      else if (b == BattleHands::kDown) ++m.row;
      else accepted = b == BattleHands::kA && m.row == 2 && m.page == 1;
    }
    last = b;
  }
  assert(accepted);
  h.choose(5, 7, 1);  // somebody who is not there
  for (frames = 0; h.busy() && frames < 2000; ++frames) h.step({5, 0, 0, 1}, false);
  assert(frames < 2000);
  assert(h.step({3, 0, 0, 0}, true) == BattleHands::kB);
}

static void people() {
  const std::vector<std::string> names = {"Sion", "Dune", "Surlent", "Riza", "Foxy", "", "", "", "", "Lolo"};
  assert((speakers("Doug: Hola\nque tal\nRey Cryunne:\nBien. Mira: esto\nVe a las 10:30") == std::vector<std::string>{"Doug", "Rey Cryunne"}));
  assert(personNamed("King Cryunne", names) == personNamed("Rey Cryunne", names) && personNamed("Foxy", names) == 4);
  assert(personNamed("", names) < 0 && personNamed("Soldado", names) < 0);
  const int doug = personNamed("Doug", names);
  Journal j;
  j.live(0, 3, {{0, 1}}, 0, 100);
  j.meet(names, {0}, false);
  assert(j.people().size() == 1 && j.people().at(0).story < 0);  // in the party since nobody knows when
  j.at(20, 5, 5, 7);
  j.say("Doug: Hola\nLolo: Hola");
  j.meet(names, {0, 9, 2}, true);
  assert(j.people().size() == 4 && j.people().at(doug).place.name == 7 && j.people().at(2).day == 3);
  assert(!j.people().at(9).told);
  const int version = j.version();
  j.meet(names, {0, 9, 2}, true);
  assert(j.version() == version);
  j.say("Lolo es un Danan");
  j.meet(names, {}, true);
  assert(j.people().at(9).told);
  save(j, "/tmp/journal_people.txt");
  Journal k;
  k.open("/tmp/journal_people.txt");
  assert(k.people().size() == 4 && k.people().at(doug).place.name == 7 && k.people().at(9).told && k.people().at(0).story < 0);
  // Notes of before, with only what was said.
  FILE* f = std::fopen("/tmp/journal_people.txt", "wb");
  std::fputs("p\t1\t4\nt\t8\t-1\tDoug: Hola\n", f);
  std::fclose(f);
  k.open("/tmp/journal_people.txt");
  k.meet(names, {}, false);
  assert(k.people().at(doug).story == 1 && k.people().at(doug).day == 4);
  std::remove("/tmp/journal_people.txt");
}

static void drawings() {
  std::vector<uint8_t> rom(0x200000);
  // In the order of the game's names: Ture is the giant, Ramyleth and Lolo danans, Pipin the reptile, Marina the mermaid.
  for (int who = 0; who <= kHuey; ++who) {
    const Race race = who == 5 ? Race::Giant : who == 6 || who == 9 ? Race::Danan : who == 11 ? Race::Reptile : who == 12 ? Race::Water : Race::Human;
    assert(cast()[who].race == race && cast()[who].hidden == (who == 9));
  }
  assert(cast()[1].figure == 1 && cast()[4].figure == 5 && cast()[12].figure == 0x0f);
  assert(cast().size() > kHuey && personArt(rom.data(), 100, 0).w == 0);
  for (int who = 0; who < (int)cast().size(); ++who) {
    const Person& p = cast()[who];
    assert(p.shape.tiles.size() % p.shape.wide == 0 && (who <= kHuey) == !*p.spanish);
    const FighterArt a = personArt(rom.data(), rom.size(), who);
    assert((a.w > 0) == (p.figure >= 0) && a.rgba.size() == (size_t)a.w * a.h * 4);
  }
  // Ture: the first tile, and the colour of its corner.
  rom[0xa0000 + 8 * 3 + 2] = 0x10;
  rom[0x100000] = 0x80;
  rom[0x14e200 + 8 * 30] = 0x1f;
  const FighterArt a = personArt(rom.data(), rom.size(), 5);
  assert(a.w == 24 && a.h == 32 && a.rgba[0] == 255 && a.rgba[1] == 0 && a.rgba[3] == 255 && a.rgba[7] == 0);
}

int main() {
  people();
  drawings();
  text();
  journal();
  rooms();
  reserve();
  hands();
  std::puts("ok");
}
