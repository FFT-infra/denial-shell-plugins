import 'dart:async';

import 'package:denial_design/kit_glyphs.dart' show WifiGlyph;
import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show
        SessionPowerAction,
        bluetoothProvider,
        desktopPowerModesProvider,
        networkConnectivityProvider,
        sessionPowerProvider,
        upowerProvider;
import 'package:denial_flutter_sdk/system_services.dart' show PowerProfile;
import 'package:denial_services/signal.dart' show wifiSignalArcs;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'cosmic_common.dart';
import 'cosmic_controls.dart';
import 'cosmic_theme.dart';

/// COSMIC network applet tab (`cosmic-applet-network`): Wi-Fi power switch,
/// rescan chip, and the nearby network list with the connected network first.
class CosmicNetworkTab extends ConsumerWidget {
  const CosmicNetworkTab({required this.colors, required this.zh, super.key});

  final CosmicColors colors;
  final bool zh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = colors;
    final state = ref.watch(networkConnectivityProvider);
    final ctrl = ref.read(networkConnectivityProvider.notifier);
    final enabled = state.snapshot.wirelessEnabled;
    final networks = state.snapshot.networks
        .where((n) => n.ssid.isNotEmpty && (n.connected || n.available))
        .toList()
      ..sort((a, b) {
        if (a.connected != b.connected) return a.connected ? -1 : 1;
        return b.strength.compareTo(a.strength);
      });

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _PowerHead(
          colors: c,
          icon: KitIcons.wifi,
          title: 'Wi-Fi',
          subtitle: enabled
              ? (zh ? '已开启' : 'On')
              : (zh ? '已关闭' : 'Off'),
          value: enabled,
          enabled: !state.radioChanging,
          onChanged: (v) => ctrl.setWirelessEnabled(v),
        ),
        const SizedBox(height: CosmicMetrics.spaceS),
        Row(
          children: <Widget>[
            CosmicActionChip(
              colors: c,
              label: state.scanning
                  ? (zh ? '扫描中...' : 'Scanning...')
                  : (zh ? '重新扫描' : 'Rescan'),
              onTap: state.scanning || !enabled ? null : ctrl.scan,
            ),
            const Spacer(),
            Text(
              zh ? '${networks.length} 个网络' : '${networks.length} networks',
              style: TextStyle(
                fontSize: CosmicMetrics.fontCaption,
                color: c.textFaint,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
        const SizedBox(height: CosmicMetrics.spaceS),
        CosmicDivider(colors: c),
        if (!enabled)
          _EmptyNote(colors: c, text: zh ? 'Wi-Fi 已关闭' : 'Wi-Fi is turned off')
        else if (networks.isEmpty)
          _EmptyNote(
            colors: c,
            text: zh ? '附近未发现网络' : 'No networks found',
          )
        else
          for (final net in networks.take(9))
            CosmicListRow(
              colors: c,
              title: net.ssid,
              subtitle: net.connected
                  ? (zh
                        ? '已连接 (${net.strength}%)'
                        : 'Connected (${net.strength}%)')
                  : '${net.strength}%',
              active: net.connected,
              leading: WifiGlyph(
                size: CosmicMetrics.iconSize,
                strength: wifiSignalArcs(net.strength),
                color: net.connected ? c.accent : c.text,
              ),
              trailing: state.busyNetworks.contains(net.identity)
                  ? BarGlyph(
                      KitIcons.arrowClockwise,
                      size: CosmicMetrics.iconSize,
                      color: c.accent,
                    )
                  : null,
              onTap: () {
                if (net.connected) {
                  ctrl.disconnect(net);
                } else {
                  ctrl.connect(net);
                }
              },
            ),
        if (state.error != null && state.error!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: CosmicMetrics.spaceS),
            child: Text(
              state.error!,
              style: TextStyle(
                fontSize: CosmicMetrics.fontCaption,
                color: c.danger,
                decoration: TextDecoration.none,
              ),
            ),
          ),
      ],
    );
  }
}

/// COSMIC Bluetooth applet tab (`cosmic-applet-bluetooth`): adapter power
/// switch, scan chip, and paired or discovered device rows.
class CosmicBluetoothTab extends ConsumerWidget {
  const CosmicBluetoothTab({required this.colors, required this.zh, super.key});

