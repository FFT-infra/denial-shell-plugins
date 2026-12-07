/// Pure-Dart declarative `ShellSettingsBlueprint` protocol for preset-adaptive
/// Settings hubs, custom preset layouts, and JS pack custom settings pages.
///
/// Kept 100% Flutter-free so pure-Dart unit tests can verify JSON round-trips,
/// hub/tab/section filtering, `visibleWhen` predicates, and `showAllUnderlying`
/// bypasses directly.
library;

/// Supported operators for [ShellSettingsVisibleWhen] predicates.
enum ShellSettingsVisibilityOp {
  eq,
  neq,
  truthy,
  falsy;

  static ShellSettingsVisibilityOp parse(Object? raw) => switch (raw) {
    'eq' || '==' || 'equals' => ShellSettingsVisibilityOp.eq,
    'neq' || '!=' || 'notEquals' => ShellSettingsVisibilityOp.neq,
    'falsy' || 'false' || 'not' || '!' => ShellSettingsVisibilityOp.falsy,
    _ => ShellSettingsVisibilityOp.truthy,
  };
}

/// Declarative predicate controlling whether a settings section or row is shown
/// for the active option values.
///
/// Supports both structured JSON (`{"key": "shape", "op": "eq", "value": "floating"}`)
/// and compact string expressions (`"shape == 'floating'"`, `"shape != 'strip'"`,
/// `"!collapseItems"`, `"collapseItems"`).
class ShellSettingsVisibleWhen {
  const ShellSettingsVisibleWhen({
    required this.key,
    this.op = ShellSettingsVisibilityOp.truthy,
    this.value,
  });

  final String key;
  final ShellSettingsVisibilityOp op;
  final Object? value;

  bool evaluate(Map<String, Object?> values) {
    final actual = values[key];
    return switch (op) {
      ShellSettingsVisibilityOp.eq => _valuesEqual(actual, value),
      ShellSettingsVisibilityOp.neq => !_valuesEqual(actual, value),
      ShellSettingsVisibilityOp.truthy => _isTruthy(actual),
      ShellSettingsVisibilityOp.falsy => !_isTruthy(actual),
    };
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'key': key,
    'op': op.name,
    if (value != null) 'value': value,
  };

  static ShellSettingsVisibleWhen? fromJson(Object? raw) {
    if (raw == null) return null;
    if (raw is String) return parseExpression(raw);
    if (raw is! Map) return null;
    final key = raw['key']?.toString().trim() ?? '';
    if (key.isEmpty) return null;
    final hasExplicitOp = raw.containsKey('op');
    final hasValue = raw.containsKey('value');
    final op = hasExplicitOp
        ? ShellSettingsVisibilityOp.parse(raw['op'])
        : (hasValue
              ? ShellSettingsVisibilityOp.eq
              : ShellSettingsVisibilityOp.truthy);
    return ShellSettingsVisibleWhen(key: key, op: op, value: raw['value']);
  }

  /// Parses compact expressions such as `shape == 'floating'`,
  /// `trayFold != inline`, `!collapseItems`, or `collapseItems`.
  static ShellSettingsVisibleWhen? parseExpression(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final eqIdx = trimmed.indexOf('==');
    final neqIdx = trimmed.indexOf('!=');
    if (neqIdx > 0) {
      final key = trimmed.substring(0, neqIdx).trim();
      final rhs = trimmed.substring(neqIdx + 2).trim();
      if (key.isEmpty) return null;
      return ShellSettingsVisibleWhen(
        key: key,
        op: ShellSettingsVisibilityOp.neq,
        value: _parseLiteral(rhs),
      );
    }
    if (eqIdx > 0) {
      final key = trimmed.substring(0, eqIdx).trim();
      final rhs = trimmed.substring(eqIdx + 2).trim();
      if (key.isEmpty) return null;
      return ShellSettingsVisibleWhen(
        key: key,
        op: ShellSettingsVisibilityOp.eq,
        value: _parseLiteral(rhs),
      );
    }
    if (trimmed.startsWith('!')) {
      final key = trimmed.substring(1).trim();
      if (key.isEmpty) return null;
      return ShellSettingsVisibleWhen(
        key: key,
        op: ShellSettingsVisibilityOp.falsy,
      );
    }
    return ShellSettingsVisibleWhen(
      key: trimmed,
      op: ShellSettingsVisibilityOp.truthy,
    );
  }

