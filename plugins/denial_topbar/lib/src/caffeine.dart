import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:denial_flutter_sdk/service_backends.dart' show LogindBackend;
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:denial_shell_kit/detached_run.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Preset durations for Caffeine idle/sleep inhibition.
enum CaffeineDuration {
  fifteenMinutes(Duration(minutes: 15), '15m'),
  thirtyMinutes(Duration(minutes: 30), '30m'),
  oneHour(Duration(hours: 1), '1h'),
  indefinite(null, 'Indefinite');

  const CaffeineDuration(this.duration, this.label);

  /// Duration of the inhibition lock, or `null` for indefinite.
  final Duration? duration;

  /// Compact English label for presets; UI layers may translate via `context.tr`.
  final String label;

  static const List<CaffeineDuration> presets = values;

  static CaffeineDuration fromDuration(Duration? duration) {
    if (duration == null) return CaffeineDuration.indefinite;
    for (final preset in values) {
      if (preset.duration == duration) return preset;
    }
    return CaffeineDuration.indefinite;
  }
}

/// Immutable state exposed by [caffeineProvider].
class CaffeineState {
  const CaffeineState({
    this.active = false,
    this.busy = false,
    this.selectedPreset = CaffeineDuration.indefinite,
    this.selectedDuration,
    this.expiresAt,
    this.remaining,
    this.systemInhibitors = const <LogindInhibitor>[],
    this.logindAvailable = false,
    this.error,
  });

  final bool active;
  final bool busy;
  final CaffeineDuration selectedPreset;
  final Duration? selectedDuration;
  final DateTime? expiresAt;
  final Duration? remaining;
  final List<LogindInhibitor> systemInhibitors;
  final bool logindAvailable;
  final String? error;

  bool get isTimed => active && expiresAt != null;
  bool get isIndefinite => active && expiresAt == null;

  /// Active inhibitors from other applications reported by systemd-logind.
  List<LogindInhibitor> get externalInhibitors => systemInhibitors
      .where((inhibitor) => inhibitor.who != CaffeineController.inhibitorWho)
      .toList(growable: false);

  /// Formats the remaining countdown (`14:59` / `1:00:00`) or `'∞'` when
  /// indefinite and active.
  String get formattedRemaining {
    if (!active) return '';
    final left = remaining;
    if (left == null) return '∞';
    final totalSeconds = left.inSeconds < 0 ? 0 : left.inSeconds;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$mm:$ss' : '$minutes:$ss';
  }

