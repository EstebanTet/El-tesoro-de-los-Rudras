#version 450
// What kind of place it is, in two points: the colour of the sky with how much there is of it,
// and how lit the whole picture is with how much of it is black, as around the rooms. It follows the scene slowly, so that the light never jumps.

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
layout(set = 0, binding = 3) uniform sampler2D Dibujo;
layout(set = 0, binding = 4) uniform sampler2D EscenaFeedback;

void main() {
   vec4 now = vec4(0.0);
   float all = 0.0;
   if (vTexCoord.x < 0.5) {
      for (int y = 0; y < 3; ++y) for (int x = 0; x < 24; ++x) {
         vec4 c = texture(Dibujo, vec2((float(x) + 0.5) / 24.0, 0.03 + float(y) * 0.045));
         float light = max(c.r, max(c.g, c.b));
         float w = c.a > 0.9 ? 0.0 : smoothstep(0.62, 0.95, light);
         now += vec4(c.rgb * w, w);
         all += 1.0;
      }
      now.rgb /= max(now.a, 0.001);
      now.a = clamp(now.a / all * 3.0, 0.0, 1.0);
   } else {
      for (int y = 0; y < 12; ++y) for (int x = 0; x < 16; ++x) {
         vec4 c = texture(Dibujo, (vec2(x, y) + 0.5) / vec2(16.0, 12.0));
         if (c.a > 0.9) continue;
         now += vec4(c.rgb, max(c.r, max(c.g, c.b)) < 0.09 ? 1.0 : 0.0);
         all += 1.0;
      }
      now /= max(all, 1.0);
   }
   vec4 before = texture(EscenaFeedback, vec2(vTexCoord.x < 0.5 ? 0.25 : 0.75, 0.5));
   FragColor = params.FrameCount < 2u ? now : mix(before, now, 0.12);
}
