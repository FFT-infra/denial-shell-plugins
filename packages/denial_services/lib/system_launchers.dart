/// Fire-and-forget system application launchers (Task Manager / System Monitor,
/// Terminal, File Manager) backed strictly by `detached_run.dart`.
library;

import 'dart:io';

import 'detached_run.dart';
import 'kit_requests.dart';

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

/// Launches an installed graphical system monitor, or falls back to `btop` /
/// `htop` inside the detected terminal emulator, or finally opens the shell's
/// System Settings / Vitals hub.
Future<bool> launchSystemTaskManager({int? monitorId}) async {
  final gui = await _findFirstExecutable(kSystemMonitorGuiCandidates);
  if (gui != null) {
    return spawnDetachedFireAndForget(gui, const <String>[]);
  }
  final term = await findSystemTerminal();
  final tui = await _findFirstExecutable(const <String>['btop', 'htop', 'top']);
  if (term != null && tui != null) {
    final args = _terminalExecArgs(term, tui);
    return spawnDetachedFireAndForget(term, args);
  }
  KitRequests.send(KitRequests.settings, monitorId: monitorId);
  return false;
}

/// Resolves the first available terminal emulator binary on `PATH`.
Future<String?> findSystemTerminal() async {
  final envTerm = Platform.environment['TERMINAL']?.trim();
  return _findFirstExecutable(<String>[
    if (envTerm != null && envTerm.isNotEmpty) envTerm,
    ...kSystemTerminalCandidates,
  ]);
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

/// Launches the user's default terminal emulator.
Future<bool> launchSystemTerminal() async {
  final term = await findSystemTerminal();
  if (term == null) return false;
  return spawnDetachedFireAndForget(term, const <String>[]);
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