  static Object? _parseLiteral(String token) {
    if (token == 'null') return null;
    if (token == 'true') return true;
    if (token == 'false') return false;
    if ((token.startsWith("'") && token.endsWith("'")) ||
        (token.startsWith('"') && token.endsWith('"'))) {
      if (token.length >= 2) {
        return token.substring(1, token.length - 1);
      }
    }
    final numVal = num.tryParse(token);
    if (numVal != null) return numVal;
    return token;
  }

  static bool _isTruthy(Object? v) {
    if (v == null) return false;
    if (v is bool) return v;
    if (v is num) return v != 0 && !v.isNaN;
    if (v is String) {
      final s = v.trim().toLowerCase();
      return s.isNotEmpty && s != 'false' && s != '0' && s != 'null';
    }
    if (v is Iterable) return v.isNotEmpty;
    if (v is Map) return v.isNotEmpty;
    return true;
  }

  static bool _valuesEqual(Object? a, Object? b) {
    if (a == b) return true;
    if (a is num && b is num) return a.toDouble() == b.toDouble();
    if (a != null && b != null) return a.toString() == b.toString();
    return false;
  }
}

/// Per-hub adaptation rule inside a [ShellSettingsBlueprint].
class ShellSettingsHubOverride {
  const ShellSettingsHubOverride({
    this.title,
    this.zhTitle,
    this.subtitle,
    this.zhSubtitle,
    this.hiddenTabs = const <String>[],
    this.hiddenSections = const <String>[],
    this.preferredTab,
    this.order,
    this.hidden = false,
  });

  final String? title;
  final String? zhTitle;
  final String? subtitle;
  final String? zhSubtitle;
  final List<String> hiddenTabs;
  final List<String> hiddenSections;
  final String? preferredTab;
  final int? order;
  final bool hidden;

  bool get isEmpty =>
      (title == null || title!.isEmpty) &&
      (zhTitle == null || zhTitle!.isEmpty) &&
      (subtitle == null || subtitle!.isEmpty) &&
      (zhSubtitle == null || zhSubtitle!.isEmpty) &&
      hiddenTabs.isEmpty &&
      hiddenSections.isEmpty &&
      (preferredTab == null || preferredTab!.isEmpty) &&
      order == null &&
      !hidden;

  bool get hasHiddenItems =>
      hidden || hiddenTabs.isNotEmpty || hiddenSections.isNotEmpty;

  String displayTitle({required bool chinese, required String fallback}) {
    if (chinese && zhTitle != null && zhTitle!.trim().isNotEmpty) {
      return zhTitle!.trim();
    }
    if (title != null && title!.trim().isNotEmpty) {
      return title!.trim();
    }
    return fallback;
  }

  String? displaySubtitle({required bool chinese, String? fallback}) {
    if (chinese && zhSubtitle != null && zhSubtitle!.trim().isNotEmpty) {
      return zhSubtitle!.trim();
    }
    if (subtitle != null && subtitle!.trim().isNotEmpty) {
      return subtitle!.trim();
    }
    return fallback;
  }

  ShellSettingsHubOverride merge(ShellSettingsHubOverride other) =>
      ShellSettingsHubOverride(
        title: other.title ?? title,
        zhTitle: other.zhTitle ?? zhTitle,
        subtitle: other.subtitle ?? subtitle,
        zhSubtitle: other.zhSubtitle ?? zhSubtitle,
        hiddenTabs: List<String>.unmodifiable(<String>{
          ...hiddenTabs,
          ...other.hiddenTabs,
        }),
        hiddenSections: List<String>.unmodifiable(<String>{
          ...hiddenSections,
          ...other.hiddenSections,
        }),
        preferredTab: other.preferredTab ?? preferredTab,
        order: other.order ?? order,
        hidden: other.hidden || hidden,
      );

