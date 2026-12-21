/* Host test of RaMemoryMap with fake buffers. Plain asserts, no framework. */
#include <cstdio>
#include <cstdlib>
#include <vector>

#include "../ra_memory_map.h"

using dsnes_ra::RaMemoryMap;
using dsnes_ra::RaMemoryRegions;

namespace {

int g_failures = 0;

void check(bool condition, const char* what) {
  std::printf("%s  %s\n", condition ? "ok  " : "FAIL", what);
  if (!condition) ++g_failures;
}

}  // namespace

int main() {
  std::vector<uint8_t> wram(0x20000), cart(0x2000), iram(0x800);
  for (size_t i = 0; i < wram.size(); ++i) wram[i] = (uint8_t)(i * 7);
  for (size_t i = 0; i < cart.size(); ++i) cart[i] = (uint8_t)(0x80 + i);
  for (size_t i = 0; i < iram.size(); ++i) iram[i] = (uint8_t)(0x40 ^ i);

  RaMemoryRegions sa1;
  sa1.wram = wram.data();
  sa1.wramSize = wram.size();
  sa1.cartRam = cart.data();
  sa1.cartRamSize = cart.size();
  sa1.iram = iram.data();
  sa1.iramSize = iram.size();

  uint8_t out[8] = {};

  check(RaMemoryMap::read(sa1, 0x000000, out, 1) == 1 && out[0] == wram[0], "WRAM first byte");
  check(RaMemoryMap::read(sa1, 0x00ABCD, out, 4) == 4 && out[3] == wram[0xABCD + 3],
        "WRAM 4 bytes in the middle");
  check(RaMemoryMap::read(sa1, 0x01FFFF, out, 1) == 1 && out[0] == wram[0x1FFFF],
        "WRAM last byte");
  check(RaMemoryMap::read(sa1, 0x01FFFF, out, 2) == 0, "read spanning WRAM end and cart RAM is refused");

  check(RaMemoryMap::read(sa1, 0x020000, out, 1) == 1 && out[0] == cart[0], "cart RAM first byte");
  check(RaMemoryMap::read(sa1, 0x021FFF, out, 1) == 1 && out[0] == cart[0x1FFF], "cart RAM last byte");
  check(RaMemoryMap::read(sa1, 0x022000, out, 1) == 0, "past the end of the cart RAM (smaller than the window)");
  check(RaMemoryMap::read(sa1, 0x021FFF, out, 2) == 0, "cart RAM read running past its end");

  check(RaMemoryMap::read(sa1, 0x0A0000, out, 1) == 1 && out[0] == iram[0], "I-RAM first byte");
  check(RaMemoryMap::read(sa1, 0x0A07FF, out, 1) == 1 && out[0] == iram[0x7FF], "I-RAM last byte");
  check(RaMemoryMap::read(sa1, 0x0A0800, out, 1) == 0, "past the I-RAM");
  check(RaMemoryMap::read(sa1, 0x0A0000, out, 8) == 8 && out[7] == iram[7], "I-RAM 8 bytes");

  RaMemoryRegions plain = sa1;
  plain.iram = nullptr;
  plain.iramSize = 0;
  check(RaMemoryMap::read(plain, 0x0A0000, out, 1) == 0, "I-RAM absent without an SA-1");

  RaMemoryRegions noSave = plain;
  noSave.cartRam = nullptr;
  noSave.cartRamSize = 0;
  check(RaMemoryMap::read(noSave, 0x020000, out, 1) == 0, "cart RAM absent on a cartridge without it");
  check(RaMemoryMap::read(noSave, 0x000010, out, 1) == 1, "WRAM still readable without cart RAM");

  uint8_t guard[4] = {0xAA, 0xAA, 0xAA, 0xAA};
  RaMemoryMap::read(sa1, 0xFFFFFFF0u, guard, 4);
  check(guard[0] == 0xAA && RaMemoryMap::read(sa1, 0xFFFFFFF0u, guard, 4) == 0,
        "huge address leaves the buffer untouched");
  check(RaMemoryMap::read(sa1, 0, out, 0) == 0, "zero bytes");
  check(RaMemoryMap::read(sa1, 0, nullptr, 1) == 0, "null buffer");

  std::printf("%s (%d failure(s))\n", g_failures == 0 ? "ALL PASSED" : "FAILED", g_failures);
  return g_failures == 0 ? EXIT_SUCCESS : EXIT_FAILURE;
}
