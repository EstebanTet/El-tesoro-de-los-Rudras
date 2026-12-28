// More scenery at the sides of Rudra no Hihou's maps.
//
// The game keeps only what the screen shows of a map in video memory (tilemaps 256 pixels
// wide), but the whole map stays unpacked in its RAM. After a frame, the lines are drawn
// twice more, moved to the left and to the right, with tilemaps made from that map. The
// game itself is not changed and does not notice.
//
// The scene is a map only if what is on screen is what the map in RAM says. Anything else
// (battles, menus, titles) gets no sides.
//
// RAM, one block per background (n = 0-2) at $7E0F00 + $100 * n:
//   +$13, +$14  width and height in 16x16 blocks
//   +$15 u16    tilemap address in VRAM
//   +$17 u16    grid of block numbers, one byte each, at $7F0000 + this
//   +$19 u16    tiles of the blocks, at $7F6C00 + this: four tables of 256 words
//   +$23, +$24  column and row of the grid at the top left of the screen
//   +$93, +$95  camera, in 1/16 pixels
// $7E0E3E, $7E0E3F: column and row of the player's character in the grid.
//
// Compiled into the bsnes static library, to read the core's own state.
#include <algorithm>
#include <atomic>
#include <cstring>
#define private public
#define protected public
#include <sfc/sfc.hpp>
#include "touch_play.h"

using namespace SuperFamicom;

