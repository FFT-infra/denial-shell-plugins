import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:denial_shell_kit/detached_run.dart';

/// Broad hardware form factor used to select the built-in device artwork in
/// About This System when no custom image is configured.
enum AboutDeviceChassis { tablet, laptop, mini, desktop }

/// System specification fields shown in About This System, populated verbatim
/// from `fastfetch --format json` when available or native `/proc` & `/sys`
/// inspection otherwise.
class AboutSystemData {
  const AboutSystemData({
    required this.model,
    required this.subtitle,
    required this.chassis,
    required this.chip,
    required this.gpu,
    required this.memory,
    required this.disk,
    required this.display,
    required this.os,
    required this.kernel,
    required this.host,
    required this.uptime,
    required this.shell,
  });

  final String model;
  final String subtitle;
  final AboutDeviceChassis chassis;
  final String chip;
  final String gpu;
  final String memory;
  final String disk;
  final String display;
  final String os;
  final String kernel;
  final String host;
  final String uptime;
  final String shell;

  String valueForField(String key) => switch (key) {
    'chip' => chip,
    'gpu' => gpu,
    'memory' => memory,
    'disk' => disk,
    'display' => display,
    'os' => os,
    'kernel' => kernel,
    'host' => host,
    'uptime' => uptime,
    'shell' => shell,
    _ => '',
  };
}

String _readSysFile(String path) {
  try {
    final bytes = File(path).readAsBytesSync();
    return utf8.decode(bytes, allowMalformed: true).replaceAll('\u0000', ' ').trim();
  } on FileSystemException {
    return '';
  }
}

List<String> _readNullSeparated(String path) {
  try {
    final raw = utf8.decode(File(path).readAsBytesSync(), allowMalformed: true);
    return <String>[
      for (final part in raw.split('\u0000'))
        if (part.trim().isNotEmpty) part.trim(),
    ];
  } on FileSystemException {
    return const <String>[];
  }
}

String _kvField(String text, String key) {
  for (final line in text.split('\n')) {
    if (!line.startsWith(key)) continue;
    final rest = line.substring(key.length).trim();
    if (!rest.startsWith(':') && !rest.startsWith('=')) continue;
    return rest.substring(1).trim().replaceAll('"', '');
  }
  return '';
}

/// Detects broad hardware form factor using DMI chassis codes, devicetree model
/// names, and battery presence.
AboutDeviceChassis detectDeviceChassis({
  String model = '',
  String dmiChassisType = '',
  bool hasBattery = false,
}) {
  final lower = model.toLowerCase();
  if (lower.contains('pad') || lower.contains('tablet')) {
    return AboutDeviceChassis.tablet;
  }
  if (lower.contains('book') || lower.contains('laptop')) {
    return AboutDeviceChassis.laptop;
  }
  if (lower.contains('mini') || lower.contains('nuc')) {
    return AboutDeviceChassis.mini;
  }
  final code = int.tryParse(dmiChassisType.trim());
  switch (code) {
    case 30 || 31 || 32:
      return AboutDeviceChassis.tablet;
    case 8 || 9 || 10 || 11 || 14:
      return AboutDeviceChassis.laptop;
    case 35 || 36:
      return AboutDeviceChassis.mini;
    case 3 || 4 || 5 || 6 || 7 || 13 || 15 || 16:
      return AboutDeviceChassis.desktop;
  }
  return hasBattery ? AboutDeviceChassis.laptop : AboutDeviceChassis.mini;
}

bool _hasSysfsBattery() {
  try {
    final dir = Directory('/sys/class/power_supply');
    if (!dir.existsSync()) return false;
    for (final entry in dir.listSync()) {
      final name = entry.path.split('/').last;
      if (name.startsWith('BAT')) return true;
      final type = _readSysFile('${entry.path}/type');
      if (type == 'Battery') return true;
    }
  } on FileSystemException {
    return false;
  }
  return false;
}

