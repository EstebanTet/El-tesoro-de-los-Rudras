#version 450
// The light itself: warm where it falls and cold away from it, relief on what is drawn, halos,
// and a soft shadow under the characters. Windows are shown as they come.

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
layout(set = 0, binding = 4) uniform sampler2D Halo;

float lum(vec2 at) { return dot(texture(Dibujo, at).rgb, vec3(0.33)); }

void main() {
   vec4 c = texture(Dibujo, vTexCoord);
   // Half-way colours at the edge of a window are taken from the side they belong to.
   if (c.a > 0.75) {
      FragColor = vec4(c.rgb, 1.0);
      return;
   }
   vec4 sky = texture(Source, vec2(0.25, 0.5));
   vec4 place = texture(Source, vec2(0.75, 0.5));
   float shown = clamp(dot(place.rgb, vec3(0.33)) * 9.0, 0.0, 1.0);
   // Rooms, surrounded by black, get a lamp; in the open the light is even and the edges stay lit.
   float room = smoothstep(0.12, 0.4, place.a);

   // Base points of the console, the same in 4:3 and 16:9.
   float wide = params.OriginalSize.x / (params.OriginalSize.x >= 512.0 ? 2.0 : 1.0);
   vec2 screen = vec2(wide, params.OriginalSize.y);
   vec2 at = vTexCoord * screen, one = 0.5 / screen;
   vec2 sun = vec2(wide * 0.5 + 50.0 * sky.a, mix(80.0, 18.0, sky.a));
   vec2 to = sun - at;
   float d = length(to / vec2(256.0, 224.0));

   vec3 skyTone = sky.rgb / max(max(sky.r, max(sky.g, sky.b)), 0.01);
   vec3 tone = mix(vec3(0.82, 0.62, 0.32), vec3(0.85, 0.72, 0.56) * mix(vec3(1.0), skyTone, 0.8), sky.a);
   // On the whole as bright as the game: what the lamp adds is what the cold light takes.
   vec3 light = mix(vec3(0.93, 0.92, 1.02) + tone * 0.28 * exp(-d * d * 1.6),
                    vec3(0.72, 0.71, 0.88) + tone * 0.72 * exp(-d * d * 2.6), room);

   // Relief: edges that look to the light shine, the others darken.
   vec2 slope = vec2(lum(vTexCoord + vec2(one.x, 0.0)) - lum(vTexCoord - vec2(one.x, 0.0)),
                     lum(vTexCoord + vec2(0.0, one.y)) - lum(vTexCoord - vec2(0.0, one.y)));
   float relief = clamp(-dot(slope, to / (length(to) + 1.0)) * 0.9, -0.3, 0.3);

   vec3 col = c.rgb * light * (1.0 + relief);

   // Shadow of the characters, away from the light.
   if (c.a < 0.25) {
      vec2 away = -to / (length(to) + 20.0) * vec2(3.0, 2.0) + vec2(0.0, 3.0);
      float shade = texture(Halo, vTexCoord - away / screen).a;
      col *= 1.0 - 0.5 * smoothstep(0.05, 0.7, shade);
   }

   col += texture(Halo, vTexCoord).rgb * tone * 1.5;
   col += tone * mix(0.03, 0.09, room) * exp(-d * d * 6.8) * shown;

   vec2 off = (vTexCoord - 0.5) * vec2(1.1, 1.0);
   col *= 1.0 - mix(0.08, 0.25, room) * clamp(length(off) * 1.5 - 0.35, 0.0, 1.0);
   FragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
