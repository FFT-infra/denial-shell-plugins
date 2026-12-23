import 'dart:math' as math;

import 'package:denial_design/kit_window_frame_spec.dart'
    show KitWindowFramePalette;
import 'package:flutter/widgets.dart';

/// Semantic role of one macOS traffic-light window control.
enum MacTrafficLightRole { close, minimize, zoom }

/// High-definition vector symbol painted inside a [MacTrafficLightOrb].
enum MacTrafficLightGlyph {
  close,
  minimize,
  fullscreen,
  exitFullscreen,
  zoomPlus,
}

/// High-definition macOS Liquid Glass traffic-light orb shared by both the
/// 14pt titlebar controls and the 30pt touch-expansion capsule.
///
/// Renders directly onto a [Canvas] with subpixel precision:
/// - Soft grounded ambient shadow beneath the glass bead
/// - Multi-stop vertical body gradient + bottom refraction bounce glow
/// - Crisp top specular highlight arc + saturated outer bezel ring
/// - Dedicated per-button deep-saturated vector glyph (`×`, `−`, rounded `⤢`, `+`)
class MacTrafficLightOrb extends StatelessWidget {
  const MacTrafficLightOrb({
    required this.role,
    required this.glyph,
    required this.baseColor,
    required this.fallbackGlyphColor,
    required this.diameter,
    required this.active,
    required this.pressed,
    required this.showGlyph,
    this.selected = false,
    super.key,
  });

  final MacTrafficLightRole role;
  final MacTrafficLightGlyph glyph;
  final Color baseColor;
  final Color fallbackGlyphColor;
  final double diameter;
  final bool active;
  final bool pressed;
  final bool showGlyph;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: showGlyph ? 1.0 : 0.0),
      duration: const Duration(milliseconds: 95),
      curve: Curves.easeOut,
      builder: (context, glyphOpacity, _) => SizedBox(
        width: diameter,
        height: diameter,
        child: CustomPaint(
          painter: _MacTrafficLightOrbPainter(
            role: role,
            glyph: glyph,
            baseColor: baseColor,
            fallbackGlyphColor: fallbackGlyphColor,
            active: active,
            pressed: pressed,
            selected: selected,
            glyphOpacity: glyphOpacity,
          ),
        ),
      ),
    );
  }
}

typedef _OrbColors = ({
  Color top,
  Color mid,
  Color bounce,
  Color rim,
  Color glyphInk,
});

_OrbColors _resolveOrbColors({
  required MacTrafficLightRole role,
  required Color baseColor,
  required Color fallbackGlyphColor,
  required bool active,
  required bool pressed,
}) {
  if (!active) {
    final muted = pressed
        ? Color.lerp(baseColor, const Color(0xFF000000), 0.14)!
        : baseColor;
    return (
      top: Color.lerp(muted, const Color(0xFFFFFFFF), 0.08)!,
      mid: muted,
      bounce: Color.lerp(muted, const Color(0xFFFFFFFF), 0.14)!,
      rim: Color.lerp(muted, const Color(0xFF000000), 0.14)!,
      glyphInk: fallbackGlyphColor,
    );
  }

  final argb = baseColor.toARGB32();
  _OrbColors spec;
  if (role == MacTrafficLightRole.close && argb == 0xFFFF5F57) {
    spec = (
      top: const Color(0xFFFF5B52),
      mid: const Color(0xFFFF6A61),
      bounce: const Color(0xFFFF8F85),
      rim: const Color(0xFFE03E36),
      glyphInk: const Color(0xFF9E1400),
    );
  } else if (role == MacTrafficLightRole.minimize && argb == 0xFFFEBC2E) {
    spec = (
      top: const Color(0xFFFEBA2B),
      mid: const Color(0xFFFEC736),
      bounce: const Color(0xFFFFDF5A),
      rim: const Color(0xFFDA9B15),
      glyphInk: const Color(0xFFA64700),
    );
  } else if (role == MacTrafficLightRole.zoom && argb == 0xFF28C840) {
    spec = (
      top: const Color(0xFF2BC841),
      mid: const Color(0xFF42D353),
      bounce: const Color(0xFF81E37E),
      rim: const Color(0xFF1FA634),
      glyphInk: const Color(0xFF176B00),
    );
  } else {
    // Derive harmonious Liquid Glass shading dynamically for custom user packs.
    spec = (
      top: Color.lerp(baseColor, const Color(0xFF000000), 0.03)!,
      mid: baseColor,
      bounce: Color.lerp(baseColor, const Color(0xFFFFFFFF), 0.24)!,
      rim: Color.lerp(baseColor, const Color(0xFF000000), 0.18)!,
      glyphInk: Color.lerp(baseColor, const Color(0xFF000000), 0.56)!,
    );
  }

  if (!pressed) return spec;
  return (
    top: Color.lerp(spec.top, const Color(0xFF000000), 0.18)!,
    mid: Color.lerp(spec.mid, const Color(0xFF000000), 0.18)!,
    bounce: Color.lerp(spec.bounce, const Color(0xFF000000), 0.20)!,
    rim: Color.lerp(spec.rim, const Color(0xFF000000), 0.18)!,
    glyphInk: Color.lerp(spec.glyphInk, const Color(0xFF000000), 0.15)!,
  );
}