namespace {

constexpr int kLines = 224;
constexpr int kEdge = 8;    // the game covers this many pixels at each side

struct Layer {
  bool on = false;     // shown and usable
  bool match = false;  // the screen shows this map
  bool clouds = false; // two screens wide: never the map (roundRows)
  float seen = 0;      // part of the screen that is this map's, where it is now
  float sure = 0;      // how much better its place is than the next one
  int w = 0, h = 0;
  const uint8* grid = nullptr;
  const uint8* tiles = nullptr;
  int colOf = 0, rowOf = 0;  // grid column = colOf + world x / 16
  int camX = 0, camY = 0;    // pixels
};

bool g_wasMap = false;

int u16(const uint8* p) { return p[0] | p[1] << 8; }
int s16(const uint8* p) { return (int16_t)u16(p); }
int wrap(int v, int n) { v %= n; return v < 0 ? v + n : v; }

// The camera value closest to `cam` that a scroll register (mod 256) can stand for.
int near(int cam, int scroll) { return cam + (((scroll - cam) + 128) & 255) - 128; }

// Tilemap word of the 8x8 tile at world tile (tx, ty).
uint16 tileAt(const Layer& l, int tx, int ty) {
  int col = wrap(l.colOf + (tx >> 1), l.w), row = wrap(l.rowOf + (ty >> 1), l.h);
  int block = l.grid[row * l.w + col];
  return u16(l.tiles + block * 2 + (tx & 1) * 0x200 + (ty & 1) * 0x400);
}

PPUfast::IO::Background& bgOf(PPUfast::Line& line, int n) {
  return n == 0 ? line.io.bg1 : n == 1 ? line.io.bg2 : line.io.bg3;
}

// Part of the shown tiles that are the map's, from 0 to 1.
float score(const Layer& l, PPUfast::IO::Background& bg) {
  int x0 = near(l.camX, bg.hoffset) + 16, y0 = near(l.camY, bg.voffset) + 8;
  int same = 0, all = 0;
  for (int ty = y0 >> 3; ty < (y0 + 208) >> 3; ++ty) {
    for (int tx = x0 >> 3; tx < (x0 + 224) >> 3; ++tx) {
      same += ppufast.vram[(bg.screenAddress + (ty & 31) * 32 + (tx & 31)) & 0x7fff] == tileAt(l, tx, ty);
      ++all;
    }
  }
  return all ? (float)same / all : 0;
}

// `quick`: the first place that is good enough, without asking how sure it is.
Layer readLayer(int n, PPUfast::IO::Background& bg, bool quick = true) {
  Layer l;
  const uint8* s = cpu.wram + 0xf00 + n * 0x100;
  l.w = s[0x13];
  l.h = s[0x14];
  int grid = u16(s + 0x17), tiles = u16(s + 0x19);
  l.clouds = n == 2 && bg.screenSize == 1;
  l.on = (bg.aboveEnable || bg.belowEnable) && (bg.screenSize == 0 || l.clouds) && !bg.tileSize &&
         l.w >= 16 && l.h >= 14 && u16(s + 0x15) == bg.screenAddress &&
         grid + l.w * l.h <= 0x6c00 && 0x6c00 + tiles + 0x800 <= 0x10000;
  if (!l.on) return l;
  l.grid = cpu.wram + 0x10000 + grid;
  l.tiles = cpu.wram + 0x16c00 + tiles;
  if (l.clouds) return l;
  l.camX = s16(s + 0x93) >> 4;
  l.camY = s16(s + 0x95) >> 4;
  // The column and the camera are not written at the same time: try the neighbours too.
  const int col = s[0x23] - (l.camX >> 4), row = s[0x24] - (l.camY >> 4);
  float best = -1, second = -1;
  for (int i = 0; i < 9 && !(quick && best >= 0.98f); ++i) {
    static const int step[3] = {0, -1, 1};
    Layer t = l;
    t.colOf = col + step[i % 3];
    t.rowOf = row + step[i / 3];
    const float v = score(t, bg);
    if (v > best) { second = best; best = v; l.colOf = t.colOf; l.rowOf = t.rowOf; }
    else if (v > second) second = v;
  }
  l.seen = best;
  l.sure = best - second;
  l.match = best >= (g_wasMap ? 0.6f : 0.8f);
  return l;
}

// The three backgrounds. One that is almost empty where the screen is (some shadows, a roof)
// looks the same a block further on, and what it has at the sides would jump from one place to
// another. Those that move with the same camera over grids of the same size have the same
// place: it is asked to the one that has no doubt.
void readLayers(PPUfast::Line& line, Layer layers[3]) {
  for (int n = 0; n < 3; ++n) layers[n] = readLayer(n, bgOf(line, n), false);
  const Layer* guide = nullptr;
  for (int n = 0; n < 3; ++n) {
    if (layers[n].match && (!guide || layers[n].sure > guide->sure)) guide = &layers[n];
  }
  if (!guide) return;
  for (int n = 0; n < 3; ++n) {
    Layer& l = layers[n];
    if (&l == guide || !l.on || l.clouds || l.w != guide->w || l.h != guide->h || l.camX != guide->camX || l.camY != guide->camY) continue;
    Layer t = l;
    t.colOf = guide->colOf;
    t.rowOf = guide->rowOf;
    // More than the doubt there can be: it is somewhere else on purpose.
    if (abs(t.colOf - l.colOf) > 2 || abs(t.rowOf - l.rowOf) > 2) continue;
    t.seen = score(t, bgOf(line, n));
    if (t.seen < 0.6f) continue;
    l = t;
    l.match = true;
  }
}

// The third background is often a scene as large as its tilemap that goes round behind or over
// the map, at its own pace: the sea of the world, fog, clouds, lava. At the sides it goes on by
// itself. Tells which of its 32 rows are that and not the text of a box: those that say what
// the game has for them in its grid, or that repeat along the screen. The clouds of the world
// are two screens wide.
void roundRows(const Layer& l, const PPUfast::IO::Background& bg, bool rows[32]) {
  const int screens = bg.screenSize + 1;
  const bool plain = screens <= 2 && !bg.tileSize, whole = l.on && l.w == 16 * screens && l.h == 16;
  Layer still = l;
  still.colOf = still.rowOf = 0;
  for (int ty = 0; ty < 32; ++ty) {
    const uint16* t = ppufast.vram + ((bg.screenAddress + ty * 32) & 0x7fff);
    int same = 0;
    for (int tx = 0; tx < 32 * screens && whole && plain; ++tx) {
      same += ppufast.vram[(bg.screenAddress + tx / 32 * 1024 + ty * 32 + tx % 32) & 0x7fff] == tileAt(still, tx, ty);
    }
    rows[ty] = plain && (same == 32 * screens || (screens == 1 && std::equal(t, t + 16, t + 16)));
  }
}

// Whether the camera stops at the edges of the map on screen ($7E0A30, bit 4). On going through a
// door the game writes there what the next map does while this one is still fading out: what was
// read stays until the screen is dark or shows another map.
bool cameraStops(const Layer& l, bool fresh) {
  constexpr int kStep = 16;
  static bool stops = false;
  static int w = 0, h = 0;
  static uint8_t blocks[0x6c00 / kStep + 1];
  int other = 0;
  const int size = l.w * l.h;
  for (int i = 0; i < size; i += kStep) other += blocks[i / kStep] != l.grid[i];
  if (fresh || w != l.w || h != l.h || other * kStep * 4 > size) stops = cpu.wram[0xa30] & 0x10;
  w = l.w;
  h = l.h;
  for (int i = 0; i < size; i += kStep) blocks[i / kStep] = l.grid[i];
  return stops;
}

PPUfast::Line* mapLine() {
  for (int y : {112, 60, 170, 30, 200}) {
    auto& line = ppufast.lines[y];
    if (line.y == (uint)y && !line.io.displayDisable && line.io.bgMode == 1) return &line;
  }
  return nullptr;
}

// Draws `side` pixels at each side of the last frame, plus the 8 the game covers: `left` and
// `right` get rows of side + 8 pixels, in the format of the core's picture. False when the
// frame is not a map (nothing is written then).
bool draw(int side, int edge, uint32_t* left, uint32_t* right) {
  auto fail = [] { g_wasMap = false; return false; };
  if (ppufast.latch.hd || ppufast.latch.ss || ppufast.latch.interlace || ppufast.latch.overscan ||
      side < 8 || side + edge > 128) return fail();
  PPUfast::Line* ref = mapLine();
  if (!ref) return fail();

  Layer layers[3];
  readLayers(*ref, layers);
  if (!layers[0].match && !layers[1].match) return fail();
  const Layer& main = layers[0].match ? layers[0] : layers[1];
  const bool stops = cameraStops(main, !g_wasMap || !ref->io.displayBrightness);
  g_wasMap = true;

  bool goesRound[32];
  roundRows(layers[2], bgOf(*ref, 2), goesRound);

  static uint16 vram[0x8000];
  static uint32 picture[1024 * 512];
  static PPUfast::IO io;
  static uint16 cgram[256];
  static PPUfast::Object objects[128];
  memcpy(vram, ppufast.vram, sizeof(vram));
  memcpy(objects, ppufast.objects, sizeof(objects));
  uint32* const output = ppufast.output;
  const bool hires = ppufast.latch.hires;  // text boxes: their lines are 512 pixels wide
  ppufast.output = picture;
  ppufast.latch.hires = false;

  static PPUfast::IO refIo;
  static uint16 refCgram[256];
  memcpy(&refIo, &ref->io, sizeof(refIo));
  memcpy(refCgram, ref->cgram, sizeof(refCgram));

  const int width = side + edge;
  for (int pass = 0; pass < 2; ++pass) {
    const int shift = pass ? side : -side;         // the screen's move over the world
    const int from = pass ? 256 - edge : -side;   // screen x of the strip
    const int seen = pass ? 255 - kEdge : kEdge;   // the last pixel the game shows there
    for (int n = 0; n < 3; ++n) {
      const Layer& l = layers[n];
      if (!l.match) continue;
      auto& bg = bgOf(*ref, n);
      const int x0 = near(l.camX, bg.hoffset) + from, y0 = near(l.camY, bg.voffset);
      for (int ty = (y0 >> 3) - 1; ty < (y0 >> 3) + 31; ++ty) {
        for (int tx = (x0 - 8) >> 3; tx <= (x0 + width + 7) >> 3; ++tx) {
          ppufast.vram[(bg.screenAddress + (ty & 31) * 32 + (tx & 31)) & 0x7fff] = tileAt(l, tx, ty);
        }
      }
    }
    for (int i = 0; i < 128; ++i) ppufast.objects[i].x = (objects[i].x - shift) & 511;

    // Most maps go round, and the game shows it to whoever gets near an edge: so do the sides,
    // from the start. In others its camera stops there: the edges do not match.
    // In a map hardly wider than the picture the sides would repeat what is on it: nothing,
    // until the game itself has gone past the edge.
    const int world = near(main.camX, bgOf(*ref, layers[0].match ? 0 : 1).hoffset);
    // The place comes with some turns of the map added, by where the player is: they are taken off,
    // or a camera that is stopped at the edge would seem to be past it.
    const int left0 = (world + kEdge) >> 4, first = wrap(main.colOf + left0, main.w), colOf = first - left0;
    const bool round = colOf + ((world + 247) >> 4) >= main.w ||
                       (!stops && main.w * 16 >= 256 + 2 * side + 16);

    uint32_t* out = pass ? right : left;
    for (int y = 1; y <= kLines; ++y, out += width) {
      auto& line = ppufast.lines[y];
      if (line.y != (uint)y || line.io.displayDisable) {
        memset(out, 0, width * sizeof(uint32_t));
        continue;
      }
      memcpy(&io, &line.io, sizeof(io));
      // A line of a text box (another mode): beside it the map goes on.
      const bool other = io.bgMode != 1;
      if (other) {
        memcpy(cgram, line.cgram, sizeof(cgram));
        memcpy(&line.io, &refIo, sizeof(io));
        memcpy(line.cgram, refCgram, sizeof(cgram));
      }
      for (int n = 0; n < 3; ++n) {
        auto& bg = bgOf(line, n);
        bg.hoffset += shift;
        // A text box: it stays in the middle.
        if (n == 2 && !layers[2].match && !goesRound[(y + bg.voffset) >> 3 & 31]) bg.aboveEnable = bg.belowEnable = false;
      }
      // The strip continues the last pixel the game shows: inside or outside each window.
      auto& win = line.io.window;
      const bool one = seen >= win.oneLeft && seen <= win.oneRight;
      const bool two = seen >= win.twoLeft && seen <= win.twoRight;
      win.oneLeft = one ? 0 : 200;
      win.oneRight = one ? 255 : 100;
      win.twoLeft = two ? 0 : 200;
      win.twoRight = two ? 255 : 100;
      line.render(0);
      const uint32* row = picture + (y + 7) * 1024 + from - shift;
      for (int x = 0; x < width; ++x) {
        const int col = colOf + ((world + from + x) >> 4);
        out[x] = round || (col >= 0 && col < main.w) ? row[x] : 0;
      }
      memcpy(&line.io, &io, sizeof(io));
      if (other) memcpy(line.cgram, cgram, sizeof(cgram));
    }
    memcpy(ppufast.vram, vram, sizeof(vram));
  }
  memcpy(ppufast.objects, objects, sizeof(objects));
  ppufast.output = output;
  ppufast.latch.hires = hires;
  return true;
}

// One pixel for every 2x2 of the tile a tilemap word stands for (4x4 in all), over what is
// in `out` already.
void smallTile(uint16 word, int bpp, const uint32* colors, uint32_t* out, int stride, int chars) {
  const int pal = (word >> 10 & 7) << (bpp == 4 ? 4 : 2);
  const uint16* t = ppufast.vram + ((chars + (word & 0x3ff) * (bpp == 4 ? 16 : 8)) & 0x7fff);
  auto colorAt = [&](int x, int y) {
    if (word & 0x4000) x = 7 - x;
    if (word & 0x8000) y = 7 - y;
    const int bit = 7 - x;
    int c = (t[y] >> bit & 1) | (t[y] >> (bit + 8) & 1) << 1;
    if (bpp == 4) c |= (t[y + 8] >> bit & 1) << 2 | (t[y + 8] >> (bit + 8) & 1) << 3;
    return c;
  };
  for (int y = 0; y < 4; ++y) {
    for (int x = 0; x < 4; ++x) {
      int r = 0, g = 0, b = 0, n = 0;
      for (int i = 0; i < 4; ++i) {
        const int c = colorAt(x * 2 + (i & 1), y * 2 + (i >> 1));
        if (!c) continue;
        const uint32 v = colors[pal + c];
        r += v & 31;
        g += v >> 5 & 31;
        b += v >> 10 & 31;
        ++n;
      }
      if (n < 2) continue;
      auto wide = [n](int v) { v /= n; return (uint32_t)(v << 3 | v >> 2); };
      out[y * stride + x] = 0xff000000u | wide(b) << 16 | wide(g) << 8 | wide(r);
    }
  }
}

}  // namespace

