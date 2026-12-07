import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_layer.dart' show kitSceneRect;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/material.dart' show Material, MaterialType;
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter/widgets.dart';

import 'bar_settings.dart';
import 'cc_menubar_linkage.dart';
import 'tray_fold_bar.dart' show isTrayDragModifierPressed;

/// Registered Menu Bar status cluster hit-test target for Control Centre Edit
/// Mode drag-to-pin (`cc:<id>`).
class BarStatusDropTarget {
  const BarStatusDropTarget({
    required this.monitorId,
    this.surfaceId = 'primary',
    required this.horizontal,
    required this.clusterKey,
    required this.visibleIds,
    required this.slotKeys,
    required this.onDrop,
  });

  final int monitorId;
  final String surfaceId;
  final bool horizontal;
  final GlobalKey clusterKey;
  final List<String> visibleIds;
  final Map<String, GlobalKey> slotKeys;
  final void Function(String tileId, int insertIndex, List<String> visibleIds)
  onDrop;
}

/// Active hover state while dragging a Control Centre tile onto a Menu Bar
/// status cluster.
class CcBarDragHover {
  const CcBarDragHover({
    required this.monitorId,
    this.surfaceId = 'primary',
    required this.tileId,
    required this.insertIndex,
  });

  final int monitorId;
  final String surfaceId;
  final String tileId;
  final int insertIndex;

  @override
  bool operator ==(Object other) =>
      other is CcBarDragHover &&
      other.monitorId == monitorId &&
      other.surfaceId == surfaceId &&
      other.tileId == tileId &&
      other.insertIndex == insertIndex;

  @override
  int get hashCode => Object.hash(monitorId, surfaceId, tileId, insertIndex);
}

/// Coordinates Control Centre Edit Mode drags (`cc:<id>`) directly onto live
/// Menu Bar status clusters even across `KitLayer` popup boundaries.
class CcBarDragBridge extends ChangeNotifier {
  final Map<(int, String), BarStatusDropTarget> _targets =
      <(int, String), BarStatusDropTarget>{};
  CcBarDragHover? _hover;

  CcBarDragHover? get hover => _hover;
  int get targetCount => _targets.length;

  BarStatusDropTarget? targetFor(
    int monitorId, {
    String surfaceId = 'primary',
  }) => _targets[(monitorId, surfaceId)];

  void registerTarget(BarStatusDropTarget target) {
    _targets[(target.monitorId, target.surfaceId)] = target;
  }

  void unregisterTarget(
    int monitorId,
    GlobalKey clusterKey, {
    String surfaceId = 'primary',
  }) {
    final key = (monitorId, surfaceId);
    final current = _targets[key];
    if (current != null && identical(current.clusterKey, clusterKey)) {
      _targets.remove(key);
      if (_hover?.monitorId == monitorId && _hover?.surfaceId == surfaceId) {
        _hover = null;
        notifyListeners();
      }
    }
  }

  CcBarDragHover? _hitTest(String tileId, Offset globalPosition) {
    if (!isCcTileMenuBarLinkable(tileId)) return null;
    for (final target in _targets.values) {
      final rect = kitSceneRect(target.clusterKey);
      if (rect == null) continue;
      final hitRect = rect.inflate(14);
      if (!hitRect.contains(globalPosition)) continue;
      final spans = <({double start, double end})>[];
      for (final id in target.visibleIds) {
        final r = target.slotKeys[id] != null
            ? kitSceneRect(target.slotKeys[id]!)
            : null;
        if (r == null) continue;
        spans.add(
          target.horizontal
              ? (start: r.left, end: r.right)
              : (start: r.top, end: r.bottom),
        );
      }
      final idx = computeMenuBarInsertIndex(
        pointerAlong: target.horizontal ? globalPosition.dx : globalPosition.dy,
        slotSpans: spans,
      );
      return CcBarDragHover(
        monitorId: target.monitorId,
        surfaceId: target.surfaceId,
        tileId: tileId,
        insertIndex: idx,
      );
    }
    return null;
  }

  void updateDrag(String tileId, Offset globalPosition) {
    final next = _hitTest(tileId, globalPosition);
    if (next != _hover) {
      _hover = next;
      notifyListeners();
    }
  }

  bool completeDrop(String tileId, Offset globalPosition) {
    final match = _hitTest(tileId, globalPosition);
    if (_hover != null) {
      _hover = null;
      notifyListeners();
    }
    if (match == null) return false;
    final target = _targets[(match.monitorId, match.surfaceId)];
    if (target == null) return false;
    target.onDrop(tileId, match.insertIndex, target.visibleIds);
    return true;
  }

  void cancelDrag() {
    if (_hover == null) return;
    _hover = null;
    notifyListeners();
  }
}

final CcBarDragBridge ccBarDragBridge = CcBarDragBridge();

