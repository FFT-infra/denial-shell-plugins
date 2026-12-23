import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_icons.dart' show BarGlyph, BarIcons, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_layer.dart'
    show
        KitEdge,
        KitPanelAlign,
        KitPanelKind,
        kitOpenPanel,
        kitSceneRect,
        showKitPanel;
import 'package:denial_design/kit_store.dart' show kitStore;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show shellControllerProvider, systemTrayProvider;
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellActionEnvelope,
        ShellActionTarget,
        shellActions,
        shellManifestRegistry;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_services/audio_spectrum_feed.dart'
    show AudioSpectrumFeed;
import 'package:denial_services/kit_requests.dart' show KitRequests;
import 'package:denial_services/lyric_service.dart'
    show LyricSnapshot, shellLyricService;
import 'package:denial_services/system_telemetry.dart'
    show systemTelemetryProvider;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_services/shell_pack_helpers.dart'
    show cachedWeatherSummary;
import 'dux_bar_popouts_extra.dart';
import 'dux_bar_widgets_extra.dart';
import 'dux_dash.dart';
import 'dux_dash_wellbeing.dart';
import 'dux_popouts.dart';
import 'dux_task_manager.dart';
import 'dux_theme.dart';

/// Revision notifier bumped whenever GUI settings (`BarPillsSettingsSection`)
/// or IPC updates `kitStore['barPillsOverrides']` so live `bar.pills` surfaces
/// immediately rebuild with the new options.
final ValueNotifier<int> barPillsRevision = ValueNotifier<int>(0);

/// Pure-data options parsed from `manifest.json` `atomOptions` (merged with
/// optional user overrides persisted in `kitStore['barPillsOverrides']`).
class BarPillsConfig {
  const BarPillsConfig({
    this.style = 'pills',
    this.orientation = 'horizontal',
    this.pillHeight = DuxBarMetrics.pillHeight,
    this.topMargin = DuxBarMetrics.edgeMarginTop,
    this.horizontalMargin = DuxBarMetrics.edgeMarginHorizontal,
    this.pillGap = DuxBarMetrics.pillGap,
    this.borderless = true,
    this.frostOpacity = 0.80,
    this.blurSigma = 0.0,
    this.launcherIcon = 'distro',
    this.workspaceStyle = 'pills',
    this.focusedShowIcon = true,
    this.focusedShowChevron = false,
    this.clockShowSeconds = true,
    this.clockShowDate = true,
    this.leftWidgets = const <String>[
      'launcher',
      'workspaces',
      'focusedWindow',
    ],
    this.centerWidgets = const <String>['clock', 'notepad'],
    this.rightWidgets = const <String>[
      'tray',
      'clipboard',
      'systemMonitor',
      'notifications',
      'battery',
      'controlCenter',
      'power',
    ],
  });

  final String style; // pills | segments | minimal
  final String orientation; // horizontal | vertical
  final double pillHeight;
  final double topMargin;
  final double horizontalMargin;
  final double pillGap;
  final bool borderless;
  final double frostOpacity;
  final double blurSigma;
  final String launcherIcon; // distro | denial | search
  final String workspaceStyle; // pills | dots | lines | numbers | cards
  final bool focusedShowIcon;
  final bool focusedShowChevron;
  final bool clockShowSeconds;
  final bool clockShowDate;
  final List<String> leftWidgets;
  final List<String> centerWidgets;
  final List<String> rightWidgets;

  bool get minimal => style == 'minimal';
  bool get segmented => style == 'segments';
  bool get vertical => orientation == 'vertical';

  static BarPillsConfig fromOptions(Map<String, Object?> raw) {
    final userOverrides = kitStore.read()['barPillsOverrides'];
    final merged = <String, Object?>{
      ...raw,
      if (userOverrides is Map)
        for (final e in userOverrides.entries) '${e.key}': e.value,
    };

    double numOpt(String key, double fallback, double min, double max) {
      final v = merged[key];
      if (v is num && v.isFinite) return v.toDouble().clamp(min, max);
      return fallback;
    }

    bool boolOpt(String key, bool fallback) {
      final v = merged[key];
      return v is bool ? v : fallback;
    }

    String strOpt(String key, String fallback) {
      final v = merged[key];
      return (v is String && v.trim().isNotEmpty) ? v.trim() : fallback;
    }

    List<String> listOpt(String key, List<String> fallback) {
      final v = merged[key];
      if (v is List) {
        final out = <String>[
          for (final item in v)
            if (item is String && item.trim().isNotEmpty) item.trim(),
        ];
        if (out.isNotEmpty) return out;
      }
      return fallback;
    }

    const d = BarPillsConfig();
    return BarPillsConfig(
      style: strOpt('style', d.style),
      orientation: strOpt('orientation', d.orientation),
      pillHeight: numOpt('pillHeight', d.pillHeight, 24.0, 40.0),
      topMargin: numOpt('topMargin', d.topMargin, 0.0, 20.0),
      horizontalMargin: numOpt('horizontalMargin', d.horizontalMargin, 0.0, 32.0),
      pillGap: numOpt('pillGap', d.pillGap, 2.0, 20.0),
      borderless: boolOpt('borderless', d.borderless),
      frostOpacity: numOpt('frostOpacity', d.frostOpacity, 0.35, 0.98),
      blurSigma: numOpt('blurSigma', d.blurSigma, 0.0, 28.0),
      launcherIcon: strOpt('launcherIcon', d.launcherIcon),
      workspaceStyle: strOpt('workspaceStyle', d.workspaceStyle),
      focusedShowIcon: boolOpt('focusedShowIcon', d.focusedShowIcon),
      focusedShowChevron: boolOpt('focusedShowChevron', d.focusedShowChevron),
      clockShowSeconds: boolOpt('clockShowSeconds', d.clockShowSeconds),
      clockShowDate: boolOpt('clockShowDate', d.clockShowDate),
      leftWidgets: listOpt('leftWidgets', d.leftWidgets),
      centerWidgets: listOpt('centerWidgets', d.centerWidgets),
      rightWidgets: listOpt('rightWidgets', d.rightWidgets),
    );
  }
}

/// Generic JSON-configured capsule/segment/minimal top bar (`atomId: 'bar.pills'`,
/// backwards-compatible alias `'dux.bar'`).
///
/// All geometry, visual finish (`borderless`, `frostOpacity`, `blurSigma`,
/// `style`), and `leftWidgets` / `centerWidgets` / `rightWidgets` order come
/// from the Desktop Pack's `manifest.json` `atomOptions`.
class DuxBarSurface extends ConsumerStatefulWidget {
  const DuxBarSurface({
    required this.monitorId,
    required this.services,
    this.options = const <String, Object?>{},
    super.key,
  });

  final int monitorId;
  final ShellServices services;
  final Map<String, Object?> options;

  @override
  ConsumerState<DuxBarSurface> createState() => _DuxBarSurfaceState();
}

