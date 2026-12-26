# The console: bsnes-hd with our changes, as the static library "bsnes". For the app on Android
# (CMakeLists.txt) and the one on Linux (app/linux/native).
# Core: bsnes (libretro fork) or bsnes-hd (DerKoun's fork, GPLv3, adds HD
# Mode 7 and widescreen). Same source layout and libretro API.
set(DSNES_CORE "bsnes-hd" CACHE STRING "bsnes or bsnes-hd")
set(BSNES ${CMAKE_CURRENT_LIST_DIR}/../../../../../third_party/${DSNES_CORE})

set(BSNES_SOURCES
  ${BSNES}/bsnes/target-libretro/libretro.cpp
  ${BSNES}/bsnes/emulator/emulator.cpp
  ${BSNES}/libco/libco.c
  ${BSNES}/bsnes/filter/filter.cpp
  ${BSNES}/bsnes/lzma/lzma.cpp
  ${BSNES}/bsnes/sfc/interface/interface.cpp
  ${BSNES}/bsnes/sfc/system/system.cpp
  ${BSNES}/bsnes/sfc/controller/controller.cpp
  ${BSNES}/bsnes/sfc/cartridge/cartridge.cpp
  ${BSNES}/bsnes/sfc/memory/memory.cpp
  ${BSNES}/bsnes/sfc/cpu/cpu.cpp
  ${BSNES}/bsnes/sfc/smp/smp.cpp
  ${BSNES}/bsnes/sfc/dsp/dsp.cpp
  ${BSNES}/bsnes/sfc/ppu/ppu.cpp
  ${BSNES}/bsnes/sfc/ppu-fast/ppu.cpp
  ${BSNES}/bsnes/sfc/expansion/expansion.cpp
  ${BSNES}/bsnes/sfc/coprocessor/coprocessor.cpp
  ${BSNES}/bsnes/sfc/slot/slot.cpp
  ${BSNES}/bsnes/gb/Core/apu.c
  ${BSNES}/bsnes/gb/Core/camera.c
  ${BSNES}/bsnes/gb/Core/display.c
  ${BSNES}/bsnes/gb/Core/gb.c
  ${BSNES}/bsnes/gb/Core/joypad.c
  ${BSNES}/bsnes/gb/Core/mbc.c
  ${BSNES}/bsnes/gb/Core/memory.c
  ${BSNES}/bsnes/gb/Core/printer.c
  ${BSNES}/bsnes/gb/Core/random.c
  ${BSNES}/bsnes/gb/Core/rewind.c
  ${BSNES}/bsnes/gb/Core/save_state.c
  ${BSNES}/bsnes/gb/Core/sgb.c
  ${BSNES}/bsnes/gb/Core/sm83_cpu.c
  ${BSNES}/bsnes/gb/Core/symbol_hash.c
  ${BSNES}/bsnes/gb/Core/timing.c
  ${BSNES}/bsnes/processor/arm7tdmi/arm7tdmi.cpp
  ${BSNES}/bsnes/processor/spc700/spc700.cpp
  ${BSNES}/bsnes/processor/wdc65816/wdc65816.cpp
)

#[[ The light of the port must leave the text windows alone, so each point of the picture says
    where it comes from: its layer goes in the byte the core leaves free (7 = a line of fine
    text). The core is a submodule: the change is made on a copy, in the build folder. ]]
if(DSNES_CORE STREQUAL "bsnes-hd")
  set(PPU ${BSNES}/bsnes/sfc/ppu-fast)
  file(READ ${PPU}/line.cpp LINE_CPP)
  string(REPLACE "pixel(x, above[x], below[x], 0, 0, 0, bgFixedColors[0])"
    "((pixel(x, above[x], below[x], 0, 0, 0, bgFixedColors[0]) & 0xffffff) | (uint)(hires ? 7 : above[x].source) << 24)"
    LINE_CPP "${LINE_CPP}")
  string(REPLACE "pixel(x, below[x], above[x], 0, 0, 0, bgFixedColors[0])"
    "((pixel(x, below[x], above[x], 0, 0, 0, bgFixedColors[0]) & 0xffffff) | 7u << 24)"
    LINE_CPP "${LINE_CPP}")
  string(REPLACE "(prev + curr - ((prev ^ curr) & 0x00010101)) >> 1"
    "((prev & 0xffffff) + (curr & 0xffffff) - ((prev ^ curr) & 0x00010101)) >> 1 | 7u << 24"
    LINE_CPP "${LINE_CPP}")
  # The colours chosen for the game's windows go in just before each line is drawn: wide_map.cpp.
  string(REPLACE "auto PPU::Line::render(bool fieldID) -> void {"
    "extern \"C\" void dsnes_tint_line(uint, uint16*);\nauto PPU::Line::render(bool fieldID) -> void {\n  dsnes_tint_line(io.bgMode, cgram);"
    LINE_CPP "${LINE_CPP}")
  if(NOT LINE_CPP MATCHES "dsnes_tint_line.io.bgMode, cgram")
    message(FATAL_ERROR "bsnes-hd has changed: the windows cannot be tinted in line.cpp")
  endif()
  if(NOT LINE_CPP MATCHES "hires . 7 : above" OR NOT LINE_CPP MATCHES ">> 1 . 7u << 24")
    message(FATAL_ERROR "bsnes-hd has changed: the layers cannot be marked in line.cpp")
  endif()
  file(WRITE ${CMAKE_CURRENT_BINARY_DIR}/ppu/line.cpp.new "${LINE_CPP}")
  configure_file(${CMAKE_CURRENT_BINARY_DIR}/ppu/line.cpp.new ${CMAKE_CURRENT_BINARY_DIR}/ppu/line.cpp COPYONLY)
  configure_file(${PPU}/ppu.cpp ${CMAKE_CURRENT_BINARY_DIR}/ppu/ppu.cpp COPYONLY)
  list(REMOVE_ITEM BSNES_SOURCES ${PPU}/ppu.cpp)
  list(APPEND BSNES_SOURCES ${CMAKE_CURRENT_BINARY_DIR}/ppu/ppu.cpp)
endif()

# Ours: the game's memory for the frontend, the maps in 16:9 and what the
# panel shows.
add_library(bsnes STATIC ${BSNES_SOURCES}
  ${CMAKE_CURRENT_LIST_DIR}/wram.cpp ${CMAKE_CURRENT_LIST_DIR}/wide_map.cpp ${CMAKE_CURRENT_LIST_DIR}/rudra_battle.cpp)
target_include_directories(bsnes PUBLIC ${BSNES} ${BSNES}/bsnes)
target_include_directories(bsnes PRIVATE ${BSNES}/bsnes/sfc/ppu-fast)
target_compile_definitions(bsnes PUBLIC
  __LIBRETRO__ GB_INTERNAL DISABLE_DEBUGGER $<$<BOOL:${ANDROID}>:PLATFORM_ANDROID>
  $<$<STREQUAL:${DSNES_CORE},bsnes-hd>:DSNES_BSNES_HD>)
#[[ bsnes-hd specializes std::is_signed for 128-bit integers; the libc++ of NDK 30 turns that into
    an error (-w does not hide it). The code is third party, so the check is switched off here. ]]
target_compile_options(bsnes PRIVATE -O3 -fomit-frame-pointer -ffast-math -w
  $<$<COMPILE_LANGUAGE:CXX>:-std=c++17 -fexceptions -frtti -Wno-invalid-specialization>)
