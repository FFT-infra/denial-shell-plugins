/// Pure-Dart declarative option schema shared by parts, widgets, and tiles.
///
/// Kept free of Flutter imports so registries and tests run directly under
/// `dart`.
library;

/// Input control kinds supported by declarative option schemas.
enum KitPartOptionKind {
  /// Boolean on/off switch.
  toggle,

  /// Integer slider / stepper within `[min, max]`.
  intRange,

  /// Floating-point slider within `[min, max]`.
  doubleRange,

  /// Single choice among [KitOptionChoice] values.
  choice,

  /// Ordered subset of [KitOptionChoice] values (`List<String>`).
  multiChoice,

  /// Single-line text or format string.
  text,

  /// Color hex (`#RRGGBB` / `#AARRGGBB`) option.
  color,

  /// Named `KitIcons` icon picker option.
  icon,

  /// Ordered free-form `List<String>` option.
  stringList,

  /// Masked / password string option (`obscureText: true`).
  secret,
}

/// One selectable value in a `choice` or `multiChoice` option.
class KitOptionChoice {
  const KitOptionChoice({required this.value, required this.label});

  final String value;
  final String label;
}

/// Declarative descriptor for a single configurable option on a [KitPart],
/// [KitWidgetSpec], or [KitTileSpec].
class KitPartOption {
  const KitPartOption({
    required this.key,
    required this.label,
    required this.kind,
    this.defaultValue,
    this.description = '',
    this.min,
    this.max,
    this.step,
    this.unit = '',
    this.choices = const <KitOptionChoice>[],
    this.placeholder = '',
    this.maxLength,
    this.visibleWhen,
  });

  /// Boolean switch option.
  const KitPartOption.toggle({
    required this.key,
    required this.label,
    bool this.defaultValue = false,
    this.description = '',
    this.visibleWhen,
  }) : kind = KitPartOptionKind.toggle,
       min = null,
       max = null,
       step = null,
       unit = '',
       choices = const <KitOptionChoice>[],
       placeholder = '',
       maxLength = null;

  /// Integer range slider / stepper option.
  const KitPartOption.intRange({
    required this.key,
    required this.label,
    required int this.defaultValue,
    required int this.min,
    required int this.max,
    int this.step = 1,
    this.unit = '',
    this.description = '',
    this.visibleWhen,
  }) : kind = KitPartOptionKind.intRange,
       choices = const <KitOptionChoice>[],
       placeholder = '',
       maxLength = null;

  /// Floating-point range slider option.
  const KitPartOption.doubleRange({
    required this.key,
    required this.label,
    required double this.defaultValue,
    required double this.min,
    required double this.max,
    double? this.step,
    this.unit = '',
    this.description = '',
    this.visibleWhen,
  }) : kind = KitPartOptionKind.doubleRange,
       choices = const <KitOptionChoice>[],
       placeholder = '',
       maxLength = null;

  /// Enumerated string choice option.
  const KitPartOption.choice({
    required this.key,
    required this.label,
    required String this.defaultValue,
    required this.choices,
    this.description = '',
    this.visibleWhen,
  }) : kind = KitPartOptionKind.choice,
       min = null,
       max = null,
       step = null,
       unit = '',
       placeholder = '',
       maxLength = null;

  /// Multi-select string list option.
  const KitPartOption.multiChoice({
    required this.key,
    required this.label,
    required List<String> this.defaultValue,
    required this.choices,
    this.description = '',
    this.visibleWhen,
  }) : kind = KitPartOptionKind.multiChoice,
       min = null,
       max = null,
       step = null,
       unit = '',
       placeholder = '',
       maxLength = null;

  /// Free-form text or format string option.
  const KitPartOption.text({
    required this.key,
    required this.label,
    String this.defaultValue = '',
    this.placeholder = '',
    this.maxLength,
    this.description = '',
    this.visibleWhen,
  }) : kind = KitPartOptionKind.text,
       min = null,
       max = null,
       step = null,
       unit = '',
       choices = const <KitOptionChoice>[];

  /// Color hex picker option.
  const KitPartOption.color({
    required this.key,
    required this.label,
    String this.defaultValue = '#4DA3FF',
    this.description = '',
    this.visibleWhen,
  }) : kind = KitPartOptionKind.color,
       min = null,
       max = null,
       step = null,
       unit = '',
       choices = const <KitOptionChoice>[],
       placeholder = '',
       maxLength = 9;

