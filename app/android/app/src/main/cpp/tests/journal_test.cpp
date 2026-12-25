// g++ -std=c++17 -I.. journal_test.cpp -o t && ./t
#include <cassert>
#include <cstdio>
#include <cstring>

#include "../battle_hands.h"
#include "../journal.h"
#include "../reserve.h"
#include "../room_store.h"
#include "../rudra_text.h"

using namespace rudra;

template <typename Store>
static void save(const Store& store, const char* path) {
  FILE* f = std::fopen(path, "wb");
  store.write(f);
  std::fclose(f);
}

static void text() {
  auto say = [](std::string s, bool* asks) {
    std::vector<uint8_t> b;
    for (char c : s) {
      if (c >= 'a' && c <= 'z') b.push_back(0xcc + c - 'a');
      else if (c >= 'A' && c <= 'Z') b.push_back(0xe6 + c - 'A');
      else if (c == ' ') b.push_back(0x50);
      else b.push_back((uint8_t)c);
    }
    b.resize(200);
    return sentence(b.data(), 200, asks);
  };
  bool asks = false;
  assert(say("Hola\x04que tal\x06\x04otra cosa\x06", &asks) == "Hola que tal\notra cosa" && asks);
  assert(say("Guardar", &asks) == "Guardar" && !asks);
  assert(say("\x7f\x7f\x7f\x7f", &asks).empty());
  uint8_t endless[8];
  std::memset(endless, 0xcc, sizeof(endless));
  assert(sentence(endless, sizeof(endless), &asks).empty());
}

static void journal() {
  const char* path = "journal_test.tmp";
  std::remove(path);
  Journal j;
  j.open(path);
  j.at(1, 5, 6, -1);
  j.at(123, 5, 6, -1);
  assert(j.place().name == -1);
  j.at(123, 5, 6, 33);
  j.at(123, 5, 6, 105);
  assert(j.place().name == 33 && j.place().part == 105);
  j.at(130, 5, 6, 105);  // a room without a name
  j.settle();
  assert(j.place().name == 33 && j.place().part == -1);
  j.mantras({"IGNA"});
  j.say("Di IGNA, no Ig ni PV ni ÁBC");
  j.say("Di IGNA, no Ig ni PV ni ÁBC");
  {  // said again: the last one, not twice
    Journal again;
    for (const char* text : {"uno", "dos", "tres", "uno"}) again.say(text);
    assert(again.said().size() == 3 && again.said().back().text == "uno" && again.said().front().text == "dos");
    const int version = again.version();
    again.say("uno");
    assert(again.version() == version);
  }
  assert(j.said().size() == 1 && j.heard().size() == 1 && j.heard().count("IGNA"));
  j.at(1, 9, 9, 105);
  assert(j.place().name == -1);
  j.at(200, 9, 9, 105);  // still what was written on the way in
  assert(j.place().name == -1);
  save(j, path);
  Journal k;
  k.mantras({"IGNA"});
  k.open(path);
  k.at(130, -1, -1, -1);
  assert(k.place().name == 33 && k.said().size() == 1 && k.said()[0].place.name == 33);
  assert(k.entrances().at({5, 6}) == 33 && k.heard().at("IGNA").size() == 1);
  std::remove(path);
}

static void rooms() {
  const char* path = "rooms_test.tmp";
  std::remove(path);
  RoomStore s;
  s.open(path);
  s.look(300, 20, 10, -3, 2, 4, 5);
  s.door(300, 4, 5, 1);
  s.door(300, 5, 5, 1);
  s.door(999, 1, 1, 1);
  save(s, path);
  RoomStore t;
  t.open(path);
  const Room* r = t.find(300);
  assert(r && r->w == 20 && r->seen[2 * 20] && r->seen[5 * 20 + 4] && !r->seen[5 * 20 + 5] && r->doors.size() == 1);
  assert(!t.find(999));
  std::remove(path);
}

static void reserve() {
  const char* path = "reserve_test.tmp";
  std::remove(path);
  uint8_t counts[256];
  std::memset(counts, 0xf0, sizeof(counts));
  Reserve r;
  r.open(path);
  r.tick(counts, true);
  assert(counts[232] == 0xf0 && counts[238] == 0xf0);
  counts[232] = 9;
  r.tick(counts, true);
  assert(counts[232] == 8 && r.extra(counts)[0] == 1 && (counts[238] & counts[239] & counts[240] & 0x80));
  uint8_t before[256];
  std::memcpy(before, counts, sizeof(counts));
  ++counts[232];
  r.tick(counts, true);
  counts[232] -= 1;
  r.tick(counts, true);
  assert(counts[232] == 8 && r.extra(counts)[0] == 1);
  counts[232] = 7;
  r.tick(counts, false);
  assert(counts[232] == 8 && r.extra(counts)[0] == 0);
  Reserve again;  // an old save, in another run
  again.open(path);
  assert(again.extra(before)[0] == 1);
  Reserve none;
  none.open("");
  std::memset(counts, 0xf0, sizeof(counts));
  counts[233] = 9;
  none.tick(counts, true);
  assert(counts[233] == 9);
  std::remove(path);
}

static void hands() {
  BattleHands h;
  BattleMoment m{3, 0, 0, 0};
  h.choose(3, 2, 1);
  int frames = 0;
  uint32_t last = 0;
  bool accepted = false;
  while (h.busy() && ++frames < 500) {
    const uint32_t b = h.step(m, false);
    if (b && !last) {
      if (b == BattleHands::kRight) ++m.page;
      else if (b == BattleHands::kDown) ++m.row;
      else accepted = b == BattleHands::kA && m.row == 2 && m.page == 1;
    }
    last = b;
  }
  assert(accepted);
  h.choose(5, 7, 1);  // somebody who is not there
  for (frames = 0; h.busy() && frames < 2000; ++frames) h.step({5, 0, 0, 1}, false);
  assert(frames < 2000);
  assert(h.step({3, 0, 0, 0}, true) == BattleHands::kB);
}

int main() {
  text();
  journal();
  rooms();
  reserve();
  hands();
  std::puts("ok");
}
