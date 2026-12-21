/// Pure-Dart notification banner routing policy and display-adaptive macOS
/// Liquid Glass banner geometry shared across the top-right banner host,
/// Dynamic Island, and Notification Settings UI.
///
/// Baseline metrics (`scale = 1.0` at `2560 x 1440 pt`) are calibrated directly
/// from live `macOS` `NotificationCenter` `AXUIElement`
/// frames (`w=344`, 2-line `h=58`, 3-line `h=75`, stack gap `6.0`, padding
/// `10/12/15/13`, `textX=58`, `textW=271`, `lineH=16`, `lineGap=1`).
library;

import 'dart:math' as math;

/// Where transient desktop notification banners should appear.
enum KitNotificationDeliveryMode {
  /// macOS default: all desktop notification banners appear in the top-right
  /// Liquid Glass banner stack while the Dynamic Island remains focused on
  /// Live Activities (media, lyrics, timer, drop shelf, charging, recording).
  topRight('top_right'),

  /// Hybrid: critical / urgent notifications surface in the Dynamic Island
  /// (when visible on top bar), while normal notifications stay in the
  /// top-right macOS banner stack.
  criticalInIsland('critical_in_island'),

  /// Island-first: all desktop notification banners route to the Dynamic Island
  /// whenever the Island is present on the top bar, falling back cleanly to the
  /// top-right banner stack when the Island is hidden or disabled.
  island('island');

  const KitNotificationDeliveryMode(this.key);

  final String key;

  static KitNotificationDeliveryMode fromKey(Object? raw) {
    if (raw is String) {
      for (final value in values) {
        if (value.key == raw) return value;
      }
    }
    return KitNotificationDeliveryMode.topRight;
  }
}

/// Resolved single presentation surface for a live notification banner.
enum KitNotificationTarget { topRight, island }

/// Resolves the single authoritative surface for a desktop notification banner.
///
/// Invariants:
/// - Always returns exactly one target (never both).
/// - In [KitNotificationDeliveryMode.topRight], notifications never route to
///   the Dynamic Island.
/// - In [KitNotificationDeliveryMode.criticalInIsland], only critical
///   notifications route to the Island (when present & permitted), while all
///   normal/low notifications route to the top-right banner stack.
/// - In [KitNotificationDeliveryMode.island], notifications route to the Island
///   when present & permitted, and fall back to the top-right banner stack when
///   the Island is absent (for example in fullscreen, side-bar layout, or when
///   the Island is switched off) so alerts are never silently dropped.
KitNotificationTarget resolveNotificationBannerTarget({
  required KitNotificationDeliveryMode mode,
  required bool islandPresent,
  required bool islandNotificationsAllowed,
  required bool isCritical,
}) {
  final canUseIsland = islandPresent && islandNotificationsAllowed;
  return switch (mode) {
    KitNotificationDeliveryMode.topRight => KitNotificationTarget.topRight,
    KitNotificationDeliveryMode.criticalInIsland =>
      (isCritical && canUseIsland)
          ? KitNotificationTarget.island
          : KitNotificationTarget.topRight,
    KitNotificationDeliveryMode.island =>
      canUseIsland
          ? KitNotificationTarget.island
          : KitNotificationTarget.topRight,
  };
}

/// Reference geometry constants calibrated from live `macOS` (`2560x1440`)
/// `NotificationCenter` `AXUIElement` frames (`0.5 pt` precision).
abstract final class MacNotificationBannerMetrics {
  static const double referenceWidth = 2560.0;
  static const double referenceHeight = 1440.0;

  static const double width = 344.0;
  static const double rightMargin = 16.0;
  static const double topGap = 16.0;
  static const double cornerRadius = 22.0;
  static const double stackGap = 6.0;
  static const double appIconSize = 38.0;
  static const double appIconRadius = 9.0;
  static const double iconTextGap = 10.0;
  static const double padLeft = 10.0;
  static const double padTop = 12.0;
  static const double padRight = 15.0;
  static const double padBottom = 13.0;
  static const double fontSize = 13.0;
  static const double lineHeightPx = 16.0;
  static const double lineGap = 1.0;
  static const double closeButtonSize = 20.0;
  static const int maxTitleLines = 2;
  static const int maxBodyLines = 4;
  static const int maxVisibleBanners = 3;
  static const int autoHideMs = 5000;
  static const int hoverResumeMs = 1800;
  static const double swipeDismissThreshold = 76.0;
}

/// Display-adapted macOS notification banner geometry for a concrete logical
/// output size (for example `1920x1080`, `2560x1440`, `3440x1440`, `3840x2160`).
class MacBannerGeometry {
  const MacBannerGeometry({
    required this.scale,
    required this.width,
    required this.rightMargin,
    required this.topGap,
    required this.stackGap,
    required this.cornerRadius,
    required this.appIconSize,
    required this.appIconRadius,
    required this.iconTextGap,
    required this.padLeft,
    required this.padTop,
    required this.padRight,
    required this.padBottom,
    required this.fontSize,
    required this.lineHeight,
    required this.lineGap,
    required this.closeButtonSize,
    required this.swipeDismissThreshold,
    required this.offscreenDx,
  });

