import 'dart:math' as math;
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:denial_design/kit_control_math.dart' show kitPhase;
import 'package:denial_flutter_sdk/drops.dart' show ApplicationDrop;
import 'package:denial_flutter_sdk/input.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../bar_settings.dart';
import 'island_drop_shelf.dart';
import 'island_gestures.dart';
import 'island_hud_controller.dart';
import 'island_motion.dart';
import 'island_parts.dart';
import 'island_sdf.dart';
import 'island_shape.dart';
import 'island_skin.dart';
import 'island_springs.dart';

class IslandNotchClipper extends CustomClipper<Path> {
  const IslandNotchClipper({required this.radius});

  final double radius;

  @override
  Path getClip(Size size) {
    final r = radius.clamp(0.0, math.min(size.width, size.height) / 2);
    return Path()..addRRect(
      RRect.fromRectAndCorners(
        Offset.zero & size,
        bottomLeft: Radius.circular(r),
        bottomRight: Radius.circular(r),
      ),
    );
  }

  @override
  bool shouldReclip(IslandNotchClipper old) => old.radius != radius;
}

/// Renders the animated SDF capsule silhouette, dual-activity bubbles, hover
/// sheen, clip mask, and pointer/gesture/keyboard wrappers for `Island`.
class IslandCapsuleShell extends StatelessWidget {
  const IslandCapsuleShell({
    required this.barHeight,
    required this.compactWidth,
    required this.cardSize,
    required this.rig,
    required this.gestures,
    required this.skin,
    required this.settings,
    required this.notch,
    required this.expanded,
    required this.pinned,
    required this.yields,
    required this.canExpand,
    required this.overWorkspaces,
    required this.hasCover,
    required this.inlineCoverActive,
    required this.coverUrl,
    required this.playing,
    required this.swipes,
    required this.canDismissTransient,
    required this.faceLayer,
    required this.cardLayer,
    required this.rightBubble,
    required this.leftBubble,
    required this.onScroll,
    required this.onPinPreview,
    required this.onCollapseTap,
    required this.onHorizontalDragEnd,
    this.onExternalDrop,
    this.dropTargetKey,
    this.dropHighlight = false,
    this.dropPromptActive = false,
    this.onDragSpringOpen,
    this.customBorderRadius,
    super.key,
  });

  final double barHeight;
  final double compactWidth;
  final Size cardSize;
  final IslandSpringRig rig;
  final IslandGestureController gestures;
  final IslandSkin skin;
  final BarSettings settings;
  final bool notch;
  final bool expanded;
  final bool pinned;
  final bool yields;
  final bool canExpand;
  final bool overWorkspaces;
  final bool hasCover;
  final bool inlineCoverActive;
  final String coverUrl;
  final bool playing;
  final bool swipes;
  final bool canDismissTransient;
  final Widget faceLayer;
  final Widget? cardLayer;
  final Widget rightBubble;
  final Widget leftBubble;
  final void Function(PointerScrollEvent) onScroll;
  final VoidCallback onPinPreview;
  final VoidCallback onCollapseTap;
  final GestureDragEndCallback? onHorizontalDragEnd;
  final ValueChanged<ApplicationDrop>? onExternalDrop;
  final GlobalKey? dropTargetKey;
  final bool dropHighlight;
  final bool dropPromptActive;
  final VoidCallback? onDragSpringOpen;
  final BorderRadius? customBorderRadius;

