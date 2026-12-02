/// Canonical Rec. 709 luminance and icon tint / desaturation color matrices.
///
/// Pure Dart (no Flutter import) so color math tests run directly under `dart`.
library;

/// Rec. 709 luminance coefficients.
const double kitLumaR = 0.2126;
const double kitLumaG = 0.7152;
const double kitLumaB = 0.0722;

/// Normalized Rec. 709 luminance in `0..1` for normalized RGB channels (`0..1`).
double kitRec709Luminance(double r, double g, double b) =>
    r * kitLumaR + g * kitLumaG + b * kitLumaB;

/// Whether a color with normalized channels (`0..1`) reads as light.
bool kitIsLightRgb(double r, double g, double b, {double threshold = 0.5}) =>
    kitRec709Luminance(r, g, b) > threshold;

/// 4×5 color matrix that desaturates by [amount] (`0` = identity, `1` = full
/// Rec. 709 grayscale) while preserving alpha.
List<double> kitDesaturateMatrix(double amount) {
  final t = amount.clamp(0.0, 1.0).toDouble();
  final keep = 1.0 - t;
  final sr = kitLumaR * t;
  final sg = kitLumaG * t;
  final sb = kitLumaB * t;
  return <double>[
    keep + sr, sg, sb, 0, 0,
    sr, keep + sg, sb, 0, 0,
    sr, sg, keep + sb, 0, 0,
    0, 0, 0, 1, 0,
  ];
}

/// 4×5 color matrix that blends original RGB with a luminance-scaled tint
/// (`tintR`, `tintG`, `tintB` in `0..1`) at [amount] (`0..1`), preserving alpha.
///
/// Used by both Dock icon tinting and TopBar monochrome tray icons.
List<double> kitTintMatrix({
  required double tintR,
  required double tintG,
  required double tintB,
  required double amount,
}) {
  final t = amount.clamp(0.0, 1.0).toDouble();
  final keep = 1.0 - t;
  return <double>[
    keep + t * tintR * kitLumaR, t * tintR * kitLumaG, t * tintR * kitLumaB, 0, 0,
    t * tintG * kitLumaR, keep + t * tintG * kitLumaG, t * tintG * kitLumaB, 0, 0,
    t * tintB * kitLumaR, t * tintB * kitLumaG, keep + t * tintB * kitLumaB, 0, 0,
    0, 0, 0, 1, 0,
  ];
}

/// 4×5 color matrix that converts full-color icons into clean Rec. 709
/// monochrome (optionally blended toward an accent ink) while preserving
/// internal luminance contrast and scaling alpha by [alpha].
List<double> kitMonochromeTintMatrix({
  required double r,
  required double g,
  required double b,
  double alpha = 1.0,
  bool accentTint = false,
}) {
  if (!accentTint) {
    return <double>[
      kitLumaR, kitLumaG, kitLumaB, 0, 0,
      kitLumaR, kitLumaG, kitLumaB, 0, 0,
      kitLumaR, kitLumaG, kitLumaB, 0, 0,
      0, 0, 0, alpha, 0,
    ];
  }
  const keep = 0.45;
  const tint = 0.55;
  return <double>[
    kitLumaR * (keep + tint * r), kitLumaG * (keep + tint * r), kitLumaB * (keep + tint * r), 0, 0,
    kitLumaR * (keep + tint * g), kitLumaG * (keep + tint * g), kitLumaB * (keep + tint * g), 0, 0,
    kitLumaR * (keep + tint * b), kitLumaG * (keep + tint * b), kitLumaB * (keep + tint * b), 0, 0,
    0, 0, 0, alpha, 0,
  ];
}

/// 4×5 color matrix that recolors every opaque pixel to `(r, g, b)` (0..255)
/// while keeping its alpha channel intact (macOS template / monochrome glyph).
List<double> kitTemplateMatrix(double r255, double g255, double b255) =>
    <double>[
      0, 0, 0, 0, r255,
      0, 0, 0, 0, g255,
      0, 0, 0, 0, b255,
      0, 0, 0, 1, 0,
    ];

/// 4×5 color matrix that transforms full-color application icons into macOS 26
/// Tahoe Clear/Glass monochrome crystal tones (cool frosted silver in Light
/// mode, smoked dark graphite crystal in Dark mode) while preserving alpha.
List<double> kitGlassIconMatrix({required bool dark}) {
  final double desat = dark ? 0.94 : 0.92;
  final double keep = 1.0 - desat;
  final double scale = dark ? 0.64 : 0.78;
  final double sr = kitLumaR * desat * scale;
  final double sg = kitLumaG * desat * scale;
  final double sb = kitLumaB * desat * scale;
  final double k = keep * scale;
  final double br = dark ? 24.0 : 46.0;
  final double bg = dark ? 26.0 : 48.0;
  final double bb = dark ? 32.0 : 54.0;
  return <double>[
    k + sr, sg, sb, 0, br,
    sr, k + sg, sb, 0, bg,
    sr, sg, k + sb, 0, bb,
    0, 0, 0, 1, 0,
  ];
}
