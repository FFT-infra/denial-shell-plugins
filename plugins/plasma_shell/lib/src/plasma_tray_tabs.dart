import 'dart:async';

import 'package:denial_design/kit_form_controls.dart' show KitTextField;
import 'package:denial_design/kit_glyphs.dart' show WifiGlyph;
import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/models.dart'
    show
        AudioOutputDevice,
        ClipboardHistoryEntry,
        DisplayOutput,
        MprisPlaybackState,
        MprisPlaybackStatus,
        PowerProfile;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show
        airplaneModeProvider,
        audioDevicesProvider,
        bluetoothProvider,
        clipboardHistoryProvider,
        desktopNotificationsProvider,
        desktopPowerModesProvider,
        microphonesProvider,
        networkConnectivityProvider;
import 'package:denial_flutter_sdk/system_services.dart'
    show
        BluetoothDeviceInfo,
        BluetoothPairingRequest,
        WifiNetwork;
import 'package:denial_services/caffeine.dart'
    show CaffeineDuration, caffeineProvider;
import 'package:denial_services/night_light.dart' show NightLight;
import 'package:denial_services/shell_pack_helpers.dart'
    show watchEffectiveDisplayBrightness;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'plasma_common.dart';
import 'plasma_theme.dart';

/// Routes the Breeze system tray flyout body to the selected applet tab.
class PlasmaTrayTabBody extends StatelessWidget {
  const PlasmaTrayTabBody({
    required this.tab,
    required this.services,
    required this.output,
    super.key,
  });

  final PlasmaTrayTab tab;
  final ShellServices services;
  final DisplayOutput? output;

  @override
  Widget build(BuildContext context) {
    return switch (tab) {
      PlasmaTrayTab.overview => _OverviewTab(services: services, output: output),
      PlasmaTrayTab.network => const _NetworkTab(),
      PlasmaTrayTab.audio => _AudioTab(services: services),
      PlasmaTrayTab.bluetooth => const _BluetoothTab(),
      PlasmaTrayTab.power => _PowerTab(services: services, output: output),
      PlasmaTrayTab.clipboard => const _ClipboardTab(),
    };
  }
}

String _percent(double value) => '${(value.clamp(0.0, 1.0) * 100).round()}%';

int _wifiBars(int strength) {
  if (strength >= 75) return 3;
  if (strength >= 45) return 2;
  if (strength >= 20) return 1;
  return 0;
}

String _bluetoothSubtitle(BluetoothDeviceInfo d, bool zh) {
  if (d.connected) return zh ? '已连接' : 'Connected';
  if (d.blocked) return zh ? '已屏蔽' : 'Blocked';
  if (d.paired) return zh ? '已配对' : 'Paired';
  return d.address;
}

/// Overview applet: Breeze flat-bordered quick toggles plus volume, display
/// brightness, and media controls.
class _OverviewTab extends ConsumerWidget {
  const _OverviewTab({required this.services, required this.output});

