/// Pure-Dart dotted-path configuration reader, immutable patcher, and CLI
/// literal parser for `KitIpcServer` `config get/set/list` operations.
library;

import 'dart:convert';

/// Parses a CLI value literal into its typed Dart/JSON equivalent:
/// - `"true"` / `"false"` -> `bool`
/// - `"null"` -> `null`
/// - integer / finite double strings -> `int` / `double`
/// - JSON `[...]` / `{...}` / `"..."` -> decoded `List` / `Map` / `String`
/// - anything else -> raw `String`
Object? parseCliValueLiteral(String raw) {
  final trimmed = raw.trim();
  if (trimmed == 'true') return true;
  if (trimmed == 'false') return false;
  if (trimmed == 'null') return null;

  final asInt = int.tryParse(trimmed);
  if (asInt != null) return asInt;

  if (trimmed.contains('.') ||
      trimmed.contains('e') ||
      trimmed.contains('E')) {
    final asDouble = double.tryParse(trimmed);
    if (asDouble != null && asDouble.isFinite) return asDouble;
  }

  if ((trimmed.startsWith('[') && trimmed.endsWith(']')) ||
      (trimmed.startsWith('{') && trimmed.endsWith('}')) ||
      (trimmed.startsWith('"') && trimmed.endsWith('"') && trimmed.length >= 2)) {
    try {
      return jsonDecode(trimmed);
    } on FormatException {
      return raw;
    }
  }
  return raw;
}

List<String> _splitDottedPath(String dottedPath) {
  final raw = dottedPath.trim();
  if (raw.isEmpty) return const <String>[];
  final parts = raw.split('.');
  for (final p in parts) {
    if (p.isEmpty) return const <String>[];
  }
  return parts;
}

Object? _cloneJsonValue(Object? value) {
  if (value is Map) {
    return <String, Object?>{
      for (final entry in value.entries)
        if (entry.key is String)
          entry.key as String: _cloneJsonValue(entry.value),
    };
  }
  if (value is List) {
    return <Object?>[for (final item in value) _cloneJsonValue(item)];
  }
  return value;
}

Map<String, Object?> _cloneJsonMap(Map<Object?, Object?> source) =>
    <String, Object?>{
      for (final entry in source.entries)
        if (entry.key is String)
          entry.key as String: _cloneJsonValue(entry.value),
    };

/// Reads a value from [root] at [dottedPath] (e.g. `theme.dark` or
/// `bars.0.height`), returning `null` if any segment is missing.
Object? readDottedPath(Map<String, Object?> root, String dottedPath) {
  final segments = _splitDottedPath(dottedPath);
  if (segments.isEmpty) return null;

  Object? cursor = root;
  for (final seg in segments) {
    if (cursor is Map) {
      if (!cursor.containsKey(seg)) return null;
      cursor = cursor[seg];
    } else if (cursor is List) {
      final idx = int.tryParse(seg);
      if (idx == null || idx < 0 || idx >= cursor.length) return null;
      cursor = cursor[idx];
    } else {
      return null;
    }
  }
  return cursor;
}

/// Returns a deep-cloned copy of [root] with [dottedPath] set to [value]
/// without mutating [root] or any nested maps/lists.
///
/// Intermediate `Map<String, Object?>` objects are created automatically when
/// missing. Throws [ArgumentError] if [dottedPath] is empty or invalid, or
/// [StateError] when attempting to assign a non-index segment into a `List`.
Map<String, Object?> writeDottedPath(
  Map<String, Object?> root,
  String dottedPath,
  Object? value,
) {
  final segments = _splitDottedPath(dottedPath);
  if (segments.isEmpty) {
    throw ArgumentError.value(dottedPath, 'dottedPath', 'Invalid dotted path');
  }
  final clonedRoot = _cloneJsonMap(root);
  Object? cursor = clonedRoot;

  for (var i = 0; i < segments.length - 1; i++) {
    final seg = segments[i];
    if (cursor is Map<String, Object?>) {
      final existing = cursor[seg];
      if (existing is Map) {
        final nextMap = _cloneJsonMap(existing);
        cursor[seg] = nextMap;
        cursor = nextMap;
      } else if (existing is List) {
        final nextList = <Object?>[
          for (final item in existing) _cloneJsonValue(item),
        ];
        cursor[seg] = nextList;
        cursor = nextList;
      } else {
        final nextMap = <String, Object?>{};
        cursor[seg] = nextMap;
        cursor = nextMap;
      }
    } else if (cursor is List<Object?>) {
      final idx = int.tryParse(seg);
      if (idx == null || idx < 0 || idx >= cursor.length) {
        throw StateError('List index "$seg" out of range at "$dottedPath"');
      }
      final existing = cursor[idx];
      if (existing is Map) {
        final nextMap = _cloneJsonMap(existing);
        cursor[idx] = nextMap;
        cursor = nextMap;
      } else if (existing is List) {
        final nextList = <Object?>[
          for (final item in existing) _cloneJsonValue(item),
        ];
        cursor[idx] = nextList;
        cursor = nextList;
      } else {
        final nextMap = <String, Object?>{};
        cursor[idx] = nextMap;
        cursor = nextMap;
      }
    } else {
      throw StateError('Cannot traverse non-container at "$seg"');
    }
  }

  final leaf = segments.last;
  final clonedValue = _cloneJsonValue(value);
  if (cursor is Map<String, Object?>) {
    cursor[leaf] = clonedValue;
  } else if (cursor is List<Object?>) {
    final idx = int.tryParse(leaf);
    if (idx == null || idx < 0 || idx >= cursor.length) {
      throw StateError('List index "$leaf" out of range at "$dottedPath"');
    }
    cursor[idx] = clonedValue;
  }
  return clonedRoot;
}

/// Applies multiple dotted-path updates onto a cloned copy of [root].
Map<String, Object?> patchDottedPaths(
  Map<String, Object?> root,
  Map<String, Object?> updates,
) {
  var next = _cloneJsonMap(root);
  for (final entry in updates.entries) {
    next = writeDottedPath(next, entry.key, entry.value);
  }
  return next;
}

/// Lists sorted flattened dotted-path entries inside [root], optionally
/// filtered to paths starting with [prefix].
Map<String, Object?> flattenDottedPaths(
  Map<String, Object?> root, {
  String prefix = '',
}) {
  final out = <String, Object?>{};
  void walk(Object? node, String curPath) {
    if (node is Map) {
      if (node.isEmpty && curPath.isNotEmpty) {
        out[curPath] = const <String, Object?>{};
        return;
      }
      final keys = node.keys.whereType<String>().toList()..sort();
      for (final key in keys) {
        final nextPath = curPath.isEmpty ? key : '$curPath.$key';
        walk(node[key], nextPath);
      }
      return;
    }
    if (curPath.isNotEmpty) {
      out[curPath] = _cloneJsonValue(node);
    }
  }

  final cleanPrefix = prefix.trim();
  if (cleanPrefix.isEmpty) {
    walk(root, '');
  } else {
    final sub = readDottedPath(root, cleanPrefix);
    if (sub != null) walk(sub, cleanPrefix);
  }
  return out;
}
