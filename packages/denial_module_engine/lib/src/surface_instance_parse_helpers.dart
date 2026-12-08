/// Pure-Dart normalization, parsing, and equality helpers shared by
/// per-`surfaceId` instance configuration models.
library;

double? clampOptDouble(double? v, double lo, double hi) =>
    v == null || !v.isFinite ? null : v.clamp(lo, hi).toDouble();

int? clampOptInt(int? v, int lo, int hi) =>
    v == null ? null : v.clamp(lo, hi).toInt();

bool nearOptDouble(double? a, double? b) =>
    a == b || (a != null && b != null && (a - b).abs() < 1e-4);

int? quantizeOpt(double? v) => v == null ? null : (v * 100).round();

double? readOptDouble(Object? raw) =>
    raw is num && raw.isFinite ? raw.toDouble() : null;

bool? readOptBool(Object? raw) => raw is bool ? raw : null;

String? readOptStr(Object? raw) {
  if (raw is! String) return null;
  final s = raw.trim();
  return s.isEmpty ? null : s;
}

List<String>? readOptStrList(Object? raw) {
  if (raw is! List) return null;
  return cleanStrList(<String>[
    for (final item in raw)
      if (item is String) item,
  ]);
}

List<String> cleanStrList(Iterable<String> items) =>
    List<String>.unmodifiable(<String>[
      for (final item in items)
        if (item.trim().isNotEmpty) item.trim(),
    ]);

bool eqOptList<T>(List<T>? a, List<T>? b) {
  if (identical(a, b)) return true;
  if (a == null || b == null || a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

int? hashOptList<T>(List<T>? list) =>
    list == null ? null : Object.hashAll(list);

/// Parses a nested `Map<String, Map<String, Object?>>` into immutable maps.
Map<String, Map<String, Object?>> readNestedOptMap(Object? raw) {
  if (raw is! Map) return const <String, Map<String, Object?>>{};
  final out = <String, Map<String, Object?>>{};
  for (final entry in raw.entries) {
    final k = entry.key?.toString().trim() ?? '';
    final v = entry.value;
    if (k.isEmpty || v is! Map || v.isEmpty) continue;
    final inner = <String, Object?>{
      for (final ie in v.entries)
        if (ie.key != null && ie.key.toString().trim().isNotEmpty)
          ie.key.toString().trim(): _freezeJsonValue(ie.value),
    };
    if (inner.isNotEmpty) {
      out[k] = Map<String, Object?>.unmodifiable(inner);
    }
  }
  return Map<String, Map<String, Object?>>.unmodifiable(out);
}

/// Normalizes an in-memory `Map<String, Map<String, Object?>>` into unmodifiable
/// clean buckets (dropping empty keys/buckets).
Map<String, Map<String, Object?>> normalizeNestedOptMap(
  Map<String, Map<String, Object?>> raw,
) {
  if (raw.isEmpty) return const <String, Map<String, Object?>>{};
  return readNestedOptMap(raw);
}

Object? _freezeJsonValue(Object? v) {
  if (v is List) {
    return List<Object?>.unmodifiable(<Object?>[
      for (final item in v) _freezeJsonValue(item),
    ]);
  }
  if (v is Map) {
    return Map<String, Object?>.unmodifiable(<String, Object?>{
      for (final e in v.entries)
        if (e.key != null) e.key.toString(): _freezeJsonValue(e.value),
    });
  }
  return v;
}

Map<String, Map<String, Object?>> encodeNestedOptMap(
  Map<String, Map<String, Object?>> map,
) => <String, Map<String, Object?>>{
  for (final e in map.entries)
    if (e.value.isNotEmpty) e.key: Map<String, Object?>.of(e.value),
};

bool eqNestedOptMap(
  Map<String, Map<String, Object?>> a,
  Map<String, Map<String, Object?>> b,
) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    final other = b[entry.key];
    if (other == null || !_eqDynMap(entry.value, other)) return false;
  }
  return true;
}

bool _eqDynValue(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_eqDynValue(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) return _eqDynMap(a, b);
  return a == b;
}

bool _eqDynMap(Map<Object?, Object?> a, Map<Object?, Object?> b) {
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (!b.containsKey(entry.key) ||
        !_eqDynValue(entry.value, b[entry.key])) {
      return false;
    }
  }
  return true;
}

int hashNestedOptMap(Map<String, Map<String, Object?>> map) {
  if (map.isEmpty) return 0;
  final keys = map.keys.toList()..sort();
  return Object.hashAll(<Object?>[
    for (final k in keys) Object.hash(k, _hashDynValue(map[k])),
  ]);
}

int _hashDynValue(Object? v) {
  if (v is List) return Object.hashAll(v.map(_hashDynValue));
  if (v is Map) {
    final keys = v.keys.map((k) => k.toString()).toList()..sort();
    return Object.hashAll(<Object?>[
      for (final k in keys) Object.hash(k, _hashDynValue(v[k])),
    ]);
  }
  return v.hashCode;
}
