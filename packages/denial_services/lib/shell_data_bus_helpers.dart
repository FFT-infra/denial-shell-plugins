/// Pure-Dart helpers for `ShellDataBus` value sanitization, deep equality,
/// and time snapshot formatting, keeping `shell_data_bus.dart` concise.
library;

const List<String> _weekdays = <String>[
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const List<String> _months = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

Map<String, Object?> buildShellBusTimeMap(DateTime dt) {
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  final ss = dt.second.toString().padLeft(2, '0');
  final monthStr = _months[(dt.month - 1).clamp(0, 11)];
  return Map<String, Object?>.unmodifiable(<String, Object?>{
    'hhmm': '$hh:$mm',
    'hhmmss': '$hh:$mm:$ss',
    'hour': dt.hour,
    'minute': dt.minute,
    'second': dt.second,
    'weekday': _weekdays[(dt.weekday - 1).clamp(0, 6)],
    'day': '${dt.day}',
    'month': dt.month,
    'year': dt.year,
    'monthYear': '$monthStr ${dt.year}',
    'iso': dt.toIso8601String(),
  });
}

Map<String, Object?> freezeShellBusMap(Map<String, Object?> source) =>
    Map<String, Object?>.unmodifiable(<String, Object?>{
      for (final entry in source.entries)
        entry.key: sanitizeShellBusValue(entry.value),
    });

Object? sanitizeShellBusValue(Object? value) {
  if (value == null || value is bool || value is int || value is String) {
    return value;
  }
  if (value is double) {
    return value.isFinite ? value : 0.0;
  }
  if (value is List) {
    return List<Object?>.unmodifiable(<Object?>[
      for (final item in value) sanitizeShellBusValue(item),
    ]);
  }
  if (value is Map) {
    return Map<String, Object?>.unmodifiable(<String, Object?>{
      for (final e in value.entries)
        if (e.key is String) e.key as String: sanitizeShellBusValue(e.value),
    });
  }
  return value.toString();
}

Map<String, Object?> mutableCloneShellBusMap(Map<dynamic, dynamic>? raw) {
  if (raw == null) return <String, Object?>{};
  return <String, Object?>{
    for (final e in raw.entries)
      if (e.key is String) e.key as String: e.value,
  };
}

bool shellBusDeepEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key)) return false;
      if (!shellBusDeepEquals(entry.value, b[entry.key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!shellBusDeepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}
