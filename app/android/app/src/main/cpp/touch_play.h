// Plays with a finger on the picture: turns touches into the buttons of the game.
//
//   On a map       walks to where it is touched, block by block. Someone or something that is
//                  in the way: goes beside it, looks at it and presses A. A finger that moves or
//                  stays is followed, and where it is lifted is where one goes. In the world a town
//                  is all of its blocks, and a touch right beside it is also for it. After a
//                  battle one goes on. travel(): the same from the map of the panel.
//   With a cursor  (menus, shops, names, battle) takes the game's own cursor to what is touched
//                  and presses A, or Y with a long touch. Nobody sees it go (hurry, in dsnes_emu.cpp). A swipe is a push of the pad that way.
//   Its keyboard   (names and mantras) types each key at once, however fast they come: the
//                  cursor jumps there. $7E0BBD is the key, or the option at the right with
//                  $7E0BBE at 1. $7E0BCD is the place in the word: a touch on the word takes it
//                  there, and it begins after the last letter.
//   List of mantras to write ($7E0BC8 at 2): there A only picks a word up, to swap it with
//                  another, and a second A opens it. A touch gives both. Y picks it up to copy it
//                  ($7E0BDA at 2; 1 with A) and a touch on another line leaves it there.
//   A question     in the text, with two or three answers and a small arrow, that is not the
//                  cursor above: takes the arrow to the answer touched and presses A.
//   Anything else  A: goes on with what is being said.
//
// Blocks, 16 bits each: $7F8400 + tiles of the layer + block * 2.
//   Rooms: $0200 can be entered going right, $0100 left, $0400 up, $0800 down; the low two bits
//   are the height, and from 1 to 2 only a block with 0 leads. The world: $0001, $0008 and $0010
//   can be walked: three kinds of ground.
//   $4000 (rooms) and $8400 (world, both bits) take somewhere else.
// The player at $7E1200 and everyone else from $7E1300, 48 bytes each: +$00 the next one, 0
// for the last; +$06 bit 2 if they have gone; +$0B bit 6 if one can bump into it, bit 0 for a chest; +$0C column and +$0E row, in 1/256 of a block.
// A step takes 16 frames, 8 with B, and the game reads the pad for the next one as it ends: so
// one always thinks from the block that is being entered.
#pragma once

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <functional>
#include <queue>
#include <set>
#include <utility>
#include <vector>

namespace rudra {

// What is on screen (wide_map.cpp). Pixels of the game's picture, 256x224.
struct TouchView {
  bool map = false;    // a map that can be walked, with nothing over it
  bool free = false;   // and it is the player who walks: the game's menu can be opened
  int scene = 0;
  int w = 0, h = 0;    // blocks
  int left = 0, top = 0;  // pixel of the map at the corner of the screen
  const uint8_t* grid = nullptr;
  const uint8_t* rules = nullptr;
  const uint8_t* taken = nullptr;  // one byte each: how many people or things are there; null when not known
  int cursor = 0;      // 0 none, 1 the hand, 2 the frame around a letter, 3 the hand to the left (an enemy)
  int x = 0, y = 0;    // what the cursor points at
  int arrows[2][2] = {{-99, -99}, {-99, -99}};  // those that turn the page: left and right
  uint8_t ink[256] = {};  // columns with something written, in the line of the cursor
  const uint32_t* pixels = nullptr;  // the picture, 1024 a line; `wide` points for each pixel
  int wide = 1;
  int answers = 0;     // of the question being asked, or 0
  int answer = 0;      // where the arrow is, from 0
  int answersY = 0;    // middle of the first one; there are 16 from each to the next
};

class TouchPlay {
 public:
  static constexpr uint32_t kB = 1 << 0, kY = 1 << 1, kUp = 1 << 4, kDown = 1 << 5, kLeft = 1 << 6, kRight = 1 << 7, kA = 1 << 8, kX = 1 << 9, kL = 1 << 10;

  void down(int x, int y) { now_ = {x, y}; from_ = now_; finger_ = true; fresh_ = true; held_ = 0; age_ = -1; }
  void move(int x, int y) { now_ = {x, y}; }
  void up() { if (finger_) lifted_ = true; finger_ = false; }
  // How long the finger has been there, or was, in milliseconds: the game may be running faster.
  void age(int ms) { age_ = ms; }
  // The floating button: the game's menu, or back out of one.
  void menu() { menu_ = true; }
  void drop() { *this = TouchPlay(); }
  bool walking() const { return mode_ == Mode::kWalk; }
  // In a battle on the way, to go on after it.
  bool waiting() const { return wait_; }
  void sees(bool fighting) { fought_ |= wait_ && fighting; }

