// g++ -std=c++17 -I.. bestiary_test.cpp -o t && ./t
#include <cassert>
#include <cstdio>

#include "../bestiary.h"

int main() {
  const std::string path = "/tmp/bestiary_test.bin";
  std::remove(path.c_str());
  rudra::Bestiary a;
  a.open(path);
  rudra::FighterArt art{2, 1, {255, 0, 131, 255, 0, 0, 0, 0}};
  a.meet(-1, 0, 0, 0, nullptr);
  a.meet(214, 32, 14, -1, nullptr);
  const int before = a.version();
  a.meet(214, 1, 9, 9, nullptr);  // the first place is the one that stays
  assert(a.version() == before);
  a.meet(214, 1, 9, 9, &art);
  a.meet(3, 0, -1, -1, &art);
  a.meet(3, 0, -1, -1, &art);
  // Half a record at the end, as if the device had gone off.
  FILE* f = std::fopen(path.c_str(), "ab");
  std::fwrite("\x05\0\0\0\0", 1, 5, f);
  std::fclose(f);
  rudra::Bestiary b;
  b.open(path);
  assert(b.all().empty());
  b.meetAll();
  assert(b.all().size() == 2);
  const auto& x = b.all().at(214);
  assert(x.element == 32 && x.place == 14 && x.part == -1 && x.art.w == 2 && x.art.h == 1 && x.art.rgba == art.rgba);
  assert(b.all().at(3).place == -1);
  std::remove(path.c_str());
  std::puts("ok");
}
