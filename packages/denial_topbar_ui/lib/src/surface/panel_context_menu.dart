import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_layer.dart' show KitCard;
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import '../bar_menu.dart';
import '../l10n.dart';
import '../panel_context_menu_math.dart';

/// Request payload for a panel-scoped Liquid Glass context menu rendered
/// inside a declarative panel host's own [Stack].
class PanelContextMenuRequest {
  const PanelContextMenuRequest({
    required this.localAnchor,
    required this.entries,
    this.minWidth = 196,
  });

  final Offset localAnchor;
  final List<BarMenuEntry> entries;
  final double minWidth;
}

/// Callback interface exposed via [PanelContextMenuScope] so atoms and
/// `tileGrid` bindings inside a declarative panel can open a Liquid Glass
/// context menu without disturbing [KitLayer] or closing Control Center.
class PanelContextMenuHandle {
  const PanelContextMenuHandle({
    required this.show,
    required this.dismiss,
  });

  final void Function({
    required Offset globalPosition,
    required List<BarMenuEntry> entries,
    double minWidth,
  }) show;

  final VoidCallback dismiss;
}

/// Inherited scope providing [PanelContextMenuHandle] to descendants of
/// `_DeclarativePanelHost`.
class PanelContextMenuScope extends InheritedWidget {
  const PanelContextMenuScope({
    required this.handle,
    required super.child,
    super.key,
  });

  final PanelContextMenuHandle handle;

  static PanelContextMenuHandle? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<PanelContextMenuScope>()
      ?.handle;

  @override
  bool updateShouldNotify(PanelContextMenuScope oldWidget) =>
      handle != oldWidget.handle;
}

/// Full-stack overlay rendering a macOS 26/27 Liquid Glass context menu
/// directly inside `_DeclarativePanelHost`.
///
/// Clicking outside the menu card dismisses ONLY this menu (absorbing the tap
/// before it reaches `KitLayer._outside`), keeping Control Center open.
class PanelGlassContextMenuOverlay extends StatefulWidget {
  const PanelGlassContextMenuOverlay({
    required this.request,
    required this.onDismiss,
    super.key,
  });

  final PanelContextMenuRequest request;
  final VoidCallback onDismiss;

  @override
  State<PanelGlassContextMenuOverlay> createState() =>
      _PanelGlassContextMenuOverlayState();
}

class _PanelGlassContextMenuOverlayState
    extends State<PanelGlassContextMenuOverlay> {
  static const double _radius = 16;
  static const double _inset = 6;
  static const double _rowHeight = 28;
  static const double _rowRadius = 10;
  static const double _maxWidth = 320;
  static const double _margin = 8;

  int? _hoveredIndex;

  @override
  void didUpdateWidget(covariant PanelGlassContextMenuOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.request, widget.request)) {
      _hoveredIndex = null;
    }
  }

  void _activate(BarMenuItem item) {
    if (!item.selectable) return;
    widget.onDismiss();
    item.onSelected?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final entries = widget.request.entries;
    final hasLead = entries.any(
      (entry) =>
          entry is BarMenuItem &&
          (entry.icon != null || entry.leading != null || entry.checked),
    );
    final isMacLiquid =
        style.surfaceMode == KitSurfaceMode.liquidGlass &&
        !style.usesSystemGlass;

    final origin = clampPanelContextMenuOrigin(
      anchorX: widget.request.localAnchor.dx,
      anchorY: widget.request.localAnchor.dy,
      menuWidth: _maxWidth,
      menuHeight: (entries.length * _rowHeight + _inset * 2).clamp(60.0, 320.0),
      sceneWidth: MediaQuery.sizeOf(context).width,
      sceneHeight: MediaQuery.sizeOf(context).height,
      margin: _margin,
    );
    final pourDown = origin.top >= widget.request.localAnchor.dy - 8;
    final alignX = origin.left >= widget.request.localAnchor.dx - 8 ? -1.0 : 1.0;

    final card = Listener(
      behavior: HitTestBehavior.opaque,
      child: TweenAnimationBuilder<double>(
        key: ValueKey<Object>(widget.request),
        tween: Tween<double>(begin: 0, end: 1),
        duration: KitMotion.duration(
          context,
          const Duration(milliseconds: 135),
        ),
        curve: KitMotion.outCubic,
        builder: (context, t, child) {
          final pourOffsetY = (1.0 - t) * (pourDown ? -8.0 : 8.0);
          return Transform.translate(
            offset: Offset(0, pourOffsetY),
            child: Transform(
              alignment: Alignment(alignX, pourDown ? -1.0 : 1.0),
              transform: Matrix4.diagonal3Values(
                0.95 + 0.05 * t,
                0.86 + 0.14 * t,
                1.0,
              ),
              child: child,
            ),
          );
        },
        child: KitCard(
          radius: _radius,
          tier: KitTier.menu,
          elevation: 0.9,
          minOpacity: isMacLiquid
              ? 0
              : (theme.brightness == Brightness.dark ? 0.56 : 0.68),
          child: MouseRegion(
            onExit: (_) {
              if (_hoveredIndex != null) setState(() => _hoveredIndex = null);
            },
            child: IntrinsicWidth(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(_inset),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (var i = 0; i < entries.length; i++)
                      switch (entries[i]) {
                        BarMenuSeparator() => Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          child: SizedBox(
                            height: 1,
                            child: ColoredBox(color: theme.colors.hairline),
                          ),
                        ),
                        BarMenuHeader(:final label) => Padding(
                          padding: const EdgeInsets.fromLTRB(10, 5, 10, 3),
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BarType.caption.copyWith(
                              fontWeight: FontWeight.w600,
                              color: theme.colors.textTertiary,
                            ),
                          ),
                        ),
                        BarMenuTagRow() => const SizedBox.shrink(),
                        final BarMenuItem item => _PanelMenuRow(
                          item: item,
                          hasLead: hasLead,
                          active: _hoveredIndex == i,
                          rowHeight: _rowHeight,
                          rowRadius: _rowRadius,
                          onHover: () {
                            if (_hoveredIndex != i) {
                              setState(() => _hoveredIndex = i);
                            }
                          },
                          onTap: () => _activate(item),
                        ),
                      },
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (_) => widget.onDismiss(),
          child: const SizedBox.expand(),
        ),
        CustomSingleChildLayout(
          delegate: _PanelContextMenuLayoutDelegate(
            anchor: widget.request.localAnchor,
            minWidth: widget.request.minWidth,
            maxWidth: _maxWidth,
            margin: _margin,
          ),
          child: card,
        ),
      ],
    );
  }
}