  // To a block of the map one is in, however far, or to a door within two blocks of it.
  void travel(const TouchView& v, const uint8_t* wram, int x, int y) {
    watch(wram);  // it may have just forgotten where the player is: see drop()
    if (!v.map || !inside(v, me_)) return;
    stop();
    held_ = 0;
    touched_ = What::kNothing;
    act_ = false;
    trip_ = true;
    set(v, wram, beside(v, {x, y}, 2));
  }
  // The blocks of a room where one can walk from (x, y), without going through a door.
  static std::vector<uint8_t> walkable(const TouchView& v, int x, int y) {
    std::vector<uint8_t> out((size_t)v.w * v.h, 0);
    if (!v.map || !inside(v, {x, y})) return out;
    std::vector<uint8_t> been(out.size() * kHeights, 0);
    std::vector<std::pair<Cell, int>> next{{{x, y}, heightAt(v, {x, y}, 2)}};
    out[(size_t)y * v.w + x] = 1;
    while (!next.empty()) {
      const auto [c, h] = next.back();
      next.pop_back();
      for (int d = 0; d < 4; ++d) {
        const Cell n{c.first + dx(d), c.second + dy(d)};
        const int to = inside(v, n) ? enters(v, height(h), n, d) : -1;
        const size_t at = (size_t)n.second * v.w + n.first;
        if (to < 0 || been[at * kHeights + kind(to)]) continue;
        been[at * kHeights + kind(to)] = out[at] = 1;
        if (!leads(v, n)) next.push_back({n, kind(to)});
      }
    }
    return out;
  }
  // 0 not travelling, 1 there, 2 as near as one gets.
  int trip() const { return !trip_ || !(walking() || wait_ || over_ > 0) ? 0 : near_ ? 2 : 1; }
  std::pair<int, int> goal() const { return goal_; }
  // The cursor is on its way to what was touched: those frames need not be seen.
  bool pointing() const { return mode_ == Mode::kPoint; }

  // Buttons for this frame.
  uint32_t step(const TouchView& now, uint8_t* wram, bool fighting) {
    if (now.cursor) blink_ = kBlink, cursor_ = now;
    else if (blink_ > 0 && !now.map) --blink_;
    else blink_ = 0;
    const TouchView& v = blink_ > 0 ? cursor_ : now;  // in battle the hand comes and goes
    if (finger_) ++held_;
    watch(wram);
    sees(fighting);
    // Before a battle the character stands still for a moment, as if there were a wall: it was not the end.
    if (over_ > 0 && (walking() || --over_ == 0 || !now.map)) {
      if (!walking() && !now.map && !now.cursor) wait_ = true, fought_ = false, back_ = 0;
      over_ = 0;
    }
    if (wait_ && now.map) goOn(now, wram);
    keyboard(v, wram);
    if (menu_) {
      menu_ = false;
      typed_.clear();
      stop();
      if (v.map) wait_ = false;
      return press(v.map ? kX : kB);
    }
    if (fresh_) {
      fresh_ = false;
      if (mode_ != Mode::kType) stop();
      touched_ = now.answers ? What::kAnswer : v.cursor ? What::kCursor : v.map ? What::kMap : What::kRest;
      if (touched_ == What::kMap) plan(v, wram, now_);
      if (touched_ == What::kRest) press(kA);
    }
    if (lifted_) {
      lifted_ = false;
      if (touched_ == What::kCursor && v.cursor && !type(v)) point(v, wram);
      if (touched_ == What::kAnswer && now.answers) pick(now);
      touched_ = What::kNothing;
    } else if (finger_ && touched_ == What::kCursor && longTouch() && v.cursor && !keys_ && !moved()) {
      point(v, wram);  // a long touch is seen to work without lifting the finger
      touched_ = What::kNothing;
    } else if (finger_ && touched_ == What::kMap && (longTouch() || moved()) && held_ % 8 == 0 && v.map) {
      plan(v, wram, now_, true);
    }
    if (hold_ > 0) return --hold_, button_;
    if (rest_ > 0) return --rest_, 0;
    if (again_ > 0) {
      --again_;
      if (v.cursor != 1 || v.x != x_ || v.y != y_ || !writing(wram)) again_ = 0;
      else if (wram[kPicked] == 1) return again_ = 0, press(kA);
    }
    switch (mode_) {
      case Mode::kWalk: return walk(v, wram);
      case Mode::kPoint: return follow(v, wram, fighting);
      case Mode::kType: return strike(v, wram);
      case Mode::kAnswer: return reply(now);
      default: return 0;
    }
  }

 private:
  using Cell = std::pair<int, int>;
  enum class Mode { kNothing, kWalk, kPoint, kType, kAnswer };
  enum class What { kNothing, kMap, kCursor, kAnswer, kRest };
  static constexpr int kRun = 3;  // blocks from which it is worth running
  static constexpr int kSwipe = 24, kBlink = 14, kLong = 30, kLongMs = 500, kWorldScenes = 10;
  static constexpr int kFeet = 0x19;
  static constexpr int kBeside = 5;  // of find(): right beside what was touched
  static constexpr int kStuck = 10;  // frames against something before looking for another way

