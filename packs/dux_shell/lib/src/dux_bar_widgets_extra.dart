import 'dart:async';

import 'package:denial_design/kit_icons.dart' show BarGlyph, BarIcons, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show microphonesProvider, shellControllerProvider, upowerProvider;
import 'package:denial_services/caffeine.dart'
    show CaffeineDuration, caffeineProvider;
import 'package:denial_services/keyboard_ime_probe.dart'
    show KeyboardImeStatus, probeKeyboardIme, toggleFcitx5Im;
import 'package:denial_services/screen_tools.dart' show ScreenTools;
import 'package:denial_services/system_telemetry.dart'
    show systemTelemetryProvider;
import 'package:denial_services/vpn_service.dart'
    show
        VpnSnapshot,
        connectVpnProfile,
        disconnectVpnProfile,
        probeVpnStatus;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dux_bar_popouts_extra.dart' show DuxBatteryHistoryStore;
import 'dux_bar_surface.dart' show BarPillsConfig;
import 'dux_battery_meter.dart';
import 'dux_theme.dart';

String _formatBytesPerSec(double bytes) {
  if (bytes < 1024) return '${bytes.round()}B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)}K';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)}M';
}

/// Live RX/TX network speed pill (`Modules/DBar/Widgets/NetworkMonitor.qml`).
class DuxNetworkMonitorPill extends ConsumerWidget {
  const DuxNetworkMonitorPill({
    required this.cfg,
    this.onTap,
    super.key,
  });

  final BarPillsConfig cfg;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(
      context,
      frostOpacity: cfg.frostOpacity,
      borderless: cfg.borderless,
    );
    final rx = ref.watch(
      systemTelemetryProvider.select((s) => s.totalRxBytesPerSec),
    );
    final tx = ref.watch(
      systemTelemetryProvider.select((s) => s.totalTxBytesPerSec),
    );
    return DuxBarPillSurface(
      pillHeight: cfg.pillHeight,
      frostOpacity: cfg.frostOpacity,
      blurSigma: cfg.blurSigma,
      borderless: cfg.borderless,
      minimal: cfg.minimal,
      segmented: cfg.segmented,
      semanticLabel: 'Network ${_formatBytesPerSec(rx)} down ${_formatBytesPerSec(tx)} up',
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            '↓${_formatBytesPerSec(rx)}',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: rx > 1024 ? c.primary : c.textMuted,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '↑${_formatBytesPerSec(tx)}',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: tx > 1024 ? c.text : c.textMuted,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }
}

/// Root filesystem disk usage pill (`Modules/DBar/Widgets/DiskUsage.qml`).
class DuxDiskUsagePill extends ConsumerWidget {
  const DuxDiskUsagePill({
    required this.cfg,
    this.onTap,
    super.key,
  });

  final BarPillsConfig cfg;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(
      context,
      frostOpacity: cfg.frostOpacity,
      borderless: cfg.borderless,
    );
    final disks = ref.watch(systemTelemetryProvider.select((s) => s.disks));
    final root = disks.where((d) => d.mountPoint == '/').firstOrNull ??
        disks.firstOrNull;
    final pct = root?.usedPercent ?? 0;
    final tint = pct >= 90 ? c.danger : (pct >= 75 ? c.warning : c.text);

