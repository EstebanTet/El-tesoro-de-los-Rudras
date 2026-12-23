// g++ -std=c++17 -I.. sound_queue_test.cpp -o t && ./t
#include "../sound_queue.h"

#include <cassert>
#include <cstdio>
#include <vector>

using dsnes_sound::SoundQueue;

struct Result { int shorts, lateShorts; double speed; };

// A phone that takes [shownMs] for a frame that is seen and [hiddenMs] for one that is not,
// playing at [speed]; paused halfway. [asBefore]: always all the frames, whatever is queued.
Result play(double shownMs, double hiddenMs, int speed, bool asBefore, uint32_t burst = 192) {
  SoundQueue q;
  q.open(burst);
  std::vector<int16_t> frame(1600, 1000), out(burst * 2);
  double now = 0, card = 0;
  int frames = 0, second = 0, late = 0;
  auto until = [&](double t) {  // the card goes on meanwhile
    for (now = t; card <= now; card += burst / 48.0) q.read(out.data(), burst);
  };
  for (int half = 0; half < 2; ++half) {
    q.open(burst);
    const double end = now + 30000;
    while (now < end) {
      for (int extra = speed - 1; extra > 0 && (asBefore || !q.low()); --extra, ++frames) until(now + hiddenMs);
      until(now + shownMs);
      ++frames;
      q.write(frame.data(), 800, 100);
      while (q.full()) until(now + 0.5);
      if (now >= second * 1000.0) {
        ++second;
        q.everySecond();
        if (second == 45) late = q.shorts();
      }
    }
  }
  return {q.shorts(), q.shorts() - late, frames / (now / 1000 * 60)};
}

int main() {
  SoundQueue q;
  std::vector<int16_t> in(1600), out(400);
  for (int i = 0; i < 1600; ++i) in[i] = (int16_t)(i + 1);
  q.open(200);
  q.write(in.data(), 800, 100);
  q.read(out.data(), 200);
  assert(out[0] == 0 && q.fill() == 800);  // not yet
  q.write(in.data(), 800, 100);
  q.write(in.data(), 800, 50);
  q.read(out.data(), 200);
  assert(out[0] == 1 && out[399] == 400 && q.fill() == 2200);
  for (int i = 0; i < 11; ++i) q.read(out.data(), 200);
  assert(q.shorts() == 0 && q.fill() == 0 && out[399] == 800);  // half the volume
  q.read(out.data(), 200);
  assert(q.shorts() == 1 && out[0] == 0);
  q.write(in.data(), 800, 100);
  q.drop();
  q.read(out.data(), 200);
  assert(q.shorts() == 1 && q.fill() == 0);  // asked for, not a failure
  q.open(5000);
  assert(q.target() == SoundQueue::kMost);  // never more than fits

  auto say = [](const char* what, Result r) {
    std::printf("%-34s cortes %4d, al final %4d, velocidad %.2f\n", what, r.shorts, r.lateShorts, r.speed);
    return r;
  };
  Result r = say("X1, movil lento (12 ms)", play(12, 8, 1, false));
  assert(r.shorts == 0);
  r = say("X2, rapido", play(4, 2, 2, false));
  assert(r.shorts == 0 && r.speed > 1.99);
  r = say("X2, justo, como antes", play(10, 10, 2, true));
  assert(r.lateShorts > 10);
  r = say("X2, justo, sin dibujar el oculto", play(10, 6, 2, false));
  assert(r.shorts == 0 && r.speed > 1.99);
  r = say("X2, no llega", play(13, 9, 2, false));
  assert(r.lateShorts == 0 && r.speed > 1.3);
  r = say("X3, no llega", play(10, 6, 3, false));
  assert(r.lateShorts == 0 && r.speed > 1.9);
  r = say("X2, tarjeta de 20 ms", play(6, 4, 2, false, 960));
  assert(r.shorts == 0 && r.speed > 1.99);
  std::puts("ok");
}
