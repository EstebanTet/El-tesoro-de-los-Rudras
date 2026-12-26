/* A window as dsnes_emu.cpp and shaders/ know it: here, a place in memory where the finished
   picture is left for Flutter (window.cpp). */
#pragma once
#include <cstdint>

struct ANativeWindow;
struct ARect;
struct ANativeWindow_Buffer {
  int32_t width, height, stride, format;
  void* bits;
};
enum { WINDOW_FORMAT_RGBX_8888 = 2 };

void ANativeWindow_acquire(ANativeWindow*);
void ANativeWindow_release(ANativeWindow*);
int32_t ANativeWindow_setBuffersGeometry(ANativeWindow*, int32_t width, int32_t height, int32_t format);
int32_t ANativeWindow_lock(ANativeWindow*, ANativeWindow_Buffer*, ARect*);
int32_t ANativeWindow_unlockAndPost(ANativeWindow*);
