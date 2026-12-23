import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_glyphs.dart' show WifiGlyph;
import 'package:denial_design/kit_icons.dart' show BarGlyph, BarIcons, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_store.dart' show kitStore;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show
        bluetoothProvider,
        desktopNotificationsProvider,
        desktopPowerModesProvider,
        systemTrayProvider,
        upowerProvider;
import 'package:denial_flutter_sdk/system_services.dart' show PowerProfile;
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellActionEnvelope, shellActions;
import 'package:denial_services/detached_run.dart' show runDetached;
import 'package:denial_services/screen_tools.dart' show ScreenTools;
import 'package:denial_services/signal.dart' show wifiSignalArcs;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_services/shell_pack_helpers.dart'
    show audioLevelStateProvider;
import 'dux_bar_surface.dart' show BarPillsConfig;
import 'dux_theme.dart';

/// Rolling battery charge history sampler (`Modules/DBar/Popouts/BatteryHistory.js`
/// + `BatteryHistoryChart.qml`). Records up to 60 percentage readings over time.
abstract final class DuxBatteryHistoryStore {
  static final List<({DateTime at, int pct, bool charging})> samples =
      <({DateTime at, int pct, bool charging})>[];

  static void record(int pct, bool charging) {
    final now = DateTime.now();
    if (samples.isNotEmpty) {
      final last = samples.last;
      if (last.pct == pct &&
          last.charging == charging &&
          now.difference(last.at).inSeconds < 45) {
        return;
      }
    }
    samples.add((at: now, pct: pct.clamp(0, 100), charging: charging));
    if (samples.length > 60) {
      samples.removeRange(0, samples.length - 60);
    }
  }
}

/// Battery charge/drain curve painter (`BatteryHistoryChart.qml`).
class DuxBatteryHistoryChart extends StatelessWidget {
  const DuxBatteryHistoryChart({
    required this.currentPct,
    required this.charging,
    super.key,
  });

  final int currentPct;
  final bool charging;

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    DuxBatteryHistoryStore.record(currentPct, charging);
    final pts = DuxBatteryHistoryStore.samples;

    return Container(
      height: 58,
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: BoxDecoration(
        color: c.popoutCardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.popoutBorder),
      ),
      child: CustomPaint(
        size: const Size(double.infinity, 46),
        painter: _BatteryChartPainter(
          samples: pts,
          lineColor: charging ? c.success : c.primary,
          gridColor: c.text.withValues(alpha: 0.10),
        ),
      ),
    );
  }
}

class _BatteryChartPainter extends CustomPainter {
  const _BatteryChartPainter({
    required this.samples,
    required this.lineColor,
    required this.gridColor,
  });

  final List<({DateTime at, int pct, bool charging})> samples;
  final Color lineColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.8;
    for (final frac in const <double>[0.25, 0.5, 0.75]) {
      final y = size.height * frac;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    if (samples.isEmpty) return;

    final path = Path();
    final fill = Path();
    final count = samples.length;
    for (var i = 0; i < count; i++) {
      final x = count == 1 ? size.width : (i / (count - 1)) * size.width;
      final y = size.height * (1.0 - (samples[i].pct / 100.0).clamp(0.0, 1.0));
      if (i == 0) {
        path.moveTo(x, y);
        fill.moveTo(x, size.height);
        fill.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fill.lineTo(x, y);
      }
    }
    if (count == 1) {
      final y = size.height * (1.0 - (samples.first.pct / 100.0).clamp(0.0, 1.0));
      path.moveTo(0, y);
      path.lineTo(size.width, y);
      fill
        ..reset()
        ..moveTo(0, size.height)
        ..lineTo(0, y)
        ..lineTo(size.width, y)
        ..lineTo(size.width, size.height)
        ..close();
    } else {
      fill
        ..lineTo(size.width, size.height)
        ..close();
    }

    canvas.drawPath(
      fill,
      Paint()..color = lineColor.withValues(alpha: 0.18),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = lineColor
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _BatteryChartPainter oldDelegate) =>
      oldDelegate.samples.length != samples.length ||
      oldDelegate.lineColor != lineColor ||
      (samples.isNotEmpty &&
          oldDelegate.samples.isNotEmpty &&
          oldDelegate.samples.last.pct != samples.last.pct);
}

/// GPU thermal sensor pill (`Modules/DBar/Widgets/GpuTemperature.qml`).
/// Reads `/sys/class/thermal/thermal_zone*` asynchronously on a 4s timer.
class DuxGpuTempPill extends StatefulWidget {
  const DuxGpuTempPill({required this.cfg, this.onTap, super.key});

