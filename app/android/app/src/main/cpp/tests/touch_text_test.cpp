// g++ -std=c++17 -I.. touch_text_test.cpp -o t && ./t [the translated ROM]
#undef NDEBUG
#include <cassert>
#include <cstdio>
#include <fstream>
#include <iterator>
#include <vector>

#include "../touch_text.h"

int main(int n, char** v) {
  constexpr size_t kAt = 0x3ba492;
  auto put = [](std::vector<uint8_t>& rom, const std::string& s) {
    for (size_t i = 0; i < s.size(); ++i) rom[kAt + i] = s[i] == '|' ? 4 : rudra::letter(s[i]);
  };
  std::vector<uint8_t> rom(0x400000), want;
  assert(!rudra::tellSaying(rom.data(), rom.size()));  // another game's text is left alone
  assert(!rudra::tellSaying(nullptr, 0));
  put(rom, "Om mucho pene cuelga...|Om mucho pene cuelga...");
  want = rom;
  put(want, "A veces se acierta...|Y otras veces se falla...");
  assert(rudra::tellSaying(rom.data(), rom.size()) && rom == want);
  assert(!rudra::tellSaying(rom.data(), rom.size()));  // once

  if (n > 1) {  // the real one: nothing around it changes
    std::ifstream f(v[1], std::ios::binary);
    std::vector<uint8_t> real((std::istreambuf_iterator<char>(f)), {});
    const auto before = real;
    assert(rudra::tellSaying(real.data(), real.size()));
    size_t first = real.size(), last = 0;
    for (size_t i = 0; i < real.size(); ++i) if (real[i] != before[i]) first = std::min(first, i), last = i;
    assert(first >= kAt && last < kAt + 47 && real[kAt + 47] == 0x06);
    printf("%zx-%zx, line %02x\n", first, last, real[kAt + 21]);
    if (n > 2) std::ofstream(v[2], std::ios::binary).write((const char*)real.data(), real.size());
  }
  puts("ok");
}
