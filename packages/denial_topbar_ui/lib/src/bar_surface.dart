import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/shell.dart' show ShellOverlayHost;
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/surfaces.dart';
import 'package:denial_flutter_sdk/system_services.dart'
    show PowerProfile, WifiNetwork;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_flutter_sdk/wallpaper.dart';
import 'package:denial_services/detached_run.dart';
import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_module_engine/kit_dock_link.dart';
import 'package:denial_services/kit_event_hooks.dart';
import 'package:denial_module_engine/kit_host.dart';
import 'package:denial_services/kit_ipc.dart';
import 'package:denial_services/kit_palette_export.dart';
import 'package:denial_design/kit_look_motion.dart';
import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_springs.dart' show Sprung;
import 'package:denial_design/kit_style.dart'
    show
        KitCcPlacement,
        KitMonitorScope,
        KitPanelStyle,
        KitScaleScope,
        KitShellArchetype,
        KitStyle,
        kitBarMonitorOverrides,
        kitBarMonitorScope,
        kitDesktopEditMode,
        kitDesktopEditSelected,
        kitDockEnabled,
        kitGlassBatterySaver,
        kitGlassFollowSystem,
        kitGlassFrost,
        kitGlassSurfaces,
        kitLowBatteryActive,
        kitPaletteExportEnabled,
        kitPaletteExportHook,
        kitSetLowBatteryActive,
        kitShellScale,
        kitStyle,
        resolveKitScale,
        kitSystemIsDark,
        setKitSystemDarkMode;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_services/kit_context_menu_actions.dart'
    show kitContextMenuActions, parseKitContextMenuCommand;
import 'package:denial_services/kit_event_hooks_store.dart'
    show kitEventHooks;
import 'package:denial_module_engine/preset_popover_packs.dart';
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_module_engine/kit_part.dart';
import 'package:denial_services/kit_requests.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_services/kit_system_settings.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'active_window.dart';
import 'app_menu.dart';
import 'app_menus.dart';
import 'bar_audio_spectrum.dart';
import 'bar_button.dart';
import 'bar_ground.dart';
import 'bar_hud.dart';
import 'debug_remote.dart';
import 'package:denial_design/kit_icons.dart';
import 'bar_menu.dart';
import 'bar_overflow.dart';
import 'bar_panel.dart';
import 'bar_parts.dart';
import 'bar_preferences.dart';
import 'bar_reserve.dart';
import 'bar_segments.dart';
import 'bar_settings.dart';
import 'bar_status.dart';
import 'bar_tokens.dart';
import 'package:denial_design/kit_typography.dart';
import 'bar_wallpaper_strip.dart';
import 'package:denial_services/caffeine.dart';
import 'package:denial_services/clock_label.dart';
import 'shell_atoms.dart';
import 'shell_popover_atoms.dart';
import 'package:denial_services/night_light.dart';
import 'package:denial_services/tray_names.dart';
import 'island/island.dart';
import 'island/island_motion.dart';
import 'island/island_options.dart';
import 'island/island_skin.dart';
import 'l10n.dart';
import 'panels/about_dialog.dart';
import 'panels/bar_settings_panel.dart';
import 'panels/control_center.dart';
import 'panels/desktop_edit_overlay.dart';
import 'panels/dialogs.dart';
import 'panels/notification_center.dart';
import 'panels/popovers.dart';
import 'package:denial_design/tile_grid.dart';
import 'panels/tray_search_panel.dart';
import 'panels/widget_gallery.dart';
import 'panels/wifi_join_dialog.dart';
import 'package:denial_services/screen_tools.dart';
import 'system_menu.dart';
import 'surface/declarative_panel_host.dart';
import 'system_menu_icon.dart';
import 'package:denial_services/system_telemetry.dart';
import 'tray_fold_bar.dart' show canonicalTrayItemKey;
import 'tray_motion_spec.dart';
import 'workspace_overview.dart';
import 'workspaces.dart';

part 'bar_actions.dart';

/// How much of the surface the floating capsule needs past the strip so its
/// shadow is not clipped.
const double barShadowExtent = BarTokens.shadowExtent;

/// The macOS 27 menu bar.
///
/// Top bar composition — system menu, app menu, status cluster, clock —
/// with a centered Dynamic Island slot. The strip
/// itself keeps macOS's own treatment: no plate by default, type drawn
/// straight on the wallpaper with the ink chosen against it.
class TopBarSurface extends ConsumerStatefulWidget {
  const TopBarSurface({
    required this.monitorId,
    required this.environment,
    required this.services,
    super.key,
  });

  final int monitorId;
  final ShellSurfaceEnvironment environment;
  final ShellServices services;

  @override
  ConsumerState<TopBarSurface> createState() => _TopBarSurfaceState();
}

