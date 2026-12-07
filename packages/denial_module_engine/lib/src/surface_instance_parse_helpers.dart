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
