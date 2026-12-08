/// Pure-Dart removable USB/block storage probe (`lsblk -J`) and safe eject
/// (`udisksctl unmount` + `udisksctl power-off`) publisher for [ShellDataBus]
/// (`storage` topic) with Zero-Idle demand tracking.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'detached_run.dart';
import 'shell_data_bus.dart';

/// Looks up [binary] in `PATH` (plus standard sbin directories) without forking.
String? _findBinaryInPath(String binary) {
  if (binary.contains('/')) {
    return File(binary).existsSync() ? binary : null;
  }
  final rawPath = Platform.environment['PATH'] ?? '';
  final dirs = <String>[
    for (final entry in rawPath.split(':'))
      if (entry.trim().isNotEmpty) entry.trim(),
    '/usr/bin',
    '/bin',
    '/usr/sbin',
    '/sbin',
  ];
  final seen = <String>{};
  for (final dir in dirs) {
    if (!seen.add(dir)) continue;
    final candidate = '$dir/$binary';
    try {
      if (File(candidate).existsSync()) return candidate;
    } on FileSystemException {
      // Ignore unreadable PATH directory.
    }
  }
  return null;
}

/// Abstract handle for an event-driven block-device hotplug monitor.
abstract class StorageEventMonitorHandle {
  Future<bool> start();
  void dispose();
}

/// Factory creating a [StorageEventMonitorHandle] for [RemovableStorageService].
typedef StorageEventMonitorFactory =
    StorageEventMonitorHandle Function({
      required void Function() onEvent,
      required void Function(bool active) onAvailabilityChanged,
    });

/// Event-driven Linux block device monitor backed by `udevadm monitor`.
///
/// Uses `startTethered` so the watcher terminates automatically with `deniald`
/// and produces zero idle forks when no USB/block devices change.
class UdevBlockEventMonitor implements StorageEventMonitorHandle {
  UdevBlockEventMonitor({
    required this.onEvent,
    required this.onAvailabilityChanged,
    this.debounce = const Duration(milliseconds: 350),
  });

  final void Function() onEvent;
  final void Function(bool active) onAvailabilityChanged;
  final Duration debounce;

  Process? _proc;
  StreamSubscription<String>? _stdoutSub;
  Timer? _debounceTimer;
  bool _disposed = false;
  bool _active = false;

  @override
  Future<bool> start() async {
    if (_disposed || _proc != null) return _active;
    if (!Platform.isLinux) {
      _setActive(false);
      return false;
    }
    final udevadm = _findBinaryInPath('udevadm');
    if (udevadm == null) {
      _setActive(false);
      return false;
    }
    try {
      final proc = await startTethered(<String>[
        udevadm,
        'monitor',
        '--udev',
        '--subsystem-match=block',
      ]);
      if (_disposed) {
        stopTethered(proc);
        return false;
      }
      _proc = proc;
      _setActive(true);
      unawaited(proc.stderr.drain<void>().catchError((Object _) {}));
      _stdoutSub = proc.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            _onLine,
            onError: (_) => _handleExit(),
            onDone: _handleExit,
            cancelOnError: true,
          );
      return true;
    } on Object {
      _setActive(false);
      return false;
    }
  }

  void _onLine(String line) {
    if (_disposed) return;
    final trimmed = line.trim();
    if (!trimmed.startsWith('UDEV') || !trimmed.contains('(block)')) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounce, () {
      if (!_disposed) onEvent();
    });
  }

  void _handleExit() {
    _stdoutSub = null;
    _proc = null;
    _setActive(false);
  }

  void _setActive(bool next) {
    if (_active == next) return;
    _active = next;
    onAvailabilityChanged(next);
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    unawaited(_stdoutSub?.cancel());
    _stdoutSub = null;
    final proc = _proc;
    _proc = null;
    if (proc != null) stopTethered(proc);
    _active = false;
  }
}

/// Runner signature for pure-Dart unit testing of `lsblk` / `udisksctl`.
typedef StorageCommandRunner =
    Future<DetachedResult> Function(
      String program,
      List<String> arguments, {
      Duration? timeout,
    });

Future<DetachedResult> _defaultStorageRunner(
  String program,
  List<String> arguments, {
  Duration? timeout,
}) => runDetached(program, arguments, timeout: timeout);

/// One removable/hotplug mountable volume discovered from `lsblk`.
class RemovableDriveVolume {
  const RemovableDriveVolume({
    required this.name,
    required this.devicePath,
    required this.parentDevicePath,
    this.label = '',
    this.fsType = '',
    this.sizeBytes = 0,
    this.mountPoints = const <String>[],
    this.transport = '',
    this.removable = false,
    this.hotplug = false,
    this.model = '',
    this.vendor = '',
  });

