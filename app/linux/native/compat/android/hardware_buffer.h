/* Android's way of sharing pictures of another engine, for its second screen. There is none here. */
#pragma once
#include <cstdint>

struct AHardwareBuffer;
struct AHardwareBuffer_Desc {
  uint32_t width, height;
};
inline void AHardwareBuffer_acquire(AHardwareBuffer*) {}
inline void AHardwareBuffer_release(AHardwareBuffer*) {}
inline void AHardwareBuffer_describe(const AHardwareBuffer*, AHardwareBuffer_Desc* d) { *d = {0, 0}; }
