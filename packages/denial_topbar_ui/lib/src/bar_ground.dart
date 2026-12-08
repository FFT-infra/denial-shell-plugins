import 'package:denial_flutter_sdk/effects.dart';
import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_design/kit_bar_backdrop.dart';
import 'package:denial_design/kit_color_math.dart';
import 'package:denial_design/kit_glass.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_surface_outline.dart';
import 'package:denial_design/kit_surface_outline_clipper.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellSurfaceMaterial;
import 'package:flutter/widgets.dart';

import 'bar_segments.dart';
import 'bar_settings.dart';
import 'bar_tokens.dart';

/// The strip behind the bar content.
///
/// macOS 27 draws no background by default: titles and status items sit
/// straight on the wallpaper, and the system picks black or white ink from
/// what is behind them. Turning the background on adds a veil
/// tinted to the appearance, never to the wallpaper, using a layered
/// `#1E1E1E` / `#F5F5F7` pair does. `glass` is the compositor's backdrop blur
/// for people who want the Tahoe look back.
///
/// With no veil at all the type can still land on a busy wallpaper, so a
/// short gradient feather sits under the strip as a contrast
/// `barFeather`: 30% at the top edge fading to nothing 14 below.
class BarGroundLayer extends StatelessWidget {
  const BarGroundLayer({
    required this.settings,
    required this.borderRadius,
    required this.backdrop,
    required this.child,
    this.stripSample,
    this.edges,
    this.fill,
    this.opacityOverride,
    this.concaveEdge = false,
    this.side = PanelEdge.top,
    this.surfaceId,
    this.surfaceMaterial,
    this.outlineSpec,
    super.key,
  });

  final BarSettings settings;
  final BorderRadius borderRadius;
  final KitSurfaceOutlineSpec? outlineSpec;

  /// Dominant wallpaper colour fallback when [stripSample] is unavailable.
  final Color backdrop;

  /// Actual sampled edge strip of the active wallpaper behind the bar.
  final KitBarBackdropSample? stripSample;

  /// Cuts the plate's two sides into points instead of rounding its corners.
  final BarSegmentEdges? edges;

  /// The plate's colour when it is not the bar's own, without its opacity.
  final Color? fill;

  /// Optional explicit background opacity override bypassing surface-mode presets.
  final double? opacityOverride;
  final bool concaveEdge;
  final PanelEdge side;
  final String? surfaceId;
  final ShellSurfaceMaterial? surfaceMaterial;
  final Widget child;

  static double luminanceOf(Color color) =>
      kitRec709Luminance(color.r, color.g, color.b);

  static bool isDark(Color color) => KitBarBackdrop.prefersWhite(
    KitBarBackdrop.relativeLuminance(color.r * 255, color.g * 255, color.b * 255),
  );

  /// The veil matches the wallpaper's own lightness: a dark wallpaper gets
  /// the dark neutral, a light one the light neutral.
  static Color plateFor(Color backdrop) => isDark(backdrop)
      ? const Color(BarTokens.plateDark)
      : const Color(BarTokens.plateLight);

  /// The plate's colour before its opacity, from where the settings say it
  /// comes.
  static Color baseFor(
    Color backdrop,
    BarSettings settings,
    ShellThemeData theme, {
    KitShellArchetype? archetype,
  }) => switch (settings.groundTint) {
    BarGroundTint.wallpaper => plateFor(backdrop),
    BarGroundTint.panel =>
      theme.brightness == Brightness.dark && archetype?.darkBarPlateRgb != null
          ? Color(0xff000000 | archetype!.darkBarPlateRgb!)
          : theme.colors.panelBackground.withValues(alpha: 1),
    BarGroundTint.accent =>
      Color.lerp(plateFor(backdrop), theme.kitAccent, 0.22) ??
          plateFor(backdrop),
  };

  /// The second colour of a bar whose segments alternate.
  static Color alternateFor(Color base, ShellThemeData theme) =>
      Color.lerp(base, theme.kitAccent, 0.38) ?? base;

  /// Black or white, whichever reads on [ground].
  static Color inkOn(Color ground) =>
      isDark(ground) ? const Color(0xffffffff) : const Color(0xff000000);

