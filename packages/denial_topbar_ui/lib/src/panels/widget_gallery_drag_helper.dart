import 'package:denial_design/kit_layer.dart' show kitSceneRect;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show kitCrossSurfaceDragListenable;
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellCrossSurfaceDropTarget,
        ShellDragPayload,
        ShellDragPayloadKind,
        ShellDragPoint,
        ShellDropHover,
        shellCrossSurfaceDragBus;
import 'package:denial_module_engine/kit_widgets.dart' show KitWidgetSpec;
import 'package:flutter/widgets.dart';

import '../surface/shell_desktop_widgets_store.dart'
    show removeUserDesktopWidget;
import '../surface/shell_drag_handle.dart'
    show ShellDragHandle, ShellDragYieldScope;

/// Registers the [WidgetGallery] pane as a drop target accepting desktop
/// widgets (`Desktop -> Widget Gallery`) to remove them cleanly from the canvas.
class WidgetGalleryDropZone extends StatefulWidget {
  const WidgetGalleryDropZone({required this.child, super.key});

  final Widget child;

  @override
  State<WidgetGalleryDropZone> createState() => _WidgetGalleryDropZoneState();
}

class _WidgetGalleryDropZoneState extends State<WidgetGalleryDropZone> {
  final GlobalKey _galleryKey = GlobalKey();
  late final String _targetKey = 'widget_gallery:drop:${identityHashCode(this)}';

  @override
  void initState() {
    super.initState();
    shellCrossSurfaceDragBus.registerTarget(
      _targetKey,
      ShellCrossSurfaceDropTarget(
        surfaceId: 'widget_gallery',
        zone: 'gallery',
        priority: 11,
        accepts: (payload) =>
            payload.kind == ShellDragPayloadKind.desktopWidget &&
            payload.sourceSurfaceId.startsWith('user.desktop.'),
        hitTest: (ShellDragPoint pt, ShellDragPayload payload) {
          final rect = kitSceneRect(_galleryKey);
          if (rect == null || !rect.contains(Offset(pt.dx, pt.dy))) {
            return null;
          }
          return const ShellDropHover(
            targetSurfaceId: 'widget_gallery',
            targetZone: 'gallery',
          );
        },
        onDrop: (ShellDragPayload payload, ShellDropHover _) {
          final sid = payload.sourceSurfaceId;
          if (sid.startsWith('user.desktop.')) {
            removeUserDesktopWidget(sid);
          }
        },
      ),
    );
  }

  @override
  void dispose() {
    shellCrossSurfaceDragBus.unregisterTarget(_targetKey);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = KitStyle.of(context).accent(context.shellTheme);
    return ShellDragYieldScope(
      surfaceId: 'widget_gallery',
      yieldOpacity: 0.08,
      child: KeyedSubtree(
        key: _galleryKey,
        child: ListenableBuilder(
        listenable: kitCrossSurfaceDragListenable,
        builder: (context, child) {
          final hover = shellCrossSurfaceDragBus.hover;
          final active =
              hover != null &&
              hover.targetSurfaceId == 'widget_gallery' &&
              hover.targetZone == 'gallery';
          if (!active) return child!;
          return DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xffff453a), width: 2.0),
              color: accent.withValues(alpha: 0.06),
            ),
            child: child,
          );
        },
        child: widget.child,
      ),
      ),
    );
  }
}

/// Wraps a [WidgetGallery] entry card so users can drag widgets straight onto
/// the desktop canvas (`Widget Gallery -> Desktop`).
class WidgetGalleryDragSource extends StatelessWidget {
  const WidgetGalleryDragSource({
    required this.spec,
    required this.label,
    required this.child,
    super.key,
  });

  final KitWidgetSpec spec;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => ShellDragHandle(
    payloadBuilder: () => ShellDragPayload(
      kind: ShellDragPayloadKind.desktopWidget,
      id: spec.id,
      sourceSurfaceId: 'widget_gallery',
      label: label,
      iconName: spec.iconName,
      extra: <String, Object?>{
        'widgetCols': spec.defaultSize.w,
        'widgetRows': spec.defaultSize.h,
      },
    ),
    child: child,
  );
}
