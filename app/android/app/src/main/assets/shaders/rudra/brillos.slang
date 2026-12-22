#version 450
// A small copy of the scenery, one point for each 4x4 of the console: its brightest colours in
// rgb and where the characters are in alpha.

layout(push_constant) uniform Push {
   vec4 SourceSize;
   vec4 OriginalSize;
   vec4 OutputSize;
   uint FrameCount;
} params;

layout(std140, set = 0, binding = 0) uniform UBO {
   mat4 MVP;
} global;

#pragma stage vertex
layout(location = 0) in vec4 Position;
layout(location = 1) in vec2 TexCoord;
layout(location = 0) out vec2 vTexCoord;

void main() {
   gl_Position = global.MVP * Position;
   vTexCoord = TexCoord;
}

#pragma stage fragment
layout(location = 0) in vec2 vTexCoord;
layout(location = 0) out vec4 FragColor;
layout(set = 0, binding = 2) uniform sampler2D Source;

void main() {
   vec4 sum = vec4(0.0);
   vec2 px = params.OutputSize.zw;
   for (int y = 0; y < 4; ++y) for (int x = 0; x < 4; ++x) {
      vec4 c = texture(Source, vTexCoord + (vec2(x, y) - 1.5) * 0.25 * px);
      if (c.a > 0.9) continue;
      sum += vec4(max(c.rgb * 1.15 - 0.5, 0.0), c.a > 0.25 ? 1.0 : 0.0);
   }
   FragColor = sum / 16.0;
}
