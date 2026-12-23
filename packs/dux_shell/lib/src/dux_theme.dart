import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_glass.dart' show KitGlass, kitMaterialOf;
import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Default metric tokens translated from `Modules/DBar/BarMetrics.qml` and
/// aligned to pixel measurements (`pillHeight: 28`, `topMargin: 8`, `pillGap: 8`).
/// All dimensions can be overridden per Desktop Pack via `manifest.json` `atomOptions`.
abstract final class DuxBarMetrics {
  static const double barHeight = 40.0;
  static const double pillHeight = 28.0;
  static const double edgeMarginTop = 8.0;
  static const double edgeMarginHorizontal = 10.0;
  static const double pillGap = 8.0;
  static const double spacingXXS = 2.0;
  static const double spacingXS = 4.0;
  static const double spacingS = 8.0;
  static const double spacingM = 12.0;
  static const double pressedRadius = 8.0;
  static const double fullPillRadius = pillHeight / 2.0;
  static const double iconSize = 14.0;
  static const double fontSize = 12.0;
  static const Duration fastSpatial = Duration(milliseconds: 180);
  // Upstream Theme.qml expressiveCurves.expressiveFastSpatial
  static const Cubic fastSpatialCurve = Cubic(0.42, 1.67, 0.21, 0.90);
  static const Cubic defaultSpatialCurve = Cubic(0.38, 1.21, 0.22, 1.0);

  // Workspace indicator extents (`indicatorRatios.pills` in BarMetrics.qml)
  static const double wsDotDiameter = 9.0;
  static const double wsActiveWidth = 24.0;
  static const double wsActiveHeight = 10.0;
  static const double wsGap = 5.0;
}

/// Dynamic Material 3 light & dark tonal surface palette derived from
/// `ShellThemeData.brightness` + `KitStyle.look` (wallpaper HCT accent +
/// frost opacity). Never hardcodes a dark-only surface when the system
/// switches to Light mode.
///
/// The neutral ladder mirrors the exact stock M3 `purple` containers used by
/// Dux (`#100E14`, `#1D1B20`, `#211F24`, `#2B292F`, `#36343A` in Dark and
/// `#FFFFFF`, `#F7F2FA`, `#F3EDF7`, `#ECE6F0`, `#E6E0E9` in Light), then
/// shifts each step a few percent toward the live accent so a wallpaper or
/// palette change tints the shell without breaking contrast.
class DuxThemeColors {
  const DuxThemeColors({
    required this.isDark,
    required this.pillBg,
    required this.pillHoverBg,
    required this.pillActiveBg,
    required this.pillBorder,
    required this.popoutBg,
    required this.popoutCardBg,
    required this.popoutBorder,
    required this.text,
    required this.textMuted,
    required this.primary,
    required this.onPrimary,
    required this.warning,
    required this.danger,
    required this.success,
    required this.surfaceContainerLowest,
    required this.surfaceContainerLow,
    required this.surfaceContainer,
    required this.surfaceContainerHigh,
    required this.surfaceContainerHighest,
    required this.outline,
    required this.outlineLight,
    required this.outlineMedium,
    required this.secondary,
    required this.secondaryContainer,
    required this.onSecondaryContainer,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.error,
    required this.onError,
    required this.errorContainer,
    required this.ccTileActiveBg,
    required this.ccTileActiveText,
    required this.ccPillInactiveBg,
    required this.ccPillHoverBg,
    required this.ccIconBoxInactiveBg,
  });

  final bool isDark;
  final Color pillBg;
  final Color pillHoverBg;
  final Color pillActiveBg;
  final Color pillBorder;
  final Color popoutBg;
  final Color popoutCardBg;
  final Color popoutBorder;
  final Color text;
  final Color textMuted;
  final Color primary;
  final Color onPrimary;
  final Color warning;
  final Color danger;
  final Color success;

  /// Full M3 tonal container ladder, lowest to highest.
  final Color surfaceContainerLowest;
  final Color surfaceContainerLow;
  final Color surfaceContainer;
  final Color surfaceContainerHigh;
  final Color surfaceContainerHighest;

