import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'kit_control_math.dart';
import 'kit_focus_ring.dart';
import 'kit_springs.dart';
import 'kit_style.dart';

class KitSliderPainter extends CustomPainter {
  KitSliderPainter({
    required Listenable repaint,
    required this.shown,
    required this.held,
    required this.knobReveal,
    required this.ringProgress,
    required this.stepPulse,
    required this.overdrag,
    required this.velStretch,
    required this.ringEntering,
    required this.knobHeight,
    required this.accent,
    required this.ink,
    required this.panelBg,
    required this.archetype,
    required this.variant,
    required this.square,
    required this.flat,
    required this.shade,
    this.capsuleTrack = false,
    this.dark = false,
  }) : super(repaint: repaint);

  final KitSpring shown;
  final KitSpring held;
  final KitSpring knobReveal;
  final KitSpring ringProgress;
  final KitSpring stepPulse;
  final KitSpring overdrag;
  final KitSpring velStretch;
  final bool ringEntering;
  final double knobHeight;
  final Color accent;
  final Color ink;
  final Color panelBg;
  final KitShellArchetype archetype;
  final KitSliderVariant variant;
  final bool square;
  final bool flat;
  final double shade;
  final bool capsuleTrack;
  final bool dark;

  bool get _hasRing => ringProgress.value > 0.004;

  static const Color _white = Color(0xffffffff);
  static const Color _black = Color(0xff000000);

  @override
  void paint(Canvas canvas, Size size) {
    final h = knobHeight;
    final swell = held.value;
    final glass = swell.clamp(0.0, 1.0).toDouble();
    final cy = size.height / 2;

    switch (variant) {
      case KitSliderVariant.omarchy:
        _paintOmarchy(canvas, size, cy, glass);
      case KitSliderVariant.fluent:
        _paintFluent(canvas, size, cy, glass);
      case KitSliderVariant.m3Expressive:
        _paintExpressive(canvas, size, cy, glass, isAx: false);
      case KitSliderVariant.axExpressive:
        _paintExpressive(canvas, size, cy, glass, isAx: true);
      case KitSliderVariant.thinTrack:
        _paintThinTrack(canvas, size, cy, glass);
      case KitSliderVariant.capsuleGlass:
        _paintCapsuleGlass(canvas, size, cy, h, swell, glass);
    }
  }

  void _paintOmarchy(Canvas canvas, Size size, double cy, double glass) {
    const trackH = 4.0;
    final knobD = 12.0 + 1.8 * glass;
    final cx = sliderCentreFor(shown.value, size.width, knobD);
    const r = Radius.circular(2);
    canvas.drawRRect(
      RRect.fromLTRBR(0, cy - trackH / 2, size.width, cy + trackH / 2, r),
      Paint()..color = ink.withValues(alpha: 0.16),
    );
    canvas.drawRRect(
      RRect.fromLTRBR(0, cy - trackH / 2, cx, cy + trackH / 2, r),
      Paint()..color = ink,
    );
    final center = Offset(cx, cy);
    canvas.drawCircle(center, knobD / 2 + 1.5, Paint()..color = panelBg);
    canvas.drawCircle(center, knobD / 2, Paint()..color = ink);
    if (_hasRing) {
      _drawRing(
        canvas,
        RRect.fromRectAndRadius(
          Rect.fromCircle(center: center, radius: knobD / 2),
          Radius.circular(knobD / 2),
        ),
      );
    }
  }

  void _paintFluent(Canvas canvas, Size size, double cy, double glass) {
    const trackH = 4.0;
    const knobD = 18.0;
    final cx = sliderCentreFor(shown.value, size.width, knobD);
    const r = Radius.circular(2);
    canvas.drawRRect(
      RRect.fromLTRBR(0, cy - trackH / 2, size.width, cy + trackH / 2, r),
      Paint()..color = ink.withValues(alpha: dark ? 0.22 : 0.18),
    );
    canvas.drawRRect(
      RRect.fromLTRBR(0, cy - trackH / 2, cx, cy + trackH / 2, r),
      Paint()..color = accent,
    );
    final center = Offset(cx, cy);
    canvas.drawCircle(
      center,
      knobD / 2,
      Paint()..color = dark ? const Color(0xff454545) : _white,
    );
    canvas.drawCircle(
      center,
      knobD / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = (dark ? _white : _black).withValues(alpha: 0.18),
    );
    canvas.drawCircle(center, 4.5 + 1.5 * glass, Paint()..color = accent);
    if (_hasRing) {
      _drawRing(
        canvas,
        RRect.fromRectAndRadius(
          Rect.fromCircle(center: center, radius: knobD / 2),
          const Radius.circular(knobD / 2),
        ),
      );
    }
  }

