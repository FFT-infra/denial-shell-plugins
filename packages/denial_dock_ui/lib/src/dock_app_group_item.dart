import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:material_ui/material_ui.dart';

import 'dock_menu.dart';
import 'dock_settings.dart';

/// A macOS/iPadOS-style App Folder tile on the Dock that shows a 2x2 mini-grid
/// of its member application icons and opens a touch-friendly glass popover
/// grid when tapped.
class DockAppGroupItem extends StatefulWidget {
  const DockAppGroupItem({
    required this.group,
    required this.catalog,
    required this.services,
    required this.monitorId,
    required this.size,
    required this.lift,
    required this.position,
    required this.zh,
    required this.monitorBounds,
    required this.onRemoveGroup,
    required this.onRemoveApp,
    required this.onOpenSettings,
    required this.onOverlayChanged,
    super.key,
  });

  final DockAppGroup group;
  final Map<String, LaunchableApplication> catalog;
  final ShellServices services;
  final int monitorId;
  final double size;
  final double lift;
  final DockPosition position;
  final bool zh;
  final Rect monitorBounds;
  final VoidCallback onRemoveGroup;
  final ValueChanged<String> onRemoveApp;
  final VoidCallback onOpenSettings;
  final ValueChanged<bool> onOverlayChanged;

  @override
  State<DockAppGroupItem> createState() => _DockAppGroupItemState();
}

class _DockAppGroupItemState extends State<DockAppGroupItem> {
  final GlobalKey _anchorKey = GlobalKey();
  OverlayEntry? _overlay;
  bool _pressed = false;

  @override
  void dispose() {
    _closeOverlay(notify: false);
    super.dispose();
  }

  void _closeOverlay({bool notify = true}) {
    final entry = _overlay;
    if (entry == null) return;
    _overlay = null;
    entry.remove();
    if (notify) widget.onOverlayChanged(false);
  }

