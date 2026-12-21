import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show shellSurfaceRuntime;
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_springs.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/gestures.dart'
    show GestureBinding, PointerEvent, PointerHoverEvent;
import 'package:material_ui/material_ui.dart';

import 'dock_math.dart';
import 'dock_settings.dart' show DockPosition;

import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_glass.dart';
import 'package:denial_design/kit_material.dart';

import 'dock_look_style.dart';
import 'dock_stack_style.dart' show DockCalloutPath;

/// The corners of a menu of the dock in the look in force.
BorderRadius dockMenuRadius(BuildContext context) => BorderRadius.circular(
  KitStyle.of(context).outer(context.shellTheme, dockLookMetrics.menuRadius),
);

/// The corners of a row's plate in such a menu.
BorderRadius dockMenuRowRadius(BuildContext context) => BorderRadius.circular(
  KitStyle.of(context).corner(dockLookMetrics.menuRowRadius),
);

/// Measures a compact shrink-to-content width for a Dock menu (or submenu)
/// given the visible row labels and optional extra horizontal chrome width per
/// row, clamped cleanly to `[minWidth, maxWidth]`.
double measureDockMenuWidth(
  BuildContext context, {
  required Iterable<({String text, double extraWidth})> rows,
  double minWidth = 102,
  double maxWidth = 264,
}) {
  final style = context.shellTheme.text.systemBarCaption.inLook.copyWith(
    fontSize: 13,
    height: 1.15,
  );
  final scaler = MediaQuery.textScalerOf(context);
  var widest = 0.0;
  for (final row in rows) {
    if (row.text.isEmpty) continue;
    final painter = TextPainter(
      text: TextSpan(text: row.text, style: style),
      maxLines: 1,
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    final total = painter.width + row.extraWidth;
    if (total > widest) widest = total;
  }
  return widest.clamp(minWidth, math.max(minWidth, maxWidth)).toDouble();
}

/// Which side of a menu panel carries the pointer tail, mirroring the dock's
/// edge. Menus open away from the screen edge, so the tail points back at it.
enum DockMenuTail { none, down, up, left, right }

/// Compact Tahoe droplet tail geometry shared by clipper, shadow, and rim.
const double _kDockTailLength = 7.0;
const double _kDockTailDepth = 20.0;

Path _buildMenuCalloutPath(
  Size size, {
  required double radius,
  required DockMenuTail tail,
  required double tailAlignment,
}) {
  final Path body;
  final Path point;
  switch (tail) {
    case DockMenuTail.down:
      final h = math.max(0.0, size.height - _kDockTailLength);
      final rect = Rect.fromLTWH(0, 0, size.width, h);
      final r = math.min(radius, math.min(rect.width, rect.height) / 2);
      final minCx = math.min(rect.center.dx, rect.left + r + _kDockTailDepth / 2);
      final maxCx = math.max(rect.center.dx, rect.right - r - _kDockTailDepth / 2);
      final centre = (rect.left + rect.width * tailAlignment)
          .clamp(minCx, maxCx)
          .toDouble();
      body = Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)));
      point = DockCalloutPath.smoothTailDown(
        const Size(_kDockTailDepth, _kDockTailLength + 1.5),
      ).shift(Offset(centre - _kDockTailDepth / 2, rect.bottom - 1.5));
    case DockMenuTail.up:
      final h = math.max(0.0, size.height - _kDockTailLength);
      final rect = Rect.fromLTWH(0, _kDockTailLength, size.width, h);
      final r = math.min(radius, math.min(rect.width, rect.height) / 2);
      final minCx = math.min(rect.center.dx, rect.left + r + _kDockTailDepth / 2);
      final maxCx = math.max(rect.center.dx, rect.right - r - _kDockTailDepth / 2);
      final centre = (rect.left + rect.width * tailAlignment)
          .clamp(minCx, maxCx)
          .toDouble();
      body = Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)));
      point = DockCalloutPath.smoothTailUp(
        const Size(_kDockTailDepth, _kDockTailLength + 1.5),
      ).shift(Offset(centre - _kDockTailDepth / 2, 0));
    case DockMenuTail.left:
      final w = math.max(0.0, size.width - _kDockTailLength);
      final rect = Rect.fromLTWH(_kDockTailLength, 0, w, size.height);
      final r = math.min(radius, math.min(rect.width, rect.height) / 2);
      body = Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)));
      point = DockCalloutPath.smoothTailLeft(
        const Size(_kDockTailLength + 1.5, _kDockTailDepth),
      ).shift(Offset(0, rect.center.dy - _kDockTailDepth / 2));
    case DockMenuTail.right:
      final w = math.max(0.0, size.width - _kDockTailLength);
      final rect = Rect.fromLTWH(0, 0, w, size.height);
      final r = math.min(radius, math.min(rect.width, rect.height) / 2);
      body = Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)));
      point = DockCalloutPath.smoothTailRight(
        const Size(_kDockTailLength + 1.5, _kDockTailDepth),
      ).shift(Offset(rect.right - 1.5, rect.center.dy - _kDockTailDepth / 2));
    case DockMenuTail.none:
      return Path()
        ..addRRect(
          RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
        );
  }
  return Path.combine(PathOperation.union, body, point);
}

