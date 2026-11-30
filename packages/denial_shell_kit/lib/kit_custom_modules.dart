/// Custom Waybar-compatible bar modules (plain text or Waybar JSON protocol)
/// and shared registry.
///
/// Pure Dart (no Flutter import) so unit tests run directly under `dart`.
library;

import 'dart:convert';

/// Output format produced by a custom bar module command.
enum KitCustomModuleFormat {
  plain,
  waybarJson;

  static KitCustomModuleFormat parse(Object? value) => switch (value) {
    'waybarJson' || 'json' || 'waybar' => KitCustomModuleFormat.waybarJson,
    _ => KitCustomModuleFormat.plain,
  };
}

/// Parsed output of a single custom bar module execution.
class KitCustomModuleOutput {
  const KitCustomModuleOutput({
    this.text = '',
    this.tooltip = '',
    this.cssClass = '',
    this.alt = '',
    this.percentage,
  });

  final String text;
  final String tooltip;
  final String cssClass;
  final String alt;
  final double? percentage;

  bool get isEmpty => text.trim().isEmpty;
}

/// Parses [stdout] from a custom bar module script according to [format].
///
/// For [KitCustomModuleFormat.waybarJson], parses Waybar's JSON protocol
/// (`{"text": "...", "alt": "...", "tooltip": "...", "class": "...",
/// "percentage": 75}`) and falls back gracefully to plain text if stdout is
/// not valid JSON.
KitCustomModuleOutput parseCustomModuleOutput(
  String stdout,
  KitCustomModuleFormat format,
) {
  final trimmed = stdout.trim();
  if (trimmed.isEmpty) return const KitCustomModuleOutput();
  if (format == KitCustomModuleFormat.plain) {
    final firstLine = trimmed.split(RegExp(r'\r?\n')).first.trim();
    return KitCustomModuleOutput(text: firstLine);
  }

  Map<Object?, Object?>? decoded = _tryDecodeMap(trimmed);
  if (decoded == null) {
    final lines = trimmed.split(RegExp(r'\r?\n'));
    for (var i = lines.length - 1; i >= 0; i--) {
      final candidate = lines[i].trim();
      if (candidate.isEmpty) continue;
      decoded = _tryDecodeMap(candidate);
      if (decoded != null) break;
    }
  }
  if (decoded == null) {
    final firstLine = trimmed.split(RegExp(r'\r?\n')).first.trim();
    return KitCustomModuleOutput(text: firstLine);
  }

  final rawText = decoded['text'];
  final text = rawText is String
      ? rawText
      : (rawText == null ? '' : rawText.toString());
  final rawTooltip = decoded['tooltip'];
  final tooltip = rawTooltip is String
      ? rawTooltip
      : (rawTooltip == null ? '' : rawTooltip.toString());
  final rawAlt = decoded['alt'];
  final alt = rawAlt is String ? rawAlt : '';

  final rawClass = decoded['class'];
  final String cssClass;
  if (rawClass is String) {
    cssClass = rawClass;
  } else if (rawClass is List) {
    cssClass = <String>[
      for (final item in rawClass)
        if (item is String && item.trim().isNotEmpty) item.trim(),
    ].join(' ');
  } else {
    cssClass = '';
  }

  final rawPct = decoded['percentage'];
  final double? percentage = rawPct is num && rawPct.isFinite
      ? rawPct.toDouble().clamp(0.0, 100.0).toDouble()
      : null;

  return KitCustomModuleOutput(
    text: text,
    tooltip: tooltip,
    cssClass: cssClass,
    alt: alt,
    percentage: percentage,
  );
}

Map<Object?, Object?>? _tryDecodeMap(String text) {
  try {
    final value = jsonDecode(text);
    return value is Map ? value : null;
  } on FormatException {
    return null;
  }
}

/// User-defined custom script bar module persisted in config JSON.
class KitCustomBarModuleDef {
  const KitCustomBarModuleDef({
    required this.id,
    required this.label,
    this.iconName,
    this.command = '',
    this.intervalSeconds = 5,
    this.format = KitCustomModuleFormat.plain,
    this.prefix = '',
    this.suffix = '',
    this.maxLength = 36,
    this.onClickCommand = '',
    this.onMiddleClickCommand = '',
    this.onRightClickCommand = '',
    this.onScrollUpCommand = '',
    this.onScrollDownCommand = '',
    this.accentRgb,
    this.showIcon = true,
    this.hideWhenEmpty = false,
  });