  /// M3 outline strengths. `outlineLight` only edges outer popout shells,
  /// never inner cards.
  final Color outline;
  final Color outlineLight;
  final Color outlineMedium;

  final Color secondary;
  final Color secondaryContainer;
  final Color onSecondaryContainer;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color error;
  final Color onError;
  final Color errorContainer;

  /// Exact Control Center tokens (`Theme.qml` `ccTileActiveBg`,
  /// `ccPillInactiveBg`, `ccPillHoverBg`, `ccIconBoxInactiveBg`).
  final Color ccTileActiveBg;
  final Color ccTileActiveText;
  final Color ccPillInactiveBg;
  final Color ccPillHoverBg;
  final Color ccIconBoxInactiveBg;

  /// Ink that stays legible on [fill]: near-black on light pastels, white on
  /// deep fills.
  static Color inkOn(Color fill) => fill.computeLuminance() > 0.5
      ? const Color(0xFF141414)
      : const Color(0xFFFFFFFF);

  static DuxThemeColors of(
    BuildContext context, {
    double frostOpacity = 0.76,
    bool borderless = true,
  }) {
    final style = KitStyle.of(context);
    final theme = context.shellTheme;
    final isDark = theme.brightness == Brightness.dark;
    final alpha = frostOpacity.clamp(0.35, 0.98);
    // `KitStyle.accent` already resolves a wallpaper HCT palette or user
    // palette override, so live accent adaptation flows in for free.
    final resolvedAccent = style.accent(theme);
    final accentSeed = resolvedAccent.a > 0
        ? resolvedAccent
        : const Color(0xFFA6E3A1);

    // Stock M3 neutral containers, tinted a few percent toward the accent.
    final tint = isDark ? 0.08 : 0.06;
    Color step(int base) => Color.lerp(Color(base), accentSeed, tint)!;
    final lowest = step(isDark ? 0xFF100E14 : 0xFFFFFFFF);
    final low = step(isDark ? 0xFF1D1B20 : 0xFFF7F2FA);
    final container = step(isDark ? 0xFF211F24 : 0xFFF3EDF7);
    final high = step(isDark ? 0xFF2B292F : 0xFFECE6F0);
    final highest = step(isDark ? 0xFF36343A : 0xFFE6E0E9);

    final seedHsl = HSLColor.fromColor(accentSeed);
    final primary = isDark
        ? seedHsl
              .withLightness(seedHsl.lightness.clamp(0.68, 0.80))
              .toColor()
        : seedHsl
              .withLightness(seedHsl.lightness.clamp(0.30, 0.42))
              .withSaturation(seedHsl.saturation.clamp(0.38, 0.65))
              .toColor();
    final onPrimary = inkOn(primary);
    final primaryContainer = isDark
        ? Color.lerp(high, primary, 0.32)!
        : Color.lerp(container, primary, 0.22)!;
    final onPrimaryContainer = isDark
        ? HSLColor.fromColor(primary)
              .withLightness(0.90)
              .withSaturation(0.55)
              .toColor()
        : HSLColor.fromColor(primary)
              .withLightness(0.18)
              .withSaturation(0.55)
              .toColor();
    final secondary = isDark
        ? Color.lerp(primary, const Color(0xFFCCC2DC), 0.55)!
        : Color.lerp(primary, const Color(0xFF625B71), 0.45)!;
    final secondaryContainer = isDark
        ? Color.lerp(container, secondary, 0.22)!
        : Color.lerp(high, secondary, 0.18)!;
    final onSecondaryContainer = isDark
        ? Color.lerp(const Color(0xFFE6E0E9), secondary, 0.20)!
        : Color.lerp(const Color(0xFF1D1B20), secondary, 0.25)!;

    final outline = isDark
        ? const Color(0xFF948F99)
        : const Color(0xFF79747E);
    final text = isDark
        ? const Color(0xFFE6E0E9)
        : const Color(0xFF1D1B20);
    final textMuted = isDark
        ? const Color(0xFFCAC4CF)
        : const Color(0xFF49454F);

    final error = isDark ? const Color(0xFFF2B8B5) : const Color(0xFFB3261E);
    final onError = isDark
        ? const Color(0xFF601410)
        : const Color(0xFFFFFFFF);
    final errorContainer = isDark
        ? const Color(0xFF8C1D18)
        : const Color(0xFFF9DEDC);

    return DuxThemeColors(
      isDark: isDark,
      pillBg: container.withValues(alpha: alpha),
      pillHoverBg: high.withValues(alpha: (alpha + 0.12).clamp(0.0, 0.96)),
      pillActiveBg: secondaryContainer.withValues(alpha: 0.96),
      pillBorder: borderless
          ? const Color(0x10FFFFFF)
          : outline.withValues(alpha: 0.28),
      popoutBg: low.withValues(alpha: isDark ? 0.96 : 0.97),
      popoutCardBg: container.withValues(alpha: isDark ? 0.90 : 0.92),
      popoutBorder: outline.withValues(alpha: isDark ? 0.18 : 0.16),
      text: text,
      textMuted: textMuted,
      primary: primary,
      onPrimary: onPrimary,
      warning: isDark ? const Color(0xFFFFB74D) : const Color(0xFFE65100),
      danger: error,
      success: isDark ? const Color(0xFF81C995) : const Color(0xFF2E7D32),
      surfaceContainerLowest: lowest,
      surfaceContainerLow: low,
      surfaceContainer: container,
      surfaceContainerHigh: high,
      surfaceContainerHighest: highest,
      outline: outline,
      outlineLight: outline.withValues(alpha: 0.14),
      outlineMedium: outline.withValues(alpha: 0.24),
      secondary: secondary,
      secondaryContainer: secondaryContainer,
      onSecondaryContainer: onSecondaryContainer,
      primaryContainer: primaryContainer,
      onPrimaryContainer: onPrimaryContainer,
      error: error,
      onError: onError,
      errorContainer: errorContainer,
      ccTileActiveBg: primary,
      ccTileActiveText: onPrimary,
      ccPillInactiveBg: high,
      ccPillHoverBg: highest,
      ccIconBoxInactiveBg: highest,
    );
  }
}

