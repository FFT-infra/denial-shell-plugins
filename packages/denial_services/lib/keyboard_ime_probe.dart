/// Pure-Dart Fcitx5 IM & Linux keyboard LED (`capslock`/`numlock`) probe.
library;

import 'dart:io';

import 'detached_run.dart';

/// Immutable snapshot of keyboard lock LEDs and input method status.
class KeyboardImeStatus {
  const KeyboardImeStatus({
    this.fcitxAvailable = false,
    this.imActive = false,
    this.imName = '',
    this.capsLock = false,
    this.numLock = false,
  });

  final bool fcitxAvailable;
  final bool imActive;
  final String imName;
  final bool capsLock;
  final bool numLock;
}

/// Reads sysfs keyboard LED brightness flags (`*::capslock` and `*::numlock`)
/// under [ledsRoot] (default `/sys/class/leds`).
({bool capsLock, bool numLock}) readKeyboardLedStates({
  Directory? ledsRoot,
}) {
  final dir = ledsRoot ?? Directory('/sys/class/leds');
  var caps = false;
  var numLock = false;
  if (!dir.existsSync()) return (capsLock: false, numLock: false);
  try {
    for (final entry in dir.listSync(followLinks: false)) {
      if (entry is! Directory && entry is! Link) continue;
      final name = entry.path.split('/').last.toLowerCase();
      final isCaps = name.endsWith('::capslock') || name.contains('capslock');
      final isNum = name.endsWith('::numlock') || name.contains('numlock');
      if (!isCaps && !isNum) continue;
      final bright = File('${entry.path}/brightness');
      if (!bright.existsSync()) continue;
      final raw = int.tryParse(bright.readAsStringSync().trim()) ?? 0;
      if (isCaps && raw > 0) caps = true;
      if (isNum && raw > 0) numLock = true;
    }
  } on FileSystemException {
    // Sysfs access failed or raced with USB hotplug.
  }
  return (capsLock: caps, numLock: numLock);
}

/// Probes Fcitx5 status (`fcitx5-remote` & `fcitx5-remote -n`) and sysfs LEDs
/// safely via [runDetached].
Future<KeyboardImeStatus> probeKeyboardIme({Directory? ledsRoot}) async {
  final leds = readKeyboardLedStates(ledsRoot: ledsRoot);
  final statusRes = await runDetached(
    'fcitx5-remote',
    const <String>[],
    timeout: const Duration(milliseconds: 800),
    maxOutputBytes: 4096,
  );
  if (statusRes.exitCode != 0) {
    return KeyboardImeStatus(
      fcitxAvailable: false,
      capsLock: leds.capsLock,
      numLock: leds.numLock,
    );
  }
  final stateNum = int.tryParse(statusRes.stdout.trim()) ?? 0;
  final nameRes = await runDetached(
    'fcitx5-remote',
    const <String>['-n'],
    timeout: const Duration(milliseconds: 800),
    maxOutputBytes: 4096,
  );
  final imName = nameRes.exitCode == 0 ? nameRes.stdout.trim() : '';
  return KeyboardImeStatus(
    fcitxAvailable: stateNum > 0,
    imActive: stateNum == 2,
    imName: imName,
    capsLock: leds.capsLock,
    numLock: leds.numLock,
  );
}

/// Toggles or sets active Fcitx5 input method via `fcitx5-remote`.
Future<bool> toggleFcitx5Im({bool? active}) async {
  final flag = active == null ? '-t' : (active ? '-o' : '-c');
  final res = await runDetached(
    'fcitx5-remote',
    <String>[flag],
    timeout: const Duration(milliseconds: 1000),
  );
  return res.exitCode == 0;
}
