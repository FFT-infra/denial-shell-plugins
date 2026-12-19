import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/surfaces.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_flutter_sdk/wallpaper.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_services/tray_names.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../active_window.dart';
import '../bar_button.dart' show BarButton;
import '../bar_ground.dart';
import '../bar_menu.dart' show showBarMenu;
import '../bar_panel.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../bar_status_menus.dart';
import '../bar_tokens.dart';
import '../bar_wallpaper_strip.dart';
import '../island/island_skin.dart';
import '../tray_fold_bar.dart' show canonicalTrayItemKey;
import '../workspaces.dart';
import 'bar_backdrop_live_sampler.dart';
import 'bar_hosted_parts.dart';
import 'bar_popover_launcher.dart';
import 'bar_runtime_bridge.dart';
import 'bar_strip_builders.dart';
import 'bar_strip_chrome.dart';
import 'bar_strip_hooks.dart';
import 'bar_strip_instance_resolver.dart';
import 'shell_manifest_work_area.dart';

/// Clearance outside the bar body reserved for its drop shadow.
const double barShadowExtent = BarTokens.shadowExtent;

/// Declarative menu bar strip surface rendered inside [ShellLayerHost] via the
/// `bar.strip` atom. Multiple instances may coexist cleanly across outputs or
/// stacked edges, isolated by [surfaceId].
class BarStripSurface extends ConsumerStatefulWidget {
  const BarStripSurface({
    required this.monitorId,
    required this.environment,
    required this.services,
    this.surfaceId = 'primary',
    this.surface,
    super.key,
  });

  final int monitorId;
  final ShellSurfaceEnvironment environment;
  final ShellServices services;
  final String surfaceId;
  final ShellSurfaceSpec? surface;

  @override
  ConsumerState<BarStripSurface> createState() => _BarStripSurfaceState();
}

