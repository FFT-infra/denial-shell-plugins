import 'dart:io';
import 'dart:math' as math;

import 'package:denial_shell_kit/detached_run.dart';

/// Pure-Dart data models, Linux `/proc` & `/sys` parsers, and `df -kP` reader
/// for system telemetry. Contains zero Flutter imports so unit tests can run
/// directly under `dart`.

/// Raw byte counters for one network interface from `/proc/net/dev`.
class NetDevCounters {
  const NetDevCounters({
    required this.interfaceName,
    required this.rxBytes,
    required this.txBytes,
    this.rxPackets = 0,
    this.txPackets = 0,
  });

  final String interfaceName;
  final int rxBytes;
  final int txBytes;
  final int rxPackets;
  final int txPackets;

  bool get isLoopback => interfaceName == 'lo';
  bool get hasTraffic => rxBytes > 0 || txBytes > 0;
}

/// Live throughput and rolling history for a single network interface.
class NetInterfaceRate {
  const NetInterfaceRate({
    required this.interfaceName,
    required this.rxBytesPerSec,
    required this.txBytesPerSec,
    required this.totalRxBytes,
    required this.totalTxBytes,
    this.rxHistory = const <double>[],
    this.txHistory = const <double>[],
    this.operUp = false,
  });

  final String interfaceName;
  final double rxBytesPerSec;
  final double txBytesPerSec;
  final int totalRxBytes;
  final int totalTxBytes;
  final List<double> rxHistory;
  final List<double> txHistory;
  final bool operUp;

  double get combinedBytesPerSec => rxBytesPerSec + txBytesPerSec;
}

/// Memory and swap usage parsed from `/proc/meminfo`.
class MemoryStats {
  const MemoryStats({
    required this.ramTotalBytes,
    required this.ramUsedBytes,
    required this.ramAvailableBytes,
    required this.swapTotalBytes,
    required this.swapUsedBytes,
    required this.swapFreeBytes,
  });

  static const MemoryStats empty = MemoryStats(
    ramTotalBytes: 0,
    ramUsedBytes: 0,
    ramAvailableBytes: 0,
    swapTotalBytes: 0,
    swapUsedBytes: 0,
    swapFreeBytes: 0,
  );

  final int ramTotalBytes;
  final int ramUsedBytes;
  final int ramAvailableBytes;
  final int swapTotalBytes;
  final int swapUsedBytes;
  final int swapFreeBytes;

  double get ramUsageRatio =>
      ramTotalBytes > 0 ? (ramUsedBytes / ramTotalBytes).clamp(0.0, 1.0) : 0.0;

  double get swapUsageRatio => swapTotalBytes > 0
      ? (swapUsedBytes / swapTotalBytes).clamp(0.0, 1.0)
      : 0.0;

  bool get hasSwap => swapTotalBytes > 0;
  double get ramTotalGiB => ramTotalBytes / (1024 * 1024 * 1024);
  double get ramUsedGiB => ramUsedBytes / (1024 * 1024 * 1024);
  double get swapTotalGiB => swapTotalBytes / (1024 * 1024 * 1024);
  double get swapUsedGiB => swapUsedBytes / (1024 * 1024 * 1024);
}

/// Aggregate CPU jiffy counters from `/proc/stat`.
class CpuStatSample {
  const CpuStatSample({required this.busy, required this.total});

  final int busy;
  final int total;

  /// Returns 0.0–1.0 utilization between two snapshots, or `null` if counters
  /// did not advance or wrapped.
  static double? usageBetween(CpuStatSample previous, CpuStatSample next) {
    final totalDelta = next.total - previous.total;
    final busyDelta = next.busy - previous.busy;
    if (totalDelta <= 0 || busyDelta < 0) return null;
    return (busyDelta / totalDelta).clamp(0.0, 1.0);
  }
}

/// Best CPU/SoC thermal sensor reading from `/sys/class/hwmon` or
/// `/sys/class/thermal`.
class ThermalReading {
  const ThermalReading({
    required this.celsius,
    required this.source,
    this.label = '',
  });

  final double celsius;
  final String source;
  final String label;
}