  Map<String, Object?> toJson() => <String, Object?>{
    if (title != null && title!.isNotEmpty) 'title': title,
    if (zhTitle != null && zhTitle!.isNotEmpty) 'zhTitle': zhTitle,
    if (subtitle != null && subtitle!.isNotEmpty) 'subtitle': subtitle,
    if (zhSubtitle != null && zhSubtitle!.isNotEmpty) 'zhSubtitle': zhSubtitle,
    if (hiddenTabs.isNotEmpty) 'hiddenTabs': hiddenTabs,
    if (hiddenSections.isNotEmpty) 'hiddenSections': hiddenSections,
    if (preferredTab != null && preferredTab!.isNotEmpty)
      'preferredTab': preferredTab,
    if (order != null) 'order': order,
    if (hidden) 'hidden': true,
  };

  static ShellSettingsHubOverride? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final parsed = ShellSettingsHubOverride(
      title: _cleanText(raw['title']),
      zhTitle: _cleanText(raw['zhTitle']),
      subtitle: _cleanText(raw['subtitle']),
      zhSubtitle: _cleanText(raw['zhSubtitle']),
      hiddenTabs: _stringList(raw['hiddenTabs']),
      hiddenSections: _stringList(raw['hiddenSections']),
      preferredTab: _cleanText(raw['preferredTab']),
      order: raw['order'] is num ? (raw['order'] as num).round() : null,
      hidden: raw['hidden'] == true,
    );
    return parsed.isEmpty ? null : parsed;
  }
}

/// Structured custom section declared by a preset or JS pack.
class ShellSettingsSectionSpec {
  const ShellSettingsSectionSpec({
    required this.id,
    required this.title,
    this.hubId = 'shell.home',
    this.tabId,
    this.zhTitle = '',
    this.description = '',
    this.zhDescription = '',
    this.optionKeys = const <String>[],
    this.visibleWhen,
  });

  final String id;
  final String hubId;
  final String? tabId;
  final String title;
  final String zhTitle;
  final String description;
  final String zhDescription;
  final List<String> optionKeys;
  final ShellSettingsVisibleWhen? visibleWhen;

  String displayTitle({required bool chinese}) =>
      chinese && zhTitle.isNotEmpty ? zhTitle : title;

  String displayDescription({required bool chinese}) =>
      chinese && zhDescription.isNotEmpty ? zhDescription : description;

  bool isVisible(Map<String, Object?> values) =>
      visibleWhen == null || visibleWhen!.evaluate(values);

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'hubId': hubId,
    if (tabId != null && tabId!.isNotEmpty) 'tabId': tabId,
    'title': title,
    if (zhTitle.isNotEmpty) 'zhTitle': zhTitle,
    if (description.isNotEmpty) 'description': description,
    if (zhDescription.isNotEmpty) 'zhDescription': zhDescription,
    if (optionKeys.isNotEmpty) 'optionKeys': optionKeys,
    if (visibleWhen != null) 'visibleWhen': visibleWhen!.toJson(),
  };

  static ShellSettingsSectionSpec? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = _cleanText(raw['id']);
    final title = _cleanText(raw['title']) ?? id;
    if (id == null || title == null) return null;
    return ShellSettingsSectionSpec(
      id: id,
      hubId: _cleanText(raw['hubId']) ?? 'shell.home',
      tabId: _cleanText(raw['tabId']),
      title: title,
      zhTitle: _cleanText(raw['zhTitle']) ?? '',
      description: _cleanText(raw['description']) ?? '',
      zhDescription: _cleanText(raw['zhDescription']) ?? '',
      optionKeys: _stringList(raw['optionKeys']),
      visibleWhen: ShellSettingsVisibleWhen.fromJson(raw['visibleWhen']),
    );
  }
}

/// Dedicated custom settings page declared by a JS pack or user preset.
class ShellSettingsPageSpec {
  const ShellSettingsPageSpec({
    required this.id,
    required this.title,
    this.zhTitle = '',
    this.subtitle = '',
    this.zhSubtitle = '',
    this.icon = 'sliders',
    this.order = 150,
    this.sections = const <ShellSettingsSectionSpec>[],
  });

  final String id;
  final String title;
  final String zhTitle;
  final String subtitle;
  final String zhSubtitle;
  final String icon;
  final int order;
  final List<ShellSettingsSectionSpec> sections;

  String displayTitle({required bool chinese}) =>
      chinese && zhTitle.isNotEmpty ? zhTitle : title;

