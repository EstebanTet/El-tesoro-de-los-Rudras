/* Stands in for shader_output.cpp when the build has no shader module (-DDSNES_SHADERS=OFF),
   so the JNI entry points the Kotlin side calls still resolve. */
#include "shader_output.h"

namespace dsnes_shader {

bool available() { return false; }
void setPreset(const std::string&) {}
bool presetSet() { return false; }
bool wantsLayers() { return false; }
bool setWindow(ANativeWindow*) { return false; }
bool ownsWindow() { return false; }
void submit(const uint32_t*, unsigned, unsigned, size_t) {}
bool setBottomWindow(ANativeWindow*) { return false; }
void submitBottom(AHardwareBuffer*) {}

}  // namespace dsnes_shader
