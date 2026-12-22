// g++ -std=c++17 -I.. touch_play_test.cpp -o t && ./t
#include <cassert>
#include <cstdio>
#include <cstring>

#include "../touch_play.h"

using rudra::TouchPlay;
using rudra::TouchView;

// A room of 16x14 blocks: 0 wall, 1 floor. The player walks 16 frames a block, 8 with B.
struct Room {
  uint8_t grid[16 * 14] = {}, rules[4] = {0x03, 0x00, 0x01, 0x0f}, wram[0x2000] = {};
  int col = 2, row = 2, x = 0, y = 0, dx = 0, dy = 0, looks = -1, asked = 0;
  TouchView view;
  TouchPlay play;
  Room() {
    for (int r = 1; r < 13; ++r) for (int c = 1; c < 15; ++c) grid[r * 16 + c] = 1;
    view.map = true;
    view.scene = 100;
    view.w = 16, view.h = 14;
    view.grid = grid;
    view.rules = rules;
    x = col * 256, y = row * 256;
  }
  void person(int c, int r) {
    wram[0x130b] = 0x40, wram[0x130d] = (uint8_t)c, wram[0x130f] = (uint8_t)r;
    grid[r * 16 + c] = 1;
  }
  void frame() {
    wram[0x120c] = x & 255, wram[0x120d] = x >> 8, wram[0x120e] = y & 255, wram[0x120f] = y >> 8;
    const uint32_t b = play.step(view, wram, false);
    if (b & TouchPlay::kA) ++asked;
    if (!(x & 255) && !(y & 255)) {
      dx = b & TouchPlay::kRight ? 1 : b & TouchPlay::kLeft ? -1 : 0;
      dy = dx ? 0 : b & TouchPlay::kDown ? 1 : b & TouchPlay::kUp ? -1 : 0;
      if (dx || dy) looks = dy < 0 ? 0 : dy > 0 ? 1 : dx < 0 ? 2 : 3;
      const int c = (x >> 8) + dx, r = (y >> 8) + dy;
      if (!grid[r * 16 + c] || (wram[0x130b] && wram[0x130d] == c && wram[0x130f] == r)) dx = dy = 0;
    }
    const int pace = b & TouchPlay::kB ? 32 : 16;
    const auto go = [&](int& at, int d) {
      if (!d) return;
      const int next = at + d * pace;
      at = (at & 255) && (next >> 8) != (at >> 8) && d > 0 ? (at | 255) + 1 : (at & 255) && (next & ~255) != (at & ~255) ? at & ~255 : next;
    };
    go(x, dx);
    go(y, dy);
  }
  void touch(int c, int r) {
    play.down(c * 16 + 8, r * 16 + 8);
    frame();
    play.up();
    for (int i = 0; i < 600; ++i) frame();
  }
};

int main() {
  {
    Room a;
    a.touch(12, 9);
    assert(a.x == 12 * 256 && a.y == 9 * 256 && !a.asked && !a.play.walking());
  }
  {  // around a wall
    Room a;
    for (int r = 1; r < 12; ++r) a.grid[r * 16 + 6] = 0;
    a.touch(10, 2);
    assert(a.x == 10 * 256 && a.y == 2 * 256);
  }
  {  // someone: beside, looking there, and one A
    Room a;
    a.person(8, 5);
    a.touch(8, 5);
    assert(a.x == 8 * 256 && a.y == 6 * 256 && a.looks == 0 && a.asked == 4);
  }
  {  // no way in: as near as possible
    Room a;
    for (int r = 1; r < 13; ++r) a.grid[r * 16 + 6] = 0;
    a.touch(12, 2);
    assert(a.x == 5 * 256);
  }
  {  // what is being said, and the button
    Room a;
    a.view.map = false;
    a.play.down(100, 200);
    assert(a.play.step(a.view, a.wram, false) == TouchPlay::kA);
    a.play.drop();
    a.play.menu();
    assert(a.play.step(a.view, a.wram, false) == TouchPlay::kB);
    a.play.drop();
    a.view.map = true;
    a.play.menu();
    assert(a.play.step(a.view, a.wram, false) == TouchPlay::kX);
  }
  for (const bool longer : {false, true}) {  // a list: the hand goes down three lines; A, or Y after a while
    Room a;
    a.view = {};
    a.view.cursor = 1, a.view.x = 24, a.view.y = 30;
    a.play.down(60, 78);
    uint32_t last = 0, pressed = 0;
    for (int i = 0; i < 200; ++i) {
      if (i == (longer ? 40 : 3)) a.play.up();
      const uint32_t b = a.play.step(a.view, a.wram, false), fresh = b & ~last;
      if (fresh & TouchPlay::kDown) a.view.y += 16;
      if (fresh & (TouchPlay::kA | TouchPlay::kY)) pressed |= fresh;
      last = b;
    }
    assert(a.view.y == 78 && pressed == (longer ? TouchPlay::kY : TouchPlay::kA));
  }
  std::puts("ok");
}
