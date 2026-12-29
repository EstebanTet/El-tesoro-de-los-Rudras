// g++ -std=c++17 -I.. story_mantras_test.cpp && ./a.out
#undef NDEBUG
#include <unistd.h>

#include <cassert>
#include <cstring>
#include <string>

#include "notes.h"

using namespace rudra;

static void put(uint8_t* at, const std::string& word) { for (char c : word) *at++ = (uint8_t)(0xe6 + c - 'A'); }
static uint8_t* story(std::vector<uint8_t>& w, int k) { return w.data() + StoryMantras::kFirst + k * StoryMantras::kEach; }

int main() {
  std::vector<uint8_t> w(0x20000);
  Notes notes;
  // The first one, saved with seventeen; the second begins with its own two; the last is all zeros.
  story(w, 0)[StoryMantras::kBegun] = 8;
  for (int n = 0; n < 16; ++n) put(story(w, 0) + StoryMantras::kNames + n * 12, std::string("AQUHEM") + (char)('A' + n));
  put(w.data() + StoryMantras::kRest, "LEFLUSMA");
  std::memset(story(w, 0) + StoryMantras::kNames, 0, 12), put(story(w, 0) + StoryMantras::kNames, "LEF");
  for (int k : {1, 2}) story(w, k)[StoryMantras::kBegun] = 0xff;
  put(w.data() + StoryMantras::kRest + 2 * StoryMantras::kRestEach + 144, "ANIMUS");  // a scrap of a battle
  StoryMantras::clean(w.data());
  assert(StoryMantras::of(w.data(), 0, true).size() == 17);
  assert(StoryMantras::of(w.data(), 2, true).empty());

  w[StoryMantras::kNow] = 1;
  put(w.data() + 0xe200, "LEF"), put(w.data() + 0xe600, "LEF");
  assert(!StoryMantras::played(w.data(), 1) && !StoryMantras::played(w.data(), 3));
  auto others = StoryMantras::others(w.data(), notes.mantras, true);
  assert(others.size() == 16);  // LEF is known already
  // While playing the one that has them there is nothing to bring.
  w[StoryMantras::kNow] = 0;
  assert(StoryMantras::others(w.data(), notes.mantras, true).empty());
  w[StoryMantras::kNow] = 1;

  // The game makes them, and the state goes back to the one before.
  UseHost host;
  host.save = [&](std::vector<uint8_t>& out) { out = w; return true; };
  host.load = [&](const std::vector<uint8_t>& in) { w = in; return true; };
  host.wram = [&] { return w.data(); };
  auto many = others;
  while (many.size() < 40) many.push_back(many[many.size() - 16]), many.back()[11] = (uint8_t)(0xe6 + many.size() % 26);
  const auto before = w;
  int times = 0;
  const auto made = StoryMantras::made(host, many, true, [&] {
    ++times;
    for (int n = 0; n < 32; ++n) std::copy_n(w.data() + wholeName(n, true), 6, w.data() + 0xe200 + n * 32), w[0xe200 + n * 32 + 0x10] = 7;
    return true;
  });
  assert(times == 2 && made.size() == 40 && made[39][0x10] == 7 && w == before);

  // Four places of the list stay free; the rest, to the reserve. None is lost or twice.
  for (const auto& one : made) notes.mantras.add(w.data(), one, true);
  int used = 0;
  for (int n = 0; n < 32; ++n) used += MantraReserve::used(w.data(), n, true);
  assert(used == 28 && notes.mantras.all().size() == 13);
  assert(StoryMantras::others(w.data(), notes.mantras, true).empty());

  // What was answered goes with the notes; those of before have nothing.
  notes.answers.add(1);
  assert(notes.save("/tmp/story.notes", 5));
  Notes again;
  assert(again.open("/tmp/story.notes", 5) && again.answers.has(1) && !again.answers.has(2) && again.mantras.all().size() == 13);
  assert(!truncate("/tmp/story.notes", [] { FILE* f = fopen("/tmp/story.notes", "rb"); fseek(f, 0, SEEK_END); const long n = ftell(f); fclose(f); return n - 5; }()));
  assert(again.open("/tmp/story.notes", 5) && !again.answers.has(1) && again.mantras.all().size() == 13);
  std::remove("/tmp/story.notes");
  std::puts("ok");
}
