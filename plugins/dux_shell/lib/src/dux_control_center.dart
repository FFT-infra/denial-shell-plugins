import 'dart:async';

import 'package:denial_design/kit_icons.dart' show BarGlyph, BarIcons, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_store.dart' show kitStore;
import 'package:denial_flutter_sdk/models.dart' show DisplayOutput;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show
        SessionPowerAction,
        audioDevicesProvider,
        bluetoothProvider,
        desktopNotificationsProvider,
        microphonesProvider,
        networkConnectivityProvider,
        sessionPowerProvider,
        shellControllerProvider;
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellActionEnvelope, shellActions;
import 'package:denial_services/caffeine.dart' show caffeineProvider;
import 'package:denial_services/detached_run.dart' show runDetached;
import 'package:denial_services/night_light.dart' show NightLight;
import 'package:denial_services/screen_tools.dart' show ScreenTools;
import 'package:denial_services/system_telemetry.dart'
    show systemTelemetryProvider;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_services/shell_pack_helpers.dart'
    show audioLevelStateProvider, watchEffectiveDisplayBrightness;
import 'dux_cc_details.dart';
import 'dux_cc_primitives.dart';
import 'dux_popouts.dart';
import 'dux_theme.dart';

/// 1:1 source translation of `refs/topbar-refs/dux-shell/quickshell/Modules/ControlCenter/`
/// (`ControlCenterContent.qml` + `SettingsSpec.js:653-777` 7-column default layout
/// + `CcTile.qml` + `CcSliderRow.qml` + `CcDetailBand.qml` + Edit Mode).
class DuxControlCenterPanel extends ConsumerStatefulWidget {
  const DuxControlCenterPanel({
    required this.services,
    required this.output,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final DisplayOutput? output;
  final Map<String, Object?> options;

  @override
  ConsumerState<DuxControlCenterPanel> createState() =>
      _DuxControlCenterPanelState();
}

class _DuxControlCenterPanelState extends ConsumerState<DuxControlCenterPanel> {
  static const List<String> _allSupportedTiles = <String>[
    'wifi',
    'bluetooth',
    'audioOutput',
    'audioInput',
    'airplaneMode',
    'diskUsage',
    'doNotDisturb',
    'idleInhibitor',
    'nightMode',
    'darkMode',
    'battery',
    'vpn',
    'colorPicker',
    'screenshot',
  ];

  static const List<String> _defaultGridTiles = <String>[
    'wifi',
    'bluetooth',
    'audioOutput',
    'audioInput',
    'airplaneMode',
    'diskUsage',
    'doNotDisturb',
    'idleInhibitor',
    'nightMode',
    'darkMode',
  ];

  late List<String> _manifestDefaultTiles;
  late List<String> _visibleTiles;
  late Map<String, int> _tileSpans; // 1 = S, 2 = M, 4 = W, 5 = T (2-row tall)
  String? _expandedSection;
  int _pageIndex = 0;
  int _prevPageIndex = 0;
  bool _editMode = false;
  bool _showPowerOverlay = false;
  bool _airplaneMode = false;
  String _diskUsedPct = '';
  String _diskFree = '';

  @override
  void initState() {
    super.initState();
    NightLight.ensureHydrated();
    _manifestDefaultTiles = _parseManifestTiles();
    _visibleTiles = _loadPersistedTiles();
    _tileSpans = _loadPersistedSpans();
    unawaited(_loadRootDiskSummary());
  }

  List<String> _parseManifestTiles() {
    final raw = widget.options['tiles'];
    if (raw is List) {
      final out = <String>[
        for (final item in raw)
          if (item is String && _allSupportedTiles.contains(item)) item,
      ];
      if (out.isNotEmpty) return out;
    }
    return List<String>.of(_defaultGridTiles);
  }

  List<String> _loadPersistedTiles() {
    final raw = kitStore.read()['duxCcTiles'];
    if (raw is List) {
      final valid = <String>[
        for (final item in raw)
          if (item is String && _allSupportedTiles.contains(item)) item,
      ];
      if (valid.isNotEmpty) return valid;
    }
    return List<String>.of(_manifestDefaultTiles);
  }

  Map<String, int> _loadPersistedSpans() {
    final raw = kitStore.read()['duxCcTileSpans'];
    final out = <String, int>{};
    if (raw is Map) {
      for (final e in raw.entries) {
        final v = e.value;
        if (v is num && (v == 1 || v == 2 || v == 4 || v == 5)) {
          out['${e.key}'] = v.toInt();
        }
      }
    }
    return out;
  }

  int _spanOf(String id) => _tileSpans[id] ?? 2;

  int _colSpanOf(String id) {
    final s = _spanOf(id);
    return s == 5 ? 2 : s;
  }

  void _cycleTileSpan(String id) {
    final cur = _spanOf(id);
    final next = switch (cur) {
      2 => 1,
      1 => 4,
      4 => 5,
      _ => 2,
    };
    setState(() {
      _tileSpans[id] = next;
      kitStore.put('duxCcTileSpans', _tileSpans);
    });
  }

  void _switchPage(int target) {
    if (target == _pageIndex || target < 0 || target > 1) return;
    setState(() {
      _prevPageIndex = _pageIndex;
      _pageIndex = target;
      _expandedSection = null;
    });
  }

  void _reorderTile(int fromIdx, int toIdx) {
    if (fromIdx == toIdx ||
        fromIdx < 0 ||
        toIdx < 0 ||
        fromIdx >= _visibleTiles.length ||
        toIdx >= _visibleTiles.length) {
      return;
    }
    setState(() {
      final item = _visibleTiles.removeAt(fromIdx);
      _visibleTiles.insert(toIdx, item);
      _saveTiles();
    });
  }

  void _saveTiles() {
    kitStore.put('duxCcTiles', _visibleTiles);
  }

  Future<void> _loadRootDiskSummary() async {
    final res = await runDetached('df', const <String>['-h', '/']);
    if (res.exitCode != 0) return;
    final lines = res.stdout.trim().split('\n');
    if (lines.length < 2) return;
    final parts = lines[1].trim().split(RegExp(r'\s+'));
    if (parts.length >= 5 && mounted) {
      setState(() {
        _diskUsedPct = parts[4];
        _diskFree = parts[3];
      });
    }
  }

  void _toggleSection(String section) {
    setState(() {
      _showPowerOverlay = false;
      _expandedSection = _expandedSection == section ? null : section;
    });
  }

  void _moveTile(int idx, int delta) {
    final next = idx + delta;
    if (next < 0 || next >= _visibleTiles.length) return;
    setState(() {
      final item = _visibleTiles.removeAt(idx);
      _visibleTiles.insert(next, item);
      _saveTiles();
    });
  }

  void _hideTile(int idx) {
    if (_visibleTiles.length <= 2) return;
    setState(() {
      final removed = _visibleTiles.removeAt(idx);
      if (_expandedSection == removed) _expandedSection = null;
      _saveTiles();
    });
  }

  void _addTile(String id) {
    if (_visibleTiles.contains(id)) return;
    setState(() {
      _visibleTiles.add(id);
      _saveTiles();
    });
  }

  void _resetTiles() {
    setState(() {
      _visibleTiles = List<String>.of(_manifestDefaultTiles);
      _tileSpans.clear();
      _saveTiles();
      kitStore.put('duxCcTileSpans', const <String, int>{});
    });
  }

  void _toggleAirplaneMode() {
    final next = !_airplaneMode;
    setState(() => _airplaneMode = next);
    ref
        .read(networkConnectivityProvider.notifier)
        .setWirelessEnabled(!next);
    final bt = ref.read(bluetoothProvider);
    if (bt.available && bt.powered == next) {
      ref.read(bluetoothProvider.notifier).togglePower();
    }
  }

  void _dispatch(String id, [Map<String, Object?> params = const {}]) {
    unawaited(
      shellActions.dispatch(ShellActionEnvelope(id: id, params: params)),
    );
  }

  Widget _buildGridTile(
    BuildContext context,
    String id,
    int index,
    bool zh,
  ) {
    final onMoveLeft = index > 0 ? () => _moveTile(index, -1) : null;
    final onMoveRight = index < _visibleTiles.length - 1
        ? () => _moveTile(index, 1)
        : null;
    final onHide = _visibleTiles.length > 2 ? () => _hideTile(index) : null;
    final isSmall = _spanOf(id) == 1;
    final isTall = _spanOf(id) == 5;

    switch (id) {
      case 'wifi':
        final net = ref.watch(networkConnectivityProvider);
        final wifi = ref.watch(widget.services.connectedWifi);
        final on = net.snapshot.wirelessEnabled;
        return DuxCcTile(
          icon: on ? BarIcons.wifi : BarIcons.wifiSlash,
          title: 'Wi-Fi',
          subtitle: !on
              ? (zh ? '已关闭' : 'Off')
              : (wifi?.ssid.isNotEmpty == true
                    ? wifi!.ssid
                    : (zh ? '未连接' : 'Not connected')),
          active: on,
          hasIconBox: true,
          expanded: _expandedSection == 'wifi',
          small: isSmall,
          tall: isTall,
          editMode: _editMode,
          onTap: () => ref
              .read(networkConnectivityProvider.notifier)
              .setWirelessEnabled(!on),
          onExpandTap: () => _toggleSection('wifi'),
          onMoveLeft: onMoveLeft,
          onMoveRight: onMoveRight,
          onHide: onHide,
        );

      case 'bluetooth':
        final bt = ref.watch(bluetoothProvider);
        final on = bt.available && bt.powered;
        final connected = bt.devices.where((d) => d.connected).toList();
        return DuxCcTile(
          icon: BarIcons.bluetooth,
          title: zh ? '蓝牙' : 'Bluetooth',
          subtitle: !on
              ? (zh ? '已关闭' : 'Off')
              : connected.isNotEmpty
              ? (connected.length == 1
                    ? connected.first.name
                    : (zh ? '已连接 ${connected.length} 台' : '${connected.length} connected'))
              : (zh ? '已开启' : 'On'),
          active: on,
          available: bt.available,
          hasIconBox: true,
          expanded: _expandedSection == 'bluetooth',
          small: isSmall,
          tall: isTall,
          editMode: _editMode,
          onTap: () => ref.read(bluetoothProvider.notifier).togglePower(),
          onExpandTap: () => _toggleSection('bluetooth'),
          onMoveLeft: onMoveLeft,
          onMoveRight: onMoveRight,
          onHide: onHide,
        );

      case 'audioOutput':
        final audio = ref.watch(audioLevelStateProvider).value;
        final vol = ref.watch(widget.services.volume);
        final muted = (audio?.muted ?? false) || vol <= 0.001;
        final devices = ref.watch(audioDevicesProvider).devices;
        final activeDev = devices.where((d) => d.active).firstOrNull;
        return DuxCcTile(
          icon: muted ? BarIcons.speakerSlashFill : BarIcons.volumeUp,
          title: zh ? '音频输出' : 'Audio Output',
          subtitle: activeDev != null
              ? (activeDev.description.isNotEmpty
                    ? activeDev.description
                    : activeDev.name)
              : '${(vol * 100).round()}%',
          active: !muted,
          hasIconBox: true,
          expanded: _expandedSection == 'audioOutput',
          small: isSmall,
          tall: isTall,
          editMode: _editMode,
          onTap: () => _dispatch('audio.toggle_mute'),
          onExpandTap: () => _toggleSection('audioOutput'),
          onMoveLeft: onMoveLeft,
          onMoveRight: onMoveRight,
          onHide: onHide,
        );

      case 'audioInput':
        final mic = ref.watch(microphonesProvider);
        final muted = mic?.muted ?? false;
        final level = ((mic?.level ?? 0.0) * 100).round();
        final activeMic = mic?.devices.where((d) => d.active).firstOrNull;
        return DuxCcTile(
          icon: muted ? BarIcons.speakerSlashFill : KitIcons.speaker1Fill,
          title: zh ? '音频输入' : 'Audio Input',
          subtitle: muted
              ? (zh ? '已静音' : 'Muted')
              : (activeMic?.description.isNotEmpty == true
                    ? activeMic!.description
                    : '$level%'),
          active: !muted,
          hasIconBox: true,
          expanded: _expandedSection == 'audioInput',
          small: isSmall,
          tall: isTall,
          editMode: _editMode,
          onTap: () => ref.read(microphonesProvider.notifier).setMuted(!muted),
          onExpandTap: () => _toggleSection('audioInput'),
          onMoveLeft: onMoveLeft,
          onMoveRight: onMoveRight,
          onHide: onHide,
        );

      case 'airplaneMode':
        return DuxCcTile(
          icon: BarIcons.wifiSlash,
          title: zh ? '飞行模式' : 'Airplane Mode',
          subtitle: _airplaneMode
              ? (zh ? '无线已断开' : 'Radios off')
              : (zh ? '已关闭' : 'Off'),
          active: _airplaneMode,
          small: isSmall,
          tall: isTall,
          editMode: _editMode,
          onTap: _toggleAirplaneMode,
          onMoveLeft: onMoveLeft,
          onMoveRight: onMoveRight,
          onHide: onHide,
        );

      case 'diskUsage':
        final diskSub = _diskUsedPct.isNotEmpty
            ? (zh
                  ? '$_diskUsedPct (剩余 $_diskFree)'
                  : '$_diskUsedPct ($_diskFree free)')
            : '/';
        return DuxCcTile(
          icon: KitIcons.rectangleStack,
          title: zh ? '磁盘空间' : 'Disk Usage',
          subtitle: diskSub,
          active: _expandedSection == 'diskUsage',
          hasIconBox: true,
          expanded: _expandedSection == 'diskUsage',
          small: isSmall,
          tall: isTall,
          editMode: _editMode,
          onTap: () => _toggleSection('diskUsage'),
          onExpandTap: () => _toggleSection('diskUsage'),
          onMoveLeft: onMoveLeft,
          onMoveRight: onMoveRight,
          onHide: onHide,
        );

      case 'doNotDisturb':
        final dnd = ref.watch(
          desktopNotificationsProvider.select((s) => s.doNotDisturb),
        );
        return DuxCcTile(
          icon: BarIcons.bell,
          title: zh ? '勿扰模式' : 'Do Not Disturb',
          subtitle: dnd ? (zh ? '通知已静音' : 'Silenced') : (zh ? '已关闭' : 'Off'),
          active: dnd,
          hasIconBox: true,
          expanded: _expandedSection == 'doNotDisturb',
          small: isSmall,
          tall: isTall,
          editMode: _editMode,
          onTap: () => ref
              .read(desktopNotificationsProvider.notifier)
              .toggleDoNotDisturb(),
          onExpandTap: () => _toggleSection('doNotDisturb'),
          onMoveLeft: onMoveLeft,
          onMoveRight: onMoveRight,
          onHide: onHide,
        );

      case 'idleInhibitor':
        final caf = ref.watch(caffeineProvider);
        return DuxCcTile(
          icon: BarIcons.boltFill,
          title: zh ? '保持唤醒' : 'Keep Awake',
          subtitle: caf.active
              ? (caf.formattedRemaining.isNotEmpty
                    ? caf.formattedRemaining
                    : (zh ? '已开启' : 'Active'))
              : (zh ? '已关闭' : 'Off'),
          active: caf.active,
          hasIconBox: true,
          expanded: _expandedSection == 'idleInhibitor',
          small: isSmall,
          tall: isTall,
          editMode: _editMode,
          onTap: () => unawaited(ref.read(caffeineProvider.notifier).toggle()),
          onExpandTap: () => _toggleSection('idleInhibitor'),
          onMoveLeft: onMoveLeft,
          onMoveRight: onMoveRight,
          onHide: onHide,
        );

      case 'nightMode':
        return ValueListenableBuilder<bool>(
          valueListenable: NightLight.enabled,
          builder: (context, on, _) => DuxCcTile(
            icon: KitIcons.moon,
            title: zh ? '夜览护眼' : 'Night Mode',
            subtitle: on
                ? '${NightLight.kelvin.value.round()}K'
                : (zh ? '已关闭' : 'Off'),
            active: on,
            small: isSmall,
            tall: isTall,
            editMode: _editMode,
            onTap: () => unawaited(NightLight.toggle()),
            onMoveLeft: onMoveLeft,
            onMoveRight: onMoveRight,
            onHide: onHide,
          ),
        );

      case 'battery':
        final bat = ref.watch(widget.services.battery);
        final cap = bat.capacity ?? 0;
        return DuxCcTile(
          icon: bat.charging ? BarIcons.boltFill : BarIcons.battery75,
          title: zh ? '电源模式' : 'Battery',
          subtitle: '$cap%',
          active: _expandedSection == 'battery',
          hasIconBox: true,
          expanded: _expandedSection == 'battery',
          small: isSmall,
          tall: isTall,
          editMode: _editMode,
          onTap: () => _toggleSection('battery'),
          onExpandTap: () => _toggleSection('battery'),
          onMoveLeft: onMoveLeft,
          onMoveRight: onMoveRight,
          onHide: onHide,
        );

      case 'vpn':
        return DuxCcTile(
          icon: KitIcons.lockShieldFill,
          title: 'VPN',
          subtitle: zh ? '隧道与 Tailscale' : 'Tunnels & Tailscale',
          active: _expandedSection == 'vpn',
          hasIconBox: true,
          expanded: _expandedSection == 'vpn',
          small: isSmall,
          tall: isTall,
          editMode: _editMode,
          onTap: () => _toggleSection('vpn'),
          onExpandTap: () => _toggleSection('vpn'),
          onMoveLeft: onMoveLeft,
          onMoveRight: onMoveRight,
          onHide: onHide,
        );

      case 'colorPicker':
        return DuxCcTile(
          icon: KitIcons.dropFill,
          title: zh ? '屏幕取色' : 'Color Picker',
          subtitle: zh ? '复制十六进制色值' : 'Pick hex to clipboard',
          small: isSmall,
          tall: isTall,
          editMode: _editMode,
          onTap: () {
            _dispatch('surface.close');
            unawaited(ScreenTools.pickColor());
          },
          onMoveLeft: onMoveLeft,
          onMoveRight: onMoveRight,
          onHide: onHide,
        );

      case 'screenshot':
        return DuxCcTile(
          icon: KitIcons.camera,
          title: zh ? '区域截屏' : 'Screenshot',
          subtitle: zh ? '截取并复制选区' : 'Capture region',
          small: isSmall,
          tall: isTall,
          editMode: _editMode,
          onTap: () {
            _dispatch('surface.close');
            unawaited(ScreenTools.captureRegion());
          },
          onMoveLeft: onMoveLeft,
          onMoveRight: onMoveRight,
          onHide: onHide,
        );

      case 'darkMode':
      default:
        final isDark = DuxThemeColors.of(context).isDark;
        return DuxCcTile(
          icon: isDark ? KitIcons.moon : KitIcons.sunMaxFill,
          title: zh ? '深色外观' : 'Dark Mode',
          subtitle: isDark ? (zh ? '深色主题' : 'Dark') : (zh ? '浅色主题' : 'Light'),
          active: isDark,
          small: isSmall,
          tall: isTall,
          editMode: _editMode,
          onTap: () => _dispatch('theme.toggle'),
          onMoveLeft: onMoveLeft,
          onMoveRight: onMoveRight,
          onHide: onHide,
        );
    }
  }

  Widget _buildHeaderRow(BuildContext context, bool zh) {
    return _DuxCcHeaderRow(
      zh: zh,
      showPowerOverlay: _showPowerOverlay,
      onOpenSettings: () {
        _dispatch('surface.close');
        _dispatch('dialog.open', const <String, Object?>{
          'kind': 'settings',
          'page': 'appearance',
        });
      },
      onLock: () {
        _dispatch('surface.close');
        unawaited(
          ref
              .read(sessionPowerProvider.notifier)
              .request(SessionPowerAction.lock),
        );
      },
      onTogglePower: () => setState(() {
        _expandedSection = null;
        _showPowerOverlay = !_showPowerOverlay;
      }),
    );
  }

  Widget _buildSlidersRow(BuildContext context, bool zh) {
    final brightness = watchEffectiveDisplayBrightness(ref, widget.output);
    final volume = ref.watch(widget.services.volume);
    final audio = ref.watch(audioLevelStateProvider).value;
    final muted = (audio?.muted ?? false) || volume <= 0.001;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: DuxCcSliderRow(
                icon: KitIcons.sunMaxFill,
                value: brightness.level ?? 0.5,
                enabled: brightness.level != null,
                label: zh ? '屏幕亮度' : 'Brightness',
                expanded: _expandedSection == 'brightness',
                onExpandTap: () => _toggleSection('brightness'),
                onChanged: brightness.setLevel,
                onCommit: brightness.commitLevel,
              ),
            ),
            const SizedBox(width: DuxCcMetrics.gridGap),
            Expanded(
              child: DuxCcSliderRow(
                icon: muted ? BarIcons.speakerSlashFill : BarIcons.volumeUp,
                value: volume,
                muted: muted,
                label: zh ? '系统音量' : 'Volume',
                expanded: _expandedSection == 'audioOutput',
                onIconTap: () => _dispatch('audio.toggle_mute'),
                onExpandTap: () => _toggleSection('audioOutput'),
                onChanged: widget.services.setVolume,
                onCommit: widget.services.commitVolume,
              ),
            ),
          ],
        ),
        _DuxCcAnimatedDetailBand(
          section: _expandedSection == 'brightness' ? 'brightness' : null,
          services: widget.services,
          onClose: () => setState(() => _expandedSection = null),
        ),
      ],
    );
  }

  Widget _buildFooterRow(BuildContext context, DuxThemeColors c, bool zh) {
    final windows = ref.watch(shellControllerProvider.select((s) => s.windows));
    final count = windows.length;
    final runningExpanded = _expandedSection == 'runningApps';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: GestureDetector(
                onTap: () => _toggleSection('runningApps'),
                child: AnimatedContainer(
                  duration: DuxBarMetrics.fastSpatial,
                  height: DuxCcMetrics.smallRowHeight,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: runningExpanded ? c.pillHoverBg : c.popoutCardBg,
                    borderRadius: BorderRadius.circular(
                      runningExpanded ? 14 : DuxCcMetrics.smallRowHeight / 2,
                    ),
                    border: Border.all(
                      color: runningExpanded
                          ? c.primary.withValues(alpha: 0.6)
                          : c.popoutBorder,
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      BarGlyph(KitIcons.macwindow, size: 15, color: c.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          count == 0
                              ? (zh ? '无运行窗口' : 'No running apps')
                              : (zh
                                    ? '运行中 $count 个窗口'
                                    : '$count running ${count == 1 ? 'app' : 'apps'}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: c.text,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                      AnimatedRotation(
                        turns: runningExpanded ? 0.25 : 0.0,
                        duration: DuxBarMetrics.fastSpatial,
                        child: BarGlyph(
                          KitIcons.chevronRight,
                          size: 11,
                          color: runningExpanded ? c.primary : c.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: DuxCcMetrics.gridGap),
            SizedBox(
              width: DuxCcMetrics.smallRowHeight,
              child: DuxCcTile(
                icon: KitIcons.paintbrushFill,
                title: zh ? '屏幕取色' : 'Color Picker',
                small: true,
                onTap: () {
                  _dispatch('surface.close');
                  unawaited(ScreenTools.pickColor());
                },
              ),
            ),
            const SizedBox(width: DuxCcMetrics.gridGap),
            SizedBox(
              width: DuxCcMetrics.smallRowHeight,
              child: DuxCcTile(
                icon: KitIcons.sliderHorizontal3,
                title: zh ? '编辑磁贴' : 'Edit Tiles',
                active: _editMode,
                small: true,
                onTap: () => setState(() {
                  _expandedSection = null;
                  _showPowerOverlay = false;
                  _editMode = !_editMode;
                }),
              ),
            ),
          ],
        ),
        _DuxCcAnimatedDetailBand(
          section: runningExpanded ? 'runningApps' : null,
          services: widget.services,
          onClose: () => setState(() => _expandedSection = null),
        ),
      ],
    );
  }

  Widget _wrapEditableTile(
    BuildContext context,
    DuxThemeColors c,
    String id,
    int index,
    bool zh,
  ) {
    final tile = _buildGridTile(context, id, index, zh);
    if (!_editMode) return tile;

    final span = _spanOf(id);
    final spanLabel = switch (span) {
      1 => 'S',
      4 => 'W',
      5 => 'T',
      _ => 'M',
    };

    return DragTarget<int>(
      onWillAcceptWithDetails: (details) => details.data != index,
      onAcceptWithDetails: (details) => _reorderTile(details.data, index),
      builder: (ctx, candidates, _) {
        final targetActive = candidates.isNotEmpty;
        final decorated = Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            Container(
              decoration: targetActive
                  ? BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: c.primary, width: 2),
                    )
                  : null,
              child: tile,
            ),
            Positioned(
              right: 6,
              bottom: -6,
              child: GestureDetector(
                onTap: () => _cycleTileSpan(id),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    spanLabel,
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: c.onPrimary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
        return Draggable<int>(
          data: index,
          feedback: SizedBox(
            width: span == 4 ? 380 : (span == 1 ? 96 : 196),
            child: Opacity(opacity: 0.85, child: tile),
          ),
          childWhenDragging: Opacity(opacity: 0.35, child: decorated),
          child: decorated,
        );
      },
    );
  }

  List<List<int>> _packFractionalRows() {
    final rows = <List<int>>[];
    var current = <int>[];
    var used = 0;
    for (var i = 0; i < _visibleTiles.length; i++) {
      final span = _colSpanOf(_visibleTiles[i]);
      if (used + span > 4 && current.isNotEmpty) {
        rows.add(current);
        current = <int>[];
        used = 0;
      }
      current.add(i);
      used += span;
      if (used >= 4) {
        rows.add(current);
        current = <int>[];
        used = 0;
      }
    }
    if (current.isNotEmpty) rows.add(current);
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final rows = _packFractionalRows();
    final pageDir = _pageIndex >= _prevPageIndex ? 1.0 : -1.0;

    return DuxPopoutSurface(
      radius: 24,
      padding: const EdgeInsets.all(DuxCcMetrics.sheetPadding),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Row 1: User (4 cols) + Settings (1) + Lock (1) + Power (1)
            _buildHeaderRow(context, zh),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: DuxBarMetrics.defaultSpatialCurve,
              alignment: Alignment.topCenter,
              child: _showPowerOverlay
                  ? Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: DuxPowerMenuPopout(services: widget.services),
                    )
                  : const SizedBox.shrink(),
            ),
            const SizedBox(height: DuxCcMetrics.gridGap + 2),
            // Row 2: Brightness (3.5 cols) + Volume (3.5 cols)
            _buildSlidersRow(context, zh),
            const SizedBox(height: DuxCcMetrics.gridGap + 2),
            // Swipeable multi-page pager (CcPager.qml + CcPageDots.qml)
            GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragEnd: (details) {
                final vx = details.primaryVelocity ?? 0.0;
                if (vx < -220 && _pageIndex < 1) {
                  _switchPage(1);
                } else if (vx > 220 && _pageIndex > 0) {
                  _switchPage(0);
                }
              },
              child: AnimatedSize(
                duration: const Duration(milliseconds: 240),
                curve: DuxBarMetrics.defaultSpatialCurve,
                alignment: Alignment.topCenter,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: DuxBarMetrics.defaultSpatialCurve,
                  switchOutCurve: Curves.easeOutCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: Offset(pageDir * 0.06, 0),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  child: _pageIndex == 0
                      ? Column(
                          key: const ValueKey<int>(0),
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            for (final row in rows) ...<Widget>[
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  for (var k = 0; k < row.length; k++) ...<Widget>[
                                    if (k > 0)
                                      const SizedBox(width: DuxCcMetrics.gridGap),
                                    Expanded(
                                      flex: _colSpanOf(_visibleTiles[row[k]]),
                                      child: _wrapEditableTile(
                                        context,
                                        c,
                                        _visibleTiles[row[k]],
                                        row[k],
                                        zh,
                                      ),
                                    ),
                                  ],
                                  if (row.fold<int>(
                                        0,
                                        (s, idx) => s + _colSpanOf(_visibleTiles[idx]),
                                      ) <
                                      4)
                                    Spacer(
                                      flex:
                                          4 -
                                          row.fold<int>(
                                            0,
                                            (s, idx) =>
                                                s + _colSpanOf(_visibleTiles[idx]),
                                          ),
                                    ),
                                ],
                              ),
                              _DuxCcAnimatedDetailBand(
                                section: (_expandedSection != null &&
                                        row.any(
                                          (idx) =>
                                              _visibleTiles[idx] ==
                                              _expandedSection,
                                        ))
                                    ? _expandedSection
                                    : null,
                                services: widget.services,
                                onClose: () =>
                                    setState(() => _expandedSection = null),
                              ),
                              const SizedBox(height: DuxCcMetrics.gridGap),
                            ],
                          ],
                        )
                      : KeyedSubtree(
                          key: const ValueKey<int>(1),
                          child: _DuxControlCenterSecondPage(
                            services: widget.services,
                            onClosePanel: () => _dispatch('surface.close'),
                          ),
                        ),
                ),
              ),
            ),
            // CcPageDots.qml
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  for (var p = 0; p < 2; p++)
                    Semantics(
                      button: true,
                      selected: _pageIndex == p,
                      label: 'Control Center Page ${p + 1}',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _switchPage(p),
                        child: AnimatedContainer(
                          duration: DuxBarMetrics.fastSpatial,
                          curve: DuxBarMetrics.fastSpatialCurve,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: _pageIndex == p ? 20 : 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: _pageIndex == p
                                ? c.primary
                                : c.text.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // Row 8: RunningApps (5 cols) + ColorPicker (1) + Edit (1)
            _buildFooterRow(context, c, zh),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: DuxBarMetrics.defaultSpatialCurve,
              alignment: Alignment.topCenter,
              child: _editMode
                  ? _DuxCcEditDrawer(
                      hidden: _allSupportedTiles
                          .where((id) => !_visibleTiles.contains(id))
                          .toList(),
                      onReset: _resetTiles,
                      onDone: () => setState(() => _editMode = false),
                      onAddTile: _addTile,
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

/// Header row: User tile (4 cols) + Settings (1) + Lock (1) + Power (1).
class _DuxCcHeaderRow extends StatelessWidget {
  const _DuxCcHeaderRow({
    required this.zh,
    required this.showPowerOverlay,
    required this.onOpenSettings,
    required this.onLock,
    required this.onTogglePower,
  });

  final bool zh;
  final bool showPowerOverlay;
  final VoidCallback onOpenSettings;
  final VoidCallback onLock;
  final VoidCallback onTogglePower;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        const Expanded(flex: 4, child: DuxCcUserTile()),
        const SizedBox(width: DuxCcMetrics.gridGap),
        SizedBox(
          width: DuxCcMetrics.smallRowHeight,
          child: DuxCcTile(
            icon: KitIcons.gear,
            title: zh ? '设置' : 'Settings',
            small: true,
            onTap: onOpenSettings,
          ),
        ),
        const SizedBox(width: DuxCcMetrics.gridGap),
        SizedBox(
          width: DuxCcMetrics.smallRowHeight,
          child: DuxCcTile(
            icon: KitIcons.lock,
            title: zh ? '锁定' : 'Lock',
            small: true,
            onTap: onLock,
          ),
        ),
        const SizedBox(width: DuxCcMetrics.gridGap),
        SizedBox(
          width: DuxCcMetrics.smallRowHeight,
          child: DuxCcTile(
            icon: BarIcons.power,
            title: zh ? '电源' : 'Power',
            active: showPowerOverlay,
            small: true,
            onTap: onTogglePower,
          ),
        ),
      ],
    );
  }
}

