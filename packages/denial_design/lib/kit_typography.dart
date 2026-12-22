import 'dart:math' as math;

import 'kit_style.dart';
import 'package:flutter/widgets.dart';

/// Custom [TextScaler] that enforces a physical-pixel legibility floor on
/// `@1x` non-HiDPI displays (`dpr * effectiveScale <= 1.15`) while leaving
/// `@1.25x` / `@1.5x` / `@2x` HiDPI screens 100% untouched.
///
/// Composes cleanly with any upstream user [TextScaler] (e.g. `textScale`).
@immutable
class KitReadableTextScaler extends TextScaler {
  const KitReadableTextScaler({
    required this.base,
    required this.physicalScale,
  });

  final TextScaler base;
  final double physicalScale;

  /// True when the active display is effectively `@1x` (`<= 1.15` physical
  /// pixels per logical pt), where sub-12px CJK/Latin strokes blur.
  static bool isLowDpi(double physScale) => physScale > 0 && physScale <= 1.15;

  /// Computes the readable logical font size on the active display.
  static double floorLogicalSize(
    double logicalSize, {
    required double physicalScale,
  }) {
    if (!isLowDpi(physicalScale)) return logicalSize;
    if (logicalSize >= 12.0) return logicalSize;
    if (logicalSize >= 10.25) return 12.0;
    if (logicalSize >= 8.0) return math.max(logicalSize, 11.0);
    return logicalSize;
  }

  @override
  double scale(double fontSize) {
    final baseScaled = base.scale(fontSize);
    return floorLogicalSize(baseScaled, physicalScale: physicalScale);
  }

  @override
  double get textScaleFactor => base.scale(14.0) / 14.0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is KitReadableTextScaler &&
          other.base == base &&
          (other.physicalScale - physicalScale).abs() < 0.01;

  @override
  int get hashCode => Object.hash(base, (physicalScale * 100).round());
}

/// Type for the menu bar and its panels.
///
/// Typographic scale draws the bar at 14 pt (menu titles, clock) and the dropdown at
/// 13 pt with a 12 pt shortcut column. The family comes from the look: the
/// shell's own; Inter, vendored under `assets/` so the macOS look keeps its
/// proportions without shipping SF Pro; or JetBrains Mono, which the SDK
/// bundles for its own system bar, for a look set in fixed-width type. The
/// fallback families carry Chinese under every one of them.
abstract final class KitTypography {
  static const List<String> _fallback = <String>[
    'Source Han Sans CN',
    'Noto Sans CJK SC',
  ];

  static TextStyle _style(
    double size,
    FontWeight weight, {
    double spacing = 0,
  }) => TextStyle(
    // Without a family the text takes the shell's own, from the default
    // text style it is built under.
    fontFamily: kitStyle.value.fontFamily,
    package: kitStyle.value.fontFamily == null
        ? null
        : kitStyle.value.fontPackage,
    fontFamilyFallback: _fallback,
    fontSize: size * kitStyle.value.fontScale,
    fontWeight: kitStyle.value.weight(weight),
    height: 1.2,
    letterSpacing: spacing,
    leadingDistribution: TextLeadingDistribution.even,
    decoration: TextDecoration.none,
  );

  /// The look's family and scale and nothing else, for text that keeps the
  /// line height of the text style it is built under.
  static TextStyle bare(double size, FontWeight weight) => TextStyle(
    fontFamily: kitStyle.value.fontFamily,
    package: kitStyle.value.fontFamily == null
        ? null
        : kitStyle.value.fontPackage,
    fontFamilyFallback: _fallback,
    fontSize: size * kitStyle.value.fontScale,
    fontWeight: kitStyle.value.weight(weight),
  );

  static double get _barSize => kitStyle.value.chrome.barFontSize ?? 14.0;

  /// A menu bar title (`13` pt on macOS, `14` pt on classic bars).
  static TextStyle get item => _style(_barSize, FontWeight.w400);

  /// The active app's name: DemiBold matching system bar hierarchy and HIG.
  static TextStyle get appName => _style(_barSize, FontWeight.w600);

  /// The clock: DemiBold with `letterSpacing: 0.1`, and tabular digits so
  /// the row never jitters as the minute changes.
  static TextStyle get clock => _style(
    _barSize,
    FontWeight.w600,
    spacing: 0.1,
  ).copyWith(fontFeatures: const <FontFeature>[FontFeature.tabularFigures()]);

  /// A dropdown row (`13` pt).
  static TextStyle get menuRow => _style(13, FontWeight.w400);

  /// A dropdown row's shortcut column (`12` pt).
  static TextStyle get shortcut => _style(12, FontWeight.w400);

  /// Secondary text: dates, detail lines.
  static TextStyle get caption => _style(11, FontWeight.w400);

  /// A card or panel title.
  static TextStyle get title => _style(13, FontWeight.w600);

  /// A card's main value (a network name, a track title).
  static TextStyle get value => _style(13, FontWeight.w500);

  /// A small label under an icon in Control Centre.
  static TextStyle get cellLabel => _style(10, FontWeight.w400);

  /// The battery percentage in the bar (`12` pt).
  static TextStyle get batteryPercent => _style(12, FontWeight.w400);

  /// A popover section heading (`12` pt DemiBold).
  static TextStyle get section => _style(12, FontWeight.w600);

  /// The island's compact label.
  static TextStyle get islandLabel => _style(12, FontWeight.w500);

  /// The island's expanded title.
  static TextStyle get islandTitle => _style(14, FontWeight.w600);

  /// The island's expanded caption.
  static TextStyle get islandCaption => _style(11, FontWeight.w400);

  /// Numeric display inside a panel.
  static TextStyle get display => _style(26, FontWeight.w600);
}

/// Legacy alias retained while callers migrate from `BarType` to [KitTypography].
typedef BarType = KitTypography;
