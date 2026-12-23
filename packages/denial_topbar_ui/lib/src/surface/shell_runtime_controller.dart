import 'dart:async';
import 'dart:io' show Directory;
import 'dart:math' as math;

import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_layer.dart'
    show
        closeAllKitDialogs,
        closeKitDialog,
        closeKitPanel,
        forceCloseKitLayer,
        kitOpenPanel,
        showKitDialog,
        showKitLayer;
import 'package:denial_design/kit_output_target.dart' show isTargetOutputActive;
import 'package:denial_design/kit_panel_place.dart' show KitEdge;
import 'package:denial_design/kit_settings.dart'
    show closeKitSettings, kitSettingsContext, showKitSettings;
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/tile_pack.dart'
    show TileSize, parseTileSizes, writeTileSizes;
import 'package:denial_flutter_sdk/input.dart' show ShellKeyboardPolicy;
import 'package:denial_flutter_sdk/models.dart'
    show ShellPopupAnchor, ShellPopupPlacement;
import 'package:denial_flutter_sdk/settings.dart'
    show ShellOverlaySurface, shellSettingsProvider;
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/surfaces.dart';
import 'package:denial_flutter_sdk/system_services.dart'
    show hapticsServiceProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show syncKitDeclarativeModules;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_module_engine/shell_preset.dart' show ShellPreset;
import 'package:denial_services/caffeine.dart';
import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_services/kit_event_hooks.dart';
import 'package:denial_services/kit_event_hooks_store.dart';
import 'package:denial_services/kit_ipc.dart';
import 'package:denial_services/kit_palette_export.dart';
import 'package:denial_services/kit_requests.dart';
import 'package:denial_services/kit_system_settings.dart';
import 'package:denial_services/night_light.dart';
import 'package:denial_design/kit_store.dart' show kitStore;
import 'package:denial_services/shell_ui_sounds.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_hud.dart';
import '../bar_parts.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../bar_tokens.dart';
import '../bar_wallpaper_strip.dart';
import '../debug_remote.dart';
import '../panels/about_dialog.dart';
import 'stage_manager_overlay.dart' show toggleStageManagerMaster;
import '../panels/bar_settings_panel.dart';
import '../panels/desktop_edit_overlay.dart';
import '../panels/wallpaper_rotation_controller.dart';
import '../panels/widget_gallery.dart';
import '../panels/widgets.dart' show widgetSizeKey;
import '../shell_atoms.dart';
import 'cross_surface_drag_ghost.dart' show ShellCrossSurfaceDragGhostOverlay;
import 'bar_hosted_parts.dart';
import 'bar_ipc_commands.dart';
import 'bar_runtime_bridge.dart';
import 'cua_atspi_server.dart';
import 'declarative_panel_host.dart';
import 'outbound_drag_handoff.dart';
import 'shell_action_handlers.dart';
import 'shell_data_bus_bridge.dart';
import 'shell_dialog_router.dart';
import 'shell_host_locale_bridge.dart';
import 'shell_night_light_bridge.dart';
import 'shell_ipc_event_bridge.dart';
import 'shell_manifest_appearance_sync.dart';
import 'shell_manifest_work_area.dart';
import 'shell_notification_history_observer.dart';
import 'shell_osd_host.dart';
import 'shell_window_frame_sync.dart';

/// Headless per-output runtime controller mounted once in [ShellLayerHost]'s
/// `aboveWindows` layer so IPC commands, `ShellDataBus`, `ShellActionEnvelope`
/// dispatch, `KitRequests`, event hooks, palette export, desktop edit overlay,
/// and OSD stay active regardless of how many bars (0, 1, or N) are shown.
class ShellRuntimeController extends ConsumerStatefulWidget {
  const ShellRuntimeController({
    required this.environment,
    required this.services,
    super.key,
  });

  final ShellSurfaceEnvironment environment;
  final ShellServices services;

  @override
  ConsumerState<ShellRuntimeController> createState() =>
      _ShellRuntimeControllerState();
}