class _PanelContextMenuLayoutDelegate extends SingleChildLayoutDelegate {
  const _PanelContextMenuLayoutDelegate({
    required this.anchor,
    required this.minWidth,
    required this.maxWidth,
    required this.margin,
  });

  final Offset anchor;
  final double minWidth;
  final double maxWidth;
  final double margin;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final availW = math.max(120.0, constraints.maxWidth - margin * 2);
    final availH = math.max(80.0, constraints.maxHeight - margin * 2);
    return BoxConstraints(
      minWidth: math.min(minWidth, availW),
      maxWidth: math.min(maxWidth, availW),
      maxHeight: availH,
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final origin = clampPanelContextMenuOrigin(
      anchorX: anchor.dx,
      anchorY: anchor.dy,
      menuWidth: childSize.width,
      menuHeight: childSize.height,
      sceneWidth: size.width,
      sceneHeight: size.height,
      margin: margin,
    );
    return Offset(origin.left, origin.top);
  }

  @override
  bool shouldRelayout(covariant _PanelContextMenuLayoutDelegate old) =>
      old.anchor != anchor ||
      old.minWidth != minWidth ||
      old.maxWidth != maxWidth ||
      old.margin != margin;
}

class _PanelMenuRow extends StatelessWidget {
  const _PanelMenuRow({
    required this.item,
    required this.hasLead,
    required this.active,
    required this.rowHeight,
    required this.rowRadius,
    required this.onHover,
    required this.onTap,
  });

  final BarMenuItem item;
  final bool hasLead;
  final bool active;
  final double rowHeight;
  final double rowRadius;
  final VoidCallback onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final lit = active && item.selectable;
    final row = style.menuRow(theme, hot: lit, enabled: item.enabled);
    final ink = row.ink;
    final dim = row.dim;

    Widget? leading;
    if (item.checked) {
      leading = BarGlyph(BarIcons.checkmark, size: 12, color: ink);
    } else if (item.leading != null) {
      leading = item.leading;
    } else if (item.icon != null) {
      leading = BarGlyph(item.icon!, size: 14, color: ink);
    }

    return MouseRegion(
      cursor: item.selectable ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => onHover(),
      onHover: (_) {
        if (!active) onHover();
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => onHover(),
        onTap: item.selectable ? onTap : null,
        child: Container(
          height: rowHeight,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: row.fill,
            borderRadius: BorderRadius.circular(style.corner(rowRadius)),
          ),
          child: Row(
            children: <Widget>[
              if (hasLead)
                SizedBox(
                  width: 22,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(width: 15, height: 15, child: leading),
                  ),
                ),
              Expanded(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.menuRow.copyWith(color: ink),
                ),
              ),
              if (item.shortcut != null)
                Padding(
                  padding: const EdgeInsets.only(left: 18),
                  child: Text(
                    item.shortcut!,
                    style: BarType.menuRow.copyWith(color: dim),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Context menu entries shown when right-clicking the empty gap area of a
/// frameless Control Centre grid.
List<BarMenuEntry> buildEmptyControlCenterMenuEntries(
  BuildContext context, {
  required bool editing,
  required VoidCallback onToggleEditing,
  required VoidCallback onOpenSettings,
}) => <BarMenuEntry>[
  BarMenuItem(
    label: context.tr(editing ? 'Done' : 'Edit Controls'),
    onSelected: onToggleEditing,
  ),
  const BarMenuSeparator(),
  BarMenuItem(
    label: context.tr('Control Center Settings…'),
    onSelected: onOpenSettings,
  ),
];
