import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/models.dart' show DisplayOutput;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show
        bluetoothProvider,
        desktopNotificationsProvider,
        networkConnectivityProvider,
        upowerProvider;
import 'package:denial_services/caffeine.dart' show caffeineProvider;
import 'package:denial_services/night_light.dart' show NightLight;
import 'package:denial_services/screen_tools.dart' show ScreenTools;
import 'package:denial_services/shell_pack_helpers.dart'
    show watchEffectiveDisplayBrightness;
import 'package:denial_services/system_telemetry.dart'
    show systemTelemetryProvider;
import 'package:denial_services/weather_summary.dart'
    show WeatherSummary, cachedWeatherSummary;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'noctalia_common.dart';
import 'noctalia_media_tab.dart';
import 'noctalia_notifications.dart';
import 'noctalia_theme.dart';

/// 1:1 Noctalia right-edge full-height attached drawer (396px).
///
/// Condenses the upstream twelve tab control centre family into three tabs
/// (Control / Media / System) while preserving the hero card, 2x3 toggle pods,
/// thin accent sliders, weather and month calendar pod, vitals rings, and the
/// live notification feed.
class NoctaliaDrawerSurface extends ConsumerStatefulWidget {
  const NoctaliaDrawerSurface({
    required this.services,
    this.output,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final DisplayOutput? output;
  final Map<String, Object?> options;

  @override
  ConsumerState<NoctaliaDrawerSurface> createState() =>
      _NoctaliaDrawerSurfaceState();
}

class _NoctaliaDrawerSurfaceState extends ConsumerState<NoctaliaDrawerSurface> {
  NoctaliaDrawerTab _tab = NoctaliaDrawerTab.control;
  String? _expandedPod;
  bool _powerMenuOpen = false;

  @override
  void initState() {
    super.initState();
    NightLight.ensureHydrated();
    _tab = noctaliaDrawerTabRequest.value;
    noctaliaDrawerTabRequest.addListener(_onExternalTab);
  }

  void _onExternalTab() {
    if (!mounted) return;
    final next = noctaliaDrawerTabRequest.value;
    if (next != _tab) setState(() => _tab = next);
  }

  @override
  void dispose() {
    noctaliaDrawerTabRequest.removeListener(_onExternalTab);
    super.dispose();
  }

  void _togglePowerMenu() {
    setState(() => _powerMenuOpen = !_powerMenuOpen);
  }

  @override
  Widget build(BuildContext context) {
    final c = NoctaliaColors.of(context);
    return Padding(
      padding: const EdgeInsets.all(NoctaliaMetrics.panelPadding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _DrawerHero(
            services: widget.services,
            powerMenuOpen: _powerMenuOpen,
            onTogglePowerMenu: _togglePowerMenu,
          ),
          if (_powerMenuOpen) ...<Widget>[
            const SizedBox(height: NoctaliaMetrics.spaceSm),
            _NoctaliaPowerMenu(color: c),
          ],
          const SizedBox(height: NoctaliaMetrics.spaceMd),
          _TabSwitcher(
            selected: _tab,
            onSelected: (tab) => setState(() {
              _tab = tab;
              _expandedPod = null;
            }),
          ),
          const SizedBox(height: NoctaliaMetrics.spaceMd),
          switch (_tab) {
            NoctaliaDrawerTab.control => _ControlTab(
              services: widget.services,
              output: widget.output,
              expandedPod: _expandedPod,
              onExpandPod: (id) => setState(
                () => _expandedPod = _expandedPod == id ? null : id,
              ),
            ),
            NoctaliaDrawerTab.media => NoctaliaMediaTab(
              services: widget.services,
            ),
            NoctaliaDrawerTab.system => _SystemTab(
              services: widget.services,
              output: widget.output,
            ),
          },
          const SizedBox(height: NoctaliaMetrics.spaceMd),
          _DrawerFooter(color: c, onTogglePowerMenu: _togglePowerMenu),
        ],
      ),
    );
  }
}

class _DrawerHero extends ConsumerWidget {
  const _DrawerHero({
    required this.services,
    required this.powerMenuOpen,
    required this.onTogglePowerMenu,
  });

