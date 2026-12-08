import 'package:denial_design/kit_layer.dart' show kitSceneRect;
import 'package:denial_design/kit_style.dart';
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

  void _syncRegistration() {
    shellCrossSurfaceDragBus.registerTarget(
      _targetKey,
      ShellCrossSurfaceDropTarget(
        surfaceId: _surfaceId,
        zone: 'controls',
        outputName: _outputName,
        priority: 12,
        accepts: (payload) =>
            payload.kind == ShellDragPayloadKind.barPart &&
            ccTileIdForBarPart(payload.id) != null,
        hitTest: (ShellDragPoint pointer, ShellDragPayload payload) {
          final rect = kitSceneRect(_gridKey);
          if (rect == null) return null;
          if (!rect.inflate(14).contains(Offset(pointer.dx, pointer.dy))) {
            return null;
          }
          return ShellDropHover(
            targetSurfaceId: _surfaceId,
            targetZone: 'controls',
            outputName: _outputName,
          );
        },
        onDrop: (ShellDragPayload payload, ShellDropHover _) {
          final tileId = ccTileIdForBarPart(payload.id);
          if (tileId == null) return;
          ref.read(barSettingsProvider.notifier).save((cur) {
            final existing = readCcControls(cur, widget.layoutConfig);
            if (existing.contains(tileId)) return cur;
            return writeCcControls(
              cur,
              widget.layoutConfig,
              <String>[...existing, tileId],
            );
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
