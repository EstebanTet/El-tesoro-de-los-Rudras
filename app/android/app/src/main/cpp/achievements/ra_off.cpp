/* Stand-in for ra_session.cpp when the module is off (-DDSNES_ACHIEVEMENTS=OFF): no rc_client,
   every call does nothing and a login answers with a server error. */
#include "ra_bridge.h"
#include "ra_session.h"

namespace dsnes_ra {

void RaSession::login(const std::string&, const std::string&) {
  RaBridge::notifyLogin(false, "", "", "ra_error_server");
}
void RaSession::loginWithToken(const std::string&, const std::string&) {
  RaBridge::notifyLogin(false, "", "", "ra_error_server");
}
void RaSession::logout() {}
void RaSession::httpResponse(int64_t, int, const uint8_t*, size_t) {}
void RaSession::setEnabled(bool) {}
std::string RaSession::userAgentClause() { return ""; }
void RaSession::loadGame(const std::string&) {}
void RaSession::afterFrame() {}
void RaSession::idle() {}
void RaSession::reset() {}
void RaSession::unloadGame() {}
std::vector<uint8_t> RaSession::serializeProgress() { return {}; }
bool RaSession::deserializeProgress(const uint8_t*, size_t) { return false; }

}  // namespace dsnes_ra
