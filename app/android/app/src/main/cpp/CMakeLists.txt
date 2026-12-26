# DSnes in-app emulator (phase 5.0, "Option A").
#
# bsnes (GPLv3, libretro fork, git submodule at third_party/bsnes) is built as a
# static library from the same source list as its own jni/Android.mk, then
# linked with the DSnes frontend (dsnes_emu.cpp) into libdsnes_emu.so.
# Snes9x is never linked: its non-commercial license conflicts with the GPL.
cmake_minimum_required(VERSION 3.22.1)
project(dsnes_emu C CXX)

include(${CMAKE_CURRENT_SOURCE_DIR}/bsnes.cmake)

#[[ Shaders for the top screen (cpp/shaders/): RetroArch Slang presets run by
    librashader, which is loaded at run time (librashader.so in jniLibs, built by
    tool/build_librashader.sh). Without it the module simply stays off. Turn the
    whole module off with -DDSNES_SHADERS=OFF; the JNI entry points stay, answering "off". ]]
option(DSNES_SHADERS "Build the shader module" ON)

#[[ Achievements (cpp/achievements/): RetroAchievements through rcheevos (MIT, git submodule at
    third_party/rcheevos), built as a static library. Turn the module off with
    -DDSNES_ACHIEVEMENTS=OFF; the JNI entry points stay, answering with an error. ]]
option(DSNES_ACHIEVEMENTS "Build the achievements module" ON)

add_library(dsnes_emu SHARED dsnes_emu.cpp)
target_compile_options(dsnes_emu PRIVATE -O2 -std=c++17 -Wall)
target_link_libraries(dsnes_emu bsnes android log aaudio)
target_sources(dsnes_emu PRIVATE shaders/shader_jni.cpp)
if(DSNES_SHADERS)
  target_sources(dsnes_emu PRIVATE shaders/shader_output.cpp)
  target_compile_definitions(dsnes_emu PRIVATE DSNES_SHADERS)
  target_link_libraries(dsnes_emu EGL GLESv3)
else()
  target_sources(dsnes_emu PRIVATE shaders/shader_off.cpp)
endif()

target_sources(dsnes_emu PRIVATE achievements/ra_jni.cpp achievements/ra_memory_map.cpp achievements/ra_utf.cpp)
if(DSNES_ACHIEVEMENTS)
  set(RCHEEVOS ${CMAKE_CURRENT_SOURCE_DIR}/../../../../../third_party/rcheevos)
  #[[ RC_CLIENT_SUPPORTS_HASH turns on rc_client's own ROM hashing. Neither the disc readers nor
      Lua are used: only the cartridge hashes. ]]
  add_library(rcheevos STATIC
    ${RCHEEVOS}/src/rc_client.c
    ${RCHEEVOS}/src/rc_compat.c
    ${RCHEEVOS}/src/rc_util.c
    ${RCHEEVOS}/src/rc_version.c
    ${RCHEEVOS}/src/rcheevos/alloc.c
    ${RCHEEVOS}/src/rcheevos/condition.c
    ${RCHEEVOS}/src/rcheevos/condset.c
    ${RCHEEVOS}/src/rcheevos/consoleinfo.c
    ${RCHEEVOS}/src/rcheevos/format.c
    ${RCHEEVOS}/src/rcheevos/lboard.c
    ${RCHEEVOS}/src/rcheevos/memref.c
    ${RCHEEVOS}/src/rcheevos/operand.c
    ${RCHEEVOS}/src/rcheevos/richpresence.c
    ${RCHEEVOS}/src/rcheevos/runtime.c
    ${RCHEEVOS}/src/rcheevos/runtime_progress.c
    ${RCHEEVOS}/src/rcheevos/trigger.c
    ${RCHEEVOS}/src/rcheevos/value.c
    ${RCHEEVOS}/src/rapi/rc_api_common.c
    ${RCHEEVOS}/src/rapi/rc_api_editor.c
    ${RCHEEVOS}/src/rapi/rc_api_info.c
    ${RCHEEVOS}/src/rapi/rc_api_runtime.c
    ${RCHEEVOS}/src/rapi/rc_api_user.c
    ${RCHEEVOS}/src/rhash/aes.c
    ${RCHEEVOS}/src/rhash/cdreader.c
    ${RCHEEVOS}/src/rhash/hash.c
    ${RCHEEVOS}/src/rhash/hash_disc.c
    ${RCHEEVOS}/src/rhash/hash_encrypted.c
    ${RCHEEVOS}/src/rhash/hash_rom.c
    ${RCHEEVOS}/src/rhash/hash_zip.c
    ${RCHEEVOS}/src/rhash/md5.c)
  target_include_directories(rcheevos PUBLIC ${RCHEEVOS}/include PRIVATE ${RCHEEVOS}/src)
  target_compile_definitions(rcheevos PUBLIC RC_CLIENT_SUPPORTS_HASH RC_STATIC)
  target_compile_options(rcheevos PRIVATE -O2 -w)
  target_sources(dsnes_emu PRIVATE achievements/ra_session.cpp achievements/ra_load_gate.cpp)
  target_link_libraries(dsnes_emu rcheevos)
else()
  target_sources(dsnes_emu PRIVATE achievements/ra_off.cpp)
endif()
