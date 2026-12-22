import 'dart:math' as math;

import 'package:denial_design/kit_glass.dart' show KitGlass, kitMaterialOf;
import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/widgets.dart';

/// Metric tokens translated from upstream Noctalia `lib/ui/style.h:9-50`,
/// `src/config/config_types.h:178-232`, and `src/shell/bar/bar_corner_shape.h`.
abstract final class NoctaliaMetrics {
  /// `Style::barThicknessDefault` and the manifest bar thickness.
  static const double barThickness = 38.0;

  /// `BarConfig::capsuleThickness` (0.76 of bar thickness) plus capsule padding.
  static const double capsuleHeight = 29.0;
  static const double capsuleRadius = 14.0;

  /// `BarConfig::padding` / `widgetSpacing` / `Style::barCapsulePadding`.
  static const double barPadding = 14.0;
  static const double widgetSpacing = 6.0;
  static const double capsulePadding = 6.0;

  /// `BarConfig::radius` (`Style::radiusXl = 12`) and the concave carve radius.
  static const double plateRadius = 12.0;
  static const double concaveRadius = 12.0;

  /// `Style::spaceXs/Sm/Md/Lg` and `cardPadding` / `panelPadding`.
  static const double spaceXs = 4.0;
  static const double spaceSm = 8.0;
  static const double spaceMd = 12.0;
  static const double spaceLg = 16.0;
  static const double cardPadding = 14.0;
  static const double panelPadding = 14.0;

  /// `Style::fontSizeMini/Caption/Body/Title/Header` at a 14px body.
  static const double fontMini = 11.0;
  static const double fontCaption = 13.0;
  static const double fontBody = 14.0;
  static const double fontTitle = 16.0;
  static const double fontHeader = 20.0;

  /// `Style::controlHeight`.
  static const double controlHeight = 38.0;

  /// `Style::animFast/Normal`.
  static const Duration fast = Duration(milliseconds: 100);
  static const Duration normal = Duration(milliseconds: 200);

  /// Expressive spatial curve used by Noctalia popups and capsules.
  static const Cubic spatial = Cubic(0.22, 1.0, 0.36, 1.0);

  /// Drawer geometry: upstream `ControlCenterConfig::kDefaultWidth` scales to
  /// 396px in the attached Noctalia layout, notifications to 380px, and the
  /// floating capsule launcher is 580px wide with a 520px height cap.
  static const double drawerWidth = 396.0;
  static const double notificationsWidth = 380.0;
  static const double launcherWidth = 580.0;
  static const double launcherMaxHeight = 520.0;
}

/// Noctalia Midnight Dark and Light tonal tokens with live wallpaper HCT
/// accent adaptation.
///
/// Dark: background `#12132a`, surface `#191a34`, container `#222447`, warm
/// moonlight `#f3e3a0` blended into the live accent. Light: background
/// `#eceaf5`, surface `#f7f5fc`, card `#ffffff`, accent `#5a57c8`.
class NoctaliaColors {
  const NoctaliaColors({
    required this.isDark,
    required this.background,
    required this.surface,
    required this.container,
    required this.containerHigh,
    required this.barPlate,
    required this.capsuleBg,
    required this.capsuleHover,
    required this.capsuleActive,
    required this.cardBg,
    required this.cardBorder,
    required this.text,
    required this.textMuted,
    required this.textFaint,
    required this.outline,
    required this.accent,
    required this.accentSoft,
    required this.onAccent,
    required this.moonlight,
    required this.success,
    required this.warning,
    required this.danger,
  });

  final bool isDark;
  final Color background;
  final Color surface;
  final Color container;
  final Color containerHigh;
  final Color barPlate;
  final Color capsuleBg;
  final Color capsuleHover;
  final Color capsuleActive;
  final Color cardBg;
  final Color cardBorder;
  final Color text;
  final Color textMuted;
  final Color textFaint;
  final Color outline;
  final Color accent;
  final Color accentSoft;
  final Color onAccent;
  final Color moonlight;
  final Color success;
  final Color warning;
  final Color danger;

  /// Resolves Midnight / Light tokens with the active wallpaper HCT accent.
  ///
  /// [frostOpacity] drives translucent capsule and plate alpha so the desktop
  /// blurs through at rest while remaining readable at 120Hz.
  static NoctaliaColors of(
    BuildContext context, {
    double frostOpacity = 0.80,
    bool forceDark = false,
  }) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final isDark = forceDark || theme.brightness == Brightness.dark;
    final alpha = frostOpacity.clamp(0.55, 0.98);
    final wallpaperAccent = style.accent(theme);

