import 'dart:ui' show lerpDouble;

import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_springs.dart';
import 'package:denial_design/kit_style.dart' show KitSpringTuning;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/widgets.dart';

import '../bar_settings.dart';
import 'island_body.dart';
import 'island_hud_controller.dart';
import 'island_motion.dart';
import 'island_shape.dart';
import 'island_skin.dart';

/// Which spring curve the outline is currently running on.
enum IslandShaping { reshape, grow, shrink }

/// Owns the outline, content, hover, press, split-bubble, and HUD boundary
/// springs for `Island`.
class IslandSpringRig {
  IslandSpringRig(TickerProvider vsync) {
    shape = KitSprings(vsync, <KitSpring>[
      w,
      h,
      r,
      content,
    ], tolerance: 0.01);
    feel = KitSprings(vsync, <KitSpring>[
      hoverFeel,
      pressFeel,
      pullX,
      pullY,
      veil,
      split,
      splitLeft,
      pop,
      hudEdge,
      swipeX,
      charge,
    ]);
  }

  final KitSpring w = KitSpring(
    IslandMetrics.rest,
    IslandFeel.liquid.reshape,
  );
  final KitSpring h = KitSpring(0, IslandFeel.liquid.reshape);
  final KitSpring r = KitSpring(0, IslandFeel.liquid.reshape);

  /// 0 shows the pill's face, 1 the card's content.
  final KitSpring content = KitSpring(0, IslandFeel.liquid.content);

  /// True while opening from pill to card, false while collapsing back.
  bool opening = false;
  Size aim = const Size(IslandMetrics.rest, 0);
  double aimRadius = 0;
  late final KitSprings shape;
  IslandShaping shaping = IslandShaping.reshape;
  bool shaped = false;
  bool wasOpen = false;
  bool cardBuilt = false;
  double compact = IslandMetrics.rest;

  final KitSpring hoverFeel = KitSpring(0, IslandFeel.liquid.hover);
  final KitSpring pressFeel = KitSpring(0, IslandFeel.liquid.press);
  final KitSpring veil = KitSpring(0, IslandFeel.liquid.veil);
  Offset pull = Offset.zero;
  final KitSpring pullX = KitSpring(0, IslandFeel.liquid.hover);
  final KitSpring pullY = KitSpring(0, IslandFeel.liquid.hover);
  final KitSpring split = KitSpring(0, IslandFeel.liquid.split);
  final KitSpring splitLeft = KitSpring(0, IslandFeel.liquid.split);
  final KitSpring pop = KitSpring(0, IslandFeel.liquid.pop);
  final KitSpring hudEdge = KitSpring(0, IslandFeel.liquid.pop);
  final KitSpring swipeX = KitSpring(0, IslandFeel.liquid.hover);
  final KitSpring charge = KitSpring(0, IslandFeel.liquid.press);
  late final KitSprings feel;

  int _arrivals = 0;

  void kick(BuildContext context, KitSprings group) {
    final moving = group.springs.any(
      (spring) => spring.value != spring.target || spring.velocity != 0,
    );
    if (moving) group.kick(reduceMotion: KitMotion.reduced(context));
  }

  KitSpringTuning _shapeTuning(IslandFeel f) => switch (shaping) {
    IslandShaping.grow => f.grow,
    IslandShaping.shrink => f.shrink,
    IslandShaping.reshape => f.reshape,
  };

  void aimShape(
    BuildContext context, {
    required double compactWidth,
    required double barHeight,
    required IslandFeel feelStyle,
    required IslandSkin skin,
    required IslandEngine engine,
    required Size Function(IslandKind kind) cardSizeOf,
    required bool dragging,
  }) {
    compact = compactWidth;
    final open = engine.card;
    final size = open == null ? Size(compactWidth, barHeight) : cardSizeOf(open);
    final radius = open == null
        ? skin.pill(barHeight)
        : islandCardRadius(skin, open, size);
    if ((open != null) != wasOpen) {
      wasOpen = open != null;
      opening = wasOpen;
      shaping = wasOpen ? IslandShaping.grow : IslandShaping.shrink;
    } else if (open == null && size.width != w.target) {
      shaping = IslandShaping.reshape;
    }
    // Width, height and corner share one tuning and start together, so the
    // outline is one move and never widens before it deepens.
    final tuning = _shapeTuning(feelStyle);
    for (final spring in <KitSpring>[w, h, r]) {
      spring.tune(tuning);
    }
    content.tune(open == null ? feelStyle.contentOut : feelStyle.content);
    aim = size;
    aimRadius = radius;
    if (dragging) return;
    content.target = open == null ? 0 : 1;
    release();
    if (!shaped) {
      shaped = true;
      for (final spring in shape.springs) {
        spring.settle();
      }
      return;
    }
    kick(context, shape);
  }

  void release() {
    w.target = aim.width;
    h.target = aim.height;
    r.target = aimRadius;
  }