class _DuxBarSurfaceState extends ConsumerState<DuxBarSurface> {
  final GlobalKey _focusedKey = GlobalKey();
  final GlobalKey _clockKey = GlobalKey();
  final GlobalKey _notepadKey = GlobalKey();
  final GlobalKey _clipboardKey = GlobalKey();
  final GlobalKey _sysmonKey = GlobalKey();
  final GlobalKey _cpuKey = GlobalKey();
  final GlobalKey _ramKey = GlobalKey();
  final GlobalKey _diskKey = GlobalKey();
  final GlobalKey _vpnKey = GlobalKey();
  final GlobalKey _idleKey = GlobalKey();
  final GlobalKey _trayKey = GlobalKey();
  final GlobalKey _colorKey = GlobalKey();
  final GlobalKey _updateKey = GlobalKey();
  final GlobalKey _batteryKey = GlobalKey();
  final GlobalKey _powerKey = GlobalKey();
  final GlobalKey _overflowKey = GlobalKey();
  bool _barEditMode = false;
  Timer? _wellbeingTimer;

  @override
  void initState() {
    super.initState();
    barPillsRevision.addListener(_onOptionsChanged);
    _wellbeingTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!mounted) return;
      final fg = ref.read(shellControllerProvider).foregroundWindow;
      if (fg != null && fg.appId.trim().isNotEmpty) {
        DuxWellbeingStore.recordSeconds(fg.appId.trim(), 15);
      }
    });
  }

  @override
  void dispose() {
    _wellbeingTimer?.cancel();
    barPillsRevision.removeListener(_onOptionsChanged);
    super.dispose();
  }

  void _onOptionsChanged() {
    if (mounted) setState(() {});
  }

  void _dispatchAction(
    String id, [
    Map<String, Object?> params = const <String, Object?>{},
  ]) {
    unawaited(
      shellActions.dispatch(
        ShellActionEnvelope(
          id: id,
          params: params,
          target: ShellActionTarget(monitorId: widget.monitorId),
        ),
      ),
    );
  }

  void _toggleManifestSlot(String slot) {
    final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
    final sid = manifest?.surfaceBySlot(slot)?.id;
    if (sid != null && sid.isNotEmpty) {
      _dispatchAction('surface.toggle', <String, Object?>{'surfaceId': sid});
      return;
    }
    if (slot == 'notificationPanel') {
      KitRequests.send(KitRequests.notificationCentre);
    } else if (slot == 'primaryPanel') {
      KitRequests.send(KitRequests.controlCentre);
    } else if (slot == 'launcherPanel') {
      _dispatchAction('omni_launcher.toggle');
    }
  }

  void _openAnchoredPopout({
    required String panelId,
    required GlobalKey anchorKey,
    required double width,
    required KitPanelAlign align,
    required double hostExtent,
    required WidgetBuilder builder,
  }) {
    final anchorRect = kitSceneRect(anchorKey);
    if (anchorRect == null) return;
    showKitPanel(
      ref: ref,
      panelId: panelId,
      debugLabel: 'PillBar $panelId',
      anchor: anchorRect,
      edge: KitEdge.top,
      hostExtent: hostExtent,
      gap: 6,
      radius: 18,
      width: width,
      kind: KitPanelKind.popover,
      align: align,
      builder: (ctx, _) => builder(ctx),
    );
  }

  /// Opens DDash. Once the manifest dashboard surface exists it wins, so the
  /// clock and the dock dashboard button share one surface id and one toggle;
  /// otherwise the clock-anchored popover is used.
  void _toggleDashboardPopout(int tab, double hostExtent) {
    final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
    final surface = manifest?.surfaceById('dux.dash');
    if (surface != null) {
      final sid = surface.id;
      if (kitOpenPanel.value == sid) {
        _dispatchAction('surface.close');
        return;
      }
      // The requested tab travels as surface local state, which the `dux.dash`
      // atom reads on build, so the clock and weather pills land on their tab.
      _dispatchAction('surface.open', <String, Object?>{
        'surfaceId': sid,
        'initialTab': tab,
      });
      return;
    }
    _openAnchoredPopout(
      panelId: 'dux.dash',
      anchorKey: _clockKey,
      width: 680,
      align: KitPanelAlign.anchorCenter,
      hostExtent: hostExtent,
      builder: (_) => DuxDashPanel(
        services: widget.services,
        initialTab: tab,
      ),
    );
  }

  Widget _buildWidget(
    BuildContext context,
    String id,
    BarPillsConfig cfg,
    DuxThemeColors c,
    double totalBarHeight,
  ) {
    switch (id) {
      case 'launcher':
        return DuxBarPillSurface(
          circular: true,
          pillHeight: cfg.pillHeight,
          frostOpacity: cfg.frostOpacity,
          blurSigma: cfg.blurSigma,
          borderless: cfg.borderless,
          minimal: cfg.minimal,
          segmented: cfg.segmented,
          semanticLabel: 'Launcher',
          onTap: () => _toggleManifestSlot('launcherPanel'),
          onSecondaryTap: () => _dispatchAction('omni_launcher.toggle'),
          child: switch (cfg.launcherIcon) {
            'search' => BarGlyph(BarIcons.search, size: 13.5, color: c.text),
            'denial' => BarGlyph(KitIcons.squareGrid, size: 13.5, color: c.primary),
            _ => DuxDistroEmblem(size: (cfg.pillHeight * 0.56).clamp(13.0, 18.0)),
          },
        );

      case 'workspaces':
        return _DuxWorkspacePill(
          monitorId: widget.monitorId,
          services: widget.services,
          cfg: cfg,
        );

      case 'focusedWindow':
        return _DuxFocusedAppPill(
          key: _focusedKey,
          services: widget.services,
          cfg: cfg,
          onTap: (fg) {
            _openAnchoredPopout(
              panelId: 'dux.focused_window',
              anchorKey: _focusedKey,
              width: 260,
              align: KitPanelAlign.anchorStart,
              hostExtent: totalBarHeight,
              builder: (_) => DuxFocusedWindowPopout(
                services: widget.services,
                window: fg,
              ),
            );
          },
        );

      case 'clock':
        return _DuxClockPill(
          key: _clockKey,
          cfg: cfg,
          onTap: () => _toggleDashboardPopout(0, totalBarHeight),
        );

      case 'notepad':
        return DuxBarPillSurface(
          key: _notepadKey,
          circular: true,
          pillHeight: cfg.pillHeight,
          frostOpacity: cfg.frostOpacity,
          blurSigma: cfg.blurSigma,
          borderless: cfg.borderless,
          minimal: cfg.minimal,
          segmented: cfg.segmented,
          semanticLabel: 'Notepad',
          onTap: () => _openAnchoredPopout(
            panelId: 'dux.notepad',
            anchorKey: _notepadKey,
            width: 340,
            align: KitPanelAlign.anchorCenter,
            hostExtent: totalBarHeight,
            builder: (_) => const DuxNotepadPopout(),
          ),
          child: BarGlyph(KitIcons.doc, size: 13.5, color: c.text),
        );

      case 'media':
        return _DuxMediaPill(services: widget.services, cfg: cfg);

      case 'weather':
        return _DuxWeatherPill(
          cfg: cfg,
          onTap: () => _toggleDashboardPopout(3, totalBarHeight),
        );

      case 'tray':
        return _DuxSystemTrayPill(
          key: _trayKey,
          services: widget.services,
          cfg: cfg,
          onOpenOverflow: () => _openAnchoredPopout(
            panelId: 'dux.tray_overflow',
            anchorKey: _trayKey,
            width: 240,
            align: KitPanelAlign.anchorCenter,
            hostExtent: totalBarHeight,
            builder: (_) => DuxTrayOverflowPopout(services: widget.services),
          ),
        );

      case 'clipboard':
        return DuxBarPillSurface(
          key: _clipboardKey,
          circular: true,
          pillHeight: cfg.pillHeight,
          frostOpacity: cfg.frostOpacity,
          blurSigma: cfg.blurSigma,
          borderless: cfg.borderless,
          minimal: cfg.minimal,
          segmented: cfg.segmented,
          semanticLabel: 'Clipboard',
          onTap: () => _openAnchoredPopout(
            panelId: 'dux.clipboard',
            anchorKey: _clipboardKey,
            width: 340,
            align: KitPanelAlign.anchorCenter,
            hostExtent: totalBarHeight,
            builder: (_) => const DuxClipboardPopout(),
          ),
          child: BarGlyph(KitIcons.clipboard, size: 13.5, color: c.text),
        );

      case 'systemMonitor':
        return _DuxSystemMonitorPill(
          key: _sysmonKey,
          services: widget.services,
          cfg: cfg,
          onTap: () => _openAnchoredPopout(
            panelId: 'dux.process_list',
            anchorKey: _sysmonKey,
            width: 360,
            align: KitPanelAlign.anchorCenter,
            hostExtent: totalBarHeight,
            builder: (_) => const DuxTaskManagerPopout(),
          ),
        );

      case 'cpu':
        return _DuxCpuPill(
          key: _cpuKey,
          services: widget.services,
          cfg: cfg,
          onTap: () => _openAnchoredPopout(
            panelId: 'dux.process_list',
            anchorKey: _cpuKey,
            width: 360,
            align: KitPanelAlign.anchorCenter,
            hostExtent: totalBarHeight,
            builder: (_) => const DuxTaskManagerPopout(),
          ),
        );

      case 'ram':
        return _DuxRamPill(
          key: _ramKey,
          cfg: cfg,
          onTap: () => _openAnchoredPopout(
            panelId: 'dux.process_list',
            anchorKey: _ramKey,
            width: 360,
            align: KitPanelAlign.anchorCenter,
            hostExtent: totalBarHeight,
            builder: (_) => const DuxTaskManagerPopout(),
          ),
        );

      case 'cpuTemp':
        return _DuxCpuTempPill(cfg: cfg);

      case 'networkMonitor':
        return DuxNetworkMonitorPill(
          cfg: cfg,
          onTap: () => _openAnchoredPopout(
            panelId: 'dux.process_list',
            anchorKey: _sysmonKey,
            width: 390,
            align: KitPanelAlign.sceneEnd,
            hostExtent: totalBarHeight,
            builder: (_) => const DuxTaskManagerPopout(),
          ),
        );

      case 'diskUsage':
        return DuxDiskUsagePill(
          key: _diskKey,
          cfg: cfg,
          onTap: () => _openAnchoredPopout(
            panelId: 'dux.disk_usage',
            anchorKey: _diskKey,
            width: 310,
            align: KitPanelAlign.anchorCenter,
            hostExtent: totalBarHeight,
            builder: (_) => const DuxDiskUsagePopout(),
          ),
        );

      case 'runningApps':
        return DuxRunningAppsPill(
          services: widget.services,
          cfg: cfg,
        );

      case 'vpn':
        return DuxVpnPill(
          key: _vpnKey,
          cfg: cfg,
          onTap: () => _openAnchoredPopout(
            panelId: 'dux.vpn',
            anchorKey: _vpnKey,
            width: 290,
            align: KitPanelAlign.anchorCenter,
            hostExtent: totalBarHeight,
            builder: (_) => const DuxVpnPopout(),
          ),
        );

      case 'colorPicker':
        return DuxBarPillSurface(
          key: _colorKey,
          circular: true,
          pillHeight: cfg.pillHeight,
          frostOpacity: cfg.frostOpacity,
          blurSigma: cfg.blurSigma,
          borderless: cfg.borderless,
          minimal: cfg.minimal,
          segmented: cfg.segmented,
          semanticLabel: 'Color Picker',
          onTap: () => _openAnchoredPopout(
            panelId: 'dux.color_picker',
            anchorKey: _colorKey,
            width: 280,
            align: KitPanelAlign.anchorCenter,
            hostExtent: totalBarHeight,
            builder: (_) => const DuxColorPickerPopout(),
          ),
          child: BarGlyph(KitIcons.dropFill, size: 13.5, color: c.primary),
        );

      case 'gpuTemp':
        return DuxGpuTempPill(
          cfg: cfg,
          onTap: () => _openAnchoredPopout(
            panelId: 'dux.process_list',
            anchorKey: _sysmonKey,
            width: 440,
            align: KitPanelAlign.sceneEnd,
            hostExtent: totalBarHeight,
            builder: (_) => const DuxTaskManagerPopout(),
          ),
        );

      case 'systemUpdate':
        return DuxSystemUpdatePill(
          key: _updateKey,
          cfg: cfg,
          onTap: () => _openAnchoredPopout(
            panelId: 'dux.system_update',
            anchorKey: _updateKey,
            width: 300,
            align: KitPanelAlign.anchorCenter,
            hostExtent: totalBarHeight,
            builder: (_) => const DuxSystemUpdatePopout(),
          ),
        );

      case 'keyboardLayout':
        return DuxKeyboardLayoutPill(cfg: cfg);

      case 'capsLock':
        return DuxCapsLockPill(cfg: cfg);

      case 'privacy':
        return DuxPrivacyPill(cfg: cfg);

      case 'idleInhibitor':
        return DuxIdleInhibitorPill(
          key: _idleKey,
          cfg: cfg,
          onSecondaryTap: () => _openAnchoredPopout(
            panelId: 'dux.idle_presets',
            anchorKey: _idleKey,
            width: 260,
            align: KitPanelAlign.anchorCenter,
            hostExtent: totalBarHeight,
            builder: (_) => const DuxIdleInhibitorPopout(),
          ),
        );

      case 'notifications':
        return DuxNotificationBellPill(
          cfg: cfg,
          onTap: () => _toggleManifestSlot('notificationPanel'),
        );

      case 'battery':
        return DuxBatteryPill(
          key: _batteryKey,
          services: widget.services,
          cfg: cfg,
          onTap: () => _openAnchoredPopout(
            panelId: 'dux.battery',
            anchorKey: _batteryKey,
            width: 300,
            align: KitPanelAlign.anchorCenter,
            hostExtent: totalBarHeight,
            builder: (_) => DuxBatteryPopout(services: widget.services),
          ),
        );

      case 'controlCenter':
        return DuxControlCenterPill(
          services: widget.services,
          cfg: cfg,
          onTap: () => _toggleManifestSlot('primaryPanel'),
        );

      case 'power':
        return DuxBarPillSurface(
          key: _powerKey,
          circular: true,
          pillHeight: cfg.pillHeight,
          frostOpacity: cfg.frostOpacity,
          blurSigma: cfg.blurSigma,
          borderless: cfg.borderless,
          minimal: cfg.minimal,
          segmented: cfg.segmented,
          semanticLabel: 'Power Menu',
          onTap: () => _openAnchoredPopout(
            panelId: 'dux.power_menu',
            anchorKey: _powerKey,
            width: 330,
            align: KitPanelAlign.sceneEnd,
            hostExtent: totalBarHeight,
            builder: (_) => DuxPowerMenuPopout(services: widget.services),
          ),
          child: BarGlyph(BarIcons.power, size: 13.5, color: c.text),
        );

      default:
        return const SizedBox.shrink();
    }
  }

  void _reorderZoneWidget(String zoneKey, List<String> current, int from, int to) {
    if (from == to || from < 0 || to < 0 || from >= current.length || to >= current.length) {
      return;
    }
    final next = List<String>.of(current);
    final moved = next.removeAt(from);
    next.insert(to, moved);
    _saveBarOverride(zoneKey, next);
  }

  void _removeZoneWidget(String zoneKey, List<String> current, String id) {
    if (current.length <= 1) return;
    final next = current.where((e) => e != id).toList(growable: false);
    _saveBarOverride(zoneKey, next);
  }

  void _saveBarOverride(String key, Object value) {
    final raw = kitStore.read()['barPillsOverrides'];
    final next = <String, Object?>{
      if (raw is Map)
        for (final e in raw.entries) '${e.key}': e.value,
      key: value,
    };
    kitStore.put('barPillsOverrides', next);
    barPillsRevision.value++;
  }

  List<Widget> _buildZone(
    BuildContext context,
    String zoneKey,
    List<String> ids,
    BarPillsConfig cfg,
    DuxThemeColors c,
    double totalBarHeight,
  ) {
    final out = <Widget>[];
    for (var i = 0; i < ids.length; i++) {
      final id = ids[i];
      var w = _buildWidget(context, id, cfg, c, totalBarHeight);
      if (w is SizedBox && w.width == null && w.height == null) continue;
      if (_barEditMode) {
        final idx = i;
        w = DragTarget<({String zone, int index})>(
          onWillAcceptWithDetails: (d) =>
              d.data.zone == zoneKey && d.data.index != idx,
          onAcceptWithDetails: (d) =>
              _reorderZoneWidget(zoneKey, ids, d.data.index, idx),
          builder: (_, candidates, _) => Draggable<({String zone, int index})>(
            data: (zone: zoneKey, index: idx),
            feedback: Opacity(opacity: 0.85, child: w),
            childWhenDragging: Opacity(opacity: 0.35, child: w),
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: candidates.isNotEmpty
                          ? c.primary
                          : c.primary.withValues(alpha: 0.45),
                      width: candidates.isNotEmpty ? 1.8 : 1.0,
                    ),
                  ),
                  child: w,
                ),
                if (ids.length > 1)
                  Positioned(
                    right: -4,
                    top: -4,
                    child: GestureDetector(
                      onTap: () => _removeZoneWidget(zoneKey, ids, id),
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: c.danger,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: BarGlyph(
                            KitIcons.xmark,
                            size: 8,
                            color: c.onPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      }
      if (out.isNotEmpty) {
        out.add(
          cfg.vertical
              ? SizedBox(height: cfg.pillGap)
              : SizedBox(width: cfg.pillGap),
        );
      }
      out.add(w);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final cfg = BarPillsConfig.fromOptions(widget.options);
    final c = DuxThemeColors.of(
      context,
      frostOpacity: cfg.frostOpacity,
      borderless: cfg.borderless,
    );
    final totalHeight = cfg.topMargin + cfg.pillHeight + 4.0;

    if (cfg.vertical) {
      return RepaintBoundary(
        child: BackdropGroup(
          child: SizedBox(
          width: cfg.pillHeight + cfg.horizontalMargin + 6.0,
          child: Padding(
            padding: EdgeInsets.symmetric(
              vertical: cfg.horizontalMargin,
              horizontal: 4.0,
            ),
            child: Column(
              children: <Widget>[
                ..._buildZone(
                  context,
                  'leftWidgets',
                  cfg.leftWidgets,
                  cfg,
                  c,
                  totalHeight,
                ),
                const Spacer(),
                ..._buildZone(
                  context,
                  'centerWidgets',
                  cfg.centerWidgets,
                  cfg,
                  c,
                  totalHeight,
                ),
                const Spacer(),
                ..._buildZone(
                  context,
                  'rightWidgets',
                  cfg.rightWidgets,
                  cfg,
                  c,
                  totalHeight,
                ),
              ],
            ),
          ),
        ),
        ),
      );
    }

    return RepaintBoundary(
      child: BackdropGroup(
        child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final veryNarrow = width > 0 && width < 760;
          final narrow = width > 0 && width < 980;
          final activeCfg = veryNarrow
              ? BarPillsConfig(
                  style: cfg.style,
                  orientation: cfg.orientation,
                  pillHeight: cfg.pillHeight,
                  topMargin: cfg.topMargin,
                  horizontalMargin: cfg.horizontalMargin,
                  pillGap: cfg.pillGap > 5.0 ? 5.0 : cfg.pillGap,
                  borderless: cfg.borderless,
                  frostOpacity: cfg.frostOpacity,
                  blurSigma: cfg.blurSigma,
                  launcherIcon: cfg.launcherIcon,
                  workspaceStyle: cfg.workspaceStyle,
                  focusedShowIcon: cfg.focusedShowIcon,
                  focusedShowChevron: cfg.focusedShowChevron,
                  clockShowSeconds: false,
                  clockShowDate: false,
                  leftWidgets: cfg.leftWidgets,
                  centerWidgets: cfg.centerWidgets,
                  rightWidgets: cfg.rightWidgets,
                )
              : cfg;
          final visibleLeft = veryNarrow
              ? cfg.leftWidgets
                    .where((w) => w != 'focusedWindow')
                    .toList(growable: false)
              : cfg.leftWidgets;
          final visibleCenter = veryNarrow
              ? (cfg.centerWidgets.contains('clock')
                    ? const <String>['clock']
                    : cfg.centerWidgets.take(1).toList(growable: false))
              : cfg.centerWidgets;
          final overflowCenter = veryNarrow
              ? cfg.centerWidgets
                    .where((w) => !visibleCenter.contains(w))
                    .toList(growable: false)
              : const <String>[];
          final rightCap = veryNarrow ? 2 : 5;
          final visibleRight = narrow && cfg.rightWidgets.length > rightCap
              ? cfg.rightWidgets.sublist(cfg.rightWidgets.length - rightCap)
              : cfg.rightWidgets;
          final overflowRight = <String>[
            ...overflowCenter,
            if (narrow && cfg.rightWidgets.length > rightCap)
              ...cfg.rightWidgets.sublist(0, cfg.rightWidgets.length - rightCap),
          ];

          final overflowBtn = overflowRight.isEmpty
              ? null
              : DuxBarPillSurface(
                  key: _overflowKey,
                  pillHeight: activeCfg.pillHeight,
                  frostOpacity: activeCfg.frostOpacity,
                  blurSigma: activeCfg.blurSigma,
                  borderless: activeCfg.borderless,
                  horizontalPadding: 8,
                  onTap: () => _openAnchoredPopout(
                    panelId: 'dux.section_overflow',
                    anchorKey: _overflowKey,
                    width: 240,
                    align: KitPanelAlign.anchorCenter,
                    hostExtent: totalHeight,
                    builder: (ctx) => DuxPopoutSurface(
                      radius: 16,
                      padding: const EdgeInsets.all(10),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _buildZone(
                          ctx,
                          'rightWidgets',
                          overflowRight,
                          cfg,
                          c,
                          totalHeight,
                        ),
                      ),
                    ),
                  ),
                  child: Text(
                    '+${overflowRight.length}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: c.primary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                );

          final leftWidgetsBuilt = _buildZone(
            context,
            'leftWidgets',
            visibleLeft,
            activeCfg,
            c,
            totalHeight,
          );
          final centerWidgetsBuilt = _buildZone(
            context,
            'centerWidgets',
            visibleCenter,
            activeCfg,
            c,
            totalHeight,
          );
          final rightWidgetsBuilt = _buildZone(
            context,
            'rightWidgets',
            visibleRight,
            activeCfg,
            c,
            totalHeight,
          );

          final doneEditBtn = _barEditMode
              ? DuxBarPillSurface(
                  pillHeight: activeCfg.pillHeight,
                  active: true,
                  onTap: () => setState(() => _barEditMode = false),
                  child: Text(
                    kitIsChinese(context) ? '完成编辑' : 'Done',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: c.primary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                )
              : null;

          return GestureDetector(
            behavior: HitTestBehavior.translucent,
            onSecondaryTap: () => setState(() => _barEditMode = !_barEditMode),
            child: SizedBox(
              height: totalHeight,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  activeCfg.horizontalMargin,
                  activeCfg.topMargin,
                  activeCfg.horizontalMargin,
                  4.0,
                ),
                child: veryNarrow
                    ? Row(
                        children: <Widget>[
                          ...leftWidgetsBuilt,
                          if (doneEditBtn != null) ...<Widget>[
                            SizedBox(width: activeCfg.pillGap),
                            doneEditBtn,
                          ],
                          const Spacer(),
                          ...centerWidgetsBuilt,
                          const Spacer(),
                          if (overflowBtn != null) ...<Widget>[
                            overflowBtn,
                            SizedBox(width: activeCfg.pillGap),
                          ],
                          ...rightWidgetsBuilt,
                        ],
                      )
                    : Stack(
                        alignment: Alignment.center,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              ...leftWidgetsBuilt,
                              if (doneEditBtn != null) ...<Widget>[
                                SizedBox(width: activeCfg.pillGap),
                                doneEditBtn,
                              ],
                              const Spacer(),
                              if (overflowBtn != null) ...<Widget>[
                                overflowBtn,
                                SizedBox(width: activeCfg.pillGap),
                              ],
                              ...rightWidgetsBuilt,
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: centerWidgetsBuilt,
                          ),
                        ],
                      ),
              ),
            ),
          );
        },
      ),
      ),
    );
  }
}

