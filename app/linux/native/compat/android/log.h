#pragma once
#include <cstdarg>
#include <cstdio>

enum { ANDROID_LOG_DEBUG = 3, ANDROID_LOG_INFO, ANDROID_LOG_WARN, ANDROID_LOG_ERROR };

inline int __android_log_vprint(int prio, const char* tag, const char* fmt, va_list args) {
  std::fprintf(stderr, "%s %s: ", prio >= ANDROID_LOG_ERROR ? "E" : "I", tag);
  const int n = std::vfprintf(stderr, fmt, args);
  std::fputc('\n', stderr);
  return n;
}
__attribute__((format(printf, 3, 4))) inline int __android_log_print(int prio, const char* tag, const char* fmt, ...) {
  va_list args;
  va_start(args, fmt);
  const int n = __android_log_vprint(prio, tag, fmt, args);
  va_end(args);
  return n;
}
