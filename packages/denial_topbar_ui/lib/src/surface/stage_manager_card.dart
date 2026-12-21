import 'dart:math' as math;

import 'package:denial_design/continuous_corners.dart';
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/input.dart'
    show ShellInputRegion, ShellKeyboardPolicy, ShellPointerPolicy;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellDragEndOutcome,
        ShellDragPayload,
        ShellDragPayloadKind,
        ShellDragPoint,
        shellCrossSurfaceDragBus;
import 'package:denial_services/stage_manager_model.dart';
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:material_ui/material_ui.dart' show Colors, Icons;
import 'package:flutter/services.dart'
    show HardwareKeyboard, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';

/// One 3D-tilted Stage Manager pile card representing an app or merged
/// multi-app workspace group.
class StageManagerGroupCardWidget extends StatefulWidget {
  const StageManagerGroupCardWidget({
    required this.group,
    required this.metrics,
    required this.side,
    required this.perspective3d,
    required this.scale,
    required this.hovered,
    required this.services,
    required this.onHoverChanged,
    required this.onSwitch,
    required this.onMerge,
    required this.onSplit,
    required this.onRemoveApp,
    required this.onMinimizeGroup,
    required this.onMenuOpenChanged,
    required this.onDragChanged,
    super.key,
  });

  final StageGroupCard group;
  final StageCardMetrics metrics;
  final String side;
  final bool perspective3d;
  final double scale;
  final bool hovered;
  final ShellServices services;
  final ValueChanged<bool> onHoverChanged;
  final VoidCallback onSwitch;
  final VoidCallback onMerge;
  final VoidCallback onSplit;
  final ValueChanged<String> onRemoveApp;
  final VoidCallback onMinimizeGroup;
  final ValueChanged<bool> onMenuOpenChanged;
  final ValueChanged<bool> onDragChanged;

  @override
  State<StageManagerGroupCardWidget> createState() =>
      _StageManagerGroupCardWidgetState();
}

