/* Host test of RaUtf: what crosses JNI as a password or a title must come back unchanged. */
#include <cstdio>
#include <cstdlib>

#include "../ra_utf.h"
#include "../ra_wipe.h"

using dsnes_ra::RaUtf;

namespace {

int g_failures = 0;

void check(bool condition, const char* what) {
  std::printf("%s  %s\n", condition ? "ok  " : "FAIL", what);
  if (!condition) ++g_failures;
}

std::string roundTrip(const std::string& utf8) {
  const std::u16string wide = RaUtf::decode(utf8);
  return RaUtf::encode(wide.data(), wide.size());
}

}  // namespace

int main() {
  check(roundTrip("senha123") == "senha123", "ASCII");
  check(roundTrip("a\xC3\xA7\xC3\xA3o") == "a\xC3\xA7\xC3\xA3o", "2-byte letters");
  check(roundTrip("\xE2\x82\xAC") == "\xE2\x82\xAC", "3-byte character");
  check(roundTrip("p\xF0\x9F\x8E\xAE") == "p\xF0\x9F\x8E\xAE", "4-byte emoji survives (needs a surrogate pair)");
  check(RaUtf::decode("\xF0\x9F\x8E\xAE").size() == 2, "emoji is two UTF-16 units");
  check(RaUtf::decode("\xC0\x80") == std::u16string(2, u'\xFFFD'), "overlong NUL is rejected");
  check(RaUtf::decode("\xED\xA0\x80") == std::u16string(3, u'\xFFFD'), "encoded surrogate is rejected");
  check(RaUtf::decode("a\xE2\x82") == std::u16string(u"a\xFFFD\xFFFD"), "truncated sequence");
  const char16_t lone[] = {u'x', 0xD83C};
  check(RaUtf::encode(lone, 2) == "x\xEF\xBF\xBD", "lone high surrogate becomes U+FFFD");

  std::string secret = "topsecret";
  dsnes_ra::RaWipe::clear(secret);
  check(secret.empty(), "wipe empties the string");

  std::printf("%s (%d failure(s))\n", g_failures == 0 ? "ALL PASSED" : "FAILED", g_failures);
  return g_failures == 0 ? EXIT_SUCCESS : EXIT_FAILURE;
}
