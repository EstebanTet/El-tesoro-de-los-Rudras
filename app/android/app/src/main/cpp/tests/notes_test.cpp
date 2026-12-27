// g++ -std=c++17 -I.. notes_test.cpp -o t && ./t
#include "../notes.h"

#include <cassert>
#include <cstdio>

using namespace rudra;

int main() {
  const std::string path = "/tmp/notes_test.notes", drawings = "/tmp/notes_test.beasts";
  std::remove(path.c_str());
  std::remove(drawings.c_str());
  const uint8_t one[] = {1, 2, 3}, other[] = {1, 2, 4};
  const uint64_t mine = markOf(one, 3);
  assert(mine != markOf(other, 3));

  Notes a;
  a.beasts.open(drawings);
  assert(!a.open(path, mine));
  const std::vector<uint8_t> grid(20 * 10, 7);
  a.maps.look(20, 10, grid.data(), 0, 0, 3, 3);
  a.rooms.look(300, 20, 10, 0, 0, 4, 5);
  a.rooms.door(300, 4, 5, 1);
  a.journal.at(130, -1, -1, -1);
  a.journal.at(130, -1, -1, 33);
  a.journal.say("Hola");
  const FighterArt art{1, 1, {255, 0, 0, 255}};
  a.beasts.meet(5, 32, 14, -1, &art);
  a.beasts.meet(6, 0, 14, 2, nullptr);
  assert(a.save(path, mine));

  // Another game sees nothing of it, but the drawing is there when it meets the same enemy.
  Notes b;
  b.beasts.open(drawings);
  assert(b.beasts.all().empty());
  b.beasts.meet(5, 32, 3, -1, nullptr);
  assert(b.beasts.all().size() == 1 && b.beasts.all().at(5).art.w == 1 && b.beasts.all().at(5).place == 3);
  const int before = b.journal.version();
  assert(!b.open(path, markOf(other, 3)));
  assert(b.beasts.all().empty() && b.journal.said().empty() && !b.rooms.find(300) && !b.maps.count() && b.journal.version() != before);

  assert(Notes::of(path, mine) && b.open(path, mine));
  assert(b.maps.count() == 1 && b.rooms.find(300)->doors.size() == 1 && b.journal.said().back().text == "Hola");
  assert(b.beasts.all().size() == 2 && b.beasts.all().at(5).art.rgba == art.rgba && b.beasts.all().at(5).place == 14);
  assert(b.beasts.all().at(6).part == 2 && !b.beasts.all().at(6).art.w);

  // Of none, and back; and one cut short is none.
  Notes empty;
  assert(empty.save(path, mine) && b.open(path, mine) && b.beasts.all().empty() && !b.maps.count());
  a.save(path, mine);
  FILE* f = std::fopen(path.c_str(), "wb");
  std::fwrite("RNT1", 1, 4, f);
  std::fclose(f);
  assert(!b.open(path, mine));
  std::remove(path.c_str());
  std::remove(drawings.c_str());

  // A game begun with "new game" has zeros there until it is saved in its own menu: the console has not started again.
  std::vector<uint8_t> wram(0x20000, 0);
  assert(justStarted(wram.data()));
  wram[0xc00] = 0x80;
  assert(!justStarted(wram.data()) && neverSaved(wram.data()));
  std::fill_n(wram.begin() + kPlayed, kOwnSave, 0xff);
  assert(!justStarted(wram.data()) && neverSaved(wram.data()));
  wram[kPlayed + 9] = 3;
  assert(!justStarted(wram.data()) && !neverSaved(wram.data()));
  std::puts("ok");
}