  final ShellServices services;
  final bool powerMenuOpen;
  final VoidCallback onTogglePowerMenu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = NoctaliaColors.of(context);
    final zh = kitIsChinese(context);
    final battery = ref.watch(services.battery);
    final plugged = ref.watch(
      upowerProvider.select((s) => s.snapshot?.onBattery == false),
    );
    final now = DateTime.now();
    final uptime = _uptimeLabel(now);
    final capacity = battery.capacity;
    return Container(
      padding: const EdgeInsets.all(NoctaliaMetrics.cardPadding),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color.lerp(c.surface, c.accent, 0.14)!,
            Color.lerp(c.surface, c.accent, 0.04)!,
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.accent.withValues(alpha: 0.30), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: c.accent.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                  border: Border.all(color: c.accent.withValues(alpha: 0.5)),
                ),
                child: Center(
                  child: BarGlyph(KitIcons.sparkles, size: 21, color: c.accent),
                ),
              ),
              const SizedBox(width: NoctaliaMetrics.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      zh ? 'Noctalia 桌面' : 'Noctalia Shell',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: NoctaliaMetrics.fontTitle,
                        fontWeight: FontWeight.w700,
                        color: c.text,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      zh ? '已运行 $uptime' : 'Uptime $uptime',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: NoctaliaMetrics.fontMini,
                        color: c.textMuted,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
              ),
              if (capacity != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: NoctaliaMetrics.spaceSm,
                    vertical: NoctaliaMetrics.spaceXs,
                  ),
                  decoration: BoxDecoration(
                    color: c.surface.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      BarGlyph(
                        plugged || battery.charging
                            ? KitIcons.boltFill
                            : KitIcons.battery75,
                        size: 12,
                        color: plugged || battery.charging
                            ? c.success
                            : c.textMuted,
                      ),
                      const SizedBox(width: NoctaliaMetrics.spaceXs),
                      Text(
                        '$capacity%',
                        style: TextStyle(
                          fontSize: NoctaliaMetrics.fontMini,
                          fontWeight: FontWeight.w600,
                          color: c.text,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: NoctaliaMetrics.spaceMd),
          Row(
            children: <Widget>[
              NoctaliaCircleButton(
                icon: KitIcons.camera,
                label: zh ? '截图' : 'Screenshot',
                onTap: () => unawaited(ScreenTools.captureRegion()),
              ),
              const SizedBox(width: NoctaliaMetrics.spaceSm),
              NoctaliaCircleButton(
                icon: KitIcons.gear,
                label: zh ? '设置' : 'Settings',
                onTap: () {
                  noctaliaDispatch('surface.close');
                  noctaliaDispatch(
                    'panel.settings',
                    params: const <String, Object?>{'page': 'appearance'},
                  );
                },
              ),
              const SizedBox(width: NoctaliaMetrics.spaceSm),
              NoctaliaCircleButton(
                icon: KitIcons.lock,
                label: zh ? '锁定' : 'Lock',
                onTap: () {
                  noctaliaDispatch('surface.close');
                  noctaliaDispatch('power.lock');
                },
              ),
              const SizedBox(width: NoctaliaMetrics.spaceSm),
              NoctaliaCircleButton(
                icon: KitIcons.power,
                label: zh ? '电源' : 'Power',
                active: powerMenuOpen,
                onTap: onTogglePowerMenu,
              ),
              const Spacer(),
              Text(
                noctaliaClock(now),
                style: TextStyle(
                  fontSize: NoctaliaMetrics.fontHeader,
                  fontWeight: FontWeight.w700,
                  color: c.accent,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _uptimeLabel(DateTime now) {
    final diff = now.difference(NoctaliaProcessClock.startedAt);
    if (diff.inDays > 0) return '${diff.inDays}d ${diff.inHours % 24}h';
    if (diff.inHours > 0) return '${diff.inHours}h ${diff.inMinutes % 60}m';
    return '${diff.inMinutes}m';
  }
}

/// Process-lifetime clock used for the drawer hero uptime line.
abstract final class NoctaliaProcessClock {
  static final DateTime startedAt = DateTime.now();
}

class _TabSwitcher extends StatelessWidget {
  const _TabSwitcher({required this.selected, required this.onSelected});

  final NoctaliaDrawerTab selected;
  final ValueChanged<NoctaliaDrawerTab> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = NoctaliaColors.of(context);
    final zh = kitIsChinese(context);
    const labels = <NoctaliaDrawerTab, (String, String)>{
      NoctaliaDrawerTab.control: ('Control', '控制'),
      NoctaliaDrawerTab.media: ('Media', '媒体'),
      NoctaliaDrawerTab.system: ('System', '系统'),
    };
    return Container(
      height: 38,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.surface.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: c.cardBorder, width: 1),
      ),
      child: Row(
        children: <Widget>[
          for (final tab in NoctaliaDrawerTab.values)
            Expanded(
              child: _TabButton(
                label: zh ? labels[tab]!.$2 : labels[tab]!.$1,
                active: selected == tab,
                onTap: () => onSelected(tab),
                color: c,
              ),
            ),
        ],
      ),
    );
  }
}

class _TabButton extends StatefulWidget {
  const _TabButton({
    required this.label,
    required this.active,
    required this.onTap,
    required this.color,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;
  final NoctaliaColors color;

  @override
  State<_TabButton> createState() => _TabButtonState();
}

class _TabButtonState extends State<_TabButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.color;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: NoctaliaMetrics.fast,
          curve: NoctaliaMetrics.spatial,
          decoration: BoxDecoration(
            color: widget.active
                ? c.accent
                : _hovered
                ? c.capsuleHover
                : const Color(0x00000000),
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: NoctaliaMetrics.fontCaption,
              fontWeight: widget.active ? FontWeight.w700 : FontWeight.w500,
              color: widget.active ? c.onAccent : c.textMuted,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    );
  }
}

class _ControlTab extends ConsumerStatefulWidget {
  const _ControlTab({
    required this.services,
    required this.output,
    required this.expandedPod,
    required this.onExpandPod,
  });

  final ShellServices services;
  final DisplayOutput? output;
  final String? expandedPod;
  final ValueChanged<String> onExpandPod;

  @override
  ConsumerState<_ControlTab> createState() => _ControlTabState();
}

class _ControlTabState extends ConsumerState<_ControlTab> {
  @override
  void initState() {
    super.initState();
    NightLight.ensureHydrated();
  }

  @override
  Widget build(BuildContext context) {
    final c = NoctaliaColors.of(context);
    final zh = kitIsChinese(context);
    final wifi = ref.watch(networkConnectivityProvider);
    final bt = ref.watch(bluetoothProvider);
    final dnd = ref.watch(desktopNotificationsProvider).doNotDisturb;
    final caffeine = ref.watch(caffeineProvider).active;
    final brightness = watchEffectiveDisplayBrightness(ref, widget.output);
    final volume = ref.watch(widget.services.volume);
    final muted = ref.watch(widget.services.muted);
    final wifiOn = wifi.snapshot.wirelessEnabled;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: NoctaliaMetrics.spaceSm,
          crossAxisSpacing: NoctaliaMetrics.spaceSm,
          childAspectRatio: 2.35,
          children: <Widget>[
            NoctaliaTogglePod(
              icon: KitIcons.wifi,
              title: zh ? '无线网络' : 'Wi-Fi',
              subtitle: wifiOn
                  ? (wifi.snapshot.networks.isEmpty
                        ? (zh ? '未连接' : 'No network')
                        : (wifi.snapshot.networks
                              .firstWhere(
                                (n) => n.connected,
                                orElse: () => wifi.snapshot.networks.first,
                              )
                              .ssid))
                  : (zh ? '已关闭' : 'Off'),
              active: wifiOn,
              expanded: widget.expandedPod == 'wifi',
              onTap: () => unawaited(
                ref.read(networkConnectivityProvider.notifier).toggleWireless(),
              ),
              onExpand: () => widget.onExpandPod('wifi'),
            ),
            NoctaliaTogglePod(
              icon: KitIcons.bluetooth,
              title: zh ? '蓝牙' : 'Bluetooth',
              subtitle: bt.powered
                  ? (bt.devices.isEmpty
                        ? (zh ? '无设备' : 'No devices')
                        : '${bt.devices.length} ${zh ? '个设备' : 'devices'}')
                  : (zh ? '已关闭' : 'Off'),
              active: bt.powered,
              expanded: widget.expandedPod == 'bluetooth',
              onTap: () =>
                  unawaited(ref.read(bluetoothProvider.notifier).togglePower()),
              onExpand: () => widget.onExpandPod('bluetooth'),
            ),
            _NightLightPod(color: c, zh: zh),
            NoctaliaTogglePod(
              icon: KitIcons.bellSlash,
              title: zh ? '勿扰' : 'Do Not Disturb',
              subtitle: dnd
                  ? (zh ? '通知静音' : 'Silenced')
                  : (zh ? '通知开启' : 'Alerts on'),
              active: dnd,
              onTap: () => ref
                  .read(desktopNotificationsProvider.notifier)
                  .toggleDoNotDisturb(),
            ),
            NoctaliaTogglePod(
              icon: KitIcons.capsuleFill,
              title: zh ? '防休眠' : 'Caffeine',
              subtitle: caffeine
                  ? (zh ? '保持唤醒' : 'Awake')
                  : (zh ? '允许休眠' : 'Sleep allowed'),
              active: caffeine,
              onTap: () => unawaited(
                caffeine
                    ? ref.read(caffeineProvider.notifier).disable()
                    : ref.read(caffeineProvider.notifier).enable(),
              ),
            ),
            NoctaliaTogglePod(
              icon: KitIcons.circleHalf,
              title: zh ? '外观' : 'Appearance',
              subtitle: c.isDark
                  ? (zh ? '深色模式' : 'Dark mode')
                  : (zh ? '浅色模式' : 'Light mode'),
              active: c.isDark,
              onTap: () => noctaliaDispatch('theme.toggle'),
            ),
          ],
        ),
        if (widget.expandedPod == 'wifi' || widget.expandedPod == 'bluetooth')
          Padding(
            padding: const EdgeInsets.only(top: NoctaliaMetrics.spaceSm),
            child: Container(
              padding: const EdgeInsets.all(NoctaliaMetrics.spaceSm + 2),
              decoration: BoxDecoration(
                color: c.cardBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.cardBorder, width: 1),
              ),
              child: widget.expandedPod == 'wifi'
                  ? _WifiDetail(color: c, zh: zh)
                  : _BluetoothDetail(color: c, zh: zh),
            ),
          ),
        const SizedBox(height: NoctaliaMetrics.spaceMd),
        NoctaliaSectionLabel(text: zh ? '音量与亮度' : 'Volume & Brightness'),
        Container(
          padding: const EdgeInsets.all(NoctaliaMetrics.cardPadding),
          decoration: BoxDecoration(
            color: c.cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.cardBorder, width: 1),
          ),
          child: Column(
            children: <Widget>[
              NoctaliaSlider(
                icon: muted ? KitIcons.volumeMute : KitIcons.volumeUp,
                value: muted ? 0 : volume,
                active: muted,
                semanticLabel: 'Volume',
                onChanged: (v) {
                  widget.services.beginVolumeInteraction();
                  widget.services.setVolume(v);
                },
                onCommit: widget.services.commitVolume,
              ),
              const SizedBox(height: NoctaliaMetrics.spaceSm),
              NoctaliaSlider(
                icon: KitIcons.sunMax,
                value: brightness.level ?? 0.6,
                semanticLabel: 'Brightness',
                onChanged: (v) => brightness.setLevel(v),
                onCommit: brightness.commitLevel,
              ),
            ],
          ),
        ),
        const SizedBox(height: NoctaliaMetrics.spaceMd),
        _WeatherCalendarPod(color: c, zh: zh),
        const SizedBox(height: NoctaliaMetrics.spaceMd),
        NoctaliaSectionLabel(text: zh ? '通知' : 'Notifications'),
        NoctaliaEmbeddedNotifications(limit: 4),
      ],
    );
  }
}

