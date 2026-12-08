/// Pure-Dart Night Light configuration, schedule persistence (`kitStore`),
/// concurrency guard (`_busy`), and atomic failure-rollback controller.
///
/// Kept free of Flutter imports so unit tests execute directly under `dart`.
library;

import 'package:denial_design/kit_store.dart';

import 'detached_run.dart';

/// Runner signature for pure-Dart testing of `denialctl` availability probes.
typedef NightLightCommandRunner =
    Future<DetachedResult> Function(
      String program,
      List<String> arguments, {
      Duration? timeout,
    });

Future<DetachedResult> _defaultNightLightRunner(
  String program,
  List<String> arguments, {
  Duration? timeout,
}) => runDetached(program, arguments, timeout: timeout);

/// Diagnostic status of the compositor Night Light (`denialctl`) backend.
class NightLightDiagnostic {
  const NightLightDiagnostic({
    this.checked = false,
    this.available = false,
    this.lastExitCode,
    this.reason = '',
    this.zhReason = '',
    this.checkedAt,
  });

  final bool checked;
  final bool available;
  final int? lastExitCode;
  final String reason;
  final String zhReason;
  final DateTime? checkedAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'checked': checked,
    'available': available,
    'lastExitCode': lastExitCode,
    'reason': reason,
    'zhReason': zhReason,
    'checkedAtMs': checkedAt?.millisecondsSinceEpoch,
    if (checkedAt != null) 'checkedAt': checkedAt!.toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      other is NightLightDiagnostic &&
      other.checked == checked &&
      other.available == available &&
      other.lastExitCode == lastExitCode &&
      other.reason == reason &&
      other.zhReason == zhReason &&
      other.checkedAt == checkedAt;

  @override
  int get hashCode =>
      Object.hash(checked, available, lastExitCode, reason, zhReason, checkedAt);
}

/// Probes `denialctl color` availability and returns a structured
/// [NightLightDiagnostic] describing missing binary or compositor failure.
Future<NightLightDiagnostic> probeNightLightAvailability({
  NightLightCommandRunner? runner,
  DateTime Function()? clock,
}) async {
  final exec = runner ?? _defaultNightLightRunner;
  final now = (clock ?? DateTime.now)();
  try {
    final res = await exec(
      'denialctl',
      const <String>['color'],
      timeout: const Duration(seconds: 3),
    );
    if (res.exitCode == 127) {
      return NightLightDiagnostic(
        checked: true,
        available: false,
        lastExitCode: 127,
        reason: 'denialctl binary not found in PATH',
        zhReason: '未在 PATH 中找到 denialctl 命令',
        checkedAt: now,
      );
    }
    if (res.exitCode != 0) {
      return NightLightDiagnostic(
        checked: true,
        available: false,
        lastExitCode: res.exitCode,
        reason: 'denialctl color exited with code ${res.exitCode}',
        zhReason: 'denialctl color 执行失败（退出码 ${res.exitCode}）',
        checkedAt: now,
      );
    }
    return NightLightDiagnostic(
      checked: true,
      available: true,
      lastExitCode: 0,
      reason: '',
      zhReason: '',
      checkedAt: now,
    );
  } on Object catch (err) {
    return NightLightDiagnostic(
      checked: true,
      available: false,
      lastExitCode: 127,
      reason: 'denialctl check failed: $err',
      zhReason: 'denialctl 检查失败：$err',
      checkedAt: now,
    );
  }
}

/// Persisted Night Light schedule (start/end hours and minutes).
class NightLightSchedule {
  const NightLightSchedule({
    this.enabled = false,
    this.startHour = 21,
    this.startMinute = 0,
    this.endHour = 7,
    this.endMinute = 0,
  });

  final bool enabled;
  final int startHour;
  final int startMinute;
  final int endHour;
  final int endMinute;

  NightLightSchedule copyWith({
    bool? enabled,
    int? startHour,
    int? startMinute,
    int? endHour,
    int? endMinute,
  }) => NightLightSchedule(
    enabled: enabled ?? this.enabled,
    startHour: (startHour ?? this.startHour).clamp(0, 23),
    startMinute: (startMinute ?? this.startMinute).clamp(0, 59),
    endHour: (endHour ?? this.endHour).clamp(0, 23),
    endMinute: (endMinute ?? this.endMinute).clamp(0, 59),
  );

