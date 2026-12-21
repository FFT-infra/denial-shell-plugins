/// Script pack manifest (`package.json`) discovery and metadata model for
/// `<root>/shells/<id>/` and `<root>/extensions/<id>/`.
library;

import 'dart:convert';
import 'dart:io';

/// Execution role of a QuickJS script pack.
enum ScriptPackMode {
  /// Replaces the full desktop `ShellManifest` v1 when active.
  shell,

  /// Mounts additional surfaces onto any active desktop (`mac`, etc.) without
  /// replacing existing chrome.
  widget,

  /// Headless background data producer publishing `script.<id>.*` topics to
  /// `ShellDataBus`.
  service;

  static ScriptPackMode parse(
    Object? raw, {
    ScriptPackMode fallback = ScriptPackMode.widget,
  }) {
    if (raw is String) {
      switch (raw.trim().toLowerCase()) {
        case 'shell':
          return ScriptPackMode.shell;
        case 'widget':
        case 'overlay':
        case 'panel':
        case 'dashtab':
          return ScriptPackMode.widget;
        case 'service':
          return ScriptPackMode.service;
      }
    }
    return fallback;
  }
}

/// Custom action or global shortcut contributed by a script pack (`script.<id>.<verb>`).
class ScriptActionContribution {
  const ScriptActionContribution({
    required this.id,
    this.title = '',
    this.shortcut = '',
  });

  final String id;
  final String title;
  final String shortcut;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    if (title.isNotEmpty) 'title': title,
    if (shortcut.isNotEmpty) 'shortcut': shortcut,
  };
}

/// Declared extension capabilities (`contributes`) inside a script pack's `package.json`.
class ScriptPackContributions {
  const ScriptPackContributions({
    this.modes = const <String>{},
    this.service = false,
    this.launcherSource = false,
    this.launcherPrefix = '',
    this.panelSlots = const <String>[],
    this.dashTabs = const <String>[],
    this.actions = const <ScriptActionContribution>[],
  });

  /// Surface/capability keywords declared in `contributes.modes` or inferred.
  final Set<String> modes;
  final bool service;
  final bool launcherSource;
  final String launcherPrefix;
  final List<String> panelSlots;
  final List<String> dashTabs;
  final List<ScriptActionContribution> actions;

  bool get hasAnyCapability =>
      service ||
      launcherSource ||
      panelSlots.isNotEmpty ||
      dashTabs.isNotEmpty ||
      actions.isNotEmpty;

  Map<String, Object?> toJson() => <String, Object?>{
    'modes': modes.toList()..sort(),
    'service': service,
    'launcherSource': launcherSource,
    if (launcherPrefix.isNotEmpty) 'launcherPrefix': launcherPrefix,
    if (panelSlots.isNotEmpty) 'panels': panelSlots,
    if (dashTabs.isNotEmpty) 'dashTabs': dashTabs,
    if (actions.isNotEmpty)
      'actions': actions.map((a) => a.toJson()).toList(growable: false),
  };

  static ScriptPackContributions parse({
    required String packId,
    required ScriptPackMode primaryMode,
    required Map<String, Object?> pkg,
  }) {
    final contributes = pkg['contributes'] is Map
        ? Map<String, Object?>.from(pkg['contributes'] as Map)
        : const <String, Object?>{};
    final modes = <String>{primaryMode.name};
    void addModeList(Object? raw) {
      if (raw is List) {
        for (final item in raw) {
          if (item is String && item.trim().isNotEmpty) {
            modes.add(item.trim());
          }
        }
      }
    }

    addModeList(pkg['modes']);
    addModeList(contributes['modes']);

    final service =
        primaryMode == ScriptPackMode.service ||
        contributes['service'] == true ||
        pkg['service'] == true ||
        modes.contains('service');

    final launcherRaw = contributes['launcherSource'] ?? pkg['launcherSource'];
    final launcherSource =
        launcherRaw == true ||
        (launcherRaw is Map && launcherRaw['enabled'] != false);
    final launcherPrefix = launcherRaw is Map && launcherRaw['prefix'] is String
        ? (launcherRaw['prefix'] as String).trim()
        : '';

    final panelSlots = <String>[];
    for (final raw in <Object?>[contributes['panels'], contributes['panel']]) {
      if (raw is List) {
        for (final item in raw) {
          if (item is String && item.trim().isNotEmpty) {
            panelSlots.add(item.trim());
          }
        }
      } else if (raw is String && raw.trim().isNotEmpty) {
        panelSlots.add(raw.trim());
      }
    }

    final dashTabs = <String>[];
    for (final raw in <Object?>[
      contributes['dashTabs'],
      contributes['dashTab'],
    ]) {
      if (raw is List) {
        for (final item in raw) {
          if (item is String && item.trim().isNotEmpty) {
            dashTabs.add(item.trim());
          }
        }
      } else if (raw is String && raw.trim().isNotEmpty) {
        dashTabs.add(raw.trim());
      }
    }

    final actions = <ScriptActionContribution>[];
    void parseActions(Object? raw) {
      if (raw is! List) return;
      for (final item in raw) {
        if (item is String && item.trim().isNotEmpty) {
          actions.add(ScriptActionContribution(id: item.trim()));
          continue;
        }
        if (item is Map) {
          final verbOrId = (item['id'] ?? item['action'] ?? '').toString().trim();
          if (verbOrId.isEmpty) continue;
          final String fullId;
          if (!verbOrId.contains('.')) {
            fullId = 'script.$packId.$verbOrId';
          } else if (verbOrId.startsWith('panel.') &&
              panelSlots.contains(verbOrId.substring('panel.'.length).trim())) {
            fullId =
                'script.$packId.panel.${verbOrId.substring('panel.'.length).trim()}';
          } else {
            fullId = verbOrId;
          }
          final title = (item['title'] ?? item['label'] ?? '').toString().trim();
          final shortcut = (item['shortcut'] ?? item['keys'] ?? item['key'] ?? '')
              .toString()
              .trim();
          actions.add(
            ScriptActionContribution(
              id: fullId,
              title: title,
              shortcut: shortcut,
            ),
          );
        }
      }
    }

    parseActions(contributes['actions'] ?? pkg['actions']);
    parseActions(contributes['shortcuts'] ?? pkg['shortcuts']);

    return ScriptPackContributions(
      modes: Set<String>.unmodifiable(modes),
      service: service,
      launcherSource: launcherSource,
      launcherPrefix: launcherPrefix,
      panelSlots: List<String>.unmodifiable(panelSlots),
      dashTabs: List<String>.unmodifiable(dashTabs),
      actions: List<ScriptActionContribution>.unmodifiable(actions),
    );
  }
}

