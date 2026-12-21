import 'dart:math' as math;

import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart' show kitSceneRect;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show kitCrossSurfaceDragListenable;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_zones.dart';
import 'bar_surface_edit_ops.dart';

export 'bar_length_drag_handle.dart';

/// Tracks one rendered part slot inside a Bar zone for cross-surface drop
/// hit-testing and exact insertion slot resolution.
class BarSlotSpanRef {
  const BarSlotSpanRef({
    required this.partId,
    required this.zoneItemIndex,
    required this.key,
    required this.groupable,
  });

  final String partId;
  final int zoneItemIndex;
  final GlobalKey key;
  final bool groupable;
}

/// Registers a Bar zone (`start` = 0, `center` = 1, `end` = 2) on
/// [shellCrossSurfaceDragBus], accepting same-bar, cross-zone, cross-bar,
/// drawer, and Control Centre tile drops (including empty zones and center 40%
/// merge into [BarCapsuleGroupSpec]).
class BarZoneDropTarget extends ConsumerStatefulWidget {
  const BarZoneDropTarget({
    required this.surfaceId,
    required this.monitorId,
    required this.outputName,
    required this.zoneIndex,
    required this.horizontal,
    required this.bodyHeight,
    required this.rawZoneLength,
    required this.slotRefs,
    required this.ink,
    required this.child,
    super.key,
  });

  final String surfaceId;
  final int monitorId;
  final String outputName;
  final int zoneIndex;
  final bool horizontal;
  final double bodyHeight;
  final int rawZoneLength;
  final List<BarSlotSpanRef> slotRefs;
  final Color ink;
  final Widget child;

  @override
  ConsumerState<BarZoneDropTarget> createState() => _BarZoneDropTargetState();
}

class _BarZoneDropTargetState extends ConsumerState<BarZoneDropTarget> {
  final GlobalKey _zoneKey = GlobalKey();
  late final String _targetKey =
      'bar:${widget.surfaceId}:${barZoneNameFromIndex(widget.zoneIndex)}:${widget.monitorId}';
  List<BarSlotSpanRef> _lastValidRefs = const <BarSlotSpanRef>[];

  String get _zoneName => barZoneNameFromIndex(widget.zoneIndex);

  String? _incomingPartId(ShellDragPayload payload) => switch (payload.kind) {
    ShellDragPayloadKind.barPart => payload.id,
    ShellDragPayloadKind.dockWidget => payload.id,
    ShellDragPayloadKind.ccTile => barPartIdForCcTile(payload.id),
    ShellDragPayloadKind.launcherApp => BarPart.appShortcut(payload.id),
    _ => null,
  };

  bool _accepts(ShellDragPayload payload) {
    final partId = _incomingPartId(payload);
    if (partId == null || !BarPart.valid(partId)) return false;
    if (partId == BarPart.island && widget.zoneIndex != 1) return false;
    return true;
  }

  List<({BarSlotSpanRef ref, Rect rect})> _measureSpans() {
    final out = <({BarSlotSpanRef ref, Rect rect})>[];
    for (final slotRef in widget.slotRefs) {
      final r = kitSceneRect(slotRef.key);
      if (r != null && !r.isEmpty) {
        out.add((ref: slotRef, rect: r));
      }
    }
    return out;
  }

  ShellDropHover? _hitTest(ShellDragPoint pointer, ShellDragPayload payload) {
    final zoneRect = kitSceneRect(_zoneKey);
    if (zoneRect == null) return null;
    final pos = Offset(pointer.dx, pointer.dy);
    if (!zoneRect.inflate(16).contains(pos)) return null;

    final incomingId = _incomingPartId(payload);
    if (incomingId == null) return null;

    final measured = _measureSpans();
    _lastValidRefs = <BarSlotSpanRef>[for (final m in measured) m.ref];
    final spans = <({String id, double start, double end})>[
      for (final m in measured)
        (
          id: m.ref.partId,
          start: widget.horizontal ? m.rect.left : m.rect.top,
          end: widget.horizontal ? m.rect.right : m.rect.bottom,
        ),
    ];

    final pointerMain = widget.horizontal ? pointer.dx : pointer.dy;
    final canMergeIncoming = isBarPartGroupable(incomingId);
    final slot = computeCrossSurfaceBarDropSlot(
      pointerMain: pointerMain,
      itemSpans: spans,
      allowCenterMerge: canMergeIncoming,
    );

    var insertIdx = slot.insertIndex;
    var mergeId = slot.mergeTargetId;
    if (mergeId != null) {
      final matchedIdx = measured.indexWhere((m) => m.ref.partId == mergeId);
      final matched = matchedIdx >= 0 ? measured[matchedIdx] : null;
      final isSelfTarget =
          mergeId == incomingId ||
          (payload.sourceSurfaceId == widget.surfaceId &&
              payload.sourceZone == _zoneName &&
              payload.sourceIndex == matched?.ref.zoneItemIndex);
      if (matched == null || !matched.ref.groupable || isSelfTarget) {
        mergeId = null;
        if (matched != null) {
          final mid = widget.horizontal
              ? matched.rect.center.dx
              : matched.rect.center.dy;
          insertIdx = pointerMain < mid ? matchedIdx : matchedIdx + 1;
        }
      }
    }

    return ShellDropHover(
      targetSurfaceId: widget.surfaceId,
      targetZone: _zoneName,
      insertIndex: insertIdx,
      mergeTargetId: mergeId,
      monitorId: widget.monitorId,
      outputName: widget.outputName,
    );
  }