extern "C" int dsnes_map_number();

// Where the player is, when the last frame shows a map. `where`: width and height of the map
// in blocks, column and row of the character, and the blocks on screen (first column, first
// row, last column, last row). `grid` is only good until the next frame.
extern "C" bool dsnes_map_where(int where[8], const uint8_t** grid) {
  if (ppufast.latch.hd || ppufast.latch.ss || ppufast.latch.interlace) return false;
  PPUfast::Line* ref = mapLine();
  if (!ref || !ref->io.displayBrightness) return false;
  int n = 0;
  Layer l = readLayer(0, bgOf(*ref, 0));
  if (!l.match) l = readLayer(n = 1, bgOf(*ref, 1));
  if (!l.match) return false;
  const int x = near(l.camX, bgOf(*ref, n).hoffset), y = near(l.camY, bgOf(*ref, n).voffset);
  where[0] = l.w;
  where[1] = l.h;
  where[2] = cpu.wram[0xe3e];
  where[3] = cpu.wram[0xe3f];
  // Whole blocks, without the 8 pixels covered at each side.
  where[4] = l.colOf + ((x + kEdge + 15) >> 4);
  where[5] = l.rowOf + ((y + 15) >> 4);
  where[6] = l.colOf + ((x + 256 - kEdge) >> 4) - 1;
  where[7] = l.rowOf + ((y + kLines) >> 4) - 1;
  *grid = l.grid;
  return true;
}

