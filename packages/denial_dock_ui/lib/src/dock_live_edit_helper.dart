import 'dart:async';

import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart' show kitSceneRect;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show kitCrossSurfaceDragListenable;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_part.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dock_hotkeys.dart' show DockHotkeys;
import 'dock_instance_mutations.dart'
    show
        acquireDockTogglePinEntry,
        dispatchDockTogglePin,
        isPrimaryDockSurfaceId,
        releaseDockTogglePinEntry,
        seedDockInstanceConfig,
        togglePinOnDockInstance;
import 'dock_merge_logic.dart';
import 'dock_part_cell.dart';
import 'dock_preferences.dart';

export 'dock_merge_logic.dart';

/// Slot category for Dock items clicked during [kitDesktopEditMode].
enum DockEditSlotKind {
  app,
  appGroup,
  embeddedWidget,
  folder,
  file,
  shortcut,
  launcher,
  trash,
  surface,
}

/// Curated DMS-style embeddable bar/shell widget IDs supported inside Dock.
const List<String> dockEmbeddableWidgetCatalog = <String>[
  'clock',
  'media',
  'vitals',
  'caffeine',
  'privacy',
  'clipboard',
  'workspaces',
  'spectrum',
  'status',
];

String dockWidgetLabel(String id, {required bool chinese}) => switch (id) {
  'clock' => chinese ? '时钟' : 'Clock',
  'media' => chinese ? '媒体控制' : 'Media',
  'vitals' => chinese ? '系统监控' : 'Vitals',
  'caffeine' => chinese ? '防休眠' : 'Caffeine',
  'privacy' => chinese ? '隐私指示' : 'Privacy',
  'clipboard' => chinese ? '剪贴板' : 'Clipboard',
  'workspaces' => chinese ? '工作区' : 'Workspaces',
  'spectrum' => chinese ? '音频频谱' : 'Spectrum',
  'status' => chinese ? '状态图标组' : 'Status Cluster',
  _ => kitParts[id]?.label ?? id,
};

/// Reads active embedded bar widget IDs for [surfaceId] from
/// [shellSurfaceInstances] (and global [DockSettings.zones] only on primary).
List<String> readDockEmbeddedWidgetIds(
  String surfaceId,
  DockSettings settings,
) {
  final isPrimary = isPrimaryDockSurfaceId(surfaceId);
  final inst = shellSurfaceInstances.byId(surfaceId);
  final out = <String>[];
  final seen = <String>{};
  if (isPrimary) {
    for (final id in settings.zones.parts) {
      if (!DockPart.own(id) && seen.add(id)) out.add(id);
    }
  }
  if (inst?.embeddedWidgets != null) {
    for (final id in inst!.embeddedWidgets!) {
      if (id.trim().isNotEmpty && seen.add(id.trim())) out.add(id.trim());
    }
  }
  if (inst?.dockOrder != null) {
    for (final item in inst!.dockOrder!) {
      if (item.kind == DockOrderItemKind.widget &&
          item.refId.trim().isNotEmpty &&
          seen.add(item.refId.trim())) {
        out.add(item.refId.trim());
      }
    }
  }
  return out;
}

/// Embeds [widgetId] into [ShellSurfaceInstanceConfig.embeddedWidgets] for
/// [surfaceId], and mirrors into [dockSettingsProvider] zones only when primary.
void addDockEmbeddedWidget(
  WidgetRef ref,
  String surfaceId,
  String widgetId,
) {
  final clean = widgetId.trim();
  if (clean.isEmpty || DockPart.own(clean)) return;
  final isPrimary = isPrimaryDockSurfaceId(surfaceId);
  final settings = ref.read(dockSettingsProvider).value ?? DockSettings.defaults;
  final inst = seedDockInstanceConfig(surfaceId, settings);
  final current = List<String>.of(
    inst.embeddedWidgets ?? readDockEmbeddedWidgetIds(surfaceId, settings),
  );
  if (!current.contains(clean)) {
    current.add(clean);
  }
  final nextOrder = inst.dockOrder == null
      ? null
      : (inst.dockOrder!.any(
              (i) => i.kind == DockOrderItemKind.widget && i.refId == clean,
            )
            ? inst.dockOrder
            : insertDockOrderItem(
                inst.dockOrder!,
                DockOrderItem(
                  id: 'widget:$clean',
                  kind: DockOrderItemKind.widget,
                  refId: clean,
                ),
                inst.dockOrder!.length,
              ));
  shellSurfaceInstances.upsert(
    inst.copyWith(
      embeddedWidgets: () => current,
      dockOrder: () => nextOrder,
    ),
  );
  if (isPrimary && !settings.zones.contains(clean)) {
    final nextZones = DockZones(
      leading: settings.zones.leading,
      trailing: <String>[...settings.zones.trailing, clean],
    );
    unawaited(ref.read(dockSettingsProvider.notifier).setZones(nextZones));
  }
}

