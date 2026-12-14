import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_glass.dart';
import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/gestures.dart'
    show
        LongPressGestureRecognizer,
        PanGestureRecognizer,
        PointerDeviceKind,
        TapGestureRecognizer;
import 'package:flutter/material.dart';

import 'dock_look_style.dart';
import 'dock_settings.dart' show DockPosition;
import 'dock_stack_layout.dart';
import 'dock_stack_style.dart';
import 'dock_stack_tiles.dart';

Path buildDockStackCalloutPanelPath(
  Size size, {
  required double radius,
  required double tailHeight,
  required double tailCenterX,
}) {
  final bodyH = math.max(0.0, size.height - tailHeight);
  final r = math.min(radius, math.min(size.width, bodyH) / 2);
  final rect = Rect.fromLTWH(0, 0, size.width, bodyH);
  final body = Path()
    ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)));
  if (tailHeight <= 0) return body;
  final span = tailHeight * 2.8;
  final minX = rect.left + r + span / 2 + 2;
  final maxX = math.max(minX, rect.right - r - span / 2 - 2);
  final centre = tailCenterX.clamp(minX, maxX).toDouble();
  final tail = DockCalloutPath.smoothTailDown(
    Size(span, tailHeight + 1.2),
  ).shift(Offset(centre - span / 2, bodyH - 1.2));
  return Path.combine(PathOperation.union, body, tail);
}

class DockStackCalloutClipper extends CustomClipper<Path> {
  const DockStackCalloutClipper({
    required this.radius,
    required this.tailHeight,
    required this.tailCenterX,
  });

  final double radius;
  final double tailHeight;
  final double tailCenterX;

  @override
  Path getClip(Size size) => buildDockStackCalloutPanelPath(
    size,
    radius: radius,
    tailHeight: tailHeight,
    tailCenterX: tailCenterX,
  );

  @override
  bool shouldReclip(covariant DockStackCalloutClipper old) =>
      old.radius != radius ||
      old.tailHeight != tailHeight ||
      old.tailCenterX != tailCenterX;
}

class DockStackCalloutPainter extends CustomPainter {
  const DockStackCalloutPainter({
    required this.fill,
    required this.sheen,
    required this.edge,
    required this.radius,
    required this.tailHeight,
    required this.tailCenterX,
  });

  final Color fill;
  final Color sheen;
  final Color edge;
  final double radius;
  final double tailHeight;
  final double tailCenterX;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = buildDockStackCalloutPanelPath(
      size,
      radius: radius,
      tailHeight: tailHeight,
      tailCenterX: tailCenterX,
    );
    canvas.drawPath(
      shape,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color.alphaBlend(sheen, fill), fill],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      shape,
      Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant DockStackCalloutPainter old) =>
      old.fill != fill ||
      old.sheen != sheen ||
      old.edge != edge ||
      old.radius != radius ||
      old.tailHeight != tailHeight ||
      old.tailCenterX != tailCenterX;
}

class DockStackCalloutShadowPainter extends CustomPainter {
  const DockStackCalloutShadowPainter({
    required this.radius,
    required this.tailHeight,
    required this.tailCenterX,
    required this.dark,
    this.opacity = 1.0,
  });

  final double radius;
  final double tailHeight;
  final double tailCenterX;
  final bool dark;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = buildDockStackCalloutPanelPath(
      size,
      radius: radius,
      tailHeight: tailHeight,
      tailCenterX: tailCenterX,
    );
    canvas.drawPath(
      shape.shift(const Offset(0, 6)),
      Paint()
        ..color = Colors.black.withValues(alpha: (dark ? 0.34 : 0.16) * opacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
    );
  }

  @override
  bool shouldRepaint(covariant DockStackCalloutShadowPainter old) =>
      old.radius != radius ||
      old.tailHeight != tailHeight ||
      old.tailCenterX != tailCenterX ||
      old.dark != dark ||
      old.opacity != opacity;
}

/// Seamless Liquid Glass popover body united with an optional smooth bottom
/// callout tail so backdrop blur and 1px specular border flow continuously.
class DockStackCalloutSurface extends StatelessWidget {
  const DockStackCalloutSurface({
    required this.theme,
    required this.radius,
    required this.tailHeight,
    required this.tailCenterX,
    this.opacity = 1.0,
    required this.child,
    super.key,
  });

