import 'dart:io';

import 'package:flutter/foundation.dart';

import 'detached_run.dart';
import 'night_light_lut.dart';

export 'night_light_lut.dart';

/// Night light, done with the compositor's desktop LUT. A LUT the user had
/// loaded is remembered when the tint goes on and put back when it goes off.
abstract final class NightLight {
  static final ValueNotifier<bool> enabled = ValueNotifier<bool>(false);
  static final ValueNotifier<double> kelvin = ValueNotifier<double>(4200.0);
  static final ValueNotifier<double> gamma = ValueNotifier<double>(1.0);
  static final ValueNotifier<double> contrast = ValueNotifier<double>(1.0);
  static bool _synced = false;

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

  static Future<void> sync() async {
    if (_synced) return;
    _synced = true;
    try {
      enabled.value = (await _currentLut())?.startsWith(_title) ?? false;
    } on ProcessException {
      // No denialctl: the switch stays off.
    }
  }

  static bool _busy = false;

  /// The switch moves at once and goes back if the compositor refuses.
  static Future<void> toggle() async {
    if (_busy) return;
    _busy = true;
    final next = !enabled.value;
    enabled.value = next;
    var done = false;
    try {
      done = next ? await _enable() : await _disable();
    } on ProcessException {
      // No denialctl.
    } on FileSystemException {
      // Cache directory not writable.
    } finally {
      if (!done) enabled.value = !next;
      _busy = false;
    }
  }

  /// Updates color temperature ([kelvin] 1500..6500K), [gamma] (0.5..2.0),
  /// [contrast] (0.5..1.5), and optional [isEnabled], regenerating and reloading
  /// the compositor `.cube` LUT when active.
  static Future<bool> setConfig({
    double? nextKelvin,
    double? nextGamma,
    double? nextContrast,
    bool? isEnabled,
  }) async {
    if (nextKelvin != null && nextKelvin.isFinite) {
      kelvin.value = nextKelvin.clamp(1500.0, 6500.0);
    }
    if (nextGamma != null && nextGamma.isFinite) {
      gamma.value = nextGamma.clamp(0.5, 2.0);
    }
    if (nextContrast != null && nextContrast.isFinite) {
      contrast.value = nextContrast.clamp(0.5, 1.5);
    }
    final targetEnabled = isEnabled ?? enabled.value;
    enabled.value = targetEnabled;
    try {
      return targetEnabled ? await _enable() : await _disable();
    } on Object {
      return false;
    }
  }

  static Future<bool> _enable() async {
    final current = await _currentLut();
    await _cube.parent.create(recursive: true);
    if (current != null && !current.startsWith(_title)) {
      await _previous.writeAsString(current);
    } else if (await _previous.exists()) {
      await _previous.delete();
    }
    await _cube.writeAsString(_table());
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

  static String _table() => generateCubeLut(
    size: 17,
    kelvin: kelvin.value,
    gamma: gamma.value,
    contrast: contrast.value,
    title: _title,
  );
}
