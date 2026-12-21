#include "ra_load_gate.h"

namespace dsnes_ra {

void RaLoadGate::request(const std::string& path) {
  std::lock_guard<std::mutex> lock(mutex_);
  path_ = path;
  wanted_ = true;
  started_ = false;
  ++generation_;
}

void RaLoadGate::release() {
  std::lock_guard<std::mutex> lock(mutex_);
  wanted_ = false;
  started_ = false;
  ++generation_;
}

void RaLoadGate::restart() {
  std::lock_guard<std::mutex> lock(mutex_);
  started_ = false;
  ++generation_;
}

std::optional<RaLoadGate::Ticket> RaLoadGate::begin() {
  std::lock_guard<std::mutex> lock(mutex_);
  if (!wanted_ || started_) return std::nullopt;
  started_ = true;
  return Ticket{path_, generation_};
}

void RaLoadGate::loginWasMissing(uint64_t generation) {
  std::lock_guard<std::mutex> lock(mutex_);
  if (wanted_ && generation == generation_) started_ = false;
}

}  // namespace dsnes_ra