  /// The ink the type is drawn in.
  ///
  /// Matches macOS SkyLight: when `inkMode == BarInkMode.auto`, uses the
  /// sampled edge strip of the wallpaper (preferring crisp white across dark,
  /// mid-tone, and busy strips) and alpha-composites any translucent bar plate
  /// over that strip before deciding white vs black ink.
  static Color inkFor(
    Color backdrop,
    BarSettings settings,
    ShellThemeData theme, {
    KitShellArchetype? archetype,
    KitBarBackdropSample? stripSample,
    KitStyle? style,
  }) {
    if (settings.inkMode == BarInkMode.light) return const Color(0xffffffff);
    if (settings.inkMode == BarInkMode.dark) return const Color(0xff000000);
    final wallSample = (stripSample != null && stripSample.valid)
        ? stripSample
        : KitBarBackdrop.sampleColor(
            red: backdrop.r * 255,
            green: backdrop.g * 255,
            blue: backdrop.b * 255,
          );
    if (settings.ground == BarGround.none) {
      return KitBarBackdrop.macStyleForSample(wallSample).useLightForeground
          ? const Color(0xffffffff)
          : const Color(0xff000000);
    }
    final plateBase = baseFor(
      backdrop,
      settings,
      theme,
      archetype: archetype,
    );
    final double plateAlpha;
    if (settings.ground == BarGround.glass &&
        style?.surfaceMode == KitSurfaceMode.solid) {
      plateAlpha = 1.0;
    } else if (settings.ground == BarGround.glass &&
        style?.surfaceMode == KitSurfaceMode.liquidGlass &&
        !(style?.usesSystemGlass ?? true)) {
      plateAlpha = KitGlass.liquidGlassOpacity(
        theme,
        tier: KitTier.card,
        useSystemGlass: false,
      );
    } else {
      plateAlpha = settings.groundOpacity;
    }
    final composed = KitBarBackdrop.compositeOverSample(
      overlayRed: plateBase.r * 255,
      overlayGreen: plateBase.g * 255,
      overlayBlue: plateBase.b * 255,
      overlayAlpha: plateAlpha,
      under: wallSample,
    );
    return KitBarBackdrop.macStyleForSample(composed).useLightForeground
        ? const Color(0xffffffff)
        : const Color(0xff000000);
  }

  Widget _wrapGlass(
    BuildContext context, {
    required Widget child,
    BorderRadius? borderRadius,
  }) {
    final radius = borderRadius?.topLeft.x ?? 0.0;
    final material = kitMaterialOf(context, KitTier.card);
    final KitSurfaceMode? mappedMode = switch (surfaceMaterial) {
      ShellSurfaceMaterial.liquidGlass => KitSurfaceMode.liquidGlass,
      ShellSurfaceMaterial.blur => KitSurfaceMode.blur,
      ShellSurfaceMaterial.wallpaperAdaptive => KitSurfaceMode.glass,
      ShellSurfaceMaterial.solid ||
      ShellSurfaceMaterial.translucent => KitSurfaceMode.solid,
      _ => null,
    };
    final resolved = KitGlass.resolveBackdrop(
      context,
      material: material,
      radius: radius,
      tier: KitTier.card,
      surfaceMode: mappedMode,
      surfaceId: surfaceId,
      blurScale: 0.75,
    );
    final plan = resolved.plan;
    if (!plan.blurs || plan.mode == KitSurfaceMode.solid) return child;
    if (!plan.direct || resolved.directConfig == null) {
      return ShellBackdropBlur(
        strength: plan.strength.clamp(0.0, 1.0),
        borderRadius: borderRadius,
        blendMode: BlendMode.srcOver,
        child: child,
      );
    }
    final blurWidget = BackdropFilter(
      filterConfig: resolved.directConfig!,
      blendMode: BlendMode.srcOver,
      child: child,
    );
    return borderRadius != null && borderRadius != BorderRadius.zero
        ? ClipRRect(borderRadius: borderRadius, child: blurWidget)
        : ClipRect(child: blurWidget);
  }