  void _onDrop(ShellDragPayload payload, ShellDropHover hover) {
    final incomingId = _incomingPartId(payload);
    if (incomingId == null) return;
    final isBarSource = payload.kind == ShellDragPayloadKind.barPart;
    final srcSurfaceId = isBarSource ? payload.sourceSurfaceId : 'palette';
    final srcZoneIdx = isBarSource ? barZoneIndexFromName(payload.sourceZone) : null;
    final srcIndex = isBarSource ? payload.sourceIndex : null;

    if (hover.mergeTargetId != null) {
      mergeBarPartOnSurface(
        ref,
        targetSurfaceId: widget.surfaceId,
        sourceId: incomingId,
        targetId: hover.mergeTargetId!,
        sourceSurfaceId: srcSurfaceId,
        sourceZoneIndex: srcZoneIdx,
        sourcePartIndex: srcIndex,
      );
      return;
    }

    final visualIdx = hover.insertIndex ?? 0;
    final int targetZoneInsert;
    if (_lastValidRefs.isEmpty || visualIdx <= 0) {
      targetZoneInsert = 0;
    } else if (visualIdx >= _lastValidRefs.length) {
      targetZoneInsert = widget.rawZoneLength;
    } else {
      targetZoneInsert = _lastValidRefs[visualIdx].zoneItemIndex;
    }

    moveOrInsertBarPart(
      ref,
      targetSurfaceId: widget.surfaceId,
      targetZoneIndex: widget.zoneIndex,
      targetInsertIndex: targetZoneInsert,
      partId: incomingId,
      sourceSurfaceId: srcSurfaceId,
      sourceZoneIndex: srcZoneIdx,
      sourcePartIndex: srcIndex,
    );
  }

