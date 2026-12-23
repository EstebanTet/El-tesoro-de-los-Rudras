// The game takes away whoever leaves its picture, 256 pixels wide, but the map goes on at the
// sides (wide_map.cpp): there they would vanish in full sight. Changed in the ROM in memory,
// never in the file; the same code in Japanese and in the translations.
//
// $C1:4B47: a character farther than 48 pixels away is not drawn at all, and stops halfway.
// $C1:324F: nor is a piece of one that is outside. 48 more pixels for the pieces, for the 44 of
// each side; 16 more for the characters.
// $C1:4AF2: a character more than 48 pixels to the left is taken as one the map has gone round for,
// and goes to the other end: 24 more pixels, or they vanish just before the edge.
#pragma once

#include <algorithm>
#include <cstddef>
#include <cstdint>

namespace rudra {

inline bool keepPeople(uint8_t* rom, size_t size) {
  // ADC #margin, CMP #margin on both sides + 256
  constexpr size_t kPieces = 0x1324f, kPeople = 0x14b47, kRound = 0x14af2;
  constexpr uint8_t pieces[] = {0x69, 0x10, 0x00, 0xc9, 0x10, 0x01}, people[] = {0x69, 0x30, 0x00, 0xc9, 0x60, 0x01};
  constexpr uint8_t round[] = {0xc9, 0x00, 0xfd};  // CMP #-48, in 1/16 pixels
  if (!rom || size < 0x20000 || !std::equal(pieces, pieces + 6, rom + kPieces) ||
      !std::equal(people, people + 6, rom + kPeople) || !std::equal(round, round + 3, rom + kRound)) {
    return false;
  }
  const auto set = [&](size_t at, int left, int all) {
    rom[at + 1] = (uint8_t)left;
    rom[at + 4] = (uint8_t)all;
    rom[at + 5] = (uint8_t)(all >> 8);
  };
  set(kPieces, 0x40, 0x170);  // from -64 to 304
  set(kPeople, 0x40, 0x180);  // from -64 to 320
  rom[kRound + 1] = 0x80;  // -72
  rom[kRound + 2] = 0xfb;
  return true;
}

}  // namespace rudra