  final String id;
  final String label;
  final String? iconName;
  final String command;
  final int intervalSeconds;
  final KitCustomModuleFormat format;
  final String prefix;
  final String suffix;
  final int maxLength;
  final String onClickCommand;
  final String onMiddleClickCommand;
  final String onRightClickCommand;
  final String onScrollUpCommand;
  final String onScrollDownCommand;
  final int? accentRgb;
  final bool showIcon;
  final bool hideWhenEmpty;

  KitCustomBarModuleDef copyWith({
    String? label,
    String? iconName,
    bool clearIconName = false,
    String? command,
    int? intervalSeconds,
    KitCustomModuleFormat? format,
    String? prefix,
    String? suffix,
    int? maxLength,
    String? onClickCommand,
    String? onMiddleClickCommand,
    String? onRightClickCommand,
    String? onScrollUpCommand,
    String? onScrollDownCommand,
    int? accentRgb,
    bool clearAccentRgb = false,
    bool? showIcon,
    bool? hideWhenEmpty,
  }) => KitCustomBarModuleDef(
    id: id,
    label: label ?? this.label,
    iconName: clearIconName ? null : (iconName ?? this.iconName),
    command: command ?? this.command,
    intervalSeconds: (intervalSeconds ?? this.intervalSeconds).clamp(0, 3600),
    format: format ?? this.format,
    prefix: prefix ?? this.prefix,
    suffix: suffix ?? this.suffix,
    maxLength: (maxLength ?? this.maxLength).clamp(4, 120),
    onClickCommand: onClickCommand ?? this.onClickCommand,
    onMiddleClickCommand: onMiddleClickCommand ?? this.onMiddleClickCommand,
    onRightClickCommand: onRightClickCommand ?? this.onRightClickCommand,
    onScrollUpCommand: onScrollUpCommand ?? this.onScrollUpCommand,
    onScrollDownCommand: onScrollDownCommand ?? this.onScrollDownCommand,
    accentRgb: clearAccentRgb ? null : (accentRgb ?? this.accentRgb),
    showIcon: showIcon ?? this.showIcon,
    hideWhenEmpty: hideWhenEmpty ?? this.hideWhenEmpty,
  );

  Map<String, Object?> toJson() {
    final icon = iconName;
    final rgb = accentRgb;
    return <String, Object?>{
      'id': id,
      'label': label,
      if (icon != null && icon.isNotEmpty) 'iconName': icon,
      if (command.isNotEmpty) 'command': command,
      'intervalSeconds': intervalSeconds.clamp(0, 3600),
      'format': format.name,
      if (prefix.isNotEmpty) 'prefix': prefix,
      if (suffix.isNotEmpty) 'suffix': suffix,
      'maxLength': maxLength.clamp(4, 120),
      if (onClickCommand.isNotEmpty) 'onClickCommand': onClickCommand,
      if (onMiddleClickCommand.isNotEmpty)
        'onMiddleClickCommand': onMiddleClickCommand,
      if (onRightClickCommand.isNotEmpty)
        'onRightClickCommand': onRightClickCommand,
      if (onScrollUpCommand.isNotEmpty) 'onScrollUpCommand': onScrollUpCommand,
      if (onScrollDownCommand.isNotEmpty)
        'onScrollDownCommand': onScrollDownCommand,
      'accentRgb': ?rgb,
      'showIcon': showIcon,
      'hideWhenEmpty': hideWhenEmpty,
    };
  }