class _MacTrafficLightOrbPainter extends CustomPainter {
  const _MacTrafficLightOrbPainter({
    required this.role,
    required this.glyph,
    required this.baseColor,
    required this.fallbackGlyphColor,
    required this.active,
    required this.pressed,
    required this.selected,
    required this.glyphOpacity,
  });

  final MacTrafficLightRole role;
  final MacTrafficLightGlyph glyph;
  final Color baseColor;
  final Color fallbackGlyphColor;
  final bool active;
  final bool pressed;
  final bool selected;
  final double glyphOpacity;

  @override
  void paint(Canvas canvas, Size size) {
    final d = math.min(size.width, size.height);
    if (d <= 0) return;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = d / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final colors = _resolveOrbColors(
      role: role,
      baseColor: baseColor,
      fallbackGlyphColor: fallbackGlyphColor,
      active: active,
      pressed: pressed,
    );

    // 1. Subtle grounded shadow beneath the glass orb.
    final shadowPaint = Paint()
      ..isAntiAlias = true
      ..color = Color.fromRGBO(0, 0, 0, active ? (pressed ? 0.10 : 0.14) : 0.06)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, d * 0.065);
    canvas.drawCircle(
      center.translate(0, d * 0.04),
      radius * 0.94,
      shadowPaint,
    );

