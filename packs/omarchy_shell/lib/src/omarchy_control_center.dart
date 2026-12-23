import 'dart:async';

import 'package:denial_design/kit_icons.dart' show KitGlyph, KitIcons;
import 'package:denial_design/kit_style.dart'
    show kitSystemIsDark, setKitSystemDarkMode;
import 'package:denial_flutter_sdk/models.dart' show DisplayOutput;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/settings.dart' show shellSettingsProvider;
import 'package:denial_flutter_sdk/system_services.dart' show WifiNetwork;
import 'package:denial_flutter_sdk/theme.dart' show ShellThemeBuildContext;
import 'package:denial_flutter_sdk/state.dart'
    show
        BluetoothState,
        NetworkConnectivityState,
        audioDevicesProvider,
        bluetoothProvider,
        desktopNotificationsProvider,
        networkConnectivityProvider,
        screenRecordingProvider;
import 'package:denial_services/caffeine.dart' show caffeineProvider;
import 'package:denial_services/night_light.dart' show NightLight;
import 'package:denial_services/screen_tools.dart' show ScreenTools;
import 'package:denial_services/shell_pack_helpers.dart'
    show watchEffectiveDisplayBrightness;
import 'package:denial_services/system_telemetry.dart'
    show SystemTelemetryState, systemTelemetryProvider;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'omarchy_common.dart';
import 'omarchy_theme.dart';