  String displaySubtitle({required bool chinese}) =>
      chinese && zhSubtitle.isNotEmpty ? zhSubtitle : subtitle;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    if (zhTitle.isNotEmpty) 'zhTitle': zhTitle,
    if (subtitle.isNotEmpty) 'subtitle': subtitle,
    if (zhSubtitle.isNotEmpty) 'zhSubtitle': zhSubtitle,
    'icon': icon,
    'order': order,
    if (sections.isNotEmpty)
      'sections': <Object?>[for (final s in sections) s.toJson()],
  };

  static ShellSettingsPageSpec? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = _cleanText(raw['id']);
    final title = _cleanText(raw['title']) ?? id;
    if (id == null || title == null) return null;
    final sections = <ShellSettingsSectionSpec>[];
    if (raw['sections'] is List) {
      for (final item in raw['sections'] as List) {
        final parsed = ShellSettingsSectionSpec.fromJson(item);
        if (parsed != null) sections.add(parsed);
      }
    }
    return ShellSettingsPageSpec(
      id: id,
      title: title,
      zhTitle: _cleanText(raw['zhTitle']) ?? '',
      subtitle: _cleanText(raw['subtitle']) ?? '',
      zhSubtitle: _cleanText(raw['zhSubtitle']) ?? '',
      icon: _cleanText(raw['icon']) ?? 'sliders',
      order: raw['order'] is num ? (raw['order'] as num).round() : 150,
      sections: List<ShellSettingsSectionSpec>.unmodifiable(sections),
    );
  }
}

/// Complete declarative settings adaptation blueprint attached to a built-in
/// `ShellManifest`, user `ShellPreset`, or QuickJS-ng shell pack.
class ShellSettingsBlueprint {
  const ShellSettingsBlueprint({
    this.hubOverrides = const <String, ShellSettingsHubOverride>{},
    this.customPages = const <ShellSettingsPageSpec>[],
    this.customSections = const <ShellSettingsSectionSpec>[],
    this.hubOrder = const <String>[],
  });

  static const ShellSettingsBlueprint empty = ShellSettingsBlueprint();

  final Map<String, ShellSettingsHubOverride> hubOverrides;
  final List<ShellSettingsPageSpec> customPages;
  final List<ShellSettingsSectionSpec> customSections;
  final List<String> hubOrder;

  bool get isEmpty =>
      hubOverrides.isEmpty &&
      customPages.isEmpty &&
      customSections.isEmpty &&
      hubOrder.isEmpty;

  bool get hasHiddenItems =>
      hubOverrides.values.any((o) => o.hasHiddenItems);

  ShellSettingsHubOverride? overrideFor(String hubId) => hubOverrides[hubId];

  bool isHubVisible(String hubId, {bool showAllUnderlying = false}) {
    if (showAllUnderlying) return true;
    return !(hubOverrides[hubId]?.hidden ?? false);
  }

  bool isTabVisible(
    String hubId,
    String tabId, {
    bool showAllUnderlying = false,
  }) {
    if (showAllUnderlying) return true;
    final ov = hubOverrides[hubId];
    if (ov == null) return true;
    return !ov.hiddenTabs.contains(tabId);
  }

  bool isSectionVisible(
    String hubId,
    String sectionId, {
    bool showAllUnderlying = false,
  }) {
    if (showAllUnderlying) return true;
    final ov = hubOverrides[hubId];
    if (ov == null) return true;
    return !ov.hiddenSections.contains(sectionId);
  }

  bool hasHiddenForHub(String hubId) =>
      hubOverrides[hubId]?.hasHiddenItems ?? false;

  String? preferredTabFor(String hubId) => hubOverrides[hubId]?.preferredTab;

  int effectiveHubOrder(String hubId, int defaultOrder) {
    final explicitOrder = hubOverrides[hubId]?.order;
    if (explicitOrder != null) return explicitOrder;
    final idx = hubOrder.indexOf(hubId);
    if (idx >= 0) return 100 + idx * 10;
    return defaultOrder;
  }

