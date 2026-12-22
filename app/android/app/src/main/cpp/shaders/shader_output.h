/* Shader output for the built-in emulator's two screens.

   A self-contained module. Each screen is an "output": it owns an EGL/GLES context on a
   window, runs a RetroArch Slang preset on every picture through librashader, and shows the
   result. The module knows nothing about the emulator or about Flutter. The top screen
   receives RGBA pixels that are already cropped; the bottom screen receives the frames the
   bottom Flutter engine renders (Android hardware buffers).

   librashader is loaded at run time (dlopen "librashader.so"), so the app works without it:
   `available()` is then false and no output ever takes a window.

   Threads: every function is safe to call from any thread. Drawing happens on each output's
   own render thread, so submitting a picture never waits for the GPU. */
#pragma once

#include <android/hardware_buffer.h>
#include <android/native_window.h>

#include <cstddef>
#include <cstdint>
#include <string>

namespace dsnes_shader {

/// True if librashader could be loaded.
bool available();

/* Preset to use (a .slangp path); "" turns shaders off. It applies to the next
   `setWindow()` / `setBottomWindow()`: switching between "off" and "on" needs a new window,
   because a window cannot be drawn on by the CPU and by EGL in the same session. */
void setPreset(const std::string& path);

/* Preset in use. When an output owns a window and this changes, its render thread rebuilds
   the filter chain by itself (the picture keeps showing). */
bool presetSet();

/// True if the preset wants the layer of each point in its alpha (assets/shaders/rudra/).
bool wantsLayers();

/* Top screen. Gives the module the window to draw on (nullptr releases it). With a preset
   set and librashader available, the module takes the window over and returns true; the
   caller must then stop drawing on it. Otherwise it returns false and the caller keeps its
   own drawing. */
bool setWindow(ANativeWindow* window);

/// True while the module draws on the top window.
bool ownsWindow();

/* Hands over the next top-screen picture: `rgba` is `width` x `height` pixels in memory
   order R,G,B,A, `stridePixels` pixels per row. The pixels are copied. Only the latest
   picture is kept if the render thread is busy. */
void submit(const uint32_t* rgba, unsigned width, unsigned height, size_t stridePixels);

/* Bottom screen. Same contract as `setWindow()`, for the window the shaded bottom screen is
   shown on. */
bool setBottomWindow(ANativeWindow* window);

/* Hands over the next frame of the bottom screen, an RGBA8 hardware buffer the module can
   sample. The module keeps its own reference to the buffer; the caller may release its own
   right away. Only the latest frame is kept. */
void submitBottom(AHardwareBuffer* buffer);

}  // namespace dsnes_shader