class _ShellRuntimeControllerState
    extends ConsumerState<ShellRuntimeController> {
  static const String _desktopEditLayerKey = 'desktop-edit-mode';
  static const String _dragGhostLayerKey = 'denial.cross_surface_drag_ghost';

  bool _dragGhostLayerOpen = false;
  Timer? _dragGhostCloseTimer;
  ShellOutboundDragHandoffController? _outboundDragHandoff;
  ShellDataBusBridge? _dataBusBridge;
  ShellActionHandlersHost? _actionHandlers;
  BarIpcCommandDispatcher? _ipcDispatcher;
  ShellIpcEventBridge? _ipcEventBridge;
  WallpaperRotationController? _wallpaperRotation;
  ShellNotificationHistoryObserver? _notifyHistoryObserver;
  bool Function(int? monitorId)? _searchHandler;
  StreamSubscription<KitRequest>? _requests;
  Timer? _dockAwaitTimer;
  Timer? _nightLightScheduleTimer;
  final KitEventHookEngine _eventHookEngine = KitEventHookEngine();
  bool _eventHookEvalQueued = false;
  final List<ProviderSubscription<Object?>> _eventHookSubs =
      <ProviderSubscription<Object?>>[];
  KitPaletteTokens? _lastExportedPalette;
  BarAutoHideMode _lastAutoHideMode = BarAutoHideMode.always;
  int _lastSearchRev = 0;
  final ShellManifestAppearanceSync _appearanceSync =
      ShellManifestAppearanceSync();
  bool _appearanceSyncQueued = false;
  bool _workAreaSyncQueued = false;
  ShellWindowFrameSync? _windowFrameSync;
  ProviderSubscription<Map<String, Object?>>? _hostPluginOptionsSub;
  ShellHostLocaleBridge? _hostLocaleBridge;
  ShellNightLightBridge? _nightLightBridge;

  int get _monitorId => widget.environment.output.monitorId;

  PanelEdge _effectiveSide(BarSettings settings) =>
      _resolveControllerBarSide(settings, widget.environment.settings.layout);

  double _effectiveBodyHeight(BarSettings settings) =>
      _resolveControllerBarBodyHeight(
        settings,
        widget.environment.settings.layout,
      );

  void _scheduleWorkAreaSync() {
    if (_workAreaSyncQueued || !mounted || !widget.environment.isMainOutput) {
      return;
    }
    _workAreaSyncQueued = true;
    scheduleMicrotask(() {
      _workAreaSyncQueued = false;
      if (!mounted) return;
      shellManifestWorkArea.sync(ref, ref.read(shellSettingsProvider).layout);
    });
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _onTraySearchSignal() {
    if (!mounted) return;
    final tray = shellSurfaceRuntime.trayState();
    if (tray.searchRev == _lastSearchRev) return;
    _lastSearchRev = tray.searchRev;
    BarRuntimeBridge.forMonitor(_monitorId)?.onOpenTraySearch();
  }

  void _onDesktopEditModeChanged() {
    if (!mounted) return;
    final key = '$_desktopEditLayerKey:$_monitorId';
    if (kitDesktopEditMode.value) {
      final settings =
          ref.read(barSettingsProvider).value ?? BarSettings.defaults;
      showKitLayer(
        ref: ref,
        keyName: key,
        monitorId: _monitorId,
        debugLabel: 'Desktop Edit Mode',
        dismissOnOutsideTap: false,
        passthrough: true,
        keyboardPolicy: ShellKeyboardPolicy.capture,
        trackDialog: true,
        builder: (context, close) => DesktopEditOverlay(
          settings: settings,
          services: widget.services,
          effectiveBarSide: _effectiveSide(settings),
          barHeight: _effectiveBodyHeight(settings),
          isMainOutput: widget.environment.isMainOutput,
          onOpenSettings: ({required String page, String? tab}) =>
              showKitSettings(ref: ref, page: page, tab: tab),
          onClose: () {
            kitDesktopEditMode.value = false;
            close();
          },
        ),
      );
    } else {
      _closeKitDialogOrForce(key);
    }
  }

  void _closeDragGhostLayerNow() {
    _dragGhostCloseTimer?.cancel();
    _dragGhostCloseTimer = null;
    if (!_dragGhostLayerOpen) return;
    final key = '$_dragGhostLayerKey:$_monitorId';
    _dragGhostLayerOpen = false;
    _closeKitDialogOrForce(key);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_dragGhostLayerOpen) _closeKitDialogOrForce(key);
    });
  }

  void _onCrossSurfaceDragChanged() {
    if (!mounted) return;
    final key = '$_dragGhostLayerKey:$_monitorId';
    final dragging = shellCrossSurfaceDragBus.isDragging;
    if (dragging) {
      _dragGhostCloseTimer?.cancel();
      _dragGhostCloseTimer = null;
      if (_dragGhostLayerOpen) return;
      _dragGhostLayerOpen = true;
      showKitLayer(
        ref: ref,
        keyName: key,
        monitorId: _monitorId,
        near: widget.environment.output.logicalRect.center,
        debugLabel: 'Cross Surface Drag Ghost',
        dismissOnOutsideTap: false,
        passthrough: true,
        trackDialog: true,
        keyboardPolicy: ShellKeyboardPolicy.none,
        open: Duration.zero,
        close: Duration.zero,
        builder: (_, _) => SizedBox.expand(
          child: ShellCrossSurfaceDragGhostOverlay(
            services: widget.services,
            outputOrigin: widget.environment.output.logicalRect.topLeft,
            onReleaseFinished: _closeDragGhostLayerNow,
          ),
        ),
      );
      return;
    }
    if (!_dragGhostLayerOpen) return;
    final outcome = shellCrossSurfaceDragBus.lastEnded?.outcome;
    if (outcome == ShellDragEndOutcome.snapBack ||
        outcome == ShellDragEndOutcome.evaporate ||
        outcome == ShellDragEndOutcome.absorb) {
      _dragGhostCloseTimer?.cancel();
      // Safety fallback in case the overlay unmounts or stalls; normally
      // `onReleaseFinished` closes the layer the exact frame the animation ends.
      _dragGhostCloseTimer = Timer(const Duration(milliseconds: 420), () {
        _dragGhostCloseTimer = null;
        if (!mounted || shellCrossSurfaceDragBus.isDragging) return;
        _closeDragGhostLayerNow();
      });
      return;
    }
    _closeDragGhostLayerNow();
  }

  void _onPaletteExportChanged() {
    _lastExportedPalette = null;
    if (mounted) setState(() {});
  }

  void _syncPaletteExport(ShellThemeData theme, KitStyle style) {
    if (!widget.environment.isMainOutput || !kitPaletteExportEnabled.value) {
      return;
    }
    final dark = theme.brightness == Brightness.dark;
    final accent = style.accent(theme);
    final tokens = KitPaletteTokens(
      dark: dark,
      accentHex: KitPaletteTokens.hexRgb(accent.toARGB32()),
      accentTextHex: KitPaletteTokens.hexRgb(style.onPlate(theme).toARGB32()),
      surfaceHex: KitPaletteTokens.hexRgb(theme.colors.panelBackground.toARGB32()),
      panelHex: KitPaletteTokens.hexRgba(
        theme.colors.panelBackground.withValues(alpha: dark ? 0.86 : 0.90).toARGB32(),
      ),
      inkHex: KitPaletteTokens.hexRgb(theme.colors.textPrimary.toARGB32()),
      mutedHex: KitPaletteTokens.hexRgb(theme.colors.textSecondary.toARGB32()),
      borderHex: KitPaletteTokens.hexRgba(
        theme.colors.textPrimary.withValues(alpha: dark ? 0.14 : 0.12).toARGB32(),
      ),
      lookId: style.id,
    );
    if (_lastExportedPalette == tokens) return;
    _lastExportedPalette = tokens;
    final rawHook = kitPaletteExportHook.value.trim();
    final rawCustomDir = kitPaletteCustomTemplatesDir.value.trim();
    unawaited(
      KitPaletteExport.exportIfEnabled(
        enabled: true,
        tokens: tokens,
        hct: dark
            ? BarWallpaperStripCache.latestHctDark
            : BarWallpaperStripCache.latestHctLight,
        customTemplatesDir:
            rawCustomDir.isEmpty ? null : Directory(rawCustomDir),
        deployApps: kitPaletteDeployApps.value,
        injectApps: kitPaletteInjectApps.value,
        useSymlink: kitPaletteDeployUseSymlink.value,
        syncGsettings: kitPaletteSyncGsettings.value,
        reloadSignals: kitPaletteReloadSignals.value,
        hookCommandString: rawHook.isEmpty ? null : rawHook,
      ),
    );
  }

  bool _openDeclarativeSurfaceById(String surfaceId, {int? monitorId}) {
    if (!mounted) return false;
    registerCoreShellManifests();
    registerShellAtoms(widget.services);
    final activeManifestId =
        shellManifestRegistry.activeOverrideId ?? kitPreset.value;
    final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
    var surface = manifest?.surfaceById(surfaceId);
    if (surface != null &&
        surface.slot.isNotEmpty &&
        !surface.id.startsWith('script.')) {
      surface =
          shellManifestRegistry.resolveSurfaceForSlot(
            activeManifestId,
            surface.slot,
            fallbackArchetype: kitStyle.value.archetype.name,
          ) ??
          surface;
    } else if (surface == null) {
      surface = shellManifestRegistry.resolveSurfaceForSlot(
        activeManifestId,
        surfaceId,
        fallbackArchetype: kitStyle.value.archetype.name,
      );
    }
    if (surface == null) return false;
    final settings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    final (barSide, barExtent) = _resolvePanelBarAnchor(settings);
    var targetOutput = widget.environment.output;
    if (monitorId != null && monitorId != targetOutput.monitorId) {
      final outputs = ref.read(displayLayoutProvider)?.outputs;
      if (outputs != null) {
        for (final candidate in outputs) {
          if (candidate.monitorId == monitorId) {
            targetOutput = candidate;
            break;
          }
        }
      }
    }
    showDeclarativePanelSurface(
      ref: ref,
      surface: surface,
      services: widget.services,
      output: targetOutput,
      barSide: barSide,
      barExtent: barExtent,
    );
    return true;
  }

  (PanelEdge, double) _resolvePanelBarAnchor(BarSettings settings) {
    final hiddenFallback =
        shellSurfaceRuntime.effectiveBarMode(dockEnabled: kitDockEnabled.value) ==
        KitBarMode.hidden;
    if (!hiddenFallback) {
      return (_effectiveSide(settings), _effectiveBodyHeight(settings));
    }
    final dockState = shellSurfaceRuntime.dockRuntime().hostState;
    final edge = switch (dockState?.edge) {
      KitEdge.top => PanelEdge.top,
      KitEdge.left => PanelEdge.left,
      KitEdge.right => PanelEdge.right,
      _ => PanelEdge.bottom,
    };
    final thickness = (dockState?.thickness ?? 48.0).clamp(32.0, 96.0);
    return (edge, thickness);
  }

  void _openDeclarativeSlotFallback(String slot) {
    registerCoreShellManifests();
    registerShellAtoms(widget.services);
    final activeManifestId =
        shellManifestRegistry.activeOverrideId ?? kitPreset.value;
    final manifestSurface = shellManifestRegistry.resolveSurfaceForSlot(
      activeManifestId,
      slot,
      fallbackArchetype: kitStyle.value.archetype.name,
    );
    if (manifestSurface == null) return;
    if (kitOpenPanel.value == manifestSurface.id) {
      closeKitPanel();
      return;
    }
    final settings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    final (barSide, barExtent) = _resolvePanelBarAnchor(settings);
    showDeclarativePanelSurface(
      ref: ref,
      surface: manifestSurface,
      services: widget.services,
      output: widget.environment.output,
      barSide: barSide,
      barExtent: barExtent,
    );
  }

  void _stepWorkspace(int delta) {
    final status = ref.read(widget.services.workspace(_monitorId));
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
      widget.services.switchWorkspace(monitorId: _monitorId, workspaceId: next);
    }
  }

  void _closeEventHookSubs() {
    for (final sub in _eventHookSubs) {
      sub.close();
    }
    _eventHookSubs.clear();
    _eventHookEngine.reset();
  }

  void _syncEventHooks() {
    if (!mounted ||
        !widget.environment.isMainOutput ||
        !kitEventHooks.hasEnabledRules) {
      _closeEventHookSubs();
      return;
    }
    if (_eventHookSubs.isNotEmpty) return;
    void onChange(Object? _, Object? _) => _scheduleEventHookEval();
    _eventHookSubs.addAll(<ProviderSubscription<Object?>>[
      ref.listenManual(widget.services.battery, onChange),
      ref.listenManual(
        upowerProvider.select((s) => s.snapshot?.onBattery),
        onChange,
      ),
      ref.listenManual(
        shellSettingsProvider.select(kitSystemIsDark),
        onChange,
      ),
      ref.listenManual(widget.services.connectedWifi, onChange),
      ref.listenManual(
        bluetoothProvider.select(
          (b) => <String>[
            for (final d in b.devices)
              if (d.connected) d.name,
          ].join('|'),
        ),
        onChange,
      ),
    ]);
    _evaluateEventHooks();
  }

  void _scheduleEventHookEval() {
    if (_eventHookEvalQueued || !mounted) return;
    _eventHookEvalQueued = true;
    scheduleMicrotask(() {
      _eventHookEvalQueued = false;
      _evaluateEventHooks();
    });
  }

  void _evaluateEventHooks() {
    if (!mounted || !kitEventHooks.hasEnabledRules) return;
    final battery = ref.read(widget.services.battery);
    final upowerOnBattery = ref.read(upowerProvider).snapshot?.onBattery;
    final onAc = upowerOnBattery != null ? !upowerOnBattery : battery.charging;
    final dark = kitSystemIsDark(ref.read(shellSettingsProvider));
    final wifi = ref.read(widget.services.connectedWifi);
    final bt = ref.read(bluetoothProvider);
    final btConnected = <String>{
      for (final d in bt.devices)
        if (d.connected && d.name.trim().isNotEmpty) d.name.trim(),
    };
    final snapshot = KitEventSnapshot(
      onAc: onAc,
      batteryPercent: battery.capacity,
      darkMode: dark,
      wifiSsid: wifi?.ssid,
      bluetoothConnected: btConnected,
    );
    final fired = _eventHookEngine.evaluate(snapshot, kitEventHooks.value);
    for (final rule in fired) {
      unawaited(kitActions.invokeBinding(rule.binding, monitorId: _monitorId));
    }
  }

  void _handleRequest(KitRequest request) {
    final hooks = BarRuntimeBridge.forMonitor(_monitorId);
    switch (request.name) {
      case KitRequests.about:
        if (hooks != null) {
          hooks.onOpenAbout();
        } else {
          _openAboutFallback();
        }
      case KitRequests.controlCentre:
        if (KitRequests.take(request)) {
          if (hooks != null) {
            hooks.onOpenControlCenter();
          } else {
            _openDeclarativeSlotFallback('primaryPanel');
          }
        }
      case KitRequests.notificationCentre:
        if (KitRequests.take(request)) {
          if (hooks != null) {
            hooks.onOpenNotifications();
          } else {
            _openDeclarativeSlotFallback('notificationPanel');
          }
        }
      case KitRequests.settings:
        if (KitRequests.take(request)) {
          if (hooks != null) {
            hooks.onOpenSettings();
          } else {
            showKitSettings(ref: ref, page: 'desktop');
          }
        }
      case KitRequests.editDesktopMode:
        if (KitRequests.take(request)) {
          kitDesktopEditMode.value = !kitDesktopEditMode.value;
        }
      case BarRequests.workspaceOverview:
        if (KitRequests.take(request)) {
          hooks?.onOpenWorkspaceOverview();
        }
      case BarRequests.nextWorkspace:
        if (KitRequests.take(request)) _stepWorkspace(1);
      case BarRequests.prevWorkspace:
        if (KitRequests.take(request)) _stepWorkspace(-1);
      case BarRequests.toggleIsland:
        if (KitRequests.take(request)) hooks?.onToggleIsland();
      case BarRequests.clipboard:
        if (KitRequests.take(request)) hooks?.onOpenClipboard();
      case BarRequests.caffeine:
        if (KitRequests.take(request)) {
          unawaited(ref.read(caffeineProvider.notifier).toggle());
        }
      case BarRequests.dnd:
        if (KitRequests.take(request)) {
          ref.read(desktopNotificationsProvider.notifier).toggleDoNotDisturb();
        }
      case BarRequests.toggleBarAutoHide:
        if (KitRequests.take(request)) {
          final current =
              ref.read(barSettingsProvider).value ?? BarSettings.defaults;
          final nextMode = current.barAutoHideMode == BarAutoHideMode.never
              ? _lastAutoHideMode
              : BarAutoHideMode.never;
          if (current.barAutoHideMode != BarAutoHideMode.never) {
            _lastAutoHideMode = current.barAutoHideMode;
          }
          unawaited(
            ref
                .read(barSettingsProvider.notifier)
                .save((s) => s.copyWith(barAutoHideMode: nextMode)),
          );
        }
      case BarRequests.toggleTrayFold:
        if (KitRequests.take(request)) {
          final hostedTray = BarRuntimeBridge.hostedTrayForMonitor(_monitorId);
          final barHidden =
              shellSurfaceRuntime.effectiveBarMode(
                dockEnabled: kitDockEnabled.value,
              ) ==
              KitBarMode.hidden;
          final fold = barHidden
              ? (hostedTray?.effectiveTrayFoldName() ??
                    hooks?.effectiveTrayFoldName())
              : (hooks?.effectiveTrayFoldName() ??
                    hostedTray?.effectiveTrayFoldName());
          if (fold == BarTrayFold.floatingBar.key ||
              fold == BarTrayFold.popover.key ||
              fold == BarTrayFold.labeledDrawer.key) {
            final trayOpen = barHidden
                ? (hostedTray?.isTrayPanelOpen() ??
                      hooks?.isTrayPanelOpen() ??
                      false)
                : (hooks?.isTrayPanelOpen() ??
                      hostedTray?.isTrayPanelOpen() ??
                      false);
            if (trayOpen) {
              closeKitPanel();
            } else {
              (barHidden
                      ? (hostedTray?.onOpenTray() ?? hooks?.onOpenTray())
                      : (hooks?.onOpenTray() ?? hostedTray?.onOpenTray()))
                  ?.call();
            }
          } else if (fold == BarTrayFold.controlCenter.key) {
            if (hooks != null && !barHidden) {
              hooks.onOpenControlCenter();
            } else {
              _openDeclarativeSlotFallback('primaryPanel');
            }
          } else {
            shellSurfaceRuntime.trayState().toggle();
          }
        }
      case BarRequests.toggleTrayAlwaysHidden:
        if (KitRequests.take(request)) {
          hooks?.onToggleTrayAlwaysHidden();
        }
      case BarRequests.searchTrayItems:
        if (KitRequests.take(request)) {
          hooks?.onOpenTraySearch();
        }
      case BarRequests.toggleTrayAutoRehide:
        if (KitRequests.take(request)) {
          unawaited(
            ref
                .read(barSettingsProvider.notifier)
                .save(
                  (s) => s.copyWith(
                    trayAutoRehideOnOutsideClick:
                        !s.trayAutoRehideOnOutsideClick,
                  ),
                ),
          );
        }
      case BarRequests.forceQuit:
        if (KitRequests.take(request)) {
          ShellDialogRouter(
            ref: ref,
            services: widget.services,
            monitorId: _monitorId,
          ).openForceQuit();
        }
      case BarRequests.stageManagerToggle:
        if (KitRequests.take(request)) {
          unawaited(toggleStageManagerMaster());
        }
      case BarRequests.widgetGallery:
        if (KitRequests.take(request)) {
          final settings =
              ref.read(barSettingsProvider).value ?? BarSettings.defaults;
          showWidgetGalleryDialog(
            ref: ref,
            services: widget.services,
            activeIds: settings.widgets,
            onAdd: (id, size) {
              unawaited(
                ref.read(barSettingsProvider.notifier).save((cur) {
                  final sizes = parseTileSizes(cur.tileSizes)
                    ..[widgetSizeKey(id)] = TileSize(size.w, size.h);
                  final nextWidgets = cur.widgets.contains(id)
                      ? cur.widgets
                      : <String>[...cur.widgets, id];
                  return cur.copyWith(
                    widgets: nextWidgets,
                    tileSizes: writeTileSizes(sizes),
                  );
                }),
              );
            },
          );
        }
    }
  }

  void _openAboutFallback() {
    showKitDialog(
      ref: ref,
      width: AboutSystemDialog.width,
      builder: (context, close) => AboutSystemDialog(
        onMoreInfo: () => ref
            .read(denialBridgeProvider)
            .launchApplication(
              kitSystemSettingsCommand(page: KitSystemSettingsPages.about),
            ),
        onClose: close,
      ),
    );
  }

  void _openBarSettings({int? page, String? pageId}) => showKitSettings(
    ref: ref,
    page:
        pageId ??
        (page == null
            ? 'bar'
            : barSettingsPageIds[page.clamp(0, barSettingsPageIds.length - 1)]),
  );

  void _closeAll() {
    kitDesktopEditMode.value = false;
    BarHudHost.dismiss(ref);
    closeKitPanel();
    closeAllKitDialogs();
    closeKitSettings();
  }

  bool _coreBannerSuppressScheduled = false;

  void _ensureCoreNotificationBannerSuppressed() {
    _suppressCoreNotificationBannerIfNeeded(
      ref: ref,
      isMounted: () => mounted,
      isScheduled: () => _coreBannerSuppressScheduled,
      setScheduled: (v) => _coreBannerSuppressScheduled = v,
    );
  }

  void _scheduleAppearanceSync() {
    if (_appearanceSyncQueued || !mounted) return;
    _appearanceSyncQueued = true;
    scheduleMicrotask(() {
      _appearanceSyncQueued = false;
      if (!mounted) return;
      final activeOverrideId = shellManifestRegistry.activeOverrideId;
      final manifest = activeOverrideId != null
          ? shellManifestRegistry.resolveActive(kitPreset.value)
          : null;
      _appearanceSync.syncForManifest(
        manifest,
        isOverrideActive: activeOverrideId != null,
      );
      _windowFrameSync?.schedule();
    });
  }

  void _onDebug() => _ipcDispatcher?.runCommandWords(debugWords());

  void _syncNightLightSchedule() {
    if (!mounted || !widget.environment.isMainOutput) return;
    _nightLightScheduleTimer?.cancel();
    _nightLightScheduleTimer = null;
    if (NightLight.hasNativeBackend) return;
    if (!NightLight.schedule.value.enabled) return;
    unawaited(NightLight.evaluateSchedule());
    _nightLightScheduleTimer = Timer.periodic(
      const Duration(seconds: 60),
      (_) {
        if (!mounted || !NightLight.schedule.value.enabled) return;
        unawaited(NightLight.evaluateSchedule());
      },
    );
  }

  @override
  void initState() {
    super.initState();
    registerBarParts(outside: hostedBarPart);
    registerBarSettingsPages(widget.services);
    registerShellAtoms(widget.services);
    syncKitDeclarativeModules();
    _dataBusBridge = ShellDataBusBridge(
      ref: ref,
      services: widget.services,
      output: widget.environment.output,
      isMainOutput: widget.environment.isMainOutput,
      isMounted: () => mounted,
    )..start();

    _ipcDispatcher = BarIpcCommandDispatcher(
      ref: ref,
      monitorId: _monitorId,
      outputName: widget.environment.output.name,
      isMounted: () => mounted,
      dataBusBridge: () => _dataBusBridge,
      fallbackOpenDeclarativeSlot: _openDeclarativeSlotFallback,
      fallbackOpenAbout: _openAboutFallback,
      fallbackOpenSettings: _openBarSettings,
      fallbackCloseAll: _closeAll,
    );

    if (widget.environment.isMainOutput) {
      final dialogRouter = ShellDialogRouter(
        ref: ref,
        services: widget.services,
        monitorId: _monitorId,
        openBarSettings: ({String? pageId}) => _openBarSettings(pageId: pageId),
      );
      _actionHandlers = ShellActionHandlersHost(
        ref: ref,
        services: widget.services,
        output: widget.environment.output,
        isMounted: () => mounted,
        hooks: ShellActionUiHooks(
          stepWorkspace: _stepWorkspace,
          openSettings: dialogRouter.openSettings,
          applyPreset: (preset) => applyShellPreset(ref, preset),
          openSystemSettings: dialogRouter.openSystemSettingsPage,
          openAbout: dialogRouter.openAbout,
          openWidgetGallery: dialogRouter.openWidgetGallery,
          openControlGallery: dialogRouter.openControlGallery,
          openWorldClockCities: dialogRouter.openWorldClockCities,
          openForceQuit: dialogRouter.openForceQuit,
          openConfirmPower: dialogRouter.openConfirmPower,
          openJoinWifi: dialogRouter.openJoinWifi,
          openDeclarativeSurface: _openDeclarativeSurfaceById,
          exportPalette: _onPaletteExportChanged,
        ),
      )..registerAll();
      kitEventHooks.addListener(_syncEventHooks);
      kitPaletteExportEnabled.addListener(_onPaletteExportChanged);
      kitPaletteExportHook.addListener(_onPaletteExportChanged);
      kitPaletteCustomTemplatesDir.addListener(_onPaletteExportChanged);
      kitPaletteDeployApps.addListener(_onPaletteExportChanged);
      kitPaletteInjectApps.addListener(_onPaletteExportChanged);
      kitPaletteDeployUseSymlink.addListener(_onPaletteExportChanged);
      kitPaletteSyncGsettings.addListener(_onPaletteExportChanged);
      kitPaletteReloadSignals.addListener(_onPaletteExportChanged);
      _syncEventHooks();
      KitHaptics.register((kind) {
        if (!mounted) return;
        ref.read(hapticsServiceProvider).play(kind);
      });
      unawaited(
        KitIpcServer.instance.start(_ipcDispatcher!.handleIpcCommand, owner: this),
      );
      unawaited(CuaAtSpiServer.instance.start(owner: this));
      _ipcEventBridge = ShellIpcEventBridge(
        ref: ref,
        outputName: widget.environment.output.name,
        isMounted: () => mounted,
      )..start();
      _wallpaperRotation = WallpaperRotationController(
        ref: ref,
        isMounted: () => mounted,
      )..start();
      _notifyHistoryObserver = ShellNotificationHistoryObserver(
        ref: ref,
        isMounted: () => mounted,
      )..start();
      _searchHandler = (targetMonitorId) {
        if (!mounted || !kitUseBuiltinOmniLauncher.value) return false;
        unawaited(
          shellActions.dispatch(
            ShellActionEnvelope(
              id: 'omni_launcher.toggle',
              target: targetMonitorId != null
                  ? ShellActionTarget(monitorId: targetMonitorId)
                  : null,
            ),
          ),
        );
        return true;
      };
      KitRequests.registerSearchHandler(_searchHandler);
      ShellUiSounds.enabled = kitStore.read()['uiSoundsEnabled'] != false;
      registerCoreShellManifests();
      bindDesktopPackRuntimeHost(
        readBarLayout: () =>
            mounted ? ref.read(barSettingsProvider).value?.layoutJson() : null,
        applyBarLayout: (barLayout) {
          if (!mounted) return;
          unawaited(
            ref
                .read(barSettingsProvider.notifier)
                .save((current) => current.withLayout(barLayout)),
          );
        },
      );
      shellManifestRegistry.addListener(_scheduleAppearanceSync);
      shellManifestRegistry.addListener(_scheduleWorkAreaSync);
      shellSurfaceInstances.addListener(_scheduleWorkAreaSync);
      kitBarMonitorScope.addListener(_scheduleWorkAreaSync);
      kitBarMonitorOverrides.addListener(_scheduleWorkAreaSync);
      kitDockMonitorOverrides.addListener(_scheduleWorkAreaSync);
      kitIslandMonitorOverrides.addListener(_scheduleWorkAreaSync);
      kitMonitorSyncEnabled.addListener(_scheduleWorkAreaSync);
      kitDockEnabled.addListener(_scheduleWorkAreaSync);
      shellSurfaceRuntime.addHostStateListener(_scheduleWorkAreaSync);
      _scheduleAppearanceSync();
      _scheduleWorkAreaSync();
      _windowFrameSync = ShellWindowFrameSync(
        ref: ref,
        isMounted: () => mounted,
      )..start();
      startDebugRemote();
      debugCommand.addListener(_onDebug);
      NightLight.ensureHydrated();
      _nightLightBridge = ShellNightLightBridge(
        ref: ref,
        isMounted: () => mounted,
      )..start();
      NightLight.schedule.addListener(_syncNightLightSchedule);
      unawaited(
        NightLight.sync().then((_) {
          if (mounted) _syncNightLightSchedule();
        }),
      );
      _hostPluginOptionsSub = ref.listenManual<Map<String, Object?>>(
        shellSettingsProvider.select((s) => s.plugins.values),
        (prev, next) {
          if (!mounted) return;
          final rawPersona = next['denial_shell.persona'];
          if (rawPersona is String &&
              rawPersona != prev?['denial_shell.persona']) {
            final target = ShellPreset.byId(rawPersona);
            if (target.id != kitPreset.value) {
              applyShellPreset(ref, target);
              kitSettingsContext.update(activePresetId: target.id);
            }
          }
          final rawBuiltin = next['denial_shell.use_builtin_omni_launcher'];
          if (rawBuiltin is bool &&
              rawBuiltin != prev?['denial_shell.use_builtin_omni_launcher'] &&
              rawBuiltin != kitUseBuiltinOmniLauncher.value) {
            kitUseBuiltinOmniLauncher.value = rawBuiltin;
          }
          final rawSkin = next['denial_shell.omni_launcher_skin'];
          if (rawSkin is String &&
              rawSkin != prev?['denial_shell.omni_launcher_skin'] &&
              rawSkin != kitOmniLauncherSkin.value) {
            kitOmniLauncherSkin.value = rawSkin;
          }
        },
      );
      _hostLocaleBridge = ShellHostLocaleBridge(
        ref: ref,
        isMounted: () => mounted,
      )..start();
    }
    kitDesktopEditMode.addListener(_onDesktopEditModeChanged);

    _requests = KitRequests.stream.listen((request) {
      if (!mounted) return;
      final monitor = request.monitorId;
      if (monitor != null && monitor != _monitorId) return;
      _handleRequest(request);
    });
    shellSurfaceRuntime.trayState().addListener(_onTraySearchSignal);
    if (shellSurfaceRuntime.dockAwaited) {
      _dockAwaitTimer = Timer(
        const Duration(seconds: 3),
        () => shellSurfaceRuntime.setDockAwaited(false),
      );
    }
    kitGlassBatterySaver.addListener(_onChanged);
    shellCrossSurfaceDragBus.addListener(_onCrossSurfaceDragChanged);
    _outboundDragHandoff = ShellOutboundDragHandoffController(
      ref: ref,
      services: widget.services,
      monitorId: _monitorId,
      outputBoundsOf: () => widget.environment.output.logicalRect,
      isMounted: () => mounted,
    )..start();
  }

  @override
  void dispose() {
    _outboundDragHandoff?.dispose();
    _outboundDragHandoff = null;
    shellCrossSurfaceDragBus.removeListener(_onCrossSurfaceDragChanged);
    _dragGhostCloseTimer?.cancel();
    _dragGhostCloseTimer = null;
    if (_dragGhostLayerOpen) {
      _closeKitDialogOrForce('$_dragGhostLayerKey:$_monitorId');
      _dragGhostLayerOpen = false;
    }
    _dataBusBridge?.dispose();
    _dataBusBridge = null;
    _actionHandlers?.dispose();
    _actionHandlers = null;
    _dockAwaitTimer?.cancel();
    _dockAwaitTimer = null;
    _hostPluginOptionsSub?.close();
    _hostPluginOptionsSub = null;
    _hostLocaleBridge?.dispose();
    _hostLocaleBridge = null;
    if (widget.environment.isMainOutput) {
      shellManifestRegistry.removeListener(_scheduleAppearanceSync);
      shellManifestRegistry.removeListener(_scheduleWorkAreaSync);
      _windowFrameSync?.dispose();
      _windowFrameSync = null;
      shellSurfaceInstances.removeListener(_scheduleWorkAreaSync);
      kitBarMonitorScope.removeListener(_scheduleWorkAreaSync);
      kitBarMonitorOverrides.removeListener(_scheduleWorkAreaSync);
      kitDockMonitorOverrides.removeListener(_scheduleWorkAreaSync);
      kitIslandMonitorOverrides.removeListener(_scheduleWorkAreaSync);
      kitMonitorSyncEnabled.removeListener(_scheduleWorkAreaSync);
      kitDockEnabled.removeListener(_scheduleWorkAreaSync);
      shellSurfaceRuntime.removeHostStateListener(_scheduleWorkAreaSync);
      _appearanceSync.restore();
      kitEventHooks.removeListener(_syncEventHooks);
      kitPaletteExportEnabled.removeListener(_onPaletteExportChanged);
      kitPaletteExportHook.removeListener(_onPaletteExportChanged);
      kitPaletteCustomTemplatesDir.removeListener(_onPaletteExportChanged);
      kitPaletteDeployApps.removeListener(_onPaletteExportChanged);
      kitPaletteInjectApps.removeListener(_onPaletteExportChanged);
      kitPaletteDeployUseSymlink.removeListener(_onPaletteExportChanged);
      kitPaletteSyncGsettings.removeListener(_onPaletteExportChanged);
      kitPaletteReloadSignals.removeListener(_onPaletteExportChanged);
      _closeEventHookSubs();
      _ipcEventBridge?.dispose();
      _ipcEventBridge = null;
      _wallpaperRotation?.dispose();
      _wallpaperRotation = null;
      _notifyHistoryObserver?.dispose();
      _notifyHistoryObserver = null;
      if (_searchHandler != null) {
        KitRequests.unregisterSearchHandler(_searchHandler);
        _searchHandler = null;
      }
      KitHaptics.register(null);
      unawaited(CuaAtSpiServer.instance.stop(owner: this));
      unawaited(KitIpcServer.instance.stop(owner: this));
      debugCommand.removeListener(_onDebug);
      NightLight.schedule.removeListener(_syncNightLightSchedule);
      _nightLightBridge?.dispose();
      _nightLightBridge = null;
      _nightLightScheduleTimer?.cancel();
      _nightLightScheduleTimer = null;
    }
    kitDesktopEditMode.removeListener(_onDesktopEditModeChanged);
    _closeKitDialogOrForce('$_desktopEditLayerKey:$_monitorId');
    _requests?.cancel();
    shellSurfaceRuntime.trayState().removeListener(_onTraySearchSignal);
    kitGlassBatterySaver.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    if (kitGlassBatterySaver.value) {
      final lowBattery = ref.watch(
        widget.services.battery.select(
          (b) => !b.charging && b.capacity != null && b.capacity! <= 25,
        ),
      );
      if (kitLowBatteryActive.value != lowBattery) {
        scheduleMicrotask(() => kitSetLowBatteryActive(lowBattery));
      }
    } else if (kitLowBatteryActive.value) {
      scheduleMicrotask(() => kitSetLowBatteryActive(false));
    }
    scheduleMicrotask(() {
      if (mounted) _syncPaletteExport(theme, style);
    });

    final layoutOutputs = ref.watch(
      displayLayoutProvider.select((l) => l?.outputs ?? const <DisplayOutput>[]),
    );
    final realMonitorIds = <int>[
      for (final o in layoutOutputs)
        if (!o.inputOnly) o.monitorId,
    ];
    final hasBattery = ref.watch(
      widget.services.battery.select((b) => b.capacity != null),
    );
    scheduleMicrotask(() {
      if (mounted) {
        kitSettingsContext.update(
          activePresetId: kitPreset.value,
          monitorCount: realMonitorIds.isEmpty ? 1 : realMonitorIds.length,
          hasBattery: hasBattery,
          isDark: theme.brightness == Brightness.dark,
        );
      }
    });
    final focusedMonitorId = ref.watch(
      shellControllerProvider.select((s) => s.foregroundWindow?.monitorId),
    );
    final isActiveOsdTarget = isTargetOutputActive(
      outputMonitorId: _monitorId,
      isMainOutput: widget.environment.isMainOutput,
      focusedMonitorId: focusedMonitorId,
      availableMonitorIds: realMonitorIds,
    );
    if (!isActiveOsdTarget) {
      return const SizedBox.shrink();
    }
    _ensureCoreNotificationBannerSuppressed();
    final hooks = BarRuntimeBridge.forMonitor(_monitorId);
    if (!_manifestUsesNativeOsd(shellManifestRegistry.resolveActive(kitPreset.value))) {
      return const SizedBox.shrink();
    }
    return ShellOsdHost(
      services: widget.services,
      environment: widget.environment,
      volumeAnchorKey: hooks?.volumeKey,
      controlCenterAnchorKey: hooks?.controlCenterKey,
    );
  }
}