class _MenuCalloutClipper extends CustomClipper<Path> {
  const _MenuCalloutClipper({
    required this.radius,
    required this.tail,
    required this.tailAlignment,
  });

  final double radius;
  final DockMenuTail tail;
  final double tailAlignment;

  @override
  Path getClip(Size size) => _buildMenuCalloutPath(
    size,
    radius: radius,
    tail: tail,
    tailAlignment: tailAlignment,
  );

  @override
  bool shouldReclip(covariant _MenuCalloutClipper old) =>
      old.radius != radius ||
      old.tail != tail ||
      old.tailAlignment != tailAlignment;
}

/// A tail drawn in the panel's fill colour, so the seam between the tail and
/// the panel is invisible.
class DockTail extends StatelessWidget {
  const DockTail({
    required this.tail,
    required this.color,
    this.length = _kDockTailLength,
    super.key,
  });

  final DockMenuTail tail;
  final Color color;

  /// Height of a downward/upward tail, or width of a sideways one.
  final double length;

  @override
  Widget build(BuildContext context) {
    if (tail == DockMenuTail.none) return const SizedBox.shrink();
    final span = length * 2.8;
    return CustomPaint(
      size: tail == DockMenuTail.down || tail == DockMenuTail.up
          ? Size(span, length)
          : Size(length, span),
      painter: _MenuTailPainter(color, tail),
    );
  }
}

/// Where a menu opens relative to its anchor icon, plus how the tail lines up.
class DockMenuAnchor {
  const DockMenuAnchor({
    required this.left,
    required this.width,
    required this.tail,
    required this.tailAlignment,
    this.panelBottomY,
    this.panelTopY,
    this.alignBox,
    this.alignmentY = 0,
  });

  final double left;
  final double width;
  final DockMenuTail tail;
  final double tailAlignment;

  /// Scene-space y of the panel's bottom edge, for docks on the bottom edge.
  final double? panelBottomY;

  /// Scene-space y of the panel's top edge, for docks on the top edge.
  final double? panelTopY;

  /// Vertical band a side-dock panel is centred inside.
  final Rect? alignBox;

  final double alignmentY;
}