class _StageManagerGroupCardWidgetState
    extends State<StageManagerGroupCardWidget> {
  final OverlayPortalController _menuPortal = OverlayPortalController();
  bool _menuOpen = false;
  bool _pressed = false;

  @override
  void dispose() {
    if (_menuOpen) widget.onMenuOpenChanged(false);
    super.dispose();
  }

  void _openMenu() {
    if (_menuOpen) return;
    setState(() => _menuOpen = true);
    if (!_menuPortal.isShowing) _menuPortal.show();
    widget.onMenuOpenChanged(true);
  }

  void _closeMenu() {
    if (!_menuOpen) return;
    setState(() => _menuOpen = false);
    _menuPortal.hide();
    widget.onMenuOpenChanged(false);
  }

  void _handlePrimaryTap() {
    final shiftDown = HardwareKeyboard.instance.isShiftPressed;
    if (shiftDown) {
      widget.onMerge();
    } else {
      widget.onSwitch();
    }
  }

  Widget _buildThumbLayer(
    BuildContext context,
    StageWindowSnapshot win,
    int layerIndex,
    bool dark,
  ) {
    final m = widget.metrics;
    final offset = m.stackOffset(layerIndex);
    final isRight = widget.side == 'right';
    final dx = isRight ? -offset.dx : offset.dx;
    final radius = math.max(9.0, m.thumbHeight * 0.12);
    final preview = win.windowId >= 0
        ? widget.services.buildWindowPreview(context, win.windowId)
        : _DemoWindowPreview(title: win.title, seed: -win.windowId);

    return Transform.translate(
      offset: Offset(dx, offset.dy),
      child: SizedBox(
        width: m.thumbWidth,
        height: m.thumbHeight,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: ContinuousCorners(
              radius: radius,
              side: BorderSide(
                color: dark
                    ? Colors.white.withValues(
                        alpha: layerIndex == 0
                            ? (widget.hovered ? 0.34 : 0.22)
                            : 0.13,
                      )
                    : Colors.white.withValues(
                        alpha: layerIndex == 0 ? 0.85 : 0.55,
                      ),
                width: layerIndex == 0 ? 1.0 : 0.75,
              ),
            ),
            color: dark ? const Color(0xFF1E2026) : const Color(0xFFF3F5F8),
            shadows: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: layerIndex == 0
                      ? (widget.hovered ? 0.44 : 0.34)
                      : 0.20,
                ),
                blurRadius: layerIndex == 0 ? (widget.hovered ? 18 : 12) : 8,
                offset: Offset(isRight ? -4 : 4, layerIndex == 0 ? 6 : 3),
              ),
            ],
          ),
          child: ClipPath(
            clipper: ShapeBorderClipper(
              shape: ContinuousCorners(radius: radius),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                preview,
                IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: <Color>[
                          Colors.white.withValues(alpha: dark ? 0.10 : 0.18),
                          const Color(0x00FFFFFF),
                        ],
                        stops: const <double>[0.0, 0.32],
                      ),
                    ),
                  ),
                ),
                if (_pressed && layerIndex == 0)
                  const ColoredBox(color: Color.fromRGBO(0, 0, 0, 0.22)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBadgeRow(BuildContext context, bool dark) {
    final m = widget.metrics;
    final icons = widget.group.appIds.take(2).toList();
    final winCount = widget.group.windows.length;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 0; i < icons.length; i++)
          Transform.translate(
            offset: Offset(-i * (m.iconSize * 0.26), 0),
            child: SizedBox(
              width: m.iconSize,
              height: m.iconSize,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(m.iconSize * 0.26),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x55000000),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: widget.group.windows.first.windowId >= 0
                    ? widget.services.buildApplicationIcon(context, icons[i])
                    : _DemoAppBadge(seed: i + icons[i].hashCode),
              ),
            ),
          ),
        if (winCount > 1)
          Container(
            margin: const EdgeInsets.only(left: 4),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: ShapeDecoration(
              shape: const StadiumBorder(),
              color: dark
                  ? const Color(0xCC1C1E24)
                  : const Color(0xE6FFFFFF),
            ),
            child: Text(
              '$winCount',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: dark ? Colors.white : const Color(0xFF1D1D1F),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildCardVisual(BuildContext context, {bool dragging = false}) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final m = widget.metrics;
    final layers = widget.group.windows
        .take(StageCardMetrics.maxStackLayers)
        .toList();
    final isRight = widget.side == 'right';
    final targetTilt = dragging
        ? 0.0
        : StageCardMetrics.tiltRadians(
            side: widget.side,
            perspective3d: widget.perspective3d,
            hovered: widget.hovered,
          );
    final zh = kitIsChinese(context);
    final padX = m.stackOffset(layers.length - 1).dx.abs() + 8.0;
    final padTop = m.stackOffset(layers.length - 1).dy.abs() + 6.0;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: targetTilt),
      duration: const Duration(milliseconds: 190),
      curve: Curves.easeOutCubic,
      builder: (context, tilt, child) {
        final matrix = Matrix4.identity()
          ..setEntry(3, 2, 0.0024)
          ..rotateY(tilt);
        return Transform(
          alignment: isRight ? Alignment.centerRight : Alignment.centerLeft,
          transform: matrix,
          child: child,
        );
      },
      child: AnimatedScale(
        scale: _pressed ? widget.scale * 0.94 : widget.scale,
        duration: const Duration(milliseconds: 170),
        curve: Curves.easeOutCubic,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            isRight ? padX : 6,
            padTop,
            isRight ? 6 : padX,
            10,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: isRight
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: <Widget>[
              Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  for (var i = layers.length - 1; i >= 0; i--)
                    _buildThumbLayer(context, layers[i], i, dark),
                  Positioned(
                    left: isRight ? null : -4,
                    right: isRight ? -4 : null,
                    bottom: -8,
                    child: _buildBadgeRow(context, dark),
                  ),
                ],
              ),
              if (widget.hovered && !dragging)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Container(
                    constraints: BoxConstraints(maxWidth: m.thumbWidth + 16),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      color: dark
                          ? const Color(0xCC16181D)
                          : const Color(0xE8FFFFFF),
                    ),
                    child: Text(
                      widget.group.localizedTitle(zh: zh),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: dark ? Colors.white : const Color(0xFF1D1D1F),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContextMenu(
    BuildContext context,
    OverlayChildLayoutInfo layout,
  ) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final anchor = MatrixUtils.transformRect(
      layout.childPaintTransform,
      Offset.zero & layout.childSize,
    );
    final isRight = widget.side == 'right';
    const menuW = 188.0;
    final left = isRight
        ? math.max(12.0, anchor.left - menuW - 8)
        : math.min(layout.overlaySize.width - menuW - 12, anchor.right + 8);
    final top = anchor.top
        .clamp(36.0, math.max(36.0, layout.overlaySize.height - 170))
        .toDouble();

    Widget item(IconData icon, String label, VoidCallback action) =>
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            _closeMenu();
            action();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: <Widget>[
                Icon(
                  icon,
                  size: 15,
                  color: dark ? Colors.white70 : const Color(0xFF2C2C2E),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: dark ? Colors.white : const Color(0xFF1D1D1F),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

    return ShellInputRegion(
      debugLabel: 'stage-manager-card-menu',
      pointerPolicy: ShellPointerPolicy.fullScene,
      keyboardPolicy: ShellKeyboardPolicy.capture,
      child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.escape): _closeMenu,
        },
        child: Focus(
          autofocus: true,
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (_) => _closeMenu(),
                  child: const ColoredBox(color: Color(0x00000000)),
                ),
              ),
              Positioned(
                left: left,
                top: top,
                width: menuW,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: ContinuousCorners(
                      radius: 12,
                      side: BorderSide(
                        color: dark
                            ? Colors.white.withValues(alpha: 0.16)
                            : Colors.black.withValues(alpha: 0.10),
                      ),
                    ),
                    color: dark
                        ? const Color(0xEB22242A)
                        : const Color(0xF5FFFFFF),
                    shadows: const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x45000000),
                        blurRadius: 22,
                        offset: Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        item(
                          Icons.open_in_new_rounded,
                          zh ? '切换到此组' : 'Switch to Group',
                          widget.onSwitch,
                        ),
                        item(
                          Icons.add_to_photos_rounded,
                          zh ? '合并进当前舞台 (Shift)' : 'Add to Current Stage',
                          widget.onMerge,
                        ),
                        if (widget.group.isCustomMultiApp) ...<Widget>[
                          for (final appId in widget.group.appIds)
                            item(
                              Icons.remove_circle_outline_rounded,
                              zh
                                  ? '移出 ${appId.split('.').last}'
                                  : 'Remove ${appId.split('.').last}',
                              () => widget.onRemoveApp(appId),
                            ),
                          item(
                            Icons.call_split_rounded,
                            zh ? '拆分多应用工作组' : 'Split Workspace Group',
                            widget.onSplit,
                          ),
                        ],
                        item(
                          Icons.minimize_rounded,
                          zh ? '最小化此组窗口' : 'Minimize Group',
                          widget.onMinimizeGroup,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visual = _buildCardVisual(context);
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _menuPortal,
      overlayChildBuilder: (context, layout) =>
          _menuOpen ? _buildContextMenu(context, layout) : const SizedBox.shrink(),
      child: MouseRegion(
        onEnter: (_) => widget.onHoverChanged(true),
        onExit: (_) => widget.onHoverChanged(false),
        child: Listener(
          onPointerDown: (e) {
            if (e.buttons == kSecondaryMouseButton) {
              _openMenu();
              return;
            }
            if (mounted) setState(() => _pressed = true);
          },
          onPointerUp: (_) {
            if (_pressed && mounted) setState(() => _pressed = false);
          },
          onPointerCancel: (_) {
            if (_pressed && mounted) setState(() => _pressed = false);
          },
          child: Draggable<String>(
            data: widget.group.groupKey,
            dragAnchorStrategy: pointerDragAnchorStrategy,
            onDragStarted: () {
              widget.onDragChanged(true);
              final zh = kitIsChinese(context);
              final box = context.findRenderObject() as RenderBox?;
              final origin = box != null && box.hasSize
                  ? box.localToGlobal(box.size.center(Offset.zero))
                  : Offset.zero;
              final ids = <int>[
                for (final w in widget.group.windows)
                  if (w.windowId >= 0) w.windowId,
              ];
              if (ids.isNotEmpty) {
                shellCrossSurfaceDragBus.beginDrag(
                  ShellDragPayload(
                    kind: ShellDragPayloadKind.window,
                    id: widget.group.groupKey,
                    sourceSurfaceId: 'stageManager',
                    label: widget.group.localizedTitle(zh: zh),
                    iconName: 'macwindow',
                    extra: <String, Object?>{
                      'windowIds': ids,
                      'count': ids.length,
                      if (widget.group.appIds.isNotEmpty)
                        'appId': widget.group.appIds.first,
                    },
                  ),
                  ShellDragPoint(origin.dx, origin.dy),
                );
              }
            },
            onDragUpdate: (details) {
              if (shellCrossSurfaceDragBus.activePayload?.sourceSurfaceId ==
                  'stageManager') {
                shellCrossSurfaceDragBus.updatePointer(
                  ShellDragPoint(
                    details.globalPosition.dx,
                    details.globalPosition.dy,
                  ),
                );
              }
            },
            onDragEnd: (details) {
              widget.onDragChanged(false);
              if (shellCrossSurfaceDragBus.activePayload?.sourceSurfaceId ==
                  'stageManager') {
                if (details.wasAccepted) {
                  shellCrossSurfaceDragBus.endDrag(
                    commit: false,
                    outcomeOverride: ShellDragEndOutcome.dropped,
                  );
                } else {
                  shellCrossSurfaceDragBus.endDrag(commit: true);
                }
              }
            },
            onDraggableCanceled: (_, _) => widget.onDragChanged(false),
            feedback: Opacity(
              opacity: 0.88,
              child: _buildCardVisual(context, dragging: true),
            ),
            childWhenDragging: Opacity(opacity: 0.28, child: visual),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _handlePrimaryTap,
              child: visual,
            ),
          ),
        ),
      ),
    );
  }
}