/// Crisp accent insertion indicator rendered inside [BarStatusCluster] while a
/// Control Centre tile is dragged over the Menu Bar.
class BarStatusInsertIndicator extends StatelessWidget {
  const BarStatusInsertIndicator({required this.horizontal, super.key});

  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final accent = KitStyle.of(context).accent(context.shellTheme);
    return Padding(
      padding: horizontal
          ? const EdgeInsets.symmetric(horizontal: 2)
          : const EdgeInsets.symmetric(vertical: 2),
      child: Container(
        width: horizontal ? 3 : 18,
        height: horizontal ? 18 : 3,
        decoration: BoxDecoration(
          color: accent,
          borderRadius: BorderRadius.circular(2),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: accent.withValues(alpha: 0.55),
              blurRadius: 6,
            ),
          ],
        ),
      ),
    );
  }
}

/// Interactive drag-reorder and Cmd-drag-off-bar slot for Menu Bar status
/// items.
///
/// Only intercepts pointer drag when `Cmd` (Super/Meta), [modifier], or
/// [kitDesktopEditMode] is active; otherwise passes straight through with zero
/// hit-test or tap interference.
class BarStatusDragSlot extends StatefulWidget {
  const BarStatusDragSlot({
    required this.id,
    required this.horizontal,
    required this.modifier,
    required this.onReorder,
    required this.onAcceptCcTile,
    required this.child,
    this.onRemoveFromBar,
    this.awayIsNegative = false,
    super.key,
  });

  final String id;
  final bool horizontal;
  final BarTrayDragModifier modifier;
  final void Function(String fromId, String toId) onReorder;
  final void Function(String tileId, String beforeStatusId) onAcceptCcTile;
  final VoidCallback? onRemoveFromBar;
  final bool awayIsNegative;
  final Widget child;

  @override
  State<BarStatusDragSlot> createState() => _BarStatusDragSlotState();
}

class _BarStatusDragSlotState extends State<BarStatusDragSlot> {
  bool _modDown = false;
  bool _hoverTarget = false;
  Offset? _dragStartGlobal;
  Offset? _dragCurrentGlobal;
  bool _dragOffBar = false;

  bool get _canDrag =>
      kitDesktopEditMode.value ||
      _modDown ||
      HardwareKeyboard.instance.isMetaPressed;

  bool _isModifierPressed() =>
      isTrayDragModifierPressed(widget.modifier) ||
      HardwareKeyboard.instance.isMetaPressed;

  bool _onKey(KeyEvent _) {
    final next = _isModifierPressed();
    if (next != _modDown && mounted) {
      setState(() => _modDown = next);
    }
    return false;
  }

  void _onEditMode() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _modDown = _isModifierPressed();
    HardwareKeyboard.instance.addHandler(_onKey);
    kitDesktopEditMode.addListener(_onEditMode);
  }

  @override
  void didUpdateWidget(covariant BarStatusDragSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.modifier != widget.modifier) {
      _modDown = _isModifierPressed();
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    kitDesktopEditMode.removeListener(_onEditMode);
    super.dispose();
  }

  bool _exceedsOffBar(Offset? start, Offset? current) {
    if (start == null || current == null || widget.onRemoveFromBar == null) {
      return false;
    }
    return isMenuBarDragOffThresholdExceeded(
      startCross: widget.horizontal ? start.dy : start.dx,
      currentCross: widget.horizontal ? current.dy : current.dx,
      awayIsNegative: widget.awayIsNegative,
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = KitStyle.of(context).accent(context.shellTheme);
    final payload = 'status:${widget.id}';
    final target = DragTarget<String>(
      onWillAcceptWithDetails: (details) {
        final isStatus =
            details.data.startsWith('status:') && details.data != payload;
        final isCc = parseCcDragPayload(details.data) != null;
        final ok = isStatus || isCc;
        if (ok && !_hoverTarget) setState(() => _hoverTarget = true);
        return ok;
      },
      onLeave: (_) {
        if (_hoverTarget) setState(() => _hoverTarget = false);
      },
      onAcceptWithDetails: (details) {
        if (_hoverTarget) setState(() => _hoverTarget = false);
        final ccId = parseCcDragPayload(details.data);
        if (ccId != null) {
          widget.onAcceptCcTile(ccId, widget.id);
          return;
        }
        if (details.data.startsWith('status:')) {
          final fromId = details.data.substring('status:'.length);
          widget.onReorder(fromId, widget.id);
        }
      },
      builder: (context, _, _) {
        final decorated = _hoverTarget
            ? DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: accent, width: 1.5),
                ),
                child: widget.child,
              )
            : widget.child;
        if (!_canDrag) return decorated;
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (e) {
            _dragStartGlobal = e.position;
            _dragCurrentGlobal = e.position;
            _dragOffBar = false;
          },
          child: Draggable<String>(
            data: payload,
            onDragStarted: () {
              final box = context.findRenderObject() as RenderBox?;
              if (_dragStartGlobal == null && box != null && box.hasSize) {
                _dragStartGlobal = box.localToGlobal(box.size.center(Offset.zero));
              }
            },
            onDragUpdate: (details) {
              _dragCurrentGlobal = details.globalPosition;
              final off = _exceedsOffBar(_dragStartGlobal, _dragCurrentGlobal);
              if (off != _dragOffBar && mounted) {
                setState(() => _dragOffBar = off);
              }
            },
            onDragEnd: (details) {
              final shouldRemove =
                  !details.wasAccepted &&
                  _exceedsOffBar(_dragStartGlobal, _dragCurrentGlobal);
              _dragStartGlobal = null;
              _dragCurrentGlobal = null;
              if (_dragOffBar && mounted) {
                setState(() => _dragOffBar = false);
              }
              if (shouldRemove) {
                widget.onRemoveFromBar?.call();
              }
            },
            feedback: Opacity(
              opacity: 0.90,
              child: Material(
                type: MaterialType.transparency,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: (_dragOffBar
                                ? const Color(0xffff453a)
                                : accent)
                            .withValues(alpha: 0.24),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _dragOffBar
                              ? const Color(0xffff453a)
                              : accent,
                          width: 1.2,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        child: widget.child,
                      ),
                    ),
                    if (_dragOffBar)
                      Positioned(
                        right: -5,
                        top: -5,
                        child: Container(
                          width: 16,
                          height: 16,
                          decoration: const BoxDecoration(
                            color: Color(0xffff453a),
                            shape: BoxShape.circle,
                          ),
                          child: const BarGlyph(
                            BarIcons.xmark,
                            size: 9,
                            color: Color(0xffffffff),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            childWhenDragging: Opacity(opacity: 0.35, child: widget.child),
            child: MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: decorated,
            ),
          ),
        );
      },
    );
    return target;
  }
}