/// One mounted filesystem entry parsed from `df -kP`.
class DiskUsageEntry {
  const DiskUsageEntry({
    required this.filesystem,
    required this.mountPoint,
    required this.totalBytes,
    required this.usedBytes,
    required this.availableBytes,
    required this.usedRatio,
  });

  final String filesystem;
  final String mountPoint;
  final int totalBytes;
  final int usedBytes;
  final int availableBytes;
  final double usedRatio;

  int get usedPercent => (usedRatio * 100).round().clamp(0, 100);
}

/// Complete telemetry snapshot published by `systemTelemetryProvider`.
class SystemTelemetryState {
  const SystemTelemetryState({
    this.cpuUsage,
    this.cpuHistory = const <double>[],
    this.memory = MemoryStats.empty,
    this.thermal,
    this.networkInterfaces = const <NetInterfaceRate>[],
    this.totalRxBytesPerSec = 0.0,
    this.totalTxBytesPerSec = 0.0,
    this.totalRxHistory = const <double>[],
    this.totalTxHistory = const <double>[],
    this.disks = const <DiskUsageEntry>[],
    this.lastUpdated,
    this.disksUpdatedAt,
    this.loading = true,
  });

  final double? cpuUsage;
  final List<double> cpuHistory;
  final MemoryStats memory;
  final ThermalReading? thermal;
  final List<NetInterfaceRate> networkInterfaces;
  final double totalRxBytesPerSec;
  final double totalTxBytesPerSec;
  final List<double> totalRxHistory;
  final List<double> totalTxHistory;
  final List<DiskUsageEntry> disks;
  final DateTime? lastUpdated;
  final DateTime? disksUpdatedAt;
  final bool loading;

  double? get temperatureC => thermal?.celsius;

  /// Primary active interface (highest live throughput, or first active link).
  NetInterfaceRate? get primaryNetwork {
    if (networkInterfaces.isEmpty) return null;
    var best = networkInterfaces.first;
    for (final iface in networkInterfaces.skip(1)) {
      if (iface.combinedBytesPerSec > best.combinedBytesPerSec) {
        best = iface;
      }
    }
    return best;
  }

  /// Root (`/`) mount if present, otherwise first available disk.
  DiskUsageEntry? get rootDisk {
    for (final disk in disks) {
      if (disk.mountPoint == '/') return disk;
    }
    return disks.isEmpty ? null : disks.first;
  }

  SystemTelemetryState copyWith({
    double? cpuUsage,
    List<double>? cpuHistory,
    MemoryStats? memory,
    ThermalReading? thermal,
    bool clearThermal = false,
    List<NetInterfaceRate>? networkInterfaces,
    double? totalRxBytesPerSec,
    double? totalTxBytesPerSec,
    List<double>? totalRxHistory,
    List<double>? totalTxHistory,
    List<DiskUsageEntry>? disks,
    DateTime? lastUpdated,
    DateTime? disksUpdatedAt,
    bool? loading,
  }) {
    return SystemTelemetryState(
      cpuUsage: cpuUsage ?? this.cpuUsage,
      cpuHistory: cpuHistory ?? this.cpuHistory,
      memory: memory ?? this.memory,
      thermal: clearThermal ? null : (thermal ?? this.thermal),
      networkInterfaces: networkInterfaces ?? this.networkInterfaces,
      totalRxBytesPerSec: totalRxBytesPerSec ?? this.totalRxBytesPerSec,
      totalTxBytesPerSec: totalTxBytesPerSec ?? this.totalTxBytesPerSec,
      totalRxHistory: totalRxHistory ?? this.totalRxHistory,
      totalTxHistory: totalTxHistory ?? this.totalTxHistory,
      disks: disks ?? this.disks,
      lastUpdated: lastUpdated ?? this.lastUpdated,
      disksUpdatedAt: disksUpdatedAt ?? this.disksUpdatedAt,
      loading: loading ?? this.loading,
    );
  }
}

/// Pure-Dart parsers and math helpers for Linux procfs/sysfs/df telemetry.
abstract final class SystemTelemetryParsers {
  static final RegExp _whitespace = RegExp(r'\s+');
  static final RegExp _tempInputPattern = RegExp(r'^temp\d+_input$');

