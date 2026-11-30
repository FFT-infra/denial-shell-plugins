import 'dart:io';

import 'package:denial_topbar/src/system_telemetry_data.dart';

Future<void> main() async {
  _testProcNetDev();
  _testNetRatesAndHistory();
  _testProcMeminfo();
  _testProcStat();
  _testThermalScoringAndParsing();
  _testDfKpParsing();
  await _testCollectorWithTempSysfs();
  _testFormatting();
  stdout.writeln('All system telemetry tests passed.');
}

void _testProcNetDev() {
  const sample = '''
Inter-|   Receive                                                |  Transmit
 face |bytes    packets errs drop fifo frame compressed multicast|bytes    packets errs drop fifo colls carrier compressed
    lo: 1234567     120    0    0    0     0          0         0  1234567     120    0    0    0     0       0          0
  wlp1s0:987654321  50000  0    0    0     0          0         0 123456789  10000    0    0    0     0       0          0
docker0:       0       0    0    0    0     0          0         0        0       0    0    0    0     0       0          0
tailscale0:  4096      10    0    0    0     0          0         0     8192      20    0    0    0     0       0          0
''';

  final nonLo = SystemTelemetryParsers.parseProcNetDev(sample);
  _expect(nonLo.length == 3, 'excludes lo by default');
  _expect(nonLo[0].interfaceName == 'wlp1s0', 'parses iface name without space after colon');
  _expect(nonLo[0].rxBytes == 987654321, 'parses rxBytes');
  _expect(nonLo[0].txBytes == 123456789, 'parses txBytes');
  _expect(nonLo[1].interfaceName == 'docker0' && !nonLo[1].hasTraffic, 'zero-traffic iface detected');

  final withLo = SystemTelemetryParsers.parseProcNetDev(sample, includeLoopback: true);
  _expect(withLo.length == 4 && withLo.first.isLoopback, 'includes lo when requested');
}

void _testNetRatesAndHistory() {
  final prev = <String, NetDevCounters>{
    'wlp1s0': const NetDevCounters(
      interfaceName: 'wlp1s0',
      rxBytes: 1000,
      txBytes: 500,
    ),
    'docker0': const NetDevCounters(
      interfaceName: 'docker0',
      rxBytes: 0,
      txBytes: 0,
    ),
  };
  final curr = <NetDevCounters>[
    const NetDevCounters(
      interfaceName: 'wlp1s0',
      rxBytes: 5000,
      txBytes: 2500,
    ),
    const NetDevCounters(
      interfaceName: 'docker0',
      rxBytes: 0,
      txBytes: 0,
    ),
  ];

  final rates = SystemTelemetryParsers.computeNetRates(
    previous: prev,
    current: curr,
    elapsed: const Duration(seconds: 2),
    rxHistory: const <String, List<double>>{
      'wlp1s0': <double>[100, 200],
    },
    upInterfaces: const <String>{'wlp1s0'},
    maxHistory: 3,
  );
  _expect(rates.length == 1, 'filters out down/idle docker0');
  _expect(rates.first.interfaceName == 'wlp1s0', 'keeps active wlp1s0');
  _expect((rates.first.rxBytesPerSec - 2000.0).abs() < 0.01, 'computes RX B/s');
  _expect((rates.first.txBytesPerSec - 1000.0).abs() < 0.01, 'computes TX B/s');
  _expect(
    rates.first.rxHistory.length == 3 &&
        rates.first.rxHistory.last == rates.first.rxBytesPerSec,
    'appends and caps rolling history',
  );

  // Counter reset / negative delta clamps cleanly to 0 B/s.
  final resetRates = SystemTelemetryParsers.computeNetRates(
    previous: <String, NetDevCounters>{
      'wlp1s0': const NetDevCounters(
        interfaceName: 'wlp1s0',
        rxBytes: 9000,
        txBytes: 9000,
      ),
    },
    current: curr,
    elapsed: const Duration(seconds: 2),
    upInterfaces: const <String>{'wlp1s0'},
  );
  _expect(
    resetRates.first.rxBytesPerSec == 0.0 && resetRates.first.txBytesPerSec == 0.0,
    'counter reset yields 0 B/s instead of negative',
  );
}

