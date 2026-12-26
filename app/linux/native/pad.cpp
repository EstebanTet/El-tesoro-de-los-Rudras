/* The gamepads, all as one: whatever is held in any of them. */
#include <atomic>
#include <map>
#include <thread>

#include "rudras.h"
#include "sdl.h"

namespace {

constexpr int kTriggers = 21, kSticks = 23;
constexpr int kPressed = 12000, kReleased = 8000;  // of 32767: a stick at the limit does not tremble

std::atomic<void (*)(int32_t)> g_changed{nullptr};

uint32_t beyond(uint32_t bit, int value, uint32_t before) {
  return value > ((before & bit) ? kReleased : kPressed) ? bit : 0;
}

uint32_t held(SDL_GameController* pad, uint32_t before) {
  uint32_t bits = 0;
  for (int b = 0; b < SDL_CONTROLLER_BUTTON_MAX && b < kTriggers; ++b) {
    if (SDL_GameControllerGetButton(pad, (SDL_GameControllerButton)b)) bits |= 1u << b;
  }
  const auto axis = [pad](SDL_GameControllerAxis a) { return (int)SDL_GameControllerGetAxis(pad, a); };
  bits |= beyond(1u << kTriggers, axis(SDL_CONTROLLER_AXIS_TRIGGERLEFT), before);
  bits |= beyond(1u << (kTriggers + 1), axis(SDL_CONTROLLER_AXIS_TRIGGERRIGHT), before);
  int at = kSticks;
  for (const auto x : {SDL_CONTROLLER_AXIS_LEFTX, SDL_CONTROLLER_AXIS_RIGHTX}) {
    const int right = axis(x), down = axis((SDL_GameControllerAxis)(x + 1));
    for (const int value : {-down, down, -right, right}) bits |= beyond(1u << at++, value, before);
  }
  return bits;
}

void watch() {
  if (!startSdl(SDL_INIT_GAMECONTROLLER)) return;
  std::map<SDL_JoystickID, SDL_GameController*> pads;
  std::map<SDL_JoystickID, uint32_t> state;
  uint32_t last = 0;
  for (;;) {
    SDL_Event e;
    while (SDL_PollEvent(&e)) {
      if (e.type == SDL_CONTROLLERDEVICEADDED) {
        if (SDL_GameController* pad = SDL_GameControllerOpen(e.cdevice.which)) {
          const bool first = pads.empty();
          pads[SDL_JoystickInstanceID(SDL_GameControllerGetJoystick(pad))] = pad;
          if (first) g_changed.load()(-1);
        }
      } else if (e.type == SDL_CONTROLLERDEVICEREMOVED) {
        const auto gone = pads.find(e.cdevice.which);
        if (gone == pads.end()) continue;
        SDL_GameControllerClose(gone->second);
        state.erase(gone->first);
        pads.erase(gone);
        if (pads.empty()) g_changed.load()(-2);
      } else if (e.type == SDL_AUDIODEVICEREMOVED && !e.adevice.iscapture) {
        soundRemoved(e.adevice.which);
      }
    }
    uint32_t bits = 0;
    for (const auto& [id, pad] : pads) bits |= state[id] = held(pad, state[id]);
    if (bits != last) g_changed.load()((int32_t)(last = bits));
    SDL_Delay(4);
  }
}

}  // namespace

extern "C" void rudras_pad_start(void (*changed)(int32_t)) {
  if (g_changed.exchange(changed)) return;  // it was already looking
  std::thread(watch).detach();
}