  void _paintExpressive(
    Canvas canvas,
    Size size,
    double cy,
    double glass, {
    required bool isAx,
  }) {
    final trackH = isAx ? 14.0 : 8.0;
    const handleW = 4.0;
    final handleH = (isAx ? 22.0 : 20.0) + 2.0 * glass;
    final cx = sliderCentreFor(shown.value, size.width, handleW + 8);
    const gap = 4.0;
    final r = Radius.circular(isAx ? 7 : 4);
    if (cx + gap < size.width) {
      canvas.drawRRect(
        RRect.fromLTRBR(
          math.min(size.width, cx + gap),
          cy - trackH / 2,
          size.width,
          cy + trackH / 2,
          r,
        ),
        Paint()
          ..color = isAx
              ? ink.withValues(alpha: dark ? 0.14 : 0.12)
              : accent.withValues(alpha: dark ? 0.22 : 0.20),
      );
    }
    if (cx - gap > 0) {
      canvas.drawRRect(
        RRect.fromLTRBR(
          0,
          cy - trackH / 2,
          math.max(0, cx - gap),
          cy + trackH / 2,
          r,
        ),
        Paint()..color = accent,
      );
    }
    final handle = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy), width: handleW, height: handleH),
      const Radius.circular(2),
    );
    if (isAx) {
      canvas.drawRRect(
        handle.inflate(2),
        Paint()..color = dark ? _black : _white,
      );
    }
    canvas.drawRRect(handle, Paint()..color = accent);
    if (_hasRing) _drawRing(canvas, handle);
  }

  void _paintThinTrack(Canvas canvas, Size size, double cy, double glass) {
    final isGnome = archetype == KitShellArchetype.gnome;
    final isPlasma = archetype == KitShellArchetype.plasma;
    final isCosmic = archetype == KitShellArchetype.cosmic;
    final trackH = (isGnome || isPlasma || isCosmic) ? 4.0 : 6.0;
    final knobD = ((isGnome || isPlasma) ? 16.0 : 14.0) + 2.0 * glass;
    final cx = sliderCentreFor(shown.value, size.width, knobD);
    final r = Radius.circular(trackH / 2);
    canvas.drawRRect(
      RRect.fromLTRBR(0, cy - trackH / 2, size.width, cy + trackH / 2, r),
      Paint()..color = ink.withValues(alpha: dark ? 0.18 : 0.16),
    );
    canvas.drawRRect(
      RRect.fromLTRBR(0, cy - trackH / 2, cx, cy + trackH / 2, r),
      Paint()..color = accent,
    );
    final center = Offset(cx, cy);
    if (shade > 0 && !isCosmic) {
      canvas.drawCircle(
        center + const Offset(0, 1),
        knobD / 2,
        Paint()
          ..color = _black.withValues(alpha: 0.22 * shade)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
      );
    }
    canvas.drawCircle(
      center,
      knobD / 2,
      Paint()..color = isCosmic ? accent : _white,
    );
    if (!isCosmic && (isPlasma || !dark)) {
      canvas.drawCircle(
        center,
        knobD / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isPlasma ? 1.4 : 0.8
          ..color = isPlasma ? accent : _black.withValues(alpha: 0.16),
      );
    }
    if (_hasRing) {
      _drawRing(
        canvas,
        RRect.fromRectAndRadius(
          Rect.fromCircle(center: center, radius: knobD / 2),
          Radius.circular(knobD / 2),
        ),
      );
    }
  }

  void _paintCapsuleGlass(
    Canvas canvas,
    Size size,
    double cy,
    double h,
    double swell,
    double glass,
  ) {
    final denialCapsule = archetype == KitShellArchetype.denial;
    final macCapsule = capsuleTrack && !denialCapsule;
    final macSettings = !capsuleTrack && !denialCapsule;
    final baseTrack = macCapsule
        ? (h * 0.20)
        : macSettings
        ? (h * 0.28)
        : (capsuleTrack ? (h * 0.44) : (h / 3));
    // Fluid vertical micro-expansion while actively dragging (continuity-craft).
    final track = macCapsule
        ? baseTrack * (1.0 + 0.34 * glass)
        : baseTrack;
    final double stretch = macCapsule ? overdrag.value : 0.0;
    final double leftEdge = stretch < 0 ? stretch : 0.0;
    final double rightEdge = size.width + (stretch > 0 ? stretch : 0.0);
    final knobRestW = macCapsule
        ? h * 1.24
        : macSettings
        ? h * 1.625
        : (capsuleTrack ? h * 1.32 : h * 1.5);
    final knobRestH = macCapsule
        ? h * 0.74
        : macSettings
        ? h * 0.94
        : (capsuleTrack ? h * 0.88 : h);
    final centre =
        sliderCentreFor(shown.value, size.width, knobRestW) + stretch * 0.65;
    final fill = macCapsule
        ? _white
        : capsuleTrack
        ? Color.lerp(_white, accent, 0.10 * glass)!
        : macSettings
        ? accent
        : Color.lerp(accent, _black, 0.24 * glass)!;
    final groove = ink.withValues(
      alpha: macCapsule
          ? (dark ? 0.26 : 0.18)
          : macSettings
          ? (dark ? 0.26 : 0.18)
          : (capsuleTrack ? (dark ? 0.20 : 0.15) : 0.16),
    );
    final radius = Radius.circular(square ? 0 : track / 2);

    final double reveal = macCapsule
        ? knobReveal.value.clamp(0.0, 1.0).toDouble()
        : 1.0;
    final trackRect = RRect.fromLTRBR(
      leftEdge,
      cy - track / 2,
      rightEdge,
      cy + track / 2,
      radius,
    );
    canvas.drawRRect(trackRect, Paint()..color = groove);
    // When the capsule knob is hidden at rest (macOS HUD / Control Centre),
    // span the fill cleanly from true 0% (zero leftover stub) to true 100%
    // (flush to the right edge), morphing smoothly to knob `centre` on hover.
    final double rawEnd =
        shown.value.clamp(0.0, 1.0) * size.width + (stretch > 0 ? stretch : 0.0);
    final double fillEnd = macCapsule
        ? (rawEnd + (centre - rawEnd) * reveal)
        : centre;
    if (fillEnd - leftEdge > 0.5) {
      canvas.drawRRect(
        RRect.fromLTRBR(
          leftEdge,
          cy - track / 2,
          fillEnd,
          cy + track / 2,
          radius,
        ),
        Paint()..color = fill,
      );
    }
    if (capsuleTrack && !macCapsule) {
      canvas.drawRRect(
        trackRect.deflate(0.35),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.7
          ..color = (dark ? _white : _black).withValues(
            alpha: dark ? 0.18 : 0.08,
          ),
      );
    }
    if (reveal <= 0.005) {
      if (_hasRing) {
        _drawRing(
          canvas,
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(centre, cy),
              width: knobRestW,
              height: knobRestH,
            ),
            Radius.circular(square ? 0 : knobRestH / 2),
          ),
        );
      }
      return;
    }

    final double rScale = 0.68 + 0.32 * reveal;
    final double holdExpand = math.max(0.0, swell);
    final stretched = kitSliderStretchedSize(
      baseWidth: knobRestW * (1.0 + 0.42 * holdExpand) * rScale,
      baseHeight: knobRestH * (1.0 + 0.52 * holdExpand) * rScale,
      velStretch: velStretch.value,
    );
    final double knobHeightNow = stretched.height;
    final double knobWidthNow = stretched.width;
    final box = Rect.fromCenter(
      center: Offset(centre, cy),
      width: knobWidthNow,
      height: knobHeightNow,
    );
    final knob = RRect.fromRectAndRadius(
      box,
      Radius.circular(square ? 0 : knobHeightNow / 2),
    );

    if (flat) {
      canvas.drawRRect(
        knob,
        Paint()
          ..color = Color.lerp(ink, accent, glass)!.withValues(alpha: reveal),
      );
      if (_hasRing) _drawRing(canvas, knob);
      return;
    }

    canvas
      ..save()
      ..clipPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRect(box.inflate(24)),
          Path()..addRRect(knob),
        ),
      )
      ..drawRRect(
        knob.shift(Offset(0, 1 + 0.8 * glass)),
        Paint()
          ..color = _black.withValues(
            alpha: (0.22 - 0.06 * glass) * shade * reveal,
          )
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            2.2 + 2.6 * glass,
          ),
      )
      ..restore();

    canvas
      ..save()
      ..clipRRect(knob);
    if (glass > 0) {
      // Optical dome magnification inside the lifted glass capsule (inspired
      // by iOS/macOS 26 & glisse): magnify the underlying track 1.34x with
      // subtle edge refraction flare at the left/right bevels, zero extra
      // BackdropFilter passes.
      final thick = track * (1.0 + 0.34 * glass);
      final flare = track * (1.0 + 0.48 * glass);
      final lensFill = macCapsule
          ? _white
          : Color.lerp(fill, _white, 0.14 * glass)!;
      final lensGroove = groove.withValues(
        alpha: (groove.a * (1.0 + 0.28 * glass)).clamp(0.0, 1.0),
      );
      final leftEdgeW = math.min(box.width * 0.16, 4.5);
      canvas
        ..drawRect(
          Rect.fromLTRB(centre, cy - thick / 2, box.right, cy + thick / 2),
          Paint()..color = lensGroove,
        )
        ..drawRect(
          Rect.fromLTRB(box.left, cy - thick / 2, centre, cy + thick / 2),
          Paint()..color = lensFill,
        )
        // Subtle bevel magnification pinch near the left & right curved rims.
        ..drawRect(
          Rect.fromLTRB(
            box.left,
            cy - flare / 2,
            math.min(centre, box.left + leftEdgeW),
            cy + flare / 2,
          ),
          Paint()..color = lensFill.withValues(alpha: lensFill.a * 0.45 * glass),
        )
        ..drawRect(
          Rect.fromLTRB(
            math.max(centre, box.right - leftEdgeW),
            cy - flare / 2,
            box.right,
            cy + flare / 2,
          ),
          Paint()
            ..color = lensGroove.withValues(alpha: lensGroove.a * 0.45 * glass),
        );
    }
    canvas.drawRect(
      box,
      Paint()..color = _white.withValues(alpha: (1.0 - 0.88 * glass) * reveal),
    );
    if (glass > 0) {
      canvas
        ..drawRect(
          box,
          Paint()..color = _black.withValues(alpha: 0.05 * glass * reveal),
        )
        ..drawRect(
          Rect.fromLTRB(box.left, box.top, box.right, cy),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                _white.withValues(alpha: 0.52 * glass * reveal),
                _white.withValues(alpha: 0),
              ],
            ).createShader(box),
        )
        ..drawRect(
          Rect.fromLTRB(box.left, cy, box.right, box.bottom),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: <Color>[
                _white.withValues(alpha: 0.26 * glass * reveal),
                _white.withValues(alpha: 0),
              ],
            ).createShader(box),
        );
    }
    canvas.restore();

    if (glass > 0) {
      canvas
        ..drawRRect(
          knob,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.85
            ..color = _black.withValues(alpha: 0.30 * glass * reveal),
        )
        ..drawRRect(
          knob.deflate(0.7),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.15
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[
                _white.withValues(alpha: 0.94 * glass * reveal),
                _white.withValues(alpha: 0.45 * glass * reveal),
              ],
            ).createShader(box),
        );
    } else if (!dark) {
      canvas.drawRRect(
        knob,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.5
          ..color = _black.withValues(alpha: 0.08 * reveal),
      );
    }
    if (_hasRing) _drawRing(canvas, knob);
  }

  void _drawRing(Canvas canvas, RRect knob) => kitPaintFocusHalo(
    canvas,
    knob,
    accent: accent,
    progress: ringProgress.value,
    dark: dark,
    flat: flat,
    square: square,
    entering: ringEntering,
    outset: 0.0,
    pulse: stepPulse.value,
  );

  @override
  bool shouldRepaint(KitSliderPainter old) =>
      old.knobReveal != knobReveal ||
      old.ringEntering != ringEntering ||
      old.knobHeight != knobHeight ||
      old.accent != accent ||
      old.ink != ink ||
      old.panelBg != panelBg ||
      old.archetype != archetype ||
      old.variant != variant ||
      old.square != square ||
      old.flat != flat ||
      old.shade != shade ||
      old.capsuleTrack != capsuleTrack ||
      old.dark != dark;
}