  final String name, devicePath, parentDevicePath, label, fsType, transport, model, vendor;
  final int sizeBytes;
  final List<String> mountPoints;
  final bool removable, hotplug;

  bool get isMounted => mountPoints.isNotEmpty;
  String get sizeLabel => formatDriveBytes(sizeBytes);
  String get displayName => label.trim().isNotEmpty
      ? label.trim()
      : (model.trim().isNotEmpty ? model.trim() : name);

  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'devicePath': devicePath,
    'parentDevicePath': parentDevicePath,
    'displayName': displayName,
    'label': label,
    'fsType': fsType,
    'sizeBytes': sizeBytes,
    'sizeLabel': sizeLabel,
    'mountPoints': mountPoints,
    'mounted': isMounted,
    'transport': transport,
    'removable': removable,
    'hotplug': hotplug,
    'model': model,
    'vendor': vendor,
  };
}

String formatDriveBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = <String>['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var idx = 0;
  while (value >= 1000 && idx < units.length - 1) {
    value /= 1000;
    idx++;
  }
  return idx == 0 ? '$bytes B' : '${value.toStringAsFixed(value >= 100 ? 0 : 1)} ${units[idx]}';
}

bool _truthyFlag(Object? raw) {
  if (raw is bool) return raw;
  if (raw is num) return raw != 0;
  if (raw is String) {
    final c = raw.trim().toLowerCase();
    return c == '1' || c == 'true' || c == 'yes';
  }
  return false;
}

int _parseSizeBytes(Object? raw) => raw is int
    ? raw
    : (raw is num ? raw.toInt() : (raw is String ? int.tryParse(raw.trim()) ?? 0 : 0));

List<String> _parseMountPoints(Map<Object?, Object?> node) {
  final out = <String>[];
  final multi = node['mountpoints'];
  if (multi is List) {
    for (final m in multi) {
      final s = m?.toString().trim() ?? '';
      if (s.isNotEmpty && !out.contains(s)) out.add(s);
    }
  }
  final single = node['mountpoint']?.toString().trim() ?? '';
  if (single.isNotEmpty && !out.contains(single)) out.add(single);
  return List<String>.unmodifiable(out);
}

String _inferParentDevicePath(String devicePath, String pkname, String inherited) {
  final pk = pkname.trim();
  if (pk.isNotEmpty) return pk.startsWith('/dev/') ? pk : '/dev/$pk';
  return inherited.isNotEmpty ? inherited : devicePath;
}

/// Parses `lsblk -J -b ...` JSON output into removable/USB drive volumes.
List<RemovableDriveVolume> parseLsblkRemovableDrives(String jsonStdout) {
  if (jsonStdout.trim().isEmpty) return const <RemovableDriveVolume>[];
  Object? decoded;
  try {
    decoded = jsonDecode(jsonStdout);
  } on Object {
    return const <RemovableDriveVolume>[];
  }
  if (decoded is! Map || decoded['blockdevices'] is! List) {
    return const <RemovableDriveVolume>[];
  }
  final out = <RemovableDriveVolume>[];
  final seen = <String>{};

  void walk(
    Map<Object?, Object?> node, {
    required bool pRm,
    required bool pHotplug,
    required String pTran,
    required String pDev,
    required String pModel,
    required String pVendor,
  }) {
    final name = node['name']?.toString().trim() ?? '';
    if (name.isEmpty) return;
    final rawPath = node['path']?.toString().trim() ?? '';
    final devPath = rawPath.isNotEmpty ? rawPath : '/dev/$name';
    final type = node['type']?.toString().trim().toLowerCase() ?? '';
    final tran = (node['tran']?.toString().trim().toLowerCase() ?? '').ifEmpty(pTran);
    final rm = _truthyFlag(node['rm']) || pRm;
    final hotplug = _truthyFlag(node['hotplug']) || pHotplug;
    final model = (node['model']?.toString().trim() ?? '').ifEmpty(pModel);
    final vendor = (node['vendor']?.toString().trim() ?? '').ifEmpty(pVendor);
    final fsType = node['fstype']?.toString().trim() ?? '';
    final mountPoints = _parseMountPoints(node);
    final children = node['children'];
    final hasChildren = children is List && children.isNotEmpty;
    final isSys = mountPoints.any((m) => m == '/' || m == '/boot' || m == '/boot/efi' || m == '/home');
    final skip = type == 'loop' || type == 'zram' || type == 'rom';

    if ((rm || hotplug || tran == 'usb') && !skip && !isSys) {
      if ((fsType.isNotEmpty || mountPoints.isNotEmpty || type == 'part') &&
          (!hasChildren || type == 'part') &&
          seen.add(devPath)) {
        out.add(
          RemovableDriveVolume(
            name: name,
            devicePath: devPath,
            parentDevicePath: _inferParentDevicePath(devPath, node['pkname']?.toString() ?? '', pDev),
            label: node['label']?.toString().trim() ?? '',
            fsType: fsType,
            sizeBytes: _parseSizeBytes(node['size']),
            mountPoints: mountPoints,
            transport: tran,
            removable: rm,
            hotplug: hotplug,
            model: model,
            vendor: vendor,
          ),
        );
      }
    }
    if (children is List) {
      for (final child in children) {
        if (child is Map) {
          walk(child, pRm: rm, pHotplug: hotplug, pTran: tran, pDev: devPath, pModel: model, pVendor: vendor);
        }
      }
    }
  }

  for (final item in decoded['blockdevices'] as List) {
    if (item is Map) {
      walk(item, pRm: false, pHotplug: false, pTran: '', pDev: '', pModel: '', pVendor: '');
    }
  }
  return List<RemovableDriveVolume>.unmodifiable(out);
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}