  static constexpr int dx(int d) { return d == 0 ? 0 : d == 1 ? 0 : d == 2 ? -1 : 1; }
  static constexpr int dy(int d) { return d == 0 ? -1 : d == 1 ? 1 : 0; }
  static constexpr uint32_t pad(int d) { return kUp << d; }  // up, down, left, right

  uint32_t press(uint32_t button, int hold = 4, int rest = 8) {
    button_ = button;
    hold_ = hold - 1;
    rest_ = rest;
    return button;
  }
  void stop() { mode_ = Mode::kNothing; hold_ = rest_ = again_ = 0; walls_.clear(); }

  // ---- the map ----

  // Where the player is, or is about to be.
  void watch(const uint8_t* wram) {
    const int x = wram[0x120c] | wram[0x120d] << 8, y = wram[0x120e] | wram[0x120f] << 8;
    const int mx = x - spot_.first, my = y - spot_.second;
    still_ = mx || my ? 0 : still_ + 1;
    if (std::abs(mx) > 256 || std::abs(my) > 256) goes_ = {0, 0};
    else if (mx || my) goes_ = {mx, my};
    spot_ = {x, y};
    me_ = {(x + (goes_.first > 0 ? 255 : 0)) >> 8, (y + (goes_.second > 0 ? 255 : 0)) >> 8};
    moving_ = (x & 255) || (y & 255);
  }

  static int rule(const TouchView& v, const Cell& c) {
    const uint8_t* r = v.rules + v.grid[c.second * v.w + c.first] * 2;
    return r[0] | r[1] << 8;
  }
  static bool inside(const TouchView& v, const Cell& c) { return c.first >= 0 && c.second >= 0 && c.first < v.w && c.second < v.h; }
  // As the game does it ($C1:34FA in a room, $C1:34E4 in the world). It remembers at what height one is, in $0E41: 0 on
  // stairs, 1 below, 2 above. A block marked 15 is a bridge: it keeps the height of whoever comes, except from below.
  // Gives the height after going in to `to`, or -1 when it does not let in.
  static int enters(const TouchView& v, int height, const Cell& to, int d) {
    const int a = rule(v, to), level = a & 15;
    if (v.scene < kWorldScenes) return a & kFeet ? 0 : -1;
    static constexpr int way[4] = {0x400, 0x800, 0x100, 0x200};
    if (!(a & (way[d] | 0x10))) return -1;
    switch (level) {
      case 0: case 8: return level;
      case 1: case 2: case 9: case 10: return !(height & 3) || (height & level & 3) ? level : -1;
      case 6: case 14: return height & 2 ? level : -1;
      case 15: return height == 1 ? -1 : height;
      default: return -1;
    }
  }
  static constexpr int kHeights = 4;
  static int kind(int height) { return height == 9 ? 3 : height & 3; }  // those that go on in different ways
  static int height(int kind) { return kind == 3 ? 9 : kind; }
  // Of someone standing in a block; `kept` is the one the game remembers.
  static int heightAt(const TouchView& v, const Cell& c, int kept) {
    const int level = rule(v, c) & 15;
    return kind(v.scene < kWorldScenes ? 0 : level == 15 ? kept : level);
  }
  static bool leads(const TouchView& v, const Cell& c) {
    return v.scene < kWorldScenes ? (rule(v, c) & 0x8400) == 0x8400 : (rule(v, c) & 0x4040) != 0;  // $40: a door that is shut, and opens on walking into it
  }

  static std::vector<Cell> people(const uint8_t* wram, const Cell& me, bool tall = false) {
    std::vector<Cell> out;
    for (int at = 0x1300; at < 0x18d0; at += 0x30) {
      const Cell c{wram[at + 13], wram[at + 15]};
      if ((wram[at + 11] & 0x40) && !(wram[at + 6] & 4) && c != me && !(tall && (wram[at + 11] & 1))) out.push_back(c);
      if (!(wram[at] | wram[at + 1])) break;
    }
    return out;
  }

  // The blocks where the game lets nobody else in. In a place with nobody, the list of people still has
  // those of the place before.
  std::vector<Cell> taken(const TouchView& v, const uint8_t* wram, const Cell& me) const {
    if (!v.taken) return people(wram, me);
    std::vector<Cell> out;
    for (int i = 0; i < v.w * v.h; ++i) {
      const Cell c{i % v.w, i / v.w};
      // The player is there too, and in the middle of a step, in two of them.
      const bool own = std::abs(c.first * 256 - spot_.first) < 256 && std::abs(c.second * 256 - spot_.second) < 256;
      if (v.taken[i] && c != me && !own) out.push_back(c);
    }
    return out;
  }