  final CosmicColors colors;
  final bool zh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = colors;
    final state = ref.watch(bluetoothProvider);
    final ctrl = ref.read(bluetoothProvider.notifier);
    final powered = state.available && state.powered;
    final devices = state.devices
        .where((d) => d.name.isNotEmpty && !d.blocked)
        .toList()
      ..sort((a, b) {
        if (a.connected != b.connected) return a.connected ? -1 : 1;
        if (a.paired != b.paired) return a.paired ? -1 : 1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _PowerHead(
          colors: c,
          icon: KitIcons.bluetooth,
          title: zh ? '蓝牙' : 'Bluetooth',
          subtitle: powered
              ? (state.adapterName.isNotEmpty ? state.adapterName : 'On')
              : (zh ? '已关闭' : 'Off'),
          value: powered,
          enabled: state.available && !state.powerChanging,
          onChanged: (_) => ctrl.togglePower(),
        ),
        const SizedBox(height: CosmicMetrics.spaceS),
        Row(
          children: <Widget>[
            CosmicActionChip(
              colors: c,
              label: state.scanning
                  ? (zh ? '扫描中...' : 'Scanning...')
                  : (zh ? '扫描设备' : 'Scan'),
              onTap: !powered || state.scanning ? null : ctrl.scan,
            ),
            const Spacer(),
            Text(
              zh ? '${devices.length} 台设备' : '${devices.length} devices',
              style: TextStyle(
                fontSize: CosmicMetrics.fontCaption,
                color: c.textFaint,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
        const SizedBox(height: CosmicMetrics.spaceS),
        CosmicDivider(colors: c),
        if (!powered)
          _EmptyNote(
            colors: c,
            text: zh ? '蓝牙已关闭' : 'Bluetooth is turned off',
          )
        else if (devices.isEmpty)
          _EmptyNote(
            colors: c,
            text: zh ? '未发现蓝牙设备' : 'No Bluetooth devices',
          )
        else
          for (final dev in devices.take(9))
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
              trailing: state.busyDevices.contains(dev.objectPath)
                  ? BarGlyph(
                      KitIcons.arrowClockwise,
                      size: CosmicMetrics.iconSize,
                      color: c.accent,
                    )
                  : null,
              onTap: () => ctrl.toggleConnection(dev),
            ),
        if (state.error != null && state.error!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: CosmicMetrics.spaceS),
            child: Text(
              state.error!,
              style: TextStyle(
                fontSize: CosmicMetrics.fontCaption,
                color: c.danger,
                decoration: TextDecoration.none,
              ),
            ),
          ),
      ],
    );
  }
}

/// COSMIC power applet tab (`cosmic-applet-power`): battery summary, the three
/// power profiles, and the session action row.
class CosmicPowerTab extends ConsumerWidget {
  const CosmicPowerTab({
    required this.services,
    required this.colors,
    required this.zh,
    super.key,
  });