// A question in the text (codes 9 and 10 of the text at $7E:C000, with two and three answers): the game waits at
// $C0:2F37 and $C0:2F5C, with $0B26 at the code. $0B2B is the answer the arrow is at, and $0B3A where
// the first arrow goes in the screen of letters, at $6C00 of the video memory. The same in both ROMs.
void findQuestion(rudra::TouchView* v) {
  const uint8* w = cpu.wram;
  const int at = u16(w + 0xb26), code = at && at < 0x1000 ? w[0xc000 + at] : 0, arrow = u16(w + 0xb3a) - 0x6c00;
  const int answers = code == 9 ? 2 : code == 10 ? 3 : 0;
  if (!answers || w[0xb38] != answers * 8 || w[0xb2b] >= answers || arrow < 0 || arrow >= 0x400) return;
  const int row = arrow >> 5;
  for (int y = 1; y < kLines; ++y) {
    const auto& line = ppufast.lines[y];
    if (line.y != (uint)y || line.io.displayDisable || line.io.bgMode == 1) continue;
    for (const auto* bg : {&line.io.bg1, &line.io.bg2, &line.io.bg3}) {
      if (bg->screenAddress != 0x6c00 || ((y + bg->voffset) & 255) != row * 8 + 8) continue;
      v->answers = answers;
      v->answer = w[0xb2b];
      v->answersY = y;
      return;
    }
  }
}