  final BarPillsConfig cfg;
  final VoidCallback? onTap;

  @override
  State<DuxGpuTempPill> createState() => _DuxGpuTempPillState();
}

class _DuxGpuTempPillState extends State<DuxGpuTempPill> {
  int? _tempC;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(_sample());
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      unawaited(_sample());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _sample() async {
    try {
      final root = Directory('/sys/class/thermal');
      if (!await root.exists()) return;
      int? found;
      await for (final entity in root.list(followLinks: false)) {
        final name = entity.path.split('/').last;
        if (!name.startsWith('thermal_zone')) continue;
        final typeFile = File('${entity.path}/type');
        final tempFile = File('${entity.path}/temp');
        if (!await typeFile.exists() || !await tempFile.exists()) continue;
        final type = (await typeFile.readAsString()).trim().toLowerCase();
        if (type.contains('gpu') || type.contains('gpuss') || type.contains('adreno')) {
          final raw = int.tryParse((await tempFile.readAsString()).trim());
          if (raw != null && raw > 0) {
            found = raw > 1000 ? (raw / 1000).round() : raw;
            break;
          }
        }
      }
      if (mounted && found != _tempC) setState(() => _tempC = found);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(
      context,
      frostOpacity: widget.cfg.frostOpacity,
      borderless: widget.cfg.borderless,
    );
    final t = _tempC;
    final tint = t == null
        ? c.textMuted
        : (t >= 80 ? c.danger : (t >= 68 ? c.warning : c.text));
    return DuxBarPillSurface(
      pillHeight: widget.cfg.pillHeight,
      frostOpacity: widget.cfg.frostOpacity,
      blurSigma: widget.cfg.blurSigma,
      borderless: widget.cfg.borderless,
      minimal: widget.cfg.minimal,
      segmented: widget.cfg.segmented,
      semanticLabel: t == null ? 'GPU Temp' : 'GPU $t°C',
      onTap: widget.onTap,
      child: Text(
        t == null ? 'GPU --°' : 'GPU $t°',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: tint,
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}

/// System Update badge pill (`Modules/DBar/Widgets/SystemUpdate.qml`).
class DuxSystemUpdatePill extends StatefulWidget {
  const DuxSystemUpdatePill({
    required this.cfg,
    required this.onTap,
    super.key,
  });

  final BarPillsConfig cfg;
  final VoidCallback onTap;

  @override
  State<DuxSystemUpdatePill> createState() => _DuxSystemUpdatePillState();
}

class _DuxSystemUpdatePillState extends State<DuxSystemUpdatePill> {
  static List<String> cachedUpdates = const <String>[];
  static DateTime? lastChecked;

  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (lastChecked == null ||
        DateTime.now().difference(lastChecked!).inMinutes > 30) {
      unawaited(_check());
    }
    _timer = Timer.periodic(const Duration(minutes: 45), (_) {
      unawaited(_check());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    lastChecked = DateTime.now();
    final res = await runDetached(
      'sh',
      const <String>[
        '-c',
        r'if command -v checkupdates >/dev/null 2>&1; then checkupdates; '
        r'elif command -v dnf >/dev/null 2>&1; then dnf check-update -q --cacheonly 2>/dev/null | awk "NF==3 {print \$1}"; fi',
      ],
      timeout: const Duration(seconds: 8),
      maxOutputBytes: 32768,
    );
    final lines = res.stdout
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('Last metadata'))
        .toList(growable: false);
    cachedUpdates = lines;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(
      context,
      frostOpacity: widget.cfg.frostOpacity,
      borderless: widget.cfg.borderless,
    );
    final count = cachedUpdates.length;
    return DuxBarPillSurface(
      pillHeight: widget.cfg.pillHeight,
      frostOpacity: widget.cfg.frostOpacity,
      blurSigma: widget.cfg.blurSigma,
      borderless: widget.cfg.borderless,
      minimal: widget.cfg.minimal,
      segmented: widget.cfg.segmented,
      active: count > 0,
      semanticLabel: 'System Updates ($count)',
      onTap: widget.onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          BarGlyph(
            KitIcons.arrowClockwise,
            size: 12.5,
            color: count > 0 ? c.primary : c.textMuted,
          ),
          if (count > 0) ...<Widget>[
            const SizedBox(width: 5),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: c.primary,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// System Update popout (`Modules/DBar/Popouts/SystemUpdatePopout.qml`).
class DuxSystemUpdatePopout extends StatelessWidget {
  const DuxSystemUpdatePopout({super.key});

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final updates = _DuxSystemUpdatePillState.cachedUpdates;

    return DuxPopoutSurface(
      radius: 18,
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(KitIcons.arrowClockwise, size: 15, color: c.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  zh ? '系统软件包更新 (${updates.length})' : 'System Updates (${updates.length})',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: c.text,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (updates.isEmpty)
            Text(
              zh ? '系统已是最新状态' : 'System is up to date',
              style: TextStyle(
                fontSize: 12,
                color: c.textMuted,
                decoration: TextDecoration.none,
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (final pkg in updates.take(40))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          pkg,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: c.text,
                            decoration: TextDecoration.none,
                          ),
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

/// Interactive Color Picker & Swatch History Popout
/// (`Modules/DBar/Popouts/ColorPickerPopout.qml` + `Modules/ColorPicker/`).
class DuxColorPickerPopout extends StatefulWidget {
  const DuxColorPickerPopout({super.key});

  @override
  State<DuxColorPickerPopout> createState() => _DuxColorPickerPopoutState();
}

class _DuxColorPickerPopoutState extends State<DuxColorPickerPopout> {
  static const List<String> _presetSwatches = <String>[
    '#A6E3A1',
    '#94E2D5',
    '#89B4FA',
    '#CBA6F7',
    '#F38BA8',
    '#FAB387',
    '#F9E2AF',
    '#A0D9E2',
    '#EDCE82',
    '#CDD6F4',
  ];

  late List<String> _history;
  String? _copied;

  @override
  void initState() {
    super.initState();
    final raw = kitStore.read()['duxColorHistory'];
    _history = raw is List
        ? <String>[for (final e in raw) if (e is String && e.startsWith('#')) e]
        : <String>[];
  }

  void _copyHex(String hex) {
    unawaited(Clipboard.setData(ClipboardData(text: hex)));
    setState(() {
      _copied = hex;
      _history = <String>[hex, ..._history.where((h) => h != hex)]
          .take(10)
          .toList(growable: false);
    });
    kitStore.put('duxColorHistory', _history);
  }

  Color _parseHex(String hex) {
    final clean = hex.replaceFirst('#', '');
    final val = int.tryParse(clean, radix: 16);
    if (val == null) return const Color(0xFFA6E3A1);
    return Color(clean.length == 6 ? (0xFF000000 | val) : val);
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
              BarGlyph(KitIcons.dropFill, size: 15, color: c.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  zh ? '屏幕取色器' : 'Color Picker',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: c.text,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              GestureDetector(
                onTap: () => unawaited(ScreenTools.pickColor()),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: c.primary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    zh ? '吸取屏幕颜色' : 'Pick Screen',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: c.onPrimary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _copied != null
                ? (zh ? '已复制 $_copied' : 'Copied $_copied')
                : (zh ? '常用调色板（点击复制）' : 'Swatches (tap to copy)'),
            style: TextStyle(
              fontSize: 11,
              color: _copied != null ? c.primary : c.textMuted,
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: <Widget>[
              for (final hex in _presetSwatches)
                GestureDetector(
                  onTap: () => _copyHex(hex),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: _parseHex(hex),
                      shape: BoxShape.circle,
                      border: Border.all(color: c.popoutBorder, width: 1.5),
                    ),
                  ),
                ),
            ],
          ),
          if (_history.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              zh ? '最近复制' : 'Recent',
              style: TextStyle(
                fontSize: 11,
                color: c.textMuted,
                decoration: TextDecoration.none,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final hex in _history)
                  GestureDetector(
                    onTap: () => _copyHex(hex),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: c.popoutCardBg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: c.popoutBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: _parseHex(hex),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            hex,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: c.text,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// System Tray overflow grid popout (`Modules/DBar/Widgets/TrayOverflowPopout.qml`).
class DuxTrayOverflowPopout extends ConsumerWidget {
  const DuxTrayOverflowPopout({required this.services, super.key});

  final ShellServices services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final trayIds = ref.watch(
      systemTrayProvider.select((items) => <String>[for (final i in items) i.id]),
    );

    return DuxPopoutSurface(
      radius: 16,
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            zh ? '全部托盘图标 (${trayIds.length})' : 'All Tray Items (${trayIds.length})',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: c.textMuted,
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(height: 8),
          services.buildSystemTray(
            context,
            horizontal: true,
            foregroundColor: c.text,
            itemIds: trayIds,
          ),
        ],
      ),
    );
  }
}

/// Battery status, live charge/drain history chart, wattage & power profile
/// popout (`Modules/DBar/Popouts/BatteryPopout.qml` + `BatteryHistoryChart.qml`).
class DuxBatteryPopout extends ConsumerWidget {
  const DuxBatteryPopout({required this.services, super.key});

  final ShellServices services;

  double? _readPowerWatts() {
    try {
      final dir = Directory('/sys/class/power_supply');
      if (!dir.existsSync()) return null;
      for (final e in dir.listSync()) {
        if (e is! Directory) continue;
        final name = e.path.split('/').last;
        if (!name.startsWith('BAT') && !name.contains('battery')) continue;
        final pFile = File('${e.path}/power_now');
        if (pFile.existsSync()) {
          final uw = double.tryParse(pFile.readAsStringSync().trim());
          if (uw != null && uw > 0) return uw / 1e6;
        }
        final cFile = File('${e.path}/current_now');
        final vFile = File('${e.path}/voltage_now');
        if (cFile.existsSync() && vFile.existsSync()) {
          final ua = double.tryParse(cFile.readAsStringSync().trim())?.abs();
          final uv = double.tryParse(vFile.readAsStringSync().trim())?.abs();
          if (ua != null && uv != null && ua > 0 && uv > 0) {
            return (ua * uv) / 1e12;
          }
        }
      }
    } on Object {
      // Ignore inaccessible power_supply sysfs.
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final bat = ref.watch(services.battery);
    final plugged = ref.watch(
      upowerProvider.select((s) => s.snapshot?.onBattery == false),
    );
    final powerState = ref.watch(desktopPowerModesProvider);
    final powerCtrl = ref.read(desktopPowerModesProvider.notifier);
    final cap = bat.capacity ?? 0;
    final charging = bat.charging || bat.held || plugged;
    final watts = _readPowerWatts();

    final profiles = <(String, String)>[
      (PowerProfile.powerSave, zh ? '省电' : 'Power Saver'),
      (PowerProfile.balanced, zh ? '平衡' : 'Balanced'),
      (PowerProfile.performance, zh ? '性能' : 'Performance'),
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
                charging ? BarIcons.boltFill : BarIcons.battery75,
                size: 16,
                color: charging ? c.success : c.primary,
              ),
              const SizedBox(width: 8),
              Text(
                zh ? '电池与电源模式' : 'Battery & Power',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: c.text,
                  decoration: TextDecoration.none,
                ),
              ),
              const Spacer(),
              Text(
                '$cap%',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: c.primary,
                  fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            watts != null
                ? '${charging ? (zh ? '正在充电' : 'Charging') : (zh ? '正在放电' : 'Discharging')}  ${charging ? '+' : '-'}${watts.toStringAsFixed(1)} W'
                : (charging
                      ? (zh ? '已接入电源' : 'Plugged in')
                      : (zh ? '使用电池供电' : 'On battery')),
            style: TextStyle(
              fontSize: 11.5,
              color: c.textMuted,
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(height: 10),
          DuxBatteryHistoryChart(currentPct: cap, charging: charging),
          if (powerState.systemAvailable) ...<Widget>[
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                for (var i = 0; i < profiles.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: GestureDetector(
                      onTap: powerState.systemChanging
                          ? null
                          : () => unawaited(
                              powerCtrl.selectSystemProfile(profiles[i].$1),
                            ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: powerState.systemProfile == profiles[i].$1
                              ? c.primary
                              : c.popoutCardBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: powerState.systemProfile == profiles[i].$1
                                ? c.primary
                                : c.popoutBorder,
                          ),
                        ),
                        child: Text(
                          profiles[i].$2,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: powerState.systemProfile == profiles[i].$1
                                ? c.onPrimary
                                : c.text,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Control Center status pill (`Modules/DBar/Widgets/ControlCenterButton.qml`).
class DuxControlCenterPill extends ConsumerWidget {
  const DuxControlCenterPill({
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
    final c = DuxThemeColors.of(
      context,
      frostOpacity: cfg.frostOpacity,
      borderless: cfg.borderless,
    );
    final btOn = ref.watch(bluetoothProvider.select((s) => s.powered));
    final wifi = ref.watch(services.connectedWifi);
    final volume = ref.watch(services.volume);
    final audio = ref.watch(audioLevelStateProvider).value;
    final muted = (audio?.muted ?? false) || volume <= 0.001;
    final volIcon = muted
        ? BarIcons.speakerSlashFill
        : (volume < 0.34 ? BarIcons.volumeDown : BarIcons.volumeUp);

    return DuxBarPillSurface(
      horizontalPadding: 10,
      pillHeight: cfg.pillHeight,
      frostOpacity: cfg.frostOpacity,
      blurSigma: cfg.blurSigma,
      borderless: cfg.borderless,
      minimal: cfg.minimal,
      segmented: cfg.segmented,
      semanticLabel: 'Control Center',
      onTap: onTap,
      onSecondaryTap: () {
        unawaited(
          shellActions.dispatch(
            const ShellActionEnvelope(id: 'audio.toggle_mute'),
          ),
        );
      },
      onWheel: (dy) {
        final next = (volume + (dy < 0 ? 0.05 : -0.05)).clamp(0.0, 1.0);
        services.commitVolume(next);
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          BarGlyph(
            BarIcons.bluetooth,
            size: 13,
            color: btOn ? c.text : c.textMuted.withValues(alpha: 0.55),
          ),
          const SizedBox(width: 8),
          wifi == null
              ? BarGlyph(BarIcons.wifiSlash, size: 13, color: c.textMuted)
              : WifiGlyph(
                  size: 13,
                  color: c.text,
                  strength: wifiSignalArcs(wifi.strength),
                ),
          const SizedBox(width: 8),
          BarGlyph(
            volIcon,
            size: 13,
            color: muted ? c.textMuted : c.text,
          ),
        ],
      ),
    );
  }
}

/// Notification bell capsule (`Modules/DBar/Widgets/NotificationCenterButton.qml`).
class DuxNotificationBellPill extends ConsumerWidget {
  const DuxNotificationBellPill({
    required this.cfg,
    required this.onTap,
    super.key,
  });

  final BarPillsConfig cfg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = DuxThemeColors.of(
      context,
      frostOpacity: cfg.frostOpacity,
      borderless: cfg.borderless,
    );
    final count = ref.watch(
      desktopNotificationsProvider.select((state) => state.unreadCount),
    );
    final dnd = ref.watch(
      desktopNotificationsProvider.select((state) => state.doNotDisturb),
    );

    return DuxBarPillSurface(
      circular: true,
      active: dnd,
      pillHeight: cfg.pillHeight,
      frostOpacity: cfg.frostOpacity,
      blurSigma: cfg.blurSigma,
      borderless: cfg.borderless,
      minimal: cfg.minimal,
      segmented: cfg.segmented,
      semanticLabel: dnd ? 'Do Not Disturb' : 'Notifications ($count)',
      onTap: onTap,
      onSecondaryTap: () {
        ref.read(desktopNotificationsProvider.notifier).toggleDoNotDisturb();
      },
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: <Widget>[
          BarGlyph(
            dnd ? BarIcons.bellSlash : BarIcons.bell,
            size: 13.5,
            color: dnd ? c.primary : c.text,
          ),
          if (count > 0 && !dnd)
            Positioned(
              right: -2,
              top: -2,
              child: Container(
                width: 5.5,
                height: 5.5,
                decoration: BoxDecoration(
                  color: c.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
