/* The picture of the game, from the thread that draws it to the one of Flutter that shows it.
   dsnes_emu.cpp writes it in memory as it is; with a filter, shaders/ draws it with GL off the
   screen and it is read back here. */
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES3/gl3.h>
#include <android/native_window_jni.h>

#include <atomic>
#include <cstring>
#include <mutex>
#include <vector>

#include "api.h"
#include "rudras.h"

namespace {

struct Picture {
  std::vector<uint32_t> px;
  uint32_t w = 0, h = 0;
};

std::mutex g_mutex;
Picture g_ready, g_shown;  // g_shown: only Flutter's
bool g_fresh = false;
void (*g_tell)(void*) = nullptr;
void* g_user = nullptr;

/// Leaves `made`, and takes an old one to write over.
void post(Picture& made) {
  void (*tell)(void*);
  void* user;
  {
    std::lock_guard<std::mutex> lock(g_mutex);
    std::swap(made, g_ready);
    g_fresh = true;
    tell = g_tell;
    user = g_user;
  }
  if (tell) tell(user);
}

}  // namespace

struct ANativeWindow : _jobject {
  int32_t w = 0, h = 0;  // on the screen
  std::atomic<int> refs{1};
  Picture made;
};

void ANativeWindow_acquire(ANativeWindow* w) { ++w->refs; }
void ANativeWindow_release(ANativeWindow* w) {
  if (--w->refs == 0) delete w;
}
ANativeWindow* ANativeWindow_fromSurface(JNIEnv*, jobject surface) {
  auto* w = static_cast<ANativeWindow*>(surface);
  ANativeWindow_acquire(w);
  return w;
}
int32_t ANativeWindow_setBuffersGeometry(ANativeWindow* w, int32_t width, int32_t height, int32_t) {
  w->made.w = (uint32_t)width;
  w->made.h = (uint32_t)height;
  return 0;
}
namespace {
int32_t g_lockW, g_lockH;  // only one window is drawn at a time, by one thread
}
int32_t ANativeWindow_lock(ANativeWindow* w, ANativeWindow_Buffer* out, ARect*) {
  if (w->made.w) g_lockW = (int32_t)w->made.w, g_lockH = (int32_t)w->made.h;
  w->made.px.resize((size_t)g_lockW * (size_t)g_lockH);
  *out = {g_lockW, g_lockH, g_lockW, WINDOW_FORMAT_RGBX_8888, w->made.px.data()};
  return 0;
}
int32_t ANativeWindow_unlockAndPost(ANativeWindow* w) {
  w->made.w = (uint32_t)g_lockW;
  w->made.h = (uint32_t)g_lockH;
  post(w->made);
  w->made.w = 0;  // the one taken in exchange may have another size
  return 0;
}

extern "C" void Java_com_sebappz_dsnes_EmulatorActivity_nativeSetSurface(JNIEnv*, jclass, jobject);

void setSurface(ANativeWindow* window) {
  Java_com_sebappz_dsnes_EmulatorActivity_nativeSetSurface(nullptr, nullptr, window);
}

/* ---- off the screen ---- */

namespace {
thread_local ANativeWindow* t_window = nullptr;  // that of the drawing thread
}

EGLDisplay rudras_eglGetDisplay(EGLNativeDisplayType) {
  const auto open = reinterpret_cast<PFNEGLGETPLATFORMDISPLAYEXTPROC>(eglGetProcAddress("eglGetPlatformDisplayEXT"));
  const char* has = eglQueryString(EGL_NO_DISPLAY, EGL_EXTENSIONS);
  if (open && has && std::strstr(has, "EGL_MESA_platform_surfaceless")) {
    EGLDisplay d = open(EGL_PLATFORM_SURFACELESS_MESA, (void*)EGL_DEFAULT_DISPLAY, nullptr);
    if (d != EGL_NO_DISPLAY && eglInitialize(d, nullptr, nullptr)) return d;
  }
  return eglGetDisplay(EGL_DEFAULT_DISPLAY);
}

EGLSurface rudras_eglCreateWindowSurface(EGLDisplay display, EGLConfig config, ANativeWindow* window, const EGLint*) {
  t_window = window;
  const EGLint size[] = {EGL_WIDTH, window->w, EGL_HEIGHT, window->h, EGL_NONE};
  return eglCreatePbufferSurface(display, config, size);
}

EGLBoolean rudras_eglSwapBuffers(EGLDisplay, EGLSurface) {
  ANativeWindow* window = t_window;
  if (!window) return EGL_FALSE;
  const size_t w = (size_t)window->w, h = (size_t)window->h;
  Picture& made = window->made;
  static thread_local std::vector<uint32_t> upward;  // GL gives the lowest row first
  upward.resize(w * h);
  glBindFramebuffer(GL_READ_FRAMEBUFFER, 0);
  glBindBuffer(GL_PIXEL_PACK_BUFFER, 0);
  glPixelStorei(GL_PACK_ALIGNMENT, 4);
  glPixelStorei(GL_PACK_ROW_LENGTH, 0);
  glReadPixels(0, 0, (GLsizei)w, (GLsizei)h, GL_RGBA, GL_UNSIGNED_BYTE, upward.data());
  made.px.resize(w * h);
  for (size_t y = 0; y < h; ++y) std::memcpy(&made.px[y * w], &upward[(h - 1 - y) * w], w * sizeof(uint32_t));
  made.w = (uint32_t)w;
  made.h = (uint32_t)h;
  post(made);
  return EGL_TRUE;
}

extern "C" {

void rudras_on_frame(void (*ready)(void*), void* user) {
  std::lock_guard<std::mutex> lock(g_mutex);
  g_tell = ready;
  g_user = user;
}

int rudras_frame(const uint8_t** pixels, uint32_t* width, uint32_t* height) {
  std::lock_guard<std::mutex> lock(g_mutex);
  if (g_fresh) std::swap(g_ready, g_shown), g_fresh = false;
  *pixels = reinterpret_cast<const uint8_t*>(g_shown.px.data());
  *width = g_shown.w;
  *height = g_shown.h;
  return g_shown.px.empty() ? 0 : 1;
}

void rudras_show(int width, int height) {
  if (width <= 0 || height <= 0) return setSurface(nullptr);
  auto* window = new ANativeWindow;
  window->w = width;
  window->h = height;
  setSurface(window);
  ANativeWindow_release(window);
}

}  // extern "C"
