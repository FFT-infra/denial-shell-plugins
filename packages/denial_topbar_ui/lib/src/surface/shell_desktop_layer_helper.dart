import 'dart:math' as math;

import 'package:denial_design/desktop_snap_engine.dart';
import 'package:denial_design/kit_desktop_widgets.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/surfaces.dart' show ShellSurfaceEnvironment;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show
        KitModPanelCallbacks,
        KitModPanelScope,
        KitModRenderer,
        ShellSurfaceHostScope;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_widgets.dart' show kitWidgetRegistry;
import 'package:flutter/widgets.dart';

import 'bar_chrome_shell.dart';
import 'desktop_visibility_gate.dart';
import 'shell_desktop_edit_wrapper.dart';
import 'shell_desktop_widgets_store.dart';

PanelEdge desktopSurfacePanelEdge(ShellSurfaceEdge edge) => switch (edge) {
  ShellSurfaceEdge.top => PanelEdge.top,
  ShellSurfaceEdge.bottom => PanelEdge.bottom,
  ShellSurfaceEdge.left => PanelEdge.left,
  ShellSurfaceEdge.right => PanelEdge.right,
};

/// Resolves the output-local bounding rect of one desktop-layer widget surface
/// so sibling layers (such as Desktop File Icons) avoid overlapping live
/// widgets even when desktop edit mode has never been entered.
DesktopRect resolveDesktopLayerSurfaceBounds({
  required ShellSurfaceSpec surface,
  required ShellSurfaceEnvironment env,
  required ShellRect workArea,
  double scale = 1.0,
}) {
  final safeScale = scale > 0.01 ? scale : 1.0;
  final outRect = env.output.logicalRect;
  final outShell = ShellRect(
    left: 0,
    top: 0,
    width: math.max(1.0, outRect.width / safeScale),
    height: math.max(1.0, outRect.height / safeScale),
  );
  final base = surface.placement.coordSpace == ShellCoordSpace.workArea
      ? ShellRect(
          left: (workArea.left - outRect.left) / safeScale,
          top: (workArea.top - outRect.top) / safeScale,
          width: workArea.width / safeScale,
          height: workArea.height / safeScale,
        )
      : outShell;
  final geo = readDesktopSurfaceGeo(env.output.name, surface.id);
  final cw = geo?.width ?? surface.placement.width ?? 280.0;
  final explicitHeight = geo?.height ?? surface.placement.height;
  final estimateHeight = explicitHeight ?? 140.0;
  final effectivePlacement = geo == null
      ? surface.placement
      : ShellSurfacePlacementSpec.relative(
          xNorm: geo.xNorm ?? surface.placement.xNorm,
          yNorm: geo.yNorm ?? surface.placement.yNorm,
          pivotX: surface.placement.pivotX,
          pivotY: surface.placement.pivotY,
          width: cw,
          height: explicitHeight,
          coordSpace: surface.placement.coordSpace,
          insets: surface.placement.insets,
        );
  final rect = effectivePlacement.resolveRelativeRect(
    base: base,
    contentWidth: cw,
    contentHeight: estimateHeight,
  );
  return DesktopRect(
    left: rect.left,
    top: rect.top,
    width: rect.width,
    height: explicitHeight ?? estimateHeight,
  );
}

