import 'dart:math' as math;
import 'dart:typed_data';

/// Average colour and texture-complexity sample of the wallpaper strip sitting
/// behind the top menu bar.
class KitBarBackdropSample {
  const KitBarBackdropSample({
    this.valid = false,
    this.red = 0,
    this.green = 0,
    this.blue = 0,
    this.detail = 0,
  });

  final bool valid;

  /// Mean sRGB channel values in `0..255`.
  final double red;
  final double green;
  final double blue;

  /// Mean neighbour-pixel greyscale difference across the downsampled strip.
  final double detail;
}

/// Adaptive foreground polarity and optional top protective gradient computed
/// from a [KitBarBackdropSample].
class KitBarBackdropStyle {
  const KitBarBackdropStyle({
    this.useLightForeground = false,
    this.gradientVisible = false,
    this.gradientArgb = 0x00000000,
  });

  /// True when white/light icons & text maintain better legibility over the
  /// sampled wallpaper strip.
  final bool useLightForeground;

  /// True when the strip is either visually busy (`detail >= 8.0`) or mid-tone
  /// enough to benefit from a soft top gradient behind the bar.
  final bool gradientVisible;

  /// ARGB32 colour for the top of the protective gradient (`0x4d000000` for
  /// light foreground, `0x73ffffff` for dark foreground, `0x00000000` when
  /// hidden).
  final int gradientArgb;

  @override
  bool operator ==(Object other) =>
      other is KitBarBackdropStyle &&
      other.useLightForeground == useLightForeground &&
      other.gradientVisible == gradientVisible &&
      other.gradientArgb == gradientArgb;

  @override
  int get hashCode =>
      Object.hash(useLightForeground, gradientVisible, gradientArgb);
}

/// WCAG-based top-bar backdrop analyser: samples the wallpaper strip behind
/// the bar, decides light vs dark foreground polarity at 3:1 contrast, and
/// enables a soft protective top gradient on busy or mid-tone wallpapers.
abstract final class KitBarBackdrop {
  static const int barHeight = 32;
  static const int gradientHeight = barHeight * 3;
  static const int sampleWidth = 256;
  static const double busyDetailThreshold = 8.0;
  static const double busyLightForegroundLuminance = 0.45;
  static const double paleLuminance = 0.6;

  /// WCAG 2.1 relative luminance of sRGB components in `0..255`.
  static double relativeLuminance(double red, double green, double blue) {
    double linear(double channel) {
      final v = (channel / 255.0).clamp(0.0, 1.0);
      return v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    }

    return 0.2126 * linear(red) +
        0.7152 * linear(green) +
        0.0722 * linear(blue);
  }

  /// Whether white foreground achieves at least a 3:1 WCAG contrast ratio
  /// against [luminance].
  static bool prefersWhite(double luminance) =>
      1.05 / (luminance + 0.05) >= 3.0;

  /// Builds a sample from a solid sRGB colour (`0..255` channels).
  static KitBarBackdropSample sampleColor({
    required double red,
    required double green,
    required double blue,
  }) => KitBarBackdropSample(
    valid: true,
    red: red.clamp(0.0, 255.0),
    green: green.clamp(0.0, 255.0),
    blue: blue.clamp(0.0, 255.0),
  );

