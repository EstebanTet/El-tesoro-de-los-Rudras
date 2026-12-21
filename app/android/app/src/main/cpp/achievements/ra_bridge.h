#pragma once

#include <cstdint>
#include <string>

namespace dsnes_ra {

/* What the session needs from the Kotlin side (RaNative). Implemented in ra_jni.cpp; each call
   may come from any thread. */
class RaBridge {
 public:
  /* False when the request could not be handed to Kotlin; the caller then answers it as a
     network failure itself. Never logs the url or the body: they carry the token. */
  static bool sendHttp(int64_t requestId, const std::string& url, const std::string* postData,
                       const std::string* contentType);

  static void notifyLogin(bool ok, const std::string& user, const std::string& token,
                          const std::string& error);

  /* type: 1 unlock, 2 game identified, 3 error or warning, 4 token refused. */
  static void notifyEvent(int type, const std::string& title, const std::string& description,
                          int points, const std::string& badgeUrl);
};

}  // namespace dsnes_ra
