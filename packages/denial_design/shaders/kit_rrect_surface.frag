#version 460 core

#include <flutter/runtime_effect.glsl>

precision highp float;

// Logical top-left corner of the shape rect in local canvas coordinates.
uniform vec2 uOrigin;
// Physical pixels per local logical unit along x and y.
uniform vec2 uScale;
// Shape width and height in physical pixels.
uniform vec2 uSize;
// Corner radius in physical pixels.
uniform float uRadius;
// Corner exponent: 2.0 = circular RRect, 3.0 = continuous superellipse.
uniform float uExponent;
// Fill color (straight RGBA).
uniform vec4 uFill;
// Stroke color (straight RGBA).
uniform vec4 uStrokeColor;
// Stroke width in physical pixels (<= 0 disables stroke).
uniform float uStrokeWidth;
// 0.0 = interior fill + optional glow + inner stroke, 1.0 = outer hairline only.
uniform float uOutside;
// Edge fade mode: 0.0 = all, 1.0 = ends, 2.0 = topBottom, 3.0 = directional specular rim.
uniform float uEdgeMode;
// Inward glow alpha multiplier along long sides (topBottom mode only).
uniform float uTail;
// Inward glow reach in physical pixels.
uniform float uReach;

out vec4 fragColor;

float signedDist(vec2 p, vec2 hs, float r, float exponent) {
  vec2 q = abs(p - hs) - (hs - vec2(r));
  if (r <= 0.001) {
    return max(q.x, q.y);
  }
  if (exponent <= 2.01) {
    return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
  }
  if (q.x > 0.0 && q.y > 0.0) {
    vec2 u = q / r;
    float n = exponent;
    float un = pow(u.x, n) + pow(u.y, n);
    float invN = 1.0 / n;
    float norm = pow(max(un, 1e-12), invN);
    float f = (norm - 1.0) * r;
    vec2 grad = pow(max(un, 1e-12), invN - 1.0) *
        vec2(pow(u.x, n - 1.0), pow(u.y, n - 1.0));
    float g = max(length(grad), 1e-4);
    return f / g;
  }
  return max(q.x, q.y) - r;
}

float edgeMask(vec2 pos, vec2 size, float r, float mode) {
  if (mode < 0.5) {
    return 1.0;
  }
  bool wide = size.x >= size.y;
  float len = wide ? size.x : size.y;
  if (len <= 1e-4) {
    return 0.0;
  }
  float coord = wide ? pos.x : pos.y;
  float t = clamp(coord / len, 0.0, 1.0);
  float corner = clamp(max(r, 1.0) / len, 0.0, 0.5);
  float endToMid = corner <= 1e-5
      ? 1.0
      : clamp(min(t, 1.0 - t) / corner, 0.0, 1.0);
  return mode < 1.5 ? (1.0 - endToMid) : endToMid;
}

void main() {
  vec2 pos = (FlutterFragCoord().xy - uOrigin) * uScale;
  vec2 halfSize = uSize * 0.5;
  float r = clamp(uRadius, 0.0, min(halfSize.x, halfSize.y));
  float d = signedDist(pos, halfSize, r, uExponent);

  if (uOutside > 0.5) {
    if (uStrokeWidth <= 0.0 || uStrokeColor.a <= 0.0) {
      fragColor = vec4(0.0);
      return;
    }
    float cov = clamp(0.5 - (d - uStrokeWidth), 0.0, 1.0) -
        clamp(0.5 - d, 0.0, 1.0);
    if (cov <= 0.0) {
      fragColor = vec4(0.0);
      return;
    }
    float ef = edgeMask(pos, uSize, r, uEdgeMode);
    float a = clamp(cov, 0.0, 1.0) * uStrokeColor.a * ef;
    fragColor = vec4(uStrokeColor.rgb * a, a);
    return;
  }

  float shapeCov = clamp(0.5 - d, 0.0, 1.0);
  if (shapeCov <= 0.0) {
    fragColor = vec4(0.0);
    return;
  }

  vec4 base = vec4(uFill.rgb * uFill.a, uFill.a);

  if (uTail > 0.0 && uReach > 0.0 && uStrokeColor.a > 0.0) {
    if (uEdgeMode > 2.5) {
      // Subtle top-left bevel sheen catching directional overhead light.
      float topBand = clamp(1.0 - pos.y / max(uReach, 1e-4), 0.0, 1.0);
      float xBias = 0.48 + 0.52 * clamp(1.0 - pos.x / max(uSize.x, 1.0), 0.0, 1.0);
      float ga = uStrokeColor.a * uTail * (topBand * topBand) * xBias;
      vec4 glow = vec4(uStrokeColor.rgb * ga, ga);
      base = glow + base * (1.0 - ga);
    } else if (uEdgeMode > 1.5) {
      bool wide = uSize.x >= uSize.y;
      float distFromSide = wide
          ? min(pos.y, uSize.y - pos.y)
          : min(pos.x, uSize.x - pos.x);
      float glowT = clamp(1.0 - distFromSide / max(uReach, 1e-4), 0.0, 1.0);
      float ga = uStrokeColor.a * uTail * glowT;
      vec4 glow = vec4(uStrokeColor.rgb * ga, ga);
      base = glow + base * (1.0 - ga);
    }
  }

  if (uStrokeWidth > 0.0 && uStrokeColor.a > 0.0) {
    float insideCov = clamp(0.5 - (d + uStrokeWidth), 0.0, 1.0);
    float strokeWeight = clamp((shapeCov - insideCov) / shapeCov, 0.0, 1.0);
    float ef;
    if (uEdgeMode > 2.5) {
      vec2 grad = vec2(
          signedDist(pos + vec2(0.75, 0.0), halfSize, r, uExponent) - d,
          signedDist(pos + vec2(0.0, 0.75), halfSize, r, uExponent) - d);
      vec2 n = normalize(grad + vec2(1e-6));
      // ~50° top-left directional specular key light + softer bottom-right bounce.
      vec2 lightDir = normalize(vec2(-0.6428, -0.7660));
      float primary = pow(max(dot(n, lightDir), 0.0), 1.55);
      float opposite = pow(max(dot(n, -lightDir), 0.0), 2.1) * 0.44;
      ef = clamp(0.16 + 0.84 * max(primary, opposite), 0.0, 1.0);
    } else {
      ef = edgeMask(pos, uSize, r, uEdgeMode);
    }
    float sa = strokeWeight * uStrokeColor.a * ef;
    vec4 stroke = vec4(uStrokeColor.rgb * sa, sa);
    base = stroke + base * (1.0 - sa);
  }

  fragColor = base * shapeCov;
}
