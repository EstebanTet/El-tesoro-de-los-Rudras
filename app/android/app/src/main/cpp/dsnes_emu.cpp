// DSnes in-app emulator frontend (phase 5).
//
// Drives the bsnes libretro core (linked statically) on one emulation thread:
// load the ROM, run frames and convert each frame to RGBA. A second thread
// draws the latest one into an ANativeWindow (the top-screen SurfaceView), so
// waiting for the display never delays the sound. Audio goes through a ring buffer
// to an AAudio stream, and the emulation is paced by that buffer (it waits
// while the buffer is full), so sound does not crackle from clock drift. If
// AAudio cannot be opened, frames are paced by the clock instead. Input is a
// button bitmask set from Kotlin. Work RAM can be read from any thread for
// the bottom screen. Save states are taken and restored on the emulation
// thread too, between frames, on request from Kotlin.
//
// The core keeps all of its state, including libco cothreads, on the thread
// that created it, so init, load, run and unload all happen on that thread.

#include <aaudio/AAudio.h>
#include <android/log.h>
#include <android/native_window_jni.h>
#include <dirent.h>
#include <jni.h>

#include <algorithm>
#include <sys/resource.h>
#include <sys/stat.h>
#include <unistd.h>

#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstdarg>
#include <cstdio>
#include <cstring>
#include <map>
#include <memory>
#include <mutex>
#include <set>
#include <string>
#include <thread>
#include <tuple>
#include <utility>
#include <vector>

#include "achievements/ra_session.h"
#include "play_tools.h"
#include "sound_queue.h"
#include "text_rush.h"
#include "reserve.h"
#include "recap.h"
#include "rudra_text.h"
#include "battle_hands.h"
#include "fighter_art.h"
#include "notes.h"
#include "rudra_stage.h"
#include "menu_hands.h"
#include "use_item.h"
#include "write_mantra.h"
#include "side_frame.h"
#include "pad_play.h"
#include "touch_play.h"
#include "touch_text.h"
#include "world_signs.h"
#include "wide_people.h"
#include "target-libretro/libretro.h"
#ifdef DSNES_SHADERS
#include "shaders/shader_output.h"
#endif

extern "C" const unsigned char* dsnes_wram();
extern "C" unsigned dsnes_wram_size();
extern "C" const unsigned char* dsnes_iram();
extern "C" unsigned dsnes_iram_size();
extern "C" unsigned char* dsnes_wram_mut();
extern "C" bool dsnes_call(unsigned routine);
extern "C" bool dsnes_called();
extern "C" unsigned char* dsnes_rom_mut();
extern "C" const unsigned char* dsnes_sram(unsigned* size);
extern "C" unsigned dsnes_rom_size();
extern "C" const unsigned char* dsnes_cart_ram();
extern "C" unsigned dsnes_cart_ram_size();

#define LOG_TAG "DSnesEmu"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

