// "Where was I?": the sentences to remember among the last ones said. By rules alone, so nothing
// leaves the device and nothing is made up: they are the game's own words.
#pragma once

#include <algorithm>
#include <cstdint>
#include <set>
#include <string>
#include <vector>

namespace rudra {

struct Sentence {
  std::string who, words;  // `who` is empty when nobody is named
  bool operator==(const Sentence& o) const { return who == o.who && words == o.words; }
};

inline bool letterAt(const std::string& s, size_t i) {
  const uint8_t c = i < s.size() ? s[i] : 0;
  return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= 0xc3 && c < 0xe0) ||
         (c >= 0x80 && c < 0xc0 && i && (uint8_t)s[i - 1] >= 0xc3 && (uint8_t)s[i - 1] < 0xe0);
}

// A whole word, or the beginning of one with `open`.
inline bool hasWord(const std::string& s, const std::string& word, bool open = false) {
  for (size_t at = 0; !word.empty() && (at = s.find(word, at)) != std::string::npos; ++at) {
    if ((!at || !letterAt(s, at - 1)) && (open || !letterAt(s, at + word.size()))) return true;
  }
  return false;
}

// Each speaker starts a line ("Huey: ..."), as in RudraSaid of rudra_journal.dart.
inline std::vector<Sentence> sentences(const std::string& text) {
  std::vector<Sentence> out;
  std::string who, words;
  auto close = [&] {
    const size_t from = words.find_first_not_of(' ');
    if (from != std::string::npos) out.push_back({who, words.substr(from, words.find_last_not_of(' ') + 1 - from)});
    words.clear();
  };
  for (size_t at = 0; at < text.size();) {
    if (!at || text[at - 1] == '\n') {
      const size_t colon = text.find(':', at);
      if (colon != std::string::npos && colon > at && colon - at <= 20 &&
          (colon + 1 == text.size() || text[colon + 1] == ' ' || text[colon + 1] == '\n')) {
        const std::string name = text.substr(at, colon - at);
        if (name.find_first_of(".!?,\n") == std::string::npos && name.find("\xc2") == std::string::npos && name.find("\xe2") == std::string::npos) {
          close();
          who = name;
          at = colon + 1;
          continue;
        }
      }
    }
    const char c = text[at++];
    words += c == '\n' ? ' ' : c;
    const bool ends = c == '.' || c == '!' || c == '?';
    if (!ends || (at < text.size() && text[at] != ' ' && text[at] != '\n')) continue;
    const size_t next = text.find_first_not_of(" \n", at);  // "The legendary... jade" goes on
    if (next == std::string::npos || !(text[next] >= 'a' && text[next] <= 'z')) close();
  }
  close();
  return out;
}

// What tells where to go or what to do, in the languages the game can be in. Small letters.
inline bool tellsWhatToDo(std::string s) {
  for (char& c : s) if (c >= 'A' && c <= 'Z') c += 'a' - 'A';
  static const char* const kWhole[] = {
      "vamos", "vayamos", "volvamos", "busquemos", "tenemos que", "tendremos que", "tienes que", "tendrás que", "hay que", "habrá que",
      "debemos", "debes", "deberíamos", "deberías", "necesitamos", "necesitas", "necesito", "ve a", "ve al", "vete a", "id a", "dirígete", "dirigíos", "busca", "buscad", "regresa",
      "escapado", "escapó", "hacia el", "hacia la", "en dirección a", "solicita tu presencia",
      "let's", "we must", "you must", "i must", "we have to", "you have to", "we need", "you need", "i need", "we should", "you should",
      "go to", "go back", "head to", "head for", "return to", "look for", "has escaped", "escaped", "headed for", "heading for", "wants to see you"};
  for (const char* w : kWhole) if (hasWord(s, w)) return true;
  return false;
}

// Words of the names of places by which they are called when talking ("la Torre").
inline void placeWords(const std::string& name, std::set<std::string>& out) {
  for (size_t i = 0, end; i < name.size(); i = end + 1) {
    end = std::min(name.find(' ', i), name.size());
    if (end - i >= 4 && name[i] >= 'A' && name[i] <= 'Z') out.insert(name.substr(i, end - i));
  }
}

// `texts` from old to new. At most `most`, in the order they were said.
inline std::vector<Sentence> worthRemembering(const std::vector<std::string>& texts, const std::set<std::string>& places,
                                              const std::set<std::string>& mantras, size_t most = 2) {
  constexpr size_t kBack = 40;
  std::set<std::string> people;
  std::vector<std::vector<Sentence>> all;
  for (const auto& t : texts) {
    all.push_back(sentences(t));
    for (const auto& s : all.back()) if (s.who.size() > 2) people.insert(s.who);
  }
  struct Pick { double worth; size_t text; Sentence s; };
  std::vector<Pick> picks;
  for (size_t i = all.size() > kBack ? all.size() - kBack : 0; i < all.size(); ++i) {
    Pick best{0, i, {}};
    for (const auto& s : all[i]) {
      if (s.words.size() < 22 || s.words.size() > 180) continue;
      double worth = tellsWhatToDo(s.words) ? 4 : 0;
      for (const auto& p : places) if (hasWord(s.words, p)) { worth += 2; break; }
      for (const auto& p : people) if (p != s.who && hasWord(s.words, p)) { worth += 1; break; }
      for (const auto& m : mantras) if (hasWord(s.words, m)) { worth += 1; break; }
      if (s.words.back() == '?') worth -= 3;
      if (hasWord(s.words, "Si") || hasWord(s.words, "If")) worth -= 2;
      worth -= 0.2 * (all.size() - 1 - i);
      if (worth > best.worth) best.worth = worth, best.s = s;
    }
    if (best.worth >= 1.5) picks.push_back(best);
  }
  std::stable_sort(picks.begin(), picks.end(), [](const Pick& a, const Pick& b) { return a.worth > b.worth; });
  if (picks.size() > most) picks.resize(most);
  std::sort(picks.begin(), picks.end(), [](const Pick& a, const Pick& b) { return a.text < b.text; });
  std::vector<Sentence> out;
  for (auto& p : picks) if (std::find(out.begin(), out.end(), p.s) == out.end()) out.push_back(std::move(p.s));
  // Nothing stands out: the end of the last talk that says something.
  for (const size_t least : {22, 1}) {
    for (size_t i = all.size(); out.empty() && i--;) {
      for (size_t k = all[i].size(); out.empty() && k--;) if (all[i][k].words.size() >= least) out.push_back(all[i][k]);
    }
  }
  return out;
}

}  // namespace rudra