    if (isDark) {
      const moonlight = Color(0xFFF3E3A0);
      // Midnight blends the wallpaper accent 42% toward warm moonlight so the
      // dark shell keeps Noctalia's ivory glow while still following the
      // wallpaper hue.
      final accent = Color.lerp(wallpaperAccent, moonlight, 0.42)!;
      const background = Color(0xFF12132A);
      const surface = Color(0xFF191A34);
      const container = Color(0xFF222447);
      final barPlate = Color.lerp(background, accent, 0.06)!;
      return NoctaliaColors(
        isDark: true,
        background: background,
        surface: surface,
        container: container,
        containerHigh: Color.lerp(container, accent, 0.10)!,
        barPlate: barPlate.withValues(alpha: 0.94),
        capsuleBg: surface.withValues(alpha: alpha),
        capsuleHover: Color.lerp(
          surface,
          accent,
          0.14,
        )!.withValues(alpha: (alpha + 0.08).clamp(0.0, 0.98)),
        capsuleActive: Color.lerp(
          surface,
          accent,
          0.30,
        )!.withValues(alpha: 0.94),
        cardBg: container.withValues(alpha: 0.90),
        cardBorder: const Color(0x2E8D8AA8),
        text: const Color(0xFFEBE8F4),
        textMuted: const Color(0xFFC4C1D6),
        textFaint: const Color(0xFF8D8AA8),
        outline: const Color(0xFF3D4064),
        accent: accent,
        accentSoft: accent.withValues(alpha: 0.20),
        onAccent: const Color(0xFF1B1730),
        moonlight: moonlight,
        success: const Color(0xFF9AD6B4),
        warning: const Color(0xFFF2CE86),
        danger: const Color(0xFFF08AA8),
      );
    }

    const lightAccent = Color(0xFF5A57C8);
    final accent = HSLColor.fromColor(wallpaperAccent)
        .withLightness(
          HSLColor.fromColor(wallpaperAccent).lightness.clamp(0.34, 0.52),
        )
        .withSaturation(
          HSLColor.fromColor(wallpaperAccent).saturation.clamp(0.30, 0.62),
        )
        .toColor();
    const background = Color(0xFFECEAF5);
    const surface = Color(0xFFF7F5FC);
    const card = Color(0xFFFFFFFF);
    return NoctaliaColors(
      isDark: false,
      background: background,
      surface: surface,
      container: Color.lerp(card, lightAccent, 0.05)!,
      containerHigh: Color.lerp(card, lightAccent, 0.09)!,
      barPlate: surface.withValues(alpha: 0.94),
      capsuleBg: surface.withValues(alpha: (alpha + 0.08).clamp(0.0, 0.98)),
      capsuleHover: Color.lerp(surface, accent, 0.10)!.withValues(alpha: 0.98),
      capsuleActive: Color.lerp(surface, accent, 0.20)!.withValues(alpha: 0.98),
      cardBg: card.withValues(alpha: 0.96),
      cardBorder: const Color(0x1F5A57C8),
      text: const Color(0xFF1C1D36),
      textMuted: const Color(0xFF4A4B68),
      textFaint: const Color(0xFF7C7D98),
      outline: const Color(0xFFC9C8DC),
      accent: accent,
      accentSoft: accent.withValues(alpha: 0.14),
      onAccent: const Color(0xFFFFFFFF),
      moonlight: lightAccent,
      success: const Color(0xFF2E7D5B),
      warning: const Color(0xFFB5791B),
      danger: const Color(0xFFC33A63),
    );
  }
}

/// Smooth concave edge-fusion painter used by the Noctalia bar plate and the
/// edge-attached drawer.
///
/// Mirrors upstream `src/shell/bar/bar_corner_shape.h:36-130`: convex corners
/// on the screen-facing edge and inward scooped fillets on the inner edge so
/// the surface reads as fused into the screen border.
class NoctaliaConcaveCornerPainter extends CustomPainter {
  const NoctaliaConcaveCornerPainter({
    required this.fill,
    this.border,
    this.radius = NoctaliaMetrics.plateRadius,
    this.concaveRadius = NoctaliaMetrics.concaveRadius,
    this.borderWidth = 1.0,
    this.concaveBottom = true,
    this.concaveTop = false,
    this.bottomInset = 0.0,
  });

