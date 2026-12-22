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
  static bool _clearedLegacyLut = false;
  static NightLightApplyBackend? _nativeBackend;

  static final NightLightCoordinator _coordinator = NightLightCoordinator(
    applyBackend: _applyBackend,
    onStateChanged: _mirrorNotifiers,
    syncChangesWhenDisabled: () => _nativeBackend != null,
  );

  /// Whether Denial 0.7.7's native `display.nightLight` compositor backend is
  /// currently attached.
  static bool get hasNativeBackend => _nativeBackend != null;

  /// Attaches or detaches Denial's native `display.nightLight` settings
  /// backend. When attached, Night Light switches and warmth/schedule edits go
  /// directly through `deniald` instead of loading a desktop `.cube` LUT.
  static void attachNativeBackend(NightLightApplyBackend? backend) {
    _nativeBackend = backend;
    if (backend != null) {
      _coordinator.updateDiagnostic(
        NightLightDiagnostic(
          checked: true,
          available: true,
          lastExitCode: 0,
          checkedAt: DateTime.now(),
        ),
      );
    }
  }

  /// Detaches [backend] only if it is still the active native backend, so an
  /// older controller disposing after a replacement mounted never clears the
  /// active bridge.
  static void detachNativeBackend(NightLightApplyBackend backend) {
    if (identical(_nativeBackend, backend)) {
      _nativeBackend = null;
    }
  }

  /// Mirrors live `display.nightLight` updates from `deniald` into the public
  /// [ValueNotifier]s without re-triggering backend writes.
  static void syncFromNative({
    required bool enabled,
    double? kelvin,
    NightLightSchedule? schedule,
  }) {
    _coordinator.syncFromNative(
      enabled: enabled,
      kelvin: kelvin,
      schedule: schedule,
    );
  }

  /// Clears any leftover legacy `Top Bar Night Light` `.cube` LUT once after
  /// upgrading to native `deniald` night light so the screen is never
  /// double-tinted.
  static Future<void> clearLegacyLutIfOwned() async {
    if (_clearedLegacyLut) return;
    _clearedLegacyLut = true;
    try {
      final current = await _currentLut();
      if (current != null && current.startsWith(_title)) {
        await _disable();
      }
    } on Object {
      // Best-effort cleanup only.
    }
  }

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

  static NightLightDiagnostic get diagnostic => _coordinator.diagnostic;

  /// Checks backend availability and updates [diagnostic].
  static Future<NightLightDiagnostic> checkAvailability({
    NightLightCommandRunner? runner,
    DateTime Function()? clock,
  }) async {
    if (_nativeBackend != null && runner == null) {
      final diag = NightLightDiagnostic(
        checked: true,
        available: true,
        lastExitCode: 0,
        checkedAt: (clock ?? DateTime.now)(),
      );
      _coordinator.updateDiagnostic(diag);
      return diag;
    }
    final diag = await probeNightLightAvailability(
      runner: runner,
      clock: clock,
    );
    _coordinator.updateDiagnostic(diag);
    return diag;
  }

  /// Snapshot suitable for publishing to `ShellDataBus`.
  static Map<String, Object?> snapshotJson() {
    ensureHydrated();
    return <String, Object?>{
      ..._coordinator.state.toJson(),
      'diagnostic': _coordinator.diagnostic.toJson(),
    };
  }

  /// The compositor reports a loaded LUT by its title, not its file.
  static const String _title = 'Top Bar Night Light';

  static String get _dir {
    final env = Platform.environment;
    return '${env['XDG_CACHE_HOME'] ?? '${env['HOME']}/.cache'}/denial';
  }

  static File get _cube => File('$_dir/denial_topbar-night.cube');
  static File get _previous => File('$_dir/denial_topbar-night.previous');

  static void _recordRunResult(List<String> arguments, DetachedResult res) {
    final now = DateTime.now();
    if (res.exitCode == 0) {
      _coordinator.updateDiagnostic(
        NightLightDiagnostic(
          checked: true,
          available: true,
          lastExitCode: 0,
          checkedAt: now,
        ),
      );
      return;
    }
    if (res.exitCode == 127) {
      _coordinator.updateDiagnostic(
        NightLightDiagnostic(
          checked: true,
          available: false,
          lastExitCode: 127,
          reason: 'denialctl binary not found in PATH',
          zhReason: '未在 PATH 中找到 denialctl 命令',
          checkedAt: now,
        ),
      );
      return;
    }
    final cmd = 'denialctl ${arguments.join(' ')}'.trim();
    _coordinator.updateDiagnostic(
      NightLightDiagnostic(
        checked: true,
        available: false,
        lastExitCode: res.exitCode,
        reason: '$cmd exited with code ${res.exitCode}',
        zhReason: '$cmd 执行失败（退出码 ${res.exitCode}）',
        checkedAt: now,
      ),
    );
  }

  static Future<String?> _currentLut() async {
    final result = await runDetached('denialctl', const <String>['color']);
    _recordRunResult(const <String>['color'], result);
    if (result.exitCode != 0) return null;
    for (final line in result.stdout.split('\n')) {
      const prefix = 'desktop LUT:';
      if (!line.startsWith(prefix)) continue;
      final value = line.substring(prefix.length).trim();
      return value.isEmpty || value == 'none' ? null : value;
    }
    return null;
  }

  static Future<bool> _run(List<String> arguments) async {
    final res = await runDetached('denialctl', arguments);
    _recordRunResult(arguments, res);
    return res.exitCode == 0;
  }

  static Future<bool> _applyBackend(NightLightConfig cfg) async {
    final native = _nativeBackend;
    if (native != null) {
      try {
        final ok = await native(cfg);
        _coordinator.updateDiagnostic(
          NightLightDiagnostic(
            checked: true,
            available: ok,
            lastExitCode: ok ? 0 : 1,
            reason: ok ? '' : 'Failed to update native deniald night light',
            zhReason: ok ? '' : '更新原生夜间模式设置失败',
            checkedAt: DateTime.now(),
          ),
        );
        return ok;
      } on Object catch (err) {
        _coordinator.updateDiagnostic(
          NightLightDiagnostic(
            checked: true,
            available: false,
            lastExitCode: 1,
            reason: 'Native night light update failed: $err',
            zhReason: '原生夜间模式同步失败：$err',
            checkedAt: DateTime.now(),
          ),
        );
        return false;
      }
    }
    try {
      return cfg.enabled ? await _enable(cfg) : await _disable();
    } on ProcessException catch (err) {
      _coordinator.updateDiagnostic(
        NightLightDiagnostic(
          checked: true,
          available: false,
          lastExitCode: 127,
          reason: 'denialctl process error: ${err.message}',
          zhReason: 'denialctl 进程调用失败：${err.message}',
          checkedAt: DateTime.now(),
        ),
      );
      return false;
    } on FileSystemException catch (err) {
      _coordinator.updateDiagnostic(
        NightLightDiagnostic(
          checked: true,
          available: false,
          lastExitCode: 1,
          reason: 'LUT file error: ${err.message}',
          zhReason: 'LUT 文件读写失败：${err.message}',
          checkedAt: DateTime.now(),
        ),
      );
      return false;
    }
  }

  static Future<void> sync() async {
    ensureHydrated();
    if (_synced) return;
    _synced = true;
    if (_nativeBackend != null) {
      await clearLegacyLutIfOwned();
      return;
    }
    try {
      final active = (await _currentLut())?.startsWith(_title) ?? false;
      _coordinator.syncCompositorEnabled(active);
    } on ProcessException catch (err) {
      _coordinator.updateDiagnostic(
        NightLightDiagnostic(
          checked: true,
          available: false,
          lastExitCode: 127,
          reason: 'denialctl process error: ${err.message}',
          zhReason: 'denialctl 进程调用失败：${err.message}',
          checkedAt: DateTime.now(),
        ),
      );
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