    // 2. Multi-stop Liquid Glass spherical fill (top -> mid -> bottom bounce).
    final bodyPaint = Paint()
      ..isAntiAlias = true
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[colors.top, colors.mid, colors.bounce],
        stops: const <double>[0.0, 0.56, 1.0],
      ).createShader(rect);
    canvas.drawCircle(center, radius, bodyPaint);

    // 3. Soft internal bottom refraction bloom + delicate top glass rim sheen.
    if (active && !pressed) {
      final bounceGlow = Paint()
        ..isAntiAlias = true
        ..shader = RadialGradient(
          center: const Alignment(0.0, 0.78),
          radius: 0.72,
          colors: const <Color>[Color(0x42FFFFFF), Color(0x00FFFFFF)],
        ).createShader(rect);
      canvas.drawCircle(center, radius * 0.92, bounceGlow);

      final topSheen = Paint()
        ..isAntiAlias = true
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.center,
          colors: const <Color>[Color(0x3CFFFFFF), Color(0x00FFFFFF)],
        ).createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (d * 0.055).clamp(0.55, 1.25);
      canvas.drawCircle(center, radius - (d * 0.045), topSheen);
    }

    // 4. Crisp outer saturated bezel ring (plus white halo when scrubbed in touch).
    final rimWidth = (d * 0.048).clamp(0.55, 1.15);
    canvas.drawCircle(
      center,
      radius - rimWidth / 2,
      Paint()
        ..isAntiAlias = true
        ..color = selected
            ? const Color(0xBBFFFFFF)
            : colors.rim.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected ? rimWidth * 1.4 : rimWidth,
    );

    // 5. High-definition vector glyph inside the orb.
    if (glyphOpacity <= 0.004) return;
    final ink = colors.glyphInk.withValues(
      alpha: colors.glyphInk.a * glyphOpacity,
    );
    _paintGlyph(canvas, center, d, ink);
  }

  void _paintGlyph(Canvas canvas, Offset center, double d, Color ink) {
    final strokeW = (d * 0.118).clamp(1.25, 3.6);
    final strokePaint = Paint()
      ..color = ink
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final fillPaint = Paint()
      ..color = ink
      ..style = PaintingStyle.fill;

    switch (glyph) {
      case MacTrafficLightGlyph.close:
        // Total outer span ~0.50D (exact match to 28x28px @2x macOS).
        final arm = d * 0.192;
        canvas.drawLine(
          center.translate(-arm, -arm),
          center.translate(arm, arm),
          strokePaint,
        );
        canvas.drawLine(
          center.translate(arm, -arm),
          center.translate(-arm, arm),
          strokePaint,
        );
      case MacTrafficLightGlyph.minimize:
        // Bold rounded horizontal capsule bar: 0.56D wide x 0.142D tall.
        final w = d * 0.56;
        final h = (d * 0.142).clamp(1.6, 4.4);
        final r = Rect.fromCenter(center: center, width: w, height: h);
        canvas.drawRRect(
          RRect.fromRectAndRadius(r, Radius.circular(h / 2)),
          fillPaint,
        );
      case MacTrafficLightGlyph.fullscreen:
        // Two rounded-vertex right triangles separated by a crisp diagonal
        // channel (~0.45D outer box, exact match to macOS @2x pixel map).
        final half = d * 0.228;
        final diagGap = d * 0.072;
        final cornerR = d * 0.048;
        // Top-left triangle pointing to top-left corner.
        _drawRoundedTriangle(
          canvas,
          center.translate(-half, -half),
          center.translate(half - diagGap * 1.45, -half),
          center.translate(-half, half - diagGap * 1.45),
          cornerR,
          fillPaint,
        );
        // Bottom-right triangle pointing to bottom-right corner.
        _drawRoundedTriangle(
          canvas,
          center.translate(half, half),
          center.translate(-half + diagGap * 1.45, half),
          center.translate(half, -half + diagGap * 1.45),
          cornerR,
          fillPaint,
        );
      case MacTrafficLightGlyph.exitFullscreen:
        // Inward-pointing opposed rounded right triangles when in full screen.
        final half = d * 0.245;
        final gap = d * 0.028;
        final cornerR = d * 0.042;
        _drawRoundedTriangle(
          canvas,
          center.translate(-gap, -gap),
          center.translate(-half, -gap),
          center.translate(-gap, -half),
          cornerR,
          fillPaint,
        );
        _drawRoundedTriangle(
          canvas,
          center.translate(gap, gap),
          center.translate(half, gap),
          center.translate(gap, half),
          cornerR,
          fillPaint,
        );
      case MacTrafficLightGlyph.zoomPlus:
        final arm = d * 0.24;
        canvas.drawLine(
          center.translate(-arm, 0),
          center.translate(arm, 0),
          strokePaint,
        );
        canvas.drawLine(
          center.translate(0, -arm),
          center.translate(0, arm),
          strokePaint,
        );
    }
  }

  /// Draws a filled triangle with smoothly rounded vertices using quadratic
  /// Bezier corners for crisp Retina / HiDPI rendering at any scale.
  void _drawRoundedTriangle(
    Canvas canvas,
    Offset a,
    Offset b,
    Offset c,
    double cornerRadius,
    Paint paint,
  ) {
    final pts = <Offset>[a, b, c];
    final path = Path();
    for (var i = 0; i < 3; i++) {
      final prev = pts[(i + 2) % 3];
      final curr = pts[i];
      final next = pts[(i + 1) % 3];
      final toPrev = prev - curr;
      final toNext = next - curr;
      final dPrev = toPrev.distance;
      final dNext = toNext.distance;
      final r = math.min(cornerRadius, math.min(dPrev, dNext) * 0.42);
      final pStart = curr + (toPrev / dPrev) * r;
      final pEnd = curr + (toNext / dNext) * r;
      if (i == 0) {
        path.moveTo(pStart.dx, pStart.dy);
      } else {
        path.lineTo(pStart.dx, pStart.dy);
      }
      path.quadraticBezierTo(curr.dx, curr.dy, pEnd.dx, pEnd.dy);
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_MacTrafficLightOrbPainter old) =>
      old.role != role ||
      old.glyph != glyph ||
      old.baseColor != baseColor ||
      old.fallbackGlyphColor != fallbackGlyphColor ||
      old.active != active ||
      old.pressed != pressed ||
      old.selected != selected ||
      old.glyphOpacity != glyphOpacity;
}

/// Analytical-AA rounded titlebar surface painter avoiding binary stencil
/// `ClipRRect` aliasing on Impeller at 1x DPR.
class RoundedTitlebarSurfacePainter extends CustomPainter {
  const RoundedTitlebarSurfacePainter({
    required this.palette,
    required this.topRadius,
    required this.inset,
    required this.paintTopRim,
    required this.paintBottomHairline,
    required this.dark,
  });

