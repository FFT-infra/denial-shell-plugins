/// Pure-Dart Fcitx5 / IBus IM & Linux keyboard LED (`capslock`/`numlock`) probe
/// plus event-driven DBus monitor avoiding high-frequency process polling.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'detached_run.dart';

/// Immutable snapshot of keyboard lock LEDs and input method status.
class KeyboardImeStatus {
  const KeyboardImeStatus({
    this.fcitxAvailable = false,
    this.ibusAvailable = false,
    this.imeBackend = 'none',
    this.imActive = false,
    this.imName = '',
    this.capsLock = false,
    this.numLock = false,
  });

  final bool fcitxAvailable;
  final bool ibusAvailable;

  /// Active IME backend: `'fcitx5'`, `'ibus'`, or `'none'`.
  final String imeBackend;
  final bool imActive;
  final String imName;
  final bool capsLock;
  final bool numLock;

  bool get imeAvailable => fcitxAvailable || ibusAvailable;
}

/// Runner signature for pure-Dart unit testing of IME probing/switching.
typedef KeyboardImeRunner =
    Future<DetachedResult> Function(
      String program,
      List<String> arguments, {
      Duration? timeout,
      int? maxOutputBytes,
    });

Future<DetachedResult> _defaultImeRunner(
  String program,
  List<String> arguments, {
  Duration? timeout,
  int? maxOutputBytes,
}) => runDetached(
  program,
  arguments,
  timeout: timeout,
  maxOutputBytes: maxOutputBytes,
);