// What a finger can touch in the last frame (touch_play.h).
extern "C" void dsnes_touch_view(rudra::TouchView* v) {
  *v = {};
  // The cursor: a hand of two tiles, or a frame around a letter, always the same.
  for (int i = 0; i < 128; ++i) {
    const auto& o = ppufast.objects[i];
    if (o.y >= 224 || o.x >= 256 || !o.nameselect || o.palette != 7) continue;
    if (o.character == 186 || o.character == 202) {
      int* arrow = v->arrows[o.character == 202];
      arrow[0] = o.x + 4;
      arrow[1] = o.y + 4;
    }
    if (o.character == 176 && i < 127 && ppufast.objects[i + 1].character == 192) {
      // Those of the windows below stay; the one that moves comes after them. Pressed, it
      // is drawn twice, a little apart. What was picked up in a list keeps one, right after the
      // one that moves and four pixels off the grid of the menus.
      const auto& first = ppufast.objects[0];
      if (i == 2 && v->cursor == 1 && !(first.x & 7) && (first.y & 7) == 1 && (o.x & 7) == 4 && (o.y & 7) == 5) continue;
      if (v->cursor == 3 || (v->cursor == 1 && abs(o.x + 16 - v->x) < 9 && abs(o.y + 5 - v->y) < 9)) continue;
      v->cursor = 1;
      v->x = o.x + 16;
      v->y = o.y + 5;
      continue;
    }
    if (v->cursor == 1 || v->cursor == 3) continue;
    if (o.character == 192 && i < 127 && ppufast.objects[i + 1].character == 176) {  // the other way
      v->cursor = 3;
      v->x = o.x;
      v->y = o.y + 5;
      continue;
    }
    if (o.character == 184 && o.size) {  // it stays there while the hand is asking something else
      v->cursor = 2;
      v->x = o.x + 8;
      v->y = o.y + 8;
    }
  }
  v->wide = ppufast.latch.hires ? 2 : 1;
  v->pixels = ppufast.output + 7 * 1024;
  if (v->cursor == 1) {
    // Letters are light and the windows, deep blue.
    const int wide = ppufast.latch.hires ? 2 : 1;
    for (int y = max(1, v->y - 4); y <= min(kLines, v->y + 4); ++y) {
      const uint32* row = ppufast.output + (y + 7) * 1024;
      for (int x = 0; x < 256; ++x) if ((row[x * wide] >> 8 & 255) > 130) v->ink[x] = 1;
    }
  }
  if (!v->cursor) findQuestion(v);
  if (v->cursor || v->answers || ppufast.latch.hd || ppufast.latch.ss || ppufast.latch.interlace) return;
  // A box of text is in another mode.
  for (int y = 4; y < kLines; y += 4) {
    const auto& line = ppufast.lines[y];
    if (line.y == (uint)y && !line.io.displayDisable && line.io.bgMode != 1) return;
  }
  PPUfast::Line* ref = mapLine();
  if (!ref || !ref->io.displayBrightness) return;
  // $0E21 is the layer one walks on. Nearly always the first; in some thirty scenes, the second.
  const int feet = u16(cpu.wram + 0xe21) == 0x1000;
  int n = feet;
  Layer l = readLayer(n, bgOf(*ref, n));
  if (!l.match) n = !feet, l = readLayer(n, bgOf(*ref, n));
  const uint8* s = cpu.wram + 0xf00 + feet * 0x100;
  if (!l.match || s[0x13] != l.w || s[0x14] != l.h) return;
  const int rules = 0x8400, grid = u16(s + 0x17);
  if (rules + 0x200 > 0x10000 || grid + l.w * l.h > 0x6c00) return;
  v->map = true;
  // The game waits for each frame inside the loop it is in, and its address stays on the stack:
  // $C1:014A is the one that obeys the player; scenes have theirs, at $C1:0908.
  v->free = u16(cpu.wram + 0x1fe9) == 0x014a;
  v->scene = dsnes_map_number();
  v->w = l.w;
  v->h = l.h;
  v->left = l.colOf * 16 + near(l.camX, bgOf(*ref, n).hoffset);
  v->top = l.rowOf * 16 + near(l.camY, bgOf(*ref, n).voffset) + 1;
  v->grid = cpu.wram + 0x10000 + grid;
  v->rules = cpu.wram + 0x10000 + rules;
  // $C1:3323: what the game looks at before a step.
  if (v->scene >= 10 && v->w == cpu.wram[0xf13] && v->h == cpu.wram[0xf14]) v->taken = cpu.wram + 0x1a900;
}

