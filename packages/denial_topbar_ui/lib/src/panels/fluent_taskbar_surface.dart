import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart' show kitOpenPanel, kitSceneRect;
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/drops.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show KitModPanelScope;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_services/desktop_open_with.dart'
    show openPathsWithDesktopFile, shellDesktopAppIndex;
import 'package:denial_services/system_launchers.dart'
    show launchSystemTaskManager;
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_menu.dart';
import '../launcher/omni_launcher_sources.dart' show readOmniDockPinnedAppList;
import 'fluent_taskbar_atoms.dart';
import 'fluent_taskbar_model.dart';
import 'fluent_taskbar_preview.dart';
import 'fluent_tray_overflow.dart';

/// Dedicated independent Windows 11 48px Fluent bottom taskbar surface
/// (`taskbar.surface`), completely decoupled from `denial_dock_ui`'s macOS
/// wave-magnified Dock.
///
/// Layout (Windows 11 23H2/24H2 spec):
/// - Far left (when centered): Weather / Widgets board trigger
/// - Center (or left when left-aligned): 4-pane blue gradient Start button
///   (left-click Start Menu, right-click Win+X), optional Search pill, Task
///   View, and 40x40 Fluent app tiles with elevated active state, multi-window
///   stacked card edge, bottom indicator pills, hover live window previews,
///   right-click jump menus, drag-to-reorder, and `.desktop` drop-to-pin
/// - Far right: System tray overflow chevron, IME indicator (`中`/`英`),
///   Quick Settings pill (with scroll-wheel volume), 2-line stacked clock with
///   Windows 11 notification bell, and Show Desktop sliver
class FluentTaskbarSurface extends ConsumerStatefulWidget {
  const FluentTaskbarSurface({required this.services, super.key});

  final ShellServices services;

  @override
  ConsumerState<FluentTaskbarSurface> createState() =>
      _FluentTaskbarSurfaceState();
}

class _FluentTaskbarSurfaceState extends ConsumerState<FluentTaskbarSurface> {
  List<String> _pinnedIds = const <String>[];
  bool _hasExplicitPins = false;
  bool _alignLeft = false;
  bool _showSearchPill = true;

  final Map<String, GlobalKey> _buttonKeys = <String, GlobalKey>{};
  final GlobalKey _barKey = GlobalKey(debugLabel: 'win-taskbar-root');
  final GlobalKey _trayChevronKey = GlobalKey(
    debugLabel: 'win-taskbar-tray-chevron',
  );
  Timer? _hoverOpenTimer;
  Timer? _hoverCloseTimer;
  String? _hoveredButtonAppId;
  String? _previewAppId;
  bool _previewStripHovered = false;
  bool _crossDragHovered = false;
  String? _fileDropHoverAppId;
  bool _lastZh = false;
  List<FluentTaskbarAppItem> _lastItems = const <FluentTaskbarAppItem>[];
  List<String> _lastEffectivePins = const <String>[];
  Map<String, LaunchableApplication> _lastAppByKey =
      const <String, LaunchableApplication>{};
  String? _crossTargetKey;
  String? _fileTargetKey;

  @override
  void initState() {
    super.initState();
    _reloadInstanceConfig();
    shellSurfaceInstances.addListener(_reloadInstanceConfig);
    shellSurfaceRuntime.dockRuntime('primary').attach(
      _onDockLayout,
      consumesLayout: false,
    );
    shellCrossSurfaceDragBus.addListener(_onCrossDragChanged);
    _registerCrossDropTarget();
  }

  @override
  void dispose() {
    _hoverOpenTimer?.cancel();
    _hoverCloseTimer?.cancel();
    if (_previewAppId != null) {
      closeFluentTaskbarPreview();
    }
    if (_crossTargetKey != null) {
      shellCrossSurfaceDragBus.unregisterTarget(_crossTargetKey!);
    }
    if (_fileTargetKey != null) {
      shellCrossSurfaceDragBus.unregisterTarget(_fileTargetKey!);
    }
    shellCrossSurfaceDragBus.removeListener(_onCrossDragChanged);
    shellSurfaceInstances.removeListener(_reloadInstanceConfig);
    scheduleMicrotask(
      () => shellSurfaceRuntime.dockRuntime('primary').detach(_onDockLayout),
    );
    super.dispose();
  }