class _NightLightPod extends StatelessWidget {
  const _NightLightPod({required this.color, required this.zh});

  final NoctaliaColors color;
  final bool zh;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: NightLight.enabled,
      builder: (_, on, _) => NoctaliaTogglePod(
        icon: KitIcons.moon,
        title: zh ? '夜间模式' : 'Night Light',
        subtitle: on
            ? '${NightLight.kelvin.value.round()}K'
            : (zh ? '暖色色温' : 'Warm tint'),
        active: on,
        onTap: () => unawaited(NightLight.toggle()),
      ),
    );
  }
}

class _WifiDetail extends ConsumerWidget {
  const _WifiDetail({required this.color, required this.zh});

  final NoctaliaColors color;
  final bool zh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wifi = ref.watch(networkConnectivityProvider);
    final networks = wifi.snapshot.networks.take(4).toList();
    if (networks.isEmpty) {
      return _DetailRow(
        color: color,
        icon: KitIcons.wifiSlash,
        label: zh ? '没有可用网络' : 'No networks found',
      );
    }
    return Column(
      children: <Widget>[
        for (final net in networks)
          Padding(
            padding: const EdgeInsets.only(bottom: NoctaliaMetrics.spaceXs),
            child: _DetailRow(
              color: color,
              icon: net.connected ? KitIcons.wifi : KitIcons.wifiSlash,
              label: net.ssid,
              trailing: net.connected
                  ? (zh ? '已连接' : 'Connected')
                  : '${net.strength}%',
              highlight: net.connected,
              onTap: () => unawaited(
                net.connected
                    ? ref
                          .read(networkConnectivityProvider.notifier)
                          .disconnect(net)
                    : ref
                          .read(networkConnectivityProvider.notifier)
                          .connect(net),
              ),
            ),
          ),
      ],
    );
  }
}