/// Zero-Idle removable USB storage monitor and `udisksctl` safe-eject service
/// publishing the `storage` topic onto [ShellDataBus].
///
/// Prefers an event-driven `udevadm monitor --udev --subsystem-match=block`
/// watcher (zero idle forks) and falls back to throttled periodic `lsblk`
/// polling only when udev monitoring is unavailable.
class RemovableStorageService {
  RemovableStorageService({
    ShellDataBus? bus,
    StorageCommandRunner? runner,
    DateTime Function()? clock,
    StorageEventMonitorFactory? monitorFactory,
    this.refreshInterval = const Duration(seconds: 30),
  }) : _bus = bus ?? shellDataBus,
       _runner = runner ?? _defaultStorageRunner,
       _clock = clock ?? DateTime.now,
       _monitorFactory =
           monitorFactory ??
           (runner == null
               ? ({required onEvent, required onAvailabilityChanged}) =>
                     UdevBlockEventMonitor(
                       onEvent: onEvent,
                       onAvailabilityChanged: onAvailabilityChanged,
                     )
               : null);

  final ShellDataBus _bus;
  final StorageCommandRunner _runner;
  final DateTime Function() _clock;
  final StorageEventMonitorFactory? _monitorFactory;
  final Duration refreshInterval;

  Timer? _timer;
  StorageEventMonitorHandle? _monitor;
  bool _monitorActive = false;
  bool _attached = false, _disposed = false;
  Future<List<RemovableDriveVolume>>? _inFlight;
  DateTime? _lastRefreshed;
  String? _lastPublishedFingerprint;
  List<RemovableDriveVolume> _drives = const <RemovableDriveVolume>[];

  List<RemovableDriveVolume> get drives => _drives;
  bool get isPolling => _timer != null || _monitorActive;
  bool get isEventDriven => _monitorActive;

  void attachToBus() {
    if (_attached || _disposed) return;
    _attached = true;
    _bus.addTopicDemandListener(_onDemandChanged);
    syncBusDemand();
  }

  void detachFromBus() {
    if (_attached) {
      _bus.removeTopicDemandListener(_onDemandChanged);
      _attached = false;
    }
    _stopAllWatchers();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    detachFromBus();
  }

  void _onDemandChanged(String topic, int _) {
    if (!_disposed && (topic == 'storage' || topic == '*')) {
      syncBusDemand();
    }
  }

  bool get _demanded =>
      _bus.hasSubscribers('storage') || _bus.hasSubscribers('*');

  void syncBusDemand() {
    if (_disposed) return;
    if (!_demanded) {
      _stopAllWatchers();
      return;
    }
    final stale =
        _lastRefreshed == null ||
        _clock().difference(_lastRefreshed!) >= refreshInterval;
    if (stale && _inFlight == null) {
      unawaited(refresh());
    }
    if (_monitor == null && _monitorFactory != null) {
      late final StorageEventMonitorHandle monitor;
      monitor = _monitorFactory(
        onEvent: () {
          if (!_disposed && _demanded) {
            unawaited(refresh(force: true));
          }
        },
        onAvailabilityChanged: (active) {
          if (_disposed || !identical(_monitor, monitor)) return;
          _monitorActive = active;
          _syncFallbackTimer();
        },
      );
      _monitor = monitor;
      unawaited(
        monitor.start().then((ok) {
          if (_disposed || !identical(_monitor, monitor)) return;
          _monitorActive = ok;
          _syncFallbackTimer();
        }),
      );
      return;
    }
    _syncFallbackTimer();
  }

