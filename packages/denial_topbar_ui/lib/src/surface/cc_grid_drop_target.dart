import 'dart:math' as math;

import 'package:denial_design/kit_layer.dart' show kitSceneRect;
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/tile_pack.dart' show TileSize;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show KitModPanelScope, kitCrossSurfaceDragListenable;
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellCrossSurfaceDropTarget,
        ShellDragPayload,
        ShellDragPayloadKind,
        ShellDragPoint,
        ShellDropHover,
        shellCrossSurfaceDragBus;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart' show BarSettings;
import 'bar_surface_edit_ops.dart' show ccTileIdForBarPart;
import 'cc_layout_store.dart';

/// Registers a [ShellCrossSurfaceDropTarget] around the open Control Center
/// controls grid so dragging a compatible part from any Bar (`Bar -> CC`)
/// appends the matching tile directly into the active [ActiveCcLayoutConfig].
class CcGridDropTarget extends ConsumerStatefulWidget {
  const CcGridDropTarget({
    required this.layoutConfig,
    required this.child,
    super.key,
  });

  final ActiveCcLayoutConfig layoutConfig;
  final Widget child;

  @override
  ConsumerState<CcGridDropTarget> createState() => _CcGridDropTargetState();
}

class _CcGridDropTargetState extends ConsumerState<CcGridDropTarget> {
  final GlobalKey _gridKey = GlobalKey();
  late final String _targetKey = 'cc:controls:${identityHashCode(this)}';

  String _surfaceId = 'cc.panel';
  String _outputName = '';

  String? _resolveTileId(ShellDragPayload payload) {
    if (payload.kind == ShellDragPayloadKind.ccTile &&
        payload.sourceSurfaceId == 'control_gallery' &&
        payload.id.trim().isNotEmpty) {
      return payload.id.trim();
    }
    if (payload.kind == ShellDragPayloadKind.barPart) {
      return ccTileIdForBarPart(payload.id);
    }
    return null;
  }

  int _resolveInsertIndex(Rect rect, Offset pointer, int count) {
    if (count <= 0 || rect.width <= 1 || rect.height <= 1) return 0;
    final nx = ((pointer.dx - rect.left) / rect.width).clamp(0.0, 0.999);
    final ny = ((pointer.dy - rect.top) / rect.height).clamp(0.0, 0.999);
    const cols = 4;
    final rows = math.max(1, (count / cols).ceil());
    final col = (nx * cols).floor().clamp(0, cols - 1);
    final row = (ny * rows).floor().clamp(0, rows);
    return (row * cols + col).clamp(0, count);
  }

  void _syncRegistration() {
    shellCrossSurfaceDragBus.registerTarget(
      _targetKey,
      ShellCrossSurfaceDropTarget(
        surfaceId: _surfaceId,
        zone: 'controls',
        outputName: _outputName,
        priority: 12,
        accepts: (payload) => _resolveTileId(payload) != null,
        hitTest: (ShellDragPoint pointer, ShellDragPayload payload) {
          final rect = kitSceneRect(_gridKey);
          if (rect == null) return null;
          final pt = Offset(pointer.dx, pointer.dy);
          if (!rect.inflate(16).contains(pt)) {
            return null;
          }
          final settings =
              ref.read(barSettingsProvider).value ?? BarSettings.defaults;
          final existing = readCcControls(settings, widget.layoutConfig);
          final insertIndex = _resolveInsertIndex(rect, pt, existing.length);
          return ShellDropHover(
            targetSurfaceId: _surfaceId,
            targetZone: 'controls',
            insertIndex: insertIndex,
            outputName: _outputName,
          );
        },
        onDrop: (ShellDragPayload payload, ShellDropHover hover) {
          final tileId = _resolveTileId(payload);
          if (tileId == null) return;
          final extraW = payload.extra['w'];
          final extraH = payload.extra['h'];
          final droppedSize = (extraW is int && extraH is int && extraW > 0 && extraH > 0)
              ? TileSize(extraW, extraH)
              : null;
          ref.read(barSettingsProvider.notifier).save((cur) {
            final existing = List<String>.of(
              readCcControls(cur, widget.layoutConfig),
            );
            final oldIdx = existing.indexOf(tileId);
            if (oldIdx >= 0) {
              existing.removeAt(oldIdx);
            }
            final targetIdx = (hover.insertIndex ?? existing.length).clamp(
              0,
              existing.length,
            );
            existing.insert(targetIdx, tileId);
            var next = writeCcControls(cur, widget.layoutConfig, existing);
            if (droppedSize != null) {
              next = writeCcTileSize(
                next,
                widget.layoutConfig,
                tileId,
                droppedSize,
              );
            }
            return next;
          });
        },
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _syncRegistration();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = KitModPanelScope.of(context);
    final nextSid = scope.surfaceId ?? 'cc.panel';
    final nextOut = scope.output?.name ?? '';
    if (nextSid != _surfaceId || nextOut != _outputName) {
      _surfaceId = nextSid;
      _outputName = nextOut;
      _syncRegistration();
    }
  }

  @override
  void dispose() {
    shellCrossSurfaceDragBus.unregisterTarget(_targetKey);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = KitStyle.of(context).accent(context.shellTheme);
    return KeyedSubtree(
      key: _gridKey,
      child: ListenableBuilder(
        listenable: kitCrossSurfaceDragListenable,
        builder: (context, child) {
          final hover = shellCrossSurfaceDragBus.hover;
          final hovered =
              hover != null &&
              hover.targetSurfaceId == _surfaceId &&
              hover.targetZone == 'controls';
          if (!hovered) return child!;
          return DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: accent, width: 1.8),
              color: accent.withValues(alpha: 0.08),
            ),
            child: child,
          );
        },
        child: widget.child,
      ),
    );
  }
}
