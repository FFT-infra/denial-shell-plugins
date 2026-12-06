/// Pure-Dart CAM16/HCT Material 3 dynamic color scheme generator producing all
/// 26 semantic color roles from an arbitrary wallpaper seed RGB.
/// Kept free of Flutter imports so color/contrast math runs under standalone `dart`.
library;

import 'dart:math' as math;

/// Complete 26-role Material You / M3 scheme synthesized in HCT space.
class WallpaperHctScheme {
  const WallpaperHctScheme({
    required this.seedArgb,
    required this.dark,
    required this.hue,
    required this.chroma,
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.secondary,
    required this.onSecondary,
    required this.secondaryContainer,
    required this.onSecondaryContainer,
    required this.tertiary,
    required this.onTertiary,
    required this.tertiaryContainer,
    required this.onTertiaryContainer,
    required this.surface,
    required this.surfaceDim,
    required this.surfaceBright,
    required this.surfaceContainerLowest,
    required this.surfaceContainerLow,
    required this.surfaceContainer,
    required this.surfaceContainerHigh,
    required this.surfaceContainerHighest,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.outline,
    required this.outlineVariant,
    required this.error,
    required this.onError,
  });

  final int seedArgb;
  final bool dark;
  final double hue;
  final double chroma;

  final int primary;
  final int onPrimary;
  final int primaryContainer;
  final int onPrimaryContainer;
  final int secondary;
  final int onSecondary;
  final int secondaryContainer;
  final int onSecondaryContainer;
  final int tertiary;
  final int onTertiary;
  final int tertiaryContainer;
  final int onTertiaryContainer;
  final int surface;
  final int surfaceDim;
  final int surfaceBright;
  final int surfaceContainerLowest;
  final int surfaceContainerLow;
  final int surfaceContainer;
  final int surfaceContainerHigh;
  final int surfaceContainerHighest;
  final int onSurface;
  final int onSurfaceVariant;
  final int outline;
  final int outlineVariant;
  final int error;
  final int onError;

  Map<String, int> get roles => <String, int>{
    'primary': primary,
    'onPrimary': onPrimary,
    'primaryContainer': primaryContainer,
    'onPrimaryContainer': onPrimaryContainer,
    'secondary': secondary,
    'onSecondary': onSecondary,
    'secondaryContainer': secondaryContainer,
    'onSecondaryContainer': onSecondaryContainer,
    'tertiary': tertiary,
    'onTertiary': onTertiary,
    'tertiaryContainer': tertiaryContainer,
    'onTertiaryContainer': onTertiaryContainer,
    'surface': surface,
    'surfaceDim': surfaceDim,
    'surfaceBright': surfaceBright,
    'surfaceContainerLowest': surfaceContainerLowest,
    'surfaceContainerLow': surfaceContainerLow,
    'surfaceContainer': surfaceContainer,
    'surfaceContainerHigh': surfaceContainerHigh,
    'surfaceContainerHighest': surfaceContainerHighest,
    'onSurface': onSurface,
    'onSurfaceVariant': onSurfaceVariant,
    'outline': outline,
    'outlineVariant': outlineVariant,
    'error': error,
    'onError': onError,
  };