  final ShellThemeData theme;
  final double radius;
  final double tailHeight;
  final double tailCenterX;
  final double opacity;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final alpha = opacity.clamp(0.0, 1.0).toDouble();
    if (alpha <= 0.005) return const SizedBox.shrink();
    final dark = theme.brightness == Brightness.dark;
    final palette = DockStackPalette.of(dark: dark);
    final mac = KitStyle.of(context).archetype == KitShellArchetype.macos;
    final fillBase = mac
        ? (dark ? const Color(0xBD26262B) : const Color(0xC7ECEEF4))
        : GlassCard.fillOf(theme).withValues(alpha: 0.84);
    final fill = fillBase.withValues(alpha: fillBase.a * alpha);
    final edgeBase = mac ? palette.pillEdge : theme.colors.hairline;
    final edge = edgeBase.withValues(alpha: edgeBase.a * alpha);
    final sheenBase = mac ? palette.pillSheenTop : const Color(0x00000000);
    final sheen = sheenBase.withValues(alpha: sheenBase.a * alpha);
    final blurEnabled =
        theme.backdropBlurEnabled &&
        theme.transparencyMode != ShellTransparencyMode.off;

    Widget content = Padding(
      padding: EdgeInsets.only(bottom: tailHeight),
      child: child,
    );
    if (alpha < 0.999) {
      content = Opacity(opacity: alpha, child: content);
    }

    final Widget surface = CustomPaint(
      painter: DockStackCalloutPainter(
        fill: fill,
        sheen: sheen,
        edge: edge,
        radius: radius,
        tailHeight: tailHeight,
        tailCenterX: tailCenterX,
      ),
      child: content,
    );

    final Widget body;
    if (blurEnabled && alpha > 0.02) {
      final filter = KitGlass.filterFor(
        theme,
        sigma: 18 * alpha,
        saturation: 1.0 + 0.25 * alpha,
        cornerRadius: radius,
      );
      final Widget backdrop = BackdropFilter(
        filterConfig: filter,
        blendMode: ui.BlendMode.srcOver,
        child: const SizedBox.expand(),
      );
      body = ClipPath(
        clipper: DockStackCalloutClipper(
          radius: radius,
          tailHeight: tailHeight,
          tailCenterX: tailCenterX,
        ),
        child: Stack(
          fit: StackFit.passthrough,
          children: <Widget>[
            Positioned.fill(child: backdrop),
            surface,
          ],
        ),
      );
    } else {
      body = surface;
    }

    return CustomPaint(
      painter: DockStackCalloutShadowPainter(
        radius: radius,
        tailHeight: tailHeight,
        tailCenterX: tailCenterX,
        dark: dark,
        opacity: alpha,
      ),
      child: body,
    );
  }
}

Rect computeDockStackSearchRect({
  required DockStackLayout layout,
  required Rect bounds,
  required Rect anchor,
  required DockPosition position,
  required double roomTop,
  required bool hasGridHeader,
}) {
  final width = math.min(
    240.0,
    layout.isFan ? bounds.width - 32 : layout.width - 16,
  );
  final anchorCenterX = layout.isFan
      ? anchor.center.dx
      : layout.origin.dx + layout.width / 2;
  final left = (anchorCenterX - width / 2)
      .clamp(
        bounds.left + 16,
        math.max(bounds.left + 16, bounds.right - width - 16),
      )
      .toDouble();
  final double top;
  final gridHeader = !layout.isFan && !layout.isList && hasGridHeader
      ? 30.0
      : 0.0;
  final gridFooter = !layout.isFan && !layout.isList ? 32.0 : 0.0;
  if (layout.isFan) {
    top = roomTop;
  } else if (position == DockPosition.top) {
    top = math.min(
      bounds.bottom - 38,
      layout.origin.dy + layout.height + gridFooter + 8,
    );
  } else {
    top = math.max(roomTop, layout.origin.dy - gridHeader - 38);
  }
  return Rect.fromLTWH(left, top, width, 30);
}

/// Filter field drawn above the stack and pinned to the dock's edge.
class DockStackSearchOverlay extends StatelessWidget {
  const DockStackSearchOverlay({
    required this.rect,
    required this.panelProgress,
    required this.controller,
    required this.focusNode,
    required this.zh,
    required this.onQueryChanged,
    super.key,
  });