String _formatBytesGb(num bytes) {
  if (bytes <= 0) return '';
  final gb = bytes / (1024 * 1024 * 1024);
  if (gb >= 100) return '${gb.round()} GB';
  final s = gb.toStringAsFixed(1);
  return '${s.endsWith('.0') ? s.substring(0, s.length - 2) : s} GB';
}

String _formatUptimeMs(num ms) {
  if (ms <= 0) return '';
  final minsTotal = (ms / 60000).floor();
  final days = minsTotal ~/ (24 * 60);
  final hours = (minsTotal % (24 * 60)) ~/ 60;
  final mins = minsTotal % 60;
  final parts = <String>[
    if (days > 0) '${days}d',
    if (hours > 0) '${hours}h',
    '${mins}m',
  ];
  return parts.join(' ');
}

/// Parses `fastfetch --structure OS:Host:Kernel:CPU:GPU:Memory:Disk:Display:Uptime:Shell --format json`
/// verbatim (keeping strings such as `(Container Image)` intact) and fills any
/// missing fields from [fallback].
AboutSystemData? parseFastfetchJson(
  String jsonText, {
  AboutSystemData? fallback,
}) {
  final Object? decoded;
  try {
    decoded = jsonDecode(jsonText);
  } on FormatException {
    return null;
  }
  if (decoded is! List) return null;

  final base = fallback ?? readNativeAboutSystemData();
  var model = base.model;
  var os = base.os;
  var kernel = base.kernel;
  var chip = base.chip;
  var gpu = base.gpu;
  var memory = base.memory;
  var disk = base.disk;
  var display = base.display;
  var uptime = base.uptime;
  var shell = base.shell;

  for (final item in decoded) {
    if (item is! Map) continue;
    final type = item['type'];
    final result = item['result'];
    if (type is! String || result == null) continue;

    switch (type) {
      case 'OS':
        if (result is Map) {
          final pretty = (result['prettyName'] ?? '').toString().trim();
          final name = (result['name'] ?? '').toString().trim();
          final ver = (result['version'] ?? '').toString().trim();
          if (pretty.isNotEmpty) {
            os = pretty;
          } else if (name.isNotEmpty) {
            os = ver.isNotEmpty ? '$name $ver' : name;
          }
        }
      case 'Host':
        if (result is Map) {
          final name = (result['name'] ?? '').toString().trim();
          final ver = (result['version'] ?? '').toString().trim();
          if (name.isNotEmpty && name.toLowerCase() != 'to be filled by o.e.m.') {
            model = ver.isNotEmpty && ver != name ? '$name $ver' : name;
          }
        }
      case 'Kernel':
        if (result is Map) {
          final rel = (result['release'] ?? '').toString().trim();
          final arch = (result['architecture'] ?? '').toString().trim();
          if (rel.isNotEmpty) {
            kernel = arch.isNotEmpty ? '$rel ($arch)' : rel;
          }
        }
      case 'CPU':
        if (result is Map) {
          final cpu = (result['cpu'] ?? '').toString().trim();
          final vendor = (result['vendor'] ?? '').toString().trim();
          final cores = result['cores'];
          final logical = cores is Map ? (cores['logical'] as num?)?.toInt() ?? 0 : 0;
          final freq = result['frequency'];
          final maxMhz = freq is Map ? (freq['max'] as num?)?.toDouble() ?? 0 : 0.0;
          final namePart = cpu.isEmpty
              ? vendor
              : (vendor.isNotEmpty &&
                        !cpu.toLowerCase().contains(vendor.toLowerCase())
                    ? '$vendor $cpu'
                    : cpu);
          if (namePart.isNotEmpty) {
            final extras = <String>[
              if (logical > 0) '$logical cores',
              if (maxMhz > 0) '${(maxMhz / 1000).toStringAsFixed(2)} GHz',
            ];
            chip = extras.isEmpty ? namePart : '$namePart (${extras.join(' @ ')})';
          }
        }
      case 'GPU':
        if (result is List && result.isNotEmpty) {
          Map? chosen;
          for (final g in result) {
            if (g is Map) {
              chosen ??= g;
              if (g['type'] == 'Discrete') {
                chosen = g;
                break;
              }
            }
          }
          if (chosen != null) {
            final name = (chosen['name'] ?? '').toString().trim();
            final driver = (chosen['driver'] ?? '').toString().trim();
            if (name.isNotEmpty) {
              gpu = driver.isNotEmpty ? '$name ($driver)' : name;
            }
          }
        }
      case 'Memory':
        if (result is Map) {
          final total = (result['total'] as num?) ?? 0;
          final used = (result['used'] as num?) ?? 0;
          if (total > 0) {
            final totalStr = _formatBytesGb(total);
            memory = used > 0
                ? '${_formatBytesGb(used)} / $totalStr'
                : totalStr;
          }
        }
      case 'Disk':
        if (result is List && result.isNotEmpty) {
          Map? rootDisk;
          for (final d in result) {
            if (d is Map && d['mountpoint'] == '/') {
              rootDisk = d;
              break;
            }
          }
          rootDisk ??= result.firstWhere((d) => d is Map, orElse: () => null) as Map?;
          if (rootDisk != null) {
            final fs = (rootDisk['filesystem'] ?? '').toString().trim();
            final bytes = rootDisk['bytes'];
            if (bytes is Map) {
              final total = (bytes['total'] as num?) ?? 0;
              final used = (bytes['used'] as num?) ?? 0;
              if (total > 0) {
                final sizeStr = used > 0
                    ? '${_formatBytesGb(used)} / ${_formatBytesGb(total)}'
                    : _formatBytesGb(total);
                disk = fs.isNotEmpty ? '$sizeStr ($fs)' : sizeStr;
              }
            }
          }
        }
      case 'Display':
        if (result is List && result.isNotEmpty) {
          final displays = <String>[];
          for (final d in result) {
            if (d is! Map) continue;
            final out = d['output'];
            if (out is! Map) continue;
            final w = (out['width'] as num?)?.round() ?? 0;
            final h = (out['height'] as num?)?.round() ?? 0;
            final hz = (out['refreshRate'] as num?)?.round() ?? 0;
            if (w > 0 && h > 0) {
              displays.add(hz > 0 ? '$w×$h @ ${hz}Hz' : '$w×$h');
            }
          }
          if (displays.isNotEmpty) display = displays.join(', ');
        }
      case 'Uptime':
        if (result is Map) {
          final ms = (result['uptime'] as num?) ?? 0;
          final formatted = _formatUptimeMs(ms);
          if (formatted.isNotEmpty) uptime = formatted;
        }
      case 'Shell':
        if (result is Map) {
          final exe = (result['processName'] ?? '').toString().trim();
          final ver = (result['version'] ?? '').toString().trim();
          if (exe.isNotEmpty) {
            shell = ver.isNotEmpty ? '$exe $ver' : exe;
          }
        }
    }
  }

  final chassis = detectDeviceChassis(
    model: model,
    dmiChassisType: _readSysFile('/sys/devices/virtual/dmi/id/chassis_type'),
    hasBattery: _hasSysfsBattery(),
  );
  final host = base.host;
  final subtitle = host.isNotEmpty && host != model ? host : kernel.split(' ').first;
  return AboutSystemData(
    model: model.isEmpty ? host : model,
    subtitle: subtitle,
    chassis: chassis,
    chip: chip,
    gpu: gpu,
    memory: memory,
    disk: disk,
    display: display,
    os: os,
    kernel: kernel,
    host: host,
    uptime: uptime,
    shell: shell,
  );
}