/// Builds one `desktopLayer` widget with multi-display geo, rotation, Z-order,
/// edit-mode chrome, and 120/144Hz [DesktopVisibilityGate].
Widget buildDesktopLayerSurface({
  required ShellSurfaceSpec surface,
  required ShellSurfaceEnvironment env,
  required ShellServices services,
  required ShellRect workArea,
  required bool occluded,
  required bool lowBatteryDowngrade,
  required Map<String, DesktopRect> outputWidgetBounds,
  required List<({String name, Rect logicalRect})> allOutputs,
  required VoidCallback onEditChanged,
  List<KitModDataSource> manifestDataSources = const <KitModDataSource>[],
  double scale = 1.0,
}) {
  final safeScale = scale > 0.01 ? scale : 1.0;
  final outRect = env.output.logicalRect;
  final outShell = ShellRect(
    left: 0,
    top: 0,
    width: math.max(1.0, outRect.width / safeScale),
    height: math.max(1.0, outRect.height / safeScale),
  );
  final base = surface.placement.coordSpace == ShellCoordSpace.workArea
      ? ShellRect(
          left: (workArea.left - outRect.left) / safeScale,
          top: (workArea.top - outRect.top) / safeScale,
          width: workArea.width / safeScale,
          height: workArea.height / safeScale,
        )
      : outShell;
  final geo = readDesktopSurfaceGeo(env.output.name, surface.id);
  final cw = geo?.width ?? surface.placement.width ?? 280.0;
  final explicitHeight = geo?.height ?? surface.placement.height;
  final estimateHeight = explicitHeight ?? 140.0;
  final effectivePlacement = geo == null
      ? surface.placement
      : ShellSurfacePlacementSpec.relative(
          xNorm: geo.xNorm ?? surface.placement.xNorm,
          yNorm: geo.yNorm ?? surface.placement.yNorm,
          pivotX: surface.placement.pivotX,
          pivotY: surface.placement.pivotY,
          width: cw,
          height: explicitHeight,
          coordSpace: surface.placement.coordSpace,
          insets: surface.placement.insets,
        );
  final rect = effectivePlacement.resolveRelativeRect(
    base: base,
    contentWidth: cw,
    contentHeight: estimateHeight,
  );
  final editing = kitDesktopEditMode.value;
  final isUserDesktopWidget = surface.id.startsWith('user.desktop.');
  final itemId = isUserDesktopWidget
      ? (surface.config['desktopWidgetId']?.toString() ??
            normalizeDesktopWidgetId(surface.id))
      : null;
  final item = itemId != null
      ? userDesktopWidgets.value.where((w) => w.id == itemId).firstOrNull
      : null;
  final rotDeg =
      item?.normalizedRotationDeg ??
      geo?.rotationDeg ??
      (surface.config['rotationDeg'] as num?)?.toDouble() ??
      0.0;
  final sizePreset =
      item?.normalizedSizePreset ??
      surface.config['sizePreset']?.toString() ??
      'M';

  Widget card = DesktopVisibilityGate(
    occluded: occluded,
    lowBatteryDowngrade: lowBatteryDowngrade,
    child: ShellSurfaceHostScope(
      surface: surface,
      environment: env,
      services: services,
      edgeOffset: 0,
      workArea: workArea,
      child: KitModPanelScope(
        callbacks: KitModPanelCallbacks(
          surfaceId: surface.id,
          output: env.output,
        ),
        child: BarChromeShell(
          surface: surface,
          outputName: env.output.name,
          edge: desktopSurfacePanelEdge(surface.placement.edge),
          thickness: estimateHeight,
          child: KitModRenderer(
            key: ValueKey<String>('${env.output.name}:${surface.id}'),
            spec: surface.toModSpec(manifestDataSources: manifestDataSources),
            host: KitModHost.widget,
            interactive: !surface.lifecycle.clickThrough && !editing,
          ),
        ),
      ),
    ),
  );

  if (editing) {
    return ShellDesktopEditWrapper(
      surfaceId: surface.id,
      outputName: env.output.name,
      baseRect: Rect.fromLTWH(base.left, base.top, base.width, base.height),
      initialRect: Rect.fromLTWH(rect.left, rect.top, rect.width, rect.height),
      pivotX: effectivePlacement.pivotX,
      pivotY: effectivePlacement.pivotY,
      autoHeight: explicitHeight == null,
      widgetItemId: itemId,
      rotationDeg: rotDeg,
      sizePreset: sizePreset,
      outputWidgetBounds: outputWidgetBounds,
      outputScreenRect: outRect,
      allOutputs: allOutputs,
      onRemove: isUserDesktopWidget
          ? () => removeUserDesktopWidget(surface.id)
          : null,
      onChanged: onEditChanged,
      child: IgnorePointer(child: card),
    );
  }

  if (rotDeg.abs() > 0.05) {
    card = Transform.rotate(
      angle: rotDeg * math.pi / 180.0,
      child: card,
    );
  }
  if (surface.lifecycle.clickThrough) {
    card = IgnorePointer(child: card);
  } else {
    // Hosted inside ShellInputBelowWindows on ShellSurfaceLayerSpec.desktop, so
    // Denial 0.7.5 natively routes pointer hits to any app window above this
    // widget while keeping partially exposed regions interactive.
    card = ShellInputRegion(
      debugLabel: 'denial_shell.desktop.${surface.id}',
      active: !occluded,
      child: card,
    );
  }
  return Positioned(
    left: rect.left,
    top: rect.top,
    width: rect.width,
    height: explicitHeight != null ? rect.height : null,
    child: card,
  );
}

