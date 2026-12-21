/* JNI for com.sebappz.dsnes.ShaderNative. The module has no other entry point from Kotlin. */
#include <android/hardware_buffer_jni.h>
#include <android/native_window_jni.h>
#include <jni.h>

#include <string>

#include "shader_output.h"

extern "C" {

JNIEXPORT jboolean JNICALL
Java_com_sebappz_dsnes_ShaderNative_nativeAvailable(JNIEnv*, jclass) {
  return dsnes_shader::available() ? JNI_TRUE : JNI_FALSE;
}

/* path = "" turns shaders off. */
JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_ShaderNative_nativeSetPreset(JNIEnv* env, jclass, jstring path) {
  const char* chars = env->GetStringUTFChars(path, nullptr);
  dsnes_shader::setPreset(chars ? chars : "");
  if (chars) env->ReleaseStringUTFChars(path, chars);
}

/* The surface the shaded bottom screen is shown on; null releases it. True when the module
   draws on it. */
JNIEXPORT jboolean JNICALL
Java_com_sebappz_dsnes_ShaderNative_nativeSetBottomSurface(JNIEnv* env, jclass, jobject surface) {
  ANativeWindow* window = surface ? ANativeWindow_fromSurface(env, surface) : nullptr;
  const bool taken = dsnes_shader::setBottomWindow(window);
  if (window) ANativeWindow_release(window);
  return taken ? JNI_TRUE : JNI_FALSE;
}

/* One frame the bottom Flutter engine rendered (a HardwareBuffer). */
JNIEXPORT void JNICALL
Java_com_sebappz_dsnes_ShaderNative_nativeSubmitBottom(JNIEnv* env, jclass, jobject buffer) {
  if (!buffer) return;
  AHardwareBuffer* native = AHardwareBuffer_fromHardwareBuffer(env, buffer);
  if (native) dsnes_shader::submitBottom(native);
}

}  // extern "C"