  // A door within `far` blocks of one where nobody can walk; if there is none, the same block.
  static Cell beside(const TouchView& v, const Cell& c, int far) {
    if (inside(v, c) && (v.scene < kWorldScenes ? enters(v, 0, c, 0) >= 0 : (rule(v, c) & 0xf10) != 0)) return c;
    Cell best = c;
    int least = 1 << 30;
    for (int y = -far; y <= far; ++y) {
      for (int x = -far; x <= far; ++x) {
        const Cell n{c.first + x, c.second + y};
        if (!inside(v, n) || !leads(v, n) || x * x + y * y >= least) continue;
        best = n;
        least = x * x + y * y;
      }
    }
    return best;
  }

  void set(const TouchView& v, const uint8_t* wram, const Cell& goal) {
    goal_ = goal;
    scene_ = v.scene;
    // In the world the blocks of a door that touch are the same place.
    doors_.clear();
    if (inside(v, goal) && leads(v, goal)) doors_.push_back(goal);
    for (size_t i = 0; v.scene < kWorldScenes && i < doors_.size(); ++i) {
      const Cell c = doors_[i];
      for (int k = 0; k < 9; ++k) {
        const Cell n{c.first + k % 3 - 1, c.second + k / 3 - 1};
        if (inside(v, n) && leads(v, n) && std::find(doors_.begin(), doors_.end(), n) == doors_.end()) doors_.push_back(n);
      }
    }
    walls_.clear();
    tries_ = pushing_ = 0;
    patience_ = 6;
    wait_ = false;
    mode_ = Mode::kWalk;
    route(v, wram, me_);
    at_ = me_;
  }

  // The map is back: on after a battle, from the same place. After anything else, not.
  void goOn(const TouchView& v, const uint8_t* wram) {
    if (!fought_ || v.scene != scene_ || std::abs(me_.first - at_.first) + std::abs(me_.second - at_.second) > 1) {
      if (++back_ > 30 || v.scene != scene_) wait_ = false;  // the battle may be about to begin
      return;
    }
    if (!v.free || ++back_ < 12) return;
    set(v, wram, goal_);
  }

  // The way to `goal_` or as near as one gets. False: already there.
  bool route(const TouchView& v, const uint8_t* wram, const Cell& me) {
    blocked_ = false;
    from_height_ = heightAt(v, me, wram[0xe41] & 15);
    const auto there = taken(v, wram, me);
    find(v, me, there);
    // In a room, some of the blocks marked as doors lead nowhere: they only tell the story that one has come by. They
    // are left alone unless there is no other way to what was touched.
    if (near_ && v.scene >= kWorldScenes) {
      const auto way = way_;
      const int least = least_;
      find(v, me, there, true);
      if (least_ > kBeside || least_ >= least) way_ = way, least_ = least, near_ = true;
    }
    if (near_ && patience_ > 0) {  // is it only that someone stands in the way?
      const auto way = way_;
      const auto walls = walls_;
      walls_.clear();
      const auto others = taken(v, wram, me);
      if (std::find(others.begin(), others.end(), goal_) == others.end()) find(v, me, {}), blocked_ = !near_;
      near_ = true;
      way_ = way;
      walls_ = walls;
    }
    return !way_.empty();
  }

  void find(const TouchView& v, const Cell& me, const std::vector<Cell>& others, bool through = false) {
    auto there = [&](const Cell& c) { return c == goal_ || std::find(doors_.begin(), doors_.end(), c) != doors_.end(); };
    // By block and direction of arrival; turning costs a little, to go straight.
    struct Mark { int cost = 1 << 30; int from = -1; };
    // And by height: the same block may be crossed over a bridge and under it.
    constexpr int kEach = 4 * kHeights;
    std::vector<Mark> marks(v.w * v.h * kEach);
    std::priority_queue<std::pair<int, int>, std::vector<std::pair<int, int>>, std::greater<>> next;
    auto id = [&](const Cell& c, int h, int d) { return ((c.second * v.w + c.first) * kHeights + h) * 4 + d; };
    // As near as possible; in the same line, to look at it, and better from below: shelves and
    // signs are read so. Behind a counter, two blocks away.
    auto far = [&](const Cell& c) {
      const int x = std::abs(c.first - goal_.first), y = std::abs(c.second - goal_.second);
      return (x + y) * 4 + (x && y ? 2 : 0) + (x || c.second < goal_.second ? 1 : 0);
    };
    int best = -1, least = far(me);
    for (int d = 0; d < 4; ++d) {
      marks[id(me, from_height_, d)].cost = 0;
      next.push({0, id(me, from_height_, d)});
    }
    while (!next.empty()) {
      const auto [cost, k] = next.top();
      next.pop();
      if (cost > marks[k].cost) continue;
      const int block = k / kEach;
      const Cell c{block % v.w, block / v.w};
      if (there(c)) { best = k, least = 0; break; }
      if (far(c) < least) best = k, least = far(c);
      if (c != me && leads(v, c) && !through) continue;  // from there one is somewhere else
      for (int d = 0; d < 4; ++d) {
        const Cell n{c.first + dx(d), c.second + dy(d)};
        const int h = inside(v, n) ? enters(v, height(k / 4 % kHeights), n, d) : -1;
        if (h < 0 || walls_.count({block, d}) || (leads(v, n) && !there(n) && !through)) continue;
        if (std::find(others.begin(), others.end(), n) != others.end()) continue;
        const int all = cost + 10 + (d == k % 4 ? 0 : 3) + (leads(v, n) && !there(n) ? 500 : 0), to = id(n, kind(h), d);
        if (all >= marks[to].cost) continue;
        marks[to] = {all, k};
        next.push({all, to});
      }
    }
    near_ = least > 0;
    least_ = least;
    way_.clear();
    for (int k = best; k >= 0 && marks[k].from >= 0; k = marks[k].from) way_.push_back(k % 4);
  }