namespace {

std::string g_saveDir;
std::string g_batteryPath;  // the .srm file the core loads and, on closing, saves
std::string g_systemDir;
std::map<std::string, std::string> g_variables;  // core option defaults
// Pixels of map drawn at each side of the picture (wide_map.cpp), 0 = none. Scenes that
// are not a map keep the same room, in black, so the picture never changes size.
constexpr int kWideSide = 44;  // 344 x 224: 16:9
std::atomic<int> g_wideSide{0};

std::atomic<uint32_t> g_buttons{0};  // bit = RETRO_DEVICE_ID_JOYPAD_*
std::atomic<bool> g_running{false};
std::atomic<bool> g_paused{false};
std::thread g_thread;

std::mutex g_windowMutex;
ANativeWindow* g_window = nullptr;
int g_windowW = 0, g_windowH = 0;

// Stats, read from Kotlin.
std::atomic<float> g_fps{0};          // frames presented per second
std::atomic<float> g_coreMs{0};
std::atomic<int> g_fastVolume{100};  // percent while fast-forwarding (Settings)
std::atomic<int> g_speed{1};          // frames run per paced frame: 1 normal, 2 or 3 fast
std::atomic<bool> g_rewind{false};    // held: play backwards
bool g_skipOutput = false;            // emulation thread only: extra fast-forward frame       // average retro_run time, ms
std::atomic<int> g_frameW{0}, g_frameH{0};
std::atomic<int> g_state{0};          // 0 idle, 1 running, -1 load failed

retro_pixel_format g_pixelFormat = RETRO_PIXEL_FORMAT_0RGB1555;

// ---- rewind and cheats ----

constexpr int kRewindEvery = 6;                 // frames between states (0.1 s)
constexpr int kRewindShow = 2;                  // frames each one stays up: 3x speed back
constexpr size_t kRewindBytes = 96u << 20;
dsnes_play::RewindBuffer g_history(kRewindBytes);  // emulation thread only
std::vector<uint8_t> g_historyState;               // emulation thread only
int g_historyWait = 0;
bool g_mute = false;  // emulation thread only: no sound while rewinding

std::mutex g_cheatMutex;
std::vector<dsnes_play::Cheat> g_cheats;
dsnes_play::RomPatches g_romPatches;  // emulation thread only

// The English and Spanish patches keep the number of an enemy's attack in +$76 of its record,
// which is what the game adds to its speed: the next turn it came too soon or too late. In the
// Japanese game it is in +$70, now taken by longer names; +$7D is used by nobody.
const std::vector<dsnes_play::Cheat> kFairTurns = {{0xC2C3B4, 0x767D}, {0xC2C447, 0x767D}, {0xC2DE3C, 0x767D}};

// Those same patches write the twelve letters of a mantra from +$6A on, and the last two fall on
// +$74 and +$75, the changes to strength and agility: a long mantra weakens who says it for the
// rest of the battle, and any mantra takes away a boost. The English 2.10 keeps the name elsewhere
// instead; this is its code, for the Spanish patch and the English 2.00. But it does so at $7E:FF00, where
// the saved game has mantras of two of the stories (story_mantras.h): here, at $7E:EE00, that nothing uses.
const std::vector<dsnes_play::Cheat> kMantraNames = {
    {0xC22B27, 0xA522}, {0xC22B28, 0x0BD0}, {0xC22B29, 0x69D9}, {0xC22B2A, 0x6AFF}, {0xC22B2B, 0x0CEA},
    {0xC2C367, 0x8000}, {0xC2C368, 0xD9DA}, {0xFFD9D0, 0xFFA5}, {0xFFD9D1, 0xFF0B}, {0xFFD9D2, 0xFF4A},
    {0xFFD9D3, 0xFF4A}, {0xFFD9D4, 0xFF4A}, {0xFFD9D5, 0xFF18}, {0xFFD9D6, 0xFF69}, {0xFFD9D7, 0xFF00},
    {0xFFD9D8, 0xFFEE}, {0xFFD9D9, 0xFF6B}, {0xFFDA00, 0xFFDA}, {0xFFDA01, 0xFF8A}, {0xFFDA02, 0xFF4A}, {0xFFDA03, 0xFF4A},
    {0xFFDA04, 0xFF4A}, {0xFFDA05, 0xFFAA}, {0xFFDA06, 0xFFA9}, {0xFFDA07, 0xFF7E}, {0xFFDA08, 0xFF7E},
    {0xFFDA09, 0xFF8B}, {0xFFDA0A, 0xFF48}, {0xFFDA0B, 0xFFAB}, {0xFFDA0C, 0xFFAB}, {0xFFDA0D, 0xFFA5},
    {0xFFDA0E, 0xFF75}, {0xFFDA0F, 0xFF9D}, {0xFFDA10, 0xFF00}, {0xFFDA11, 0xFFEE}, {0xFFDA12, 0xFFA5}, {0xFFDA13, 0xFF77},
    {0xFFDA14, 0xFF9D}, {0xFFDA15, 0xFF02}, {0xFFDA16, 0xFFEE}, {0xFFDA17, 0xFFA5}, {0xFFDA18, 0xFF79}, {0xFFDA19, 0xFF9D},
    {0xFFDA1A, 0xFF04}, {0xFFDA1B, 0xFFEE}, {0xFFDA1C, 0xFFA5}, {0xFFDA1D, 0xFF8F}, {0xFFDA1E, 0xFF9D}, {0xFFDA1F, 0xFF06}, {0xFFDA20, 0xFFEE},
    {0xFFDA21, 0xFFA5}, {0xFFDA22, 0xFF91}, {0xFFDA23, 0xFF9D}, {0xFFDA24, 0xFF08}, {0xFFDA25, 0xFFEE}, {0xFFDA26, 0xFFA5},
    {0xFFDA27, 0xFF93}, {0xFFDA28, 0xFF9D}, {0xFFDA29, 0xFF0A}, {0xFFDA2A, 0xFFEE}, {0xFFDA2B, 0xFFAB}, {0xFFDA2C, 0xFFFA},
    {0xFFDA2D, 0xFF5C}, {0xFFDA2E, 0xFF75}, {0xFFDA2F, 0xFFC3}, {0xFFDA30, 0xFFC2},
};
// And the English 2.10 itself.
const std::vector<dsnes_play::Cheat> kMantraPlace = {
    {0xFFD98A, 0xFFEE}, {0xFFD98F, 0xFFEE}, {0xFFD994, 0xFFEE}, {0xFFD999, 0xFFEE}, {0xFFD99E, 0xFFEE},
    {0xFFD9A3, 0xFFEE}, {0xFFD9D8, 0xFFEE}, {0xFFDA11, 0xFFEE}, {0xFFDA16, 0xFFEE}, {0xFFDA1B, 0xFFEE},
    {0xFFDA20, 0xFFEE}, {0xFFDA25, 0xFFEE}, {0xFFDA2A, 0xFFEE},
};
dsnes_play::RomPatches g_mantraPatches, g_placePatches;
dsnes_play::RomPatches g_turnPatches;  // on its own: the Japanese ROM refuses it, not the cheats
std::atomic<bool> g_rudra{true};  // whether those mend this game

void applyCheats() {
  std::lock_guard<std::mutex> lock(g_cheatMutex);
  if (!g_cheats.empty()) dsnes_play::applyCheats(g_cheats, dsnes_wram_mut(), dsnes_wram_size());
  g_romPatches.apply(g_cheats, dsnes_rom_mut(), dsnes_rom_size());
  static const std::vector<dsnes_play::Cheat> none;
  g_turnPatches.apply(g_rudra ? kFairTurns : none, dsnes_rom_mut(), dsnes_rom_size());
  g_mantraPatches.apply(g_rudra ? kMantraNames : none, dsnes_rom_mut(), dsnes_rom_size());
  g_placePatches.apply(g_rudra ? kMantraPlace : none, dsnes_rom_mut(), dsnes_rom_size());
}

// Call after each frame of normal play.
void recordHistory() {
  if (++g_historyWait < kRewindEvery) return;
  g_historyWait = 0;
  g_historyState.resize(retro_serialize_size());
  if (g_historyState.empty() ||
      !retro_serialize(g_historyState.data(), g_historyState.size())) return;
  g_history.push(g_historyState.data(), g_historyState.size());
}

// Shows one earlier frame. At the oldest state the picture stays there.
void rewindFrame() {
  if (g_historyWait > 0) {
    --g_historyWait;
    return;
  }
  g_historyWait = kRewindShow - 1;
  const std::vector<uint8_t>* state = g_history.current();
  if (!state || !retro_unserialize(state->data(), state->size())) return;
  g_mute = true;
  retro_run();  // draws it; the next step loads an older state anyway
  g_mute = false;
  // retro_run moved one frame on: leave the console exactly at the state.
  retro_unserialize(state->data(), state->size());
  g_history.back();
}

// ---- title screen and music player (rudra_stage.h) ----

std::atomic<bool> g_wantTitle{false};
std::atomic<int> g_wantSong{-1};
std::atomic<bool> g_hush{false};       // the box art is on screen: no music yet
std::atomic<int> g_stageSong{-1};      // song playing now, -1 none
std::atomic<int> g_stageProgress{-1};  // 0..100 while preparing, -1 otherwise
std::string g_stagePictures;           // where its pictures are, for every version of the app
std::string g_stagePrefix;             // empty: not Rudra, no stage
std::unique_ptr<rudra::Stage> g_stage;  // emulation thread only
bool g_holdPicture = false;             // emulation thread only
uint32_t g_stageButtons = 0;            // emulation thread only: the stage's own input
bool g_stageInput = false;              // emulation thread only
rudra::Picture* g_captureTo = nullptr;  // emulation thread only
std::mutex g_stageWramMutex;
std::vector<uint8_t> g_stageWram;  // what the bottom screen reads while the stage is on

void showPicture(const rudra::Picture& picture);
// ---- the map and the battle of the bottom screen (map_store.h, wide_map.cpp, rudra_battle.cpp) ----

extern "C" bool dsnes_map_where(int where[8], const uint8_t** grid);
extern "C" int dsnes_map_number();
extern "C" bool dsnes_map_calm();
extern "C" int dsnes_screen_light();
extern "C" bool dsnes_rudra_party();
extern "C" void dsnes_map_draw(const uint8_t* seen, uint32_t* out, uint32_t sea);
extern "C" void dsnes_rudra_battle(std::string& out);
extern "C" void dsnes_mantra_line(const uint8_t* m, const uint8_t* whole, int number, char what, std::string& out);
extern "C" bool dsnes_fighter_art(int who, rudra::FighterArt& art);

constexpr int kWorldMaps = 10, kWorldSize = 96;
constexpr uint32_t kSea = 0xff9a8668;  // RGBA from the low byte: a greyish blue

std::string g_mapPath;       // empty: another game, no map and no battle
rudra::Notes g_notes;        // of the game being played; emulation thread only
auto& g_maps = g_notes.maps;
int g_mapWait = 0;           // emulation thread only
int g_worldAt[2] = {-1, -1};          // where the player is or left the world; emulation thread
std::atomic<bool> g_worldLost{false};  // a state was loaded: nobody knows
bool g_roomLost = true;               // and it was through no door; emulation thread
std::atomic<bool> g_panelAsked{false};  // the bottom screen is looking
std::mutex g_mapMutex;
std::vector<uint32_t> g_mapPicture;   // RGBA, 8x8 pixels a block, transparent where not seen
std::vector<uint8_t> g_mapPlaces;
int g_mapInfo[6] = {0, 0, 0, -1, -1, 0};  // version, width, height, column, row, inside a place
std::string g_battle;
struct Drawn { int number = 0; rudra::FighterArt art; };
Drawn g_drawn[12];  // the four of the party and the enemies; guarded by g_mapMutex

// ---- the notebook, the rooms, the reserve and the hands of the bottom screen ----

extern "C" bool dsnes_rudra_fighting();
extern "C" int dsnes_rudra_members();
extern "C" int dsnes_rudra_enemy(int i, int* element);
extern "C" void dsnes_enemy_name(int kind, std::string& out);
extern "C" int dsnes_enemy_type(int kind);
extern "C" int dsnes_rudra_story(int* day, int who[4], int level[4]);
extern "C" void dsnes_person_name(int who, std::string& out);
extern "C" bool dsnes_rudra_spanish();
extern "C" int dsnes_place_shown();
extern "C" void dsnes_place_name(int k, std::string& out);

auto& g_journal = g_notes.journal;
auto& g_rooms = g_notes.rooms;
auto& g_bestiary = g_notes.beasts;  // written with g_mapMutex: the bottom screen looks at the drawings
rudra::Reserve g_reserve;           // emulation thread only, like the next ones
rudra::BattleHands g_hands;
uint32_t g_handButtons = 0;
bool g_fought = false;        // a battle whose last messages are still on screen
std::atomic<bool> g_askMantras{false};  // a story begins and others know more mantras (story_mantras.h)
std::atomic<bool> g_autoBattle{false}, g_moreItems{false}, g_moreMantras{false}, g_autosave{false}, g_wholeTowns{true};
std::string g_autosavePrefix;             // files "<prefix>0" to "<prefix>2"; set before starting
std::atomic<bool> g_areaAsked{false};     // the bottom screen is looking at the map of the area
std::mutex g_handMutex;
int g_handAsk[4] = {0, 0, 0, 0};          // 1 choose or 2 go back, phase, row, page
std::string g_journalText;                // by g_mapMutex, like the next ones
int g_journalVersion = 0;
std::vector<rudra::Sign> g_signs;         // of the world seen last; emulation thread only
std::vector<uint32_t> g_areaPicture;
int g_areaInfo[6] = {0, 0, 0, -1, -1, 1};

// The finger on the picture. What Kotlin sends waits here for the emulation thread.
extern "C" void dsnes_touch_view(rudra::TouchView* v);
extern "C" void dsnes_blind(bool on);
extern "C" void dsnes_hold_sound(bool on);
using TouchClock = std::chrono::steady_clock;
struct TouchEvent { int what; float x, y; TouchClock::time_point at; };  // 0 down, 1 move, 2 up, 3 the menu button, 4 forget it
std::mutex g_touchMutex;
std::vector<TouchEvent> g_touchEvents;    // by g_touchMutex
rudra::TouchPlay g_touch;                 // emulation thread only
TouchClock::time_point g_touchDown;       // likewise
bool g_touchHeld = false;                 // likewise
std::atomic<int> g_place{0};              // what the floating buttons are for: 1 a map, 2 a cursor
int g_placeSeen = 0, g_placeFor = 0;      // emulation thread only

// The hand blinks in battle, and windows take a moment to open: only what stays counts.
// The game's own menus with a button of the app's in them: 1 the first one, 2 its options. By how
// their windows are laid out ($7E2000) and where the hand is.
std::atomic<int> g_menuSeen{0};
void watchMenu(const rudra::TouchView& v) {
  static int before = 0;
  int now = 0;
  if (v.cursor == 1) {
    const uint8_t* w = dsnes_wram_mut();
    uint32_t h = 2166136261u;
    for (int i = 0x2000; i < 0x23c0; ++i) h = (h ^ w[i]) * 16777619u;
    if ((h == 0x27ab07e5u || h == 0xa58ad903u) && v.x == 24) now = 1;  // the translations, Japanese; elsewhere, it asks for whom
    if (h == 0x178223a5u) now = 2;
  }
  if (now == before) g_menuSeen = now;
  before = now;
}
void watchPlace(const rudra::TouchView& v) {
  watchMenu(v);
  const int now = v.cursor ? 2 : v.map && v.free ? 1 : 0;
  if (now != g_placeSeen) g_placeSeen = now, g_placeFor = 0;
  if (++g_placeFor >= (now ? 3 : 24)) g_place = now;
}
uint32_t g_touchButtons = 0;
int g_led = 0;                            // frames left of a second since the player was taking someone somewhere
uint32_t g_padButtons = 0;                // those of the pad, as the game gets them
rudra::PadPlay g_pad;                     // emulation thread only
std::atomic<bool> g_alwaysRun{true};
int g_touchFrames = 0;                    // frames it still has to be asked
int g_travelAsk[3] = {-1, 0, 0};          // 1 in the place the player is in, 0 in the world; column and row; by g_touchMutex
int g_tripInfo[3] = {0, 0, 0};            // TouchPlay::trip(), column and row; by g_mapMutex

// The part of the finger in this frame.
void playTouch(bool fighting) {
  g_touchButtons = 0;
  std::vector<TouchEvent> events;
  int travel[3];
  {
    std::lock_guard<std::mutex> lock(g_touchMutex);
    events.swap(g_touchEvents);
    std::copy(g_travelAsk, g_travelAsk + 3, travel);
    g_travelAsk[0] = -1;
  }
  if (!g_padButtons) g_pad.step(0, false, false, false);
  if (g_padButtons) {  // whoever holds a pad plays with it
    static rudra::TouchView seen;
    dsnes_touch_view(&seen);
    g_touch.sees(fighting);
    if (seen.map || !g_touch.waiting()) g_touch.drop(), g_touchFrames = 0;  // a trip goes on after a battle
    g_place = 0;
    g_padButtons = g_pad.step(g_padButtons, seen.map && seen.free, g_menuSeen == 1, g_alwaysRun);
    return;
  }
  for (const auto& e : events) {
    const int w = std::max(256, g_frameW.load()), h = std::max(224, g_frameH.load());
    const int wide = w == 512 ? 256 : w;  // hires: two points for each
    const int x = (int)(e.x * wide) - (wide - 256) / 2, y = (int)(e.y * h) - (h - 224) / 2;
    const auto age = [&] { return (int)std::chrono::duration_cast<std::chrono::milliseconds>(e.at - g_touchDown).count(); };
    if (e.what == 0) g_touch.down(x, y), g_touchDown = e.at, g_touchHeld = true;
    if (e.what == 1) g_touch.move(x, y);
    if (e.what == 2) {
      if (g_touchHeld) g_touch.age(age());
      g_touch.up();
    }
    if (e.what == 2 || e.what == 4) g_touchHeld = false;
    if (e.what == 3) g_touch.menu();
    if (e.what == 4) g_touch.drop();
    g_touchFrames = 60 * 60;
  }
  if (travel[0] >= 0 || g_touch.walking() || g_touch.waiting()) g_touchFrames = std::max(g_touchFrames, 600);
  static int frame = 0;
  static rudra::TouchView view;
  if (g_touchFrames <= 0) {
    if (++frame % 4) return;
    dsnes_touch_view(&view);
    return watchPlace(view);
  }
  --g_touchFrames;
  if (g_touchHeld) g_touch.age((int)std::chrono::duration_cast<std::chrono::milliseconds>(TouchClock::now() - g_touchDown).count());
  dsnes_touch_view(&view);
  watchPlace(view);
  // Asked from the bottom screen: it waits a little if the game is busy at that moment.
  static int trip[3] = {-1, 0, 0}, tripWait = 0;
  if (travel[0] >= 0) std::copy(travel, travel + 3, trip), tripWait = 90;
  if (!events.empty() && travel[0] < 0) tripWait = 0;
  if (tripWait > 0 && (--tripWait, view.free) && trip[0] == (view.scene >= rudra::Journal::kWorld)) {
    g_touch.travel(view, dsnes_wram_mut(), trip[1], trip[2]);
    tripWait = 0;
  }
  g_touchButtons = g_touch.step(view, dsnes_wram_mut(), fighting);
}

void saveBattery();

int g_journalShown = -1;                  // version published; emulation thread only

bool saveState(const std::string& path);
bool walking();

// The translations have other letters: Aspirade, the first thing (see rudra_battle.cpp).
bool latinLetters() { return dsnes_rom_size() > 0x3400e && dsnes_rom_mut()[0x3400d] == 0xe6; }

// ---- which notes are open ----
//
// They go with each saved game: beside a state, in "<state>.notes"; those of the game's own saves, in
// "<map>.notes-<mark>", by what the save holds. The cartridge has room for two, of 4095 bytes each. The game
// keeps the one it is playing at $7E:9001 (see notes.h). On going on from one it is there before the party is.

using rudra::kOwnSave, rudra::kPlayed;
bool g_notesOpen = false;            // emulation thread, like the next ones
int g_notesTurn = 0;                 // goes up when they are of another game
std::vector<uint8_t> g_ownSaves;     // of the cartridge, whose notes are already kept

std::vector<uint8_t> ownSaves() {
  unsigned size = 0;
  const unsigned char* data = dsnes_sram(&size);
  return data && size >= 0x2000 ? std::vector<uint8_t>(data, data + 0x2000) : std::vector<uint8_t>(0x2000, 0xff);
}
const uint8_t* ownSave(const std::vector<uint8_t>& all, int n) { return all.data() + 1 + n * 0x1000; }

std::string ownNotes(uint64_t mark) {
  char end[32];
  std::snprintf(end, sizeof end, ".notes-%016llx", (unsigned long long)mark);
  return g_mapPath + end;
}

std::vector<rudra::MantraName> otherMantras() { return rudra::StoryMantras::others(dsnes_wram_mut(), g_notes.mantras, latinLetters()); }

// Those of a save, or none when it has none.
void openNotes(const std::string& path, uint64_t mark) {
  {
    std::lock_guard<std::mutex> lock(g_mapMutex);
    g_notesOpen = g_notes.open(path, mark);
    g_mapPlaces.clear();
    g_journalText.clear();
    ++g_journalVersion;
  }
  ++g_notesTurn;
  g_signs.clear();
  g_worldAt[0] = g_worldAt[1] = -1;
  g_roomLost = true;
  g_journalShown = -1;
}

// Those beside `start` whose path begins like it.
std::vector<std::string> filesLike(const std::string& start) {
  std::vector<std::string> out;
  const size_t bar = start.rfind('/') + 1;
  const std::string folder = start.substr(0, bar), name = start.substr(bar);
  DIR* dir = name.empty() ? nullptr : opendir(folder.c_str());
  if (!dir) return out;
  while (const dirent* it = readdir(dir)) {
    if (!std::strncmp(it->d_name, name.c_str(), name.size())) out.push_back(folder + it->d_name);
  }
  closedir(dir);
  return out;
}

// The notes of the cartridge's saves that are no longer there are kept for a while: a state brings them back.
void dropOldNotes() {
  constexpr size_t kKept = 24;
  std::vector<std::pair<time_t, std::string>> all;
  for (const auto& path : filesLike(g_mapPath + ".notes-")) {
    struct stat info;
    if (!::stat(path.c_str(), &info)) all.push_back({info.st_mtime, path});
  }
  if (all.size() <= kKept) return;
  std::sort(all.begin(), all.end());
  const auto saves = ownSaves();
  const std::string there[] = {ownNotes(rudra::markOf(ownSave(saves, 0), kOwnSave)), ownNotes(rudra::markOf(ownSave(saves, 1), kOwnSave))};
  for (size_t i = 0; i < all.size() - kKept; ++i) {
    if (all[i].second != there[0] && all[i].second != there[1]) std::remove(all[i].second.c_str());
  }
}

// After each look at the game: whether it is another one now, or has been saved in its own menu.
void followSaves() {
  const uint8_t* played = dsnes_wram_mut() + kPlayed;
  if (rudra::justStarted(dsnes_wram_mut())) {
    if (g_notesOpen) openNotes("", 0);
    return;
  }
  if (!dsnes_rudra_party()) return;
  const uint64_t mark = rudra::markOf(played, kOwnSave);
  if (!g_notesOpen) {
    if (rudra::neverSaved(dsnes_wram_mut())) openNotes("", 0);
    else openNotes(ownNotes(mark), mark);
    g_notesOpen = true;
  }
  const auto now = ownSaves();
  if (now == g_ownSaves) return;
  for (int n = 0; n < 2; ++n) {
    const uint8_t* save = ownSave(now, n);
    if (std::equal(save, save + kOwnSave, ownSave(g_ownSaves, n)) || !std::equal(save, save + kOwnSave, played)) continue;
    if (!g_notes.save(ownNotes(mark), mark)) continue;
    std::copy(save, save + kOwnSave, g_ownSaves.begin() + 1 + n * 0x1000);
    dropOldNotes();
    saveBattery();  // now: Android may close the game at any time
  }
}

// Until 1.8.0 there were only one, for all the saves: each one that is there takes a copy, and goes on by itself.
void shareOldNotes() {
  const std::string old[] = {g_mapPath, g_mapPath + ".diary", g_mapPath + ".rooms"};
  if (std::none_of(std::begin(old), std::end(old), [](const auto& path) { return !::access(path.c_str(), F_OK); })) return;
  g_maps.open(old[0]);
  g_journal.open(old[1]);
  g_rooms.open(old[2]);
  g_bestiary.meetAll();
  bool ok = true;
  auto give = [&ok](const std::string& path, uint64_t mark) {
    if (!rudra::Notes::of(path, mark)) ok = g_notes.save(path, mark) && ok;
  };
  const auto saves = ownSaves();
  for (int n = 0; n < 2; ++n) {
    const uint8_t* save = ownSave(saves, n);
    const uint64_t mark = rudra::markOf(save, kOwnSave);
    if (!rudra::allOf(save, kOwnSave, 0xff)) give(ownNotes(mark), mark);
  }
  const std::string game = g_autosavePrefix.substr(0, g_autosavePrefix.size() - std::min<size_t>(g_autosavePrefix.size(), 4));  // "<game>.auto"
  for (const auto& path : filesLike(game)) {
    const std::string which = path.substr(game.size());
    const bool numbered = which.rfind("state", 0) == 0 || which.rfind("auto", 0) == 0;
    if (which != "exit" && (!numbered || which.find('.') != std::string::npos)) continue;  // its picture, and the like
    struct stat info;
    FILE* f = ::stat(path.c_str(), &info) ? nullptr : std::fopen(path.c_str(), "rb");
    if (!f) continue;
    std::vector<uint8_t> state((size_t)info.st_size);
    if (std::fread(state.data(), 1, state.size(), f) == state.size()) give(path + ".notes", rudra::markOf(state.data(), state.size()));
    std::fclose(f);
  }
  if (ok) for (const auto& path : old) std::remove(path.c_str());
}

// On starting the emulator, with the cartridge's saves already in it.
void startNotes() {
  const bool any = !g_mapPath.empty();
  g_reserve.open(any ? g_mapPath + ".reserve" : "");
  g_journal.mantras(rudra::mantraWords(dsnes_rom_mut(), dsnes_rom_size()));
  {
    std::lock_guard<std::mutex> lock(g_mapMutex);
    g_bestiary.open(any ? g_mapPath + ".beasts" : "");
    if (any) shareOldNotes();
  }
  g_ownSaves = ownSaves();
  openNotes("", 0);
}

// Before each frame: the counts of things and who plays the battle.
void beforeGameFrame() {
  g_handButtons = g_touchButtons = 0;
  g_padButtons = g_buttons.load(std::memory_order_relaxed);
  if (g_mapPath.empty()) return;
  uint8_t* w = dsnes_wram_mut();
  if (latinLetters()) rudra::StoryMantras::clean(w);
  g_led = (g_padButtons & 0xf0) || g_touch.trip() ? 60 : std::max(0, g_led - 1);
  const int party = dsnes_rudra_members();
  if (party) g_reserve.tick(w + 0x800, g_moreItems);
  int ask[4] = {0, 0, 0, 0};
  {
    std::lock_guard<std::mutex> lock(g_handMutex);
    std::swap(ask, g_handAsk);
  }
  const bool fighting = party && dsnes_rudra_fighting();
  if (fighting) g_fought = true;
  playTouch(fighting);
  if (!fighting && !g_fought) return;
  if (g_buttons.load(std::memory_order_relaxed) || g_touchButtons) return g_hands.drop();  // the player's go first
  const rudra::BattleMoment now = rudra::battleMoment(w, fighting, party);
  if (ask[0] == 1 && now.phase == ask[1]) g_hands.choose(ask[1], ask[2], ask[3]);
  if (ask[0] == 2 && now.phase > 1) g_hands.back();
  bool alone = g_autoBattle;
  for (int i = 0; i < 4 && alone; ++i) {  // someone is falling: the player decides
    const uint8_t* c = w + 0xc00 + i * 0x80;
    const int hp = c[8] | c[9] << 8, most = c[10] | c[11] << 8;
    if ((c[0] & 0x80) && hp && hp * 4 < most) alone = false;
  }
  g_handButtons = fighting ? g_hands.step(now, alone) : g_autoBattle ? g_hands.turnPage() : 0;
}

// After each frame: what is being said.
void followText() {
  if (g_mapPath.empty()) return;
  constexpr size_t kMost = 4096;  // a whole conversation can be there at once: the first long one takes 1224
  static std::vector<uint8_t> last;
  static int wait = 0;
  const uint8_t* at = dsnes_wram_mut() + 0xc000;
  const size_t size = std::find(at, at + kMost, 0) - at;  // what comes after the text changes all the time
  if (size != last.size() || !std::equal(last.begin(), last.end(), at)) {
    last.assign(at, at + size);
    wait = 3;
    return;
  }
  if (wait == 0 || --wait || !dsnes_rudra_party()) return;
  bool asks = false;
  const std::string text = rudra::sentence(at, kMost, &asks);
  int where[8];
  const uint8_t* grid = nullptr;
  // The menus write here too, but wait for nothing.
  if (asks || (!text.empty() && dsnes_map_where(where, &grid))) g_journal.say(text);
}

std::string placeName(int k) {
  std::string out;
  if (k > 0) dsnes_place_name(k, out);
  return out;
}

// Rostam and Huey have other numbers in the cast (cast.h) than in the game: 15 and 16 there.
int castNumber(int who) { return who > rudra::kHuey ? who - 2 : who; }

std::vector<std::string> partyNames() {
  std::vector<std::string> out;
  for (int i = 0; i <= rudra::kHuey; ++i) dsnes_person_name(i < rudra::kRostam ? i : i + 2, out.emplace_back());
  return out;
}

void followStory() {
  int day = 0, who[4], level[4];
  const int story = dsnes_rudra_story(&day, who, level);
  std::vector<std::pair<int, int>> party;
  for (int i = 0; i < 4; ++i) if (who[i] >= 0) party.push_back({who[i], level[i]});
  const bool joined = !g_journal.justLoaded();
  g_journal.live(story, day, party, (int)g_bestiary.all().size(), (long long)time(nullptr));
  std::vector<int> with;
  for (const auto& [kind, _] : party) with.push_back(castNumber(kind));
  g_journal.meet(partyNames(), with, joined);
}

// "Where was I?" (recap.h). Lines:
//   "a", whose story, day, seconds without playing or -1, new enemies
//   "v", place           those before this one, from old to new
//   "q", who, words      what was said
//   "u", name, level     has reached
std::string recap() {
  auto name = [](int who) {
    std::string out;
    if (who >= 0) dsnes_person_name(who, out);
    return out;
  };
  const int story = g_journal.story();
  std::string out = "a\t" + (story < 4 ? name(story) : "") + '\t' + std::to_string(g_journal.day()) + '\t' + std::to_string(g_journal.rest()) + '\t' + std::to_string(g_journal.newBeasts()) + '\n';
  for (int k : g_journal.cameFrom(3)) out += "v\t" + placeName(k) + '\n';
  std::set<std::string> places;
  for (int k = 1; k < 128; ++k) if (!rudra::Journal::isPart(k)) rudra::placeWords(placeName(k), places);
  std::set<std::string> mantras;
  for (const auto& [word, _] : g_journal.heard()) mantras.insert(word);
  for (const auto& s : rudra::worthRemembering(g_journal.saidHere(), places, mantras)) out += "q\t" + s.who + '\t' + s.words + '\n';
  int day = 0, who[4], level[4];
  dsnes_rudra_story(&day, who, level);
  for (int i = 0; i < 4; ++i) {
    const auto l = g_journal.level(who[i]);
    if (who[i] >= 0 && l.now > l.before) out += "u\t" + name(who[i]) + '\t' + std::to_string(l.now) + '\n';
  }
  return out;
}

// Outside in a town: Heg, Brasnir, Vad, Danelf... by their numbers in the list of names.
bool isTown(const rudra::Journal::Place& p) {
  static constexpr int kTowns[] = {1, 2, 8, 9, 10, 11, 13, 14, 15, 16, 17, 57, 62, 68, 78, 79, 81, 86};
  return p.part < 0 && std::find(std::begin(kTowns), std::end(kTowns), p.name) != std::end(kTowns);
}

// For the panel, when something is new: see nativeJournal.
void publishJournal(int scene) {
  static int shownScene = -1;
  int& version = g_journalShown;
  static int doors = 0;
  static int beasts = 0;
  const rudra::Room* room = scene < rudra::Journal::kWorld ? nullptr : g_rooms.find(scene);
  const int now = g_rooms.version();
  if (version == g_journal.version() && shownScene == scene && doors == now && beasts == g_bestiary.version()) return;
  beasts = g_bestiary.version();
  version = g_journal.version();
  shownScene = scene;
  doors = now;
  const auto here = g_journal.place();
  std::string out = std::string("w\t") + (scene < rudra::Journal::kWorld ? "0" : "1") + '\t' + placeName(here.name) + '\t' + placeName(here.part) + '\n';
  for (const auto& s : g_signs) {
    out += "p\t" + std::to_string(s.x) + '\t' + std::to_string(s.y) + '\t' + (s.entered ? "1" : "0") + '\t' + placeName(s.name) + '\n';
  }
  for (size_t i = 0; room && i < room->doors.size(); ++i) {
    const rudra::Door& d = room->doors[i];
    const auto to = g_journal.placeOf(d.to);
    const bool world = d.to < rudra::Journal::kWorld;
    // What the game called what is behind it; back from a shop, the town.
    // Several houses and a shop may be in the same scene: a house does not take its name.
    const bool house = d.part == rudra::Door::kHouse && !world && isTown(here);
    const std::string name = d.part >= 0 ? placeName(d.part) : world || house || d.to == scene ? "" :
        placeName(to.part >= 0 || (to.name == here.name && here.part < 0) ? to.part : to.name);
    out += "d\t" + std::to_string(d.x) + '\t' + std::to_string(d.y) + '\t' + (world ? "1" : "0") + '\t' + name + '\t' + (house ? "1" : "0") + '\n';
  }
  for (const auto& s : g_journal.said()) {
    out += "t\t" + placeName(s.place.name) + '\t' + placeName(s.place.part) + '\t' + rudra::Journal::fold(s.text) + '\n';
  }
  for (const auto& [word, _] : g_journal.heard()) out += "h\t" + word + '\t' + g_journal.told(word) + '\n';
  for (const auto& [kind, b] : g_bestiary.all()) {
    std::string name;
    dsnes_enemy_name(kind, name);
    out += "b\t" + std::to_string(kind) + '\t' + std::to_string(b.element) + '\t' + std::to_string(dsnes_enemy_type(kind)) + '\t' + (b.art.w ? "1" : "0") + '\t' + name + '\t' + placeName(b.place) + '\t' + placeName(b.part) + '\n';
  }
  const auto names = partyNames();
  for (const auto& [who, met] : g_journal.people()) {
    if (who < 0 || who >= (int)rudra::cast().size()) continue;
    const rudra::Person& p = rudra::cast()[who];
    const std::string name = who < (int)names.size() ? names[who] : dsnes_rudra_spanish() ? p.spanish : p.english;
    if (name.empty()) continue;
    out += "c\t" + std::to_string(who) + '\t' + std::to_string(p.hidden && !met.told ? -1 : (int)p.race) + '\t' + (p.figure >= 0 ? "1" : "0") + '\t' + name + '\t' + placeName(met.place.name) + '\t' + placeName(met.place.part) + '\t' + (met.story >= 0 && met.story < 4 ? names[met.story] : "") + '\t' + std::to_string(met.story < 0 ? 0 : met.day) + '\n';
  }
  out += recap();
  std::lock_guard<std::mutex> lock(g_mapMutex);
  g_journalText.swap(out);
  ++g_journalVersion;
}

constexpr int kHouseBlocks = 300;

// The scene on the picture, or -1 while it goes from one to another: through a door the number changes half a
// second before the picture goes dark, and until then what is seen is the one before.
int sceneShown(bool lost) {
  static int shown = -1, wait = 0;
  const int now = dsnes_map_number();
  if (now == shown || shown < 0 || lost || !dsnes_screen_light() || ++wait > 180) shown = now, wait = 0;
  return now == shown ? now : -1;
}

// The scene that is not the world: what has been seen of it and its doors.
void followRoom(int scene, const int at[8]) {
  static int before = -1, x = -1, y = -1;
  // The last door gone through, to give it the name the game writes behind it.
  static struct { int scene = -1, x = 0, y = 0, named = 0; } from;
  static int named = 0;
  static bool look = false;  // for all that can be walked
  if (g_roomLost) before = -1, x = at[2], y = at[3], g_roomLost = false;
  static std::vector<uint8_t> drawn;
  static std::vector<uint32_t> picture;
  const bool fresh = scene != before;
  if (scene < rudra::Journal::kWorld) {
    if (fresh && before >= rudra::Journal::kWorld) g_rooms.door(before, x, y, scene);
    before = scene;
    from.scene = -1;
    named = g_journal.named();
    return;
  }
  const rudra::Room& room = g_rooms.look(scene, at[0], at[1], at[4], at[5], at[6], at[7]);
  if (fresh) {
    if (before >= rudra::Journal::kWorld) g_rooms.door(before, x, y, scene);
    if (before >= 0) g_rooms.door(scene, at[2], at[3], before);
    from = {before, x, y, named};
    look = true;
  } else if (std::abs(at[2] - x) + std::abs(at[3] - y) > 6) {  // stairs to another part of the same scene
    g_rooms.door(scene, x, y, scene);
    g_rooms.door(scene, at[2], at[3], scene);
    from = {scene, x, y, named};
    look = true;
  }
  named = g_journal.named();
  if (from.scene >= rudra::Journal::kWorld && named != from.named) {
    g_rooms.label(from.scene, from.x, from.y, scene, g_journal.place().part);
    from.scene = -1;
  }
  if (look && dsnes_map_calm()) {
    // Where nobody attacks, all of it from the start, as if it had been walked: a cave is to be discovered.
    static rudra::TouchView view;
    dsnes_touch_view(&view);
    if (view.map && view.scene == scene) {
      const auto blocks = rudra::TouchPlay::walkable(view, at[2], at[3]);
      if (g_wholeTowns) g_rooms.walk(scene, blocks);
      if (std::count(blocks.begin(), blocks.end(), 1) < kHouseBlocks && from.scene >= rudra::Journal::kWorld) {
        g_rooms.label(from.scene, from.x, from.y, scene, rudra::Door::kHouse);
      }
      look = false;
    }
  }
  before = scene;
  x = at[2];
  y = at[3];
  if (!g_areaAsked.exchange(false)) return;
  static int drawnScene = -1, drawnGame = 0;
  if (std::exchange(drawnGame, g_notesTurn) != g_notesTurn || drawnScene != scene || drawn.size() != room.seen.size()) {
    drawnScene = scene;
    drawn.assign(room.seen.size(), 0);
    picture.assign(room.seen.size() * 64, 0);
  }
  std::vector<uint8_t> more(room.seen.size());
  bool any = false;
  for (size_t i = 0; i < more.size(); ++i) any |= more[i] = room.seen[i] && !drawn[i];
  if (any) dsnes_map_draw(more.data(), picture.data(), 0);
  drawn = room.seen;
  std::lock_guard<std::mutex> lock(g_mapMutex);
  static int version = 0;
  if (any || !g_areaInfo[0]) {
    g_areaPicture = picture;
    g_areaInfo[0] = ++version;
  }
  std::copy(at, at + 4, g_areaInfo + 1);
}

// Saves by itself now and then, over the oldest of its three files.
void autosave(int scene) {
  static int ticks = 0, saved = -1;
  ++ticks;
  constexpr int kMinute = 60 * 60 / 10;  // followGame looks every 10 frames
  if (!g_autosave || g_autosavePrefix.empty() || dsnes_screen_light() < 15) return;
  if (ticks < (scene != saved ? 1 : 4) * kMinute) return;
  std::string path;
  time_t oldest = 0;
  for (int i = 0; i < 3; ++i) {
    const std::string p = g_autosavePrefix + std::to_string(i);
    struct stat info;
    const time_t when = ::stat(p.c_str(), &info) ? 0 : info.st_mtime;
    if (path.empty() || when < oldest) { path = p; oldest = when; }
  }
  ticks = 0;
  saved = scene;
  saveState(path);
  saveBattery();
}

// Draws each one in the battle once, the first time the battle asks for orders with it standing: later it may be
// flashing or half gone. Its line: "p", who (the party from 0, the enemies from 4), number of the drawing.
void drawFighters(std::string& battle) {
  static int last = 0;
  const uint8_t* w = dsnes_wram_mut();
  const bool fighting = dsnes_rudra_fighting();
  const int phase = rudra::battleMoment(w, fighting, dsnes_rudra_members()).phase;
  for (int i = 0; i < 12; ++i) {
    const uint8_t* e = w + 0xc00 + i * 0x80;
    Drawn now;
    {
      std::lock_guard<std::mutex> lock(g_mapMutex);
      if (!fighting || !(e[0] & 0x80) || (i > 3 && !(e[8] | e[9]))) g_drawn[i] = Drawn();
      now.number = g_drawn[i].number;
    }
    if (!now.number && phase && dsnes_fighter_art(i, now.art)) {
      now.number = ++last;
      std::lock_guard<std::mutex> lock(g_mapMutex);
      g_drawn[i] = now;
    }
    if (now.number) battle += "p\t" + std::to_string(i) + '\t' + std::to_string(now.number) + '\n';
  }
}

// Those in front are known from now on; how they look, once the battle asks for orders, as above.
void meetEnemies() {
  const bool fighting = dsnes_rudra_fighting();
  if (!fighting) return;
  const int phase = rudra::battleMoment(dsnes_wram_mut(), fighting, dsnes_rudra_members()).phase;
  const auto place = g_journal.place();
  for (int i = 0; i < 8; ++i) {
    int element = 0;
    const int kind = dsnes_rudra_enemy(i, &element);
    if (kind < 0) continue;
    const auto known = g_bestiary.all().find(kind);
    if (known != g_bestiary.all().end() && (known->second.art.w || !phase)) continue;
    rudra::FighterArt art;
    const bool drawn = phase && dsnes_fighter_art(4 + i, art);
    std::lock_guard<std::mutex> lock(g_mapMutex);
    g_bestiary.meet(kind, element, place.name, place.part, drawn ? &art : nullptr);
  }
}

// After a frame of the game: notes what it shows of the world, a few times a second.
// A story that has never been saved has just begun: whether to ask about the mantras of the others. Not before the
// player takes a step, as it begins with a scene in which there are moments that look like walking.
void askMantras() {
  using rudra::StoryMantras;
  static int turn = -1, story = -1, x = 0, y = 0;
  static bool stepped = false;
  const uint8_t* w = dsnes_wram_mut();
  int at[8];
  const uint8_t* grid = nullptr;
  if (!dsnes_map_where(at, &grid)) return;
  if (turn != g_notesTurn || story != StoryMantras::now(w)) turn = g_notesTurn, story = StoryMantras::now(w), stepped = false;
  else if ((x != at[2] || y != at[3]) && g_led) stepped = true;
  x = at[2], y = at[3];
  g_askMantras = stepped && !StoryMantras::played(w, story) && !g_notes.answers.has(story) && !otherMantras().empty();
}

void followGame() {
  if (g_mapPath.empty()) return;
  const int number = sceneShown(g_worldLost);
  if (--g_mapWait > 0) return;
  g_mapWait = 10;
  {
    std::lock_guard<std::mutex> lock(g_mapMutex);
    g_tripInfo[0] = g_touch.trip();
    std::tie(g_tripInfo[1], g_tripInfo[2]) = g_touch.goal();
  }
  if (g_worldLost.exchange(false)) g_worldAt[0] = g_worldAt[1] = -1, g_roomLost = true, g_journal.resume();
  if (g_panelAsked.exchange(false)) {
    std::string battle;
    dsnes_rudra_battle(battle);
    if (!battle.empty()) {  // "r", number, how many more there are in the reserve
      const auto extra = g_reserve.extra(dsnes_wram_mut() + 0x800);
      for (int i = 0; i < rudra::Reserve::kKinds; ++i) {
        if (extra[i]) battle += "r\t" + std::to_string(rudra::Reserve::kFirst + i) + '\t' + std::to_string(extra[i]) + '\n';
      }
      if (g_autoBattle) battle += "a\n";  // the party fights by itself
      if (g_moreMantras) battle += "l\n";
      int n = 0;  // "z": a mantra put aside, as those of the list
      for (const auto& one : g_notes.mantras.all()) dsnes_mantra_line(one.data(), one.data() + rudra::MantraReserve::kEach, ++n, 'z', battle);
      // "k", how many mantras of the other stories are not here, whether to ask about them
      if (const int others = g_notesOpen ? (int)otherMantras().size() : 0) battle += "k\t" + std::to_string(others) + '\t' + (g_askMantras ? "1" : "0") + '\n';
      drawFighters(battle);
    }
    std::lock_guard<std::mutex> lock(g_mapMutex);
    g_battle.swap(battle);
  }
  int at[8];
  const uint8_t* grid = nullptr;
  followSaves();
  if (!dsnes_rudra_party()) return;
  if (g_notesOpen && walking()) {
    g_notes.mantras.tick(dsnes_wram_mut(), latinLetters(), g_moreMantras);
    askMantras();
  }
  meetEnemies();
  followStory();
  if (number < 0) return;
  if (!dsnes_map_where(at, &grid)) return publishJournal(number);  // a battle, a menu
  g_fought = false;
  static bool inside = false;
  if (number >= kWorldMaps || at[0] != kWorldSize || at[1] != kWorldSize) {
    if (!inside && g_worldAt[0] >= 0) g_maps.enter(g_worldAt[0], g_worldAt[1]);
    inside = true;
    std::unique_lock<std::mutex> lock(g_mapMutex);
    if (const auto* map = g_maps.map()) g_mapPlaces = rudra::MapStore::places(*map);
    g_mapInfo[3] = g_worldAt[0];
    g_mapInfo[4] = g_worldAt[1];
    g_mapInfo[5] = 1;
    lock.unlock();
    if (number < kWorldMaps) return publishJournal(number);  // a map that is neither
    g_journal.at(number, g_worldAt[0], g_worldAt[1], dsnes_place_shown());
    g_journal.settle();
    followRoom(number, at);
    publishJournal(number);
    return autosave(number);
  }
  inside = false;
  followRoom(number, at);
  g_journal.at(number, at[2], at[3], dsnes_place_shown());
  autosave(number);
  g_worldAt[0] = at[2];
  g_worldAt[1] = at[3];
  const auto& map = g_maps.look(at[0], at[1], grid, at[4], at[5], at[6], at[7]);
  // Drawing takes some milliseconds: only when there is something new to show.
  static std::vector<uint8_t> drawn;
  static int drawnNumber = -1;
  std::vector<uint8_t> shown = rudra::MapStore::shown(map);
  static rudra::TouchView view;
  dsnes_touch_view(&view);
  if (view.map && view.w == at[0] && view.h == at[1]) {
    auto signs = rudra::worldSigns(at[0], at[1], grid, view.rules, shown, map.seen, g_journal.entrances());
    if (signs != g_signs) g_signs.swap(signs), g_journalShown = -1;
  }
  publishJournal(number);
  std::vector<uint32_t> picture;
  const bool draw = shown != drawn || number != drawnNumber || !g_mapInfo[0];
  if (draw) {
    picture.assign((size_t)at[0] * at[1] * 64, 0);
    dsnes_map_draw(shown.data(), picture.data(), kSea);
    drawn.swap(shown);
    drawnNumber = number;
  }
  std::lock_guard<std::mutex> lock(g_mapMutex);
  if (draw) {
    g_mapPicture.swap(picture);
    static int version = 0;
    g_mapInfo[0] = ++version;
  }
  g_mapPlaces = rudra::MapStore::places(map);
  std::copy(at, at + 4, g_mapInfo + 1);
  g_mapInfo[5] = 0;
}

void dropQueuedSound();
void makeStage() {
  rudra::Host host;
  host.save = [](rudra::Bytes& out) {
    out.resize(retro_serialize_size());
    return !out.empty() && retro_serialize(out.data(), out.size());
  };
  host.load = [](const rudra::Bytes& in) {
    return !in.empty() && retro_unserialize(in.data(), in.size());
  };
  host.reset = [] { retro_reset(); };
  host.run = [](uint32_t buttons) {
    g_stageInput = true;
    g_stageButtons = buttons;
    g_skipOutput = true;
    dsnes_blind(true);
    retro_run();
    dsnes_blind(false);
    g_skipOutput = false;
  };
  host.wram = [] { return dsnes_wram_mut(); };
  host.spanish = [] { return dsnes_rudra_spanish(); };
  host.readSram = [] {
    const unsigned char* p = dsnes_cart_ram();
    return p ? rudra::Bytes(p, p + dsnes_cart_ram_size()) : rudra::Bytes();
  };
  host.writeSram = [](const rudra::Bytes& in) {
    auto* p = const_cast<unsigned char*>(dsnes_cart_ram());
    if (p && in.size() == dsnes_cart_ram_size()) std::memcpy(p, in.data(), in.size());
  };
  host.picture = [](std::vector<uint32_t>& rgba, unsigned& w, unsigned& h) {
    rudra::Picture shot;
    g_captureTo = &shot;
    retro_run();
    g_captureTo = nullptr;
    rgba.swap(shot.rgba);
    w = shot.width;
    h = shot.height;
    return !rgba.empty();
  };
  // "Play" while the title is being prepared goes straight to the game.
  host.keepGoing = [] { return g_running && (g_wantTitle || g_wantSong >= 0); };
  g_stage = std::make_unique<rudra::Stage>(std::move(host));
  g_stage->setCache(g_stagePrefix, g_stagePictures);
}

void publishStage() {
  g_stageSong = g_stage->song();
  std::lock_guard<std::mutex> lock(g_stageWramMutex);
  if (!g_stage->active()) {
    g_stageWram.clear();
  } else if (g_stageWram.empty()) {
    g_stageWram = g_stage->gameWram();
    if (g_stageWram.empty()) g_stageWram.assign(dsnes_wram_size(), 0);
  }
}

// Follows the title and song asked for. True while the stage is on instead of the game.
bool serviceStage() {
  if (!g_stage) return false;
  const bool title = g_wantTitle;
  const int song = g_wantSong;
  if (!title && song < 0 && !g_stage->active()) return false;
  const bool wasTitle = g_stage->atTitle();
  const int before = g_stage->song();
  if (before < 0) {  // the bottom screen must not read the preparation as a game
    std::lock_guard<std::mutex> lock(g_stageWramMutex);
    g_stageWram.assign(dsnes_wram(), dsnes_wram() + dsnes_wram_size());
    if (title) std::fill(g_stageWram.begin(), g_stageWram.end(), 0);
  }
  const bool left = g_stage->follow(title, song, [](int p) { g_stageProgress = p; });
  g_stageProgress = -1;
  g_stageInput = g_stage->active();
  g_stageButtons = 0;
  if (!g_stage->active()) {
    g_wantSong = -1;
    g_wantTitle = false;
  }
  if (left && wasTitle) dsnes_ra::RaSession::reset();
  if (g_stage->song() != before) {
    dropQueuedSound();
    publishStage();
  } else if (before < 0) {
    publishStage();  // "Play" before the title was ready: the panel reads the game again
  }
  return g_stage->active();
}

// Saving, loading and restarting are for the game, never for the room.
void leaveStage() {
  g_wantTitle = false;
  g_wantSong = -1;
  serviceStage();
}

// ---- save states ----

// The game's own save, which the core writes only on closing: Android may not give it the chance.
void saveBattery() {
  if (g_batteryPath.empty() || (g_stage && g_stage->active())) return;
  unsigned size = 0;
  const unsigned char* data = dsnes_sram(&size);
  if (!data || !size) return;
  const std::vector<unsigned char> now(data, data + size);
  static std::vector<unsigned char> last;
  static std::string lastPath;
  if (now == last && lastPath == g_batteryPath) return;
  const std::string temp = g_batteryPath + ".tmp";
  FILE* f = std::fopen(temp.c_str(), "wb");
  if (!f) return;
  bool ok = std::fwrite(now.data(), 1, now.size(), f) == now.size();
  ok = !std::fclose(f) && ok;
  if (!ok || std::rename(temp.c_str(), g_batteryPath.c_str())) {
    std::remove(temp.c_str());
    return;
  }
  last = now;
  lastPath = g_batteryPath;
}

enum class StateOp { None, Save, Load, Reset, Use, Wear, Cast, Write, Erase };
int g_useWhat[3] = {0, 0, 0};  // thing and character; character, place and thing; mantra, who says it and for whom
rudra::Written g_written = rudra::Written::kNotNow;
std::mutex g_stateMutex;
std::condition_variable g_stateCv;
StateOp g_stateOp = StateOp::None;
std::string g_statePath;
bool g_stateOk = false;

/* Achievement progress (half-done conditions) travels with each state, in "<state>.ra", so
   loading a state does not leave the achievements believing in a different moment. */
void saveAchievementProgress(const std::string& statePath) {
  const std::string raPath = statePath + ".ra";
  const std::vector<uint8_t> progress = dsnes_ra::RaSession::serializeProgress();
  if (progress.empty()) {
    std::remove(raPath.c_str());  // an old file would belong to a different moment
    return;
  }
  const std::string tmp = raPath + ".tmp";
  FILE* f = std::fopen(tmp.c_str(), "wb");
  if (!f) return;
  bool ok = std::fwrite(progress.data(), 1, progress.size(), f) == progress.size();
  ok = std::fclose(f) == 0 && ok;
  if (!ok || std::rename(tmp.c_str(), raPath.c_str()) != 0) std::remove(tmp.c_str());
}

/* A state without a ".ra" file (taken before achievements existed, or while logged out) resets
   the runtime instead: stale progress from the moment before the load would be wrong. */
void loadAchievementProgress(const std::string& statePath) {
  FILE* f = std::fopen((statePath + ".ra").c_str(), "rb");
  if (!f) {
    dsnes_ra::RaSession::reset();
    return;
  }
  std::vector<uint8_t> buf;
  uint8_t chunk[16 * 1024];
  size_t n;
  while ((n = std::fread(chunk, 1, sizeof chunk, f)) > 0) buf.insert(buf.end(), chunk, chunk + n);
  std::fclose(f);
  if (buf.empty() || !dsnes_ra::RaSession::deserializeProgress(buf.data(), buf.size())) {
    dsnes_ra::RaSession::reset();
  }
}

// The last picture of the game, 256x224 in RGB565: goes beside each state, in "<state>.pic".
std::vector<uint16_t> g_lastPicture;  // emulation thread only

void savePicture(const std::string& statePath) {
  const std::string path = statePath + ".pic";
  FILE* f = g_lastPicture.empty() ? nullptr : std::fopen(path.c_str(), "wb");
  if (!f) {
    std::remove(path.c_str());  // an old one would be of another moment
    return;
  }
  std::fwrite(g_lastPicture.data(), 2, g_lastPicture.size(), f);
  std::fclose(f);
}

void keepPicture(const uint8_t* data, unsigned width, unsigned height, size_t pitch) {
  static int wait = 0;
  if (--wait > 0 || width < 256 || height < 224 || g_pixelFormat != RETRO_PIXEL_FORMAT_XRGB8888) return;
  wait = 10;
  g_lastPicture.resize(256 * 224);
  const unsigned sx = width / 256, sy = height / 224;
  for (unsigned y = 0; y < 224; ++y) {
    const auto* row = reinterpret_cast<const uint32_t*>(data + y * sy * pitch);
    for (unsigned x = 0; x < 256; ++x) {
      const uint32_t p = row[x * sx];
      g_lastPicture[y * 256 + x] = (uint16_t)((p >> 8 & 0xf800) | (p >> 5 & 0x7e0) | (p >> 3 & 0x1f));
    }
  }
}

// Does something with the game's own menu, out of sight. False if the menu cannot be opened now.
bool outOfSight(const std::function<void(const rudra::UseHost&)>& what) {
  int where[8];
  const uint8_t* grid = nullptr;
  if (g_mapPath.empty() || (g_stage && g_stage->active()) || !dsnes_map_where(where, &grid)) return false;
  rudra::UseHost host;
  host.save = [](std::vector<uint8_t>& out) {
    out.resize(retro_serialize_size());
    return !out.empty() && retro_serialize(out.data(), out.size());
  };
  host.load = [](const std::vector<uint8_t>& in) { return retro_unserialize(in.data(), in.size()); };
  host.run = [](uint32_t buttons) {
    g_stageButtons = buttons;
    dsnes_blind(true);  // nobody sees it: less than half the time
    retro_run();
    dsnes_blind(false);
  };
  host.wram = [] { return dsnes_wram_mut(); };
  g_stageInput = g_skipOutput = true;
  what(host);
  g_stageInput = g_skipOutput = false;
  g_stageButtons = 0;
  return true;
}

bool useThing(int id, int slot) {
  bool ok = false;
  outOfSight([&](const rudra::UseHost& host) { ok = rudra::useItem(host, id, slot); });
  return ok;
}

bool menuThing(StateOp op) {
  const int a = g_useWhat[0], b = g_useWhat[1], c = g_useWhat[2];
  bool ok = false;
  outOfSight([&](const rudra::UseHost& host) { ok = op == StateOp::Wear ? rudra::wear(host, a, b, c) : rudra::cast(host, a, b, c); });
  return ok;
}

// Whether nothing else is using the mantras: a battle or the menu.
bool walking() {
  static rudra::TouchView view;
  dsnes_touch_view(&view);
  return view.map && view.free;
}

bool writeWord(const std::string& word) {
  g_written = rudra::Written::kNotNow;
  const bool latin = latinLetters();
  if (walking()) g_notes.mantras.tick(dsnes_wram_mut(), latin, g_moreMantras);
  outOfSight([&](const rudra::UseHost& host) { g_written = rudra::writeMantra(host, word, latin); });
  return g_written == rudra::Written::kDone;
}

bool bringMantras();

// A mantra out of the list (0), from it to the reserve (1), back (2), or out of the reserve (3). And with those of
// the other stories: they come (4), or this one goes on without them (5).
bool moveWord(int n, int how) {
  if (how == 4) return bringMantras();
  if (how == 5) return g_notes.answers.add(rudra::StoryMantras::now(dsnes_wram_mut())), true;
  if (!walking()) return false;
  uint8_t* w = dsnes_wram_mut();
  auto& reserve = g_notes.mantras;
  const bool latin = latinLetters();
  return how == 1 ? reserve.keep(w, n, latin) : how == 2 ? reserve.back(w, n, latin) : how == 3 ? reserve.drop(n) : rudra::eraseMantra(w, n, latin);
}

// The mantras learned in the other stories, to this one: at the end of the list, and those with no place there to
// the reserve.
bool bringMantras() {
  constexpr unsigned kMakeList = 0xc01b20;  // over the names, already in their place
  if (!walking()) return false;
  const bool latin = latinLetters();
  const auto names = otherMantras();
  std::vector<rudra::MantraReserve::One> made;
  outOfSight([&](const rudra::UseHost& host) {
    made = rudra::StoryMantras::made(host, names, latin, [&] {
      if (!dsnes_call(kMakeList)) return false;
      for (int i = 0; i < 60; ++i) {
        host.run(0);
        if (dsnes_called()) return true;
      }
      return false;
    });
  });
  if (made.empty() || made.size() < names.size()) return false;
  for (const auto& one : made) g_notes.mantras.add(dsnes_wram_mut(), one, latin);
  g_notes.answers.add(rudra::StoryMantras::now(dsnes_wram_mut()));
  return true;
}

// The game's own saves at that moment, in "<state>.sram": loading a state puts them back, so
// the app only offers to go on from it while they are still the same (EmulatorActivity.kt).
void saveSram(const std::string& statePath) {
  unsigned size = 0;
  const unsigned char* data = dsnes_sram(&size);
  FILE* f = data && size ? std::fopen((statePath + ".sram").c_str(), "wb") : nullptr;
  if (!f) return;
  std::fwrite(data, 1, size, f);
  std::fclose(f);
}

bool saveState(const std::string& path) {
  size_t size = retro_serialize_size();
  if (size == 0) return false;
  std::vector<uint8_t> buf(size);
  if (!retro_serialize(buf.data(), size)) return false;
  std::string tmp = path + ".tmp";
  // The notes go first, aside: if the app is closed halfway, each state still has its own.
  const std::string notes = path + ".notes", next = path + ".notes-next";
  const bool noted = g_notesOpen && g_notes.save(next, rudra::markOf(buf.data(), size));
  FILE* f = std::fopen(tmp.c_str(), "wb");
  if (!f) return false;
  bool ok = std::fwrite(buf.data(), 1, size, f) == size;
  ok = std::fclose(f) == 0 && ok;
  if (!ok || std::rename(tmp.c_str(), path.c_str()) != 0) {
    std::remove(tmp.c_str());
    return false;
  }
  if (!noted || std::rename(next.c_str(), notes.c_str())) std::remove(notes.c_str());
  saveAchievementProgress(path);
  savePicture(path);
  saveSram(path);
  return true;
}

bool loadState(const std::string& path) {
  FILE* f = std::fopen(path.c_str(), "rb");
  if (!f) return false;
  std::vector<uint8_t> buf;
  uint8_t chunk[64 * 1024];
  size_t n;
  while ((n = std::fread(chunk, 1, sizeof chunk, f)) > 0) buf.insert(buf.end(), chunk, chunk + n);
  std::fclose(f);
  if (buf.empty() || !retro_unserialize(buf.data(), buf.size())) return false;
  g_worldLost = true;
  g_touch.drop();
  if (!g_mapPath.empty()) {
    const uint64_t mark = rudra::markOf(buf.data(), buf.size());
    const std::string next = path + ".notes-next";  // see saveState
    openNotes(rudra::Notes::of(next, mark) ? next : path + ".notes", mark);
    g_notesOpen = g_notesOpen || dsnes_rudra_party();
    g_ownSaves = ownSaves();
  }
  loadAchievementProgress(path);
  return true;
}

// Runs a pending save / load request. Emulation thread only.
void serviceStateRequest() {
  std::lock_guard<std::mutex> lock(g_stateMutex);
  if (g_stateOp == StateOp::None) return;
  if (g_stateOp >= StateOp::Use) {
    g_stateOk = g_stateOp == StateOp::Use ? useThing(g_useWhat[0], g_useWhat[1]) :
                g_stateOp == StateOp::Write ? writeWord(g_statePath) :
                g_stateOp == StateOp::Erase ? moveWord(g_useWhat[0], g_useWhat[1]) : menuThing(g_stateOp);
    g_stateOp = StateOp::None;
    g_stateCv.notify_all();
    return;
  }
  leaveStage();
  if (g_stateOp == StateOp::Reset) {
    retro_reset();  // like the console's reset button
    dsnes_ra::RaSession::reset();
    g_stateOk = true;
    LOGI("reset");
  } else {
    g_stateOk = g_stateOp == StateOp::Save ? saveState(g_statePath) : loadState(g_statePath);
    LOGI("%s state %s: %s", g_stateOp == StateOp::Save ? "save" : "load", g_statePath.c_str(),
         g_stateOk ? "ok" : "failed");
  }
  g_stateOp = StateOp::None;
  g_stateCv.notify_all();
}

// Asks the emulation thread to save or load, and waits (at most 5 s; what goes through the game's menu may take more).
bool requestState(StateOp op, std::string path) {
  std::unique_lock<std::mutex> lock(g_stateMutex);
  if (g_state.load() != 1 || g_stateOp != StateOp::None) return false;
  g_stateOp = op;
  g_statePath = std::move(path);
  g_stateOk = false;
  bool done = g_stateCv.wait_for(lock, std::chrono::seconds(op == StateOp::Save || op == StateOp::Load ? 5 : 20),
                                 [] { return g_stateOp == StateOp::None; });
  if (!done) {
    g_stateOp = StateOp::None;
    return false;
  }
  return g_stateOk;
}

// ---- audio (sound_queue.h) ----

constexpr int kSampleRate = dsnes_sound::SoundQueue::kRate;  // bsnes libretro SAMPLERATE
dsnes_sound::SoundQueue g_sound;
AAudioStream* g_stream = nullptr;      // emulation thread only
int g_streamXruns = 0;                 // emulation thread only
std::atomic<bool> g_audioOk{false};
std::atomic<bool> g_audioLost{false};  // the output device changed or vanished: open it again

aaudio_data_callback_result_t audioCallback(AAudioStream*, void*, void* audioData, int32_t numFrames) {
  g_sound.read(static_cast<int16_t*>(audioData), (uint32_t)numFrames);
  return AAUDIO_CALLBACK_RESULT_CONTINUE;
}

void dropQueuedSound() { g_sound.drop(); }

void audioError(AAudioStream*, void*, aaudio_result_t error) {
  // Paced by the clock until there is another stream; it cannot be closed from here.
  LOGE("AAudio error %d", error);
  g_audioOk = false;
  g_audioLost = true;
}

void openAudio() {
  AAudioStreamBuilder* b = nullptr;
  if (AAudio_createStreamBuilder(&b) != AAUDIO_OK) return;
  AAudioStreamBuilder_setFormat(b, AAUDIO_FORMAT_PCM_I16);
  AAudioStreamBuilder_setChannelCount(b, 2);
  AAudioStreamBuilder_setSampleRate(b, kSampleRate);
  AAudioStreamBuilder_setPerformanceMode(b, AAUDIO_PERFORMANCE_MODE_LOW_LATENCY);
  AAudioStreamBuilder_setSharingMode(b, AAUDIO_SHARING_MODE_SHARED);
  AAudioStreamBuilder_setDataCallback(b, audioCallback, nullptr);
  AAudioStreamBuilder_setErrorCallback(b, audioError, nullptr);
  aaudio_result_t res = AAudioStreamBuilder_openStream(b, &g_stream);
  AAudioStreamBuilder_delete(b);
  if (res != AAUDIO_OK) {
    LOGE("AAudio open failed: %s", AAudio_convertResultToText(res));
    g_stream = nullptr;
    return;
  }
  if (AAudioStream_getSampleRate(g_stream) != kSampleRate) {
    // No resampler yet: without 48 kHz the pitch would be wrong.
    LOGE("AAudio gave %d Hz, not %d", AAudioStream_getSampleRate(g_stream), kSampleRate);
    AAudioStream_close(g_stream);
    g_stream = nullptr;
    return;
  }
  const int burst = std::max(AAudioStream_getFramesPerBurst(g_stream), 1);
  AAudioStream_setBufferSizeInFrames(g_stream, burst * 2);
  g_streamXruns = 0;
  g_sound.open((uint32_t)burst);
  if (AAudioStream_requestStart(g_stream) == AAUDIO_OK) g_audioOk = true;
}

void closeAudio() {
  g_audioOk = false;
  g_audioLost = false;
  if (g_stream) {
    AAudioStream_requestStop(g_stream);
    AAudioStream_close(g_stream);
    g_stream = nullptr;
  }
}

// Once per second of play.
void tendAudio() {
  if (g_audioLost) {
    closeAudio();
    openAudio();
    g_audioLost = !g_audioOk;  // later again
    return;
  }
  if (!g_audioOk) return;
  g_sound.everySecond();
  const int xruns = AAudioStream_getXRunCount(g_stream);  // the callback itself came late
  if (xruns > g_streamXruns) {
    AAudioStream_setBufferSizeInFrames(
        g_stream, AAudioStream_getBufferSizeInFrames(g_stream) + AAudioStream_getFramesPerBurst(g_stream));
  }
  g_streamXruns = xruns;
}

void logPrintf(enum retro_log_level level, const char* fmt, ...) {
  va_list args;
  va_start(args, fmt);
  int prio = level >= RETRO_LOG_ERROR ? ANDROID_LOG_ERROR
             : level >= RETRO_LOG_WARN ? ANDROID_LOG_WARN
                                        : ANDROID_LOG_INFO;
  __android_log_vprint(prio, "bsnes", fmt, args);
  va_end(args);
}

bool environment(unsigned cmd, void* data) {
  switch (cmd) {
    case RETRO_ENVIRONMENT_GET_LOG_INTERFACE:
      static_cast<retro_log_callback*>(data)->log = logPrintf;
      return true;
    case RETRO_ENVIRONMENT_SET_PIXEL_FORMAT: {
      auto fmt = *static_cast<const retro_pixel_format*>(data);
      if (fmt > RETRO_PIXEL_FORMAT_RGB565) return false;
      g_pixelFormat = fmt;
      return true;
    }
    case RETRO_ENVIRONMENT_GET_SAVE_DIRECTORY:
      *static_cast<const char**>(data) = g_saveDir.c_str();
      return true;
    case RETRO_ENVIRONMENT_GET_SYSTEM_DIRECTORY:
      *static_cast<const char**>(data) = g_systemDir.c_str();
      return true;
    case RETRO_ENVIRONMENT_SET_VARIABLES: {
      // "Description; default|other|..." -> keep the default.
      for (auto* v = static_cast<const retro_variable*>(data); v && v->key; ++v) {
        std::string value = v->value ? v->value : "";
        auto semi = value.find("; ");
        if (semi != std::string::npos) value = value.substr(semi + 2);
        auto bar = value.find('|');
        if (bar != std::string::npos) value = value.substr(0, bar);
        g_variables[v->key] = value;
      }
#ifdef DSNES_BSNES_HD
      // bsnes-hd defaults to HD Mode 7 at 2x with widescreen: keep the original
      // picture (the wider maps are drawn in wide_map.cpp).
      g_variables["bsnes_mode7_scale"] = "disable";
      g_variables["bsnes_mode7_widescreen"] = "none";
      g_variables["bsnes_mode7_wsMode"] = "Mode 7";
      g_variables["bsnes_video_aspectcorrection"] = "ON";
      // bsnes-hd's "off" crops 12 lines (216 left, from line 12); "ON" keeps
      // bsnes's 224 lines from line 8, which wide_map.cpp counts on.
      g_variables["bsnes_ppu_show_overscan"] = "ON";
      // No HD smoothing of each line's colors with its neighbours (bsnes has
      // none).
      g_variables["bsnes_mode7_bgGrad"] = "0";
      g_variables["bsnes_mode7_windRad"] = "0";
      // "Ignore window" (default "outside") is a widescreen hack. With HD Mode 7
      // disabled its column is multiplied by a scale of 0, so every line takes
      // the window state of its first pixel, and can go all black.
      g_variables["bsnes_mode7_igwin"] = "none";
#endif
      return true;
    }
    case RETRO_ENVIRONMENT_GET_VARIABLE: {
      auto* v = static_cast<retro_variable*>(data);
      auto it = g_variables.find(v->key ? v->key : "");
      if (it == g_variables.end()) return false;
      v->value = it->second.c_str();
      return true;
    }
    case RETRO_ENVIRONMENT_GET_VARIABLE_UPDATE:
      *static_cast<bool*>(data) = false;
      return true;
    case RETRO_ENVIRONMENT_GET_FASTFORWARDING:
      *static_cast<bool*>(data) = false;
      return true;
    case RETRO_ENVIRONMENT_SET_GEOMETRY:
    case RETRO_ENVIRONMENT_SET_SYSTEM_AV_INFO:
      return true;
    default:
      return false;
  }
}

std::vector<uint32_t> g_rgba;

inline uint32_t toRgba(uint16_t p) {
  uint32_t r, g, b;
  if (g_pixelFormat == RETRO_PIXEL_FORMAT_RGB565) {
    r = (p >> 11) & 0x1f; g = (p >> 5) & 0x3f; b = p & 0x1f;
    r = (r << 3) | (r >> 2); g = (g << 2) | (g >> 4); b = (b << 3) | (b >> 2);
  } else {  // 0RGB1555
    r = (p >> 10) & 0x1f; g = (p >> 5) & 0x1f; b = p & 0x1f;
    r = (r << 3) | (r >> 2); g = (g << 3) | (g >> 2); b = (b << 3) | (b >> 2);
  }
  return 0xff000000u | (b << 16) | (g << 8) | r;  // RGBA_8888 in memory order
}

// One row of the core's picture as RGBA (memory order).
void convertRow(const uint8_t* row, uint32_t* dst, unsigned width) {
  if (g_pixelFormat == RETRO_PIXEL_FORMAT_XRGB8888) {
    auto* src = reinterpret_cast<const uint32_t*>(row);
    for (unsigned x = 0; x < width; ++x) {
      uint32_t p = src[x];
      dst[x] = 0xff000000u | ((p & 0xff) << 16) | (p & 0xff00) | ((p >> 16) & 0xff);
    }
  } else {
    auto* src = reinterpret_cast<const uint16_t*>(row);
    for (unsigned x = 0; x < width; ++x) dst[x] = toRgba(src[x]);
  }
}

// Alpha for the light (assets/shaders/rudra/): windows as they are, characters, scenery.
constexpr uint32_t kUntouched = 0xff000000u, kCharacter = 0x80000000u, kScenery = 0;

// [point]: as the core gives it, with its layer in the byte it leaves free.
uint32_t tagOf(uint32_t point) {
  const uint32_t layer = point >> 24;
  return layer == 7 ? kUntouched : layer == 4 || layer == 5 ? kCharacter : kScenery;
}

void tagLayers(const uint8_t* row, uint32_t* dst, unsigned width) {
  auto* src = reinterpret_cast<const uint32_t*>(row);
  for (unsigned x = 0; x < width; ++x) {
    dst[x] = (dst[x] & 0xffffff) | tagOf(src[x]);
  }
}

// Draws the top screen on its own thread. ANativeWindow_lock waits for the
// display when its buffers are full, and a 60 Hz display is slightly slower
// than the console (60.1 fps): on the emulation thread that wait held the
// sound back too, until its buffer ran dry about once a second. Here a
// picture the display has no time for is replaced by the next one.
class Presenter {
 public:
  void start() {
    stop_ = false;
    thread_ = std::thread([this] { loop(); });
  }

