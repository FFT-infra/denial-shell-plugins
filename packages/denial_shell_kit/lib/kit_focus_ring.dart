import 'dart:math' as math;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import 'kit_feedback.dart';
import 'kit_motion.dart';
import 'kit_springs.dart';
import 'kit_style.dart';

/// Paints a style-aware keyboard focus ring around or inside [rrect].
///
/// On Liquid Glass / macOS looks (`!flat && !square`) this paints a razor-crisp,
/// zero-blur, semi-translucent Apple focus-blue band that hugs the control
/// snugly so underlying glass breathes through without neon haze. On solid
/// accent-filled controls ([contrastRim] = true), a clean hairline separates
/// the control edge from the focus band.
///
/// On flat / square archetypes (Omarchy, tiling bars) it paints a crisp
/// high-contrast hairline matching that aesthetic.
void kitPaintFocusHalo(
  Canvas canvas,
  RRect rrect, {
  required Color accent,
  required double progress,
  required bool dark,
  required bool flat,
  required bool square,
  bool inside = false,
  bool entering = true,
  double outset = 0.0,
  double pulse = 0.0,
  bool contrastRim = false,
}) {
  final alpha = KitFeedback.focusHaloOpacity(progress);
  if (alpha <= 0.004) return;

  final snap = KitFeedback.focusSnapOutset(
    progress: progress,
    entering: entering,
    inside: inside,
  );
  final pulseBoost = pulse.clamp(0.0, 1.0);

  if (flat || square) {
    const stroke = KitFeedback.ringWidth;
    final shift = inside ? -stroke / 2 : (outset + stroke / 2 + snap);
    final ringRect = _offsetRRect(rrect, shift, square: square);
    canvas.drawRRect(
      ringRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = accent.withValues(alpha: alpha),
    );
    return;
  }

  final effectiveOutset = contrastRim && !inside
      ? math.max(outset, 0.9)
      : outset;
  final haloStroke =
      (inside ? 2.6 : KitFeedback.glassHaloWidth) + 0.45 * pulseBoost;
  final centerShift = inside
      ? -(haloStroke / 2 + 0.5) + snap * 0.35
      : (effectiveOutset + haloStroke / 2 + snap + 0.22 * pulseBoost);
  final haloRect = _offsetRRect(rrect, centerShift, square: false);

  // Softly lifted Apple Focus Blue band: zero blur, crisp antialiased edges,
  // semi-translucent so glass surfaces and slider tracks breathe through.
  final bandColor = Color.lerp(
    accent,
    const Color(0xffffffff),
    dark ? 0.08 : 0.10,
  )!;
  canvas.drawRRect(
    haloRect,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = haloStroke
      ..color = bandColor.withValues(
        alpha: ((dark ? 0.66 : 0.56) + 0.08 * pulseBoost) * alpha,
      ),
  );

  // On solid-accent controls (e.g. ON switch track, checked box, primary
  // button) paint a crisp thin light separator between the control edge and
  // the focus band so the ring never blends into an identical blue fill.
  if (contrastRim && !inside) {
    final rimShift = effectiveOutset * 0.5 + snap * 0.5;
    final rimRect = _offsetRRect(rrect, rimShift, square: false);
    canvas.drawRRect(
      rimRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = (dark ? const Color(0xddffffff) : const Color(0xf2ffffff))
            .withValues(alpha: alpha),
    );
  }
}

RRect _offsetRRect(RRect base, double delta, {required bool square}) {
  if (delta == 0) return base;
  final rect = delta > 0 ? base.outerRect.inflate(delta) : base.outerRect.deflate(-delta);
  if (rect.width <= 0 || rect.height <= 0) return base;
  if (square) return RRect.fromRectAndRadius(rect, Radius.zero);
  Radius adjust(Radius r) => Radius.elliptical(
    math.max(0.0, r.x + delta),
    math.max(0.0, r.y + delta),
  );
  return RRect.fromRectAndCorners(
    rect,
    topLeft: adjust(base.tlRadius),
    topRight: adjust(base.trRadius),
    bottomRight: adjust(base.brRadius),
    bottomLeft: adjust(base.blRadius),
  );
}

