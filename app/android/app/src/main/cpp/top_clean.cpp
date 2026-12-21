// Redraws the top lines of the last frame without parts of a game's HUD, for
// the advanced view of a split-screen game (e.g. SMK, whose
// time, item box, lives, coins and place are on the bottom screen panel).
//
// Compiled into the bsnes static library like wram.cpp; the submodule is not
// modified. bsnes keeps the per-line PPU state it renders from (ppu-fast
// Line::io) private, hence the access macros below.
#include <cstring>
#define private public
#define protected public
#include <sfc/sfc.hpp>

using namespace SuperFamicom;

// lines: last scanline to redraw (1-based, as the PPU counts them).
// hideBg: background (1-4) to hide, 0 for none, on lines whose BG mode is in
// bgModes (bit n = mode n; SMK's HUD is BG2 on mode 0 lines, Super
// Castlevania IV's a layer of its mode 1 status bar).
// objPalette / objNameselect: sprites using both are hidden (-1: none).
// objTiles: 512-bit set of sprite tiles (nameselect * 256 + character) to
// hide, for HUD sprites that share their palette with the game's (ISS
// Deluxe's radar dots); null for none.
// mathOffModes: color math is turned off on lines whose BG mode is in it
// (bit n = mode n): SMK's mode 7 lines, ISS Deluxe's tinted radar box.
extern "C" void dsnes_clean_top(int lines, int hideBg, int bgModes, int objPalette,
                                int objNameselect, const uint64_t* objTiles, int mathOffModes) {
  // bsnes-hd's widescreen renders "HD" lines at 1x: same buffer and pitch as
  // the frame, so they can be redrawn. HD scales (2x+) cannot.
  bool hdScaled = ppufast.latch.hd && configuration.hacks.ppu.mode7.scale > 1;
  if (lines <= 0 || lines > 224 || hdScaled || ppufast.latch.ss) return;

  // A redraw reads OAM and VRAM as they are now, at the end of the frame, not
  // as they were when the line was drawn. A game that writes sprites in a
  // forced blank before vblank (Power Rangers: The Movie blanks lines 212+)
  // would get next frame's sprites in the redraw. So each line is drawn twice
  // from the current state, as it was and without the HUD, and only the
  // pixels that differ between the two are taken from the redraw; every other
  // pixel keeps the frame's own.
  uint8 shownY[128], hiddenY[128];
  bool hideObjects = false;
  for (int i = 0; i < 128; ++i) {
    auto& o = ppufast.objects[i];
    shownY[i] = hiddenY[i] = o.y;
    if (objPalette >= 0 && o.palette == objPalette && o.nameselect == objNameselect) hiddenY[i] = 240;
    unsigned tile = (o.nameselect ? 256u : 0u) | o.character;
    if (objTiles && (objTiles[tile >> 6] >> (tile & 63) & 1)) hiddenY[i] = 240;
    hideObjects |= hiddenY[i] != shownY[i];
  }
  auto setObjects = [](const uint8* ys) {
    for (int i = 0; i < 128; ++i) ppufast.objects[i].y = ys[i];
  };

  // The row a line renders to, as PPU::Line::render computes it (HD only at
  // 1x here). The accessors are defined in ppu.cpp, so the fields are read.
  bool hd = ppufast.latch.hd;
  unsigned wide = 256 + 2 * ppufast.wsExt;
  unsigned width = hd ? wide : (ppufast.latch.hires ? 512 : 256);
  static uint32 frame[1024], drawn[1024];
  if (width > 1024) return;

  for (int y = 1; y <= lines; ++y) {
    auto& line = ppufast.lines[y];
    if (line.y != (uint)y || line.io.displayDisable) continue;
    bool hideBgHere = (bgModes >> line.io.bgMode & 1) && hideBg >= 1 && hideBg <= 4;
    bool mathOff = mathOffModes >> line.io.bgMode & 1;
    if (!hideBgHere && !mathOff && !hideObjects) continue;

    unsigned row = line.y + (!ppufast.latch.overscan ? 7 : 0);
    // render(0) draws field 0: no interlace offset.
    uint32* out = ppufast.output + (!hd ? row * 1024 : row * wide);
    memcpy(frame, out, width * sizeof(uint32));
    line.render(0);
    memcpy(drawn, out, width * sizeof(uint32));

    auto saved = line.io;
    if (hideBgHere) {
      auto& bg = hideBg == 1 ? line.io.bg1 : hideBg == 2 ? line.io.bg2 : hideBg == 3 ? line.io.bg3 : line.io.bg4;
      bg.aboveEnable = false;
      bg.belowEnable = false;
    }
    if (mathOff) {
      for (auto& e : line.io.col.enable) e = false;
    }
    if (hideObjects) setObjects(hiddenY);
    line.render(0);
    if (hideObjects) setObjects(shownY);
    line.io = saved;

    for (unsigned x = 0; x < width; ++x) {
      if (out[x] == drawn[x]) out[x] = frame[x];
    }
  }
}


