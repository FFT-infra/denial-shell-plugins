import 'dart:math' as math;

import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_panel.dart';
import 'bar_preferences.dart';
import 'bar_settings.dart';
import 'workspace_overview_cards.dart';
import 'workspace_overview_controller.dart';
import 'workspace_overview_grid.dart';
import 'workspace_overview_layout.dart';
import 'workspace_overview_overlays.dart';
import 'workspace_preview.dart';

export 'workspace_overview_cards.dart'
    show
        OverviewTuning,
        WorkspaceCardWallpaper,
        WorkspaceMinimisedRow,
        WorkspaceOutputWallpaper,
        WorkspacePopAnimation,
        WorkspaceWindowBlock,
        WorkspaceWindowThumb;
export 'workspace_overview_overlays.dart'
    show
        WorkspaceContextMenuData,
        WorkspaceContextMenuRow,
        WorkspaceMenuEntry,
        WorkspaceOverviewContextMenuOverlay,
        WorkspaceRenameOverlay;
export 'workspace_preview.dart'
    show
        FocusedWorkspacePreview,
        WorkspaceHoverSession,
        WorkspaceTooltipPreview,
        showWorkspacePreview;

/// Resolves available overview dimensions and aspect ratio for [monitorId].
({double maxWidth, double maxHeight, double aspect})
resolveWorkspaceOverviewBounds({
  required WidgetRef ref,
  required BuildContext context,
  required GlobalKey anchor,
  required ShellServices services,
  required int monitorId,
  required PanelEdge side,
  required double barHeight,
}) {
  final displayLayout = ref.read(displayLayoutProvider);
  final anchorRect = kitSceneRect(anchor);
  final fallbackSize =
      displayLayout?.logicalSize ?? MediaQuery.sizeOf(context);
  final canvas = Offset.zero & fallbackSize;
  final kitOut = kitOutputAt(displayLayout, anchorRect?.center, canvas);
  DisplayOutput? matched;
  if (displayLayout != null) {
    for (final candidate in displayLayout.outputs) {
      if (candidate.monitorId == monitorId) {
        matched = candidate;
        break;
      }
    }
  }
  final bounds = ref.read(services.monitorBounds(monitorId));
  var outputRect = matched?.logicalRect ?? bounds ?? kitOut.rect;
  if (outputRect.isEmpty) {
    outputRect = Offset.zero & MediaQuery.sizeOf(context);
  }
  final rawScale = displayLayout?.shellScaleOf(monitorId) ?? kitOut.scale;
  final effectiveScale = resolveKitScale(rawScale, kitShellScale.value);
  final safeScale = effectiveScale > 0 ? effectiveScale : 1.0;

  final sceneWidth = outputRect.width / safeScale;
  final sceneHeight = outputRect.height / safeScale;
  final anchorTop = anchorRect == null
      ? null
      : (anchorRect.top - outputRect.top) / safeScale;
  final anchorBottom = anchorRect == null
      ? null
      : (anchorRect.bottom - outputRect.top) / safeScale;

  final available = overviewAvailableBounds(
    sceneWidth: sceneWidth,
    sceneHeight: sceneHeight,
    edge: overviewBarEdge(side),
    barExtent: barHeight,
    anchorTop: anchorTop,
    anchorBottom: anchorBottom,
  );
  final aspect = sceneHeight > 0 ? sceneWidth / sceneHeight : 16 / 9;
  return (
    maxWidth: available.maxWidth,
    maxHeight: available.maxHeight,
    aspect: aspect,
  );
}

/// Opens the overview from the indicator at [anchor].
void showWorkspaceOverview({
  required WidgetRef ref,
  required BuildContext context,
  required GlobalKey anchor,
  required ShellServices services,
  required int monitorId,
  required PanelEdge side,
  required double barHeight,
  WorkspaceHoverSession? hoverSession,
}) {
  final status = ref.read(services.workspace(monitorId));
  final settings = ref.read(barSettingsProvider).value ?? BarSettings.defaults;
  final frame = resolveWorkspaceOverviewBounds(
    ref: ref,
    context: context,
    anchor: anchor,
    services: services,
    monitorId: monitorId,
    side: side,
    barHeight: barHeight,
  );
  final cardBounds = overviewCardBounds(
    preset: overviewCardPreset(settings.overviewCardSize),
    baseWidth: settings.overviewCardWidth,
  );
  final canAdd = status.count < maximumWorkspaceCount;
  final grid = overviewGrid(
    count: status.count + (canAdd ? 1 : 0),
    aspect: frame.aspect,
    maxWidth: frame.maxWidth,
    maxHeight: frame.maxHeight,
    minCard: cardBounds.minCard,
    maxCard: cardBounds.maxCard,
  );
  showBarPanel(
    ref: ref,
    panelId: OverviewTuning.panelId,
    anchor: anchor,
    side: side,
    barHeight: barHeight,
    placement: BarPanelAnchor.centred,
    width: grid.width,
    builder: (context, close) => WorkspaceOverview(
      services: services,
      monitorId: monitorId,
      maxHeight: frame.maxHeight,
      onClose: close,
      hoverSession: hoverSession,
    ),
  );
}