/// Smoothly scrolls the nearest enclosing [Scrollable] just enough to keep the
/// newly keyboard-focused widget cleanly visible with breathing room.
void kitEnsureFocusedVisible(BuildContext context) {
  if (Scrollable.maybeOf(context) == null) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted) return;
    final scrollable = Scrollable.maybeOf(context);
    if (scrollable == null) return;
    final itemBox = context.findRenderObject();
    final viewBox = scrollable.context.findRenderObject();
    if (itemBox is! RenderBox ||
        viewBox is! RenderBox ||
        !itemBox.hasSize ||
        !viewBox.hasSize) {
      return;
    }
    final topLeft = itemBox.localToGlobal(Offset.zero, ancestor: viewBox);
    final bottom = topLeft.dy + itemBox.size.height;
    const pad = 6.0;
    if (topLeft.dy < pad) {
      Scrollable.ensureVisible(
        context,
        duration: KitMotion.duration(context, KitMotion.enter),
        curve: KitMotion.outCubic,
        alignment: 0.08,
      );
    } else if (bottom > viewBox.size.height - pad) {
      Scrollable.ensureVisible(
        context,
        duration: KitMotion.duration(context, KitMotion.enter),
        curve: KitMotion.outCubic,
        alignment: 0.92,
      );
    }
  });
}

/// Spring-driven foreground focus halo overlay.
///
/// Contracts crisply onto its child on keyboard focus-in and exits rapidly on
/// blur so consecutive controls never leave muddy overlapping ghost rings.
class KitFocusRing extends StatefulWidget {
  const KitFocusRing({
    required this.active,
    required this.radius,
    required this.child,
    this.inside = false,
    this.outset = 0.0,
    this.contrastRim = false,
    super.key,
  });

  final bool active;
  final BorderRadius radius;
  final bool inside;
  final double outset;
  final bool contrastRim;
  final Widget child;

  @override
  State<KitFocusRing> createState() => _KitFocusRingState();
}

class _KitFocusRingState extends State<KitFocusRing>
    with SingleTickerProviderStateMixin {
  // Snappy spring with subtle organic settle on focus-in; critically damped
  // ultra-fast exit on blur so previous rows clear cleanly.
  static const KitSpringTuning _enterTuning = KitSpringTuning(580, 0.86);
  static const KitSpringTuning _exitTuning = KitSpringTuning(860, 1.0);

  late final KitSpring _progress = KitSpring(
    widget.active ? 1.0 : 0.0,
    _enterTuning,
  );
  late final KitSprings _springs = KitSprings(this, <KitSpring>[_progress]);
  bool _entering = true;

  @override
  void didUpdateWidget(KitFocusRing old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) {
      _entering = widget.active;
      _progress
        ..tune(widget.active ? _enterTuning : _exitTuning)
        ..target = widget.active ? 1.0 : 0.0;
      _springs.kick(reduceMotion: KitMotion.reduced(context));
    }
  }

  @override
  void dispose() {
    _springs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    return CustomPaint(
      foregroundPainter: _KitFocusRingPainter(
        repaint: _springs,
        progress: _progress,
        entering: _entering,
        radius: widget.radius,
        accent: style.accent(theme),
        dark: theme.brightness == Brightness.dark,
        flat: style.flat,
        square: style.square,
        inside: widget.inside,
        outset: widget.outset,
        contrastRim: widget.contrastRim,
      ),
      child: widget.child,
    );
  }
}

class _KitFocusRingPainter extends CustomPainter {
  _KitFocusRingPainter({
    required Listenable repaint,
    required this.progress,
    required this.entering,
    required this.radius,
    required this.accent,
    required this.dark,
    required this.flat,
    required this.square,
    required this.inside,
    required this.outset,
    required this.contrastRim,
  }) : super(repaint: repaint);

  final KitSpring progress;
  final bool entering;
  final BorderRadius radius;
  final Color accent;
  final bool dark;
  final bool flat;
  final bool square;
  final bool inside;
  final double outset;
  final bool contrastRim;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final p = progress.value;
    if (p <= 0.004) return;
    final rrect = radius.toRRect(Offset.zero & size);
    kitPaintFocusHalo(
      canvas,
      rrect,
      accent: accent,
      progress: p,
      dark: dark,
      flat: flat,
      square: square,
      inside: inside,
      entering: entering,
      outset: outset,
      contrastRim: contrastRim,
    );
  }

  @override
  bool shouldRepaint(_KitFocusRingPainter old) =>
      old.entering != entering ||
      old.radius != radius ||
      old.accent != accent ||
      old.dark != dark ||
      old.flat != flat ||
      old.square != square ||
      old.inside != inside ||
      old.outset != outset ||
      old.contrastRim != contrastRim;
}
