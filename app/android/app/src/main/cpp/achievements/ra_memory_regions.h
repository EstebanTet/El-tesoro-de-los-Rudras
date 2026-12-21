#pragma once

#include <cstddef>
#include <cstdint>

namespace dsnes_ra {

/* The emulator memory the RetroAchievements address space is built from. A null pointer or a
   zero size means the console has no such region (the I-RAM exists only with an SA-1). */
struct RaMemoryRegions {
  const uint8_t* wram = nullptr;
  size_t wramSize = 0;
  const uint8_t* cartRam = nullptr;
  size_t cartRamSize = 0;
  const uint8_t* iram = nullptr;
  size_t iramSize = 0;
};

}  // namespace dsnes_ra