  void stop() {
    {
      std::lock_guard<std::mutex> lock(mutex_);
      stop_ = true;
    }
    wake_.notify_one();
    if (thread_.joinable()) thread_.join();
    pending_ = false;
  }

  // Emulation thread: the picture to fill, then handed over by submit().
  std::vector<uint32_t>& buffer() { return back_; }

  void submit(unsigned width, unsigned height) {
    {
      std::lock_guard<std::mutex> lock(mutex_);
      back_.swap(ready_);
      readyW_ = width;
      readyH_ = height;
      pending_ = true;
    }
    wake_.notify_one();
  }

  // Runs change() while nothing is being drawn. The thread lets it go first:
  // with a picture always waiting, it could keep the mutex for a long time.
  template <typename F>
  void exclusive(F change) {
    {
      std::lock_guard<std::mutex> lock(mutex_);
      ++waiters_;
    }
    {
      std::lock_guard<std::mutex> lock(drawMutex_);
      change();
    }
    {
      std::lock_guard<std::mutex> lock(mutex_);
      --waiters_;
    }
    wake_.notify_one();
  }

 private:
  void loop() {
    std::vector<uint32_t> front;
    for (;;) {
      unsigned w, h;
      {
        std::unique_lock<std::mutex> lock(mutex_);
        wake_.wait(lock, [this] { return stop_ || (pending_ && waiters_ == 0); });
        if (stop_) return;
        front.swap(ready_);
        w = readyW_;
        h = readyH_;
        pending_ = false;
      }
      std::lock_guard<std::mutex> lock(drawMutex_);
      draw(front, w, h);
    }
  }