class _BarStripSurfaceState extends ConsumerState<BarStripSurface>
    with BarPopoverLauncher<BarStripSurface> {
  final GlobalKey _barStripKey = GlobalKey();
  final Map<(int, int, String), GlobalKey> _slotKeyPool =
      <(int, int, String), GlobalKey>{};
  final ValueNotifier<double> _islandReserved = ValueNotifier<double>(58);
  final ValueNotifier<int> _islandToggleSignal = ValueNotifier<int>(0);
  final Map<String, List<DateTime>> _trayAttentionEvents =
      <String, List<DateTime>>{};
  Set<String> _lastTrayIds = const <String>{};
  int? _lastForegroundWindowId;
  bool _reserveQueued = false;
  bool _hidden = false;
  final Set<int> _overPlates = <int>{};
  bool get _overBar => _overPlates.isNotEmpty;
  bool _overIsland = false;
  bool _overSensor = false;
  Timer? _hideTimer;
  Timer? _revealTimer;
  BarRuntimeHooks? _runtimeHooks;
  LiveBarBackdropUpdate? _liveBackdrop;

  void _onLiveBackdropChanged(LiveBarBackdropUpdate? update) {
    if (!mounted) return;
    if (_liveBackdrop?.signature == update?.signature) return;
    setState(() => _liveBackdrop = update);
  }

  bool get _isPrimaryBar =>
      widget.surface == null || widget.surface!.slot == 'primaryBar';

  @override
  ShellServices get barServices => widget.services;
  @override
  ShellSurfaceEnvironment get barEnvironment => widget.environment;
  @override
  int get barMonitorId => widget.monitorId;
  @override
  String get traySurfaceId => widget.surfaceId;

  BarStripResolvedInstance _resolveCurrentInstance(BarSettings baseSettings) {
    final activeMonitorId = ref.watch(
      shellControllerProvider.select((s) => s.foregroundWindow?.monitorId),
    );
    return resolveBarStripInstance(
      surfaceId: widget.surfaceId,
      surface: widget.surface,
      outputName: widget.environment.output.name,
      isMainOutput: widget.environment.isMainOutput,
      monitorId: widget.monitorId,
      activeMonitorId: activeMonitorId,
      baseSettings: baseSettings,
      layout: widget.environment.settings.layout,
      isOverrideActive: shellManifestRegistry.activeOverrideId != null,
    );
  }

  BarStripResolvedInstance _readCurrentInstance() {
    final baseSettings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    final activeMonitorId = ref.read(shellControllerProvider).foregroundWindow?.monitorId;
    return resolveBarStripInstance(
      surfaceId: widget.surfaceId,
      surface: widget.surface,
      outputName: widget.environment.output.name,
      isMainOutput: widget.environment.isMainOutput,
      monitorId: widget.monitorId,
      activeMonitorId: activeMonitorId,
      baseSettings: baseSettings,
      layout: widget.environment.settings.layout,
      isOverrideActive: shellManifestRegistry.activeOverrideId != null,
    );
  }

  @override
  PanelEdge get barSide => _readCurrentInstance().side;

  @override
  double get barBodyHeight {
    final inst = _readCurrentInstance();
    final margin =
        inst.settings.shape == BarShape.strip ? 0.0 : inst.settings.edgeMargin;
    return margin + math.max(BarTokens.height, inst.thickness - margin * 2);
  }

  void _shellChanged() {
    if (!mounted) return;
    setState(() {});
    _syncReservation();
  }

  void _panelChanged() {
    if (!mounted) return;
    setState(() {});
    if (kitOpenPanelForMonitor(widget.monitorId) == null) _hover();
  }

  void _wallpaperStripChanged() {
    if (mounted) setState(() {});
  }

  void _syncReservation() {
    if (!_isPrimaryBar || !widget.environment.isMainOutput || _reserveQueued) {
      return;
    }
    _reserveQueued = true;
    scheduleMicrotask(() {
      _reserveQueued = false;
      if (!mounted) return;
      shellManifestWorkArea.sync(ref, widget.environment.settings.layout);
    });
  }

  Rect _barStripRect(BarStripResolvedInstance resolved) {
    final bounds =
        ref.read(widget.services.monitorBounds(widget.monitorId)) ??
        widget.environment.output.logicalRect;
    return ShellSurfacePlacement.edgeBounds(
      bounds,
      resolved.side,
      resolved.thickness,
    );
  }

  bool _autoHideActiveFor(BarStripResolvedInstance resolved) {
    final mode = resolved.settings.barAutoHideMode;
    if (mode == BarAutoHideMode.never) return false;
    if (mode == BarAutoHideMode.always) return true;
    final shell = ref.read(shellControllerProvider);
    final activeSpace =
        ref.read(widget.services.workspace(widget.monitorId)).active;
    final barRect = toBarAutoHideRect(_barStripRect(resolved));
    final activeWindowId = mode == BarAutoHideMode.dodgeActive
        ? activeBarApp(watch: false)?.id
        : null;
    return evaluateBarAutoHide(
      mode: mode,
      windows: shell.openAppWindows.map(toBarAutoHideWindow),
      activeWindowId: activeWindowId,
      monitorId: widget.monitorId,
      activeWorkspace: activeSpace,
      barRect: barRect,
    );
  }

  bool get _autoHide => _autoHideActiveFor(_readCurrentInstance());

  void _armHide([Duration? after, bool touch = false]) {
    _hideTimer?.cancel();
    _hideTimer = null;
    final resolved = _readCurrentInstance();
    if (!_autoHideActiveFor(resolved) || _hidden) return;
    final settings = resolved.settings;
    final delay = after ??
        (touch
            ? Duration(milliseconds: math.max(4000, settings.barHideDelayMs))
            : settings.barHideDelay);
    _hideTimer = Timer(delay, () {
      _hideTimer = null;
      if (!mounted || !_autoHide) return;
      if (_overBar ||
          _overIsland ||
          _overSensor ||
          kitOpenPanelForMonitor(widget.monitorId) != null) {
        return;
      }
      setState(() => _hidden = true);
    });
  }

  void _reveal({bool touch = false}) {
    _revealTimer?.cancel();
    _revealTimer = null;
    if (!_hidden) return;
    final settings = _readCurrentInstance().settings;
    void show() {
      if (!mounted) return;
      setState(() => _hidden = false);
      if (touch) _armHide(null, true);
    }

    if (touch || settings.barRevealDelayMs <= 0) {
      show();
    } else {
      _revealTimer = Timer(settings.barRevealDelay, show);
    }
  }

  void _hover() {
    if (_overBar || _overIsland) {
      _hideTimer?.cancel();
      _hideTimer = null;
    } else if (_overSensor) {
      _reveal();
    } else {
      _revealTimer?.cancel();
      _revealTimer = null;
      _armHide();
    }
  }

  void _stepWorkspace(int delta) {
    final status = ref.read(widget.services.workspace(widget.monitorId));
    if (status.count <= 0) return;
    final settings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    var next = status.active + delta;
    if (next < 1) {
      next = settings.workspaceScrollWrap ? status.count : 1;
    } else if (next > status.count) {
      next = settings.workspaceScrollWrap ? 1 : status.count;
    }
    if (next != status.active) {
      widget.services.switchWorkspace(
        monitorId: widget.monitorId,
        workspaceId: next,
      );
    }
  }

  void _registerRuntimeHooks() {
    if (!_isPrimaryBar) return;
    final hooks = createBarStripRuntimeHooks(
      ref: ref,
      contextOf: () => context,
      monitorId: widget.monitorId,
      surfaceId: widget.surfaceId,
      services: widget.services,
      volumeKey: barVolumeKey,
      controlCenterKey: barControlCenterKey,
      workspacesKey: barWorkspacesKey,
      systemKey: barSystemKey,
      clockKey: barClockKey,
      wifiKey: barWifiKey,
      bluetoothKey: barBluetoothKey,
      batteryKey: barBatteryKey,
      clipboardKey: barClipboardKey,
      barSideOf: () => barSide,
      barBodyHeightOf: () => barBodyHeight,
      openPanelIdOf: () => barOpenPanelId,
      onOpenAbout: openAboutDialog,
      onOpenSettings: openBarSettings,
      onOpenSlot: openDeclarativeSlot,
      onOpenClock: openClockPanel,
      onOpenWifi: openWifiPopover,
      onOpenBluetooth: openBluetoothPopover,
      onOpenVolume: openVolumePopover,
      onOpenBattery: openBatteryPopover,
      onOpenClipboard: openClipboardPopover,
      onOpenSystemMenu: openSystemMenu,
      onOpenTraySearch: openTraySearchPanel,
      buildStatusCluster: buildStatusCluster,
      onToggleIsland: () => _islandToggleSignal.value++,
    );
    _runtimeHooks = hooks;
    BarRuntimeBridge.register(widget.monitorId, hooks);
  }

  VoidCallback? _surfacePressTarget(Offset position) => null;

  VoidCallback? _surfaceSecondaryPressTarget(Offset position) {
    if (!mounted || _hidden) return null;
    final mode = shellSurfaceRuntime.effectiveBarMode(
      dockEnabled: kitDockEnabled.value,
    );
    if (mode != KitBarMode.shown) return null;
    final stripRect = kitSceneRect(_barStripKey);
    if (stripRect == null || !stripRect.contains(position)) return null;
    if (BarButton.secondaryTargetAt(position) != null) return null;
    if (kitOpenPanelForMonitor(widget.monitorId) == 'context') return null;
    return () => showBarMenu(
      ref: ref,
      panelId: 'context',
      at: position,
      entries: (ctx) => buildBarStripContextMenu(
        ctx,
        monitorId: widget.monitorId,
        onOpenBarSettings: openBarSettings,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    kitOpenPanel.addListener(_panelChanged);
    shellSurfaceRuntime.addListener(_shellChanged);
    shellSurfaceRuntime.barModeState.addListener(_shellChanged);
    shellSurfaceRuntime.dockRuntime().addListener(_shellChanged);
    kitDockEnabled.addListener(_shellChanged);
    kitShellScale.addListener(_shellChanged);
    kitDesktopEditMode.addListener(_shellChanged);
    kitBarMonitorScope.addListener(_shellChanged);
    kitBarMonitorOverrides.addListener(_shellChanged);
    kitIslandMonitorOverrides.addListener(_shellChanged);
    kitMonitorSyncEnabled.addListener(_shellChanged);
    shellSurfaceInstances.addListener(_shellChanged);
    BarWallpaperStripCache.addListener(_wallpaperStripChanged);
    registerKitPressTarget(
      'bar_strip:${widget.monitorId}:${widget.surfaceId}',
      _surfacePressTarget,
    );
    registerKitPressTarget(
      'bar_strip:${widget.monitorId}:${widget.surfaceId}',
      _surfaceSecondaryPressTarget,
      secondary: true,
    );
    _registerRuntimeHooks();
    _syncReservation();
  }

  @override
  void didUpdateWidget(covariant BarStripSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.surfaceId != widget.surfaceId ||
        oldWidget.monitorId != widget.monitorId) {
      unregisterKitPressTarget(
        'bar_strip:${oldWidget.monitorId}:${oldWidget.surfaceId}',
      );
      unregisterKitPressTarget(
        'bar_strip:${oldWidget.monitorId}:${oldWidget.surfaceId}',
        secondary: true,
      );
      registerKitPressTarget(
        'bar_strip:${widget.monitorId}:${widget.surfaceId}',
        _surfacePressTarget,
      );
      registerKitPressTarget(
        'bar_strip:${widget.monitorId}:${widget.surfaceId}',
        _surfaceSecondaryPressTarget,
        secondary: true,
      );
    }
    if (oldWidget.environment.settings.layout !=
            widget.environment.settings.layout ||
        oldWidget.environment.isMainOutput != widget.environment.isMainOutput ||
        oldWidget.monitorId != widget.monitorId) {
      if (_runtimeHooks != null) {
        BarRuntimeBridge.unregister(oldWidget.monitorId, _runtimeHooks!);
      }
      _registerRuntimeHooks();
      _syncReservation();
    }
  }

  @override
  void dispose() {
    if (_runtimeHooks != null) {
      BarRuntimeBridge.unregister(widget.monitorId, _runtimeHooks!);
      _runtimeHooks = null;
    }
    unregisterKitPressTarget(
      'bar_strip:${widget.monitorId}:${widget.surfaceId}',
    );
    unregisterKitPressTarget(
      'bar_strip:${widget.monitorId}:${widget.surfaceId}',
      secondary: true,
    );
    _hideTimer?.cancel();
    _revealTimer?.cancel();
    kitOpenPanel.removeListener(_panelChanged);
    shellSurfaceRuntime.removeListener(_shellChanged);
    shellSurfaceRuntime.barModeState.removeListener(_shellChanged);
    shellSurfaceRuntime.dockRuntime().removeListener(_shellChanged);
    kitDockEnabled.removeListener(_shellChanged);
    kitShellScale.removeListener(_shellChanged);
    kitDesktopEditMode.removeListener(_shellChanged);
    kitBarMonitorScope.removeListener(_shellChanged);
    kitBarMonitorOverrides.removeListener(_shellChanged);
    kitIslandMonitorOverrides.removeListener(_shellChanged);
    kitMonitorSyncEnabled.removeListener(_shellChanged);
    shellSurfaceInstances.removeListener(_shellChanged);
    BarWallpaperStripCache.removeListener(_wallpaperStripChanged);
    _islandReserved.dispose();
    _islandToggleSignal.dispose();
    _slotKeyPool.clear();
    super.dispose();
  }

  void _syncTrayAttention(BarSettings settings) {
    if (settings.traySurfaceAttentionItems && settings.showTray) {
      final trayIdsList = ref.watch(widget.services.trayItemIds);
      final currentSet = trayIdsList.toSet();
      if (_lastTrayIds.isNotEmpty) {
        final now = DateTime.now();
        final cutoff = now.subtract(const Duration(seconds: 6));
        trayNames.resolve(trayIdsList);
        final hiddenOrAlways = <String>{
          ...settings.trayHidden.map(canonicalTrayItemKey),
          ...settings.trayAlwaysHidden.map(canonicalTrayItemKey),
        };
        final changedIds = <String>{
          ...currentSet.difference(_lastTrayIds),
          ..._lastTrayIds.difference(currentSet),
        };
        for (final id in changedIds) {
          final key = canonicalTrayItemKey(trayNames.of(id).key);
          final isHidden = hiddenOrAlways.contains(key) ||
              (settings.collapseItems && !settings.trayShown.contains(key));
          if (!isHidden) continue;
          final list = _trayAttentionEvents.putIfAbsent(key, () => <DateTime>[])
            ..removeWhere((t) => t.isBefore(cutoff))
            ..add(now);
          if (list.length >= 3) {
            final sec = math.max(6, settings.trayTempShowSeconds);
            scheduleMicrotask(
              () => shellSurfaceRuntime
                  .trayState(widget.surfaceId)
                  .tempShow(key, sec),
            );
          }
        }
      }
      _lastTrayIds = currentSet;
    } else {
      _lastTrayIds = const <String>{};
      if (_trayAttentionEvents.isNotEmpty) _trayAttentionEvents.clear();
    }
  }

  void _watchAutoHideWindows(BarStripResolvedInstance resolved) =>
      watchBarStripAutoHideWindows(
        ref: ref,
        services: widget.services,
        monitorId: widget.monitorId,
        settings: resolved.settings,
        barStripRect: _barStripRect(resolved),
      );

  @override
  Widget build(BuildContext context) {
    final baseSettings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final resolved = _resolveCurrentInstance(baseSettings);
    if (resolved.hidden) return const SizedBox.shrink();
    final settings = resolved.settings;
    final side = resolved.side;
    final horizontal = side.isHorizontal;
    final thickness = resolved.thickness;
    final attached = settings.shape == BarShape.strip;
    final margin = attached ? 0.0 : settings.edgeMargin;
    final bodyHeight = math.max(BarTokens.height, thickness - margin * 2);

    final fgId = ref.watch(
      shellControllerProvider.select((s) => s.foregroundWindow?.objectId),
    );
    if (_lastForegroundWindowId != null && _lastForegroundWindowId != fgId) {
      scheduleMicrotask(shellSurfaceRuntime.notifyTrayFocusChanged);
    }
    _lastForegroundWindowId = fgId;
    _syncTrayAttention(settings);
    _watchAutoHideWindows(resolved);

    final theme = context.shellTheme;
    final wallpaper = ref.watch(wallpaperAccentProvider).color;
    BarWallpaperStripCache.seedFallback(wallpaper.toARGB32());
    final wallAssign = ref.watch(
      wallpaperControllerProvider.select((s) => s.assignment),
    );
    final outName = widget.environment.output.name;
    final sceneSize = MediaQuery.sizeOf(context);
    final wallpaperStripSample = BarWallpaperStripCache.sampleFor(
      resource: wallAssign.forOutput(outName),
      alignment: wallAssign.alignmentForOutput(outName),
      darkness: wallAssign.outputDarknessOverrides[outName] ??
          wallAssign.allDarkness,
      zoom: wallAssign.zoomForOutput(outName),
      side: side,
      aspectRatio: sceneSize.height > 0 ? sceneSize.width / sceneSize.height : 1.5,
      outputName: outName,
    );
    final liveUpdate = settings.inkMode == BarInkMode.auto
        ? _liveBackdrop
        : null;
    final stripSample = liveUpdate?.stripSample ?? wallpaperStripSample;
    final style = KitStyle.of(context);
    final ink = (liveUpdate?.liveInk != null && settings.ground == BarGround.none)
        ? liveUpdate!.liveInk!
        : BarGroundLayer.inkFor(
            wallpaper,
            settings,
            theme,
            archetype: style.archetype,
            stripSample: stripSample,
            style: style,
          );
    final zones = settings.zones;
    final mode = _isPrimaryBar
        ? shellSurfaceRuntime.effectiveBarMode(dockEnabled: kitDockEnabled.value)
        : KitBarMode.shown;
    final density = style.density.clamp(0.75, 1.35);
    final gap = settings.partGap * density * (settings.barCompactMode ? 0.55 : 1.0);
    final workspaceInIsland = settings.workspacesInIsland;
    final workspaceStatus = ref.watch(widget.services.workspace(widget.monitorId));
    final workspaceEnabled = ref.watch(widget.services.workspacesEnabled);
    final islandWorkspaceWidth = workspaceEnabled && workspaceStatus.count > 0
        ? workspacesExtent(
                workspaceStatus.count,
                settings.workspaceStyle,
                gnome: style.usesWideActiveWorkspaceDot && horizontal,
              ) +
              4.0
        : 0.0;

    void clockTap() => openClockPanel(settings);
    final statusPartOpts = settings.partOptionsFor(BarPart.status);
    final statusSpacing = statusPartOpts['compact'] == true
        ? 2.0
        : ((statusPartOpts['spacing'] as num?)?.toDouble().clamp(0.0, 16.0) ??
              (settings.barCompactMode ? math.min(gap, 3.0) : gap));
    final status = buildStatusCluster(
      settings: statusSettingsFor(settings, statusPartOpts),
      ink: ink,
      crossExtent: bodyHeight,
      spacing: statusSpacing,
    );
    final builtIsland = buildBarStripEmbeddedIsland(
      context: context,
      settings: settings,
      side: side,
      bodyHeight: bodyHeight,
      islandHeightOverride: resolved.islandHeightOverride,
      mode: mode,
      services: widget.services,
      monitorId: widget.monitorId,
      islandReserved: _islandReserved,
      toggleSignal: _islandToggleSignal,
      workspaceInIsland: workspaceInIsland,
      islandWorkspaceWidth: islandWorkspaceWidth,
      onControlCenter: status.onControlCenter,
      onClockTap: clockTap,
      dateLabelFor: (ctx, now) => dateLabelFor(ctx, settings, now),
      buildWorkspaces: () => BarWorkspaces(
        services: widget.services,
        monitorId: widget.monitorId,
        ink: IslandSkin.of(
          context,
          notch: settings.islandNotch && side == PanelEdge.top,
        ).ink,
        settings: workspaceSettingsFor(
          settings,
          settings.partOptionsFor(BarPart.workspaces),
        ),
        side: side,
        barHeight: bodyHeight,
      ),
    );
    final island = builtIsland.island;
    final islandHeight = builtIsland.islandHeight;

    if (mode != KitBarMode.shown) {
      _hideTimer?.cancel();
      _hideTimer = null;
      _hidden = false;
      _overPlates.clear();
      if (island == null || mode == KitBarMode.hidden) {
        return const SizedBox.shrink();
      }
      return Stack(
        children: <Widget>[
          Positioned(
            left: 0,
            right: 0,
            top: settings.islandNotch && side == PanelEdge.top
                ? 0
                : margin + (bodyHeight - islandHeight) / 2,
            child: Align(alignment: Alignment.topCenter, child: island),
          ),
        ],
      );
    }

    final autoHideActive = _autoHideActiveFor(resolved);
    if (!autoHideActive) {
      _hideTimer?.cancel();
      _hideTimer = null;
      _revealTimer?.cancel();
      _revealTimer = null;
      _hidden = false;
    } else if (!_hidden &&
        !_overBar &&
        !_overIsland &&
        !_overSensor &&
        kitOpenPanelForMonitor(widget.monitorId) == null &&
        _hideTimer == null) {
      _armHide();
    }

    final builders = buildBarPartBuilderMap(
      ref: ref,
      services: widget.services,
      settings: settings,
      style: style,
      monitorId: widget.monitorId,
      side: side,
      bodyHeight: bodyHeight,
      surfaceId: widget.surfaceId,
      openPanelId: barOpenPanelId,
      status: status,
      loneStatus: zones.loneStatusItems,
      clockIn: (part) => BarClockPart(
        clockKey: barClockKey,
        services: widget.services,
        settings: settings,
        options: part.options,
        ink: part.ink,
        vertical: !horizontal,
        crossExtent: bodyHeight,
        open: barOpenPanelId == 'clock',
        secondaryOpen: barOpenPanelId == 'status-item-menu:clock',
        onTap: clockTap,
        onSecondaryTapAt: (pos) => showClockContextMenu(
          ref: ref,
          at: pos,
          vertical: !horizontal,
          onOpenClockSettings: () => openBarSettings(pageId: 'bar#items'),
          onOpenBarSettings: openBarSettings,
        ),
        resolveParts: (ctx, now) => clockPartsFor(
          ctx,
          settings: settings,
          now: now,
          options: part.options,
        ),
      ),
      islandReserved: _islandReserved,
      systemKey: barSystemKey,
      workspacesKey: barWorkspacesKey,
      appKey: barAppKey,
      windowTitleKey: barWindowTitleKey,
      caffeineKey: barCaffeineKey,
      vitalsKey: barVitalsKey,
      clipboardKey: barClipboardKey,
      workspaceSettingsFor: workspaceSettingsFor,
      onSystemMenu: openSystemMenu,
      onOpenSettings: openBarSettings,
    );

    return buildBarStripScene(
      context: context,
      ref: ref,
      surfaceId: widget.surfaceId,
      monitorId: widget.monitorId,
      services: widget.services,
      environment: widget.environment,
      settings: settings,
      side: side,
      thickness: thickness,
      margin: margin,
      bodyHeight: bodyHeight,
      gap: gap,
      islandHeight: islandHeight,
      wallpaper: wallpaper,
      stripSample: stripSample,
      ink: ink,
      style: style,
      theme: theme,
      builders: builders,
      allSiblings: zones.parts.toList(growable: false),
      islandAvailable: builtIsland.options.present,
      workspaceInIsland: workspaceInIsland,
      island: island,
      hidden: autoHideActive && _hidden,
      attached: attached,
      overPlates: _overPlates,
      onControlCenter: status.onControlCenter,
      onClockTap: clockTap,
      onOpenBarSettings: openBarSettings,
      onStepWorkspace: _stepWorkspace,
      onOpenOverflow: (id, anchor, items) => openBarPanel(
        id,
        anchor,
        (_, _) => Padding(
          padding: const EdgeInsets.all(10),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: items,
          ),
        ),
        width: 260,
        placement: BarPanelAnchor.centred,
      ),
      onHoverChanged: _hover,
      onTouchDown: () => _armHide(null, true),
      onIslandHover: (over) {
        _overIsland = over;
        _hover();
      },
      onSensorHover: (over) {
        _overSensor = over;
        _hover();
      },
      onSensorTap: (touch) => _reveal(touch: touch),
      shadowExtent: barShadowExtent,
      backgroundOpacity: resolved.backgroundOpacity,
      surfaceMaterial: resolved.material,
      customBorderRadius: resolved.customBorderRadius,
      lengthPercent: resolved.lengthPercent,
      align: resolved.align,
      capsuleGroups: resolved.capsuleGroups,
      stripKey: _barStripKey,
      slotKeyFor: (z, i, id) =>
          _slotKeyPool.putIfAbsent((z, i, id), GlobalKey.new),
      backdropProbe: LiveEdgeBackdropProbe.positioned(
        enabled:
            settings.inkMode == BarInkMode.auto && !(autoHideActive && _hidden),
        side: side,
        thickness: thickness,
        onChanged: _onLiveBackdropChanged,
      ),
    );
  }
}