/// A menu opens away from the dock's edge: above a bottom dock, below a top
/// dock, beside a side dock, with the tail pointing back at the icon.
DockMenuAnchor? dockMenuAnchor({
  required Rect anchor,
  required Rect output,
  required double width,
  required DockPosition position,
  double gap = 10,
}) {
  if (width <= 0 || output.isEmpty) return null;
  const inset = 8.0;
  switch (position) {
    case DockPosition.bottom:
      if (anchor.top - gap - output.top < inset) return null;
      final left = (anchor.center.dx - width / 2).clamp(
        output.left + inset,
        math.max(output.left + inset, output.right - width - inset),
      );
      return DockMenuAnchor(
        left: left.toDouble(),
        width: width,
        tail: DockMenuTail.down,
        tailAlignment: ((anchor.center.dx - left) / width).clamp(0.08, 0.92),
        panelBottomY: anchor.top - gap,
      );
    case DockPosition.top:
      if (output.bottom - (anchor.bottom + gap) < inset) return null;
      final left = (anchor.center.dx - width / 2).clamp(
        output.left + inset,
        math.max(output.left + inset, output.right - width - inset),
      );
      return DockMenuAnchor(
        left: left.toDouble(),
        width: width,
        tail: DockMenuTail.up,
        tailAlignment: ((anchor.center.dx - left) / width).clamp(0.08, 0.92),
        panelTopY: anchor.bottom + gap,
      );
    case DockPosition.left:
    case DockPosition.right:
      final left = position == DockPosition.left
          ? anchor.right + gap
          : anchor.left - gap - width;
      if (left < output.left + inset || left + width > output.right - inset) {
        return null;
      }
      final box = Rect.fromLTRB(
        output.left,
        output.top + inset,
        output.right,
        output.bottom - inset,
      );
      final t = box.height <= 0
          ? 0.5
          : ((anchor.center.dy - box.top) / box.height).clamp(0.0, 1.0);
      return DockMenuAnchor(
        left: left,
        width: width,
        tail: position == DockPosition.left
            ? DockMenuTail.left
            : DockMenuTail.right,
        tailAlignment: 0.5,
        alignBox: box,
        alignmentY: t * 2 - 1,
      );
  }
}

/// Positions a menu panel for [anchor] inside the scene overlay.
class DockMenuLayer extends StatelessWidget {
  const DockMenuLayer({
    required this.anchor,
    required this.overlaySize,
    required this.child,
    super.key,
  });

  final DockMenuAnchor anchor;
  final Size overlaySize;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bottomY = anchor.panelBottomY;
    if (bottomY != null) {
      return Positioned(
        left: anchor.left,
        bottom: overlaySize.height - bottomY,
        width: anchor.width,
        child: child,
      );
    }
    final topY = anchor.panelTopY;
    if (topY != null) {
      return Positioned(
        left: anchor.left,
        top: topY,
        width: anchor.width,
        child: child,
      );
    }
    final box = anchor.alignBox ?? Offset.zero & overlaySize;
    return Positioned(
      left: anchor.left,
      top: box.top,
      height: math.max(0.0, box.height),
      width: anchor.width,
      child: Align(alignment: Alignment(0, anchor.alignmentY), child: child),
    );
  }
}

/// The blurred, hairline-bordered panel shared by the application menu and the
/// dock menu.
class DockMenuPanel extends StatelessWidget {
  const DockMenuPanel({
    required this.radius,
    required this.child,
    this.maxHeight,
    this.tail = DockMenuTail.none,
    this.tailAlignment = 0.5,
    this.origin,
    super.key,
  });

  final BorderRadius radius;
  final Widget child;
  final double? maxHeight;
  final DockMenuTail tail;

  /// Position of the tail along the panel edge, 0 = start, 1 = end.
  final double tailAlignment;

  /// The point the panel grows out of. A panel with a tail grows out of the
  /// tail's tip, so this is only for one without.
  final Alignment? origin;

  @override
  Widget build(BuildContext context) => _MenuEntrance(
    alignment:
        origin ??
        switch (tail) {
          DockMenuTail.down => Alignment(tailAlignment * 2 - 1, 1),
          DockMenuTail.up => Alignment(tailAlignment * 2 - 1, -1),
          DockMenuTail.left => Alignment(-1, tailAlignment * 2 - 1),
          DockMenuTail.right => Alignment(1, tailAlignment * 2 - 1),
          DockMenuTail.none => Alignment.topCenter,
        },
    child: _panel(context),
  );

