// The people of the story, for the bottom screen: how to know who is speaking, what they are and which of the
// game's drawings is theirs. The drawings are made on the device, out of the ROM.
//
// Each person on a map has a figure. Of figure f, $CA:0000 + f*3 tells where its tiles are, 32 bytes each: the
// first ones are the person standing, seen from the front, in the order of [Shape]. The colours are 15, 16 bits
// each, from $D4:E200 + 30 for each palette. Which figure and which palette someone has: docs/NOTAS.md.
#pragma once

#include <algorithm>
#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>

#include "fighter_art.h"

namespace rudra {

enum class Race { Human, Giant, Danan, Reptile, Water, Other };

// The tiles that make a drawing, row after row: -1 for none, and with kTurned, seen in a mirror.
constexpr int kTurned = 0x100;
struct Shape { int wide; std::vector<int> tiles; };
inline const Shape kPlain{2, {0, 1, 4, 5, 2, 3}};
inline const Shape kBig{3, {0, 1, 8, 4, 5, 9, 2, 3, 10, 6, 7, 11}};
inline const Shape kGomorrah{3, {0, 1, 2, 6, 7, 8, 3, 4, 5, 9, 10, 11}};
inline const Shape kSurt{4, {-1, 0, 0 | kTurned, -1, 5, 6, 6 | kTurned, 5 | kTurned, 60, 61, 62, 63, 64, 65, 66, 67}};
inline const Shape kMeifa{2, {0, 0 | kTurned, 2, 2 | kTurned, 1, 1 | kTurned, 3, 3 | kTurned}};

struct Person {
  const char *spanish, *english;  // as the translations write them; empty for those who can be in the party
  Race race;
  int figure = -1, colours = 0;  // -1: the game's drawing is not known
  const Shape& shape = kPlain;
  bool hidden = false;           // the race is a surprise: not told until it has been said
};

// The place in the list is their number in the saved games: only add at the end (and who they are, in lib/i18n: rudra_who_N). The first ones are the party, in the
// order of the game's names ($C3:1608), which is not that of their classes nor of their drawings.
constexpr int kParty = 13, kRostam = 13, kHuey = 14;
inline const std::vector<Person>& cast() {
  static const std::vector<Person> all = {
      {"", "", Race::Human, 0x00, 0},                // Sion
      {"", "", Race::Human, 0x01, 1},                // Dune
      {"", "", Race::Human, 0x02, 2},                // Surlent
      {"", "", Race::Human, 0x03, 3},                // Riza
      {"", "", Race::Human, 0x05, 5},                // Foxy
      {"", "", Race::Giant, 0x08, 8, kBig},          // Ture
      {"", "", Race::Danan, 0x09, 8},                // Ramyleth
      {"", "", Race::Human, 0x0a, 10},               // Legin
      {"", "", Race::Human, 0x0b, 11},               // Sork
      {"", "", Race::Danan, 0x06, 10, kPlain, true}, // Lolo
      {"", "", Race::Human, 0x0d, 13},               // Garlyle
      {"", "", Race::Reptile, 0x0e, 15},             // Pipin
      {"", "", Race::Water, 0x0f, 15},               // Marina
      {"", "", Race::Human, 0x10, 16},               // Rostam
      {"", "", Race::Human, 0x11, 17},               // Huey
      {"Doug", "Doug", Race::Human, 0x04, 4},
      {"Rey Cryunne", "King Cryunne", Race::Human, 0x41, 79},
      {"Canciller", "Chancellor", Race::Human, 0x42, 5},
      {"Miller", "Miller", Race::Human, 0x47, 86},
      {"Taurus", "Taurus", Race::Human},
      {"Zora", "Zora", Race::Human, 0x3f, 78},
      {"Soma", "Soma", Race::Human, 0x46, 85},
      {"Aqua", "Aqua", Race::Human, 0x3b, 70},
      {"Ozne", "Ozne", Race::Human},
      {"Muench", "Muench", Race::Human, 0x39, 66},
      {"Castagia", "Castagia", Race::Human, 0x3c, 73},
      {"Miemyl", "Miemyl", Race::Human, 0x0c, 12},
      {"Eremia", "Eremia", Race::Human, 0x3a, 69},
      {"Solon", "Solon", Race::Human, 0x3e, 77},
      {"Nurk", "Nurk", Race::Human, 0x4e, 92},
      {"Jild", "Jild", Race::Human},
      {"Zeku", "Zeku", Race::Human, 0x3d, 74},
      {"Kurgan", "Kurgan", Race::Human, 0x44, 83},
      {"Cid", "Cid", Race::Human, 0x07, 7},
      {"Karla", "Karla", Race::Human},
      {"Surt", "Surt", Race::Giant, 0xfd, 185, kSurt},
      {"Abilijer", "Abilijer", Race::Giant},
      {"Opsis", "Opsis", Race::Danan, 0xe1, 241},
      {"Monju", "Monju", Race::Danan},
      {"Mayura", "Mayura", Race::Danan},
      {"Gomorrah", "Gomorrah", Race::Other, 0xf2, 197, kGomorrah},
      {"Saizou", "Saizou", Race::Other, 0xf7, 202},
      {"Meifa", "Meifa", Race::Other, 0xe4, 181, kMeifa},
      {"Mitra", "Mitra", Race::Other},
      {"Hausen", "Hausen", Race::Other},
      {"Rudra", "Rudra", Race::Other},
      {"Garm", "Garm", Race::Other},
      {"Kidal", "Kidal", Race::Other},
      {"Salas", "Salas", Race::Other},
      {"Yol-gee", "Yol-gee", Race::Other},
  };
  return all;
}

// Who a name is, or -1. `party`: the names the first ones have in this game.
inline int personNamed(const std::string& name, const std::vector<std::string>& party) {
  if (name.empty()) return -1;
  for (size_t i = 0; i < party.size(); ++i) if (party[i] == name) return (int)i;
  const auto& all = cast();
  for (size_t i = 0; i < all.size(); ++i) if (name == all[i].spanish || name == all[i].english) return (int)i;
  return -1;
}

// Those who speak in a text: each starts a line, "Name: ...".
inline std::vector<std::string> speakers(const std::string& text) {
  std::vector<std::string> out;
  for (size_t line = 0; line < text.size();) {
    const size_t end = std::min(text.find('\n', line), text.size());
    const size_t colon = text.find(':', line);
    if (colon < end && colon > line && colon - line <= 24 && (colon + 1 == end || text[colon + 1] == ' ')) {
      const std::string name = text.substr(line, colon - line);
      if (name.find_first_of(".!?,") == std::string::npos) out.push_back(name);
    }
    line = end + 1;
  }
  return out;
}

inline FighterArt personArt(const uint8_t* rom, size_t size, int who) {
  constexpr size_t kTiles = 0xa0000, kColours = 0x14e200;
  if (!rom || size < 0x200000 || who < 0 || who >= (int)cast().size() || cast()[who].figure < 0) return {};
  const Person& p = cast()[who];
  const uint8_t* where = rom + kTiles + p.figure * 3;
  const size_t from = (where[0] | where[1] << 8 | where[2] << 16) & 0x3fffff;
  FighterArt art{p.shape.wide * 8, (int)p.shape.tiles.size() / p.shape.wide * 8, {}};
  for (int y = 0; y < art.h; ++y) {
    for (int x = 0; x < art.w; ++x) {
      const int tile = p.shape.tiles[(y >> 3) * p.shape.wide + (x >> 3)];
      const size_t t = from + (tile & 0xff) * 32 + (y & 7) * 2;
      if (t + 18 > size) return {};
      const int bit = tile & kTurned ? x & 7 : 7 - (x & 7);
      int c = 0;
      for (int i = 0; tile >= 0 && i < 4; ++i) c |= (rom[t + (i & 1) + (i >> 1) * 16] >> bit & 1) << i;
      const uint8_t* k = rom + kColours + p.colours * 30 + (c - 1) * 2;
      const int colour = c ? k[0] | k[1] << 8 : 0;
      for (int i = 0; i < 3; ++i) art.rgba.push_back((uint8_t)((colour >> i * 5 & 31) * 255 / 31));
      art.rgba.push_back(c ? 255 : 0);
    }
  }
  return art;
}

}  // namespace rudra