/// Parses `ibus engine` stdout into active IME state and normalized engine name.
///
/// Direct XKB keyboard engines (e.g. `xkb:us::eng`) report `imActive: false`
/// while CJK/rich IME engines (e.g. `libpinyin`, `rime`, `mozc`) report
/// `imActive: true`.
({bool available, bool imActive, String imName}) parseIbusEngineOutput(
  String stdout,
) {
  final name = stdout.trim().split('\n').first.trim();
  if (name.isEmpty) {
    return (available: false, imActive: false, imName: '');
  }
  final lower = name.toLowerCase();
  final isDirectXkb = lower.startsWith('xkb:');
  return (available: true, imActive: !isDirectXkb, imName: name);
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

/// Probes Fcitx5 first (`fcitx5-remote`), falling back cleanly to IBus
/// (`ibus engine`) when Fcitx5 is unavailable, alongside sysfs LED flags.
Future<KeyboardImeStatus> probeKeyboardIme({
  Directory? ledsRoot,
  KeyboardImeRunner? runner,
}) async {
  final exec = runner ?? _defaultImeRunner;
  final leds = readKeyboardLedStates(ledsRoot: ledsRoot);
  final statusRes = await exec(
    'fcitx5-remote',
    const <String>[],
    timeout: const Duration(milliseconds: 800),
    maxOutputBytes: 4096,
  );
  if (statusRes.exitCode == 0) {
    final stateNum = int.tryParse(statusRes.stdout.trim()) ?? 0;
    if (stateNum > 0) {
      final nameRes = await exec(
        'fcitx5-remote',
        const <String>['-n'],
        timeout: const Duration(milliseconds: 800),
        maxOutputBytes: 4096,
      );
      final imName = nameRes.exitCode == 0 ? nameRes.stdout.trim() : '';
      return KeyboardImeStatus(
        fcitxAvailable: true,
        ibusAvailable: false,
        imeBackend: 'fcitx5',
        imActive: stateNum == 2,
        imName: imName,
        capsLock: leds.capsLock,
        numLock: leds.numLock,
      );
    }
  }

  final ibusRes = await exec(
    'ibus',
    const <String>['engine'],
    timeout: const Duration(milliseconds: 800),
    maxOutputBytes: 4096,
  );
  if (ibusRes.exitCode == 0) {
    final parsed = parseIbusEngineOutput(ibusRes.stdout);
    if (parsed.available) {
      return KeyboardImeStatus(
        fcitxAvailable: false,
        ibusAvailable: true,
        imeBackend: 'ibus',
        imActive: parsed.imActive,
        imName: parsed.imName,
        capsLock: leds.capsLock,
        numLock: leds.numLock,
      );
    }
  }

  return KeyboardImeStatus(
    fcitxAvailable: false,
    ibusAvailable: false,
    imeBackend: 'none',
    capsLock: leds.capsLock,
    numLock: leds.numLock,
  );
}

String _lastIbusNonXkbEngine = '';

/// Toggles or sets active input method via `fcitx5-remote`, falling back to
/// `ibus engine` when Fcitx5 is not installed or running.
Future<bool> toggleFcitx5Im({
  bool? active,
  KeyboardImeRunner? runner,
}) async {
  final exec = runner ?? _defaultImeRunner;
  final flag = active == null ? '-t' : (active ? '-o' : '-c');
  final res = await exec(
    'fcitx5-remote',
    <String>[flag],
    timeout: const Duration(milliseconds: 1000),
  );
  if (res.exitCode == 0) return true;

  // Fallback: IBus engine toggle between XKB direct layout and active CJK engine.
  final curRes = await exec(
    'ibus',
    const <String>['engine'],
    timeout: const Duration(milliseconds: 800),
    maxOutputBytes: 4096,
  );
  if (curRes.exitCode != 0) return false;
  final parsed = parseIbusEngineOutput(curRes.stdout);
  if (!parsed.available) return false;

  if (parsed.imActive) {
    _lastIbusNonXkbEngine = parsed.imName;
  }
  final wantActive = active ?? !parsed.imActive;
  if (!wantActive) {
    final off = await exec(
      'ibus',
      const <String>['engine', 'xkb:us::eng'],
      timeout: const Duration(milliseconds: 1000),
    );
    return off.exitCode == 0;
  }

  var target = _lastIbusNonXkbEngine;
  if (target.isEmpty) {
    final listRes = await exec(
      'ibus',
      const <String>['list-engine', '--name-only'],
      timeout: const Duration(milliseconds: 1000),
      maxOutputBytes: 32 * 1024,
    );
    if (listRes.exitCode == 0) {
      for (final raw in listRes.stdout.split('\n')) {
        final cand = raw.trim();
        if (cand.isEmpty || cand.startsWith('xkb:')) continue;
        target = cand;
        break;
      }
    }
  }
  if (target.isEmpty) return false;
  final on = await exec(
    'ibus',
    <String>['engine', target],
    timeout: const Duration(milliseconds: 1000),
  );
  if (on.exitCode == 0) {
    _lastIbusNonXkbEngine = target;
    return true;
  }
  return false;
}

/// Alias for [toggleFcitx5Im] reflecting Fcitx5 + IBus dual support.
Future<bool> toggleInputMethod({
  bool? active,
  KeyboardImeRunner? runner,
}) => toggleFcitx5Im(active: active, runner: runner);

/// Event-driven session DBus monitor for Fcitx5 and IBus state changes.
///
/// Uses `startTethered` (via `detached_run.dart`) to watch Fcitx5/IBus DBus
/// signals with zero high-frequency subprocess polling. When DBus monitoring is
/// unavailable, callers fall back to a slow periodic poll instead of 2s loops.
class KeyboardImeEventMonitor {
  KeyboardImeEventMonitor({
    required this.onEvent,
    this.debounce = const Duration(milliseconds: 120),
    this.onAvailabilityChanged,
  });

  final void Function() onEvent;
  final Duration debounce;
  final void Function(bool active)? onAvailabilityChanged;

  Process? _proc;
  StreamSubscription<String>? _stdoutSub;
  Timer? _debounceTimer;
  bool _disposed = false;
  bool _active = false;

  bool get isActive => _active;

  /// Starts watching session DBus signals for Fcitx5 and IBus.
  Future<bool> start() async {
    if (_disposed || _proc != null) return _active;
    final candidates = <List<String>>[
      const <String>[
        'dbus-monitor',
        '--session',
        "type='signal',interface='org.fcitx.Fcitx.Controller1'",
        "type='signal',interface='org.freedesktop.IBus'",
        "type='signal',interface='org.freedesktop.DBus.Properties',path='/controller'",
      ],
      const <String>[
        'gdbus',
        'monitor',
        '--session',
        '--dest',
        'org.fcitx.Fcitx5',
      ],
    ];

    String? resolveBinary(String name) {
      final rawPath = Platform.environment['PATH'] ?? '';
      for (final dir in <String>[
        for (final entry in rawPath.split(':'))
          if (entry.trim().isNotEmpty) entry.trim(),
        '/usr/bin',
        '/bin',
      ]) {
        final candidate = '$dir/$name';
        try {
          if (File(candidate).existsSync()) return candidate;
        } on FileSystemException {
          // Ignore unreadable PATH directory.
        }
      }
      return null;
    }

    for (final cmd in candidates) {
      if (_disposed) return false;
      final resolved = resolveBinary(cmd.first);
      if (resolved == null) continue;
      try {
        final proc = await startTethered(<String>[resolved, ...cmd.skip(1)]);
        if (_disposed) {
          stopTethered(proc);
          return false;
        }
        _proc = proc;
        _setActive(true);
        proc.stderr.drain<void>().catchError((_) {});
        _stdoutSub = proc.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen(
              _onSignalLine,
              onError: (_) => _handleExit(),
              onDone: _handleExit,
              cancelOnError: true,
            );
        return true;
      } on Object {
        // Try next candidate.
      }
    }
    _setActive(false);
    return false;
  }

  void _onSignalLine(String line) {
    if (_disposed) return;
    final l = line.trim();
    if (l.isEmpty || l.startsWith('signal time=') == false && !l.contains('Fcitx') && !l.contains('IBus') && !l.contains('InputMethod')) {
      return;
    }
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
    onAvailabilityChanged?.call(next);
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    unawaited(_stdoutSub?.cancel());
    _stdoutSub = null;
    final proc = _proc;
    _proc = null;
    if (proc != null) {
      stopTethered(proc);
    }
    _active = false;
  }
}
