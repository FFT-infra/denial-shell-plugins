import 'dart:async';

import 'package:denial_design/kit_glyphs.dart' show WifiGlyph;
import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show
        SessionPowerAction,
        audioDevicesProvider,
        bluetoothProvider,
        desktopPowerModesProvider,
        networkConnectivityProvider;
import 'package:denial_flutter_sdk/system_services.dart' show PowerProfile;
import 'package:denial_services/signal.dart' show wifiSignalArcs;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'gnome_theme.dart';

/// Signature GNOME 46+ inline accordion submenu container rendered directly
/// beneath Quick Settings toggle rows (`gnome-shell-sass/_quick-settings.scss`
/// `.quick-toggle-menu`).
class GnomeInlineSubmenuCard extends StatelessWidget {
  const GnomeInlineSubmenuCard({
    required this.colors,
    required this.icon,
    required this.title,
    required this.child,
    this.trailing,
    super.key,
  });

  final GnomeColors colors;
  final IconData icon;
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.submenuBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.divider, width: 1.0),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: colors.accent.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: BarGlyph(icon, size: 15, color: colors.accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 14.0,
                    fontWeight: FontWeight.w700,
                    color: colors.text,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

/// Interactive selectable row inside a GNOME Quick Settings inline submenu.
class GnomeSubmenuRow extends StatefulWidget {
  const GnomeSubmenuRow({
    required this.colors,
    required this.leading,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.selected = false,
    this.trailing,
    super.key,
  });

  final GnomeColors colors;
  final Widget leading;
  final String title;
  final String? subtitle;
  final bool selected;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  State<GnomeSubmenuRow> createState() => _GnomeSubmenuRowState();
}

class _GnomeSubmenuRowState extends State<GnomeSubmenuRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final bg = _hovered
        ? c.cardHover
        : widget.selected
        ? c.accent.withValues(alpha: 0.14)
        : const Color(0x00000000);

    return MouseRegion(
      cursor: widget.onTap == null
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: GnomeMetrics.fast,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: <Widget>[
              SizedBox(width: 20, child: Center(child: widget.leading)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.0,
                        fontWeight: widget.selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: c.text,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    if (widget.subtitle != null &&
                        widget.subtitle!.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 1),
                      Text(
                        widget.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: c.subtext,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (widget.trailing != null)
                widget.trailing!
              else if (widget.selected)
                BarGlyph(KitIcons.checkmark, size: 14, color: c.accent),
            ],
          ),
        ),
      ),
    );
  }
}

/// Inline Power Off / Log Out submenu matching GNOME `system.js`.
class GnomePowerSubmenu extends ConsumerWidget {
  const GnomePowerSubmenu({
    required this.colors,
    required this.zh,
    required this.onDismiss,
    super.key,
  });

  final GnomeColors colors;
  final bool zh;
  final VoidCallback onDismiss;

  void _trigger(SessionPowerAction action) {
    onDismiss();
    final actionId = switch (action) {
      SessionPowerAction.lock => 'power.lock',
      SessionPowerAction.suspend => 'power.suspend',
      SessionPowerAction.reboot => 'power.reboot',
      SessionPowerAction.powerOff => 'power.poweroff',
      SessionPowerAction.logout => 'power.logout',
      _ => null,
    };
    if (actionId != null) gnomeDispatch(actionId);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = colors;
    return GnomeInlineSubmenuCard(
      colors: c,
      icon: KitIcons.power,
      title: zh ? '电源选项' : 'Power Off / Log Out',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          GnomeSubmenuRow(
            colors: c,
            leading: BarGlyph(KitIcons.moonFill, size: 15, color: c.text),
            title: zh ? '挂起' : 'Suspend',
            onTap: () => _trigger(SessionPowerAction.suspend),
          ),
          GnomeSubmenuRow(
            colors: c,
            leading: BarGlyph(KitIcons.arrowClockwise, size: 15, color: c.text),
            title: zh ? '重新启动...' : 'Restart...',
            onTap: () => _trigger(SessionPowerAction.reboot),
          ),
          GnomeSubmenuRow(
            colors: c,
            leading: BarGlyph(KitIcons.power, size: 15, color: c.danger),
            title: zh ? '关机...' : 'Power Off...',
            onTap: () => _trigger(SessionPowerAction.powerOff),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Container(height: 1, color: c.divider),
          ),
          GnomeSubmenuRow(
            colors: c,
            leading: BarGlyph(KitIcons.lock, size: 15, color: c.text),
            title: zh ? '注销...' : 'Log Out...',
            onTap: () => _trigger(SessionPowerAction.logout),
          ),
        ],
      ),
    );
  }
}

/// Inline Audio Output selector submenu directly under the Volume slider.
class GnomeAudioSubmenu extends ConsumerWidget {
  const GnomeAudioSubmenu({
    required this.colors,
    required this.zh,
    required this.services,
    super.key,
  });

  final GnomeColors colors;
  final bool zh;
  final ShellServices services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = colors;
    final devices = ref.watch(audioDevicesProvider).devices;

    return GnomeInlineSubmenuCard(
      colors: c,
      icon: KitIcons.volumeUp,
      title: zh ? '输出设备' : 'Sound Output',
      child: devices.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                zh ? '未检测到音频输出设备' : 'No audio output devices found',
                style: TextStyle(
                  fontSize: 12.5,
                  color: c.subtext,
                  decoration: TextDecoration.none,
                ),
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (final dev in devices.take(6))
                  GnomeSubmenuRow(
                    colors: c,
                    leading: BarGlyph(
                      KitIcons.volumeUp,
                      size: 15,
                      color: dev.active ? c.accent : c.text,
                    ),
                    title: dev.name,
                    selected: dev.active,
                    onTap: dev.active
                        ? null
                        : () => ref
                            .read(audioDevicesProvider.notifier)
                            .select(dev.name),
                  ),
              ],
            ),
    );
  }
}