/// Every workspace as a miniature of the screen, its windows where they
/// are. Tap a card to go there, tap a window to bring it up, drag a window
/// onto another card to move it.
class WorkspaceOverview extends ConsumerStatefulWidget {
  const WorkspaceOverview({
    required this.services,
    required this.monitorId,
    required this.maxHeight,
    required this.onClose,
    this.hoverSession,
    super.key,
  });

  final ShellServices services;
  final int monitorId;
  final double maxHeight;
  final VoidCallback onClose;
  final WorkspaceHoverSession? hoverSession;

  @override
  ConsumerState<WorkspaceOverview> createState() => _WorkspaceOverviewState();
}

class _WorkspaceOverviewState extends ConsumerState<WorkspaceOverview> {
  late final WorkspaceOverviewController _ctrl = WorkspaceOverviewController(
    isMounted: () => mounted,
    getRef: () => ref,
    getServices: () => widget.services,
    getMonitorId: () => widget.monitorId,
    getHoverSession: () => widget.hoverSession,
    onClose: () => widget.onClose(),
    onRequestState: () {
      if (mounted) setState(() {});
    },
  );
  ValueChanged<bool Function()?>? _intercept;

  @override
  void initState() {
    super.initState();
    _ctrl.init(ref);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final layer = context.dependOnInheritedWidgetOfExactType<KitLayer>();
    final hook = layer?.interceptBack;
    if (hook != _intercept) {
      _intercept?.call(null);
      _intercept = hook;
    }
    hook?.call(_ctrl.handleBack);
  }

