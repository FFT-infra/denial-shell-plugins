import 'dart:async';
import 'dart:io';

import 'detached_run.dart';
import 'shell_ui_sounds.dart';
import 'wayland_display.dart';

/// Metadata describing a completed screenshot capture saved on disk.
class ScreenshotCaptureEvent {
  const ScreenshotCaptureEvent({
    required this.path,
    required this.capturedAtMs,
    this.kind = 'region',
  });

  final String path;
  final int capturedAtMs;
  final String kind;
}

/// Pure-Dart observable holder for the latest screenshot capture event.
class ScreenCaptureNotifier {
  ScreenshotCaptureEvent? _value;
  final List<void Function()> _listeners = <void Function()>[];

  ScreenshotCaptureEvent? get value => _value;

  set value(ScreenshotCaptureEvent? next) {
    if (identical(_value, next)) return;
    _value = next;
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }
}

typedef ScreenToolRunner = Future<DetachedResult> Function(
  String executable,
  List<String> args,
);

/// Screenshot and colour-pick helpers.
///
/// Denial's own screenshot flow lives behind
/// `SystemActionsService.takeScreenshot`, which the compositor already
/// implements. A colour pick has no SDK surface, so this runs the standard
/// Wayland pair: `slurp -p` reports one point and `grim -g` grabs that single
/// pixel, which `magick` turns into a hex value and `wl-copy` puts on the
/// clipboard via atomic portal and pixel-sampling helpers.
abstract final class ScreenTools {
  /// Published whenever [captureRegion], [captureFull], or [captureDelayed]
  /// successfully writes a screenshot file.
  static final ScreenCaptureNotifier latestCapture = ScreenCaptureNotifier();

  static String formatScreenshotFilename(DateTime now) {
    String two(int v) => v.toString().padLeft(2, '0');
    return 'screenshot-${now.year}${two(now.month)}${two(now.day)}'
        '-${two(now.hour)}${two(now.minute)}${two(now.second)}.png';
  }

  static String resolveCaptureFilePath({
    Map<String, String>? env,
    DateTime Function()? clock,
  }) {
    final home = (env ?? Platform.environment)['HOME']?.trim() ?? '';
    final dir = home.isNotEmpty ? '$home/Pictures/Screenshots' : '/tmp';
    return '$dir/${formatScreenshotFilename((clock ?? DateTime.now)())}';
  }

  static Future<void> pickColor() async {
    const script =
        'p=\$(slurp -p) || exit 1; '
        'im=\$(command -v magick || command -v convert) || exit 1; '
        'hex=\$(grim -g "\$p" -t ppm - 2>/dev/null '
        '| "\$im" - -format "%[hex:p{0,0}]" info:-) || exit 1; '
        'printf "#%s" "\$hex" | wl-copy';
    await _run(script);
  }

  /// Captures a user-selected screen region, saves to ~/Pictures/Screenshots,
  /// copies the PNG to the Wayland clipboard, and updates [latestCapture].
  static Future<String?> captureRegion({
    ScreenToolRunner? runner,
    String? outputPath,
    DateTime Function()? clock,
  }) async {
    final path = outputPath ?? resolveCaptureFilePath(clock: clock);
    final dir = File(path).parent.path;
    final res = await (runner ?? _defaultRun)(
      'sh',
      <String>[
        '-c',
        'g=\$(slurp) || exit 1; '
            'mkdir -p "\$1" && grim -g "\$g" "\$2" && wl-copy -t image/png < "\$2"',
        '_',
        dir,
        path,
      ],
    );
    if (res.exitCode != 0) return null;
    latestCapture.value = ScreenshotCaptureEvent(
      path: path,
      capturedAtMs: (clock ?? DateTime.now)().millisecondsSinceEpoch,
      kind: 'region',
    );
    return path;
  }

  /// Captures the full screen, saves to ~/Pictures/Screenshots, copies the PNG
  /// to the Wayland clipboard, and updates [latestCapture].
  static Future<String?> captureFull({
    ScreenToolRunner? runner,
    String? outputPath,
    DateTime Function()? clock,
  }) async {
    final path = outputPath ?? resolveCaptureFilePath(clock: clock);
    final dir = File(path).parent.path;
    final res = await (runner ?? _defaultRun)(
      'sh',
      <String>[
        '-c',
        'mkdir -p "\$1" && grim "\$2" && wl-copy -t image/png < "\$2"',
        '_',
        dir,
        path,
      ],
    );
    if (res.exitCode != 0) return null;
    latestCapture.value = ScreenshotCaptureEvent(
      path: path,
      capturedAtMs: (clock ?? DateTime.now)().millisecondsSinceEpoch,
      kind: 'full',
    );
    return path;
  }

