import 'dart:async';

import 'package:denial_design/kit_glyphs.dart' show WifiGlyph;
import 'package:denial_design/kit_icons.dart' show BarGlyph, BarIcons, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show
        appAudioProvider,
        audioDevicesProvider,
        bluetoothProvider,
        desktopNotificationsProvider,
        desktopPowerModesProvider,
        displayLayoutProvider,
        microphonesProvider,
        networkConnectivityProvider,
        shellControllerProvider,
        upowerProvider;
import 'package:denial_flutter_sdk/system_services.dart' show PowerProfile;
import 'package:denial_services/caffeine.dart' show CaffeineDuration, caffeineProvider;
import 'package:denial_services/detached_run.dart' show runDetached;
import 'package:denial_services/night_light.dart' show NightLight;
import 'package:denial_services/signal.dart' show wifiSignalArcs;
import 'package:denial_services/vpn_service.dart'
    show VpnSnapshot, connectVpnProfile, disconnectVpnProfile, probeVpnStatus;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_topbar_ui/native_pack_helpers.dart';
import 'dux_cc_details_extra.dart';
import 'dux_cc_primitives.dart';
import 'dux_theme.dart';

/// 1:1 translation of `Modules/ControlCenter/Components/CcDetailBand.qml` and
/// `Modules/ControlCenter/Details/{Network,Bluetooth,AudioOutput,AudioInput,
/// DiskUsage,DoNotDisturb,IdleInhibitor,RunningApps}Detail.qml`.
///
/// Renders directly inside the Control Center sheet below the expanded tile's
/// row, with smooth collapse/expand animation and real system backends.
class DuxCcDetailBand extends StatelessWidget {
  const DuxCcDetailBand({
    required this.section,
    required this.services,
    required this.onClose,
    super.key,
  });

  final String section;
  final ShellServices services;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final title = switch (section) {
      'wifi' => zh ? '无线网络' : 'Wi-Fi Networks',
      'bluetooth' => zh ? '蓝牙设备' : 'Bluetooth Devices',
      'audioOutput' => zh ? '音频输出' : 'Audio Output',
      'audioInput' => zh ? '音频输入' : 'Audio Input',
      'diskUsage' => zh ? '磁盘空间' : 'Disk Usage',
      'doNotDisturb' => zh ? '勿扰模式' : 'Do Not Disturb',
      'idleInhibitor' => zh ? '保持唤醒' : 'Keep Awake',
      'battery' => zh ? '电池与电源模式' : 'Battery & Power',
      'vpn' => 'VPN',
      'brightness' => zh ? '显示器与色温' : 'Displays & Night Light',
      'runningApps' => zh ? '运行中的窗口' : 'Running Windows',
      _ => section,
    };

    final Widget body = switch (section) {
      'wifi' => const _DuxNetworkDetail(),
      'bluetooth' => const _DuxBluetoothDetail(),
      'audioOutput' => _DuxAudioOutputDetail(services: services),
      'audioInput' => const _DuxAudioInputDetail(),
      'diskUsage' => const _DuxDiskUsageDetail(),
      'doNotDisturb' => const _DuxDndDetail(),
      'idleInhibitor' => const _DuxIdleInhibitorDetail(),
      'battery' => _DuxBatteryDetail(services: services),
      'vpn' => const _DuxVpnDetail(),
      'brightness' => const _DuxBrightnessDetail(),
      'runningApps' => _DuxRunningAppsDetail(services: services),
      _ => const SizedBox.shrink(),
    };

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.popoutCardBg.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(DuxCcMetrics.detailBandRadius),
        border: Border.all(color: c.primary.withValues(alpha: 0.35)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: c.text,
                  decoration: TextDecoration.none,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: onClose,
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: c.text.withValues(alpha: 0.08),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: BarGlyph(KitIcons.xmark, size: 11, color: c.textMuted),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 240),
            child: SingleChildScrollView(child: body),
          ),
        ],
      ),
    );
  }
}

// ── 1. NetworkDetail.qml ────────────────────────────────────────────────────

