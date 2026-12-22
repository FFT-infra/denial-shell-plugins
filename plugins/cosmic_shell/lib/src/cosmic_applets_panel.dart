import 'dart:async';

import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/models.dart'
    show AudioDevice, AudioInputState, DisplayOutput;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show
        airplaneModeProvider,
        audioDevicesProvider,
        bluetoothProvider,
        desktopNotificationsProvider,
        microphonesProvider,
        networkConnectivityProvider;
import 'package:denial_design/kit_glyphs.dart' show WifiGlyph;
import 'package:denial_services/signal.dart' show wifiSignalArcs;
import 'package:denial_services/caffeine.dart' show caffeineProvider;
import 'package:denial_services/night_light.dart' show NightLight;
import 'package:denial_services/shell_pack_helpers.dart'
    show watchEffectiveDisplayBrightness;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'cosmic_applets_details.dart';
import 'cosmic_bar.dart' show cosmicTilingEnabled;
import 'cosmic_common.dart';
import 'cosmic_controls.dart';
import 'cosmic_theme.dart';

/// 1:1 libcosmic applet quick panel (`cosmic.applets_panel`): a rounded 16px
/// outer container with segmented category tabs (`Quick` / `Audio` / `Network`
/// / `Bluetooth` / `Power`), thin 1px dividers, 8px inner rows, and teal
/// toggles, matching the `cosmic-applets` family the system panel opens.
class CosmicAppletsPanel extends ConsumerStatefulWidget {
  const CosmicAppletsPanel({
    required this.services,
    this.output,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final DisplayOutput? output;
  final Map<String, Object?> options;

  @override
  ConsumerState<CosmicAppletsPanel> createState() => _CosmicAppletsPanelState();
}

class _CosmicAppletsPanelState extends ConsumerState<CosmicAppletsPanel> {
  late CosmicPanelTab _tab;
  bool _audioExpanded = false;
  bool _micExpanded = false;

  @override
  void initState() {
    super.initState();
    _tab = _parseTab(widget.options['initialTab']);
    cosmicPanelTabRequest.addListener(_onTabRequest);
    if (cosmicPanelTabRequest.value != _tab) {
      _tab = cosmicPanelTabRequest.value;
    }
  }

  @override
  void dispose() {
    cosmicPanelTabRequest.removeListener(_onTabRequest);
    super.dispose();
  }

  void _onTabRequest() {
    if (!mounted) return;
    final next = cosmicPanelTabRequest.value;
    if (next != _tab) setState(() => _tab = next);
  }

  CosmicPanelTab _parseTab(Object? raw) {
    if (raw is String) {
      for (final tab in CosmicPanelTab.values) {
        if (tab.name == raw) return tab;
      }
    }
    return cosmicPanelTabRequest.value;
  }

  void _selectTab(CosmicPanelTab tab) {
    cosmicPanelTabRequest.value = tab;
    setState(() => _tab = tab);
  }

  @override
  Widget build(BuildContext context) {
    final c = CosmicColors.of(context);
    final zh = kitIsChinese(context);
    final tabs = <({CosmicPanelTab value, String label})>[
      (value: CosmicPanelTab.quick, label: zh ? '快捷' : 'Quick'),
      (value: CosmicPanelTab.audio, label: zh ? '音频' : 'Audio'),
      (value: CosmicPanelTab.network, label: zh ? '网络' : 'Network'),
      (value: CosmicPanelTab.bluetooth, label: zh ? '蓝牙' : 'Bluetooth'),
      (value: CosmicPanelTab.power, label: zh ? '电源' : 'Power'),
    ];

    return CosmicSurfaceCard(
      colors: c,
      padding: const EdgeInsets.all(CosmicMetrics.spaceM),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          CosmicSegmentedTabs<CosmicPanelTab>(
            tabs: tabs,
            selected: _tab,
            colors: c,
            onSelect: _selectTab,
          ),
          const SizedBox(height: CosmicMetrics.spaceM),
          SingleChildScrollView(child: _buildBody(context, c, zh)),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, CosmicColors c, bool zh) {
    switch (_tab) {
      case CosmicPanelTab.quick:
        return _QuickTab(
          services: widget.services,
          output: widget.output,
          colors: c,
          zh: zh,
          onOpenTab: _selectTab,
        );
      case CosmicPanelTab.audio:
        return _AudioTab(
          services: widget.services,
          colors: c,
          zh: zh,
          outputExpanded: _audioExpanded,
          micExpanded: _micExpanded,
          onToggleOutput: () => setState(() => _audioExpanded = !_audioExpanded),
          onToggleMic: () => setState(() => _micExpanded = !_micExpanded),
        );
      case CosmicPanelTab.network:
        return CosmicNetworkTab(colors: c, zh: zh);
      case CosmicPanelTab.bluetooth:
        return CosmicBluetoothTab(colors: c, zh: zh);
      case CosmicPanelTab.power:
        return CosmicPowerTab(services: widget.services, colors: c, zh: zh);
    }
  }
}

class _QuickTab extends ConsumerWidget {
  const _QuickTab({
    required this.services,
    required this.output,
    required this.colors,
    required this.zh,
    required this.onOpenTab,
  });

  final ShellServices services;
  final DisplayOutput? output;
  final CosmicColors colors;
  final bool zh;
  final ValueChanged<CosmicPanelTab> onOpenTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = colors;
    final volume = ref.watch(services.volume);
    final muted = ref.watch(services.muted);
    final mic = ref.watch(microphonesProvider);
    final brightness = watchEffectiveDisplayBrightness(ref, output);
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );
    final caffeine = ref.watch(caffeineProvider);
    final airplane = ref.watch(airplaneModeProvider);
    final isDark = c.isDark;
    final devices = ref.watch(audioDevicesProvider).devices;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SliderRow(
          colors: c,
          icon: muted || volume <= 0.001
              ? KitIcons.speakerSlashFill
              : KitIcons.volumeUp,
          value: muted ? 0.0 : volume,
          percent: cosmicPercent(muted ? 0.0 : volume),
          onIconTap: () => services.setMuted(!muted),
          onChanged: services.setVolume,
          onCommit: services.commitVolume,
        ),
        const SizedBox(height: CosmicMetrics.spaceS),
        _SliderRow(
          colors: c,
          icon: (mic?.muted ?? false)
              ? KitIcons.speakerSlashFill
              : KitIcons.speaker1Fill,
          value: (mic?.level ?? 0.0).clamp(0.0, 1.0),
          percent: cosmicPercent(mic?.level ?? 0.0),
          enabled: mic != null,
          onIconTap: mic == null
              ? null
              : () => ref
                    .read(microphonesProvider.notifier)
                    .setMuted(!(mic.muted)),
          onChanged: (v) {
            final ctrl = ref.read(microphonesProvider.notifier);
            if ((mic?.muted ?? false) && v > 0.001) ctrl.setMuted(false);
            ctrl.setLevel(v);
          },
          onCommit: (v) => ref.read(microphonesProvider.notifier).setLevel(v),
        ),
        const SizedBox(height: CosmicMetrics.spaceS),
        _SliderRow(
          colors: c,
          icon: KitIcons.sunMaxFill,
          value: brightness.level ?? 0.0,
          percent: brightness.level == null
              ? '--'
              : cosmicPercent(brightness.level),
          enabled: brightness.level != null,
          onChanged: brightness.setLevel,
          onCommit: brightness.commitLevel,
        ),
        const SizedBox(height: CosmicMetrics.spaceM),
        CosmicDivider(colors: c),
        const SizedBox(height: CosmicMetrics.spaceM),
        ListenableBuilder(
          listenable: Listenable.merge(<Listenable>[
            cosmicTilingEnabled,
            NightLight.enabled,
          ]),
          builder: (context, _) => _ToggleGrid(
            colors: c,
            tiles: <_QuickToggle>[
              _QuickToggle(
                icon: KitIcons.grid,
                label: zh ? '平铺窗口' : 'Tiling',
                active: cosmicTilingEnabled.value,
                onTap: () =>
                    cosmicTilingEnabled.value = !cosmicTilingEnabled.value,
              ),
              _QuickToggle(
                icon: KitIcons.moon,
                label: zh ? '夜览' : 'Night Light',
                active: NightLight.enabled.value,
                onTap: () => unawaited(NightLight.toggle()),
              ),
              _QuickToggle(
                icon: isDark ? KitIcons.moonFill : KitIcons.sunMaxFill,
                label: zh ? '深色模式' : 'Dark Mode',
                active: isDark,
                onTap: () => cosmicDispatch('theme.toggle'),
              ),
              _QuickToggle(
                icon: KitIcons.bell,
                label: zh ? '勿扰' : 'Do Not Disturb',
                active: dnd,
                onTap: () => ref
                    .read(desktopNotificationsProvider.notifier)
                    .toggleDoNotDisturb(),
              ),
              _QuickToggle(
                icon: KitIcons.boltFill,
                label: zh ? '保持唤醒' : 'Caffeine',
                active: caffeine.active,
                onTap: () =>
                    unawaited(ref.read(caffeineProvider.notifier).toggle()),
              ),
              _QuickToggle(
                icon: KitIcons.airplane,
                label: zh ? '飞行模式' : 'Airplane Mode',
                active: airplane.enabled,
                onTap: airplane.busy
                    ? null
                    : () => unawaited(
                        ref.read(airplaneModeProvider.notifier).toggle(),
                      ),
              ),
            ],
          ),
        ),
        const SizedBox(height: CosmicMetrics.spaceM),
        CosmicDivider(colors: c),
        CosmicSectionLabel(
          text: zh ? '音频输出' : 'Audio Output',
          colors: c,
          trailing: _MoreLink(
            label: zh ? '全部' : 'All',
            colors: c,
            onTap: () => onOpenTab(CosmicPanelTab.audio),
          ),
        ),
        for (final dev in devices.where((d) => d.available || d.active).take(3))
          CosmicListRow(
            colors: c,
            title: dev.description.isNotEmpty ? dev.description : dev.name,
            subtitle: dev.active ? (zh ? '当前输出' : 'Active output') : '',
            active: dev.active,
            leading: cosmicRowGlyph(KitIcons.speaker3Fill, c, active: dev.active),
            onTap: dev.active
                ? null
                : () => ref.read(audioDevicesProvider.notifier).select(dev.name),
          ),
        const SizedBox(height: CosmicMetrics.spaceM),
        CosmicDivider(colors: c),
        CosmicSectionLabel(text: zh ? '网络' : 'Networks', colors: c),
        _QuickNetworkPreview(colors: c, zh: zh, onOpen: () => onOpenTab(CosmicPanelTab.network)),
        const SizedBox(height: CosmicMetrics.spaceM),
        CosmicDivider(colors: c),
        CosmicSectionLabel(
          text: zh ? '蓝牙' : 'Bluetooth',
          colors: c,
          trailing: _MoreLink(
            label: zh ? '全部' : 'All',
            colors: c,
            onTap: () => onOpenTab(CosmicPanelTab.bluetooth),
          ),
        ),
        _QuickBluetoothPreview(
          colors: c,
          zh: zh,
          onOpen: () => onOpenTab(CosmicPanelTab.bluetooth),
        ),
        const SizedBox(height: CosmicMetrics.spaceM),
        CosmicDivider(colors: c),
        CosmicSectionLabel(
          text: zh ? '会话' : 'Session',
          colors: c,
          trailing: _MoreLink(
            label: zh ? '电源' : 'Power',
            colors: c,
            onTap: () => onOpenTab(CosmicPanelTab.power),
          ),
        ),
        CosmicSessionRow(colors: c, zh: zh),
        const SizedBox(height: CosmicMetrics.spaceS),
        CosmicListRow(
          colors: c,
          title: zh ? '桌面设置' : 'Desktop Settings',
          leading: cosmicRowGlyph(KitIcons.gear, c),
          trailing: BarGlyph(
            KitIcons.chevronRight,
            size: 12,
            color: c.textFaint,
          ),
          onTap: () {
            cosmicDispatch('surface.close');
            cosmicDispatch(
              'panel.settings',
              params: const <String, Object?>{'page': 'appearance'},
            );
          },
        ),
      ],
    );
  }
}

