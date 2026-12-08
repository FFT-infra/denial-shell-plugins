/// Zero-idle dynamic/video wallpaper backend handshake protocol inspired by
/// `bintis/calico` (`start`, `stop`, `apply`, `resume`, `media`, `ready`,
/// `state`).
///
/// When disabled (`enabled == false`), the controller spawns zero background
/// processes, installs zero timers, and holds zero filesystem watchers.
library;

import 'dart:convert';
import 'dart:io';

/// Lifecycle commands emitted to an external dynamic wallpaper plugin backend.
enum DynamicWallpaperCommand {
  start,
  stop,
  apply,
  resume,
  media;

  static DynamicWallpaperCommand? tryParse(Object? raw) {
    final s = raw?.toString().trim().toLowerCase() ?? '';
    for (final cmd in values) {
      if (cmd.name == s) return cmd;
    }
    return null;
  }
}

/// Snapshot reported by the backend's `state` file.
class DynamicWallpaperState {
  const DynamicWallpaperState({
    this.enabled = false,
    this.ready = false,
    this.running = false,
    this.mediaPath = '',
    this.dominantColorHex,
    this.backendId = '',
    this.updatedAtMs = 0,
  });

  final bool enabled;
  final bool ready;
  final bool running;
  final String mediaPath;
  final String? dominantColorHex;
  final String backendId;
  final int updatedAtMs;

  static const DynamicWallpaperState disabled = DynamicWallpaperState();

  Map<String, Object?> toJson() => <String, Object?>{
    'enabled': enabled,
    'ready': ready,
    'running': running,
    if (mediaPath.isNotEmpty) 'mediaPath': mediaPath,
    if (dominantColorHex != null && dominantColorHex!.isNotEmpty)
      'dominantColorHex': dominantColorHex,
    if (backendId.isNotEmpty) 'backendId': backendId,
    if (updatedAtMs > 0) 'updatedAtMs': updatedAtMs,
  };

  static DynamicWallpaperState fromJson(Object? raw) {
    if (raw is! Map) return DynamicWallpaperState.disabled;
    return DynamicWallpaperState(
      enabled: raw['enabled'] == true,
      ready: raw['ready'] == true,
      running: raw['running'] == true,
      mediaPath: raw['mediaPath']?.toString().trim() ?? '',
      dominantColorHex: raw['dominantColorHex']?.toString().trim(),
      backendId: raw['backendId']?.toString().trim() ?? '',
      updatedAtMs: (raw['updatedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

/// File-based handshake coordinator for external dynamic wallpaper plugins.
///
/// Protocol layout inside [runtimeDir] (default:
/// `$XDG_RUNTIME_DIR/denial-wallpaper`):
/// - `wallpaper.start`, `wallpaper.stop`, `wallpaper.apply`, `wallpaper.resume`,
///   `wallpaper.media`: atomic command signal files written by the shell.
/// - `wallpaper.ready`: presence indicates backend initialized.
/// - `wallpaper.state`: JSON status written by backend (including optional
///   `dominantColorHex` for theme synchronization).
class DynamicWallpaperProtocol {
  DynamicWallpaperProtocol({
    Directory? runtimeDir,
    Map<String, String>? environment,
    DateTime Function()? clock,
  }) : _explicitDir = runtimeDir,
       _env = environment,
       _clock = clock ?? DateTime.now;

  final Directory? _explicitDir;
  final Map<String, String>? _env;
  final DateTime Function() _clock;

  bool _enabled = false;
  bool get enabled => _enabled;

  Directory get runtimeDir {
    final explicit = _explicitDir;
    if (explicit != null) return explicit;
    final env = _env ?? Platform.environment;
    final xdg = env['XDG_RUNTIME_DIR']?.trim();
    if (xdg != null && xdg.startsWith('/')) {
      return Directory('$xdg/denial-wallpaper');
    }
    return Directory('${Directory.systemTemp.path}/denial-wallpaper');
  }

  File signalFile(String name) => File('${runtimeDir.path}/wallpaper.$name');

  /// Enables or disables the protocol. Disabling immediately emits `stop` (only
  /// if previously active or ready) and removes stale signal files without
  /// leaving any process or watcher behind.
  Future<void> setEnabled(bool nextEnabled) async {
    if (_enabled == nextEnabled) return;
    _enabled = nextEnabled;
    if (!nextEnabled) {
      if (await runtimeDir.exists()) {
        await _writeSignalAtomic(
          signalFile('stop'),
          jsonEncode(<String, Object?>{
            'command': 'stop',
            'ts': _clock().millisecondsSinceEpoch,
          }),
        );
        for (final stale in const <String>['start', 'apply', 'resume', 'ready']) {
          final f = signalFile(stale);
          if (await f.exists()) {
            try {
              await f.delete();
            } on FileSystemException {
              // Ignore concurrent removal by backend.
            }
          }
        }
      }
      return;
    }
    await emit(DynamicWallpaperCommand.start);
  }

  /// Emits one handshake command atomically when [enabled] is true (or always
  /// allows `stop`). Returns `false` and performs zero I/O when disabled.
  Future<bool> emit(
    DynamicWallpaperCommand command, {
    Map<String, Object?> payload = const <String, Object?>{},
  }) async {
    if (!_enabled && command != DynamicWallpaperCommand.stop) {
      return false;
    }
    await runtimeDir.create(recursive: true);
    final body = jsonEncode(<String, Object?>{
      'command': command.name,
      'ts': _clock().millisecondsSinceEpoch,
      ...payload,
    });
    await _writeSignalAtomic(signalFile(command.name), '$body\n');
    return true;
  }

  /// Reads current backend readiness and JSON state. Returns
  /// [DynamicWallpaperState.disabled] with zero filesystem I/O when disabled.
  Future<DynamicWallpaperState> readState() async {
    if (!_enabled) return DynamicWallpaperState.disabled;
    final ready = await signalFile('ready').exists();
    final stateFile = signalFile('state');
    if (!await stateFile.exists()) {
      return DynamicWallpaperState(enabled: true, ready: ready, running: ready);
    }
    try {
      final decoded = jsonDecode(await stateFile.readAsString());
      final parsed = DynamicWallpaperState.fromJson(decoded);
      return DynamicWallpaperState(
        enabled: true,
        ready: ready || parsed.ready,
        running: parsed.running || ready,
        mediaPath: parsed.mediaPath,
        dominantColorHex: parsed.dominantColorHex,
        backendId: parsed.backendId,
        updatedAtMs: parsed.updatedAtMs,
      );
    } on Object {
      return DynamicWallpaperState(enabled: true, ready: ready, running: ready);
    }
  }

  Future<void> _writeSignalAtomic(File target, String content) async {
    final tmp = File('${target.path}.$pid.tmp');
    try {
      await tmp.writeAsString(content, flush: true);
      await tmp.rename(target.path);
    } finally {
      if (await tmp.exists()) {
        try {
          await tmp.delete();
        } on FileSystemException {
          // Ignore cleanup race.
        }
      }
    }
  }
}
