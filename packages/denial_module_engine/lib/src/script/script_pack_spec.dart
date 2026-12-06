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
          return ScriptPackMode.widget;
        case 'service':
          return ScriptPackMode.service;
      }
    }
    return fallback;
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
