#pragma once

#include <cstdint>
#include <string>

namespace dsnes_ra {

/* UTF-8 <-> UTF-16 for the text that crosses JNI. Invalid UTF-8 and lone surrogates become
   U+FFFD instead of corrupting a password or aborting CheckJNI. */
class RaUtf {
 public:
  static std::u16string decode(const std::string& utf8);
  static std::string encode(const char16_t* utf16, size_t length);

 private:
  static constexpr char16_t kReplacement = 0xFFFD;
};

}  // namespace dsnes_ra
