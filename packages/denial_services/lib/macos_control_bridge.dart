import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'detached_run.dart';

/// Pure-Dart bridge to Denial's `denial_stage` plugin (`Stage Manager`).
///
/// Reads/writes `$XDG_CONFIG_HOME/denial/plugins/denial_stage.json` and writes
/// live `'on'` / `'off'` commands to `denial_stage.debug` when present.
class StageManagerBridge {
  StageManagerBridge({String? configRoot}) : _configRoot = configRoot;

  final String? _configRoot;

  static final StageManagerBridge instance = StageManagerBridge();

  String? _resolveRoot() {
    if (_configRoot != null && _configRoot.isNotEmpty) return _configRoot;
    final configured = Platform.environment['XDG_CONFIG_HOME'];
    if (configured != null && configured.startsWith('/')) return configured;
    final home = Platform.environment['HOME'];
    if (home != null && home.startsWith('/')) return '$home/.config';
    return null;
  }

  File? get stateFile {
    final root = _resolveRoot();
    return root == null ? null : File('$root/denial/plugins/denial_stage.json');
  }

  File? get debugCommandFile {
    final root = _resolveRoot();
    return root == null
        ? null
        : File('$root/denial/plugins/denial_stage.debug');
  }

  /// Reads whether Stage Manager is currently enabled (defaults to `false` if
  /// not configured yet).
  Future<bool> readEnabled() async {
    final file = stateFile;
    if (file == null || !file.existsSync()) return false;
    try {
      final raw = jsonDecode(await file.readAsString());
      if (raw is Map && raw['enabled'] is bool) {
        return raw['enabled'] as bool;
      }
    } on Object {
      // Ignore malformed JSON.
    }
    return false;
  }

  /// Toggles or sets Stage Manager enabled state, updating both the persisted
  /// JSON state and the live `.debug` command channel if active.
  Future<bool> setEnabled(bool enabled) async {
    final file = stateFile;
    if (file == null) return false;
    try {
      await file.parent.create(recursive: true);
      Map<String, Object?> payload = <String, Object?>{'schema': 1};
      if (file.existsSync()) {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map) {
          payload = decoded.cast<String, Object?>();
        }
      }
      payload['schema'] = payload['schema'] ?? 1;
      payload['enabled'] = enabled;
      await file.writeAsString(jsonEncode(payload));

      final dbg = debugCommandFile;
      if (dbg != null && dbg.existsSync()) {
        await dbg.writeAsString(enabled ? 'on\n' : 'off\n');
      }
      return true;
    } on Object {
      return false;
    }
  }
}

/// Pure-Dart helper launching LocalSend as macOS AirDrop equivalent on Linux.
class AirDropBridge {
  AirDropBridge._();

  static const List<String> _binaryCandidates = <String>[
    'localsend_app',
    'localsend',
  ];

  static const List<String> _desktopIds = <String>[
    'org.localsend.localsend_app',
    'localsend_app',
    'localsend',
  ];

  /// Returns whether a LocalSend binary or desktop entry is installed locally.
  static bool isInstalled() {
    for (final bin in _binaryCandidates) {
      for (final dir in const <String>['/usr/bin', '/usr/local/bin', '/bin']) {
        if (File('$dir/$bin').existsSync()) return true;
      }
    }
    final home = Platform.environment['HOME'] ?? '';
    final appDirs = <String>[
      '/usr/share/applications',
      '/usr/local/share/applications',
      if (home.isNotEmpty) '$home/.local/share/applications',
      '/var/lib/flatpak/exports/share/applications',
      if (home.isNotEmpty) '$home/.local/share/flatpak/exports/share/applications',
    ];
    for (final dir in appDirs) {
      for (final id in _desktopIds) {
        if (File('$dir/$id.desktop').existsSync()) return true;
      }
    }
    return false;
  }

  /// Launches LocalSend (native binary -> `gtk-launch` -> flatpak fallback).
  static Future<bool> launch() async {
    for (final bin in _binaryCandidates) {
      final probe = await runDetached('which', <String>[bin]);
      if (probe.exitCode == 0 && probe.stdout.trim().isNotEmpty) {
        await spawnDetachedFireAndForget(bin, const <String>[]);
        return true;
      }
    }
    for (final id in _desktopIds) {
      final res = await runDetached('gtk-launch', <String>[id]);
      if (res.exitCode == 0) return true;
    }
    final flatpak = await runDetached('flatpak', const <String>[
      'info',
      'org.localsend.localsend_app',
    ]);
    if (flatpak.exitCode == 0) {
      await spawnDetachedFireAndForget('flatpak', const <String>[
        'run',
        'org.localsend.localsend_app',
      ]);
      return true;
    }
    return false;
  }
}