/// 1:1 Omarchy Control Centre: a square opaque popup card with a 2px accent
/// border, the `OMARCHY // <THEME>` header, four square quick actions, the
/// ten-theme strip, the `[x]` toggle grid with inline Wi-Fi / Bluetooth /
/// audio selectors, hairline volume and brightness rails, and a telemetry
/// footer.
class OmarchyControlCenterPanel extends ConsumerStatefulWidget {
  const OmarchyControlCenterPanel({
    required this.services,
    this.output,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final DisplayOutput? output;
  final Map<String, Object?> options;

  @override
  ConsumerState<OmarchyControlCenterPanel> createState() =>
      _OmarchyControlCenterPanelState();
}

class _OmarchyControlCenterPanelState
    extends ConsumerState<OmarchyControlCenterPanel> {
  String? _expanded;

  @override
  void initState() {
    super.initState();
    NightLight.ensureHydrated();
  }

  void _toggleExpanded(String id) {
    setState(() => _expanded = _expanded == id ? null : id);
  }

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    final zh = omarchyChinese(context);
    final entry = OmarchyThemes.effectiveEntry;
    final settings = ref.watch(shellSettingsProvider);
    final dark = kitSystemIsDark(settings);
    final wifi = ref.watch(networkConnectivityProvider);
    final bt = ref.watch(bluetoothProvider);
    final dnd = ref.watch(desktopNotificationsProvider).doNotDisturb;
    final caffeine = ref.watch(caffeineProvider).active;
    final volume = ref.watch(widget.services.volume);
    final muted = ref.watch(widget.services.muted);
    final brightness = watchEffectiveDisplayBrightness(ref, widget.output);
    final telemetry = ref.watch(systemTelemetryProvider);
    return OmarchyPanel(
      color: c.background,
      borderColor: c.accent.withValues(alpha: 0.85),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(OmarchyMetrics.spaceXxl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _Header(themeLabel: entry.label),
            const SizedBox(height: OmarchyMetrics.spaceLg),
            _QuickActions(
              zh: zh,
              powerExpanded: _expanded == 'power',
              onScreenshot: () {
                omarchyCloseSlot('primaryPanel');
                unawaited(ScreenTools.captureRegion());
              },
              onSettings: () {
                omarchyCloseSlot('primaryPanel');
                omarchyDispatch(
                  'panel.settings',
                  params: const <String, Object?>{'page': 'appearance'},
                );
              },
              onLock: () {
                omarchyCloseSlot('primaryPanel');
                omarchyDispatch('power.lock');
              },
              onPower: () => _toggleExpanded('power'),
            ),
            if (_expanded == 'power') ...<Widget>[
              const SizedBox(height: OmarchyMetrics.spaceMd),
              _PowerInlineMenu(zh: zh),
            ],
            const SizedBox(height: OmarchyMetrics.spaceXxl),
            OmarchySectionLabel(text: zh ? '主题' : 'Theme'),
            _ThemeStrip(activeId: entry.id),
            const SizedBox(height: OmarchyMetrics.spaceXxl),
            ValueListenableBuilder<bool>(
              valueListenable: NightLight.enabled,
              builder: (context, nightLight, _) {
                return _ToggleGrid(
                  zh: zh,
                  wifiOn: wifi.snapshot.wirelessEnabled,
                  bluetoothOn: bt.powered,
                  nightLightOn: nightLight,
                  dndOn: dnd,
                  caffeineOn: caffeine,
                  darkModeOn: dark,
                  expanded: _expanded,
                  onWifi: () => unawaited(
                    ref.read(networkConnectivityProvider.notifier).toggleWireless(),
                  ),
                  onBluetooth: () => unawaited(
                    ref.read(bluetoothProvider.notifier).togglePower(),
                  ),
                  onNightLight: () => unawaited(NightLight.toggle()),
                  onDnd: () => ref
                      .read(desktopNotificationsProvider.notifier)
                      .toggleDoNotDisturb(),
                  onCaffeine: () => unawaited(
                    ref.read(caffeineProvider.notifier).toggle(),
                  ),
                  onDarkMode: () => setKitSystemDarkMode(ref, !dark),
                  onExpandWifi: () => _toggleExpanded('wifi'),
                  onExpandBluetooth: () => _toggleExpanded('bt'),
                );
              },
            ),
            const SizedBox(height: OmarchyMetrics.spaceSm),
            AnimatedSize(
              duration: OmarchyMetrics.normal,
              curve: OmarchyMetrics.easeOut,
              alignment: Alignment.topCenter,
              child: switch (_expanded) {
                'wifi' => _WifiSelector(
                    state: wifi,
                    zh: zh,
                  ),
                'bt' => _BluetoothSelector(state: bt, zh: zh),
                _ => const SizedBox(width: double.infinity, height: 0),
              },
            ),
            const SizedBox(height: OmarchyMetrics.spaceXxl),
            OmarchySectionLabel(text: zh ? '输出' : 'Output'),
            OmarchySlider(
              icon: muted ? KitIcons.volumeMute : KitIcons.volumeUp,
              label: zh ? '音量' : 'Volume',
              value: volume,
              active: !muted,
              onChanged: (v) {
                widget.services
                  ..beginVolumeInteraction()
                  ..setVolume(v);
              },
              onCommit: widget.services.commitVolume,
              onWheel: (dy) {
                final next = (volume + dy).clamp(0.0, 1.0);
                widget.services
                  ..beginVolumeInteraction()
                  ..setVolume(next)
                  ..commitVolume(next);
              },
            ),
            const SizedBox(height: OmarchyMetrics.spaceSm),
            OmarchySlider(
              icon: KitIcons.sunMaxFill,
              label: zh ? '亮度' : 'Brightness',
              value: brightness.level ?? 0,
              onChanged: brightness.setLevel,
              onCommit: brightness.commitLevel,
            ),
            const SizedBox(height: OmarchyMetrics.spaceSm),
            OmarchyToggleRow(
              icon: KitIcons.headphones,
              label: zh ? '音频输出' : 'Audio Output',
              active: _expanded == 'audio',
              expanded: _expanded == 'audio',
              onTap: () => _toggleExpanded('audio'),
              onExpand: () => _toggleExpanded('audio'),
            ),
            AnimatedSize(
              duration: OmarchyMetrics.normal,
              curve: OmarchyMetrics.easeOut,
              alignment: Alignment.topCenter,
              child: _expanded == 'audio'
                  ? Padding(
                      padding: const EdgeInsets.only(top: OmarchyMetrics.spaceSm),
                      child: _AudioSelector(zh: zh),
                    )
                  : const SizedBox(width: double.infinity, height: 0),
            ),
            const SizedBox(height: OmarchyMetrics.spaceXxl),
            OmarchySectionLabel(text: zh ? '遥测' : 'Telemetry'),
            _TelemetryStrip(state: telemetry),
            const SizedBox(height: OmarchyMetrics.spaceSm),
            _ActiveIndicators(
              zh: zh,
              recording: ref.watch(
                screenRecordingProvider.select((s) => s.recording),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.themeLabel});

  final String themeLabel;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    final zh = omarchyChinese(context);
    return Container(
      height: OmarchyMetrics.controlHeight,
      padding: const EdgeInsets.symmetric(horizontal: OmarchyMetrics.spaceLg),
      decoration: BoxDecoration(
        color: c.panel,
        border: Border.all(color: c.borderNormal, width: 1),
      ),
      child: Row(
        children: <Widget>[
          Text(
            'OMARCHY',
            style: c.textStyle(
              size: OmarchyMetrics.fontBody,
              weight: FontWeight.w700,
              color: c.text,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(width: OmarchyMetrics.spaceMd),
          Text(
            '//',
            style: c.textStyle(
              size: OmarchyMetrics.fontBody,
              weight: FontWeight.w700,
              color: c.accent,
            ),
          ),
          const SizedBox(width: OmarchyMetrics.spaceMd),
          Expanded(
            child: Text(
              themeLabel.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: c.textStyle(
                size: OmarchyMetrics.fontSmall,
                weight: FontWeight.w700,
                color: c.accent,
                letterSpacing: 0.8,
              ),
            ),
          ),
          OmarchyButton(
            padding: const EdgeInsets.symmetric(
              horizontal: OmarchyMetrics.spaceSm,
              vertical: OmarchyMetrics.spaceXxs,
            ),
            semanticLabel: zh ? '关闭' : 'Close',
            onTap: () => omarchyCloseSlot('primaryPanel'),
            child: KitGlyph(KitIcons.xmark, size: 11, color: c.subtext),
          ),
        ],
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({
    required this.zh,
    required this.powerExpanded,
    required this.onScreenshot,
    required this.onSettings,
    required this.onLock,
    required this.onPower,
  });

  final bool zh;
  final bool powerExpanded;
  final VoidCallback onScreenshot;
  final VoidCallback onSettings;
  final VoidCallback onLock;
  final VoidCallback onPower;

  @override
  Widget build(BuildContext context) {
    final actions =
        <({IconData icon, String label, bool selected, VoidCallback onTap})>[
          (
            icon: KitIcons.camera,
            label: zh ? '截图' : 'Capture',
            selected: false,
            onTap: onScreenshot,
          ),
          (
            icon: KitIcons.gear,
            label: zh ? '设置' : 'Settings',
            selected: false,
            onTap: onSettings,
          ),
          (
            icon: KitIcons.lock,
            label: zh ? '锁定' : 'Lock',
            selected: false,
            onTap: onLock,
          ),
          (
            icon: KitIcons.power,
            label: zh ? '电源' : 'Power',
            selected: powerExpanded,
            onTap: onPower,
          ),
        ];
    return Row(
      children: <Widget>[
        for (var i = 0; i < actions.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: OmarchyMetrics.spaceMd),
          Expanded(
            child: _QuickAction(
              icon: actions[i].icon,
              label: actions[i].label,
              selected: actions[i].selected,
              onTap: actions[i].onTap,
            ),
          ),
        ],
      ],
    );
  }
}

class _PowerInlineMenu extends StatelessWidget {
  const _PowerInlineMenu({required this.zh});

  final bool zh;

  void _trigger(String actionId) {
    omarchyCloseSlot('primaryPanel');
    omarchyDispatch(actionId);
  }

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    final entries =
        <({IconData icon, String label, String actionId, bool danger})>[
          (
            icon: KitIcons.lock,
            label: zh ? '锁定' : 'LOCK',
            actionId: 'power.lock',
            danger: false,
          ),
          (
            icon: KitIcons.moon,
            label: zh ? '挂起' : 'SLEEP',
            actionId: 'power.suspend',
            danger: false,
          ),
          (
            icon: KitIcons.arrowClockwise,
            label: zh ? '重启' : 'REBOOT',
            actionId: 'power.reboot',
            danger: false,
          ),
          (
            icon: KitIcons.power,
            label: zh ? '关机' : 'POWEROFF',
            actionId: 'power.poweroff',
            danger: true,
          ),
        ];
    return Container(
      padding: const EdgeInsets.all(OmarchyMetrics.spaceMd),
      decoration: BoxDecoration(
        color: c.panel,
        border: Border.all(color: c.accent.withValues(alpha: 0.6), width: 1),
      ),
      child: Row(
        children: <Widget>[
          for (var i = 0; i < entries.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: OmarchyMetrics.spaceSm),
            Expanded(
              child: OmarchyButton(
                padding: const EdgeInsets.symmetric(
                  horizontal: OmarchyMetrics.spaceSm,
                  vertical: OmarchyMetrics.spaceMd,
                ),
                semanticLabel: entries[i].label,
                onTap: () => _trigger(entries[i].actionId),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    KitGlyph(
                      entries[i].icon,
                      size: 13,
                      color: entries[i].danger ? c.red : c.text,
                    ),
                    const SizedBox(height: OmarchyMetrics.spaceXxs),
                    Text(
                      entries[i].label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: c.textStyle(
                        size: OmarchyMetrics.fontCaption,
                        weight: FontWeight.w700,
                        color: entries[i].danger ? c.red : c.subtext,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    return Semantics(
      button: true,
      label: label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          OmarchyButton(
            active: selected,
            padding: const EdgeInsets.symmetric(
              horizontal: OmarchyMetrics.spaceXl,
              vertical: OmarchyMetrics.spaceXl,
            ),
            onTap: onTap,
            child: Icon(
              icon,
              size: 18,
              color: selected ? c.accent : c.text,
              semanticLabel: label,
            ),
          ),
          const SizedBox(height: OmarchyMetrics.spaceXs),
          Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: c.textStyle(
              size: OmarchyMetrics.fontCaption,
              weight: FontWeight.w700,
              color: c.faint,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }
}

/// The ten-theme strip: each chip shows the theme's own background, accent
/// bar, and label; one click selects it live.
class _ThemeStrip extends StatelessWidget {
  const _ThemeStrip({required this.activeId});

  final String activeId;

  @override
  Widget build(BuildContext context) {
    final shellDark = context.shellTheme.brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, box) {
        const gap = OmarchyMetrics.spaceSm;
        final width = ((box.maxWidth - gap) / 2).clamp(110.0, 220.0);
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: <Widget>[
            for (final theme in OmarchyThemes.all)
              _ThemeChip(
                theme: theme,
                width: width,
                active: theme.id == activeId,
                shellDark: shellDark,
              ),
          ],
        );
      },
    );
  }
}

class _ThemeChip extends StatelessWidget {
  const _ThemeChip({
    required this.theme,
    required this.width,
    required this.active,
    required this.shellDark,
  });

  final OmarchyThemeEntry theme;
  final double width;
  final bool active;
  final bool shellDark;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    final tones = theme.mode == OmarchyThemeMode.light
        ? theme.light
        : theme.tones(dark: shellDark);
    final bg = Color(0xff000000 | tones.background);
    final accent = Color(0xff000000 | tones.accent);
    final ink = Color(0xff000000 | tones.text);
    return Semantics(
      button: true,
      selected: active,
      label: theme.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => OmarchyThemes.select(theme.id),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: AnimatedContainer(
            duration: OmarchyMetrics.fast,
            curve: OmarchyMetrics.easeOut,
            width: width,
            height: 30,
            padding: const EdgeInsets.symmetric(
              horizontal: OmarchyMetrics.spaceXs,
            ),
            decoration: BoxDecoration(
              color: bg,
              border: Border.all(
                color: active ? accent : ink.withValues(alpha: 0.45),
                width: active ? 2 : 1,
              ),
            ),
            child: Row(
              children: <Widget>[
                Container(width: 3, height: 16, color: accent),
                const SizedBox(width: OmarchyMetrics.spaceSm),
                Expanded(
                  child: Text(
                    theme.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: c.fontFamily,
                      package: c.fontPackage,
                      fontWeight: FontWeight.w700,
                      fontSize: 9.5,
                      height: 1.1,
                      letterSpacing: 0.3,
                      color: ink,
                      decoration: TextDecoration.none,
                    ),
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

class _ToggleGrid extends StatelessWidget {
  const _ToggleGrid({
    required this.zh,
    required this.wifiOn,
    required this.bluetoothOn,
    required this.nightLightOn,
    required this.dndOn,
    required this.caffeineOn,
    required this.darkModeOn,
    required this.expanded,
    required this.onWifi,
    required this.onBluetooth,
    required this.onNightLight,
    required this.onDnd,
    required this.onCaffeine,
    required this.onDarkMode,
    required this.onExpandWifi,
    required this.onExpandBluetooth,
  });

  final bool zh;
  final bool wifiOn;
  final bool bluetoothOn;
  final bool nightLightOn;
  final bool dndOn;
  final bool caffeineOn;
  final bool darkModeOn;
  final String? expanded;
  final VoidCallback onWifi;
  final VoidCallback onBluetooth;
  final VoidCallback onNightLight;
  final VoidCallback onDnd;
  final VoidCallback onCaffeine;
  final VoidCallback onDarkMode;
  final VoidCallback onExpandWifi;
  final VoidCallback onExpandBluetooth;

  @override
  Widget build(BuildContext context) {
    const gap = OmarchyMetrics.spaceMd;
    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: OmarchyToggleRow(
                icon: KitIcons.wifi,
                label: zh ? '无线网络' : 'Wi-Fi',
                active: wifiOn,
                expanded: expanded == 'wifi',
                onTap: onWifi,
                onExpand: onExpandWifi,
              ),
            ),
            const SizedBox(width: gap),
            Expanded(
              child: OmarchyToggleRow(
                icon: KitIcons.bluetooth,
                label: zh ? '蓝牙' : 'Bluetooth',
                active: bluetoothOn,
                expanded: expanded == 'bt',
                onTap: onBluetooth,
                onExpand: onExpandBluetooth,
              ),
            ),
          ],
        ),
        const SizedBox(height: gap),
        Row(
          children: <Widget>[
            Expanded(
              child: OmarchyToggleRow(
                icon: KitIcons.moon,
                label: zh ? '夜览' : 'Night Light',
                active: nightLightOn,
                onTap: onNightLight,
              ),
            ),
            const SizedBox(width: gap),
            Expanded(
              child: OmarchyToggleRow(
                icon: KitIcons.bellSlash,
                label: zh ? '勿扰' : 'Do Not Disturb',
                active: dndOn,
                onTap: onDnd,
              ),
            ),
          ],
        ),
        const SizedBox(height: gap),
        Row(
          children: <Widget>[
            Expanded(
              child: OmarchyToggleRow(
                icon: KitIcons.boltFill,
                label: zh ? '保持唤醒' : 'Caffeine',
                active: caffeineOn,
                onTap: onCaffeine,
              ),
            ),
            const SizedBox(width: gap),
            Expanded(
              child: OmarchyToggleRow(
                icon: KitIcons.circleHalf,
                label: zh ? '深色模式' : 'Dark Mode',
                active: darkModeOn,
                onTap: onDarkMode,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _WifiSelector extends ConsumerWidget {
  const _WifiSelector({required this.state, required this.zh});

  final NetworkConnectivityState state;
  final bool zh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = OmarchyColors.of(context);
    final snapshot = state.snapshot;
    final networks = List<WifiNetwork>.of(snapshot.networks)
      ..sort((a, b) {
        if (a.connected != b.connected) return a.connected ? -1 : 1;
        return b.strength.compareTo(a.strength);
      });
    final visible = networks.take(6).toList(growable: false);
    if (visible.isEmpty) {
      return _SelectorHint(
        text: zh ? '未发现无线网络' : 'No wireless networks found',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final network in visible)
          _SelectorRow(
            label: network.ssid,
            trailing: network.connected
                ? (zh ? '已连接' : 'CONNECTED')
                : '${network.strength}%',
            active: network.connected,
            onTap: () {
              final notifier = ref.read(networkConnectivityProvider.notifier);
              if (network.connected) {
                unawaited(notifier.disconnect(network));
              } else {
                unawaited(notifier.connect(network));
              }
            },
            color: c,
          ),
      ],
    );
  }
}

class _BluetoothSelector extends ConsumerWidget {
  const _BluetoothSelector({required this.state, required this.zh});

  final BluetoothState state;
  final bool zh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = OmarchyColors.of(context);
    final devices = state.devices
        .where((d) => d.name.trim().isNotEmpty && !d.blocked)
        .take(6)
        .toList(growable: false);
    if (devices.isEmpty) {
      return _SelectorHint(
        text: state.powered
            ? (zh ? '正在扫描蓝牙设备' : 'Scanning for Bluetooth devices')
            : (zh ? '蓝牙已关闭' : 'Bluetooth is off'),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final device in devices)
          _SelectorRow(
            label: device.name,
            trailing: device.connected
                ? (zh ? '已连接' : 'CONNECTED')
                : device.paired
                ? (zh ? '已配对' : 'PAIRED')
                : '',
            active: device.connected,
            onTap: () => unawaited(
              ref.read(bluetoothProvider.notifier).toggleConnection(device),
            ),
            color: c,
          ),
      ],
    );
  }
}

class _AudioSelector extends ConsumerWidget {
  const _AudioSelector({required this.zh});

  final bool zh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = OmarchyColors.of(context);
    final devices = ref.watch(audioDevicesProvider).devices;
    final outputs = devices.where((d) => d.available || d.active).toList();
    if (outputs.isEmpty) {
      return _SelectorHint(
        text: zh ? '没有可用的音频输出' : 'No audio outputs available',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final device in outputs)
          _SelectorRow(
            label: device.description,
            trailing: device.active ? (zh ? '当前' : 'ACTIVE') : '',
            active: device.active,
            onTap: () => ref.read(audioDevicesProvider.notifier).select(
              device.name,
            ),
            color: c,
          ),
      ],
    );
  }
}

class _SelectorHint extends StatelessWidget {
  const _SelectorHint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: OmarchyMetrics.spaceLg,
        vertical: OmarchyMetrics.spaceMd,
      ),
      decoration: BoxDecoration(
        border: Border.all(color: c.borderHover, width: 1),
      ),
      child: Text(
        text,
        style: c.textStyle(size: OmarchyMetrics.fontSmall, color: c.faint),
      ),
    );
  }
}

class _SelectorRow extends StatelessWidget {
  const _SelectorRow({
    required this.label,
    required this.trailing,
    required this.active,
    required this.onTap,
    required this.color,
  });

  final String label;
  final String trailing;
  final bool active;
  final VoidCallback onTap;
  final OmarchyColors color;

  @override
  Widget build(BuildContext context) {
    final c = color;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          height: 24,
          padding: const EdgeInsets.symmetric(horizontal: OmarchyMetrics.spaceLg),
          color: active ? c.fillSelected : null,
          child: Row(
            children: <Widget>[
              Container(
                width: 2,
                height: 12,
                color: active ? c.accent : c.outline,
              ),
              const SizedBox(width: OmarchyMetrics.spaceMd),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: c.textStyle(
                    size: OmarchyMetrics.fontSmall,
                    weight: active ? FontWeight.w700 : FontWeight.w400,
                    color: active ? c.text : c.subtext,
                  ),
                ),
              ),
              if (trailing.isNotEmpty)
                Text(
                  trailing,
                  style: c.textStyle(
                    size: OmarchyMetrics.fontCaption,
                    weight: FontWeight.w700,
                    color: active ? c.accent : c.faint,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TelemetryStrip extends StatelessWidget {
  const _TelemetryStrip({required this.state});

  final SystemTelemetryState state;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    final cpu = state.cpuUsage;
    final ram = state.memory.ramTotalBytes > 0
        ? state.memory.ramUsageRatio
        : null;
    final temp = state.temperatureC;
    return Row(
      children: <Widget>[
        Expanded(
          child: _Meter(
            label: 'CPU',
            ratio: cpu,
            text: cpu == null ? '--' : '${(cpu * 100).round()}%',
            color: c.accent,
          ),
        ),
        const SizedBox(width: OmarchyMetrics.spaceMd),
        Expanded(
          child: _Meter(
            label: 'RAM',
            ratio: ram,
            text: ram == null
                ? '--'
                : '${omarchyBytes(state.memory.ramUsedBytes)} / '
                      '${omarchyBytes(state.memory.ramTotalBytes)}',
            color: c.accent,
          ),
        ),
        const SizedBox(width: OmarchyMetrics.spaceMd),
        Expanded(
          child: _Meter(
            label: 'TEMP',
            ratio: null,
            text: temp == null ? '--' : '${temp.round()}C',
            color: c.yellow,
          ),
        ),
      ],
    );
  }
}

class _Meter extends StatelessWidget {
  const _Meter({
    required this.label,
    required this.ratio,
    required this.text,
    required this.color,
  });

  final String label;
  final double? ratio;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    final v = (ratio ?? 0).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: OmarchyMetrics.spaceMd,
        vertical: OmarchyMetrics.spaceSm,
      ),
      decoration: BoxDecoration(border: Border.all(color: c.borderHover)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  label,
                  style: c.textStyle(
                    size: OmarchyMetrics.fontCaption,
                    weight: FontWeight.w700,
                    color: c.faint,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              Text(
                text,
                style: c.textStyle(
                  size: OmarchyMetrics.fontSmall,
                  weight: FontWeight.w700,
                  color: c.text,
                ),
              ),
            ],
          ),
          const SizedBox(height: OmarchyMetrics.spaceXs),
          SizedBox(
            height: 3,
            child: Stack(
              children: <Widget>[
                Container(color: c.outline),
                FractionallySizedBox(
                  widthFactor: v,
                  alignment: Alignment.centerLeft,
                  child: Container(color: color),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActiveIndicators extends StatelessWidget {
  const _ActiveIndicators({required this.zh, required this.recording});

  final bool zh;
  final bool recording;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            recording
                ? (zh ? '屏幕录制中' : 'SCREEN RECORDING')
                : (zh ? '系统空闲' : 'IDLE'),
            style: c.textStyle(
              size: OmarchyMetrics.fontCaption,
              weight: FontWeight.w700,
              color: recording ? c.red : c.faint,
              letterSpacing: 0.6,
            ),
          ),
        ),
        Text(
          'DENIAL // OMARCHY',
          style: c.textStyle(
            size: OmarchyMetrics.fontCaption,
            weight: FontWeight.w700,
            color: c.faint,
            letterSpacing: 0.6,
          ),
        ),
      ],
    );
  }
}