  /// Synthesizes a 26-role M3 scheme from [seedArgb] in CAM16/HCT space.
  factory WallpaperHctScheme.fromSeed(
    int seedArgb, {
    bool dark = true,
  }) {
    final hct = HctColor.fromArgb(seedArgb);
    final hue = hct.hue;
    final chroma = math.max(24.0, hct.chroma);

    int tone(double h, double c, double t) => HctColor.toArgb(h, c, t);

    final secHue = (hue + 14.0) % 360.0;
    final terHue = (hue + 60.0) % 360.0;
    final errHue = 25.0;

    final primaryTone = dark ? 80.0 : 40.0;
    final onPrimaryTone = dark ? 18.0 : 100.0;
    final primaryContainerTone = dark ? 28.0 : 90.0;
    final onPrimaryContainerTone = dark ? 92.0 : 10.0;

    final secondaryTone = dark ? 78.0 : 40.0;
    final onSecondaryTone = dark ? 18.0 : 100.0;
    final secondaryContainerTone = dark ? 28.0 : 90.0;
    final onSecondaryContainerTone = dark ? 92.0 : 12.0;

    final tertiaryTone = dark ? 80.0 : 40.0;
    final onTertiaryTone = dark ? 18.0 : 100.0;
    final tertiaryContainerTone = dark ? 28.0 : 90.0;
    final onTertiaryContainerTone = dark ? 92.0 : 12.0;

    final surfaceTone = dark ? 8.0 : 98.0;
    final surfaceDimTone = dark ? 6.0 : 88.0;
    final surfaceBrightTone = dark ? 24.0 : 99.0;
    final scLowestTone = dark ? 4.0 : 100.0;
    final scLowTone = dark ? 11.0 : 95.0;
    final scTone = dark ? 14.0 : 93.0;
    final scHighTone = dark ? 19.0 : 90.0;
    final scHighestTone = dark ? 24.0 : 87.0;

    final onSurfaceTone = dark ? 92.0 : 10.0;
    final onSurfaceVariantTone = dark ? 78.0 : 30.0;
    final outlineTone = dark ? 60.0 : 48.0;
    final outlineVariantTone = dark ? 30.0 : 80.0;

    final errorTone = dark ? 80.0 : 40.0;
    final onErrorTone = dark ? 18.0 : 100.0;

    return WallpaperHctScheme(
      seedArgb: seedArgb | 0xff000000,
      dark: dark,
      hue: hue,
      chroma: chroma,
      primary: tone(hue, chroma, primaryTone),
      onPrimary: _ensureContrast(
        tone(hue, math.min(chroma, 32), onPrimaryTone),
        tone(hue, chroma, primaryTone),
        minRatio: 4.5,
        preferLight: !dark,
      ),
      primaryContainer: tone(hue, math.max(24.0, chroma * 0.72), primaryContainerTone),
      onPrimaryContainer: _ensureContrast(
        tone(hue, math.min(chroma, 28), onPrimaryContainerTone),
        tone(hue, math.max(24.0, chroma * 0.72), primaryContainerTone),
        minRatio: 4.5,
        preferLight: dark,
      ),
      secondary: tone(secHue, math.max(18.0, chroma * 0.45), secondaryTone),
      onSecondary: _ensureContrast(
        tone(secHue, 20.0, onSecondaryTone),
        tone(secHue, math.max(18.0, chroma * 0.45), secondaryTone),
        minRatio: 4.5,
        preferLight: !dark,
      ),
      secondaryContainer: tone(secHue, math.max(16.0, chroma * 0.36), secondaryContainerTone),
      onSecondaryContainer: _ensureContrast(
        tone(secHue, 20.0, onSecondaryContainerTone),
        tone(secHue, math.max(16.0, chroma * 0.36), secondaryContainerTone),
        minRatio: 4.5,
        preferLight: dark,
      ),
      tertiary: tone(terHue, math.max(22.0, chroma * 0.55), tertiaryTone),
      onTertiary: _ensureContrast(
        tone(terHue, 20.0, onTertiaryTone),
        tone(terHue, math.max(22.0, chroma * 0.55), tertiaryTone),
        minRatio: 4.5,
        preferLight: !dark,
      ),
      tertiaryContainer: tone(terHue, math.max(18.0, chroma * 0.44), tertiaryContainerTone),
      onTertiaryContainer: _ensureContrast(
        tone(terHue, 20.0, onTertiaryContainerTone),
        tone(terHue, math.max(18.0, chroma * 0.44), tertiaryContainerTone),
        minRatio: 4.5,
        preferLight: dark,
      ),
      surface: tone(hue, 8.0, surfaceTone),
      surfaceDim: tone(hue, 8.0, surfaceDimTone),
      surfaceBright: tone(hue, 10.0, surfaceBrightTone),
      surfaceContainerLowest: tone(hue, 6.0, scLowestTone),
      surfaceContainerLow: tone(hue, 8.0, scLowTone),
      surfaceContainer: tone(hue, 9.0, scTone),
      surfaceContainerHigh: tone(hue, 10.0, scHighTone),
      surfaceContainerHighest: tone(hue, 11.0, scHighestTone),
      onSurface: _ensureContrast(
        tone(hue, 8.0, onSurfaceTone),
        tone(hue, 8.0, surfaceTone),
        minRatio: 7.0,
        preferLight: dark,
      ),
      onSurfaceVariant: _ensureContrast(
        tone(secHue, 12.0, onSurfaceVariantTone),
        tone(hue, 8.0, surfaceTone),
        minRatio: 4.5,
        preferLight: dark,
      ),
      outline: tone(secHue, 10.0, outlineTone),
      outlineVariant: tone(secHue, 10.0, outlineVariantTone),
      error: tone(errHue, 74.0, errorTone),
      onError: _ensureContrast(
        tone(errHue, 20.0, onErrorTone),
        tone(errHue, 74.0, errorTone),
        minRatio: 4.5,
        preferLight: !dark,
      ),
    );
  }
}