    return DuxBarPillSurface(
      pillHeight: cfg.pillHeight,
      frostOpacity: cfg.frostOpacity,
      blurSigma: cfg.blurSigma,
      borderless: cfg.borderless,
      minimal: cfg.minimal,
      segmented: cfg.segmented,
      semanticLabel: 'Disk $pct%',
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          BarGlyph(KitIcons.folder, size: 12.5, color: tint),
          const SizedBox(width: 5),
          Text(
            '$pct%',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: tint,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }
}

/// Disk usage popout showing all mounted filesystems.
class DuxDiskUsagePopout extends ConsumerWidget {
  const DuxDiskUsagePopout({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final disks = ref.watch(systemTelemetryProvider.select((s) => s.disks));

    return DuxPopoutSurface(
      radius: 18,
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(KitIcons.folder, size: 15, color: c.primary),
              const SizedBox(width: 8),
              Text(
                zh ? '磁盘挂载点' : 'Disk Usage',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: c.text,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (disks.isEmpty)
            Text(
              zh ? '正在读取磁盘信息...' : 'Reading mounted filesystems...',
              style: TextStyle(
                fontSize: 12,
                color: c.textMuted,
                decoration: TextDecoration.none,
              ),
            )
          else
            for (final d in disks.take(6)) ...<Widget>[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            d.mountPoint,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: c.text,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                        Text(
                          '${(d.usedBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} / ${(d.totalBytes / (1024 * 1024 * 1024)).toStringAsFixed(0)} GiB (${d.usedPercent}%)',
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
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: SizedBox(
                        height: 5,
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            ColoredBox(color: c.text.withValues(alpha: 0.12)),
                            FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: d.usedRatio.clamp(0.0, 1.0),
                              child: ColoredBox(
                                color: d.usedRatio >= 0.9
                                    ? c.danger
                                    : (d.usedRatio >= 0.75
                                          ? c.warning
                                          : c.primary),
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
        ],
      ),
    );
  }
}

/// Live running applications strip (`Modules/DBar/Widgets/RunningApps.qml`).
class DuxRunningAppsPill extends ConsumerWidget {
  const DuxRunningAppsPill({
    required this.services,
    required this.cfg,
    super.key,
  });

  final ShellServices services;
  final BarPillsConfig cfg;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(
      context,
      frostOpacity: cfg.frostOpacity,
      borderless: cfg.borderless,
    );
    final windows = ref.watch(shellControllerProvider.select((s) => s.windows));
    final fgId = ref.watch(
      shellControllerProvider.select((s) => s.foregroundWindow?.windowId),
    );
    if (windows.isEmpty) return const SizedBox.shrink();

    final visible = windows.take(7).toList(growable: false);
    return DuxBarPillSurface(
      pillHeight: cfg.pillHeight,
      frostOpacity: cfg.frostOpacity,
      blurSigma: cfg.blurSigma,
      borderless: cfg.borderless,
      minimal: cfg.minimal,
      segmented: cfg.segmented,
      horizontalPadding: 6,
      semanticLabel: 'Running Apps (${windows.length})',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final win in visible) ...<Widget>[
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (win.windowId == fgId && !win.minimized) {
                  services.minimizeWindow(win.windowId);
                } else {
                  services.activateWindow(win.windowId);
                }
              },
              child: Container(
                width: 22,
                height: 22,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: win.windowId == fgId
                      ? c.primary.withValues(alpha: 0.24)
                      : const Color(0x00000000),
                  borderRadius: BorderRadius.circular(6),
                  border: win.windowId == fgId
                      ? Border.all(
                          color: c.primary.withValues(alpha: 0.60),
                          width: 1,
                        )
                      : null,
                ),
                alignment: Alignment.center,
                child: Opacity(
                  opacity: win.minimized ? 0.50 : 1.0,
                  child: SizedBox.square(
                    dimension: 15,
                    child: services.buildApplicationIcon(context, win.appId),
                  ),
                ),
              ),
            ),
          ],
          if (windows.length > visible.length)
            Padding(
              padding: const EdgeInsets.only(left: 4, right: 2),
              child: Text(
                '+${windows.length - visible.length}',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: c.textMuted,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Standalone VPN status pill (`Modules/DBar/Widgets/Vpn.qml`).
class DuxVpnPill extends StatefulWidget {
  const DuxVpnPill({
    required this.cfg,
    required this.onTap,
    super.key,
  });

  final BarPillsConfig cfg;
  final VoidCallback onTap;

  @override
  State<DuxVpnPill> createState() => _DuxVpnPillState();
}

class _DuxVpnPillState extends State<DuxVpnPill> {
  VpnSnapshot _snap = const VpnSnapshot();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
    _timer = Timer.periodic(const Duration(seconds: 12), (_) {
      unawaited(_refresh());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final res = await probeVpnStatus();
    if (mounted) setState(() => _snap = res);
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(
      context,
      frostOpacity: widget.cfg.frostOpacity,
      borderless: widget.cfg.borderless,
    );
    final activeConn = _snap.connections.where((v) => v.active).firstOrNull;
    final active = activeConn != null;

    return DuxBarPillSurface(
      pillHeight: widget.cfg.pillHeight,
      frostOpacity: widget.cfg.frostOpacity,
      blurSigma: widget.cfg.blurSigma,
      borderless: widget.cfg.borderless,
      minimal: widget.cfg.minimal,
      segmented: widget.cfg.segmented,
      active: active,
      semanticLabel: active ? 'VPN ${activeConn.name}' : 'VPN',
      onTap: widget.onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          BarGlyph(
            KitIcons.lockShieldFill,
            size: 13,
            color: active ? c.primary : c.textMuted,
          ),
          if (active) ...<Widget>[
            const SizedBox(width: 5),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 80),
              child: Text(
                activeConn.name,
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
        ],
      ),
    );
  }
}

/// VPN profile switcher popout (`Modules/DBar/Popouts/VpnPopout.qml`).
class DuxVpnPopout extends StatefulWidget {
  const DuxVpnPopout({super.key});

  @override
  State<DuxVpnPopout> createState() => _DuxVpnPopoutState();
}

class _DuxVpnPopoutState extends State<DuxVpnPopout> {
  VpnSnapshot _snap = const VpnSnapshot();
  bool _loading = true;
  String? _busy;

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
    setState(() => _busy = conn.name as String);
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
    if (mounted) setState(() => _busy = null);
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);

    return DuxPopoutSurface(
      radius: 18,
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(KitIcons.lockShieldFill, size: 15, color: c.primary),
              const SizedBox(width: 8),
              Text(
                'VPN / Tailscale',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: c.text,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_loading)
            Text(
              zh ? '正在探测 VPN 配置...' : 'Probing VPN profiles...',
              style: TextStyle(
                fontSize: 12,
                color: c.textMuted,
                decoration: TextDecoration.none,
              ),
            )
          else if (_snap.connections.isEmpty)
            Text(
              zh ? '未发现可用的 VPN 或 Tailscale 配置' : 'No VPN profiles configured',
              style: TextStyle(
                fontSize: 12,
                color: c.textMuted,
                decoration: TextDecoration.none,
              ),
            )
          else
            for (final conn in _snap.connections)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _busy == null ? () => unawaited(_toggle(conn)) : null,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: conn.active ? c.primary : c.popoutCardBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: <Widget>[
                      BarGlyph(
                        KitIcons.lockShieldFill,
                        size: 14,
                        color: conn.active ? c.onPrimary : c.text,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              conn.name,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: conn.active ? c.onPrimary : c.text,
                                decoration: TextDecoration.none,
                              ),
                            ),
                            Text(
                              conn.kind,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: conn.active
                                    ? c.onPrimary.withValues(alpha: 0.78)
                                    : c.textMuted,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        _busy == conn.name
                            ? '...'
                            : (conn.active
                                  ? (zh ? '已连接' : 'On')
                                  : (zh ? '连接' : 'Off')),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: conn.active ? c.onPrimary : c.textMuted,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

/// Screen Color Picker button (`Modules/DBar/Widgets/ColorPicker.qml`).
class DuxColorPickerPill extends StatelessWidget {
  const DuxColorPickerPill({required this.cfg, super.key});

  final BarPillsConfig cfg;

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(
      context,
      frostOpacity: cfg.frostOpacity,
      borderless: cfg.borderless,
    );
    return DuxBarPillSurface(
      circular: true,
      pillHeight: cfg.pillHeight,
      frostOpacity: cfg.frostOpacity,
      blurSigma: cfg.blurSigma,
      borderless: cfg.borderless,
      minimal: cfg.minimal,
      segmented: cfg.segmented,
      semanticLabel: 'Color Picker',
      onTap: () => unawaited(ScreenTools.pickColor()),
      child: BarGlyph(KitIcons.dropFill, size: 13.5, color: c.primary),
    );
  }
}

/// Async IME / Keyboard layout & Caps Lock pills
/// (`KeyboardLayoutName.qml` + `CapsLockIndicator.qml`).
class DuxKeyboardLayoutPill extends StatefulWidget {
  const DuxKeyboardLayoutPill({required this.cfg, super.key});

  final BarPillsConfig cfg;

  @override
  State<DuxKeyboardLayoutPill> createState() => _DuxKeyboardLayoutPillState();
}

class _DuxKeyboardLayoutPillState extends State<DuxKeyboardLayoutPill> {
  KeyboardImeStatus _ime = const KeyboardImeStatus();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(_poll());
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      unawaited(_poll());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    final status = await probeKeyboardIme();
    if (mounted) setState(() => _ime = status);
  }

  String _shortLabel() {
    if (_ime.imActive) {
      final n = _ime.imName.toLowerCase();
      if (n.contains('pinyin') || n.contains('rime') || n.contains('wubi') || n.contains('wetype')) {
        return '中';
      }
      if (n.contains('mozc') || n.contains('anthy')) return '日';
      if (n.contains('hangul')) return '한';
      return 'IM';
    }
    return 'EN';
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(
      context,
      frostOpacity: widget.cfg.frostOpacity,
      borderless: widget.cfg.borderless,
    );
    final label = _shortLabel();
    return DuxBarPillSurface(
      pillHeight: widget.cfg.pillHeight,
      frostOpacity: widget.cfg.frostOpacity,
      blurSigma: widget.cfg.blurSigma,
      borderless: widget.cfg.borderless,
      minimal: widget.cfg.minimal,
      segmented: widget.cfg.segmented,
      active: _ime.imActive,
      horizontalPadding: 8,
      semanticLabel: 'Input Method $label',
      onTap: () async {
        await toggleFcitx5Im();
        await _poll();
      },
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: _ime.imActive ? c.primary : c.text,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}

/// Caps Lock indicator pill (`Modules/DBar/Widgets/CapsLockIndicator.qml`).
/// Hidden when Caps Lock is off so it never clutters the bar.
class DuxCapsLockPill extends StatefulWidget {
  const DuxCapsLockPill({required this.cfg, super.key});

  final BarPillsConfig cfg;

  @override
  State<DuxCapsLockPill> createState() => _DuxCapsLockPillState();
}

class _DuxCapsLockPillState extends State<DuxCapsLockPill> {
  bool _caps = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(_poll());
    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      unawaited(_poll());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    final status = await probeKeyboardIme();
    if (mounted && status.capsLock != _caps) {
      setState(() => _caps = status.capsLock);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_caps) return const SizedBox.shrink();
    final c = DuxThemeColors.of(
      context,
      frostOpacity: widget.cfg.frostOpacity,
      borderless: widget.cfg.borderless,
    );
    return DuxBarPillSurface(
      pillHeight: widget.cfg.pillHeight,
      frostOpacity: widget.cfg.frostOpacity,
      blurSigma: widget.cfg.blurSigma,
      borderless: widget.cfg.borderless,
      minimal: widget.cfg.minimal,
      segmented: widget.cfg.segmented,
      active: true,
      horizontalPadding: 8,
      semanticLabel: 'Caps Lock On',
      child: Text(
        'CAPS',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: c.warning,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}

/// Idle Inhibitor duration presets popout (`Modules/DBar/Widgets/IdleInhibitPresets.qml`).
class DuxIdleInhibitorPopout extends ConsumerWidget {
  const DuxIdleInhibitorPopout({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final state = ref.watch(caffeineProvider);
    final ctrl = ref.read(caffeineProvider.notifier);

    final options = <(String, CaffeineDuration?, Duration?)>[
      (zh ? '15 分钟' : '15 min', CaffeineDuration.fifteenMinutes, null),
      (zh ? '30 分钟' : '30 min', CaffeineDuration.thirtyMinutes, null),
      (zh ? '1 小时' : '1 hour', CaffeineDuration.oneHour, null),
      (zh ? '2 小时' : '2 hours', null, const Duration(hours: 2)),
      (zh ? '一直保持唤醒' : 'Indefinite', CaffeineDuration.indefinite, null),
    ];

    return DuxPopoutSurface(
      radius: 18,
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(
                BarIcons.boltFill,
                size: 14,
                color: state.active ? c.primary : c.textMuted,
              ),
              const SizedBox(width: 8),
              Text(
                zh ? '保持唤醒定时' : 'Keep Awake Duration',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: c.text,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final opt in options)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => unawaited(
                    opt.$2 != null
                        ? ctrl.enable(preset: opt.$2)
                        : ctrl.enable(duration: opt.$3),
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: c.popoutCardBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: c.popoutBorder),
                    ),
                    child: Text(
                      opt.$1,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: c.text,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
              if (state.active)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => unawaited(ctrl.disable()),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: c.danger.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: c.danger.withValues(alpha: 0.55),
                      ),
                    ),
                    child: Text(
                      zh ? '关闭' : 'Turn Off',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: c.danger,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Active microphone indicator pill.
class DuxPrivacyPill extends ConsumerWidget {
  const DuxPrivacyPill({required this.cfg, super.key});

  final BarPillsConfig cfg;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(
      microphonesProvider.select(
        (mic) => !(mic?.muted ?? true) && (mic?.level ?? 0) > 0.01,
      ),
    );
    if (!active) return const SizedBox.shrink();
    final c = DuxThemeColors.of(
      context,
      frostOpacity: cfg.frostOpacity,
      borderless: cfg.borderless,
    );
    return DuxBarPillSurface(
      circular: true,
      pillHeight: cfg.pillHeight,
      frostOpacity: cfg.frostOpacity,
      blurSigma: cfg.blurSigma,
      borderless: cfg.borderless,
      minimal: cfg.minimal,
      segmented: cfg.segmented,
      semanticLabel: 'Microphone Active',
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: c.warning, shape: BoxShape.circle),
      ),
    );
  }
}

/// Caffeine / Keep-Awake pill.
class DuxIdleInhibitorPill extends ConsumerWidget {
  const DuxIdleInhibitorPill({
    required this.cfg,
    this.onSecondaryTap,
    super.key,
  });

  final BarPillsConfig cfg;
  final VoidCallback? onSecondaryTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(
      context,
      frostOpacity: cfg.frostOpacity,
      borderless: cfg.borderless,
    );
    final active = ref.watch(caffeineProvider.select((s) => s.active));
    return DuxBarPillSurface(
      circular: true,
      active: active,
      pillHeight: cfg.pillHeight,
      frostOpacity: cfg.frostOpacity,
      blurSigma: cfg.blurSigma,
      borderless: cfg.borderless,
      minimal: cfg.minimal,
      segmented: cfg.segmented,
      semanticLabel: 'Keep Awake',
      onTap: () => unawaited(ref.read(caffeineProvider.notifier).toggle()),
      onSecondaryTap: onSecondaryTap,
      child: BarGlyph(
        BarIcons.boltFill,
        size: 13,
        color: active ? c.primary : c.text,
      ),
    );
  }
}

/// Battery meter pill with live UPower charging state.
class DuxBatteryPill extends ConsumerWidget {
  const DuxBatteryPill({
    required this.services,
    required this.cfg,
    required this.onTap,
    super.key,
  });

  final ShellServices services;
  final BarPillsConfig cfg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bat = ref.watch(services.battery);
    final plugged = ref.watch(
      upowerProvider.select((s) => s.snapshot?.onBattery == false),
    );
    final cap = bat.capacity;
    final charging = bat.charging || bat.held || plugged;
    if (cap != null) {
      DuxBatteryHistoryStore.record(cap, charging);
    }

    return DuxBarPillSurface(
      horizontalPadding: 8,
      pillHeight: cfg.pillHeight,
      frostOpacity: cfg.frostOpacity,
      blurSigma: cfg.blurSigma,
      borderless: cfg.borderless,
      minimal: cfg.minimal,
      segmented: cfg.segmented,
      semanticLabel: 'Battery ${cap ?? 0}%',
      onTap: onTap,
      child: DuxBatteryMeter(
        level: cap,
        charging: charging,
        available: cap != null,
        scale: (cfg.pillHeight / DuxBarMetrics.pillHeight).clamp(0.85, 1.15),
      ),
    );
  }
}
