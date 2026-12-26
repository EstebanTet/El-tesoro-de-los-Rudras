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
    view.map = view.free = true;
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

// A question in a text: the answer touched is the one accepted, wherever the arrow was.
static int answered(int answers, int start, int x, int y, int swipe = 0) {
  static uint8_t wram[0x20000];
  TouchView v;
  v.answers = answers, v.answer = start, v.answersY = 189;
  TouchPlay play;
  play.down(x, y);
  uint32_t before = 0;
  for (int i = 0; i < 90; ++i) {
    if (i == 3) play.move(x, y + swipe);
    if (i == 5) play.up();
    const uint32_t b = play.step(v, wram, false), now = b & ~before;
    before = b;
    if (now & TouchPlay::kA) return v.answer;
    if ((now & TouchPlay::kDown) && v.answer < answers - 1) ++v.answer;
    if ((now & TouchPlay::kUp) && v.answer) --v.answer;
  }
  return -1 - v.answer;  // none accepted
}
static void questions() {
  for (int n : {2, 3}) for (int from = 0; from < n; ++from) {
    for (int to = 0; to < n; ++to) for (int dy : {-7, 0, 7}) assert(answered(n, from, 100, 189 + 16 * to + dy) == to);
    assert(answered(n, from, 100, 173) == -1 - from);  // the question itself
    assert(answered(n, from, 100, 60) == -1 - from);
    assert(answered(n, from, -20, 189) == -1 - from);
  }
  assert(answered(3, 1, 100, 189, -40) == -3 && answered(3, 1, 100, 189, 40) == -1);  // a swipe only moves the arrow
}

// With one screen, the map gives way to the game, which forgets the finger, in the same frame a place is asked for.
static void fromThePanel() {
  for (bool forgets : {false, true}) {
    Room r;
    r.frame();
    if (forgets) r.play.drop();
    r.play.travel(r.view, r.wram, 10, 9);
    for (int i = 0; i < 600; ++i) r.frame();
    assert(r.x == 10 * 256 && r.y == 9 * 256);
  }
}

// A bridge (15) joins what is above (2) and is closed from below (1); a block with $10 lets in from any side.
static void bridges() {
  for (int level : {1, 2}) {
    Room r;
    static uint8_t rules[] = {0x03, 0x00, 0x02, 0x0f, 0x0f, 0x0f, 0x01, 0x0f, 0x10, 0x00};
    r.view.rules = rules;
    for (int y = 0; y < 14; ++y) r.grid[y * 16 + 6] = 0;
    for (int y = 0; y < 14; ++y) for (int x = 0; x < 6; ++x) if (r.grid[y * 16 + x]) r.grid[y * 16 + x] = level == 2 ? 1 : 3;
    r.grid[5 * 16 + 6] = 2, r.grid[5 * 16 + 7] = 2, r.grid[5 * 16 + 9] = 4;
    r.touch(12, 5);
    assert((r.x == 12 * 256 && r.y == 5 * 256) == (level == 2));
  }
}

// People of the list who are no longer there do not close the way; what the game has as taken does.
static void ghosts() {
  for (bool there : {false, true}) {
    Room r;
    static uint8_t taken[16 * 14];
    std::memset(taken, 0, sizeof taken);
    for (int y = 0; y < 14; ++y) r.grid[y * 16 + 6] = 0;
    r.person(6, 5);
    if (there) taken[5 * 16 + 6] = 1;
    r.view.taken = taken;
    r.play.down(9 * 16 + 8, 5 * 16 + 8);
    r.frame();
    r.play.up();
    r.wram[0x130b] = there ? 0x40 : 0;  // the room stops only at who is there
    for (int i = 0; i < 60; ++i) {
      r.frame();
    }
    assert((r.x >= 6 * 256) == !there);
  }
}

// A block marked as a door in the middle of the only way is crossed; with another way, it is not.
static void marks() {
  for (bool other : {false, true}) {
    Room r;
    static uint8_t rules[] = {0x03, 0x00, 0x01, 0x0f, 0x00, 0x4f};
    r.view.rules = rules;
    for (int y = 0; y < 14; ++y) r.grid[y * 16 + 6] = 0;
    r.grid[5 * 16 + 6] = 2;
    if (other) r.grid[11 * 16 + 6] = 1;
    bool crossed = false;
    r.play.down(9 * 16 + 8, 5 * 16 + 8);
    r.frame();
    r.play.up();
    for (int i = 0; i < 600; ++i) r.frame(), crossed |= r.x >> 8 == 6 && r.y >> 8 == 5;
    assert(r.x == 9 * 256 && r.y == 5 * 256 && crossed == !other);
  }
}

