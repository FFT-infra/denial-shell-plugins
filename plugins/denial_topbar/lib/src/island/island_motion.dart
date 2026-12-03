import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:denial_shell_kit/continuous_corners.dart';
import 'package:denial_shell_kit/kit_control_math.dart';
import 'package:denial_shell_kit/kit_motion.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../bar_tokens.dart';
import 'island_shape.dart';
import 'island_skin.dart';

/// Values that stand in for settings the island does not have yet. Each one
/// is read in a single place, so giving it a field later is one edit.
abstract final class IslandDefaults {
  /// A press elsewhere this soon after the panel opened is the press that
  /// opened it.
  static const Duration outsideGuard = Duration(milliseconds: 150);
}

/// How the island moves under one look: the springs of its outline, its
/// content and its bubbles. Every spring runs on the kit's paced clock, so
/// the speed setting and reduced motion reach all of them.
@immutable
class IslandFeel {
  const IslandFeel({
    required this.grow,
    required this.shrink,
    required this.reshape,
    required this.slot,
    required this.content,
    required this.contentOut,
    required this.split,
    required this.merge,
    required this.pop,
    required this.hover,
    required this.veil,
    required this.level,
    required this.press,
    required this.gulp,
    required this.swap,
  });

  /// Calibrated against macOS/iOS Dynamic Island references (`boring.notch`
  /// open 0.42s/0.80, close 0.45s/1.0, interactive 0.38s/0.80;
  /// `DynamicNotchKit` 0.32–0.35s / 0.76–0.85): composed mass with subtle
  /// 1–2% organic overshoot and zero cartoonish rubber wobble.
  static const IslandFeel liquid = IslandFeel(
    grow: KitSpringTuning(224, 0.78),
    shrink: KitSpringTuning(195, 1.00),
    reshape: KitSpringTuning(247, 0.80),
    slot: KitSpringTuning(247, 1.00),
    content: KitSpringTuning(322, 1.00),
    contentOut: KitSpringTuning(640, 1.00),
    split: KitSpringTuning(240, 0.80),
    merge: KitSpringTuning(220, 0.96),
    pop: KitSpringTuning(360, 0.80),
    hover: KitSpringTuning(400, 0.82),
    veil: KitSpringTuning(280, 1.00),
    level: KitSpringTuning(340, 0.88),
    press: KitSpringTuning(400, 0.80),
    gulp: 0.0,
    swap: 0.88,
  );

  /// Calibrated macOS Dynamic Island / Notch feel matching `boring.notch`
  /// (open 0.42s / ζ=0.80, close 0.45s / ζ=1.00) and `DynamicNotchKit`
  /// (reshape 0.40s / ζ=0.84) so macOS gets composed, silky spring physics
  /// rather than dead-beat stiff snaps.
  static const IslandFeel macos = IslandFeel(
    grow: KitSpringTuning(224, 0.80),
    shrink: KitSpringTuning(195, 1.00),
    reshape: KitSpringTuning(247, 0.84),
    slot: KitSpringTuning(247, 1.00),
    content: KitSpringTuning(322, 1.00),
    contentOut: KitSpringTuning(640, 1.00),
    split: KitSpringTuning(240, 0.80),
    merge: KitSpringTuning(220, 0.96),
    pop: KitSpringTuning(360, 0.80),
    hover: KitSpringTuning(400, 0.82),
    veil: KitSpringTuning(280, 1.00),
    level: KitSpringTuning(340, 0.88),
    press: KitSpringTuning(400, 0.82),
    gulp: 0.0,
    swap: 0.88,
  );

  static final Map<KitStyle, IslandFeel> _made = <KitStyle, IslandFeel>{};

  /// The feel of [style]. Liquid and macOS looks get calibrated benchmark
  /// springs; every other look gets dead-beat motion tuned to its own
  /// [KitPanelEntry] and popup spring pace.
  static IslandFeel of(KitStyle style) {
    if (style.liquid) return liquid;
    if (style.archetype == KitShellArchetype.macos) return macos;
    return _made.putIfAbsent(style, () {
      final pace = islandPace(style.panelGrow.stiffness);
      final (growBase, shrinkBase, gulpBase) = switch (style.look.entry) {
        KitPanelEntry.fade => (640.0, 720.0, 0.25),
        KitPanelEntry.slide => (480.0, 580.0, 0.6),
        KitPanelEntry.zoom => (380.0, 480.0, 0.9),
        KitPanelEntry.grow => (440.0, 560.0, 0.7),
      };
      KitSpringTuning still(double stiffness) => KitSpringTuning(
        stiffness * pace,
        islandDamping(0.7, liquid: false),
      );
      return IslandFeel(
        grow: still(growBase),
        shrink: still(shrinkBase),
        reshape: still(growBase),
        slot: still(growBase),
        content: still(420),
        contentOut: still(1000),
        split: still(400),
        merge: still(500),
        pop: still(460),
        hover: still(460),
        veil: still(300),
        level: still(520),
        press: KitSpringTuning(
          style.pressTuning.stiffness,
          islandDamping(style.pressTuning.dampingRatio, liquid: false),
        ),
        gulp: gulpBase,
        swap: islandDamping(liquid.swap, liquid: false),
      );
    });
  }

