/* JNI for com.sebappz.dsnes.RaNative: the Kotlin -> native entry points, and RaBridge, the
   native -> Kotlin calls. Neither logs a URL, a body, a password or a token. */
#include <jni.h>

#include <cstdint>
#include <string>
#include <vector>

#include "ra_bridge.h"
#include "ra_session.h"
#include "ra_utf.h"
#include "ra_wipe.h"

namespace {

JavaVM* g_vm = nullptr;
jclass g_class = nullptr;
jmethodID g_httpRequest = nullptr;
jmethodID g_onLoginResult = nullptr;
jmethodID g_onEvent = nullptr;

/* Attaches the calling thread for one call when it is not a Java thread already (the emulation
   thread is a plain std::thread). */
class ScopedEnv {
 public:
  ScopedEnv() {
    if (!g_vm) return;
    if (g_vm->GetEnv(reinterpret_cast<void**>(&env_), JNI_VERSION_1_6) == JNI_OK) return;
    if (g_vm->AttachCurrentThread(&env_, nullptr) == JNI_OK) {
      attached_ = true;
    } else {
      env_ = nullptr;
    }
  }
  ~ScopedEnv() {
    if (attached_) g_vm->DetachCurrentThread();
  }
  ScopedEnv(const ScopedEnv&) = delete;
  ScopedEnv& operator=(const ScopedEnv&) = delete;

  JNIEnv* get() const { return env_; }

 private:
  JNIEnv* env_ = nullptr;
  bool attached_ = false;
};

/* Java strings are UTF-16 and the JNI "UTF" functions use a modified UTF-8 that cannot carry
   a character outside the basic plane (emoji, some passwords) the way the server expects.
   Both directions go through UTF-16 instead. Server text that is not valid UTF-8 shows as
   U+FFFD, never aborts CheckJNI. */
class JavaText {
 public:
  static jstring make(JNIEnv* env, const std::string& utf8) {
    const std::u16string utf16 = dsnes_ra::RaUtf::decode(utf8);
    return env->NewString(reinterpret_cast<const jchar*>(utf16.data()), (jsize)utf16.size());
  }

  static std::string read(JNIEnv* env, jstring s) {
    if (!s) return std::string();
    const jsize n = env->GetStringLength(s);
    const jchar* chars = env->GetStringChars(s, nullptr);
    if (!chars) return std::string();
    std::string out = dsnes_ra::RaUtf::encode(reinterpret_cast<const char16_t*>(chars), (size_t)n);
    env->ReleaseStringChars(s, chars);
    return out;
  }

};

void clearException(JNIEnv* env) {
  if (env->ExceptionCheck()) env->ExceptionClear();
}

}  // namespace

namespace dsnes_ra {

bool RaBridge::sendHttp(int64_t requestId, const std::string& url, const std::string* postData,
                        const std::string* contentType) {
  ScopedEnv scoped;
  JNIEnv* env = scoped.get();
  if (!env || !g_class || !g_httpRequest) return false;
  jstring jUrl = JavaText::make(env, url);
  jstring jPost = postData ? JavaText::make(env, *postData) : nullptr;
  jstring jType = contentType ? JavaText::make(env, *contentType) : nullptr;
  env->CallStaticVoidMethod(g_class, g_httpRequest, (jlong)requestId, jUrl, jPost, jType);
  const bool ok = !env->ExceptionCheck();
  clearException(env);
  env->DeleteLocalRef(jUrl);
  if (jPost) env->DeleteLocalRef(jPost);
  if (jType) env->DeleteLocalRef(jType);
  return ok;
}

void RaBridge::notifyLogin(bool ok, const std::string& user, const std::string& token,
                           const std::string& error) {
  ScopedEnv scoped;
  JNIEnv* env = scoped.get();
  if (!env || !g_class || !g_onLoginResult) return;
  jstring jUser = ok ? JavaText::make(env, user) : nullptr;
  jstring jToken = ok ? JavaText::make(env, token) : nullptr;
  jstring jError = ok ? nullptr : JavaText::make(env, error);
  env->CallStaticVoidMethod(g_class, g_onLoginResult, (jboolean)ok, jUser, jToken, jError);
  clearException(env);
  if (jUser) env->DeleteLocalRef(jUser);
  if (jToken) env->DeleteLocalRef(jToken);
  if (jError) env->DeleteLocalRef(jError);
}

void RaBridge::notifyEvent(int type, const std::string& title, const std::string& description,
                           int points, const std::string& badgeUrl) {
  ScopedEnv scoped;
  JNIEnv* env = scoped.get();
  if (!env || !g_class || !g_onEvent) return;
  jstring jTitle = JavaText::make(env, title);
  jstring jDescription = JavaText::make(env, description);
  jstring jBadge = JavaText::make(env, badgeUrl);
  env->CallStaticVoidMethod(g_class, g_onEvent, (jint)type, jTitle, jDescription, (jint)points,
                            jBadge);
  clearException(env);
  env->DeleteLocalRef(jTitle);
  env->DeleteLocalRef(jDescription);
  env->DeleteLocalRef(jBadge);
}

}  // namespace dsnes_ra