  Widget _panel(BuildContext context) {
    final theme = context.shellTheme;
    // The rows arrive a moment after the plate, as the bar's menus do. Only
    // the rows fade: the plate carries a backdrop blur, which an opacity
    // layer around it would cut off from what it blurs.
    final child = TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: KitMotion.duration(context, KitMotion.tap),
      curve: KitMotion.out,
      builder: (context, shown, child) =>
          Opacity(opacity: shown, child: child),
      child: this.child,
    );
    // The outline is stroked over the panel and its tail as one shape, so the
    // hairline never crosses the tail's base the way a bottom border did.
    // A look whose menus carry no tail keeps the tail's room, so the panel
    // stands off its anchor, and draws nothing in it.
    final style = KitStyle.of(context);
    final arch = style.archetype;
    final isTaskbarBar =
        shellSurfaceRuntime.dockRuntime().layout?['shape'] == 'bar';
    // Honor explicit look.flatDockMenu override when set, otherwise fall back
    // to the archetype tail rule (never in taskbar mode).
    final explicitFlat = style.look.flatDockMenu;
    final tailed =
        !isTaskbarBar &&
        dockLookMetrics.menuTail &&
        !style.flatDockMenu &&
        (explicitFlat != null ? !explicitFlat : arch.dockMenuHasTail);
    final outlined = tail != DockMenuTail.none && tailed;
    final material = kitMaterialOf(context, KitTier.menu);
    // [radius] arrives in the look's own scale already; a material with
    // corners of its own is scaled here, once.
    final own = material.radius;
    final menuRadius = own == null
        ? radius
        : BorderRadius.circular(style.outer(theme, own));
    final tone = material.fill.fixed
        ? kitToneColor(material.fill, theme, style)
        : style.panelFill(GlassCard.fillOf(theme));
    final blurred = theme.effectivePanelOpacity < 1 && style.glassy;
    final fill = !blurred && tone.a < material.solid
        ? tone.withValues(alpha: material.solid)
        : tone;
    final dark = theme.brightness == Brightness.dark;
    if (outlined) {
      final tailInset = switch (tail) {
        DockMenuTail.down => const EdgeInsets.only(bottom: _kDockTailLength),
        DockMenuTail.up => const EdgeInsets.only(top: _kDockTailLength),
        DockMenuTail.left => const EdgeInsets.only(left: _kDockTailLength),
        DockMenuTail.right => const EdgeInsets.only(right: _kDockTailLength),
        DockMenuTail.none => EdgeInsets.zero,
      };
      final paddedChild = Padding(padding: tailInset, child: child);
      final height = maxHeight;
      final constrainedChild = height == null
          ? paddedChild
          : ConstrainedBox(
              constraints: BoxConstraints(maxHeight: height),
              child: paddedChild,
            );
      final clipper = _MenuCalloutClipper(
        radius: menuRadius.topLeft.x,
        tail: tail,
        tailAlignment: tailAlignment,
      );
      return CustomPaint(
        painter: _MenuCalloutShadowPainter(
          radius: menuRadius.topLeft.x,
          tail: tail,
          tailAlignment: tailAlignment,
          shadowColor: theme.colors.shadow.withValues(
            alpha: (dark ? 0.38 : 0.20) * style.shadow,
          ),
        ),
        foregroundPainter: _MenuOutlinePainter(
          color: style.border(theme),
          specularColor: const Color(0xffffffff).withValues(
            alpha: blurred ? (dark ? 0.28 : 0.68) : 0.0,
          ),
          radius: menuRadius.topLeft.x,
          tail: tail,
          tailAlignment: tailAlignment,
        ),
        child: KitGlass(
          material: material.copyWith(outer: () => null, inner: () => null),
          radius: menuRadius.topLeft.x,
          fill: fill,
          blur: theme.effectivePanelOpacity < 1,
          separate: true,
          tier: KitTier.menu,
          clipPath: clipper,
          child: constrainedChild,
        ),
      );
    }
    final panel = GlassCard(
      tier: KitTier.menu,
      // Honor caller's explicit radius when the material has none.
      radius: own ?? radius.topLeft.x,
      child: child,
    );
    final height = maxHeight;
    final sized = height == null
        ? panel
        : ConstrainedBox(
            constraints: BoxConstraints(maxHeight: height),
            child: panel,
          );
    if (tail == DockMenuTail.none || isTaskbarBar) return sized;
    return switch (tail) {
      DockMenuTail.down => Padding(
        padding: const EdgeInsets.only(bottom: _kDockTailLength),
        child: sized,
      ),
      DockMenuTail.up => Padding(
        padding: const EdgeInsets.only(top: _kDockTailLength),
        child: sized,
      ),
      DockMenuTail.left => Padding(
        padding: const EdgeInsets.only(left: _kDockTailLength),
        child: sized,
      ),
      DockMenuTail.right => Padding(
        padding: const EdgeInsets.only(right: _kDockTailLength),
        child: sized,
      ),
      DockMenuTail.none => sized,
    };
  }
}