// ── Modular Bar Pill Widgets ────────────────────────────────────────────────

class _DuxWorkspacePill extends ConsumerWidget {
  const _DuxWorkspacePill({
    required this.monitorId,
    required this.services,
    required this.cfg,
  });

  final int monitorId;
  final ShellServices services;
  final BarPillsConfig cfg;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(
      context,
      frostOpacity: cfg.frostOpacity,
      borderless: cfg.borderless,
    );
    final status = ref.watch(services.workspace(monitorId));
    final count = status.count > 0 ? status.count : 4;
    final activeIdx = status.active.clamp(0, count - 1);

    return DuxBarPillSurface(
      horizontalPadding: 9,
      pillHeight: cfg.pillHeight,
      frostOpacity: cfg.frostOpacity,
      blurSigma: cfg.blurSigma,
      borderless: cfg.borderless,
      minimal: cfg.minimal,
      segmented: cfg.segmented,
      semanticLabel: 'Workspaces',
      onWheel: (dy) {
        if (count <= 1) return;
        final next = (activeIdx + (dy > 0 ? 1 : -1)) % count;
        final target = next < 0 ? next + count : next;
        services.switchWorkspace(monitorId: monitorId, workspaceId: target);
      },
      child: (cfg.workspaceStyle == 'numbers' || cfg.workspaceStyle == 'cards')
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (var i = 0; i < count; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: DuxBarMetrics.wsGap),
                  _buildIndicator(context, c, i, activeIdx),
                ],
              ],
            )
          : _buildSlidingTrack(c, count, activeIdx),
    );
  }

  /// Continuous sliding spring active indicator (`WorkspaceActiveShape.qml`)
  /// gliding across fixed-extent slots so sibling pills never jitter.
  Widget _buildSlidingTrack(DuxThemeColors c, int count, int activeIdx) {
    final isLines = cfg.workspaceStyle == 'lines';
    final isDots = cfg.workspaceStyle == 'dots';
    final slotW = isLines ? 10.0 : (isDots ? 8.0 : DuxBarMetrics.wsDotDiameter);
    final activeW = isLines ? 20.0 : (isDots ? 10.0 : DuxBarMetrics.wsActiveWidth);
    final slotH = isLines ? 4.0 : (isDots ? 8.0 : DuxBarMetrics.wsDotDiameter);
    final activeH = isLines ? 4.0 : (isDots ? 10.0 : DuxBarMetrics.wsActiveHeight);
    const gap = DuxBarMetrics.wsGap;
    final trackH = activeH > slotH ? activeH : slotH;
    final totalW = (count - 1) * slotW + activeW + (count - 1) * gap;

    double slotLeft(int i) {
      if (i <= activeIdx) return i * (slotW + gap);
      return (i - 1) * (slotW + gap) + activeW + gap;
    }

    return SizedBox(
      width: totalW,
      height: trackH + 4,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: <Widget>[
          for (var i = 0; i < count; i++)
            AnimatedPositioned(
              duration: DuxBarMetrics.fastSpatial,
              curve: DuxBarMetrics.fastSpatialCurve,
              left: slotLeft(i),
              top: (trackH + 4 - slotH) / 2,
              width: i == activeIdx ? activeW : slotW,
              height: slotH,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => services.switchWorkspace(
                  monitorId: monitorId,
                  workspaceId: i,
                ),
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 140),
                  opacity: i == activeIdx ? 0.0 : 1.0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.textMuted.withValues(alpha: 0.48),
                      borderRadius: BorderRadius.circular(slotH / 2),
                    ),
                  ),
                ),
              ),
            ),
          AnimatedPositioned(
            duration: DuxBarMetrics.fastSpatial,
            curve: DuxBarMetrics.fastSpatialCurve,
            left: activeIdx * (slotW + gap),
            top: (trackH + 4 - activeH) / 2,
            width: activeW,
            height: activeH,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.primary,
                  borderRadius: BorderRadius.circular(activeH / 2),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIndicator(
    BuildContext context,
    DuxThemeColors c,
    int i,
    int activeIdx,
  ) {
    final active = i == activeIdx;
    return GestureDetector(
      onTap: () => services.switchWorkspace(monitorId: monitorId, workspaceId: i),
      child: AnimatedContainer(
        duration: DuxBarMetrics.fastSpatial,
        curve: DuxBarMetrics.fastSpatialCurve,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: active ? c.primary : c.text.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(
            cfg.workspaceStyle == 'cards' ? 6 : 10,
          ),
        ),
        child: Text(
          '${i + 1}',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: active ? c.onPrimary : c.textMuted,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }
}

class _DuxFocusedAppPill extends ConsumerWidget {
  const _DuxFocusedAppPill({
    required this.services,
    required this.cfg,
    required this.onTap,
    super.key,
  });

  final ShellServices services;
  final BarPillsConfig cfg;
  final ValueChanged<dynamic> onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(
      context,
      frostOpacity: cfg.frostOpacity,
      borderless: cfg.borderless,
    );
    final fg = ref.watch(
      shellControllerProvider.select((s) => s.foregroundWindow),
    );
    String cleanAppLabel(dynamic win) {
      if (win == null) return 'Desktop';
      final title = (win.title as String).trim();
      final appId = (win.appId as String).trim();
      if (title.isNotEmpty) {
        // Prefer concise app/window title (e.g. "StarNote", "Kephal") over raw
        // reverse-DNS Android/Flatpak IDs like "com.onyx.galaxy.note".
        final split = title.split(RegExp(r'\s+[-—|]\s+'));
        final candidate = split.length > 1 && split.last.length <= 24
            ? split.last.trim()
            : title;
        if (candidate.isNotEmpty) return candidate;
      }
      if (appId.isNotEmpty) {
        final segs = appId.split('.');
        return segs.isNotEmpty && segs.last.isNotEmpty ? segs.last : appId;
      }
      return 'Window';
    }

    final label = cleanAppLabel(fg);

    return DuxBarPillSurface(
      horizontalPadding: 10,
      pillHeight: cfg.pillHeight,
      frostOpacity: cfg.frostOpacity,
      blurSigma: cfg.blurSigma,
      borderless: cfg.borderless,
      minimal: cfg.minimal,
      segmented: cfg.segmented,
      semanticLabel: 'Focused Window $label',
      onTap: () => onTap(fg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 220),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (cfg.focusedShowIcon) ...<Widget>[
              if (fg != null && fg.appId.trim().isNotEmpty)
                SizedBox.square(
                  dimension: 15,
                  child: services.buildApplicationIcon(context, fg.appId),
                )
              else
                BarGlyph(KitIcons.macwindow, size: 13.5, color: c.primary),
              const SizedBox(width: 7),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: DuxBarMetrics.fontSize,
                  fontWeight: FontWeight.w500,
                  color: c.text,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
            if (cfg.focusedShowChevron) ...<Widget>[
              const SizedBox(width: 5),
              BarGlyph(KitIcons.chevronDown, size: 10, color: c.textMuted),
            ],
          ],
        ),
      ),
    );
  }
}

