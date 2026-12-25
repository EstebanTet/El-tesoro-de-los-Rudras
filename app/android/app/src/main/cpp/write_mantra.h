// Writes a mantra from the bottom screen: the game's own menu does it, out of sight, and then
// everything goes back to the moment before but the new mantra. The game says what it does and costs.
//
// Its keyboard: $7E:0BBD is the number of the key and $7E:0BBE is 0, or 1 for the words at the
// right (OK is the first). The word is at $7E:0B98. Mantras at $7E:E200, 32 bytes each, with their
// name at +$1A, 6 letters; in the translations at +$00. All the names again, whole, at $7E:E600:
// 6 letters each, or 12 in the translations.
#pragma once

#include <algorithm>
#include <cstdint>
#include <string>
#include <vector>

#include "use_item.h"

namespace rudra {

enum class Written { kNotNow, kDone, kAlready, kFull, kBadWord };

struct MantraWord {
  std::vector<uint8_t> keys;     // of the game's keyboard
  std::vector<uint8_t> letters;  // as the game keeps them
};

// Capital letters for the translations, kana for the original. Nothing if something cannot be written.
inline MantraWord mantraWord(const std::string& text, bool latin) {
  // The keys of A to Z: ten to a line.
  static constexpr uint8_t kKeys[] = {0x80, 0x81, 0x82, 0x83, 0x84, 0xa9, 0xaa, 0xab, 0xac, 0xad, 0x85, 0x86, 0x87,
                                      0x88, 0x89, 0xae, 0xaf, 0xb0, 0xb1, 0xb2, 0x8a, 0x8b, 0x8c, 0x8d, 0x8e, 0xb3};
  static const std::string kKana =
      "アイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワヲン"
      "ガギグゲゴザジズゼゾダヂヅデドバビブベボパピプペポァィゥェォッャュョヴ";
  MantraWord word;
  if (latin) {
    for (const char c : text) {
      const int n = (c >= 'a' && c <= 'z' ? c - 32 : c) - 'A';
      if (n < 0 || n > 25) return {};
      word.keys.push_back(kKeys[n]);
      word.letters.push_back((uint8_t)(0xe6 + n));
    }
  } else {
    if (text.size() % 3) return {};
    for (size_t i = 0; i < text.size(); i += 3) {
      std::string k = text.substr(i, 3);
      int code = ((uint8_t)k[0] & 15) << 12 | ((uint8_t)k[1] & 63) << 6 | ((uint8_t)k[2] & 63);
      if (code >= 0x3041 && code <= 0x3094) {  // hiragana: the same one in katakana
        code += 0x60;
        k = {(char)(0xe0 | code >> 12), (char)(0x80 | (code >> 6 & 63)), (char)(0x80 | (code & 63))};
      }
      size_t at = k == "ー" ? 0 : kKana.find(k);
      while (at != std::string::npos && at % 3) at = kKana.find(k, at + 1);
      if (at == std::string::npos) return {};
      word.keys.push_back(k == "ー" ? 0x7a : (uint8_t)(0x7b + at / 3));
      word.letters.push_back(word.keys.back());
    }
  }
  return word.keys.size() <= (latin ? 12u : 6u) ? word : MantraWord{};
}

inline Written writeMantra(const UseHost& host, const std::string& text, bool latin) {
  constexpr uint32_t kUp = 1 << 4, kDown = 1 << 5, kLeft = 1 << 6, kRight = 1 << 7, kA = 1 << 8, kX = 1 << 9;
  constexpr int kMantras = 0xe200, kCount = 32, kEach = 32, kWhole = 0xe600;
  constexpr int kRow = 0xbbd, kPage = 0xbbe, kScreen = 0xbc8, kWord = 0xb98, kRows = 8;
  const int name = latin ? 0 : 0x1a, room = latin ? 12 : 6;
  const MantraWord word = mantraWord(text, latin);
  const int size = (int)word.letters.size();
  if (!size) return Written::kBadWord;
  uint8_t* w = host.wram();
  auto is = [&](const uint8_t* at) {
    for (int i = 0; i < room; ++i) if (at[i] != (i < size ? word.letters[i] : 0)) return false;
    return true;
  };
  int slot = -1;
  for (int i = kCount - 1; i >= 0; --i) {
    if (!w[kMantras + i * kEach + name] && !w[kWhole + i * room]) slot = i;
    else if (is(w + kWhole + i * room)) return Written::kAlready;
  }
  if (slot < 0) return Written::kFull;

  std::vector<uint8_t> before;
  if (!host.save(before)) return Written::kNotNow;
  auto frames = [&](uint32_t buttons, int n) { while (n-- > 0) host.run(buttons); };
  auto tap = [&](uint32_t button, int wait) { frames(button, 4); frames(0, wait); };
  auto go = [&](int where, int wanted, uint32_t less, uint32_t more) {
    for (int i = 0; i < 24; ++i) {
      const int now = host.wram()[where];
      if (now == wanted) return true;
      tap(now < wanted ? more : less, 8);
    }
    return false;
  };
  auto type = [&](int key, int aside, int wait) {
    host.wram()[kRow] = (uint8_t)key;
    host.wram()[kPage] = (uint8_t)aside;
    tap(kA, wait);
  };

  frames(0, 24);  // a step being taken ends first: until then there is no menu
  tap(kX, 56);  // the menu
  bool ok = go(kRow, 2, kUp, kDown);
  if (ok) {
    tap(kA, 48);
    // While they cannot be written yet, that line does nothing.
    ok = host.wram()[kScreen] == 2 && go(kPage, slot / kRows, kLeft, kRight) && go(kRow, slot % kRows, kUp, kDown);
  }
  if (ok) {
    tap(kA, 30);  // picks up the empty line,
    tap(kA, 50);  // and opens it
    for (const uint8_t key : word.keys) type(key, 0, 8);
    ok = is(host.wram() + kWord);
  }
  std::vector<uint8_t> made, whole;
  if (ok) {
    type(0, 1, 40);  // OK
    w = host.wram();
    made.assign(w + kMantras + slot * kEach, w + kMantras + (slot + 1) * kEach);
    whole.assign(w + kWhole + slot * room, w + kWhole + (slot + 1) * room);
    ok = std::equal(word.letters.begin(), word.letters.begin() + std::min(size, 6), made.begin() + name);
  }
  if (!host.load(before) || !ok) return Written::kNotNow;
  w = host.wram();
  std::copy(made.begin(), made.end(), w + kMantras + slot * kEach);
  std::copy(whole.begin(), whole.end(), w + kWhole + slot * room);
  return Written::kDone;
}

// Out of the player's list, as the game leaves it when its word is wiped off: the place stays empty.
inline bool eraseMantra(uint8_t* w, int n, bool latin) {
  constexpr int kMantras = 0xe200, kWhole = 0xe600, kEach = 32, kCount = 32;
  const int room = latin ? 12 : 6;
  if (n < 0 || n >= kCount || !w[kMantras + n * kEach + (latin ? 0 : 0x1a)]) return false;
  std::fill_n(w + kMantras + n * kEach, kEach, 0);
  std::fill_n(w + kWhole + n * room, room, 0);
  return true;
}

}  // namespace rudra
