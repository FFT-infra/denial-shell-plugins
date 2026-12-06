/// Pure-Dart pack asset resolver translating `pack://<packId>/<relPath>`
/// URIs safely into verified filesystem paths inside each pack's root directory.
library;

import 'dart:io';

abstract final class KitModAssetResolver {
  static final Map<String, String> _packRoots = <String, String>{};

  static void registerPackRoot(String packId, String rootDirectoryPath) {
    final cleanId = packId.trim();
    if (cleanId.isEmpty || rootDirectoryPath.trim().isEmpty) return;
    try {
      final dir = Directory(rootDirectoryPath);
      _packRoots[cleanId] = dir.existsSync()
          ? dir.resolveSymbolicLinksSync()
          : dir.absolute.path;
    } on FileSystemException {
      _packRoots[cleanId] = rootDirectoryPath;
    }
  }

  static void unregisterPackRoot(String packId) {
    _packRoots.remove(packId.trim());
  }

  static void clear() => _packRoots.clear();

  /// Normalizes [relPath] and returns a canonical `pack://<packId>/<relPath>`
  /// URI if valid, or `null` when [relPath] attempts traversal (`..`) or is
  /// absolute.
  static String? buildPackAssetUrl(String packId, String relPath) {
    final cleanId = packId.trim();
    final trimmed = relPath.trim().replaceAll('\\', '/');
    if (cleanId.isEmpty || trimmed.isEmpty) return null;
    if (trimmed.contains('\x00') || trimmed.startsWith('/')) return null;
    final stack = <String>[];
    for (final seg in trimmed.split('/')) {
      if (seg.isEmpty || seg == '.') continue;
      if (seg == '..') {
        if (stack.isEmpty) return null;
        stack.removeLast();
        continue;
      }
      stack.add(seg);
    }
    if (stack.isEmpty) return null;
    return 'pack://$cleanId/${stack.join('/')}';
  }

  /// Resolves `pack://<packId>/<relPath>` to a verified local filesystem path
  /// jailed strictly inside `<packRoot>/`, rejecting `..` traversal and symlink
  /// escapes. Returns [rawUrl] unchanged if it does not start with `pack://`.
  static String? resolveUrlOrPath(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (!trimmed.startsWith('pack://')) return trimmed;
    final rest = trimmed.substring('pack://'.length);
    final slash = rest.indexOf('/');
    if (slash <= 0 || slash + 1 >= rest.length) return null;
    final packId = rest.substring(0, slash).trim();
    final rel = rest.substring(slash + 1);
    final rootPath = _packRoots[packId];
    if (rootPath == null || rootPath.isEmpty) return null;
    if (rel.contains('\x00') || rel.startsWith('/')) return null;

    final stack = <String>[];
    for (final seg in rel.replaceAll('\\', '/').split('/')) {
      if (seg.isEmpty || seg == '.') continue;
      if (seg == '..') {
        if (stack.isEmpty) return null;
        stack.removeLast();
        continue;
      }
      stack.add(seg);
    }
    if (stack.isEmpty) return null;

    final file = File('$rootPath/${stack.join('/')}');
    if (!file.existsSync()) return null;
    try {
      final resolved = file.resolveSymbolicLinksSync();
      if (!resolved.startsWith('$rootPath/')) return null;
      return resolved;
    } on FileSystemException {
      return null;
    }
  }
}
