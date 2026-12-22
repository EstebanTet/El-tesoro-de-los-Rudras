// The pad on a map: it runs by itself, as a finger makes it run, and Select opens the game's
// menu, as X does, and closes it. The game has B for running there, and nothing for Select.
#pragma once

#include <cstdint>

namespace rudra {

class PadPlay {
 public:
  // `free`: the player walks on a map with nothing over it (TouchView). `menu`: the first one
  // of the game's is open. With `run`, B is for walking.
  uint32_t step(uint32_t buttons, bool free, bool menu, bool run) {
    const bool select = (buttons & (kSelect | kStart)) == kSelect;
    if (!select) left_ = 0, held_ = false;
    // One push, however long it is held: what it opens is not closed at once.
    if (select && !held_) held_ = true, left_ = free || menu ? kPush : 0, as_ = free ? kX : kB;
    if (left_ > 0) return --left_, as_;
    if (free && run && (buttons & kWays)) buttons ^= kB;
    return buttons;
  }

 private:
  static constexpr uint32_t kB = 1 << 0, kSelect = 1 << 2, kStart = 1 << 3, kWays = 0xf << 4, kX = 1 << 9;
  static constexpr int kPush = 6;
  bool held_ = false;
  int left_ = 0;
  uint32_t as_ = 0;
};

}  // namespace rudra
