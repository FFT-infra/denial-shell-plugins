import 'dart:math' as math;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import 'kit_feedback.dart';
import 'kit_motion.dart';
import 'kit_springs.dart';
import 'kit_style.dart';

/// Paints a style-aware keyboard focus halo around or inside [rrect].
///
/// On Liquid Glass / macOS looks (`!flat && !square`) this paints a layered
/// translucent accent halo with soft outer bloom and a crisp luminous inner
/// contour so the underlying frosted glass breathes through — staying legible
/// even over bright white knobs or active blue switch tracks.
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
  double outset = 1.5,
  double pulse = 0.0,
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

  final haloStroke =
      (inside ? 2.6 : KitFeedback.glassHaloWidth) + 0.5 * pulseBoost;
  final centerShift = inside
      ? -(haloStroke / 2 + 0.25) + snap * 0.4
      : (outset + haloStroke / 2 + snap + 0.45 * pulseBoost);
  final haloRect = _offsetRRect(rrect, centerShift, square: false);

  // 1. Soft optical bloom that feathers onto surrounding glass.
  if (!inside) {
    canvas.drawRRect(
      haloRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = KitFeedback.glassBloomWidth + 1.2 * pulseBoost
        ..color = accent.withValues(
          alpha: ((dark ? 0.30 : 0.24) + 0.08 * pulseBoost) * alpha,
        )
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          4.2 + 1.6 * pulseBoost,
        ),
    );
  } else {
    // Subtle inner glow so list-row rings feel fused with the glass surface.
    canvas.drawRRect(
      haloRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = haloStroke + 1.6
        ..color = accent.withValues(alpha: (dark ? 0.22 : 0.16) * alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
    );
  }

  // 2. Signature translucent Liquid Glass accent ring.
  canvas.drawRRect(
    haloRect,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = haloStroke
      ..color = accent.withValues(
        alpha: ((dark ? 0.72 : 0.64) + 0.10 * pulseBoost) * alpha,
      ),
  );

  // 3. Crisp luminous inner-edge rim for high-contrast separation on white
  //    knobs, active blue tracks, and light glass cards.
  final rimColor = Color.lerp(
    accent,
    const Color(0xffffffff),
    dark ? 0.38 : 0.28,
  )!;
  final rimShift = inside
      ? -(haloStroke - 0.55)
      : (outset + 0.55 + snap * 0.85);
  final rimRect = _offsetRRect(rrect, rimShift, square: false);
  canvas.drawRRect(
    rimRect,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85
      ..color = rimColor.withValues(alpha: (dark ? 0.54 : 0.40) * alpha),
  );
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
    this.outset = 1.5,
    super.key,
  });

  final bool active;
  final BorderRadius radius;
  final bool inside;
  final double outset;
  final Widget child;

  @override
  State<KitFocusRing> createState() => _KitFocusRingState();
}

class _KitFocusRingState extends State<KitFocusRing>
    with SingleTickerProviderStateMixin {
  // Snappy spring with subtle organic settle on focus-in; critically damped
  // ultra-fast exit on blur so previous rows clear cleanly.
  static const KitSpringTuning _enterTuning = KitSpringTuning(560, 0.84);
  static const KitSpringTuning _exitTuning = KitSpringTuning(820, 1.0);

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
      old.outset != outset;
}