// How lit the last frame was, 0 to 15: the game's fades.
extern "C" int dsnes_screen_light() {
  const auto& line = ppufast.lines[kLines / 2];
  return line.io.displayDisable ? 0 : line.io.displayBrightness;
}

// Number of the map the game is in ($7E0A27, 10 bits). The first ten are the world: below,
// above and under the sea, some of them for certain days.
extern "C" int dsnes_map_number() { return cpu.wram[0xa27] | (cpu.wram[0xa28] & 3) << 8; }

// Whether no enemies attack by chance in the map the game is in: the kinds of battle are in $7E0A41.
extern "C" bool dsnes_map_calm() { return !(cpu.wram[0xa41] & 15); }

// Draws the blocks of the map marked in `seen` (one byte each), 8x8 pixels a block, as RGBA.
// The rest is left as it is in `out`, and so are blocks with nothing on them unless `sea`.
extern "C" void dsnes_map_draw(const uint8_t* seen, uint32_t* out, uint32_t sea) {
  PPUfast::Line* ref = mapLine();
  if (!ref) return;
  Layer layers[2] = {readLayer(0, bgOf(*ref, 0)), readLayer(1, bgOf(*ref, 1))};
  const Layer& main = layers[0].match ? layers[0] : layers[1];
  if (!main.match) return;
  uint32 colors[256];
  for (int i = 0; i < 256; ++i) colors[i] = ref->cgram[i];
  const uint32 back = colors[0];
  auto wide = [](uint32 v) { return (uint32_t)((v & 31) << 3 | (v & 31) >> 2); };
  const uint32_t ground = sea ? sea : 0xff000000u | wide(back >> 10) << 16 | wide(back >> 5) << 8 | wide(back);
  const int stride = main.w * 8;
  for (int row = 0; row < main.h; ++row) {
    for (int col = 0; col < main.w; ++col) {
      if (!seen[row * main.w + col]) continue;
      uint32_t* at = out + row * 8 * stride + col * 8;
      for (int y = 0; y < 8; ++y) for (int x = 0; x < 8; ++x) at[y * stride + x] = ground;
      // From back to front: second background, first one, and the tiles raised over them.
      for (int pass = 0; pass < 4; ++pass) {
        const Layer& l = layers[pass & 1 ? 0 : 1];
        if (!l.match || l.w != main.w || l.h != main.h) continue;
        const int block = l.grid[row * l.w + col];
        for (int i = 0; i < 4; ++i) {
          const uint16 word = u16(l.tiles + block * 2 + (i & 1) * 0x200 + (i >> 1) * 0x400);
          if ((word >> 13 & 1) != pass >> 1) continue;
          smallTile(word, 4, colors, at + (i >> 1) * 4 * stride + (i & 1) * 4, stride,
                    bgOf(*ref, pass & 1 ? 0 : 1).tiledataAddress);
        }
      }
      // One colour alone: the sea, drawn with another background, or the emptiness around rooms.
      bool empty = true;
      for (int i = 0; i < 64 && empty; ++i) empty = at[(i >> 3) * stride + (i & 7)] == at[0];
      if (empty) for (int y = 0; y < 8; ++y) for (int x = 0; x < 8; ++x) at[y * stride + x] = sea;
    }
  }
}