/// Registers an output-level [ShellCrossSurfaceDropTarget] for
/// [ShellDragPayloadKind.desktopWidget] drags from the widget picker.
class ShellDesktopDropZone extends StatefulWidget {
  const ShellDesktopDropZone({
    required this.outputName,
    required this.monitorId,
    required this.outputRect,
    super.key,
  });

  final String outputName;
  final int monitorId;
  final Rect outputRect;

  @override
  State<ShellDesktopDropZone> createState() => _ShellDesktopDropZoneState();
}

class _ShellDesktopDropZoneState extends State<ShellDesktopDropZone> {
  ShellDragPoint? _lastGlobalPoint;

  String get _targetSurfaceId => 'desktop.${widget.outputName}';
  String get _targetKey => '$_targetSurfaceId:canvas';

  @override
  void initState() {
    super.initState();
    shellCrossSurfaceDragBus.addListener(_onBusChanged);
    _registerTarget();
  }

  @override
  void didUpdateWidget(ShellDesktopDropZone oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.outputName != widget.outputName ||
        oldWidget.monitorId != widget.monitorId ||
        oldWidget.outputRect != widget.outputRect) {
      shellCrossSurfaceDragBus.unregisterTarget(
        'desktop.${oldWidget.outputName}:canvas',
      );
      _registerTarget();
    }
  }

  @override
  void dispose() {
    shellCrossSurfaceDragBus.removeListener(_onBusChanged);
    shellCrossSurfaceDragBus.unregisterTarget(_targetKey);
    super.dispose();
  }

  void _onBusChanged() {
    if (mounted) setState(() {});
  }

  void _registerTarget() {
    shellCrossSurfaceDragBus.registerTarget(
      _targetKey,
      ShellCrossSurfaceDropTarget(
        surfaceId: _targetSurfaceId,
        zone: 'canvas',
        outputName: widget.outputName,
        monitorId: widget.monitorId,
        priority: 0,
        accepts: (payload) => payload.kind == ShellDragPayloadKind.desktopWidget,
        hitTest: (pt, payload) {
          if (!widget.outputRect.contains(Offset(pt.dx, pt.dy))) return null;
          _lastGlobalPoint = pt;
          return ShellDropHover(
            targetSurfaceId: _targetSurfaceId,
            targetZone: 'canvas',
            outputName: widget.outputName,
            monitorId: widget.monitorId,
          );
        },
        onDrop: _handleDrop,
      ),
    );
  }

  Size _footprintSizeFor(ShellDragPayload payload) {
    final span = payload.widgetGridSpan;
    if (span != null) {
      if (span.cols >= 2 && span.rows >= 2) return const Size(344, 344);
      if (span.cols > span.rows) return const Size(344, 164);
      if (span.rows > span.cols) return const Size(164, 344);
      return const Size(164, 164);
    }
    return const Size(344, 164);
  }

  Rect _resolvedFootprintRect(ShellDragPayload payload, ShellDragPoint pt) {
    final size = _footprintSizeFor(payload);
    final outW = math.max(1.0, widget.outputRect.width);
    final outH = math.max(1.0, widget.outputRect.height);
    final rawLeft = pt.dx - widget.outputRect.left - size.width * 0.5;
    final rawTop = pt.dy - widget.outputRect.top - size.height * 0.5;
    // Snap softly to a 16px layout grid matching desktop widget placement.
    final snappedLeft = (rawLeft / 16.0).round() * 16.0;
    final snappedTop = (rawTop / 16.0).round() * 16.0;
    final left = snappedLeft
        .clamp(16.0, math.max(16.0, outW - size.width - 16.0))
        .toDouble();
    final top = snappedTop
        .clamp(40.0, math.max(40.0, outH - size.height - 24.0))
        .toDouble();
    return Rect.fromLTWH(left, top, size.width, size.height);
  }

  void _handleDrop(ShellDragPayload payload, ShellDropHover hover) {
    final pt = _lastGlobalPoint;
    _lastGlobalPoint = null;
    final outW = math.max(1.0, widget.outputRect.width);
    final outH = math.max(1.0, widget.outputRect.height);
    final rect = pt != null ? _resolvedFootprintRect(payload, pt) : null;
    final xNorm = rect != null
        ? (rect.left / outW).clamp(0.01, 0.88).toDouble()
        : null;
    final yNorm = rect != null
        ? (rect.top / outH).clamp(0.02, 0.88).toDouble()
        : null;
    final rawKind = payload.extra['kind']?.toString();
    final kind = rawKind != null ? KitDesktopWidgetKind.tryParse(rawKind) : null;
    if (kind != null && rawKind == payload.id) {
      addUserDesktopWidget(
        kind,
        outputName: widget.outputName,
        outputWidth: outW,
        outputHeight: outH,
        xNorm: xNorm,
        yNorm: yNorm,
      );
      return;
    }
    if (kitWidgetRegistry.byId(payload.id) != null) {
      addRegistryDesktopWidget(
        payload.id,
        outputName: widget.outputName,
        outputWidth: outW,
        outputHeight: outH,
        xNorm: xNorm,
        yNorm: yNorm,
      );
      return;
    }
    final fallbackKind = KitDesktopWidgetKind.tryParse(payload.id);
    if (fallbackKind != null) {
      addUserDesktopWidget(
        fallbackKind,
        outputName: widget.outputName,
        outputWidth: outW,
        outputHeight: outH,
        xNorm: xNorm,
        yNorm: yNorm,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final payload = shellCrossSurfaceDragBus.activePayload;
    final hover = shellCrossSurfaceDragBus.hover;
    final pt = shellCrossSurfaceDragBus.pointer ?? _lastGlobalPoint;
    final active =
        payload != null &&
        payload.kind == ShellDragPayloadKind.desktopWidget &&
        hover?.targetSurfaceId == _targetSurfaceId &&
        pt != null;
    if (!active) return const SizedBox.shrink();

    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final style = KitStyle.of(context);
    final footprint = _resolvedFootprintRect(payload, pt);
    final zh = kitIsChinese(context);
    final title = payload.label.trim().isNotEmpty
        ? payload.label.trim()
        : payload.id;

    // Refined macOS-style live widget footprint preview at the exact snapped
    // placement slot (no full-screen blue border).
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          AnimatedPositioned(
            duration: const Duration(milliseconds: 95),
            curve: Curves.easeOutCubic,
            left: footprint.left,
            top: footprint.top,
            width: footprint.width,
            height: footprint.height,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(style.corner(22)),
                color: (dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000))
                    .withValues(alpha: dark ? 0.10 : 0.07),
                border: Border.all(
                  color:
                      (dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000))
                          .withValues(alpha: dark ? 0.34 : 0.24),
                  width: 1.1,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                zh ? '放置 $title' : 'Place $title',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: theme.colors.textPrimary.withValues(alpha: 0.78),
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