// bsnes-hd's HD Mode 7 (used for widescreen) interpolates each line's matrix
// with the lines above and below it, even when those are not Mode 7: the
// first and last lines of a Mode 7 area then sample the wrong part of the map
// (SMK: red lines under the sky and at the bottom of the race view).
// patch = true gives those neighbours the edge line's matrix and redraws the
// edge lines; call again with false, after any other redraw, to restore.
extern "C" void dsnes_mode7_edges(bool patch) {
  struct Saved { int y; uint16 a, b, c, d; };
  static Saved saved[64];
  static int count = 0;
  if (!patch) {
    for (int i = count - 1; i >= 0; --i) {
      auto& m = ppufast.lines[saved[i].y].io.mode7;
      m.a = saved[i].a; m.b = saved[i].b; m.c = saved[i].c; m.d = saved[i].d;
    }
    count = 0;
    return;
  }
  count = 0;
  if (!ppufast.latch.hd || ppufast.latch.ss) return;
  auto isM7 = [](int y) {
    auto& io = ppufast.lines[y].io;
    return io.bg1.tileMode == PPUfast::TileMode::Mode7 && !io.displayDisable &&
           (io.bg1.aboveEnable || io.bg1.belowEnable);
  };
  int edges[64];
  int edgeCount = 0;
  for (int y = 1; y <= 239 && count < 62 && edgeCount < 64; ++y) {
    if (ppufast.lines[y].y != (uint)y || !isM7(y)) continue;
    bool edge = false;
    for (int n : {y - 1, y + 1}) {
      if (n < 1 || n > 239 || isM7(n)) continue;
      auto& m = ppufast.lines[n].io.mode7;
      saved[count++] = {n, m.a, m.b, m.c, m.d};
      auto& own = ppufast.lines[y].io.mode7;
      m.a = own.a; m.b = own.b; m.c = own.c; m.d = own.d;
      edge = true;
    }
    if (edge) edges[edgeCount++] = y;
  }
  for (int i = 0; i < edgeCount; ++i) ppufast.lines[edges[i]].render(0);
}

// bsnes-hd's "Mode 7" widescreen mode widens a scene only when it has Mode 7
// line groups, but it finds them at HD scales (2x+) only: at 1x every scene
// counts as one without Mode 7, so only Mode 7 lines get wider (SMK: the
// sky above the track stays 4:3). Called once a frame: tells bsnes-hd
// whether the frame just drawn had Mode 7 lines, for the next one (the scene
// changes over many frames, one frame late is not seen).
extern "C" void dsnes_mode7_scene() {
  bool any = false;
  for (int y = 1; y <= 239 && !any; ++y) {
    auto& io = ppufast.lines[y].io;
    any = ppufast.lines[y].y == (uint)y && io.bg1.tileMode == PPUfast::TileMode::Mode7 &&
          !io.displayDisable && (io.bg1.aboveEnable || io.bg1.belowEnable);
  }
  ppufast.mode7LineGroups.count = any ? 1 : 0;
}
