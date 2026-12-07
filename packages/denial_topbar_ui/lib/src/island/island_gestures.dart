import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_settings.dart';
import 'island_body.dart';
import 'island_hud_controller.dart';
import 'island_motion.dart';
import 'island_shape.dart';
import 'island_skin.dart';
import 'island_springs.dart';

/// Handles hover/absorption, dwell-fade, long-press, keyboard navigation, and
/// vertical/horizontal drag gestures for `Island`.
class IslandGestureController {
  IslandGestureController({
    required this.isMounted,
    required this.getContext,
    required this.getRef,
    required this.getSettings,
    required this.getBarHeight,
    required this.getSkin,
    required this.getEngine,
    required this.getRig,
    required this.getCardSize,
    required this.onSync,
    required this.onSetOpen,
    required this.onTakeKeys,
    required this.onTurn,
    required this.onRequestState,
  });

  final bool Function() isMounted;
  final BuildContext Function() getContext;
  final WidgetRef Function() getRef;
  final BarSettings Function() getSettings;
  final double Function() getBarHeight;
  final IslandSkin Function() getSkin;
  final IslandEngine Function() getEngine;
  final IslandSpringRig Function() getRig;
  final Size Function(IslandKind kind) getCardSize;
  final VoidCallback onSync;
  final void Function(bool open, {bool pinned}) onSetOpen;
  final VoidCallback onTakeKeys;
  final void Function(int step) onTurn;
  final VoidCallback onRequestState;

  final GlobalKey bodyKey = GlobalKey();
  final FocusNode focus = FocusNode(debugLabel: 'island');

  Timer? intent;
  Timer? leave;
  Timer? dwell;
  Timer? long;
  Timer? absorbRelease;
  StreamSubscription<Offset>? cursor;

  IslandKind card = IslandKind.home;
  DateTime openedAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool hovered = false;
  bool pressed = false;
  bool held = false;
  bool dwelt = false;
  bool news = false;
  double? dragFrom;
  double dragged = 0;
  double swiped = 0;

  bool yields({required IslandEngine engine, required BarSettings settings}) =>
      islandYields(
        fade: settings.islandHoverFade,
        dwelt: dwelt,
        expanded: engine.expanded,
        arriving: news || engine.kind == IslandKind.notice,
        pressed: pressed,
      );

  void didUpdateSettings(
    BarSettings oldSettings,
    BarSettings newSettings, {
    required bool expanded,
  }) {
    if (newSettings.islandHoverFade != oldSettings.islandHoverFade) {
      if (newSettings.islandHoverFade) {
        intent?.cancel();
        absorbRelease?.cancel();
        absorbRelease = null;
        if (hovered && !expanded) armDwell();
      } else {
        dwell?.cancel();
        dwell = null;
        dwelt = false;
      }
    }
    if (!newSettings.islandCursorAbsorb && oldSettings.islandCursorAbsorb) {
      absorbRelease?.cancel();
      absorbRelease = null;
      getRig().pull = Offset.zero;
    }
  }

  void dispose() {
    cursor?.cancel();
    intent?.cancel();
    leave?.cancel();
    dwell?.cancel();
    long?.cancel();
    absorbRelease?.cancel();
    focus.dispose();
  }

  Rect? bodyGlobalRect() {
    final box = bodyKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
  }

  bool within(
    Offset global, {
    double slack = 0,
    double? slackX,
    double? slackY,
  }) {
    final rect = bodyGlobalRect();
    if (rect == null) return false;
    final sx = slackX ?? slack;
    final sy = slackY ?? slack;
    return Rect.fromLTRB(
      rect.left - sx,
      rect.top - sy,
      rect.right + sx,
      rect.bottom + sy,
    ).contains(global);
  }

  Offset? pullFromGlobal(Offset global) {
    final rect = bodyGlobalRect();
    if (rect == null || rect.width <= 0 || rect.height <= 0) return null;
    final dx = ((global.dx - rect.left) / rect.width * 2 - 1).clamp(-1.35, 1.35);
    final dy = ((global.dy - rect.top) / rect.height * 2 - 1).clamp(-1.35, 1.35);
    return Offset(dx, dy);
  }

  void armDwell() {
    dwell?.cancel();
    final settings = getSettings();
    if (!settings.islandHoverFade) return;
    final engine = getEngine();
    dwell = Timer(settings.islandFadeDwell, () {
      if (!isMounted() || !hovered || engine.expanded) return;
      dwelt = true;
      cursor ??= getRef().read(denialBridgeProvider).cursorPositions.listen((
        at,
      ) {
        if (hovered && !within(at, slack: 4)) left();
      });
      onRequestState();
    });
  }

