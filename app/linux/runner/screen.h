#pragma once
#include <flutter_linux/flutter_linux.h>

/// The game's picture as a texture for Flutter, and what the app asks of its window
/// (channel "rudras/window").
void screen_start(FlView* view, GtkWindow* window);