class _DuxNetworkDetail extends ConsumerStatefulWidget {
  const _DuxNetworkDetail();

  @override
  ConsumerState<_DuxNetworkDetail> createState() => _DuxNetworkDetailState();
}

class _DuxNetworkDetailState extends ConsumerState<_DuxNetworkDetail> {
  String? _passwordSsid;
  String? _qrSsid;

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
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
        Row(
          children: <Widget>[
            _duxActionChip(
              c,
              label: enabled ? (zh ? '关闭 Wi-Fi' : 'Turn Off') : (zh ? '开启 Wi-Fi' : 'Turn On'),
              active: enabled,
              onTap: () => ctrl.setWirelessEnabled(!enabled),
            ),
            const SizedBox(width: 8),
            _duxActionChip(
              c,
              label: state.scanning
                  ? (zh ? '扫描中...' : 'Scanning...')
                  : (zh ? '重新扫描' : 'Rescan'),
              active: false,
              onTap: state.scanning ? () {} : ctrl.scan,
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (!enabled)
          _duxEmptyNote(c, zh ? 'Wi-Fi 已关闭' : 'Wi-Fi is turned off')
        else if (networks.isEmpty)
          _duxEmptyNote(c, zh ? '附近未发现网络' : 'No networks found')
        else
          for (final net in networks.take(8)) ...<Widget>[
            _duxListRow(
              c,
              leading: WifiGlyph(
                size: 14,
                strength: wifiSignalArcs(net.strength),
                color: net.connected ? c.onPrimary : c.text,
              ),
              title: net.ssid,
              subtitle: net.connected
                  ? (zh ? '已连接 (${net.strength}%)' : 'Connected (${net.strength}%)')
                  : '${net.strength}%',
              active: net.connected,
              busy: state.busyNetworks.contains(net.identity),
              trailing: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() {
                  if (net.connected) {
                    _qrSsid = _qrSsid == net.ssid ? null : net.ssid;
                    _passwordSsid = null;
                  } else {
                    _passwordSsid =
                        _passwordSsid == net.ssid ? null : net.ssid;
                    _qrSsid = null;
                  }
                }),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Text(
                    net.connected
                        ? (zh ? '二维码' : 'QR')
                        : (zh ? '密码' : 'Key'),
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: net.connected ? c.onPrimary : c.primary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
              onTap: () {
                if (net.connected) {
                  ctrl.disconnect(net);
                } else {
                  ctrl.connect(net);
                }
              },
            ),
            if (_passwordSsid == net.ssid)
              DuxWifiConnectForm(
                ssid: net.ssid,
                onDone: () => setState(() => _passwordSsid = null),
              ),
            if (_qrSsid == net.ssid) DuxWifiShareCard(ssid: net.ssid),
          ],
      ],
    );
  }
}

// ── 2. BluetoothDetail.qml ──────────────────────────────────────────────────

class _DuxBluetoothDetail extends ConsumerWidget {
  const _DuxBluetoothDetail();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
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
        Row(
          children: <Widget>[
            _duxActionChip(
              c,
              label: powered ? (zh ? '关闭蓝牙' : 'Turn Off') : (zh ? '开启蓝牙' : 'Turn On'),
              active: powered,
              onTap: state.available ? ctrl.togglePower : () {},
            ),
            const SizedBox(width: 8),
            _duxActionChip(
              c,
              label: state.scanning
                  ? (zh ? '扫描中...' : 'Scanning...')
                  : (zh ? '扫描设备' : 'Scan'),
              active: false,
              onTap: (!powered || state.scanning) ? () {} : ctrl.scan,
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (!powered)
          _duxEmptyNote(c, zh ? '蓝牙已关闭' : 'Bluetooth is turned off')
        else if (devices.isEmpty)
          _duxEmptyNote(c, zh ? '未发现蓝牙设备' : 'No Bluetooth devices')
        else
          for (final dev in devices.take(8))
            _duxListRow(
              c,
              leading: BarGlyph(
                BarIcons.bluetooth,
                size: 14,
                color: dev.connected ? c.onPrimary : c.text,
              ),
              title: dev.name,
              subtitle: dev.connected
                  ? (zh ? '已连接' : 'Connected')
                  : (dev.paired
                        ? (zh ? '已配对' : 'Paired')
                        : (zh ? '可连接' : 'Available')),
              active: dev.connected,
              busy: state.busyDevices.contains(dev.objectPath),
              onTap: () => ctrl.toggleConnection(dev),
            ),
        if (powered && devices.any((d) => d.connected))
          const DuxPactlCardProfiles(bluetoothOnly: true),
      ],
    );
  }
}