  /// Samples an RGBA8888 pixel buffer ([rgba], length `width * height * 4`)
  /// representing the top strip behind the bar.
  static KitBarBackdropSample sampleRgbaStrip({
    required Uint8List rgba,
    required int width,
    required int height,
  }) {
    if (width <= 0 || height <= 0 || rgba.length < width * height * 4) {
      return const KitBarBackdropSample();
    }
    final stepX = math.max(1, (width / sampleWidth).floor());
    final sampledW = (width + stepX - 1) ~/ stepX;
    var redSum = 0;
    var greenSum = 0;
    var blueSum = 0;
    var detailSum = 0;
    var detailCount = 0;
    var pixelCount = 0;
    Int32List? prevRowGrey;

    for (var y = 0; y < height; y++) {
      final rowGrey = Int32List(sampledW);
      var sx = 0;
      for (var x = 0; x < width; x += stepX) {
        final offset = (y * width + x) * 4;
        final r = rgba[offset];
        final g = rgba[offset + 1];
        final b = rgba[offset + 2];
        redSum += r;
        greenSum += g;
        blueSum += b;
        final luma = (r * 11 + g * 16 + b * 5) >> 5;
        rowGrey[sx] = luma;
        if (sx > 0) {
          detailSum += (luma - rowGrey[sx - 1]).abs();
          detailCount++;
        }
        if (prevRowGrey != null) {
          detailSum += (luma - prevRowGrey[sx]).abs();
          detailCount++;
        }
        sx++;
        pixelCount++;
      }
      prevRowGrey = rowGrey;
    }

    if (pixelCount == 0) return const KitBarBackdropSample();
    return KitBarBackdropSample(
      valid: true,
      red: redSum / pixelCount,
      green: greenSum / pixelCount,
      blue: blueSum / pixelCount,
      detail: detailCount > 0 ? detailSum / detailCount : 0.0,
    );
  }

  /// Derives foreground polarity and top protective gradient from [sample].
  static KitBarBackdropStyle styleForSample(KitBarBackdropSample sample) {
    if (!sample.valid) return const KitBarBackdropStyle();
    final luminance = relativeLuminance(sample.red, sample.green, sample.blue);
    final bool useLight;
    final bool gradientVisible;
    if (sample.detail >= busyDetailThreshold) {
      useLight = luminance < busyLightForegroundLuminance;
      gradientVisible = true;
    } else {
      useLight = prefersWhite(luminance);
      gradientVisible = !useLight && luminance < paleLuminance;
    }
    final gradientArgb = !gradientVisible
        ? 0x00000000
        : (useLight ? 0x4d000000 : 0x73ffffff);
    return KitBarBackdropStyle(
      useLightForeground: useLight,
      gradientVisible: gradientVisible,
      gradientArgb: gradientArgb,
    );
  }

  /// macOS-tuned menu-bar foreground polarity and soft top protective gradient.
  ///
  /// Real macOS strongly favours crisp white menu-bar glyphs (with a subtle
  /// drop shadow) across dark, mid-tone, and busy wallpapers, switching to
  /// black only when the sampled wallpaper strip behind the bar is genuinely
  /// bright and calm.
  static KitBarBackdropStyle macStyleForSample(KitBarBackdropSample sample) {
    if (!sample.valid) {
      return const KitBarBackdropStyle(useLightForeground: true);
    }
    final luminance = relativeLuminance(sample.red, sample.green, sample.blue);
    final busy = sample.detail >= busyDetailThreshold;
    final useLight = luminance <= 0.44 || (busy && luminance <= 0.56);
    final gradientVisible =
        busy || (luminance > 0.14 && luminance < (useLight ? 0.58 : 0.72));
    return KitBarBackdropStyle(
      useLightForeground: useLight,
      gradientVisible: gradientVisible,
      gradientArgb: !gradientVisible
          ? 0x00000000
          : (useLight ? 0x3d000000 : 0x4dffffff),
    );
  }

  /// Alpha-composites a translucent [overlay] (`alpha` in 0..1) over [under]
  /// in sRGB space and returns a sample representing the perceived backdrop.
  static KitBarBackdropSample compositeOverSample({
    required double overlayRed,
    required double overlayGreen,
    required double overlayBlue,
    required double overlayAlpha,
    required KitBarBackdropSample under,
  }) {
    final a = overlayAlpha.clamp(0.0, 1.0);
    if (!under.valid || a >= 0.999) {
      return sampleColor(
        red: overlayRed,
        green: overlayGreen,
        blue: overlayBlue,
      );
    }
    final inv = 1.0 - a;
    return KitBarBackdropSample(
      valid: true,
      red: (overlayRed * a + under.red * inv).clamp(0.0, 255.0),
      green: (overlayGreen * a + under.green * inv).clamp(0.0, 255.0),
      blue: (overlayBlue * a + under.blue * inv).clamp(0.0, 255.0),
      detail: under.detail * inv,
    );
  }
}
