import 'dart:convert';
import 'dart:io';

/// Maximum serialized byte size allowed per pack's persistent KV store.
const int kMaxPackStorageBytes = 512 * 1024;

/// Single storage mutation operation passed between the JS runtime and host.
class ScriptStorageOp {
  const ScriptStorageOp.set({required this.key, required this.value})
      : isDelete = false;

  const ScriptStorageOp.delete({required this.key})
      : value = null,
        isDelete = true;

  final String key;
  final Object? value;
  final bool isDelete;

  static ScriptStorageOp? fromJson(Map<String, Object?> raw) {
    final op = raw['op']?.toString();
    final key = raw['key']?.toString() ?? '';
    if (key.isEmpty || key.contains('\x00') || key.length > 256) return null;
    if (op == 'delete') {
      return ScriptStorageOp.delete(key: key);
    }
    if (op == 'set') {
      return ScriptStorageOp.set(key: key, value: raw['value']);
    }
    return null;
  }
}

/// Atomic per-pack JSON KV store under `<rootDir>/script_storage/<packId>.json`.
///
/// Pure Dart so it runs safely on any host thread without Flutter dependencies.
class ScriptPackStorage {
  ScriptPackStorage({required this.rootDirectory});

  /// Root plugin data directory (typically `kitStore.file.parent`).
  final Directory? Function() rootDirectory;

  String _sanitizePackId(String packId) {
    final clean = packId.trim().replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    if (clean.isEmpty || clean == '.' || clean == '..') {
      return '_default';
    }
    return clean;
  }

  Directory? storageDirectory() {
    final root = rootDirectory();
    if (root == null) return null;
    return Directory('${root.path}/script_storage');
  }

  File? storageFileFor(String packId) {
    final dir = storageDirectory();
    if (dir == null) return null;
    return File('${dir.path}/${_sanitizePackId(packId)}.json');
  }

  /// Reads all stored key-value pairs for [packId], returning an empty map if missing/corrupt.
  Map<String, Object?> readAll(String packId) {
    final file = storageFileFor(packId);
    if (file == null || !file.existsSync()) return <String, Object?>{};
    try {
      final stat = file.statSync();
      if (stat.size > kMaxPackStorageBytes) return <String, Object?>{};
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map) return <String, Object?>{};
      return decoded.map<String, Object?>(
        (key, value) => MapEntry(key.toString(), value),
      );
    } on Object {
      return <String, Object?>{};
    }
  }

  /// Applies a batch of KV operations atomically via temp file + rename.
  Map<String, Object?> applyOps(
    String packId,
    List<ScriptStorageOp> ops,
  ) {
    final current = Map<String, Object?>.from(readAll(packId));
    if (ops.isEmpty) return current;
    for (final op in ops) {
      if (op.isDelete) {
        current.remove(op.key);
      } else {
        current[op.key] = op.value;
      }
    }
    writeAll(packId, current);
    return current;
  }

  /// Atomically writes [data] to disk for [packId], enforcing [kMaxPackStorageBytes].
  void writeAll(String packId, Map<String, Object?> data) {
    final file = storageFileFor(packId);
    if (file == null) return;
    final encoded = jsonEncode(data);
    final bytes = utf8.encode(encoded);
    if (bytes.length > kMaxPackStorageBytes) {
      throw StateError(
        'Script storage for "$packId" exceeds ${kMaxPackStorageBytes ~/ 1024} KiB',
      );
    }
    file.parent.createSync(recursive: true);
    final tmp = File(
      '${file.path}.tmp.${pid}.${DateTime.now().microsecondsSinceEpoch}',
    );
    tmp.writeAsBytesSync(bytes, flush: true);
    tmp.renameSync(file.path);
  }

  /// Removes persisted storage for [packId] when uninstalling/resetting.
  void deletePackStorage(String packId) {
    final file = storageFileFor(packId);
    if (file != null && file.existsSync()) {
      try {
        file.deleteSync();
      } on Object {
        // Ignore deletion race.
      }
    }
  }
}