  final Color fill;
  final Color? border;
  final double radius;
  final double concaveRadius;
  final double borderWidth;
  final bool concaveBottom;
  final bool concaveTop;
  final double bottomInset;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final path = buildPath(size);
    canvas.drawPath(path, Paint()..color = fill);
    if (border != null && borderWidth > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = borderWidth
          ..color = border!,
      );
    }
  }

  /// Builds the concave capsule plate path for [size].
  Path buildPath(Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return Path();
    final r = math.min(radius, h / 2);
    final cr = math.min(concaveRadius, math.min(w / 3, h));
    final bottom = h - bottomInset.clamp(0.0, h * 0.4);
    final path = Path();

    // Screen-facing edge (top by default): convex corners.
    path.moveTo(0, r);
    path.quadraticBezierTo(0, 0, r, 0);
    path.lineTo(w - r, 0);
    path.quadraticBezierTo(w, 0, w, r);

    if (concaveBottom && cr > 0) {
      // Inward scooped fillet on the inner edge, as upstream carves when the
      // bar is inset from its ends.
      path.lineTo(w, bottom - cr);
      path.quadraticBezierTo(w - cr, bottom - cr, w - cr, bottom);
      path.lineTo(cr, bottom);
      path.quadraticBezierTo(cr, bottom - cr, 0, bottom - cr);
    } else {
      final br = math.min(r, bottom / 2);
      path.lineTo(w, bottom - br);
      path.quadraticBezierTo(w, bottom, w - br, bottom);
      path.lineTo(br, bottom);
      path.quadraticBezierTo(0, bottom, 0, bottom - br);
    }

    if (concaveTop) {
      // Unused for the top bar; retained for drawers fused into a parent bar.
      path.lineTo(0, 0);
    } else {
      path.close();
    }
    return path;
  }

  @override
  bool shouldRepaint(NoctaliaConcaveCornerPainter oldDelegate) =>
      oldDelegate.fill != fill ||
      oldDelegate.border != border ||
      oldDelegate.radius != radius ||
      oldDelegate.concaveRadius != concaveRadius ||
      oldDelegate.concaveBottom != concaveBottom ||
      oldDelegate.bottomInset != bottomInset;
}