  void _registerCrossDropTarget() {
    final targetKey = 'fluent_taskbar:${identityHashCode(this)}';
    _crossTargetKey = targetKey;
    shellCrossSurfaceDragBus.registerTarget(
      targetKey,
      ShellCrossSurfaceDropTarget(
        surfaceId: 'taskbar.surface',
        zone: 'taskbar',
        priority: 20,
        accepts: (payload) => payload.kind == ShellDragPayloadKind.launcherApp,
        hitTest: (pos, payload) {
          final box = _barKey.currentContext?.findRenderObject() as RenderBox?;
          if (box == null || !box.hasSize) return null;
          final rect = box.localToGlobal(Offset.zero) & box.size;
          if (!rect.contains(Offset(pos.dx, pos.dy))) return null;
          return const ShellDropHover(
            targetSurfaceId: 'taskbar.surface',
            targetZone: 'taskbar',
            insertIndex: 0,
          );
        },
        onDrop: (payload, hover) {
          final raw = (payload.extra['appId']?.toString() ?? payload.id).trim();
          if (raw.isEmpty) return;
          final matched =
              _lastAppByKey[raw.toLowerCase()] ??
              _lastAppByKey[payload.id.trim().toLowerCase()];
          final canonicalId =
              matched != null && matched.appId.trim().isNotEmpty
              ? matched.appId.trim()
              : raw;
          _persistPins(pinFluentTaskbarApp(_lastEffectivePins, canonicalId));
        },
      ),
    );
    final fileKey = 'fluent_taskbar_files:${identityHashCode(this)}';
    _fileTargetKey = fileKey;
    shellCrossSurfaceDragBus.registerTarget(
      fileKey,
      ShellCrossSurfaceDropTarget(
        surfaceId: 'taskbar.app',
        zone: 'app',
        priority: 25,
        accepts: (payload) =>
            (payload.kind == ShellDragPayloadKind.file ||
                payload.kind == ShellDragPayloadKind.dockFile) &&
            payload.filePaths.isNotEmpty,
        hitTest: (pos, payload) {
          final pt = Offset(pos.dx, pos.dy);
          for (final item in _lastItems) {
            final rect = kitSceneRect(_keyForApp(item.appId));
            if (rect == null || !rect.inflate(4).contains(pt)) continue;
            return ShellDropHover(
              targetSurfaceId: 'taskbar.app',
              targetZone: item.appId,
              action: ShellDropAction.openWith,
              actionLabel: _lastZh
                  ? '用 ${item.title} 打开'
                  : 'Open with ${item.title}',
            );
          }
          return null;
        },
        onDrop: (payload, hover) =>
            unawaited(_openFilesWithTaskbarApp(hover.targetZone, payload.filePaths)),
      ),
    );
  }

  Future<void> _openFilesWithTaskbarApp(
    String appId,
    List<String> paths,
  ) async {
    if (paths.isEmpty) return;
    await shellDesktopAppIndex.ensureLoaded();
    final key = appId.trim().toLowerCase();
    final entry =
        shellDesktopAppIndex.byDesktopId(appId) ??
        shellDesktopAppIndex.visibleApps
            .where((a) => a.desktopId.toLowerCase() == '$key.desktop')
            .firstOrNull;
    if (entry != null) {
      await openPathsWithDesktopFile(entry.path, paths);
    }
  }

  void _onCrossDragChanged() {
    final hover = shellCrossSurfaceDragBus.hover;
    final hovered = hover?.targetSurfaceId == 'taskbar.surface';
    final nextFileApp =
        hover?.targetSurfaceId == 'taskbar.app' ? hover?.targetZone : null;
    if ((hovered != _crossDragHovered || nextFileApp != _fileDropHoverAppId) &&
        mounted) {
      setState(() {
        _crossDragHovered = hovered;
        _fileDropHoverAppId = nextFileApp;
      });
    }
  }

  void _onDockLayout(Map<String, Object?> _) {
    // Attaching to the primary dock runtime signals to the anti-brick bar guard
    // that the independent Windows 11 taskbar is live.
  }

  GlobalKey _keyForApp(String appId) => _buttonKeys.putIfAbsent(
    appId.toLowerCase(),
    () => GlobalKey(debugLabel: 'win-taskbar-$appId'),
  );

  void _reloadInstanceConfig() {
    final primary = shellSurfaceInstances.byId('primary');
    final explicit = primary?.pinnedApps;
    final ids = explicit != null
        ? List<String>.of(explicit)
        : readOmniDockPinnedAppList();
    final hasExplicit = explicit != null;
    final alignLeft = primary?.align == 'start';
    final showSearch = primary?.partOptions['taskbar.search']?['visible'] != false;
    if (mounted) {
      setState(() {
        _pinnedIds = ids;
        _hasExplicitPins = hasExplicit;
        _alignLeft = alignLeft;
        _showSearchPill = showSearch;
      });
    } else {
      _pinnedIds = ids;
      _hasExplicitPins = hasExplicit;
      _alignLeft = alignLeft;
      _showSearchPill = showSearch;
    }
  }

