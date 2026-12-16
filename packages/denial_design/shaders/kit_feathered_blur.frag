#version 460 core

#include <flutter/runtime_effect.glsl>

precision highp float;

// Automatically bound by Impeller ImageFilter.shader to the physical texture size.
uniform vec2 uSize;
// Physical top-left origin of the blur widget inside the scene.
uniform vec2 uRectOrigin;
// Physical width and height of the blur widget.
uniform vec2 uRectSize;
// Maximum blur radius in physical pixels at full feather mask (m = 1.0).
uniform float uMaxRadius;
// Horizontal feather width from the open interior edge as a fraction of uRectSize.x (0..1).
uniform float uFeatherLeft;
// Bottom feather height from the bottom edge as a fraction of uRectSize.y (0..1).
uniform float uFeatherBottom;
// 0.0 = anchored to right edge (feathers toward left), 1.0 = anchored to left edge.
uniform float uFromLeft;
// Subtle luminous veil opacity at full mask (0..0.25).
uniform float uVeilAlpha;
// Veil luminance (1.0 = light airy white mist, 0.0 = dark cool mist).
uniform float uVeilTint;

uniform sampler2D uTexture;

out vec4 fragColor;

vec2 toSampleUv(vec2 logicalUv) {
  vec2 uv = clamp(logicalUv, vec2(0.5) / uSize, vec2(1.0) - vec2(0.5) / uSize);
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return uv;
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 texSize = max(uSize, vec2(1.0));
  vec2 boxSize = max(uRectSize, vec2(1.0));
  vec2 sampleBaseUv = frag / texSize;

  // Impeller BackdropFilter may bind either the full scene layer (uSize > boxSize)
  // or a tightly cropped backdrop texture (uSize == boxSize). Map frag to [0..1]
  // widget-local coordinates in both cases so edges always feather to m = 0.0.
  vec2 origin = (texSize.x > boxSize.x + 4.0 || texSize.y > boxSize.y + 4.0)
      ? uRectOrigin
      : vec2(0.0);
  vec2 localUv = clamp((frag - origin) / boxSize, vec2(0.0), vec2(1.0));

  // Distance inward from the open horizontal edge and bottom edge.
  float hx = uFromLeft > 0.5 ? (1.0 - localUv.x) : localUv.x;
  float hy = 1.0 - localUv.y;

  float dx = uFeatherLeft > 0.001
      ? clamp((uFeatherLeft - hx) / uFeatherLeft, 0.0, 1.0)
      : 0.0;
  float dy = uFeatherBottom > 0.001
      ? clamp((uFeatherBottom - hy) / uFeatherBottom, 0.0, 1.0)
      : 0.0;

  // Euclidean rounded corner distance + C2-continuous quintic smootherstep
  // so neither linear ramp seams nor Mach bands appear anywhere on the fringe.
  float dist = length(vec2(dx, dy));
  float t = clamp(1.0 - dist, 0.0, 1.0);
  float m = t * t * t * (t * (t * 6.0 - 15.0) + 10.0);

  if (m <= 0.001 || uMaxRadius <= 0.25) {
    fragColor = texture(uTexture, toSampleUv(sampleBaseUv));
    return;
  }

  // Variable-radius progressive blur: radius grows smoothly from 0px at the
  // outer fringe to uMaxRadius under the tiles, eliminating double-exposure
  // ghosts where sharp text meets the feathered blur cloud.
  float radiusPx = uMaxRadius * m * m;
  vec2 invSize = vec2(1.0) / texSize;

  // Per-pixel interleaved gradient noise rotates the 16-tap Vogel spiral so
  // progressive blur stays silky smooth with zero ringing and low GPU cost.
  float noise = fract(
      52.9829189 * fract(dot(frag, vec2(0.06711056, 0.00583715))));
  float baseAngle = noise * 6.2831853;

  vec4 acc = texture(uTexture, toSampleUv(sampleBaseUv)) * 1.25;
  float totalWeight = 1.25;

  const int kTaps = 16;
  const float kGoldenAngle = 2.39996323;
  for (int i = 0; i < kTaps; i++) {
    float fi = float(i) + 0.5;
    float rn = sqrt(fi / float(kTaps));
    float angle = baseAngle + fi * kGoldenAngle;
    vec2 offsetUv = vec2(cos(angle), sin(angle)) * (rn * radiusPx) * invSize;
    float w = exp(-2.1 * rn * rn);
    acc += texture(uTexture, toSampleUv(sampleBaseUv + offsetUv)) * w;
    totalWeight += w;
  }

  vec4 blurred = acc / totalWeight;
  float veil = clamp(uVeilAlpha * m * m, 0.0, 0.25);
  vec3 tintRgb = vec3(uVeilTint);
  vec3 finalRgb = mix(blurred.rgb, tintRgb, veil);
  fragColor = vec4(finalRgb, blurred.a);
}