// ── 3. AudioOutputDetail.qml ────────────────────────────────────────────────

class _DuxAudioOutputDetail extends ConsumerWidget {
  const _DuxAudioOutputDetail({required this.services});

  final ShellServices services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final devices = ref
        .watch(audioDevicesProvider)
        .devices
        .where((d) => d.available || d.active)
        .toList();
    final streams = ref.watch(appAudioProvider.select((s) => s.streams));
    final appAudioCtrl = ref.read(appAudioProvider.notifier);

    if (devices.isEmpty && streams.isEmpty) {
      return _duxEmptyNote(c, zh ? '未检测到音频输出设备' : 'No audio output devices');
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final dev in devices)
          _duxListRow(
            c,
            leading: BarGlyph(
              BarIcons.volumeUp,
              size: 14,
              color: dev.active ? c.onPrimary : c.text,
            ),
            title: dev.description.isNotEmpty ? dev.description : dev.name,
            subtitle: dev.active ? (zh ? '当前输出' : 'Active output') : '',
            active: dev.active,
            onTap: dev.active
                ? null
                : () => ref.read(audioDevicesProvider.notifier).select(dev.name),
          ),
        const DuxPactlCardProfiles(bluetoothOnly: false),
        if (streams.isNotEmpty) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            zh ? '应用音量' : 'Applications',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: c.textMuted,
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(height: 6),
          for (final stream in streams.take(6)) ...<Widget>[
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      SizedBox.square(
                        dimension: 14,
                        child: services.buildApplicationIcon(
                          context,
                          stream.appId,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          stream.name.isNotEmpty ? stream.name : stream.appId,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: c.text,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  DuxCcSliderRow(
                    icon: stream.muted
                        ? BarIcons.speakerSlashFill
                        : BarIcons.volumeUp,
                    value: stream.level.clamp(0.0, 1.0),
                    muted: stream.muted,
                    label: stream.name,
                    onIconTap: () =>
                        appAudioCtrl.setMuted(stream.id, !stream.muted),
                    onChanged: (v) {
                      if (stream.muted && v > 0.001) {
                        appAudioCtrl.setMuted(stream.id, false);
                      }
                      appAudioCtrl.setVolume(stream.id, v);
                    },
                    onCommit: (v) => appAudioCtrl.commitVolume(stream.id, v),
                  ),
                ],
              ),
            ),
          ],
        ],
      ],
    );
  }
}

// ── 4. AudioInputDetail.qml ─────────────────────────────────────────────────

class _DuxAudioInputDetail extends ConsumerWidget {
  const _DuxAudioInputDetail();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final mic = ref.watch(microphonesProvider);
    final ctrl = ref.read(microphonesProvider.notifier);
    final devices =
        mic?.devices.where((d) => d.available || d.active).toList() ?? const [];
    final level = (mic?.level ?? 0.0).clamp(0.0, 1.0);
    final muted = mic?.muted ?? false;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        DuxCcSliderRow(
          icon: muted ? BarIcons.speakerSlashFill : KitIcons.speaker1Fill,
          value: level,
          label: zh ? '麦克风音量' : 'Microphone',
          muted: muted,
          onIconTap: () => ctrl.setMuted(!muted),
          onChanged: (v) {
            if (muted && v > 0.001) ctrl.setMuted(false);
            ctrl.setLevel(v);
          },
          onCommit: ctrl.setLevel,
        ),
        const SizedBox(height: 8),
        if (devices.isEmpty)
          _duxEmptyNote(c, zh ? '未检测到输入设备' : 'No audio input devices')
        else
          for (final dev in devices)
            _duxListRow(
              c,
              leading: BarGlyph(
                KitIcons.speaker1Fill,
                size: 14,
                color: dev.active ? c.onPrimary : c.text,
              ),
              title: dev.description.isNotEmpty ? dev.description : dev.name,
              subtitle: dev.active ? (zh ? '当前输入' : 'Active input') : '',
              active: dev.active,
              onTap: dev.active ? null : () => ctrl.select(dev),
            ),
      ],
    );
  }
}