class _DemoWindowPreview extends StatelessWidget {
  const _DemoWindowPreview({required this.title, required this.seed});

  final String title;
  final int seed;

  @override
  Widget build(BuildContext context) {
    const palettes = <List<Color>>[
      <Color>[Color(0xFF1F2B3E), Color(0xFF121824)],
      <Color>[Color(0xFF24342E), Color(0xFF141D1A)],
      <Color>[Color(0xFF33263D), Color(0xFF1B1422)],
      <Color>[Color(0xFF3A2B22), Color(0xFF1F1713)],
    ];
    final colors = palettes[seed.abs() % palettes.length];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: const <Widget>[
                _TrafficDot(Color(0xFFFF5F57)),
                SizedBox(width: 4),
                _TrafficDot(Color(0xFFFEBC2E)),
                SizedBox(width: 4),
                _TrafficDot(Color(0xFF28C840)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xD9FFFFFF),
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              height: 5,
              width: 74,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.20),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              height: 5,
              width: 52,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrafficDot extends StatelessWidget {
  const _TrafficDot(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 6,
    height: 6,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

class _DemoAppBadge extends StatelessWidget {
  const _DemoAppBadge({required this.seed});

  final int seed;

  @override
  Widget build(BuildContext context) {
    const colors = <Color>[
      Color(0xFF0A84FF),
      Color(0xFF30D158),
      Color(0xFFBF5AF2),
      Color(0xFFFF9F0A),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors[seed.abs() % colors.length],
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Icon(Icons.apps_rounded, size: 14, color: Colors.white),
    );
  }
}
