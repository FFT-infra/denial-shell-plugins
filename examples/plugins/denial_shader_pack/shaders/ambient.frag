#version 460 core

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;

out vec4 fragColor;

void main() {
  vec2 uv = FlutterFragCoord().xy / max(uSize, vec2(1.0));
  float wave = 0.5 + 0.5 * sin(uTime * 1.2 + uv.x * 3.14159 + uv.y * 2.0);
  vec3 c1 = vec3(0.14, 0.24, 0.32);
  vec3 c2 = vec3(0.24, 0.45, 0.48);
  vec3 col = mix(c1, c2, wave * 0.6 + uv.y * 0.4);
  fragColor = vec4(col, 0.85);
}