  final Rect rect;
  final double panelProgress;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool zh;
  final ValueChanged<String> onQueryChanged;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return Positioned(
      left: rect.left,
      top: rect.top,
      width: rect.width,
      child: SizedBox(
        height: rect.height,
        child: GlassCard(
          tier: KitTier.popover,
          minOpacity: 0.78,
          radius: 15,
          fade: AlwaysStoppedAnimation<double>(panelProgress.clamp(0.0, 1.0)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: <Widget>[
                Icon(
                  Icons.search,
                  size: 14,
                  color: theme.colors.textTertiary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    onChanged: onQueryChanged,
                    cursorColor: theme.kitAccent,
                    style: theme.text.systemBarCaption.inLook.copyWith(
                      color: theme.colors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: zh ? '搜索' : 'Search',
                      hintStyle: theme.text.systemBarCaption.inLook.copyWith(
                        color: theme.colors.textTertiary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Halo around the dock's trash icon while a row is held.
class DockStackTrashTarget extends StatelessWidget {
  const DockStackTrashTarget({
    required this.trashRect,
    required this.overTrash,
    super.key,
  });

  final Rect trashRect;
  final bool overTrash;

  @override
  Widget build(BuildContext context) {
    final rect = trashRect.inflate(6);
    final accent = context.shellTheme.kitAccent;
    return Positioned.fromRect(
      rect: rect,
      child: IgnorePointer(
        child: AnimatedContainer(
          duration: KitMotion.duration(context, KitMotion.fade),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: overTrash ? 0.26 : 0.10),
            borderRadius: BorderRadius.circular(kitStyle.value.corner(14)),
            border: Border.all(
              color: accent.withValues(alpha: overTrash ? 1 : 0.45),
              width: overTrash ? 2 : 1,
            ),
          ),
        ),
      ),
    );
  }
}

/// Small preview card following the pointer while dragging a stack item.
class DockStackDragGhost extends StatelessWidget {
  const DockStackDragGhost({
    required this.row,
    required this.point,
    required this.overTrash,
    super.key,
  });

  final DockStackRow row;
  final Offset point;
  final bool overTrash;

  @override
  Widget build(BuildContext context) {
    const size = 52.0;
    return Positioned(
      left: point.dx - size / 2,
      top: point.dy - size / 2,
      width: size,
      height: size,
      child: IgnorePointer(
        child: Opacity(
          opacity: 0.9,
          child: Transform.scale(
            scale: overTrash ? 0.86 : 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: context.shellTheme.panelColor(
                  context.shellTheme.colors.surfaceContainerHigh,
                ),
                borderRadius: BorderRadius.circular(
                  kitStyle.value.corner(10),
                ),
                boxShadow: kitStyle.value.cast(const <BoxShadow>[
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ]),
              ),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: DockStackItemIcon(
                  entry: row.entry,
                  thumbnail: row.thumbnail,
                  size: size - 12,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-scene tap/pan/long-press catcher positioned underneath stack items.
class DockStackGestureCatcher extends StatelessWidget {
  const DockStackGestureCatcher({
    required this.onTapUp,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onDragCancel,
    this.onSecondaryTapUp,
    super.key,
  });

  final ValueChanged<Offset> onTapUp;
  final ValueChanged<Offset>? onSecondaryTapUp;
  final ValueChanged<Offset> onDragStart;
  final ValueChanged<Offset> onDragUpdate;
  final VoidCallback onDragEnd;
  final VoidCallback onDragCancel;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: <Type, GestureRecognizerFactory>{
          TapGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                TapGestureRecognizer.new,
                (instance) {
                  instance.onTapUp = (details) =>
                      onTapUp(details.localPosition);
                  if (onSecondaryTapUp != null) {
                    instance.onSecondaryTapUp = (details) =>
                        onSecondaryTapUp!(details.localPosition);
                  }
                },
              ),
          PanGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<PanGestureRecognizer>(
                () => PanGestureRecognizer(
                  supportedDevices: const <PointerDeviceKind>{
                    PointerDeviceKind.mouse,
                    PointerDeviceKind.trackpad,
                    PointerDeviceKind.stylus,
                  },
                ),
                (instance) {
                  instance
                    ..onStart = ((details) => onDragStart(details.localPosition))
                    ..onUpdate = ((details) =>
                        onDragUpdate(details.localPosition))
                    ..onEnd = ((_) => onDragEnd())
                    ..onCancel = onDragCancel;
                },
              ),
          LongPressGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                LongPressGestureRecognizer.new,
                (instance) {
                  instance
                    ..onLongPressStart = ((details) =>
                        onDragStart(details.localPosition))
                    ..onLongPressMoveUpdate = ((details) =>
                        onDragUpdate(details.localPosition))
                    ..onLongPressEnd = ((_) => onDragEnd())
                    ..onLongPressCancel = onDragCancel;
                },
              ),
        },
      ),
    );
  }
}
