import 'dart:io';

/// Discovers the active Wayland display socket for child processes spawned from
/// `deniald`.
///
/// The compositor creates `wayland-N` inside `XDG_RUNTIME_DIR` without putting
/// `WAYLAND_DISPLAY` into its own environment, so detached CLI helpers
/// (`slurp`, `grim`, `wl-copy`, `xdg-open`, `gio`) fail unless the socket name
/// is resolved and injected.
abstract final class WaylandDisplay {
  static final RegExp _socketPattern = RegExp(r'^wayland-(\d+)$');

  /// Returns `WAYLAND_DISPLAY` from [env] when already set, otherwise scans
  /// [runtimeDir] (or `XDG_RUNTIME_DIR`) and returns the highest-numbered
  /// `wayland-N` socket.
  static String? discoverWaylandDisplay({
    Map<String, String>? env,
    String? runtimeDir,
  }) {
    final environment = env ?? Platform.environment;
    final configured = environment['WAYLAND_DISPLAY'];
    if (configured != null && configured.isNotEmpty) return configured;
    final directory = runtimeDir ?? environment['XDG_RUNTIME_DIR'];
    if (directory == null || !directory.startsWith('/')) return null;
    var best = 0;
    var found = false;
    try {
      for (final entity in Directory(directory).listSync(followLinks: false)) {
        final match = _socketPattern.firstMatch(entity.path.split('/').last);
        if (match == null) continue;
        final index = int.parse(match.group(1)!);
        if (!found || index > best) {
          best = index;
          found = true;
        }
      }
    } on FileSystemException {
      return null;
    }
    return found ? 'wayland-$best' : null;
  }

  /// Environment overrides for spawned Wayland tools and openers: injects
  /// `WAYLAND_DISPLAY` only when missing from [env] and a socket exists.
  static Map<String, String> openerEnvironment({
    Map<String, String>? env,
    String? runtimeDir,
  }) {
    final display = discoverWaylandDisplay(env: env, runtimeDir: runtimeDir);
    if (display == null) return const <String, String>{};
    final environment = env ?? Platform.environment;
    if (environment['WAYLAND_DISPLAY'] == display) {
      return const <String, String>{};
    }
    return <String, String>{'WAYLAND_DISPLAY': display};
  }
}
