// g++ -std=c++17 -I.. text_rush_test.cpp -o /tmp/text_rush_test && /tmp/text_rush_test
#undef NDEBUG
#include "text_rush.h"

#include <cassert>
#include <cstdio>
#include <vector>

int main() {
  std::vector<uint8_t> w(0x20000);
  rudra::TextRush r;
  auto at = [&](int p) {
    w[0xb26] = p & 255;
    w[0xb27] = p >> 8;
    r.see(w.data());
    return r.writing();
  };
  for (int i = 0; i < 9; ++i) assert(!at(40));  // nothing being said
  assert(!at(0) && at(1) && at(2) && at(7));    // letters, and a long word at once
  assert(at(7) && at(8));                       // a new line takes a frame more
  assert(at(8) && !at(8) && !at(8));            // the end of the page
  for (int i = 0; i < 60; ++i) assert(!at(100 + i / 10));  // the introduction, a line now and then
  assert(at(0x1ff) == false && at(0x200));
  r.forget();
  assert(!r.writing());
  std::puts("ok");
}