  void plan(const TouchView& v, const uint8_t* wram, const Cell& where, bool following = false) {
    const Cell me = me_;
    if (!inside(v, me)) return;
    // Beside the edge of a map the camera sees past it, and its place goes round. The player is
    // always on the picture: of the places it can be, the one that has them nearest the middle.
    // The block may then be outside the map, as what is seen there.
    auto corner = [](int at, int player, int size, int middle) {
      while (player - at > middle + size / 2) at += size;
      while (player - at < middle - size / 2) at -= size;
      return at;
    };
    Cell c{(where.first + corner(v.left, spot_.first / 16, v.w * 16, 128)) >> 4,
           (where.second + corner(v.top, spot_.second / 16, v.h * 16, 112)) >> 4};
    // Someone is two blocks tall: a touch on the head is also for them.
    // A chest is only one.
    const auto others = people(wram, me), tall = people(wram, me, true);
    auto in = [](const std::vector<Cell>& all, const Cell& x) { return std::find(all.begin(), all.end(), x) != all.end(); };
    const Cell feet{c.first, c.second + 1};
    if (!in(others, c) && in(tall, feet)) c = feet;
    if (v.scene < kWorldScenes) c = beside(v, c, 1);
    act_ = !following;
    trip_ = false;
    if (following && c == goal_ && mode_ == Mode::kWalk) return;
    set(v, wram, c);
    if (!following) moved_ = false;
  }

  uint32_t arrive(const Cell& me) {
    mode_ = Mode::kNothing;
    if (trip_ && !walls_.empty()) over_ = 90;
    const int x = goal_.first - me.first, y = goal_.second - me.second;
    if (!act_ || std::abs(x) + std::abs(y) > 2 || (x && y)) return 0;
    if (!x && !y) return press(kA);  // oneself: what is in front
    // Looks at it, and A.
    turn_ = pad(y < 0 ? 0 : y > 0 ? 1 : x < 0 ? 2 : 3);
    mode_ = Mode::kWalk;
    asks_ = 3;
    return press(turn_, 3, 10);
  }
  uint32_t walk(const TouchView& v, const uint8_t* wram) {
    if (asks_ > 0) {
      if (--asks_ == 2) return press(kA);
      asks_ = 0;
      mode_ = Mode::kNothing;
      return 0;
    }
    if (!v.map || v.scene != scene_) {
      if (++lost_ > 8 || v.scene != scene_ || v.cursor) {
        mode_ = Mode::kNothing, lost_ = 0;
        wait_ = !v.map && !v.cursor;
        fought_ = false;
        back_ = 0;
      }
      return 0;
    }
    lost_ = 0;
    const Cell me = me_;
    if (me != at_) {
      if (!way_.empty()) {
        const int d = way_.back();
        if (me == Cell{at_.first + dx(d), at_.second + dy(d)}) way_.pop_back();
        else route(v, wram, me);  // moved by something else
      }
      at_ = me;
      tries_ = pushing_ = 0;
    }
    if (way_.empty()) {
      if (moving_) return 0;  // the last step
      if (blocked_ && patience_ > 0) {  // whoever is in the way walks too
        if (still_ < 30) return 0;
        --patience_;
        still_ = 0;
        walls_.clear();
        route(v, wram, me);
        return 0;
      }
      if (me == goal_ && moved_) { mode_ = Mode::kNothing; return 0; }
      return arrive(me);
    }
    if (++pushing_ > kStuck && still_ > kStuck) {
      walls_.insert({me.second * v.w + me.first, way_.back()});
      pushing_ = 0;
      if (++tries_ > 12 || walls_.size() > 12) { mode_ = Mode::kNothing; over_ = trip_ ? 90 : 0; return 0; }
      route(v, wram, me);
      return 0;
    }
    if (moving_) moved_ = true;
    return pad(way_.back()) | (way_.size() >= kRun ? kB : 0);
  }