void _testProcMeminfo() {
  const sample = '''
MemTotal:       16384000 kB
MemFree:         2000000 kB
MemAvailable:    8192000 kB
Buffers:          500000 kB
Cached:          4000000 kB
SwapTotal:       4096000 kB
SwapFree:        3072000 kB
''';
  final mem = SystemTelemetryParsers.parseProcMeminfo(sample);
  _expect(mem.ramTotalBytes == 16384000 * 1024, 'RAM total bytes');
  _expect(mem.ramAvailableBytes == 8192000 * 1024, 'RAM available bytes');
  _expect(mem.ramUsedBytes == 8192000 * 1024, 'RAM used bytes');
  _expect((mem.ramUsageRatio - 0.5).abs() < 0.0001, 'RAM ratio 0.5');
  _expect(mem.hasSwap, 'Swap present');
  _expect(mem.swapTotalBytes == 4096000 * 1024, 'Swap total bytes');
  _expect(mem.swapUsedBytes == 1024000 * 1024, 'Swap used bytes');
  _expect((mem.swapUsageRatio - 0.25).abs() < 0.0001, 'Swap ratio 0.25');

  // Fallback when MemAvailable is absent.
  const oldKernel = '''
MemTotal:       1000000 kB
MemFree:         200000 kB
Buffers:         100000 kB
Cached:          200000 kB
SwapTotal:            0 kB
SwapFree:             0 kB
''';
  final oldMem = SystemTelemetryParsers.parseProcMeminfo(oldKernel);
  _expect(oldMem.ramUsedBytes == 500000 * 1024, 'fallback RAM used');
  _expect(!oldMem.hasSwap && oldMem.swapUsageRatio == 0.0, 'zero swap safe');
}

void _testProcStat() {
  const stat1 = '''
cpu  100 10 40 800 50 0 0 0 0 0
cpu0 50 5 20 400 25 0 0 0 0 0
''';
  const stat2 = '''
cpu  140 10 60 830 60 0 0 0 0 0
cpu0 70 5 30 415 30 0 0 0 0 0
''';
  final s1 = SystemTelemetryParsers.parseProcStat(stat1);
  final s2 = SystemTelemetryParsers.parseProcStat(stat2);
  _expect(s1 != null && s2 != null, 'parses /proc/stat aggregate cpu');
  // s1: total = 1000, idle = 850, busy = 150
  // s2: total = 1100, idle = 890, busy = 210
  // delta: busy = 60, total = 100 -> 0.60
  final usage = CpuStatSample.usageBetween(s1!, s2!);
  _expect(usage != null && (usage - 0.60).abs() < 0.0001, 'CPU % delta matches 0.60');
  _expect(
    CpuStatSample.usageBetween(s2, s1) == null,
    'non-advancing counters return null',
  );
  _expect(
    SystemTelemetryParsers.parseProcStat('intr 1 2 3\n') == null,
    'missing cpu line returns null',
  );
}

void _testThermalScoringAndParsing() {
  _expect(
    (SystemTelemetryParsers.parseThermalCelsius('48250\n')! - 48.25).abs() < 0.001,
    'parses millidegrees',
  );
  _expect(
    (SystemTelemetryParsers.parseThermalCelsius('52.5')! - 52.5).abs() < 0.001,
    'parses plain degrees',
  );
  _expect(
    SystemTelemetryParsers.parseThermalCelsius('999000') == null,
    'rejects out-of-range temperature',
  );

  final pkgScore = SystemTelemetryParsers.scoreHwmonSensor(
    'coretemp',
    label: 'Package id 0',
  );
  final coreScore = SystemTelemetryParsers.scoreHwmonSensor(
    'coretemp',
    label: 'Core 0',
  );
  final qcomScore = SystemTelemetryParsers.scoreHwmonSensor('cpuss0');
  final battScore = SystemTelemetryParsers.scoreHwmonSensor('qcom_battmgr_bat');
  final wifiScore = SystemTelemetryParsers.scoreHwmonSensor('ath12k_hwmon');
  _expect(pkgScore > coreScore, 'Package id outranks Core 0');
  _expect(qcomScore > 80, 'Qualcomm cpuss* recognized as CPU sensor');
  _expect(battScore < 0 && wifiScore < 0, 'battery and wifi sensors ignored');

  _expect(
    SystemTelemetryParsers.scoreThermalZoneType('x86_pkg_temp') >
        SystemTelemetryParsers.scoreThermalZoneType('acpitz'),
    'x86_pkg_temp outranks acpitz',
  );
  _expect(
    SystemTelemetryParsers.scoreThermalZoneType('cpuss-0-usr') > 100,
    'Qualcomm cpuss zone recognized',
  );
  _expect(
    SystemTelemetryParsers.scoreThermalZoneType('gpuss-0-usr') < 0,
    'GPU thermal zone excluded from CPU thermal selection',
  );
}

