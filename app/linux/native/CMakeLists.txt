# librudras.so: the console, the port's own code (the same as on Android, unchanged) and what
# stands for Android here: compat/, window.cpp, sound.cpp and pad.cpp.
cmake_minimum_required(VERSION 3.22)
project(rudras C CXX)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

set(CPP ${CMAKE_CURRENT_SOURCE_DIR}/../../android/app/src/main/cpp)
include(${CPP}/bsnes.cmake)

find_package(Threads REQUIRED)
# SDL inside the library (tool/build_steamos.sh builds it), or the system's when working on it.
find_package(SDL2 REQUIRED CONFIG)
if(TARGET SDL2::SDL2-static)
  set(SDL SDL2::SDL2-static)
else()
  set(SDL SDL2::SDL2)
endif()

add_library(rudras_core SHARED
  api.cpp window.cpp sound.cpp pad.cpp
  ${CPP}/dsnes_emu.cpp ${CPP}/shaders/shader_output.cpp ${CPP}/achievements/ra_off.cpp)
target_include_directories(rudras_core PRIVATE compat ${CPP})
target_compile_definitions(rudras_core PRIVATE DSNES_SHADERS)
target_compile_options(rudras_core PRIVATE -O2 -std=c++17 -Wall -fvisibility=hidden)
set_source_files_properties(${CPP}/shaders/shader_output.cpp PROPERTIES
  COMPILE_OPTIONS "-include;${CMAKE_CURRENT_SOURCE_DIR}/compat/egl_offscreen.h")
target_link_libraries(rudras_core PRIVATE bsnes ${SDL} EGL GLESv2 Threads::Threads ${CMAKE_DL_LIBS})
target_link_options(rudras_core PRIVATE -Wl,--exclude-libs,ALL -Wl,--no-undefined -Wl,-Bsymbolic)
set_target_properties(rudras_core PROPERTIES OUTPUT_NAME rudras BUILD_RPATH "$ORIGIN" INSTALL_RPATH "$ORIGIN")
