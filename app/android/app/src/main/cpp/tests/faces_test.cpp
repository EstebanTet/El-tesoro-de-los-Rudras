// g++ -std=c++17 -I.. faces_test.cpp -o t && ./t [rom.sfc out.rgba]
#include <cassert>
#include <cstdio>

#include "../faces.h"

int main(int argc, char** argv) {
  std::vector<uint8_t> rom(0x400000);
  // Nothing drawn: no crash.
  assert(rudra::face(rom.data(), rom.size(), 0, true).size() == 128 * 192 * 4);
  assert(rudra::face(rom.data(), rom.size(), 4, false).size() == 128 * 128 * 4);
  assert(rudra::face(rom.data(), 100, 0, true).empty() && rudra::face(rom.data(), rom.size(), 15, true).empty() &&
         rudra::face(rom.data(), rom.size(), -1, true).empty() && rudra::face(nullptr, 0, 0, true).empty());
  if (argc > 2) {
    FILE* f = std::fopen(argv[1], "rb");
    const size_t got = std::fread(rom.data(), 1, rom.size(), f);
    std::fclose(f);
    f = std::fopen(argv[2], "wb");
    for (int who = 0; who < rudra::kFaces; ++who) {
      for (bool painted : {false, true}) {
        const auto face = rudra::face(rom.data(), got, who, painted);
        std::fwrite(face.data(), 1, face.size(), f);
      }
    }
    std::fclose(f);
  }
  std::puts("ok");
}