  static const Set<String> _pseudoFilesystems = <String>{
    'tmpfs',
    'devtmpfs',
    'efivarfs',
    'squashfs',
    'overlay',
    'proc',
    'sysfs',
    'devpts',
    'cgroup',
    'cgroup2',
    'pstore',
    'bpf',
    'tracefs',
    'securityfs',
    'debugfs',
    'configfs',
    'fusectl',
    'hugetlbfs',
    'mqueue',
    'ramfs',
    'autofs',
    'fuse.portal',
    'portal',
  };

  /// Parses `/proc/net/dev` into per-interface counters. Loopback (`lo`) is
  /// excluded by default.
  static List<NetDevCounters> parseProcNetDev(
    String content, {
    bool includeLoopback = false,
  }) {
    final result = <NetDevCounters>[];
    for (final rawLine in content.split('\n')) {
      final colon = rawLine.indexOf(':');
      if (colon <= 0) continue;
      final iface = rawLine.substring(0, colon).trim();
      if (iface.isEmpty) continue;
      if (!includeLoopback && iface == 'lo') continue;

      final rest = rawLine.substring(colon + 1).trim();
      if (rest.isEmpty) continue;
      final cols = rest.split(_whitespace);
      if (cols.length < 10) continue;

      final rxBytes = int.tryParse(cols[0]);
      final rxPackets = int.tryParse(cols[1]);
      final txBytes = int.tryParse(cols[8]);
      final txPackets = int.tryParse(cols[9]);
      if (rxBytes == null || txBytes == null) continue;

      result.add(
        NetDevCounters(
          interfaceName: iface,
          rxBytes: rxBytes,
          txBytes: txBytes,
          rxPackets: rxPackets ?? 0,
          txPackets: txPackets ?? 0,
        ),
      );
    }
    return List<NetDevCounters>.unmodifiable(result);
  }

  /// Computes RX/TX bytes/sec rates between [previous] and [current] over
  /// [elapsed].
  ///
  /// When [onlyActive] is true, filters to interfaces that are in
  /// [upInterfaces], have live rate > 0, or (when [upInterfaces] is null) have
  /// carried traffic (`hasTraffic`).
  static List<NetInterfaceRate> computeNetRates({
    required Map<String, NetDevCounters> previous,
    required List<NetDevCounters> current,
    required Duration elapsed,
    Map<String, List<double>> rxHistory = const <String, List<double>>{},
    Map<String, List<double>> txHistory = const <String, List<double>>{},
    Set<String>? upInterfaces,
    bool onlyActive = true,
    int maxHistory = 45,
  }) {
    final seconds = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    final rates = <NetInterfaceRate>[];
    for (final curr in current) {
      if (curr.isLoopback) continue;
      final prev = previous[curr.interfaceName];
      var rxRate = 0.0;
      var txRate = 0.0;
      if (prev != null && seconds > 0) {
        final rxDelta = curr.rxBytes - prev.rxBytes;
        final txDelta = curr.txBytes - prev.txBytes;
        if (rxDelta >= 0) rxRate = rxDelta / seconds;
        if (txDelta >= 0) txRate = txDelta / seconds;
      }
      final isUp = upInterfaces?.contains(curr.interfaceName) ?? false;
      final active = upInterfaces != null
          ? (isUp || rxRate > 0 || txRate > 0)
          : (curr.hasTraffic || rxRate > 0 || txRate > 0);
      if (onlyActive && !active) continue;

      rates.add(
        NetInterfaceRate(
          interfaceName: curr.interfaceName,
          rxBytesPerSec: rxRate,
          txBytesPerSec: txRate,
          totalRxBytes: curr.rxBytes,
          totalTxBytes: curr.txBytes,
          rxHistory: appendHistory(
            rxHistory[curr.interfaceName] ?? const <double>[],
            rxRate,
            maxLength: maxHistory,
          ),
          txHistory: appendHistory(
            txHistory[curr.interfaceName] ?? const <double>[],
            txRate,
            maxLength: maxHistory,
          ),
          operUp: isUp,
        ),
      );
    }
    return List<NetInterfaceRate>.unmodifiable(rates);
  }

