// Whose painted face (assets/faces) and whose name a character has, by its class.
#pragma once

namespace rudra {

constexpr int kFaces = 15;

// Rostam and Huey, with Sion at the start, are made from the sheets of Foxy and Ture, and their names
// stay in the record until the game is loaded. Their number is that of their class.
constexpr int nameOf(int kind, int who) { return kind == 15 || kind == 16 ? kind : who; }

// Whose face a class has, or -1. Rostam and Huey are 15 and 16, and Surlent in their bodies 13 and
// 14: the same figures (table of the game at $C1:21B5).
constexpr int faceOf(int kind) { return kind < 0 || kind > 16 ? -1 : kind >= kFaces ? kind - 2 : kind; }

}  // namespace rudra