/// Interactive frosted capsule surface translated from
/// `Modules/DBar/BarPillSurface.qml`.
///
/// Features real backdrop blur (`ImageFilter.blur`), dynamic light/dark
/// wallpaper-tinted tonal background, optional borderless mode, animated press
/// shape-morphing (`fullPillRadius -> 8px`), secondary-click, and wheel events.
class DuxBarPillSurface extends StatefulWidget {
  const DuxBarPillSurface({
    required this.child,
    this.onTap,
    this.onSecondaryTap,
    this.onWheel,
    this.active = false,
    this.circular = false,
    this.joinedStart = false,
    this.joinedEnd = false,
    this.horizontalPadding = 10.0,
    this.pillHeight = DuxBarMetrics.pillHeight,
    this.frostOpacity = 0.80,
    this.blurSigma = 0.0,
    this.borderless = true,
    this.minimal = false,
    this.segmented = false,
    this.semanticLabel,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onSecondaryTap;
  final ValueChanged<double>? onWheel;
  final bool active;
  final bool circular;
  final bool joinedStart;
  final bool joinedEnd;
  final double horizontalPadding;
  final double pillHeight;
  final double frostOpacity;
  final double blurSigma;
  final bool borderless;
  final bool minimal;
  final bool segmented;
  final String? semanticLabel;

  @override
  State<DuxBarPillSurface> createState() => _DuxBarPillSurfaceState();
}

class _DuxBarPillSurfaceState extends State<DuxBarPillSurface>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  bool _pressed = false;
  Timer? _pulseTimer;
  Offset? _rippleOrigin;
  late final AnimationController _rippleCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );

  @override
  void dispose() {
    _pulseTimer?.cancel();
    _rippleCtrl.dispose();
    super.dispose();
  }

  void _triggerRipple(Offset localPos) {
    _rippleOrigin = localPos;
    _rippleCtrl.forward(from: 0.0);
  }

