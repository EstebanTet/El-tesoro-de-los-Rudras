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
  // Every body the game has gets a face; nothing else does.
  for (int kind = 0; kind < 17; ++kind) assert(rudra::faceOf(kind) >= 0 && rudra::faceOf(kind) < rudra::kFaces);
  assert(rudra::faceOf(4) == 4 && rudra::faceOf(15) == 13 && rudra::faceOf(16) == 14 && rudra::faceOf(17) == -1);
  assert(rudra::nameOf(15, 4) == 15 && rudra::nameOf(16, 5) == 16 && rudra::nameOf(4, 4) == 4 && rudra::nameOf(13, 2) == 2);
  std::puts("ok");
}
