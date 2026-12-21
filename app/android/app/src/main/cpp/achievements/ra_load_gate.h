#pragma once

#include <cstdint>
#include <mutex>
#include <optional>
#include <string>

namespace dsnes_ra {

/* Decides when the game identification may start. It starts once per wanted game, after both the
   game and a login exist, and starts again when the attempt ended only because the login was
   missing. Every wish gets a generation, and an attempt's answer counts only for the generation
   it started with: the answer of an attempt that a newer game or a sign-out replaced (rc_client
   reports it as aborted) must not reopen the gate of the attempt that follows it. */
class RaLoadGate {
 public:
  struct Ticket {
    std::string path;
    uint64_t generation;
  };

  /* A new game is wanted. */
  void request(const std::string& path);

  /* The game is gone: nothing is wanted any more. */
  void release();

  /* The login went away (sign-out) but the game is still wanted: the next login loads it again. */
  void restart();

  /* Claims the identification; empty when no game is wanted or one attempt is already under way. */
  std::optional<Ticket> begin();

  /* The attempt of [generation] ended without a game because the login was missing: a later
     login may try again. Ignored when the attempt is not the current one. */
  void loginWasMissing(uint64_t generation);

 private:
  std::mutex mutex_;
  std::string path_;
  bool wanted_ = false;
  bool started_ = false;
  uint64_t generation_ = 0;
};

}  // namespace dsnes_ra