/// A menu growing into its shape when it opens, on the spring the look gives
/// every popup: Denial's stretches out of a bead and settles, macOS's barely
/// moves. It runs once, when the panel is first shown; with reduced motion
/// the panel is simply there.
class _MenuEntrance extends StatefulWidget {
  const _MenuEntrance({required this.alignment, required this.child});

  final Alignment alignment;
  final Widget child;

  @override
  State<_MenuEntrance> createState() => _MenuEntranceState();
}

class _MenuEntranceState extends State<_MenuEntrance>
    with SingleTickerProviderStateMixin {
  late final KitSpring _grow = KitSpring(0, KitStyle.denial.panelGrow);
  late final KitSprings _springs = KitSprings(this, <KitSpring>[_grow]);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _grow
      ..tune(KitStyle.of(context).panelGrow)
      ..target = 1;
    _springs.kick(reduceMotion: KitMotion.reduced(context));
  }

  @override
  void dispose() {
    _springs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bead = KitStyle.of(context).panelBead;
    return AnimatedBuilder(
      animation: _springs,
      builder: (context, child) {
        final grown = _grow.value;
        return Transform.scale(
          alignment: widget.alignment,
          scaleX: bead.width + (1 - bead.width) * grown,
          scaleY: bead.height + (1 - bead.height) * grown,
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

/// Soft floating shadow beneath the unified callout panel + tail silhouette.
class _MenuCalloutShadowPainter extends CustomPainter {
  const _MenuCalloutShadowPainter({
    required this.radius,
    required this.tail,
    required this.tailAlignment,
    required this.shadowColor,
  });

  final double radius;
  final DockMenuTail tail;
  final double tailAlignment;
  final Color shadowColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (shadowColor.a <= 0.002) return;
    final shape = _buildMenuCalloutPath(
      size,
      radius: radius,
      tail: tail,
      tailAlignment: tailAlignment,
    );
    canvas.drawPath(
      shape.shift(const Offset(0, 6)),
      Paint()
        ..color = shadowColor
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
  }

  @override
  bool shouldRepaint(covariant _MenuCalloutShadowPainter old) =>
      old.radius != radius ||
      old.tail != tail ||
      old.tailAlignment != tailAlignment ||
      old.shadowColor != shadowColor;
}

/// The panel and its tail stroked as one path, so the hairline and Tahoe
/// luminous specular rim flow seamlessly around the rounded droplet tail.
class _MenuOutlinePainter extends CustomPainter {
  const _MenuOutlinePainter({
    required this.color,
    required this.specularColor,
    required this.radius,
    required this.tail,
    required this.tailAlignment,
  });

  final Color color;
  final Color specularColor;
  final double radius;
  final DockMenuTail tail;
  final double tailAlignment;

  @override
  void paint(Canvas canvas, Size size) {
    if (tail == DockMenuTail.none) return;
    final shape = _buildMenuCalloutPath(
      size,
      radius: radius,
      tail: tail,
      tailAlignment: tailAlignment,
    );
    if (specularColor.a > 0.002) {
      final rimShader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          specularColor,
          specularColor.withValues(alpha: specularColor.a * 0.42),
          specularColor.withValues(alpha: specularColor.a * 0.65),
        ],
        stops: const <double>[0.0, 0.55, 1.0],
      ).createShader(Offset.zero & size);
      canvas.drawPath(
        shape,
        Paint()
          ..shader = rimShader
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..strokeJoin = StrokeJoin.round,
      );
    }
    canvas.drawPath(
      shape,
      Paint()
        ..color = color.withValues(alpha: color.a * 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _MenuOutlinePainter old) =>
      old.color != color ||
      old.specularColor != specularColor ||
      old.radius != radius ||
      old.tail != tail ||
      old.tailAlignment != tailAlignment;
}

class _MenuTailPainter extends CustomPainter {
  const _MenuTailPainter(this.fill, this.tail);

  final Color fill;
  final DockMenuTail tail;

  @override
  void paint(Canvas canvas, Size size) {
    final path = switch (tail) {
      DockMenuTail.down => DockCalloutPath.smoothTailDown(size),
      DockMenuTail.up => DockCalloutPath.smoothTailUp(size),
      DockMenuTail.left => DockCalloutPath.smoothTailLeft(size),
      DockMenuTail.right => DockCalloutPath.smoothTailRight(size),
      DockMenuTail.none => null,
    };
    if (path == null) return;
    canvas.drawPath(path, Paint()..color = fill);
  }

  @override
  bool shouldRepaint(covariant _MenuTailPainter oldDelegate) =>
      oldDelegate.fill != fill || oldDelegate.tail != tail;
}

class DockMenuSeparator extends StatelessWidget {
  const DockMenuSeparator({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 12,
        vertical: (dockLookMetrics.menuSeparator - 1) / 2,
      ),
      child: SizedBox(
        height: 1,
        child: ColoredBox(color: theme.colors.hairline),
      ),
    );
  }
}

/// A menu line that opens a submenu on hover, drawn to the side of the parent
/// panel like the macOS Dock's Options submenu, with a dynamic safe-triangle
/// hover corridor and bottom-aware vertical clamping.
class DockMenuSubmenuRow extends StatefulWidget {
  const DockMenuSubmenuRow({
    required this.label,
    required this.submenu,
    this.icon,
    this.reserveLeadingGutter = false,
    this.submenuWidth,
    this.onTap,
    this.onSecondaryTapUp,
    this.highlighted = false,
    super.key,
  });

  final IconData? icon;
  final bool reserveLeadingGutter;
  final double? submenuWidth;
  final String label;
  final WidgetBuilder submenu;
  final VoidCallback? onTap;
  final ValueChanged<Offset>? onSecondaryTapUp;
  final bool highlighted;

  @override
  State<DockMenuSubmenuRow> createState() => _DockMenuSubmenuRowState();
}

class _DockMenuSubmenuRowState extends State<DockMenuSubmenuRow> {
  final OverlayPortalController _portal = OverlayPortalController();
  final GlobalKey _submenuKey = GlobalKey();
  Timer? _openTimer;
  Timer? _closeTimer;
  bool _open = false;
  bool _inTrigger = false;
  bool _inSubmenu = false;
  bool _opensRight = true;
  bool _globalRouteAttached = false;
  Offset? _exitOrigin;

  @override
  void dispose() {
    _detachGlobalRoute();
    _openTimer?.cancel();
    _closeTimer?.cancel();
    super.dispose();
  }

  void _attachGlobalRoute() {
    if (_globalRouteAttached) return;
    _globalRouteAttached = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onGlobalPointerEvent);
  }

  void _detachGlobalRoute() {
    if (!_globalRouteAttached) return;
    _globalRouteAttached = false;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(
      _onGlobalPointerEvent,
    );
  }

  Rect? _submenuRect() {
    final renderObj = _submenuKey.currentContext?.findRenderObject();
    if (renderObj is! RenderBox || !renderObj.hasSize) return null;
    final topLeft = renderObj.localToGlobal(Offset.zero);
    return topLeft & renderObj.size;
  }

  void _onGlobalPointerEvent(PointerEvent event) {
    if (!_open || event is! PointerHoverEvent) return;
    if (_inTrigger || _inSubmenu) return;
    final rect = _submenuRect();
    if (rect == null) return;
    final pos = event.position;
    if (rect.contains(pos)) {
      _closeTimer?.cancel();
      _closeTimer = null;
      return;
    }
    final origin = _exitOrigin;
    if (origin == null) return;
    final edgeX = _opensRight ? rect.left : rect.right;
    final insideCorridor = DockMath.pointInSafeTriangle(
      px: pos.dx,
      py: pos.dy,
      ax: origin.dx,
      ay: origin.dy,
      bx: edgeX,
      by: rect.top - 12,
      cx: edgeX,
      cy: rect.bottom + 12,
    );
    if (insideCorridor) {
      // User is gliding diagonally toward the submenu across sibling rows:
      // keep the submenu alive with a generous settle window.
      _scheduleClose(delayMs: 340);
    } else {
      // Pointer moved away from the safe corridor: dismiss promptly.
      _scheduleClose(delayMs: 95);
    }
  }

  void _scheduleOpen() {
    _inTrigger = true;
    _exitOrigin = null;
    _closeTimer?.cancel();
    _closeTimer = null;
    if (_open || _openTimer != null) return;
    _openTimer = Timer(const Duration(milliseconds: 80), () {
      _openTimer = null;
      if (!mounted) return;
      setState(() => _open = true);
      _portal.show();
      _attachGlobalRoute();
    });
  }

  void _handleTriggerExit(Offset position) {
    _inTrigger = false;
    _exitOrigin = position;
    _scheduleClose(delayMs: 220);
  }

  void _scheduleClose({int delayMs = 200}) {
    _openTimer?.cancel();
    _openTimer = null;
    _closeTimer?.cancel();
    _closeTimer = Timer(Duration(milliseconds: delayMs), () {
      _closeTimer = null;
      if (!mounted || !_open || _inTrigger || _inSubmenu) return;
      _detachGlobalRoute();
      _portal.hide();
      setState(() => _open = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final row = KitStyle.of(
      context,
    ).menuRow(theme, hot: _open || _inTrigger || widget.highlighted);
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _portal,
      overlayChildBuilder: (context, layout) =>
          _open ? _buildSubmenu(context, layout) : const SizedBox.shrink(),
      child: MouseRegion(
        onEnter: (_) => _scheduleOpen(),
        onExit: (event) => _handleTriggerExit(event.position),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap ?? _scheduleOpen,
          onSecondaryTapUp: widget.onSecondaryTapUp == null
              ? null
              : (d) => widget.onSecondaryTapUp!(d.globalPosition),
          child: Container(
            height: dockLookMetrics.menuRowHeight,
            margin: const EdgeInsets.symmetric(horizontal: 5),
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(
              borderRadius: dockMenuRowRadius(context),
              color: row.fill,
            ),
            child: Row(
              children: [
                if (widget.icon case final icon?) ...[
                  Icon(icon, size: 15, color: row.ink),
                  const SizedBox(width: 8),
                ] else if (widget.reserveLeadingGutter)
                  const SizedBox(width: 18),
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.text.systemBarCaption.inLook.copyWith(
                      fontSize: 13,
                      height: 1.15,
                      color: row.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(KitIcons.chevronRight, size: 12, color: row.dim),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSubmenu(BuildContext context, OverlayChildLayoutInfo layout) {
    final anchor = MatrixUtils.transformRect(
      layout.childPaintTransform,
      Offset.zero & layout.childSize,
    );
    final scene = Offset.zero & layout.overlaySize;
    final desiredWidth = widget.submenuWidth ?? 164.0;
    final width = math.min(desiredWidth, math.max(0.0, scene.width - 16));
    final opensRight = anchor.right + 4 + width <= scene.right - 8;
    _opensRight = opensRight;
    final left = opensRight
        ? anchor.right + 4
        : math.max(scene.left + 8, anchor.left - 4 - width);
    final openUpward = anchor.top > scene.center.dy;
    final maxHeight = math.max(80.0, scene.height - 16);
    final origin = switch ((opensRight, openUpward)) {
      (true, true) => Alignment.bottomLeft,
      (false, true) => Alignment.bottomRight,
      (true, false) => Alignment.topLeft,
      (false, false) => Alignment.topRight,
    };
    final panel = ShellInputRegion(
      debugLabel: 'Dock submenu',
      child: MouseRegion(
        onEnter: (_) {
          _inSubmenu = true;
          _closeTimer?.cancel();
          _closeTimer = null;
        },
        onExit: (_) {
          _inSubmenu = false;
          _scheduleClose(delayMs: 140);
        },
        child: KeyedSubtree(
          key: _submenuKey,
          child: DockMenuPanel(
            radius: dockMenuRadius(context),
            maxHeight: maxHeight,
            origin: origin,
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [widget.submenu(context)],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (openUpward) {
      return Positioned(
        left: left,
        bottom: math.max(8.0, scene.bottom - anchor.bottom - 5),
        width: width,
        child: panel,
      );
    }
    return Positioned(
      left: left,
      top: math.max(scene.top + 8, anchor.top - 5),
      width: width,
      child: panel,
    );
  }
}

/// A grey caption that groups the rows under it, the way macOS titles the
/// sections of a stack's menu.
class DockMenuSectionLabel extends StatelessWidget {
  const DockMenuSectionLabel(
    this.label, {
    this.reserveLeadingGutter = false,
    super.key,
  });

  final String label;
  final bool reserveLeadingGutter;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        reserveLeadingGutter ? 32 : 14,
        6,
        12,
        2,
      ),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.text.systemBarCaption.inLook.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: theme.colors.textTertiary,
          ),
        ),
      ),
    );
  }
}

/// One selectable line in a dock menu. [selected] draws a trailing check (or a
/// leading macOS check when [leadingCheck] is true), used by on/off settings
/// and the active application.
class DockMenuRow extends StatefulWidget {
  const DockMenuRow({
    required this.label,
    required this.onTap,
    this.onMiddleTap,
    this.onSecondaryTapUp,
    this.icon,
    this.leading,
    this.selected = false,
    this.highlighted = false,
    this.leadingCheck = false,
    this.reserveLeadingGutter = false,
    this.trailing,
    super.key,
  });

  /// Drawn ahead of the label when given; macOS menus leave this null for pure
  /// text alignment with a shared leading checkmark gutter.
  final IconData? icon;
  final Widget? leading;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onMiddleTap;
  final ValueChanged<Offset>? onSecondaryTapUp;
  final bool selected;
  final bool highlighted;

  /// When true, renders the [selected] checkmark in the macOS leading gutter
  /// instead of the trailing edge.
  final bool leadingCheck;

  /// Reserves a fixed leading gutter so plain-text rows align cleanly with
  /// checkmarked or diamond-marked sibling rows.
  final bool reserveLeadingGutter;

  /// Optional inline action button at the trailing end (e.g. per-window
  /// minimize/restore).
  final Widget? trailing;

  @override
  State<DockMenuRow> createState() => _DockMenuRowState();
}

class _DockMenuRowState extends State<DockMenuRow> {
  bool _hovered = false;

  /// A finger never hovers, so the row lights while it is held as well.
  bool _pressed = false;

  bool get _hot => _hovered || _pressed || widget.highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final row = KitStyle.of(context).menuRow(theme, hot: _hot);
    final foreground = row.ink;
    return Semantics(
      button: true,
      selected: widget.selected,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          onSecondaryTapUp: widget.onSecondaryTapUp == null
              ? null
              : (d) => widget.onSecondaryTapUp!(d.globalPosition),
          onTertiaryTapUp: widget.onMiddleTap == null
              ? null
              : (_) => widget.onMiddleTap!(),
          child: Container(
            height: dockLookMetrics.menuRowHeight,
            margin: const EdgeInsets.symmetric(horizontal: 5),
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(
              borderRadius: dockMenuRowRadius(context),
              color: row.fill,
            ),
            child: Row(
              children: [
                if (widget.leading case final leading?) ...[
                  IconTheme.merge(
                    data: IconThemeData(color: foreground),
                    child: widget.reserveLeadingGutter
                        ? SizedBox(width: 14, child: Center(child: leading))
                        : leading,
                  ),
                  SizedBox(width: widget.reserveLeadingGutter ? 4 : 8),
                ] else if (widget.leadingCheck) ...[
                  SizedBox(
                    width: 14,
                    child: widget.selected
                        ? Center(
                            child: Icon(
                              KitIcons.checkmark,
                              size: 12,
                              color: foreground,
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(width: 4),
                ] else if (widget.icon case final icon?) ...[
                  Icon(icon, size: 15, color: foreground),
                  const SizedBox(width: 8),
                ] else if (widget.reserveLeadingGutter)
                  const SizedBox(width: 18),
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.text.systemBarCaption.inLook.copyWith(
                      fontSize: 13,
                      height: 1.15,
                      color: foreground,
                    ),
                  ),
                ),
                ?widget.trailing,
                if (widget.selected && !widget.leadingCheck)
                  Icon(
                    KitIcons.checkmark,
                    size: 12.5,
                    color: _hot && KitStyle.of(context).accentMenuRows
                        ? foreground
                        : theme.kitAccent,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
