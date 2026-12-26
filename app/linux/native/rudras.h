/* What the Linux app calls: the runner (picture) in C++ and the rest from Dart by FFI. */
#pragma once
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif
#define RUDRAS_API __attribute__((visibility("default")))

/* ---- the picture ---- */

/// `ready` is called from another thread each time there is a new picture.
RUDRAS_API void rudras_on_frame(void (*ready)(void*), void* user);
/// The last picture, RGBA from top to bottom; it stays there until the next call. 0: none yet.
RUDRAS_API int rudras_frame(const uint8_t** pixels, uint32_t* width, uint32_t* height);
/// Pixels the picture takes on the screen, which is the size filters draw at. 0: no picture.
RUDRAS_API void rudras_show(int width, int height);

/* ---- gamepads ---- */

/// `changed` gets the buttons held: bits 0-20, SDL_GameControllerButton; 21 and 22, the triggers;
/// from 23, up, down, left and right of the left stick, and of the right one. -1 and -2: a
/// gamepad has come or gone.
RUDRAS_API void rudras_pad_start(void (*changed)(int32_t));

#ifdef __cplusplus
}
#endif
