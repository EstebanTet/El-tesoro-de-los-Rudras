// g++ -std=c++17 -I.. mantra_reserve_test.cpp -o t && ./t
#include "../notes.h"

#include <cassert>
#include <cstdio>

using namespace rudra;

static void write(uint8_t* w, int n, uint8_t letter, bool latin) {
  w[0xe200 + n * 32 + (latin ? 0 : 0x1a)] = letter;
  w[0xe200 + n * 32 + 0x10] = letter + 1;
  w[wholeName(n, latin)] = letter;
}

static void with(bool latin) {
  std::vector<uint8_t> ram(0x20000);
  uint8_t* w = ram.data();
  MantraReserve r;
  for (int n = 0; n < 31; ++n) write(w, n, 10 + n, latin);
  const auto start = ram;
  r.tick(w, latin, true);
  assert(r.all().empty() && ram == start);
  write(w, 31, 100, latin);  // the last place, just written: the one before goes
  const auto full = ram;
  r.tick(w, latin, true);
  assert(r.all().size() == 1 && !MantraReserve::used(w, 30, latin) && MantraReserve::used(w, 31, latin));
  write(w, 30, 101, latin);
  r.tick(w, latin, true);
  assert(r.all().size() == 2 && !MantraReserve::used(w, 31, latin) && MantraReserve::used(w, 30, latin));

  // Back as it was, and then another gives its place.
  assert(r.back(w, 0, latin) && w[0xe200 + 31 * 32 + 0x10] == 41 && w[wholeName(31, latin)] == 40);
  assert(!r.back(w, 0, latin) && r.all().size() == 1);  // no place
  r.tick(w, latin, false);
  assert(r.all().size() == 1);
  r.tick(w, latin, true);
  assert(r.all().size() == 2 && MantraReserve::used(w, 31, latin));
  assert(r.keep(w, 0, latin) && !r.keep(w, 0, latin) && r.drop(2) && !r.drop(2));

  // An older moment, with those of the reserve in the list.
  ram = full;
  r.tick(w, latin, false);
  assert(r.all().size() == 1 && r.all()[0][32] == 101);
}

int main() {
  with(true);
  with(false);

  // The translations keep the names from 17 on elsewhere: what is after the first 16 is of the game.
  std::vector<uint8_t> game(0x20000);
  for (int i = 0; i < 6; ++i) game[0xe200 + 17 * 32 + i] = 0xe6 + i;
  std::fill_n(game.begin() + 0xe6c0, 0x100, 7);
  mendNames(game.data());
  assert(game[0xef4c] == 0xe6 && game[0xef51] == 0xeb && !game[0xef52] && !game[0xef40] && game[0xe6cc] == 7);

  const char* path = "mantra_reserve_test.tmp";
  std::vector<uint8_t> ram(0x20000);
  write(ram.data(), 3, 50, true);
  Notes a, b;
  a.journal.say("Hola");
  assert(a.save(path, 7) && b.open(path, 7) && b.mantras.all().empty());
  // Until 1.8.1 the notes had no reserve.
  FILE* f = std::fopen(path, "rb");
  std::vector<uint8_t> bytes(100000);
  bytes.resize(std::fread(bytes.data(), 1, bytes.size(), f));
  std::fclose(f);
  f = std::fopen(path, "wb");
  std::fwrite(bytes.data(), 1, bytes.size() - 9, f);  // nor, until 1.9.4, the answers after it, 5 bytes
  std::fclose(f);
  assert(b.open(path, 7) && b.journal.said().size() == 1);
  f = std::fopen(path, "wb");
  std::fwrite(bytes.data(), 1, bytes.size() - 11, f);
  std::fclose(f);
  assert(!b.open(path, 7));

  assert(a.mantras.keep(ram.data(), 3, true) && a.save(path, 7) && b.open(path, 7));
  assert(b.mantras.all() == a.mantras.all() && b.mantras.all().size() == 1);
  // One put aside by 1.8.9 from those places, with something else as its name.
  std::vector<uint8_t> old(0x20000);
  std::fill_n(old.begin() + 0xe200, 6, 0xf1), std::fill_n(old.begin() + 0xe600, 12, 7);
  Notes c;
  assert(c.mantras.keep(old.data(), 0, true) && c.save(path, 7) && b.open(path, 7));
  assert(b.mantras.all()[0][32] == 0xf1 && b.mantras.all()[0][37] == 0xf1 && !b.mantras.all()[0][38]);
  b.clear();
  assert(b.mantras.all().empty());
  std::remove(path);
  std::puts("ok");
}