  void enter(PointerEnterEvent event) {
    leave?.cancel();
    absorbRelease?.cancel();
    absorbRelease = null;
    cursor?.cancel();
    cursor = null;
    if (hovered) return;
    hovered = true;
    final engine = getEngine();
    final rig = getRig();
    final settings = getSettings();
    final barHeight = getBarHeight();
    final context = getContext();
    engine.hold(DateTime.now());
    if (!settings.islandHoverFade && !engine.expanded) {
      final w = math.max(barHeight, rig.w.value);
      final h = math.max(1.0, barHeight);
      final dx = (event.localPosition.dx / w * 2 - 1).clamp(-1.0, 1.0);
      final dy = (event.localPosition.dy / h * 2 - 1).clamp(-1.0, 1.0);
      rig.pull = Offset(dx, dy);
      if (settings.islandCursorAbsorb) {
        final liquidBoost = KitStyle.of(context).liquid ? 1.0 : 0.72;
        rig.pullX.velocity += dx * 12 * liquidBoost;
        rig.pullY.velocity += dy * 10 * liquidBoost;
        rig.pop.velocity += 0.85 * liquidBoost;
        rig.w.velocity += 48 * liquidBoost;
        rig.kick(context, rig.shape);
      }
      rig.aimPull(
        settings: settings,
        hovered: hovered,
        expanded: engine.expanded,
      );
      rig.kick(context, rig.feel);
    }
    if (settings.islandHoverFade) {
      if (!engine.expanded && engine.kind != IslandKind.notice) armDwell();
    } else if (settings.islandHoverPeek &&
        !engine.expanded &&
        engine.tap == IslandTap.open &&
        engine.opens != IslandKind.home) {
      intent?.cancel();
      final delay = settings.islandHoverIntent;
      if (delay <= Duration.zero) {
        onSetOpen(true, pinned: false);
      } else {
        intent = Timer(delay, () {
          if (isMounted() && hovered) onSetOpen(true, pinned: false);
        });
      }
    }
    onSync();
  }

  void exit(PointerExitEvent event) {
    final engine = getEngine();
    final settings = getSettings();
    final isYielding = yields(engine: engine, settings: settings);
    if (isYielding && within(event.position)) return;
    final absorb =
        !engine.expanded &&
        !isYielding &&
        !pressed &&
        !settings.islandHoverFade &&
        dwell == null &&
        settings.islandCursorAbsorb;
    const slackX = 8.5;
    const slackY = 18.0;
    if (absorb && within(event.position, slackX: slackX, slackY: slackY)) {
      final rig = getRig();
      final context = getContext();
      cursor ??= getRef().read(denialBridgeProvider).cursorPositions.listen((
        at,
      ) {
        if (!hovered) return;
        if (!within(at, slackX: slackX, slackY: slackY)) {
          left();
          return;
        }
        final pulled = pullFromGlobal(at);
        if (pulled != null && (pulled - rig.pull).distance >= 0.015) {
          rig.pull = pulled;
          rig.aimPull(
            settings: getSettings(),
            hovered: hovered,
            expanded: getEngine().expanded,
          );
          rig.kick(context, rig.feel);
        }
      });
      absorbRelease?.cancel();
      absorbRelease = Timer(const Duration(milliseconds: 420), () {
        if (isMounted() && hovered) left();
      });
      return;
    }
    left();
  }

  void left() {
    absorbRelease?.cancel();
    absorbRelease = null;
    if (!hovered) return;
    final rig = getRig();
    final engine = getEngine();
    final settings = getSettings();
    final context = getContext();
    final lastPull = rig.pull;
    hovered = false;
    rig.pull = Offset.zero;
    if (!settings.islandHoverFade &&
        settings.islandCursorAbsorb &&
        !engine.expanded) {
      final liquidBoost = KitStyle.of(context).liquid ? 1.0 : 0.78;
      rig.pullX.velocity -= lastPull.dx * 14 * liquidBoost;
      rig.pullY.velocity -= lastPull.dy * 12 * liquidBoost;
      rig.pop.velocity -= 0.7 * liquidBoost;
      rig.aimPull(
        settings: settings,
        hovered: hovered,
        expanded: engine.expanded,
      );
      rig.kick(context, rig.feel);
    }
    dwelt = false;
    news = false;
    dwell?.cancel();
    dwell = null;
    intent?.cancel();
    cursor?.cancel();
    cursor = null;
    final now = DateTime.now();
    engine.release(now);
    if (engine.expanded && !engine.pinned) {
      leave?.cancel();
      final elapsed = now.difference(openedAt);
      final floor = IslandMetrics.minPreviewHold - elapsed;
      final grace = settings.islandLeaveGrace;
      final wait = floor > grace ? floor : grace;
      leave = Timer(wait, () {
        if (isMounted() && !hovered) onSetOpen(false);
      });
    }
    onSync();
  }

  void anyPointer(PointerEvent event) {
    if (event is! PointerDownEvent || !getEngine().expanded) return;
    if (within(event.position)) return;
    pressedOutside();
  }

  void pressedOutside() {
    if (!getEngine().expanded) return;
    if (DateTime.now().difference(openedAt) < IslandDefaults.outsideGuard) {
      return;
    }
    onSetOpen(false);
  }

