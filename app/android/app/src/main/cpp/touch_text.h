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

// What Solon mutters is a saying of fortune-tellers in Japanese: it may hit, it may miss. The Spanish
// translation turned it into something else. The two lines take the same room as the old ones.
inline bool tellSaying(uint8_t* rom, size_t size) {
  constexpr size_t kAt = 0x3ba492;
  const std::string old[] = {"Om mucho pene cuelga...", "Om mucho pene cuelga..."}, now[] = {"A veces se acierta...", "Y otras veces se falla..."};
  const size_t first = old[0].size(), all = first + 1 + old[1].size();
  if (!rom || size < kAt + all) return false;
  uint8_t* at = rom + kAt;
  const uint8_t line = at[first];  // what the game goes to the next line with
  auto is = [&](size_t i, char c) { return at[i] == letter(c); };
  for (size_t i = 0; i < first; ++i) if (!is(i, old[0][i]) || !is(first + 1 + i, old[1][i])) return false;
  for (char c : now[0]) *at++ = letter(c);
  *at++ = line;
  for (char c : now[1]) *at++ = letter(c);
  return true;
}

}  // namespace rudra