// ── 5. DiskUsageDetail.qml ──────────────────────────────────────────────────

class _DiskMountInfo {
  const _DiskMountInfo({
    required this.mount,
    required this.fsType,
    required this.usedGb,
    required this.totalGb,
    required this.ratio,
  });

  final String mount;
  final String fsType;
  final double usedGb;
  final double totalGb;
  final double ratio;
}

class _DuxDiskUsageDetail extends StatefulWidget {
  const _DuxDiskUsageDetail();

  @override
  State<_DuxDiskUsageDetail> createState() => _DuxDiskUsageDetailState();
}

class _DuxDiskUsageDetailState extends State<_DuxDiskUsageDetail> {
  List<_DiskMountInfo> _mounts = const <_DiskMountInfo>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final res = await runDetached('df', const <String>['-B1', '-P', '-T']);
    final parsed = <_DiskMountInfo>[];
    if (res.exitCode == 0) {
      final seen = <String>{};
      for (final line in res.stdout.split('\n').skip(1)) {
        final parts = line.trim().split(RegExp(r'\s+'));
        if (parts.length < 7) continue;
        final fsType = parts[1];
        if (const <String>{
          'tmpfs',
          'devtmpfs',
          'squashfs',
          'overlay',
          'efivarfs',
        }.contains(fsType)) {
          continue;
        }
        final total = double.tryParse(parts[2]) ?? 0;
        final used = double.tryParse(parts[3]) ?? 0;
        final mount = parts[6];
        if (total <= 0 || !seen.add(mount)) continue;
        parsed.add(
          _DiskMountInfo(
            mount: mount,
            fsType: fsType,
            usedGb: used / 1073741824.0,
            totalGb: total / 1073741824.0,
            ratio: (used / total).clamp(0.0, 1.0),
          ),
        );
      }
    }
    if (mounted) {
      setState(() {
        _mounts = parsed;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    if (_loading) {
      return _duxEmptyNote(c, zh ? '正在读取磁盘信息...' : 'Reading disk mounts...');
    }
    if (_mounts.isEmpty) {
      return _duxEmptyNote(c, zh ? '未找到磁盘挂载点' : 'No disk mounts found');
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final m in _mounts.take(6)) ...<Widget>[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.popoutBg.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.popoutBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Text(
                        m.mount,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: c.text,
                          decoration: TextDecoration.none,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        m.fsType,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: c.textMuted,
                          decoration: TextDecoration.none,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${m.usedGb.toStringAsFixed(1)} / ${m.totalGb.toStringAsFixed(1)} GB (${(m.ratio * 100).round()}%)',
                        style: TextStyle(
                          fontSize: 11,
                          color: c.textMuted,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Container(
                    height: 6,
                    decoration: BoxDecoration(
                      color: c.text.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: m.ratio,
                      child: Container(
                        color: m.ratio >= 0.90
                            ? c.danger
                            : (m.ratio >= 0.75 ? c.warning : c.primary),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ── 6. DoNotDisturbDetail.qml (with DndPresets timer) ───────────────────────

class _DuxDndDetail extends ConsumerStatefulWidget {
  const _DuxDndDetail();

  @override
  ConsumerState<_DuxDndDetail> createState() => _DuxDndDetailState();
}

class _DuxDndDetailState extends ConsumerState<_DuxDndDetail> {
  static Timer? _dndAutoClearTimer;
  static String? _activePresetLabel;

  void _applyPreset(Duration? duration, String label) {
    _dndAutoClearTimer?.cancel();
    _dndAutoClearTimer = null;
    final notifier = ref.read(desktopNotificationsProvider.notifier);
    if (!ref.read(desktopNotificationsProvider).doNotDisturb) {
      notifier.toggleDoNotDisturb();
    }
    _activePresetLabel = label;
    if (duration != null) {
      _dndAutoClearTimer = Timer(duration, () {
        _activePresetLabel = null;
        if (ref.read(desktopNotificationsProvider).doNotDisturb) {
          ref.read(desktopNotificationsProvider.notifier).toggleDoNotDisturb();
        }
      });
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );
    final presets = <(String, Duration?)>[
      (zh ? '30 分钟' : '30m', const Duration(minutes: 30)),
      (zh ? '1 小时' : '1h', const Duration(hours: 1)),
      (zh ? '2 小时' : '2h', const Duration(hours: 2)),
      (zh ? '直到手动关闭' : 'Always', null),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final (label, dur) in presets)
              _duxActionChip(
                c,
                label: label,
                active: dnd && _activePresetLabel == label,
                onTap: () => _applyPreset(dur, label),
              ),
            if (dnd)
              _duxActionChip(
                c,
                label: zh ? '立即关闭' : 'Turn Off',
                active: false,
                onTap: () {
                  _dndAutoClearTimer?.cancel();
                  _dndAutoClearTimer = null;
                  _activePresetLabel = null;
                  ref
                      .read(desktopNotificationsProvider.notifier)
                      .toggleDoNotDisturb();
                  setState(() {});
                },
              ),
          ],
        ),
      ],
    );
  }
}

// ── 7. IdleInhibitorDetail.qml (Caffeine duration presets) ──────────────────

class _DuxIdleInhibitorDetail extends ConsumerWidget {
  const _DuxIdleInhibitorDetail();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final state = ref.watch(caffeineProvider);
    final ctrl = ref.read(caffeineProvider.notifier);

    String presetLabel(CaffeineDuration p) => switch (p) {
      CaffeineDuration.fifteenMinutes => zh ? '15 分钟' : '15m',
      CaffeineDuration.thirtyMinutes => zh ? '30 分钟' : '30m',
      CaffeineDuration.oneHour => zh ? '1 小时' : '1h',
      CaffeineDuration.indefinite => zh ? '持续保持' : 'Indefinite',
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (state.active)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              zh
                  ? '保持唤醒已开启 (${state.formattedRemaining})'
                  : 'Keep Awake active (${state.formattedRemaining})',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: c.primary,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final preset in CaffeineDuration.presets)
              _duxActionChip(
                c,
                label: presetLabel(preset),
                active: state.active && state.selectedPreset == preset,
                onTap: () => unawaited(ctrl.enable(preset: preset)),
              ),
            if (state.active)
              _duxActionChip(
                c,
                label: zh ? '停止' : 'Stop',
                active: false,
                onTap: () => unawaited(ctrl.disable()),
              ),
          ],
        ),
      ],
    );
  }
}

// ── 8. RunningAppsDetail.qml ────────────────────────────────────────────────

class _DuxRunningAppsDetail extends ConsumerWidget {
  const _DuxRunningAppsDetail({required this.services});