  final ShellServices services;
  final DisplayOutput? output;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final zh = kitIsChinese(context);
    final net = ref.watch(networkConnectivityProvider);
    final bt = ref.watch(bluetoothProvider);
    final airplane = ref.watch(airplaneModeProvider);
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );
    final caffeine = ref.watch(caffeineProvider);
    final media = ref.watch(services.media).value;

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: _QuickToggle(
                icon: net.snapshot.wirelessEnabled
                    ? KitIcons.wifi
                    : KitIcons.wifiSlash,
                label: zh ? 'Wi-Fi' : 'Wi-Fi',
                subtitle: net.snapshot.connectedNetwork?.ssid ??
                    (net.snapshot.wirelessEnabled
                        ? (zh ? '已开启' : 'On')
                        : (zh ? '已关闭' : 'Off')),
                active: net.snapshot.wirelessEnabled,
                busy: net.radioChanging || net.initializing,
                onTap: () => unawaited(
                  ref
                      .read(networkConnectivityProvider.notifier)
                      .toggleWireless(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _QuickToggle(
                icon: KitIcons.bluetooth,
                label: zh ? '蓝牙' : 'Bluetooth',
                subtitle: bt.powered
                    ? (bt.devices.any((d) => d.connected)
                          ? (zh ? '已连接' : 'Connected')
                          : (zh ? '已开启' : 'On'))
                    : (zh ? '已关闭' : 'Off'),
                active: bt.powered,
                busy: bt.powerChanging || bt.initializing,
                onTap: () => unawaited(
                  ref.read(bluetoothProvider.notifier).togglePower(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Expanded(
              child: ValueListenableBuilder<bool>(
                valueListenable: NightLight.enabled,
                builder: (context, enabled, _) => _QuickToggle(
                  icon: enabled ? KitIcons.moonFill : KitIcons.moon,
                  label: zh ? '夜间颜色' : 'Night Color',
                  subtitle: enabled
                      ? '${NightLight.kelvin.value.round()}K'
                      : (zh ? '已关闭' : 'Off'),
                  active: enabled,
                  onTap: () => unawaited(NightLight.toggle()),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _QuickToggle(
                icon: KitIcons.capsuleFill,
                label: zh ? '防休眠' : 'Caffeine',
                subtitle: caffeine.active
                    ? (caffeine.isTimed
                          ? caffeine.formattedRemaining
                          : (zh ? '已开启' : 'On'))
                    : (zh ? '已关闭' : 'Off'),
                active: caffeine.active,
                busy: caffeine.busy,
                onTap: () => unawaited(
                  ref.read(caffeineProvider.notifier).toggle(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Expanded(
              child: _QuickToggle(
                icon: dnd ? KitIcons.bellSlash : KitIcons.bell,
                label: zh ? '勿扰模式' : 'Do Not Disturb',
                subtitle: dnd ? (zh ? '已开启' : 'On') : (zh ? '已关闭' : 'Off'),
                active: dnd,
                onTap: () => ref
                    .read(desktopNotificationsProvider.notifier)
                    .toggleDoNotDisturb(),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _QuickToggle(
                icon: KitIcons.airplane,
                label: zh ? '飞行模式' : 'Airplane Mode',
                subtitle: airplane.enabled
                    ? (zh ? '已开启' : 'On')
                    : (zh ? '已关闭' : 'Off'),
                active: airplane.enabled,
                busy: airplane.busy,
                onTap: () => unawaited(
                  ref.read(airplaneModeProvider.notifier).toggle(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        PlasmaSectionLabel(text: zh ? '声音' : 'Sound'),
        _VolumeControl(services: services),
        const SizedBox(height: 12),
        PlasmaSectionLabel(text: zh ? '亮度' : 'Brightness'),
        _BrightnessControl(output: output),
        if (media != null && media.title.trim().isNotEmpty) ...<Widget>[
          const SizedBox(height: 14),
          PlasmaSectionLabel(text: zh ? '媒体' : 'Media'),
          _MediaCard(services: services, media: media),
        ],
      ],
    );
  }
}

class _QuickToggle extends StatelessWidget {
  const _QuickToggle({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.active,
    required this.onTap,
    this.busy = false,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final bool active;
  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    return PlasmaTappable(
      onTap: busy ? null : onTap,
      radius: PlasmaMetrics.appletRadius,
      selected: active,
      semanticLabel: label,
      builder: (context, hovered, pressed) {
        return AnimatedContainer(
          duration: PlasmaMetrics.fast,
          curve: PlasmaMetrics.curve,
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration: BoxDecoration(
            color: active
                ? c.accentSoft
                : pressed
                ? c.pressed
                : hovered
                ? c.hover
                : const Color(0x00000000),
            borderRadius: BorderRadius.circular(PlasmaMetrics.appletRadius),
            border: Border.all(
              color: active
                  ? c.accent.withValues(alpha: 0.55)
                  : c.cardBorder,
              width: 1,
            ),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: active ? c.accent : c.hover,
                  borderRadius: BorderRadius.circular(4),
                ),
                alignment: Alignment.center,
                child: busy
                    ? Text(
                        '...',
                        style: c.textStyle(
                          size: 9,
                          color: active ? c.onAccent : c.subtext,
                        ),
                      )
                    : BarGlyph(
                        icon,
                        size: 14,
                        color: active ? c.onAccent : c.text,
                      ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: c.textStyle(
                        size: 12,
                        weight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: c.textStyle(size: 10.5, color: c.faint),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Breeze volume slider with mute toggle and percentage.
class _VolumeControl extends ConsumerWidget {
  const _VolumeControl({required this.services});

  final ShellServices services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = PlasmaColors.of(context);
    final zh = kitIsChinese(context);
    final volume = ref.watch(services.volume);
    final muted = ref.watch(services.muted);
    final available = ref.watch(services.volumeAvailable);
    final effective = available ? (muted ? 0.0 : volume) : 0.0;
    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            PlasmaIconButton(
              icon: muted || effective <= 0.001
                  ? KitIcons.speakerSlashFill
                  : KitIcons.volumeUp,
              label: muted ? (zh ? '取消静音' : 'Unmute') : (zh ? '静音' : 'Mute'),
              size: 28,
              iconSize: 15,
              active: muted,
              onTap: available ? () => services.setMuted(!muted) : null,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: PlasmaSlider(
                value: effective,
                enabled: available,
                onChanged: (v) => services.setVolume(v),
                onCommit: (v) => services.commitVolume(v),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 38,
              child: Text(
                available ? _percent(effective) : '--',
                textAlign: TextAlign.right,
                style: c.textStyle(size: 11.5, weight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Breeze brightness slider backed by hardware backlight or compositor
/// software dimming for the active output.
class _BrightnessControl extends ConsumerWidget {
  const _BrightnessControl({required this.output});

  final DisplayOutput? output;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = PlasmaColors.of(context);
    final zh = kitIsChinese(context);
    final handle = watchEffectiveDisplayBrightness(ref, output);
    final level = handle.level;
    return Row(
      children: <Widget>[
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.hover,
            borderRadius: BorderRadius.circular(4),
          ),
          child: BarGlyph(
            level == null ? KitIcons.display : KitIcons.sunMaxFill,
            size: 15,
            color: c.text,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: level == null
              ? Text(
                  zh ? '当前显示器不支持亮度调节' : 'Brightness is unavailable',
                  style: c.textStyle(size: 11, color: c.faint),
                )
              : PlasmaSlider(
                  value: level,
                  onChanged: handle.setLevel,
                  onCommit: handle.commitLevel,
                ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 38,
          child: Text(
            level == null ? '--' : _percent(level),
            textAlign: TextAlign.right,
            style: c.textStyle(size: 11.5, weight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class _MediaCard extends ConsumerWidget {
  const _MediaCard({required this.services, required this.media});

  final ShellServices services;
  final MprisPlaybackState media;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = PlasmaColors.of(context);
    final zh = kitIsChinese(context);
    final commands = ref.watch(services.mediaCommands);
    final playing = media.status == MprisPlaybackStatus.playing;
    final artist = media.artists.join(', ');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: c.hover.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(PlasmaMetrics.appletRadius),
        border: Border.all(color: c.cardBorder, width: 1),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: c.accentSoft,
              borderRadius: BorderRadius.circular(4),
            ),
            alignment: Alignment.center,
            child: BarGlyph(KitIcons.headphones, size: 16, color: c.accent),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  media.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: c.textStyle(size: 12, weight: FontWeight.w600),
                ),
                if (artist.isNotEmpty)
                  Text(
                    artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: c.textStyle(size: 10.5, color: c.faint),
                  ),
              ],
            ),
          ),
          PlasmaIconButton(
            icon: KitIcons.backwardFill,
            label: zh ? '上一曲' : 'Previous',
            size: 28,
            iconSize: 12,
            onTap: media.canGoPrevious
                ? () => unawaited(commands.previous())
                : null,
          ),
          PlasmaIconButton(
            icon: playing ? KitIcons.pauseFill : KitIcons.playFill,
            label: playing ? (zh ? '暂停' : 'Pause') : (zh ? '播放' : 'Play'),
            size: 30,
            iconSize: 14,
            active: playing,
            onTap: () => unawaited(commands.playPause()),
          ),
          PlasmaIconButton(
            icon: KitIcons.forwardFill,
            label: zh ? '下一曲' : 'Next',
            size: 28,
            iconSize: 12,
            onTap: media.canGoNext ? () => unawaited(commands.next()) : null,
          ),
        ],
      ),
    );
  }
}

/// Networks applet: live Wi-Fi radio toggle, scan, and connect / disconnect
/// with an inline Breeze password prompt for secured networks.
class _NetworkTab extends ConsumerStatefulWidget {
  const _NetworkTab();

  @override
  ConsumerState<_NetworkTab> createState() => _NetworkTabState();
}

class _NetworkTabState extends ConsumerState<_NetworkTab> {
  final TextEditingController _password = TextEditingController();
  WifiNetwork? _pending;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _dismissPrompt() {
    setState(() {
      _pending = null;
      _password.clear();
    });
  }

  void _connect(WifiNetwork network) {
    final ctrl = ref.read(networkConnectivityProvider.notifier);
    if (network.security.requiresPassword && !network.saved) {
      setState(() => _pending = network);
      _password.clear();
      return;
    }
    unawaited(ctrl.connect(network).then((_) => _dismissPrompt()));
  }

  void _connectPending(WifiNetwork network) {
    final password = _password.text;
    unawaited(
      ref
          .read(networkConnectivityProvider.notifier)
          .connect(network, password: password)
          .then((_) {
            if (mounted && _pending?.identity == network.identity) {
              _dismissPrompt();
            }
          }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    final zh = kitIsChinese(context);
    final state = ref.watch(networkConnectivityProvider);
    final snap = state.snapshot;
    final ctrl = ref.read(networkConnectivityProvider.notifier);
    final networks = List<WifiNetwork>.of(snap.networks)
      ..sort((a, b) {
        if (a.connected != b.connected) return a.connected ? -1 : 1;
        if (a.saved != b.saved) return a.saved ? -1 : 1;
        return b.strength.compareTo(a.strength);
      });

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 6),
          child: Row(
            children: <Widget>[
              BarGlyph(KitIcons.wifi, size: 15, color: c.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  zh ? '无线网络' : 'Wi-Fi',
                  style: c.textStyle(size: 12.5, weight: FontWeight.w600),
                ),
              ),
              if (state.scanning)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    zh ? '扫描中...' : 'Scanning...',
                    style: c.textStyle(size: 10.5, color: c.faint),
                  ),
                ),
              PlasmaIconButton(
                icon: KitIcons.arrowClockwise,
                label: zh ? '扫描' : 'Scan',
                size: 28,
                iconSize: 14,
                onTap: state.scanning ? null : () => unawaited(ctrl.scan()),
              ),
              const SizedBox(width: 4),
              PlasmaSwitch(
                value: snap.wirelessEnabled,
                label: 'Wi-Fi',
                onChanged: state.radioChanging
                    ? null
                    : (v) => unawaited(ctrl.setWirelessEnabled(v)),
              ),
            ],
          ),
        ),
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: _NoticeBanner(
              text: state.error!,
              icon: KitIcons.wifiWarning,
              color: c.danger,
              actionLabel: zh ? '关闭' : 'Dismiss',
              onAction: ctrl.clearError,
            ),
          ),
        Expanded(
          child: state.initializing
              ? Center(
                  child: Text(
                    zh ? '正在读取网络...' : 'Reading networks...',
                    style: c.textStyle(size: 11.5, color: c.faint),
                  ),
                )
              : !snap.serviceAvailable || !snap.wifiDeviceAvailable
              ? PlasmaEmptyState(
                  icon: KitIcons.wifiSlash,
                  message: zh
                      ? '网络服务或无线网卡不可用'
                      : 'Wi-Fi service or adapter unavailable',
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
                  children: <Widget>[
                    if (_pending != null)
                      _PasswordPrompt(
                        network: _pending!,
                        controller: _password,
                        busy: state.busyNetworks.contains(_pending!.identity),
                        onConnect: () => _connectPending(_pending!),
                        onCancel: _dismissPrompt,
                      ),
                    if (networks.isEmpty)
                      PlasmaEmptyState(
                        icon: KitIcons.wifi,
                        message: zh ? '未发现网络' : 'No networks found',
                      )
                    else
                      for (final n in networks)
                        _NetworkRow(
                          network: n,
                          busy: state.busyNetworks.contains(n.identity),
                          onTap: () {
                            if (n.connected) {
                              unawaited(ctrl.disconnect(n));
                            } else {
                              _connect(n);
                            }
                          },
                          onForget: n.saved && !n.connected
                              ? () => unawaited(ctrl.forget(n))
                              : null,
                        ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner({
    required this.text,
    required this.icon,
    required this.color,
    this.actionLabel,
    this.onAction,
  });

  final String text;
  final IconData icon;
  final Color color;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(PlasmaMetrics.appletRadius),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 1),
      ),
      child: Row(
        children: <Widget>[
          BarGlyph(icon, size: 13, color: color),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: c.textStyle(size: 11, color: c.text),
            ),
          ),
          if (onAction != null && actionLabel != null)
            PlasmaButton(
              label: actionLabel!,
              onTap: onAction,
              height: 24,
            ),
        ],
      ),
    );
  }
}

class _PasswordPrompt extends StatelessWidget {
  const _PasswordPrompt({
    required this.network,
    required this.controller,
    required this.busy,
    required this.onConnect,
    required this.onCancel,
  });

  final WifiNetwork network;
  final TextEditingController controller;
  final bool busy;
  final VoidCallback onConnect;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    final zh = kitIsChinese(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(2, 2, 2, 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: c.hover.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(PlasmaMetrics.controlRadius),
        border: Border.all(color: c.cardBorder, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            zh ? '连接到 ${network.ssid}' : 'Connect to ${network.ssid}',
            style: c.textStyle(size: 12, weight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: KitTextField(
                  controller: controller,
                  hintText: zh ? '输入密码...' : 'Password...',
                  obscureText: true,
                  autofocus: true,
                  leading: BarGlyph(KitIcons.lock, size: 12, color: c.faint),
                  onSubmitted: (_) {
                    if (!busy) onConnect();
                  },
                ),
              ),
              const SizedBox(width: 8),
              PlasmaButton(
                label: busy
                    ? (zh ? '连接中...' : 'Connecting...')
                    : (zh ? '连接' : 'Connect'),
                accent: true,
                onTap: busy ? null : onConnect,
              ),
              const SizedBox(width: 6),
              PlasmaButton(
                label: zh ? '取消' : 'Cancel',
                onTap: busy ? null : onCancel,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NetworkRow extends StatelessWidget {
  const _NetworkRow({
    required this.network,
    required this.busy,
    required this.onTap,
    this.onForget,
  });

  final WifiNetwork network;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback? onForget;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    final zh = kitIsChinese(context);
    final barColor = network.connected ? c.accent : c.subtext;
    final canConnect = network.connected || network.connectable;
    return PlasmaListRow(
      selected: network.connected,
      title: network.ssid,
      subtitle: network.connected
          ? (zh ? '已连接' : 'Connected')
          : network.saved
          ? '${zh ? '已保存' : 'Saved'} / ${network.security.label}'
          : network.security.label,
      leading: WifiGlyph(
        size: 15,
        color: barColor,
        strength: _wifiBars(network.strength),
      ),
      onTap: busy || !canConnect ? null : onTap,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (busy)
            Text(
              zh ? '处理中...' : 'Working...',
              style: c.textStyle(size: 10, color: c.faint),
            )
          else ...<Widget>[
            if (onForget != null)
              PlasmaIconButton(
                icon: KitIcons.trash,
                label: zh ? '忘记网络' : 'Forget network',
                size: 26,
                iconSize: 12,
                onTap: onForget,
              ),
            const SizedBox(width: 4),
            PlasmaButton(
              label: network.connected
                  ? (zh ? '断开' : 'Disconnect')
                  : (zh ? '连接' : 'Connect'),
              accent: !network.connected,
              height: 26,
              onTap: canConnect ? onTap : null,
            ),
          ],
        ],
      ),
    );
  }
}

/// Audio applet: output sinks, master slider and mute, plus microphone level.
class _AudioTab extends ConsumerWidget {
  const _AudioTab({required this.services});

  final ShellServices services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = PlasmaColors.of(context);
    final zh = kitIsChinese(context);
    final devices = ref.watch(audioDevicesProvider);
    final mic = ref.watch(microphonesProvider);

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      children: <Widget>[
        PlasmaSectionLabel(text: zh ? '输出音量' : 'Output Volume'),
        _VolumeControl(services: services),
        const SizedBox(height: 12),
        PlasmaSectionLabel(text: zh ? '输出设备' : 'Output Devices'),
        if (devices.loading && devices.devices.isEmpty)
          PlasmaEmptyState(
            icon: KitIcons.headphones,
            message: zh ? '正在读取音频设备...' : 'Reading audio devices...',
            height: 72,
          )
        else if (devices.devices.isEmpty)
          PlasmaEmptyState(
            icon: KitIcons.headphones,
            message: zh ? '没有可用的输出设备' : 'No output devices',
            height: 72,
          )
        else
          for (final AudioOutputDevice d in devices.devices)
            PlasmaListRow(
              icon: d.active ? KitIcons.headphones : KitIcons.speaker1Fill,
              iconColor: d.active ? c.accent : c.subtext,
              selected: d.active,
              title: d.description.trim().isEmpty ? d.name : d.description,
              subtitle: d.name,
              onTap: d.available && !d.active
                  ? () => ref
                        .read(audioDevicesProvider.notifier)
                        .select(d.name)
                  : null,
              trailing: d.active
                  ? BarGlyph(KitIcons.checkmark, size: 13, color: c.accent)
                  : null,
            ),
        const SizedBox(height: 14),
        PlasmaSectionLabel(text: zh ? '麦克风' : 'Microphone'),
        if (mic == null)
          PlasmaEmptyState(
            icon: KitIcons.speaker3Fill,
            message: zh ? '没有可用的麦克风' : 'No microphone',
            height: 64,
          )
        else
          Row(
            children: <Widget>[
              PlasmaIconButton(
                icon: mic.muted
                    ? KitIcons.speakerSlashFill
                    : KitIcons.speaker3Fill,
                label: mic.muted
                    ? (zh ? '取消麦克风静音' : 'Unmute microphone')
                    : (zh ? '静音麦克风' : 'Mute microphone'),
                size: 28,
                iconSize: 15,
                active: mic.muted,
                onTap: () => ref
                    .read(microphonesProvider.notifier)
                    .setMuted(!mic.muted),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: PlasmaSlider(
                  value: mic.level,
                  onChanged: (v) =>
                      ref.read(microphonesProvider.notifier).setLevel(v),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 38,
                child: Text(
                  mic.muted ? (zh ? '静音' : 'Muted') : _percent(mic.level),
                  textAlign: TextAlign.right,
                  style: c.textStyle(size: 11, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// Bluetooth applet: radio switch, scan, pairing card, and device actions.
class _BluetoothTab extends ConsumerWidget {
  const _BluetoothTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = PlasmaColors.of(context);
    final zh = kitIsChinese(context);
    final state = ref.watch(bluetoothProvider);
    final ctrl = ref.read(bluetoothProvider.notifier);
    final devices = List<BluetoothDeviceInfo>.of(state.devices)
      ..sort((a, b) {
        if (a.connected != b.connected) return a.connected ? -1 : 1;
        if (a.paired != b.paired) return a.paired ? -1 : 1;
        return (b.signalStrength ?? -100).compareTo(a.signalStrength ?? -100);
      });
    final pairing = state.pairingRequest;

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 6),
          child: Row(
            children: <Widget>[
              BarGlyph(KitIcons.bluetooth, size: 15, color: c.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      zh ? '蓝牙' : 'Bluetooth',
                      style: c.textStyle(size: 12.5, weight: FontWeight.w600),
                    ),
                    if (state.adapterName.isNotEmpty)
                      Text(
                        state.adapterName,
                        style: c.textStyle(size: 10, color: c.faint),
                      ),
                  ],
                ),
              ),
              if (state.scanning)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    zh ? '搜索中...' : 'Searching...',
                    style: c.textStyle(size: 10.5, color: c.faint),
                  ),
                ),
              PlasmaIconButton(
                icon: state.scanning ? KitIcons.stopFill : KitIcons.arrowClockwise,
                label: state.scanning
                    ? (zh ? '停止扫描' : 'Stop scan')
                    : (zh ? '扫描' : 'Scan'),
                size: 28,
                iconSize: 13,
                onTap: !state.powered
                    ? null
                    : () => unawaited(
                        state.scanning ? ctrl.stopScan() : ctrl.scan(),
                      ),
              ),
              const SizedBox(width: 4),
              PlasmaSwitch(
                value: state.powered,
                label: zh ? '蓝牙' : 'Bluetooth',
                onChanged: state.powerChanging
                    ? null
                    : (v) => unawaited(ctrl.setPowered(v)),
              ),
            ],
          ),
        ),
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: _NoticeBanner(
              text: state.error!,
              icon: KitIcons.bluetooth,
              color: c.danger,
              actionLabel: zh ? '关闭' : 'Dismiss',
              onAction: ctrl.clearError,
            ),
          ),
        if (pairing != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: _PairingCard(
              request: pairing,
              onAccept: () => ctrl.respondToPairing(accepted: true),
              onReject: () => ctrl.respondToPairing(accepted: false),
            ),
          ),
        Expanded(
          child: !state.available
              ? PlasmaEmptyState(
                  icon: KitIcons.bluetooth,
                  message: zh ? '蓝牙适配器不可用' : 'Bluetooth adapter unavailable',
                )
              : !state.powered
              ? PlasmaEmptyState(
                  icon: KitIcons.bluetooth,
                  message: zh ? '蓝牙已关闭' : 'Bluetooth is off',
                )
              : devices.isEmpty
              ? PlasmaEmptyState(
                  icon: KitIcons.bluetooth,
                  message: zh ? '没有发现蓝牙设备' : 'No Bluetooth devices',
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
                  children: <Widget>[
                    for (final d in devices)
                      PlasmaListRow(
                        icon: KitIcons.bluetooth,
                        iconColor: d.connected ? c.accent : c.subtext,
                        selected: d.connected,
                        title: d.name.trim().isEmpty ? d.address : d.name,
                        subtitle: _bluetoothSubtitle(d, zh),
                        onTap: state.busyDevices.contains(d.objectPath)
                            ? null
                            : () {
                                if (d.paired) {
                                  unawaited(ctrl.toggleConnection(d));
                                } else {
                                  unawaited(ctrl.pair(d));
                                }
                              },
                        trailing: state.busyDevices.contains(d.objectPath)
                            ? Text(
                                zh ? '处理中...' : 'Working...',
                                style: c.textStyle(size: 10, color: c.faint),
                              )
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  if (d.paired)
                                    PlasmaIconButton(
                                      icon: KitIcons.trash,
                                      label: zh ? '移除设备' : 'Remove device',
                                      size: 26,
                                      iconSize: 12,
                                      onTap: () => unawaited(ctrl.remove(d)),
                                    ),
                                  const SizedBox(width: 4),
                                  PlasmaButton(
                                    label: d.connected
                                        ? (zh ? '断开' : 'Disconnect')
                                        : d.paired
                                        ? (zh ? '连接' : 'Connect')
                                        : (zh ? '配对' : 'Pair'),
                                    accent: !d.connected,
                                    height: 26,
                                    onTap: () {
                                      if (d.paired) {
                                        unawaited(ctrl.toggleConnection(d));
                                      } else {
                                        unawaited(ctrl.pair(d));
                                      }
                                    },
                                  ),
                                ],
                              ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _PairingCard extends StatelessWidget {
  const _PairingCard({
    required this.request,
    required this.onAccept,
    required this.onReject,
  });

  final BluetoothPairingRequest request;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    final zh = kitIsChinese(context);
    final code = request.passkey != null
        ? '${request.passkey}'
        : (request.pinCode ?? '');
    final name = request.deviceName.trim().isEmpty
        ? request.address
        : request.deviceName;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: c.accentSoft.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(PlasmaMetrics.controlRadius),
        border: Border.all(color: c.accent.withValues(alpha: 0.45), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            zh ? '配对请求：$name' : 'Pairing request: $name',
            style: c.textStyle(size: 12, weight: FontWeight.w600),
          ),
          if (code.isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              zh ? '验证码 $code' : 'Code $code',
              style: c.textStyle(size: 14, weight: FontWeight.w700, color: c.accent),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              PlasmaButton(label: zh ? '拒绝' : 'Reject', onTap: onReject),
              const SizedBox(width: 6),
              PlasmaButton(
                label: zh ? '接受' : 'Accept',
                accent: true,
                onTap: onAccept,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Power and Brightness applet: display brightness, power profile, Night
/// Color temperature, Caffeine duration, and battery status.
class _PowerTab extends ConsumerWidget {
  const _PowerTab({required this.services, required this.output});

  final ShellServices services;
  final DisplayOutput? output;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final zh = kitIsChinese(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      children: <Widget>[
        PlasmaSectionLabel(text: zh ? '显示器亮度' : 'Display Brightness'),
        _BrightnessControl(output: output),
        const SizedBox(height: 14),
        const _PowerProfileSection(),
        const SizedBox(height: 14),
        const _NightColorSection(),
        const SizedBox(height: 14),
        const _CaffeineSection(),
        const SizedBox(height: 14),
        PlasmaSectionLabel(text: zh ? '电池' : 'Battery'),
        _BatteryCard(services: services),
      ],
    );
  }
}

class _PowerProfileSection extends ConsumerWidget {
  const _PowerProfileSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = PlasmaColors.of(context);
    final zh = kitIsChinese(context);
    final state = ref.watch(desktopPowerModesProvider);
    final ctrl = ref.read(desktopPowerModesProvider.notifier);
    final profiles = <({String id, String label, IconData icon})>[
      (
        id: PowerProfile.powerSave,
        label: zh ? '节能' : 'Power Saver',
        icon: KitIcons.batteryFull,
      ),
      (
        id: PowerProfile.balanced,
        label: zh ? '平衡' : 'Balanced',
        icon: KitIcons.circleHalf,
      ),
      (
        id: PowerProfile.performance,
        label: zh ? '性能' : 'Performance',
        icon: KitIcons.boltFill,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        PlasmaSectionLabel(text: zh ? '电源模式' : 'Power Mode'),
        if (!state.systemAvailable)
          Text(
            zh ? '电源配置文件服务不可用' : 'Power profile service unavailable',
            style: c.textStyle(size: 11, color: c.faint),
          )
        else
          Row(
            children: <Widget>[
              for (var i = 0; i < profiles.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: _ProfileButton(
                    label: profiles[i].label,
                    icon: profiles[i].icon,
                    selected: state.systemProfile == profiles[i].id,
                    busy: state.systemChanging,
                    onTap: () => unawaited(
                      ctrl.selectSystemProfile(profiles[i].id),
                    ),
                  ),
                ),
              ],
            ],
          ),
      ],
    );
  }
}

class _ProfileButton extends StatelessWidget {
  const _ProfileButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.busy,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    return PlasmaTappable(
      onTap: busy ? null : onTap,
      radius: PlasmaMetrics.appletRadius,
      selected: selected,
      semanticLabel: label,
      builder: (context, hovered, pressed) {
        return AnimatedContainer(
          duration: PlasmaMetrics.fast,
          curve: PlasmaMetrics.curve,
          height: 44,
          decoration: BoxDecoration(
            color: selected
                ? c.accentSoft
                : pressed
                ? c.pressed
                : hovered
                ? c.hover
                : const Color(0x00000000),
            borderRadius: BorderRadius.circular(PlasmaMetrics.appletRadius),
            border: Border.all(
              color: selected
                  ? c.accent.withValues(alpha: 0.55)
                  : c.cardBorder,
              width: 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              BarGlyph(icon, size: 14, color: selected ? c.accent : c.text),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: c.textStyle(
                  size: 10,
                  weight: FontWeight.w600,
                  color: selected ? c.accent : c.text,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _NightColorSection extends StatefulWidget {
  const _NightColorSection();

  @override
  State<_NightColorSection> createState() => _NightColorSectionState();
}

class _NightColorSectionState extends State<_NightColorSection> {
  double _kelvin = NightLight.kelvin.value;
  bool _dragging = false;

  void _onKelvin() {
    if (!mounted || _dragging) return;
    final next = NightLight.kelvin.value;
    if ((next - _kelvin).abs() > 0.5) {
      setState(() => _kelvin = next);
    }
  }

  @override
  void initState() {
    super.initState();
    _kelvin = NightLight.kelvin.value;
    NightLight.kelvin.addListener(_onKelvin);
  }

  @override
  void dispose() {
    NightLight.kelvin.removeListener(_onKelvin);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    final zh = kitIsChinese(context);
    final minK = 1500.0;
    final maxK = 6500.0;
    final fraction = ((_kelvin - minK) / (maxK - minK)).clamp(0.0, 1.0);
    return ValueListenableBuilder<bool>(
      valueListenable: NightLight.enabled,
      builder: (context, enabled, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                const SizedBox(width: 2),
                BarGlyph(KitIcons.moonFill, size: 15, color: c.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    zh ? '夜间颜色' : 'Night Color',
                    style: c.textStyle(size: 12.5, weight: FontWeight.w600),
                  ),
                ),
                Text(
                  '${_kelvin.round()}K',
                  style: c.textStyle(size: 11, color: c.faint),
                ),
                const SizedBox(width: 8),
                PlasmaSwitch(
                  value: enabled,
                  label: zh ? '夜间颜色' : 'Night Color',
                  onChanged: (_) => unawaited(NightLight.toggle()),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: <Widget>[
                BarGlyph(KitIcons.flameFill, size: 12, color: c.warning),
                const SizedBox(width: 6),
                Expanded(
                  child: PlasmaSlider(
                    value: fraction,
                    enabled: enabled,
                    onChanged: (v) {
                      _dragging = true;
                      setState(() => _kelvin = minK + v * (maxK - minK));
                    },
                    onCommit: (v) {
                      _dragging = false;
                      final k = (minK + v * (maxK - minK)).clamp(minK, maxK);
                      unawaited(NightLight.setConfig(nextKelvin: k));
                    },
                  ),
                ),
                const SizedBox(width: 6),
                BarGlyph(KitIcons.snowflake, size: 12, color: c.accent),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _CaffeineSection extends ConsumerWidget {
  const _CaffeineSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = PlasmaColors.of(context);
    final zh = kitIsChinese(context);
    final state = ref.watch(caffeineProvider);
    final ctrl = ref.read(caffeineProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            const SizedBox(width: 2),
            BarGlyph(KitIcons.capsuleFill, size: 15, color: c.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    zh ? '防休眠' : 'Caffeine',
                    style: c.textStyle(size: 12.5, weight: FontWeight.w600),
                  ),
                  Text(
                    state.active
                        ? (state.isTimed
                              ? (zh
                                    ? '剩余 ${state.formattedRemaining}'
                                    : '${state.formattedRemaining} left')
                              : (zh ? '无限期保持唤醒' : 'Keeping awake'))
                        : (zh ? '保持屏幕与系统唤醒' : 'Keep the system awake'),
                    style: c.textStyle(size: 10.5, color: c.faint),
                  ),
                ],
              ),
            ),
            PlasmaSwitch(
              value: state.active,
              label: zh ? '防休眠' : 'Caffeine',
              onChanged: state.busy ? null : (_) => unawaited(ctrl.toggle()),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            for (final preset in CaffeineDuration.presets) ...<Widget>[
              if (preset != CaffeineDuration.presets.first)
                const SizedBox(width: 6),
              Expanded(
                child: PlasmaButton(
                  label: preset == CaffeineDuration.indefinite
                      ? (zh ? '无限' : 'Forever')
                      : preset.label,
                  accent: state.selectedPreset == preset,
                  height: 26,
                  onTap: state.busy
                      ? null
                      : () => unawaited(ctrl.setDuration(preset)),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _BatteryCard extends ConsumerWidget {
  const _BatteryCard({required this.services});

  final ShellServices services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = PlasmaColors.of(context);
    final zh = kitIsChinese(context);
    final battery = ref.watch(services.battery);
    final capacity = battery.capacity;
    final fraction = capacity == null ? 0.0 : (capacity / 100).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: c.hover.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(PlasmaMetrics.appletRadius),
        border: Border.all(color: c.cardBorder, width: 1),
      ),
      child: Row(
        children: <Widget>[
          BarGlyph(
            battery.charging
                ? KitIcons.boltFill
                : capacity != null && capacity >= 50
                ? KitIcons.batteryFull
                : capacity != null && capacity >= 20
                ? KitIcons.battery75
                : KitIcons.batteryEmpty,
            size: 18,
            color: battery.charging ? c.accent : c.text,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  capacity == null
                      ? (zh ? '未检测到电池' : 'No battery detected')
                      : (battery.charging
                            ? (zh ? '$capacity% 充电中' : '$capacity% charging')
                            : '$capacity%'),
                  style: c.textStyle(size: 12, weight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: SizedBox(
                    height: PlasmaMetrics.sliderTrackHeight,
                    child: Stack(
                      children: <Widget>[
                        Container(color: c.outline.withValues(alpha: 0.55)),
                        FractionallySizedBox(
                          widthFactor: fraction,
                          child: Container(
                            color: battery.charging ? c.accent : c.success,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Clipboard applet: searchable history with activate, pin, delete, clear,
/// and pause controls from the live clipboard provider.
class _ClipboardTab extends ConsumerStatefulWidget {
  const _ClipboardTab();

  @override
  ConsumerState<_ClipboardTab> createState() => _ClipboardTabState();
}

class _ClipboardTabState extends ConsumerState<_ClipboardTab> {
  final TextEditingController _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    final zh = kitIsChinese(context);
    final state = ref.watch(clipboardHistoryProvider);
    final ctrl = ref.read(clipboardHistoryProvider.notifier);
    final paused = state.snapshot?.paused ?? false;
    final entries = state.entries;

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Row(
            children: <Widget>[
              Expanded(
                child: KitTextField(
                  controller: _query,
                  hintText: zh ? '搜索剪贴板...' : 'Search clipboard...',
                  showClearButton: true,
                  leading: BarGlyph(KitIcons.search, size: 12, color: c.faint),
                  onChanged: (v) => ctrl.setQuery(v),
                ),
              ),
              const SizedBox(width: 6),
              PlasmaIconButton(
                icon: paused ? KitIcons.playFill : KitIcons.pauseFill,
                label: paused
                    ? (zh ? '恢复历史记录' : 'Resume history')
                    : (zh ? '暂停历史记录' : 'Pause history'),
                size: 28,
                iconSize: 13,
                active: paused,
                onTap: () => unawaited(ctrl.setPaused(paused: !paused)),
              ),
              const SizedBox(width: 2),
              PlasmaIconButton(
                icon: KitIcons.arrowClockwise,
                label: zh ? '刷新历史' : 'Refresh history',
                size: 28,
                iconSize: 13,
                onTap: () => unawaited(ctrl.refresh()),
              ),
              const SizedBox(width: 2),
              PlasmaIconButton(
                icon: KitIcons.trash,
                label: zh ? '清除历史' : 'Clear history',
                size: 28,
                iconSize: 13,
                onTap: entries.isEmpty || state.clearing
                    ? null
                    : () => unawaited(ctrl.clear()),
              ),
            ],
          ),
        ),
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: _NoticeBanner(
              text: '${state.error}',
              icon: KitIcons.clipboard,
              color: c.danger,
            ),
          ),
        Expanded(
          child: state.loading && entries.isEmpty
              ? Center(
                  child: Text(
                    zh ? '正在读取剪贴板...' : 'Reading clipboard...',
                    style: c.textStyle(size: 11.5, color: c.faint),
                  ),
                )
              : entries.isEmpty
              ? PlasmaEmptyState(
                  icon: KitIcons.clipboard,
                  message: zh ? '剪贴板历史为空' : 'Clipboard history is empty',
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
                  children: <Widget>[
                    for (final e in entries)
                      _ClipboardRow(
                        entry: e,
                        busy: state.busyItemIds.contains(e.id),
                        onActivate: () => unawaited(ctrl.activate(e.id)),
                        onPin: () => unawaited(
                          ctrl.setPinned(e.id, pinned: !e.pinned),
                        ),
                        onDelete: () => unawaited(ctrl.delete(e.id)),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _ClipboardRow extends StatelessWidget {
  const _ClipboardRow({
    required this.entry,
    required this.busy,
    required this.onActivate,
    required this.onPin,
    required this.onDelete,
  });

  final ClipboardHistoryEntry entry;
  final bool busy;
  final VoidCallback onActivate;
  final VoidCallback onPin;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    final zh = kitIsChinese(context);
    final preview = entry.preview.replaceAll('\n', ' ').trim();
    final title = preview.isEmpty
        ? (entry.isImage
              ? (zh ? '图片 ${entry.width}x${entry.height}' : 'Image ${entry.width}x${entry.height}')
              : (zh ? '空剪贴板项目' : 'Empty clipboard item'))
        : preview;
    final source = entry.sourceTitle.trim().isNotEmpty
        ? entry.sourceTitle.trim()
        : (entry.sourceAppId.trim().isNotEmpty
              ? entry.sourceAppId.trim()
              : (zh ? '剪贴板' : 'Clipboard'));
    return PlasmaListRow(
      icon: entry.isImage ? KitIcons.photo : KitIcons.doc,
      iconColor: entry.active ? c.accent : c.subtext,
      selected: entry.active,
      title: title,
      subtitle:
          '$source / ${plasmaRelativeTime(entry.capturedAt.millisecondsSinceEpoch)}',
      onTap: busy ? null : onActivate,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          PlasmaIconButton(
            icon: KitIcons.lockFill,
            label: entry.pinned
                ? (zh ? '取消固定' : 'Unpin item')
                : (zh ? '固定项目' : 'Pin item'),
            size: 26,
            iconSize: 12,
            active: entry.pinned,
            onTap: busy ? null : onPin,
          ),
          PlasmaIconButton(
            icon: KitIcons.xmark,
            label: zh ? '删除项目' : 'Delete item',
            size: 26,
            iconSize: 12,
            onTap: busy ? null : onDelete,
          ),
        ],
      ),
    );
  }
}