  @override
  void dispose() {
    _intercept?.call(null);
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = KitStyle.of(context);
    final services = widget.services;
    final status = ref.watch(services.workspace(widget.monitorId));
    final scene = MediaQuery.sizeOf(context);
    final bounds =
        ref.watch(services.monitorBounds(widget.monitorId)) ??
        (Offset.zero & scene);
    final windows = ref
        .watch(shellControllerProvider)
        .openAppWindows
        .where((w) => w.monitorId == widget.monitorId)
        .toList();
    _ctrl.currentWindows = windows;
    _ctrl.track(windows, KitMotion.duration(context, KitMotion.enterLarge));
    _ctrl.bounds = bounds;
    _ctrl.count = status.count;
    if (_ctrl.selected < 0) _ctrl.selected = status.active - 1;
    final barSettings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;

    final minimised = barSettings.overviewShowMinimised
        ? windows.where((w) => w.minimized).toList()
        : const <DenialWindow>[];
    final canAdd = status.count < maximumWorkspaceCount;
    final wallpaper = barSettings.overviewShowWallpaper
        ? resolveWorkspaceOutputWallpaper(ref, widget.monitorId)
        : null;

    return MouseRegion(
      onEnter: (_) => widget.hoverSession?.setPopupHovered(true),
      onExit: (_) => widget.hoverSession?.setPopupHovered(false),
      child: Listener(
        onPointerDown: (_) => widget.hoverSession?.pin(),
        child: Focus(
          focusNode: _ctrl.focus,
          onKeyEvent: _ctrl.onKey,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final cardBounds = overviewCardBounds(
                preset: overviewCardPreset(barSettings.overviewCardSize),
                baseWidth: barSettings.overviewCardWidth,
              );
              final effectiveMaxHeight = constraints.maxHeight.isFinite
                  ? math.min(widget.maxHeight, constraints.maxHeight)
                  : widget.maxHeight;
              final grid = overviewGrid(
                count: status.count + (canAdd ? 1 : 0),
                aspect: workspaceOverviewAspect(bounds, scene),
                maxWidth: constraints.maxWidth,
                maxHeight: effectiveMaxHeight,
                footer: minimised.isEmpty ? 0 : OverviewTuning.minimisedRow,
                minCard: cardBounds.minCard,
                maxCard: cardBounds.maxCard,
              );
              _ctrl.grid = grid;
              _ctrl.selected = _ctrl.selected.clamp(0, grid.count - 1).toInt();

              final gridBody = WorkspaceOverviewGridView(
                services: services,
                gridKey: _ctrl.gridKey,
                grid: grid,
                bounds: bounds,
                activeSpace: status.active,
                spaceCount: status.count,
                canAdd: canAdd,
                selected: _ctrl.selected,
                selectedWindowId: _ctrl.selectedWindowId,
                keysActive: _ctrl.keys,
                windows: windows,
                minimised: minimised,
                ghosts: _ctrl.ghosts,
                drag: _ctrl.drag,
                wallpaper: wallpaper,
                barSettings: barSettings,
                buildThumb: (
                  window,
                  rect, {
                  required live,
                  required current,
                  ghost = false,
                  movable = true,
                }) => _buildThumb(
                  context,
                  window: window,
                  rect: rect,
                  style: style,
                  barSettings: barSettings,
                  live: live,
                  current: current,
                  ghost: ghost,
                  movable: movable,
                ),
                onGo: _ctrl.go,
                onAddWorkspace: _ctrl.addWorkspace,
                onRemoveWorkspace: _ctrl.removeWorkspace,
                onCardContextMenu: (space, pos) =>
                    _ctrl.showCardContextMenu(context, space, pos),
              );

              final needsScroll = grid.height > effectiveMaxHeight;
              final viewHeight = math.min(grid.height, effectiveMaxHeight);
              final viewWidth = math.min(grid.width, constraints.maxWidth);

              return SizedBox(
                key: _ctrl.rootKey,
                height: viewHeight,
                child: Stack(
                  children: <Widget>[
                    if (needsScroll)
                      SingleChildScrollView(child: gridBody)
                    else
                      gridBody,
                    if (_ctrl.contextMenu != null)
                      WorkspaceOverviewContextMenuOverlay(
                        menu: _ctrl.contextMenu!,
                        bounds: Size(viewWidth, viewHeight),
                        onClose: _ctrl.closeContextMenu,
                      ),
                    if (_ctrl.renamingSpace != null)
                      WorkspaceRenameOverlay(
                        space: _ctrl.renamingSpace!,
                        controller: _ctrl.renameCtrl,
                        hasExisting:
                            barSettings.workspaceName(_ctrl.renamingSpace!) !=
                            null,
                        onSave: _ctrl.commitRename,
                        onClear: () {
                          _ctrl.renameCtrl.clear();
                          _ctrl.commitRename();
                        },
                        onCancel: _ctrl.cancelRename,
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildThumb(
    BuildContext context, {
    required DenialWindow window,
    required OvRect rect,
    required KitStyle style,
    required BarSettings barSettings,
    required bool live,
    required bool current,
    bool ghost = false,
    bool movable = true,
  }) {
    final leaving = ghost || _ctrl.closing.contains(window.objectId);
    return AnimatedPositioned(
      key: ValueKey<int>(window.objectId),
      duration: KitMotion.duration(context, KitMotion.fill),
      curve: KitMotion.outCubic,
      left: rect.left,
      top: rect.top,
      width: rect.width,
      height: rect.height,
      child: WorkspacePopAnimation(
        appear: _ctrl.settled,
        leaving: leaving,
        child: WorkspaceWindowThumb(
          services: widget.services,
          window: window,
          live: live && !leaving,
          standIn: !current || !live,
          faded: _ctrl.drag?.window.objectId == window.objectId,
          focused: _ctrl.keys && _ctrl.selectedWindowId == window.objectId,
          radius: math.max(0.0, style.corner(5)),
          middleClickCloses: barSettings.overviewMiddleClickCloses,
          showWindowTitles: barSettings.overviewShowWindowTitles,
          onTap: () => _ctrl.raise(window),
          onClose: () => _ctrl.closeWindow(window),
          onSecondaryTap: (pos) =>
              _ctrl.showWindowContextMenu(context, window, pos),
          onDragStart: movable ? (at) => _ctrl.dragStart(window, at) : null,
          onDragMove: _ctrl.dragMove,
          onDragEnd: () => _ctrl.dragEnd(),
          onDragCancel: () => _ctrl.dragEnd(cancelled: true),
        ),
      ),
    );
  }
}
