// Draws a few background tiles from the console's video RAM with its own
// palette, for game icons on the bottom screen (e.g. Super Metroid's HUD
// item icons). The pictures come from the running game; nothing is stored.
//
// Compiled into the bsnes static library, like wram.cpp, to read the
// ppu-fast state (VRAM, CGRAM, BG tile data base); the submodule itself is
// not modified.
#include <sfc/sfc.hpp>

#include <cstdint>

// entries: tilemap words (tile number bits 0-9, palette bits 10-12, h flip
// bit 14, v flip bit 15), cols * rows of them, row-major. bg: 1-4. bpp: 2 or
// 4. Writes cols*8 x rows*8 RGBA pixels (colour 0 transparent) to out.
// Returns false when the arguments are out of range.
extern "C" bool dsnes_read_bg_tiles(int bg, int bpp, int cols, int rows, const int* entries,
                                    uint32_t* out) {
  using SuperFamicom::ppufast;
  if (bg < 1 || bg > 4 || (bpp != 2 && bpp != 4) || cols <= 0 || rows <= 0) return false;
  const auto& io = ppufast.io;
  const uint16_t base = bg == 1 ? io.bg1.tiledataAddress
                        : bg == 2 ? io.bg2.tiledataAddress
                        : bg == 3 ? io.bg3.tiledataAddress
                                  : io.bg4.tiledataAddress;
  const int width = cols * 8;
  const int words = bpp * 4;  // words per tile: 8 for 2bpp, 16 for 4bpp
  for (int t = 0; t < cols * rows; ++t) {
    const int e = entries[t];
    const int tile = e & 0x3ff;
    const int palette = (e >> 10) & 7;
    const bool hflip = e & 0x4000;
    const bool vflip = e & 0x8000;
    const int ox = (t % cols) * 8, oy = (t / cols) * 8;
    const uint16_t addr = (uint16_t)(base + tile * words);
    for (int y = 0; y < 8; ++y) {
      const int sy = vflip ? 7 - y : y;
      const uint16_t lo = ppufast.vram[(addr + sy) & 0x7fff];
      const uint16_t hi = bpp == 4 ? ppufast.vram[(addr + 8 + sy) & 0x7fff] : 0;
      for (int x = 0; x < 8; ++x) {
        const int bit = hflip ? x : 7 - x;
        int c = (lo >> bit & 1) | (lo >> (bit + 8) & 1) << 1;
        if (bpp == 4) c |= (hi >> bit & 1) << 2 | (hi >> (bit + 8) & 1) << 3;
        uint32_t px = 0;
        if (c != 0) {
          const uint16_t bgr = ppufast.cgram[(palette * (1 << bpp) + c) & 0xff];
          const uint32_t r = (bgr & 0x1f) * 255 / 31;
          const uint32_t g = (bgr >> 5 & 0x1f) * 255 / 31;
          const uint32_t b = (bgr >> 10 & 0x1f) * 255 / 31;
          px = 0xff000000u | (b << 16) | (g << 8) | r;  // RGBA_8888 in memory order
        }
        out[(size_t)(oy + y) * width + ox + x] = px;
      }
    }
  }
  return true;
}