// ---- the colours of the windows ----

namespace {
// Dialogue, menus and battles draw their windows in lines of mode 5 with the same first colours:
// 4, 7 and 8 are the blue inside, 1 is the plain letters.
constexpr int kInside[3] = {4, 7, 8}, kLetters = 1;
constexpr uint16 kBlue[3] = {3 | 1 << 5 | 14 << 10, 3 | 2 << 5 | 14 << 10, 2 | 2 << 5 | 13 << 10};
constexpr uint16 kWhite = 27 | 27 << 5 | 27 << 10;
std::atomic<int> g_inside{-1}, g_letters{-1};  // 0xRRGGBB, or -1: the game's own

int channel(int rgb, int shift) { return (rgb >> shift & 0xff) >> 3; }
}

extern "C" void dsnes_window_colors(int inside, int letters) {
  g_inside = inside;
  g_letters = letters;
}

extern "C" void dsnes_tint_line(uint mode, uint16* cgram) {
  const int inside = g_inside, letters = g_letters;
  if (mode != 5 || (inside < 0 && letters < 0)) return;
  for (int i = 0; i < 3; ++i) if (cgram[kInside[i]] != kBlue[i]) return;
  if (inside >= 0) {
    for (int i = 0; i < 3; ++i) {
      // The third is a little darker, as in the game.
      auto c = [&](int shift) { return max(0, channel(inside, shift) - (i == 2)); };
      cgram[kInside[i]] = c(16) | c(8) << 5 | c(0) << 10;
    }
  }
  if (letters >= 0 && cgram[kLetters] == kWhite) {
    cgram[kLetters] = channel(letters, 16) | channel(letters, 8) << 5 | channel(letters, 0) << 10;
  }
}

