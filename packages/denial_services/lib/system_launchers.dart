/// Fire-and-forget system application launchers (Task Manager / System Monitor,
/// Terminal, File Manager) backed strictly by `detached_run.dart`.
library;

import 'dart:io';

import 'detached_run.dart';
import 'kit_requests.dart';
import 'wayland_display.dart' show WaylandDisplay;

Future<String?> _findFirstExecutable(List<String> candidates) async {
  final pathEnv = Platform.environment['PATH'] ?? '/usr/local/bin:/usr/bin:/bin';
  final dirs = pathEnv
      .split(':')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList(growable: false);
  for (final raw in candidates) {
    final name = raw.trim();
    if (name.isEmpty) continue;
    if (name.contains('/')) {
      if (await File(name).exists()) return name;
      continue;
    }
    for (final dir in dirs) {
      final candidate = '$dir/$name';
      final file = File(candidate);
      if (await file.exists()) {
        try {
          final stat = await file.stat();
          if ((stat.mode & 0x49) != 0) return candidate;
        } on Object {
          return candidate;
        }
      }
    }
  }
  return null;
}

/// Candidate GUI system monitor binaries checked in order.
const List<String> kSystemMonitorGuiCandidates = <String>[
  'missioncenter',
  'gnome-system-monitor',
  'plasma-systemmonitor',
  'xfce4-taskmanager',
  'lxqt-taskmanager',
  'mate-system-monitor',
  'ksysguard',
];

/// Candidate terminal emulators checked in order after `$TERMINAL`.
const List<String> kSystemTerminalCandidates = <String>[
  'ghostty',
  'kitty',
  'foot',
  'alacritty',
  'wezterm',
  'gnome-terminal',
  'konsole',
  'xfce4-terminal',
  'tilix',
  'xterm',
];

/// Parses a command string (such as `$TERMINAL="kitty --single-instance"`) into
/// an executable and optional prefix arguments, respecting simple quotes.
({String executable, List<String> args})? parseCommandLine(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final tokens = <String>[];
  final buf = StringBuffer();
  String? quote;
  for (var i = 0; i < trimmed.length; i++) {
    final ch = trimmed[i];
    if (quote != null) {
      if (ch == quote) {
        quote = null;
      } else if (ch == r'\' && quote == '"' && i + 1 < trimmed.length) {
        buf.write(trimmed[++i]);
      } else {
        buf.write(ch);
      }
    } else if (ch == '"' || ch == "'") {
      quote = ch;
    } else if (ch == ' ' || ch == '\t') {
      if (buf.isNotEmpty) {
        tokens.add(buf.toString());
        buf.clear();
      }
    } else {
      buf.write(ch);
    }
  }
  if (buf.isNotEmpty) tokens.add(buf.toString());
  if (tokens.isEmpty) return null;
  return (executable: tokens.first, args: tokens.sublist(1));
}

Future<({String executable, List<String> prefixArgs})?> _resolveSystemTerminal() async {
  final envTerm = Platform.environment['TERMINAL']?.trim();
  if (envTerm != null && envTerm.isNotEmpty) {
    final parsed = parseCommandLine(envTerm);
    if (parsed != null) {
      final resolved = await _findFirstExecutable(<String>[parsed.executable]);
      if (resolved != null) {
        return (executable: resolved, prefixArgs: parsed.args);
      }
    }
  }
  final fallback = await _findFirstExecutable(kSystemTerminalCandidates);
  if (fallback == null) return null;
  return (executable: fallback, prefixArgs: const <String>[]);
}

/// Launches an installed graphical system monitor, or falls back to `btop` /
/// `htop` inside the detected terminal emulator, or finally opens the shell's
/// System Settings / Vitals hub.
Future<bool> launchSystemTaskManager({int? monitorId}) async {
  final gui = await _findFirstExecutable(kSystemMonitorGuiCandidates);
  if (gui != null) {
    return spawnDetachedFireAndForget(gui, const <String>[]);
  }
  final term = await _resolveSystemTerminal();
  final tui = await _findFirstExecutable(const <String>['btop', 'htop', 'top']);
  if (term != null && tui != null) {
    final args = <String>[
      ...term.prefixArgs,
      ..._terminalExecArgs(term.executable, tui),
    ];
    return spawnDetachedFireAndForget(term.executable, args);
  }
  KitRequests.send(KitRequests.settings, monitorId: monitorId);
  return false;
}

/// Resolves the first available terminal emulator binary on `PATH`.
Future<String?> findSystemTerminal() async {
  final resolved = await _resolveSystemTerminal();
  return resolved?.executable;
}

List<String> _terminalExecArgs(String termPath, String command) {
  final base = termPath.split('/').last.toLowerCase();
  return switch (base) {
    'gnome-terminal' => <String>['--', command],
    'wezterm' => <String>['start', '--', command],
    'foot' => <String>[command],
    _ => <String>['-e', command],
  };
}

