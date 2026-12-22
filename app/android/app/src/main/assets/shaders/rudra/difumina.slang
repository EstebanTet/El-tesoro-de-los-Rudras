#version 450
// Soft halo of the bright colours, and soft shape of the characters for their shadow.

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
   vec2 px = vec2(params.OriginalSize.x >= 512.0 ? 2.0 : 1.0, 1.0) * params.SourceSize.zw;
   vec4 sum = vec4(0.0);
   float all = 0.0;
   for (int y = -4; y <= 4; ++y) for (int x = -4; x <= 4; ++x) {
      vec2 d = vec2(x, y);
      float w = exp(-dot(d, d) * 0.12);
      sum.rgb += texture(Source, vTexCoord + d * px).rgb * w;
      all += w;
   }
   sum.rgb /= all;
   float near = 0.0;
   for (int y = -1; y <= 1; ++y) for (int x = -1; x <= 1; ++x) {
      near += texture(Source, vTexCoord + vec2(x, y) * 0.5 * px).a;
   }
   FragColor = vec4(sum.rgb, near / 9.0);
}