  /// Appends [value] to [history], capping length to [maxLength].
  static List<double> appendHistory(
    List<double> history,
    double value, {
    int maxLength = 45,
  }) {
    if (maxLength <= 0) return const <double>[];
    final next = <double>[...history, value];
    if (next.length > maxLength) {
      next.removeRange(0, next.length - maxLength);
    }
    return List<double>.unmodifiable(next);
  }

  /// Parses `/proc/meminfo` for RAM and Swap totals and usage.
  static MemoryStats parseProcMeminfo(String content) {
    int memTotalKb = 0;
    int memFreeKb = 0;
    int? memAvailableKb;
    int buffersKb = 0;
    int cachedKb = 0;
    int swapTotalKb = 0;
    int swapFreeKb = 0;

    for (final line in content.split('\n')) {
      final colon = line.indexOf(':');
      if (colon <= 0) continue;
      final key = line.substring(0, colon);
      final rest = line.substring(colon + 1).trim();
      if (rest.isEmpty) continue;
      final firstToken = rest.split(_whitespace).first;
      final kb = int.tryParse(firstToken);
      if (kb == null || kb < 0) continue;

      switch (key) {
        case 'MemTotal':
          memTotalKb = kb;
        case 'MemFree':
          memFreeKb = kb;
        case 'MemAvailable':
          memAvailableKb = kb;
        case 'Buffers':
          buffersKb = kb;
        case 'Cached':
          cachedKb = kb;
        case 'SwapTotal':
          swapTotalKb = kb;
        case 'SwapFree':
          swapFreeKb = kb;
      }
    }

    final availKb = (memAvailableKb ?? (memFreeKb + buffersKb + cachedKb))
        .clamp(0, memTotalKb);
    final usedKb = math.max(0, memTotalKb - availKb);
    final clampedSwapFreeKb = swapFreeKb.clamp(0, swapTotalKb);
    final swapUsedKb = math.max(0, swapTotalKb - clampedSwapFreeKb);

    return MemoryStats(
      ramTotalBytes: memTotalKb * 1024,
      ramUsedBytes: usedKb * 1024,
      ramAvailableBytes: availKb * 1024,
      swapTotalBytes: swapTotalKb * 1024,
      swapUsedBytes: swapUsedKb * 1024,
      swapFreeBytes: clampedSwapFreeKb * 1024,
    );
  }

  /// Parses the aggregate `cpu` row of `/proc/stat`.
  static CpuStatSample? parseProcStat(String content) {
    var start = 0;
    if (!content.startsWith('cpu ')) {
      final marker = content.indexOf('\ncpu ');
      if (marker < 0) return null;
      start = marker + 1;
    }
    final newline = content.indexOf('\n', start);
    final end = newline < 0 ? content.length : newline;
    var offset = start + 4;
    var count = 0;
    var total = 0;
    var idle = 0;
    while (offset < end) {
      if (content.codeUnitAt(offset) == 0x20) {
        offset++;
        continue;
      }
      final fieldStart = offset;
      while (offset < end && content.codeUnitAt(offset) != 0x20) {
        offset++;
      }
      final value = int.tryParse(content.substring(fieldStart, offset));
      if (value == null || value < 0) return null;
      if (count < 8) total += value;
      if (count == 3 || count == 4) idle += value;
      count++;
    }
    return count < 8 ? null : CpuStatSample(busy: total - idle, total: total);
  }

  /// Parses Linux sysfs temperature values (normally millidegrees Celsius,
  /// while also accepting plain °C for test fixtures/unusual drivers).
  static double? parseThermalCelsius(String content) {
    final raw = double.tryParse(content.trim());
    if (raw == null || !raw.isFinite) return null;
    final celsius = raw.abs() >= 1000.0 ? raw / 1000.0 : raw;
    if (celsius < -50.0 || celsius > 200.0) return null;
    return celsius;
  }

