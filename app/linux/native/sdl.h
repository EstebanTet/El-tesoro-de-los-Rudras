#pragma once
#include <SDL.h>

/// Starts a part of SDL; from any thread, as many times as wanted.
bool startSdl(Uint32 part);

/// The sound's output has gone: it is opened again (sound.cpp).
void soundRemoved(SDL_AudioDeviceID id);