  static KitCustomBarModuleDef? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final rawId = raw['id'];
    final rawLabel = raw['label'];
    if (rawId is! String ||
        rawId.trim().isEmpty ||
        rawLabel is! String ||
        rawLabel.trim().isEmpty) {
      return null;
    }
    final cleanId = rawId.trim();
    final icon = raw['iconName'];
    final interval = raw['intervalSeconds'];
    final maxLen = raw['maxLength'];
    final rgb = raw['accentRgb'];
    return KitCustomBarModuleDef(
      id: cleanId.startsWith('custom.') ? cleanId : 'custom.$cleanId',
      label: rawLabel.trim(),
      iconName: icon is String && icon.isNotEmpty ? icon : null,
      command: raw['command'] is String ? raw['command'] as String : '',
      intervalSeconds: interval is num ? interval.round().clamp(0, 3600) : 5,
      format: KitCustomModuleFormat.parse(raw['format']),
      prefix: raw['prefix'] is String ? raw['prefix'] as String : '',
      suffix: raw['suffix'] is String ? raw['suffix'] as String : '',
      maxLength: maxLen is num ? maxLen.round().clamp(4, 120) : 36,
      onClickCommand: raw['onClickCommand'] is String
          ? raw['onClickCommand'] as String
          : '',
      onMiddleClickCommand: raw['onMiddleClickCommand'] is String
          ? raw['onMiddleClickCommand'] as String
          : '',
      onRightClickCommand: raw['onRightClickCommand'] is String
          ? raw['onRightClickCommand'] as String
          : '',
      onScrollUpCommand: raw['onScrollUpCommand'] is String
          ? raw['onScrollUpCommand'] as String
          : '',
      onScrollDownCommand: raw['onScrollDownCommand'] is String
          ? raw['onScrollDownCommand'] as String
          : '',
      accentRgb: rgb is int ? rgb : null,
      showIcon: raw['showIcon'] is bool ? raw['showIcon'] as bool : true,
      hideWhenEmpty: raw['hideWhenEmpty'] is bool
          ? raw['hideWhenEmpty'] as bool
          : false,
    );
  }
}

/// Process-wide registry for user custom bar modules (`custom.<slug>`).
class KitCustomBarModuleRegistry {
  final Map<String, KitCustomBarModuleDef> _modules =
      <String, KitCustomBarModuleDef>{};
  final List<void Function()> _listeners = <void Function()>[];

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  List<KitCustomBarModuleDef> get all =>
      List<KitCustomBarModuleDef>.unmodifiable(_modules.values);

  KitCustomBarModuleDef? byId(String id) => _modules[id];

  void register(KitCustomBarModuleDef def, {bool notify = true}) {
    final normalized = def.id.startsWith('custom.')
        ? def
        : KitCustomBarModuleDef(
            id: 'custom.${def.id}',
            label: def.label,
            iconName: def.iconName,
            command: def.command,
            intervalSeconds: def.intervalSeconds,
            format: def.format,
            prefix: def.prefix,
            suffix: def.suffix,
            maxLength: def.maxLength,
            onClickCommand: def.onClickCommand,
            onMiddleClickCommand: def.onMiddleClickCommand,
            onRightClickCommand: def.onRightClickCommand,
            onScrollUpCommand: def.onScrollUpCommand,
            onScrollDownCommand: def.onScrollDownCommand,
            accentRgb: def.accentRgb,
            showIcon: def.showIcon,
            hideWhenEmpty: def.hideWhenEmpty,
          );
    _modules[normalized.id] = normalized;
    if (notify) _notify();
  }

  void remove(String id) {
    if (_modules.remove(id) != null) {
      _notify();
    }
  }

  void loadJson(Object? raw, {bool notify = true}) {
    _modules.clear();
    if (raw is List) {
      for (final item in raw) {
        final def = KitCustomBarModuleDef.fromJson(item);
        if (def != null) _modules[def.id] = def;
      }
    }
    if (notify) _notify();
  }

  List<Map<String, Object?>> exportJson() => <Map<String, Object?>>[
    for (final def in _modules.values) def.toJson(),
  ];

  String freshId(String label) {
    final slug = label
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final base = slug.isEmpty ? 'module' : slug;
    var candidate = 'custom.$base';
    var n = 2;
    while (_modules.containsKey(candidate)) {
      candidate = 'custom.${base}_$n';
      n++;
    }
    return candidate;
  }
}

/// Shared custom bar module registry across Denial shell plugins.
final KitCustomBarModuleRegistry kitCustomBarModules =
    KitCustomBarModuleRegistry();
