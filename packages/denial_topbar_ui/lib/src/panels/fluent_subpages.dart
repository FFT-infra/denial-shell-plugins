/// Authentic Windows 11 23H2/24H2 Fluent 2 Quick Settings drill-in subpages:
/// - `fluent.wifi_subpage`: Connected hero card + immediate Available networks
///   accordion with inline password & Accent Blue "Connect" button
/// - `fluent.bluetooth_subpage`: Paired & Nearby devices with battery `%` and
///   inline "Connect" / "Disconnect" buttons
/// - `fluent.sound_subpage`: "Select a sound output" cards with left 3px Accent
///   selection bar + master volume slider + input device section
/// - `fluent.power_subpage`: Battery telemetry summary + 3 Fluent radio cards
///   (Best power efficiency / Balanced / Best performance)
library;

import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart'
    show
        BluetoothDeviceInfo,
        NetworkConnectivityStatus,
        PowerProfile,
        WifiNetwork;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/system_launchers.dart' show launchExternalUri;
import 'package:material_ui/material_ui.dart'
    show InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shell_power_profiles.dart';
import 'fluent_quick_settings_atoms.dart' show FluentQuickSettingsSlidersAtom;
import 'fluent_subpage_chrome.dart';
import 'popovers.dart' show outputDeviceIcon, outputDeviceLabel;

Color _fluentCardBg(ShellThemeData theme, {bool elevated = false}) {
  final dark = theme.brightness == Brightness.dark;
  if (elevated) {
    return dark
        ? const Color(0xFFFFFFFF).withValues(alpha: 0.085)
        : const Color(0xFFFFFFFF).withValues(alpha: 0.84);
  }
  return dark
      ? const Color(0xFFFFFFFF).withValues(alpha: 0.045)
      : const Color(0xFFFFFFFF).withValues(alpha: 0.52);
}

Color _fluentCardBorder(ShellThemeData theme) {
  final dark = theme.brightness == Brightness.dark;
  return dark
      ? const Color(0xFFFFFFFF).withValues(alpha: 0.10)
      : const Color(0xFF000000).withValues(alpha: 0.08);
}

// ── 1. Windows 11 Wi-Fi Subpage ──────────────────────────────────────────────

class FluentWifiSubpageAtom extends ConsumerStatefulWidget {
  const FluentWifiSubpageAtom({required this.services, super.key});

  final ShellServices services;

  @override
  ConsumerState<FluentWifiSubpageAtom> createState() =>
      _FluentWifiSubpageAtomState();
}