  final ShellServices services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final windows = ref.watch(shellControllerProvider.select((s) => s.windows));
    final fgId = ref.watch(
      shellControllerProvider.select((s) => s.foregroundWindow?.windowId),
    );

    if (windows.isEmpty) {
      return _duxEmptyNote(c, zh ? '当前没有运行中的窗口' : 'No running windows');
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final win in windows) ...<Widget>[
          _duxListRow(
            c,
            leading: BarGlyph(
              KitIcons.macwindow,
              size: 14,
              color: win.windowId == fgId ? c.onPrimary : c.text,
            ),
            title: win.title.isNotEmpty ? win.title : win.appId,
            subtitle: win.appId,
            active: win.windowId == fgId,
            trailing: GestureDetector(
              onTap: () =>
                  ref.read(shellControllerProvider.notifier).closeWindow(win),
              child: BarGlyph(
                KitIcons.xmark,
                size: 11,
                color: win.windowId == fgId ? c.onPrimary : c.danger,
              ),
            ),
            onTap: () => services.activateWindow(win.windowId),
          ),
        ],
      ],
    );
  }
}

// ── 9. BatteryDetail.qml (Battery & Power Profile) ──────────────────────────

class _DuxBatteryDetail extends ConsumerWidget {
  const _DuxBatteryDetail({required this.services});

