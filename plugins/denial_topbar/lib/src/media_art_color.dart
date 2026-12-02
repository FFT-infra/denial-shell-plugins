import 'dart:math' as math;
import 'dart:typed_data';

/// Extracts a vibrant, legible ARGB accent color (0xFFRRGGBB) from raw RGBA8888
/// pixel bytes of downsampled album artwork, or returns `null` if the artwork
/// is empty or nearly monochrome.
///
/// Kept free of `dart:ui` / Flutter so it runs in pure Dart unit tests.
int? extractVibrantAccentArgb(Uint8List rgba) {
  if (rgba.length < 4) return null;
  double sumR = 0;
  double sumG = 0;
  double sumB = 0;
  double totalWeight = 0;

  for (var i = 0; i + 3 < rgba.length; i += 4) {
    final a = rgba[i + 3];
    if (a < 160) continue;
    final r = rgba[i] / 255.0;
    final g = rgba[i + 1] / 255.0;
    final b = rgba[i + 2] / 255.0;
    final maxC = math.max(r, math.max(g, b));
    final minC = math.min(r, math.min(g, b));
    final delta = maxC - minC;
    final lum = (maxC + minC) * 0.5;
    if (delta < 0.08) continue;
    final sat = lum > 0.5
        ? delta / math.max(0.0001, 2.0 - maxC - minC)
        : delta / math.max(0.0001, maxC + minC);
    if (sat < 0.16) continue;
    // Prefer rich, mid-bright chromatic pixels; down-weight near-black/near-white.
    final lumWeight = 1.0 - (lum - 0.52).abs() * 1.4;
    if (lumWeight <= 0.05) continue;
    final weight = sat * sat * lumWeight;
    sumR += r * weight;
    sumG += g * weight;
    sumB += b * weight;
    totalWeight += weight;
  }

  if (totalWeight <= 0.001) return null;
  final avgR = (sumR / totalWeight).clamp(0.0, 1.0);
  final avgG = (sumG / totalWeight).clamp(0.0, 1.0);
  final avgB = (sumB / totalWeight).clamp(0.0, 1.0);

  // Convert to HSL and lift saturation/lightness into an optical range that
  // stays crisp on dark Dynamic Island glass.
  final maxC = math.max(avgR, math.max(avgG, avgB));
  final minC = math.min(avgR, math.min(avgG, avgB));
  final delta = maxC - minC;
  var lum = (maxC + minC) * 0.5;
  var sat = delta <= 1e-5
      ? 0.0
      : (lum > 0.5 ? delta / (2.0 - maxC - minC) : delta / (maxC + minC));
  if (sat < 0.14) return null;

  double hue;
  if (delta <= 1e-5) {
    hue = 0;
  } else if (maxC == avgR) {
    hue = ((avgG - avgB) / delta + (avgG < avgB ? 6 : 0)) / 6.0;
  } else if (maxC == avgG) {
    hue = ((avgB - avgR) / delta + 2) / 6.0;
  } else {
    hue = ((avgR - avgG) / delta + 4) / 6.0;
  }

  sat = sat.clamp(0.56, 0.88);
  lum = lum.clamp(0.58, 0.72);

  final q = lum < 0.5 ? lum * (1.0 + sat) : lum + sat - lum * sat;
  final p = 2.0 * lum - q;
  double channel(double t) {
    var x = t;
    if (x < 0) x += 1;
    if (x > 1) x -= 1;
    if (x < 1 / 6) return p + (q - p) * 6 * x;
    if (x < 1 / 2) return q;
    if (x < 2 / 3) return p + (q - p) * (2 / 3 - x) * 6;
    return p;
  }

  final outR = (channel(hue + 1 / 3) * 255).round().clamp(0, 255);
  final outG = (channel(hue) * 255).round().clamp(0, 255);
  final outB = (channel(hue - 1 / 3) * 255).round().clamp(0, 255);
  return 0xff000000 | (outR << 16) | (outG << 8) | outB;
}