  /// Returns true when [now] falls within the configured overnight or daytime
  /// schedule window.
  bool isActiveAt(DateTime now) {
    if (!enabled) return false;
    final cur = now.hour * 60 + now.minute;
    final start = startHour * 60 + startMinute;
    final end = endHour * 60 + endMinute;
    if (start == end) return true;
    if (start < end) return cur >= start && cur < end;
    return cur >= start || cur < end;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'enabled': enabled,
    'startHour': startHour,
    'startMinute': startMinute,
    'endHour': endHour,
    'endMinute': endMinute,
  };

  static NightLightSchedule fromJson(Object? raw) {
    if (raw is! Map) return const NightLightSchedule();
    int intVal(Object? v, int fallback, int min, int max) =>
        v is num && v.isFinite ? v.round().clamp(min, max) : fallback;
    return NightLightSchedule(
      enabled: raw['enabled'] == true,
      startHour: intVal(raw['startHour'], 21, 0, 23),
      startMinute: intVal(raw['startMinute'], 0, 0, 59),
      endHour: intVal(raw['endHour'], 7, 0, 23),
      endMinute: intVal(raw['endMinute'], 0, 0, 59),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is NightLightSchedule &&
      other.enabled == enabled &&
      other.startHour == startHour &&
      other.startMinute == startMinute &&
      other.endHour == endHour &&
      other.endMinute == endMinute;

  @override
  int get hashCode =>
      Object.hash(enabled, startHour, startMinute, endHour, endMinute);
}

/// Complete persisted Night Light LUT & schedule state.
class NightLightConfig {
  const NightLightConfig({
    this.enabled = false,
    this.kelvin = 4200.0,
    this.gamma = 1.0,
    this.contrast = 1.0,
    this.schedule = const NightLightSchedule(),
  });

  final bool enabled;
  final double kelvin;
  final double gamma;
  final double contrast;
  final NightLightSchedule schedule;

  NightLightConfig copyWith({
    bool? enabled,
    double? kelvin,
    double? gamma,
    double? contrast,
    NightLightSchedule? schedule,
  }) => NightLightConfig(
    enabled: enabled ?? this.enabled,
    kelvin: (kelvin ?? this.kelvin).clamp(1500.0, 6500.0).toDouble(),
    gamma: (gamma ?? this.gamma).clamp(0.5, 2.0).toDouble(),
    contrast: (contrast ?? this.contrast).clamp(0.5, 1.5).toDouble(),
    schedule: schedule ?? this.schedule,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'enabled': enabled,
    'kelvin': kelvin,
    'gamma': gamma,
    'contrast': contrast,
    'schedule': schedule.toJson(),
  };

  static NightLightConfig fromJson(Object? raw) {
    if (raw is! Map) return const NightLightConfig();
    double dbl(Object? v, double fallback, double min, double max) =>
        v is num && v.isFinite
            ? v.toDouble().clamp(min, max).toDouble()
            : fallback;
    return NightLightConfig(
      enabled: raw['enabled'] == true,
      kelvin: dbl(raw['kelvin'], 4200.0, 1500.0, 6500.0),
      gamma: dbl(raw['gamma'], 1.0, 0.5, 2.0),
      contrast: dbl(raw['contrast'], 1.0, 0.5, 1.5),
      schedule: NightLightSchedule.fromJson(raw['schedule']),
    );
  }
}

/// Backend apply callback invoked by [NightLightCoordinator] to load/clear the
/// compositor desktop LUT. Returns `true` on success.
typedef NightLightApplyBackend = Future<bool> Function(NightLightConfig config);

/// Pure-Dart state machine for Night Light enforcing:
/// - `kitStore` persistence of `kelvin`, `gamma`, `contrast`, and `schedule`;
/// - `_busy` mutual exclusion so rapid slider drags/toggles never race;
/// - atomic rollback of all values when compositor LUT application fails.
class NightLightCoordinator {
  NightLightCoordinator({
    required this.applyBackend,
    KitStore? store,
    this.storeKey = 'nightLight',
    this.onStateChanged,
    DateTime Function()? clock,
  }) : _store = store ?? kitStore,
       _clock = clock ?? DateTime.now;

  final NightLightApplyBackend applyBackend;
  final KitStore _store;
  final String storeKey;
  final void Function(NightLightConfig config)? onStateChanged;
  final DateTime Function() _clock;

  NightLightConfig _state = const NightLightConfig();
  NightLightDiagnostic _diagnostic = const NightLightDiagnostic();
  bool _hydrated = false;
  bool _busy = false;
  bool? _lastScheduledActive;
  bool _manualOverride = false;

  NightLightConfig get state => _state;
  NightLightDiagnostic get diagnostic => _diagnostic;
  bool get isBusy => _busy;
  bool get hasManualOverride => _manualOverride;

  /// Updates the latest compositor availability/failure diagnostic snapshot.
  void updateDiagnostic(NightLightDiagnostic next) {
    _diagnostic = next;
  }

  /// Loads persisted `kelvin`, `gamma`, `contrast`, and `schedule` from
  /// [KitStore] once.
  NightLightConfig hydrate({bool force = false}) {
    if (_hydrated && !force) return _state;
    _hydrated = true;
    final raw = _store.read()[storeKey];
    if (raw is Map) {
      final loaded = NightLightConfig.fromJson(raw);
      _state = _state.copyWith(
        kelvin: loaded.kelvin,
        gamma: loaded.gamma,
        contrast: loaded.contrast,
        schedule: loaded.schedule,
      );
      onStateChanged?.call(_state);
    }
    return _state;
  }

  /// Syncs the live `enabled` flag reported by the compositor without writing.
  void syncCompositorEnabled(bool active) {
    hydrate();
    if (_state.enabled == active) return;
    _state = _state.copyWith(enabled: active);
    onStateChanged?.call(_state);
  }

  void _persist(NightLightConfig cfg) {
    _store.put(storeKey, cfg.toJson());
  }

  /// Applies updated LUT parameters with `_busy` guard and atomic rollback on
  /// backend failure.
  ///
  /// When [isEnabled] is false (and currently disabled), updating `kelvin`,
  /// `gamma`, `contrast`, or `schedule` persists immediately without needing to
  /// invoke a compositor LUT load until Night Light is turned on.
  Future<bool> setConfig({
    double? nextKelvin,
    double? nextGamma,
    double? nextContrast,
    bool? isEnabled,
    NightLightSchedule? nextSchedule,
    bool fromSchedule = false,
  }) async {
    hydrate();
    if (_busy) return false;
    _busy = true;
    final prev = _state;
    final next = prev.copyWith(
      kelvin: nextKelvin != null && nextKelvin.isFinite ? nextKelvin : null,
      gamma: nextGamma != null && nextGamma.isFinite ? nextGamma : null,
      contrast:
          nextContrast != null && nextContrast.isFinite ? nextContrast : null,
      enabled: isEnabled,
      schedule: nextSchedule,
    );
    _state = next;
    onStateChanged?.call(next);

    // If Night Light remains off and wasn't toggled on/off, simply persist the
    // new preset tuning parameters so they take effect next time it is enabled.
    final needsCompositorCall = prev.enabled || next.enabled;
    var ok = true;
    try {
      if (needsCompositorCall) {
        ok = await applyBackend(next);
      }
    } on Object {
      ok = false;
    } finally {
      if (!ok) {
        _state = prev;
        onStateChanged?.call(prev);
      } else {
        if (nextSchedule != null) {
          _manualOverride = false;
          _lastScheduledActive = null;
        } else if (!fromSchedule && isEnabled != null && next.schedule.enabled) {
          final schedNow = next.schedule.isActiveAt(_clock());
          _lastScheduledActive = schedNow;
          _manualOverride = next.enabled != schedNow;
        }
        _persist(next);
      }
      _busy = false;
    }
    return ok;
  }

  /// Evaluates the active [NightLightSchedule] at [now] and applies any needed
  /// enable/disable transition. Respects a manual toggle override until the
  /// next schedule boundary is crossed.
  ///
  /// Returns `true` when Night Light state changed cleanly.
  Future<bool> evaluateSchedule([DateTime? now]) async {
    hydrate();
    final sched = _state.schedule;
    if (!sched.enabled) {
      _lastScheduledActive = null;
      _manualOverride = false;
      return false;
    }
    final at = now ?? _clock();
    final wantActive = sched.isActiveAt(at);
    final prevScheduled = _lastScheduledActive;
    _lastScheduledActive = wantActive;
    if (prevScheduled != null && prevScheduled != wantActive) {
      _manualOverride = false;
    }
    if (_manualOverride || _state.enabled == wantActive) return false;
    return setConfig(isEnabled: wantActive, fromSchedule: true);
  }

  Future<bool> toggle() => setConfig(isEnabled: !_state.enabled);
}
