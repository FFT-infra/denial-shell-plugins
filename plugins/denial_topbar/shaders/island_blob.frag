#version 460 core

#include <flutter/runtime_effect.glsl>

precision highp float;

// Logical top-left of the island widget bounds in local canvas coordinates.
uniform vec2 uOrigin;
// Physical pixels per logical unit along x and y.
uniform vec2 uScale;
// Main island body rect in physical pixels: (left, top, width, height).
uniform vec4 uBody;
// Main body corner radius (physical px) and bubble corner radius (physical px).
uniform float uRadius;
uniform float uBubbleRadius;
// 0.0 = floating superellipse island, 1.0 = top-edge concave-ear notch.
uniform float uNotch;
// Up to 2 split bubbles in physical pixels: (left, top, size, neck 0..1).
// size <= 0 disables the bubble.
uniform vec4 uDrop0;
uniform vec4 uDrop1;
// Fill color (straight RGBA).
uniform vec4 uFill;
// Outer/inner perimeter edge color (straight RGBA) and width in physical px.
uniform vec4 uEdgeColor;
uniform float uEdgeWidth;
// Hover cursor sheen: center (physical px), radius (physical px), color (straight RGBA).
uniform vec2 uSheenCenter;
uniform float uSheenRadius;
uniform vec4 uSheenColor;
// Pass mode: 0.0 = fill + sheen + rim, 1.0 = fill + sheen only, 2.0 = rim only.
uniform float uMode;

out vec4 fragColor;

float sdSuperellipseBox(vec2 p, vec2 topLeft, vec2 sz, float r) {
  vec2 hs = sz * 0.5;
  float cr = clamp(r, 0.0, min(hs.x, hs.y));
  vec2 q = abs(p - (topLeft + hs)) - (hs - vec2(cr));
  if (cr <= 0.001) {
    return max(q.x, q.y);
  }
  if (q.x > 0.0 && q.y > 0.0) {
    vec2 u = q / cr;
    float un = u.x * u.x * u.x + u.y * u.y * u.y;
    float norm = pow(max(un, 1e-12), 1.0 / 3.0);
    float f = (norm - 1.0) * cr;
    vec2 grad = pow(max(un, 1e-12), -2.0 / 3.0) * vec2(u.x * u.x, u.y * u.y);
    float g = max(length(grad), 1e-4);
    return f / g;
  }
  return max(q.x, q.y) - cr;
}

float sdNotch(vec2 p, vec2 topLeft, vec2 sz, float r) {
  float cr = clamp(r, 0.0, min(sz.x, sz.y) * 0.5);
  float flare = min(14.0 * min(uScale.x, uScale.y), min(sz.y * 0.48, cr * 0.65 + 4.0 * min(uScale.x, uScale.y)));
  // Main notch column with rounded bottom corners and flat top at topLeft.y.
  float left = topLeft.x;
  float right = topLeft.x + sz.x;
  float top = topLeft.y;
  float bottom = topLeft.y + sz.y;

  // Distance to bottom-rounded box extending upward past topLeft.y.
  vec2 hs = vec2(sz.x * 0.5, sz.y * 0.5);
  vec2 center = vec2(left + hs.x, top + hs.y);
  vec2 rel = p - center;
  float dBody;
  if (rel.y <= 0.0) {
    // Upper half: straight vertical walls, flat top.
    vec2 q = vec2(abs(rel.x) - hs.x, -rel.y - hs.y);
    dBody = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0);
  } else {
    // Lower half: rounded bottom corners (quadratic/circular match).
    vec2 q = vec2(abs(rel.x) - (hs.x - cr), rel.y - (hs.y - cr));
    dBody = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - cr;
  }

  // Concave top-ear fillets on left and right: box [left-flare, right+flare] x [top, top+flare]
  // minus two ear circles centered at (left-flare, top+flare) and (right+flare, top+flare).
  if (flare > 0.5) {
    vec2 earBoxHs = vec2(hs.x + flare, flare * 0.5);
    vec2 earBoxCenter = vec2(center.x, top + flare * 0.5);
    vec2 qe = abs(p - earBoxCenter) - earBoxHs;
    float dEarStrip = length(max(qe, vec2(0.0))) + min(max(qe.x, qe.y), 0.0);
    float dLeftCircle = length(p - vec2(left - flare, top + flare)) - flare;
    float dRightCircle = length(p - vec2(right + flare, top + flare)) - flare;
    float dEars = max(dEarStrip, max(-dLeftCircle, -dRightCircle));
    return min(dBody, dEars);
  }
  return dBody;
}