class _BluetoothDetail extends ConsumerWidget {
  const _BluetoothDetail({required this.color, required this.zh});

  final NoctaliaColors color;
  final bool zh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bt = ref.watch(bluetoothProvider);
    final devices = bt.devices.take(4).toList();
    if (devices.isEmpty) {
      return _DetailRow(
        color: color,
        icon: KitIcons.bluetooth,
        label: zh ? '没有已配对设备' : 'No paired devices',
      );
    }
    return Column(
      children: <Widget>[
        for (final device in devices)
          Padding(
            padding: const EdgeInsets.only(bottom: NoctaliaMetrics.spaceXs),
            child: _DetailRow(
              color: color,
              icon: KitIcons.bluetooth,
              label: device.name.isEmpty ? device.address : device.name,
              trailing: device.connected
                  ? (zh ? '已连接' : 'Connected')
                  : (zh ? '未连接' : 'Paired'),
              highlight: device.connected,
            ),
          ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.color,
    required this.icon,
    required this.label,
    this.trailing,
    this.highlight = false,
    this.onTap,
  });

  final NoctaliaColors color;
  final IconData icon;
  final String label;
  final String? trailing;
  final bool highlight;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: NoctaliaMetrics.spaceSm,
        vertical: NoctaliaMetrics.spaceXs + 2,
      ),
      decoration: BoxDecoration(
        color: color.surface.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        children: <Widget>[
          BarGlyph(
            icon,
            size: 12,
            color: highlight ? color.accent : color.textMuted,
          ),
          const SizedBox(width: NoctaliaMetrics.spaceSm),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: NoctaliaMetrics.fontMini,
                fontWeight: FontWeight.w500,
                color: color.text,
                decoration: TextDecoration.none,
              ),
            ),
          ),
          if (trailing != null)
            Text(
              trailing!,
              style: TextStyle(
                fontSize: NoctaliaMetrics.fontMini,
                color: highlight ? color.accent : color.textFaint,
                decoration: TextDecoration.none,
              ),
            ),
        ],
      ),
    );
    if (onTap == null) return row;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: MouseRegion(cursor: SystemMouseCursors.click, child: row),
    );
  }
}