  void _syncFallbackTimer() {
    if (_disposed || !_demanded || _monitorActive) {
      _stopTimer();
      return;
    }
    _timer ??= Timer.periodic(refreshInterval, (_) {
      if (!_disposed && _demanded && !_monitorActive) {
        unawaited(refresh(force: true));
      } else {
        _stopTimer();
      }
    });
  }

  void _stopAllWatchers() {
    _stopTimer();
    _monitor?.dispose();
    _monitor = null;
    _monitorActive = false;
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  /// Probes `lsblk` for removable/USB volumes and publishes `storage` to bus
  /// only when the detected volume list or availability actually changes.
  Future<List<RemovableDriveVolume>> refresh({bool force = false}) {
    if (_disposed) {
      return Future<List<RemovableDriveVolume>>.value(
        const <RemovableDriveVolume>[],
      );
    }
    final pending = _inFlight;
    if (pending != null && !force) return pending;
    final run = _probeAndPublish();
    _inFlight = run;
    run.whenComplete(() {
      if (identical(_inFlight, run)) _inFlight = null;
    });
    return run;
  }

  static String _fingerprint(
    bool available,
    List<RemovableDriveVolume> drives,
  ) {
    final buf = StringBuffer(available ? '1' : '0');
    for (final d in drives) {
      buf
        ..write('|')
        ..write(d.devicePath)
        ..write(';')
        ..write(d.parentDevicePath)
        ..write(';')
        ..write(d.label)
        ..write(';')
        ..write(d.fsType)
        ..write(';')
        ..write(d.sizeBytes)
        ..write(';')
        ..write(d.mountPoints.join(','));
    }
    return buf.toString();
  }

  Future<List<RemovableDriveVolume>> _probeAndPublish() async {
    final res = await _runner(
      'lsblk',
      const <String>[
        '-J',
        '-b',
        '-o',
        'NAME,PATH,PKNAME,LABEL,FSTYPE,SIZE,MOUNTPOINTS,RM,HOTPLUG,TRAN,TYPE,MODEL,VENDOR',
      ],
      timeout: const Duration(seconds: 4),
    );
    final available = res.exitCode != 127;
    final parsed = res.exitCode == 0
        ? parseLsblkRemovableDrives(res.stdout)
        : const <RemovableDriveVolume>[];
    _drives = parsed;
    _lastRefreshed = _clock();
    final fp = _fingerprint(available, parsed);
    if (!_disposed && fp != _lastPublishedFingerprint) {
      _lastPublishedFingerprint = fp;
      _bus.publish('storage', <String, Object?>{
        'available': available,
        'count': parsed.length,
        'mountedCount': parsed.where((d) => d.isMounted).length,
        'drives': <Map<String, Object?>>[for (final d in parsed) d.toJson()],
        'updatedAtMs': _lastRefreshed!.millisecondsSinceEpoch,
      });
    }
    return parsed;
  }

  static final RegExp _safeDevPathRe = RegExp(r'^/dev/[A-Za-z0-9._/-]+$');

  /// Safely unmounts [drive] (when mounted) and powers off its parent device
  /// via `udisksctl` strictly through [runDetached].
  Future<({bool ok, String message})> safeEject(
    RemovableDriveVolume drive,
  ) async {
    if (!_safeDevPathRe.hasMatch(drive.devicePath) ||
        drive.devicePath.contains('..')) {
      return (ok: false, message: 'Invalid device path: ${drive.devicePath}');
    }
    if (drive.isMounted) {
      final unmountRes = await _runner(
        'udisksctl',
        <String>['unmount', '-b', drive.devicePath],
        timeout: const Duration(seconds: 10),
      );
      if (unmountRes.exitCode != 0) {
        final detail = unmountRes.stdout.trim();
        return (
          ok: false,
          message: detail.isNotEmpty
              ? detail
              : 'udisksctl unmount failed (exit ${unmountRes.exitCode})',
        );
      }
    }

    final powerOffTarget =
        _safeDevPathRe.hasMatch(drive.parentDevicePath) &&
            !drive.parentDevicePath.contains('..')
        ? drive.parentDevicePath
        : drive.devicePath;
    final powerRes = await _runner(
      'udisksctl',
      <String>['power-off', '-b', powerOffTarget],
      timeout: const Duration(seconds: 10),
    );
    if (powerRes.exitCode != 0) {
      final detail = powerRes.stdout.trim();
      return (
        ok: false,
        message: detail.isNotEmpty
            ? detail
            : 'udisksctl power-off failed (exit ${powerRes.exitCode})',
      );
    }

    unawaited(refresh(force: true));
    return (ok: true, message: 'Ejected ${drive.displayName}');
  }
}

/// Process-wide removable USB storage service.
final RemovableStorageService shellRemovableStorage = RemovableStorageService();