/// Smooth M3 Expressive accordion expand/collapse wrapper for `DuxCcDetailBand`.
class _DuxCcAnimatedDetailBand extends StatelessWidget {
  const _DuxCcAnimatedDetailBand({
    required this.section,
    required this.services,
    required this.onClose,
  });

  final String? section;
  final ShellServices services;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 240),
      curve: DuxBarMetrics.defaultSpatialCurve,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: DuxBarMetrics.fastSpatial,
        switchInCurve: DuxBarMetrics.defaultSpatialCurve,
        switchOutCurve: Curves.easeOutCubic,
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, -0.05),
              end: Offset.zero,
            ).animate(anim),
            child: child,
          ),
        ),
        child: section == null
            ? const SizedBox.shrink(key: ValueKey<String>('cc_detail_closed'))
            : DuxCcDetailBand(
                key: ValueKey<String>('cc_detail_$section'),
                section: section!,
                services: services,
                onClose: onClose,
              ),
      ),
    );
  }
}

class _DuxCcEditDrawer extends StatelessWidget {
  const _DuxCcEditDrawer({
    required this.hidden,
    required this.onReset,
    required this.onDone,
    required this.onAddTile,
  });

  final List<String> hidden;
  final VoidCallback onReset;
  final VoidCallback onDone;
  final ValueChanged<String> onAddTile;

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: c.popoutCardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.primary.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                zh ? '编辑控制中心磁贴' : 'Edit Control Center Tiles',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: c.primary,
                  decoration: TextDecoration.none,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: onReset,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  child: Text(
                    zh ? '重置' : 'Reset',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: c.textMuted,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                onTap: onDone,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: c.primary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    zh ? '完成' : 'Done',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: c.onPrimary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (hidden.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            for (final group in <(String, List<String>)>[
              (
                zh ? '连接' : 'Connectivity',
                const <String>['wifi', 'bluetooth', 'vpn', 'airplaneMode'],
              ),
              (
                zh ? '音视频' : 'Audio',
                const <String>['audioOutput', 'audioInput'],
              ),
              (
                zh ? '系统' : 'System',
                const <String>[
                  'diskUsage',
                  'battery',
                  'doNotDisturb',
                  'idleInhibitor',
                ],
              ),
              (
                zh ? '工具与外观' : 'Utilities & Theme',
                const <String>[
                  'nightMode',
                  'darkMode',
                  'colorPicker',
                  'screenshot',
                ],
              ),
            ])
              if (group.$2.any(hidden.contains)) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 4),
                  child: Text(
                    group.$1,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: c.textMuted,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final id in group.$2)
                      if (hidden.contains(id))
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onAddTile(id),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: c.popoutBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: c.popoutBorder),
                            ),
                            child: Text(
                              '+ ${_tileLabel(id, zh)}',
                              style: TextStyle(
                                fontSize: 11,
                                color: c.text,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                        ),
                  ],
                ),
              ],
          ],
        ],
      ),
    );
  }

  static String _tileLabel(String id, bool zh) => switch (id) {
    'wifi' => zh ? 'Wi-Fi' : 'Wi-Fi',
    'bluetooth' => zh ? '蓝牙' : 'Bluetooth',
    'vpn' => 'VPN',
    'airplaneMode' => zh ? '飞行模式' : 'Airplane Mode',
    'audioOutput' => zh ? '音频输出' : 'Audio Output',
    'audioInput' => zh ? '音频输入' : 'Audio Input',
    'diskUsage' => zh ? '磁盘空间' : 'Disk Usage',
    'battery' => zh ? '电池电量' : 'Battery',
    'doNotDisturb' => zh ? '勿扰模式' : 'Do Not Disturb',
    'idleInhibitor' => zh ? '保持唤醒' : 'Keep Awake',
    'nightMode' => zh ? '夜览护眼' : 'Night Mode',
    'darkMode' => zh ? '深色外观' : 'Dark Mode',
    'colorPicker' => zh ? '屏幕取色' : 'Color Picker',
    'screenshot' => zh ? '区域截屏' : 'Screenshot',
    _ => id,
  };
}

