import 'dart:async';

import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/models.dart' show DisplayOutput;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show
        SessionPowerAction,
        airplaneModeProvider,
        bluetoothProvider,
        desktopNotificationsProvider,
        desktopPowerModesProvider,
        networkConnectivityProvider,
        sessionPowerProvider,
        upowerProvider;
import 'package:denial_flutter_sdk/system_services.dart' show PowerProfile;
import 'package:denial_services/caffeine.dart' show caffeineProvider;
import 'package:denial_services/night_light.dart' show NightLight;
import 'package:denial_services/screen_tools.dart' show ScreenTools;
import 'package:denial_services/shell_pack_helpers.dart'
    show watchEffectiveDisplayBrightness;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'gnome_quick_settings_menus.dart';
import 'gnome_theme.dart';

/// 1:1 GNOME 46/47/48 Adwaita Quick Settings (`gnome.quick_settings`):
/// - Header row: Battery pill on left; circular Screenshot, Settings, Lock,
///   and Power submenu buttons on right
/// - Full-width Volume slider row (with mute button and inline output-device
///   expander) and Brightness slider row
/// - 2-column grid of 48px-tall fully-rounded pill toggles (`radius: 999`)
///   with split toggle + chevron actions (`Wi-Fi`, `Bluetooth`, `Power Mode`)
///   that expand authentic in-place Adwaita accordion submenus directly beneath
///   their row
class GnomeQuickSettingsPanel extends ConsumerStatefulWidget {
  const GnomeQuickSettingsPanel({
    required this.services,
    this.output,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final DisplayOutput? output;
  final Map<String, Object?> options;

  @override
  ConsumerState<GnomeQuickSettingsPanel> createState() =>
      _GnomeQuickSettingsPanelState();
}

class _GnomeQuickSettingsPanelState
    extends ConsumerState<GnomeQuickSettingsPanel> {
  String _expanded = '';

  @override
  void initState() {
    super.initState();
    final initial = widget.options['initialSection'];
    if (initial is String && initial.isNotEmpty) {
      _expanded = initial;
    }
  }

  void _toggleSubmenu(String id) {
    setState(() => _expanded = _expanded == id ? '' : id);
  }

  void _dismiss() => gnomeCloseSlot('primaryPanel');

  @override
  Widget build(BuildContext context) {
    final c = GnomeColors.of(context);
    final zh = kitIsChinese(context);
    final volume = ref.watch(widget.services.volume);
    final muted = ref.watch(widget.services.muted);
    final volumeAvailable = ref.watch(widget.services.volumeAvailable);
    final brightness = watchEffectiveDisplayBrightness(ref, widget.output);
    final plugged = ref.watch(
      upowerProvider.select((s) => s.snapshot?.onBattery == false),
    );
    final battery = ref.watch(widget.services.battery);
    final net = ref.watch(networkConnectivityProvider);
    final bt = ref.watch(bluetoothProvider);
    final powerMode = ref.watch(desktopPowerModesProvider);
    final airplane = ref.watch(airplaneModeProvider);
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );
    final caffeine = ref.watch(caffeineProvider);

    final batteryCap = battery.capacity;
    final wifiOn = net.snapshot.wirelessEnabled;
    final connectedWifi = net.snapshot.networks
        .where((n) => n.connected)
        .map((n) => n.ssid)
        .firstOrNull;
    final btOn = bt.available && bt.powered;
    final btConnectedName = bt.devices
        .where((d) => d.connected)
        .map((d) => d.name)
        .firstOrNull;
    final profileName = switch (powerMode.systemProfile) {
      'performance' => zh ? '性能' : 'Performance',
      'power-saver' => zh ? '节能' : 'Power Saver',
      _ => zh ? '平衡' : 'Balanced',
    };

    return GnomePopoverSurface(
      colors: c,
      padding: const EdgeInsets.all(18),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _HeaderRow(
              colors: c,
              zh: zh,
              batteryPercent: batteryCap,
              charging: plugged,
              powerExpanded: _expanded == 'power',
              onScreenshot: () {
                _dismiss();
                unawaited(ScreenTools.captureRegion());
              },
              onSettings: () {
                _dismiss();
                gnomeDispatch(
                  'panel.settings',
                  params: const <String, Object?>{'page': 'appearance'},
                );
              },
              onLock: () {
                _dismiss();
                unawaited(
                  ref
                      .read(sessionPowerProvider.notifier)
                      .request(SessionPowerAction.lock),
                );
              },
              onTogglePower: () => _toggleSubmenu('power'),
            ),
            if (_expanded == 'power')
              GnomePowerSubmenu(
                colors: c,
                zh: zh,
                onDismiss: _dismiss,
              ),
            const SizedBox(height: 16),
            _SliderRow(
              colors: c,
              icon: muted || volume <= 0.001
                  ? KitIcons.speakerSlashFill
                  : volume < 0.34
                  ? KitIcons.volumeDown
                  : KitIcons.volumeUp,
              value: muted ? 0.0 : volume,
              enabled: volumeAvailable,
              expanded: _expanded == 'audio',
              onIconTap: !volumeAvailable
                  ? null
                  : () => widget.services.setMuted(!muted),
              onChangeStart: widget.services.beginVolumeInteraction,
              onChanged: widget.services.setVolume,
              onChangeEnd: widget.services.commitVolume,
              onToggleMenu: () => _toggleSubmenu('audio'),
            ),
            if (_expanded == 'audio')
              GnomeAudioSubmenu(
                colors: c,
                zh: zh,
                services: widget.services,
              ),
            const SizedBox(height: 10),
            _SliderRow(
              colors: c,
              icon: KitIcons.sunMax,
              value: brightness.level ?? 0.0,
              enabled: brightness.level != null,
              onIconTap: null,
              onChanged: brightness.setLevel,
              onChangeEnd: brightness.commitLevel,
            ),
            const SizedBox(height: 16),
            _TogglePair(
              left: _QuickTogglePill(
                colors: c,
                icon: wifiOn ? KitIcons.wifi : KitIcons.wifiSlash,
                title: 'Wi-Fi',
                subtitle: wifiOn
                    ? (connectedWifi ?? (zh ? '已开启' : 'On'))
                    : (zh ? '已关闭' : 'Off'),
                active: wifiOn,
                hasMenu: true,
                menuOpen: _expanded == 'wifi',
                onTap: () => ref
                    .read(networkConnectivityProvider.notifier)
                    .setWirelessEnabled(!wifiOn),
                onOpenMenu: () => _toggleSubmenu('wifi'),
              ),
              right: _QuickTogglePill(
                colors: c,
                icon: KitIcons.bluetooth,
                title: zh ? '蓝牙' : 'Bluetooth',
                subtitle: btOn
                    ? (btConnectedName ?? (zh ? '已开启' : 'On'))
                    : (zh ? '已关闭' : 'Off'),
                active: btOn,
                hasMenu: true,
                menuOpen: _expanded == 'bluetooth',
                onTap: () => ref
                    .read(bluetoothProvider.notifier)
                    .setPowered(!btOn),
                onOpenMenu: () => _toggleSubmenu('bluetooth'),
              ),
            ),
            if (_expanded == 'wifi') GnomeWifiSubmenu(colors: c, zh: zh),
            if (_expanded == 'bluetooth')
              GnomeBluetoothSubmenu(colors: c, zh: zh),
            const SizedBox(height: 10),
            _TogglePair(
              left: _QuickTogglePill(
                colors: c,
                icon: KitIcons.boltFill,
                title: zh ? '电源模式' : 'Power Mode',
                subtitle: profileName,
                active: powerMode.systemProfile != 'balanced',
                hasMenu: true,
                menuOpen: _expanded == 'powerMode',
                onTap: () {
                  final next = switch (powerMode.systemProfile) {
                    PowerProfile.balanced => PowerProfile.performance,
                    PowerProfile.performance => PowerProfile.powerSave,
                    _ => PowerProfile.balanced,
                  };
                  unawaited(
                    ref
                        .read(desktopPowerModesProvider.notifier)
                        .selectSystemProfile(next),
                  );
                },
                onOpenMenu: () => _toggleSubmenu('powerMode'),
              ),
              right: ValueListenableBuilder<bool>(
                valueListenable: NightLight.enabled,
                builder: (context, nightOn, _) => _QuickTogglePill(
                  colors: c,
                  icon: KitIcons.moonFill,
                  title: zh ? '夜灯' : 'Night Light',
                  subtitle: nightOn ? (zh ? '已开启' : 'On') : null,
                  active: nightOn,
                  onTap: () => unawaited(NightLight.toggle()),
                ),
              ),
            ),
            if (_expanded == 'powerMode')
              GnomePowerModeSubmenu(colors: c, zh: zh),
            const SizedBox(height: 10),
            _TogglePair(
              left: _QuickTogglePill(
                colors: c,
                icon: c.isDark ? KitIcons.moonFill : KitIcons.sunMax,
                title: zh ? '深色样式' : 'Dark Style',
                active: c.isDark,
                onTap: () => gnomeDispatch('theme.toggle'),
              ),
              right: _QuickTogglePill(
                colors: c,
                icon: KitIcons.bellSlash,
                title: zh ? '勿扰模式' : 'Do Not Disturb',
                active: dnd,
                onTap: () => ref
                    .read(desktopNotificationsProvider.notifier)
                    .toggleDoNotDisturb(),
              ),
            ),
            const SizedBox(height: 10),
            _TogglePair(
              left: _QuickTogglePill(
                colors: c,
                icon: KitIcons.airplane,
                title: zh ? '飞行模式' : 'Airplane Mode',
                active: airplane.enabled,
                onTap: () => ref
                    .read(airplaneModeProvider.notifier)
                    .setEnabled(!airplane.enabled),
              ),
              right: _QuickTogglePill(
                colors: c,
                icon: KitIcons.boltFill,
                title: zh ? '保持唤醒' : 'Keep Awake',
                active: caffeine.active,
                onTap: () => ref.read(caffeineProvider.notifier).toggle(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({
    required this.colors,
    required this.zh,
    required this.batteryPercent,
    required this.charging,
    required this.powerExpanded,
    required this.onScreenshot,
    required this.onSettings,
    required this.onLock,
    required this.onTogglePower,
  });

  final GnomeColors colors;
  final bool zh;
  final int? batteryPercent;
  final bool charging;
  final bool powerExpanded;
  final VoidCallback onScreenshot;
  final VoidCallback onSettings;
  final VoidCallback onLock;
  final VoidCallback onTogglePower;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    return Row(
      children: <Widget>[
        if (batteryPercent != null)
          Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: c.buttonBg,
              borderRadius: BorderRadius.circular(GnomeMetrics.pillRadius),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                BarGlyph(
                  charging ? KitIcons.boltFill : KitIcons.batteryFull,
                  size: 15,
                  color: charging ? c.accent : c.text,
                ),
                const SizedBox(width: 6),
                Text(
                  '$batteryPercent%',
                  style: TextStyle(
                    fontSize: 13.0,
                    fontWeight: FontWeight.w600,
                    color: c.text,
                    decoration: TextDecoration.none,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        const Spacer(),
        GnomeCircleIconButton(
          colors: c,
          icon: KitIcons.camera,
          semanticLabel: zh ? '截图' : 'Screenshot',
          onTap: onScreenshot,
        ),
        const SizedBox(width: 8),
        GnomeCircleIconButton(
          colors: c,
          icon: KitIcons.gear,
          semanticLabel: zh ? '设置' : 'Settings',
          onTap: onSettings,
        ),
        const SizedBox(width: 8),
        GnomeCircleIconButton(
          colors: c,
          icon: KitIcons.lock,
          semanticLabel: zh ? '锁定' : 'Lock',
          onTap: onLock,
        ),
        const SizedBox(width: 8),
        GnomeCircleIconButton(
          colors: c,
          icon: KitIcons.power,
          active: powerExpanded,
          semanticLabel: zh ? '电源' : 'Power',
          onTap: onTogglePower,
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
    required this.enabled,
    required this.onIconTap,
    required this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
    this.expanded = false,
    this.onToggleMenu,
  });

  final GnomeColors colors;
  final IconData icon;
  final double value;
  final bool enabled;
  final VoidCallback? onIconTap;
  final VoidCallback? onChangeStart;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;
  final bool expanded;
  final VoidCallback? onToggleMenu;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    return Row(
      children: <Widget>[
        GnomeCircleIconButton(
          colors: c,
          icon: icon,
          size: 32,
          iconSize: 15,
          onTap: onIconTap,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: GnomeSlider(
            colors: c,
            value: value,
            enabled: enabled,
            onChangeStart: onChangeStart,
            onChanged: onChanged,
            onChangeEnd: onChangeEnd,
          ),
        ),
        if (onToggleMenu != null) ...<Widget>[
          const SizedBox(width: 8),
          GnomeCircleIconButton(
            colors: c,
            icon: expanded ? KitIcons.chevronDown : KitIcons.chevronRight,
            size: 28,
            iconSize: 13,
            active: expanded,
            onTap: onToggleMenu,
          ),
        ],
      ],
    );
  }
}

class _TogglePair extends StatelessWidget {
  const _TogglePair({required this.left, required this.right});

  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(child: left),
        const SizedBox(width: 10),
        Expanded(child: right),
      ],
    );
  }
}

class _QuickTogglePill extends StatefulWidget {
  const _QuickTogglePill({
    required this.colors,
    required this.icon,
    required this.title,
    required this.active,
    required this.onTap,
    this.subtitle,
    this.hasMenu = false,
    this.menuOpen = false,
    this.onOpenMenu,
  });

  final GnomeColors colors;
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool active;
  final bool hasMenu;
  final bool menuOpen;
  final VoidCallback onTap;
  final VoidCallback? onOpenMenu;

  @override
  State<_QuickTogglePill> createState() => _QuickTogglePillState();
}

class _QuickTogglePillState extends State<_QuickTogglePill> {
  bool _hoverMain = false;
  bool _hoverMenu = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final fg = widget.active ? c.onAccent : c.text;
    final subFg = widget.active
        ? c.onAccent.withValues(alpha: 0.80)
        : c.subtext;
    final mainBg = widget.active
        ? (_hoverMain ? c.accentHover : c.accent)
        : (_hoverMain ? c.cardHover : c.cardBg);
    final menuBg = widget.active
        ? (_hoverMenu || widget.menuOpen ? c.accentHover : c.accent)
        : (_hoverMenu || widget.menuOpen ? c.cardHover : c.cardBg);

    if (!widget.hasMenu) {
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hoverMain = true),
        onExit: (_) => setState(() => _hoverMain = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: GnomeMetrics.fast,
            height: GnomeMetrics.toggleHeight,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: mainBg,
              borderRadius: BorderRadius.circular(GnomeMetrics.pillRadius),
            ),
            child: _content(fg, subFg),
          ),
        ),
      );
    }

    return SizedBox(
      height: GnomeMetrics.toggleHeight,
      child: Row(
        children: <Widget>[
          Expanded(
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _hoverMain = true),
              onExit: (_) => setState(() => _hoverMain = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onTap,
                child: AnimatedContainer(
                  duration: GnomeMetrics.fast,
                  height: GnomeMetrics.toggleHeight,
                  padding: const EdgeInsets.only(left: 14, right: 8),
                  decoration: BoxDecoration(
                    color: mainBg,
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(GnomeMetrics.pillRadius),
                    ),
                  ),
                  child: _content(fg, subFg),
                ),
              ),
            ),
          ),
          Container(
            width: 1,
            color: widget.active
                ? c.onAccent.withValues(alpha: 0.22)
                : c.divider,
          ),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hoverMenu = true),
            onExit: (_) => setState(() => _hoverMenu = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onOpenMenu,
              child: AnimatedContainer(
                duration: GnomeMetrics.fast,
                width: 34,
                height: GnomeMetrics.toggleHeight,
                decoration: BoxDecoration(
                  color: menuBg,
                  borderRadius: const BorderRadius.horizontal(
                    right: Radius.circular(GnomeMetrics.pillRadius),
                  ),
                ),
                alignment: Alignment.center,
                child: BarGlyph(
                  widget.menuOpen
                      ? KitIcons.chevronDown
                      : KitIcons.chevronRight,
                  size: 13,
                  color: fg,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(Color fg, Color subFg) {
    return Row(
      children: <Widget>[
        BarGlyph(widget.icon, size: 16, color: fg),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: fg,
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
                    fontSize: 11.0,
                    color: subFg,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
