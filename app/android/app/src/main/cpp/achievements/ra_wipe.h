#pragma once

#include <string>

namespace dsnes_ra {

/* Overwrites a secret (a password) before its memory goes back to the allocator. The writes are
   volatile so the compiler cannot drop them as dead stores. */
class RaWipe {
 public:
  static void clear(std::string& secret) {
    volatile char* p = secret.empty() ? nullptr : &secret[0];
    for (size_t i = 0; i < secret.size(); ++i) p[i] = 0;
    secret.clear();
  }
};

}  // namespace dsnes_ra
