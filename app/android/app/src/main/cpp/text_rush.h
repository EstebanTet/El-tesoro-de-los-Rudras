#pragma once
#include <cstdint>

namespace rudra {

// Whether the game is writing a text letter by letter. Its place in the text ($7E:0B26, from
// $7E:C000 on) moves on in every frame, with a letter each frame; at a pause, at the end of a
// page and in all the rest of the game it stays, or takes a step now and then.
class TextRush {
 public:
  // After each frame.
  void see(const uint8_t* wram) {
    const int at = wram[0xb26] | wram[0xb27] << 8;
    if (at == at_) {
      steps_ = 0;
      if (++still_ > 1) writing_ = false;
    } else {
      still_ = 0;
      if (++steps_ > 1) writing_ = true;
      at_ = at;
    }
  }
  bool writing() const { return writing_; }
  void forget() { *this = TextRush(); }

 private:
  int at_ = -1;
  int steps_ = 0;
  int still_ = 0;
  bool writing_ = false;
};

}  // namespace rudra