class _WeatherCalendarPod extends StatelessWidget {
  const _WeatherCalendarPod({required this.color, required this.zh});

  final NoctaliaColors color;
  final bool zh;

  @override
  Widget build(BuildContext context) {
    final weather = cachedWeatherSummary;
    final now = DateTime.now();
    return Container(
      padding: const EdgeInsets.all(NoctaliaMetrics.cardPadding),
      decoration: BoxDecoration(
        color: color.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.cardBorder, width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    BarGlyph(
                      KitIcons.cloudSunFill,
                      size: 15,
                      color: color.accent,
                    ),
                    const SizedBox(width: NoctaliaMetrics.spaceSm),
                    Text(
                      weather == null
                          ? (zh ? '天气' : 'Weather')
                          : '${weather.tempC}°',
                      style: TextStyle(
                        fontSize: NoctaliaMetrics.fontTitle,
                        fontWeight: FontWeight.w700,
                        color: color.text,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: NoctaliaMetrics.spaceXs),
                Text(
                  _weatherLine(weather),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: NoctaliaMetrics.fontMini,
                    color: color.textMuted,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: NoctaliaMetrics.spaceMd),
          Expanded(
            flex: 4,
            child: _MonthCalendar(color: color, now: now, zh: zh),
          ),
        ],
      ),
    );
  }

