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
//
// Compiled into the bsnes static library like top_clean.cpp.
#include <cstring>
#define private public
#define protected public
#include <sfc/sfc.hpp>

using namespace SuperFamicom;

namespace {

constexpr int kLines = 224;
constexpr int kEdge = 8;    // the game covers this many pixels at each side

struct Layer {
  bool on = false;     // shown and usable
  bool match = false;  // the screen shows this map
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

Layer readLayer(int n, PPUfast::IO::Background& bg) {
  Layer l;
  const uint8* s = cpu.wram + 0xf00 + n * 0x100;
  l.w = s[0x13];
  l.h = s[0x14];
  int grid = u16(s + 0x17), tiles = u16(s + 0x19);
  l.on = (bg.aboveEnable || bg.belowEnable) && bg.screenSize == 0 && !bg.tileSize &&
         l.w >= 16 && l.h >= 14 && u16(s + 0x15) == bg.screenAddress &&
         grid + l.w * l.h <= 0x6c00 && 0x6c00 + tiles + 0x800 <= 0x10000;
  if (!l.on) return l;
  l.grid = cpu.wram + 0x10000 + grid;
  l.tiles = cpu.wram + 0x16c00 + tiles;
  l.camX = s16(s + 0x93) >> 4;
  l.camY = s16(s + 0x95) >> 4;
  // The column and the camera are not written at the same time: try the neighbours too.
  const int col = s[0x23] - (l.camX >> 4), row = s[0x24] - (l.camY >> 4);
  float best = -1;
  for (int i = 0; i < 9 && best < 0.98f; ++i) {
    static const int step[3] = {0, -1, 1};
    Layer t = l;
    t.colOf = col + step[i % 3];
    t.rowOf = row + step[i / 3];
    float v = score(t, bg);
    if (v > best) { best = v; l = t; }
  }
  l.match = best >= (g_wasMap ? 0.6f : 0.8f);
  return l;
}

// Draws `side` pixels at each side of the last frame, plus the 8 the game covers: `left` and
// `right` get rows of side + 8 pixels, in the format of the core's picture. False when the
// frame is not a map (nothing is written then).
bool draw(int side, int edge, uint32_t* left, uint32_t* right) {
  auto fail = [] { g_wasMap = false; return false; };
  if (ppufast.latch.hd || ppufast.latch.ss || ppufast.latch.interlace || ppufast.latch.overscan ||
      side < 8 || side + edge > 128) return fail();
  PPUfast::Line* ref = nullptr;
  for (int y : {112, 60, 170, 30, 200}) {
    auto& line = ppufast.lines[y];
    if (line.y == (uint)y && !line.io.displayDisable && line.io.bgMode == 1) { ref = &line; break; }
  }
  if (!ref) return fail();

  Layer layers[3];
  for (int n = 0; n < 3; ++n) layers[n] = readLayer(n, bgOf(*ref, n));
  if (!layers[0].match && !layers[1].match) return fail();
  g_wasMap = true;
  const Layer& main = layers[0].match ? layers[0] : layers[1];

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

    // Beyond the edge of the grid there is nothing, unless the map goes round and the
    // screen is showing that.
    const int world = near(main.camX, bgOf(*ref, layers[0].match ? 0 : 1).hoffset);
    const int first = main.colOf + ((world + kEdge) >> 4), last = main.colOf + ((world + 247) >> 4);
    const bool round = first < 0 || last >= main.w;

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
        if (n == 2 && !layers[2].match) bg.aboveEnable = bg.belowEnable = false;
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
        const int col = main.colOf + ((world + from + x) >> 4);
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

}  // namespace

extern "C" bool dsnes_wide_map(int side, uint32_t* left, uint32_t* right) {
  return draw(side, kEdge, left, right);
}

// For the tests: strips that go further into the picture, to compare them with the game's.
extern "C" bool dsnes_wide_map_check(int side, int edge, uint32_t* left, uint32_t* right) {
  return draw(side, edge, left, right);
}