class _DuxControlCenterSecondPage extends ConsumerWidget {
  const _DuxControlCenterSecondPage({
    required this.services,
    required this.onClosePanel,
  });

  final ShellServices services;
  final VoidCallback onClosePanel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final telemetry = ref.watch(systemTelemetryProvider);
    final playback = ref.watch(services.media).value;
    final commands = ref.watch(services.mediaCommands);
    final cpuPct = ((telemetry.cpuUsage ?? 0.0) * 100).round().clamp(0, 100);
    final ramPct = telemetry.memory.ramTotalBytes > 0
        ? (telemetry.memory.ramUsageRatio * 100).round().clamp(0, 100)
        : 0;
    final rootDisk = telemetry.disks.where((d) => d.mountPoint == '/').firstOrNull ??
        telemetry.disks.firstOrNull;
    final diskPct = rootDisk?.usedPercent ?? 0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Embedded Media Card
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: c.popoutCardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: c.popoutBorder),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: c.primary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: BarGlyph(
                    playback?.playing == true
                        ? BarIcons.pauseFill
                        : BarIcons.playFill,
                    size: 18,
                    color: c.primary,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      playback?.title.isNotEmpty == true
                          ? playback!.title
                          : (zh ? '未在播放媒体' : 'No Active Media'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: c.text,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      playback?.artistLabel.isNotEmpty == true
                          ? playback!.artistLabel
                          : (zh ? 'MPRIS 播放控制' : 'MPRIS Controls'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: c.textMuted,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: commands.previous,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: BarGlyph(BarIcons.backwardFill, size: 14, color: c.text),
                ),
              ),
              GestureDetector(
                onTap: commands.playPause,
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: c.primary,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: BarGlyph(
                      playback?.playing == true
                          ? BarIcons.pauseFill
                          : BarIcons.playFill,
                      size: 14,
                      color: c.onPrimary,
                    ),
                  ),
                ),
              ),
              GestureDetector(
                onTap: commands.next,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: BarGlyph(BarIcons.forwardFill, size: 14, color: c.text),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: DuxCcMetrics.gridGap),
        // System Telemetry 3-column summary
        Row(
          children: <Widget>[
            for (final item in <(String, int)>[
              ('CPU', cpuPct),
              ('RAM', ramPct),
              (zh ? '磁盘' : 'Disk', diskPct),
            ])
              Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: c.popoutCardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: c.popoutBorder),
                  ),
                  child: Column(
                    children: <Widget>[
                      Text(
                        '${item.$2}%',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: item.$2 >= 85 ? c.danger : c.primary,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                          decoration: TextDecoration.none,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.$1,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: c.textMuted,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: DuxCcMetrics.gridGap),
        // Quick Action Utilities row
        Row(
          children: <Widget>[
            Expanded(
              child: DuxCcTile(
                icon: KitIcons.camera,
                title: zh ? '区域截屏' : 'Screenshot',
                subtitle: zh ? '框选复制' : 'Capture',
                onTap: () {
                  onClosePanel();
                  unawaited(ScreenTools.captureRegion());
                },
              ),
            ),
            const SizedBox(width: DuxCcMetrics.gridGap),
            Expanded(
              child: DuxCcTile(
                icon: KitIcons.dropFill,
                title: zh ? '屏幕取色' : 'Color Pick',
                subtitle: zh ? '复制色值' : 'Hex copy',
                onTap: () {
                  onClosePanel();
                  unawaited(ScreenTools.pickColor());
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: DuxCcMetrics.gridGap),
      ],
    );
  }
}
