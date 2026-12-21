#pragma once

#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>

namespace dsnes_ra {

/* The achievements session (a wrapper around rc_client). Login and HTTP answers come from the
   JNI thread; loadGame, afterFrame, idle, reset, unloadGame and the progress calls belong to
   the emulation thread, right after retro_run, because the game memory is read there. */
class RaSession {
 public:
  static void login(const std::string& user, const std::string& password);
  static void loginWithToken(const std::string& user, const std::string& token);
  static void logout();
  static void httpResponse(int64_t requestId, int status, const uint8_t* body, size_t length);
  static void setEnabled(bool enabled);

  /* The "rcheevos/<version>" part of the User-Agent, which the server needs to recognise the
     client library; the app puts its own name and version in front of it. */
  static std::string userAgentClause();

  static void loadGame(const std::string& romPath);
  static void afterFrame();
  static void idle();
  static void reset();
  static void unloadGame();

  /* Empty when there is no game or nothing to save. */
  static std::vector<uint8_t> serializeProgress();
  static bool deserializeProgress(const uint8_t* data, size_t length);
};

}  // namespace dsnes_ra