  /// Scores a hwmon sensor `(name, label)` for CPU/SoC preference. Negative
  /// scores indicate non-CPU sensors that should be ignored.
  static int scoreHwmonSensor(String name, {String label = ''}) {
    final normName = name.trim().toLowerCase();
    final normLabel = label.trim().toLowerCase();
    if (normName.isEmpty) return -1;
    if (_isExcludedSensor(normName) || _isExcludedSensor(normLabel)) {
      return -1;
    }

    var base = switch (normName) {
      'coretemp' ||
      'k10temp' ||
      'zenpower' ||
      'cpu_thermal' ||
      'cpu-thermal' =>
        100,
      'acpitz' => 60,
      _ => -1,
    };

    if (base < 0) {
      if (normName.startsWith('cpuss')) {
        base = 95;
      } else if (RegExp(r'^cpu\d*').hasMatch(normName) ||
          normName.contains('cpu')) {
        base = 85;
      } else if (normName.contains('soc')) {
        base = 75;
      } else {
        return -1;
      }
    }

    var bonus = 0;
    if (normLabel.startsWith('package id')) {
      bonus = 30;
    } else if (normLabel == 'tctl') {
      bonus = 25;
    } else if (normLabel == 'tdie') {
      bonus = 20;
    } else if (normLabel.contains('cpu')) {
      bonus = 15;
    } else if (normLabel.contains('soc')) {
      bonus = 10;
    } else if (normLabel.contains('core')) {
      bonus = 5;
    }
    return base + bonus;
  }

  /// Scores a `/sys/class/thermal/thermal_zone*/type` string for CPU/SoC
  /// preference. Negative scores indicate non-CPU zones.
  static int scoreThermalZoneType(String type) {
    final norm = type.trim().toLowerCase();
    if (norm.isEmpty || _isExcludedSensor(norm)) return -1;
    if (norm == 'x86_pkg_temp') return 120;
    if (norm.startsWith('cpuss')) return 110;
    if (norm == 'cpu_thermal' || norm == 'cpu-thermal') return 105;
    if (norm.contains('cpu')) return 90;
    if (norm.contains('package') || norm.contains('pkg')) return 85;
    if (norm.contains('soc')) return 75;
    if (norm == 'acpitz') return 60;
    if (norm.contains('tsens')) return 40;
    return -1;
  }

  static bool _isExcludedSensor(String normalized) {
    return normalized.contains('gpu') ||
        normalized.contains('batt') ||
        normalized.contains('usb') ||
        normalized.contains('wls') ||
        normalized.contains('ucsi') ||
        normalized.contains('wifi') ||
        normalized.contains('iwlwifi') ||
        normalized.contains('ath12k') ||
        normalized.contains('nvme') ||
        normalized.contains('pmic') ||
        normalized.contains('mem_thermal') ||
        normalized.contains('ddr') ||
        normalized.contains('modem');
  }

  static bool isTemperatureInputName(String fileName) =>
      _tempInputPattern.hasMatch(fileName);

