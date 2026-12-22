// Gives the DSnes frontend a pointer to the console's 128 KiB work RAM.
//
// The bsnes libretro build returns null from retro_get_memory_data and sets
// no memory map, but its CPU object (and its wram array) is a public global.
// Compiled into the bsnes static library so it gets the same flags and
// headers; the submodule itself is not modified.
#include <sfc/sfc.hpp>

extern "C" const unsigned char* dsnes_wram() {
  return SuperFamicom::cpu.wram;
}

// Writable view, for the emulation thread only (see the write queue in
// dsnes_emu.cpp).
extern "C" unsigned char* dsnes_wram_mut() {
  return SuperFamicom::cpu.wram;
}

// The copy of the ROM the emulator runs, for cheats that change the game's code.
extern "C" unsigned char* dsnes_rom_mut() {
  return SuperFamicom::cartridge.rom.data();
}

extern "C" unsigned dsnes_rom_size() {
  return SuperFamicom::cartridge.rom.size();
}

extern "C" unsigned dsnes_wram_size() {
  return sizeof(SuperFamicom::cpu.wram);
}

// SA-1 cartridges only: the chip's 2 KiB I-RAM ($00:3000-37FF), null for any
// other game. SMRPG keeps its party there.
extern "C" const unsigned char* dsnes_iram() {
  if (!SuperFamicom::cartridge.has.SA1) return nullptr;
  return SuperFamicom::sa1.iram.data();
}

extern "C" unsigned dsnes_iram_size() {
  return SuperFamicom::cartridge.has.SA1 ? SuperFamicom::sa1.iram.size() : 0;
}

/* The cartridge's battery RAM as RetroAchievements sees it ("Cartridge RAM"): the SA-1's BW-RAM,
   the Super FX's RAM, or the plain cartridge RAM. Null and 0 for a cartridge without any. */
extern "C" const unsigned char* dsnes_cart_ram() {
  if (SuperFamicom::cartridge.has.SA1) return SuperFamicom::sa1.bwram.data();
  if (SuperFamicom::cartridge.has.SuperFX) return SuperFamicom::superfx.ram.data();
  return SuperFamicom::cartridge.ram.data();
}

extern "C" unsigned dsnes_cart_ram_size() {
  if (SuperFamicom::cartridge.has.SA1) return SuperFamicom::sa1.bwram.size();
  if (SuperFamicom::cartridge.has.SuperFX) return SuperFamicom::superfx.ram.size();
  return SuperFamicom::cartridge.ram.size();
}

// The cartridge's own save.
extern "C" const unsigned char* dsnes_sram(unsigned* size) {
  *size = SuperFamicom::cartridge.ram.size();
  return SuperFamicom::cartridge.ram.data();
}