  // ---- the keyboard ----

  static constexpr int kPlace = 0xbcd, kEnd = 0x200;  // in the word: $200 + place, the end at most
  static constexpr int kKey = 0xbbd, kAside = 0xbbe, kRows = 9, kColumns = 10, kSide = 200;

  // Number of each key; 0 where there is none. The same in both languages.
  static int keyAt(int row, int column) {
    static constexpr uint8_t keys[kRows][kColumns] = {
        {0x7b, 0x7c, 0x7d, 0x7e, 0x7f, 0xa6, 0, 0xa7, 0, 0xa8},
        {0x80, 0x81, 0x82, 0x83, 0x84, 0xa9, 0xaa, 0xab, 0xac, 0xad},
        {0x85, 0x86, 0x87, 0x88, 0x89, 0xae, 0xaf, 0xb0, 0xb1, 0xb2},
        {0x8a, 0x8b, 0x8c, 0x8d, 0x8e, 0xb3, 0xb4, 0xb5, 0xb6, 0xb7},
        {0x8f, 0x90, 0x91, 0x92, 0x93, 0xb8, 0xb9, 0xba, 0xbb, 0xbc},
        {0x94, 0x95, 0x96, 0x97, 0x98, 0xbd, 0xbe, 0xbf, 0xc0, 0xc1},
        {0x99, 0x9a, 0x9b, 0x9c, 0x9d, 0xcb, 0, 0xc7, 0, 0x7a},
        {0x9e, 0, 0x9f, 0, 0xa0, 0xc8, 0, 0xc9, 0, 0xca},
        {0xa1, 0xa2, 0xa3, 0xa4, 0xa5, 0xc2, 0xc3, 0xc4, 0xc5, 0xc6}};
    return keys[row][column];
  }
  static int columnX(int column) { return column < 5 ? 30 + 16 * column : 38 + 16 * column; }

  // Whether the keyboard is on screen, and at which height: its first line is `keys_`.
  // It is known by the frame, that is where the number of its key says; it stays known with
  // the hand in the options at the right.
  void keyboard(const TouchView& v, const uint8_t* wram) {
    if (v.map) keys_ = 0;
    if (!v.cursor) return;
    if (v.cursor == 2 && !wram[kAside]) {
      for (int r = 0; r < kRows; ++r) {
        for (int c = 0; c < kColumns; ++c) {
          if (keyAt(r, c) != wram[kKey] || columnX(c) != v.x) continue;
          const int first = v.y - 16 * r;
          if (first != kNames && first != kMantras) continue;
          if (!keys_ && first == kMantras && !wram[kPlace]) {  // just opened, before the first letter
            typed_.assign(1, kEnd + 0xff);
            mode_ = Mode::kType;
            struck_ = 0;
          }
          keys_ = first;
        }
      }
    } else if (keys_ && !(v.cursor == 1 && wram[kAside] == 1 && v.x == kSide && v.y == keys_ + 16 * wram[kKey])) {
      if (mode_ != Mode::kType && ++elsewhere_ > 8) keys_ = 0;
      return;
    }
    elsewhere_ = 0;
  }

  static bool written(const TouchView& v, int x, int y) {
    if (!v.pixels) return true;
    for (int j = std::max(0, y - 5); j <= std::min(223, y + 5); ++j) {
      for (int i = x - 5; i <= x + 5; ++i) if ((v.pixels[j * 1024 + i * v.wide] >> 8 & 255) > 130) return true;
    }
    return false;
  }

  // The key under the finger goes to the queue. False: that is not for the keyboard.
  bool type(const TouchView& v) {
    if (!keys_ || elsewhere_) return false;
    if (std::max(std::abs(now_.first - from_.first), std::abs(now_.second - from_.second)) >= kSwipe) return mode_ == Mode::kType;
    const int row = (now_.second - keys_ + 8) >> 4;
    int key = -1;
    // The word being written: eight pixels a letter.
    // A name is only written at its end.
    constexpr int left = 105, line = 26;
    if (keys_ == kMantras && std::abs(now_.second - line) <= 11 && now_.first >= left - 8 && now_.first < left + 12 * 8 + 4) {
      key = kEnd + std::max(0, now_.first - left) / 8;
    } else if (now_.first >= kSide - 8) {
      if (row >= 0 && row < (keys_ == kNames ? 2 : 6)) key = 0x100 + row;
    } else if (row >= 0 && row < kRows) {
      int near = 13;
      for (int c = 0; c < kColumns; ++c) {
        const int far = std::abs(now_.first - columnX(c));
        if (far >= near || !keyAt(row, c) || !written(v, columnX(c), keys_ + 16 * row)) continue;
        near = far;
        key = row * kColumns + c;
      }
    }
    if (key >= 0 && typed_.size() < 16) typed_.push_back(key);
    if (!typed_.empty() && mode_ != Mode::kType) stop(), mode_ = Mode::kType, struck_ = 0;
    return true;
  }