  String _weatherLine(WeatherSummary? weather) {
    if (weather == null) return zh ? '暂无天气数据' : 'No weather data';
    final cond = zh ? _localizeCondition(weather.condition) : weather.condition;
    return '${weather.city} $cond ${weather.lowC}°/${weather.highC}°';
  }

  String _localizeCondition(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('partly cloudy')) return '多云';
    if (lower.contains('mostly cloudy') || lower.contains('overcast')) {
      return '阴';
    }
    if (lower.contains('cloudy')) return '多云';
    if (lower.contains('thunder') || lower.contains('storm')) return '雷阵雨';
    if (lower.contains('snow')) return '雪';
    if (lower.contains('rain') || lower.contains('shower')) return '雨';
    if (lower.contains('fog') || lower.contains('mist') || lower.contains('haze')) {
      return '雾';
    }
    if (lower.contains('clear') || lower.contains('sunny')) return '晴';
    return raw;
  }
}

class _MonthCalendar extends StatelessWidget {
  const _MonthCalendar({
    required this.color,
    required this.now,
    required this.zh,
  });

  final NoctaliaColors color;
  final DateTime now;
  final bool zh;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(now.year, now.month, 1);
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final leading = (first.weekday + 6) % 7;
    final cells = <int?>[
      for (var i = 0; i < leading; i++) null,
      for (var d = 1; d <= daysInMonth; d++) d,
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    final weekHeaders = zh
        ? const <String>['一', '二', '三', '四', '五', '六', '日']
        : const <String>['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final rows = cells.length ~/ 7;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          '${now.year} / ${now.month.toString().padLeft(2, '0')}',
          style: TextStyle(
            fontSize: NoctaliaMetrics.fontMini,
            fontWeight: FontWeight.w700,
            color: color.textFaint,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            decoration: TextDecoration.none,
          ),
        ),
        const SizedBox(height: NoctaliaMetrics.spaceXs),
        Row(
          children: <Widget>[
            for (final h in weekHeaders)
              Expanded(
                child: Center(
                  child: Text(
                    h,
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w600,
                      color: color.textFaint,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 2),
        for (var r = 0; r < rows; r++)
          Padding(
            padding: const EdgeInsets.only(bottom: 1),
            child: Row(
              children: <Widget>[
                for (var col = 0; col < 7; col++)
                  Expanded(
                    child: SizedBox(
                      height: 16,
                      child: Center(
                        child: Container(
                          width: 15,
                          height: 15,
                          decoration: BoxDecoration(
                            color: cells[r * 7 + col] == now.day
                                ? color.accent
                                : const Color(0x00000000),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            cells[r * 7 + col] == null
                                ? ''
                                : '${cells[r * 7 + col]}',
                            style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: cells[r * 7 + col] == now.day
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: cells[r * 7 + col] == now.day
                                  ? color.onAccent
                                  : color.textMuted,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _SystemTab extends ConsumerStatefulWidget {
  const _SystemTab({required this.services, required this.output});

  final ShellServices services;
  final DisplayOutput? output;

  @override
  ConsumerState<_SystemTab> createState() => _SystemTabState();
}

class _SystemTabState extends ConsumerState<_SystemTab> {
  @override
  Widget build(BuildContext context) {
    final c = NoctaliaColors.of(context);
    final zh = kitIsChinese(context);
    final telemetry = ref.watch(systemTelemetryProvider);
    final cpuSeries = ref.watch(widget.services.cpu);
    final cpu = telemetry.cpuUsage ?? cpuSeries.current ?? 0;
    final mem = telemetry.memory;
    final temp = telemetry.temperatureC;
    final rx = telemetry.totalRxBytesPerSec;
    final tx = telemetry.totalTxBytesPerSec;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(
            vertical: NoctaliaMetrics.cardPadding,
          ),
          decoration: BoxDecoration(
            color: c.cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.cardBorder, width: 1),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: <Widget>[
              _VitalRing(
                label: 'CPU',
                value: cpu.clamp(0.0, 1.0),
                display: '${(cpu * 100).round()}%',
                color: c,
              ),
              _VitalRing(
                label: 'RAM',
                value: mem.ramUsageRatio,
                display: '${(mem.ramUsageRatio * 100).round()}%',
                color: c,
              ),
              _VitalRing(
                label: zh ? '温度' : 'Temp',
                value: ((temp ?? 0) / 100).clamp(0.0, 1.0),
                display: temp == null ? '--' : '${temp.round()}°C',
                color: c,
              ),
            ],
          ),
        ),
        const SizedBox(height: NoctaliaMetrics.spaceMd),
        NoctaliaSectionLabel(text: zh ? '实时指标' : 'Live Telemetry'),
        Container(
          padding: const EdgeInsets.all(NoctaliaMetrics.cardPadding),
          decoration: BoxDecoration(
            color: c.cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.cardBorder, width: 1),
          ),
          child: Column(
            children: <Widget>[
              _MetricRow(
                color: c,
                icon: KitIcons.cpu,
                label: zh ? '处理器' : 'CPU',
                value: '${(cpu * 100).round()}%',
              ),
              _MetricRow(
                color: c,
                icon: KitIcons.rectangleStack,
                label: zh ? '内存' : 'Memory',
                value:
                    '${noctaliaBytes(mem.ramUsedBytes)} / '
                    '${noctaliaBytes(mem.ramTotalBytes)}',
              ),
              _MetricRow(
                color: c,
                icon: KitIcons.arrowDown,
                label: zh ? '下载' : 'Down',
                value: noctaliaRate(rx),
              ),
              _MetricRow(
                color: c,
                icon: KitIcons.arrowUp,
                label: zh ? '上传' : 'Up',
                value: noctaliaRate(tx),
              ),
            ],
          ),
        ),
        const SizedBox(height: NoctaliaMetrics.spaceMd),
        NoctaliaSectionLabel(text: zh ? '通知' : 'Notifications'),
        NoctaliaEmbeddedNotifications(limit: 6),
      ],
    );
  }
}

class _VitalRing extends StatelessWidget {
  const _VitalRing({
    required this.label,
    required this.value,
    required this.display,
    required this.color,
  });

  final String label;
  final double value;
  final String display;
  final NoctaliaColors color;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          width: 62,
          height: 62,
          child: CustomPaint(
            painter: _VitalRingPainter(
              value: value.clamp(0.0, 1.0),
              track: color.text.withValues(alpha: 0.10),
              fill: color.accent,
            ),
            child: Center(
              child: Text(
                display,
                style: TextStyle(
                  fontSize: NoctaliaMetrics.fontMini,
                  fontWeight: FontWeight.w700,
                  color: color.text,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: NoctaliaMetrics.spaceXs),
        Text(
          label,
          style: TextStyle(
            fontSize: NoctaliaMetrics.fontMini,
            fontWeight: FontWeight.w600,
            color: color.textMuted,
            decoration: TextDecoration.none,
          ),
        ),
      ],
    );
  }
}

class _VitalRingPainter extends CustomPainter {
  const _VitalRingPainter({
    required this.value,
    required this.track,
    required this.fill,
  });

  final double value;
  final Color track;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 4;
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = track,
    );
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * value,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 6
        ..color = fill,
    );
  }

  @override
  bool shouldRepaint(_VitalRingPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.track != track ||
      oldDelegate.fill != fill;
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({
    required this.color,
    required this.icon,
    required this.label,
    required this.value,
  });

  final NoctaliaColors color;
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: <Widget>[
          BarGlyph(icon, size: 13, color: color.accent),
          const SizedBox(width: NoctaliaMetrics.spaceSm),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: NoctaliaMetrics.fontCaption,
                color: color.textMuted,
                decoration: TextDecoration.none,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: NoctaliaMetrics.fontCaption,
              fontWeight: FontWeight.w600,
              color: color.text,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }
}

class _NoctaliaPowerMenu extends StatelessWidget {
  const _NoctaliaPowerMenu({required this.color});

  final NoctaliaColors color;

  void _trigger(String actionId) {
    noctaliaDispatch('surface.close');
    noctaliaDispatch(actionId);
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final items = <({IconData icon, String label, String actionId, bool danger})>[
      (
        icon: KitIcons.lock,
        label: zh ? '锁定' : 'Lock',
        actionId: 'power.lock',
        danger: false,
      ),
      (
        icon: KitIcons.moonFill,
        label: zh ? '挂起' : 'Suspend',
        actionId: 'power.suspend',
        danger: false,
      ),
      (
        icon: KitIcons.arrowClockwise,
        label: zh ? '重启' : 'Reboot',
        actionId: 'power.reboot',
        danger: false,
      ),
      (
        icon: KitIcons.power,
        label: zh ? '关机' : 'Power Off',
        actionId: 'power.poweroff',
        danger: true,
      ),
    ];
    return Container(
      padding: const EdgeInsets.all(NoctaliaMetrics.spaceSm),
      decoration: BoxDecoration(
        color: color.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.cardBorder, width: 1),
      ),
      child: Row(
        children: <Widget>[
          for (var i = 0; i < items.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: NoctaliaMetrics.spaceXs),
            Expanded(
              child: Semantics(
                button: true,
                label: items[i].label,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _trigger(items[i].actionId),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: NoctaliaMetrics.spaceSm,
                      ),
                      decoration: BoxDecoration(
                        color: items[i].danger
                            ? color.danger.withValues(alpha: 0.14)
                            : color.surface.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          BarGlyph(
                            items[i].icon,
                            size: 14,
                            color: items[i].danger ? color.danger : color.text,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            items[i].label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: NoctaliaMetrics.fontMini,
                              fontWeight: FontWeight.w600,
                              color: items[i].danger
                                  ? color.danger
                                  : color.textMuted,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ],
                      ),
                    ),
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

class _DrawerFooter extends StatelessWidget {
  const _DrawerFooter({
    required this.color,
    required this.onTogglePowerMenu,
  });

  final NoctaliaColors color;
  final VoidCallback onTogglePowerMenu;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    return Row(
      children: <Widget>[
        BarGlyph(KitIcons.sparkles, size: 12, color: color.accent),
        const SizedBox(width: NoctaliaMetrics.spaceSm),
        Expanded(
          child: Text(
            zh ? 'Noctalia 胶囊桌面' : 'Noctalia capsule desktop',
            style: TextStyle(
              fontSize: NoctaliaMetrics.fontMini,
              color: color.textFaint,
              decoration: TextDecoration.none,
            ),
          ),
        ),
        _FooterIcon(
          icon: KitIcons.gear,
          color: color,
          label: zh ? '设置' : 'Settings',
          onTap: () {
            noctaliaDispatch('surface.close');
            noctaliaDispatch(
              'panel.settings',
              params: const <String, Object?>{'page': 'appearance'},
            );
          },
        ),
        const SizedBox(width: NoctaliaMetrics.spaceSm),
        _FooterIcon(
          icon: KitIcons.power,
          color: color,
          label: zh ? '电源' : 'Power',
          onTap: onTogglePowerMenu,
        ),
      ],
    );
  }
}

class _FooterIcon extends StatelessWidget {
  const _FooterIcon({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final NoctaliaColors color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: color.surface.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: BarGlyph(icon, size: 12, color: color.textMuted),
            ),
          ),
        ),
      ),
    );
  }
}