class _TopBarSurfaceState extends ConsumerState<TopBarSurface>
    with _BarActions<TopBarSurface> {
  final GlobalKey _appKey = GlobalKey();
  KitPaletteTokens? _lastExportedPalette;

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
    final hookParts = rawHook.isEmpty
        ? null
        : rawHook.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    unawaited(
      KitPaletteExport.exportIfEnabled(
        enabled: true,
        tokens: tokens,
        hct: dark
            ? BarWallpaperStripCache.latestHctDark
            : BarWallpaperStripCache.latestHctLight,
        hookCommand: hookParts,
      ),
    );
  }

  void _panelChanged() {
    if (!mounted) return;
    setState(() {});
    if (kitOpenPanel.value == null) _hover();
  }

  void _onTraySearchSignal() {
    if (!mounted) return;
    final settings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    _openTraySearch(settings);
  }

  @override
  void initState() {
    super.initState();
    kitOpenPanel.addListener(_panelChanged);
    TrayFoldBus.searchSignal.addListener(_onTraySearchSignal);
    registerBarParts(outside: _hostedBarPart);
    registerBarSettingsPages(widget.services);
    registerShellAtoms(_services);
    syncKitDeclarativeModules();
    _registerShellActionHandlers();
    kitModTelemetry.addSubscriberListener(_syncModTelemetry);
    _syncModTelemetry();
    if (widget.environment.isMainOutput) {
      kitEventHooks.addListener(_syncEventHooks);
      kitPaletteExportEnabled.addListener(_onPaletteExportChanged);
      kitPaletteExportHook.addListener(_onPaletteExportChanged);
      _syncEventHooks();
      unawaited(KitIpcServer.instance.start(_handleIpcCommand, owner: this));
    }
    // Another plugin asks for the about box by name; it opens on the output
    // the request names, or on every bar's when it names none.
    _requests = KitRequests.stream.listen((request) {
      if (!mounted) return;
      final monitor = request.monitorId;
      if (monitor != null && monitor != widget.monitorId) return;
      _handleRequest(request);
    });
    startDebugRemote();
    debugCommand.addListener(_debug);
    kitBarMode.addListener(_shellChanged);
    kitHosts.addListener(_shellChanged);
    kitDockEnabled.addListener(_shellChanged);
    kitDock.addListener(_shellChanged);
    kitDockAwaited.addListener(_shellChanged);
    kitShellScale.addListener(_shellChanged);
    kitDesktopEditMode.addListener(_onDesktopEditModeChanged);
    kitBarMonitorScope.addListener(_shellChanged);
    kitBarMonitorOverrides.addListener(_shellChanged);
    BarWallpaperStripCache.addListener(_wallpaperStripChanged);
    if (kitDockAwaited.value) {
      Timer(const Duration(seconds: 3), () => kitDockAwaited.value = false);
    }
    scheduleMicrotask(() {
      if (!mounted) return;
      // Prewarm session power capabilities once on startup so the first open
      // of the System Menu already has resolved logind availability.
      ref.read(sessionPowerProvider);
      syncKitDeclarativeModules();
    });
    _syncReservation();
  }

  /// The bar's mode, the dock's switch or what the dock reports changed:
  /// draw the new mode and have the shell keep the right edge free.
  void _shellChanged() {
    if (!mounted) return;
    setState(() {});
    _syncReservation();
  }

  static const String _desktopEditLayerKey = 'denial_topbar.desktop_edit';

  void _onDesktopEditModeChanged() {
    if (!mounted) return;
    setState(() {});
    _syncReservation();
    if (!widget.environment.isMainOutput) return;
    if (kitDesktopEditMode.value) {
      final settings =
          ref.read(barSettingsProvider).value ?? BarSettings.defaults;
      showKitLayer(
        ref: ref,
        keyName: _desktopEditLayerKey,
        debugLabel: 'Desktop Edit Mode',
        dismissOnOutsideTap: false,
        passthrough: true,
        trackDialog: true,
        builder: (context, close) => DesktopEditOverlay(
          settings: settings,
          effectiveBarSide: _side,
          barHeight: _bodyHeight,
          onClose: () {
            kitDesktopEditMode.value = false;
            close();
          },
        ),
      );
    } else {
      closeKitDialog(_desktopEditLayerKey);
    }
  }

  void _wallpaperStripChanged() {
    if (!mounted) return;
    setState(() {});
  }

  bool _reserveQueued = false;

  /// One bar speaks for the shell, the one on the main output. Queued, so
  /// several changes at once are handed over as one.
  void _syncReservation() {
    if (!widget.environment.isMainOutput || _reserveQueued) return;
    _reserveQueued = true;
    scheduleMicrotask(() {
      _reserveQueued = false;
      if (!mounted) return;
      syncBarReservation(ref, widget.environment.settings.layout);
    });
  }

  StreamSubscription<KitRequest>? _requests;

  final ValueNotifier<double> _islandReserved = ValueNotifier<double>(58);
  final ValueNotifier<int> _islandToggleSignal = ValueNotifier<int>(0);
  BarAutoHideMode _lastAutoHideMode = BarAutoHideMode.always;

  bool _hidden = false;

  /// The plates the pointer is over; a bar of islands has one per zone.
  final Set<int> _overPlates = <int>{};
  bool get _overBar => _overPlates.isNotEmpty;
  bool _overIsland = false;
  bool _overSensor = false;
  Timer? _hideTimer;
  Timer? _revealTimer;
  Timer? _modTelemetryTimer;
  ProviderSubscription<SystemTelemetryState>? _modTelemetrySub;
  final KitEventHookEngine _eventHookEngine = KitEventHookEngine();
  bool _eventHookEvalQueued = false;
  final List<ProviderSubscription<Object?>> _eventHookSubs =
      <ProviderSubscription<Object?>>[];
  double _actionPreMuteVol = 0.5;
  int? _lastForegroundWindowId;

  void _registerShellActionHandlers() {
    kitActions.registerHandler('custom.command', (arg, {monitorId}) async {
      final cmd = arg?.trim() ?? '';
      if (cmd.isEmpty) return false;
      final res = await runDetached('sh', <String>['-c', cmd]);
      return res.exitCode == 0;
    });
    Future<bool> setPower(String profile) async {
      if (!mounted) return false;
      final power = ref.read(desktopPowerModesProvider);
      if (!power.systemAvailable) return false;
      final target = switch (profile.trim().toLowerCase()) {
        'performance' || 'high' => PowerProfile.performance,
        'power-saver' || 'powersave' || 'low' || 'saver' =>
          PowerProfile.powerSave,
        'balanced' => PowerProfile.balanced,
        _ => PowerProfile.next(power.systemProfile),
      };
      await ref
          .read(desktopPowerModesProvider.notifier)
          .selectSystemProfile(target);
      return true;
    }

    kitActions.registerHandler(
      'system.power_profile',
      (arg, {monitorId}) => setPower(arg ?? 'next'),
    );
    kitActions.registerHandler(
      'system.power_performance',
      (_, {monitorId}) => setPower('performance'),
    );
    kitActions.registerHandler(
      'system.power_balanced',
      (_, {monitorId}) => setPower('balanced'),
    );
    kitActions.registerHandler(
      'system.power_saver',
      (_, {monitorId}) => setPower('power-saver'),
    );
    kitActions.registerHandler('system.dark_mode', (arg, {monitorId}) {
      if (!mounted) return false;
      final cur = kitSystemIsDark(ref.read(shellSettingsProvider));
      final next = switch (arg?.trim().toLowerCase()) {
        'on' || 'dark' || 'true' => true,
        'off' || 'light' || 'false' => false,
        _ => !cur,
      };
      setKitSystemDarkMode(ref, next);
      return true;
    });
    kitActions.registerHandler('system.night_light', (_, {monitorId}) async {
      if (!mounted) return false;
      await NightLight.toggle();
      return true;
    });
    kitActions.registerHandler('system.lock', (_, {monitorId}) async {
      if (!mounted) return false;
      await ref
          .read(sessionPowerProvider.notifier)
          .request(SessionPowerAction.lock);
      return true;
    });
    kitActions.registerHandler('system.volume_up', (_, {monitorId}) {
      if (!mounted || !ref.read(_services.volumeAvailable)) return false;
      final s = ref.read(barSettingsProvider).value ?? BarSettings.defaults;
      final next = (ref.read(_services.volume) + s.statusScrollVolumeStep)
          .clamp(0.0, 1.0)
          .toDouble();
      _services.beginVolumeInteraction();
      _services.setVolume(next);
      _services.commitVolume(next);
      return true;
    });
    kitActions.registerHandler('system.volume_down', (_, {monitorId}) {
      if (!mounted || !ref.read(_services.volumeAvailable)) return false;
      final s = ref.read(barSettingsProvider).value ?? BarSettings.defaults;
      final next = (ref.read(_services.volume) - s.statusScrollVolumeStep)
          .clamp(0.0, 1.0)
          .toDouble();
      _services.beginVolumeInteraction();
      _services.setVolume(next);
      _services.commitVolume(next);
      return true;
    });
    kitActions.registerHandler('system.volume_mute', (_, {monitorId}) {
      if (!mounted || !ref.read(_services.volumeAvailable)) return false;
      final cur = ref.read(_services.volume);
      _services.beginVolumeInteraction();
      if (cur > 0.001) {
        _actionPreMuteVol = cur;
        _services.setVolume(0);
        _services.commitVolume(0);
      } else {
        final next = _actionPreMuteVol > 0.05 ? _actionPreMuteVol : 0.5;
        _services.setVolume(next);
        _services.commitVolume(next);
      }
      return true;
    });
    kitActions.registerHandler('media.play_pause', (_, {monitorId}) {
      if (!mounted) return false;
      ref.read(_services.mediaCommands).playPause();
      return true;
    });
    kitActions.registerHandler('media.next', (_, {monitorId}) {
      if (!mounted) return false;
      ref.read(_services.mediaCommands).next();
      return true;
    });
    kitActions.registerHandler('media.prev', (_, {monitorId}) {
      if (!mounted) return false;
      ref.read(_services.mediaCommands).previous();
      return true;
    });
    kitActions.registerHandler('system.wifi_toggle', (_, {monitorId}) {
      if (!mounted) return false;
      final on = ref.read(networkConnectivityProvider).snapshot.wirelessEnabled;
      unawaited(
        ref.read(networkConnectivityProvider.notifier).setWirelessEnabled(!on),
      );
      return true;
    });
    kitActions.registerHandler('system.bluetooth_toggle', (_, {monitorId}) {
      if (!mounted) return false;
      ref.read(bluetoothProvider.notifier).togglePower();
      return true;
    });
    kitActions.registerHandler('system.volume_adjust', (arg, {monitorId}) {
      if (!mounted || !ref.read(_services.volumeAvailable)) return false;
      final deltaPct = double.tryParse((arg ?? '').trim()) ?? 5;
      final next = (ref.read(_services.volume) + deltaPct / 100.0)
          .clamp(0.0, 1.0)
          .toDouble();
      _services.beginVolumeInteraction();
      _services.setVolume(next);
      _services.commitVolume(next);
      return true;
    });
    kitActions.registerHandler('system.volume_set', (arg, {monitorId}) {
      if (!mounted || !ref.read(_services.volumeAvailable)) return false;
      final pct = double.tryParse((arg ?? '').trim()) ?? 50;
      final next = (pct > 1.0 ? pct / 100.0 : pct).clamp(0.0, 1.0).toDouble();
      _services.beginVolumeInteraction();
      _services.setVolume(next);
      _services.commitVolume(next);
      return true;
    });
    kitActions.registerHandler('system.brightness_adjust', (arg, {monitorId}) {
      if (!mounted) return false;
      final output =
          ref.read(displayLayoutProvider)?.mainOutput ?? _environment.output;
      final current =
          ref.read(displayBrightnessProvider).levels[output.monitorId] ?? 1.0;
      final deltaPct = double.tryParse((arg ?? '').trim()) ?? 5;
      final next = (current + deltaPct / 100.0).clamp(0.05, 1.0).toDouble();
      final ctrl = ref.read(displayBrightnessProvider.notifier);
      ctrl.setLevel(output, next);
      ctrl.commitLevel(output, next);
      return true;
    });
    kitActions.registerHandler('system.brightness_set', (arg, {monitorId}) {
      if (!mounted) return false;
      final output =
          ref.read(displayLayoutProvider)?.mainOutput ?? _environment.output;
      final pct = double.tryParse((arg ?? '').trim()) ?? 70;
      final next = (pct > 1.0 ? pct / 100.0 : pct).clamp(0.05, 1.0).toDouble();
      final ctrl = ref.read(displayBrightnessProvider.notifier);
      ctrl.setLevel(output, next);
      ctrl.commitLevel(output, next);
      return true;
    });
    kitActions.registerHandler('workspace.switch', (arg, {monitorId}) {
      if (!mounted) return false;
      final trimmed = (arg ?? '').trim().toLowerCase();
      if (trimmed == 'prev' || trimmed == '-1') {
        _stepWorkspace(-1);
      } else {
        final targetId = int.tryParse(trimmed);
        if (targetId != null && targetId > 0) {
          _services.switchWorkspace(
            monitorId: monitorId ?? widget.monitorId,
            workspaceId: targetId,
          );
        } else {
          _stepWorkspace(1);
        }
      }
      return true;
    });
    kitActions.registerHandler('capture.region', (_, {monitorId}) async {
      await ScreenTools.captureRegion();
      return true;
    });
    kitActions.registerHandler('capture.full', (_, {monitorId}) async {
      await ScreenTools.captureFull();
      return true;
    });
    kitActions.registerHandler('capture.color_picker', (_, {monitorId}) async {
      await ScreenTools.pickColor();
      return true;
    });
    kitActions.registerHandler('panel.settings', (arg, {monitorId}) {
      if (!mounted) return false;
      final page = (arg ?? '').trim();
      _openBarSettings(pageId: page.isNotEmpty ? page : null);
      return true;
    });
    kitActions.registerHandler('shell.preset', (arg, {monitorId}) {
      if (!mounted) return false;
      final id = (arg ?? '').trim();
      if (id.isEmpty) return false;
      final preset = ShellPreset.everything
          .where((p) => p.id == id)
          .firstOrNull;
      if (preset == null) return false;
      applyShellPreset(ref, preset);
      return true;
    });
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
      ref.listenManual(_services.battery, onChange),
      ref.listenManual(
        upowerProvider.select((s) => s.snapshot?.onBattery),
        onChange,
      ),
      ref.listenManual(
        shellSettingsProvider.select(kitSystemIsDark),
        onChange,
      ),
      ref.listenManual(_services.connectedWifi, onChange),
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
    // Seed baseline snapshot once so startup never fires spurious hooks.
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
    final battery = ref.read(_services.battery);
    final upowerOnBattery = ref.read(upowerProvider).snapshot?.onBattery;
    final onAc = upowerOnBattery != null ? !upowerOnBattery : battery.charging;
    final dark = kitSystemIsDark(ref.read(shellSettingsProvider));
    final wifi = ref.read(_services.connectedWifi);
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
      unawaited(
        kitActions.invokeBinding(rule.binding, monitorId: widget.monitorId),
      );
    }
  }

  Future<String> _handleIpcCommand(KitIpcCommand cmd) async {
    if (!mounted) return 'err: unmounted';
    switch (cmd.verb) {
      case 'help':
        return 'commands: action <id> [arg] | preset <id> | editmode [on|off|toggle|bar|dock] | panel <cc|nc|wifi|bt|volume|battery|clipboard|settings|about|tray|close> | theme <dark|light|toggle> | dock <on|off|toggle> | glassfrost <0..1> | glasssurface ... | hook <trigger> | list-actions | status';
      case 'list-actions':
        return <String>[
          for (final s in kitActions.specs) '${s.id}\t${s.labelEn}',
        ].join('\n');
      case 'status':
        return jsonEncode(<String, Object?>{
          'preset': kitPreset.value,
          'dark': kitSystemIsDark(ref.read(shellSettingsProvider)),
          'dock': kitDockEnabled.value,
          'editMode': kitDesktopEditMode.value,
          'glassFrost': kitGlassFrost.value,
          'activeHooks': kitEventHooks.value.where((r) => r.enabled).length,
        });
      case 'action':
        final binding = kitActions.parseCommand(cmd.rawLine);
        if (binding == null) return 'err: invalid action';
        final ok = await kitActions.invokeBinding(
          binding,
          monitorId: widget.monitorId,
        );
        return ok ? 'ok' : 'err: unknown or unhandled action ${binding.actionId}';
      case 'hook':
        if (cmd.args.isEmpty) return 'err: missing trigger';
        final trigger = KitEventTrigger.tryParse(cmd.args.first);
        if (trigger == null) return 'err: unknown trigger ${cmd.args.first}';
        final matching = KitEventHookEngine.rulesForTrigger(
          trigger,
          kitEventHooks.value,
        );
        for (final r in matching) {
          await kitActions.invokeBinding(r.binding, monitorId: widget.monitorId);
        }
        return 'ok: fired ${matching.length}';
      default:
        _runCommandWords(cmd.words);
        return 'ok';
    }
  }
  final Map<String, List<DateTime>> _trayAttentionEvents =
      <String, List<DateTime>>{};
  Set<String> _lastTrayIds = const <String>{};

  void _syncModTelemetry([bool? hasSubscribers]) {
    final active = hasSubscribers ?? kitModTelemetry.hasSubscribers;
    if (!mounted || !active) {
      _modTelemetryTimer?.cancel();
      _modTelemetryTimer = null;
      _modTelemetrySub?.close();
      _modTelemetrySub = null;
      return;
    }
    _modTelemetrySub ??= ref.listenManual<SystemTelemetryState>(
      systemTelemetryProvider,
      (_, _) => _pushModTelemetry(),
    );
    if (_modTelemetryTimer == null) {
      scheduleMicrotask(_pushModTelemetry);
      _modTelemetryTimer = Timer.periodic(
        const Duration(seconds: 2),
        (_) => _pushModTelemetry(),
      );
    }
  }

  void _pushModTelemetry() {
    if (!mounted || !kitModTelemetry.hasSubscribers) return;
    final battery = ref.read(_services.battery);
    final sys = ref.read(systemTelemetryProvider);
    final volume = ref.read(_services.volume);
    final bright = ref.read(displayBrightnessProvider).levels[widget.monitorId];
    final wifi = ref.read(_services.connectedWifi);
    final bt = ref.read(bluetoothProvider);
    final notif = ref.read(desktopNotificationsProvider);
    final ws = ref.read(_services.workspace(widget.monitorId));
    final media = ref.read(_services.media).value;

    final btConnected = <String>[
      for (final d in bt.devices)
        if (d.connected) d.name,
    ];
    final mediaLen = media?.length.inMilliseconds ?? 0;
    final mediaPos = media?.positionAt(DateTime.now()).inMilliseconds ?? 0;
    final mediaPct = mediaLen > 0
        ? ((mediaPos / mediaLen) * 100).round().clamp(0, 100)
        : 0;
    final rxKib = sys.totalRxBytesPerSec / 1024;
    final netRxLabel = rxKib >= 1024
        ? '${(rxKib / 1024).toStringAsFixed(1)} MB/s'
        : '${rxKib.round()} KB/s';

    kitModTelemetry.updateAll(<String, Map<String, Object?>>{
      'battery': <String, Object?>{
        'percent': battery.capacity ?? 100,
        'status': battery.charging ? 'Charging' : 'On Battery',
      },
      'system': <String, Object?>{
        'cpu': ((sys.cpuUsage ?? 0) * 100).round().clamp(0, 100),
        'ram': (sys.memory.ramUsageRatio * 100).round().clamp(0, 100),
        'temp': (sys.temperatureC ?? 0).round(),
        'netRx': netRxLabel,
        'cpuHistory': <double>[
          for (final sample in sys.cpuHistory) (sample * 100).clamp(0.0, 100.0),
        ],
      },
      'audio': <String, Object?>{
        'volume': (volume * 100).round().clamp(0, 100),
      },
      'display': <String, Object?>{
        'brightness': ((bright ?? 1.0) * 100).round().clamp(0, 100),
      },
      'wifi': <String, Object?>{'ssid': wifi?.ssid ?? 'Offline'},
      'bluetooth': <String, Object?>{
        'summary': !bt.available
            ? 'Unavailable'
            : !bt.powered
            ? 'Off'
            : (btConnected.isEmpty ? 'On' : btConnected.join(', ')),
      },
      'notifications': <String, Object?>{
        'unread': notif.unreadCount,
        'dnd': notif.doNotDisturb,
      },
      'workspaces': <String, Object?>{'active': ws.active},
      'media': <String, Object?>{
        'title': media?.title ?? '',
        'artist': media?.artistLabel ?? '',
        'progress': mediaPct,
        'playing': media?.playing ?? false,
      },
    });
  }

  void _handleRequest(KitRequest request) {
    switch (request.name) {
      case KitRequests.about:
        _openAbout();
      case KitRequests.controlCentre:
        if (KitRequests.take(request)) _status?.onControlCenter();
      case KitRequests.notificationCentre:
        if (KitRequests.take(request)) _clockTap?.call();
      case KitRequests.settings:
        if (KitRequests.take(request)) _openBarSettings();
      case KitRequests.editDesktopMode:
        if (KitRequests.take(request)) {
          kitDesktopEditMode.value = !kitDesktopEditMode.value;
        }
      case BarRequests.workspaceOverview:
        if (KitRequests.take(request)) {
          if (kitOpenPanel.value == OverviewTuning.panelId) {
            closeKitPanel();
          } else {
            final anchor = _workspacesKey.currentContext != null
                ? _workspacesKey
                : (_systemKey.currentContext != null ? _systemKey : _clockKey);
            showWorkspaceOverview(
              ref: ref,
              context: context,
              anchor: anchor,
              services: _services,
              monitorId: widget.monitorId,
              side: _side,
              barHeight: _bodyHeight,
            );
          }
        }
      case BarRequests.nextWorkspace:
        if (KitRequests.take(request)) _stepWorkspace(1);
      case BarRequests.prevWorkspace:
        if (KitRequests.take(request)) _stepWorkspace(-1);
      case BarRequests.toggleIsland:
        if (KitRequests.take(request)) _islandToggleSignal.value++;
      case BarRequests.clipboard:
        if (KitRequests.take(request)) {
          if (_clipboardKey.currentContext != null) {
            final settings =
                ref.read(barSettingsProvider).value ?? BarSettings.defaults;
            showClipboardPopover(
              ref: ref,
              anchor: _clipboardKey,
              side: _side,
              barHeight: _bodyHeight,
              maxItems: settings.clipboardLimit,
            );
          } else {
            _status?.onClipboard();
          }
        }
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
          final settings =
              ref.read(barSettingsProvider).value ?? BarSettings.defaults;
          final fold = _effectiveTrayFold(settings);
          if (fold == BarTrayFold.floatingBar ||
              fold == BarTrayFold.popover ||
              fold == BarTrayFold.labeledDrawer) {
            if (_openPanelId == 'tray') {
              closeKitPanel();
            } else {
              _status?.onTray?.call();
            }
          } else if (fold == BarTrayFold.controlCenter) {
            _status?.onControlCenter();
          } else {
            TrayFoldBus.toggle();
          }
        }
      case BarRequests.toggleTrayAlwaysHidden:
        if (KitRequests.take(request)) {
          final settings =
              ref.read(barSettingsProvider).value ?? BarSettings.defaults;
          if (!settings.trayEnableAlwaysHidden) {
            KitRequests.send(
              BarRequests.toggleTrayFold,
              monitorId: widget.monitorId,
            );
            return;
          }
          final fold = _effectiveTrayFold(settings);
          if ((fold == BarTrayFold.floatingBar ||
                  fold == BarTrayFold.popover ||
                  fold == BarTrayFold.labeledDrawer) &&
              _openPanelId != 'tray') {
            TrayFoldBus.popupAlwaysHidden.value = true;
            _status?.onTray?.call();
          } else {
            TrayFoldBus.toggleAlwaysHidden();
          }
        }
      case BarRequests.searchTrayItems:
        if (KitRequests.take(request)) {
          final settings =
              ref.read(barSettingsProvider).value ?? BarSettings.defaults;
          _openTraySearch(settings);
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
      case BarRequests.widgetGallery:
        if (KitRequests.take(request)) {
          final settings =
              ref.read(barSettingsProvider).value ?? BarSettings.defaults;
          showWidgetGalleryDialog(
            ref: ref,
            services: _services,
            activeIds: settings.widgets,
            onAdd: (id, size) {
              unawaited(
                ref.read(barSettingsProvider.notifier).save((cur) {
                  final sizes = parseTileSizes(cur.tileSizes)
                    ..[id] = TileSize(size.w, size.h);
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
            onRemoveFromGrid: (id) {
              unawaited(
                ref.read(barSettingsProvider.notifier).save(
                  (cur) => cur.copyWith(
                    widgets: <String>[
                      for (final other in cur.widgets)
                        if (other != id) other,
                    ],
                  ),
                ),
              );
            },
          );
        }
      default:
        if (request.name.startsWith(BarRequests.workspacePrefix)) {
          final slot = int.tryParse(
            request.name.substring(BarRequests.workspacePrefix.length),
          );
          if (slot != null && slot >= 1 && KitRequests.take(request)) {
            final status = ref.read(_services.workspace(widget.monitorId));
            if (status.count > 0) {
              _services.switchWorkspace(
                monitorId: widget.monitorId,
                workspaceId: slot.clamp(1, status.count),
              );
            }
          }
        }
    }
  }

  BarTrayFold _effectiveTrayFold(BarSettings settings) {
    final trayOpts = settings.partOptionsFor(BarPart.statusItem('tray'));
    final statusOpts = settings.partOptionsFor(BarPart.status);
    final raw = trayOpts['trayFold'] ?? statusOpts['trayFold'];
    return raw is String
        ? BarTrayFold.parse(raw, fallback: settings.trayFoldInForce)
        : settings.trayFoldInForce;
  }

  void _stepWorkspace(int delta) {
    final status = ref.read(_services.workspace(widget.monitorId));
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
      _services.switchWorkspace(monitorId: widget.monitorId, workspaceId: next);
    }
  }

  Rect _barStripRect(BarSettings settings) {
    final bounds =
        ref.read(_services.monitorBounds(widget.monitorId)) ??
        widget.environment.output.logicalRect;
    final thickness =
        settings.barHeight ?? widget.environment.settings.layout.systemBarThickness;
    final side = settings.barSide.resolve(
      effectiveTopBarSide(widget.environment.settings.layout),
    );
    return ShellSurfacePlacement.edgeBounds(bounds, side, thickness);
  }

  static BarAutoHideRect _toAutoHideRect(Rect r) => BarAutoHideRect(
    left: r.left,
    top: r.top,
    right: r.right,
    bottom: r.bottom,
  );

  static BarAutoHideWindow _toAutoHideWindow(DenialWindow w) =>
      BarAutoHideWindow(
        id: w.objectId,
        isUserApp: w.isUserApp,
        minimized: w.minimized,
        maximized: w.maximized,
        fullscreen: w.fullscreen,
        monitorId: w.monitorId,
        workspaceId: w.workspaceId,
        geometry: w.geometry == null ? null : _toAutoHideRect(w.geometry!),
      );

  bool _autoHideActiveFor(BarSettings settings) {
    final mode = settings.barAutoHideMode;
    if (mode == BarAutoHideMode.never) return false;
    if (mode == BarAutoHideMode.always) return true;
    final shell = ref.read(shellControllerProvider);
    final activeSpace = ref.read(_services.workspace(widget.monitorId)).active;
    final barRect = _toAutoHideRect(_barStripRect(settings));
    final activeWindowId = mode == BarAutoHideMode.dodgeActive
        ? _activeBarApp(watch: false)?.id
        : null;
    return evaluateBarAutoHide(
      mode: mode,
      windows: shell.openAppWindows.map(_toAutoHideWindow),
      activeWindowId: activeWindowId,
      monitorId: widget.monitorId,
      activeWorkspace: activeSpace,
      barRect: barRect,
    );
  }

  bool get _autoHide =>
      _autoHideActiveFor(ref.read(barSettingsProvider).value ?? BarSettings.defaults);

  void _armHide([Duration? after, bool touch = false]) {
    _hideTimer?.cancel();
    _hideTimer = null;
    final settings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    if (!_autoHideActiveFor(settings) || _hidden) return;
    final delay =
        after ??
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

  @override
  void dispose() {
    kitModTelemetry.removeSubscriberListener(_syncModTelemetry);
    if (widget.environment.isMainOutput) {
      kitEventHooks.removeListener(_syncEventHooks);
      kitPaletteExportEnabled.removeListener(_onPaletteExportChanged);
      kitPaletteExportHook.removeListener(_onPaletteExportChanged);
      _closeEventHookSubs();
      closeKitDialog(_desktopEditLayerKey);
      unawaited(KitIpcServer.instance.stop(owner: this));
    }
    _hideTimer?.cancel();
    _revealTimer?.cancel();
    _modTelemetryTimer?.cancel();
    _modTelemetrySub?.close();
    _modTelemetrySub = null;
    _requests?.cancel();
    kitOpenPanel.removeListener(_panelChanged);
    TrayFoldBus.searchSignal.removeListener(_onTraySearchSignal);
    debugCommand.removeListener(_debug);
    kitBarMode.removeListener(_shellChanged);
    kitHosts.removeListener(_shellChanged);
    kitDockEnabled.removeListener(_shellChanged);
    kitDock.removeListener(_shellChanged);
    kitDockAwaited.removeListener(_shellChanged);
    kitShellScale.removeListener(_shellChanged);
    kitDesktopEditMode.removeListener(_onDesktopEditModeChanged);
    kitBarMonitorScope.removeListener(_shellChanged);
    kitBarMonitorOverrides.removeListener(_shellChanged);
    BarWallpaperStripCache.removeListener(_wallpaperStripChanged);
    _islandReserved.dispose();
    _islandToggleSignal.dispose();
    super.dispose();
  }

  @override
  PanelEdge get _side {
    final settings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    return settings.barSide.resolve(
      effectiveTopBarSide(widget.environment.settings.layout),
    );
  }

  /// How far the bar reaches from its screen edge as laid out, so a panel
  /// hangs from the bar's real inner face: a floating bar stands its margin
  /// off the edge, and that margin is under the panel too.
  @override
  double get _bodyHeight {
    final settings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    final thickness =
        settings.barHeight ?? widget.environment.settings.layout.systemBarThickness;
    final margin = _marginOf(settings);
    return margin + math.max(BarTokens.height, thickness - margin * 2);
  }

  /// Room between the bar and the screen edge it sits on; a strip has none.
  static double _marginOf(BarSettings settings) =>
      settings.shape == BarShape.strip ? 0 : settings.edgeMargin;

  @override
  ShellServices get _services => widget.services;

  @override
  ShellSurfaceEnvironment get _environment => widget.environment;

  @override
  int get _monitorId => widget.monitorId;

  BarStatusCluster? _status;
  VoidCallback? _clockTap;

  void _debug() => _runCommandWords(debugWords());

  void _runCommandWords(List<String> words) {
    final status = _status;
    if (words.isEmpty || status == null || !mounted) return;
    final number = words.length > 1 ? int.tryParse(words[1]) ?? 0 : 0;
    switch (words.first) {
      case 'close':
        kitDesktopEditMode.value = false;
        BarHudHost.dismiss(ref);
        closeKitPanel();
        closeAllKitDialogs();
        closeKitSettings();
      case 'editmode':
        final arg = words.length > 1 ? words[1] : 'toggle';
        if (arg == 'off') {
          kitDesktopEditMode.value = false;
        } else if (arg == 'dock') {
          kitDesktopEditSelected.value = 'dock';
          kitDesktopEditMode.value = true;
        } else if (arg == 'bar' || arg == 'on') {
          kitDesktopEditSelected.value = 'bar';
          kitDesktopEditMode.value = true;
        } else {
          kitDesktopEditMode.value = !kitDesktopEditMode.value;
        }
      case 'barhud':
        final kind = words.length > 1 ? words[1] : 'volume';
        final pct = words.length > 2 ? (int.tryParse(words[2]) ?? 55) : 55;
        final forceHover = words.length > 3 && words[3] == 'hover';
        final lvl = (pct / 100.0).clamp(0.0, 1.0);
        if (kind == 'close') {
          BarHudHost.dismiss(ref);
        } else if (kind == 'brightness') {
          BarHudHost.show(
            ref,
            BarHudSnapshot(
              kind: BarHudKind.brightness,
              title: '显示器',
              level: lvl,
              leadingIcon: BarIcons.sunMax,
              trailingIcon: BarIcons.sunMaxFill,
              forceHover: forceHover,
            ),
            side: _side,
            barHeight: _bodyHeight,
            hold: const Duration(seconds: 6),
            anchorRect: kitSceneRect(_controlCenterKey),
          );
        } else if (kind == 'charging') {
          BarHudHost.show(
            ref,
            BarHudSnapshot(
              kind: BarHudKind.charging,
              title: '正在充电',
              subtitle: '$pct%',
              level: lvl,
              leadingIcon: BarIcons.boltFill,
              accent: const Color(0xff30d158),
              forceHover: forceHover,
            ),
            side: _side,
            barHeight: _bodyHeight,
            hold: const Duration(seconds: 6),
            anchorRect: kitSceneRect(_controlCenterKey),
          );
        } else {
          final muted = pct <= 0;
          final anchor =
              kitSceneRect(_volumeKey) ?? kitSceneRect(_controlCenterKey);
          BarHudHost.show(
            ref,
            BarHudSnapshot(
              kind: BarHudKind.volume,
              title: '扬声器',
              level: lvl,
              leadingIcon: muted
                  ? BarIcons.speakerSlashFill
                  : BarIcons.volumeDown,
              trailingIcon: BarIcons.volumeUp,
              muted: muted,
              forceHover: forceHover,
            ),
            side: _side,
            barHeight: _bodyHeight,
            hold: forceHover
                ? const Duration(seconds: 6)
                : const Duration(milliseconds: 1800),
            anchorRect: anchor,
          );
        }
      case 'dark':
        setKitSystemDarkMode(ref, true);
      case 'light':
        setKitSystemDarkMode(ref, false);
      case 'theme':
        final mode = words.length > 1 ? words[1].toLowerCase() : 'toggle';
        if (mode == 'dark') {
          setKitSystemDarkMode(ref, true);
        } else if (mode == 'light') {
          setKitSystemDarkMode(ref, false);
        } else {
          final cur = kitSystemIsDark(ref.read(shellSettingsProvider));
          setKitSystemDarkMode(ref, !cur);
        }
      case 'panel':
        if (words.length > 1) {
          final target = words[1].toLowerCase();
          _runCommandWords(<String>[
            switch (target) {
              'nc' || 'notifications' => 'clock',
              'bt' => 'bluetooth',
              'vol' => 'volume',
              'bat' => 'battery',
              'clip' => 'clipboard',
              _ => target,
            },
            if (words.length > 2) ...words.sublist(2),
          ]);
        }
      case 'hook':
        if (words.length > 1) {
          final trigger = KitEventTrigger.tryParse(words[1]);
          if (trigger != null) {
            for (final rule in KitEventHookEngine.rulesForTrigger(
              trigger,
              kitEventHooks.value,
            )) {
              unawaited(
                kitActions.invokeBinding(
                  rule.binding,
                  monitorId: widget.monitorId,
                ),
              );
            }
          }
        }
      case 'ask':
        if (words.length > 1) {
          KitRequests.send(words[1], monitorId: widget.monitorId);
        }
      case 'action':
        final binding = kitActions.parseCommand(words.join(' '));
        if (binding != null) {
          unawaited(
            kitActions.invokeBinding(binding, monitorId: widget.monitorId),
          );
        }
      case 'preset':
        if (words.length > 1) {
          applyShellPreset(ref, ShellPreset.byId(words[1]));
        }
      case 'dock':
        if (words.length > 1 && words[1] == 'toggle') {
          kitDockEnabled.value = !kitDockEnabled.value;
        } else {
          kitDockEnabled.value = words.length < 2 || words[1] != 'off';
        }
      case 'glassfrost':
        final parsed = words.length > 1 ? double.tryParse(words[1]) : null;
        if (parsed != null && parsed.isFinite) {
          kitGlassFollowSystem.value = false;
          kitGlassFrost.value = parsed.clamp(0.0, 1.0).toDouble();
        }
      case 'glasssurface':
        if (words.length > 1 && words[1] == 'reset') {
          kitGlassSurfaces.clearAll();
        } else if (words.length > 2) {
          final tier = switch (words[1]) {
            'dock' => KitTier.dock,
            'menu' => KitTier.menu,
            'popover' => KitTier.popover,
            'card' => KitTier.card,
            _ => null,
          };
          if (tier != null) {
            if (words[2] == 'reset') {
              kitGlassSurfaces.clearTier(tier);
            } else if (words.length > 3) {
              final val = words[3] == 'null' ? null : double.tryParse(words[3]);
              kitGlassSurfaces.updateTier(tier, (cur) => switch (words[2]) {
                'frost' => cur.copyWith(frost: () => val),
                'refraction' => cur.copyWith(refraction: () => val),
                'rim' => cur.copyWith(rim: () => val),
                'blur' => cur.copyWith(blur: () => val),
                _ => cur,
              });
            }
          }
        }
      case 'cc':
        status.onControlCenter();
      case 'clock':
        _clockTap?.call();
      case 'wifi':
        status.onWifi();
      case 'bluetooth':
        status.onBluetooth();
      case 'volume':
        status.onVolume();
      case 'battery':
        status.onBattery();
      case 'clipboard':
        status.onClipboard();
      case 'system':
        _openSystemMenu();
      case 'about':
        _openAbout();
      case 'settings':
        if (words.length > 1 && int.tryParse(words[1]) == null) {
          showKitSettings(ref: ref, page: words[1]);
        } else {
          _openBarSettings(page: number);
        }
      case 'tray':
        status.onTray?.call();
      case 'trayfold':
        final fold = words.length > 1
            ? BarTrayFold.parse(words[1])
            : BarTrayFold.floatingBar;
        ref
            .read(barSettingsProvider.notifier)
            .save((s) => s.copyWith(collapseItems: true, trayFold: fold));
    }
  }

  void _runEmptyBarClick(BarEmptyClickAction action) {
    switch (action) {
      case BarEmptyClickAction.none:
        return;
      case BarEmptyClickAction.overview:
        KitRequests.send(
          BarRequests.workspaceOverview,
          monitorId: widget.monitorId,
        );
      case BarEmptyClickAction.controlCentre:
        _status?.onControlCenter();
      case BarEmptyClickAction.notifications:
        _clockTap?.call();
      case BarEmptyClickAction.toggleAutoHide:
        KitRequests.send(
          BarRequests.toggleBarAutoHide,
          monitorId: widget.monitorId,
        );
      case BarEmptyClickAction.toggleDnd:
        ref.read(desktopNotificationsProvider.notifier).toggleDoNotDisturb();
      case BarEmptyClickAction.toggleCaffeine:
        unawaited(ref.read(caffeineProvider.notifier).toggle());
      case BarEmptyClickAction.toggleTrayFold:
        KitRequests.send(
          BarRequests.toggleTrayFold,
          monitorId: widget.monitorId,
        );
      case BarEmptyClickAction.toggleTrayAlwaysHidden:
        KitRequests.send(
          BarRequests.toggleTrayAlwaysHidden,
          monitorId: widget.monitorId,
        );
      case BarEmptyClickAction.searchTrayItems:
        KitRequests.send(
          BarRequests.searchTrayItems,
          monitorId: widget.monitorId,
        );
      case BarEmptyClickAction.lockScreen:
        unawaited(
          ref.read(sessionPowerProvider.notifier).request(SessionPowerAction.lock),
        );
    }
  }

  void _runEmptyBarScroll(BarEmptyScrollAction action, double dy) {
    if (dy == 0 || action == BarEmptyScrollAction.none) return;
    switch (action) {
      case BarEmptyScrollAction.none:
        return;
      case BarEmptyScrollAction.switchWorkspace:
        final settings =
            ref.read(barSettingsProvider).value ?? BarSettings.defaults;
        final dir = dy > 0 ? 1 : -1;
        _stepWorkspace(settings.workspaceScrollReverse ? -dir : dir);
      case BarEmptyScrollAction.volume:
        if (!ref.read(_services.volumeAvailable)) return;
        final settings =
            ref.read(barSettingsProvider).value ?? BarSettings.defaults;
        final current = ref.read(_services.volume);
        final step = settings.statusScrollVolumeStep;
        final next = (current + (dy < 0 ? step : -step)).clamp(0.0, 1.0).toDouble();
        _services.beginVolumeInteraction();
        _services.setVolume(next);
        _services.commitVolume(next);
      case BarEmptyScrollAction.brightness:
        final settings =
            ref.read(barSettingsProvider).value ?? BarSettings.defaults;
        final state = ref.read(displayBrightnessProvider);
        final current = state.levels[_environment.output.monitorId];
        if (current == null) return;
        final step = settings.statusScrollBrightnessStep;
        final next = (current + (dy < 0 ? step : -step)).clamp(0.05, 1.0).toDouble();
        ref.read(displayBrightnessProvider.notifier).setLevel(
          _environment.output,
          next,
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
            islandEnabled: monOv.hideIsland
                ? false
                : baseSettings.islandEnabled,
          )
        : baseSettings;
    final fgId = ref.watch(
      shellControllerProvider.select((s) => s.foregroundWindow?.objectId),
    );
    if (kitGlassBatterySaver.value) {
      final lowBattery = ref.watch(
        _services.battery.select(
          (b) => !b.charging && b.capacity != null && b.capacity! <= 25,
        ),
      );
      if (kitLowBatteryActive.value != lowBattery) {
        scheduleMicrotask(() => kitSetLowBatteryActive(lowBattery));
      }
    } else if (kitLowBatteryActive.value) {
      scheduleMicrotask(() => kitSetLowBatteryActive(false));
    }
    if (_lastForegroundWindowId != null && _lastForegroundWindowId != fgId) {
      scheduleMicrotask(TrayFoldBus.notifyFocusChanged);
    }
    _lastForegroundWindowId = fgId;

    if (settings.traySurfaceAttentionItems && settings.showTray) {
      final trayIdsList = ref.watch(_services.trayItemIds);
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
          final isHidden =
              hiddenOrAlways.contains(key) ||
              (settings.collapseItems && !settings.trayShown.contains(key));
          if (!isHidden) continue;
          final list = _trayAttentionEvents.putIfAbsent(key, () => <DateTime>[])
            ..removeWhere((t) => t.isBefore(cutoff))
            ..add(now);
          if (list.length >= 3) {
            final sec = math.max(6, settings.trayTempShowSeconds);
            scheduleMicrotask(() => TrayFoldBus.tempShow(key, sec));
          }
        }
      }
      _lastTrayIds = currentSet;
    } else {
      _lastTrayIds = const <String>{};
      if (_trayAttentionEvents.isNotEmpty) _trayAttentionEvents.clear();
    }
    if (settings.barAutoHideMode != BarAutoHideMode.never &&
        settings.barAutoHideMode != BarAutoHideMode.always) {
      final activeSpace = ref.watch(
        _services.workspace(widget.monitorId).select((s) => s.active),
      );
      final barRect = _toAutoHideRect(_barStripRect(settings));
      if (settings.barAutoHideMode == BarAutoHideMode.dodgeActive) {
        final desktopVisible = ref.watch(_services.desktopVisible);
        final activeWinId = ref.watch(
          _services.windows(widget.monitorId).select((windows) {
            return resolveActiveBarWindow(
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
            )?.id;
          }),
        );
        ref.watch(
          shellControllerProvider.select((s) {
            if (activeWinId == null) return false;
            final fg = s.windowByObjectId(activeWinId);
            if (fg == null) return false;
            return evaluateBarAutoHide(
              mode: BarAutoHideMode.dodgeActive,
              windows: <BarAutoHideWindow>[_toAutoHideWindow(fg)],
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
              windows: s.openAppWindows.map(_toAutoHideWindow),
              activeWindowId: null,
              monitorId: widget.monitorId,
              activeWorkspace: activeSpace,
              barRect: barRect,
            ),
          ),
        );
      }
    }
    final thickness =
        settings.barHeight ?? widget.environment.settings.layout.systemBarThickness;
    final theme = context.shellTheme;
    final attached = settings.shape == BarShape.strip;
    final margin = _marginOf(settings);
    final bodyHeight = math.max(BarTokens.height, thickness - margin * 2);
    final wallpaper = ref.watch(wallpaperAccentProvider).color;
    BarWallpaperStripCache.seedFallback(wallpaper.toARGB32());
    final outputName = widget.environment.output.name;
    final wallAssignment = ref.watch(
      wallpaperControllerProvider.select((s) => s.assignment),
    );
    final screenSize = MediaQuery.sizeOf(context);
    final aspectRatio = screenSize.height > 0
        ? screenSize.width / screenSize.height
        : 1.5;
    final stripSample = BarWallpaperStripCache.sampleFor(
      resource: wallAssignment.forOutput(outputName),
      alignment: wallAssignment.alignmentForOutput(outputName),
      darkness: wallAssignment.outputDarknessOverrides[outputName] ??
          wallAssignment.allDarkness,
      zoom: wallAssignment.zoomForOutput(outputName),
      side: _side,
      aspectRatio: aspectRatio,
    );
    final style = KitStyle.of(context);
    _syncPaletteExport(theme, style);
    final ink = BarGroundLayer.inkFor(
      wallpaper,
      settings,
      theme,
      archetype: style.archetype,
      stripSample: stripSample,
      style: style,
    );
    final zones = settings.zones;
    // A bar that draws only its island has one whatever the layout says.
    final mode = kitBarModeInForce;
    // What the island's switches come to as things stand is decided in one
    // place, which the settings page draws from too.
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
      top: _side == PanelEdge.top,
    );
    final islandAvailable = islandOptions.present;
    final density = style.density.clamp(0.75, 1.35);
    final compact = settings.barCompactMode;
    final workspaceInIsland = settings.workspacesInIsland;
    final gap = settings.partGap * density * (compact ? 0.55 : 1.0);

    final workspaceStatus = ref.watch(_services.workspace(widget.monitorId));
    final workspaceEnabled = ref.watch(_services.workspacesEnabled);
    final islandWorkspaceWidth = workspaceEnabled && workspaceStatus.count > 0
        ? workspacesExtent(
                workspaceStatus.count,
                settings.workspaceStyle,
                gnome: style.archetype == KitShellArchetype.gnome && _horizontal,
              ) +
              4.0
        : 0.0;

    void clockTap() => _openClock(settings);
    Widget clockIn(KitPartContext part) => _BarClockPart(
      clockKey: _clockKey,
      services: _services,
      settings: settings,
      options: part.options,
      ink: part.ink,
      vertical: !_horizontal,
      crossExtent: bodyHeight,
      open: _openPanelId == 'clock',
      onTap: clockTap,
      resolveParts: (ctx, now) => _clockParts(
        ctx,
        settings: settings,
        now: now,
        options: part.options,
      ),
    );

    BarButton.tips = settings.barTooltipEnabled && _horizontal;
    BarButton.tipDelayMs = settings.barTooltipDelayMs;
    _clockTap = clockTap;
    final statusPartOpts = settings.partOptionsFor(BarPart.status);
    final statusSpacing = statusPartOpts['compact'] == true
        ? 2.0
        : ((statusPartOpts['spacing'] as num?)
                  ?.toDouble()
                  .clamp(0.0, 16.0) ??
              (compact ? math.min(gap, 3.0) : gap));
    final statusSettings = _statusSettings(settings, statusPartOpts);
    final status = _statusFor(
      settings: statusSettings,
      ink: ink,
      crossExtent: bodyHeight,
      spacing: statusSpacing,
    );

    // macOS measures 31 pt on a machine whose bar is taller than 24; on a
    // 24 pt strip the capsule takes the strip's own height, capped so the
    // pill never fills it edge to edge.
    final islandHeight = settings.islandNotch && _side == PanelEdge.top
        ? math.max(BarTokens.islandMinHeight, bodyHeight)
        : math.max(
            BarTokens.islandMinHeight,
            math.min(BarTokens.islandHeight, bodyHeight - 5),
          );

    _status = status;
    final islandWorkspaceSettings = _workspaceSettings(
      settings,
      settings.partOptionsFor(BarPart.workspaces),
    );
    final island = islandAvailable
        ? Island(
            services: _services,
            monitorId: widget.monitorId,
            settings: islandOptions.effective,
            height: islandHeight,
            reserved: _islandReserved,
            dateLabelFor: (ctx, now) =>
                _dateLabel(ctx, settings, now),
            onControlCenter: status.onControlCenter,
            onNotifications: clockTap,
            notch: settings.islandNotch && _side == PanelEdge.top,
            toggleSignal: _islandToggleSignal,
            workspace: workspaceInIsland
                ? BarWorkspaces(
                    services: _services,
                    monitorId: widget.monitorId,
                    ink: IslandSkin.of(
                      context,
                      notch: settings.islandNotch && _side == PanelEdge.top,
                    ).ink,
                    settings: islandWorkspaceSettings,
                    side: _side,
                    barHeight: bodyHeight,
                  )
                : null,
            workspaceWidth: workspaceInIsland ? islandWorkspaceWidth : 0.0,
          )
        : null;

    if (mode != KitBarMode.shown) {
      // No strip, so nothing to hide, nothing under the pointer and no room
      // kept free: the island floats where it always sat, or nothing shows.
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
            top: settings.islandNotch && _side == PanelEdge.top
                ? 0
                : margin + (bodyHeight - islandHeight) / 2,
            child: Align(alignment: Alignment.topCenter, child: island),
          ),
        ],
      );
    }

    // What each part draws in this bar. A part is given the ink of the spot
    // it lands on, and keeps its anchor wherever that is.
    final loneStatus = zones.loneStatusItems;
    final allSiblings = zones.parts.toList(growable: false);
    final builders = <String, BarPartBuilder>{
      BarPart.system: (part) => BarSystemMenu(
        key: _systemKey,
        glyph: SystemMenuGlyph(
          iconId: settings.systemMenuIcon,
          ink: part.ink,
          colorful: settings.systemMenuIconColorful,
          customImagePath: settings.systemMenuIconPath,
        ),
        open: _openPanelId == 'system',
        ink: part.ink,
        horizontal: _horizontal,
        onToggle: _openSystemMenu,
        onOpenLauncher: _services.toggleLauncher,
      ),
      BarPart.workspaces: (part) => KeyedSubtree(
        key: _workspacesKey,
        child: BarWorkspaces(
          services: _services,
          monitorId: widget.monitorId,
          ink: part.ink,
          settings: _workspaceSettings(settings, part.options),
          vertical: !_horizontal,
          side: _side,
          barHeight: bodyHeight,
        ),
      ),
      BarPart.app: (part) =>
          _AppMenuPart(bar: this, ink: part.ink, options: part.options),
      BarPart.windowTitle: (part) =>
          _WindowTitlePart(bar: this, ink: part.ink, options: part.options),
      BarPart.taskbar: (part) =>
          _TaskbarPart(bar: this, ink: part.ink, options: part.options),
      BarPart.clock: clockIn,
      BarPart.privacy: (part) => BarPrivacyPill(
        ink: part.ink,
        alwaysShow: part.options['alwaysShowDot'] == true,
        horizontal: _horizontal,
        crossExtent: bodyHeight,
      ),
      BarPart.caffeine: (part) => BarCaffeinePill(
        key: _caffeineKey,
        ink: part.ink,
        open: _openPanelId == 'caffeine',
        peek: settings.widgetPeek,
        horizontal: _horizontal,
        crossExtent: bodyHeight,
        showCountdown: part.options['showCountdown'] is bool
            ? part.options['showCountdown'] as bool
            : true,
        onTap: () => showCaffeinePopover(
          ref: ref,
          anchor: _caffeineKey,
          side: _side,
          barHeight: _bodyHeight,
        ),
        onToggle: () => unawaited(ref.read(caffeineProvider.notifier).toggle()),
      ),
      BarPart.vitals: (part) => BarVitalsPill(
        key: _vitalsKey,
        services: _services,
        settings: settings,
        ink: part.ink,
        open: _openPanelId == 'vitals',
        horizontal: _horizontal,
        crossExtent: bodyHeight,
        metrics: part.options['metrics'] is List
            ? (part.options['metrics'] as List).whereType<String>().toList()
            : null,
        showIcons: part.options['showIcons'] is bool
            ? part.options['showIcons'] as bool
            : null,
        onTap: () => showSystemVitalsPopover(
          ref: ref,
          anchor: _vitalsKey,
          services: _services,
          side: _side,
          barHeight: _bodyHeight,
          onOpenSettings: () {
            closeKitPanel();
            _openBarSettings(pageId: 'bar.items');
          },
        ),
      ),
      BarPart.media: (part) => BarMediaPill(
        services: _services,
        ink: part.ink,
        visibility: settings.mediaVisibility,
        secondaryOpen: _openPanelId == 'status-item-menu:media',
        peek: settings.widgetPeek,
        horizontal: _horizontal,
        crossExtent: bodyHeight,
        maxWidth: (part.options['maxWidth'] as num?)?.toDouble() ?? 170,
        showArtist: part.options['showArtist'] is bool
            ? part.options['showArtist'] as bool
            : false,
        scrollSeek: part.options['scrollSeek'] is bool
            ? part.options['scrollSeek'] as bool
            : true,
      ),
      BarPart.spectrum: (part) => BarAudioSpectrumPill(
        services: _services,
        ink: part.ink,
        horizontal: _horizontal,
        crossExtent: bodyHeight,
        bandCount: (part.options['bands'] as num?)?.round() ?? 12,
        width: (part.options['width'] as num?)?.toDouble() ?? 56,
        style: part.options['style'] as String? ?? 'bars',
        hideWhenIdle: part.options['hideWhenIdle'] is bool
            ? part.options['hideWhenIdle'] as bool
            : true,
        captureAllAudio: part.options['captureAllAudio'] is bool
            ? part.options['captureAllAudio'] as bool
            : false,
        useAccent: part.options['useAccent'] is bool
            ? part.options['useAccent'] as bool
            : false,
      ),
      BarPart.clipboard: (part) => BarClipboardPill(
        key: _clipboardKey,
        ink: part.ink,
        open: _openPanelId == 'clipboard',
        peek: settings.widgetPeek,
        horizontal: _horizontal,
        crossExtent: bodyHeight,
        showCount: part.options['showCount'] is bool
            ? part.options['showCount'] as bool
            : true,
        onTap: () => showClipboardPopover(
          ref: ref,
          anchor: _clipboardKey,
          side: _side,
          barHeight: _bodyHeight,
          maxItems: settings.clipboardLimit,
        ),
      ),
      BarPart.status: (part) => status.view(ink: part.ink, omit: loneStatus),
      for (final item in barStatusItems)
        BarPart.statusItem(item): (part) => item == 'tray' &&
                part.options.isNotEmpty
            ? _statusFor(
                settings: _statusSettings(settings, part.options),
                ink: part.ink,
                crossExtent: bodyHeight,
                spacing: statusSpacing,
              ).view(ink: part.ink, only: item)
            : status.view(ink: part.ink, only: item),
      // The island itself floats over the bar; in the row it only holds its
      // width open.
      BarPart.island: (_) => ValueListenableBuilder<double>(
        valueListenable: _islandReserved,
        // The slot follows the pill on a spring of the same family, dead
        // beat, so the parts beside it give way as the pill grows.
        builder: (context, width, _) => Sprung(
          target: width,
          tuning: IslandFeel.of(KitStyle.of(context)).slot,
          tolerance: 0.05,
          builder: (context, value, _) =>
              SizedBox(width: math.max(0.0, value)),
        ),
      ),
    };

    KitPartContext partContextFor(String id, Color partInk) {
      final kitPart = kitParts[id];
      final overrides = settings.partOptionsFor(id);
      final baseDefaults = _effectivePartDefaults(
        id,
        settings,
        kitPart?.defaultOptions ?? const <String, Object?>{},
      );
      final options = kitPart != null
          ? resolveKitOptions(kitPart.optionsSchema, baseDefaults, overrides)
          : resolveKitOptions(const <KitPartOption>[], baseDefaults, overrides);
      return KitPartContext(
        edge: _side.kitEdge,
        axis: _horizontal ? Axis.horizontal : Axis.vertical,
        crossExtent: bodyHeight,
        ink: partInk,
        options: options,
        hostExtent: _bodyHeight,
        siblings: allSiblings,
        monitorId: widget.monitorId,
        services: _services,
        environment: _environment,
      );
    }

    /// The widgets of one zone, in order, with the bar's gaps between them.
    /// [flexible] lets a spacer take the room left; a zone that sizes itself
    /// to its content has none to give, so there a spacer is a wide gap.
    List<Widget> row(
      List<String> ids,
      Color ink, {
      required bool flexible,
    }) {
      final pillActive = settings.partPill != BarPartPill.none;
      final resolvedInk = pillActive ? theme.colors.textPrimary : ink;
      final widgets = <Widget>[];
      for (var index = 0; index < ids.length; index++) {
        final id = ids[index];
        if (index > 0 && BarPart.gapBetween(ids[index - 1], id)) {
          widgets.add(SizedBox.square(dimension: gap));
        }
        final part = partContextFor(id, resolvedInk);
        final gestures = KitPartGestures.fromJson(part.options['gestures']);
        Widget cell = switch (id) {
          BarPart.spacer =>
            flexible
                ? const Spacer()
                : SizedBox.square(dimension: math.max(gap, 6) * 2),
          BarPart.gap => SizedBox.square(dimension: gap),
          BarPart.separator => _BarSeparator(
            ink: ink,
            horizontal: _horizontal,
          ),
          BarPart.island => KitPartView(id: id, part: part),
          // Status cluster wraps each individual status item in its own pill
          // inside BarStatusCluster rather than fusing the whole cluster.
          BarPart.status => KitPartView(id: id, part: part),
          BarPart.clock
              when style.archetype == KitShellArchetype.hyprpanel &&
                  settings.partPill == BarPartPill.split &&
                  _horizontal =>
            KitPartView(id: id, part: part),
          _ => pillActive
              ? barPartPillBox(
                  pill: settings.partPill,
                  theme: theme,
                  style: style,
                  id: id,
                  bodyHeight: bodyHeight,
                  horizontal: _horizontal,
                  child: KitPartView(id: id, part: part),
                )
              : KitPartView(id: id, part: part),
        };
        if (gestures.hasAny &&
            id != BarPart.spacer &&
            id != BarPart.gap &&
            id != BarPart.separator) {
          cell = _BarPartGestureWrapper(
            gestures: gestures,
            monitorId: widget.monitorId,
            child: cell,
          );
        }
        widgets.add(cell);
      }
      return widgets;
    }

    // The island takes the centre for itself: it grows from the middle of
    // the screen, and a neighbour would push it off that line.
    final centreIds = islandAvailable
        ? const <String>[BarPart.island]
        : <String>[
            for (final id in zones.center)
              if (id != BarPart.island) id,
          ];

    final axis = _horizontal ? Axis.horizontal : Axis.vertical;
    // Pointed caps work on both horizontal and vertical non-strip bars.
    final arrow = settings.cap == BarCap.arrow && !attached;
    final radius = attached || settings.cap == BarCap.square
        ? BorderRadius.zero
        : BorderRadius.circular(settings.cornerRadius);
    final pad = settings.contentPadding * density * (compact ? 0.65 : 1.0);
    EdgeInsets along(double before, double after) => _horizontal
        ? EdgeInsets.only(left: before, right: after)
        : EdgeInsets.only(top: before, bottom: after);

    /// Reports the pointer and takes the bar's own menu over one plate.
    Widget interactive(int plate, String label, Widget child) {
      // Empty-bar gestures and the bar's background "Menu Bar Settings…" menu
      // live strictly on the layer *behind* `child`, so opaque bar buttons
      // (status icons, tray items, clock, etc.) block hit-testing and never
      // collide with or bubble into the bar background's right-click menu.
      final bodyChild = Stack(
        fit: StackFit.passthrough,
        children: <Widget>[
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown:
                  settings.barEmptyMiddleClickAction ==
                      BarEmptyClickAction.none
                  ? null
                  : (event) {
                      if (event.buttons & kMiddleMouseButton != 0) {
                        _runEmptyBarClick(settings.barEmptyMiddleClickAction);
                      }
                    },
              onPointerSignal:
                  settings.barEmptyScrollAction == BarEmptyScrollAction.none
                  ? null
                  : (event) {
                      if (event is PointerScrollEvent) {
                        _runEmptyBarScroll(
                          settings.barEmptyScrollAction,
                          event.scrollDelta.dy,
                        );
                      }
                    },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onDoubleTap:
                    settings.barEmptyDoubleClickAction ==
                        BarEmptyClickAction.none
                    ? null
                    : () =>
                        _runEmptyBarClick(settings.barEmptyDoubleClickAction),
                onSecondaryTapUp: (details) => showBarMenu(
                  ref: ref,
                  panelId: 'context',
                  at: details.globalPosition,
                  entries: (context) {
                    final zh = Localizations.localeOf(context).languageCode == 'zh';
                    final custom = kitContextMenuActions.forSurface('bar');
                    return <BarMenuEntry>[
                      BarMenuItem(
                        label: kitDesktopEditMode.value
                            ? context.tr('Exit Edit Mode')
                            : context.tr('Edit Desktop Layout…'),
                        onSelected: () {
                          kitDesktopEditSelected.value = 'bar';
                          kitDesktopEditMode.value = !kitDesktopEditMode.value;
                        },
                      ),
                      if (custom.isNotEmpty) const BarMenuSeparator(),
                      for (final binding in custom)
                        () {
                          final isCustomCmd =
                              binding.actionId == 'custom.command' &&
                              binding.arg != null &&
                              binding.arg!.trim().isNotEmpty;
                          final parsedCmd = isCustomCmd
                              ? parseKitContextMenuCommand(binding.arg!)
                              : null;
                          final label = parsedCmd != null
                              ? parsedCmd.label
                              : (kitActions.byId(binding.actionId)?.label(
                                      chinese: zh,
                                    ) ??
                                    (binding.arg ?? binding.actionId));
                          final execBinding = parsedCmd != null
                              ? KitActionBinding(
                                  actionId: 'custom.command',
                                  arg: parsedCmd.command,
                                )
                              : binding;
                          return BarMenuItem(
                            label: label,
                            onSelected: () => unawaited(
                              kitActions.invokeBinding(
                                execBinding,
                                monitorId: widget.monitorId,
                              ),
                            ),
                          );
                        }(),
                      const BarMenuSeparator(),
                      BarMenuItem(
                        label: context.tr('Menu Bar Settings…'),
                        onSelected: _openBarSettings,
                      ),
                    ];
                  },
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
          child,
        ],
      );
      return ShellInputRegion(
        debugLabel: label,
        child: MouseRegion(
          onEnter: (_) {
            _overPlates.add(plate);
            _hover();
          },
          onExit: (_) {
            _overPlates.remove(plate);
            _hover();
          },
          child: Listener(
            onPointerDown: (event) {
              if (event.kind != PointerDeviceKind.mouse) {
                _armHide(null, true);
              }
            },
            child: bodyChild,
          ),
        ),
      );
    }

    final separate = settings.shape == BarShape.islands;
    // A plate that went away under the pointer never reported it leaving.
    _overPlates.removeWhere(
      (plate) => separate
          ? (plate == 1 ? centreIds : zones.zone(plate)).isEmpty
          : plate != 0,
    );
    final Widget content;
    if (separate) {
      final base = BarGroundLayer.baseFor(
        wallpaper,
        settings,
        theme,
        archetype: style.archetype,
      );
      final alternate = BarGroundLayer.alternateFor(base, theme);
      final plain = settings.ground == BarGround.none;

      /// One zone on a plate of its own, or on a run of pointed segments
      /// that its separators cut it into.
      Widget? zonePlate(int zone, List<String> ids) {
        if (ids.isEmpty) return null;
        final Widget plate;
        if (arrow) {
          final runs = BarZones.segments(ids);
          if (runs.isEmpty) return null;
          final edges = barZoneEdges(zone, runs.length);
          final depth = barArrowDepth(bodyHeight);
          plate = Flex(
            direction: axis,
            mainAxisSize: MainAxisSize.min,
            // Every segment spans the bar cross-extent, so the points meet.
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (var index = 0; index < runs.length; index++)
                BarGroundLayer(
                  settings: settings,
                  borderRadius: BorderRadius.zero,
                  backdrop: wallpaper,
                  edges: edges[index],
                  side: _side,
                  fill: index.isOdd ? alternate : null,
                  child: Padding(
                    padding: along(
                      pad + barEdgeInset(edges[index].left, depth),
                      pad + barEdgeInset(edges[index].right, depth),
                    ),
                    child: Flex(
                      direction: axis,
                      mainAxisSize: MainAxisSize.min,
                      children: row(
                        runs[index],
                        index.isOdd && !plain
                            ? BarGroundLayer.inkOn(alternate)
                            : ink,
                        flexible: false,
                      ),
                    ),
                  ),
                ),
            ],
          );
        } else {
          final runs = BarZones.segments(ids);
          if (runs.length > 1) {
            final sepGap = math.max(gap, 6.0);
            plate = Flex(
              direction: axis,
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (var index = 0; index < runs.length; index++) ...<Widget>[
                  if (index > 0) SizedBox.square(dimension: sepGap),
                  BarGroundLayer(
                    settings: settings,
                    borderRadius: radius,
                    backdrop: wallpaper,
                    child: Padding(
                      padding: along(pad, pad),
                      child: Flex(
                        direction: axis,
                        mainAxisSize: MainAxisSize.min,
                        children: row(runs[index], ink, flexible: false),
                      ),
                    ),
                  ),
                ],
              ],
            );
          } else {
            plate = BarGroundLayer(
              settings: settings,
              borderRadius: radius,
              backdrop: wallpaper,
              child: Padding(
                padding: along(pad, pad),
                child: Flex(
                  direction: axis,
                  mainAxisSize: MainAxisSize.min,
                  children: row(ids, ink, flexible: false),
                ),
              ),
            );
          }
        }
        return interactive(
          zone,
          'denial_topbar.bar.$zone',
          SizedBox(
            width: _horizontal ? null : bodyHeight,
            height: _horizontal ? bodyHeight : null,
            child: plate,
          ),
        );
      }

      content = _BarRow(
        horizontal: _horizontal,
        leading: <Widget>[?zonePlate(0, zones.start)],
        // The island is its own plate.
        centre: islandAvailable
            ? row(centreIds, ink, flexible: false).single
            : zonePlate(1, centreIds),
        trailing: <Widget>[?zonePlate(2, zones.end)],
        bodyHeight: bodyHeight,
        ink: ink,
        onOpenOverflow: (id, anchor, items) => _openPanel(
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
      );
    } else {
      final centre = row(centreIds, ink, flexible: false);
      content = _BarRow(
        horizontal: _horizontal,
        leading: row(zones.start, ink, flexible: _horizontal),
        centre: centre.isEmpty
            ? null
            : centre.length == 1
            ? centre.single
            : Flex(
                direction: axis,
                mainAxisSize: MainAxisSize.min,
                children: centre,
              ),
        trailing: row(zones.end, ink, flexible: _horizontal),
        bodyHeight: bodyHeight,
        ink: ink,
        onOpenOverflow: (id, anchor, items) => _openPanel(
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
      );
    }

    // Edge insets: left 8 px, right 6 px.
    final inset = settings.endInset;
    final padding = !_horizontal
        ? EdgeInsets.symmetric(
            vertical: inset ?? (compact ? 5.0 : BarTokens.insetLeft),
          )
        : attached
        ? EdgeInsets.only(
            left: inset ?? (compact ? 5.0 : BarTokens.insetLeft),
            right: inset ?? (compact ? 4.0 : BarTokens.insetRight),
          )
        : EdgeInsets.symmetric(
            horizontal: inset ?? (compact ? 9.0 : BarTokens.insetFloating),
          );

    Widget hosted = BarHost(builders: builders, child: content);
    if (settings.ground == BarGround.none && ink == const Color(0xffffffff)) {
      hosted = DefaultTextStyle.merge(
        style: const TextStyle(
          shadows: <Shadow>[
            Shadow(
              color: Color(0x52000000),
              blurRadius: 3.5,
              offset: Offset(0, 0.75),
            ),
          ],
        ),
        child: hosted,
      );
    }
    if (settings.textScale != 1) {
      hosted = MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(settings.textScale)),
        child: hosted,
      );
    }

    Widget bar;
    if (separate) {
      bar = Padding(padding: padding, child: hosted);
    } else {
      // One plate under the whole bar; pointed ends keep the content clear
      // of the cut.
      final ends = arrow
          ? const (left: BarEdge.point, right: BarEdge.point)
          : null;
      final clear = arrow
          ? barEdgeInset(BarEdge.point, barArrowDepth(bodyHeight))
          : 0.0;
      bar = interactive(
        0,
        'denial_topbar.bar',
        Padding(
          padding: padding,
          child: BarGroundLayer(
            settings: settings,
            borderRadius: radius,
            backdrop: wallpaper,
            stripSample: stripSample,
            edges: ends,
            concaveEdge: settings.concaveEdge && attached,
            side: _side,
            child: pad + clear == 0
                ? hosted
                : Padding(
                    padding: along(pad + clear, pad + clear),
                    child: hosted,
                  ),
          ),
        ),
      );
    }

    // Top feather wash: with no veil the type can land on a busy
    // wallpaper, so a short gradient sits under the strip.
    final feather = BarFeather(
      tint: ink == const Color(0xffffffff)
          ? const Color(BarTokens.plateDark)
          : const Color(BarTokens.plateLight),
      height: bodyHeight,
      visible: settings.ground == BarGround.none && _horizontal,
      side: _side,
    );

    final stripAlignment = switch (_side) {
      PanelEdge.bottom => Alignment.bottomCenter,
      PanelEdge.left => Alignment.centerLeft,
      PanelEdge.right => Alignment.centerRight,
      _ => Alignment.topCenter,
    };
    final strip = Align(
      alignment: stripAlignment,
      child: Padding(
        padding: EdgeInsets.all(margin),
        child: KeyedSubtree(
          child: SizedBox(
            width: _horizontal ? double.infinity : bodyHeight,
            height: _horizontal ? bodyHeight : double.infinity,
            child: Stack(
              fit: StackFit.expand,
              // The feather fades past the strip into the shadow margin the
              // surface already reserves.
              clipBehavior: Clip.none,
              children: <Widget>[
                Positioned(
                  left: 0,
                  right: 0,
                  top: _side == PanelEdge.bottom ? null : 0,
                  bottom: _side == PanelEdge.bottom ? 0 : null,
                  child: feather,
                ),
                bar,
              ],
            ),
          ),
        ),
      ),
    );
    final body = Stack(
      children: <Widget>[
        Positioned.fill(child: strip),
        if (island != null)
          Positioned(
            left: 0,
            right: 0,
            top: settings.islandNotch && _side == PanelEdge.top
                ? 0
                : margin + (bodyHeight - islandHeight) / 2,
            child: Align(
              alignment: Alignment.topCenter,
              child: MouseRegion(
                opaque: false,
                onEnter: (_) {
                  _overIsland = true;
                  _hover();
                },
                onExit: (_) {
                  _overIsland = false;
                  _hover();
                },
                child: island,
              ),
            ),
          ),
      ],
    );

    final autoHideActive = _autoHideActiveFor(settings);
    if (!autoHideActive) {
      _hideTimer?.cancel();
      _hideTimer = null;
      if (_hidden) {
        scheduleMicrotask(() {
          if (mounted && _hidden && !_autoHide) {
            setState(() => _hidden = false);
          }
        });
      }
    } else if (!_hidden && _hideTimer == null) {
      _armHide();
    }
    final hidden = autoHideActive && _hidden;
    final away = thickness + barShadowExtent;
    final direction = switch (_side) {
      PanelEdge.bottom => const Offset(0, 1),
      PanelEdge.left => const Offset(-1, 0),
      PanelEdge.right => const Offset(1, 0),
      _ => const Offset(0, -1),
    };
    final surfaceStack = Stack(
      children: <Widget>[
        Align(
          alignment: stripAlignment,
          child: IgnorePointer(
            ignoring: !hidden,
            child: ShellInputRegion(
              debugLabel: 'denial_topbar.reveal',
              active: hidden,
              child: MouseRegion(
                onEnter: (_) {
                  _overSensor = true;
                  _hover();
                },
                onExit: (_) {
                  _overSensor = false;
                  _hover();
                },
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (event) =>
                      _reveal(touch: event.kind != PointerDeviceKind.mouse),
                  child: SizedBox(
                    width: _horizontal ? double.infinity : thickness,
                    height: _horizontal ? thickness : double.infinity,
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: Sprung(
            target: hidden ? 1 : 0,
            tuning: _statusBarSpringTuning(),
            builder: (context, t, child) => Transform.translate(
              offset: direction * (away * t),
              child: Opacity(
                opacity: (1 - t * 0.6).clamp(0.0, 1.0),
                child: child,
              ),
            ),
            child: body,
          ),
        ),
        if (widget.environment.isMainOutput)
          BarHudWatcher(
            services: _services,
            settings: settings,
            monitorId: widget.monitorId,
            side: _side,
            barHeight: bodyHeight,
            enabled: true,
            volumeAnchorKey: _volumeKey,
            controlCenterAnchorKey: _controlCenterKey,
          ),
      ],
    );
    final hostScale = widget.environment.shellScale > 0
        ? widget.environment.shellScale
        : 1.0;
    if (widget.environment.isMainOutput) {
      ref.listen<(double?, BarSide?)>(
        barSettingsProvider.select(
          (v) => (v.value?.barHeight, v.value?.barSide),
        ),
        (_, _) => _syncReservation(),
      );
      rememberBarReserveContext(
        hostScale: hostScale,
        barHeight: settings.barHeight,
        barSide: settings.barSide,
        layoutSystemBarSide: widget.environment.settings.layout.systemBarSide,
      );
    }
    final effectiveScale = resolveKitScale(hostScale, kitShellScale.value);
    final relativeScale = effectiveScale / hostScale;
    final scoped = KitScaleScope(
      effectiveScale: effectiveScale,
      child: surfaceStack,
    );
    return (relativeScale - 1.0).abs() > 1e-4
        ? ShellScaleViewport(
            scale: relativeScale,
            child: ShellOverlayHost(child: scoped),
          )
        : scoped;
  }

  static KitSpringTuning _statusBarSpringTuning() {
    const d = Motion.snappy;
    return KitSpringTuning(
      d.stiffness / d.mass,
      d.damping / (2 * math.sqrt(d.stiffness * d.mass)),
    );
  }

  static Map<String, Object?> _effectivePartDefaults(
    String id,
    BarSettings settings,
    Map<String, Object?> registeredDefaults,
  ) {
    return switch (id) {
      BarPart.app => <String, Object?>{
        ...registeredDefaults,
        'showIcon': settings.barShowAppIcon,
      },
      BarPart.clock => <String, Object?>{
        ...registeredDefaults,
        'format24h': settings.clockFormat24h,
        'showSeconds': settings.clockShowSeconds,
        'showWeekday': settings.clockShowWeekday,
        'showDate': settings.clockShowDate,
        'customFormat': settings.clockCustomFormat ?? '',
      },
      BarPart.windowTitle => <String, Object?>{
        ...registeredDefaults,
        'maxWidth': settings.windowTitleMaxWidth.round(),
        'showIcon': settings.windowTitleShowIcon,
      },
      BarPart.vitals => <String, Object?>{
        ...registeredDefaults,
        'metrics': settings.vitalsMetrics,
        'showIcons': settings.vitalsShowIcons,
      },
      BarPart.workspaces => <String, Object?>{
        ...registeredDefaults,
        'showEmpty': settings.workspaceShowEmpty,
        'showWindowDots': settings.workspaceShowWindowDots,
        'scrollSwitch': settings.workspaceScroll,
      },
      BarPart.status => <String, Object?>{
        ...registeredDefaults,
        'trayFold': settings.trayFoldInForce.key,
        'showDivider': settings.trayShowDivider,
        'highlightHidden': settings.trayHighlightHidden,
      },
      'status.tray' => <String, Object?>{
        ...registeredDefaults,
        'colour': settings.trayColour,
        'collapse': settings.collapseItems,
        'trayFold': settings.trayFoldInForce.key,
        'showDivider': settings.trayShowDivider,
        'highlightHidden': settings.trayHighlightHidden,
      },
      BarPart.island => <String, Object?>{
        ...registeredDefaults,
        'hoverPeek': settings.islandHoverPeek,
        'hoverFade': settings.islandHoverFade,
        'split': settings.islandSplit,
        'widthPercent': settings.islandWidth,
      },
      _ => registeredDefaults,
    };
  }

  /// The app's own name from the shell's catalog, falling back to the id's
  /// last dot-delimited segment.
  static String _appName(
    Iterable<LaunchableApplication> applications,
    DenialWindow window,
  ) => _appNameForId(applications, window.appId);

  static String _appNameForId(
    Iterable<LaunchableApplication> applications,
    String appId,
  ) {
    if (appId.isEmpty) return 'Denial';
    final name = applications.firstWhere(
      (application) =>
          application.appId == appId ||
          application.windowAppIds.contains(appId),
      orElse: () => LaunchableApplication(
        id: appId,
        appId: appId,
        name: '',
        windowAppIds: const <String>[],
      ),
    );
    if (name.name.isNotEmpty) return name.name;
    final segment = appId.split('.').last;
    if (segment.isEmpty) return 'Denial';
    return segment[0].toUpperCase() + segment.substring(1);
  }
}

/// Watches [services.clock] in isolation so minute/second ticks only rebuild
/// the clock widget instead of the entire top bar.
class _BarClockPart extends ConsumerStatefulWidget {
  const _BarClockPart({
    required this.clockKey,
    required this.services,
    required this.settings,
    required this.options,
    required this.ink,
    required this.vertical,
    required this.crossExtent,
    required this.open,
    required this.onTap,
    required this.resolveParts,
    this.tile = false,
    this.tileHeight = 44,
  });

  final GlobalKey clockKey;
  final ShellServices services;
  final BarSettings settings;
  final Map<String, Object?> options;
  final Color ink;
  final bool vertical;
  final double crossExtent;
  final bool open;
  final VoidCallback onTap;
  final bool tile;
  final double tileHeight;
  final ({String time, String date, bool showDate, bool needsSeconds}) Function(
    BuildContext context,
    DateTime now,
  )
  resolveParts;

  @override
  ConsumerState<_BarClockPart> createState() => _BarClockPartState();
}

class _BarClockPartState extends ConsumerState<_BarClockPart> {
  Timer? _secondTick;

  @override
  void dispose() {
    _secondTick?.cancel();
    super.dispose();
  }

  void _syncSecondTicker(bool needsSeconds) {
    if (needsSeconds && _secondTick == null) {
      _secondTick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!needsSeconds && _secondTick != null) {
      _secondTick?.cancel();
      _secondTick = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final serviceNow = ref.watch(widget.services.clock).value;
    final probe = widget.resolveParts(context, serviceNow ?? DateTime.now());
    _syncSecondTicker(probe.needsSeconds);
    final now = probe.needsSeconds
        ? DateTime.now()
        : (serviceNow ?? DateTime.now());
    final resolved = probe.needsSeconds
        ? widget.resolveParts(context, now)
        : probe;
    final style = KitStyle.of(context);
    if (widget.tile) {
      return _TileClock(
        key: widget.clockKey,
        time: resolved.time,
        date: resolved.showDate ? resolved.date : '',
        ink: widget.ink,
        height: widget.tileHeight,
        open: widget.open,
        onTap: widget.onTap,
      );
    }
    if (style.archetype == KitShellArchetype.hyprpanel &&
        widget.settings.partPill == BarPartPill.split &&
        !widget.vertical) {
      final dark = context.shellTheme.brightness == Brightness.dark;
      final cPink = dark ? const Color(0xfff5c2e7) : const Color(0xffea76cb);
      final label = resolved.showDate && resolved.date.isNotEmpty
          ? '${resolved.date}  ${resolved.time}'
          : resolved.time;
      return HyprSplitBadge(
        key: widget.clockKey,
        tint: cPink,
        label: label,
        tooltip: label,
        open: widget.open,
        onTap: widget.onTap,
        maxLabelWidth: 168,
        icon: BarGlyph(
          BarIcons.calendar,
          size: 13,
          color: dark ? const Color(0xff1e1e2e) : const Color(0xffffffff),
        ),
      );
    }
    return BarClock(
      key: widget.clockKey,
      time: resolved.time,
      date: resolved.date,
      showDate: resolved.showDate,
      vertical: widget.vertical,
      crossExtent: widget.crossExtent,
      ink: widget.ink,
      open: widget.open,
      onTap: widget.onTap,
    );
  }
}

typedef _ActiveBarApp = ({
  int id,
  String appId,
  String title,
  DenialWindow? window,
});

_ActiveBarApp? _resolveActiveBarApp(
  WidgetRef ref,
  ShellServices services,
  int monitorId, {
  required bool watch,
}) {
  final desktopVisible = watch
      ? ref.watch(services.desktopVisible)
      : ref.read(services.desktopVisible);
  final picked = watch
      ? ref.watch(
          services.windows(monitorId).select(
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
            ),
          ),
        )
      : resolveActiveBarWindow(
          monitorWindows: <ActiveWindowCandidate>[
            for (final w in ref.read(services.windows(monitorId)))
              ActiveWindowCandidate(
                id: w.id,
                appId: w.appId,
                title: w.title,
                active: w.active,
                minimized: w.minimized,
              ),
          ],
          desktopVisible: desktopVisible,
        );
  if (picked == null) return null;
  final canOpen = watch
      ? ref.watch(
          shellControllerProvider.select((s) {
            final raw = s.windowByObjectId(picked.id);
            return raw != null && raw.isUserApp && !raw.minimized;
          }),
        )
      : true;
  final raw = ref.read(shellControllerProvider).windowByObjectId(picked.id);
  final DenialWindow? window =
      canOpen && raw != null && raw.isUserApp && !raw.minimized ? raw : null;
  return (
    id: picked.id,
    appId: picked.appId,
    title: picked.title,
    window: window,
  );
}

/// The focused application's name in bold, and nothing after it: the
/// compositor exposes no application menus, so the bar draws no titles it
/// could not open.
class _AppMenuPart extends ConsumerWidget {
  const _AppMenuPart({
    required this.bar,
    required this.ink,
    this.options = const <String, Object?>{},
  });

  final _TopBarSurfaceState bar;
  final Color ink;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = bar._services;
    final horizontal = bar._horizontal;
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final showIcon = options['showIcon'] is bool
        ? options['showIcon'] as bool
        : settings.barShowAppIcon;
    final bold = options['bold'] is bool ? options['bold'] as bool : true;
    final maxWidth =
        (options['maxWidth'] as num?)?.toDouble().clamp(80.0, 420.0) ?? 220.0;
    final compact = settings.barCompactMode;
    final active = _resolveActiveBarApp(
      ref,
      services,
      bar.widget.monitorId,
      watch: true,
    );
    Widget appWidget;
    if (active == null) {
      appWidget = horizontal
          ? BarTitle(label: 'Denial', ink: ink, bold: bold)
          : const SizedBox.shrink();
    } else {
      final appName = _TopBarSurfaceState._appNameForId(
        ref.watch(services.applications),
        active.appId,
      );
      final window = active.window;
      final VoidCallback? onTap = window == null
          ? null
          : () {
              final latest =
                  ref.read(shellControllerProvider).windowByObjectId(active.id) ??
                  window;
              _openMenu(context, ref, latest, appName, services, horizontal);
            };
      final Widget? icon = !horizontal
          ? services.buildApplicationIcon(context, active.appId)
          : null;
      if (horizontal && showIcon) {
        appWidget = KeyedSubtree(
          key: bar._appKey,
          child: BarButton(
            open: bar._openPanelId == 'app',
            ink: ink,
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 6 : BarTokens.itemPadding,
            ),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SizedBox.square(
                    dimension: 15,
                    child: services.buildApplicationIcon(context, active.appId),
                  ),
                  SizedBox(width: compact ? 4 : 6),
                  Flexible(
                    child: Text(
                      appName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: (bold ? BarType.appName : BarType.item).copyWith(
                        color: ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      } else {
        appWidget = KeyedSubtree(
          key: bar._appKey,
          child: BarTitle(
            label: appName,
            ink: ink,
            bold: bold,
            icon: icon,
            maxWidth: horizontal ? maxWidth : null,
            open: bar._openPanelId == 'app',
            onTap: onTap,
          ),
        );
      }
    }
    if (!horizontal || !settings.trayHideAppMenusWhenCrowded) {
      return appWidget;
    }
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        TrayFoldBus.inlineExpanded,
        TrayFoldBus.draggingActive,
      ]),
      child: appWidget,
      builder: (context, child) {
        final hideForTray =
            TrayFoldBus.inlineExpanded.value || TrayFoldBus.draggingActive.value;
        final d = KitMotion.duration(
          context,
          const Duration(milliseconds: 220),
        );
        return ClipRect(
          child: AnimatedAlign(
            duration: d,
            curve: KitMotion.outCubic,
            alignment: Alignment.centerLeft,
            widthFactor: hideForTray ? 0 : 1,
            child: AnimatedOpacity(
              duration: d,
              curve: KitMotion.out,
              opacity: hideForTray ? 0 : 1,
              child: IgnorePointer(ignoring: hideForTray, child: child!),
            ),
          ),
        );
      },
    );
  }

  void _openMenu(
    BuildContext context,
    WidgetRef ref,
    DenialWindow window,
    String appName,
    ShellServices services,
    bool horizontal,
  ) {
    showBarMenu(
      ref: ref,
      panelId: 'app',
      anchor: bar._appKey,
      vertical: !horizontal,
      fromRight: bar._side == PanelEdge.right,
      entries: (context) => appMenuEntries(
        context,
        ref,
        window: window,
        appName: appName,
        services: services,
      ),
    );
  }
}

/// Focused window title bar module (`BarPart.windowTitle`) with optional app
/// icon, configurable primary click action (`menu`/`minimize`/`close`/`none`),
/// right-click window menu, and middle-click minimize.
class _WindowTitlePart extends ConsumerWidget {
  const _WindowTitlePart({
    required this.bar,
    required this.ink,
    this.options = const <String, Object?>{},
  });

  final _TopBarSurfaceState bar;
  final Color ink;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = bar._services;
    final horizontal = bar._horizontal;
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final maxWidth =
        (options['maxWidth'] as num?)?.toDouble().clamp(
          BarMetric.windowTitleMaxWidthMin,
          BarMetric.windowTitleMaxWidthMax,
        ) ??
        settings.windowTitleMaxWidth;
    final showIcon = options['showIcon'] is bool
        ? options['showIcon'] as bool
        : settings.windowTitleShowIcon;
    final clickAction = options['clickAction'] is String
        ? options['clickAction'] as String
        : 'menu';
    final active = _resolveActiveBarApp(
      ref,
      services,
      bar.widget.monitorId,
      watch: true,
    );
    if (active == null) return const SizedBox.shrink();
    final appName = _TopBarSurfaceState._appNameForId(
      ref.watch(services.applications),
      active.appId,
    );
    final title = active.title.trim().isNotEmpty ? active.title.trim() : appName;
    final window = active.window;

    void openWindowMenu() {
      if (window == null) return;
      final latest =
          ref.read(shellControllerProvider).windowByObjectId(active.id) ??
          window;
      showBarMenu(
        ref: ref,
        panelId: 'windowTitle',
        anchor: bar._windowTitleKey,
        vertical: !horizontal,
        fromRight: bar._side == PanelEdge.right,
        entries: (context) => appMenuEntries(
          context,
          ref,
          window: latest,
          appName: appName,
          services: services,
        ),
      );
    }

    final VoidCallback? onTap = switch (clickAction) {
      'menu' => window == null ? null : openWindowMenu,
      'minimize' => () => services.minimizeWindow(active.id),
      'close' => window == null
          ? null
          : () {
              final latest =
                  ref.read(shellControllerProvider).windowByObjectId(active.id) ??
                  window;
              ref.read(shellControllerProvider.notifier).closeWindow(latest);
            },
      _ => null,
    };

    return KeyedSubtree(
      key: bar._windowTitleKey,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) {
          if (event.kind == PointerDeviceKind.mouse &&
              (event.buttons & kMiddleMouseButton) != 0) {
            services.minimizeWindow(active.id);
          }
        },
        child: BarButton(
          open: bar._openPanelId == 'windowTitle',
          ink: ink,
          tooltip: title,
          onTap: onTap,
          onSecondaryTap: window == null ? null : openWindowMenu,
          padding: horizontal
              ? EdgeInsets.symmetric(horizontal: settings.barCompactMode ? 5 : 8)
              : EdgeInsets.zero,
          width: horizontal ? null : 30,
          child: !horizontal
              ? SizedBox.square(
                  dimension: 16,
                  child: services.buildApplicationIcon(context, active.appId),
                )
              : ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (showIcon) ...<Widget>[
                        SizedBox.square(
                          dimension: 15,
                          child: services.buildApplicationIcon(
                            context,
                            active.appId,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BarType.item.copyWith(color: ink),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

/// Compact running-window taskbar chips (`BarPart.taskbar`) on the active
/// monitor/workspace with click focus/minimize and middle-click close.
class _TaskbarPart extends ConsumerWidget {
  const _TaskbarPart({
    required this.bar,
    required this.ink,
    this.options = const <String, Object?>{},
  });

  final _TopBarSurfaceState bar;
  final Color ink;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = bar._services;
    final horizontal = bar._horizontal;
    final currentWorkspaceOnly = options['currentWorkspaceOnly'] is bool
        ? options['currentWorkspaceOnly'] as bool
        : true;
    final showTitle = options['showTitle'] is bool
        ? options['showTitle'] as bool
        : true;
    final maxItems = (options['maxItems'] as num?)?.round().clamp(2, 16) ?? 8;
    final shell = ref.watch(shellControllerProvider);
    final compact =
        (ref.watch(barSettingsProvider).value ?? BarSettings.defaults)
            .barCompactMode;
    final activeSpace = ref.watch(services.workspace(bar.widget.monitorId)).active;
    final apps = ref.watch(services.applications);
    final windows = <DenialWindow>[
      for (final w in shell.openAppWindows)
        if (w.isUserApp &&
            w.monitorId == bar.widget.monitorId &&
            (!currentWorkspaceOnly || w.workspaceId == activeSpace))
          w,
    ].take(maxItems).toList(growable: false);
    if (windows.isEmpty) return const SizedBox.shrink();
    final fgId = shell.foregroundWindow?.objectId;

    return Flex(
      direction: horizontal ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 0; i < windows.length; i++) ...<Widget>[
          if (i > 0) const SizedBox.square(dimension: 2),
          () {
            final win = windows[i];
            final focused = win.objectId == fgId && !win.minimized;
            final appName = _TopBarSurfaceState._appName(apps, win);
            final label = win.title.trim().isNotEmpty
                ? win.title.trim()
                : appName;
            return Listener(
              key: ValueKey<int>(win.objectId),
              behavior: HitTestBehavior.translucent,
              onPointerDown: (event) {
                if (event.kind == PointerDeviceKind.mouse &&
                    (event.buttons & kMiddleMouseButton) != 0) {
                  ref.read(shellControllerProvider.notifier).closeWindow(win);
                }
              },
              child: Opacity(
                opacity: win.minimized ? 0.55 : 1.0,
                child: BarButton(
                  ink: ink,
                  open: focused,
                  tooltip: label,
                  width: !horizontal
                      ? 30
                      : (!showTitle ? 28 : null),
                  padding: horizontal && showTitle
                      ? EdgeInsets.symmetric(horizontal: compact ? 5 : 7)
                      : EdgeInsets.zero,
                  onTap: () {
                    if (focused) {
                      services.minimizeWindow(win.windowId);
                    } else {
                      if (win.workspaceId != activeSpace) {
                        services.switchWorkspace(
                          monitorId: bar.widget.monitorId,
                          workspaceId: win.workspaceId,
                        );
                      }
                      services.activateWindow(win.objectId);
                    }
                  },
                  child: horizontal && showTitle
                      ? ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 112),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              SizedBox.square(
                                dimension: 14,
                                child: services.buildApplicationIcon(
                                  context,
                                  win.appId,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: BarType.caption.copyWith(
                                    fontSize: 11.5,
                                    fontWeight: focused
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    color: ink,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      : SizedBox.square(
                          dimension: 16,
                          child: services.buildApplicationIcon(
                            context,
                            win.appId,
                          ),
                        ),
                ),
              ),
            );
          }(),
        ],
      ],
    );
  }
}

/// A thin divider between two parts.
class _BarSeparator extends StatelessWidget {
  const _BarSeparator({required this.ink, required this.horizontal});

  final Color ink;
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final dark = BarGroundLayer.isDark(ink);
    final line = ColoredBox(
      color: ink.withValues(
        alpha: dark ? BarTokens.separatorLight : BarTokens.separatorDark,
      ),
    );
    return Padding(
      padding: horizontal
          ? const EdgeInsets.symmetric(horizontal: 6)
          : const EdgeInsets.symmetric(vertical: 6),
      child: SizedBox(
        width: horizontal ? 1 : 14,
        height: horizontal ? 14 : 1,
        child: line,
      ),
    );
  }
}

class _BarRow extends StatelessWidget {
  const _BarRow({
    required this.horizontal,
    required this.leading,
    required this.centre,
    required this.trailing,
    required this.bodyHeight,
    this.ink = const Color(0xffffffff),
    this.onOpenOverflow,
  });

  final bool horizontal;
  final List<Widget> leading;
  final Widget? centre;
  final List<Widget> trailing;
  final double bodyHeight;
  final Color ink;
  final void Function(String id, GlobalKey anchor, List<Widget> items)?
  onOpenOverflow;

  /// One side of the strip, folding any items that exceed its half width into
  /// a compact `+N` button instead of hard-clipping them.
  Widget _side(
    List<Widget> children,
    Alignment alignment, {
    required String overflowId,
    required bool keepTrailing,
  }) {
    // A spacer shares out the half's own width, so the row has to fill it.
    if (children.any((child) => child is Spacer)) {
      return Expanded(
        child: ClipRect(child: Row(children: children)),
      );
    }
    if (children.length > 1 && onOpenOverflow != null) {
      return Expanded(
        child: _BarOverflowSide(
          panelId: overflowId,
          alignment: alignment,
          keepTrailing: keepTrailing,
          bodyHeight: bodyHeight,
          ink: ink,
          onOpenOverflow: onOpenOverflow!,
          children: children,
        ),
      );
    }
    return Expanded(
      child: ClipRect(
        child: OverflowBox(
          alignment: alignment,
          // Without an explicit minimum the box passes the Expanded's
          // tight width through, the Row stretches to it, and the
          // alignment has nothing left to move.
          minWidth: 0,
          maxWidth: double.infinity,
          // Left row has no explicit spacing; item pills butt up
          // against each other and each carries its own 20 pt of padding.
          child: Row(mainAxisSize: MainAxisSize.min, children: children),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!horizontal) {
      return Column(
        children: <Widget>[
          Expanded(
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.topCenter,
                minHeight: 0,
                maxHeight: double.infinity,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: leading,
                ),
              ),
            ),
          ),
          ?centre,
          Expanded(
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.bottomCenter,
                minHeight: 0,
                maxHeight: double.infinity,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: trailing,
                ),
              ),
            ),
          ),
        ],
      );
    }
    // macOS centres the island on the camera housing, which is the middle of
    // the strip — not the middle of whatever space the two clusters leave.
    // Equal flex on both sides puts the centre at the strip's own midpoint.
    return SizedBox(
      height: bodyHeight,
      child: Row(
        children: <Widget>[
          _side(
            leading,
            Alignment.centerLeft,
            overflowId: 'bar-overflow-leading',
            keepTrailing: false,
          ),
          ?centre,
          _side(
            trailing,
            Alignment.centerRight,
            overflowId: 'bar-overflow-trailing',
            keepTrailing: true,
          ),
        ],
      ),
    );
  }
}

class _BarOverflowSide extends StatefulWidget {
  const _BarOverflowSide({
    required this.panelId,
    required this.alignment,
    required this.keepTrailing,
    required this.bodyHeight,
    required this.ink,
    required this.children,
    required this.onOpenOverflow,
  });

  final String panelId;
  final Alignment alignment;
  final bool keepTrailing;
  final double bodyHeight;
  final Color ink;
  final List<Widget> children;
  final void Function(String id, GlobalKey anchor, List<Widget> items)
  onOpenOverflow;

  @override
  State<_BarOverflowSide> createState() => _BarOverflowSideState();
}

class _BarOverflowSideState extends State<_BarOverflowSide> {
  final GlobalKey _moreKey = GlobalKey();
  List<GlobalKey> _slotKeys = <GlobalKey>[];
  List<double> _widths = <double>[];
  bool _scheduled = false;

  static bool _isRealItem(Widget child) =>
      child is! SizedBox && child is! _BarSeparator && child is! Spacer;

  void _ensureKeys(int count) {
    if (_slotKeys.length == count) return;
    _slotKeys = List<GlobalKey>.generate(count, (_) => GlobalKey());
    _widths = List<double>.filled(count, 0.0);
  }

  void _scheduleMeasure(List<int> mountedIndices) {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted || _slotKeys.length != widget.children.length) return;
      var changed = false;
      final next = List<double>.from(_widths);
      for (final index in mountedIndices) {
        if (index < 0 || index >= _slotKeys.length) continue;
        final ro = _slotKeys[index].currentContext?.findRenderObject();
        if (ro is RenderBox && ro.hasSize) {
          final w = ro.size.width;
          if ((next[index] - w).abs() > 1.0) {
            next[index] = w;
            changed = true;
          }
        }
      }
      if (changed) setState(() => _widths = next);
    });
  }

  @override
  void didUpdateWidget(covariant _BarOverflowSide oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.children.length != widget.children.length) {
      _ensureKeys(widget.children.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    _ensureKeys(widget.children.length);
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        var hasAllMeasurements = _widths.length == widget.children.length;
        if (hasAllMeasurements) {
          for (var i = 0; i < _widths.length; i++) {
            if (_widths[i] <= 0.0 && _isRealItem(widget.children[i])) {
              hasAllMeasurements = false;
              break;
            }
          }
        }
        final layout = hasAllMeasurements
            ? computeBarOverflow(
                itemWidths: _widths,
                availableWidth: maxW,
                keepTrailing: widget.keepTrailing,
              )
            : BarOverflowLayout(
                visible: List<int>.generate(widget.children.length, (i) => i),
                overflow: const <int>[],
              );

        _scheduleMeasure(layout.visible);

        final overflowItems = <Widget>[
          for (final index in layout.overflow)
            if (_isRealItem(widget.children[index])) widget.children[index],
        ];
        final rowChildren = <Widget>[
          for (final index in layout.visible)
            KeyedSubtree(
              key: _slotKeys[index],
              child: widget.children[index],
            ),
        ];

        if (overflowItems.isNotEmpty) {
          final btn = KeyedSubtree(
            key: _moreKey,
            child: BarButton(
              onTap: () => widget.onOpenOverflow(
                widget.panelId,
                _moreKey,
                overflowItems,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              height: math.max(18.0, widget.bodyHeight - 6),
              radius: KitStyle.of(context).pill(8),
              child: Text(
                '+${overflowItems.length}',
                style: BarType.caption.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: widget.ink,
                ),
              ),
            ),
          );
          if (widget.keepTrailing) {
            rowChildren.insert(0, btn);
          } else {
            rowChildren.add(btn);
          }
        }

        return ClipRect(
          child: OverflowBox(
            alignment: widget.alignment,
            minWidth: 0,
            maxWidth: double.infinity,
            child: Row(mainAxisSize: MainAxisSize.min, children: rowChildren),
          ),
        );
      },
    );
  }
}