/// Computes WCAG 2.1 contrast ratio between [argbA] and [argbB] (`1.0 .. 21.0`).
double wcagContrastRatio(int argbA, int argbB) {
  final la = _relativeLuminance(argbA);
  final lb = _relativeLuminance(argbB);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

int _ensureContrast(
  int fgArgb,
  int bgArgb, {
  required double minRatio,
  required bool preferLight,
}) {
  if (wcagContrastRatio(fgArgb, bgArgb) >= minRatio) return fgArgb;
  var r = (fgArgb >> 16) & 0xff;
  var g = (fgArgb >> 8) & 0xff;
  var b = fgArgb & 0xff;
  final target = preferLight ? 255 : 0;
  for (var i = 1; i <= 20; i++) {
    final t = i / 20.0;
    final nr = (r + (target - r) * t).round().clamp(0, 255);
    final ng = (g + (target - g) * t).round().clamp(0, 255);
    final nb = (b + (target - b) * t).round().clamp(0, 255);
    final candidate = 0xff000000 | (nr << 16) | (ng << 8) | nb;
    if (wcagContrastRatio(candidate, bgArgb) >= minRatio) return candidate;
  }
  return preferLight ? 0xffffffff : 0xff000000;
}

double _relativeLuminance(int argb) {
  final r = _linearize((argb >> 16) & 0xff);
  final g = _linearize((argb >> 8) & 0xff);
  final b = _linearize(argb & 0xff);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

double _linearize(int channel) {
  final c = channel / 255.0;
  return c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
}

int _delinearize(double lin) {
  final c = lin <= 0.0
      ? 0.0
      : lin >= 1.0
      ? 1.0
      : (lin <= 0.0031308
            ? lin * 12.92
            : 1.055 * math.pow(lin, 1.0 / 2.4) - 0.055);
  return (c * 255.0).round().clamp(0, 255);
}

/// Pure-Dart CAM16 / HCT (Hue, Chroma, Tone L*) representation & solver.
class HctColor {
  const HctColor(this.hue, this.chroma, this.tone);

  final double hue;
  final double chroma;
  final double tone;

  /// Parses an sRGB ARGB integer into CAM16-inspired `(hue, chroma, tone)`.
  factory HctColor.fromArgb(int argb) {
    final lr = _linearize((argb >> 16) & 0xff);
    final lg = _linearize((argb >> 8) & 0xff);
    final lb = _linearize(argb & 0xff);

    // Linear sRGB -> CIE XYZ (D65, Y in 0..100).
    final x = 100.0 * (0.4124564 * lr + 0.3575761 * lg + 0.1804375 * lb);
    final y = 100.0 * (0.2126729 * lr + 0.7151522 * lg + 0.0721750 * lb);
    final z = 100.0 * (0.0193339 * lr + 0.1191920 * lg + 0.9503041 * lb);

    // CAM16 CAT16 cone responses -> opponent axes (a, b) & hue angle h.
    final rA = 0.401288 * x + 0.650173 * y - 0.051461 * z;
    final gA = -0.250268 * x + 1.204414 * y + 0.045854 * z;
    final bA = -0.002079 * x + 0.048952 * y + 0.953127 * z;

    final pR = _adapt(rA);
    final pG = _adapt(gA);
    final pB = _adapt(bA);

    final a = pR - (12.0 * pG) / 11.0 + pB / 11.0;
    final b = (pR + pG - 2.0 * pB) / 9.0;
    var hue = math.atan2(b, a) * 180.0 / math.pi;
    if (hue < 0) hue += 360.0;

    final tone = _yToLstar(y);
    final chroma = math.sqrt(a * a + b * b) * 1.48;
    return HctColor(hue, chroma, tone);
  }

  /// Solves sRGB ARGB inside the sRGB gamut for `(hue, chroma, tone)` via
  /// fast bounded OKLCH/L*-matching chroma bisection so colors stay smooth and
  /// never clip hue shifts harshly.
  static int toArgb(double hue, double chroma, double tone) {
    final targetTone = tone.clamp(0.0, 100.0).toDouble();
    if (targetTone <= 0.001) return 0xff000000;
    if (targetTone >= 99.999) return 0xffffffff;

    final hRad = (hue % 360.0) * math.pi / 180.0;
    final cosH = math.cos(hRad);
    final sinH = math.sin(hRad);

    int? inGamutArgb(double c) {
      final lOk = targetTone / 100.0;
      // Map CAM16-like chroma scale cleanly to OKLCH chroma (~0..0.32).
      final okC = (c / 340.0).clamp(0.0, 0.34);
      final okL = math.pow(lOk, 0.92).toDouble();
      final a = okC * cosH;
      final b = okC * sinH;

      final l_ = okL + 0.3963377774 * a + 0.2158037573 * b;
      final m_ = okL - 0.1055613458 * a - 0.0638541728 * b;
      final s_ = okL - 0.0894841775 * a - 1.2914855480 * b;

      final l = l_ * l_ * l_;
      final m = m_ * m_ * m_;
      final s = s_ * s_ * s_;

      final lr = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s;
      final lg = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s;
      final lb = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s;

      if (lr < -0.001 ||
          lr > 1.001 ||
          lg < -0.001 ||
          lg > 1.001 ||
          lb < -0.001 ||
          lb > 1.001) {
        return null;
      }
      final r = _delinearize(lr);
      final g = _delinearize(lg);
      final bb = _delinearize(lb);
      return 0xff000000 | (r << 16) | (g << 8) | bb;
    }

    final exact = inGamutArgb(chroma);
    if (exact != null) return exact;

    var lo = 0.0;
    var hi = chroma.clamp(0.0, 140.0).toDouble();
    var best = inGamutArgb(0.0) ?? 0xff808080;
    for (var i = 0; i < 14; i++) {
      final mid = (lo + hi) * 0.5;
      final hit = inGamutArgb(mid);
      if (hit != null) {
        best = hit;
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return best;
  }

  static double _adapt(double c) {
    final sign = c < 0 ? -1.0 : 1.0;
    final p = math.pow((c.abs() * 0.98) / 100.0, 0.42).toDouble();
    return sign * (400.0 * p) / (p + 27.13);
  }

  static double _yToLstar(double y) {
    final fy = y / 100.0;
    final t = fy > (216.0 / 24389.0)
        ? math.pow(fy, 1.0 / 3.0).toDouble()
        : (24389.0 / 27.0 * fy + 16.0) / 116.0;
    return (116.0 * t - 16.0).clamp(0.0, 100.0).toDouble();
  }
}