List<String> _terminalExecArgv(String termPath, List<String> argv) {
  final base = termPath.split('/').last.toLowerCase();
  return switch (base) {
    'gnome-terminal' => <String>['--', ...argv],
    'wezterm' => <String>['start', '--', ...argv],
    'foot' => <String>[...argv],
    _ => <String>['-e', ...argv],
  };
}

/// Launches [argv] inside the user's detected terminal emulator (optionally
/// setting [workingDirectory]).
Future<bool> launchCommandInTerminal(
  List<String> argv, {
  String? workingDirectory,
}) async {
  if (argv.isEmpty) return false;
  final term = await _resolveSystemTerminal();
  if (term == null) return false;
  final env = WaylandDisplay.openerEnvironment();
  final cleanDir = workingDirectory?.trim() ?? '';
  final cwdArgs = cleanDir.startsWith('/')
      ? terminalWorkingDirArgs(term.executable, cleanDir)
      : const <String>[];
  return spawnDetachedFireAndForget(
    term.executable,
    <String>[
      ...term.prefixArgs,
      ...cwdArgs,
      ..._terminalExecArgv(term.executable, argv),
    ],
    environment: env,
  );
}

/// Launches the user's default terminal emulator.
Future<bool> launchSystemTerminal() async {
  final term = await _resolveSystemTerminal();
  if (term == null) return false;
  return spawnDetachedFireAndForget(term.executable, term.prefixArgs);
}

/// Builds working-directory flags for a detected terminal binary.
List<String> terminalWorkingDirArgs(String termPath, String dirPath) {
  final base = termPath.split('/').last.toLowerCase();
  return switch (base) {
    'ghostty' ||
    'foot' ||
    'alacritty' ||
    'gnome-terminal' ||
    'xfce4-terminal' ||
    'tilix' => <String>['--working-directory=$dirPath'],
    'kitty' => <String>['--directory=$dirPath'],
    'wezterm' => <String>['start', '--cwd', dirPath],
    'konsole' => <String>['--workdir', dirPath],
    _ => const <String>[],
  };
}

/// Launches the user's default terminal emulator opened at [dirPath].
Future<bool> launchSystemTerminalInDirectory(String dirPath) async {
  final clean = dirPath.trim();
  if (clean.isEmpty || !clean.startsWith('/')) return launchSystemTerminal();
  final term = await _resolveSystemTerminal();
  if (term == null) return false;
  final env = WaylandDisplay.openerEnvironment();
  final cwdArgs = terminalWorkingDirArgs(term.executable, clean);
  if (cwdArgs.isNotEmpty) {
    return spawnDetachedFireAndForget(
      term.executable,
      <String>[...term.prefixArgs, ...cwdArgs],
      environment: env,
    );
  }
  return spawnDetachedFireAndForget(
    'sh',
    <String>[
      '-c',
      r'cd "$1" && shift && exec "$@"',
      '_',
      clean,
      term.executable,
      ...term.prefixArgs,
    ],
    environment: env,
  );
}

/// Opens the user's home directory in the default file manager.
Future<bool> launchSystemFileManager() async {
  final home = Platform.environment['HOME'] ?? '/';
  final xdg = await _findFirstExecutable(const <String>['xdg-open', 'gio']);
  if (xdg != null) {
    final base = xdg.split('/').last;
    if (base == 'gio') {
      return spawnDetachedFireAndForget(xdg, <String>['open', home]);
    }
    return spawnDetachedFireAndForget(xdg, <String>[home]);
  }
  final fm = await _findFirstExecutable(const <String>[
    'nautilus',
    'dolphin',
    'thunar',
    'nemo',
    'pcmanfm',
    'pcmanfm-qt',
  ]);
  if (fm == null) return false;
  return spawnDetachedFireAndForget(fm, <String>[home]);
}

/// Opens an external `http://` or `https://` URI (such as a Wi-Fi captive
/// portal sign-in page) in the user's default browser.
Future<bool> launchExternalUri(String rawUri) async {
  final trimmed = rawUri.trim();
  final parsed = Uri.tryParse(trimmed);
  if (parsed == null ||
      (parsed.scheme != 'http' && parsed.scheme != 'https') ||
      parsed.host.isEmpty) {
    return false;
  }
  final env = WaylandDisplay.openerEnvironment();
  final xdg = await _findFirstExecutable(const <String>['xdg-open', 'gio']);
  if (xdg == null) return false;
  final base = xdg.split('/').last;
  if (base == 'gio') {
    return spawnDetachedFireAndForget(
      xdg,
      <String>['open', trimmed],
      environment: env,
    );
  }
  return spawnDetachedFireAndForget(
    xdg,
    <String>[trimmed],
    environment: env,
  );
}