  // g_window only changes inside exclusive(), so it is safe to use here.
  static void draw(const std::vector<uint32_t>& rgba, unsigned width, unsigned height) {
    if (!g_window) return;
#ifdef DSNES_SHADERS
    if (dsnes_shader::ownsWindow()) return;
#endif
    if ((int)width != g_windowW || (int)height != g_windowH) {
      ANativeWindow_setBuffersGeometry(g_window, (int32_t)width, (int32_t)height,
                                       WINDOW_FORMAT_RGBX_8888);
      g_windowW = (int)width;
      g_windowH = (int)height;
    }
    ANativeWindow_Buffer buf;
    if (ANativeWindow_lock(g_window, &buf, nullptr) != 0) return;
    const size_t columns = std::min<size_t>(width, (size_t)buf.stride);
    for (unsigned y = 0; y < height && (int)y < buf.height; ++y) {
      std::memcpy(static_cast<uint32_t*>(buf.bits) + (size_t)y * buf.stride,
                  rgba.data() + (size_t)y * width, columns * sizeof(uint32_t));
    }
    ANativeWindow_unlockAndPost(g_window);
  }

  std::thread thread_;
  std::mutex mutex_;      // the fields below
  std::mutex drawMutex_;  // held while drawing, and to change the window
  std::condition_variable wake_;
  std::vector<uint32_t> back_;  // emulation thread only
  std::vector<uint32_t> ready_;
  unsigned readyW_ = 0, readyH_ = 0;
  int waiters_ = 0;
  bool pending_ = false;
  bool stop_ = false;
};

Presenter g_presenter;


extern "C" bool dsnes_wide_map(int side, uint32_t* left, uint32_t* right);  // wide_map.cpp
extern "C" int dsnes_mend_lines();
extern "C" void dsnes_window_colors(int inside, int letters);

// One XRGB8888 pixel of the core as RGBA (memory order).
inline uint32_t toPicture(uint32_t p) {
  return 0xff000000u | ((p & 0xff) << 16) | (p & 0xff00) | ((p >> 16) & 0xff);
}

// Puts `picture` (width x height) in the middle of one that is `side` base pixels wider at
// each side. With `map`, the game's map goes on there; without one, a frame as lit as `light`.
unsigned widen(std::vector<uint32_t>& picture, unsigned width, unsigned height, int side, bool map, int light,
               bool layers = false) {
  constexpr int kEdge = 8;  // dsnes_wide_map also gives the pixels the game covers
  static std::vector<uint32_t> middle, left, right;
  const unsigned scale = width / 256, pad = side * scale, total = width + 2 * pad;
  const unsigned strip = side + kEdge;
  const auto point = [layers](uint32_t p) { return layers ? (toPicture(p) & 0xffffff) | tagOf(p) : toPicture(p); };
  if (map) {
    left.resize((size_t)strip * height);
    right.resize((size_t)strip * height);
    map = height == 224 && dsnes_wide_map(side, left.data(), right.data());
  }
  static const std::vector<uint32_t> night = rudra::nightSide();
  const std::vector<uint32_t>& art = g_stage && !g_stage->side().empty() ? g_stage->side() : night;
  middle.swap(picture);
  picture.assign((size_t)total * height, 0xff000000u);
  for (unsigned y = 0; y < height; ++y) {
    uint32_t* row = picture.data() + (size_t)y * total;
    std::copy_n(middle.data() + (size_t)y * width, width, row + pad);
    if (!map) {
      for (unsigned x = 0; light && x < pad; ++x) {
        row[x] = row[total - 1 - x] = rudra::sidePoint(art, std::min<int>(x / scale, rudra::kSideW - 1), y, height, light);
      }
      continue;
    }
    for (unsigned x = 0; x < strip * scale; ++x) {
      row[x] = point(left[(size_t)y * strip + x / scale]);
      row[total - strip * scale + x] = point(right[(size_t)y * strip + x / scale]);
    }
  }
  return total;
}

// Room for the sides of a picture of this width: only plain or hires frames of the SNES.
int sideFor(unsigned width) { return width == 256 || width == 512 ? g_wideSide.load() : 0; }

void videoRefresh(const void* data, unsigned width, unsigned height, size_t pitch) {
  if (data && (g_captureTo || (!g_skipOutput && !g_holdPicture))) dsnes_mend_lines();
  if (data && g_captureTo) {
    g_captureTo->width = width;
    g_captureTo->height = height;
    g_captureTo->rgba.resize((size_t)width * height);
    for (unsigned y = 0; y < height; ++y) {
      convertRow(static_cast<const uint8_t*>(data) + y * pitch,
                 g_captureTo->rgba.data() + (size_t)y * width, width);
    }
    return;
  }
  if (!data || g_skipOutput || g_holdPicture) return;  // duplicate or fast-forward frame: keep the last one
  keepPicture(static_cast<const uint8_t*>(data), width, height, pitch);
  // Told once and with its final value: the layout reads it at any moment.
  const int side = sideFor(width);
  g_frameW = side ? 256 + 2 * side : (int)width;
  g_frameH = (int)height;
  std::vector<uint32_t>& picture = g_presenter.buffer();
  picture.resize((size_t)width * height);
  for (unsigned y = 0; y < height; ++y) {
    convertRow(static_cast<const uint8_t*>(data) + y * pitch,
               picture.data() + (size_t)y * width, width);
  }
  const bool playing = dsnes_rudra_party(), layered = g_pixelFormat == RETRO_PIXEL_FORMAT_XRGB8888;
  if (!playing && dsnes_rudra_spanish()) rudra::spanishTitle(picture, width, height);
#ifdef DSNES_SHADERS
  const bool layers = playing && layered && dsnes_shader::wantsLayers();
#else
  const bool layers = false;
#endif
  for (unsigned y = 0; layers && y < height; ++y) {
    tagLayers(static_cast<const uint8_t*>(data) + y * pitch, picture.data() + (size_t)y * width, width);
  }
  if (side) {
    width = widen(picture, width, height, side, layered, playing ? dsnes_screen_light() : 0, layers);
  }
#ifdef DSNES_SHADERS
  {
    std::lock_guard<std::mutex> lock(g_windowMutex);
    if (dsnes_shader::ownsWindow()) {  // a shader draws the top screen (cpp/shaders/)
      dsnes_shader::submit(picture.data(), width, height, width);
      return;
    }
  }
#endif
  g_presenter.submit(width, height);
}

void showPicture(const rudra::Picture& p) {
  if (p.rgba.empty()) return;
  std::vector<uint32_t>& picture = g_presenter.buffer();
  picture = p.rgba;
  unsigned width = p.width;
  const int side = sideFor(width);
  g_frameW = side ? 256 + 2 * side : (int)width;
  g_frameH = (int)p.height;
  if (side) width = widen(picture, width, p.height, side, false, 0);
#ifdef DSNES_SHADERS
  {
    std::lock_guard<std::mutex> lock(g_windowMutex);
    if (dsnes_shader::ownsWindow()) {
      dsnes_shader::submit(picture.data(), width, p.height, width);
      return;
    }
  }
#endif
  g_presenter.submit(width, p.height);
}

void audioSample(int16_t, int16_t) {}

size_t audioSampleBatch(const int16_t* data, size_t frames) {
  if (!g_audioOk || g_skipOutput || g_mute || g_captureTo) return frames;
  // Fast-forward: the game's sound speeds up with it, so it can be made
  // quieter or silent. Silence is still written, it paces the frames.
  int vol = g_hush ? 0 : g_speed > 1 ? g_fastVolume.load(std::memory_order_relaxed) : 100;
  g_sound.write(data, (uint32_t)frames, vol);
  return frames;
}
void inputPoll() {}

int16_t inputState(unsigned port, unsigned device, unsigned, unsigned id) {
  if (port != 0) return 0;
  const uint32_t b = g_stageInput ? g_stageButtons : g_padButtons | g_handButtons | g_touchButtons;
  if (device == RETRO_DEVICE_JOYPAD) {
    if (id == RETRO_DEVICE_ID_JOYPAD_MASK) return (int16_t)(b & 0xffff);
    return id < 16 && (b & (1u << id)) ? 1 : 0;
  }
  return 0;
}

rudra::TextRush g_textRush;  // emulation thread only

// Before the frames that are only there to go faster: the sound comes first.
bool soundLow() { return g_audioOk && g_sound.low(); }

// A frame of the game that is neither seen nor heard.
void hiddenFrame() {
  applyCheats();
  beforeGameFrame();
  g_skipOutput = true;
  dsnes_blind(true);
  retro_run();
  dsnes_blind(false);
  dsnes_hold_sound(false);  // before saving anything, which waits for the sound
  g_skipOutput = false;
  g_textRush.see(dsnes_wram_mut());
  followText();
  dsnes_ra::RaSession::afterFrame();  // a real frame: see RaSession::afterFrame
  recordHistory();
}

// How fast the dialogue is written. Up to kTextFast it is the game that does it, a letter each
// frame (see pushCheats); above that, frames that are not seen are added while it writes, with
// the music held where it is.
enum { kTextOriginal, kTextFast, kTextVeryFast, kTextAtOnce };
std::atomic<int> g_textSpeed{kTextOriginal};

int rushText() {
  if (g_textSpeed < kTextVeryFast || g_mapPath.empty() || soundLow()) return 0;
  using clock = std::chrono::steady_clock;
  const auto end = clock::now() + std::chrono::milliseconds(8);
  const int most = g_textSpeed == kTextVeryFast ? 3 : 60;
  int frames = 0;
  while (frames < most && g_textRush.writing() &&
         (clock::now() < end || (g_audioOk && g_sound.fill() > g_sound.target() / 3))) {  // as in hurry()
    dsnes_hold_sound(true);
    hiddenFrame();
    ++frames;
  }
  return frames;
}

// The game's cursor goes step by step to what was touched. All that fits while there is
// sound queued is run here, and the picture stays until it has arrived: it seems to jump.
int hurry() {
  using clock = std::chrono::steady_clock;
  const auto end = clock::now() + std::chrono::milliseconds(8);
  int frames = 0;
  while ((g_touch.pointing() || g_hands.going()) &&
         (clock::now() < end || (g_audioOk && g_sound.fill() > g_sound.target() / 3))) {
    hiddenFrame();
    ++frames;
  }
  return frames;
}

void emuThread(std::string romPath) {
  retro_set_environment(environment);
  retro_set_video_refresh(videoRefresh);
  retro_set_audio_sample(audioSample);
  retro_set_audio_sample_batch(audioSampleBatch);
  retro_set_input_poll(inputPoll);
  retro_set_input_state(inputState);
  retro_init();

  retro_game_info game{};
  game.path = romPath.c_str();
  if (!retro_load_game(&game)) {
    LOGE("retro_load_game failed: %s", romPath.c_str());
    g_state = -1;
    retro_deinit();
    g_running = false;
    return;
  }
  retro_set_controller_port_device(0, RETRO_DEVICE_JOYPAD);

  retro_system_av_info av{};
  retro_get_system_av_info(&av);
  double fps = av.timing.fps > 0 ? av.timing.fps : 60.0;
  LOGI("loaded %s, %.4f fps", romPath.c_str(), fps);
  dsnes_ra::RaSession::loadGame(romPath);
  g_presenter.start();
  setpriority(PRIO_PROCESS, gettid(), -10);  // the sound waits for this thread, and only for it
  g_sound.forget();
  openAudio();
  g_state = 1;
  bool wasPaused = false;
  bool wasRewinding = false;
  g_history.clear();
  g_historyWait = 0;
  g_romPatches.forget();
  g_turnPatches.forget();
  g_mantraPatches.forget();
  g_placePatches.forget();
  rudra::tellCopy(dsnes_rom_mut(), dsnes_rom_size());
  rudra::tellSaying(dsnes_rom_mut(), dsnes_rom_size());
  rudra::keepPeople(dsnes_rom_mut(), dsnes_rom_size());
  if (!g_stagePrefix.empty()) makeStage();
  int titleWait = 0;
  startNotes();
  g_textRush.forget();
  g_hands.drop();
  g_touch.drop();
  g_fought = false;
  g_lastPicture.clear();
  g_mapWait = 0;
  g_worldLost = true;

  using clock = std::chrono::steady_clock;
  const auto frameTime = std::chrono::duration_cast<clock::duration>(
      std::chrono::duration<double>(1.0 / fps));
  auto next = clock::now();
  auto statStart = clock::now();
  int frames = 0;
  double coreTotal = 0;

  while (g_running) {
    serviceStateRequest();
    if (g_paused) {
      if (!wasPaused) closeAudio();  // some phones do not go on well with a stream left waiting
      if (!wasPaused) {  // the system may close the app from here on
        saveBattery();
      }
      wasPaused = true;
      dsnes_ra::RaSession::idle();
      std::this_thread::sleep_for(std::chrono::milliseconds(16));
      next = clock::now();
      continue;
    }
    if (wasPaused) {
      wasPaused = false;
      openAudio();
    }
    auto t0 = clock::now();
    const bool staged = serviceStage();
    if (staged) {
      if (g_stage->atTitle() && --titleWait <= 0) {
        titleWait = 20;  // again and again: the window may be a new one
        showPicture(g_stage->titlePicture());
      }
      t0 = clock::now();
    }
    const bool rewinding = g_rewind && !staged;
    if (rewinding != wasRewinding) {
      wasRewinding = rewinding;
      g_historyWait = 0;
      g_sound.drop();
      // Half-done achievement conditions belong to the moment left behind.
      if (!rewinding) dsnes_ra::RaSession::reset();
    }
    if (staged) {
      g_holdPicture = true;
      retro_run();
      g_holdPicture = false;
      dsnes_ra::RaSession::idle();
    } else if (rewinding) {
      rewindFrame();
    } else {
      // Fast-forward x2 / x3: extra frames neither drawn nor heard, so the audio clock
      // still paces one shown frame. A phone that cannot keep up runs fewer of them.
      for (int extra = g_speed - 1; extra > 0 && !soundLow(); --extra) {
        hiddenFrame();
        ++frames;
      }
      frames += hurry();
      frames += rushText();
      applyCheats();
      beforeGameFrame();
      g_holdPicture = g_touch.pointing() || g_hands.going();
      retro_run();
      g_holdPicture = false;
      g_textRush.see(dsnes_wram_mut());
      followText();
      followGame();
      dsnes_ra::RaSession::afterFrame();
      recordHistory();
    }
    coreTotal += std::chrono::duration<double, std::milli>(clock::now() - t0).count();
    ++frames;

    auto now = clock::now();
    double elapsed = std::chrono::duration<double>(now - statStart).count();
    if (elapsed >= 1.0) {
      g_fps = (float)(frames / elapsed);
      g_coreMs = (float)(coreTotal / frames);
      frames = 0;
      coreTotal = 0;
      statStart = now;
      tendAudio();
    }

    if (g_audioOk && !rewinding) {
      // Audio pacing: the sound card's clock decides the speed.
      const auto silent = clock::now() + std::chrono::seconds(1);
      while (g_running && !g_paused && g_audioOk && g_sound.full()) {
        std::this_thread::sleep_for(std::chrono::microseconds(500));
        if (clock::now() > silent) audioError(g_stream, nullptr, AAUDIO_ERROR_TIMEOUT);  // it asks for nothing
      }
      next = clock::now();
    } else {
      next += frameTime;
      if (next < now - frameTime * 4) next = now;  // too far behind: resync
      std::this_thread::sleep_until(next);
    }
  }

  if (g_stage) leaveStage();  // battery saves are written from the game, not from the room
  g_stage.reset();
  g_stageInput = false;
  closeAudio();
  g_presenter.stop();
  {
    // Wake a request that came in while stopping.
    std::lock_guard<std::mutex> lock(g_stateMutex);
    g_state = 0;
    g_stateOp = StateOp::None;
    g_stateOk = false;
    g_stateCv.notify_all();
  }
  g_history.clear();
  dsnes_ra::RaSession::unloadGame();  // before the core frees the memory the session reads
  retro_unload_game();  // writes battery saves (.srm)
  retro_deinit();
  g_state = 0;
}

}  // namespace

