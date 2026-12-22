#version 450
// Doubles the drawing following its outlines (the Scale2x rule, for colours that are close).
// Text windows (alpha 1) are left as they are.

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

// The console draws 256 points; frames with text in fine lines come at twice the width.
vec2 grid() {
   float wide = params.OriginalSize.x >= 512.0 ? 0.5 : 1.0;
   return params.SourceSize.xy * vec2(wide, 1.0);
}

bool near(vec3 a, vec3 b) {
   vec3 d = abs(a - b);
   return d.r + d.g + d.b < 0.19;
}

void main() {
   vec4 self = texture(Source, vTexCoord);
   if (self.a > 0.9) {
      FragColor = self;
      return;
   }
   vec2 size = grid(), one = 1.0 / size;
   vec2 cell = floor(vTexCoord * size), in_ = vTexCoord * size - cell;
   vec2 mid = (cell + vec2(0.5)) * one;
   vec4 c = texture(Source, mid);
   vec2 side = vec2(in_.x < 0.5 ? -1.0 : 1.0, in_.y < 0.5 ? -1.0 : 1.0);
   vec4 h = texture(Source, mid + vec2(side.x, 0.0) * one);
   vec4 v = texture(Source, mid + vec2(0.0, side.y) * one);
   vec4 h2 = texture(Source, mid - vec2(side.x, 0.0) * one);
   vec4 v2 = texture(Source, mid - vec2(0.0, side.y) * one);
   bool turn = near(h.rgb, v.rgb) && !near(h.rgb, v2.rgb) && !near(v.rgb, h2.rgb) && h.a < 0.9 && v.a < 0.9;
   FragColor = turn ? h : c;
}