  /// Parses POSIX `df -kP` output. Pseudo filesystems (`tmpfs`, `devtmpfs`,
  /// `squashfs`, etc.) are filtered out unless [includePseudo] is true.
  static List<DiskUsageEntry> parseDfKp(
    String output, {
    bool includePseudo = false,
  }) {
    final entries = <DiskUsageEntry>[];
    final seenMounts = <String>{};
    final lineMatcher = RegExp(
      r'^(\S+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)%\s+(.+)$',
    );

    for (final rawLine in output.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('Filesystem')) continue;
      final match = lineMatcher.firstMatch(line);
      if (match == null) continue;

      final filesystem = match.group(1)!;
      final totalKb = int.tryParse(match.group(2)!);
      final usedKb = int.tryParse(match.group(3)!);
      final availKb = int.tryParse(match.group(4)!);
      final percent = int.tryParse(match.group(5)!);
      final mountPoint = match.group(6)!.trim();
      if (totalKb == null || usedKb == null || availKb == null) continue;
      if (totalKb <= 0 || mountPoint.isEmpty) continue;

      if (!includePseudo && _isPseudoFilesystem(filesystem, mountPoint)) {
        continue;
      }
      if (!seenMounts.add(mountPoint)) continue;

      final totalBytes = totalKb * 1024;
      final usedBytes = usedKb * 1024;
      final availBytes = availKb * 1024;
      final ratio = totalBytes > 0
          ? (usedBytes / totalBytes).clamp(0.0, 1.0)
          : ((percent ?? 0) / 100.0).clamp(0.0, 1.0);

      entries.add(
        DiskUsageEntry(
          filesystem: filesystem,
          mountPoint: mountPoint,
          totalBytes: totalBytes,
          usedBytes: usedBytes,
          availableBytes: availBytes,
          usedRatio: ratio,
        ),
      );
    }
    return List<DiskUsageEntry>.unmodifiable(entries);
  }

  static bool _isPseudoFilesystem(String filesystem, String mountPoint) {
    final lowerFs = filesystem.toLowerCase();
    if (_pseudoFilesystems.contains(lowerFs)) return true;
    if (mountPoint.startsWith('/snap/') || mountPoint.startsWith('/sys/')) {
      return true;
    }
    if (mountPoint == '/dev' ||
        mountPoint.startsWith('/dev/') ||
        mountPoint == '/proc' ||
        mountPoint.startsWith('/proc/') ||
        mountPoint.startsWith('/run/')) {
      return true;
    }
    return false;
  }

  /// Formats a byte-per-second throughput compactly (`0 B/s`, `420 B/s`,
  /// `18.4 KB/s`, `3.2 MB/s`).
  static String formatRate(double bytesPerSec) {
    final v = bytesPerSec < 0 ? 0.0 : bytesPerSec;
    if (v < 1024) return '${v.round()} B/s';
    if (v < 1024 * 1024) return '${(v / 1024).toStringAsFixed(1)} KB/s';
    if (v < 1024 * 1024 * 1024) {
      return '${(v / (1024 * 1024)).toStringAsFixed(1)} MB/s';
    }
    return '${(v / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB/s';
  }

  /// Formats a byte count compactly (`512 B`, `4.2 GB`, `1.1 TB`).
  static String formatBytes(int bytes) {
    final v = bytes < 0 ? 0 : bytes;
    if (v < 1024) return '$v B';
    if (v < 1024 * 1024) return '${(v / 1024).toStringAsFixed(1)} KB';
    if (v < 1024 * 1024 * 1024) {
      return '${(v / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (v < 1024 * 1024 * 1024 * 1024) {
      return '${(v / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }
    return '${(v / (1024 * 1024 * 1024 * 1024)).toStringAsFixed(2)} TB';
  }
}

/// Stateful collector reading Linux procfs/sysfs and `df -kP` via `detached_run`.
/// Paths can be overridden for unit testing against synthetic directories.
class SystemTelemetryCollector {
  SystemTelemetryCollector({
    this.procNetDevPath = '/proc/net/dev',
    this.procMeminfoPath = '/proc/meminfo',
    this.procStatPath = '/proc/stat',
    this.netSysRoot = '/sys/class/net',
    this.hwmonRoot = '/sys/class/hwmon',
    this.thermalRoot = '/sys/class/thermal',
    this.maxHistory = 45,
    Future<List<DiskUsageEntry>> Function()? diskReader,
  }) : _diskReader = diskReader ?? readDisks;

  final String procNetDevPath;
  final String procMeminfoPath;
  final String procStatPath;
  final String netSysRoot;
  final String hwmonRoot;
  final String thermalRoot;
  final int maxHistory;
  final Future<List<DiskUsageEntry>> Function() _diskReader;

  CpuStatSample? _prevCpu;
  Map<String, NetDevCounters> _prevNet = const <String, NetDevCounters>{};
  DateTime? _prevNetAt;
  final Map<String, List<double>> _ifaceRxHistory = <String, List<double>>{};
  final Map<String, List<double>> _ifaceTxHistory = <String, List<double>>{};
  List<double> _cpuHistory = const <double>[];
  List<double> _totalRxHistory = const <double>[];
  List<double> _totalTxHistory = const <double>[];
  ({File file, String source, String label})? _cachedThermalSensor;
  bool _thermalSearched = false;

  static Future<List<DiskUsageEntry>> readDisks() async {
    try {
      final result = await runDetached(
        'df',
        const <String>['-kP'],
        timeout: const Duration(seconds: 3),
        maxOutputBytes: 256 * 1024,
      );
      if (result.exitCode != 0) return const <DiskUsageEntry>[];
      return SystemTelemetryParsers.parseDfKp(result.stdout);
    } on Object {
      return const <DiskUsageEntry>[];
    }
  }