/// Removes an embedded widget [widgetId] from [surfaceId] (and [DockZones] on
/// primary dock only).
void removeDockEmbeddedWidget(
  WidgetRef ref,
  String surfaceId,
  String widgetId,
) {
  final clean = widgetId.trim();
  if (clean.isEmpty) return;
  final isPrimary = isPrimaryDockSurfaceId(surfaceId);
  final settings = ref.read(dockSettingsProvider).value ?? DockSettings.defaults;
  final inst = shellSurfaceInstances.byId(surfaceId);
  if (inst != null) {
    final nextList = inst.embeddedWidgets == null
        ? null
        : <String>[
            for (final id in inst.embeddedWidgets!)
              if (id != clean) id,
          ];
    final nextOrder = inst.dockOrder == null
        ? null
        : removeDockOrderByRef(inst.dockOrder!, DockOrderItemKind.widget, clean);
    if (nextList != null || nextOrder != null) {
      shellSurfaceInstances.upsert(
        inst.copyWith(
          embeddedWidgets: nextList == null ? null : () => nextList,
          dockOrder: () => nextOrder,
        ),
      );
    }
  }
  if (isPrimary && settings.zones.contains(clean)) {
    unawaited(
      ref
          .read(dockSettingsProvider.notifier)
          .setZones(settings.zones.without(clean)),
    );
  }
}

/// Renders one DMS-style embedded bar widget chip (`clock`, `media`, `vitals`,
/// etc.) inside [DockContainer], exposing drag and remove affordances in
/// [kitDesktopEditMode].
class DockEmbeddedWidgetChip extends ConsumerStatefulWidget {
  const DockEmbeddedWidgetChip({
    required this.surfaceId,
    required this.widgetId,
    required this.part,
    required this.vertical,
    required this.crossExtent,
    required this.dockPosition,
    required this.monitorId,
    required this.onExtent,
    super.key,
  });

  final String surfaceId;
  final String widgetId;
  final KitPartContext part;
  final bool vertical;
  final double crossExtent;
  final DockPosition dockPosition;
  final int monitorId;
  final ValueChanged<double> onExtent;

  @override
  ConsumerState<DockEmbeddedWidgetChip> createState() =>
      _DockEmbeddedWidgetChipState();
}

