// The list of mantras to write says "copy with the Y button": with a finger it is done by staying
// on the word. Changed in the ROM in memory, never in the file.
//
// $C0:706A is LDX #address of that text, in bank $F0. The new one goes where the bank is empty.
#pragma once

#include <algorithm>
#include <cstddef>
#include <cstdint>
#include <string>

namespace rudra {

// Letters of the translations' text. '~' is an e with accent.
inline uint8_t letter(char c) {
  if (c >= 'a' && c <= 'z') return (uint8_t)(0xcc + c - 'a');
  if (c >= 'A' && c <= 'Z') return (uint8_t)(0xe6 + c - 'A');
  return c == ' ' ? 0x50 : c == '.' ? 0x19 : c == ':' ? 0x36 : c == ',' ? 0x1a : c == '~' ? 0xbd : 0;
}

inline bool tellCopy(uint8_t* rom, size_t size) {
  constexpr size_t kLoad = 0x706a, kBank = 0x300000, kFree = 0x7000;
  if (!rom || size < 0x400000 || rom[kLoad] != 0xa2) return false;
  const int old = rom[kLoad + 1] | rom[kLoad + 2] << 8;
  const char* text = nullptr;
  auto says = [&](const char* t) {
    for (size_t i = 0; t[i]; ++i) if (rom[kBank + old + i] != letter(t[i])) return false;
    return true;
  };
  if (says("Copia con el Bot")) text = "Copia: mant~n la palabra, o Y, y toca un hueco.";
  else if (says("Copy with Y B")) text = "Copy: hold the word, or Y, then touch a line.";
  else return false;  // Japanese, or already done
  const std::string t = text;
  const uint8_t* at = rom + kBank + kFree;
  if (!std::all_of(at, at + t.size() + 1, [&](uint8_t b) { return b == *at; }) || (*at && *at != 0xff)) return false;
  for (size_t i = 0; i <= t.size(); ++i) rom[kBank + kFree + i] = i < t.size() ? letter(t[i]) : 0;
  rom[kLoad + 1] = kFree & 0xff;
  rom[kLoad + 2] = kFree >> 8;
  return true;
}

}  // namespace rudra