  final double scale;
  final double width;
  final double rightMargin;
  final double topGap;
  final double stackGap;
  final double cornerRadius;
  final double appIconSize;
  final double appIconRadius;
  final double iconTextGap;
  final double padLeft;
  final double padTop;
  final double padRight;
  final double padBottom;
  final double fontSize;
  final double lineHeight;
  final double lineGap;
  final double closeButtonSize;
  final double swipeDismissThreshold;
  final double offscreenDx;
}

double _snapHalf(double value) => (value * 2.0).round() / 2.0;

/// Resolves display-adaptive macOS notification banner geometry for an output
/// of [logicalWidth] x [logicalHeight].
///
/// Uses a gentle perceptual power curve (`ratio^0.42`, clamped to `[0.84, 1.18]`)
/// anchored to `min(logicalWidth / 2560, logicalHeight / 1440)` so:
/// - `2560 x 1440` (27" 5K @ 2x / 2K) -> `scale = 1.00`, exact `344 pt` (`58 / 75 pt` h, `6 pt` gap)
/// - `1920 x 1080` (17.3" / 24" 1080p @ 1x) -> `scale ≈ 0.89`, sleek `305 px` (`52 / 67 px` h, `5.5 px` gap)
/// - `3440 x 1440` (34" ultrawide) -> height-anchored `scale = 1.00` (`344 px`, never bloated)
/// - `3840 x 2160` (4K @ 1x unscaled) -> `scale = 1.18` (`406 px`, readable)
MacBannerGeometry resolveMacBannerGeometry({
  required double logicalWidth,
  required double logicalHeight,
  double userScale = 1.0,
}) {
  final safeW = logicalWidth.isFinite && logicalWidth > 0.0
      ? logicalWidth
      : MacNotificationBannerMetrics.referenceWidth;
  final safeH = logicalHeight.isFinite && logicalHeight > 0.0
      ? logicalHeight
      : MacNotificationBannerMetrics.referenceHeight;
  final safeUser = userScale.isFinite && userScale > 0.0
      ? userScale.clamp(0.75, 1.5)
      : 1.0;

  final ratio = math.min(
    safeW / MacNotificationBannerMetrics.referenceWidth,
    safeH / MacNotificationBannerMetrics.referenceHeight,
  );
  final displayScale = math.pow(ratio.clamp(0.35, 2.5), 0.42).toDouble();
  final scale = (displayScale * safeUser).clamp(0.84, 1.24).toDouble();

  final maxAllowedWidth = math.max(240.0, safeW - 32.0);
  final width = math.min(
    maxAllowedWidth,
    (MacNotificationBannerMetrics.width * scale).roundToDouble(),
  );
  final rightMargin = _snapHalf(
    MacNotificationBannerMetrics.rightMargin * scale,
  );
  final topGap = _snapHalf(MacNotificationBannerMetrics.topGap * scale);
  final stackGap = _snapHalf(MacNotificationBannerMetrics.stackGap * scale);
  final cornerRadius = _snapHalf(
    MacNotificationBannerMetrics.cornerRadius * scale,
  );
  final appIconSize = (MacNotificationBannerMetrics.appIconSize * scale)
      .roundToDouble();
  final appIconRadius = _snapHalf(
    MacNotificationBannerMetrics.appIconRadius * scale,
  );
  final iconTextGap = _snapHalf(
    MacNotificationBannerMetrics.iconTextGap * scale,
  );
  final padLeft = _snapHalf(MacNotificationBannerMetrics.padLeft * scale);
  final padTop = _snapHalf(MacNotificationBannerMetrics.padTop * scale);
  final padRight = _snapHalf(MacNotificationBannerMetrics.padRight * scale);
  final padBottom = _snapHalf(MacNotificationBannerMetrics.padBottom * scale);
  final fontSize = _snapHalf(
    (MacNotificationBannerMetrics.fontSize * scale).clamp(11.5, 15.5),
  );
  final targetLinePx = _snapHalf(
    MacNotificationBannerMetrics.lineHeightPx * scale,
  );
  final lineHeight = targetLinePx / fontSize;
  final lineGap = math.max(
    1.0,
    _snapHalf(MacNotificationBannerMetrics.lineGap * scale),
  );
  final closeButtonSize =
      (MacNotificationBannerMetrics.closeButtonSize * scale).roundToDouble();
  final swipeDismissThreshold =
      (MacNotificationBannerMetrics.swipeDismissThreshold * scale)
          .roundToDouble();

  return MacBannerGeometry(
    scale: scale,
    width: width,
    rightMargin: rightMargin,
    topGap: topGap,
    stackGap: stackGap,
    cornerRadius: cornerRadius,
    appIconSize: appIconSize,
    appIconRadius: appIconRadius,
    iconTextGap: iconTextGap,
    padLeft: padLeft,
    padTop: padTop,
    padRight: padRight,
    padBottom: padBottom,
    fontSize: fontSize,
    lineHeight: lineHeight,
    lineGap: lineGap,
    closeButtonSize: closeButtonSize,
    swipeDismissThreshold: swipeDismissThreshold,
    offscreenDx: width + rightMargin + 16.0,
  );
}