  List<String> _effectivePins(List<LaunchableApplication> apps) {
    if (_hasExplicitPins || _pinnedIds.isNotEmpty) return _pinnedIds;
    return <String>[
      for (final app in apps.take(5)) app.appId.isNotEmpty ? app.appId : app.id,
    ];
  }

  ShellSurfaceInstanceConfig _ensurePrimaryConfig(List<String> fallbackPins) {
    return shellSurfaceInstances.byId('primary') ??
        ShellSurfaceInstanceConfig(
          surfaceId: 'primary',
          kind: ShellSurfaceInstanceKind.dock,
          name: 'Taskbar',
          edge: ShellSurfaceEdge.bottom,
          thickness: 48.0,
          autoHide: ShellAutoHideMode.never,
          reserveWorkArea: true,
          pinnedApps: fallbackPins,
        );
  }

  void _persistPins(List<String> nextPins) {
    final base = _ensurePrimaryConfig(nextPins);
    shellSurfaceInstances.upsert(base.copyWith(pinnedApps: () => nextPins));
  }

  void _setAlignLeft(bool alignLeft, List<String> currentPins) {
    final base = _ensurePrimaryConfig(currentPins);
    shellSurfaceInstances.upsert(
      base.copyWith(align: () => alignLeft ? 'start' : 'center'),
    );
  }

  void _setShowSearchPill(bool visible, List<String> currentPins) {
    final base = _ensurePrimaryConfig(currentPins);
    final nextOpts = Map<String, Map<String, Object?>>.of(base.partOptions);
    nextOpts['taskbar.search'] = <String, Object?>{
      ...?nextOpts['taskbar.search'],
      'visible': visible,
    };
    shellSurfaceInstances.upsert(base.copyWith(partOptions: nextOpts));
  }

  void _toggleSlot(String slot, {String? fallbackActionId}) {
    _dismissPreview();
    final activeId = shellManifestRegistry.activeOverrideId ?? kitPreset.value;
    final sid = shellManifestRegistry.resolveSurfaceForSlot(activeId, slot)?.id;
    if (sid != null && sid.isNotEmpty) {
      unawaited(
        shellActions.dispatch(
          ShellActionEnvelope(
            id: 'surface.toggle',
            params: <String, Object?>{'surfaceId': sid},
          ),
        ),
      );
      return;
    }
    if (fallbackActionId != null) {
      unawaited(shellActions.dispatch(ShellActionEnvelope(id: fallbackActionId)));
    }
  }

  void _dismissPreview() {
    _hoverOpenTimer?.cancel();
    _hoverCloseTimer?.cancel();
    _hoveredButtonAppId = null;
    _previewStripHovered = false;
    if (_previewAppId != null) {
      _previewAppId = null;
      closeFluentTaskbarPreview(ref);
    }
  }