class _FluentWifiSubpageAtomState extends ConsumerState<FluentWifiSubpageAtom> {
  Timer? _scanDelay;
  String? _expandedKey;
  final TextEditingController _passwordCtrl = TextEditingController();
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    _scanDelay = Timer(const Duration(milliseconds: 240), () {
      if (!mounted) return;
      unawaited(ref.read(networkConnectivityProvider.notifier).scan());
    });
  }

  @override
  void dispose() {
    _scanDelay?.cancel();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _selectNetwork(String key) {
    setState(() {
      if (_expandedKey == key) {
        _expandedKey = null;
      } else {
        _expandedKey = key;
        _passwordCtrl.clear();
        _obscurePassword = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final zh = kitIsChinese(context);
    final state = ref.watch(networkConnectivityProvider);
    final controller = ref.read(networkConnectivityProvider.notifier);
    final enabled = state.snapshot.wirelessEnabled;
    final signInUri =
        state.snapshot.status == NetworkConnectivityStatus.captivePortal
        ? state.snapshot.signInUri?.trim()
        : null;
    final hasCaptivePortal = signInUri != null && signInUri.isNotEmpty;
    final networks = state.snapshot.networks
        .where((n) => n.ssid.trim().isNotEmpty && (n.connected || n.available))
        .toList()
      ..sort((a, b) {
        if (a.connected != b.connected) return a.connected ? -1 : 1;
        if (a.saved != b.saved) return a.saved ? -1 : 1;
        return b.strength.compareTo(a.strength);
      });

    final Widget body;
    if (!enabled) {
      body = Padding(
        padding: const EdgeInsets.symmetric(vertical: 38),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                KitIcons.wifiSlash,
                size: 28,
                color: theme.colors.textSecondary.withValues(alpha: 0.65),
              ),
              const SizedBox(height: 10),
              Text(
                zh ? 'Wi-Fi 已关闭' : 'Wi-Fi is turned off',
                style: KitTypography.menuRow.copyWith(
                  fontSize: 13,
                  color: theme.colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    } else if (networks.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.symmetric(vertical: 38),
        child: Center(
          child: Text(
            state.scanning
                ? (zh ? '正在查找附近的 Wi-Fi 网络…' : 'Searching for Wi-Fi networks…')
                : (zh ? '未找到可用的 Wi-Fi 网络' : 'No Wi-Fi networks found'),
            style: KitTypography.caption.copyWith(
              fontSize: 12.5,
              color: theme.colors.textSecondary,
            ),
          ),
        ),
      );
    } else {
      body = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (hasCaptivePortal)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Pressable(
                onTap: () => unawaited(launchExternalUri(signInUri)),
                scale: Pressable.small,
                wash: true,
                shape: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: theme.kitAccent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: theme.kitAccent.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(KitIcons.globe, size: 15, color: theme.kitAccent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          zh
                              ? '需要网页认证登录网络'
                              : 'Sign in required to connect',
                          style: KitTypography.menuRow.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: theme.colors.textPrimary,
                          ),
                        ),
                      ),
                      Icon(
                        KitIcons.chevronRight,
                        size: 13,
                        color: theme.colors.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (state.error != null && state.error!.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                state.error!,
                style: KitTypography.caption.copyWith(
                  fontSize: 11.5,
                  color: const Color(0xFFFF453A),
                ),
              ),
            ),
          for (var i = 0; i < networks.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: 6),
            _buildNetworkCard(
              context,
              theme: theme,
              zh: zh,
              network: networks[i],
              busy: state.busyNetworks.contains(networks[i].identity),
              expanded:
                  networks[i].connected ||
                  _expandedKey == networks[i].identity,
              controller: controller,
            ),
          ],
        ],
      );
    }

    return FluentSubpageScaffold(
      title: 'Wi-Fi',
      toggleValue: enabled,
      onToggle: (v) => unawaited(controller.setWirelessEnabled(v)),
      onRefresh: enabled ? () => unawaited(controller.scan()) : null,
      refreshing: state.scanning,
      footerLabel: zh ? '更多 Wi-Fi 设置' : 'More Wi-Fi settings',
      onFooterTap: () => openFluentMoreSettings('system'),
      body: body,
    );
  }

  Widget _buildNetworkCard(
    BuildContext context, {
    required ShellThemeData theme,
    required bool zh,
    required WifiNetwork network,
    required bool busy,
    required bool expanded,
    required NetworkConnectivityController controller,
  }) {
    final accent = KitStyle.of(context).accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final strength = network.strength;
    final secured = network.security.requiresPassword;
    final band = network.frequency >= 5925
        ? '6 GHz'
        : network.frequency >= 4900
        ? '5 GHz'
        : network.frequency > 0
        ? '2.4 GHz'
        : null;
    final needsPassword = !network.connected && !network.saved && secured;

    String statusLine() {
      if (busy) return zh ? '正在连接…' : 'Connecting…';
      if (network.connected) {
        final parts = <String>[
          if (secured)
            (zh ? '已连接，安全' : 'Connected, secured')
          else
            (zh ? '已连接' : 'Connected'),
          if (strength > 0) '$strength%',
          if (band != null) band,
        ];
        return parts.join(', ');
      }
      if (network.saved) return zh ? '已保存' : 'Saved';
      return secured
          ? (zh ? '受保护' : 'Secured')
          : (zh ? '开放网络' : 'Open');
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      decoration: BoxDecoration(
        color: _fluentCardBg(theme, elevated: network.connected || expanded),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: network.connected
              ? accent.withValues(alpha: 0.42)
              : _fluentCardBorder(theme),
          width: 0.85,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Pressable(
            onTap: network.connected
                ? null
                : () => _selectNetwork(network.identity),
            scale: 0.99,
            wash: !network.connected,
            shape: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: Stack(
                      alignment: Alignment.center,
                      children: <Widget>[
                        Icon(
                          KitIcons.wifi,
                          size: 16.5,
                          color: network.connected
                              ? accent
                              : theme.colors.textPrimary,
                        ),
                        if (secured)
                          Positioned(
                            right: 0,
                            bottom: 1,
                            child: Icon(
                              KitIcons.lockFill,
                              size: 8.5,
                              color: theme.colors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          network.ssid,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: KitTypography.menuRow.copyWith(
                            fontSize: 13,
                            fontWeight: network.connected
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: theme.colors.textPrimary,
                          ),
                        ),
                        if (expanded || network.connected || busy)
                          Padding(
                            padding: const EdgeInsets.only(top: 1.5),
                            child: Text(
                              statusLine(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: KitTypography.caption.copyWith(
                                fontSize: 11.2,
                                color: theme.colors.textSecondary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (!expanded && strength > 0)
                    Text(
                      '$strength%',
                      style: KitTypography.caption.copyWith(
                        fontSize: 11,
                        color: theme.colors.textSecondary,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 11),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (needsPassword) ...<Widget>[
                    Container(
                      height: 32,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: dark
                            ? const Color(0xFF1A1A1D)
                            : const Color(0xFFFFFFFF),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.65),
                          width: 1.0,
                        ),
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Material(
                              type: MaterialType.transparency,
                              child: TextField(
                                controller: _passwordCtrl,
                                obscureText: _obscurePassword,
                                maxLines: 1,
                                onSubmitted: (pw) {
                                  if (pw.trim().isNotEmpty) {
                                    unawaited(
                                      controller.connect(network, password: pw),
                                    );
                                  }
                                },
                                style: KitTypography.menuRow.copyWith(
                                  fontSize: 12.5,
                                  color: theme.colors.textPrimary,
                                ),
                                cursorColor: accent,
                                decoration: InputDecoration(
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                  border: InputBorder.none,
                                  hintText: zh
                                      ? '输入网络安全密钥'
                                      : 'Enter the network security key',
                                  hintStyle: KitTypography.caption.copyWith(
                                    fontSize: 12,
                                    color: theme.colors.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: Text(
                                _obscurePassword
                                    ? (zh ? '显示' : 'Show')
                                    : (zh ? '隐藏' : 'Hide'),
                                style: KitTypography.caption.copyWith(
                                  fontSize: 11,
                                  color: accent,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      if (network.saved && !network.connected) ...<Widget>[
                        FluentActionButton(
                          label: zh ? '忘记' : 'Forget',
                          enabled: !busy,
                          onTap: () => unawaited(controller.forget(network)),
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (network.connected)
                        FluentActionButton(
                          label: zh ? '断开连接' : 'Disconnect',
                          enabled: !busy,
                          onTap: () => unawaited(controller.disconnect(network)),
                        )
                      else
                        FluentActionButton(
                          label: zh ? '连接' : 'Connect',
                          primary: true,
                          enabled: !busy,
                          onTap: () {
                            final pw = _passwordCtrl.text;
                            unawaited(
                              controller.connect(
                                network,
                                password: needsPassword && pw.isNotEmpty
                                    ? pw
                                    : null,
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ── 2. Windows 11 Bluetooth Subpage ──────────────────────────────────────────

class FluentBluetoothSubpageAtom extends ConsumerStatefulWidget {
  const FluentBluetoothSubpageAtom({super.key});

  @override
  ConsumerState<FluentBluetoothSubpageAtom> createState() =>
      _FluentBluetoothSubpageAtomState();
}

class _FluentBluetoothSubpageAtomState
    extends ConsumerState<FluentBluetoothSubpageAtom> {
  Timer? _scanDelay;
  late final BluetoothController _bluetooth;

  @override
  void initState() {
    super.initState();
    _bluetooth = ref.read(bluetoothProvider.notifier);
    _scanDelay = Timer(const Duration(milliseconds: 260), () {
      if (!mounted) return;
      if (ref.read(bluetoothProvider).powered) {
        unawaited(_bluetooth.scan());
      }
    });
  }

  @override
  void dispose() {
    _scanDelay?.cancel();
    unawaited(_bluetooth.stopScan());
    super.dispose();
  }

  static IconData _deviceIcon(BluetoothDeviceInfo d) {
    final kind = '${d.icon} ${d.name}'.toLowerCase();
    if (kind.contains('head') ||
        kind.contains('audio') ||
        kind.contains('buds') ||
        kind.contains('pod') ||
        kind.contains('key pro')) {
      return KitIcons.headphones;
    }
    if (kind.contains('keyboard')) return KitIcons.keyboard;
    if (kind.contains('mouse')) return KitIcons.desktopcomputer;
    return KitIcons.bluetooth;
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final accent = KitStyle.of(context).accent(theme);
    final zh = kitIsChinese(context);
    final state = ref.watch(bluetoothProvider);
    final upowerBatteries = ref.watch(
      upowerProvider.select((s) => s.snapshot?.batteries ?? const []),
    );

    int? batteryOf(String name) {
      final needle = name.trim().toLowerCase();
      if (needle.isEmpty) return null;
      for (final b in upowerBatteries) {
        final hay = b.displayName.toLowerCase();
        if (hay.isNotEmpty &&
            (hay.contains(needle) || needle.contains(hay)) &&
            b.percentage != null) {
          return b.percentage!.round();
        }
      }
      return null;
    }

    final paired = state.devices
        .where((d) => d.name.trim().isNotEmpty && d.paired)
        .toList()
      ..sort((a, b) {
        if (a.connected != b.connected) return a.connected ? -1 : 1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    final nearby = state.devices
        .where(
          (d) =>
              d.name.trim().isNotEmpty &&
              !d.paired &&
              !d.blocked &&
              !d.connected,
        )
        .toList()
      ..sort(
        (a, b) => (b.signalStrength ?? -127).compareTo(a.signalStrength ?? -127),
      );

    Widget deviceCard(BluetoothDeviceInfo device) {
      final busy = state.busyDevices.contains(device.objectPath);
      final bat = device.connected ? batteryOf(device.name) : null;
      final subtitle = busy
          ? (zh ? '正在处理…' : 'Working…')
          : device.connected
          ? (bat != null
                ? (zh ? '已连接，电量 $bat%' : 'Connected, $bat%')
                : (zh ? '已连接' : 'Connected'))
          : (device.paired ? (zh ? '已配对' : 'Paired') : (zh ? '附近设备' : 'Nearby'));
      return Container(
        padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
        decoration: BoxDecoration(
          color: _fluentCardBg(theme, elevated: device.connected),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: device.connected
                ? accent.withValues(alpha: 0.42)
                : _fluentCardBorder(theme),
            width: 0.85,
          ),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              _deviceIcon(device),
              size: 17,
              color: device.connected ? accent : theme.colors.textPrimary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    device.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KitTypography.menuRow.copyWith(
                      fontSize: 12.8,
                      fontWeight: device.connected
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: theme.colors.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KitTypography.caption.copyWith(
                      fontSize: 11,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FluentActionButton(
              label: device.connected
                  ? (zh ? '断开' : 'Disconnect')
                  : (zh ? '连接' : 'Connect'),
              primary: !device.connected && !device.paired,
              enabled: !busy,
              onTap: () => unawaited(_bluetooth.toggleConnection(device)),
            ),
          ],
        ),
      );
    }

    final Widget body;
    if (!state.powered) {
      body = Padding(
        padding: const EdgeInsets.symmetric(vertical: 38),
        child: Center(
          child: Text(
            zh ? '蓝牙已关闭' : 'Bluetooth is turned off',
            style: KitTypography.menuRow.copyWith(
              fontSize: 13,
              color: theme.colors.textSecondary,
            ),
          ),
        ),
      );
    } else {
      body = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (paired.isNotEmpty) ...<Widget>[
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 6),
              child: Text(
                zh ? '已配对设备' : 'Paired devices',
                style: KitTypography.caption.copyWith(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
            for (var i = 0; i < paired.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: 6),
              deviceCard(paired[i]),
            ],
          ],
          if (nearby.isNotEmpty) ...<Widget>[
            Padding(
              padding: EdgeInsets.only(
                left: 2,
                top: paired.isNotEmpty ? 12 : 0,
                bottom: 6,
              ),
              child: Text(
                state.scanning
                    ? (zh ? '发现的新设备（正在扫描…）' : 'Available devices (Scanning…)')
                    : (zh ? '发现的新设备' : 'Available devices'),
                style: KitTypography.caption.copyWith(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
            for (var i = 0; i < nearby.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: 6),
              deviceCard(nearby[i]),
            ],
          ],
          if (paired.isEmpty && nearby.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 34),
              child: Center(
                child: Text(
                  state.scanning
                      ? (zh ? '正在搜索附近的蓝牙设备…' : 'Searching for Bluetooth devices…')
                      : (zh ? '附近没有可用的蓝牙设备' : 'No Bluetooth devices found'),
                  style: KitTypography.caption.copyWith(
                    fontSize: 12.5,
                    color: theme.colors.textSecondary,
                  ),
                ),
              ),
            ),
        ],
      );
    }

    return FluentSubpageScaffold(
      title: zh ? '蓝牙' : 'Bluetooth',
      toggleValue: state.powered,
      toggleEnabled: state.available,
      onToggle: (_) => unawaited(_bluetooth.togglePower()),
      onRefresh: state.powered ? () => unawaited(_bluetooth.scan()) : null,
      refreshing: state.scanning,
      footerLabel: zh ? '更多蓝牙设置' : 'More Bluetooth settings',
      onFooterTap: () => openFluentMoreSettings('system'),
      body: body,
    );
  }
}

// ── 3. Windows 11 Sound Output Subpage ───────────────────────────────────────

class FluentSoundSubpageAtom extends ConsumerWidget {
  const FluentSoundSubpageAtom({required this.services, super.key});

  final ShellServices services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final zh = kitIsChinese(context);
    final devices = ref
        .watch(audioDevicesProvider)
        .devices
        .where((d) => d.available || d.active)
        .toList();

    return FluentSubpageScaffold(
      title: zh ? '选择声音输出' : 'Select a sound output',
      footerLabel: zh ? '更多音量设置' : 'More volume settings',
      onFooterTap: () => openFluentMoreSettings('system'),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 6),
            child: Text(
              zh ? '输出设备' : 'Output device',
              style: KitTypography.caption.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: theme.colors.textSecondary,
              ),
            ),
          ),
          if (devices.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                zh ? '未检测到音频输出设备' : 'No audio output devices found',
                style: KitTypography.caption.copyWith(
                  color: theme.colors.textSecondary,
                ),
              ),
            )
          else
            for (var i = 0; i < devices.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: 6),
              () {
                final d = devices[i];
                final label = outputDeviceLabel(d).isNotEmpty
                    ? outputDeviceLabel(d)
                    : (d.description.isNotEmpty ? d.description : d.name);
                return Pressable(
                  onTap: d.active
                      ? null
                      : () => ref
                            .read(audioDevicesProvider.notifier)
                            .select(d.name),
                  scale: 0.99,
                  wash: true,
                  shape: BorderRadius.circular(6),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(6, 10, 12, 10),
                    decoration: BoxDecoration(
                      color: _fluentCardBg(theme, elevated: d.active),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: _fluentCardBorder(theme),
                        width: 0.85,
                      ),
                    ),
                    child: Row(
                      children: <Widget>[
                        FluentSelectionBar(active: d.active),
                        const SizedBox(width: 9),
                        Icon(
                          outputDeviceIcon(d),
                          size: 16.5,
                          color: theme.colors.textPrimary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: KitTypography.menuRow.copyWith(
                              fontSize: 13,
                              fontWeight: d.active
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: theme.colors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }(),
            ],
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 6),
            child: Text(
              zh ? '主音量' : 'Master volume',
              style: KitTypography.caption.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: theme.colors.textSecondary,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
            decoration: BoxDecoration(
              color: _fluentCardBg(theme),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: _fluentCardBorder(theme), width: 0.85),
            ),
            child: FluentQuickSettingsSlidersAtom(
              services: services,
              options: const <String, Object?>{
                'showBrightness': false,
                'showVolume': true,
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ── 4. Windows 11 Power Mode Subpage ─────────────────────────────────────────

class FluentPowerSubpageAtom extends ConsumerWidget {
  const FluentPowerSubpageAtom({required this.services, super.key});

  final ShellServices services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final zh = kitIsChinese(context);
    final power = ref.watch(desktopPowerModesProvider);
    final available =
        ref.watch(availablePowerProfilesProvider).asData?.value ??
        const <String>[];
    final battery = ref.watch(services.battery);
    final pct = battery.capacity;
    final modes = filterOfferedPowerProfiles(
      <(String, String, String)>[
        (
          PowerProfile.powerSave,
          zh ? '最佳能效' : 'Best power efficiency',
          zh ? '延长电池续航，降低能耗与发热' : 'Extend battery life with lower power draw',
        ),
        (
          PowerProfile.balanced,
          zh ? '平衡' : 'Balanced',
          zh ? '在性能与续航之间自动取得平衡' : 'Automatically balance performance and energy',
        ),
        (
          PowerProfile.performance,
          zh ? '最佳性能' : 'Best performance',
          zh ? '优先响应速度与高负载算力' : 'Prioritize responsiveness and peak throughput',
        ),
      ],
      (entry) => entry.$1,
      available,
    );

    return FluentSubpageScaffold(
      title: zh ? '电源模式' : 'Power mode',
      footerLabel: zh ? '更多电源和电池设置' : 'More power & battery settings',
      onFooterTap: () => openFluentMoreSettings('system'),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (pct != null) ...<Widget>[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _fluentCardBg(theme, elevated: true),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: _fluentCardBorder(theme),
                  width: 0.85,
                ),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    battery.charging ? KitIcons.boltFill : KitIcons.batteryFull,
                    size: 18,
                    color: battery.charging
                        ? const Color(0xFF30D158)
                        : theme.colors.textPrimary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      battery.charging
                          ? (zh ? '电池电量 $pct%（正在充电）' : 'Battery $pct% (Charging)')
                          : (zh ? '电池电量 $pct%' : 'Battery $pct%'),
                      style: KitTypography.menuRow.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: theme.colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          for (var i = 0; i < modes.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: 6),
            () {
              final (profile, label, desc) = modes[i];
              final selected = power.systemProfile == profile;
              return Pressable(
                onTap: power.systemAvailable && !power.systemChanging
                    ? () => unawaited(
                        ref
                            .read(desktopPowerModesProvider.notifier)
                            .selectSystemProfile(profile),
                      )
                    : null,
                scale: 0.99,
                wash: true,
                shape: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(6, 10, 12, 10),
                  decoration: BoxDecoration(
                    color: _fluentCardBg(theme, elevated: selected),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: _fluentCardBorder(theme),
                      width: 0.85,
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      FluentSelectionBar(active: selected),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              label,
                              style: KitTypography.menuRow.copyWith(
                                fontSize: 13,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: theme.colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              desc,
                              style: KitTypography.caption.copyWith(
                                fontSize: 11,
                                color: theme.colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }(),
          ],
        ],
      ),
    );
  }
}