/// Inline Wi-Fi network chooser submenu directly below the Wi-Fi pill row.
class GnomeWifiSubmenu extends ConsumerWidget {
  const GnomeWifiSubmenu({
    required this.colors,
    required this.zh,
    super.key,
  });

  final GnomeColors colors;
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

    return GnomeInlineSubmenuCard(
      colors: c,
      icon: KitIcons.wifi,
      title: 'Wi-Fi',
      trailing: GnomeCircleIconButton(
        colors: c,
        icon: KitIcons.arrowClockwise,
        size: 28,
        iconSize: 13,
        onTap: state.scanning || !enabled ? null : ctrl.scan,
      ),
      child: !enabled
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                zh ? 'Wi-Fi 已关闭' : 'Wi-Fi is turned off',
                style: TextStyle(
                  fontSize: 12.5,
                  color: c.subtext,
                  decoration: TextDecoration.none,
                ),
              ),
            )
          : networks.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                zh ? '附近没有可用网络' : 'No networks found',
                style: TextStyle(
                  fontSize: 12.5,
                  color: c.subtext,
                  decoration: TextDecoration.none,
                ),
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (final net in networks.take(6))
                  GnomeSubmenuRow(
                    colors: c,
                    leading: WifiGlyph(
                      size: 15,
                      strength: wifiSignalArcs(net.strength),
                      color: net.connected ? c.accent : c.text,
                    ),
                    title: net.ssid,
                    subtitle: net.connected
                        ? (zh ? '已连接' : 'Connected')
                        : '${net.strength}%',
                    selected: net.connected,
                    onTap: () {
                      if (net.connected) {
                        ctrl.disconnect(net);
                      } else {
                        ctrl.connect(net);
                      }
                    },
                  ),
              ],
            ),
    );
  }
}

/// Inline Bluetooth device submenu directly below the Bluetooth pill row.
class GnomeBluetoothSubmenu extends ConsumerWidget {
  const GnomeBluetoothSubmenu({
    required this.colors,
    required this.zh,
    super.key,
  });

  final GnomeColors colors;
  final bool zh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = colors;
    final state = ref.watch(bluetoothProvider);
    final ctrl = ref.read(bluetoothProvider.notifier);
    final powered = state.available && state.powered;
    final devices = state.devices.toList()
      ..sort((a, b) {
        if (a.connected != b.connected) return a.connected ? -1 : 1;
        return a.name.compareTo(b.name);
      });

    return GnomeInlineSubmenuCard(
      colors: c,
      icon: KitIcons.bluetooth,
      title: zh ? '蓝牙' : 'Bluetooth',
      trailing: GnomeCircleIconButton(
        colors: c,
        icon: KitIcons.arrowClockwise,
        size: 28,
        iconSize: 13,
        onTap: !powered || state.discovering ? null : () => ctrl.scan(),
      ),
      child: !powered
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                zh ? '蓝牙已关闭' : 'Bluetooth is turned off',
                style: TextStyle(
                  fontSize: 12.5,
                  color: c.subtext,
                  decoration: TextDecoration.none,
                ),
              ),
            )
          : devices.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                zh ? '未找到已配对设备' : 'No paired devices',
                style: TextStyle(
                  fontSize: 12.5,
                  color: c.subtext,
                  decoration: TextDecoration.none,
                ),
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (final dev in devices.take(6))
                  GnomeSubmenuRow(
                    colors: c,
                    leading: BarGlyph(
                      KitIcons.bluetooth,
                      size: 15,
                      color: dev.connected ? c.accent : c.text,
                    ),
                    title: dev.name.isEmpty ? dev.address : dev.name,
                    subtitle: dev.connected
                        ? (zh ? '已连接' : 'Connected')
                        : (zh ? '未连接' : 'Disconnected'),
                    selected: dev.connected,
                    onTap: () => ctrl.toggleConnection(dev),
                  ),
              ],
            ),
    );
  }
}

/// Inline Power Mode selector submenu (Performance / Balanced / Power Saver).
class GnomePowerModeSubmenu extends ConsumerWidget {
  const GnomePowerModeSubmenu({
    required this.colors,
    required this.zh,
    super.key,
  });

  final GnomeColors colors;
  final bool zh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = colors;
    final state = ref.watch(desktopPowerModesProvider);
    final ctrl = ref.read(desktopPowerModesProvider.notifier);
    final current = state.systemProfile;
    final modes = <({String id, String en, String zh})>[
      (
        id: PowerProfile.performance,
        en: 'Performance',
        zh: '性能模式',
      ),
      (
        id: PowerProfile.balanced,
        en: 'Balanced',
        zh: '平衡模式',
      ),
      (
        id: PowerProfile.powerSave,
        en: 'Power Saver',
        zh: '节能模式',
      ),
    ];

    return GnomeInlineSubmenuCard(
      colors: c,
      icon: KitIcons.boltFill,
      title: zh ? '电源模式' : 'Power Mode',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final mode in modes)
            GnomeSubmenuRow(
              colors: c,
              leading: BarGlyph(
                KitIcons.boltFill,
                size: 15,
                color: current == mode.id ? c.accent : c.text,
              ),
              title: zh ? mode.zh : mode.en,
              selected: current == mode.id,
              onTap: state.systemChanging
                  ? null
                  : () => unawaited(ctrl.selectSystemProfile(mode.id)),
            ),
        ],
      ),
    );
  }
}
