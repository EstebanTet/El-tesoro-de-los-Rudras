// g++ -std=c++17 -I.. room_store_test.cpp -o t && ./t
#include "../room_store.h"

#include <cassert>
#include <cstdio>

template <typename Store>
static void save(const Store& store, const char* path) {
  FILE* f = std::fopen(path, "wb");
  store.write(f);
  std::fclose(f);
}

int main() {
  const char* path = "room_store_test.bin";
  std::remove(path);
  rudra::RoomStore s;
  s.open(path);
  s.look(20, 40, 30, 0, 0, 3, 3);
  // As if walked from a corner: what a screen shows from there, and no more.
  std::vector<uint8_t> from(40 * 30);
  from[20 * 40 + 20] = 1;
  s.walk(20, from);
  const auto seen = [&](int x, int y) { return s.find(20)->seen[(size_t)y * 40 + x] != 0; };
  assert(seen(13, 13) && seen(27, 25) && !seen(12, 20) && !seen(28, 20) && !seen(20, 26) && seen(3, 3) && !seen(5, 5));
  s.walk(20, std::vector<uint8_t>(9));  // of another room
  // The doors, with what is behind them. A house takes the name that comes later, and not the other way round.
  const int before = s.version();
  s.door(20, 10, 10, 21);
  s.door(20, 11, 10, 21);  // the same one
  s.door(20, 30, 10, 22);
  assert(s.find(20)->doors.size() == 2 && s.version() == before + 2);
  s.label(20, 10, 10, 21, rudra::Door::kHouse);
  assert(s.find(20)->doors[0].part == rudra::Door::kHouse && s.version() == before + 3);
  s.label(20, 10, 10, 21, 39);
  s.label(20, 10, 10, 21, rudra::Door::kHouse);
  s.label(99, 10, 10, 21, 39);
  assert(s.find(20)->doors[0].part == 39 && s.find(20)->doors[1].part == -1);
  save(s, path);
  rudra::RoomStore again;
  again.open(path);
  const rudra::Room* r = again.find(20);
  assert(r && r->w == 40 && r->h == 30 && r->seen == s.find(20)->seen && r->doors.size() == 2);
  assert(r->doors[0].part == 39 && r->doors[0].to == 21 && r->doors[1].x == 30);
  // Those of before 1.8.0 had other rooms' blocks: from the start.
  FILE* f = std::fopen(path, "r+b");
  std::fwrite("RRM1", 1, 4, f);
  std::fclose(f);
  again.open(path);
  assert(!again.find(20));
  std::remove(path);
  std::puts("ok");
}
