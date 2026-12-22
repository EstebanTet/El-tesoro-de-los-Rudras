// Letters of the game's texts, as the translations write them.
#pragma once

#include <cstddef>
#include <cstdint>
#include <string>

namespace rudra {

// Accents and signs above the plain letters; null for anything else.
inline const char* accent(int c) {
  switch (c) {
    case 0xba: return "¿";
    case 0xbb: return "¡";
    case 0xbc: return "á";
    case 0xbd: return "é";
    case 0xbe: return "í";
    case 0xbf: return "ó";
    case 0xc0: return "ú";
    case 0xc1: return "ü";
    case 0xc2: return "ñ";
    case 0xc4: return "Á";
    case 0xc5: return "É";
    case 0xc6: return "Í";
    case 0xc7: return "Ó";
    case 0xc8: return "Ú";
    case 0xca: return "Ñ";
  }
  return nullptr;
}

// One letter of a sentence; empty when it is not known.
inline std::string letter(int c) {
  if (c >= 0xe6) return std::string(1, (char)('A' + c - 0xe6));
  if (c >= 0xcc) return std::string(1, (char)('a' + c - 0xcc));
  if (const char* a = accent(c)) return a;
  if (c >= 0x20 && c <= 0x29) return std::string(1, (char)('0' + c - 0x20));
  switch (c) {
    case 0x50: return " ";
    case 0x19: return ".";
    case 0x1a: return ",";
    case 0x1b: return "?";
    case 0x1c: return "!";
    case 0x35: return "'";
    case 0x36: return ":";
    case 0x38: return "-";
    case 0x39: case 0x3a: return "\"";
  }
  return "";
}

// What the text box is saying ($7E:C000): $00 ends it, $04 is a new line, $06 waits for the
// button, and what is under $18 besides those moves or paints. Lines of a paragraph are joined.
// `asks` tells whether it waits for the button. Empty when these are not the letters known.
inline std::string sentence(const uint8_t* at, size_t most, bool* asks) {
  std::string out;
  size_t known = 0, other = 0;
  *asks = false;
  auto gap = [&out](char with) {
    while (!out.empty() && out.back() == ' ') out.pop_back();
    if (!out.empty() && out.back() != '\n') out += with;
  };
  for (size_t i = 0;; ++i) {
    if (i == most) return "";  // never ends: not a text
    const int c = at[i];
    if (!c) break;
    if (c == 0x04) gap(' ');
    else if (c == 0x05) gap('\n');
    else if (c == 0x06) { gap('\n'); *asks = true; }
    else if (c < 0x18) continue;
    else {
      const std::string l = letter(c);
      ++(l.empty() ? other : known);
      out += l;
    }
  }
  while (!out.empty() && (out.back() == ' ' || out.back() == '\n')) out.pop_back();
  return known > 1 && other * 8 <= known ? out : "";
}

}  // namespace rudra
