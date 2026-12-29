/* The functions of dsnes_emu.cpp that Kotlin calls on Android, for Dart to call by FFI
   (lib/desktop/native.dart). Whatever gives text or bytes back gives them to be freed with
   rudras_free. */
#include "api.h"

#include <jni.h>

#include <cstdlib>
#include <string>

#include "achievements/ra_bridge.h"
#include "rudras.h"
#include "shaders/shader_output.h"

// There are no achievements on Linux yet (ra_off.cpp).
void dsnes_ra::RaBridge::notifyLogin(bool, const std::string&, const std::string&, const std::string&) {}

#define GAME(name) Java_com_sebappz_dsnes_EmulatorActivity_native##name
#define PANEL(name) Java_com_sebappz_dsnes_EmuNative_native##name

extern "C" {

jboolean GAME(Start)(JNIEnv*, jclass, jstring, jstring, jstring);
void GAME(SetMapFile)(JNIEnv*, jclass, jstring);
void GAME(SetAutosavePrefix)(JNIEnv*, jclass, jstring);
void GAME(SetComforts)(JNIEnv*, jclass, jboolean, jboolean, jboolean, jboolean, jboolean, jint, jboolean, jboolean);
void GAME(SetWindowColors)(JNIEnv*, jclass, jint, jint);
void GAME(SetWideMaps)(JNIEnv*, jclass, jboolean);
void GAME(SetStage)(JNIEnv*, jclass, jstring, jstring, jboolean);
void GAME(PlayGame)(JNIEnv*, jclass);
void GAME(Stop)(JNIEnv*, jclass);
void GAME(Pause)(JNIEnv*, jclass, jboolean);
void GAME(SetSurface)(JNIEnv*, jclass, jobject);
void GAME(SetSpeed)(JNIEnv*, jclass, jint);
void GAME(SetRewind)(JNIEnv*, jclass, jboolean);
void GAME(SetCheats)(JNIEnv*, jclass, jintArray);
void GAME(SetFastForwardVolume)(JNIEnv*, jclass, jint);
void GAME(SetButtons)(JNIEnv*, jclass, jint);
void GAME(Hush)(JNIEnv*, jclass, jboolean);
jint GAME(Place)(JNIEnv*, jclass);
jboolean GAME(SaveState)(JNIEnv*, jclass, jstring);
jboolean GAME(LoadState)(JNIEnv*, jclass, jstring);
jboolean GAME(Reset)(JNIEnv*, jclass);
jfloatArray GAME(Stats)(JNIEnv*, jclass);

jint PANEL(State)(JNIEnv*, jclass);
jbyteArray PANEL(ReadWram)(JNIEnv*, jclass, jint, jint);
jboolean PANEL(PlaySong)(JNIEnv*, jclass, jint);
jintArray PANEL(Stage)(JNIEnv*, jclass);
jbyteArray PANEL(Map)(JNIEnv*, jclass, jint, jboolean);
void PANEL(Travel)(JNIEnv*, jclass, jboolean, jint, jint);
jstring PANEL(Battle)(JNIEnv*, jclass);
jstring PANEL(Journal)(JNIEnv*, jclass, jint);
void PANEL(Hand)(JNIEnv*, jclass, jint, jint, jint);
jboolean PANEL(UseItem)(JNIEnv*, jclass, jint, jint);
jboolean PANEL(Menu)(JNIEnv*, jclass, jboolean, jint, jint, jint);
jboolean PANEL(MoveMantra)(JNIEnv*, jclass, jint, jint);
jboolean PANEL(Asks)(JNIEnv*, jclass);
jint PANEL(WriteMantra)(JNIEnv*, jclass, jstring);
jbyteArray PANEL(FighterArt)(JNIEnv*, jclass, jint);

namespace {
uint8_t* bytesOut(jbyteArray from, int32_t* size) {
  *size = 0;
  if (!from) return nullptr;
  auto* out = static_cast<uint8_t*>(std::malloc(from->items.size() + 1));
  if (!out) return nullptr;
  std::memcpy(out, from->items.data(), from->items.size());
  *size = (int32_t)from->items.size();
  return out;
}
char* textOut(jstring from) { return strdup(from->text.c_str()); }
}  // namespace

RUDRAS_API void rudras_free(void* p) { std::free(p); }

RUDRAS_API int rudras_start(const char* rom, const char* saves, const char* system) {
  JNIEnv env;
  return GAME(Start)(&env, nullptr, env.NewStringUTF(rom), env.NewStringUTF(saves), env.NewStringUTF(system));
}
RUDRAS_API void rudras_stop() { GAME(Stop)(nullptr, nullptr); }
RUDRAS_API void rudras_pause(int on) { GAME(Pause)(nullptr, nullptr, on != 0); }
RUDRAS_API void rudras_set_map_file(const char* path) {
  JNIEnv env;
  GAME(SetMapFile)(&env, nullptr, env.NewStringUTF(path));
}
RUDRAS_API void rudras_set_autosave_prefix(const char* prefix) {
  JNIEnv env;
  GAME(SetAutosavePrefix)(&env, nullptr, env.NewStringUTF(prefix));
}
RUDRAS_API void rudras_set_stage(const char* prefix, const char* pictures, int title) {
  JNIEnv env;
  GAME(SetStage)(&env, nullptr, env.NewStringUTF(prefix), env.NewStringUTF(pictures), title != 0);
}
RUDRAS_API void rudras_set_comforts(int battle, int items, int saves, int run, int rudra, int text, int towns, int mantras) {
  GAME(SetComforts)(nullptr, nullptr, battle != 0, items != 0, saves != 0, run != 0, rudra != 0, text, towns != 0, mantras != 0);
}
RUDRAS_API void rudras_set_window_colors(int inside, int letters) { GAME(SetWindowColors)(nullptr, nullptr, inside, letters); }
RUDRAS_API void rudras_set_wide_maps(int on) { GAME(SetWideMaps)(nullptr, nullptr, on != 0); }
RUDRAS_API void rudras_play_game() { GAME(PlayGame)(nullptr, nullptr); }
RUDRAS_API void rudras_hush(int on) { GAME(Hush)(nullptr, nullptr, on != 0); }
RUDRAS_API void rudras_set_speed(int speed) { GAME(SetSpeed)(nullptr, nullptr, speed); }
RUDRAS_API void rudras_set_rewind(int on) { GAME(SetRewind)(nullptr, nullptr, on != 0); }
RUDRAS_API void rudras_set_fast_volume(int percent) { GAME(SetFastForwardVolume)(nullptr, nullptr, percent); }
RUDRAS_API void rudras_set_buttons(int mask) { GAME(SetButtons)(nullptr, nullptr, mask); }
RUDRAS_API int rudras_place() { return GAME(Place)(nullptr, nullptr); }
RUDRAS_API void rudras_set_cheats(const int32_t* codes, int32_t count) {
  JNIEnv env;
  jintArray all = env.NewIntArray(count);
  env.SetIntArrayRegion(all, 0, count, codes);
  GAME(SetCheats)(&env, nullptr, all);
}
RUDRAS_API int rudras_save_state(const char* path) {
  JNIEnv env;
  return GAME(SaveState)(&env, nullptr, env.NewStringUTF(path));
}
RUDRAS_API int rudras_load_state(const char* path) {
  JNIEnv env;
  return GAME(LoadState)(&env, nullptr, env.NewStringUTF(path));
}
RUDRAS_API int rudras_reset() { return GAME(Reset)(nullptr, nullptr); }
RUDRAS_API void rudras_stats(float out[7]) {
  JNIEnv env;
  std::memcpy(out, GAME(Stats)(&env, nullptr)->items.data(), 7 * sizeof(float));
}

RUDRAS_API int rudras_has_filters() { return dsnes_shader::available(); }
/// Path of a .slangp; "": none. Between one and none, call rudras_show after it.
RUDRAS_API void rudras_set_filter(const char* path) { dsnes_shader::setPreset(path); }

RUDRAS_API int rudras_state() { return PANEL(State)(nullptr, nullptr); }
RUDRAS_API uint8_t* rudras_read_wram(int offset, int length, int32_t* size) {
  JNIEnv env;
  return bytesOut(PANEL(ReadWram)(&env, nullptr, offset, length), size);
}
RUDRAS_API int rudras_play_song(int song) { return PANEL(PlaySong)(nullptr, nullptr, song); }
RUDRAS_API void rudras_stage(int32_t out[3]) {
  JNIEnv env;
  std::memcpy(out, PANEL(Stage)(&env, nullptr)->items.data(), 3 * sizeof(int32_t));
}
RUDRAS_API uint8_t* rudras_map(int version, int area, int32_t* size) {
  JNIEnv env;
  return bytesOut(PANEL(Map)(&env, nullptr, version, area != 0), size);
}
RUDRAS_API void rudras_travel(int area, int x, int y) { PANEL(Travel)(nullptr, nullptr, area != 0, x, y); }
RUDRAS_API char* rudras_battle() {
  JNIEnv env;
  return textOut(PANEL(Battle)(&env, nullptr));
}
RUDRAS_API char* rudras_journal(int version) {
  JNIEnv env;
  return textOut(PANEL(Journal)(&env, nullptr, version));
}
RUDRAS_API void rudras_hand(int phase, int row, int page) { PANEL(Hand)(nullptr, nullptr, phase, row, page); }
RUDRAS_API int rudras_use_item(int id, int slot) { return PANEL(UseItem)(nullptr, nullptr, id, slot); }
RUDRAS_API int rudras_menu(int wear, int a, int b, int c) { return PANEL(Menu)(nullptr, nullptr, wear != 0, a, b, c); }
RUDRAS_API int rudras_move_mantra(int n, int how) { return PANEL(MoveMantra)(nullptr, nullptr, n, how); }
RUDRAS_API int rudras_asks() { return PANEL(Asks)(nullptr, nullptr); }
RUDRAS_API int rudras_write_mantra(const char* word) {
  JNIEnv env;
  return PANEL(WriteMantra)(&env, nullptr, env.NewStringUTF(word));
}
RUDRAS_API uint8_t* rudras_fighter_art(int number, int32_t* size) {
  JNIEnv env;
  return bytesOut(PANEL(FighterArt)(&env, nullptr, number), size);
}

}  // extern "C"