  void _syncRegistration() {
    shellCrossSurfaceDragBus.registerTarget(
      _targetKey,
      ShellCrossSurfaceDropTarget(
        surfaceId: widget.surfaceId,
        zone: _zoneName,
        monitorId: widget.monitorId,
        outputName: widget.outputName,
        priority: 10,
        accepts: _accepts,
        hitTest: _hitTest,
        onDrop: _onDrop,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _syncRegistration();
  }

  @override
  void didUpdateWidget(covariant BarZoneDropTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.surfaceId != widget.surfaceId ||
        oldWidget.zoneIndex != widget.zoneIndex ||
        oldWidget.monitorId != widget.monitorId) {
      shellCrossSurfaceDragBus.unregisterTarget(
        'bar:${oldWidget.surfaceId}:${barZoneNameFromIndex(oldWidget.zoneIndex)}:${oldWidget.monitorId}',
      );
    }
    _syncRegistration();
  }

  @override
  void dispose() {
    shellCrossSurfaceDragBus.unregisterTarget(_targetKey);
    super.dispose();
  }

  double? _localInsertOffset(int visualIdx) {
    final zoneRo = _zoneKey.currentContext?.findRenderObject();
    if (zoneRo is! RenderBox || !zoneRo.hasSize) return null;
    final measured = _measureSpans();
    if (measured.isEmpty) {
      return widget.horizontal
          ? zoneRo.size.width * 0.5
          : zoneRo.size.height * 0.5;
    }
    final double globalCoord;
    if (visualIdx <= 0) {
      final first = measured.first.rect;
      globalCoord = (widget.horizontal ? first.left : first.top) - 2.0;
    } else if (visualIdx >= measured.length) {
      final last = measured.last.rect;
      globalCoord = (widget.horizontal ? last.right : last.bottom) + 2.0;
    } else {
      final a = measured[visualIdx - 1].rect;
      final b = measured[visualIdx].rect;
      globalCoord = widget.horizontal
          ? (a.right + b.left) * 0.5
          : (a.bottom + b.top) * 0.5;
    }
    final localPt = zoneRo.globalToLocal(
      widget.horizontal ? Offset(globalCoord, 0) : Offset(0, globalCoord),
    );
    return widget.horizontal ? localPt.dx : localPt.dy;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: kitCrossSurfaceDragListenable,
      builder: (context, _) {
        final hover = shellCrossSurfaceDragBus.hover;
        final isHoveredZone =
            hover != null &&
            !hover.isRemoveZone &&
            hover.targetSurfaceId == widget.surfaceId &&
            hover.targetZone == _zoneName &&
            hover.monitorId == widget.monitorId;
        final showIndicator =
            isHoveredZone &&
            hover.mergeTargetId == null &&
            hover.insertIndex != null;
        final offset = showIndicator
            ? _localInsertOffset(hover.insertIndex!)
            : null;
        final accent = KitStyle.of(context).accent(context.shellTheme);
        final zh = kitIsChinese(context);
        final payload = shellCrossSurfaceDragBus.activePayload;
        final showEmptyDropCue =
            widget.rawZoneLength == 0 &&
            (kitDesktopEditMode.value || (payload != null && _accepts(payload)));

        Widget content = widget.child;
        if (showEmptyDropCue) {
          final zoneTitle = switch (widget.zoneIndex) {
            0 => zh ? '+ 左侧' : '+ Left',
            1 => zh ? '+ 居中' : '+ Center',
            _ => zh ? '+ 右侧' : '+ Right',
          };
          final cueAlign = widget.horizontal
              ? switch (widget.zoneIndex) {
                  0 => Alignment.centerLeft,
                  1 => Alignment.center,
                  _ => Alignment.centerRight,
                }
              : switch (widget.zoneIndex) {
                  0 => Alignment.topCenter,
                  1 => Alignment.center,
                  _ => Alignment.bottomCenter,
                };
          content = Align(
            alignment: cueAlign,
            child: Container(
              alignment: Alignment.center,
              constraints: BoxConstraints(
                minWidth: widget.horizontal ? 56 : widget.bodyHeight - 4,
                minHeight: widget.horizontal ? math.max(20, widget.bodyHeight - 6) : 34,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: isHoveredZone
                    ? accent.withValues(alpha: 0.24)
                    : widget.ink.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isHoveredZone
                      ? accent
                      : widget.ink.withValues(alpha: 0.26),
                  width: isHoveredZone ? 1.4 : 0.9,
                ),
              ),
              child: Text(
                zoneTitle,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: isHoveredZone ? accent : widget.ink.withValues(alpha: 0.72),
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          );
        }

        return KeyedSubtree(
          key: _zoneKey,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: <Widget>[
              content,
              if (offset != null)
                Positioned(
                  left: widget.horizontal
                      ? (offset - 1.5).clamp(0.0, double.infinity)
                      : 2,
                  right: widget.horizontal ? null : 2,
                  top: widget.horizontal
                      ? 2
                      : (offset - 1.5).clamp(0.0, double.infinity),
                  bottom: widget.horizontal ? 2 : null,
                  width: widget.horizontal ? 3.0 : null,
                  height: widget.horizontal ? null : 3.0,
                  child: IgnorePointer(
                    child: Container(
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(2),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: accent.withValues(alpha: 0.65),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Interactive wrapper around every Bar zone item during [kitDesktopEditMode].
///
/// Outside Edit Mode, acts as a zero-overhead keyed pass-through so normal
/// `Cmd/Alt + Drag` status icon quick-drag remains untouched.
class BarLiveEditSlot extends ConsumerStatefulWidget {
  const BarLiveEditSlot({
    required this.partId,
    required this.surfaceId,
    required this.monitorId,
    required this.side,
    required this.bodyHeight,
    required this.horizontal,
    required this.ink,
    required this.zoneIndex,
    required this.itemIndex,
    required this.slotKey,
    required this.child,
    this.capsuleGroup,
    this.barStripKey,
    super.key,
  });

  final String partId;
  final String surfaceId;
  final int monitorId;
  final PanelEdge side;
  final double bodyHeight;
  final bool horizontal;
  final Color ink;
  final int zoneIndex;
  final int itemIndex;
  final GlobalKey slotKey;
  final BarCapsuleGroupSpec? capsuleGroup;
  final GlobalKey? barStripKey;
  final Widget child;

  @override
  ConsumerState<BarLiveEditSlot> createState() => _BarLiveEditSlotState();
}

class _BarLiveEditSlotState extends ConsumerState<BarLiveEditSlot> {
  static const double _dragOffThreshold = 44.0;
  bool _hovered = false;
  Rect? _dragOriginRect;

  void _openConfigPopover() {
    kitDesktopEditSelected.value = 'bar';
  }

  void _startDrag(Offset globalPosition) {
    final zh = kitIsChinese(context);
    _dragOriginRect =
        (widget.barStripKey != null ? kitSceneRect(widget.barStripKey!) : null) ??
        kitSceneRect(widget.slotKey);
    final slotRect = kitSceneRect(widget.slotKey);
    final grab = slotRect != null ? (globalPosition - slotRect.topLeft) : null;
    shellCrossSurfaceDragBus.beginDrag(
      ShellDragPayload(
        kind: ShellDragPayloadKind.barPart,
        id: widget.partId,
        sourceSurfaceId: widget.surfaceId,
        sourceZone: barZoneNameFromIndex(widget.zoneIndex),
        sourceIndex: widget.itemIndex,
        label: barPartDisplayLabel(widget.partId, chinese: zh),
        extra: <String, Object?>{
          if (grab != null) 'grabOffsetDx': grab.dx,
          if (grab != null) 'grabOffsetDy': grab.dy,
          if (slotRect != null) 'sourceWidth': slotRect.width,
          if (slotRect != null) 'sourceHeight': slotRect.height,
        },
      ),
      ShellDragPoint(globalPosition.dx, globalPosition.dy),
    );
  }

  void _updateDrag(Offset globalPosition) {
    shellCrossSurfaceDragBus.updatePointer(
      ShellDragPoint(globalPosition.dx, globalPosition.dy),
    );
    final hover = shellCrossSurfaceDragBus.hover;
    final origin = _dragOriginRect;
    if (hover == null && origin != null) {
      final crossDist = widget.horizontal
          ? (globalPosition.dy < origin.top
                ? origin.top - globalPosition.dy
                : (globalPosition.dy > origin.bottom
                      ? globalPosition.dy - origin.bottom
                      : 0.0))
          : (globalPosition.dx < origin.left
                ? origin.left - globalPosition.dx
                : (globalPosition.dx > origin.right
                      ? globalPosition.dx - origin.right
                      : 0.0));
      if (crossDist > _dragOffThreshold) {
        shellCrossSurfaceDragBus.markRemoveZone(
          sourceSurfaceId: widget.surfaceId,
          sourceZone: barZoneNameFromIndex(widget.zoneIndex),
          monitorId: widget.monitorId,
        );
      }
    }
  }

  void _endDrag() {
    _dragOriginRect = null;
    final hover = shellCrossSurfaceDragBus.hover;
    if (hover != null && hover.isRemoveZone) {
      shellCrossSurfaceDragBus.cancelDrag();
      removeBarPartAt(
        ref,
        widget.surfaceId,
        zoneIndex: widget.zoneIndex,
        itemIndex: widget.itemIndex,
        partId: widget.partId,
      );
      return;
    }
    shellCrossSurfaceDragBus.endDrag(commit: true);
  }

  Widget _buildEditChild(Color accent, bool zh) {
    if (widget.partId == BarPart.spacer) {
      return Container(
        height: widget.horizontal ? math.max(20, widget.bodyHeight - 6) : 26,
        constraints: BoxConstraints(
          minWidth: widget.horizontal ? 32 : math.max(20, widget.bodyHeight - 6),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.swap_horiz_rounded, size: 12, color: accent),
            const SizedBox(width: 3),
            Text(
              zh ? '弹性' : 'Flex',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: widget.ink.withValues(alpha: 0.85),
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      );
    }
    if (widget.partId == BarPart.fixedSpacer) {
      return ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: widget.horizontal ? 24 : math.max(18, widget.bodyHeight - 6),
          minHeight: widget.horizontal ? math.max(18, widget.bodyHeight - 6) : 24,
        ),
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            IgnorePointer(child: widget.child),
            Icon(Icons.space_bar_rounded, size: 11, color: accent),
          ],
        ),
      );
    }
    if (widget.partId == BarPart.separator || widget.partId == BarPart.gap) {
      return ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: widget.horizontal ? 18 : math.max(18, widget.bodyHeight - 6),
          minHeight: widget.horizontal ? math.max(18, widget.bodyHeight - 6) : 18,
        ),
        child: Center(child: IgnorePointer(child: widget.child)),
      );
    }
    if (widget.partId == BarPart.status) {
      // Keep BarStatusCluster children interactive so individual status items
      // still drag cleanly while the cluster handle drags/configures the whole group.
      final handle = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _openConfigPopover,
        onPanStart: (d) => _startDrag(d.globalPosition),
        onPanUpdate: (d) => _updateDrag(d.globalPosition),
        onPanEnd: (_) => _endDrag(),
        onPanCancel: () {
          _dragOriginRect = null;
          shellCrossSurfaceDragBus.cancelDrag();
        },
        child: MouseRegion(
          cursor: SystemMouseCursors.grab,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
            margin: widget.horizontal
                ? const EdgeInsets.only(right: 3)
                : const EdgeInsets.only(bottom: 3),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Icon(Icons.drag_indicator_rounded, size: 11, color: widget.ink),
          ),
        ),
      );
      return Flex(
        direction: widget.horizontal ? Axis.horizontal : Axis.vertical,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[handle, widget.child],
      );
    }
    return IgnorePointer(child: widget.child);
  }

  @override
  Widget build(BuildContext context) {
    if (!kitDesktopEditMode.value) {
      return KeyedSubtree(key: widget.slotKey, child: widget.child);
    }

    final zh = kitIsChinese(context);
    final accent = KitStyle.of(context).accent(context.shellTheme);
    final editContent = _buildEditChild(accent, zh);

    return ListenableBuilder(
      listenable: kitCrossSurfaceDragListenable,
      builder: (context, child) {
        final payload = shellCrossSurfaceDragBus.activePayload;
        final hover = shellCrossSurfaceDragBus.hover;
        final isBeingDragged =
            payload != null &&
            payload.kind == ShellDragPayloadKind.barPart &&
            payload.id == widget.partId &&
            payload.sourceSurfaceId == widget.surfaceId &&
            payload.sourceZone == barZoneNameFromIndex(widget.zoneIndex) &&
            payload.sourceIndex == widget.itemIndex;
        final isMergeTarget =
            hover != null &&
            !hover.isRemoveZone &&
            hover.targetSurfaceId == widget.surfaceId &&
            hover.targetZone == barZoneNameFromIndex(widget.zoneIndex) &&
            hover.mergeTargetId == widget.partId;

        final borderColor = isMergeTarget
            ? accent
            : _hovered
            ? accent.withValues(alpha: 0.85)
            : widget.ink.withValues(alpha: 0.26);

        final decorated = AnimatedOpacity(
          duration: const Duration(milliseconds: 110),
          opacity: isBeingDragged ? 0.35 : 1.0,
          child: Container(
            key: widget.slotKey,
            decoration: BoxDecoration(
              color: isMergeTarget
                  ? accent.withValues(alpha: 0.24)
                  : _hovered
                  ? accent.withValues(alpha: 0.12)
                  : widget.ink.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color: borderColor,
                width: isMergeTarget ? 1.6 : (_hovered ? 1.2 : 0.8),
              ),
            ),
            child: child,
          ),
        );

        if (widget.partId == BarPart.status) {
          return MouseRegion(
            onEnter: (_) {
              if (mounted) setState(() => _hovered = true);
            },
            onExit: (_) {
              if (mounted) setState(() => _hovered = false);
            },
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onSecondaryTapUp: (_) => _openConfigPopover(),
              child: decorated,
            ),
          );
        }

        return MouseRegion(
          cursor: SystemMouseCursors.grab,
          onEnter: (_) {
            if (mounted) setState(() => _hovered = true);
          },
          onExit: (_) {
            if (mounted) setState(() => _hovered = false);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _openConfigPopover,
            onSecondaryTapUp: (_) => _openConfigPopover(),
            onPanStart: (d) => _startDrag(d.globalPosition),
            onPanUpdate: (d) => _updateDrag(d.globalPosition),
            onPanEnd: (_) => _endDrag(),
            onPanCancel: () {
              _dragOriginRect = null;
              shellCrossSurfaceDragBus.cancelDrag();
            },
            child: decorated,
          ),
        );
      },
      child: editContent,
    );
  }
}
