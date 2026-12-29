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

// Runs one of the game's own routines, with the state just loaded: `with`, on the stack as it expects to find it, is
// the bank it goes back to and then where it returns, a loop that does nothing. Then frame by frame until dsnes_called.
constexpr unsigned kNothing = 0xc0a9e7;

extern "C" bool dsnes_call(unsigned routine) {
  auto& cpu = SuperFamicom::cpu;
  const unsigned char* rom = SuperFamicom::cartridge.rom.data();
  const unsigned at = kNothing - 0xc00000;
  if (SuperFamicom::cartridge.rom.size() <= at + 1 || rom[at] != 0x80 || rom[at + 1] != 0xfe) return false;
  auto push = [&](unsigned char value) { cpu.wram[(unsigned short)cpu.r.s.w] = value, cpu.r.s.w--; };
  push((kNothing - 1) >> 8 & 0xff), push((kNothing - 1) & 0xff), push(0);
  cpu.r.pc.d = routine;
  cpu.r.d.w = 0x600;
  cpu.r.b = 0x7e;
  cpu.r.e = false, cpu.r.wai = false, cpu.r.stp = false;
  cpu.r.p.m = cpu.r.p.x = cpu.r.p.d = cpu.r.p.c = false;
  return true;
}

extern "C" bool dsnes_called() {
  const unsigned at = SuperFamicom::cpu.r.pc.d;
  return at >= kNothing && at <= kNothing + 2;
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
