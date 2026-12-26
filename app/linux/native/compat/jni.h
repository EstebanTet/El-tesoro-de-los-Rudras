/* The few pieces of JNI that dsnes_emu.cpp uses, in plain C++: on Linux there is no Java, and
   api.cpp calls the same functions Kotlin calls on Android, without changing a line of them. */
#pragma once
#include <cstdint>
#include <cstring>
#include <memory>
#include <string>
#include <vector>

struct _jobject {
  virtual ~_jobject() = default;
};
struct _jstring : _jobject {
  explicit _jstring(std::string t) : text(std::move(t)) {}
  std::string text;
};
template <typename T>
struct _jarray : _jobject {
  explicit _jarray(size_t n) : items(n) {}
  std::vector<T> items;
};

using jboolean = uint8_t;
using jbyte = int8_t;
using jint = int32_t;
using jsize = int32_t;
using jfloat = float;
using jobject = _jobject*;
using jclass = _jobject*;
using jstring = _jstring*;
using jbyteArray = _jarray<jbyte>*;
using jintArray = _jarray<jint>*;
using jfloatArray = _jarray<jfloat>*;

#define JNI_TRUE 1
#define JNI_FALSE 0
#define JNIEXPORT __attribute__((visibility("hidden")))
#define JNICALL

/* One for each call: what is made in it goes with it. */
class JNIEnv {
 public:
  jstring NewStringUTF(const char* text) { return keep(new _jstring(text)); }
  const char* GetStringUTFChars(jstring s, jboolean*) { return s->text.c_str(); }
  void ReleaseStringUTFChars(jstring, const char*) {}

  jbyteArray NewByteArray(jsize n) { return keep(new _jarray<jbyte>((size_t)n)); }
  jintArray NewIntArray(jsize n) { return keep(new _jarray<jint>((size_t)n)); }
  jfloatArray NewFloatArray(jsize n) { return keep(new _jarray<jfloat>((size_t)n)); }

  template <typename T>
  jsize GetArrayLength(_jarray<T>* a) { return (jsize)a->items.size(); }
  void SetByteArrayRegion(jbyteArray a, jsize at, jsize n, const jbyte* from) { put(a, at, n, from); }
  void SetIntArrayRegion(jintArray a, jsize at, jsize n, const jint* from) { put(a, at, n, from); }
  void SetFloatArrayRegion(jfloatArray a, jsize at, jsize n, const jfloat* from) { put(a, at, n, from); }
  void GetIntArrayRegion(jintArray a, jsize at, jsize n, jint* to) {
    if (n > 0) std::memcpy(to, a->items.data() + at, (size_t)n * sizeof(jint));
  }

 private:
  template <typename T>
  T* keep(T* made) {
    made_.emplace_back(made);
    return made;
  }
  template <typename T>
  void put(_jarray<T>* a, jsize at, jsize n, const T* from) {
    if (n > 0) std::memcpy(a->items.data() + at, from, (size_t)n * sizeof(T));
  }
  std::vector<std::unique_ptr<_jobject>> made_;
};