// The game darkens the screen for one line where a box of text begins or ends, to change the
// mode unseen: a black line from side to side. Draws those lines again as the one beside them,
// the map's if it is one of the two. Before anything reads the frame. How many there were.
extern "C" int dsnes_mend_lines() {
  if (ppufast.latch.hd || ppufast.latch.ss || ppufast.latch.interlace) return 0;
  const auto light = [](int y) {
    const auto& line = ppufast.lines[y];
    return line.y != (uint)y ? -1 : line.io.displayDisable ? 0 : (int)line.io.displayBrightness;
  };
  int count = 0;
  for (int y = 2; y < kLines; ++y) {
    const int above = light(y - 1), here = light(y), below = light(y + 1);
    if (here < 0 || min(above, below) < 3 || here * 3 > min(above, below)) continue;
    const auto& from = ppufast.lines[ppufast.lines[y + 1].io.bgMode != 1 && ppufast.lines[y - 1].io.bgMode == 1 ? y - 1 : y + 1];
    auto& line = ppufast.lines[y];
    memcpy(&line.io, &from.io, sizeof(line.io));
    memcpy(line.cgram, from.cgram, sizeof(line.cgram));
    line.render(0);
    ++count;
  }
  return count;
}

extern "C" bool dsnes_wide_map(int side, uint32_t* left, uint32_t* right) {
  return draw(side, kEdge, left, right);
}

// For the tests: strips that go further into the picture, to compare them with the game's.
extern "C" bool dsnes_wide_map_check(int side, int edge, uint32_t* left, uint32_t* right) {
  return draw(side, edge, left, right);
}

// For the tests: for each background, its place (column and row), whether it is shown at the
// sides, and how much of the screen agrees and how surely, in thousandths.
extern "C" void dsnes_wide_places(int out[15]) {
  Layer layers[3];
  PPUfast::Line* ref = mapLine();
  if (ref) readLayers(*ref, layers);
  for (int n = 0; n < 3; ++n) {
    const Layer& l = layers[n];
    const int all[5] = {l.colOf, l.rowOf, l.match, (int)(l.seen * 1000), (int)(l.sure * 1000)};
    memcpy(out + n * 5, all, sizeof(all));
  }
}

// Frames that nobody sees or hears: without drawing them they take much less.
// Between on and off the console goes on with its sound stopped: the music neither
// skips nor goes faster. Off before saving a state, which waits for the sound.
extern "C" void dsnes_hold_sound(bool on) {
  static uint32_t frequency = 0;
  if (on == (frequency != 0)) return;
  std::swap(frequency, SuperFamicom::smp.frequency);
}

extern "C" void dsnes_blind(bool on) { SuperFamicom::system.runAhead = on; }