  final KitWindowFramePalette palette;
  final double topRadius;
  final double inset;
  final bool paintTopRim;
  final bool paintBottomHairline;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Rect.fromLTRB(0.0, 0.0, size.width, size.height);
    final r = math.max(0.0, topRadius);
    final rrect = RRect.fromRectAndCorners(
      rect,
      topLeft: Radius.circular(r),
      topRight: Radius.circular(r),
    );

    final fillPaint = Paint()..isAntiAlias = true;
    final g = palette.barGradient;
    if (g != null && g.colors.length >= 2) {
      final rad = g.angleDeg * math.pi / 180.0;
      final dx = math.cos(rad);
      final dy = math.sin(rad);
      fillPaint.shader = LinearGradient(
        begin: Alignment(-dx, -dy),
        end: Alignment(dx, dy),
        colors: <Color>[for (final c in g.colors) Color(c)],
        stops: g.stops,
      ).createShader(rect);
    } else {
      fillPaint.color = Color(palette.barArgb);
    }
    canvas.drawRRect(rrect, fillPaint);

    if (paintTopRim) {
      if (r > 1.5) {
        final rimInset = math.max(1.25, inset + 0.5);
        final rimRect = Rect.fromLTRB(
          rect.left + rimInset,
          rect.top + rimInset,
          rect.right - rimInset,
          rect.top + math.min(rect.height, r * 2),
        );
        final rimR = math.max(0.0, r - rimInset);
        final rimPath = Path()
          ..moveTo(rimRect.left, rimRect.top + rimR)
          ..arcToPoint(
            Offset(rimRect.left + rimR, rimRect.top),
            radius: Radius.circular(rimR),
          )
          ..lineTo(rimRect.right - rimR, rimRect.top)
          ..arcToPoint(
            Offset(rimRect.right, rimRect.top + rimR),
            radius: Radius.circular(rimR),
          );
        canvas.drawPath(
          rimPath,
          Paint()
            ..isAntiAlias = true
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.85
            ..color = dark ? const Color(0x18FFFFFF) : const Color(0x66FFFFFF),
        );
      } else {
        canvas.drawLine(
          Offset(rect.left, 0.375),
          Offset(rect.right, 0.375),
          Paint()
            ..isAntiAlias = true
            ..strokeWidth = 0.75
            ..color = dark ? const Color(0x18FFFFFF) : const Color(0x70FFFFFF),
        );
      }
    }

    if (paintBottomHairline) {
      canvas.drawLine(
        Offset(rect.left, size.height - 0.375),
        Offset(rect.right, size.height - 0.375),
        Paint()
          ..isAntiAlias = true
          ..strokeWidth = 0.75
          ..color = dark ? const Color(0x4A000000) : const Color(0x1A000000),
      );
    }
  }

  @override
  bool shouldRepaint(RoundedTitlebarSurfacePainter old) =>
      old.palette != palette ||
      old.topRadius != topRadius ||
      old.inset != inset ||
      old.paintTopRim != paintTopRim ||
      old.paintBottomHairline != paintBottomHairline ||
      old.dark != dark;
}

/// Single continuous analytical-AA outer window border stroke.
class WindowFrameOutlinePainter extends CustomPainter {
  const WindowFrameOutlinePainter({
    required this.color,
    required this.strokeWidth,
    required this.topRadius,
    required this.bottomRadius,
  });

  final Color color;
  final double strokeWidth;
  final double topRadius;
  final double bottomRadius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || strokeWidth <= 0) return;
    final half = strokeWidth / 2;
    final rect = Rect.fromLTRB(
      half,
      half,
      size.width - half,
      size.height - half,
    );
    final rrect = RRect.fromRectAndCorners(
      rect,
      topLeft: Radius.circular(math.max(0.0, topRadius - half)),
      topRight: Radius.circular(math.max(0.0, topRadius - half)),
      bottomLeft: Radius.circular(math.max(0.0, bottomRadius - half)),
      bottomRight: Radius.circular(math.max(0.0, bottomRadius - half)),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..isAntiAlias = true
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(WindowFrameOutlinePainter old) =>
      old.color != color ||
      old.strokeWidth != strokeWidth ||
      old.topRadius != topRadius ||
      old.bottomRadius != bottomRadius;
}
