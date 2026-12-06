/// Pure-Dart color temperature (Tanner Helland Kelvin-to-RGB), gamma, and
/// contrast `.cube` 3D LUT generator for compositor Night Light.
library;

import 'dart:math' as math;

/// Normalized RGB channel multipliers computed from Kelvin temperature.
typedef KelvinRgb = ({double r, double g, double b});

/// Computes physically inspired RGB multipliers for color temperature [kelvin]
/// clamped to `[1500, 6500]` K using Tanner Helland's approximation normalized
/// against 6500K daylight (`(1.0, 1.0, 1.0)`).
KelvinRgb kelvinToRgb(double kelvin) {
  final k = kelvin.clamp(1500.0, 6500.0);
  if ((k - 6500.0).abs() < 1.0) {
    return (r: 1.0, g: 1.0, b: 1.0);
  }
  final temp = k / 100.0;

  double r;
  double g;
  double b;
  if (temp <= 66.0) {
    r = 255.0;
    g = 99.4708025861 * math.log(temp) - 161.1195681661;
    if (temp <= 19.0) {
      b = 0.0;
    } else {
      b = 138.5177312231 * math.log(temp - 10.0) - 305.0447927307;
    }
  } else {
    r = 329.698727446 * math.pow(temp - 60.0, -0.1332047592);
    g = 288.1221695283 * math.pow(temp - 60.0, -0.0755148492);
    b = 255.0;
  }

  return (
    r: (r / 255.0).clamp(0.0, 1.0),
    g: (g / 255.0).clamp(0.0, 1.0),
    b: (b / 255.0).clamp(0.0, 1.0),
  );
}

double _shapeChannel(double v, double tint, double gamma, double contrast) {
  final g = gamma.clamp(0.5, 2.0);
  final c = contrast.clamp(0.5, 1.5);
  var out = math.pow(v.clamp(0.0, 1.0), 1.0 / g).toDouble();
  out = ((out - 0.5) * c + 0.5).clamp(0.0, 1.0);
  return (out * tint).clamp(0.0, 1.0);
}

/// Generates a standard `.cube` 3D LUT string of grid [size] (clamped `2..33`,
/// default `17`) applying Kelvin color temperature, [gamma], and [contrast].
String generateCubeLut({
  int size = 17,
  double kelvin = 4200.0,
  double gamma = 1.0,
  double contrast = 1.0,
  String title = 'Top Bar Night Light',
}) {
  final n = size.clamp(2, 33);
  final rgb = kelvinToRgb(kelvin);
  final out = StringBuffer()
    ..writeln('TITLE "$title"')
    ..writeln('DOMAIN_MIN 0.0 0.0 0.0')
    ..writeln('DOMAIN_MAX 1.0 1.0 1.0')
    ..writeln('LUT_3D_SIZE $n');
  final denom = (n - 1).toDouble();
  for (var b = 0; b < n; b++) {
    final bv = b / denom;
    final bs = _shapeChannel(bv, rgb.b, gamma, contrast).toStringAsFixed(6);
    for (var g = 0; g < n; g++) {
      final gv = g / denom;
      final gs = _shapeChannel(gv, rgb.g, gamma, contrast).toStringAsFixed(6);
      for (var r = 0; r < n; r++) {
        final rv = r / denom;
        final rs = _shapeChannel(rv, rgb.r, gamma, contrast).toStringAsFixed(6);
        out.writeln('$rs $gs $bs');
      }
    }
  }
  return out.toString();
}
