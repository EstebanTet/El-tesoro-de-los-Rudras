// g++ -std=c++17 -I.. wide_people_test.cpp -o t && ./t [rom.sfc]
#include <cassert>
#include <cstdio>
#include <vector>

#include "../wide_people.h"

int main(int argc, char** argv) {
  std::vector<uint8_t> rom(0x400000);
  const auto before = rom;
  assert(!rudra::keepPeople(rom.data(), rom.size()) && rom == before);  // another game
  assert(!rudra::keepPeople(nullptr, 0) && !rudra::keepPeople(rom.data(), 100));
  if (argc > 1) {
    FILE* f = std::fopen(argv[1], "rb");
    rom.resize(std::fread(rom.data(), 1, rom.size(), f));
    std::fclose(f);
    const auto file = rom;
    assert(rudra::keepPeople(rom.data(), rom.size()));
    int changed = 0;
    for (size_t i = 0; i < rom.size(); ++i) changed += rom[i] != file[i];
    assert(changed == 4);
    assert(!rudra::keepPeople(rom.data(), rom.size()));  // once
  }
  std::puts("ok");
}
