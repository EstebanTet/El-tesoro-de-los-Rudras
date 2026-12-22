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
#include <jni.h>

#include <algorithm>
#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstdarg>
#include <cstdio>
#include <cstring>
#include <map>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#include "achievements/ra_session.h"
#include "play_tools.h"
#include "map_store.h"
#include "rudra_stage.h"
#include "target-libretro/libretro.h"
#ifdef DSNES_SHADERS
#include "shaders/shader_output.h"
#endif

extern "C" const unsigned char* dsnes_wram();
extern "C" void dsnes_clean_top(int lines, int hideBg, int bgModes, int objPalette,
                                int objNameselect, const uint64_t* objTiles, int mathOffModes);
extern "C" unsigned dsnes_wram_size();
extern "C" const unsigned char* dsnes_iram();
extern "C" unsigned dsnes_iram_size();
extern "C" unsigned char* dsnes_wram_mut();
extern "C" const unsigned char* dsnes_cart_ram();
extern "C" unsigned dsnes_cart_ram_size();
extern "C" bool dsnes_read_bg_tiles(int bg, int bpp, int cols, int rows, const int* entries,
                                    uint32_t* out);

#define LOG_TAG "DSnesEmu"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

namespace {

std::string g_saveDir;
std::string g_systemDir;
std::map<std::string, std::string> g_variables;  // core option defaults
// Widescreen (bsnes-hd only, prototype): Mode 7 lines drawn 16:9. Set by
// nativeStart for the game about to load.
bool g_widescreen = false;
// Extra base columns on each side of the 256 in the core's frames (0 without
// widescreen), so frame reads stay in 256-wide SNES coordinates.
std::atomic<int> g_wsExtra{0};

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
// Top-screen crop in base lines (of 224): only lines [g_cropY, g_cropY +
// g_cropH) are shown, e.g. the race view of a split-screen game whose other
// half DSnes draws on the bottom screen. 0 = whole picture.
std::atomic<int> g_cropY{0}, g_cropH{0};
// HUD hidden in the cropped lines (see top_clean.cpp); set with the crop.
std::atomic<bool> g_cleanOn{false};
std::atomic<int> g_cleanMathOff{0};
std::atomic<int> g_cleanBg{0}, g_cleanObjPalette{-1}, g_cleanObjName{0};
// BG modes the hidden layer applies on (bit n = mode n), and the last line
// redrawn (0 = every shown line).
std::atomic<int> g_cleanModes{1}, g_cleanLines{0};
// Sprite tiles hidden in the cropped lines (nameselect * 256 + character).
std::atomic<uint64_t> g_cleanObjTiles[8];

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

void applyCheats() {
  std::lock_guard<std::mutex> lock(g_cheatMutex);
  if (!g_cheats.empty()) dsnes_play::applyCheats(g_cheats, dsnes_wram_mut(), dsnes_wram_size());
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
std::atomic<int> g_stageSong{-1};      // song playing now, -1 none
std::atomic<int> g_stageProgress{-1};  // 0..100 while preparing, -1 otherwise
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
extern "C" void dsnes_map_draw(const uint8_t* seen, uint32_t* out, uint32_t sea);
extern "C" void dsnes_rudra_battle(std::string& out);

constexpr int kWorldMaps = 10, kWorldSize = 96;
constexpr uint32_t kSea = 0xff9a8668;  // RGBA from the low byte: a greyish blue

std::string g_mapPath;       // empty: another game, no map and no battle
rudra::MapStore g_maps;      // emulation thread only
int g_mapWait = 0;           // emulation thread only
int g_worldAt[2] = {-1, -1};          // where the player is or left the world; emulation thread
std::atomic<bool> g_worldLost{false};  // a state was loaded: nobody knows
std::atomic<bool> g_panelAsked{false};  // the bottom screen is looking
std::mutex g_mapMutex;
std::vector<uint32_t> g_mapPicture;   // RGBA, 8x8 pixels a block, transparent where not seen
std::vector<uint8_t> g_mapPlaces;
int g_mapInfo[6] = {0, 0, 0, -1, -1, 0};  // version, width, height, column, row, inside a place
std::string g_battle;

// After a frame of the game: notes what it shows of the world, a few times a second.
void followGame() {
  if (g_mapPath.empty() || --g_mapWait > 0) return;
  g_mapWait = 10;
  if (g_worldLost.exchange(false)) g_worldAt[0] = g_worldAt[1] = -1;
  if (g_panelAsked.exchange(false)) {
    std::string battle;
    dsnes_rudra_battle(battle);
    std::lock_guard<std::mutex> lock(g_mapMutex);
    g_battle.swap(battle);
  }
  int at[8];
  const uint8_t* grid = nullptr;
  if (!dsnes_map_where(at, &grid)) return;  // a battle, a menu
  const int number = dsnes_map_number();
  static bool inside = false;
  if (number >= kWorldMaps || at[0] != kWorldSize || at[1] != kWorldSize) {
    if (!inside && g_worldAt[0] >= 0) g_maps.enter(g_worldAt[0], g_worldAt[1]);
    inside = true;
    std::lock_guard<std::mutex> lock(g_mapMutex);
    if (const auto* map = g_maps.map()) g_mapPlaces = rudra::MapStore::places(*map);
    g_mapInfo[3] = g_worldAt[0];
    g_mapInfo[4] = g_worldAt[1];
    g_mapInfo[5] = 1;
    return;
  }
  inside = false;
  g_worldAt[0] = at[2];
  g_worldAt[1] = at[3];
  const auto& map = g_maps.look(at[0], at[1], grid, at[4], at[5], at[6], at[7]);
  // Drawing takes some milliseconds: only when there is something new to show.
  static std::vector<uint8_t> drawn;
  static int drawnNumber = -1;
  std::vector<uint8_t> shown = rudra::MapStore::shown(map);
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
    retro_run();
    g_skipOutput = false;
  };
  host.wram = [] { return dsnes_wram_mut(); };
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
  g_stage->setCache(g_stagePrefix);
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

enum class StateOp { None, Save, Load, Reset };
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

bool saveState(const std::string& path) {
  size_t size = retro_serialize_size();
  if (size == 0) return false;
  std::vector<uint8_t> buf(size);
  if (!retro_serialize(buf.data(), size)) return false;
  std::string tmp = path + ".tmp";
  FILE* f = std::fopen(tmp.c_str(), "wb");
  if (!f) return false;
  bool ok = std::fwrite(buf.data(), 1, size, f) == size;
  ok = std::fclose(f) == 0 && ok;
  if (!ok || std::rename(tmp.c_str(), path.c_str()) != 0) {
    std::remove(tmp.c_str());
    return false;
  }
  saveAchievementProgress(path);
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
  loadAchievementProgress(path);
  return true;
}

// WRAM writes from the bottom screen (e.g. using an item), queued and applied
// between frames on the emulation thread so the game never sees half a write.
struct WramPatch {
  int offset;
  std::vector<uint8_t> bytes;
};
std::mutex g_writeMutex;
std::vector<WramPatch> g_writes;

void serviceWrites() {
  std::vector<WramPatch> pending;
  {
    std::lock_guard<std::mutex> lock(g_writeMutex);
    if (g_writes.empty()) return;
    pending.swap(g_writes);
  }
  unsigned char* wram = dsnes_wram_mut();
  int size = (int)dsnes_wram_size();
  for (const auto& p : pending) {
    if (p.offset < 0 || p.offset + (int)p.bytes.size() > size) continue;
    std::memcpy(wram + p.offset, p.bytes.data(), p.bytes.size());
  }
  LOGI("applied %d WRAM write(s)", (int)pending.size());
}

// Runs a pending save / load request. Emulation thread only.
void serviceStateRequest() {
  std::lock_guard<std::mutex> lock(g_stateMutex);
  if (g_stateOp == StateOp::None) return;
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

// Asks the emulation thread to save or load, and waits (at most 5 s).
bool requestState(StateOp op, std::string path) {
  std::unique_lock<std::mutex> lock(g_stateMutex);
  if (g_state.load() != 1 || g_stateOp != StateOp::None) return false;
  g_stateOp = op;
  g_statePath = std::move(path);
  g_stateOk = false;
  bool done = g_stateCv.wait_for(lock, std::chrono::seconds(5),
                                 [] { return g_stateOp == StateOp::None; });
  if (!done) {
    g_stateOp = StateOp::None;
    return false;
  }
  return g_stateOk;
}

// ---- audio ----

constexpr int kSampleRate = 48000;           // bsnes libretro SAMPLERATE
constexpr uint32_t kRingFrames = 8192;       // power of two
constexpr uint32_t kTargetFrames = 2400;     // ~50 ms queued: run ahead no more
int16_t g_ring[kRingFrames * 2];
std::atomic<uint32_t> g_ringRead{0}, g_ringWrite{0};
AAudioStream* g_stream = nullptr;
std::atomic<bool> g_audioOk{false};
std::atomic<int> g_underruns{0};

void dropQueuedSound() { g_ringRead.store(g_ringWrite.load()); }

uint32_t ringFill() {
  return g_ringWrite.load(std::memory_order_acquire) - g_ringRead.load(std::memory_order_acquire);
}

aaudio_data_callback_result_t audioCallback(AAudioStream*, void*, void* audioData, int32_t numFrames) {
  auto* out = static_cast<int16_t*>(audioData);
  uint32_t r = g_ringRead.load(std::memory_order_relaxed);
  uint32_t avail = g_ringWrite.load(std::memory_order_acquire) - r;
  uint32_t n = std::min<uint32_t>(avail, (uint32_t)numFrames);
  for (uint32_t i = 0; i < n; ++i) {
    uint32_t idx = ((r + i) & (kRingFrames - 1)) * 2;
    out[i * 2] = g_ring[idx];
    out[i * 2 + 1] = g_ring[idx + 1];
  }
  if (n < (uint32_t)numFrames) {
    std::memset(out + n * 2, 0, ((uint32_t)numFrames - n) * 2 * sizeof(int16_t));
    if (g_running && !g_paused) g_underruns++;
  }
  g_ringRead.store(r + n, std::memory_order_release);
  return AAUDIO_CALLBACK_RESULT_CONTINUE;
}

void audioError(AAudioStream*, void*, aaudio_result_t error) {
  // Output device changed or vanished; fall back to clock pacing.
  LOGE("AAudio error %d", error);
  g_audioOk = false;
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
  g_ringRead = 0;
  g_ringWrite = 0;
  if (AAudioStream_requestStart(g_stream) == AAUDIO_OK) g_audioOk = true;
}

void closeAudio() {
  g_audioOk = false;
  if (g_stream) {
    AAudioStream_requestStop(g_stream);
    AAudioStream_close(g_stream);
    g_stream = nullptr;
  }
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
      // bsnes-hd defaults to HD Mode 7 at 2x with widescreen. Keep the
      // original picture (base resolution, no widescreen) unless the game
      // asks for widescreen: then 1x, so frames stay 224 lines high and only
      // grow wider, 16:9 with the SNES's 8:7 pixels.
      g_variables["bsnes_mode7_scale"] = g_widescreen ? "1x" : "disable";
      g_variables["bsnes_mode7_widescreen"] = g_widescreen ? "16:9" : "none";
      // "Mode 7": only scenes with Mode 7 lines are widescreen (SMK's races,
      // not its menus); see dsnes_mode7_scene.
      g_variables["bsnes_mode7_wsMode"] = "Mode 7";
      if (g_widescreen) {
        // SMK: the sky is mode 0 with its HUD (time) on BG2, which stays 4:3.
        g_variables["bsnes_mode7_wsbg2"] = "off";
        // No perspective correction: it reads the Mode 7 line groups, which
        // dsnes_mode7_scene fakes (see videoRefresh).
        g_variables["bsnes_mode7_perspective"] = "off";
      }
      g_variables["bsnes_video_aspectcorrection"] = "ON";
      // bsnes-hd's "off" crops 12 lines (216 left, from line 12); "ON" keeps
      // bsnes's 224 lines from line 8, the coordinates of every profile's
      // crop and picture regions.
      g_variables["bsnes_ppu_show_overscan"] = "ON";
      // No HD smoothing of each line's colors with its neighbours (bsnes has
      // none): it bleeds SMK's red edge lines into the race view.
      g_variables["bsnes_mode7_bgGrad"] = "0";
      g_variables["bsnes_mode7_windRad"] = "0";
      // "Ignore window" (default "outside") is a widescreen hack. With HD Mode 7
      // disabled its column is multiplied by a scale of 0, so every line takes
      // the window state of its first pixel: games that mask the screen edges
      // (SMRPG's maps) are all black.
      if (!g_widescreen) g_variables["bsnes_mode7_igwin"] = "none";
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

// Last frame as RGBA (memory order), for the bottom screen's screen regions
// (EmuNative.nativeReadFrame). Written on the emulation thread.
std::mutex g_frameMutex;
std::vector<uint32_t> g_frame;
int g_frameBufW = 0, g_frameBufH = 0;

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

extern "C" void dsnes_mode7_edges(bool patch);  // top_clean.cpp
extern "C" void dsnes_mode7_scene();  // top_clean.cpp

extern "C" bool dsnes_wide_map(int side, uint32_t* left, uint32_t* right);  // wide_map.cpp

// One XRGB8888 pixel of the core as RGBA (memory order).
inline uint32_t toPicture(uint32_t p) {
  return 0xff000000u | ((p & 0xff) << 16) | (p & 0xff00) | ((p >> 16) & 0xff);
}

// Puts `picture` (width x height) in the middle of one that is `side` base pixels wider at
// each side. With `map`, the game's map goes on there.
unsigned widen(std::vector<uint32_t>& picture, unsigned width, unsigned height, int side, bool map) {
  constexpr int kEdge = 8;  // dsnes_wide_map also gives the pixels the game covers
  static std::vector<uint32_t> middle, left, right;
  const unsigned scale = width / 256, pad = side * scale, total = width + 2 * pad;
  const unsigned strip = side + kEdge;
  if (map) {
    left.resize((size_t)strip * height);
    right.resize((size_t)strip * height);
    map = height == 224 && dsnes_wide_map(side, left.data(), right.data());
  }
  middle.swap(picture);
  picture.assign((size_t)total * height, 0xff000000u);
  for (unsigned y = 0; y < height; ++y) {
    uint32_t* row = picture.data() + (size_t)y * total;
    std::copy_n(middle.data() + (size_t)y * width, width, row + pad);
    if (!map) continue;
    for (unsigned x = 0; x < strip * scale; ++x) {
      row[x] = toPicture(left[(size_t)y * strip + x / scale]);
      row[total - strip * scale + x] = toPicture(right[(size_t)y * strip + x / scale]);
    }
  }
  return total;
}

// Room for the sides of a picture of this width: only plain or hires frames of the SNES.
int sideFor(unsigned width) { return width == 256 || width == 512 ? g_wideSide.load() : 0; }

void videoRefresh(const void* data, unsigned width, unsigned height, size_t pitch) {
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
  // Told once and with its final value: the layout reads it at any moment.
  const int side = g_cropH.load() > 0 ? 0 : sideFor(width);
  g_frameW = side ? 256 + 2 * side : (int)width;
  g_frameH = (int)height;
  // Widescreen frames are 256 + 2 * extra wide at 1x (never hires).
  g_wsExtra = g_widescreen && width > 256 && width < 512 ? (int)(width - 256) / 2 : 0;
  // Redraw the edges of Mode 7 areas without bsnes-hd's interpolation
  // artefacts (kept patched through the HUD redraw below, then restored).
  if (g_widescreen) {
    dsnes_mode7_scene();
    dsnes_mode7_edges(true);
  }

  // The whole game picture, HUD included, for the bottom screen's regions.
  {
    std::lock_guard<std::mutex> lock(g_frameMutex);
    g_frame.resize((size_t)width * height);
    g_frameBufW = (int)width;
    g_frameBufH = (int)height;
    for (unsigned y = 0; y < height; ++y) {
      convertRow(static_cast<const uint8_t*>(data) + y * pitch, g_frame.data() + (size_t)y * width, width);
    }
  }

  // Crop lines are base (224-line) units; interlaced frames have twice as many.
  unsigned scale = height >= 400 ? 2 : 1;
  unsigned top = 0, rows = height;
  int cy = g_cropY.load(), ch = g_cropH.load();
  if (ch > 0 && (unsigned)(cy + ch) * scale <= height) {
    top = (unsigned)cy * scale;
    rows = (unsigned)ch * scale;
    // Advanced view: redraw the shown lines without the game's HUD (it is on
    // the bottom screen). This rewrites the core's picture behind data.
    if (g_cleanOn.load()) {
      int last = g_cleanLines.load();
      if (last <= 0 || last > cy + ch) last = cy + ch;
      uint64_t tiles[8];
      bool anyTile = false;
      for (int i = 0; i < 8; ++i) anyTile |= (tiles[i] = g_cleanObjTiles[i].load()) != 0;
      dsnes_clean_top(last, g_cleanBg.load(), g_cleanModes.load(), g_cleanObjPalette.load(),
                      g_cleanObjName.load(), anyTile ? tiles : nullptr, g_cleanMathOff.load());
    }
  }

  if (g_widescreen) dsnes_mode7_edges(false);

  std::vector<uint32_t>& picture = g_presenter.buffer();
  picture.resize((size_t)width * rows);
  for (unsigned y = 0; y < rows; ++y) {
    convertRow(static_cast<const uint8_t*>(data) + (top + y) * pitch,
               picture.data() + (size_t)y * width, width);
  }
  if (side && rows == height) {
    width = widen(picture, width, rows, side, g_pixelFormat == RETRO_PIXEL_FORMAT_XRGB8888);
  }
#ifdef DSNES_SHADERS
  {
    std::lock_guard<std::mutex> lock(g_windowMutex);
    if (dsnes_shader::ownsWindow()) {  // a shader draws the top screen (cpp/shaders/)
      dsnes_shader::submit(picture.data(), width, rows, width);
      return;
    }
  }
#endif
  g_presenter.submit(width, rows);
}

void showPicture(const rudra::Picture& p) {
  if (p.rgba.empty()) return;
  std::vector<uint32_t>& picture = g_presenter.buffer();
  picture = p.rgba;
  unsigned width = p.width;
  const int side = sideFor(width);
  g_frameW = side ? 256 + 2 * side : (int)width;
  g_frameH = (int)p.height;
  if (side) width = widen(picture, width, p.height, side, false);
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
  if (!g_audioOk || g_skipOutput || g_mute) return frames;
  uint32_t w = g_ringWrite.load(std::memory_order_relaxed);
  uint32_t space = kRingFrames - ringFill();
  uint32_t n = std::min<uint32_t>(space, (uint32_t)frames);  // drop on overflow
  // Fast-forward: the game's sound speeds up with it, so it can be made
  // quieter or silent. Silence is still written, it paces the frames.
  int vol = g_speed > 1 ? g_fastVolume.load(std::memory_order_relaxed) : 100;
  for (uint32_t i = 0; i < n; ++i) {
    uint32_t idx = ((w + i) & (kRingFrames - 1)) * 2;
    if (vol >= 100) {
      g_ring[idx] = data[i * 2];
      g_ring[idx + 1] = data[i * 2 + 1];
    } else {
      g_ring[idx] = (int16_t)(data[i * 2] * vol / 100);
      g_ring[idx + 1] = (int16_t)(data[i * 2 + 1] * vol / 100);
    }
  }
  g_ringWrite.store(w + n, std::memory_order_release);
  return frames;
}
void inputPoll() {}

int16_t inputState(unsigned port, unsigned device, unsigned, unsigned id) {
  if (port != 0) return 0;
  const uint32_t b = g_stageInput ? g_stageButtons : g_buttons.load(std::memory_order_relaxed);
  if (device == RETRO_DEVICE_JOYPAD) {
    if (id == RETRO_DEVICE_ID_JOYPAD_MASK) return (int16_t)(b & 0xffff);
    return id < 16 && (b & (1u << id)) ? 1 : 0;
  }
  return 0;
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
  openAudio();
  g_underruns = 0;
  g_state = 1;
  bool wasPaused = false;
  bool wasRewinding = false;
  g_history.clear();
  g_historyWait = 0;
  if (!g_stagePrefix.empty()) makeStage();
  int titleWait = 0;
  g_maps.open(g_mapPath);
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
    serviceWrites();
    if (g_paused) {
      if (!wasPaused && g_stream) AAudioStream_requestPause(g_stream);
      wasPaused = true;
      dsnes_ra::RaSession::idle();
      std::this_thread::sleep_for(std::chrono::milliseconds(16));
      next = clock::now();
      continue;
    }
    if (wasPaused) {
      wasPaused = false;
      if (g_stream && g_audioOk) {
        g_ringRead.store(g_ringWrite.load());  // drop stale sound
        AAudioStream_requestStart(g_stream);
      }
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
      // Fast-forward x2 / x3: extra frames whose picture and sound are
      // dropped, so the audio clock still paces one shown frame.
      for (int extra = g_speed - 1; extra > 0; --extra) {
        applyCheats();
        g_skipOutput = true;
        retro_run();
        g_skipOutput = false;
        dsnes_ra::RaSession::afterFrame();  // a real frame: see RaSession::afterFrame
        recordHistory();
        ++frames;
      }
      applyCheats();
      retro_run();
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
    }

    if (g_audioOk && !rewinding) {
      // Audio pacing: the sound card's clock decides the speed.
      while (g_running && !g_paused && g_audioOk && ringFill() > kTargetFrames)
        std::this_thread::sleep_for(std::chrono::microseconds(500));
      next = clock::now();
    } else {
      next += frameTime;
      if (next < now - frameTime * 4) next = now;  // too far behind: resync
      std::this_thread::sleep_until(next);
    }
  }

  g_maps.save();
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
                                                    jstring saveDir, jstring systemDir,
                                                    jboolean widescreen) {
  if (g_running || g_thread.joinable()) return JNI_FALSE;
  g_cropY = 0;
  g_cropH = 0;
  g_cleanOn = false;
  auto str = [env](jstring s) {
    const char* c = env->GetStringUTFChars(s, nullptr);
    std::string out(c);
    env->ReleaseStringUTFChars(s, c);
    return out;
  };
  g_saveDir = str(saveDir);
  g_systemDir = str(systemDir);
  g_variables.clear();
  g_widescreen = widescreen == JNI_TRUE;
  g_wsExtra = 0;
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
  g_thread = std::thread(emuThread, str(rom));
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
}

// Maps in 16:9 (Rudra no Hihou). Any time.
JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeSetWideMaps(JNIEnv*, jclass, jboolean on) {
  g_wideSide = on ? kWideSide : 0;
}

JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeSetStage(JNIEnv* env, jclass, jstring prefix,
                                                       jboolean title) {
  if (g_running) return;
  const char* c = env->GetStringUTFChars(prefix, nullptr);
  g_stagePrefix = c;
  env->ReleaseStringUTFChars(prefix, c);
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

// [codes]: offset from $7E0000 and byte value, in pairs. Replaces the list.
JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmulatorActivity_nativeSetCheats(JNIEnv* env, jclass, jintArray codes) {
  std::vector<jint> raw((size_t)env->GetArrayLength(codes));
  env->GetIntArrayRegion(codes, 0, (jsize)raw.size(), raw.data());
  std::vector<dsnes_play::Cheat> cheats;
  for (size_t i = 0; i + 1 < raw.size(); i += 2) {
    cheats.push_back({(uint32_t)raw[i], (uint8_t)raw[i + 1]});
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
                 g_audioOk ? 1.f : 0.f, (float)g_underruns.load()};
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
// writes it concurrently; a torn multi-byte value is possible, as with
// RetroArch's network reads.
// Sets the top-screen crop (base lines; h = 0 shows the whole picture) and
// which HUD parts to hide in it (see top_clean.cpp).
JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_EmuNative_nativeSetCrop(JNIEnv* env, jclass, jint y, jint h, jboolean clean,
                                              jint hideBg, jint bgModes, jint cleanLines,
                                              jint objPalette, jint objNameselect,
                                              jintArray objTiles, jint mathOffModes) {
  g_cleanOn = false;
  uint64_t tiles[8] = {};
  if (objTiles) {
    jsize n = env->GetArrayLength(objTiles);
    std::vector<jint> v(n);
    env->GetIntArrayRegion(objTiles, 0, n, v.data());
    for (jint t : v) {
      if (t >= 0 && t < 512) tiles[t >> 6] |= uint64_t(1) << (t & 63);
    }
  }
  for (int i = 0; i < 8; ++i) g_cleanObjTiles[i] = tiles[i];
  g_cleanBg = hideBg;
  g_cleanModes = bgModes;
  g_cleanLines = cleanLines;
  g_cleanObjPalette = objPalette;
  g_cleanObjName = objNameselect;
  g_cleanMathOff = mathOffModes;
  g_cropY = y < 0 ? 0 : y;
  g_cropH = h < 0 ? 0 : h;
  g_cleanOn = clean && h > 0;
}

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
// row of the character (-1: not known), whether inside a place, and how many places follow
// (column and row, a byte each). Then RGBA pixels, 8x8 a block, unless `version` is that one.
// Null before the first map.
JNIEXPORT jbyteArray JNICALL
Java_com_sebappz_dsnes_EmuNative_nativeMap(JNIEnv* env, jclass, jint version) {
  if (g_state.load() != 1) return nullptr;
  std::lock_guard<std::mutex> lock(g_mapMutex);
  if (g_mapPicture.empty()) return nullptr;
  int32_t head[7];
  std::copy(g_mapInfo, g_mapInfo + 6, head);
  head[6] = (int32_t)(g_mapPlaces.size() / 2);
  const jsize places = (jsize)g_mapPlaces.size();
  const jsize pixels = version == head[0] ? 0 : (jsize)(g_mapPicture.size() * sizeof(uint32_t));
  jbyteArray out = env->NewByteArray((jsize)sizeof(head) + places + pixels);
  if (!out) return nullptr;
  env->SetByteArrayRegion(out, 0, sizeof(head), reinterpret_cast<const jbyte*>(head));
  env->SetByteArrayRegion(out, sizeof(head), places, reinterpret_cast<const jbyte*>(g_mapPlaces.data()));
  env->SetByteArrayRegion(out, sizeof(head) + places, pixels, reinterpret_cast<const jbyte*>(g_mapPicture.data()));
  return out;
}

// The bag and the battle of a moment ago (see rudra_battle.cpp); empty with no party. Asking keeps it coming.
JNIEXPORT jstring JNICALL
Java_com_sebappz_dsnes_EmuNative_nativeBattle(JNIEnv* env, jclass) {
  if (g_state.load() != 1) return env->NewStringUTF("");
  g_panelAsked = true;
  std::lock_guard<std::mutex> lock(g_mapMutex);
  return env->NewStringUTF(g_battle.c_str());
}

// SA-1 I-RAM ($00:3000-37FF); null when the game has no SA-1.
JNIEXPORT jbyteArray JNICALL
Java_com_sebappz_dsnes_EmuNative_nativeReadIram(JNIEnv* env, jclass, jint offset, jint length) {
  if (g_state.load() != 1) return nullptr;
  const unsigned char* iram = dsnes_iram();
  int size = (int)dsnes_iram_size();
  if (!iram || offset < 0 || length <= 0 || offset >= size) return nullptr;
  int n = std::min(length, size - offset);
  jbyteArray arr = env->NewByteArray(n);
  env->SetByteArrayRegion(arr, 0, n, reinterpret_cast<const jbyte*>(iram + offset));
  return arr;
}

// Queues bytes to write at a WRAM offset; applied before the next frame.
// False when no game is running or the range is outside WRAM.
JNIEXPORT jboolean JNICALL
Java_com_sebappz_dsnes_EmuNative_nativeWriteWram(JNIEnv* env, jclass, jint offset, jbyteArray data) {
  if (g_state.load() != 1 || data == nullptr) return JNI_FALSE;
  int n = env->GetArrayLength(data);
  if (offset < 0 || n <= 0 || offset + n > (int)dsnes_wram_size()) return JNI_FALSE;
  WramPatch p{offset, std::vector<uint8_t>(n)};
  env->GetByteArrayRegion(data, 0, n, reinterpret_cast<jbyte*>(p.bytes.data()));
  std::lock_guard<std::mutex> lock(g_writeMutex);
  g_writes.push_back(std::move(p));
  return JNI_TRUE;
}

// Copies a rectangle of the last frame as RGBA bytes. x, y, w, h are in the
// SNES base resolution (256 wide, 224 or 239 high); hires (512) and
// interlaced (448/478) frames are sampled every other pixel / line.
JNIEXPORT jbyteArray JNICALL
Java_com_sebappz_dsnes_EmuNative_nativeReadFrame(JNIEnv* env, jclass, jint x, jint y, jint w, jint h) {
  if (g_state.load() != 1 || w <= 0 || h <= 0 || x < 0 || y < 0) return nullptr;
  std::lock_guard<std::mutex> lock(g_frameMutex);
  if (g_frame.empty()) return nullptr;
  int extra = g_wsExtra.load();
  int sx = extra == 0 && g_frameBufW >= 512 ? 2 : 1;
  int sy = g_frameBufH >= 448 ? 2 : 1;
  x += extra;  // 256-wide coordinates, centred in a widescreen frame
  int baseW = g_frameBufW / sx, baseH = g_frameBufH / sy;
  if (x + w > baseW || y + h > baseH) return nullptr;
  std::vector<uint32_t> out((size_t)w * h);
  for (int j = 0; j < h; ++j) {
    const uint32_t* row = g_frame.data() + (size_t)(y + j) * sy * g_frameBufW;
    for (int i = 0; i < w; ++i) out[(size_t)j * w + i] = row[(x + i) * sx];
  }
  jsize n = (jsize)(out.size() * sizeof(uint32_t));
  jbyteArray arr = env->NewByteArray(n);
  env->SetByteArrayRegion(arr, 0, n, reinterpret_cast<const jbyte*>(out.data()));
  return arr;
}

// Draws background tiles (tilemap words in entries, cols wide) from VRAM with
// the game's palette, as RGBA bytes cols*8 x rows*8 (see bg_tiles.cpp).
JNIEXPORT jbyteArray JNICALL
Java_com_sebappz_dsnes_EmuNative_nativeReadTiles(JNIEnv* env, jclass, jint bg, jint bpp, jint cols,
                                                 jintArray entries) {
  if (g_state.load() != 1 || cols <= 0) return nullptr;
  jsize n = env->GetArrayLength(entries);
  if (n <= 0 || n % cols != 0 || n > 256) return nullptr;
  std::vector<jint> e(n);
  env->GetIntArrayRegion(entries, 0, n, e.data());
  int rows = n / cols;
  std::vector<uint32_t> out((size_t)n * 64);
  if (!dsnes_read_bg_tiles(bg, bpp, cols, rows, e.data(), out.data())) return nullptr;
  jsize bytes = (jsize)(out.size() * sizeof(uint32_t));
  jbyteArray arr = env->NewByteArray(bytes);
  env->SetByteArrayRegion(arr, 0, bytes, reinterpret_cast<const jbyte*>(out.data()));
  return arr;
}

}  // extern "C"