  /// Captures the full screen after [seconds] delay (clamped 1..15s) and
  /// updates [latestCapture].
  static Future<String?> captureDelayed(
    int seconds, {
    ScreenToolRunner? runner,
    String? outputPath,
    DateTime Function()? clock,
  }) async {
    final s = seconds.clamp(1, 15);
    final path = outputPath ?? resolveCaptureFilePath(clock: clock);
    final dir = File(path).parent.path;
    final res = await (runner ?? _defaultRun)(
      'sh',
      <String>[
        '-c',
        'sleep $s; mkdir -p "\$1" && grim "\$2" && wl-copy -t image/png < "\$2"',
        '_',
        dir,
        path,
      ],
    );
    if (res.exitCode != 0) return null;
    latestCapture.value = ScreenshotCaptureEvent(
      path: path,
      capturedAtMs: (clock ?? DateTime.now)().millisecondsSinceEpoch,
      kind: 'delayed',
    );
    return path;
  }

  static StreamSubscription<FileSystemEvent>? _compositorWatchSub;
  static Timer? _compositorWatchTimeout;

  /// Arms a short-lived (zero-idle) directory watcher on
  /// `~/Pictures/Screenshots` after triggering Denial's compositor
  /// `takeScreenshot()` so newly written PNG captures surface in
  /// [latestCapture] and trigger `ScreenshotFloatingCardHost`.
  static void watchCompositorScreenshot({
    Duration window = const Duration(seconds: 15),
    Directory? screenshotsDirectory,
    DateTime Function()? clock,
  }) {
    _compositorWatchSub?.cancel();
    _compositorWatchSub = null;
    _compositorWatchTimeout?.cancel();
    _compositorWatchTimeout = null;

    final dir = screenshotsDirectory ?? _defaultScreenshotsDirectory();
    if (dir == null || !dir.existsSync()) return;
    final armedAtMs = (clock ?? DateTime.now)().millisecondsSinceEpoch;
    try {
      _compositorWatchSub = dir
          .watch(events: FileSystemEvent.create | FileSystemEvent.move)
          .listen(
            (event) {
              final path = event.path;
              if (!path.toLowerCase().endsWith('.png')) return;
              final nowMs = (clock ?? DateTime.now)().millisecondsSinceEpoch;
              if (nowMs < armedAtMs) return;
              latestCapture.value = ScreenshotCaptureEvent(
                path: path,
                capturedAtMs: nowMs,
                kind: 'compositor',
              );
              ShellUiSounds.play(ShellSoundCue.screenshotShutter);
              _stopCompositorWatch();
            },
            onError: (_) => _stopCompositorWatch(),
            cancelOnError: true,
          );
      _compositorWatchTimeout = Timer(window, _stopCompositorWatch);
    } on FileSystemException {
      _stopCompositorWatch();
    }
  }

  static void _stopCompositorWatch() {
    _compositorWatchSub?.cancel();
    _compositorWatchSub = null;
    _compositorWatchTimeout?.cancel();
    _compositorWatchTimeout = null;
  }

  static Directory? _defaultScreenshotsDirectory() {
    final home = Platform.environment['HOME']?.trim() ?? '';
    if (home.isEmpty) return null;
    final shots = Directory('$home/Pictures/Screenshots');
    return shots.existsSync() ? shots : null;
  }

  static Future<bool> copyScreenshotToClipboard(String path) async =>
      (await _defaultRun('sh', <String>[
        '-c',
        'wl-copy -t image/png < "\$1"',
        '_',
        path,
      ])).exitCode ==
      0;

  static Future<bool> openScreenshot(String path) async =>
      (await _defaultRun('xdg-open', <String>[path])).exitCode == 0;

  static Future<bool> revealScreenshotFolder(String path) async =>
      (await _defaultRun(
        'xdg-open',
        <String>[File(path).parent.path],
      )).exitCode ==
      0;

  static Future<bool> trashScreenshot(String path) async =>
      (await _defaultRun('gio', <String>['trash', path])).exitCode == 0;

  static Future<DetachedResult> _defaultRun(
    String executable,
    List<String> args,
  ) => runDetached(
    executable,
    args,
    environment: WaylandDisplay.openerEnvironment(),
    timeout: const Duration(seconds: 25),
  );

  static Future<void> _run(String script) async {
    await runDetached(
      'sh',
      <String>['-c', script],
      environment: WaylandDisplay.openerEnvironment(),
    );
  }
}