  /// The outline opening into a card: a slight overshoot where the look
  /// allows one.
  final KitSpringTuning grow;

  /// The outline going back to the pill: critically damped.
  final KitSpringTuning shrink;

  /// The pill changing width for new content.
  final KitSpringTuning reshape;

  /// The room the bar keeps for the pill. Its neighbours move with it, so
  /// it never bounces.
  final KitSpringTuning slot;

  /// The card's content arriving once the outline has opened for it, and
  /// leaving ahead of the outline.
  final KitSpringTuning content;
  final KitSpringTuning contentOut;

  /// A bubble leaving the pill, and returning to it.
  final KitSpringTuning split;
  final KitSpringTuning merge;

  /// The breath the island takes when an item arrives.
  final KitSpringTuning pop;

  /// The pill swelling under a pointer, and fading out of its way.
  final KitSpringTuning hover;
  final KitSpringTuning veil;

  /// A bar, a ring or a dot following its value.
  final KitSpringTuning level;

  /// The pill giving under a press and coming back.
  final KitSpringTuning press;

  /// How hard that breath is drawn: the scale's starting speed, per second.
  final double gulp;

  /// The damping of the curve one piece of content replaces another on;
  /// see [islandSpringCurve].
  final double swap;
}

/// [islandSpringCurve] as a curve for a timed transition.
class IslandSpringCurve extends Curve {
  const IslandSpringCurve(this.damping);

  final double damping;

  @override
  double transformInternal(double t) => islandSpringCurve(t, damping);
}

/// Replaces one piece of content with another, with a sense of direction.
/// What leaves blurs, shrinks and drifts away first; what arrives waits a
/// moment, then comes in from [from] slightly small and settles on the
/// look's spring curve, so it lands the way the outline around it does.
class IslandSwap extends StatelessWidget {
  const IslandSwap({
    required this.child,
    this.from = Offset.zero,
    this.distance = 10,
    this.shrink = 0.1,
    this.alignment = Alignment.center,
    this.duration,
    this.reverseDuration,
    this.blurs,
    super.key,
  });

  /// Must carry a key that changes with the content.
  final Widget child;

  /// The side the new content comes from, as a unit offset: (1, 0) is the
  /// right, (0, -1) is above. Zero swaps in place.
  final Offset from;
  final double distance;

  /// How much smaller than itself the content is as it comes and goes.
  final double shrink;
  final AlignmentGeometry alignment;
  final Duration? duration;
  final Duration? reverseDuration;
  final bool? blurs;

  @override
  Widget build(BuildContext context) {
    final key = child.key;
    final style = KitStyle.of(context);
    final feel = IslandFeel.of(style);
    return AnimatedSwitcher(
      duration: KitMotion.duration(
        context,
        duration ?? BarTokens.islandContentIn,
      ),
      reverseDuration: KitMotion.duration(
        context,
        reverseDuration ?? BarTokens.islandContentOut,
      ),
      layoutBuilder: (current, previous) => Stack(
        alignment: alignment,
        clipBehavior: Clip.none,
        children: <Widget>[...previous, ?current],
      ),
      transitionBuilder: (child, animation) => _SwapMotion(
        animation: animation,
        incoming: child.key == key,
        from: from * distance,
        shrink: shrink,
        damping: feel.swap,
        // A look with no blur behind its panels has none in here either.
        blurs: blurs ?? style.glassy,
        child: child,
      ),
      child: child,
    );
  }
}

class _SwapMotion extends AnimatedWidget {
  const _SwapMotion({
    required Animation<double> animation,
    required this.incoming,
    required this.from,
    required this.shrink,
    required this.damping,
    required this.blurs,
    required this.child,
  }) : super(listenable: animation);

