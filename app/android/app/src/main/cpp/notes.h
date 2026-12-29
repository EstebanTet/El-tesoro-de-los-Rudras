// What the bottom screen knows of a game: the maps, the rooms, the notebook, the enemies met and
// the mantras put aside. Each saved game has its own, in a file that also tells the save it belongs to, so none sees those of another.
#pragma once

#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <string>
#include <vector>

#include "bestiary.h"
#include "journal.h"
#include "mantra_reserve.h"
#include "map_store.h"
#include "room_store.h"
#include "story_mantras.h"

namespace rudra {

// To know a save by what it holds.
inline uint64_t markOf(const uint8_t* data, size_t size) {
  uint64_t h = 0xcbf29ce484222325;
  for (size_t i = 0; i < size; ++i) h = (h ^ data[i]) * 0x100000001b3;
  return h;
}

// The game keeps at $7E:9001 the save it goes on from. In a game that has never been saved in its own menu it is
// all $FF, or all zeros if it was begun with "new game".
constexpr int kOwnSave = 0xfff, kPlayed = 0x9001;
inline bool allOf(const uint8_t* at, int size, uint8_t value) {
  return std::all_of(at, at + size, [value](uint8_t b) { return b == value; });
}
inline bool neverSaved(const uint8_t* wram) { return allOf(wram + kPlayed, kOwnSave, 0xff) || allOf(wram + kPlayed, kOwnSave, 0); }
// The console has just started: there are no characters either.
inline bool justStarted(const uint8_t* wram) { return allOf(wram + kPlayed, kOwnSave, 0) && allOf(wram + 0xc00, 0x200, 0); }

struct Notes {
  MapStore maps;
  RoomStore rooms;
  Journal journal;
  Bestiary beasts;
  MantraReserve mantras;
  StoryAnswers answers;

  void clear() { each([](auto& store) { store.clear(); }); }

  bool save(const std::string& path, uint64_t owner) const {
    const std::string tmp = path + ".tmp";
    FILE* f = std::fopen(tmp.c_str(), "wb");
    if (!f) return false;
    bool ok = std::fwrite(kHead, 1, 4, f) == 4 && std::fwrite(&owner, 1, 8, f) == 8;
    each([&](const auto& store) {
      const long at = std::ftell(f);
      uint32_t size = 0;
      ok = ok && std::fwrite(&size, 1, 4, f) == 4;
      store.write(f);
      const long end = std::ftell(f);
      size = (uint32_t)(end - at - 4);
      ok = ok && !std::fseek(f, at, SEEK_SET) && std::fwrite(&size, 1, 4, f) == 4 && !std::fseek(f, end, SEEK_SET);
    });
    ok = ok && !std::ferror(f);
    ok = !std::fclose(f) && ok;
    if (ok && !std::rename(tmp.c_str(), path.c_str())) return true;
    std::remove(tmp.c_str());
    return false;
  }

  // Whether the file is there and is of that save.
  static bool of(const std::string& path, uint64_t owner) {
    FILE* f = std::fopen(path.c_str(), "rb");
    if (!f) return false;
    const bool ok = head(f) == owner && !std::ferror(f) && !std::feof(f);
    std::fclose(f);
    return ok;
  }

  // Those of that save, or none.
  bool open(const std::string& path, uint64_t owner) {
    clear();
    if (!of(path, owner)) return false;
    FILE* f = std::fopen(path.c_str(), "rb");
    if (!f) return false;
    head(f);
    bool ok = true;
    each([&](auto& store) {
      uint32_t size = 0;
      const size_t got = ok ? std::fread(&size, 1, 4, f) : 0;
      if (((const void*)&store == &mantras || (const void*)&store == &answers) && ok && !got) return;  // until 1.8.1 and 1.9.4 there were none
      if (got != 4 || size > kMost) { ok = false; return; }
      std::vector<char> bytes(size);
      ok = std::fread(bytes.data(), 1, size, f) == size;
      FILE* part = ok && size ? fmemopen(bytes.data(), size, "rb") : nullptr;
      if (!part) return;
      store.read(part);
      std::fclose(part);
    });
    std::fclose(f);
    if (!ok) clear();
    return ok;
  }

 private:
  static constexpr char kHead[4] = {'R', 'N', 'T', '1'};
  static constexpr uint32_t kMost = 1 << 24;

  static uint64_t head(FILE* f) {
    char what[4] = {};
    uint64_t owner = 0;
    if (std::fread(what, 1, 4, f) != 4 || std::fread(&owner, 1, 8, f) != 8) return 0;
    return std::equal(what, what + 4, kHead) ? owner : 0;
  }
  template <typename Do> void each(Do what) { what(maps), what(rooms), what(journal), what(beasts), what(mantras), what(answers); }
  template <typename Do> void each(Do what) const { what(maps), what(rooms), what(journal), what(beasts), what(mantras), what(answers); }
};

}  // namespace rudra