void _suppressCoreNotificationBannerIfNeeded({
  required WidgetRef ref,
  required bool Function() isMounted,
  required bool Function() isScheduled,
  required void Function(bool) setScheduled,
}) {
  final overlays = ref.watch(shellSettingsProvider.select((s) => s.overlays));
  final needNotif =
      overlays.notifications.width > 0.0 || overlays.notifications.height > 0.0;
  final needHud =
      overlays.systemHud.width > 0.0 || overlays.systemHud.height > 0.0;
  if (!needNotif && !needHud) return;
  if (isScheduled()) return;
  setScheduled(true);
  WidgetsBinding.instance.addPostFrameCallback((_) {
    setScheduled(false);
    if (!isMounted()) return;
    final cur = ref.read(shellSettingsProvider).overlays;
    final notifier = ref.read(shellSettingsProvider.notifier);
    if (cur.notifications.width > 0.0 || cur.notifications.height > 0.0) {
      notifier.setOverlayPlacement(
        ShellOverlaySurface.notifications,
        const ShellPopupPlacement(
          anchor: ShellPopupAnchor.topRight,
          width: 0,
          height: 0,
          margin: 0,
          hoverTriggerEnabled: false,
        ),
      );
    }
    if (cur.systemHud.width > 0.0 || cur.systemHud.height > 0.0) {
      notifier.setOverlayPlacement(
        ShellOverlaySurface.systemHud,
        const ShellPopupPlacement(
          anchor: ShellPopupAnchor.bottomCenter,
          width: 0,
          height: 0,
          margin: 0,
          hoverTriggerEnabled: false,
        ),
      );
    }
  });
}