  final ShellServices services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final bat = ref.watch(services.battery);
    final plugged = ref.watch(
      upowerProvider.select((s) => s.snapshot?.onBattery == false),
    );
    final power = ref.watch(desktopPowerModesProvider);
    final ctrl = ref.read(desktopPowerModesProvider.notifier);
    final cap = bat.capacity ?? 0;
    final charging = bat.charging || bat.held || plugged;
    final profiles = <(String, String)>[
      (PowerProfile.powerSave, zh ? '省电' : 'Power Saver'),
      (PowerProfile.balanced, zh ? '平衡' : 'Balanced'),
      (PowerProfile.performance, zh ? '性能' : 'Performance'),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              charging
                  ? (zh ? '已接通电源' : 'Plugged in')
                  : (zh ? '使用电池供电' : 'On battery'),
              style: TextStyle(
                fontSize: 12,
                color: c.textMuted,
                decoration: TextDecoration.none,
              ),
            ),
            const Spacer(),
            Text(
              '$cap%',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: c.primary,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (power.systemAvailable)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final (id, label) in profiles)
                _duxActionChip(
                  c,
                  label: label,
                  active: power.systemProfile == id,
                  onTap: power.systemChanging
                      ? () {}
                      : () => unawaited(ctrl.selectSystemProfile(id)),
                ),
            ],
          )
        else
          _duxEmptyNote(
            c,
            zh ? '系统未提供电源性能档位服务' : 'Power profiles daemon unavailable',
          ),
      ],
    );
  }
}

// ── 10. VpnDetailContent.qml (NM VPN / Tailscale / WireGuard) ───────────────

class _DuxVpnDetail extends StatefulWidget {
  const _DuxVpnDetail();

  @override
  State<_DuxVpnDetail> createState() => _DuxVpnDetailState();
}

class _DuxVpnDetailState extends State<_DuxVpnDetail> {
  VpnSnapshot _snap = const VpnSnapshot();
  bool _loading = true;
  String? _busyName;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final res = await probeVpnStatus();
    if (mounted) {
      setState(() {
        _snap = res;
        _loading = false;
      });
    }
  }

  Future<void> _toggle(dynamic conn) async {
    setState(() => _busyName = conn.name as String);
    if (conn.active as bool) {
      await disconnectVpnProfile(
        name: conn.name as String,
        kind: conn.kind as String,
        managedByNm: conn.managedByNm as bool,
      );
    } else {
      await connectVpnProfile(
        name: conn.name as String,
        kind: conn.kind as String,
        managedByNm: conn.managedByNm as bool,
      );
    }
    await _refresh();
    if (mounted) setState(() => _busyName = null);
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    if (_loading) {
      return _duxEmptyNote(c, zh ? '正在探测 VPN 与 Tailscale...' : 'Probing VPNs...');
    }
    if (_snap.connections.isEmpty) {
      return _duxEmptyNote(
        c,
        zh ? '未配置 NetworkManager VPN / Tailscale / WireGuard' : 'No VPN profiles found',
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final conn in _snap.connections)
          _duxListRow(
            c,
            leading: BarGlyph(
              KitIcons.lockShieldFill,
              size: 14,
              color: conn.active ? c.onPrimary : c.text,
            ),
            title: conn.name,
            subtitle:
                '${conn.kind}${conn.detail.isNotEmpty ? ' - ${conn.detail}' : ''}',
            active: conn.active,
            busy: _busyName == conn.name,
            onTap: () => unawaited(_toggle(conn)),
          ),
      ],
    );
  }
}

