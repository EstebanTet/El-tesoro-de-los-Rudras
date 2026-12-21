#pragma once

#include <cstddef>
#include <cstdint>

#include "ra_memory_regions.h"

namespace dsnes_ra {

/* Translates RetroAchievements SNES addresses into the emulator's memory regions. Pure, so it
   runs on the host in the tests. */
class RaMemoryMap {
 public:
  static constexpr uint32_t kSystemRamStart = 0x000000;
  static constexpr uint32_t kCartRamStart = 0x020000;
  static constexpr uint32_t kIramStart = 0x0A0000;

  /* Copies numBytes at address into buffer and returns numBytes; returns 0 (and writes nothing)
     when the range is not fully inside one region that exists. A read never spans two regions. */
  static uint32_t read(const RaMemoryRegions& regions, uint32_t address, uint8_t* buffer,
                       uint32_t numBytes);

 private:
  static uint32_t copy(const uint8_t* region, size_t regionSize, uint32_t offset, uint8_t* buffer,
                       uint32_t numBytes);
};

}  // namespace dsnes_ra
