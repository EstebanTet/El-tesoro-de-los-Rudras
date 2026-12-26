/* Included before shaders/shader_output.cpp: its window is a picture in memory, drawn off the
   screen by a GL context of its own, and "swapping buffers" leaves it for Flutter. */
#pragma once
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <android/native_window.h>

EGLDisplay rudras_eglGetDisplay(EGLNativeDisplayType);
EGLSurface rudras_eglCreateWindowSurface(EGLDisplay, EGLConfig, ANativeWindow*, const EGLint*);
EGLBoolean rudras_eglSwapBuffers(EGLDisplay, EGLSurface);

#define eglGetDisplay rudras_eglGetDisplay
#define eglCreateWindowSurface rudras_eglCreateWindowSurface
#define eglSwapBuffers rudras_eglSwapBuffers
/* The display may be the one the window of the app uses: it is not ours to close. */
#define eglTerminate(display) ((void)(display))
#undef EGL_WINDOW_BIT
#define EGL_WINDOW_BIT EGL_PBUFFER_BIT