  KeyEventResult key(FocusNode node, KeyEvent event) {
    if (!getEngine().pinned || event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }
    final logicalKey = event.logicalKey;
    if (logicalKey == LogicalKeyboardKey.escape) {
      onSetOpen(false);
    } else if (logicalKey == LogicalKeyboardKey.arrowLeft) {
      onTurn(-1);
    } else if (logicalKey == LogicalKeyboardKey.arrowRight) {
      onTurn(1);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void pressDown() {
    pressed = true;
    held = false;
    long?.cancel();
    long = Timer(getSettings().islandLongPress, () {
      if (!isMounted() || !pressed) return;
      held = true;
      pressed = false;
      onSetOpen(true);
    });
    onRequestState();
  }

  void pressUp() {
    pressed = false;
    long?.cancel();
    onRequestState();
  }

  void tap() {
    if (held) return;
    final engine = getEngine();
    switch (engine.tap) {
      case IslandTap.open:
        onSetOpen(true);
      case IslandTap.dismiss:
        engine.dismiss(DateTime.now());
        onSync();
    }
  }

  double get _travel => getCardSize(card).height - getBarHeight();

  void dragStart(DragStartDetails details) {
    long?.cancel();
    dragged = 0;
    final engine = getEngine();
    if (!engine.expanded && !engine.canExpand) return;
    final rig = getRig();
    rig.opening = !engine.expanded;
    card = engine.card ?? engine.opens;
    dragFrom = islandOpenShare(
      rig.h.value,
      getBarHeight(),
      getCardSize(card).height,
    );
    onRequestState();
  }

  void dragUpdate(DragUpdateDetails details) {
    final delta = details.primaryDelta ?? 0;
    dragged += delta;
    final rig = getRig();
    if (delta.abs() > 0.5) rig.opening = delta > 0;
    final from = dragFrom;
    if (from == null) return;
    final share = islandRubber(from + dragged / _travel);
    final cardSize = getCardSize(card);
    final h = getBarHeight();
    final skin = getSkin();
    rig.holdDrag(
      getContext(),
      barHeight: h,
      cardSize: cardSize,
      cardRadius: islandCardRadius(skin, card, cardSize),
      pillRadius: skin.pill(h),
      share: share,
    );
  }

  void dragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final from = dragFrom;
    dragFrom = null;
    final engine = getEngine();
    final now = DateTime.now();
    if (from == null) {
      if (velocity < -250 || dragged < -14) {
        engine.dismiss(now);
        onSync();
      }
      return;
    }
    final rig = getRig();
    final share = islandOpenShare(
      rig.h.value,
      getBarHeight(),
      getCardSize(card).height,
    );
    final open = velocity.abs() > 250 ? velocity > 0 : share > 0.45;
    rig.h.velocity = velocity.clamp(-3000.0, 3000.0);
    if (open) {
      if (!engine.expanded) openedAt = now;
      engine.expand();
      onTakeKeys();
      dwell?.cancel();
      dwelt = false;
    } else if (engine.expanded) {
      engine.collapse(now);
    } else if (from <= 0 && (velocity < -250 || dragged < -14)) {
      engine.dismiss(now);
    }
    onSync();
  }

  void hoverMove(Offset at, double width, double height) {
    final rig = getRig();
    final pull = Offset(
      (at.dx / width * 2 - 1).clamp(-1.15, 1.15),
      (at.dy / height * 2 - 1).clamp(-1.15, 1.15),
    );
    if ((pull - rig.pull).distance < 0.015) return;
    rig.pull = pull;
    rig.aimPull(
      settings: getSettings(),
      hovered: hovered,
      expanded: getEngine().expanded,
    );
    rig.kick(getContext(), rig.feel);
  }

  void handleHorizontalDragUpdate(
    DragUpdateDetails details, {
    required bool canDismissTransient,
  }) {
    swiped += details.primaryDelta ?? 0;
    if (canDismissTransient) {
      final rig = getRig();
      final draggedAmount = (swiped * 0.65).clamp(-96.0, 96.0);
      rig.swipeX
        ..value = draggedAmount
        ..target = draggedAmount
        ..velocity = 0;
      rig.kick(getContext(), rig.feel);
    }
  }

  void handleHorizontalDragEnd(
    DragEndDetails details, {
    required bool swipes,
    required bool canDismissTransient,
    required DesktopNotification? note,
  }) {
    final velocity = details.primaryVelocity ?? 0;
    if (swipes) {
      onTurn(islandSwipeStep(swiped, velocity));
    } else if (canDismissTransient) {
      if (islandDismissSwipe(swiped, velocity)) {
        final engine = getEngine();
        if (engine.transient?.kind == IslandKind.notice && note != null) {
          getRef()
              .read(desktopNotificationsProvider.notifier)
              .hideBanner(note.id);
        }
        engine.dismiss(DateTime.now());
        onSync();
      }
      final rig = getRig();
      rig.swipeX.target = 0;
      rig.kick(getContext(), rig.feel);
    }
  }

  void handleHorizontalDragCancel() {
    final rig = getRig();
    rig.swipeX.target = 0;
    rig.kick(getContext(), rig.feel);
  }
}