/// Reads local Linux `/proc`, `/sys`, and `/etc/os-release` synchronously as a
/// zero-dependency fallback when `fastfetch` is absent.
AboutSystemData readNativeAboutSystemData() {
  var model = _readSysFile('/sys/firmware/devicetree/base/model');
  if (model.isEmpty) {
    model = _readSysFile('/sys/devices/virtual/dmi/id/product_name');
  }
  final cpuinfo = _readSysFile('/proc/cpuinfo');
  final cores = RegExp(
    r'^processor\s*:',
    multiLine: true,
  ).allMatches(cpuinfo).length;
  var chip = _kvField(cpuinfo, 'model name');
  if (chip.isEmpty) chip = _kvField(cpuinfo, 'Hardware');
  if (chip.isEmpty) {
    final family = _readSysFile('/sys/devices/soc0/family');
    final compat = _readNullSeparated('/sys/firmware/devicetree/base/compatible');
    final soc = compat.isEmpty ? '' : compat.last.split(',').last.toUpperCase();
    chip = <String>[family, soc].where((part) => part.isNotEmpty).join(' ');
  }
  if (chip.isEmpty) chip = _readSysFile('/proc/sys/kernel/arch');
  if (cores > 0 && chip.isNotEmpty) chip = '$chip ($cores cores)';

  final kilobytes =
      int.tryParse(
        _kvField(_readSysFile('/proc/meminfo'), 'MemTotal').split(' ').first,
      ) ??
      0;
  final memory = kilobytes > 0 ? _formatBytesGb(kilobytes * 1024) : '';

  final os = _kvField(_readSysFile('/etc/os-release'), 'PRETTY_NAME');
  final kernel = _readSysFile('/proc/sys/kernel/osrelease');
  final host = _readSysFile('/proc/sys/kernel/hostname');
  final uptimeSec =
      double.tryParse(_readSysFile('/proc/uptime').split(' ').first) ?? 0;
  final shellEnv = Platform.environment['SHELL'] ?? '';
  final shell = shellEnv.isEmpty ? '' : shellEnv.split('/').last;

  final chassis = detectDeviceChassis(
    model: model,
    dmiChassisType: _readSysFile('/sys/devices/virtual/dmi/id/chassis_type'),
    hasBattery: _hasSysfsBattery(),
  );
  return AboutSystemData(
    model: model.isEmpty ? host : model,
    subtitle: host.isNotEmpty && host != model ? host : kernel,
    chassis: chassis,
    chip: chip,
    gpu: '',
    memory: memory,
    disk: '',
    display: '',
    os: os,
    kernel: kernel,
    host: host,
    uptime: _formatUptimeMs(uptimeSec * 1000),
    shell: shell,
  );
}