  void aimFeel(
    BuildContext context, {
    required IslandFeel feelStyle,
    required BarSettings settings,
    required IslandEngine engine,
    required int bubbles,
    required bool hovered,
    required bool pressed,
    required bool yields,
    required VoidCallback onNewsWhileHovered,
  }) {
    final fade = settings.islandHoverFade;
    hoverFeel
      ..tune(feelStyle.hover)
      ..target = hovered && !fade && !engine.expanded ? 1 : 0;
    pressFeel
      ..tune(feelStyle.press)
      ..target = pressed ? 1 : 0;
    pullX.tune(feelStyle.hover);
    pullY.tune(feelStyle.hover);
    aimPull(settings: settings, hovered: hovered, expanded: engine.expanded);
    // Held, the pill gathers over exactly the time the press has to last;
    // let go, it springs back as any press does.
    final charging = pressed && engine.canExpand && !engine.expanded;
    charge
      ..tune(
        charging
            ? KitSpringTuning(
                islandChargeStiffness(
                  settings.islandLongPress.inMilliseconds / 1000,
                  KitMotion.speed,
                ),
                1,
              )
            : feelStyle.press,
      )
      ..target = charging ? 1 : 0;
    veil
      ..tune(feelStyle.veil)
      ..target = yields ? 1 : 0;
    split
      ..tune(bubbles > 0 ? feelStyle.split : feelStyle.merge)
      ..target = bubbles > 0 ? 1 : 0;
    splitLeft
      ..tune(bubbles > 1 ? feelStyle.split : feelStyle.merge)
      ..target = bubbles > 1 ? 1 : 0;
    pop.tune(feelStyle.pop);
    hudEdge.tune(feelStyle.pop);
    swipeX.tune(feelStyle.hover);
    if (engine.arrivals != _arrivals) {
      _arrivals = engine.arrivals;
      if (feelStyle.gulp > 0) pop.velocity -= feelStyle.gulp;
      if (hovered) onNewsWhileHovered();
      veil.target = 0;
    }
    kick(context, feel);
  }

  void aimPull({
    required BarSettings settings,
    required bool hovered,
    required bool expanded,
  }) {
    final leans = hovered && !settings.islandHoverFade && !expanded;
    pullX.target = leans ? pull.dx : 0;
    pullY.target = leans ? pull.dy : 0;
  }

  void onHudEdgeBump(BuildContext context, int edgeDir, bool isFreshHit) {
    hudEdge.target = edgeDir * 0.42;
    if (isFreshHit) {
      hudEdge.velocity = (hudEdge.velocity + edgeDir * 7.5).clamp(-10.0, 10.0);
      pullX.velocity = (pullX.velocity + edgeDir * 2.4).clamp(-4.2, 4.2);
      w.velocity = (w.velocity + 44.0).clamp(-64.0, 64.0);
      kick(context, shape);
    }
    kick(context, feel);
  }

  void onHudEdgeRelease(BuildContext context) {
    hudEdge.target = 0.0;
    kick(context, feel);
  }

  void holdDrag(
    BuildContext context, {
    required double barHeight,
    required Size cardSize,
    required double cardRadius,
    required double pillRadius,
    required double share,
  }) {
    void hold(KitSpring spring, double value) {
      spring
        ..value = value
        ..target = value
        ..velocity = 0;
    }

    hold(w, lerpDouble(compact, cardSize.width, share)!);
    hold(h, lerpDouble(barHeight, cardSize.height, share)!);
    hold(r, lerpDouble(pillRadius, cardRadius, share.clamp(0.0, 1.0))!);
    hold(content, share.clamp(0.0, 1.0));
    shape.kick(reduceMotion: KitMotion.reduced(context));
  }

  void dispose() {
    shape.dispose();
    feel.dispose();
  }
}

/// Tracks direction vectors for face and card transitions between states.
class IslandTransitionTracker {
  int pageTurn = 0;
  String _faceKey = '';
  IslandKind? _faceKind;
  Offset faceFrom = Offset.zero;
  IslandKind? _cardShown;
  Offset cardFrom = Offset.zero;

  void update({
    required IslandKind kind,
    required String faceKey,
    required IslandKind card,
    required List<IslandKind> pages,
    required int trackTurn,
  }) {
    if (faceKey != _faceKey) {
      final before = _faceKind;
      faceFrom = pageTurn != 0
          ? Offset(pageTurn.toDouble(), 0)
          : kind == IslandKind.track && before == IslandKind.track
          ? Offset(trackTurn.toDouble(), 0)
          : Offset(0, before == null || kind.index >= before.index ? 1 : -1);
      _faceKey = faceKey;
      _faceKind = kind;
    }
    if (card != _cardShown) {
      final before = _cardShown;
      final step = pageTurn != 0
          ? pageTurn
          : before == null || !pages.contains(before) || !pages.contains(card)
          ? 0
          : pages.indexOf(card) > pages.indexOf(before)
          ? 1
          : -1;
      cardFrom = Offset(step.toDouble(), 0);
      _cardShown = card;
    }
    pageTurn = 0;
  }
}