  CaffeineState copyWith({
    bool? active,
    bool? busy,
    CaffeineDuration? selectedPreset,
    Duration? selectedDuration,
    bool clearSelectedDuration = false,
    DateTime? expiresAt,
    bool clearExpiresAt = false,
    Duration? remaining,
    bool clearRemaining = false,
    List<LogindInhibitor>? systemInhibitors,
    bool? logindAvailable,
    String? error,
    bool clearError = false,
  }) {
    return CaffeineState(
      active: active ?? this.active,
      busy: busy ?? this.busy,
      selectedPreset: selectedPreset ?? this.selectedPreset,
      selectedDuration: clearSelectedDuration
          ? null
          : (selectedDuration ?? this.selectedDuration),
      expiresAt: clearExpiresAt ? null : (expiresAt ?? this.expiresAt),
      remaining: clearRemaining ? null : (remaining ?? this.remaining),
      systemInhibitors: systemInhibitors ?? this.systemInhibitors,
      logindAvailable: logindAvailable ?? this.logindAvailable,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Active lock handle returned by a [CaffeineBackend].
abstract interface class CaffeineInhibitHandle {
  Future<void> release();
}

/// Strategy for acquiring an OS idle/sleep inhibition lock.
abstract interface class CaffeineBackend {
  Future<CaffeineInhibitHandle> acquire({
    required String what,
    required String who,
    required String why,
    required String mode,
  });
}

/// Acquires an inhibit file descriptor directly over `org.freedesktop.login1`
/// D-Bus `Manager.Inhibit`.
class DbusCaffeineBackend implements CaffeineBackend {
  const DbusCaffeineBackend();

  static const String _serviceName = 'org.freedesktop.login1';
  static const String _managerPath = '/org/freedesktop/login1';
  static const String _managerInterface = 'org.freedesktop.login1.Manager';

  @override
  Future<CaffeineInhibitHandle> acquire({
    required String what,
    required String who,
    required String why,
    required String mode,
  }) async {
    final client = DBusClient.system();
    try {
      final manager = DBusRemoteObject(
        client,
        name: _serviceName,
        path: DBusObjectPath(_managerPath),
      );
      final response = await manager
          .callMethod(
            _managerInterface,
            'Inhibit',
            <DBusValue>[
              DBusString(what),
              DBusString(who),
              DBusString(why),
              DBusString(mode),
            ],
            replySignature: DBusSignature('h'),
          )
          .timeout(const Duration(seconds: 4));
      if (response.returnValues.isEmpty) {
        throw StateError('logind Inhibit returned no file descriptor');
      }
      final file = response.returnValues.single.asUnixFd().toFile();
      return _DbusInhibitHandle(client: client, file: file);
    } catch (_) {
      await client.close();
      rethrow;
    }
  }
}

class _DbusInhibitHandle implements CaffeineInhibitHandle {
  _DbusInhibitHandle({required this.client, required this.file});

  final DBusClient client;
  final RandomAccessFile file;
  bool _released = false;

  @override
  Future<void> release() async {
    if (_released) return;
    _released = true;
    try {
      await file.close();
    } on Object {
      // Closing a disposed fd is a no-op.
    }
    try {
      await client.close();
    } on Object {
      // Ignore bus close failures during teardown.
    }
  }
}

/// Fallback backend using `systemd-inhibit` tethered through `detached_run.dart`.
class SystemdInhibitCaffeineBackend implements CaffeineBackend {
  const SystemdInhibitCaffeineBackend();

  @override
  Future<CaffeineInhibitHandle> acquire({
    required String what,
    required String who,
    required String why,
    required String mode,
  }) async {
    final process = await startTethered(<String>[
      'systemd-inhibit',
      '--what=$what',
      '--who=$who',
      '--why=$why',
      '--mode=$mode',
      'sleep',
      'infinity',
    ]);
    unawaited(process.stdout.drain<void>().catchError((_) {}));
    unawaited(process.stderr.drain<void>().catchError((_) {}));
    return _SystemdInhibitHandle(process);
  }
}

class _SystemdInhibitHandle implements CaffeineInhibitHandle {
  _SystemdInhibitHandle(this.process);

  final Process process;
  bool _released = false;

  @override
  Future<void> release() async {
    if (_released) return;
    _released = true;
    stopTethered(process);
  }
}

/// Tries native D-Bus `logind.Manager.Inhibit` first, falling back to
/// `systemd-inhibit` via `detached_run.dart` if D-Bus fails.
class CompositeCaffeineBackend implements CaffeineBackend {
  const CompositeCaffeineBackend({
    this.primary = const DbusCaffeineBackend(),
    this.fallback = const SystemdInhibitCaffeineBackend(),
  });

  final CaffeineBackend primary;
  final CaffeineBackend fallback;

  @override
  Future<CaffeineInhibitHandle> acquire({
    required String what,
    required String who,
    required String why,
    required String mode,
  }) async {
    try {
      return await primary.acquire(what: what, who: who, why: why, mode: mode);
    } on Object {
      return fallback.acquire(what: what, who: who, why: why, mode: mode);
    }
  }
}

final caffeineBackendProvider = Provider<CaffeineBackend>(
  (ref) => const CompositeCaffeineBackend(),
);

final caffeineProvider = NotifierProvider<CaffeineController, CaffeineState>(
  CaffeineController.new,
);

/// Controls idle/sleep inhibition ("Caffeine") and tracks system inhibitors
/// reported by [logindServiceProvider].
class CaffeineController extends Notifier<CaffeineState> {
  static const String inhibitorWhat = 'idle:sleep';
  static const String inhibitorWho = 'Denial Top Bar';
  static const String inhibitorWhy = 'Caffeine mode active';
  static const String inhibitorMode = 'block';

  late LogindBackend _logind;
  late CaffeineBackend _backend;
  CaffeineInhibitHandle? _handle;
  Timer? _expiryTimer;
  Timer? _ticker;
  int _generation = 0;

  @override
  CaffeineState build() {
    _logind = ref.watch(logindServiceProvider);
    _backend = ref.watch(caffeineBackendProvider);
    final generation = ++_generation;

    final subscription = _logind.snapshots.listen((snapshot) {
      if (!ref.mounted || generation != _generation) return;
      _applyLogindSnapshot(snapshot);
    });

    ref.onDispose(() {
      _generation++;
      _cancelTimers();
      unawaited(subscription.cancel());
      final activeHandle = _handle;
      _handle = null;
      if (activeHandle != null) {
        unawaited(activeHandle.release());
      }
    });

    scheduleMicrotask(() {
      if (ref.mounted && generation == _generation) {
        unawaited(_initLogind(generation));
      }
    });

    final initial = _logind.currentSnapshot;
    return CaffeineState(
      systemInhibitors: initial.inhibitors,
      logindAvailable: initial.serviceAvailable,
    );
  }

  Future<void> _initLogind(int generation) async {
    try {
      await _logind.start();
    } on Object {
      // Unavailable snapshot is handled gracefully.
    }
    if (!ref.mounted || generation != _generation) return;
    _applyLogindSnapshot(_logind.currentSnapshot);
  }

  void _applyLogindSnapshot(LogindSnapshot snapshot) {
    state = state.copyWith(
      systemInhibitors: snapshot.inhibitors,
      logindAvailable: snapshot.serviceAvailable,
    );
  }

  /// Refreshes the list of active system inhibitors from `systemd-logind`.
  Future<void> refreshInhibitors() async {
    final generation = _generation;
    try {
      await _logind.refresh();
    } on Object {
      return;
    }
    if (!ref.mounted || generation != _generation) return;
    _applyLogindSnapshot(_logind.currentSnapshot);
  }

  /// Enables Caffeine for [preset] or [duration] (defaults to the currently
  /// selected duration, initially indefinite).
  Future<bool> enable({CaffeineDuration? preset, Duration? duration}) async {
    if (state.busy) return state.active;
    final effectivePreset = preset ??
        (duration != null
            ? CaffeineDuration.fromDuration(duration)
            : state.selectedPreset);
    final effectiveDuration = preset != null
        ? preset.duration
        : (duration ?? state.selectedDuration);

    final generation = _generation;
    state = state.copyWith(
      busy: true,
      selectedPreset: effectivePreset,
      selectedDuration: effectiveDuration,
      clearSelectedDuration: effectiveDuration == null,
      clearError: true,
    );

    if (_handle == null) {
      try {
        final acquired = await _backend.acquire(
          what: inhibitorWhat,
          who: inhibitorWho,
          why: inhibitorWhy,
          mode: inhibitorMode,
        );
        if (!ref.mounted || generation != _generation) {
          await acquired.release();
          return false;
        }
        _handle = acquired;
      } on Object catch (error) {
        if (ref.mounted && generation == _generation) {
          state = state.copyWith(
            active: false,
            busy: false,
            clearExpiresAt: true,
            clearRemaining: true,
            error: error.toString(),
          );
        }
        return false;
      }
    }

    _scheduleExpiry(effectiveDuration, generation);
    unawaited(refreshInhibitors());
    return true;
  }

  /// Releases the active inhibitor and stops any countdown ticker.
  Future<void> disable() async {
    _cancelTimers();
    final handle = _handle;
    _handle = null;
    if (ref.mounted) {
      state = state.copyWith(
        active: false,
        busy: false,
        clearExpiresAt: true,
        clearRemaining: true,
        clearError: true,
      );
    }
    if (handle != null) {
      await handle.release();
    }
    if (ref.mounted) {
      unawaited(refreshInhibitors());
    }
  }

  /// Toggles Caffeine on or off. When enabling, uses [preset] or [duration] if
  /// provided, otherwise the currently selected duration.
  Future<bool> toggle({CaffeineDuration? preset, Duration? duration}) async {
    if (state.active) {
      await disable();
      return false;
    }
    return enable(preset: preset, duration: duration);
  }

  /// Updates the configured duration preset. If Caffeine is already active,
  /// updates the active timer immediately without dropping the inhibitor.
  Future<void> setDuration(CaffeineDuration preset) async {
    final duration = preset.duration;
    state = state.copyWith(
      selectedPreset: preset,
      selectedDuration: duration,
      clearSelectedDuration: duration == null,
    );
    if (state.active) {
      _scheduleExpiry(duration, _generation);
    }
  }

  void _scheduleExpiry(Duration? duration, int generation) {
    _cancelTimers();
    if (duration == null || duration <= Duration.zero) {
      state = state.copyWith(
        active: true,
        busy: false,
        clearExpiresAt: true,
        clearRemaining: true,
      );
      return;
    }
    final expiresAt = DateTime.now().add(duration);
    state = state.copyWith(
      active: true,
      busy: false,
      expiresAt: expiresAt,
      remaining: duration,
    );
    _expiryTimer = Timer(duration, () {
      if (!ref.mounted || generation != _generation) return;
      unawaited(disable());
    });
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!ref.mounted || generation != _generation || !state.active) {
        _cancelTimers();
        return;
      }
      final left = expiresAt.difference(DateTime.now());
      if (left <= Duration.zero) {
        unawaited(disable());
      } else {
        state = state.copyWith(remaining: left);
      }
    });
  }

  void _cancelTimers() {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    _ticker?.cancel();
    _ticker = null;
  }
}
