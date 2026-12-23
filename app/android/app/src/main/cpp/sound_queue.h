// The game's sound between the emulation thread, which writes it, and the sound card, which
// asks for it. The emulation runs until there is target() queued and then waits.
//
// It does not start with an empty queue: it is silent until enough has been gathered, also
// after running dry. If that happens again and again, more is kept from then on.
#pragma once

#include <algorithm>
#include <atomic>
#include <cstdint>
#include <cstring>

namespace dsnes_sound {

class SoundQueue {
 public:
  static constexpr uint32_t kRate = 48000;
  static constexpr uint32_t kSize = 8192;    // frames, a power of two
  static constexpr uint32_t kLeast = 2400;   // 50 ms
  static constexpr uint32_t kMost = 6400;    // leaves room for two frames of the console
  static constexpr uint32_t kStep = 800;

  // Before the card starts asking. [burst]: what it takes each time.
  void open(uint32_t burst) {
    least_ = std::clamp(2 * burst + kStep, kLeast, kMost);
    target_ = std::max<uint32_t>(target_, least_);
    read_ = write_ = 0;
    flowing_ = false;
  }

  void forget() {
    target_ = kLeast;
    shorts_ = 0;
    seen_ = recent_ = calm_ = 0;
  }

  uint32_t fill() const { return write_.load(std::memory_order_acquire) - read_.load(std::memory_order_acquire); }
  uint32_t target() const { return target_; }
  int shorts() const { return shorts_; }
  bool full() const { return fill() > target_; }
  // Little left: nothing else than the frame that brings more.
  bool low() const { return fill() < target_ / 2; }

  // Emulation thread. What does not fit is lost.
  void write(const int16_t* data, uint32_t frames, int volume) {
    const uint32_t w = write_.load(std::memory_order_relaxed);
    const uint32_t n = std::min(kSize - fill(), frames);
    for (uint32_t i = 0; i < n; ++i) {
      int16_t* to = ring_ + ((w + i) & (kSize - 1)) * 2;
      to[0] = (int16_t)(data[i * 2] * volume / 100);
      to[1] = (int16_t)(data[i * 2 + 1] * volume / 100);
    }
    write_.store(w + n, std::memory_order_release);
  }

  // Emulation thread: the sound queued belongs to a moment left behind.
  void drop() {
    flowing_ = false;
    read_.store(write_.load());
  }

  // Thread of the sound card.
  void read(int16_t* out, uint32_t frames) {
    const uint32_t r = read_.load(std::memory_order_relaxed);
    const uint32_t there = write_.load(std::memory_order_acquire) - r;
    if (!flowing_ && there >= target_) flowing_ = true;
    const uint32_t n = flowing_ ? std::min(there, frames) : 0;
    for (uint32_t i = 0; i < n; ++i) std::memcpy(out + i * 2, ring_ + ((r + i) & (kSize - 1)) * 2, 4);
    std::memset(out + n * 2, 0, (size_t)(frames - n) * 4);
    if (flowing_ && n < frames) {
      flowing_ = false;
      ++shorts_;
    }
    read_.store(r + n, std::memory_order_release);
  }

  // Emulation thread, once per second of play.
  void everySecond() {
    const int now = shorts_;
    recent_ = now == seen_ ? recent_ : recent_ + now - seen_;
    calm_ = now == seen_ ? calm_ + 1 : 0;
    seen_ = now;
    if (recent_ >= 3) {
      target_ = std::min(target_.load() + kStep, kMost);
      recent_ = 0;
    } else if (calm_ >= 10) {
      recent_ = 0;
      if (calm_ >= 120 && target_ > least_) {
        target_ = std::max(target_.load() - kStep, least_);
        calm_ = 10;
      }
    }
  }

 private:
  int16_t ring_[kSize * 2] = {};
  std::atomic<uint32_t> read_{0}, write_{0};
  std::atomic<uint32_t> target_{kLeast};
  std::atomic<bool> flowing_{false};
  std::atomic<int> shorts_{0};
  uint32_t least_ = kLeast;
  int seen_ = 0, recent_ = 0, calm_ = 0;
};

}  // namespace dsnes_sound