  void _schedulePreviewClose() {
    _hoverCloseTimer?.cancel();
    _hoverCloseTimer = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      if (_hoveredButtonAppId == null && !_previewStripHovered) {
        _dismissPreview();
      }
    });
  }

  void _onButtonHover(FluentTaskbarAppItem item, bool entering) {
    if (!entering) {
      if (_hoveredButtonAppId == item.appId.toLowerCase()) {
        _hoveredButtonAppId = null;
        _hoverOpenTimer?.cancel();
        if (_previewAppId != null) {
          _schedulePreviewClose();
        }
      }
      return;
    }
    _hoverCloseTimer?.cancel();
    final key = item.appId.toLowerCase();
    _hoveredButtonAppId = key;
    if (!item.isRunning || kitOpenPanel.value != null) {
      _hoverOpenTimer?.cancel();
      if (_previewAppId != null) {
        _schedulePreviewClose();
      }
      return;
    }
    if (_previewAppId == key) return;
    _hoverOpenTimer?.cancel();
    final delay = _previewAppId != null
        ? const Duration(milliseconds: 45)
        : const Duration(milliseconds: 220);
    _hoverOpenTimer = Timer(delay, () {
      if (!mounted || _hoveredButtonAppId != key) return;
      if (kitOpenPanel.value != null) return;
      final anchor = kitSceneRect(_keyForApp(item.appId));
      if (anchor == null || anchor.isEmpty) return;
      final monitorId = KitModPanelScope.of(context).output?.monitorId;
      _previewAppId = key;
      showFluentTaskbarPreview(
        ref: ref,
        services: widget.services,
        appId: item.appId,
        anchorRect: anchor,
        monitorId: monitorId,
        onHoverChanged: (inStrip) {
          _previewStripHovered = inStrip;
          if (inStrip) {
            _hoverCloseTimer?.cancel();
          } else {
            _schedulePreviewClose();
          }
        },
      );
    });
  }

  void _handleAppClick(
    FluentTaskbarAppItem item,
    List<DenialWindow> allWindows,
    Map<String, LaunchableApplication> appByKey,
  ) {
    _dismissPreview();
    final decision = resolveFluentTaskbarClick(item);
    switch (decision.kind) {
      case FluentTaskbarClickKind.launch:
        _launchNewInstance(item, appByKey);
      case FluentTaskbarClickKind.activate:
        final id = decision.targetWindowId;
        if (id != null) {
          widget.services.activateWindow(id);
        }
      case FluentTaskbarClickKind.minimize:
        final id = decision.targetWindowId;
        if (id != null) {
          final target = allWindows.where((w) => w.objectId == id).firstOrNull;
          if (target != null) {
            ref.read(denialBridgeProvider).minimizeWindow(target);
          }
        }
    }
  }

  void _launchNewInstance(
    FluentTaskbarAppItem item,
    Map<String, LaunchableApplication> appByKey,
  ) {
    final app =
        appByKey[normalizeFluentTaskbarAppKey(item.appId)] ??
        appByKey[item.appId.toLowerCase()];
    if (app != null) {
      unawaited(widget.services.launchApplication(app.id));
    }
  }

  void _showTaskbarEmptyMenu(
    Offset globalPosition,
    List<String> currentPins,
    bool zh,
  ) {
    _dismissPreview();
    showBarMenu(
      ref: ref,
      panelId: 'taskbar.background_menu',
      at: globalPosition,
      minWidth: 204,
      entries: (ctx) => <BarMenuEntry>[
        BarMenuItem(
          label: zh ? '任务管理器' : 'Task Manager',
          icon: KitIcons.cpu,
          onSelected: () => unawaited(launchSystemTaskManager()),
        ),
        BarMenuItem(
          label: zh ? '任务栏设置' : 'Taskbar settings',
          icon: KitIcons.gear,
          onSelected: () => unawaited(
            shellActions.dispatch(
              const ShellActionEnvelope(
                id: 'dialog.open',
                params: <String, Object?>{'kind': 'settings', 'page': 'dock'},
              ),
            ),
          ),
        ),
        const BarMenuSeparator(),
        BarMenuItem(
          label: _alignLeft
              ? (zh ? '任务栏居中对齐' : 'Center taskbar alignment')
              : (zh ? '任务栏靠左对齐' : 'Left taskbar alignment'),
          icon: KitIcons.desktopcomputer,
          onSelected: () => _setAlignLeft(!_alignLeft, currentPins),
        ),
        BarMenuItem(
          label: zh ? '显示搜索框' : 'Show search box',
          checked: _showSearchPill,
          onSelected: () => _setShowSearchPill(!_showSearchPill, currentPins),
        ),
      ],
    );
  }

  void _showAppContextMenu({
    required FluentTaskbarAppItem item,
    required List<DenialWindow> openWindows,
    required Map<String, LaunchableApplication> appByKey,
    required List<String> currentPins,
    required bool zh,
  }) {
    _dismissPreview();
    final key = normalizeFluentTaskbarAppKey(item.appId);
    final appWindows = <DenialWindow>[
      for (final w in openWindows)
        if (normalizeFluentTaskbarAppKey(w.appId) == key) w,
    ];
    final launchable = appByKey[key] ?? appByKey[item.appId.toLowerCase()];
    final pinId = launchable != null && launchable.appId.trim().isNotEmpty
        ? launchable.appId.trim()
        : item.appId;

    showBarMenu(
      ref: ref,
      panelId: 'taskbar.app_menu.$key',
      anchor: _keyForApp(item.appId),
      minWidth: 216,
      entries: (ctx) => <BarMenuEntry>[
        BarMenuHeader(
          item.windowCount > 1
              ? '${item.title} (${item.windowCount})'
              : item.title,
        ),
        if (appWindows.isNotEmpty) ...<BarMenuEntry>[
          for (final w in appWindows)
            BarMenuItem(
              label: w.title.trim().isNotEmpty ? w.title.trim() : item.title,
              checked: item.windows.any(
                (r) => r.objectId == w.objectId && r.isActive && !r.isMinimized,
              ),
              onSelected: () => widget.services.activateWindow(w.objectId),
            ),
          const BarMenuSeparator(),
        ],
        if (launchable != null)
          BarMenuItem(
            label: zh ? '打开新窗口' : 'Open New Window',
            icon: KitIcons.macwindow,
            onSelected: () =>
                unawaited(widget.services.launchApplication(launchable.id)),
          ),
        BarMenuItem(
          label: item.isPinned
              ? (zh ? '从任务栏取消固定' : 'Unpin from Taskbar')
              : (zh ? '固定到任务栏' : 'Pin to Taskbar'),
          icon: item.isPinned ? KitIcons.minusCircle : KitIcons.plusCircle,
          onSelected: () =>
              _persistPins(toggleFluentTaskbarPin(currentPins, pinId)),
        ),
        if (appWindows.isNotEmpty) ...<BarMenuEntry>[
          const BarMenuSeparator(),
          BarMenuItem(
            label: appWindows.length > 1
                ? (zh
                      ? '关闭全部 ${appWindows.length} 个窗口'
                      : 'Close All ${appWindows.length} Windows')
                : (zh ? '关闭窗口' : 'Close Window'),
            icon: KitIcons.xmark,
            onSelected: () {
              final bridge = ref.read(denialBridgeProvider);
              for (final w in appWindows) {
                bridge.closeWindow(w);
              }
            },
          ),
        ],
      ],
    );
  }

  void _handleDesktopDrop(
    ApplicationDrop drop,
    Map<String, LaunchableApplication> appByKey,
    List<String> currentPins,
  ) {
    final stem = resolveFluentTaskbarDesktopDropAppId(drop.uris);
    if (stem == null) return;
    final matched = appByKey[stem.toLowerCase()];
    final canonicalId = matched != null && matched.appId.trim().isNotEmpty
        ? matched.appId.trim()
        : stem;
    _persistPins(pinFluentTaskbarApp(currentPins, canonicalId));
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    final accent = KitStyle.of(context).accent(theme);
    final zh = kitIsChinese(context);

    final winSnap = ref.watch(
      shellControllerProvider.select(_FluentTaskbarWindowSnapshot.fromState),
    );
    final apps = ref.watch(widget.services.applications);
    final trayItems = ref.watch(widget.services.trayItemIds);

    final appByKey = <String, LaunchableApplication>{};
    final appLabels = <String, String>{};
    for (final app in apps) {
      for (final rawKey in <String>[
        app.id.trim().toLowerCase(),
        app.appId.trim().toLowerCase(),
        normalizeFluentTaskbarAppKey(app.id),
        normalizeFluentTaskbarAppKey(app.appId),
      ]) {
        if (rawKey.isEmpty) continue;
        appByKey[rawKey] = app;
        appLabels[rawKey] = app.name;
      }
    }

    final openWindows = winSnap.openWindows;
    final windowRefs = winSnap.windowRefs;

    final effectivePins = _effectivePins(apps);
    _lastEffectivePins = effectivePins;
    _lastAppByKey = appByKey;
    final items = buildFluentTaskbarItems(
      pinnedAppIds: effectivePins,
      openWindows: windowRefs,
      appLabels: appLabels,
    );

    _lastZh = zh;
    _lastItems = items;
    final acrylicWash = dark
        ? const Color(0xFF202020).withValues(alpha: 0.72)
        : const Color(0xFFF3F3F3).withValues(alpha: 0.70);

    // The centered group is centred on the bar itself (as Windows 11 does),
    // yet still scrolls horizontally once pinned apps outgrow the free space.
    Widget buildMainStrip({required bool compact, required bool centerItems}) =>
        LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: centerItems
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: <Widget>[
                  _WindowsStartButton(
                    dark: dark,
                    ink: ink,
                    zh: zh,
                    onTap: () => _toggleSlot(
                      'launcherPanel',
                      fallbackActionId: 'omni_launcher.toggle',
                    ),
                    onSecondaryTap: () => _toggleSlot('launcherContextMenu'),
                  ),
                  if (_showSearchPill && !compact) ...<Widget>[
                    const SizedBox(width: 4),
                    const TaskbarSearchPillAtom(),
                  ],
                  const SizedBox(width: 4),
                  const TaskbarTaskViewAtom(),
                  if (_alignLeft && !compact) ...<Widget>[
                    const SizedBox(width: 4),
                    const TaskbarWidgetsButtonAtom(),
                  ],
                  const SizedBox(width: 4),
                  for (final item in items) ...<Widget>[
                    DecoratedBox(
                      decoration: _fileDropHoverAppId == item.appId
                          ? BoxDecoration(
                              color: accent.withValues(alpha: 0.28),
                              borderRadius: BorderRadius.circular(4),
                            )
                          : const BoxDecoration(),
                      child: _FluentTaskbarAppButton(
                        key: _keyForApp(item.appId),
                        item: item,
                        services: widget.services,
                        accent: accent,
                        dark: dark,
                        ink: ink,
                        onTap: () => _handleAppClick(item, openWindows, appByKey),
                        onMiddleTap: () {
                          _dismissPreview();
                          _launchNewInstance(item, appByKey);
                        },
                        onSecondaryTap: () => _showAppContextMenu(
                          item: item,
                          openWindows: openWindows,
                          appByKey: appByKey,
                          currentPins: effectivePins,
                          zh: zh,
                        ),
                        onHoverChanged: (entering) => _onButtonHover(item, entering),
                        onDragStarted: _dismissPreview,
                        onAcceptReorder: (sourceAppId) => _persistPins(
                          reorderFluentTaskbarPins(effectivePins, sourceAppId, item.appId),
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                  ],
                ],
              ),
            ),
          ),
        );

    final trayCluster = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (trayItems.isNotEmpty)
          ValueListenableBuilder<String?>(
            valueListenable: kitOpenPanel,
            builder: (context, openId, _) {
              final trayOpen = openId == kFluentTrayOverflowPanelId;
              return Pressable(
                key: _trayChevronKey,
                onTap: () {
                  _dismissPreview();
                  toggleFluentTrayOverflow(
                    ref: ref,
                    services: widget.services,
                    anchorKey: _trayChevronKey,
                    monitorId: KitModPanelScope.of(context).output?.monitorId,
                  );
                },
                scale: 0.94,
                wash: true,
                shape: BorderRadius.circular(4),
                semanticLabel: zh
                    ? '显示隐藏的系统托盘图标'
                    : 'Show hidden tray icons',
                child: Container(
                  width: 28,
                  height: 38,
                  decoration: BoxDecoration(
                    color: trayOpen
                        ? ink.withValues(alpha: dark ? 0.14 : 0.09)
                        : null,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Center(
                    child: AnimatedRotation(
                      duration: const Duration(milliseconds: 160),
                      curve: const Cubic(0.1, 0.9, 0.2, 1.0),
                      turns: trayOpen ? 0.5 : 0.0,
                      child: Icon(
                        KitIcons.chevronUp,
                        size: 13,
                        color: ink.withValues(alpha: 0.80),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        const TaskbarImeAtom(),
        const SizedBox(width: 2),
        TaskbarQuickPillAtom(services: widget.services),
        const SizedBox(width: 2),
        const TaskbarClockStackedAtom(),
        const SizedBox(width: 2),
        const TaskbarShowDesktopAtom(),
      ],
    );

    return RepaintBoundary(
      child: ApplicationDropTarget(
        mimeTypes: const <String>['text/uri-list'],
        onDrop: (drop) => _handleDesktopDrop(drop, appByKey, effectivePins),
        builder: (context, fileDropHovered) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onSecondaryTapUp: (details) =>
            _showTaskbarEmptyMenu(details.globalPosition, effectivePins, zh),
        child: Container(
          key: _barKey,
          height: 48,
          decoration: BoxDecoration(
            color: acrylicWash,
            border: Border(
              top: BorderSide(
                color: (fileDropHovered || _crossDragHovered)
                    ? accent.withValues(alpha: 0.85)
                    : (dark
                          ? const Color(0xFFFFFFFF).withValues(alpha: 0.09)
                          : const Color(0xFF000000).withValues(alpha: 0.09)),
                width: (fileDropHovered || _crossDragHovered) ? 1.5 : 1.0,
              ),
            ),
          ),
          padding: const EdgeInsets.only(left: 10, right: 2),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final barW = constraints.maxWidth;
              if (barW > 0 && barW < 820) {
                final hideSearch = barW < 680;
                return Row(
                  children: <Widget>[
                    Expanded(
                      child: ClipRect(
                        child: buildMainStrip(
                          compact: hideSearch,
                          centerItems: false,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    trayCluster,
                  ],
                );
              }
              return Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  if (!_alignLeft)
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: TaskbarWidgetsButtonAtom(),
                    ),
                  Padding(
                    padding: _alignLeft
                        ? const EdgeInsets.only(left: 10, right: 240)
                        : const EdgeInsets.symmetric(horizontal: 236),
                    child: Align(
                      alignment: _alignLeft
                          ? Alignment.centerLeft
                          : Alignment.center,
                      child: ClipRect(
                        child: buildMainStrip(
                          compact: false,
                          centerItems: true,
                        ),
                      ),
                    ),
                  ),
                  Align(alignment: Alignment.centerRight, child: trayCluster),
                ],
              );
            },
          ),
        ),
      ),
      ),
    );
  }
}

/// Value-compared slice of [ShellState] for the Windows 11 taskbar.
///
/// Ignores transient window geometry (`bounds` / `surface`) so 120Hz window
/// dragging and resizing never rebuild the taskbar surface.
final class _FluentTaskbarWindowSnapshot {
  const _FluentTaskbarWindowSnapshot({
    required this.activeWindowId,
    required this.openWindows,
    required this.windowRefs,
  });

  factory _FluentTaskbarWindowSnapshot.fromState(ShellState state) {
    final activeId = state.foregroundWindow?.objectId;
    final open = <DenialWindow>[
      for (final w in state.openAppWindows)
        if (w.isUserApp) w,
    ];
    final refs = <FluentTaskbarWindowRef>[
      for (final w in open)
        FluentTaskbarWindowRef(
          objectId: w.objectId,
          appId: w.appId,
          title: w.title,
          isActive: w.objectId == activeId,
          isMinimized: w.minimized,
          wantsAttention: w.wantsAttention,
        ),
    ];
    return _FluentTaskbarWindowSnapshot(
      activeWindowId: activeId,
      openWindows: open,
      windowRefs: refs,
    );
  }

  final int? activeWindowId;
  final List<DenialWindow> openWindows;
  final List<FluentTaskbarWindowRef> windowRefs;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! _FluentTaskbarWindowSnapshot) return false;
    if (activeWindowId != other.activeWindowId ||
        windowRefs.length != other.windowRefs.length) {
      return false;
    }
    for (var i = 0; i < windowRefs.length; i++) {
      final a = windowRefs[i];
      final b = other.windowRefs[i];
      if (a.objectId != b.objectId ||
          a.appId != b.appId ||
          a.title != b.title ||
          a.isActive != b.isActive ||
          a.isMinimized != b.isMinimized ||
          a.wantsAttention != b.wantsAttention) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(activeWindowId, windowRefs.length);
}

class _WindowsStartButton extends StatelessWidget {
  const _WindowsStartButton({
    required this.dark,
    required this.ink,
    required this.zh,
    required this.onTap,
    required this.onSecondaryTap,
  });

  final bool dark;
  final Color ink;
  final bool zh;
  final VoidCallback onTap;
  final VoidCallback onSecondaryTap;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: kitOpenPanel,
      builder: (context, openId, _) {
        final active = openId == 'windows.start_menu';
        return Listener(
          onPointerDown: (event) {
            if (event.kind == PointerDeviceKind.mouse &&
                event.buttons == kSecondaryMouseButton) {
              onSecondaryTap();
            }
          },
          child: Pressable(
            onTap: onTap,
            scale: 0.88,
            wash: true,
            shape: BorderRadius.circular(4),
            semanticLabel:
                zh ? '开始菜单（右键打开 Win+X）' : 'Start (right-click for Win+X)',
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: active
                    ? (dark
                          ? const Color(0xFFFFFFFF).withValues(alpha: 0.11)
                          : const Color(0xFFFFFFFF).withValues(alpha: 0.72))
                    : null,
                borderRadius: BorderRadius.circular(4),
                border: active
                    ? Border.all(
                        color: ink.withValues(alpha: dark ? 0.10 : 0.08),
                        width: 0.7,
                      )
                    : null,
              ),
              child: const Center(
                child: SizedBox.square(
                  dimension: 20,
                  child: CustomPaint(painter: _FluentStartLogoPainter()),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Iconic Windows 11 4-pane cyan-to-azure gradient Start logo.
class _FluentStartLogoPainter extends CustomPainter {
  const _FluentStartLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 1.5;
    final cell = (size.width - gap) / 2;
    const shaderColors = <Color>[
      Color(0xFF4CC2FF),
      Color(0xFF1AA3EA),
      Color(0xFF0078D4),
      Color(0xFF005FB8),
    ];
    final paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: shaderColors,
      ).createShader(Offset.zero & size);
    final offsets = <Offset>[
      Offset.zero,
      Offset(cell + gap, 0),
      Offset(0, cell + gap),
      Offset(cell + gap, cell + gap),
    ];
    for (final o in offsets) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          o & Size(cell, cell),
          const Radius.circular(1.1),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_FluentStartLogoPainter oldDelegate) => false;
}

class _FluentTaskbarAppButton extends StatefulWidget {
  const _FluentTaskbarAppButton({
    required this.item,
    required this.services,
    required this.accent,
    required this.dark,
    required this.ink,
    required this.onTap,
    required this.onMiddleTap,
    required this.onSecondaryTap,
    required this.onHoverChanged,
    required this.onDragStarted,
    required this.onAcceptReorder,
    super.key,
  });

  final FluentTaskbarAppItem item;
  final ShellServices services;
  final Color accent;
  final bool dark;
  final Color ink;
  final VoidCallback onTap;
  final VoidCallback onMiddleTap;
  final VoidCallback onSecondaryTap;
  final ValueChanged<bool> onHoverChanged;
  final VoidCallback onDragStarted;
  final ValueChanged<String> onAcceptReorder;

  @override
  State<_FluentTaskbarAppButton> createState() =>
      _FluentTaskbarAppButtonState();
}

class _FluentTaskbarAppButtonState extends State<_FluentTaskbarAppButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final dark = widget.dark;
    final ink = widget.ink;
    final accent = widget.accent;
    final attentionColor = const Color(0xFFFFB900);

    final activeCardFill = dark
        ? const Color(0xFFFFFFFF).withValues(alpha: _hovered ? 0.13 : 0.095)
        : const Color(0xFFFFFFFF).withValues(alpha: _hovered ? 0.88 : 0.72);
    final hoverFill = dark
        ? const Color(0xFFFFFFFF).withValues(alpha: 0.075)
        : const Color(0xFFFFFFFF).withValues(alpha: 0.56);

    final bg = item.wantsAttention
        ? attentionColor.withValues(alpha: dark ? 0.24 : 0.20)
        : item.isActive
        ? activeCardFill
        : (_hovered ? hoverFill : null);
    final border = (item.isActive || _hovered)
        ? Border.all(
            color: dark
                ? const Color(0xFFFFFFFF).withValues(
                    alpha: item.isActive ? 0.11 : 0.07,
                  )
                : const Color(0xFF000000).withValues(
                    alpha: item.isActive ? 0.085 : 0.055,
                  ),
            width: 0.7,
          )
        : null;
    final pillWidth = item.isActive
        ? 16.0
        : item.wantsAttention
        ? 12.0
        : (_hovered ? 10.0 : 6.0);
    final pillColor = item.wantsAttention
        ? attentionColor
        : item.isActive
        ? accent
        : ink.withValues(alpha: dark ? 0.50 : 0.44);

    final coreTile = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
        border: border,
      ),
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          SizedBox.square(
            dimension: 24,
            child: widget.services.buildApplicationIcon(context, item.appId),
          ),
          if (item.isRunning)
            Positioned(
              bottom: 2.0,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: pillWidth,
                height: 3,
                decoration: BoxDecoration(
                  color: pillColor,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
        ],
      ),
    );

    // Authentic Windows 11 multi-window stacked rear card sliver.
    final buttonTile = item.windowCount > 1
        ? SizedBox(
            width: 43,
            height: 40,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Positioned(
                  right: 0,
                  top: 2,
                  bottom: 2,
                  width: 8,
                  child: Container(
                    decoration: BoxDecoration(
                      color: dark
                          ? const Color(0xFFFFFFFF).withValues(alpha: 0.06)
                          : const Color(0xFFFFFFFF).withValues(alpha: 0.48),
                      borderRadius: const BorderRadius.horizontal(
                        right: Radius.circular(4),
                      ),
                      border: Border.all(
                        color: ink.withValues(alpha: dark ? 0.12 : 0.09),
                        width: 0.7,
                      ),
                    ),
                  ),
                ),
                Positioned(left: 0, top: 0, child: coreTile),
              ],
            ),
          )
        : coreTile;

    final interactive = MouseRegion(
      onEnter: (_) {
        setState(() => _hovered = true);
        widget.onHoverChanged(true);
      },
      onExit: (_) {
        setState(() => _hovered = false);
        widget.onHoverChanged(false);
      },
      child: Listener(
        onPointerDown: (event) {
          if (event.kind != PointerDeviceKind.mouse) return;
          if (event.buttons == kMiddleMouseButton) {
            widget.onMiddleTap();
          } else if (event.buttons == kSecondaryMouseButton) {
            widget.onSecondaryTap();
          }
        },
        child: Pressable(
          onTap: widget.onTap,
          scale: 0.92,
          wash: false,
          shape: BorderRadius.circular(4),
          semanticLabel: item.windowCount > 1
              ? '${item.title} (${item.windowCount})'
              : item.title,
          semanticSelected: item.isActive,
          child: buttonTile,
        ),
      ),
    );

    return DragTarget<String>(
      onWillAcceptWithDetails: (details) =>
          details.data.toLowerCase() != item.appId.toLowerCase(),
      onAcceptWithDetails: (details) => widget.onAcceptReorder(details.data),
      builder: (context, candidateData, _) {
        final dropHighlighted = candidateData.isNotEmpty;
        return Stack(
          alignment: Alignment.centerLeft,
          children: <Widget>[
            Draggable<String>(
              data: item.appId,
              dragAnchorStrategy: pointerDragAnchorStrategy,
              onDragStarted: widget.onDragStarted,
              feedback: Opacity(
                opacity: 0.88,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: ink.withValues(alpha: dark ? 0.24 : 0.14),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Center(
                    child: SizedBox.square(
                      dimension: 24,
                      child: widget.services.buildApplicationIcon(
                        context,
                        item.appId,
                      ),
                    ),
                  ),
                ),
              ),
              childWhenDragging: Opacity(opacity: 0.35, child: buttonTile),
              child: interactive,
            ),
            if (dropHighlighted)
              Positioned(
                left: 0,
                top: 7,
                bottom: 7,
                child: Container(
                  width: 2.5,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