  void _releasePress() {
    _pulseTimer?.cancel();
    _pulseTimer = Timer(const Duration(milliseconds: 90), () {
      if (mounted && _pressed) setState(() => _pressed = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(
      context,
      frostOpacity: widget.frostOpacity,
      borderless: widget.borderless,
    );
    final h = widget.pillHeight;
    final restRadius = widget.segmented ? 9.0 : (h / 2.0);
    final freeRadius = _pressed ? DuxBarMetrics.pressedRadius : restRadius;
    final joinedRadius = _pressed ? 4.0 : 5.0;
    final startR = widget.joinedStart ? joinedRadius : freeRadius;
    final endR = widget.joinedEnd ? joinedRadius : freeRadius;
    final borderRadius = BorderRadius.horizontal(
      left: Radius.circular(startR),
      right: Radius.circular(endR),
    );
    final hasGesture = widget.onTap != null || widget.onSecondaryTap != null;

    final Color bg;
    if (widget.minimal) {
      bg = widget.active
          ? c.pillActiveBg
          : (_hovered ? c.pillHoverBg.withValues(alpha: 0.55) : const Color(0x00000000));
    } else if (widget.active) {
      bg = c.pillActiveBg;
    } else if (_hovered) {
      bg = c.pillHoverBg;
    } else {
      bg = c.pillBg;
    }

    final borderColor = widget.active
        ? c.primary.withValues(alpha: 0.50)
        : (widget.minimal ? const Color(0x00000000) : c.pillBorder);

    final innerContent = AnimatedContainer(
      duration: DuxBarMetrics.fastSpatial,
      curve: DuxBarMetrics.fastSpatialCurve,
      height: h,
      width: widget.circular ? h : null,
      padding: widget.circular
          ? EdgeInsets.zero
          : EdgeInsets.symmetric(horizontal: widget.horizontalPadding),
      decoration: BoxDecoration(
        color: (!widget.minimal && widget.blurSigma > 0.5) ? null : bg,
        borderRadius: borderRadius,
        border: widget.borderless && !widget.active
            ? null
            : Border.all(color: borderColor, width: 1.0),
      ),
      alignment: Alignment.center,
      child: widget.child,
    );

    Widget surface = ClipRRect(
      borderRadius: borderRadius,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          if (!widget.minimal && widget.blurSigma > 0.5)
            KitGlass(
              material: kitMaterialOf(context, KitTier.dock),
              radius: freeRadius,
              fill: bg,
              elevation: 0,
              grouped: true,
              blur: true,
              blurScale: (widget.blurSigma / 14.0).clamp(0.25, 1.5),
              tier: KitTier.dock,
              child: innerContent,
            )
          else
            innerContent,
          if (hasGesture)
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _rippleCtrl,
                  builder: (_, _) => CustomPaint(
                    painter: DuxStateLayerPainter(
                      origin: _rippleOrigin,
                      progress: _rippleCtrl.value,
                      color: widget.active ? c.primary : c.text,
                      hovered: _hovered,
                      pressed: _pressed,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    if (hasGesture) {
      surface = AnimatedScale(
        scale: _pressed ? 0.955 : 1.0,
        duration: DuxBarMetrics.fastSpatial,
        curve: DuxBarMetrics.fastSpatialCurve,
        child: surface,
      );
      surface = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.onTap == null
            ? null
            : (details) {
                _pulseTimer?.cancel();
                setState(() => _pressed = true);
                _triggerRipple(details.localPosition);
              },
        onTapUp: widget.onTap == null ? null : (_) => _releasePress(),
        onTapCancel: widget.onTap == null
            ? null
            : () {
                _pulseTimer?.cancel();
                setState(() => _pressed = false);
              },
        onTap: widget.onTap,
        onSecondaryTap: widget.onSecondaryTap,
        child: surface,
      );
    }

    return RepaintBoundary(
      child: Semantics(
        button: widget.onTap != null,
        label: widget.semanticLabel,
        child: Listener(
          onPointerSignal: widget.onWheel == null
              ? null
              : (signal) {
                  if (signal is PointerScrollEvent &&
                      signal.scrollDelta.dy != 0) {
                    widget.onWheel!(signal.scrollDelta.dy);
                  }
                },
          child: MouseRegion(
            cursor: widget.onTap != null
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() {
              _hovered = false;
              _pressed = false;
            }),
            child: surface,
          ),
        ),
      ),
    );
  }
}

/// Material 3 Expressive state-layer hover wash & pointer-originated ink ripple
/// matching upstream `DCommon.StateLayer` (`surfaceHover` 8% / `surfacePressed` 12%).
class DuxStateLayerPainter extends CustomPainter {
  const DuxStateLayerPainter({
    required this.origin,
    required this.progress,
    required this.color,
    required this.hovered,
    required this.pressed,
  });

  final Offset? origin;
  final double progress;
  final Color color;
  final bool hovered;
  final bool pressed;

  @override
  void paint(Canvas canvas, Size size) {
    if (hovered) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = color.withValues(alpha: pressed ? 0.11 : 0.06),
      );
    }
    if (origin != null && progress > 0.0 && progress < 1.0) {
      final eased = Curves.easeOutCubic.transform(progress);
      final maxR = math.sqrt(size.width * size.width + size.height * size.height);
      final alpha = (1.0 - progress) * 0.18;
      canvas.drawCircle(
        origin!,
        maxR * eased,
        Paint()..color = color.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant DuxStateLayerPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.origin != origin ||
      oldDelegate.hovered != hovered ||
      oldDelegate.pressed != pressed ||
      oldDelegate.color != color;
}

/// Shared Stagecraft frosted glass container (`KitGlass(tier: KitTier.popover)`)
/// for all Dux popout sheets, panels, and floating overlays.
class DuxPopoutSurface extends StatelessWidget {
  const DuxPopoutSurface({
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.radius = 20.0,
    this.height,
    this.width,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final double? height;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final fill = c.popoutBg.withValues(alpha: c.isDark ? 0.84 : 0.90);
    return KitGlass(
      material: kitMaterialOf(context, KitTier.popover),
      radius: radius,
      fill: fill,
      elevation: 1,
      blur: true,
      tier: KitTier.popover,
      child: Container(
        width: width,
        height: height,
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: c.popoutBorder),
        ),
        child: child,
      ),
    );
  }
}

/// Crisp geometric six-arm distro/snowflake launcher emblem (`launcherIcon: 'distro'`),
/// matching the luminous violet-blue geometric mark in reference screenshots.
class DuxDistroEmblem extends StatelessWidget {
  const DuxDistroEmblem({this.size = 15.0, this.tint, super.key});

  final double size;

  /// When supplied, the six arms draw in this colour instead of the default
  /// blue/violet pair (used on primary-container fills such as the dock
  /// launcher).
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _DuxDistroEmblemPainter(tint: tint)),
    );
  }
}

class _DuxDistroEmblemPainter extends CustomPainter {
  const _DuxDistroEmblemPainter({this.tint});

  final Color? tint;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = size.shortestSide * 0.44;
    final blue = tint ?? const Color(0xFF7EB6FF);
    final violet = tint ?? const Color(0xFF8B7DFF);

    for (var i = 0; i < 6; i++) {
      final angle = i * (math.pi / 3.0) - math.pi / 6.0;
      final paint = Paint()
        ..color = i.isEven ? blue : violet
        ..strokeWidth = size.shortestSide * 0.135
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      final dx = math.cos(angle);
      final dy = math.sin(angle);
      final start = Offset(center.dx + dx * r * 0.28, center.dy + dy * r * 0.28);
      final end = Offset(center.dx + dx * r, center.dy + dy * r);
      canvas.drawLine(start, end, paint);

      // Angled lambda branch
      final branchAngle = angle + math.pi / 3.0;
      final mid = Offset(center.dx + dx * r * 0.62, center.dy + dy * r * 0.62);
      final tip = Offset(
        mid.dx + math.cos(branchAngle) * r * 0.42,
        mid.dy + math.sin(branchAngle) * r * 0.42,
      );
      canvas.drawLine(mid, tip, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