  @override
  Widget build(BuildContext context) {
    final h = barHeight;
    final springW = rig.w.value;
    final springH = rig.h.value;
    final springR = rig.r.value;
    final contentValue = rig.content.value;
    final hoverValue = rig.hoverFeel.value;
    final pressValue = rig.pressFeel.value;
    final pullXValue = rig.pullX.value;
    final pullYValue = rig.pullY.value;
    final veilValue = rig.veil.value;
    final splitValue = rig.split.value;
    final splitLeftValue = rig.splitLeft.value;
    final popValue = rig.pop.value;
    final hudEdgeValue = rig.hudEdge.value;
    final swipeXValue = rig.swipeX.value;
    final chargeValue = rig.charge.value;
    final opening = rig.opening;

    // A held press reaches a little towards the panel: wider, and deeper from
    // the pill's own top edge, which is how it will open. Absorbing the
    // cursor adds a subtle +4 px width elongation to mimic swallowing mass.
    final charge = chargeValue.clamp(-0.2, 1.2) * (1 - contentValue);
    final tc = islandOpenShare(springH, h, cardSize.height);
    final waitingFade =
        settings.islandHoverFade && (gestures.dwell?.isActive ?? false);
    final absorbActive =
        !expanded &&
        !yields &&
        !settings.islandHoverFade &&
        !waitingFade &&
        settings.islandCursorAbsorb;
    final hover = hoverValue * (1 - tc);
    final absorbElongation = absorbActive
        ? 4.0 * hover.clamp(0.0, 1.2)
        : 0.0;
    final width = math.max(h, springW + 14 * charge + absorbElongation);
    final height = math.max(h * 0.9, springH + 5 * charge);
    final radius = math.max(0.0, springR);
    final faceShown = opening
        ? islandFaceEnterShare(contentValue, tc)
        : islandFaceExitShare(contentValue, tc);
    final cardShown = opening
        ? islandCardEnterShare(contentValue, tc)
        : islandCardExitShare(contentValue, tc);
    final reach =
        math.max(0.0, math.max(splitValue, splitLeftValue)) *
        (h + IslandMetrics.gap);
    final bubbleAt =
        reach + width + islandBubbleOffset(splitValue, h, IslandMetrics.gap);
    final bubbleLeftAt =
        reach - h - islandBubbleOffset(splitLeftValue, h, IslandMetrics.gap);
    final hasBubble = splitValue > 0.002;
    final hasBubbleLeft = splitLeftValue > 0.002;
    final veil = veilValue.clamp(0.0, 1.0);
    final showSheen =
        !expanded &&
        !yields &&
        !settings.islandHoverFade &&
        settings.islandCursorAbsorb &&
        hover > 0.01;
    final sheenCenter = showSheen
        ? Offset(
            width * (0.5 + pullXValue.clamp(-1.1, 1.1) * 0.48),
            h * (0.5 + pullYValue.clamp(-1.1, 1.1) * 0.45),
          )
        : Offset.zero;
    final sheenColor = showSheen
        ? skin.ink.withValues(alpha: 0.13 * hover.clamp(0.0, 1.0))
        : const Color(0x00000000);

    final contentStack = _buildContentStack(
      h: h,
      tc: tc,
      faceShown: faceShown,
      cardShown: cardShown,
      opening: opening,
    );
    final content = notch
        ? ClipPath(
            clipper: IslandNotchClipper(radius: radius),
            child: contentStack,
          )
        : ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: contentStack,
          );
    final rawBody = _buildInteractiveBody(
      h: h,
      width: width,
      absorbActive: absorbActive,
      content: content,
    );
    final dropHandler = onExternalDrop;
    final body = dropHandler == null
        ? rawBody
        : KeyedSubtree(
            key: dropTargetKey,
            child: IslandDropTargetWrapper(
              radius: radius,
              accent: skin.accent,
              onDrop: dropHandler,
              externalHighlight: dropHighlight,
              compactPrompt: dropPromptActive,
              onDragSpringOpen: onDragSpringOpen,
              child: rawBody,
            ),
          );
    final drops = <IslandDrop>[
      if (hasBubble)
        IslandDrop(Rect.fromLTWH(bubbleAt, 0, h, h), islandNeck(splitValue)),
      if (hasBubbleLeft)
        IslandDrop(
          Rect.fromLTWH(bubbleLeftAt, 0, h, h),
          islandNeck(splitLeftValue),
        ),
    ];
    final bodyRect = Rect.fromLTWH(reach, 0, width, height);
    final bubbleR = skin.pill(h);
    final Widget rawIsland = SizedBox(
      width: width + reach * 2,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Positioned.fill(
            child: IslandSdfSurface(
              body: bodyRect,
              radius: radius,
              drops: drops,
              bubbleRadius: bubbleR,
              shadow: tc,
              skin: skin,
              notch: notch,
              sheenCenter: sheenCenter,
              sheenRadius: showSheen ? 44.0 : 0.0,
              sheenColor: sheenColor,
              pass: IslandSdfPass.fillOnly,
            ),
          ),
          Positioned(
            left: reach,
            top: 0,
            width: width,
            height: height,
            child: body,
          ),
          if (hasBubble) _buildBubbleAtop(h, bubbleAt, splitValue, rightBubble),
          if (hasBubbleLeft)
            _buildBubbleAtop(h, bubbleLeftAt, splitLeftValue, leftBubble),
          if (skin.edgeWidth > 0 && skin.edge.a > 0)
            Positioned.fill(
              child: IgnorePointer(
                child: IslandSdfSurface(
                  body: bodyRect,
                  radius: radius,
                  drops: drops,
                  bubbleRadius: bubbleR,
                  shadow: 0,
                  skin: skin,
                  notch: notch,
                  pass: IslandSdfPass.rimOnly,
                ),
              ),
            ),
        ],
      ),
    );
    final island = customBorderRadius == null
        ? rawIsland
        : ClipRRect(borderRadius: customBorderRadius!, child: rawIsland);

    final lean = Offset(pullXValue, pullYValue) * (1 - tc);
    final hudBump = hudEdgeValue * (1 - tc);
    return IslandSkinScope(
      skin: skin,
      child: Transform.translate(
        offset: Offset(
          lean.dx * IslandMetrics.leanX + hudBump * 5.0 + swipeXValue,
          lean.dy * IslandMetrics.leanY,
        ),
        child: Transform(
          alignment: Alignment(0, h / height - 1),
          transform: Matrix4.diagonal3Values(
            1 + 0.05 * hover - 0.03 * pressValue + popValue + hudBump.abs() * 0.035,
            1 + 0.13 * hover - 0.09 * pressValue + popValue - hudBump.abs() * 0.025,
            1,
          ),
          child: veil <= 0.001
              ? island
              : Opacity(opacity: 1 - veil, child: island),
        ),
      ),
    );
  }

  Widget _buildContentStack({
    required double h,
    required double tc,
    required double faceShown,
    required double cardShown,
    required bool opening,
  }) {
    final coverSize = lerpDouble(
      IslandMetrics.cover,
      IslandMetrics.bigCover,
      tc,
    )!;
    final coverInset = (h - IslandMetrics.cover) / 2;
    // Subtle enter-only blur (<= 5.5) and crisp blur-free collapse exit.
    final blur = (skin.blurs && opening) ? 5.5 * (1 - cardShown) : 0.0;
    return Stack(
      children: <Widget>[
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: h,
          child: IgnorePointer(
            ignoring: faceShown < 0.5,
            child: Opacity(
              opacity: faceShown,
              child: Transform.scale(
                scale: 0.9 + 0.1 * faceShown,
                child: OverflowBox(
                  minWidth: compactWidth,
                  maxWidth: compactWidth,
                  child: faceLayer,
                ),
              ),
            ),
          ),
        ),
        if (cardLayer != null && cardShown > 0)
          Positioned.fill(
            child: IgnorePointer(
              ignoring: cardShown < 0.5,
              child: Opacity(
                opacity: cardShown,
                child: Transform.scale(
                  alignment: Alignment.topCenter,
                  scale: 0.88 + 0.12 * cardShown,
                  child: ImageFiltered(
                    enabled: blur > 0.3,
                    imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                    child: OverflowBox(
                      alignment: Alignment.topCenter,
                      minWidth: cardSize.width,
                      maxWidth: cardSize.width,
                      minHeight: cardSize.height,
                      maxHeight: cardSize.height,
                      child: cardLayer,
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (hasCover && !inlineCoverActive)
          Positioned(
            left: lerpDouble(coverInset + 1, IslandMetrics.pad, tc)!,
            top: lerpDouble(coverInset, IslandMetrics.pad, tc)!,
            child: IgnorePointer(
              child: IslandCover(
                url: coverUrl,
                size: coverSize,
                radius: skin.corner(lerpDouble(5, 14, tc)!, coverSize),
                paused: !playing && tc > 0.2,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildInteractiveBody({
    required double h,
    required double width,
    required bool absorbActive,
    required Widget content,
  }) {
    final hideCursor =
        absorbActive && gestures.hovered && !gestures.pressed && !overWorkspaces;
    final handlesHorizontal = swipes || canDismissTransient;
    return ShellInputRegion(
      debugLabel: 'denial_topbar.island',
      active: !yields,
      keyboardPolicy: pinned
          ? ShellKeyboardPolicy.capture
          : ShellKeyboardPolicy.none,
      observeClientPointerPresses: expanded,
      child: MouseRegion(
        opaque: !yields,
        cursor: hideCursor
            ? SystemMouseCursors.none
            : !expanded && canExpand
            ? SystemMouseCursors.click
            : MouseCursor.defer,
        onEnter: gestures.enter,
        onExit: gestures.exit,
        onHover: expanded
            ? null
            : (event) => gestures.hoverMove(event.localPosition, width, h),
        child: IgnorePointer(
          ignoring: yields,
          child: Focus(
            focusNode: gestures.focus,
            canRequestFocus: pinned,
            skipTraversal: true,
            onKeyEvent: gestures.key,
            child: Listener(
              onPointerSignal: (signal) {
                if (signal is PointerScrollEvent) onScroll(signal);
              },
              onPointerDown: (_) {
                if (!expanded || pinned) return;
                onPinPreview();
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: expanded ? null : (_) => gestures.pressDown(),
                onTapUp: expanded
                    ? (details) {
                        final at = details.localPosition;
                        if (at.dy <= h &&
                            (at.dx - width / 2).abs() <= compactWidth / 2) {
                          onCollapseTap();
                        }
                      }
                    : (_) => gestures.pressUp(),
                onTapCancel: expanded ? null : gestures.pressUp,
                onTap: expanded ? null : gestures.tap,
                onVerticalDragStart: gestures.dragStart,
                onVerticalDragUpdate: gestures.dragUpdate,
                onVerticalDragEnd: gestures.dragEnd,
                onHorizontalDragStart: handlesHorizontal
                    ? (_) => gestures.swiped = 0
                    : null,
                onHorizontalDragUpdate: handlesHorizontal
                    ? (d) => gestures.handleHorizontalDragUpdate(
                        d,
                        canDismissTransient: canDismissTransient,
                      )
                    : null,
                onHorizontalDragEnd: onHorizontalDragEnd,
                onHorizontalDragCancel: canDismissTransient
                    ? gestures.handleHorizontalDragCancel
                    : null,
                child: KeyedSubtree(key: gestures.bodyKey, child: content),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBubbleAtop(
    double h,
    double left,
    double share,
    Widget layer,
  ) {
    final bubbleShown = kitPhase(share, 0.5, 0.95);
    return Positioned(
      left: left,
      top: 0,
      width: h,
      height: h,
      child: IgnorePointer(
        ignoring: yields || bubbleShown < 0.5,
        child: Opacity(
          opacity: bubbleShown,
          child: Transform.scale(
            scale: 0.6 + 0.4 * bubbleShown,
            child: layer,
          ),
        ),
      ),
    );
  }
}
