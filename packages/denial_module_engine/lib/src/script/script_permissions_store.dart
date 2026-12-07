/// Persistent runtime permission overrides (`script_permissions.json`) for
/// dynamic per-pack grant/revoke controls in Settings UI.
library;

import 'dart:convert';
import 'dart:io';

/// Stores per-pack runtime permission overrides under
/// `<rootDir>/script_permissions.json`.
class ScriptPermissionsStore {
  ScriptPermissionsStore({required Directory? Function() rootDirectory})
    : _rootDirectory = rootDirectory;

  /// Permission token required in addition to `network.http` when accessing
  /// loopback targets (`localhost`, `127.0.0.0/8`, `::1`).
  static const String permNetworkLocalhost = 'network.localhost';

  /// High-impact host permissions denied by default until explicitly approved
  /// by the user.
  static const Set<String> sensitivePermissions = <String>{
    'system.exec',
    'system.dbus',
    'fs.read',
    'fs.write',
    permNetworkLocalhost,
  };

  /// Returns `true` when [perm] requires explicit user approval (deny-by-default).
  static bool isSensitivePermission(String perm) =>
      sensitivePermissions.contains(perm) || perm == '*';

  /// Canonical catalog of host capability permissions recognized by the script
  /// sandbox and settings UI.
  static const Set<String> knownPermissions = <String>{
    'network.http',
    permNetworkLocalhost,
    'system.exec',
    'system.dbus',
    'system.notify',
    'fs.read',
    'fs.write',
    'clipboard.read',
    'clipboard.write',
  };

  /// Human-readable descriptions for recognized host capability permissions.
  static const Map<String, String> permissionDescriptions = <String, String>{
    'network.http': 'Outbound HTTP/HTTPS fetch and SSE streams',
    permNetworkLocalhost:
        'HTTP/SSE access to local loopback services (localhost / 127.0.0.1 / ::1)',
    'system.exec': 'Execute or spawn local subprocesses',
    'system.dbus': 'Invoke DBus methods and subscribe to DBus signals',
    'system.notify': 'Send desktop notifications',
    'fs.read': 'Read or watch files outside pack data directory',
    'fs.write': 'Write files outside pack data directory',
    'clipboard.read': 'Read clipboard history entries',
    'clipboard.write': 'Write clipboard content or start clipboard drags',
  };

  final Directory? Function() _rootDirectory;
  final Map<String, Map<String, bool>> _cache = <String, Map<String, bool>>{};
  bool _loaded = false;

  File? _file() {
    final root = _rootDirectory();
    return root == null ? null : File('${root.path}/script_permissions.json');
  }

  void _ensureLoaded() {
    if (_loaded) return;
    _loaded = true;
    final f = _file();
    if (f == null || !f.existsSync()) return;
    try {
      final decoded = jsonDecode(f.readAsStringSync());
      if (decoded is! Map) return;
      for (final e in decoded.entries) {
        if (e.key is! String || e.value is! Map) continue;
        final inner = <String, bool>{};
        for (final p in (e.value as Map).entries) {
          if (p.key is String && p.value is bool) {
            inner[p.key as String] = p.value as bool;
          }
        }
        if (inner.isNotEmpty) _cache[e.key as String] = inner;
      }
    } on Object {
      // Ignore corrupt file; user toggles rewrite cleanly.
    }
  }

  void resetCache() {
    _loaded = false;
    _cache.clear();
  }

  /// Returns whether [perm] is currently granted for [packId].
  ///
  /// Undeclared permissions always return `false`. Sensitive permissions (and
  /// `*`) default to `false` until explicitly approved, whereas non-sensitive
  /// declared permissions default to `true` unless explicitly revoked.
  bool isGranted(
    String packId,
    String perm, {
    required Set<String> declaredPermissions,
  }) {
    _ensureLoaded();
    if (!declaredPermissions.contains(perm)) return false;
    final explicit = _cache[packId]?[perm];
    if (explicit != null) return explicit;
    return !isSensitivePermission(perm);
  }

  /// Computes effective active permissions for [packId] by filtering
  /// [declaredPermissions] through [isGranted].
  Set<String> effectivePermissions(
    String packId,
    Set<String> declaredPermissions,
  ) {
    _ensureLoaded();
    if (declaredPermissions.isEmpty) return const <String>{};
    return Set<String>.unmodifiable(<String>{
      for (final p in declaredPermissions)
        if (isGranted(packId, p, declaredPermissions: declaredPermissions)) p,
    });
  }

  /// Declared sensitive permissions for [packId] that are not currently granted
  /// (either unreviewed or explicitly denied).
  Set<String> unapprovedSensitivePermissions(
    String packId,
    Set<String> declaredPermissions,
  ) {
    _ensureLoaded();
    if (declaredPermissions.isEmpty) return const <String>{};
    return Set<String>.unmodifiable(<String>{
      for (final p in declaredPermissions)
        if (isSensitivePermission(p) &&
            !isGranted(packId, p, declaredPermissions: declaredPermissions))
          p,
    });
  }

  /// Declared sensitive permissions for [packId] that have no persisted review
  /// decision yet (`true` or `false`).
  Set<String> unreviewedSensitivePermissions(
    String packId,
    Set<String> declaredPermissions,
  ) {
    _ensureLoaded();
    if (declaredPermissions.isEmpty) return const <String>{};
    final bucket = _cache[packId];
    return Set<String>.unmodifiable(<String>{
      for (final p in declaredPermissions)
        if (isSensitivePermission(p) && bucket?.containsKey(p) != true) p,
    });
  }

  void _setDecisionInCache(String packId, String perm, bool granted) {
    if (isSensitivePermission(perm)) {
      final bucket = _cache.putIfAbsent(packId, () => <String, bool>{});
      bucket[perm] = granted;
      return;
    }
    if (granted) {
      final bucket = _cache[packId];
      if (bucket != null) {
        bucket.remove(perm);
        if (bucket.isEmpty) _cache.remove(packId);
      }
    } else {
      final bucket = _cache.putIfAbsent(packId, () => <String, bool>{});
      bucket[perm] = false;
    }
  }

  /// Persists an explicit runtime grant/revoke decision for `[packId]/[perm]`.
  void setGranted(String packId, String perm, bool granted) {
    _ensureLoaded();
    _setDecisionInCache(packId, perm, granted);
    _save();
  }

  /// Approves all [permissions] for [packId] in a single atomic save.
  void approvePermissions(String packId, Iterable<String> permissions) {
    _ensureLoaded();
    var touched = false;
    for (final perm in permissions) {
      final clean = perm.trim();
      if (clean.isEmpty) continue;
      _setDecisionInCache(packId, clean, true);
      touched = true;
    }
    if (touched) _save();
  }

  /// Explicitly denies all [permissions] for [packId] in a single atomic save.
  void denyPermissions(String packId, Iterable<String> permissions) {
    _ensureLoaded();
    var touched = false;
    for (final perm in permissions) {
      final clean = perm.trim();
      if (clean.isEmpty) continue;
      _setDecisionInCache(packId, clean, false);
      touched = true;
    }
    if (touched) _save();
  }

  void _save() {
    final f = _file();
    if (f == null) return;
    try {
      f.parent.createSync(recursive: true);
      final tmp = File('${f.path}.$pid.tmp');
      tmp.writeAsStringSync(jsonEncode(_cache), flush: true);
      tmp.renameSync(f.path);
    } on FileSystemException {
      // Read-only filesystem silently skips persistence.
    }
  }
}