int main() {
  marks();
  ghosts();
  questions();
  bridges();
  fromThePanel();
  // Any size of map, anywhere the player is and wherever the camera is: every block that is
  // seen is the one that is touched, also when the place of the camera has gone round.
  for (int w : {16, 24, 32, 64, 96}) for (int h : {14, 16, 48, 64}) {
    std::vector<uint8_t> grid(w * h, 1);
    const uint8_t rules[4] = {0, 0, 0, 0x0f};
    for (int mx : {0, 1, w / 2, w - 1}) for (int my : {0, 1, h / 2, h - 1}) for (int aside : {-24, 0, 24}) {
      TouchView v;
      v.map = v.free = true, v.scene = 100, v.w = w, v.h = h, v.grid = grid.data(), v.rules = rules;
      const int left = mx * 16 - 120 + aside, top = my * 16 - 104 + aside;
      v.left = (left + w * 16) % (w * 16), v.top = (top + h * 16) % (h * 16);
      for (int cx = std::max(0, mx - 5); cx <= std::min(w - 1, mx + 5); ++cx) {
        const int cy = my ? my - 1 : 1;
        uint8_t ram[0x2000] = {};
        int x = mx, y = my;
        TouchPlay play;
        auto frame = [&](int f) {  // a block at once, and time to see it
          ram[0x120d] = (uint8_t)x, ram[0x120f] = (uint8_t)y;
          const uint32_t b = play.step(v, ram, false);
          if (f % 4 || !(b & 0xf0)) return;
          x += b & TouchPlay::kRight ? 1 : b & TouchPlay::kLeft ? -1 : 0;
          y += b & TouchPlay::kDown ? 1 : b & TouchPlay::kUp ? -1 : 0;
          assert(x >= 0 && y >= 0 && x < w && y < h);
        };
        frame(1);
        play.down(cx * 16 + 8 - left, cy * 16 + 8 - top);
        frame(1);
        play.up();
        for (int f = 0; f < 120; ++f) frame(f);
        assert(x == cx && y == cy);
      }
    }
  }
  {  // above a chest is the floor; above someone, their head
    Room a, b;
    a.person(6, 6), b.person(6, 6);
    a.wram[0x130b] |= 1;
    a.touch(6, 5), b.touch(6, 5);
    assert(a.x == 6 * 256 && a.y == 5 * 256 && !a.asked);
    assert(b.asked > 0);
  }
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
  {  // the keyboard: L, O, A and the first option typed without waiting, each at one push
    Room a;
    a.view = {};
    a.view.cursor = 2, a.view.x = 30, a.view.y = 62;
    a.wram[0xbbd] = 0x80;
    const int fingers[4][2] = {{44, 76}, {96, 80}, {30, 60}, {210, 46}};
    std::vector<int> typed;
    uint32_t last = 0;
    int pushes = 0;
    for (int i = 0; i < 120; ++i) {
      if (i < 12 && i % 3 == 0) a.play.down(fingers[i / 3][0], fingers[i / 3][1]);
      if (i < 12 && i % 3 == 1) a.play.up();
      const uint32_t b = a.play.step(a.view, a.wram, false), fresh = b & ~last;
      uint8_t& key = a.wram[0xbbd];
      if (fresh & 0xf0) ++pushes;
      if (fresh & TouchPlay::kRight) ++key;
      if (fresh & TouchPlay::kLeft) --key;
      if (fresh & TouchPlay::kUp) --key;
      if (a.wram[0xbbe]) a.view.cursor = 1, a.view.x = 200, a.view.y = 46 + 16 * key;
      else a.view.cursor = 2, a.view.x = 30 + 16 * ((key - 0x80) % 5), a.view.y = 62 + 16 * ((key - 0x80) / 5);
      if (fresh & TouchPlay::kA) typed.push_back(a.wram[0xbbe] << 8 | key);
      last = b;
    }
    assert((typed == std::vector<int>{0x86, 0x89, 0x80, 0x100}) && pushes <= 4);
  }
  {  // from the panel's map: it goes, on again after a battle, and through the stillness before it
    for (const int still : {0, 40}) {
      Room a;
      a.frame();
      a.play.travel(a.view, a.wram, 13, 11);
      assert(a.play.trip() == 1);
      const auto battle = [&](int at) {
        for (int i = 0; i < at; ++i) a.frame();
        while ((a.x | a.y) & 255) a.frame();
        for (int i = 0; i < still; ++i) a.play.step(a.view, a.wram, false);
        const TouchView world = a.view;
        a.view = {};
        for (int i = 0; i < 200; ++i) a.play.step(a.view, a.wram, i > 60);
        assert(a.play.trip() == 1);
        a.view = world;
      };
      battle(60);
      battle(60);
      for (int i = 0; i < 600; ++i) a.frame();
      assert(a.x >> 8 == 13 && a.y >> 8 == 11 && a.play.trip() == 0);
    }
  }
  {  // no way there: as near as possible, and it says so
    Room a;
    for (int r = 0; r < 14; ++r) a.grid[r * 16 + 8] = 0;
    a.frame();
    a.play.travel(a.view, a.wram, 12, 2);
    assert(a.play.trip() == 2);
    for (int i = 0; i < 700; ++i) a.frame();
    assert(a.x >> 8 == 7 && a.y >> 8 == 2 && a.play.trip() == 0);
  }
  {  // out in the world the ground has other rules, and a block that is not one of a door is not one
    Room a;
    a.view.scene = 1;
    for (int c = 3; c < 13; ++c) a.grid[2 * 16 + c] = 1 + c % 2 * 2;
    uint8_t rules[8] = {0x04, 0x00, 0x08, 0x00, 0x01, 0x80, 0x10, 0x00};
    a.view.rules = rules;
    for (int c = 3; c < 13; ++c) for (int r = 1; r < 13; ++r) if (r != 2) a.grid[r * 16 + c] = 0;
    a.grid[2 * 16 + 6] = 2;
    a.frame();
    a.play.travel(a.view, a.wram, 12, 2);
    assert(a.play.trip() == 1);
    for (int i = 0; i < 700; ++i) a.frame();
    assert(a.x >> 8 == 12);
  }
  {  // the finger is lifted while the character follows it: on to the last place
    Room a;
    a.play.down(5 * 16 + 8, 2 * 16 + 8);
    for (int i = 0; i < 20; ++i) a.frame();
    a.play.move(12 * 16 + 8, 2 * 16 + 8);
    for (int i = 0; i < 40; ++i) a.frame();
    a.play.up();
    for (int i = 0; i < 400; ++i) a.frame();
    assert(a.x >> 8 == 12 && a.y >> 8 == 2);
  }
  std::puts("ok");
}