class _MoreLink extends StatelessWidget {
  const _MoreLink({
    required this.label,
    required this.colors,
    required this.onTap,
  });

  final String label;
  final CosmicColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Text(
        label,
        style: TextStyle(
          fontSize: CosmicMetrics.fontCaption,
          fontWeight: FontWeight.w600,
          color: colors.accent,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}

class _QuickNetworkPreview extends ConsumerWidget {
  const _QuickNetworkPreview({
    required this.colors,
    required this.zh,
    required this.onOpen,
  });

  final CosmicColors colors;
  final bool zh;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = colors;
    final state = ref.watch(networkConnectivityProvider);
    final ctrl = ref.read(networkConnectivityProvider.notifier);
    final connected = state.snapshot.connectedNetwork;
    final enabled = state.snapshot.wirelessEnabled;
    if (!enabled) {
      return CosmicListRow(
        colors: c,
        title: zh ? 'Wi-Fi 已关闭' : 'Wi-Fi is turned off',
        leading: cosmicRowGlyph(KitIcons.wifiSlash, c),
        trailing: _MoreLink(label: zh ? '开启' : 'Open', colors: c, onTap: onOpen),
      );
    }
    final networks = state.snapshot.networks
        .where((n) => n.ssid.isNotEmpty && n.available && !n.connected)
        .toList()
      ..sort((a, b) => b.strength.compareTo(a.strength));
    final rows = <Widget>[
      if (connected != null)
        CosmicListRow(
          colors: c,
          title: connected.ssid,
          subtitle: zh
              ? '已连接 (${connected.strength}%)'
              : 'Connected (${connected.strength}%)',
          active: true,
          leading: WifiGlyph(
            size: CosmicMetrics.iconSize,
            strength: wifiSignalArcs(connected.strength),
            color: c.accent,
          ),
          onTap: () => ctrl.disconnect(connected),
        )
      else
        CosmicListRow(
          colors: c,
          title: zh ? '未连接网络' : 'Not connected',
          subtitle: state.scanning
              ? (zh ? '扫描中...' : 'Scanning...')
              : (zh
                    ? '可用网络 ${networks.length} 个'
                    : '${networks.length} networks nearby'),
          leading: cosmicRowGlyph(KitIcons.wifi, c),
          onTap: onOpen,
        ),
      for (final net in networks.take(2))
        CosmicListRow(
          colors: c,
          title: net.ssid,
          subtitle: '${net.strength}%',
          leading: WifiGlyph(
            size: CosmicMetrics.iconSize,
            strength: wifiSignalArcs(net.strength),
            color: c.textMuted,
          ),
          onTap: () => ctrl.connect(net),
        ),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

class _QuickBluetoothPreview extends ConsumerWidget {
  const _QuickBluetoothPreview({
    required this.colors,
    required this.zh,
    required this.onOpen,
  });

  final CosmicColors colors;
  final bool zh;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = colors;
    final state = ref.watch(bluetoothProvider);
    final powered = state.available && state.powered;
    if (!powered) {
      return CosmicListRow(
        colors: c,
        title: zh ? '蓝牙已关闭' : 'Bluetooth is turned off',
        leading: cosmicRowGlyph(KitIcons.bluetooth, c),
        trailing: _MoreLink(label: zh ? '开启' : 'Open', colors: c, onTap: onOpen),
      );
    }
    final devices = state.devices
        .where((d) => d.name.isNotEmpty && !d.blocked)
        .toList()
      ..sort((a, b) {
        if (a.connected != b.connected) return a.connected ? -1 : 1;
        if (a.paired != b.paired) return a.paired ? -1 : 1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    if (devices.isEmpty) {
      return CosmicListRow(
        colors: c,
        title: zh ? '未发现蓝牙设备' : 'No Bluetooth devices',
        leading: cosmicRowGlyph(KitIcons.bluetooth, c),
        trailing: _MoreLink(label: zh ? '扫描' : 'Scan', colors: c, onTap: onOpen),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final dev in devices.take(2))
          CosmicListRow(
            colors: c,
            title: dev.name,
            subtitle: dev.connected
                ? (zh ? '已连接' : 'Connected')
                : (dev.paired
                      ? (zh ? '已配对' : 'Paired')
                      : (zh ? '可连接' : 'Available')),
            active: dev.connected,
            leading: cosmicRowGlyph(KitIcons.bluetooth, c, active: dev.connected),
            onTap: onOpen,
          ),
      ],
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.colors,
    required this.icon,
    required this.value,
    required this.percent,
    this.onChanged,
    this.onCommit,
    this.onIconTap,
    this.enabled = true,
  });

  final CosmicColors colors;
  final IconData icon;
  final double value;
  final String percent;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onCommit;
  final VoidCallback? onIconTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    return CosmicSlider(
      value: value,
      colors: c,
      enabled: enabled,
      onChanged: onChanged,
      onCommit: onCommit,
      leading: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onIconTap,
        child: SizedBox(
          width: 24,
          height: 24,
          child: Center(
            child: BarGlyph(icon, size: CosmicMetrics.appletIconSize, color: c.text),
          ),
        ),
      ),
      trailing: SizedBox(
        width: 38,
        child: Text(
          percent,
          textAlign: TextAlign.right,
          style: TextStyle(
            fontSize: CosmicMetrics.fontSize,
            fontWeight: FontWeight.w600,
            color: c.textMuted,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }
}

class _QuickToggle {
  const _QuickToggle({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback? onTap;
}

class _ToggleGrid extends StatelessWidget {
  const _ToggleGrid({required this.colors, required this.tiles});

  final CosmicColors colors;
  final List<_QuickToggle> tiles;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = CosmicMetrics.spaceS;
        final cell = (constraints.maxWidth - gap) / 2;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: <Widget>[
            for (final tile in tiles)
              SizedBox(
                width: cell,
                child: _ToggleTile(colors: colors, tile: tile),
              ),
          ],
        );
      },
    );
  }
}

class _ToggleTile extends StatefulWidget {
  const _ToggleTile({required this.colors, required this.tile});

  final CosmicColors colors;
  final _QuickToggle tile;

  @override
  State<_ToggleTile> createState() => _ToggleTileState();
}

class _ToggleTileState extends State<_ToggleTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final tile = widget.tile;
    final bg = tile.active
        ? c.selected
        : (_hovered ? c.hover : c.panel);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: tile.onTap,
        child: AnimatedContainer(
          duration: CosmicMetrics.fast,
          curve: CosmicMetrics.easeOut,
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: CosmicMetrics.spaceM),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(CosmicMetrics.rowRadius),
            border: Border.all(
              color: tile.active ? c.accent.withValues(alpha: 0.5) : c.hairline,
            ),
          ),
          child: Row(
            children: <Widget>[
              BarGlyph(
                tile.icon,
                size: CosmicMetrics.iconSize,
                color: tile.active ? c.accent : c.textMuted,
              ),
              const SizedBox(width: CosmicMetrics.spaceS),
              Expanded(
                child: Text(
                  tile.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: CosmicMetrics.fontSize,
                    fontWeight: FontWeight.w600,
                    color: tile.active ? c.accent : c.text,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AudioTab extends ConsumerWidget {
  const _AudioTab({
    required this.services,
    required this.colors,
    required this.zh,
    required this.outputExpanded,
    required this.micExpanded,
    required this.onToggleOutput,
    required this.onToggleMic,
  });

  final ShellServices services;
  final CosmicColors colors;
  final bool zh;
  final bool outputExpanded;
  final bool micExpanded;
  final VoidCallback onToggleOutput;
  final VoidCallback onToggleMic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = colors;
    final devices = ref.watch(audioDevicesProvider).devices;
    final mic = ref.watch(microphonesProvider);
    final active = ref.watch(audioDevicesProvider).activeDevice;
    final volume = ref.watch(services.volume);
    final muted = ref.watch(services.muted);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SliderRow(
          colors: c,
          icon: muted || volume <= 0.001
              ? KitIcons.speakerSlashFill
              : KitIcons.volumeUp,
          value: muted ? 0.0 : volume,
          percent: cosmicPercent(muted ? 0.0 : volume),
          onIconTap: () => services.setMuted(!muted),
          onChanged: services.setVolume,
          onCommit: services.commitVolume,
        ),
        const SizedBox(height: CosmicMetrics.spaceS),
        _SliderRow(
          colors: c,
          icon: (mic?.muted ?? false)
              ? KitIcons.speakerSlashFill
              : KitIcons.speaker1Fill,
          value: (mic?.level ?? 0.0).clamp(0.0, 1.0),
          percent: cosmicPercent(mic?.level ?? 0.0),
          enabled: mic != null,
          onIconTap: mic == null
              ? null
              : () => ref
                    .read(microphonesProvider.notifier)
                    .setMuted(!mic.muted),
          onChanged: (v) {
            final ctrl = ref.read(microphonesProvider.notifier);
            if ((mic?.muted ?? false) && v > 0.001) ctrl.setMuted(false);
            ctrl.setLevel(v);
          },
          onCommit: (v) => ref.read(microphonesProvider.notifier).setLevel(v),
        ),
        const SizedBox(height: CosmicMetrics.spaceM),
        CosmicDivider(colors: c),
        _RevealerHead(
          colors: c,
          title: zh ? '输出' : 'Output',
          value: active == null
              ? (zh ? '未选择设备' : 'No device')
              : (active.description.isNotEmpty ? active.description : active.name),
          expanded: outputExpanded,
          onTap: onToggleOutput,
        ),
        if (outputExpanded)
          for (final dev in devices.where((d) => d.available || d.active))
            CosmicListRow(
              colors: c,
              title: dev.description.isNotEmpty ? dev.description : dev.name,
              active: dev.active,
              leading: cosmicRowGlyph(KitIcons.speaker3Fill, c, active: dev.active),
              onTap: dev.active
                  ? null
                  : () =>
                        ref.read(audioDevicesProvider.notifier).select(dev.name),
            ),
        _RevealerHead(
          colors: c,
          title: zh ? '输入' : 'Input',
          value: _activeInputLabel(mic, zh),
          expanded: micExpanded,
          onTap: onToggleMic,
        ),
        if (micExpanded)
          for (final dev in (mic?.devices ?? const []).where(
            (d) => d.available || d.active,
          ))
            CosmicListRow(
              colors: c,
              title: dev.description.isNotEmpty ? dev.description : dev.name,
              active: dev.active,
              leading: cosmicRowGlyph(KitIcons.speaker1Fill, c, active: dev.active),
              onTap: dev.active
                  ? null
                  : () => ref.read(microphonesProvider.notifier).select(dev),
            ),
      ],
    );
  }
}

/// Label for the active microphone device, or a localized fallback.
String _activeInputLabel(AudioInputState? mic, bool zh) {
  for (final device in mic?.devices ?? const <AudioDevice>[]) {
    if (device.active) {
      return device.description.isNotEmpty ? device.description : device.name;
    }
  }
  return zh ? '未选择设备' : 'No device';
}

class _RevealerHead extends StatelessWidget {
  const _RevealerHead({
    required this.colors,
    required this.title,
    required this.value,
    required this.expanded,
    required this.onTap,
  });

  final CosmicColors colors;
  final String title;
  final String value;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: CosmicMetrics.spaceM,
          vertical: CosmicMetrics.spaceS,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: CosmicMetrics.fontSize,
                      fontWeight: FontWeight.w600,
                      color: c.text,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: CosmicMetrics.fontCaption,
                      color: c.textMuted,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
            ),
            BarGlyph(
              expanded ? KitIcons.chevronUp : KitIcons.chevronDown,
              size: CosmicMetrics.iconSize,
              color: c.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}
