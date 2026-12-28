// g++ -std=c++17 -I.. write_mantra_test.cpp -o t && ./t
#include <cassert>
#include <cstdio>

#include "../write_mantra.h"

using rudra::Written;

int main() {
  // The letters.
  assert(rudra::mantraWord("lEf", true).letters == std::vector<uint8_t>({0xf1, 0xea, 0xeb}));
  assert(rudra::mantraWord("A B", true).keys.empty() && rudra::mantraWord("ñ", true).keys.empty());
  assert(rudra::mantraWord("ABCDEFGHIJKL", true).keys.size() == 12 && rudra::mantraWord("ABCDEFGHIJKLM", true).keys.empty());
  assert(rudra::mantraWord("アカー", false).letters == std::vector<uint8_t>({0x7b, 0x80, 0x7a}));
  assert(rudra::mantraWord("あか", false).keys == rudra::mantraWord("アカ", false).keys);
  assert(rudra::mantraWord("アアアアアアア", false).keys.empty() && rudra::mantraWord("LEF", false).keys.empty());

  std::vector<uint8_t> w(0x20000);
  int saved = 0, loaded = 0;
  rudra::UseHost host;
  host.save = [&](std::vector<uint8_t>& out) { ++saved; out = w; return true; };
  host.load = [&](const std::vector<uint8_t>& in) { ++loaded; w = in; return true; };
  host.run = [&](uint32_t) { w[0x100]++; };  // a menu that never answers
  host.wram = [&] { return w.data(); };
  // What needs no menu does not touch the game.
  assert(rudra::writeMantra(host, "", true) == Written::kBadWord);
  w[0xe200] = w[0xe600] = 0xf1, w[0xe601] = 0xea, w[0xe602] = 0xeb;
  assert(rudra::writeMantra(host, "LEF", true) == Written::kAlready);
  assert(saved == 0);
  // The menu does not go where it should: everything as it was.
  const auto before = w;
  assert(rudra::writeMantra(host, "LEFNA", true) == Written::kNotNow);
  assert(saved == 1 && loaded == 1 && w == before);
  for (int i = 0; i < 32; ++i) w[0xe200 + i * 32] = 1;
  assert(rudra::writeMantra(host, "LEFNA", true) == Written::kFull);
  // Out of the list: its place and its whole name, and nothing beside them.
  std::fill(w.begin(), w.end(), 7);
  assert(rudra::eraseMantra(w.data(), 2, true));
  for (int i = 0; i < 0x20000; ++i) {
    const bool gone = (i >= 0xe240 && i < 0xe260) || (i >= 0xe618 && i < 0xe624);
    assert(w[i] == (gone ? 0 : 7));
  }
  assert(rudra::eraseMantra(w.data(), 16, true) && !w[0xef40] && !w[0xef4b] && w[0xef4c] == 7 && w[0xe6c0] == 7);
  assert(!rudra::eraseMantra(w.data(), 2, true) && !rudra::eraseMantra(w.data(), 32, true) && !rudra::eraseMantra(w.data(), -1, false));
  assert(rudra::eraseMantra(w.data(), 0, false) && w[0xe605] == 0 && w[0xe606] == 7);
  std::puts("ok");
}
