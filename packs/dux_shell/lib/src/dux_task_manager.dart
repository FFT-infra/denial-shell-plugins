import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_services/detached_run.dart'
    show spawnDetachedFireAndForget;
import 'package:denial_services/system_telemetry.dart'
    show systemTelemetryProvider;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dux_theme.dart';

class _TmProcess {
  const _TmProcess({
    required this.pid,
    required this.name,
    required this.cpuPct,
    required this.rssMb,
    required this.state,
  });

  final int pid;
  final String name;
  final double cpuPct;
  final double rssMb;
  final String state;
}

/// Full 3-tab Task Manager & System Monitor translated from
/// `Modules/ProcessList/` and `Modules/Sysmon/` (`Processes`, `Performance`
/// sparklines, and `Disks` partition bars).
class DuxTaskManagerPopout extends ConsumerStatefulWidget {
  const DuxTaskManagerPopout({super.key});

  @override
  ConsumerState<DuxTaskManagerPopout> createState() =>
      _DuxTaskManagerPopoutState();
}

class _DuxTaskManagerPopoutState extends ConsumerState<DuxTaskManagerPopout> {
  int _tab = 0; // 0: Processes, 1: Performance, 2: Disks
  int _sortBy = 0; // 0: CPU, 1: RAM, 2: PID
  int _filterMode = 0; // 0: All, 1: High CPU, 2: High RAM
  int? _selectedPid;
  String _query = '';
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  List<_TmProcess> _procs = const <_TmProcess>[];
  Map<int, int> _prevJiffies = const <int, int>{};
  int _prevTotalJiffies = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(_sampleProcesses().then((_) {
      Future<void>.delayed(const Duration(milliseconds: 280), () {
        if (mounted) unawaited(_sampleProcesses());
      });
    }));
    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (_tab == 0) unawaited(_sampleProcesses());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<int> _readTotalCpuJiffies() async {
    try {
      final line = (await File('/proc/stat').readAsString()).split('\n').first;
      final parts = line.trim().split(RegExp(r'\s+'));
      var sum = 0;
      for (var i = 1; i < parts.length; i++) {
        sum += int.tryParse(parts[i]) ?? 0;
      }
      return sum;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _sampleProcesses() async {
    try {
      final totalNow = await _readTotalCpuJiffies();
      final totalDelta = math.max(1, totalNow - _prevTotalJiffies);
      final procDir = Directory('/proc');
      final nextJiffies = <int, int>{};
      final out = <_TmProcess>[];

      await for (final entity in procDir.list(followLinks: false)) {
        final base = entity.path.split('/').last;
        final pid = int.tryParse(base);
        if (pid == null) continue;
        try {
          final statRaw = await File('${entity.path}/stat').readAsString();
          final open = statRaw.indexOf('(');
          final close = statRaw.lastIndexOf(')');
          if (open < 0 || close <= open) continue;
          final name = statRaw.substring(open + 1, close);
          final rest = statRaw.substring(close + 2).trim().split(RegExp(r'\s+'));
          if (rest.length < 22) continue;
          final state = rest[0];
          final utime = int.tryParse(rest[11]) ?? 0;
          final stime = int.tryParse(rest[12]) ?? 0;
          final rssPages = int.tryParse(rest[21]) ?? 0;
          final jiffies = utime + stime;
          nextJiffies[pid] = jiffies;
          final prev = _prevJiffies[pid];
          final cpuPct = (prev != null && _prevTotalJiffies > 0 && jiffies >= prev)
              ? ((jiffies - prev) / totalDelta * 100.0 * Platform.numberOfProcessors)
                    .clamp(0.0, 999.0)
              : 0.0;
          out.add(
            _TmProcess(
              pid: pid,
              name: name,
              cpuPct: cpuPct,
              rssMb: (rssPages * 4.0) / 1024.0,
              state: state,
            ),
          );
        } catch (_) {}
      }
      _prevJiffies = nextJiffies;
      _prevTotalJiffies = totalNow;
      if (mounted) setState(() => _procs = out);
    } catch (_) {}
  }

  void _sendSignal(int pid, String signal) {
    spawnDetachedFireAndForget('kill', <String>['-$signal', '$pid']);
    Future<void>.delayed(const Duration(milliseconds: 350), () {
      if (mounted) unawaited(_sampleProcesses());
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final tabs = <String>[
      zh ? '进程' : 'Processes',
      zh ? '性能曲线' : 'Performance',
      zh ? '磁盘分区' : 'Disks',
    ];

    return DuxPopoutSurface(
      radius: 20,
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(KitIcons.cpu, size: 15, color: c.primary),
              const SizedBox(width: 8),
              Text(
                zh ? '系统监视器' : 'System Monitor',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: c.text,
                  decoration: TextDecoration.none,
                ),
              ),
              const Spacer(),
              for (var i = 0; i < tabs.length; i++)
                GestureDetector(
                  onTap: () => setState(() => _tab = i),
                  child: Container(
                    margin: const EdgeInsets.only(left: 5),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _tab == i ? c.primary : c.popoutCardBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      tabs[i],
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _tab == i ? c.onPrimary : c.textMuted,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          switch (_tab) {
            0 => _buildProcessesTab(c, zh),
            1 => _buildPerformanceTab(c, zh),
            _ => _buildDisksTab(c, zh),
          },
        ],
      ),
    );
  }

  Widget _buildProcessesTab(DuxThemeColors c, bool zh) {
    final q = _query.trim().toLowerCase();
    final filtered = _procs.where((p) {
      if (q.isEmpty && p.rssMb < 0.5) return false;
      if (q.isNotEmpty &&
          !p.name.toLowerCase().contains(q) &&
          !'${p.pid}'.contains(q)) {
        return false;
      }
      if (_filterMode == 1 && p.cpuPct < 1.0) return false;
      if (_filterMode == 2 && p.rssMb < 80.0) return false;
      return true;
    }).toList();

    filtered.sort((a, b) => switch (_sortBy) {
      0 => () {
        final cmp = b.cpuPct.compareTo(a.cpuPct);
        return cmp != 0 ? cmp : b.rssMb.compareTo(a.rssMb);
      }(),
      1 => b.rssMb.compareTo(a.rssMb),
      _ => a.pid.compareTo(b.pid),
    });

    final selected = _selectedPid == null
        ? null
        : _procs.where((p) => p.pid == _selectedPid).firstOrNull;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Container(
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: c.popoutCardBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.popoutBorder),
                ),
                alignment: Alignment.centerLeft,
                child: EditableText(
                  controller: _searchCtrl,
                  focusNode: _searchFocus,
                  style: TextStyle(fontSize: 12, color: c.text),
                  cursorColor: c.primary,
                  backgroundCursorColor: c.textMuted,
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
            ),
            const SizedBox(width: 6),
            for (final s in <(int, String)>[
              (0, 'CPU'),
              (1, 'RAM'),
              (2, 'PID'),
            ])
              GestureDetector(
                onTap: () => setState(() => _sortBy = s.$1),
                child: Container(
                  margin: const EdgeInsets.only(left: 4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: _sortBy == s.$1
                        ? c.primary.withValues(alpha: 0.22)
                        : c.popoutCardBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    s.$2,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: _sortBy == s.$1 ? c.primary : c.textMuted,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: <Widget>[
            for (final f in <(int, String)>[
              (0, zh ? '全部 (${_procs.length})' : 'All (${_procs.length})'),
              (1, zh ? '高 CPU' : 'High CPU'),
              (2, zh ? '高内存' : 'High RAM'),
            ])
              GestureDetector(
                onTap: () => setState(() => _filterMode = f.$1),
                child: Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _filterMode == f.$1 ? c.primary : c.popoutCardBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    f.$2,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: _filterMode == f.$1 ? c.onPrimary : c.textMuted,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 230),
          child: SingleChildScrollView(
            child: Column(
              children: <Widget>[
                for (final p in filtered.take(28))
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(
                      () => _selectedPid = _selectedPid == p.pid ? null : p.pid,
                    ),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 4),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _selectedPid == p.pid
                            ? c.primary.withValues(alpha: 0.20)
                            : c.popoutCardBg,
                        borderRadius: BorderRadius.circular(10),
                        border: _selectedPid == p.pid
                            ? Border.all(
                                color: c.primary.withValues(alpha: 0.55),
                              )
                            : null,
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              '${p.name}  #${p.pid}',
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
                          SizedBox(
                            width: 48,
                            child: Text(
                              '${p.cpuPct.toStringAsFixed(1)}%',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 11,
                                color: p.cpuPct >= 30 ? c.warning : c.primary,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 56,
                            child: Text(
                              '${p.rssMb.round()}M',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 11,
                                color: c.textMuted,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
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
          ),
        ),
        if (selected != null) ...<Widget>[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: c.popoutCardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.primary.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '${selected.name} (PID ${selected.pid}, ${selected.state})',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: c.text,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
                _sigChip(
                  c,
                  label: selected.state == 'T'
                      ? (zh ? '继续' : 'Cont')
                      : (zh ? '暂停' : 'Stop'),
                  color: c.warning,
                  onTap: () => _sendSignal(
                    selected.pid,
                    selected.state == 'T' ? 'CONT' : 'STOP',
                  ),
                ),
                const SizedBox(width: 5),
                _sigChip(
                  c,
                  label: 'TERM',
                  color: c.danger,
                  onTap: () => _sendSignal(selected.pid, 'TERM'),
                ),
                const SizedBox(width: 5),
                _sigChip(
                  c,
                  label: 'KILL',
                  color: c.danger,
                  onTap: () => _sendSignal(selected.pid, 'KILL'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _sigChip(
    DuxThemeColors c, {
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: color,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }

  Widget _buildPerformanceTab(DuxThemeColors c, bool zh) {
    final telemetry = ref.watch(systemTelemetryProvider);
    final cpuPct = ((telemetry.cpuUsage ?? 0.0) * 100).round();
    final ramPct = telemetry.memory.ramTotalBytes > 0
        ? (telemetry.memory.ramUsageRatio * 100).round()
        : 0;
    final rxKb = telemetry.totalRxBytesPerSec / 1024;
    final txKb = telemetry.totalTxBytesPerSec / 1024;
    final temp = telemetry.temperatureC;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _sparkCard(
          c,
          title: 'CPU',
          reading: '$cpuPct%${temp != null ? '   ${temp.round()}°C' : ''}',
          values: telemetry.cpuHistory,
          maxY: 1.0,
          color: c.primary,
        ),
        const SizedBox(height: 8),
        _sparkCard(
          c,
          title: zh ? '内存 (RAM)' : 'Memory',
          reading:
              '${telemetry.memory.ramUsedGiB.toStringAsFixed(1)} / ${telemetry.memory.ramTotalGiB.toStringAsFixed(1)} GiB ($ramPct%)',
          values: <double>[telemetry.memory.ramUsageRatio],
          maxY: 1.0,
          color: c.warning,
        ),
        const SizedBox(height: 8),
        _sparkCard(
          c,
          title: zh ? '网络吞吐' : 'Network',
          reading:
              '↓ ${rxKb >= 1024 ? '${(rxKb / 1024).toStringAsFixed(1)} MB/s' : '${rxKb.round()} KB/s'}   ↑ ${txKb >= 1024 ? '${(txKb / 1024).toStringAsFixed(1)} MB/s' : '${txKb.round()} KB/s'}',
          values: telemetry.totalRxHistory,
          maxY: math.max(
            64 * 1024.0,
            telemetry.totalRxHistory.fold<double>(0.0, math.max),
          ),
          color: c.success,
        ),
      ],
    );
  }

  Widget _sparkCard(
    DuxThemeColors c, {
    required String title,
    required String reading,
    required List<double> values,
    required double maxY,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: c.popoutCardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.popoutBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: c.text,
                  decoration: TextDecoration.none,
                ),
              ),
              const Spacer(),
              Text(
                reading,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: color,
                  fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 44,
            child: CustomPaint(
              painter: _SparklinePainter(
                values: values,
                maxY: maxY,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDisksTab(DuxThemeColors c, bool zh) {
    final disks = ref.watch(systemTelemetryProvider.select((s) => s.disks));
    if (disks.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: Text(
            zh ? '正在加载磁盘挂载信息...' : 'Loading mounted disks...',
            style: TextStyle(
              fontSize: 12,
              color: c.textMuted,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 260),
      child: SingleChildScrollView(
        child: Column(
          children: <Widget>[
            for (final d in disks)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: c.popoutCardBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.popoutBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        BarGlyph(KitIcons.folder, size: 13, color: c.primary),
                        const SizedBox(width: 6),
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
                          '${(d.usedBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} / ${(d.totalBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GiB (${d.usedPercent}%)',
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
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: SizedBox(
                        height: 6,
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
        ),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  const _SparklinePainter({
    required this.values,
    required this.maxY,
    required this.color,
  });

  final List<double> values;
  final double maxY;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = color.withValues(alpha: 0.12)
      ..strokeWidth = 0.8;
    canvas.drawLine(
      Offset(0, size.height * 0.5),
      Offset(size.width, size.height * 0.5),
      grid,
    );
    if (values.isEmpty) return;

    final denom = maxY <= 0 ? 1.0 : maxY;
    final path = Path();
    final fill = Path();
    final n = values.length;
    for (var i = 0; i < n; i++) {
      final x = n == 1 ? size.width : (i / (n - 1)) * size.width;
      final y = size.height * (1.0 - (values[i] / denom).clamp(0.0, 1.0));
      if (i == 0) {
        path.moveTo(x, y);
        fill
          ..moveTo(x, size.height)
          ..lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fill.lineTo(x, y);
      }
    }
    if (n == 1) {
      final y = size.height * (1.0 - (values.first / denom).clamp(0.0, 1.0));
      path
        ..moveTo(0, y)
        ..lineTo(size.width, y);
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

    canvas.drawPath(fill, Paint()..color = color.withValues(alpha: 0.18));
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 1.8
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) =>
      oldDelegate.values.length != values.length ||
      oldDelegate.maxY != maxY ||
      oldDelegate.color != color ||
      (values.isNotEmpty &&
          oldDelegate.values.isNotEmpty &&
          oldDelegate.values.last != values.last);
}