/// Optional per-widget mouse & scroll gesture dispatcher bound to
/// [KitActionRegistry] via `BarZones.partOptions['gestures']`.
class _BarPartGestureWrapper extends StatefulWidget {
  const _BarPartGestureWrapper({
    required this.gestures,
    required this.monitorId,
    required this.child,
  });

  final KitPartGestures gestures;
  final int monitorId;
  final Widget child;

  @override
  State<_BarPartGestureWrapper> createState() => _BarPartGestureWrapperState();
}

class _BarPartGestureWrapperState extends State<_BarPartGestureWrapper> {
  DateTime? _lastScroll;

  void _fire(KitActionBinding binding) {
    if (binding.isNone) return;
    unawaited(kitActions.invokeBinding(binding, monitorId: widget.monitorId));
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.gestures;
    Widget out = widget.child;
    if (!g.onMiddleClick.isNone ||
        !g.onScrollUp.isNone ||
        !g.onScrollDown.isNone) {
      out = Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: g.onMiddleClick.isNone
            ? null
            : (event) {
                if (event.buttons & kMiddleMouseButton != 0) {
                  _fire(g.onMiddleClick);
                }
              },
        onPointerSignal: g.onScrollUp.isNone && g.onScrollDown.isNone
            ? null
            : (event) {
                if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) {
                  return;
                }
                final now = DateTime.now();
                if (_lastScroll != null &&
                    now.difference(_lastScroll!) <
                        const Duration(milliseconds: 120)) {
                  return;
                }
                _lastScroll = now;
                _fire(event.scrollDelta.dy < 0 ? g.onScrollUp : g.onScrollDown);
              },
        child: out,
      );
    }
    if (!g.onTap.isNone || !g.onRightClick.isNone) {
      out = GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: g.onTap.isNone ? null : () => _fire(g.onTap),
        onSecondaryTap:
            g.onRightClick.isNone ? null : () => _fire(g.onRightClick),
        child: out,
      );
    }
    return out;
  }
}
