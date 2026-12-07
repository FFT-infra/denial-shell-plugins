import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/surfaces.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_flutter_sdk/wallpaper.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_part.dart';
import 'package:denial_services/tray_names.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../active_window.dart';
import '../bar_button.dart' show BarButton;
import '../bar_ground.dart';
import '../bar_panel.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../bar_tokens.dart';
import '../bar_wallpaper_strip.dart';
import '../island/island.dart';
import '../island/island_options.dart';
import '../island/island_skin.dart';
import '../tray_fold_bar.dart' show canonicalTrayItemKey;
import '../workspaces.dart';
import 'bar_hosted_parts.dart';
import 'bar_popover_launcher.dart';
import 'bar_runtime_bridge.dart';
import 'bar_strip_builders.dart';
import 'bar_strip_chrome.dart';
import 'bar_strip_hooks.dart';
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

  @override
  PanelEdge get barSide {
    final settings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    return resolveBarStripPanelEdge(
      surface: widget.surface,
      configuredSide: settings.barSide,
      layout: widget.environment.settings.layout,
      isOverrideActive: shellManifestRegistry.activeOverrideId != null,
    );
  }

  double _effectiveThickness(BarSettings settings) {
    final overrideActive = shellManifestRegistry.activeOverrideId != null;
    if (overrideActive &&
        widget.surface != null &&
        widget.surface!.placement.thickness > 0) {
      return widget.surface!.placement.thickness;
    }
    return settings.barHeight ??
        widget.environment.settings.layout.systemBarThickness;
  }

  @override
  double get barBodyHeight {
    final settings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    final thickness = _effectiveThickness(settings);
    final margin = settings.shape == BarShape.strip ? 0.0 : settings.edgeMargin;
    return margin + math.max(BarTokens.height, thickness - margin * 2);
  }

  void _shellChanged() {
    if (!mounted) return;
    setState(() {});
    _syncReservation();
  }

  void _panelChanged() {
    if (!mounted) return;
    setState(() {});
    if (kitOpenPanel.value == null) _hover();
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

  Rect _barStripRect(BarSettings settings) {
    final bounds =
        ref.read(widget.services.monitorBounds(widget.monitorId)) ??
        widget.environment.output.logicalRect;
    final thickness = _effectiveThickness(settings);
    final side = resolveBarStripPanelEdge(
      surface: widget.surface,
      configuredSide: settings.barSide,
      layout: widget.environment.settings.layout,
      isOverrideActive: shellManifestRegistry.activeOverrideId != null,
    );
    return ShellSurfacePlacement.edgeBounds(bounds, side, thickness);
  }

  bool _autoHideActiveFor(BarSettings settings) {
    final mode = settings.barAutoHideMode;
    if (mode == BarAutoHideMode.never) return false;
    if (mode == BarAutoHideMode.always) return true;
    final shell = ref.read(shellControllerProvider);
    final activeSpace =
        ref.read(widget.services.workspace(widget.monitorId)).active;
    final barRect = toBarAutoHideRect(_barStripRect(settings));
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

  bool get _autoHide => _autoHideActiveFor(
    ref.read(barSettingsProvider).value ?? BarSettings.defaults,
  );

  void _armHide([Duration? after, bool touch = false]) {
    _hideTimer?.cancel();
    _hideTimer = null;
    final settings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    if (!_autoHideActiveFor(settings) || _hidden) return;
    final delay = after ??
        (touch
            ? Duration(milliseconds: math.max(4000, settings.barHideDelayMs))
            : settings.barHideDelay);
    _hideTimer = Timer(delay, () {
      _hideTimer = null;
      if (!mounted || !_autoHide) return;
      if (_overBar || _overIsland || _overSensor || kitOpenPanel.value != null) {
        return;
      }
      setState(() => _hidden = true);
    });
  }

  void _reveal({bool touch = false}) {
    _revealTimer?.cancel();
    _revealTimer = null;
    if (!_hidden) return;
    final settings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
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
    BarWallpaperStripCache.addListener(_wallpaperStripChanged);
    registerKitPressTarget('bar_strip:${widget.surfaceId}', _surfacePressTarget);
    _registerRuntimeHooks();
    _syncReservation();
  }

  @override
  void didUpdateWidget(covariant BarStripSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.surfaceId != widget.surfaceId) {
      unregisterKitPressTarget('bar_strip:${oldWidget.surfaceId}');
      registerKitPressTarget('bar_strip:${widget.surfaceId}', _surfacePressTarget);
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
    unregisterKitPressTarget('bar_strip:${widget.surfaceId}');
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
    BarWallpaperStripCache.removeListener(_wallpaperStripChanged);
    _islandReserved.dispose();
    _islandToggleSignal.dispose();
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

  void _watchAutoHideWindows(BarSettings settings) {
    if (settings.barAutoHideMode == BarAutoHideMode.never ||
        settings.barAutoHideMode == BarAutoHideMode.always) {
      return;
    }
    final activeSpace =
        ref.watch(widget.services.workspace(widget.monitorId).select((s) => s.active));
    final barRect = toBarAutoHideRect(_barStripRect(settings));
    if (settings.barAutoHideMode == BarAutoHideMode.dodgeActive) {
      final desktopVisible = ref.watch(widget.services.desktopVisible);
      final activeWinId = ref.watch(
        widget.services.windows(widget.monitorId).select(
          (windows) => resolveActiveBarWindow(
            monitorWindows: <ActiveWindowCandidate>[
              for (final w in windows)
                ActiveWindowCandidate(
                  id: w.id,
                  appId: w.appId,
                  title: w.title,
                  active: w.active,
                  minimized: w.minimized,
                ),
            ],
            desktopVisible: desktopVisible,
          )?.id,
        ),
      );
      ref.watch(
        shellControllerProvider.select((s) {
          if (activeWinId == null) return false;
          final fg = s.windowByObjectId(activeWinId);
          if (fg == null) return false;
          return evaluateBarAutoHide(
            mode: BarAutoHideMode.dodgeActive,
            windows: <BarAutoHideWindow>[toBarAutoHideWindow(fg)],
            activeWindowId: activeWinId,
            monitorId: widget.monitorId,
            activeWorkspace: activeSpace,
            barRect: barRect,
          );
        }),
      );
    } else {
      ref.watch(
        shellControllerProvider.select(
          (s) => evaluateBarAutoHide(
            mode: settings.barAutoHideMode,
            windows: s.openAppWindows.map(toBarAutoHideWindow),
            activeWindowId: null,
            monitorId: widget.monitorId,
            activeWorkspace: activeSpace,
            barRect: barRect,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final baseSettings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final monScope = kitBarMonitorScope.value;
    if (monScope == KitMonitorScope.primaryOnly &&
        !widget.environment.isMainOutput) {
      return const SizedBox.shrink();
    }
    if (monScope == KitMonitorScope.activeMonitorOnly) {
      final activeMonitorId = ref.watch(
        shellControllerProvider.select((s) => s.foregroundWindow?.monitorId),
      );
      final isActiveMonitor = activeMonitorId != null
          ? activeMonitorId == widget.monitorId
          : widget.environment.isMainOutput;
      if (!isActiveMonitor) return const SizedBox.shrink();
    }
    final monOv = kitBarMonitorOverrides.of(widget.environment.output.name);
    if (monOv.hidden) return const SizedBox.shrink();
    final settings = monOv.hasOverrides
        ? baseSettings.copyWith(
            barHeight: monOv.barHeight ?? baseSettings.barHeight,
            textScale: monOv.textScale ?? baseSettings.textScale,
            barSide: monOv.barSide != null
                ? BarSide.parse(monOv.barSide)
                : baseSettings.barSide,
            shape: monOv.shape != null
                ? (BarShape.parse(monOv.shape) ?? baseSettings.shape)
                : baseSettings.shape,
            islandEnabled: monOv.hideIsland ? false : baseSettings.islandEnabled,
          )
        : baseSettings;

    final fgId = ref.watch(
      shellControllerProvider.select((s) => s.foregroundWindow?.objectId),
    );
    if (_lastForegroundWindowId != null && _lastForegroundWindowId != fgId) {
      scheduleMicrotask(shellSurfaceRuntime.notifyTrayFocusChanged);
    }
    _lastForegroundWindowId = fgId;
    _syncTrayAttention(settings);
    _watchAutoHideWindows(settings);

    final thickness = _effectiveThickness(settings);
    final theme = context.shellTheme;
    final attached = settings.shape == BarShape.strip;
    final margin = attached ? 0.0 : settings.edgeMargin;
    final bodyHeight = math.max(BarTokens.height, thickness - margin * 2);
    final wallpaper = ref.watch(wallpaperAccentProvider).color;
    BarWallpaperStripCache.seedFallback(wallpaper.toARGB32());
    final wallAssign = ref.watch(
      wallpaperControllerProvider.select((s) => s.assignment),
    );
    final wallResource = wallAssign.forOutput(widget.environment.output.name);
    final sceneSize = MediaQuery.sizeOf(context);
    final aspectRatio =
        sceneSize.height > 0 ? sceneSize.width / sceneSize.height : 1.5;
    final stripSample = BarWallpaperStripCache.sampleFor(
      resource: wallResource,
      alignment: wallAssign.alignmentForOutput(widget.environment.output.name),
      darkness: wallAssign.outputDarknessOverrides[widget.environment.output.name] ??
          wallAssign.allDarkness,
      zoom: wallAssign.zoomForOutput(widget.environment.output.name),
      side: barSide,
      aspectRatio: aspectRatio,
      outputName: widget.environment.output.name,
    );
    final style = KitStyle.of(context);
    final ink = BarGroundLayer.inkFor(
      wallpaper,
      settings,
      theme,
      archetype: style.archetype,
      stripSample: stripSample,
      style: style,
    );
    final zones = settings.zones;
    final mode = shellSurfaceRuntime.effectiveBarMode(
      dockEnabled: kitDockEnabled.value,
    );

    final islandPartOpts = settings.partOptionsFor(BarPart.island);
    final effectiveIslandSettings = islandPartOpts.isEmpty
        ? settings
        : settings.copyWith(
            islandHoverPeek: islandPartOpts['hoverPeek'] is bool
                ? islandPartOpts['hoverPeek'] as bool
                : null,
            islandHoverFade: islandPartOpts['hoverFade'] is bool
                ? islandPartOpts['hoverFade'] as bool
                : null,
            islandSplit: islandPartOpts['split'] is bool
                ? islandPartOpts['split'] as bool
                : null,
            islandWidth: (islandPartOpts['widthPercent'] as num?)?.round(),
          );
    final islandOptions = IslandOptions(
      effectiveIslandSettings,
      mode: mode,
      top: barSide == PanelEdge.top,
    );
    final islandAvailable = islandOptions.present;
    final density = style.density.clamp(0.75, 1.35);
    final compact = settings.barCompactMode;
    final workspaceInIsland = settings.workspacesInIsland;
    final gap = settings.partGap * density * (compact ? 0.55 : 1.0);
    final workspaceStatus = ref.watch(widget.services.workspace(widget.monitorId));
    final workspaceEnabled = ref.watch(widget.services.workspacesEnabled);
    final islandWorkspaceWidth = workspaceEnabled && workspaceStatus.count > 0
        ? workspacesExtent(
                workspaceStatus.count,
                settings.workspaceStyle,
                gnome: style.usesWideActiveWorkspaceDot && barHorizontal,
              ) +
              4.0
        : 0.0;

    void clockTap() => openClockPanel(settings);
    Widget clockIn(KitPartContext part) => BarClockPart(
      clockKey: barClockKey,
      services: widget.services,
      settings: settings,
      options: part.options,
      ink: part.ink,
      vertical: !barHorizontal,
      crossExtent: bodyHeight,
      open: barOpenPanelId == 'clock',
      onTap: clockTap,
      resolveParts: (ctx, now) => clockPartsFor(
        ctx,
        settings: settings,
        now: now,
        options: part.options,
      ),
    );

    BarButton.tips = settings.barTooltipEnabled && barHorizontal;
    BarButton.tipDelayMs = settings.barTooltipDelayMs;
    final statusPartOpts = settings.partOptionsFor(BarPart.status);
    final statusSpacing = statusPartOpts['compact'] == true
        ? 2.0
        : ((statusPartOpts['spacing'] as num?)?.toDouble().clamp(0.0, 16.0) ??
              (compact ? math.min(gap, 3.0) : gap));
    final status = buildStatusCluster(
      settings: statusSettingsFor(settings, statusPartOpts),
      ink: ink,
      crossExtent: bodyHeight,
      spacing: statusSpacing,
    );
    final islandHeight = settings.islandNotch && barSide == PanelEdge.top
        ? math.max(BarTokens.islandMinHeight, bodyHeight)
        : math.max(
            BarTokens.islandMinHeight,
            math.min(BarTokens.islandHeight, bodyHeight - 5),
          );
    final island = islandAvailable
        ? Island(
            services: widget.services,
            monitorId: widget.monitorId,
            settings: islandOptions.effective,
            height: islandHeight,
            reserved: _islandReserved,
            dateLabelFor: (ctx, now) => dateLabelFor(ctx, settings, now),
            onControlCenter: status.onControlCenter,
            onNotifications: clockTap,
            notch: settings.islandNotch && barSide == PanelEdge.top,
            toggleSignal: _islandToggleSignal,
            workspace: workspaceInIsland
                ? BarWorkspaces(
                    services: widget.services,
                    monitorId: widget.monitorId,
                    ink: IslandSkin.of(
                      context,
                      notch: settings.islandNotch && barSide == PanelEdge.top,
                    ).ink,
                    settings: workspaceSettingsFor(
                      settings,
                      settings.partOptionsFor(BarPart.workspaces),
                    ),
                    side: barSide,
                    barHeight: bodyHeight,
                  )
                : null,
            workspaceWidth: workspaceInIsland ? islandWorkspaceWidth : 0.0,
          )
        : null;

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
            top: settings.islandNotch && barSide == PanelEdge.top
                ? 0
                : margin + (bodyHeight - islandHeight) / 2,
            child: Align(alignment: Alignment.topCenter, child: island),
          ),
        ],
      );
    }

    final autoHideActive = _autoHideActiveFor(settings);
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
        kitOpenPanel.value == null &&
        _hideTimer == null) {
      _armHide();
    }

    final loneStatus = zones.loneStatusItems;
    final allSiblings = zones.parts.toList(growable: false);
    final builders = buildBarPartBuilderMap(
      ref: ref,
      services: widget.services,
      settings: settings,
      style: style,
      monitorId: widget.monitorId,
      side: barSide,
      bodyHeight: bodyHeight,
      surfaceId: widget.surfaceId,
      openPanelId: barOpenPanelId,
      status: status,
      loneStatus: loneStatus,
      clockIn: clockIn,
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
      side: barSide,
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
      allSiblings: allSiblings,
      islandAvailable: islandAvailable,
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
    );
  }
}