  // Leaves the cursor beside the key and pushes it there, so that the game draws it; then A.
  uint32_t strike(const TouchView& v, uint8_t* wram) {
    if (typed_.empty() || !keys_ || elsewhere_ || !v.cursor) {
      if (v.cursor || ++struck_ > 40) typed_.clear(), mode_ = Mode::kNothing;
      return 0;
    }
    const int key = typed_.front();
    if (key >= kEnd) {  // the game itself finds the end: L, before the first letter
      if (struck_ == 0) return struck_ = 1, wram[kPlace] = 0, press(kL, 3, 6);
      wram[kPlace] = (uint8_t)std::min<int>(wram[kPlace], key - kEnd);
      typed_.erase(typed_.begin());
      struck_ = 0;
      if (typed_.empty()) mode_ = Mode::kNothing;
      return 0;
    }
    const bool aside = key >= 0x100;
    const int row = aside ? key - 0x100 : key / kColumns, column = key % kColumns;
    const int number = aside ? row : keyAt(row, column);
    const bool there = wram[kKey] == number && wram[kAside] == aside && v.x == (aside ? kSide : columnX(column)) && v.y == keys_ + 16 * row;
    if (!there && struck_ == 0) {
      struck_ = 1;
      wram[kAside] = aside;
      if (aside) {
        wram[kKey] = row ? row - 1 : 1;
        return press(row ? kDown : kUp, 3, 3);
      }
      int c = column - 1;
      while (c >= 0 && !keyAt(row, c)) --c;
      const bool right = c >= 0;
      if (!right) for (c = 1; !keyAt(row, c);) ++c;
      wram[kKey] = (uint8_t)keyAt(row, c);
      return press(right ? kRight : kLeft, 3, 3);
    }
    wram[kAside] = aside;
    wram[kKey] = (uint8_t)number;
    typed_.erase(typed_.begin());
    struck_ = 0;
    if (typed_.empty()) mode_ = Mode::kNothing;
    return press(kA, 3, 4);
  }

  // ---- the cursor ----

  bool longTouch() const { return age_ >= 0 ? age_ >= kLongMs : held_ > kLong; }

  static constexpr int kPicked = 0xbda;
  static bool writing(const uint8_t* wram) { return wram[0xbc8] == 2; }
  bool moved() const { return std::max(std::abs(now_.first - from_.first), std::abs(now_.second - from_.second)) >= kSwipe; }

  // ---- a question ----

  void pick(const TouchView& v) {
    const int y = now_.second - from_.second;
    if (std::abs(y) >= kSwipe) return void(press(y < 0 ? kDown : kUp));
    if (moved() || now_.first < 0 || now_.first > 255) return;
    // The last one has the edge of the box below, and the first one, the question above.
    const int at = now_.second - v.answersY + 8;
    if (at < -3 || at >= v.answers * 16 + 10) return;
    goal_ = {0, std::min(std::max(at, 0) / 16, v.answers - 1)};
    pushes_ = 8;
    mode_ = Mode::kAnswer;
  }
  uint32_t reply(const TouchView& v) {
    const int to = goal_.second - v.answer;
    if (v.answers && --pushes_ > 0 && to) return press(to > 0 ? kDown : kUp, 4, 6);
    mode_ = Mode::kNothing;
    return v.answers && !to ? press(kA) : 0;
  }

  void point(const TouchView& v, const uint8_t* wram) {
    const int x = now_.first - from_.first, y = now_.second - from_.second;
    if (std::max(std::abs(x), std::abs(y)) >= kSwipe) {
      press(std::abs(x) > std::abs(y) ? (x < 0 ? kRight : kLeft) : (y < 0 ? kDown : kUp));
      return;
    }
    for (int i = 0; i < 2; ++i) {
      if (std::abs(now_.first - v.arrows[i][0]) > 12 || std::abs(now_.second - v.arrows[i][1]) > 12) continue;
      press(i ? kRight : kLeft);
      return;
    }
    if (writing(wram) && v.cursor == 1 && wram[kPicked] == 1) press(kB);  // picked up with the buttons
    mode_ = Mode::kPoint;
    accept_ = longTouch() ? kY : kA;
    tried_ = 0;
    pushed_ = -1;
    pushes_ = 40;
    lost_ = 0;
  }