  final ShellServices services;
  final CosmicColors colors;
  final bool zh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = colors;
    final battery = ref.watch(services.battery);
    final plugged = ref.watch(
      upowerProvider.select((s) => s.snapshot?.onBattery == false),
    );
    final power = ref.watch(desktopPowerModesProvider);
    final powerCtrl = ref.read(desktopPowerModesProvider.notifier);
    final capacity = battery.capacity;
    final charging = battery.charging || battery.held || plugged;
    final profiles = <({String id, String label})>[
      (id: PowerProfile.powerSave, label: zh ? '节能' : 'Battery'),
      (id: PowerProfile.balanced, label: zh ? '平衡' : 'Balanced'),
      (id: PowerProfile.performance, label: zh ? '性能' : 'Performance'),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            cosmicRowGlyph(
              charging ? KitIcons.batteryFull : KitIcons.battery75,
              c,
              active: charging,
            ),
            const SizedBox(width: CosmicMetrics.spaceM),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    charging
                        ? (zh ? '已接通电源' : 'Plugged in')
                        : (zh ? '使用电池供电' : 'On battery'),
                    style: TextStyle(
                      fontSize: CosmicMetrics.fontSize,
                      fontWeight: FontWeight.w600,
                      color: c.text,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: CosmicMetrics.spaceXS),
                  CosmicMiniBar(
                    colors: c,
                    value: (capacity ?? 0) / 100.0,
                    width: 160,
                    color: capacity != null && capacity <= 15 && !charging
                        ? c.danger
                        : c.accent,
                  ),
                ],
              ),
            ),
            Text(
              capacity == null ? '--' : '$capacity%',
              style: TextStyle(
                fontSize: CosmicMetrics.fontTitle,
                fontWeight: FontWeight.w700,
                color: c.text,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
        const SizedBox(height: CosmicMetrics.spaceM),
        CosmicDivider(colors: c),
        CosmicSectionLabel(
          text: zh ? '电源模式' : 'Power Mode',
          colors: c,
        ),
        if (power.systemAvailable)
          Row(
            children: <Widget>[
              for (var i = 0; i < profiles.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: CosmicMetrics.spaceS),
                Expanded(
                  child: CosmicActionChip(
                    colors: c,
                    label: profiles[i].label,
                    active: power.systemProfile == profiles[i].id,
                    onTap: power.systemChanging
                        ? null
                        : () => unawaited(
                            powerCtrl.selectSystemProfile(profiles[i].id),
                          ),
                  ),
                ),
              ],
            ],
          )
        else
          _EmptyNote(
            colors: c,
            text: zh ? '系统未提供电源性能档位' : 'Power profiles daemon unavailable',
          ),
        const SizedBox(height: CosmicMetrics.spaceM),
        CosmicDivider(colors: c),
        CosmicSectionLabel(text: zh ? '会话' : 'Session', colors: c),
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

/// Lock / Suspend / Restart / Shutdown row shared by the quick and power tabs,
/// backed by logind through [sessionPowerProvider].
class CosmicSessionRow extends ConsumerWidget {
  const CosmicSessionRow({required this.colors, required this.zh, super.key});

  final CosmicColors colors;
  final bool zh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = colors;
    final state = ref.watch(sessionPowerProvider);
    final actions =
        <({SessionPowerAction action, String actionId, IconData icon, String label})>[
          (
            action: SessionPowerAction.lock,
            actionId: 'power.lock',
            icon: KitIcons.lock,
            label: zh ? '锁定' : 'Lock',
          ),
          (
            action: SessionPowerAction.suspend,
            actionId: 'power.suspend',
            icon: KitIcons.moon,
            label: zh ? '挂起' : 'Suspend',
          ),
          (
            action: SessionPowerAction.reboot,
            actionId: 'power.reboot',
            icon: KitIcons.arrowClockwise,
            label: zh ? '重启' : 'Restart',
          ),
          (
            action: SessionPowerAction.powerOff,
            actionId: 'power.poweroff',
            icon: KitIcons.power,
            label: zh ? '关机' : 'Shutdown',
          ),
        ];

    return Row(
      children: <Widget>[
        for (var i = 0; i < actions.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: CosmicMetrics.spaceS),
          Expanded(
            child: _SessionButton(
              colors: c,
              icon: actions[i].icon,
              label: actions[i].label,
              enabled: !state.busy &&
                  state.availabilityFor(actions[i].action).enabled,
              onTap: () {
                cosmicDispatch('surface.close');
                cosmicDispatch(actions[i].actionId);
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _SessionButton extends StatefulWidget {
  const _SessionButton({
    required this.colors,
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final CosmicColors colors;
  final IconData icon;
  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  State<_SessionButton> createState() => _SessionButtonState();
}

class _SessionButtonState extends State<_SessionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final ink = widget.enabled
        ? (_hovered ? c.accent : c.text)
        : c.textFaint;
    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onTap : null,
        child: AnimatedContainer(
          duration: CosmicMetrics.fast,
          curve: CosmicMetrics.easeOut,
          height: 54,
          decoration: BoxDecoration(
            color: _hovered && widget.enabled ? c.hover : c.panel,
            borderRadius: BorderRadius.circular(CosmicMetrics.rowRadius),
            border: Border.all(
              color: _hovered && widget.enabled ? c.outline : c.hairline,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              BarGlyph(widget.icon, size: CosmicMetrics.appletIconSize, color: ink),
              const SizedBox(height: CosmicMetrics.spaceXS),
              Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: CosmicMetrics.fontCaption,
                  fontWeight: FontWeight.w600,
                  color: ink,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PowerHead extends StatelessWidget {
  const _PowerHead({
    required this.colors,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final CosmicColors colors;
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    return Row(
      children: <Widget>[
        cosmicRowGlyph(icon, c, active: value),
        const SizedBox(width: CosmicMetrics.spaceM),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                title,
                style: TextStyle(
                  fontSize: CosmicMetrics.fontTitle,
                  fontWeight: FontWeight.w600,
                  color: c.text,
                  decoration: TextDecoration.none,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: CosmicMetrics.fontCaption,
                  color: c.textMuted,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
        CosmicToggleSwitch(
          value: value,
          colors: c,
          enabled: enabled,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _EmptyNote extends StatelessWidget {
  const _EmptyNote({required this.colors, required this.text});

  final CosmicColors colors;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: CosmicMetrics.spaceM),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: CosmicMetrics.fontSize,
          color: colors.textFaint,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}
