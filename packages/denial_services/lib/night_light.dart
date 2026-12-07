import 'dart:io';

import 'package:flutter/foundation.dart';

import 'detached_run.dart';
import 'night_light_lut.dart';
import 'night_light_state.dart';

export 'night_light_lut.dart';
export 'night_light_state.dart';

/// Night light, done with the compositor's desktop LUT. A LUT the user had
/// loaded is remembered when the tint goes on and put back when it goes off.
///
/// Persists `kelvin`, `gamma`, `contrast`, and `schedule` to `kitStore`, guards
/// concurrent updates via `_busy`, and rolls back atomically on failure.
abstract final class NightLight {
  static final ValueNotifier<bool> enabled = ValueNotifier<bool>(false);
  static final ValueNotifier<double> kelvin = ValueNotifier<double>(4200.0);
  static final ValueNotifier<double> gamma = ValueNotifier<double>(1.0);
  static final ValueNotifier<double> contrast = ValueNotifier<double>(1.0);
  static final ValueNotifier<NightLightSchedule> schedule =
      ValueNotifier<NightLightSchedule>(const NightLightSchedule());

  static bool _synced = false;

  static final NightLightCoordinator _coordinator = NightLightCoordinator(
    applyBackend: _applyBackend,
    onStateChanged: _mirrorNotifiers,
  );

  /// Ensures persisted `kelvin`, `gamma`, `contrast`, and `schedule` are loaded
  /// from `kitStore` into the public [ValueNotifier]s.
  static void ensureHydrated() => _coordinator.hydrate();

  static void _mirrorNotifiers(NightLightConfig cfg) {
    if (enabled.value != cfg.enabled) enabled.value = cfg.enabled;
    if (kelvin.value != cfg.kelvin) kelvin.value = cfg.kelvin;
    if (gamma.value != cfg.gamma) gamma.value = cfg.gamma;
    if (contrast.value != cfg.contrast) contrast.value = cfg.contrast;
    if (schedule.value != cfg.schedule) schedule.value = cfg.schedule;
  }

  /// Snapshot suitable for publishing to `ShellDataBus`.
  static Map<String, Object?> snapshotJson() {
    ensureHydrated();
    return _coordinator.state.toJson();
  }

  /// The compositor reports a loaded LUT by its title, not its file.
  static const String _title = 'Top Bar Night Light';

  static String get _dir {
    final env = Platform.environment;
    return '${env['XDG_CACHE_HOME'] ?? '${env['HOME']}/.cache'}/denial';
  }

  static File get _cube => File('$_dir/denial_topbar-night.cube');
  static File get _previous => File('$_dir/denial_topbar-night.previous');

  static Future<String?> _currentLut() async {
    final result = await runDetached('denialctl', const <String>['color']);
    for (final line in result.stdout.split('\n')) {
      const prefix = 'desktop LUT:';
      if (!line.startsWith(prefix)) continue;
      final value = line.substring(prefix.length).trim();
      return value.isEmpty || value == 'none' ? null : value;
    }
    return null;
  }

  static Future<bool> _run(List<String> arguments) async =>
      (await runDetached('denialctl', arguments)).exitCode == 0;

  static Future<bool> _applyBackend(NightLightConfig cfg) async {
    try {
      return cfg.enabled ? await _enable(cfg) : await _disable();
    } on ProcessException {
      return false;
    } on FileSystemException {
      return false;
    }
  }

  static Future<void> sync() async {
    ensureHydrated();
    if (_synced) return;
    _synced = true;
    try {
      final active = (await _currentLut())?.startsWith(_title) ?? false;
      _coordinator.syncCompositorEnabled(active);
    } on ProcessException {
      // No denialctl: the switch stays off.
    }
  }

  /// The switch moves at once and rolls back atomically if the compositor refuses.
  static Future<void> toggle() async {
    await _coordinator.toggle();
  }

  /// Updates color temperature ([nextKelvin] 1500..6500K), [nextGamma] (0.5..2.0),
  /// [nextContrast] (0.5..1.5), [nextSchedule], and optional [isEnabled],
  /// persisting to `kitStore` and reloading the compositor `.cube` LUT when active.
  static Future<bool> setConfig({
    double? nextKelvin,
    double? nextGamma,
    double? nextContrast,
    bool? isEnabled,
    NightLightSchedule? nextSchedule,
  }) => _coordinator.setConfig(
    nextKelvin: nextKelvin,
    nextGamma: nextGamma,
    nextContrast: nextContrast,
    isEnabled: isEnabled,
    nextSchedule: nextSchedule,
  );

  /// Evaluates the configured schedule at [now] (respecting manual overrides
  /// until the next schedule boundary).
  static Future<bool> evaluateSchedule([DateTime? now]) =>
      _coordinator.evaluateSchedule(now);

  static Future<bool> _enable(NightLightConfig cfg) async {
    final current = await _currentLut();
    await _cube.parent.create(recursive: true);
    if (current != null && !current.startsWith(_title)) {
      await _previous.writeAsString(current);
    } else if (await _previous.exists()) {
      await _previous.delete();
    }
    await _cube.writeAsString(_table(cfg));
    return _run(<String>['color', 'lut', 'load', _cube.path]);
  }

  static Future<bool> _disable() async {
    final previous = await _previous.exists()
        ? (await _previous.readAsString()).trim()
        : '';
    return previous.isNotEmpty && await File(previous).exists()
        ? _run(<String>['color', 'lut', 'load', previous])
        : _run(const <String>['color', 'lut', 'clear']);
  }

  static String _table(NightLightConfig cfg) => generateCubeLut(
    size: 17,
    kelvin: cfg.kelvin,
    gamma: cfg.gamma,
    contrast: cfg.contrast,
    title: _title,
  );
}
