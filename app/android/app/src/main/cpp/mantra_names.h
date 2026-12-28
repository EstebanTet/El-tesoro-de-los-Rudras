// Where the game keeps the whole name of each mantra of the list.
#pragma once

#include <algorithm>
#include <cstdint>

namespace rudra {

// `latin`: the translations. They write up to twelve letters in the room of six, so those from 17 on go elsewhere.
inline int wholeName(int n, bool latin) {
  if (!latin) return 0xe600 + n * 6;
  return n < 16 ? 0xe600 + n * 12 : 0xef40 + (n - 16) * 12;
}

// Until 1.8.9 those from 17 on were written without it, and the game showed an empty line. The list knows its first
// six letters. Only while walking.
inline void mendNames(uint8_t* w) {
  for (int n = 16; n < 32; ++n) {
    const uint8_t* called = w + 0xe200 + n * 32;
    uint8_t* whole = w + wholeName(n, true);
    if (called[0] && !whole[0]) std::copy_n(called, 6, whole), std::fill_n(whole + 6, 6, 0);
  }
}

}  // namespace rudra
