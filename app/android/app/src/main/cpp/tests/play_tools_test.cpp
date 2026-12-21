// g++ -std=c++17 -I.. play_tools_test.cpp -o /tmp/play_tools_test && /tmp/play_tools_test
#undef NDEBUG
#include "play_tools.h"

#include <cassert>
#include <cstdio>
#include <random>

using namespace dsnes_play;

int main() {
  std::mt19937 rng(1);
  for (size_t size : {1u, 3u, 4u, 4097u, 355957u}) {  // 355957: bsnes-hd with Rudra
    RewindBuffer b(64 << 20);
    assert(!b.current() && !b.back());
    std::vector<std::vector<uint8_t>> all;
    std::vector<uint8_t> s(size);
    for (int i = 0; i < 40; ++i) {
      for (int k = 0; k < 200; ++k) s[rng() % size] = (uint8_t)rng();
      if (i == 7) s.back() ^= 0xff;  // the last, incomplete word
      all.push_back(s);
      b.push(s.data(), size);
    }
    assert(b.depth() == 39);
    for (int i = 39; i >= 0; --i) {
      assert(*b.current() == all[i]);
      assert(b.back() == (i > 0));
    }
    assert(*b.current() == all[0] && b.bytes() == 0);  // stays at the oldest
    b.push(all[5].data(), size);                        // play on from there
    assert(b.back() && *b.current() == all[0]);
  }
  {
    RewindBuffer b(1000);  // the oldest are dropped, the newest stay right
    std::vector<uint8_t> s(4000);
    for (int i = 1; i <= 100; ++i) {
      for (int k = 0; k < 20; ++k) s[k * 100] = (uint8_t)i;
      b.push(s.data(), s.size());
    }
    assert(b.bytes() <= 1000 && b.depth() > 0 && b.depth() < 99);
    b.back();
    assert((*b.current())[0] == 99);
    std::vector<uint8_t> other(10);
    b.push(other.data(), other.size());
    assert(b.depth() == 0 && b.current()->size() == 10);
  }
  uint8_t ram[4] = {};
  applyCheats({{1, 0xE7}, {2, 3}, {4, 9}, {0xFFFFFFFF, 9}}, ram, sizeof ram);
  assert(ram[0] == 0 && ram[1] == 0xE7 && ram[2] == 3 && ram[3] == 0);
  std::puts("play_tools: ok");
}