/// Parsed metadata for one script pack under `shells/<id>/` or `extensions/<id>/`.
class ScriptPackMeta {
  const ScriptPackMeta({
    required this.id,
    required this.name,
    required this.zhName,
    required this.mode,
    required this.directoryPath,
    required this.entryFilePath,
    this.mainFile = 'index.js',
    this.enabled = true,
    this.active = false,
    this.fallbackManifestId = 'mac',
    this.permissions = const <String>{},
    this.memoryLimitBytes = defaultMemoryLimitBytes,
    this.timeoutMs = defaultTimeoutMs,
    this.contributions = const ScriptPackContributions(),
  });

  static const int defaultMemoryLimitBytes = 16 * 1024 * 1024;
  static const int minMemoryLimitBytes = 2 * 1024 * 1024;
  static const int maxMemoryLimitBytes = 128 * 1024 * 1024;
  static const int defaultTimeoutMs = 250;
  static const int minTimeoutMs = 25;
  static const int maxTimeoutMs = 5000;

  final String id;
  final String name;
  final String zhName;
  final ScriptPackMode mode;
  final String directoryPath;
  final String entryFilePath;
  final String mainFile;
  final bool enabled;
  final bool active;
  final String fallbackManifestId;
  final Set<String> permissions;
  final int memoryLimitBytes;
  final int timeoutMs;
  final ScriptPackContributions contributions;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'zhName': zhName,
    'mode': mode.name,
    'main': mainFile,
    'enabled': enabled,
    'active': active,
    'fallbackManifestId': fallbackManifestId,
    'permissions': permissions.toList()..sort(),
    'memoryLimitBytes': memoryLimitBytes,
    'timeoutMs': timeoutMs,
    'directoryPath': directoryPath,
    'entryFilePath': entryFilePath,
    'contributes': contributions.toJson(),
  };
}

/// Error recorded while scanning a malformed script pack directory.
class ScriptPackDiscoveryError {
  const ScriptPackDiscoveryError({
    required this.id,
    required this.directoryPath,
    required this.message,
  });

  final String id;
  final String directoryPath;
  final String message;
}

/// Result of scanning `<root>/shells/` and `<root>/extensions/`.
class ScriptPackDiscoveryResult {
  const ScriptPackDiscoveryResult({
    required this.packs,
    required this.errors,
  });

  final List<ScriptPackMeta> packs;
  final List<ScriptPackDiscoveryError> errors;
}

final RegExp _validPackId = RegExp(r'^[a-z0-9_-]{1,64}$');