/* Resolved here, on the thread that loads the library, because FindClass fails for app classes
   on a native thread. */
extern "C" JNIEXPORT jint JNICALL JNI_OnLoad(JavaVM* vm, void*) {
  g_vm = vm;
  JNIEnv* env = nullptr;
  if (vm->GetEnv(reinterpret_cast<void**>(&env), JNI_VERSION_1_6) != JNI_OK) return JNI_VERSION_1_6;
  jclass local = env->FindClass("com/sebappz/dsnes/RaNative");
  if (!local) {
    clearException(env);
    return JNI_VERSION_1_6;
  }
  g_class = static_cast<jclass>(env->NewGlobalRef(local));
  env->DeleteLocalRef(local);
  g_httpRequest = env->GetStaticMethodID(
      g_class, "httpRequest", "(JLjava/lang/String;Ljava/lang/String;Ljava/lang/String;)V");
  g_onLoginResult = env->GetStaticMethodID(
      g_class, "onLoginResult", "(ZLjava/lang/String;Ljava/lang/String;Ljava/lang/String;)V");
  g_onEvent = env->GetStaticMethodID(
      g_class, "onEvent", "(ILjava/lang/String;Ljava/lang/String;ILjava/lang/String;)V");
  clearException(env);
  return JNI_VERSION_1_6;
}

extern "C" {

JNIEXPORT void JNICALL Java_com_sebappz_dsnes_RaNative_nativeLogin(JNIEnv* env, jclass, jstring user,
                                                                   jstring password) {
  std::string userName = JavaText::read(env, user);
  std::string secret = JavaText::read(env, password);
  dsnes_ra::RaSession::login(userName, secret);
  dsnes_ra::RaWipe::clear(secret);
}

JNIEXPORT void JNICALL Java_com_sebappz_dsnes_RaNative_nativeLoginWithToken(JNIEnv* env, jclass,
                                                                            jstring user,
                                                                            jstring token) {
  std::string userName = JavaText::read(env, user);
  std::string secret = JavaText::read(env, token);
  dsnes_ra::RaSession::loginWithToken(userName, secret);
  dsnes_ra::RaWipe::clear(secret);
}

JNIEXPORT void JNICALL Java_com_sebappz_dsnes_RaNative_nativeLogout(JNIEnv*, jclass) {
  dsnes_ra::RaSession::logout();
}

JNIEXPORT void JNICALL Java_com_sebappz_dsnes_RaNative_nativeHttpResponse(JNIEnv* env, jclass,
                                                                          jlong requestId,
                                                                          jint status,
                                                                          jbyteArray body) {
  std::vector<uint8_t> bytes;
  if (body) {
    const jsize n = env->GetArrayLength(body);
    bytes.resize((size_t)n);
    if (n > 0) env->GetByteArrayRegion(body, 0, n, reinterpret_cast<jbyte*>(bytes.data()));
  }
  dsnes_ra::RaSession::httpResponse((int64_t)requestId, (int)status, bytes.data(), bytes.size());
}

JNIEXPORT jstring JNICALL Java_com_sebappz_dsnes_RaNative_nativeUserAgentClause(JNIEnv* env,
                                                                                jclass) {
  return JavaText::make(env, dsnes_ra::RaSession::userAgentClause());
}

JNIEXPORT void JNICALL Java_com_sebappz_dsnes_RaNative_nativeSetEnabled(JNIEnv*, jclass,
                                                                        jboolean enabled) {
  dsnes_ra::RaSession::setEnabled(enabled == JNI_TRUE);
}

}  // extern "C"
