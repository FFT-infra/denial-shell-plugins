import 'dart:io';

/// Maximum number of source/config files collected per script pack.
const int kMaxPackModuleFiles = 64;

/// Maximum size in bytes allowed for a single bundled module or JSON file.
const int kMaxPackModuleFileBytes = 512 * 1024;

/// Maximum directory nesting depth scanned inside a script pack directory.
const int kMaxPackModuleDepth = 5;

/// Pure-data bundle of all readable `.js` and `.json` files inside one script pack.
class ScriptModuleBundle {
  const ScriptModuleBundle({
    required this.packId,
    required this.canonicalRootPath,
    required this.entryRelativePath,
    required this.files,
  });

  final String packId;
  final String canonicalRootPath;
  final String entryRelativePath;

  /// Map of pack-relative POSIX paths (e.g. `index.js`, `widgets/clock.js`) to UTF-8 content.
  final Map<String, String> files;

  bool contains(String relativePath) => files.containsKey(relativePath);
}

/// Resolves [specifier] relative to [importerRelativePath] inside the pack root.
///
/// Only relative module paths starting with `./` or `../` are accepted. Any
/// normalized path escaping above the pack root or containing control chars/NUL
/// throws a [FormatException].
String resolvePackRelativePath(
  String importerRelativePath,
  String specifier,
) {
  final raw = specifier.trim().replaceAll('\\', '/');
  if (raw.isEmpty || raw.contains('\x00')) {
    throw FormatException('Invalid module specifier: "$specifier"');
  }
  if (!raw.startsWith('./') && !raw.startsWith('../')) {
    throw FormatException(
      'Only pack-relative require("./...") specifiers are allowed, got "$specifier"',
    );
  }

  final importerNorm = importerRelativePath.trim().replaceAll('\\', '/');
  final importerSegments = importerNorm
      .split('/')
      .where((s) => s.isNotEmpty)
      .toList();
  if (importerSegments.isNotEmpty) {
    importerSegments.removeLast();
  }

  final combined = <String>[...importerSegments, ...raw.split('/')];
  final resolved = <String>[];
  for (final seg in combined) {
    if (seg.isEmpty || seg == '.') continue;
    if (seg == '..') {
      if (resolved.isEmpty) {
        throw FormatException(
          'Module specifier "$specifier" escapes script pack root',
        );
      }
      resolved.removeLast();
      continue;
    }
    resolved.add(seg);
  }
  if (resolved.isEmpty) {
    throw FormatException('Module specifier "$specifier" resolves to root dir');
  }
  return resolved.join('/');
}

/// Loads all `.js` and `.json` files under [packDirectory] with symlink-escape protection.
ScriptModuleBundle loadScriptModuleBundle({
  required String packId,
  required Directory packDirectory,
  String entryRelativePath = 'index.js',
}) {
  final canonicalRoot = _canonicalizeExistingDir(packDirectory);
  final entryNorm = _normalizeEntryPath(entryRelativePath);
  final files = <String, String>{};
  final visitedDirs = <String>{canonicalRoot};

  void walk(Directory dir, String prefix, int depth) {
    if (depth > kMaxPackModuleDepth || files.length >= kMaxPackModuleFiles) {
      return;
    }
    late final List<FileSystemEntity> entries;
    try {
      entries = dir.listSync(followLinks: false);
    } on Object {
      return;
    }
    entries.sort((a, b) => a.path.compareTo(b.path));
    for (final entity in entries) {
      if (files.length >= kMaxPackModuleFiles) break;
      final base = _basename(entity.path);
      if (base.isEmpty || base.startsWith('.')) continue;

      final type = FileSystemEntity.typeSync(entity.path, followLinks: false);
      if (type == FileSystemEntityType.link) {
        final resolvedTarget = _resolveSafeLinkTarget(entity.path, canonicalRoot);
        if (resolvedTarget == null) {
          throw FileSystemException(
            'Symlink escapes script pack root',
            entity.path,
          );
        }
        final targetType = FileSystemEntity.typeSync(resolvedTarget);
        if (targetType == FileSystemEntityType.directory) {
          if (visitedDirs.add(resolvedTarget)) {
            final nextPrefix = prefix.isEmpty ? base : '$prefix/$base';
            walk(Directory(resolvedTarget), nextPrefix, depth + 1);
          }
        } else if (targetType == FileSystemEntityType.file) {
          final rel = prefix.isEmpty ? base : '$prefix/$base';
          _maybeReadModuleFile(File(resolvedTarget), rel, files);
        }
        continue;
      }

      if (type == FileSystemEntityType.directory) {
        final dirResolved = _canonicalizeExistingDir(Directory(entity.path));
        if (!_isInsideRoot(dirResolved, canonicalRoot)) {
          throw FileSystemException(
            'Directory escapes script pack root',
            entity.path,
          );
        }
        if (visitedDirs.add(dirResolved)) {
          final nextPrefix = prefix.isEmpty ? base : '$prefix/$base';
          walk(Directory(dirResolved), nextPrefix, depth + 1);
        }
        continue;
      }

      if (type == FileSystemEntityType.file) {
        final rel = prefix.isEmpty ? base : '$prefix/$base';
        _maybeReadModuleFile(File(entity.path), rel, files);
      }
    }
  }

  walk(Directory(canonicalRoot), '', 0);
  if (!files.containsKey(entryNorm)) {
    throw FileSystemException(
      'Script pack entry "$entryNorm" was not found or exceeds size limit',
      '$canonicalRoot/$entryNorm',
    );
  }

  return ScriptModuleBundle(
    packId: packId,
    canonicalRootPath: canonicalRoot,
    entryRelativePath: entryNorm,
    files: Map<String, String>.unmodifiable(files),
  );
}

void _maybeReadModuleFile(
  File file,
  String relativePath,
  Map<String, String> out,
) {
  final lower = relativePath.toLowerCase();
  if (!lower.endsWith('.js') && !lower.endsWith('.json')) return;
  final stat = file.statSync();
  if (stat.size > kMaxPackModuleFileBytes) {
    throw FileSystemException(
      'Module "$relativePath" exceeds ${kMaxPackModuleFileBytes ~/ 1024} KiB limit',
      file.path,
    );
  }
  out[relativePath] = file.readAsStringSync();
}

String _normalizeEntryPath(String raw) {
  final cleaned = raw.trim().replaceAll('\\', '/').replaceFirst('./', '');
  if (cleaned.isEmpty ||
      cleaned.startsWith('/') ||
      cleaned.split('/').contains('..')) {
    throw FormatException('Invalid pack entry path: "$raw"');
  }
  return cleaned;
}

String _canonicalizeExistingDir(Directory dir) {
  final resolved = dir.resolveSymbolicLinksSync();
  return resolved.endsWith('/') && resolved.length > 1
      ? resolved.substring(0, resolved.length - 1)
      : resolved;
}

String? _resolveSafeLinkTarget(String linkPath, String canonicalRoot) {
  try {
    final target = File(linkPath).resolveSymbolicLinksSync();
    return _isInsideRoot(target, canonicalRoot) ? target : null;
  } on Object {
    return null;
  }
}

bool _isInsideRoot(String candidate, String canonicalRoot) {
  if (candidate == canonicalRoot) return true;
  final prefix = canonicalRoot.endsWith('/') ? canonicalRoot : '$canonicalRoot/';
  return candidate.startsWith(prefix);
}

String _basename(String path) {
  final clean = path.replaceAll('\\', '/');
  final parts = clean.split('/').where((s) => s.isNotEmpty).toList();
  return parts.isEmpty ? '' : parts.last;
}