class _DockEmbeddedWidgetChipState
    extends ConsumerState<DockEmbeddedWidgetChip> {
  final GlobalKey _anchorKey = GlobalKey();
  bool _hovered = false;

  void _openConfig() {
    kitDesktopEditSelected.value = 'dock';
  }

  @override
  Widget build(BuildContext context) {
    final cell = DockPartCell(
      id: widget.widgetId,
      part: widget.part,
      vertical: widget.vertical,
      crossExtent: widget.crossExtent,
      onExtent: widget.onExtent,
    );
    if (!kitDesktopEditMode.value) return cell;

    final zh = kitIsChinese(context);
    final accent = KitStyle.of(context).accent(context.shellTheme);
    return MouseRegion(
      cursor: SystemMouseCursors.grab,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        key: _anchorKey,
        behavior: HitTestBehavior.opaque,
        onTap: _openConfig,
        onSecondaryTap: _openConfig,
        onPanStart: (d) {
          final box = _anchorKey.currentContext?.findRenderObject();
          Offset? grab;
          Size? srcSize;
          if (box is RenderBox && box.hasSize) {
            final tl = box.localToGlobal(Offset.zero);
            srcSize = box.size;
            grab = d.globalPosition - tl;
          }
          shellCrossSurfaceDragBus.beginDrag(
            ShellDragPayload(
              kind: ShellDragPayloadKind.dockWidget,
              id: widget.widgetId,
              sourceSurfaceId: widget.surfaceId,
              label: dockWidgetLabel(widget.widgetId, chinese: zh),
              extra: <String, Object?>{
                if (grab != null) 'grabOffsetDx': grab.dx,
                if (grab != null) 'grabOffsetDy': grab.dy,
                if (srcSize != null) 'sourceWidth': srcSize.width,
                if (srcSize != null) 'sourceHeight': srcSize.height,
              },
            ),
            ShellDragPoint(d.globalPosition.dx, d.globalPosition.dy),
          );
        },
        onPanUpdate: (d) => shellCrossSurfaceDragBus.updatePointer(
          ShellDragPoint(d.globalPosition.dx, d.globalPosition.dy),
        ),
        onPanEnd: (_) {
          final targetSid = shellCrossSurfaceDragBus.hover?.targetSurfaceId;
          final dropped = shellCrossSurfaceDragBus.endDrag(commit: true);
          if (dropped && targetSid != null && targetSid != widget.surfaceId) {
            removeDockEmbeddedWidget(ref, widget.surfaceId, widget.widgetId);
          }
        },
        onPanCancel: () => shellCrossSurfaceDragBus.cancelDrag(),
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: _hovered ? 0.16 : 0.08),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: accent.withValues(alpha: _hovered ? 0.90 : 0.45),
                  width: _hovered ? 1.3 : 0.9,
                ),
              ),
              child: IgnorePointer(child: cell),
            ),
            Positioned(
              right: -5,
              top: -5,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => removeDockEmbeddedWidget(
                  ref,
                  widget.surfaceId,
                  widget.widgetId,
                ),
                child: Container(
                  width: 15,
                  height: 15,
                  decoration: const BoxDecoration(
                    color: Color(0xffff453a),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 10,
                    color: Color(0xffffffff),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Wraps any Dock icon / folder / shortcut slot cleanly with:
/// 1) 450ms drag-to-group merge halo when [mergeActive] is true;
/// 2) Edit Mode tap/right-click inline popover & subtle outline when
///    [kitDesktopEditMode.value] is true.
Widget wrapDockSlotForEditAndMerge({
  required BuildContext context,
  required WidgetRef ref,
  required GlobalKey slotKey,
  required String surfaceId,
  required DockPosition dockPosition,
  required double hostExtent,
  required int monitorId,
  required DockEditSlotKind kind,
  required String itemId,
  required bool mergeActive,
  required Widget child,
}) {
  final editing = kitDesktopEditMode.value;
  if (!mergeActive && !editing) return child;

  final accent = KitStyle.of(context).accent(context.shellTheme);
  final decorated = Container(
    key: slotKey,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(12),
      color: mergeActive ? accent.withValues(alpha: 0.22) : null,
      border: Border.all(
        color: mergeActive ? accent : accent.withValues(alpha: 0.45),
        width: mergeActive ? 2.2 : 0.9,
      ),
    ),
    child: child,
  );

  if (!editing) return decorated;

  void openPopover() {
    kitDesktopEditSelected.value = 'dock';
  }

  if (kind == DockEditSlotKind.app) {
    return decorated;
  }

  return GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: openPopover,
    onSecondaryTap: openPopover,
    child: IgnorePointer(child: decorated),
  );
}

/// Registers the Dock capsule as a live drop target on [shellCrossSurfaceDragBus]
/// for `barPart` / `ccTile` (into `embeddedWidgets`) and `launcherApp` (into
/// pinned apps), painting a drop-target halo while hovered.
class DockCrossSurfaceDropHost extends ConsumerStatefulWidget {
  const DockCrossSurfaceDropHost({
    required this.surfaceId,
    required this.monitorId,
    required this.outputName,
    required this.borderRadius,
    required this.child,
    this.onLauncherHover,
    this.onLauncherDrop,
    super.key,
  });

  final String surfaceId;
  final int monitorId;
  final String outputName;
  final BorderRadius borderRadius;
  final ValueChanged<Offset?>? onLauncherHover;
  final void Function(DockPin pin, Offset? scenePoint)? onLauncherDrop;
  final Widget child;

  @override
  ConsumerState<DockCrossSurfaceDropHost> createState() =>
      _DockCrossSurfaceDropHostState();
}

class _DockCrossSurfaceDropHostState
    extends ConsumerState<DockCrossSurfaceDropHost> {
  final GlobalKey _capsuleKey = GlobalKey();
  late final String _targetKey = 'dock:${widget.surfaceId}:${widget.monitorId}';
  Offset? _lastLauncherPoint;

  bool _accepts(ShellDragPayload payload) {
    if (payload.kind == ShellDragPayloadKind.launcherApp) return true;
    return mapDragPayloadToDockWidgetId(payload) != null;
  }

  ShellDropHover? _hitTest(ShellDragPoint pointer, ShellDragPayload payload) {
    final rect = kitSceneRect(_capsuleKey);
    if (rect == null) return null;
    final pt = Offset(pointer.dx, pointer.dy);
    if (!rect.inflate(18).contains(pt)) {
      if (_lastLauncherPoint != null) {
        _lastLauncherPoint = null;
        widget.onLauncherHover?.call(null);
      }
      return null;
    }
    if (payload.kind == ShellDragPayloadKind.launcherApp) {
      _lastLauncherPoint = pt;
      widget.onLauncherHover?.call(pt);
    }
    return ShellDropHover(
      targetSurfaceId: widget.surfaceId,
      targetZone: payload.kind == ShellDragPayloadKind.launcherApp
          ? 'pinned'
          : 'embeddedWidgets',
      monitorId: widget.monitorId,
      outputName: widget.outputName,
    );
  }

  void _onDrop(ShellDragPayload payload, ShellDropHover hover) {
    if (payload.kind == ShellDragPayloadKind.launcherApp) {
      final pin = dockPinFromLauncherPayload(payload);
      final dropPoint = _lastLauncherPoint;
      _lastLauncherPoint = null;
      widget.onLauncherHover?.call(null);
      final customDrop = widget.onLauncherDrop;
      if (customDrop != null) {
        customDrop(pin, dropPoint);
        return;
      }
      unawaited(
        togglePinOnDockInstance(
          ref,
          widget.surfaceId,
          pin,
          pinned: true,
        ),
      );
      return;
    }

    final widgetId = mapDragPayloadToDockWidgetId(payload);
    if (widgetId != null) {
      addDockEmbeddedWidget(ref, widget.surfaceId, widgetId);
    }
  }

  void _onBusChanged() {
    if (!mounted) return;
    final hover = shellCrossSurfaceDragBus.hover;
    final stillLauncherHover =
        shellCrossSurfaceDragBus.isDragging &&
        shellCrossSurfaceDragBus.activePayload?.kind ==
            ShellDragPayloadKind.launcherApp &&
        hover != null &&
        !hover.isRemoveZone &&
        hover.targetSurfaceId == widget.surfaceId &&
        hover.monitorId == widget.monitorId;
    if (!stillLauncherHover && _lastLauncherPoint != null) {
      _lastLauncherPoint = null;
      widget.onLauncherHover?.call(null);
    }
  }

  void _syncTarget() {
    shellCrossSurfaceDragBus.registerTarget(
      _targetKey,
      ShellCrossSurfaceDropTarget(
        surfaceId: widget.surfaceId,
        zone: 'dock',
        monitorId: widget.monitorId,
        outputName: widget.outputName,
        priority: 8,
        accepts: _accepts,
        hitTest: _hitTest,
        onDrop: _onDrop,
      ),
    );
  }

  Future<ShellActionResult> _handleDockTogglePin(ShellActionEnvelope env) async {
    if (!mounted) return ShellActionResult.error('unmounted');
    final rawAppId =
        (env.stringParam('appId', fallbackToArg: true) ?? '').trim();
    final rawId = (env.stringParam('id') ?? rawAppId).trim();
    final rawName = (env.stringParam('name') ?? '').trim();
    if (rawAppId.isEmpty && rawId.isEmpty) {
      return ShellActionResult.error('missing appId');
    }
    final appId = rawAppId.isNotEmpty ? rawAppId : rawId;
    final id = rawId.isNotEmpty ? rawId : appId;
    final name = rawName.isNotEmpty ? rawName : appId.split('.').last;
    final inst = shellSurfaceInstances.byId(widget.surfaceId);
    final current = ref.read(dockSettingsProvider).value;
    final alreadyPinned = inst?.pinnedApps != null
        ? inst!.pinnedApps!.any((p) => appIdentity(p) == appIdentity(appId))
        : (current?.pinned.any(
                (p) => appIdentity(p.appId) == appIdentity(appId),
              ) ??
              false);
    final nextPinned = env.boolParam('pinned') ?? !alreadyPinned;
    await togglePinOnDockInstance(
      ref,
      widget.surfaceId,
      DockPin(id: id, appId: appId, name: name),
      pinned: nextPinned,
    );
    return ShellActionResult.ok(<String, Object?>{'pinned': nextPinned});
  }

  @override
  void initState() {
    super.initState();
    _syncTarget();
    kitCrossSurfaceDragListenable.addListener(_onBusChanged);
    if (acquireDockTogglePinEntry(
      this,
      surfaceId: widget.surfaceId,
      isPrimary: isPrimaryDockSurfaceId(widget.surfaceId),
      handler: _handleDockTogglePin,
    )) {
      shellActions.registerHandler('dock.toggle_pin', dispatchDockTogglePin);
      shellActions.registerHandler('dock.toggle_autohide', _handleDockAutoHide);
    }
  }

  static Future<ShellActionResult> _handleDockAutoHide(
    ShellActionEnvelope _,
  ) async {
    DockHotkeys.toggleAutoHide();
    return ShellActionResult.okResult;
  }

  @override
  void didUpdateWidget(covariant DockCrossSurfaceDropHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.surfaceId != widget.surfaceId ||
        oldWidget.monitorId != widget.monitorId) {
      shellCrossSurfaceDragBus.unregisterTarget(
        'dock:${oldWidget.surfaceId}:${oldWidget.monitorId}',
      );
      if (oldWidget.surfaceId != widget.surfaceId) {
        if (acquireDockTogglePinEntry(
          this,
          surfaceId: widget.surfaceId,
          isPrimary: isPrimaryDockSurfaceId(widget.surfaceId),
          handler: _handleDockTogglePin,
        )) {
          shellActions.registerHandler('dock.toggle_pin', dispatchDockTogglePin);
        }
      }
    }
    _syncTarget();
  }

  @override
  void dispose() {
    kitCrossSurfaceDragListenable.removeListener(_onBusChanged);
    if (releaseDockTogglePinEntry(this)) {
      shellActions.unregisterHandler('dock.toggle_pin', dispatchDockTogglePin);
      shellActions.unregisterHandler('dock.toggle_autohide', _handleDockAutoHide);
    }
    shellCrossSurfaceDragBus.unregisterTarget(_targetKey);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(
      key: _capsuleKey,
      child: ListenableBuilder(
        listenable: kitCrossSurfaceDragListenable,
        builder: (context, child) {
          final hover = shellCrossSurfaceDragBus.hover;
          final isLauncherApp =
              shellCrossSurfaceDragBus.activePayload?.kind ==
              ShellDragPayloadKind.launcherApp;
          final active =
              hover != null &&
              !hover.isRemoveZone &&
              hover.targetSurfaceId == widget.surfaceId &&
              hover.monitorId == widget.monitorId &&
              !(isLauncherApp && widget.onLauncherHover != null);
          final accent = KitStyle.of(context).accent(context.shellTheme);
          return Stack(
            fit: StackFit.passthrough,
            children: <Widget>[
              child!,
              if (active)
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: widget.borderRadius,
                        border: Border.all(color: accent, width: 2.0),
                        color: accent.withValues(alpha: 0.14),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
        child: widget.child,
      ),
    );
  }
}