float sminPoly(float a, float b, float k) {
  if (k <= 0.001) {
    return min(a, b);
  }
  float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
  return mix(b, a, h) - k * h * (1.0 - h);
}

float sdIsland(vec2 p) {
  float d = uNotch > 0.5
      ? sdNotch(p, uBody.xy, uBody.zw, uRadius)
      : sdSuperellipseBox(p, uBody.xy, uBody.zw, uRadius);

  if (uDrop0.z > 0.5) {
    float db = sdSuperellipseBox(p, uDrop0.xy, vec2(uDrop0.z), uBubbleRadius);
    float k = clamp(uDrop0.w, 0.0, 1.0) * uBubbleRadius * 0.85;
    d = sminPoly(d, db, k);
  }
  if (uDrop1.z > 0.5) {
    float db = sdSuperellipseBox(p, uDrop1.xy, vec2(uDrop1.z), uBubbleRadius);
    float k = clamp(uDrop1.w, 0.0, 1.0) * uBubbleRadius * 0.85;
    d = sminPoly(d, db, k);
  }
  return d;
}

void main() {
  vec2 pos = (FlutterFragCoord().xy - uOrigin) * uScale;
  float d = sdIsland(pos);

  // Match Canvas stroked perimeter: stroke centered on d = 0 ([-halfW, +halfW]).
  float halfW = max(uEdgeWidth, 0.0) * 0.5;
  float outerEdgeMask = 1.0;
  if (uNotch > 0.5 && uDrop0.z <= 0.5 && uDrop1.z <= 0.5) {
    // Open top screen-bezel edge in notch mode.
    outerEdgeMask = clamp((pos.y - (uBody.y + 0.5)) / max(uEdgeWidth, 1.0), 0.0, 1.0);
  }

  float fillCov = clamp(0.5 - d, 0.0, 1.0);
  float rimCov = 0.0;
  if (uEdgeWidth > 0.0 && uEdgeColor.a > 0.0) {
    rimCov = clamp(0.5 - (d - halfW), 0.0, 1.0) -
        clamp(0.5 - (d + halfW), 0.0, 1.0);
    rimCov = clamp(rimCov, 0.0, 1.0) * outerEdgeMask;
  }

  // Rim-only overlay pass (drawn above inset-clipped content).
  if (uMode > 1.5) {
    float ra = rimCov * uEdgeColor.a;
    fragColor = vec4(uEdgeColor.rgb * ra, ra);
    return;
  }

  // Fill + optional hover cursor sheen.
  vec4 col = vec4(0.0);
  if (fillCov > 0.0) {
    vec4 base = vec4(uFill.rgb * uFill.a, uFill.a);
    if (uSheenColor.a > 0.001 && uSheenRadius > 0.5) {
      float sd = length(pos - uSheenCenter) / uSheenRadius;
      float st = clamp(1.0 - sd, 0.0, 1.0);
      float sa = uSheenColor.a * st;
      vec4 sheen = vec4(uSheenColor.rgb * sa, sa);
      base = sheen + base * (1.0 - sa);
    }
    col = base * fillCov;
  }

  // Fill-only pass.
  if (uMode > 0.5) {
    fragColor = col;
    return;
  }

  // Combined fill + sheen + rim pass (default).
  if (rimCov > 0.0) {
    float ra = rimCov * uEdgeColor.a;
    vec4 rim = vec4(uEdgeColor.rgb * ra, ra);
    col = rim + col * (1.0 - ra);
  }

  fragColor = col;
}