/// Registers a [BarStatusCluster] as a live drop target for Control Centre Edit
/// Mode tiles (`cc:<id>`) and renders a crisp insertion slot indicator while a
/// linkable tile hovers over the Menu Bar.
class BarStatusDropZone extends StatefulWidget {
  const BarStatusDropZone({
    required this.monitorId,
    this.surfaceId = 'primary',
    required this.horizontal,
    required this.cellGap,
    required this.visibleIds,
    required this.slotKeys,
    required this.children,
    required this.onDropCcTile,
    super.key,
  });

  final int? monitorId;
  final String surfaceId;
  final bool horizontal;
  final double cellGap;
  final List<String> visibleIds;
  final Map<String, GlobalKey> slotKeys;
  final List<Widget> children;
  final void Function(String tileId, int insertIndex, List<String> visibleIds)
  onDropCcTile;

  @override
  State<BarStatusDropZone> createState() => _BarStatusDropZoneState();
}

class _BarStatusDropZoneState extends State<BarStatusDropZone> {
  final GlobalKey _clusterKey = GlobalKey();

  void _syncRegistration() {
    final mid = widget.monitorId;
    if (mid == null) return;
    ccBarDragBridge.registerTarget(
      BarStatusDropTarget(
        monitorId: mid,
        surfaceId: widget.surfaceId,
        horizontal: widget.horizontal,
        clusterKey: _clusterKey,
        visibleIds: widget.visibleIds,
        slotKeys: widget.slotKeys,
        onDrop: widget.onDropCcTile,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _syncRegistration();
  }

  @override
  void didUpdateWidget(covariant BarStatusDropZone oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.monitorId != widget.monitorId ||
            oldWidget.surfaceId != widget.surfaceId) &&
        oldWidget.monitorId != null) {
      ccBarDragBridge.unregisterTarget(
        oldWidget.monitorId!,
        _clusterKey,
        surfaceId: oldWidget.surfaceId,
      );
    }
    _syncRegistration();
  }

  @override
  void dispose() {
    if (widget.monitorId != null) {
      ccBarDragBridge.unregisterTarget(
        widget.monitorId!,
        _clusterKey,
        surfaceId: widget.surfaceId,
      );
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ccBarDragBridge,
      builder: (context, _) {
        final hover = ccBarDragBridge.hover;
        final activeInsert =
            hover != null &&
                widget.monitorId != null &&
                hover.monitorId == widget.monitorId &&
                hover.surfaceId == widget.surfaceId
            ? hover.insertIndex.clamp(0, widget.children.length)
            : null;
        return KeyedSubtree(
          key: _clusterKey,
          child: Flex(
            direction: widget.horizontal ? Axis.horizontal : Axis.vertical,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (activeInsert == 0)
                BarStatusInsertIndicator(horizontal: widget.horizontal),
              for (var i = 0; i < widget.children.length; i++) ...<Widget>[
                if (i > 0) SizedBox.square(dimension: widget.cellGap),
                widget.children[i],
                if (activeInsert == i + 1)
                  BarStatusInsertIndicator(horizontal: widget.horizontal),
              ],
            ],
          ),
        );
      },
    );
  }
}
