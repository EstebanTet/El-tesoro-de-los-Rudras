#pragma once
struct ANativeWindow;

/// The window the game is drawn on from now on (nullptr: none).
void setSurface(ANativeWindow*);