bool _manifestUsesNativeOsd(ShellManifest? manifest) {
  final osdSpec = manifest?.surfaceBySlot('primaryOsd');
  return osdSpec == null ||
      (osdSpec.enabled &&
          osdSpec.root.kind == KitModNodeKind.atom &&
          (osdSpec.root.atomId == 'osd.host' ||
              osdSpec.root.atomId == 'osd.watcher'));
}

void _closeKitDialogOrForce(String key) {
  if (!closeKitDialog(key)) forceCloseKitLayer(key);
}

PanelEdge _resolveControllerBarSide(
  BarSettings settings,
  ShellLayoutSettings layout,
) {
  final primaryBar = shellManifestRegistry
      .resolveActive(kitPreset.value)
      ?.surfaceBySlot('primaryBar');
  return resolveBarStripPanelEdge(
    surface: primaryBar,
    configuredSide: settings.barSide,
    layout: layout,
    isOverrideActive: shellManifestRegistry.activeOverrideId != null,
  );
}

double _resolveControllerBarBodyHeight(
  BarSettings settings,
  ShellLayoutSettings layout,
) {
  final thickness = settings.barHeight ?? layout.systemBarThickness;
  final margin = settings.shape == BarShape.strip ? 0.0 : settings.edgeMargin;
  return margin + math.max(BarTokens.height, thickness - margin * 2);
}