class _DuxClockPill extends StatefulWidget {
  const _DuxClockPill({
    required this.cfg,
    required this.onTap,
    super.key,
  });

  final BarPillsConfig cfg;
  final VoidCallback onTap;

  @override
  State<_DuxClockPill> createState() => _DuxClockPillState();
}

class _DuxClockPillState extends State<_DuxClockPill> {
  late DateTime _now = DateTime.now();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _scheduleTimer();
  }

  @override
  void didUpdateWidget(covariant _DuxClockPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cfg.clockShowSeconds != widget.cfg.clockShowSeconds) {
      _timer?.cancel();
      _scheduleTimer();
    }
  }

  void _scheduleTimer() {
    _timer = Timer.periodic(
      Duration(seconds: widget.cfg.clockShowSeconds ? 1 : 15),
      (_) {
        if (!mounted) return;
        final next = DateTime.now();
        if (widget.cfg.clockShowSeconds ||
            next.minute != _now.minute ||
            next.hour != _now.hour ||
            next.day != _now.day) {
          setState(() => _now = next);
        }
      },
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(
      context,
      frostOpacity: widget.cfg.frostOpacity,
      borderless: widget.cfg.borderless,
    );
    final zh = kitIsChinese(context);
    final hh = _now.hour.toString().padLeft(2, '0');
    final mm = _now.minute.toString().padLeft(2, '0');
    final ss = _now.second.toString().padLeft(2, '0');
    final time = widget.cfg.clockShowSeconds ? '$hh:$mm:$ss' : '$hh:$mm';
    const zhDays = <String>['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
    const enDays = <String>['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final day = zh ? zhDays[_now.weekday - 1] : enDays[_now.weekday - 1];
    final date = zh
        ? '$day ${_now.day} ${_now.month}月 ${_now.year}'
        : '$day ${_now.day}/${_now.month}/${_now.year}';

    return DuxBarPillSurface(
      horizontalPadding: 12,
      pillHeight: widget.cfg.pillHeight,
      frostOpacity: widget.cfg.frostOpacity,
      blurSigma: widget.cfg.blurSigma,
      borderless: widget.cfg.borderless,
      minimal: widget.cfg.minimal,
      segmented: widget.cfg.segmented,
      semanticLabel: widget.cfg.clockShowDate ? 'Clock $time $date' : 'Clock $time',
      onTap: widget.onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            time,
            style: TextStyle(
              fontSize: DuxBarMetrics.fontSize,
              fontWeight: FontWeight.w600,
              color: c.text,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              decoration: TextDecoration.none,
            ),
          ),
          if (widget.cfg.clockShowDate) ...<Widget>[
            const SizedBox(width: 8),
            Text(
              date,
              style: TextStyle(
                fontSize: DuxBarMetrics.fontSize,
                fontWeight: FontWeight.w500,
                color: c.text,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DuxMediaPill extends ConsumerStatefulWidget {
  const _DuxMediaPill({required this.services, required this.cfg});

  final ShellServices services;
  final BarPillsConfig cfg;

  @override
  ConsumerState<_DuxMediaPill> createState() => _DuxMediaPillState();
}

class _DuxMediaPillState extends ConsumerState<_DuxMediaPill>
    with SingleTickerProviderStateMixin {
  final Object _spectrumToken = Object();
  List<double> _bands = const <double>[];
  String? _lyricLine;
  late final AnimationController _viz = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  void _onSpectrum() {
    if (!mounted) return;
    setState(() => _bands = AudioSpectrumFeed.instance.bands);
  }

  void _onLyric(LyricSnapshot snap) {
    if (!mounted) return;
    final next = snap.currentOrNull;
    if (next != _lyricLine) setState(() => _lyricLine = next);
  }

  @override
  void initState() {
    super.initState();
    AudioSpectrumFeed.instance.addListener(_onSpectrum);
    shellLyricService.addListener(_onLyric);
    _lyricLine = shellLyricService.snapshot.currentOrNull;
  }

  @override
  void dispose() {
    AudioSpectrumFeed.instance.removeListener(_onSpectrum);
    AudioSpectrumFeed.instance.release(_spectrumToken);
    shellLyricService.removeListener(_onLyric);
    _viz.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(
      context,
      frostOpacity: widget.cfg.frostOpacity,
      borderless: widget.cfg.borderless,
    );
    final playback = ref.watch(widget.services.media).value;
    final commands = ref.watch(widget.services.mediaCommands);
    final playing = playback?.playing == true;
    AudioSpectrumFeed.instance.setDemand(_spectrumToken, active: playing);

    if (playback == null || playback.title.trim().isEmpty) {
      if (_viz.isAnimating) _viz.stop();
      return const SizedBox.shrink();
    }
    final hasLiveBands = _bands.length >= 4 && _bands.any((v) => v > 0.04);
    if (playing && !hasLiveBands && !_viz.isAnimating) {
      _viz.repeat(reverse: true);
    } else if ((!playing || hasLiveBands) && _viz.isAnimating) {
      _viz.stop();
    }
    final fallbackLine = playback.artistLabel.trim().isNotEmpty
        ? '${playback.title} - ${playback.artistLabel}'
        : playback.title;
    final displayLine = (_lyricLine != null && _lyricLine!.isNotEmpty)
        ? _lyricLine!
        : fallbackLine;

    return DuxBarPillSurface(
      horizontalPadding: 10,
      pillHeight: widget.cfg.pillHeight,
      frostOpacity: widget.cfg.frostOpacity,
      blurSigma: widget.cfg.blurSigma,
      borderless: widget.cfg.borderless,
      minimal: widget.cfg.minimal,
      segmented: widget.cfg.segmented,
      semanticLabel: 'Media ${playback.title}',
      onTap: commands.playPause,
      onSecondaryTap: commands.next,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 210),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (playing)
              AnimatedBuilder(
                animation: _viz,
                builder: (_, _) => Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    for (var i = 0; i < 4; i++)
                      Container(
                        width: 2.2,
                        height: hasLiveBands
                            ? 3.0 +
                                  10.0 *
                                      _bands[(i * _bands.length ~/ 4)
                                              .clamp(0, _bands.length - 1)]
                                          .clamp(0.0, 1.0)
                            : 4.0 +
                                  8.0 *
                                      (((_viz.value + i * 0.27) % 1.0) > 0.5
                                          ? (1.0 - ((_viz.value + i * 0.27) % 1.0)) * 2
                                          : ((_viz.value + i * 0.27) % 1.0) * 2),
                        margin: const EdgeInsets.only(right: 1.8),
                        decoration: BoxDecoration(
                          color: c.primary,
                          borderRadius: BorderRadius.circular(1.5),
                        ),
                      ),
                  ],
                ),
              )
            else
              BarGlyph(BarIcons.playFill, size: 12.5, color: c.primary),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                displayLine,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: c.text,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DuxWeatherPill extends StatelessWidget {
  const _DuxWeatherPill({required this.cfg, required this.onTap});

  final BarPillsConfig cfg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(
      context,
      frostOpacity: cfg.frostOpacity,
      borderless: cfg.borderless,
    );
    final w = cachedWeatherSummary;
    return DuxBarPillSurface(
      horizontalPadding: 9,
      pillHeight: cfg.pillHeight,
      frostOpacity: cfg.frostOpacity,
      blurSigma: cfg.blurSigma,
      borderless: cfg.borderless,
      minimal: cfg.minimal,
      segmented: cfg.segmented,
      semanticLabel: 'Weather',
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          BarGlyph(w?.icon ?? KitIcons.cloudSunFill, size: 13.5, color: c.primary),
          const SizedBox(width: 5),
          Text(
            w != null ? '${w.tempC}°C' : '--°',
            style: TextStyle(
              fontSize: DuxBarMetrics.fontSize,
              fontWeight: FontWeight.w500,
              color: c.text,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }
}

class _DuxSystemTrayPill extends ConsumerWidget {
  const _DuxSystemTrayPill({
    required this.services,
    required this.cfg,
    this.onOpenOverflow,
    super.key,
  });

  final ShellServices services;
  final BarPillsConfig cfg;
  final VoidCallback? onOpenOverflow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(
      context,
      frostOpacity: cfg.frostOpacity,
      borderless: cfg.borderless,
    );
    final trayIds = ref.watch(
      systemTrayProvider.select((items) => <String>[for (final i in items) i.id]),
    );
    if (trayIds.isEmpty) return const SizedBox.shrink();
    final hasOverflow = trayIds.length > 6;
    final visibleIds = hasOverflow ? trayIds.take(6).toList() : trayIds;

    return DuxBarPillSurface(
      horizontalPadding: 7,
      pillHeight: cfg.pillHeight,
      frostOpacity: cfg.frostOpacity,
      blurSigma: cfg.blurSigma,
      borderless: cfg.borderless,
      minimal: cfg.minimal,
      segmented: cfg.segmented,
      semanticLabel: 'System Tray',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 196),
            child: services.buildSystemTray(
              context,
              horizontal: true,
              foregroundColor: c.text,
              itemIds: visibleIds,
            ),
          ),
          if (hasOverflow && onOpenOverflow != null) ...<Widget>[
            const SizedBox(width: 4),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onOpenOverflow,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Text(
                  '+${trayIds.length - 6}',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: c.primary,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Merged CPU% + RAM% telemetry capsule matching the paired pill in reference
/// screenshots (`6%  55%`), while also allowing split `cpu` + `ram` in JSON.
class _DuxSystemMonitorPill extends ConsumerWidget {
  const _DuxSystemMonitorPill({
    required this.services,
    required this.cfg,
    required this.onTap,
    super.key,
  });

  final ShellServices services;
  final BarPillsConfig cfg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(
      context,
      frostOpacity: cfg.frostOpacity,
      borderless: cfg.borderless,
    );
    final telCpuPct = ref.watch(
      systemTelemetryProvider.select(
        (t) => t.cpuUsage == null ? null : (t.cpuUsage! * 100).round().clamp(0, 100),
      ),
    );
    final fallbackCpuPct = telCpuPct != null
        ? null
        : ref.watch(
            services.cpu.select(
              (s) => s.current == null ? null : (s.current! * 100).round().clamp(0, 100),
            ),
          );
    final cpuPct = telCpuPct ?? fallbackCpuPct;
    final ramPct = ref.watch(
      systemTelemetryProvider.select(
        (t) => t.memory.ramTotalBytes > 0
            ? (t.memory.ramUsageRatio * 100).round().clamp(0, 100)
            : null,
      ),
    );

    final cpuColor = cpuPct == null
        ? c.text
        : cpuPct > 80
        ? c.danger
        : cpuPct > 60
        ? c.warning
        : c.text;
    final ramColor = ramPct == null
        ? c.text
        : ramPct > 90
        ? c.danger
        : ramPct > 75
        ? c.warning
        : c.text;

    return DuxBarPillSurface(
      horizontalPadding: 10,
      pillHeight: cfg.pillHeight,
      frostOpacity: cfg.frostOpacity,
      blurSigma: cfg.blurSigma,
      borderless: cfg.borderless,
      minimal: cfg.minimal,
      segmented: cfg.segmented,
      semanticLabel: 'CPU ${cpuPct ?? 0}% RAM ${ramPct ?? 0}%',
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          BarGlyph(BarIcons.cpu, size: 13, color: cpuColor),
          const SizedBox(width: 4),
          Text(
            cpuPct == null ? '--%' : '$cpuPct%',
            style: TextStyle(
              fontSize: DuxBarMetrics.fontSize,
              fontWeight: FontWeight.w500,
              color: c.text,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(width: 10),
          BarGlyph(KitIcons.rectangleStack, size: 13, color: ramColor),
          const SizedBox(width: 4),
          Text(
            ramPct == null ? '--%' : '$ramPct%',
            style: TextStyle(
              fontSize: DuxBarMetrics.fontSize,
              fontWeight: FontWeight.w500,
              color: c.text,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }
}

class _DuxCpuPill extends ConsumerWidget {
  const _DuxCpuPill({
    required this.services,
    required this.cfg,
    required this.onTap,
    super.key,
  });

  final ShellServices services;
  final BarPillsConfig cfg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(
      context,
      frostOpacity: cfg.frostOpacity,
      borderless: cfg.borderless,
    );
    final telPct = ref.watch(
      systemTelemetryProvider.select(
        (t) => t.cpuUsage == null ? null : (t.cpuUsage! * 100).round().clamp(0, 100),
      ),
    );
    final fallbackPct = telPct != null
        ? null
        : ref.watch(
            services.cpu.select(
              (s) => s.current == null ? null : (s.current! * 100).round().clamp(0, 100),
            ),
          );
    final pct = telPct ?? fallbackPct;
    final levelColor = pct == null
        ? c.text
        : pct > 80
        ? c.danger
        : pct > 60
        ? c.warning
        : c.text;

    return DuxBarPillSurface(
      horizontalPadding: 9,
      pillHeight: cfg.pillHeight,
      frostOpacity: cfg.frostOpacity,
      blurSigma: cfg.blurSigma,
      borderless: cfg.borderless,
      minimal: cfg.minimal,
      segmented: cfg.segmented,
      semanticLabel: 'CPU ${pct ?? 0}%',
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          BarGlyph(BarIcons.cpu, size: 13, color: levelColor),
          const SizedBox(width: 5),
          Text(
            pct == null ? '--%' : '$pct%',
            style: TextStyle(
              fontSize: DuxBarMetrics.fontSize,
              fontWeight: FontWeight.w500,
              color: c.text,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }
}

class _DuxRamPill extends ConsumerWidget {
  const _DuxRamPill({
    required this.cfg,
    required this.onTap,
    super.key,
  });

  final BarPillsConfig cfg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(
      context,
      frostOpacity: cfg.frostOpacity,
      borderless: cfg.borderless,
    );
    final mem = ref.watch(systemTelemetryProvider.select((t) => t.memory));
    final pct = mem.ramTotalBytes > 0
        ? (mem.ramUsageRatio * 100).round().clamp(0, 100)
        : null;
    final levelColor = pct == null
        ? c.text
        : pct > 90
        ? c.danger
        : pct > 75
        ? c.warning
        : c.text;

    return DuxBarPillSurface(
      horizontalPadding: 9,
      pillHeight: cfg.pillHeight,
      frostOpacity: cfg.frostOpacity,
      blurSigma: cfg.blurSigma,
      borderless: cfg.borderless,
      minimal: cfg.minimal,
      segmented: cfg.segmented,
      semanticLabel: 'RAM ${pct ?? 0}%',
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          BarGlyph(KitIcons.rectangleStack, size: 13, color: levelColor),
          const SizedBox(width: 5),
          Text(
            pct == null ? '--%' : '$pct%',
            style: TextStyle(
              fontSize: DuxBarMetrics.fontSize,
              fontWeight: FontWeight.w500,
              color: c.text,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }
}

class _DuxCpuTempPill extends StatefulWidget {
  const _DuxCpuTempPill({required this.cfg});

  final BarPillsConfig cfg;

  @override
  State<_DuxCpuTempPill> createState() => _DuxCpuTempPillState();
}

class _DuxCpuTempPillState extends State<_DuxCpuTempPill> {
  int? _temp;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _sample();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _sample());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _sample() {
    int? next;
    try {
      final dir = Directory('/sys/class/thermal');
      if (dir.existsSync()) {
        for (final e in dir.listSync()) {
          if (e is Directory && e.path.contains('thermal_zone')) {
            final raw = File('${e.path}/temp').readAsStringSync().trim();
            final milli = int.tryParse(raw);
            if (milli != null && milli > 1000 && milli < 130000) {
              next = (milli / 1000.0).round();
              break;
            }
          }
        }
      }
    } on Object {
      // Ignore unavailable thermal zone.
    }
    if (mounted && next != _temp) {
      setState(() => _temp = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final temp = _temp;
    if (temp == null) return const SizedBox.shrink();
    final c = DuxThemeColors.of(
      context,
      frostOpacity: widget.cfg.frostOpacity,
      borderless: widget.cfg.borderless,
    );
    return DuxBarPillSurface(
      horizontalPadding: 8,
      pillHeight: widget.cfg.pillHeight,
      frostOpacity: widget.cfg.frostOpacity,
      blurSigma: widget.cfg.blurSigma,
      borderless: widget.cfg.borderless,
      minimal: widget.cfg.minimal,
      segmented: widget.cfg.segmented,
      semanticLabel: 'Temperature $temp°C',
      child: Text(
        '$temp°C',
        style: TextStyle(
          fontSize: DuxBarMetrics.fontSize,
          fontWeight: FontWeight.w500,
          color: temp >= 80 ? c.danger : (temp >= 65 ? c.warning : c.text),
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}
