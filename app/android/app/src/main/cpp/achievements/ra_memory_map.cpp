#include "ra_memory_map.h"

#include <cstring>

namespace dsnes_ra {

uint32_t RaMemoryMap::read(const RaMemoryRegions& regions, uint32_t address, uint8_t* buffer,
                           uint32_t numBytes) {
  if (!buffer || numBytes == 0) return 0;
  if (address >= kIramStart) {
    return copy(regions.iram, regions.iramSize, address - kIramStart, buffer, numBytes);
  }
  if (address >= kCartRamStart) {
    return copy(regions.cartRam, regions.cartRamSize, address - kCartRamStart, buffer, numBytes);
  }
  return copy(regions.wram, regions.wramSize, address - kSystemRamStart, buffer, numBytes);
}

uint32_t RaMemoryMap::copy(const uint8_t* region, size_t regionSize, uint32_t offset,
                           uint8_t* buffer, uint32_t numBytes) {
  if (!region || offset >= regionSize || numBytes > regionSize - offset) return 0;
  std::memcpy(buffer, region + offset, numBytes);
  return numBytes;
}

}  // namespace dsnes_ra