extern "C" {

JNIEXPORT jboolean JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeStart(JNIEnv* env, jclass, jstring rom,
                                                    jstring saveDir, jstring systemDir) {
  if (g_running || g_thread.joinable()) return JNI_FALSE;
  auto str = [env](jstring s) {
    const char* c = env->GetStringUTFChars(s, nullptr);
    std::string out(c);
    env->ReleaseStringUTFChars(s, c);
    return out;
  };
  g_saveDir = str(saveDir);
  g_systemDir = str(systemDir);
  g_variables.clear();
  g_state = 0;
  g_fps = 0;
  g_coreMs = 0;
  g_paused = false;
  g_speed = 1;
  g_rewind = false;
  {
    std::lock_guard<std::mutex> lock(g_cheatMutex);
    g_cheats.clear();
  }
  g_running = true;
  const std::string path = str(rom), file = path.substr(path.rfind('/') + 1);
  g_batteryPath = g_saveDir + '/' + file.substr(0, file.rfind('.')) + ".srm";
  g_thread = std::thread(emuThread, path);
  return JNI_TRUE;
}

// Before nativeStart. [prefix]: where the title and music files go; empty for other games.
// File with what has been seen of the world; empty for other games. Before nativeStart.
JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeSetMapFile(JNIEnv* env, jclass, jstring path) {
  const char* c = env->GetStringUTFChars(path, nullptr);
  g_mapPath = c;
  env->ReleaseStringUTFChars(path, c);
  std::lock_guard<std::mutex> lock(g_mapMutex);
  g_mapPicture.clear();
  g_mapInfo[0] = 0;
  g_battle.clear();
  g_areaPicture.clear();
  g_areaInfo[0] = 0;
  g_journalText.clear();
}

// Where the states saved by themselves go: "<prefix>0" to "<prefix>2". Before nativeStart.
JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeSetAutosavePrefix(JNIEnv* env, jclass, jstring prefix) {
  const char* c = env->GetStringUTFChars(prefix, nullptr);
  g_autosavePrefix = c;
  env->ReleaseStringUTFChars(prefix, c);
}

// The party fights by itself, more than nine of each thing, states saved by themselves. Any time.
JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeSetComforts(JNIEnv*, jclass, jboolean battle, jboolean items,
                                                          jboolean saves, jboolean run, jboolean rudra, jint text, jboolean towns, jboolean mantras) {
  g_autoBattle = battle == JNI_TRUE;
  g_moreItems = items == JNI_TRUE;
  g_autosave = saves == JNI_TRUE;
  g_alwaysRun = run == JNI_TRUE;
  g_rudra = rudra == JNI_TRUE;
  g_textSpeed = text;
  g_wholeTowns = towns == JNI_TRUE;
  g_moreMantras = mantras == JNI_TRUE;
}

// Maps in 16:9 (Rudra no Hihou). Any time.
extern "C" JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeSetWindowColors(JNIEnv*, jclass, jint inside, jint letters) {
  dsnes_window_colors(inside, letters);
}

JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeSetWideMaps(JNIEnv*, jclass, jboolean on) {
  g_wideSide = on ? kWideSide : 0;
}

JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeSetStage(JNIEnv* env, jclass, jstring prefix,
                                                       jstring pictures, jboolean title) {
  if (g_running) return;
  const char* c = env->GetStringUTFChars(prefix, nullptr);
  g_stagePrefix = c;
  env->ReleaseStringUTFChars(prefix, c);
  c = env->GetStringUTFChars(pictures, nullptr);
  g_stagePictures = c;
  env->ReleaseStringUTFChars(pictures, c);
  g_wantTitle = title == JNI_TRUE && !g_stagePrefix.empty();
  g_wantSong = -1;
  g_stageSong = -1;
  g_stageProgress = -1;
}

// Leaves the title (and any song) and starts the game.
JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativePlayGame(JNIEnv*, jclass) {
  g_wantSong = -1;
  g_wantTitle = false;
}

JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeStop(JNIEnv*, jclass) {
  g_running = false;
  if (g_thread.joinable()) g_thread.join();
}

JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativePause(JNIEnv*, jclass, jboolean paused) {
  g_paused = paused == JNI_TRUE;
}

JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeSetSurface(JNIEnv* env, jclass, jobject surface) {
  g_presenter.exclusive([&] {
    std::lock_guard<std::mutex> lock(g_windowMutex);
    /* surfaceChanged hands over the window surfaceCreated already gave: restarting the shader
       output for it would rebuild the whole filter chain for nothing. */
    if (surface && g_window) {
      ANativeWindow* same = ANativeWindow_fromSurface(env, surface);
      const bool unchanged = same == g_window;
      ANativeWindow_release(same);
      if (unchanged) {
        g_windowW = g_windowH = 0;
        return;
      }
    }
#ifdef DSNES_SHADERS
    dsnes_shader::setWindow(nullptr);
#endif
    if (g_window) {
      ANativeWindow_release(g_window);
      g_window = nullptr;
    }
    g_windowW = g_windowH = 0;
    if (surface) g_window = ANativeWindow_fromSurface(env, surface);
#ifdef DSNES_SHADERS
    if (g_window) dsnes_shader::setWindow(g_window);  // takes it over only with a preset set
#endif
  });
}

JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeSetSpeed(JNIEnv*, jclass, jint speed) {
  g_speed = std::clamp((int)speed, 1, 3);
}

JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeSetRewind(JNIEnv*, jclass, jboolean on) {
  g_rewind = on == JNI_TRUE;
}

// [codes]: offset and value of each byte, in pairs (see dsnes_play::Cheat). Replaces the list.
JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeSetCheats(JNIEnv* env, jclass, jintArray codes) {
  std::vector<jint> raw((size_t)env->GetArrayLength(codes));
  env->GetIntArrayRegion(codes, 0, (jsize)raw.size(), raw.data());
  std::vector<dsnes_play::Cheat> cheats;
  for (size_t i = 0; i + 1 < raw.size(); i += 2) {
    cheats.push_back({(uint32_t)raw[i], (uint16_t)raw[i + 1]});
  }
  std::lock_guard<std::mutex> lock(g_cheatMutex);
  g_cheats.swap(cheats);
}

JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeSetFastForwardVolume(JNIEnv*, jclass, jint percent) {
  g_fastVolume = std::clamp((int)percent, 0, 100);
}

JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeSetButtons(JNIEnv*, jclass, jint mask) {
  g_buttons = (uint32_t)mask;
}

// A finger on the picture, from 0 to 1 across all of it: see TouchEvent.
JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeHush(JNIEnv*, jclass, jboolean on) { g_hush = on == JNI_TRUE; }

// What the floating buttons are for now: 0 nothing, 1 the game's menu, 2 going back. From bit 4, see watchMenu.
JNIEXPORT jint JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativePlace(JNIEnv*, jclass) { return g_place | g_menuSeen << 4; }

JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeTouch(JNIEnv*, jclass, jint what, jfloat x, jfloat y) {
  std::lock_guard<std::mutex> lock(g_touchMutex);
  if (what == 1 && !g_touchEvents.empty() && g_touchEvents.back().what == 1) g_touchEvents.pop_back();
  if (g_touchEvents.size() < 64) g_touchEvents.push_back({what, x, y, TouchClock::now()});
}

JNIEXPORT jboolean JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeSaveState(JNIEnv* env, jclass, jstring path) {
  const char* c = env->GetStringUTFChars(path, nullptr);
  std::string p(c);
  env->ReleaseStringUTFChars(path, c);
  return requestState(StateOp::Save, p) ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT jboolean JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeLoadState(JNIEnv* env, jclass, jstring path) {
  const char* c = env->GetStringUTFChars(path, nullptr);
  std::string p(c);
  env->ReleaseStringUTFChars(path, c);
  return requestState(StateOp::Load, p) ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT jboolean JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeReset(JNIEnv*, jclass) {
  return requestState(StateOp::Reset, std::string()) ? JNI_TRUE : JNI_FALSE;
}

// [state, fps, coreMs, frameWidth, frameHeight, audioOk, underruns]
JNIEXPORT jfloatArray JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeStats(JNIEnv* env, jclass) {
  jfloat v[7] = {(float)g_state.load(), g_fps.load(), g_coreMs.load(),
                 (float)g_frameW.load(), (float)g_frameH.load(),
                 g_audioOk ? 1.f : 0.f, (float)g_sound.shorts()};
  jfloatArray arr = env->NewFloatArray(7);
  env->SetFloatArrayRegion(arr, 0, 7, v);
  return arr;
}

// ---- bottom screen (EmuNative.kt) ----

// 0 idle, 1 playing, 2 paused.
JNIEXPORT jint JNICALL
Java_com_sebappz_dsnes_EmuNative_nativeState(JNIEnv*, jclass) {
  if (g_state.load() != 1) return 0;
  return g_paused ? 2 : 1;
}

// Copies work RAM [offset, offset + length) (clamped to 128 KiB). The core
// writes it concurrently; a torn multi-byte value is possible.
JNIEXPORT jbyteArray JNICALL
Java_com_sebappz_dsnes_EmuNative_nativeReadWram(JNIEnv* env, jclass, jint offset, jint length) {
  if (g_state.load() != 1) return nullptr;
  int size = (int)dsnes_wram_size();
  if (offset < 0 || length <= 0 || offset >= size) return nullptr;
  int n = std::min(length, size - offset);
  jbyteArray arr = env->NewByteArray(n);
  std::lock_guard<std::mutex> lock(g_stageWramMutex);
  const unsigned char* from = g_stageWram.empty() ? dsnes_wram() : g_stageWram.data();
  env->SetByteArrayRegion(arr, 0, n, reinterpret_cast<const jbyte*>(from + offset));
  return arr;
}

// Plays a song of the game, which waits meanwhile; -1 stops it. False: not this game.
JNIEXPORT jboolean JNICALL
Java_com_sebappz_dsnes_EmuNative_nativePlaySong(JNIEnv*, jclass, jint song) {
  if (g_state.load() != 1 || g_stagePrefix.empty()) return JNI_FALSE;
  g_wantSong = song;
  return JNI_TRUE;
}

// [song playing or -1, preparation 0..100 or -1, 1 at the title]
JNIEXPORT jintArray JNICALL
Java_com_sebappz_dsnes_EmuNative_nativeStage(JNIEnv* env, jclass) {
  const jint v[3] = {g_stageSong, g_stageProgress, g_wantTitle ? 1 : 0};
  jintArray out = env->NewIntArray(3);
  env->SetIntArrayRegion(out, 0, 3, v);
  return out;
}

// The world seen so far, as 32-bit numbers: version of the picture, width, height, column and
// row of the character (-1: not known), whether inside a place, how many places entered follow
// (column and row, a byte each), and where one is walking to: TouchPlay::trip(), column and row. Then RGBA pixels, 8x8 a block, unless `version` is that one.
// Null before the first map. With `area`, the same for the place the player is in, with no
// places; null out in the world.
JNIEXPORT jbyteArray JNICALL
Java_com_sebappz_dsnes_EmuNative_nativeMap(JNIEnv* env, jclass, jint version, jboolean area) {
  if (g_state.load() != 1) return nullptr;
  if (area) g_areaAsked = true;
  std::lock_guard<std::mutex> lock(g_mapMutex);
  const std::vector<uint32_t>& picture = area ? g_areaPicture : g_mapPicture;
  if (picture.empty() || (area && !g_mapInfo[5] && g_mapInfo[0])) return nullptr;
  int32_t head[10];
  std::copy_n(area ? g_areaInfo : g_mapInfo, 6, head);
  const jsize places = area ? 0 : (jsize)g_mapPlaces.size();
  head[6] = places / 2;
  const bool here = (area != 0) == (g_mapInfo[5] != 0);
  for (int i = 0; i < 3; ++i) head[7 + i] = here ? g_tripInfo[i] : 0;
  const jsize pixels = version == head[0] ? 0 : (jsize)(picture.size() * sizeof(uint32_t));
  jbyteArray out = env->NewByteArray((jsize)sizeof(head) + places + pixels);
  if (!out) return nullptr;
  env->SetByteArrayRegion(out, 0, sizeof(head), reinterpret_cast<const jbyte*>(head));
  env->SetByteArrayRegion(out, sizeof(head), places, reinterpret_cast<const jbyte*>(g_mapPlaces.data()));
  env->SetByteArrayRegion(out, sizeof(head) + places, pixels, reinterpret_cast<const jbyte*>(picture.data()));
  return out;
}

// Walks to a block of the map: of the place the player is in with `area`, or of the world.
JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmuNative_nativeTravel(JNIEnv*, jclass, jboolean area, jint x, jint y) {
  std::lock_guard<std::mutex> lock(g_touchMutex);
  g_travelAsk[0] = area ? 1 : 0;
  g_travelAsk[1] = x;
  g_travelAsk[2] = y;
}

// The bag and the battle of a moment ago (see rudra_battle.cpp); empty with no party. Asking keeps it coming.
JNIEXPORT jstring JNICALL
Java_com_sebappz_dsnes_EmuNative_nativeBattle(JNIEnv* env, jclass) {
  if (g_state.load() != 1) return env->NewStringUTF("");
  g_panelAsked = true;
  std::lock_guard<std::mutex> lock(g_mapMutex);
  return env->NewStringUTF(g_battle.c_str());
}

// The notebook (journal.h), as lines of fields split by tabs. First the version; the rest only
// when it is not `version`:
//   "w", 1 inside or 0 in the world, place, part of it   where the player is, if known
//   "p", column, row, 1 if entered, name      a place in what has been seen of the world
//   "d", column, row, 1 to the world, name    a door gone through in this scene
//   "t", place, part of it, text              what was said, from old to new ($1F: new line)
//   "m", name, element, power, cost, on everyone, what it does   a mantra of any of the stories
//   "h", word                                 a mantra heard of and not written
//   "b", kind, element, type, 1 if there is a drawing, name, place, part of it   an enemy met, and where first
//   and those of recap()
JNIEXPORT jstring JNICALL
Java_com_sebappz_dsnes_EmuNative_nativeJournal(JNIEnv* env, jclass, jint version) {
  if (g_state.load() != 1) return env->NewStringUTF("");
  std::lock_guard<std::mutex> lock(g_mapMutex);
  std::string out = std::to_string(g_journalVersion) + '\n';
  if (version != g_journalVersion) out += g_journalText;
  return env->NewStringUTF(out.c_str());
}

// Presses for the player in a battle: goes to a row and page of the phase it is in and accepts,
// or goes back with phase 0 (see battle_hands.h).
JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmuNative_nativeHand(JNIEnv*, jclass, jint phase, jint row, jint page) {
  const int ask[4] = {phase ? 1 : 2, phase, row, page};
  std::lock_guard<std::mutex> lock(g_handMutex);
  std::copy(ask, ask + 4, g_handAsk);
}

// Uses a thing of the bag on a character (use_item.h). It takes about a second: not from the
// main thread. False when it cannot be used now.
JNIEXPORT jboolean JNICALL
Java_com_sebappz_dsnes_EmuNative_nativeUseItem(JNIEnv*, jclass, jint id, jint slot) {
  static std::mutex one;
  std::lock_guard<std::mutex> lock(one);
  g_useWhat[0] = id;
  g_useWhat[1] = slot;
  return requestState(StateOp::Use, std::string()) ? JNI_TRUE : JNI_FALSE;
}

// Wears a thing (0 to take off) or casts a mantra, from the menu (menu_hands.h). About a second: not from the main thread.
JNIEXPORT jboolean JNICALL
Java_com_sebappz_dsnes_EmuNative_nativeMenu(JNIEnv*, jclass, jboolean wear, jint a, jint b, jint c) {
  static std::mutex one;
  std::lock_guard<std::mutex> lock(one);
  {
    std::lock_guard<std::mutex> state(g_stateMutex);
    g_useWhat[0] = a, g_useWhat[1] = b, g_useWhat[2] = c;
  }
  return requestState(wear ? StateOp::Wear : StateOp::Cast, std::string()) ? JNI_TRUE : JNI_FALSE;
}

// Whether to ask now about the mantras of the other stories: the panel does, and it may be out of sight.
JNIEXPORT jboolean JNICALL
Java_com_sebappz_dsnes_EmuNative_nativeAsks(JNIEnv*, jclass) { return g_askMantras ? JNI_TRUE : JNI_FALSE; }

// Moves a mantra, by its place from 0 (moveWord). Not from the main thread either.
JNIEXPORT jboolean JNICALL
Java_com_sebappz_dsnes_EmuNative_nativeMoveMantra(JNIEnv*, jclass, jint n, jint how) {
  static std::mutex one;
  std::lock_guard<std::mutex> lock(one);
  {
    std::lock_guard<std::mutex> state(g_stateMutex);
    g_useWhat[0] = n, g_useWhat[1] = how;
  }
  return requestState(StateOp::Erase, std::string()) ? JNI_TRUE : JNI_FALSE;
}

// Writes a mantra (write_mantra.h, with what the answer means). About a second too: not from the main thread.
JNIEXPORT jint JNICALL
Java_com_sebappz_dsnes_EmuNative_nativeWriteMantra(JNIEnv* env, jclass, jstring word) {
  static std::mutex one;
  std::lock_guard<std::mutex> lock(one);
  const char* text = word ? env->GetStringUTFChars(word, nullptr) : nullptr;
  if (!text) return (jint)rudra::Written::kBadWord;
  const std::string asked = text;
  env->ReleaseStringUTFChars(word, text);
  {
    std::lock_guard<std::mutex> state(g_stateMutex);
    g_written = rudra::Written::kNotNow;
  }
  if (requestState(StateOp::Write, asked)) return (jint)rudra::Written::kDone;
  std::lock_guard<std::mutex> state(g_stateMutex);
  return (jint)(g_written == rudra::Written::kDone ? rudra::Written::kNotNow : g_written);
}

// A drawing of someone in the battle, by its number, or of an enemy met, by -1 less its kind (fighter_art.h), or of a person, by -1000 less who (cast.h): width and height, 2 bytes each, and RGBA. Null if none.
JNIEXPORT jbyteArray JNICALL
Java_com_sebappz_dsnes_EmuNative_nativeFighterArt(JNIEnv* env, jclass, jint number) {
  std::lock_guard<std::mutex> lock(g_mapMutex);
  const rudra::FighterArt* art = nullptr;
  if (const auto met = g_bestiary.all().find(-1 - number); met != g_bestiary.all().end()) art = &met->second.art;
  for (const Drawn& d : g_drawn) if (number && d.number == number) art = &d.art;
  rudra::FighterArt person;
  if (number <= -1000) person = rudra::personArt(dsnes_rom_mut(), dsnes_rom_size(), -1000 - number), art = &person;
  if (!art || !art->w) return nullptr;
  const uint8_t head[4] = {(uint8_t)art->w, (uint8_t)(art->w >> 8), (uint8_t)art->h, (uint8_t)(art->h >> 8)};
  jbyteArray out = env->NewByteArray((jsize)(4 + art->rgba.size()));
  if (!out) return nullptr;
  env->SetByteArrayRegion(out, 0, 4, reinterpret_cast<const jbyte*>(head));
  env->SetByteArrayRegion(out, 4, (jsize)art->rgba.size(), reinterpret_cast<const jbyte*>(art->rgba.data()));
  return out;
}

}  // extern "C"