  // From what the hand points at, the way it points.
  int across(const TouchView& v) const { return v.cursor == 3 ? v.x - now_.first : now_.first - v.x; }

  float cost(const TouchView& v) const {
    const float x = (float)across(v), y = (float)std::abs(now_.second - v.y);
    if (v.cursor == 2) return std::abs(x) + y;
    // What the hand points at begins there and goes on to the right.
    return 2 * std::max(0.f, y - 5) + (x < -4 ? (-4 - x) * 1.5f : x * .5f);
  }

  // Another word stands between what the hand points at and the finger.
  bool gap(const TouchView& v) const {
    int empty = 0;
    bool word = false;
    for (int x = std::max(v.x, 0); x < std::min(now_.first, 256); ++x) {
      if (v.ink[x]) { word = true; empty = 0; }
      else if (word && ++empty >= 14) return true;
    }
    return false;
  }

  uint32_t follow(const TouchView& v, const uint8_t* wram, bool fighting) {
    if (!v.cursor) {  // it blinks when it moves
      if (++lost_ > 20) mode_ = Mode::kNothing;
      return 0;
    }
    lost_ = 0;
    const int rest = fighting ? 10 : 3;  // until the cursor has moved
    const int page = wram[0xbbd] | wram[0xbbe] << 8;
    if (pushed_ >= 0) {
      const int d = pushed_;
      const bool same = v.x == x_ && v.y == y_;
      if (same && page == page_ && !fighting) {  // some screens take longer, or miss it
        if (++waited_ < 8) return 0;
        if (waited_ == 8) return press(pad(d), 4, rest);
        if (waited_ < 17) return 0;
      }
      pushed_ = -1;
      if (!same && cost(v) < cost_) {
        tried_ = 0;
      } else {
        tried_ |= 1 << d;
        if (!same || page != page_) return press(pad(d ^ 1), 4, rest);  // back
      }
    }
    const int x = across(v), y = now_.second - v.y;
    const int room = v.cursor == 2 ? 5 : 6;
    int d = -1;
    auto want = [&](bool yes, int way) { if (d < 0 && yes && !(tried_ >> way & 1)) d = way; };
    want(y < -room, 0);
    want(y > room, 1);
    const int away = v.cursor == 3 ? 2 : 3;
    want(x < (v.cursor == 2 ? -5 : -8), away ^ 1);
    want(v.cursor == 2 ? x > 5 : x > 20 && (fighting || gap(v)), away);
    if (d >= 0 && --pushes_ > 0) {
      cost_ = cost(v);
      x_ = v.x;
      y_ = v.y;
      page_ = page;
      pushed_ = d;
      waited_ = 0;
      return press(pad(d), 4, rest);
    }
    mode_ = Mode::kNothing;
    const bool near = v.cursor == 2 ? std::abs(x) <= 12 && std::abs(y) <= 12
                                    : x >= -24 && x <= 140 && std::abs(y) <= (fighting ? 44 : 20);
    if (near && accept_ == kA && v.cursor == 1 && !fighting && writing(wram) && !wram[kPicked]) {
      again_ = 40;
      x_ = v.x;
      y_ = v.y;
    }
    return near ? press(accept_) : 0;
  }

  int from_height_ = 0, least_ = 0;
  Cell now_{0, 0}, from_{0, 0}, goal_{0, 0}, at_{0, 0}, me_{0, 0};
  std::vector<Cell> doors_;    // blocks that are as good as the goal
  bool trip_ = false, near_ = false, blocked_ = false, wait_ = false, fought_ = false;
  int patience_ = 0, back_ = 0, over_ = 0;
  Cell spot_{0, 0}, goes_{0, 0};  // in 1/256 of a block
  bool finger_ = false, fresh_ = false, lifted_ = false, menu_ = false, act_ = false, moved_ = false, moving_ = false;
  What touched_ = What::kNothing;
  Mode mode_ = Mode::kNothing;
  int held_ = 0, hold_ = 0, rest_ = 0, still_ = 0, tries_ = 0, lost_ = 0, asks_ = 0, scene_ = 0, pushing_ = 0;
  uint32_t button_ = 0, turn_ = 0, accept_ = kA;
  std::vector<int> way_;                // directions, the first one last
  std::set<std::pair<int, int>> walls_;  // block and direction where one could not go on
  int tried_ = 0, pushed_ = -1, pushes_ = 0, waited_ = 0, x_ = 0, y_ = 0, page_ = 0;
  float cost_ = 0;
  static constexpr int kNames = 46, kMantras = 54;
  int keys_ = 0, elsewhere_ = 0, struck_ = 0;
  int age_ = -1;
  int again_ = 0;  // frames in which the second A may still be needed
  std::vector<int> typed_;  // row * 10 + column, or $100 + option
  TouchView cursor_;
  int blink_ = 0;
};

}  // namespace rudra