  List<ShellSettingsSectionSpec> sectionsFor(
    String hubId, {
    String? tabId,
    Map<String, Object?> values = const <String, Object?>{},
    bool showAllUnderlying = false,
  }) => <ShellSettingsSectionSpec>[
    for (final sec in customSections)
      if (sec.hubId == hubId &&
          (tabId == null || sec.tabId == null || sec.tabId == tabId) &&
          (showAllUnderlying || sec.isVisible(values)))
        sec,
  ];

  ShellSettingsBlueprint merge(ShellSettingsBlueprint other) {
    if (isEmpty) return other;
    if (other.isEmpty) return this;
    final mergedHubs = <String, ShellSettingsHubOverride>{...hubOverrides};
    for (final entry in other.hubOverrides.entries) {
      final prev = mergedHubs[entry.key];
      mergedHubs[entry.key] =
          prev == null ? entry.value : prev.merge(entry.value);
    }
    return ShellSettingsBlueprint(
      hubOverrides: Map<String, ShellSettingsHubOverride>.unmodifiable(
        mergedHubs,
      ),
      customPages: List<ShellSettingsPageSpec>.unmodifiable(<ShellSettingsPageSpec>[
        ...customPages,
        ...other.customPages,
      ]),
      customSections: List<ShellSettingsSectionSpec>.unmodifiable(
        <ShellSettingsSectionSpec>[...customSections, ...other.customSections],
      ),
      hubOrder: other.hubOrder.isNotEmpty ? other.hubOrder : hubOrder,
    );
  }

  /// Evaluates a raw `visibleWhen` rule (string or JSON map) against [values].
  static bool evaluateVisibleWhen(
    Object? rawRule,
    Map<String, Object?> values,
  ) {
    final rule = ShellSettingsVisibleWhen.fromJson(rawRule);
    return rule == null || rule.evaluate(values);
  }

  Map<String, Object?> toJson() => <String, Object?>{
    if (hubOverrides.isNotEmpty)
      'hubOverrides': <String, Object?>{
        for (final entry in hubOverrides.entries)
          entry.key: entry.value.toJson(),
      },
    if (customPages.isNotEmpty)
      'customPages': <Object?>[for (final p in customPages) p.toJson()],
    if (customSections.isNotEmpty)
      'customSections': <Object?>[for (final s in customSections) s.toJson()],
    if (hubOrder.isNotEmpty) 'hubOrder': hubOrder,
  };

  static ShellSettingsBlueprint? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final overrides = <String, ShellSettingsHubOverride>{};
    if (raw['hubOverrides'] is Map) {
      for (final entry in (raw['hubOverrides'] as Map).entries) {
        final key = _cleanText(entry.key);
        if (key == null) continue;
        final parsed = ShellSettingsHubOverride.fromJson(entry.value);
        if (parsed != null) overrides[key] = parsed;
      }
    }
    final pages = <ShellSettingsPageSpec>[];
    final rawPages = raw['customPages'] ?? raw['pages'];
    if (rawPages is List) {
      for (final item in rawPages) {
        final parsed = ShellSettingsPageSpec.fromJson(item);
        if (parsed != null) pages.add(parsed);
      }
    }
    final sections = <ShellSettingsSectionSpec>[];
    final rawSections = raw['customSections'] ?? raw['sections'];
    if (rawSections is List) {
      for (final item in rawSections) {
        final parsed = ShellSettingsSectionSpec.fromJson(item);
        if (parsed != null) sections.add(parsed);
      }
    }
    final order = _stringList(raw['hubOrder']);
    final bp = ShellSettingsBlueprint(
      hubOverrides: Map<String, ShellSettingsHubOverride>.unmodifiable(overrides),
      customPages: List<ShellSettingsPageSpec>.unmodifiable(pages),
      customSections: List<ShellSettingsSectionSpec>.unmodifiable(sections),
      hubOrder: order,
    );
    return bp.isEmpty ? null : bp;
  }
}

String? _cleanText(Object? raw) {
  if (raw == null) return null;
  final s = raw.toString().trim();
  return s.isEmpty ? null : s;
}

List<String> _stringList(Object? raw) {
  if (raw is! List) return const <String>[];
  final seen = <String>{};
  final out = <String>[];
  for (final item in raw) {
    final clean = _cleanText(item);
    if (clean != null && seen.add(clean)) {
      out.add(clean);
    }
  }
  return List<String>.unmodifiable(out);
}