// ── Shared Dux Detail Band Row / Chip helpers ───────────────────────────────

Widget _duxActionChip(
  DuxThemeColors c, {
  required String label,
  required bool active,
  required VoidCallback onTap,
}) {
  return GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: active ? c.primary : c.popoutBg.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: active ? c.primary : c.popoutBorder,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: active ? c.onPrimary : c.text,
          decoration: TextDecoration.none,
        ),
      ),
    ),
  );
}

Widget _duxListRow(
  DuxThemeColors c, {
  required Widget leading,
  required String title,
  required String subtitle,
  required bool active,
  bool busy = false,
  Widget? trailing,
  VoidCallback? onTap,
}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: GestureDetector(
      onTap: busy ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: active
              ? c.primary
              : c.popoutBg.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? c.primary : c.popoutBorder,
          ),
        ),
        child: Row(
          children: <Widget>[
            leading,
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: active ? c.onPrimary : c.text,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: active
                            ? c.onPrimary.withValues(alpha: 0.78)
                            : c.textMuted,
                        decoration: TextDecoration.none,
                      ),
                    ),
                ],
              ),
            ),
            if (trailing != null) ...<Widget>[
              const SizedBox(width: 8),
              trailing,
            ] else if (busy) ...<Widget>[
              const SizedBox(width: 8),
              Text(
                '...',
                style: TextStyle(
                  fontSize: 11,
                  color: active ? c.onPrimary : c.textMuted,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

Widget _duxEmptyNote(DuxThemeColors c, String text) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Center(
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          color: c.textMuted,
          decoration: TextDecoration.none,
        ),
      ),
    ),
  );
}

// ── 11. BrightnessDetail.qml (Per-monitor brightness & Night Light) ─────────

class _DuxBrightnessDetail extends ConsumerWidget {
  const _DuxBrightnessDetail();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final outputs = ref.watch(displayLayoutProvider)?.outputs ?? const [];
    final kelvinPresets = <double>[3200, 4000, 4800, 5600];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (outputs.isEmpty)
          _duxEmptyNote(c, zh ? '未检测到显示器' : 'No displays detected')
        else
          for (final out in outputs) ...<Widget>[
            Builder(
              builder: (ctx) {
                final br = watchEffectiveDisplayBrightness(ref, out);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              out.name,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: c.text,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                          Text(
                            br.isSoftwareDimming
                                ? (zh ? '软件调光' : 'Software')
                                : (zh ? '背光' : 'Backlight'),
                            style: TextStyle(
                              fontSize: 10,
                              color: c.textMuted,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      DuxCcSliderRow(
                        icon: KitIcons.sunMaxFill,
                        value: br.level ?? 0.5,
                        enabled: br.level != null,
                        label: out.name,
                        onChanged: br.setLevel,
                        onCommit: br.commitLevel,
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        const SizedBox(height: 4),
        ValueListenableBuilder<bool>(
          valueListenable: NightLight.enabled,
          builder: (ctx, nlOn, _) => ValueListenableBuilder<double>(
            valueListenable: NightLight.kelvin,
            builder: (ctx2, k, _) => Row(
              children: <Widget>[
                _duxActionChip(
                  c,
                  label: nlOn
                      ? (zh ? '夜览 ${k.round()}K' : 'Night ${k.round()}K')
                      : (zh ? '开启夜览' : 'Night Light'),
                  active: nlOn,
                  onTap: () => unawaited(NightLight.toggle()),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: <Widget>[
                      for (final preset in kelvinPresets)
                        _duxActionChip(
                          c,
                          label: '${preset.round()}K',
                          active: nlOn && (k - preset).abs() < 200,
                          onTap: () => unawaited(
                            NightLight.setConfig(
                              nextKelvin: preset,
                              isEnabled: true,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

