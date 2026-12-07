/// Non-destructive 15-second Try-On countdown controller for activating
/// full script shells cleanly with automatic rollback on timeout.
library;

import 'dart:async';

/// Snapshot of the active script-shell Try-On session.
class ScriptTryOnState {
  const ScriptTryOnState({
    required this.active,
    this.packId = '',
    this.packName = '',
    this.previousScriptShellId,
    this.previousPresetId = 'mac',
    this.remainingSeconds = 0,
    this.totalSeconds = 15,
  });

  static const ScriptTryOnState idle = ScriptTryOnState(active: false);

  final bool active;
  final String packId;
  final String packName;
  final String? previousScriptShellId;
  final String previousPresetId;
  final int remainingSeconds;
  final int totalSeconds;

  ScriptTryOnState copyWith({
    bool? active,
    String? packId,
    String? packName,
    String? previousScriptShellId,
    String? previousPresetId,
    int? remainingSeconds,
    int? totalSeconds,
  }) => ScriptTryOnState(
    active: active ?? this.active,
    packId: packId ?? this.packId,
    packName: packName ?? this.packName,
    previousScriptShellId: previousScriptShellId ?? this.previousScriptShellId,
    previousPresetId: previousPresetId ?? this.previousPresetId,
    remainingSeconds: remainingSeconds ?? this.remainingSeconds,
    totalSeconds: totalSeconds ?? this.totalSeconds,
  );
}

/// Manages a countdown timer for newly activated script shells so unconfirmed
/// broken/unwanted shells automatically revert to the prior desktop shell.
class ScriptTryOnController {
  ScriptTryOnController({
    this.defaultDuration = const Duration(seconds: 15),
    this.tickInterval = const Duration(seconds: 1),
  });

  final Duration defaultDuration;
  final Duration tickInterval;

  ScriptTryOnState _state = ScriptTryOnState.idle;
  Timer? _timer;
  Future<void> Function()? _onRollback;
  void Function()? _onConfirmKeep;
  final List<void Function()> _listeners = <void Function()>[];

  ScriptTryOnState get state => _state;
  bool get isActive => _state.active;

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void _notify() {
    for (final fn in List<void Function()>.of(_listeners)) {
      fn();
    }
  }

  /// Starts a Try-On countdown; automatically runs [onRollback] when the
  /// countdown reaches zero unless [confirmKeep] or [revertNow] is called first.
  void start({
    required String packId,
    required String packName,
    required String? previousScriptShellId,
    required String previousPresetId,
    required Future<void> Function() onRollback,
    void Function()? onConfirmKeep,
    Duration? duration,
  }) {
    _timer?.cancel();
    _timer = null;
    final dur = duration ?? defaultDuration;
    final tickMs = tickInterval.inMilliseconds.clamp(5, 60000);
    final total = (dur.inMilliseconds / tickMs).ceil().clamp(1, 3600);
    _onRollback = onRollback;
    _onConfirmKeep = onConfirmKeep;
    _state = ScriptTryOnState(
      active: true,
      packId: packId,
      packName: packName,
      previousScriptShellId: previousScriptShellId,
      previousPresetId: previousPresetId,
      remainingSeconds: total,
      totalSeconds: total,
    );
    _notify();

    _timer = Timer.periodic(Duration(milliseconds: tickMs), (_) {
      if (!_state.active) {
        _timer?.cancel();
        _timer = null;
        return;
      }
      final nextRem = _state.remainingSeconds - 1;
      if (nextRem <= 0) {
        unawaited(revertNow());
      } else {
        _state = _state.copyWith(remainingSeconds: nextRem);
        _notify();
      }
    });
  }

  /// Keeps the newly activated script shell permanently, persists the choice
  /// via [onConfirmKeep], and clears Try-On UI.
  void confirmKeep() {
    if (!_state.active && _timer == null) return;
    final keepCb = _onConfirmKeep;
    _timer?.cancel();
    _timer = null;
    _onRollback = null;
    _onConfirmKeep = null;
    _state = ScriptTryOnState.idle;
    keepCb?.call();
    _notify();
  }

  /// Cancels the countdown and immediately invokes rollback to restore prior shell.
  Future<void> revertNow() async {
    final cb = _onRollback;
    _timer?.cancel();
    _timer = null;
    _onRollback = null;
    _onConfirmKeep = null;
    final wasActive = _state.active;
    _state = ScriptTryOnState.idle;
    if (wasActive) _notify();
    if (cb != null) {
      await cb();
    }
  }

  /// Stops timers on manager teardown.
  void dispose() {
    _timer?.cancel();
    _timer = null;
    _onRollback = null;
    _onConfirmKeep = null;
    final wasActive = _state.active;
    _state = ScriptTryOnState.idle;
    if (wasActive) _notify();
  }
}