/// Discovers script packs in `<rootDir>/shells/<id>/` and
/// `<rootDir>/extensions/<id>/`.
ScriptPackDiscoveryResult discoverScriptPacks(Directory rootDir) {
  final packs = <ScriptPackMeta>[];
  final errors = <ScriptPackDiscoveryError>[];
  final seenIds = <String>{};

  void scanGroup(String folderName, ScriptPackMode defaultMode) {
    final groupDir = Directory('${rootDir.path}/$folderName');
    if (!groupDir.existsSync()) return;
    final entries = groupDir.listSync(followLinks: false).whereType<Directory>()
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));

    for (final dir in entries) {
      final dirName = dir.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (dirName.startsWith('.')) continue;

      final pkgFile = File('${dir.path}/package.json');
      Map<String, Object?> pkg = const <String, Object?>{};
      if (pkgFile.existsSync()) {
        try {
          final decoded = jsonDecode(pkgFile.readAsStringSync());
          if (decoded is! Map) {
            errors.add(
              ScriptPackDiscoveryError(
                id: dirName,
                directoryPath: dir.path,
                message: 'package.json root must be a JSON object',
              ),
            );
            continue;
          }
          pkg = <String, Object?>{
            for (final e in decoded.entries)
              if (e.key is String) e.key as String: e.value,
          };
        } on Object catch (err) {
          errors.add(
            ScriptPackDiscoveryError(
              id: dirName,
              directoryPath: dir.path,
              message: 'Invalid package.json: $err',
            ),
          );
          continue;
        }
      }

      final rawId = (pkg['id'] is String ? pkg['id'] as String : dirName)
          .trim()
          .toLowerCase();
      if (!_validPackId.hasMatch(rawId)) {
        errors.add(
          ScriptPackDiscoveryError(
            id: dirName,
            directoryPath: dir.path,
            message: 'Invalid script pack id "$rawId" (expected [a-z0-9_-])',
          ),
        );
        continue;
      }
      if (!seenIds.add(rawId)) {
        errors.add(
          ScriptPackDiscoveryError(
            id: rawId,
            directoryPath: dir.path,
            message: 'Duplicate script pack id "$rawId"',
          ),
        );
        continue;
      }

      final mode = ScriptPackMode.parse(pkg['mode'], fallback: defaultMode);
      final rawMain = (pkg['main'] is String ? pkg['main'] as String : 'index.js')
          .trim();
      final mainFile = rawMain.isEmpty ? 'index.js' : rawMain;
      if (mainFile.contains('..') || mainFile.startsWith('/')) {
        errors.add(
          ScriptPackDiscoveryError(
            id: rawId,
            directoryPath: dir.path,
            message: 'Unsafe entry path "$mainFile" in package.json',
          ),
        );
        continue;
      }
      final entryFile = File('${dir.path}/$mainFile');
      if (!entryFile.existsSync()) {
        final isPureJsonDesktopPack =
            pkg['main'] == null &&
            (File('${dir.path}/pack.json').existsSync() ||
                File('${dir.path}/manifest.json').existsSync() ||
                File('${dir.path}/look.json').existsSync() ||
                File('${dir.path}/window_frame.json').existsSync());
        if (isPureJsonDesktopPack) {
          seenIds.remove(rawId);
          continue;
        }
        errors.add(
          ScriptPackDiscoveryError(
            id: rawId,
            directoryPath: dir.path,
            message: 'Missing entry script $mainFile',
          ),
        );
        continue;
      }

      final perms = <String>{};
      if (pkg['permissions'] is List) {
        for (final item in pkg['permissions'] as List) {
          if (item is String && item.trim().isNotEmpty) {
            perms.add(item.trim());
          }
        }
      }

      final memMb = pkg['memoryLimitMb'] is num
          ? (pkg['memoryLimitMb'] as num).toDouble()
          : null;
      final memBytesRaw = pkg['memoryLimitBytes'] is num
          ? (pkg['memoryLimitBytes'] as num).toInt()
          : (memMb != null
                ? (memMb * 1024 * 1024).round()
                : ScriptPackMeta.defaultMemoryLimitBytes);
      final memBytes = memBytesRaw
          .clamp(
            ScriptPackMeta.minMemoryLimitBytes,
            ScriptPackMeta.maxMemoryLimitBytes,
          )
          .toInt();

      final timeoutRaw = pkg['timeoutMs'] is num
          ? (pkg['timeoutMs'] as num).round()
          : ScriptPackMeta.defaultTimeoutMs;
      final timeoutMs = timeoutRaw
          .clamp(ScriptPackMeta.minTimeoutMs, ScriptPackMeta.maxTimeoutMs)
          .toInt();

      final rawFallback = pkg['fallbackManifestId'] is String
          ? (pkg['fallbackManifestId'] as String).trim()
          : '';
      final fallbackManifestId = rawFallback.isNotEmpty ? rawFallback : 'mac';
      final name = (pkg['name'] is String ? pkg['name'] as String : rawId)
          .trim();
      final zhName = (pkg['zhName'] is String ? pkg['zhName'] as String : name)
          .trim();

      final contributions = ScriptPackContributions.parse(
        packId: rawId,
        primaryMode: mode,
        pkg: pkg,
      );

      packs.add(
        ScriptPackMeta(
          id: rawId,
          name: name.isEmpty ? rawId : name,
          zhName: zhName.isEmpty ? rawId : zhName,
          mode: mode,
          directoryPath: dir.path,
          entryFilePath: entryFile.path,
          mainFile: mainFile,
          enabled: pkg['enabled'] != false,
          active: pkg['active'] == true,
          fallbackManifestId: fallbackManifestId,
          permissions: Set<String>.unmodifiable(perms),
          memoryLimitBytes: memBytes,
          timeoutMs: timeoutMs,
          contributions: contributions,
        ),
      );
    }
  }

  scanGroup('extensions', ScriptPackMode.widget);
  scanGroup('shells', ScriptPackMode.shell);

  return ScriptPackDiscoveryResult(
    packs: List<ScriptPackMeta>.unmodifiable(packs),
    errors: List<ScriptPackDiscoveryError>.unmodifiable(errors),
  );
}