  /// Icon name picker option.
  const KitPartOption.icon({
    required this.key,
    required this.label,
    String this.defaultValue = 'sparkles',
    this.description = '',
    this.visibleWhen,
  }) : kind = KitPartOptionKind.icon,
       min = null,
       max = null,
       step = null,
       unit = '',
       choices = const <KitOptionChoice>[],
       placeholder = '',
       maxLength = null;

  /// Ordered free-form string list option.
  const KitPartOption.stringList({
    required this.key,
    required this.label,
    List<String> this.defaultValue = const <String>[],
    this.placeholder = '',
    this.description = '',
    this.visibleWhen,
  }) : kind = KitPartOptionKind.stringList,
       min = null,
       max = null,
       step = null,
       unit = '',
       choices = const <KitOptionChoice>[],
       maxLength = null;

  /// Masked password/token text option.
  const KitPartOption.secret({
    required this.key,
    required this.label,
    String this.defaultValue = '',
    this.placeholder = '',
    this.maxLength,
    this.description = '',
    this.visibleWhen,
  }) : kind = KitPartOptionKind.secret,
       min = null,
       max = null,
       step = null,
       unit = '',
       choices = const <KitOptionChoice>[];

  final String key;
  final String label;
  final KitPartOptionKind kind;
  final Object? defaultValue;
  final String description;
  final num? min;
  final num? max;
  final num? step;
  final String unit;
  final List<KitOptionChoice> choices;
  final String placeholder;
  final int? maxLength;
  final Map<String, Object?>? visibleWhen;

  /// Returns whether this option should be shown given resolved [values].
  bool isVisibleWith(Map<String, Object?> values) {
    final cond = visibleWhen;
    if (cond == null || cond.isEmpty) return true;
    for (final entry in cond.entries) {
      final actual = values[entry.key];
      final expected = entry.value;
      if (expected is List) {
        if (!expected.contains(actual)) return false;
      } else if (actual != expected) {
        return false;
      }
    }
    return true;
  }

  /// Validates and normalizes an incoming [raw] value against this option's
  /// constraints, falling back to [defaultValue] when invalid.
  Object? sanitize(Object? raw) {
    final dv = defaultValue;
    final minVal = min;
    final maxLen = maxLength;
    switch (kind) {
      case KitPartOptionKind.toggle:
        if (raw is bool) return raw;
        return dv is bool ? dv : false;

      case KitPartOptionKind.intRange:
        final fallback = dv is int ? dv : (minVal?.round() ?? 0);
        if (raw is! num || !raw.isFinite) return _clampInt(fallback);
        return _clampInt(raw.round());

      case KitPartOptionKind.doubleRange:
        final fallback = dv is num
            ? dv.toDouble()
            : (minVal?.toDouble() ?? 0.0);
        if (raw is! num || !raw.isFinite) return _clampDouble(fallback);
        return _clampDouble(raw.toDouble());

      case KitPartOptionKind.choice:
        final allowed = <String>{for (final c in choices) c.value};
        if (raw is String && (allowed.isEmpty || allowed.contains(raw))) {
          return raw;
        }
        return dv is String
            ? dv
            : (choices.isNotEmpty ? choices.first.value : '');

      case KitPartOptionKind.multiChoice:
        final allowed = <String>{for (final c in choices) c.value};
        if (raw is Iterable) {
          final seen = <String>{};
          final out = <String>[];
          for (final item in raw) {
            if (item is! String) continue;
            if (allowed.isNotEmpty && !allowed.contains(item)) continue;
            if (seen.add(item)) out.add(item);
          }
          return out;
        }
        if (dv is List<String>) {
          return List<String>.of(dv);
        }
        return const <String>[];

      case KitPartOptionKind.text:
      case KitPartOptionKind.secret:
      case KitPartOptionKind.icon:
        if (raw is String) {
          if (maxLen != null && maxLen > 0 && raw.length > maxLen) {
            return raw.substring(0, maxLen);
          }
          return raw;
        }
        return dv is String ? dv : '';

      case KitPartOptionKind.color:
        if (raw is String &&
            RegExp(r'^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$').hasMatch(raw.trim())) {
          return raw.trim();
        }
        return dv is String ? dv : '#4DA3FF';

      case KitPartOptionKind.stringList:
        if (raw is Iterable) {
          return <String>[
            for (final item in raw)
              if (item != null && item.toString().trim().isNotEmpty)
                item.toString().trim(),
          ];
        }
        if (dv is List<String>) return List<String>.of(dv);
        return const <String>[];
    }
  }

