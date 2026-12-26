/* The game's sound, through SDL. See compat/aaudio/AAudio.h. */
#include <aaudio/AAudio.h>

#include <mutex>

#include "sdl.h"

struct AAudioStreamBuilder {
  int32_t rate = 48000, channels = 2;
  AAudioStream_dataCallback data = nullptr;
  AAudioStream_errorCallback error = nullptr;
  void* user = nullptr;
};

struct AAudioStream : AAudioStreamBuilder {
  SDL_AudioDeviceID id = 0;
  int32_t burst = 0, size = 0;
};

namespace {

constexpr int kBurst = 512;  // about 11 ms
std::mutex g_openMutex;
AAudioStream* g_open = nullptr;

void SDLCALL fill(void* user, Uint8* out, int bytes) {
  auto* s = static_cast<AAudioStream*>(user);
  s->data(s, s->user, out, bytes / (int)(sizeof(int16_t) * (size_t)s->channels));
}

}  // namespace

bool startSdl(Uint32 part) {
  static std::mutex one;
  std::lock_guard<std::mutex> lock(one);
  if (SDL_WasInit(part)) return true;
  SDL_SetHint(SDL_HINT_NO_SIGNAL_HANDLERS, "1");
  SDL_SetHint(SDL_HINT_APP_NAME, "El Tesoro de los Rudras");
  SDL_SetHint(SDL_HINT_AUDIO_DEVICE_STREAM_ROLE, "game");
  // The window is Flutter's, not SDL's: to SDL the game is always in the background.
  SDL_SetHint(SDL_HINT_JOYSTICK_ALLOW_BACKGROUND_EVENTS, "1");
  if (SDL_InitSubSystem(part) == 0) return true;
  SDL_Log("SDL: %s", SDL_GetError());
  return false;
}

void soundRemoved(SDL_AudioDeviceID id) {
  std::lock_guard<std::mutex> lock(g_openMutex);
  if (g_open && g_open->id == id && g_open->error) g_open->error(g_open, g_open->user, AAUDIO_ERROR_DISCONNECTED);
}

aaudio_result_t AAudio_createStreamBuilder(AAudioStreamBuilder** b) {
  *b = new AAudioStreamBuilder;
  return AAUDIO_OK;
}
void AAudioStreamBuilder_setFormat(AAudioStreamBuilder*, int32_t) {}
void AAudioStreamBuilder_setChannelCount(AAudioStreamBuilder* b, int32_t n) { b->channels = n; }
void AAudioStreamBuilder_setSampleRate(AAudioStreamBuilder* b, int32_t rate) { b->rate = rate; }
void AAudioStreamBuilder_setPerformanceMode(AAudioStreamBuilder*, int32_t) {}
void AAudioStreamBuilder_setSharingMode(AAudioStreamBuilder*, int32_t) {}
void AAudioStreamBuilder_setDataCallback(AAudioStreamBuilder* b, AAudioStream_dataCallback f, void* user) {
  b->data = f;
  b->user = user;
}
void AAudioStreamBuilder_setErrorCallback(AAudioStreamBuilder* b, AAudioStream_errorCallback f, void* user) {
  b->error = f;
  b->user = user;
}

aaudio_result_t AAudioStreamBuilder_openStream(AAudioStreamBuilder* b, AAudioStream** out) {
  *out = nullptr;
  if (!startSdl(SDL_INIT_AUDIO)) return AAUDIO_ERROR_UNAVAILABLE;
  auto* s = new AAudioStream;
  static_cast<AAudioStreamBuilder&>(*s) = *b;
  SDL_AudioSpec want{}, have{};
  want.freq = b->rate;
  want.format = AUDIO_S16SYS;
  want.channels = (Uint8)b->channels;
  want.samples = kBurst;
  want.callback = fill;
  want.userdata = s;
  s->id = SDL_OpenAudioDevice(nullptr, 0, &want, &have, 0);  // it resamples by itself if it has to
  if (!s->id) {
    delete s;
    return AAUDIO_ERROR_UNAVAILABLE;
  }
  s->burst = have.samples;
  s->size = have.samples * 2;
  std::lock_guard<std::mutex> lock(g_openMutex);
  *out = g_open = s;
  return AAUDIO_OK;
}

aaudio_result_t AAudioStreamBuilder_delete(AAudioStreamBuilder* b) {
  delete b;
  return AAUDIO_OK;
}
const char* AAudio_convertResultToText(aaudio_result_t) { return SDL_GetError(); }

int32_t AAudioStream_getSampleRate(AAudioStream* s) { return s->rate; }
int32_t AAudioStream_getFramesPerBurst(AAudioStream* s) { return s->burst; }
int32_t AAudioStream_getBufferSizeInFrames(AAudioStream* s) { return s->size; }
int32_t AAudioStream_setBufferSizeInFrames(AAudioStream* s, int32_t) { return s->size; }
int32_t AAudioStream_getXRunCount(AAudioStream*) { return 0; }
aaudio_result_t AAudioStream_requestStart(AAudioStream* s) {
  SDL_PauseAudioDevice(s->id, 0);
  return AAUDIO_OK;
}
aaudio_result_t AAudioStream_requestStop(AAudioStream* s) {
  SDL_PauseAudioDevice(s->id, 1);
  return AAUDIO_OK;
}
aaudio_result_t AAudioStream_close(AAudioStream* s) {
  {
    std::lock_guard<std::mutex> lock(g_openMutex);
    if (g_open == s) g_open = nullptr;
  }
  SDL_CloseAudioDevice(s->id);
  delete s;
  return AAUDIO_OK;
}
