/// Pure-Dart seed-hex to [KitPalette] derivation for dynamic wallpaper backends
/// that publish a `dominantColorHex` without going through image decoding.
library;

import 'dart:math' as math;

import '../kit_palette.dart';

/// Builds a readable dark + light [KitPalette] from a `#rrggbb` seed hex, or
/// returns `null` if [hex] is not a valid 6-digit RGB string.
KitPalette? kitPaletteFromSeedHex(
  String? hex, {
  String id = 'dynamic_wallpaper',
  String label = 'Dynamic Wallpaper',
}) {
  final rgb = kitParseRgb(hex?.trim());
  if (rgb == null) return null;

  final r = ((rgb >> 16) & 0xff) / 255.0;
  final g = ((rgb >> 8) & 0xff) / 255.0;
  final b = (rgb & 0xff) / 255.0;
  final (h, s, _) = _rgbToHsl(r, g, b);

  // Dark tones: deep subtly tinted surfaces + crisp bright accent.
  final tintS = (s * 0.28).clamp(0.04, 0.24);
  final darkBg = _hslToRgbInt(h, tintS, 0.09);
  final darkSurface = _hslToRgbInt(h, tintS, 0.13);
  final darkRaised = _hslToRgbInt(h, tintS, 0.19);
  final darkOutline = _hslToRgbInt(h, tintS, 0.30);
  final darkAccent = _hslToRgbInt(h, s.clamp(0.38, 0.82), 0.68);
  final darkOnAccent = _relativeLuminance(darkAccent) > 0.38
      ? 0x0f1216
      : 0xf7f9fc;

  // Light tones: airy subtly tinted paper + saturated readable accent.
  final lightTintS = (s * 0.20).clamp(0.03, 0.18);
  final lightBg = _hslToRgbInt(h, lightTintS, 0.96);
  final lightSurface = _hslToRgbInt(h, lightTintS, 0.99);
  final lightRaised = _hslToRgbInt(h, lightTintS, 0.92);
  final lightOutline = _hslToRgbInt(h, lightTintS, 0.78);
  final lightAccent = _hslToRgbInt(h, s.clamp(0.42, 0.85), 0.42);
  final lightOnAccent = _relativeLuminance(lightAccent) > 0.42
      ? 0x111418
      : 0xffffff;

  return KitPalette(
    id: id,
    label: label,
    dark: KitTones(
      background: darkBg,
      surface: darkSurface,
      raised: darkRaised,
      text: 0xf2f4f8,
      subtext: 0xb8c0cc,
      faint: 0x7e8896,
      outline: darkOutline,
      accent: darkAccent,
      onAccent: darkOnAccent,
    ),
    light: KitTones(
      background: lightBg,
      surface: lightSurface,
      raised: lightRaised,
      text: 0x15181e,
      subtext: 0x4b5362,
      faint: 0x7a8394,
      outline: lightOutline,
      accent: lightAccent,
      onAccent: lightOnAccent,
    ),
  );
}

(double, double, double) _rgbToHsl(double r, double g, double b) {
  final maxC = math.max(r, math.max(g, b));
  final minC = math.min(r, math.min(g, b));
  final l = (maxC + minC) / 2.0;
  final d = maxC - minC;
  if (d < 1e-6) return (0.0, 0.0, l);
  final s = l > 0.5 ? d / (2.0 - maxC - minC) : d / (maxC + minC);
  double h;
  if (maxC == r) {
    h = (g - b) / d + (g < b ? 6.0 : 0.0);
  } else if (maxC == g) {
    h = (b - r) / d + 2.0;
  } else {
    h = (r - g) / d + 4.0;
  }
  return (h / 6.0, s.clamp(0.0, 1.0), l.clamp(0.0, 1.0));
}

int _hslToRgbInt(double h, double s, double l) {
  double hue2rgb(double p, double q, double t) {
    var tt = t;
    if (tt < 0) tt += 1;
    if (tt > 1) tt -= 1;
    if (tt < 1 / 6) return p + (q - p) * 6 * tt;
    if (tt < 1 / 2) return q;
    if (tt < 2 / 3) return p + (q - p) * (2 / 3 - tt) * 6;
    return p;
  }

  double r, g, b;
  if (s < 1e-6) {
    r = g = b = l;
  } else {
    final q = l < 0.5 ? l * (1 + s) : l + s - l * s;
    final p = 2 * l - q;
    r = hue2rgb(p, q, h + 1 / 3);
    g = hue2rgb(p, q, h);
    b = hue2rgb(p, q, h - 1 / 3);
  }
  final ri = (r.clamp(0.0, 1.0) * 255).round();
  final gi = (g.clamp(0.0, 1.0) * 255).round();
  final bi = (b.clamp(0.0, 1.0) * 255).round();
  return (ri << 16) | (gi << 8) | bi;
}

double _relativeLuminance(int rgb) {
  double chan(int v) {
    final c = v / 255.0;
    return c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * chan((rgb >> 16) & 0xff) +
      0.7152 * chan((rgb >> 8) & 0xff) +
      0.0722 * chan(rgb & 0xff);
}