/// Noctalia capsule pod: translucent rounded module with hover wash, press
/// morph, accent ring, and optional scroll-wheel handling.
class NoctaliaCapsule extends StatefulWidget {
  const NoctaliaCapsule({
    required this.child,
    this.onTap,
    this.onSecondaryTap,
    this.onWheel,
    this.active = false,
    this.circular = false,
    this.height = NoctaliaMetrics.capsuleHeight,
    this.radius = NoctaliaMetrics.capsuleRadius,
    this.horizontalPadding = NoctaliaMetrics.capsulePadding,
    this.frostOpacity = 0.80,
    this.transparent = false,
    this.blur = true,
    this.semanticLabel,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onSecondaryTap;
  final ValueChanged<double>? onWheel;
  final bool active;
  final bool circular;
  final double height;
  final double radius;
  final double horizontalPadding;
  final double frostOpacity;
  final bool transparent;
  final bool blur;
  final String? semanticLabel;

  @override
  State<NoctaliaCapsule> createState() => _NoctaliaCapsuleState();
}

class _NoctaliaCapsuleState extends State<NoctaliaCapsule> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final c = NoctaliaColors.of(context, frostOpacity: widget.frostOpacity);
    final h = widget.height;
    final restRadius = widget.circular ? h / 2 : widget.radius;
    final freeRadius = _pressed ? math.min(8.0, restRadius) : restRadius;

    final bg = widget.transparent
        ? (_hovered
              ? c.capsuleHover.withValues(alpha: 0.55)
              : const Color(0x00000000))
        : widget.active
        ? c.capsuleActive
        : _hovered
        ? c.capsuleHover
        : c.capsuleBg;
    final borderColor = widget.active
        ? c.accent.withValues(alpha: 0.55)
        : (_hovered ? c.cardBorder : c.cardBorder.withValues(alpha: 0.55));

    final content = AnimatedContainer(
      duration: NoctaliaMetrics.fast,
      curve: NoctaliaMetrics.spatial,
      height: h,
      width: widget.circular ? h : null,
      padding: widget.circular
          ? EdgeInsets.zero
          : EdgeInsets.symmetric(horizontal: widget.horizontalPadding),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(freeRadius),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      alignment: Alignment.center,
      child: widget.child,
    );

    // KitGlass already applies rounded ClipRRect when blurring, so avoid a
    // redundant outer ClipRRect pass on every capsule.
    Widget surface = widget.blur && !widget.transparent
        ? KitGlass(
            material: kitMaterialOf(context, KitTier.dock),
            radius: freeRadius,
            fill: bg,
            elevation: widget.active ? 1.4 : 0.9,
            grouped: true,
            blur: true,
            blurScale: 0.8,
            tier: KitTier.dock,
            child: content,
          )
        : content;

    final hasGesture =
        widget.onTap != null ||
        widget.onSecondaryTap != null ||
        widget.onWheel != null;
    if (hasGesture) {
      surface = AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: NoctaliaMetrics.fast,
        curve: NoctaliaMetrics.spatial,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: widget.onTap == null
              ? null
              : (_) => setState(() => _pressed = true),
          onTapUp: widget.onTap == null
              ? null
              : (_) => setState(() => _pressed = false),
          onTapCancel: widget.onTap == null
              ? null
              : () => setState(() => _pressed = false),
          onTap: widget.onTap,
          onSecondaryTap: widget.onSecondaryTap,
          child: surface,
        ),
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

/// Small uppercase section heading used across the drawer tabs.
class NoctaliaSectionLabel extends StatelessWidget {
  const NoctaliaSectionLabel({required this.text, this.trailing, super.key});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = NoctaliaColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(
        left: NoctaliaMetrics.spaceXs,
        right: NoctaliaMetrics.spaceXs,
        bottom: NoctaliaMetrics.spaceSm,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              text.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: NoctaliaMetrics.fontMini,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
                color: c.textFaint,
                decoration: TextDecoration.none,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Circular tonal action button used by the drawer hero card.
class NoctaliaCircleButton extends StatefulWidget {
  const NoctaliaCircleButton({
    required this.icon,
    required this.label,
    this.onTap,
    this.active = false,
    this.size = 34.0,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool active;
  final double size;

  @override
  State<NoctaliaCircleButton> createState() => _NoctaliaCircleButtonState();
}

class _NoctaliaCircleButtonState extends State<NoctaliaCircleButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final c = NoctaliaColors.of(context);
    final bg = widget.active
        ? c.accent
        : _hovered
        ? c.capsuleHover
        : c.surface.withValues(alpha: 0.72);
    final fg = widget.active ? c.onAccent : c.text;
    return Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.onTap == null
            ? null
            : (_) => setState(() => _pressed = true),
        onTapUp: widget.onTap == null
            ? null
            : (_) => setState(() => _pressed = false),
        onTapCancel: widget.onTap == null
            ? null
            : () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: MouseRegion(
          cursor: widget.onTap != null
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() {
            _hovered = false;
            _pressed = false;
          }),
          child: AnimatedScale(
            scale: _pressed ? 0.92 : 1.0,
            duration: NoctaliaMetrics.fast,
            curve: NoctaliaMetrics.spatial,
            child: AnimatedContainer(
              duration: NoctaliaMetrics.fast,
              curve: NoctaliaMetrics.spatial,
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                color: bg,
                shape: BoxShape.circle,
                border: Border.all(
                  color: widget.active
                      ? c.accent.withValues(alpha: 0.6)
                      : c.cardBorder,
                  width: 1,
                ),
              ),
              child: Center(
                child: BarGlyph(
                  widget.icon,
                  size: widget.size * 0.46,
                  color: fg,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Thin Noctalia slider (upstream `sliderTrackHeight = 8`, thumb 18).
class NoctaliaSlider extends StatefulWidget {
  const NoctaliaSlider({
    required this.icon,
    required this.value,
    required this.onChanged,
    this.onCommit,
    this.active = false,
    this.semanticLabel,
    super.key,
  });

  final IconData icon;
  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onCommit;
  final bool active;
  final String? semanticLabel;

  @override
  State<NoctaliaSlider> createState() => _NoctaliaSliderState();
}

class _NoctaliaSliderState extends State<NoctaliaSlider> {
  void _setFrom(double dx, double width) {
    if (width <= 0) return;
    widget.onChanged((dx / width).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final c = NoctaliaColors.of(context);
    final v = widget.value.clamp(0.0, 1.0);
    final fill = widget.active ? c.danger : c.accent;
    return Semantics(
      slider: true,
      label: widget.semanticLabel,
      value: '${(v * 100).round()}%',
      child: Row(
        children: <Widget>[
          BarGlyph(widget.icon, size: 15, color: c.textMuted),
          const SizedBox(width: NoctaliaMetrics.spaceSm),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => _setFrom(d.localPosition.dx, box.maxWidth),
                  onHorizontalDragUpdate: (d) =>
                      _setFrom(d.localPosition.dx, box.maxWidth),
                  onHorizontalDragEnd: (_) => widget.onCommit?.call(v),
                  child: SizedBox(
                    height: 24,
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: <Widget>[
                        Container(
                          height: 8,
                          decoration: BoxDecoration(
                            color: c.text.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        TweenAnimationBuilder<double>(
                          tween: Tween<double>(end: v),
                          duration: NoctaliaMetrics.fast,
                          curve: NoctaliaMetrics.spatial,
                          builder: (_, animV, _) => FractionallySizedBox(
                            widthFactor: animV,
                            child: Container(
                              height: 8,
                              decoration: BoxDecoration(
                                color: fill,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: (box.maxWidth * v - 9).clamp(0.0, box.maxWidth),
                          child: Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              color: c.text,
                              shape: BoxShape.circle,
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: fill.withValues(alpha: 0.45),
                                  blurRadius: 10,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: NoctaliaMetrics.spaceSm),
          SizedBox(
            width: 36,
            child: Text(
              '${(v * 100).round()}%',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: NoctaliaMetrics.fontCaption,
                fontWeight: FontWeight.w600,
                color: c.textMuted,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Reusable rounded Noctalia toggle pod (`Control` tab 2x3 grid).
class NoctaliaTogglePod extends StatefulWidget {
  const NoctaliaTogglePod({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.active,
    required this.onTap,
    this.onExpand,
    this.expanded = false,
    this.detail,
    super.key,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback? onExpand;
  final bool expanded;
  final Widget? detail;

  @override
  State<NoctaliaTogglePod> createState() => _NoctaliaTogglePodState();
}

class _NoctaliaTogglePodState extends State<NoctaliaTogglePod> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final c = NoctaliaColors.of(context);
    final bg = widget.active
        ? c.capsuleActive
        : _hovered || widget.expanded
        ? c.capsuleHover
        : c.cardBg;
    final radius = _pressed ? 12.0 : 14.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          onSecondaryTap: widget.onExpand,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() {
              _hovered = false;
              _pressed = false;
            }),
            child: AnimatedContainer(
              duration: NoctaliaMetrics.fast,
              curve: NoctaliaMetrics.spatial,
              height: NoctaliaMetrics.controlHeight + 12,
              padding: const EdgeInsets.symmetric(
                horizontal: NoctaliaMetrics.spaceMd,
                vertical: NoctaliaMetrics.spaceSm,
              ),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(
                  color: widget.active
                      ? c.accent.withValues(alpha: 0.55)
                      : c.cardBorder,
                  width: 1,
                ),
              ),
              child: Row(
                children: <Widget>[
                  AnimatedContainer(
                    duration: NoctaliaMetrics.fast,
                    curve: NoctaliaMetrics.spatial,
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: widget.active
                          ? c.accent
                          : c.text.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(
                        widget.active ? 10 : 15,
                      ),
                    ),
                    child: Center(
                      child: BarGlyph(
                        widget.icon,
                        size: 15,
                        color: widget.active ? c.onAccent : c.text,
                      ),
                    ),
                  ),
                  const SizedBox(width: NoctaliaMetrics.spaceSm),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: NoctaliaMetrics.fontCaption,
                            fontWeight: FontWeight.w600,
                            color: c.text,
                            decoration: TextDecoration.none,
                          ),
                        ),
                        Text(
                          widget.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: NoctaliaMetrics.fontMini,
                            color: c.textFaint,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (widget.onExpand != null)
                    GestureDetector(
                      onTap: widget.onExpand,
                      child: Padding(
                        padding: const EdgeInsets.only(
                          left: NoctaliaMetrics.spaceXs,
                        ),
                        child: BarGlyph(
                          widget.expanded
                              ? KitIcons.chevronUp
                              : KitIcons.chevronDown,
                          size: 12,
                          color: c.textFaint,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: NoctaliaMetrics.normal,
          curve: NoctaliaMetrics.spatial,
          alignment: Alignment.topCenter,
          child: widget.expanded && widget.detail != null
              ? Padding(
                  padding: const EdgeInsets.only(top: NoctaliaMetrics.spaceSm),
                  child: widget.detail,
                )
              : const SizedBox(width: double.infinity, height: 0),
        ),
      ],
    );
  }
}