AboutSystemData? _cachedAboutData;
DateTime _cachedAboutAt = DateTime.fromMillisecondsSinceEpoch(0);
Future<AboutSystemData>? _inFlightAbout;

/// Loads [AboutSystemData] via `fastfetch --format json` (falling back to
/// native `/proc`/`/sys` data), caching for 15 seconds to keep repeated
/// opens instantaneous.
Future<AboutSystemData> loadAboutSystemData({bool forceRefresh = false}) {
  final now = DateTime.now();
  final cached = _cachedAboutData;
  if (!forceRefresh &&
      cached != null &&
      now.difference(_cachedAboutAt) < const Duration(seconds: 15)) {
    return Future<AboutSystemData>.value(cached);
  }
  return _inFlightAbout ??= _fetchAboutSystemData();
}

Future<AboutSystemData> _fetchAboutSystemData() async {
  try {
    final fallback = readNativeAboutSystemData();
    final res = await runDetached(
      'fastfetch',
      const <String>[
        '--structure',
        'OS:Host:Kernel:CPU:GPU:Memory:Disk:Display:Uptime:Shell',
        '--format',
        'json',
      ],
      timeout: const Duration(seconds: 2),
    );
    final data = (res.exitCode == 0 && res.stdout.trim().isNotEmpty)
        ? (parseFastfetchJson(res.stdout, fallback: fallback) ?? fallback)
        : fallback;
    _cachedAboutData = data;
    _cachedAboutAt = DateTime.now();
    return data;
  } finally {
    _inFlightAbout = null;
  }
}
