// Which words of the dialogues are mantras: shouts and signs are in capitals too.
//
// The game writes mantras between quotes ($39 and $3A), sometimes with a letter worn away: "?" ($1B).
// Those that are said without them are in its own list, at $FF:000C: 12 letters each.
#pragma once

#include <cstddef>
#include <cstdint>
#include <cstring>
#include <set>
#include <string>

namespace rudra {

// All those of a translated ROM; none of the original, whose letters are others.
inline std::set<std::string> mantraWords(const uint8_t* rom, size_t size) {
  constexpr size_t kTexts = 0x300000, kTextsEnd = 0x3d6000, kList = 0x3f000c, kListEnd = 0x3f1b0c, kMost = 12;
  std::set<std::string> words;
  if (!rom || size < kListEnd) return words;
  auto capital = [](uint8_t c) { return c >= 0xe6; };
  for (size_t i = kTexts; i < kTextsEnd; ++i) {
    if (rom[i] != 0x39) continue;
    std::string word;
    size_t letters = 0, at = i + 1;
    for (; word.size() <= kMost && (capital(rom[at]) || rom[at] == 0x1b); ++at) {
      word += capital(rom[at]) ? (char)('A' + rom[at] - 0xe6) : '?';
      letters += capital(rom[at]);
    }
    if (rom[at] == 0x19) ++at;  // a full stop inside
    if (rom[at] == 0x3a && letters >= 2 && word.size() <= kMost) words.insert(word);
  }
  for (size_t i = kList; i < kListEnd; i += kMost) {
    std::string word;
    bool ended = false, whole = true;
    for (size_t n = 0; n < kMost; ++n) {
      const uint8_t c = rom[i + n];
      if (capital(c) && !ended) word += (char)('A' + c - 0xe6);
      else if (!c) ended = ended || !word.empty();
      else whole = false;
    }
    // The empty ones are called MANTRA or ZZZZ.
    if (whole && word.size() >= 2 && word != "MANTRA" && word.find("ZZ") == std::string::npos) words.insert(word);
  }
  return words;
}

// What is added to a mantra to change it. The characters also say several in a row, with no quotes.
inline bool isAffix(const std::string& word) {
  static const std::set<std::string> all{"LUS", "TOME", "REX", "TIO", "NA", "MEL", "RANDE", "NATES", "GON", "MIM"};
  return all.count(word) > 0;
}
inline void affixesIn(const std::string& text, std::set<std::string>& out) {
  std::string before;
  for (size_t i = 0, end; i < text.size(); i = end) {
    for (end = i; end < text.size() && text[end] >= 'A' && text[end] <= 'Z'; ++end) {}
    if (end > i) {
      const std::string word = text.substr(i, end - i);
      if (isAffix(word) && !before.empty()) out.insert(before), out.insert(word);
      before = isAffix(word) ? word : "";
    } else {
      if (!std::strchr(" .,\n", text[i])) before.clear();
      ++end;
    }
  }
}

// Those of them that are in a text.
inline void mantrasIn(const std::string& text, const std::set<std::string>& words, std::set<std::string>& out) {
  auto part = [&text](size_t i) { return i < text.size() && ((text[i] >= 'A' && text[i] <= 'Z') || text[i] == '?'); };
  auto letter = [&text](size_t i) {  // small, accented or a number
    if (i >= text.size()) return false;
    if (text[i] & 0x80) return !((uint8_t)text[i] == 0xc2 || (i && (uint8_t)text[i - 1] == 0xc2));  // neither ¿ nor ¡
    return (text[i] >= 'a' && text[i] <= 'z') || (text[i] >= '0' && text[i] <= '9');
  };
  for (size_t i = 0, end; i < text.size(); i = end + 1) {
    for (end = i; part(end); ++end) {}
    if (end == i) continue;
    std::string word = text.substr(i, end - i);
    if (words.count(word)) {  // the ones with a letter worn away come whole
      if ((i && letter(i - 1)) || letter(end)) continue;
    } else {  // a question
      const size_t from = word.find_first_not_of('?'), to = word.find_last_not_of('?');
      if (from == std::string::npos) continue;
      if ((!from && i && letter(i - 1)) || (to + 1 == word.size() && letter(end))) continue;
      word = word.substr(from, to + 1 - from);
      if (!words.count(word)) continue;
    }
    out.insert(word);
  }
}

}  // namespace rudra