  @override
  Widget build(BuildContext context) {
    if (surfaceMaterial == ShellSurfaceMaterial.frameless) {
      return child;
    }
    final ground = settings.ground;
    if (ground == BarGround.none) {
      final rawStrip = stripSample;
      final sample = (rawStrip != null && rawStrip.valid)
          ? rawStrip
          : KitBarBackdrop.sampleColor(
              red: backdrop.r * 255,
              green: backdrop.g * 255,
              blue: backdrop.b * 255,
            );
      final backdropStyle = KitBarBackdrop.macStyleForSample(sample);
      if (!backdropStyle.gradientVisible) return child;
      final useLight = switch (settings.inkMode) {
        BarInkMode.light => true,
        BarInkMode.dark => false,
        BarInkMode.auto => backdropStyle.useLightForeground,
      };
      final topColor = Color(useLight ? 0x3d000000 : 0x4dffffff);
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: side == PanelEdge.bottom
                ? Alignment.bottomCenter
                : Alignment.topCenter,
            end: side == PanelEdge.bottom
                ? Alignment.topCenter
                : Alignment.bottomCenter,
            colors: <Color>[topColor, topColor.withValues(alpha: 0)],
          ),
        ),
        child: child,
      );
    }
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final base =
        fill ?? baseFor(backdrop, settings, theme, archetype: style.archetype);
    final double effectiveOpacity;
    if (opacityOverride != null) {
      effectiveOpacity = opacityOverride!.clamp(0.0, 1.0).toDouble();
    } else if (surfaceMaterial == ShellSurfaceMaterial.solid) {
      effectiveOpacity = 1.0;
    } else if (surfaceMaterial == ShellSurfaceMaterial.translucent) {
      effectiveOpacity = 0.88;
    } else if (ground == BarGround.glass &&
        style.surfaceMode == KitSurfaceMode.solid) {
      effectiveOpacity = 1.0;
    } else if (ground == BarGround.glass &&
        style.surfaceMode == KitSurfaceMode.liquidGlass &&
        !style.usesSystemGlass) {
      effectiveOpacity = KitGlass.liquidGlassOpacity(
        theme,
        tier: KitTier.card,
        useSystemGlass: false,
      );
    } else {
      effectiveOpacity = settings.groundOpacity;
    }
    final colour = base.withValues(alpha: effectiveOpacity);
    final dark = isDark(base);
    final line = settings.borderColour == BarBorderColour.accent
        ? theme.kitAccent
        : dark
        ? const Color(0xffffffff).withValues(alpha: 0.12)
        : const Color(0xff000000).withValues(alpha: 0.08);

    final edges = this.edges;
    if (edges != null) {
      final horizontal = side.isHorizontal;
      final Widget plate = CustomPaint(
        painter: _SegmentPainter(
          edges: edges,
          fill: colour,
          line: line,
          lineWidth: settings.borderWidth,
          horizontal: horizontal,
        ),
        child: child,
      );
      if (ground != BarGround.glass) return plate;
      return ClipPath(
        clipper: _SegmentClipper(edges, horizontal: horizontal),
        child: _wrapGlass(context, child: plate),
      );
    }

    final Widget plate = DecoratedBox(
      decoration: BoxDecoration(
        color: colour,
        borderRadius: borderRadius,
        border: settings.borderWidth > 0
            ? Border.all(color: line, width: settings.borderWidth)
            : null,
      ),
      child: child,
    );
    final Widget backedRaw = ground != BarGround.glass
        ? plate
        : _wrapGlass(context, borderRadius: borderRadius, child: plate);
    final outline = outlineSpec;
    final Widget backed =
        outline != null &&
            !outline.isStandard &&
            outline.shape != KitSurfaceOutlineShape.capsule
        ? ClipPath(
            clipper: KitSurfaceOutlineClipper(outline),
            child: backedRaw,
          )
        : backedRaw;
    if (!concaveEdge) return backed;
    final earColor = ground == BarGround.glass
        ? colour.withValues(alpha: (colour.a * 0.65).clamp(0.0, 1.0))
        : colour;
    const ear = 12.0;
    final Positioned ears = switch (side) {
      PanelEdge.bottom => Positioned(
        left: 0,
        right: 0,
        top: -ear,
        height: ear,
        child: IgnorePointer(
          child: CustomPaint(painter: _ConcaveEarsPainter(earColor, side)),
        ),
      ),
      PanelEdge.left => Positioned(
        top: 0,
        bottom: 0,
        right: -ear,
        width: ear,
        child: IgnorePointer(
          child: CustomPaint(painter: _ConcaveEarsPainter(earColor, side)),
        ),
      ),
      PanelEdge.right => Positioned(
        top: 0,
        bottom: 0,
        left: -ear,
        width: ear,
        child: IgnorePointer(
          child: CustomPaint(painter: _ConcaveEarsPainter(earColor, side)),
        ),
      ),
      _ => Positioned(
        left: 0,
        right: 0,
        bottom: -ear,
        height: ear,
        child: IgnorePointer(
          child: CustomPaint(painter: _ConcaveEarsPainter(earColor, side)),
        ),
      ),
    };
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[backed, ears],
    );
  }
}

class _ConcaveEarsPainter extends CustomPainter {
  const _ConcaveEarsPainter(this.color, this.side);

  final Color color;
  final PanelEdge side;

