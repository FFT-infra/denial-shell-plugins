import 'dart:convert';

/// Label formatting styles for workspace indicators and overview headers.
///
/// Pure Dart (no Flutter import) so unit tests run directly under `dart`.
enum WorkspaceLabelStyle {
  dots,
  numbers,
  roman,
  kanji,
  pills;

  String get key => name;

  static WorkspaceLabelStyle parse(
    Object? value, {
    WorkspaceLabelStyle fallback = WorkspaceLabelStyle.dots,
  }) => switch (value) {
    'dots' => WorkspaceLabelStyle.dots,
    'numbers' => WorkspaceLabelStyle.numbers,
    'roman' => WorkspaceLabelStyle.roman,
    'kanji' => WorkspaceLabelStyle.kanji,
    'pills' => WorkspaceLabelStyle.pills,
    _ => fallback,
  };
}

/// Pure-Dart helpers for workspace custom names, label formatting styles,
/// and safe JSON map serialization.
abstract final class WorkspaceNames {
  static const List<(int, String)> _romanNumerals = <(int, String)>[
    (1000, 'M'),
    (900, 'CM'),
    (500, 'D'),
    (400, 'CD'),
    (100, 'C'),
    (90, 'XC'),
    (50, 'L'),
    (40, 'XL'),
    (10, 'X'),
    (9, 'IX'),
    (5, 'V'),
    (4, 'IV'),
    (1, 'I'),
  ];

  static const List<String> _kanjiDigits = <String>[
    '',
    '一',
    '二',
    '三',
    '四',
    '五',
    '六',
    '七',
    '八',
    '九',
  ];

  /// Returns the trimmed custom name for 1-based workspace [index], or `null`
  /// if absent/blank.
  static String? customName(Map<int, String> names, int index) {
    if (index < 1) return null;
    final raw = names[index];
    if (raw == null) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Normalizes [names] by trimming strings, dropping invalid indices (`< 1`)
  /// and blank values, and sorting keys in ascending workspace order.
  static Map<int, String> sanitize(Map<int, String> names) {
    final cleaned = <int, String>{};
    final keys = names.keys.where((k) => k >= 1).toList()..sort();
    for (final key in keys) {
      final value = names[key]?.trim();
      if (value != null && value.isNotEmpty) {
        cleaned[key] = value;
      }
    }
    return Map<int, String>.unmodifiable(cleaned);
  }

  /// Returns an updated map with workspace [index] set to [name] (or removed
  /// when [name] is null/blank).
  static Map<int, String> withName(
    Map<int, String> names,
    int index,
    String? name,
  ) {
    if (index < 1) return sanitize(names);
    final next = Map<int, String>.of(names);
    final trimmed = name?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      next.remove(index);
    } else {
      next[index] = trimmed;
    }
    return sanitize(next);
  }

  /// Safely deserializes a JSON map (`Map<String, Object?>` or `Map<int, Object?>`
  /// or JSON string) into a sorted `Map<int, String>`. Malformed entries are
  /// ignored instead of throwing.
  static Map<int, String> fromJson(Object? raw) {
    Object? source = raw;
    if (source is String) {
      final trimmed = source.trim();
      if (trimmed.isEmpty) return const <int, String>{};
      try {
        source = jsonDecode(trimmed);
      } on FormatException {
        return const <int, String>{};
      }
    }
    if (source is! Map) return const <int, String>{};

    final parsed = <int, String>{};
    for (final entry in source.entries) {
      final key = switch (entry.key) {
        final int i => i,
        final String s => int.tryParse(s.trim()),
        _ => null,
      };
      if (key == null || key < 1) continue;
      if (entry.value is! String) continue;
      final value = (entry.value as String).trim();
      if (value.isEmpty) continue;
      parsed[key] = value;
    }
    return sanitize(parsed);
  }

  /// Serializes [names] into a JSON-compatible `Map<String, String>` sorted by
  /// workspace index.
  static Map<String, String> toJson(Map<int, String> names) {
    final cleaned = sanitize(names);
    return <String, String>{
      for (final entry in cleaned.entries) '${entry.key}': entry.value,
    };
  }

  /// Encodes [names] to a JSON string.
  static String encodeJsonString(Map<int, String> names) =>
      jsonEncode(toJson(names));

  /// Formats a 1-based workspace [index] in the requested [style].
  static String formatIndex(int index, WorkspaceLabelStyle style) {
    return switch (style) {
      WorkspaceLabelStyle.dots => '•',
      WorkspaceLabelStyle.numbers || WorkspaceLabelStyle.pills => '$index',
      WorkspaceLabelStyle.roman => toRoman(index),
      WorkspaceLabelStyle.kanji => toKanji(index),
    };
  }

  /// Formats an indicator/pill label for workspace [index].
  ///
  /// When [preferCustomName] is true and a custom name exists in [names],
  /// returns the custom name (truncated to [maxCustomLength] if provided).
  /// Otherwise formats [index] according to [style].
  static String formatLabel(
    int index, {
    WorkspaceLabelStyle style = WorkspaceLabelStyle.numbers,
    Map<int, String> names = const <int, String>{},
    bool preferCustomName = true,
    int? maxCustomLength,
  }) {
    if (preferCustomName) {
      final custom = customName(names, index);
      if (custom != null) {
        if (maxCustomLength != null &&
            maxCustomLength > 1 &&
            custom.length > maxCustomLength) {
          return '${custom.substring(0, maxCustomLength - 1)}…';
        }
        return custom;
      }
    }
    return formatIndex(index, style);
  }

  /// Formats a title suitable for workspace overview cards or tooltips
  /// (e.g. custom name if set, or `'Desktop I'` / `'Desktop 1'`).
  static String formatCardTitle(
    int index, {
    Map<int, String> names = const <int, String>{},
    String defaultPrefix = 'Desktop',
    WorkspaceLabelStyle style = WorkspaceLabelStyle.numbers,
  }) {
    final custom = customName(names, index);
    if (custom != null) return custom;
    final suffix = style == WorkspaceLabelStyle.dots ||
            style == WorkspaceLabelStyle.pills
        ? '$index'
        : formatIndex(index, style);
    return defaultPrefix.isEmpty ? suffix : '$defaultPrefix $suffix';
  }

  /// Converts a positive integer `1..3999` into uppercase Roman numerals.
  /// Values outside that range fall back to decimal string representation.
  static String toRoman(int number) {
    if (number < 1 || number >= 4000) return '$number';
    var remaining = number;
    final buffer = StringBuffer();
    for (final (value, symbol) in _romanNumerals) {
      while (remaining >= value) {
        buffer.write(symbol);
        remaining -= value;
      }
    }
    return buffer.toString();
  }

  /// Converts a positive integer `1..99` into Kanji/Chinese numerals
  /// (`一`..`九十九`). Values outside that range fall back to decimal.
  static String toKanji(int number) {
    if (number < 1 || number > 99) return '$number';
    if (number < 10) return _kanjiDigits[number];
    final tens = number ~/ 10;
    final ones = number % 10;
    final tensPrefix = tens == 1 ? '' : _kanjiDigits[tens];
    final onesSuffix = ones == 0 ? '' : _kanjiDigits[ones];
    return '$tensPrefix十$onesSuffix';
  }
}
