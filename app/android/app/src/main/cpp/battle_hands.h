// Presses the buttons of a battle for the bottom screen, following the game's own cursor.
//
// $7E:0BD4  1 orders, 2 mantras, 3 things, 5 on whom
// $7E:0BB9  who is being told what to do, in the party's order; past the last one, nobody
// $7E:0BBD  row of the cursor (0 to 3), $7E:0BBE its page. On whom: place, and 1 for the enemies
//           or 0 for the party
#pragma once

#include <cstdint>

namespace rudra {

struct BattleMoment {
  int phase = 0;  // 0: the game is not asking
  int who = 0, row = 0, page = 0;
};

inline BattleMoment battleMoment(const uint8_t* wram, bool fighting, int party) {
  BattleMoment m;
  const int phase = wram[0xbd4];
  if (!fighting || wram[0xbb9] >= party || (phase != 1 && phase != 2 && phase != 3 && phase != 5)) return m;
  return {phase, wram[0xbb9], wram[0xbbd], wram[0xbbe]};
}

class BattleHands {
 public:
  static constexpr uint32_t kA = 1 << 8, kB = 1 << 0, kUp = 1 << 4, kDown = 1 << 5, kLeft = 1 << 6, kRight = 1 << 7;

  // Goes to a row and page of the phase the game is in, and accepts.
  void choose(int phase, int row, int page) { goal_ = {phase, 0, row, page}; left_ = kPatience; }
  void back() { press(kB); left_ = 0; }
  void drop() { left_ = hold_ = rest_ = 0; }
  bool going() const { return left_ > 0; }  // to what was chosen
  bool busy() const { return left_ > 0 || hold_ > 0 || rest_ > 0; }

  // Buttons for this frame. With `alone` the party attacks by itself.
  uint32_t step(const BattleMoment& now, bool alone) {
    if (hold_ > 0) { --hold_; return button_; }
    if (rest_ > 0) { --rest_; return 0; }
    if (left_ > 0) {
      left_ -= kPress + kRest;
      if (now.phase != goal_.phase) left_ = 0;
      else if (now.page != goal_.page) return press(sideways(now));
      else if (now.row != goal_.row) return press(upDown(now));
      else { left_ = 0; return press(kA); }
      return 0;
    }
    if (!alone || !now.phase) return 0;
    if (now.phase == 1 && now.row) return press(kUp);
    return press(now.phase == 2 || now.phase == 3 ? kB : kA);
  }

  // Goes on with what is told at the end of a battle.
  uint32_t turnPage() { return hold_ > 0 ? (--hold_, button_) : rest_ > 0 ? (--rest_, 0u) : press(kA, 24); }

 private:
  static constexpr int kPress = 4, kRest = 8, kPatience = 40 * (kPress + kRest);

  uint32_t sideways(const BattleMoment& now) const {
    // The enemies are at the left.
    if (now.phase == 5) return goal_.page ? kLeft : kRight;
    return now.page < goal_.page ? kRight : kLeft;
  }
  uint32_t upDown(const BattleMoment& now) const { return now.row < goal_.row ? kDown : kUp; }

  uint32_t press(uint32_t button, int rest = kRest) {
    button_ = button;
    hold_ = kPress - 1;
    rest_ = rest;
    return button;
  }

  BattleMoment goal_;
  int left_ = 0, hold_ = 0, rest_ = 0;
  uint32_t button_ = 0;
};

}  // namespace rudra