  final bool incoming;
  final Offset from;
  final double shrink;
  final double damping;
  final bool blurs;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final value = (listenable as Animation<double>).value;
    final double opacity;
    final double scale;
    final double blur;
    final Offset offset;
    if (incoming) {
      // Crisp SwiftUI `.contentTransition(.interpolate)`-style arrival: minimal
      // overlap gap (0.14) and restrained soft blur (<= 2.2) so small digits
      // and titles never look smeared during rapid stepping.
      final arrived = islandSpringCurve(kitPhase(value, 0.14, 1), damping);
      final clear = KitMotion.outCubic.transform(kitPhase(value, 0.14, 0.76));
      opacity = clear;
      scale = 1 - shrink * (1 - arrived);
      blur = 2.0 * (1 - clear);
      offset = from * (1 - arrived);
    } else {
      final gone = KitMotion.inCubic.transform(1 - value);
      opacity = 1 - KitMotion.out.transform(1 - value);
      scale = 1 - shrink * gone;
      blur = 2.4 * gone;
      offset = from * (-0.65 * gone);
    }
    return IgnorePointer(
      ignoring: !incoming,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: offset,
          child: Transform.scale(
            scale: scale,
            child: ImageFiltered(
              enabled: blurs && blur > 0.3,
              imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// A bubble beside the pill, as the body's painter needs it.
@immutable
class IslandDrop {
  const IslandDrop(this.box, this.neck);

  final Rect box;

  /// The neck's thickness as a share of the bubble's radius; 0 is none.
  final double neck;

  @override
  bool operator ==(Object other) =>
      other is IslandDrop && other.box == box && other.neck == neck;

  @override
  int get hashCode => Object.hash(box, neck);
}

/// The island's body: the pill, the bubbles on either side of it and the
/// necks that join them while they part, filled as one shape so a join has
/// no seam.
class IslandBlobPainter extends CustomPainter {
  const IslandBlobPainter({
    required this.body,
    required this.radius,
    required this.drops,
    required this.bubbleRadius,
    required this.shadow,
    required this.skin,
    this.notch = false,
  });

  final Rect body;
  final double radius;

  /// The bubbles there are now, on whichever side each stands.
  final List<IslandDrop> drops;
  final double bubbleRadius;

  /// 0 for the pill in the bar, 1 for the open card over the desktop.
  final double shadow;
  final IslandSkin skin;
  final bool notch;

  /// Builds a single continuous notch cutout perimeter with top concave ears
  /// curving seamlessly into the vertical walls and rounded bottom corners, with
  /// zero internal vertical seams. When [closed] is false, omits the top
  /// screen-bezel edge for crisp perimeter stroking.
  static Path notchPath(Rect body, double radius, {bool closed = true}) {
    final r = radius.clamp(0.0, math.min(body.width, body.height) / 2);
    final flare = math.min(14.0, math.min(body.height * 0.48, r * 0.65 + 4.0));
    final path = Path()
      ..moveTo(body.left - flare, body.top)
      ..quadraticBezierTo(body.left, body.top, body.left, body.top + flare)
      ..lineTo(body.left, body.bottom - r)
      ..quadraticBezierTo(body.left, body.bottom, body.left + r, body.bottom)
      ..lineTo(body.right - r, body.bottom)
      ..quadraticBezierTo(body.right, body.bottom, body.right, body.bottom - r)
      ..lineTo(body.right, body.top + flare)
      ..quadraticBezierTo(body.right, body.top, body.right + flare, body.top);
    if (closed) path.close();
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final Path bodyPath = notch
        ? notchPath(body, radius, closed: true)
        : continuousRoundedRectPath(body, radius);
    var shape = bodyPath;
    for (final drop in drops) {
      final box = drop.box;
      shape = Path.combine(
        PathOperation.union,
        shape,
        continuousRoundedRectPath(box, bubbleRadius),
      );
      // The neck runs from where the pill's edge is still straight to the
      // bubble's middle. Its two edges are curves whose midpoints sit the
      // neck's thickness from the centre line, so they pinch together as
      // it thins.
      final right = box.center.dx > body.center.dx;
      final from = right
          ? math.max(body.left, body.right - radius)
          : math.min(body.right, body.left + radius);
      final to = box.center.dx;
      if (drop.neck <= 0.03 || (to - from).abs() <= 0.5) continue;
      final half = box.height / 2;
      final middle = box.center.dy;
      final across = (from + to) / 2;
      final pull = 2 * half * drop.neck - half;
      shape = Path.combine(
        PathOperation.union,
        shape,
        Path()
          ..moveTo(from, middle - half)
          ..quadraticBezierTo(across, middle - pull, to, middle - half)
          ..lineTo(to, middle + half)
          ..quadraticBezierTo(across, middle + pull, from, middle + half)
          ..close(),
      );
    }
    final cast = shadow.clamp(0.0, 1.0) * skin.shadow;
    if (cast > 0.01) {
      canvas.drawPath(
        bodyPath.shift(const Offset(0, 12)),
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, 0.36 * cast)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15),
      );
    }
    canvas.drawPath(shape, Paint()..color = skin.fill);
    if (skin.edgeWidth <= 0) return;
    final strokePath = notch && drops.isEmpty
        ? notchPath(body, radius, closed: false)
        : shape;
    canvas.drawPath(
      strokePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = skin.edgeWidth
        ..color = skin.edge,
    );
  }

  @override
  bool shouldRepaint(IslandBlobPainter old) =>
      old.body != body ||
      old.radius != radius ||
      !listEquals(old.drops, drops) ||
      old.bubbleRadius != bubbleRadius ||
      old.shadow != shadow ||
      old.skin != skin ||
      old.notch != notch;
}