  @override
  void paint(Canvas canvas, Size size) {
    const r = 12.0;
    final paint = Paint()..color = color;
    final Path a;
    final Path b;
    switch (side) {
      case PanelEdge.bottom:
        a = Path()
          ..moveTo(0, r)
          ..lineTo(0, 0)
          ..quadraticBezierTo(0, r, r, r)
          ..close();
        b = Path()
          ..moveTo(size.width, r)
          ..lineTo(size.width, 0)
          ..quadraticBezierTo(size.width, r, size.width - r, r)
          ..close();
      case PanelEdge.left:
        a = Path()
          ..moveTo(0, 0)
          ..lineTo(r, 0)
          ..quadraticBezierTo(0, 0, 0, r)
          ..close();
        b = Path()
          ..moveTo(0, size.height)
          ..lineTo(r, size.height)
          ..quadraticBezierTo(0, size.height, 0, size.height - r)
          ..close();
      case PanelEdge.right:
        a = Path()
          ..moveTo(r, 0)
          ..lineTo(0, 0)
          ..quadraticBezierTo(r, 0, r, r)
          ..close();
        b = Path()
          ..moveTo(r, size.height)
          ..lineTo(0, size.height)
          ..quadraticBezierTo(r, size.height, r, size.height - r)
          ..close();
      default:
        a = Path()
          ..moveTo(0, 0)
          ..lineTo(0, r)
          ..quadraticBezierTo(0, 0, r, 0)
          ..close();
        b = Path()
          ..moveTo(size.width, 0)
          ..lineTo(size.width, r)
          ..quadraticBezierTo(size.width, 0, size.width - r, 0)
          ..close();
    }
    canvas
      ..drawPath(a, paint)
      ..drawPath(b, paint);
  }

  @override
  bool shouldRepaint(_ConcaveEarsPainter old) =>
      old.color != color || old.side != side;
}

Path _segmentPath(Size size, BarSegmentEdges edges, {bool horizontal = true}) {
  final cross = horizontal ? size.height : size.width;
  final points = barSegmentOutline(
    width: size.width,
    height: size.height,
    depth: barArrowDepth(cross),
    left: edges.left,
    right: edges.right,
    horizontal: horizontal,
  );
  final path = Path()..moveTo(points.first.x, points.first.y);
  for (final point in points.skip(1)) {
    path.lineTo(point.x, point.y);
  }
  return path..close();
}

class _SegmentPainter extends CustomPainter {
  const _SegmentPainter({
    required this.edges,
    required this.fill,
    required this.line,
    required this.lineWidth,
    this.horizontal = true,
  });

  final BarSegmentEdges edges;
  final Color fill;
  final Color line;
  final double lineWidth;
  final bool horizontal;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _segmentPath(size, edges, horizontal: horizontal);
    canvas.drawPath(path, Paint()..color = fill);
    if (lineWidth <= 0) return;
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = lineWidth
        ..strokeJoin = StrokeJoin.round
        ..color = line,
    );
  }

  @override
  bool shouldRepaint(_SegmentPainter old) =>
      old.edges != edges ||
      old.fill != fill ||
      old.line != line ||
      old.lineWidth != lineWidth ||
      old.horizontal != horizontal;
}

class _SegmentClipper extends CustomClipper<Path> {
  const _SegmentClipper(this.edges, {this.horizontal = true});

  final BarSegmentEdges edges;
  final bool horizontal;

  @override
  Path getClip(Size size) => _segmentPath(size, edges, horizontal: horizontal);

  @override
  bool shouldReclip(_SegmentClipper oldClipper) =>
      oldClipper.edges != edges || oldClipper.horizontal != horizontal;
}

/// The soft fade painted when the bar is completely clear.
///
/// The tint is the veil colour, not the ink: a white wash sits under black
/// type and a black wash under white type as a feather backdrop
/// does. It is skipped whenever a veil already does that job.
class BarFeather extends StatelessWidget {
  const BarFeather({
    required this.tint,
    required this.height,
    required this.visible,
    this.side = PanelEdge.top,
    super.key,
  });

  final Color tint;
  final double height;
  final bool visible;
  final PanelEdge side;

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    final bottom = side == PanelEdge.bottom;
    return IgnorePointer(
      child: SizedBox(
        height: height + 14,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: bottom ? Alignment.bottomCenter : Alignment.topCenter,
              end: bottom ? Alignment.topCenter : Alignment.bottomCenter,
              colors: <Color>[
                tint.withValues(alpha: 0.30),
                tint.withValues(alpha: 0.20),
                tint.withValues(alpha: 0.08),
                tint.withValues(alpha: 0.02),
                tint.withValues(alpha: 0),
              ],
              stops: const <double>[0.0, 0.35, 0.65, 0.85, 1.0],
            ),
          ),
        ),
      ),
    );
  }
}
