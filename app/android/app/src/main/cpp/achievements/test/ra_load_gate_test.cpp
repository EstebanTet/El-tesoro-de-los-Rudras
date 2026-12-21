/* Host test of RaLoadGate: a failed first attempt must not lock the achievements out for the rest
   of the game, and a stale answer must not open the gate twice. */
#include <cstdio>

#include "../ra_load_gate.h"

using dsnes_ra::RaLoadGate;

namespace {

int g_failures = 0;

void check(bool condition, const char* what) {
  std::printf("%s  %s\n", condition ? "ok  " : "FAIL", what);
  if (!condition) ++g_failures;
}

}  // namespace

int main() {
  {
    RaLoadGate gate;
    check(!gate.begin(), "nothing starts before a game is wanted");
    gate.request("a.sfc");
    auto first = gate.begin();
    check(first && first->path == "a.sfc", "the wanted game starts");
    check(!gate.begin(), "it starts only once");
  }
  {
    RaLoadGate gate;
    gate.request("a.sfc");
    auto first = gate.begin();
    gate.loginWasMissing(first->generation);
    auto second = gate.begin();
    check(second && second->path == "a.sfc", "a load that ended for lack of a login starts again");
    check(!gate.begin(), "and again only once");
  }
  {
    RaLoadGate gate;
    gate.request("a.sfc");
    auto old = gate.begin();
    gate.request("b.sfc");
    auto current = gate.begin();
    gate.loginWasMissing(old->generation);
    check(!gate.begin(), "the answer of a replaced attempt does not open the gate");
    gate.loginWasMissing(current->generation);
    auto again = gate.begin();
    check(again && again->path == "b.sfc", "the answer of the current attempt does");
  }
  {
    RaLoadGate gate;
    gate.request("a.sfc");
    auto old = gate.begin();
    gate.restart();
    auto afterSignOut = gate.begin();
    check(afterSignOut && afterSignOut->path == "a.sfc", "a sign-out lets the same game load at the next login");
    gate.loginWasMissing(old->generation);
    check(!gate.begin(), "the aborted answer of the attempt before the sign-out is ignored");
  }
  {
    RaLoadGate gate;
    gate.request("a.sfc");
    auto old = gate.begin();
    gate.release();
    gate.loginWasMissing(old->generation);
    check(!gate.begin(), "a released game never starts");
  }
  std::printf(g_failures ? "%d failure(s)\n" : "all passed\n", g_failures);
  return g_failures ? 1 : 0;
}