  /// Samples `/proc/stat`, `/proc/meminfo`, `/proc/net/dev`, and the best
  /// CPU/SoC thermal file. Does not spawn processes.
  Future<SystemTelemetryState> sampleFast(
    SystemTelemetryState current, {
    DateTime? now,
  }) async {
    final timestamp = now ?? DateTime.now();

    final cpuRaw = _readFileOrNull(procStatPath);
    final memRaw = _readFileOrNull(procMeminfoPath);
    final netRaw = _readFileOrNull(procNetDevPath);
    final upIfaces = _readUpNetInterfaces();
    final thermal = await _readThermal();

    double? cpuUsage = current.cpuUsage;
    if (cpuRaw != null) {
      final sample = SystemTelemetryParsers.parseProcStat(cpuRaw);
      if (sample != null) {
        final prev = _prevCpu;
        _prevCpu = sample;
        if (prev != null) {
          final deltaUsage = CpuStatSample.usageBetween(prev, sample);
          if (deltaUsage != null) {
            cpuUsage = deltaUsage;
            _cpuHistory = SystemTelemetryParsers.appendHistory(
              _cpuHistory,
              deltaUsage,
              maxLength: maxHistory,
            );
          }
        }
      }
    }

    final memory = memRaw != null
        ? SystemTelemetryParsers.parseProcMeminfo(memRaw)
        : current.memory;

    var interfaces = current.networkInterfaces;
    var totalRxRate = current.totalRxBytesPerSec;
    var totalTxRate = current.totalTxBytesPerSec;
    if (netRaw != null) {
      final counters = SystemTelemetryParsers.parseProcNetDev(netRaw);
      final prevAt = _prevNetAt;
      final elapsed = prevAt == null
          ? Duration.zero
          : timestamp.difference(prevAt);
      interfaces = SystemTelemetryParsers.computeNetRates(
        previous: _prevNet,
        current: counters,
        elapsed: elapsed,
        rxHistory: _ifaceRxHistory,
        txHistory: _ifaceTxHistory,
        upInterfaces: upIfaces,
        maxHistory: maxHistory,
      );
      for (final iface in interfaces) {
        _ifaceRxHistory[iface.interfaceName] = iface.rxHistory;
        _ifaceTxHistory[iface.interfaceName] = iface.txHistory;
      }
      _prevNet = <String, NetDevCounters>{
        for (final entry in counters) entry.interfaceName: entry,
      };
      _prevNetAt = timestamp;

      totalRxRate = 0.0;
      totalTxRate = 0.0;
      for (final iface in interfaces) {
        totalRxRate += iface.rxBytesPerSec;
        totalTxRate += iface.txBytesPerSec;
      }
      if (prevAt != null) {
        _totalRxHistory = SystemTelemetryParsers.appendHistory(
          _totalRxHistory,
          totalRxRate,
          maxLength: maxHistory,
        );
        _totalTxHistory = SystemTelemetryParsers.appendHistory(
          _totalTxHistory,
          totalTxRate,
          maxLength: maxHistory,
        );
      }
    }

    return current.copyWith(
      cpuUsage: cpuUsage,
      cpuHistory: _cpuHistory,
      memory: memory,
      thermal: thermal,
      clearThermal: thermal == null,
      networkInterfaces: interfaces,
      totalRxBytesPerSec: totalRxRate,
      totalTxBytesPerSec: totalTxRate,
      totalRxHistory: _totalRxHistory,
      totalTxHistory: _totalTxHistory,
      lastUpdated: timestamp,
      loading: false,
    );
  }

  /// Reads mounted filesystems asynchronously using `df -kP` via `detached_run`.
  Future<SystemTelemetryState> sampleDisks(
    SystemTelemetryState current, {
    DateTime? now,
  }) async {
    final disks = await _diskReader();
    return current.copyWith(
      disks: disks,
      disksUpdatedAt: now ?? DateTime.now(),
    );
  }