  Rect? _anchorRect() {
    final box = _anchorKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  void _openGrid() {
    if (_overlay != null) {
      _closeOverlay();
      return;
    }
    final anchor = _anchorRect();
    final overlayState = Overlay.maybeOf(context, rootOverlay: true);
    if (anchor == null || overlayState == null) return;
    widget.onOverlayChanged(true);
    _overlay = OverlayEntry(
      builder: (context) => _AppGroupPopover(
        group: widget.group,
        catalog: widget.catalog,
        services: widget.services,
        monitorId: widget.monitorId,
        anchor: anchor,
        monitorBounds: widget.monitorBounds,
        position: widget.position,
        zh: widget.zh,
        onRemoveApp: (appId) {
          widget.onRemoveApp(appId);
          _closeOverlay();
        },
        onDismiss: _closeOverlay,
      ),
    );
    overlayState.insert(_overlay!);
  }

  void _openMenu() {
    _closeOverlay();
    final anchor = _anchorRect();
    final overlayState = Overlay.maybeOf(context, rootOverlay: true);
    if (anchor == null || overlayState == null) return;
    widget.onOverlayChanged(true);
    _overlay = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _closeOverlay,
              onSecondaryTap: _closeOverlay,
            ),
          ),
          _PositionedDockPopup(
            anchor: anchor,
            monitorBounds: widget.monitorBounds,
            position: widget.position,
            child: SizedBox(
              width: 196,
              child: GlassCard(
                radius: 14,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DockMenuRow(
                        icon: Icons.apps_rounded,
                        label: widget.zh ? '打开分组' : 'Open Folder',
                        onTap: () {
                          _closeOverlay();
                          _openGrid();
                        },
                      ),
                      const DockMenuSeparator(),
                      DockMenuRow(
                        icon: Icons.delete_outline_rounded,
                        label: widget.zh ? '移除应用分组' : 'Remove App Folder',
                        onTap: () {
                          _closeOverlay();
                          widget.onRemoveGroup();
                        },
                      ),
                      const DockMenuSeparator(),
                      DockMenuRow(
                        icon: Icons.tune,
                        label: widget.zh ? 'Dock 设置…' : 'Dock Settings…',
                        onTap: () {
                          _closeOverlay();
                          widget.onOpenSettings();
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    overlayState.insert(_overlay!);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final previewIds = widget.group.appIds.take(4).toList(growable: false);
    final tileRadius = widget.size * 0.24;
    final pad = math.max(4.0, widget.size * 0.11);
    final gap = math.max(2.0, widget.size * 0.06);
    final cell = math.max(8.0, (widget.size - pad * 2 - gap) / 2);

    return Transform.translate(
      offset: switch (widget.position) {
        DockPosition.bottom => Offset(0, -widget.lift),
        DockPosition.top => Offset(0, widget.lift),
        DockPosition.left => Offset(widget.lift, 0),
        DockPosition.right => Offset(-widget.lift, 0),
      },
      child: GestureDetector(
        key: _anchorKey,
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: _openGrid,
        onSecondaryTap: _openMenu,
        onLongPress: _openMenu,
        child: AnimatedScale(
          scale: _pressed ? 0.92 : 1.0,
          duration: KitMotion.duration(context, KitMotion.tap),
          curve: KitMotion.outCubic,
          child: SizedBox.square(
            dimension: widget.size,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: theme.colors.surfaceContainerHigh.withValues(
                  alpha: theme.brightness == Brightness.dark ? 0.72 : 0.82,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    style.corner(tileRadius),
                  ),
                  side: BorderSide(
                    color: theme.colors.textPrimary.withValues(alpha: 0.18),
                    width: 0.8,
                  ),
                ),
              ),
              child: Padding(
                padding: EdgeInsets.all(pad),
                child: previewIds.isEmpty
                    ? Icon(
                        Icons.folder_outlined,
                        size: widget.size * 0.45,
                        color: theme.colors.textSecondary,
                      )
                    : Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final id in previewIds)
                            SizedBox.square(
                              dimension: cell,
                              child: widget.services.buildApplicationIcon(
                                context,
                                id,
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AppGroupPopover extends StatelessWidget {
  const _AppGroupPopover({
    required this.group,
    required this.catalog,
    required this.services,
    required this.monitorId,
    required this.anchor,
    required this.monitorBounds,
    required this.position,
    required this.zh,
    required this.onRemoveApp,
    required this.onDismiss,
  });

  final DockAppGroup group;
  final Map<String, LaunchableApplication> catalog;
  final ShellServices services;
  final int monitorId;
  final Rect anchor;
  final Rect monitorBounds;
  final DockPosition position;
  final bool zh;
  final ValueChanged<String> onRemoveApp;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final cols = math.min(4, math.max(2, group.appIds.length));
    final tileW = 76.0;
    final width = math.min(
      monitorBounds.width - 24,
      math.max(220.0, cols * tileW + 32),
    );
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: onDismiss,
            onSecondaryTap: onDismiss,
          ),
        ),
        _PositionedDockPopup(
          anchor: anchor,
          monitorBounds: monitorBounds,
          position: position,
          child: SizedBox(
            width: width,
            child: GlassCard(
              radius: 20,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          group.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: theme.colors.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        '${group.appIds.length}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (group.appIds.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Text(
                        zh ? '分组内暂无应用' : 'No apps in this folder',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                    )
                  else
                    Wrap(
                      spacing: 4,
                      runSpacing: 8,
                      children: [
                        for (final id in group.appIds)
                          _AppGroupTile(
                            appId: id,
                            name: catalog[id]?.name ?? id,
                            services: services,
                            onTap: () {
                              onDismiss();
                              unawaited(
                                services.launchApplication(
                                  id,
                                  monitorId: monitorId,
                                ),
                              );
                            },
                            onRemove: () => onRemoveApp(id),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
        ),
      ],
    );
  }
}

class _AppGroupTile extends StatefulWidget {
  const _AppGroupTile({
    required this.appId,
    required this.name,
    required this.services,
    required this.onTap,
    required this.onRemove,
  });

  final String appId;
  final String name;
  final ShellServices services;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  State<_AppGroupTile> createState() => _AppGroupTileState();
}

class _AppGroupTileState extends State<_AppGroupTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onSecondaryTap: widget.onRemove,
        child: AnimatedContainer(
          duration: KitMotion.duration(context, KitMotion.wash),
          width: 72,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          decoration: BoxDecoration(
            color: _hovered
                ? theme.colors.textPrimary.withValues(alpha: 0.10)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(style.corner(12)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: 42,
                child: widget.services.buildApplicationIcon(
                  context,
                  widget.appId,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                widget.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: theme.colors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PositionedDockPopup extends StatelessWidget {
  const _PositionedDockPopup({
    required this.anchor,
    required this.monitorBounds,
    required this.position,
    required this.child,
  });

  final Rect anchor;
  final Rect monitorBounds;
  final DockPosition position;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final gap = 12.0;
    return CustomSingleChildLayout(
      delegate: _DockPopupLayoutDelegate(
        anchor: anchor,
        bounds: monitorBounds,
        position: position,
        gap: gap,
      ),
      child: child,
    );
  }
}

class _DockPopupLayoutDelegate extends SingleChildLayoutDelegate {
  const _DockPopupLayoutDelegate({
    required this.anchor,
    required this.bounds,
    required this.position,
    required this.gap,
  });

  final Rect anchor;
  final Rect bounds;
  final DockPosition position;
  final double gap;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(
        Size(
          math.max(120, bounds.width - 24),
          math.max(120, bounds.height - 24),
        ),
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    double x;
    double y;
    switch (position) {
      case DockPosition.bottom:
        x = anchor.center.dx - childSize.width / 2;
        y = anchor.top - gap - childSize.height;
      case DockPosition.top:
        x = anchor.center.dx - childSize.width / 2;
        y = anchor.bottom + gap;
      case DockPosition.left:
        x = anchor.right + gap;
        y = anchor.center.dy - childSize.height / 2;
      case DockPosition.right:
        x = anchor.left - gap - childSize.width;
        y = anchor.center.dy - childSize.height / 2;
    }
    final maxX = math.max(bounds.left + 12, bounds.right - childSize.width - 12);
    final maxY = math.max(bounds.top + 12, bounds.bottom - childSize.height - 12);
    x = x.clamp(bounds.left + 12, maxX);
    y = y.clamp(bounds.top + 12, maxY);
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_DockPopupLayoutDelegate oldDelegate) =>
      oldDelegate.anchor != anchor ||
      oldDelegate.bounds != bounds ||
      oldDelegate.position != position ||
      oldDelegate.gap != gap;
}
