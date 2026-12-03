import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'system_telemetry_data.dart';

export 'system_telemetry_data.dart';

/// Polls Linux system telemetry (`/proc/stat`, `/proc/meminfo`, `/proc/net/dev`,
/// `/sys/class/hwmon` + `/sys/class/thermal`, and cached `df -kP` via
/// `detached_run.dart`) only while watched or explicitly refreshed.
final systemTelemetryProvider =
    NotifierProvider<SystemTelemetryController, SystemTelemetryState>(
      SystemTelemetryController.new,
      isAutoDispose: true,
    );

class SystemTelemetryController extends Notifier<SystemTelemetryState> {
  static const Duration defaultPollInterval = Duration(seconds: 2);
  static const Duration diskCacheInterval = Duration(seconds: 30);

  late SystemTelemetryCollector _collector;
  Duration _pollInterval = defaultPollInterval;
  Timer? _timer;
  bool _listened = true;
  bool _samplingFast = false;
  bool _samplingDisks = false;
  int _generation = 0;

  @override
  SystemTelemetryState build() {
    _collector = SystemTelemetryCollector();
    _listened = true;
    _samplingFast = false;
    _samplingDisks = false;
    final generation = ++_generation;

    ref.onCancel(() {
      _listened = false;
      _stopTimer();
    });

    ref.onResume(() {
      _listened = true;
      _startTimer(generation);
      unawaited(refresh());
    });

    ref.onDispose(() {
      _generation++;
      _stopTimer();
    });

    scheduleMicrotask(() {
      if (!ref.mounted || generation != _generation) return;
      _startTimer(generation);
      unawaited(refresh(includeDisks: true));
    });

    return const SystemTelemetryState();
  }

  /// Updates the fast procfs/sysfs polling interval (clamped to 500ms..60s).
  void setPollInterval(Duration interval) {
    final clampedMs = interval.inMilliseconds.clamp(500, 60000);
    final next = Duration(milliseconds: clampedMs);
    if (next == _pollInterval) return;
    _pollInterval = next;
    if (_timer != null && _listened) {
      _stopTimer();
      _startTimer(_generation);
    }
  }

  /// Refreshes CPU, memory, network, and thermal telemetry immediately.
  /// Mounted filesystems (`df -kP`) are refreshed only when stale or when
  /// [includeDisks] is true.
  Future<void> refresh({bool includeDisks = false}) async {
    final generation = _generation;
    await _sampleFast(generation);
    if (!ref.mounted || generation != _generation) return;
    final disksAge = state.disksUpdatedAt == null
        ? null
        : DateTime.now().difference(state.disksUpdatedAt!);
    if (includeDisks || disksAge == null || disksAge >= diskCacheInterval) {
      await _sampleDisks(generation);
    }
  }

  /// Forces an async `df -kP` disk usage refresh.
  Future<void> refreshDisks() => _sampleDisks(_generation);

  void _startTimer(int generation) {
    if (_timer != null || !_listened || !ref.mounted) return;
    _timer = Timer.periodic(_pollInterval, (_) {
      if (!ref.mounted || generation != _generation || !_listened) {
        _stopTimer();
        return;
      }
      unawaited(refresh());
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _sampleFast(int generation) async {
    if (_samplingFast || !ref.mounted || generation != _generation) return;
    _samplingFast = true;
    try {
      final next = await _collector.sampleFast(state);
      if (ref.mounted && generation == _generation) {
        state = next;
      }
    } finally {
      if (generation == _generation) {
        _samplingFast = false;
      }
    }
  }

  Future<void> _sampleDisks(int generation) async {
    if (_samplingDisks || !ref.mounted || generation != _generation) return;
    _samplingDisks = true;
    try {
      final next = await _collector.sampleDisks(state);
      if (ref.mounted && generation == _generation) {
        state = next;
      }
    } finally {
      if (generation == _generation) {
        _samplingDisks = false;
      }
    }
  }
}
