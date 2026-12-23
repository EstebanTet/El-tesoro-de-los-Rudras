// g++ -std=c++17 -I.. faces_test.cpp -o t && ./t
#include <cassert>
#include <cstdio>

#include "../faces.h"

int main() {
  std::vector<uint8_t> rom(0x400000);
  // Nothing drawn: no crash.
  for (int who = 0; who < rudra::kFaces; ++who) assert(rudra::face(rom.data(), rom.size(), who).size() == 128 * 128 * 4);
  assert(rudra::face(rom.data(), 100, 0).empty() && rudra::face(rom.data(), rom.size(), 15).empty() &&
         rudra::face(rom.data(), rom.size(), -1).empty() && rudra::face(nullptr, 0, 0).empty());
  std::puts("ok");
}
