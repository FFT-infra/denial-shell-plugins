import 'dart:async';
import 'dart:io';

import 'detached_run.dart';

/// Snapshot of a hardware keyboard backlight LED exposed under `/sys/class/leds`.
class KbdBacklightSnapshot {
  const KbdBacklightSnapshot({
    required this.available,
    this.deviceName = '',
    this.brightness = 0,
    this.maxBrightness = 100,
  });

  static const KbdBacklightSnapshot unavailable = KbdBacklightSnapshot(
    available: false,
  );

  final bool available;
  final String deviceName;
  final int brightness;
  final int maxBrightness;

  /// Normalized brightness level in `[0.0, 1.0]`.
  double get level {
    if (!available || maxBrightness <= 0) return 0.0;
    return (brightness / maxBrightness).clamp(0.0, 1.0).toDouble();
  }

  /// Rounded percentage (`0..100`).
  int get percent => (level * 100).round().clamp(0, 100);
}

typedef KbdCommandRunner = Future<DetachedResult> Function(
  String program,
  List<String> args,
);

/// Discovers and controls hardware keyboard backlight LEDs (`*kbd_backlight*`
/// under `/sys/class/leds`, such as `nanosic::kbd_backlight`,
/// `tpacpi::kbd_backlight`, `smc::kbd_backlight`, `asus::kbd_backlight`).
///
/// Pure Dart with dependency injection for unit testing.
class KbdBacklightService {
  KbdBacklightService({
    String sysfsLedsDir = '/sys/class/leds',
    KbdCommandRunner? runner,
  }) : _sysfsLedsDir = sysfsLedsDir,
       _runner = runner ?? ((p, a) => runDetached(p, a));

  final String _sysfsLedsDir;
  final KbdCommandRunner _runner;

  static final KbdBacklightService instance = KbdBacklightService();

  /// Reads the first discovered `*kbd_backlight*` LED device synchronously or
  /// asynchronously via `dart:io`.
  Future<KbdBacklightSnapshot> probe() async {
    final dir = Directory(_sysfsLedsDir);
    if (!dir.existsSync()) return KbdBacklightSnapshot.unavailable;
    try {
      final entries = dir.listSync(followLinks: false);
      entries.sort((a, b) => a.path.compareTo(b.path));
      for (final entity in entries) {
        final name = entity.uri.pathSegments
            .where((s) => s.isNotEmpty)
            .lastOrNull;
        if (name == null || !name.toLowerCase().contains('kbd_backlight')) {
          continue;
        }
        final bFile = File('${entity.path}/brightness');
        final maxFile = File('${entity.path}/max_brightness');
        if (!bFile.existsSync() || !maxFile.existsSync()) continue;
        final bRaw = int.tryParse((await bFile.readAsString()).trim());
        final mRaw = int.tryParse((await maxFile.readAsString()).trim());
        if (bRaw == null || mRaw == null || mRaw <= 0) continue;
        return KbdBacklightSnapshot(
          available: true,
          deviceName: name,
          brightness: bRaw.clamp(0, mRaw),
          maxBrightness: mRaw,
        );
      }
    } on Object {
      // Ignore permission or transient sysfs read errors.
    }
    return KbdBacklightSnapshot.unavailable;
  }

  /// Sets normalized keyboard backlight [level] (`0.0..1.0`) for [deviceName]
  /// (or auto-discovers the device when omitted).
  ///
  /// Uses `brightnessctl -d <device> set <pct>%` via `detached_run.dart`
  /// (which handles logind/polkit unprivileged LED writes cleanly), falling
  /// back to direct sysfs write if writable.
  Future<bool> setLevel(double level, {String? deviceName}) async {
    final snap = deviceName != null && deviceName.isNotEmpty
        ? KbdBacklightSnapshot(
            available: true,
            deviceName: deviceName,
            maxBrightness: 100,
          )
        : await probe();
    if (!snap.available || snap.deviceName.isEmpty) return false;
    final pct = (level.clamp(0.0, 1.0) * 100).round().clamp(0, 100);
    final res = await _runner('brightnessctl', <String>[
      '-d',
      snap.deviceName,
      'set',
      '$pct%',
    ]);
    if (res.exitCode == 0) return true;

    // Fallback: direct sysfs write when user has udev write permission.
    try {
      final live = await probe();
      if (!live.available) return false;
      final target = (level.clamp(0.0, 1.0) * live.maxBrightness).round().clamp(
        0,
        live.maxBrightness,
      );
      await File('$_sysfsLedsDir/${live.deviceName}/brightness').writeAsString(
        '$target\n',
      );
      return true;
    } on Object {
      return false;
    }
  }
}