void _testDfKpParsing() {
  const dfOutput = '''
Filesystem     1024-blocks      Used Available Capacity Mounted on
devtmpfs           8000000         0   8000000       0% /dev
tmpfs              8192000     12000   8180000       1% /tmp
/dev/nvme0n1p2   500000000 125000000 350000000      27% /
/dev/sda1        100000000  50000000  50000000      50% /mnt/My Drive
overlay          500000000 125000000 350000000      27% /var/lib/docker/overlay2
''';
  final disks = SystemTelemetryParsers.parseDfKp(dfOutput);
  _expect(disks.length == 2, 'filters pseudo filesystems');
  _expect(disks[0].mountPoint == '/', 'keeps root mount');
  _expect((disks[0].usedRatio - 0.25).abs() < 0.001, 'computes usedRatio');
  _expect(
    disks[1].mountPoint == '/mnt/My Drive',
    'preserves mount points containing spaces',
  );
  _expect(disks[1].usedPercent == 50, 'computes usedPercent');
}

Future<void> _testCollectorWithTempSysfs() async {
  final tmp = Directory.systemTemp.createTempSync('telemetry_test_');
  try {
    final procStat = File('${tmp.path}/stat');
    final procMem = File('${tmp.path}/meminfo');
    final procNet = File('${tmp.path}/net_dev');
    final netDir = Directory('${tmp.path}/net/wlp1s0')..createSync(recursive: true);
    File('${netDir.path}/operstate').writeAsStringSync('up\n');

    final hwmon0 = Directory('${tmp.path}/hwmon/hwmon0')..createSync(recursive: true);
    File('${hwmon0.path}/name').writeAsStringSync('ath12k_hwmon\n');
    File('${hwmon0.path}/temp1_input').writeAsStringSync('41000\n');

    final hwmon1 = Directory('${tmp.path}/hwmon/hwmon1')..createSync(recursive: true);
    File('${hwmon1.path}/name').writeAsStringSync('cpuss_0\n');
    File('${hwmon1.path}/temp1_input').writeAsStringSync('54300\n');

    procStat.writeAsStringSync('cpu  100 0 50 850 0 0 0 0 0 0\n');
    procMem.writeAsStringSync(
      'MemTotal: 1000000 kB\nMemAvailable: 400000 kB\nSwapTotal: 0 kB\nSwapFree: 0 kB\n',
    );
    procNet.writeAsStringSync(
      'wlp1s0: 1000 1 0 0 0 0 0 0 500 1 0 0 0 0 0 0\n',
    );

    final collector = SystemTelemetryCollector(
      procStatPath: procStat.path,
      procMeminfoPath: procMem.path,
      procNetDevPath: procNet.path,
      netSysRoot: '${tmp.path}/net',
      hwmonRoot: '${tmp.path}/hwmon',
      thermalRoot: '${tmp.path}/thermal',
      diskReader: () async => const <DiskUsageEntry>[
        DiskUsageEntry(
          filesystem: '/dev/nvme0n1p1',
          mountPoint: '/',
          totalBytes: 1024000,
          usedBytes: 512000,
          availableBytes: 512000,
          usedRatio: 0.5,
        ),
      ],
    );

    final t0 = DateTime(2026, 1, 1, 0, 0, 0);
    var state = await collector.sampleFast(const SystemTelemetryState(), now: t0);
    _expect(state.cpuUsage == null, 'first CPU sample has no prior delta');
    _expect((state.temperatureC! - 54.3).abs() < 0.01, 'picked cpuss_0 over wifi');
    _expect(state.networkInterfaces.length == 1, 'found wlp1s0');

    procStat.writeAsStringSync('cpu  150 0 50 900 0 0 0 0 0 0\n');
    procNet.writeAsStringSync(
      'wlp1s0: 3000 3 0 0 0 0 0 0 1500 2 0 0 0 0 0 0\n',
    );
    state = await collector.sampleFast(state, now: t0.add(const Duration(seconds: 2)));
    _expect((state.cpuUsage! - 0.5).abs() < 0.001, 'second CPU sample computes 50%');
    _expect((state.totalRxBytesPerSec - 1000.0).abs() < 0.01, 'total RX rate 1000 B/s');
    _expect((state.totalTxBytesPerSec - 500.0).abs() < 0.01, 'total TX rate 500 B/s');

    state = await collector.sampleDisks(state, now: t0);
    _expect(state.rootDisk?.mountPoint == '/', 'disk reader populates rootDisk');
  } finally {
    if (tmp.existsSync()) {
      tmp.deleteSync(recursive: true);
    }
  }
}

void _testFormatting() {
  _expect(SystemTelemetryParsers.formatRate(512) == '512 B/s', 'formats B/s');
  _expect(SystemTelemetryParsers.formatRate(2048) == '2.0 KB/s', 'formats KB/s');
  _expect(SystemTelemetryParsers.formatBytes(1024 * 1024) == '1.0 MB', 'formats MB');
}

void _expect(bool condition, String message) {
  if (!condition) {
    stderr.writeln('FAILED: $message');
    exit(1);
  }
}