  Set<String>? _readUpNetInterfaces() {
    try {
      final dir = Directory(netSysRoot);
      if (!dir.existsSync()) return null;
      final up = <String>{};
      for (final entry in dir.listSync(followLinks: false)) {
        final name = entry.path.split('/').last;
        if (name == 'lo' || name.isEmpty) continue;
        final oper = _readFileOrNull('${entry.path}/operstate')?.trim();
        final carrier = _readFileOrNull('${entry.path}/carrier')?.trim();
        if (oper == 'up' || (oper == 'unknown' && carrier == '1')) {
          up.add(name);
        }
      }
      return up;
    } on FileSystemException {
      return null;
    }
  }

  Future<ThermalReading?> _readThermal() async {
    if (!_thermalSearched) {
      _thermalSearched = true;
      _cachedThermalSensor = await _discoverBestThermalSensor();
    }
    final sensor = _cachedThermalSensor;
    if (sensor == null) return null;
    final raw = _readFileOrNull(sensor.file.path);
    if (raw == null) return null;
    final celsius = SystemTelemetryParsers.parseThermalCelsius(raw);
    if (celsius == null) return null;
    return ThermalReading(
      celsius: celsius,
      source: sensor.source,
      label: sensor.label,
    );
  }

  Future<({File file, String source, String label})?>
      _discoverBestThermalSensor() async {
    var bestScore = -1;
    ({File file, String source, String label})? best;

    for (final hwmonDir in await _sortedDirectories(hwmonRoot)) {
      final name = _readFileOrNull('${hwmonDir.path}/name')?.trim() ?? '';
      if (name.isEmpty) continue;
      for (final entry in await _sortedFiles(hwmonDir.path)) {
        final base = entry.path.split('/').last;
        if (!SystemTelemetryParsers.isTemperatureInputName(base)) continue;
        final labelPath = entry.path.replaceFirst(RegExp(r'_input$'), '_label');
        final label = _readFileOrNull(labelPath)?.trim() ?? '';
        final score = SystemTelemetryParsers.scoreHwmonSensor(
          name,
          label: label,
        );
        if (score > bestScore && _hasValidThermalValue(entry)) {
          bestScore = score;
          best = (
            file: entry,
            source: name,
            label: label.isNotEmpty ? label : base,
          );
        }
      }
    }

    for (final zoneDir in await _sortedDirectories(thermalRoot)) {
      final type = _readFileOrNull('${zoneDir.path}/type')?.trim() ?? '';
      if (type.isEmpty) continue;
      final score = SystemTelemetryParsers.scoreThermalZoneType(type);
      final tempFile = File('${zoneDir.path}/temp');
      if (score > bestScore && _hasValidThermalValue(tempFile)) {
        bestScore = score;
        best = (
          file: tempFile,
          source: zoneDir.path.split('/').last,
          label: type,
        );
      }
    }

    return best;
  }

  bool _hasValidThermalValue(File file) {
    final raw = _readFileOrNull(file.path);
    if (raw == null) return false;
    return SystemTelemetryParsers.parseThermalCelsius(raw) != null;
  }

  static Future<List<Directory>> _sortedDirectories(String rootPath) async {
    try {
      final root = Directory(rootPath);
      if (!await root.exists()) return const <Directory>[];
      final dirs = <Directory>[];
      await for (final entity in root.list(followLinks: false)) {
        if (entity is Directory ||
            FileSystemEntity.isDirectorySync(entity.path)) {
          dirs.add(Directory(entity.path));
        }
      }
      dirs.sort((a, b) => a.path.compareTo(b.path));
      return dirs;
    } on FileSystemException {
      return const <Directory>[];
    }
  }

  static Future<List<File>> _sortedFiles(String dirPath) async {
    try {
      final dir = Directory(dirPath);
      if (!await dir.exists()) return const <File>[];
      final files = <File>[];
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is File || FileSystemEntity.isFileSync(entity.path)) {
          files.add(File(entity.path));
        }
      }
      files.sort((a, b) => a.path.compareTo(b.path));
      return files;
    } on FileSystemException {
      return const <File>[];
    }
  }

  static String? _readFileOrNull(String path) {
    try {
      return File(path).readAsStringSync();
    } on FileSystemException {
      return null;
    }
  }
}