  int _clampInt(int value) {
    var out = value;
    final minVal = min;
    final maxVal = max;
    if (minVal != null && out < minVal.round()) out = minVal.round();
    if (maxVal != null && out > maxVal.round()) out = maxVal.round();
    return out;
  }

  double _clampDouble(double value) {
    var out = value;
    final minVal = min;
    final maxVal = max;
    if (minVal != null && out < minVal.toDouble()) out = minVal.toDouble();
    if (maxVal != null && out > maxVal.toDouble()) out = maxVal.toDouble();
    return out;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'key': key,
    'label': label,
    'kind': kind.name,
    if (defaultValue != null) 'defaultValue': defaultValue,
    if (description.isNotEmpty) 'description': description,
    if (min != null) 'min': min,
    if (max != null) 'max': max,
    if (step != null) 'step': step,
    if (unit.isNotEmpty) 'unit': unit,
    if (choices.isNotEmpty)
      'choices': <Map<String, Object?>>[
        for (final c in choices)
          <String, Object?>{'value': c.value, 'label': c.label},
      ],
    if (placeholder.isNotEmpty) 'placeholder': placeholder,
    if (maxLength != null) 'maxLength': maxLength,
    if (visibleWhen != null && visibleWhen!.isNotEmpty)
      'visibleWhen': visibleWhen,
  };

  static KitPartOption? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final key = raw['key']?.toString().trim() ?? '';
    final label = raw['label']?.toString().trim() ?? key;
    if (key.isEmpty) return null;
    final rawKind = raw['kind']?.toString().trim() ?? 'text';
    final kind = KitPartOptionKind.values.firstWhere(
      (k) => k.name == rawKind,
      orElse: () => KitPartOptionKind.text,
    );
    final rawChoices = raw['choices'];
    final choices = <KitOptionChoice>[
      if (rawChoices is List)
        for (final item in rawChoices)
          if (item is Map && item['value'] != null)
            KitOptionChoice(
              value: item['value'].toString(),
              label: (item['label'] ?? item['value']).toString(),
            ),
    ];
    return KitPartOption(
      key: key,
      label: label,
      kind: kind,
      defaultValue: raw['defaultValue'],
      description: raw['description']?.toString() ?? '',
      min: raw['min'] is num ? raw['min'] as num : null,
      max: raw['max'] is num ? raw['max'] as num : null,
      step: raw['step'] is num ? raw['step'] as num : null,
      unit: raw['unit']?.toString() ?? '',
      choices: List<KitOptionChoice>.unmodifiable(choices),
      placeholder: raw['placeholder']?.toString() ?? '',
      maxLength: raw['maxLength'] is num ? (raw['maxLength'] as num).toInt() : null,
      visibleWhen: raw['visibleWhen'] is Map
          ? <String, Object?>{
              for (final e in (raw['visibleWhen'] as Map).entries)
                e.key.toString(): e.value,
            }
          : null,
    );
  }
}

/// Resolves effective options by layering [schema] defaults, [defaultOptions],
/// and sanitized [overrides].
Map<String, Object?> resolveKitOptions(
  List<KitPartOption> schema,
  Map<String, Object?> defaultOptions, [
  Map<String, Object?>? overrides,
]) {
  final out = <String, Object?>{};
  for (final opt in schema) {
    out[opt.key] = opt.sanitize(opt.defaultValue);
  }
  for (final entry in defaultOptions.entries) {
    out[entry.key] = entry.value;
  }
  if (overrides != null) {
    final byKey = <String, KitPartOption>{
      for (final opt in schema) opt.key: opt,
    };
    for (final entry in overrides.entries) {
      final descriptor = byKey[entry.key];
      out[entry.key] = descriptor != null
          ? descriptor.sanitize(entry.value)
          : entry.value;
    }
  }
  return Map<String, Object?>.unmodifiable(out);
}
