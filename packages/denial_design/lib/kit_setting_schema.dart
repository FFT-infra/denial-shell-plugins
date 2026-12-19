/// Single-source-of-truth declarative Settings Schema registry (`KitSettingSchema`)
/// and single-file JSON Profile codec (`exportProfileJson` / `importProfileJson`).
///
/// Pure Dart (zero Flutter imports) so search, modified tracking, reset,
/// `visibleWhen` filtering, and profile import/export are 100% unit-testable.
library;

import 'dart:convert';

import 'kit_settings_order.dart' show KitSettingsSearchItem, KitSettingsSearchMatch;
import 'kit_settings_undo.dart';

/// Control kind rendered automatically by `KitSchemaSectionView`.
enum KitSettingKind {
  toggle,
  slider,
  choice,
  text,
  action,
}

/// One selectable choice for a [KitSettingKind.choice] entry.
class KitSettingChoice {
  const KitSettingChoice({
    required this.value,
    required this.label,
    required this.zhLabel,
  });

  final Object value;
  final String label;
  final String zhLabel;

  String displayLabel({required bool chinese}) =>
      chinese && zhLabel.isNotEmpty ? zhLabel : label;
}

/// One declarative setting item declared once and reused for:
/// 1. Unified UI rendering (`KitSchemaSectionView`)
/// 2. Real full-text Settings search
/// 3. Modified-state detection and single-item / section / global reset
/// 4. Single-file shareable JSON profile export & import
class KitSettingEntry {
  const KitSettingEntry({
    required this.id,
    required this.sectionId,
    required this.group,
    required this.zhGroup,
    required this.title,
    required this.zhTitle,
    required this.kind,
    required this.defaultValue,
    required this.getValue,
    required this.setValue,
    this.subtitle = '',
    this.zhSubtitle = '',
    this.keywords = const <String>[],
    this.visibleWhen,
    this.min,
    this.max,
    this.step,
    this.unit = '',
    this.valueFormatter,
    this.zhValueFormatter,
    this.choices = const <KitSettingChoice>[],
    this.profileKey,
    this.actionLabel,
    this.zhActionLabel,
    this.renderInSection = true,
    this.order = 500,
  });

  final String id;
  final String sectionId;
  final String group;
  final String zhGroup;
  final String title;
  final String zhTitle;
  final String subtitle;
  final String zhSubtitle;
  final List<String> keywords;
  final KitSettingKind kind;
  final Object? defaultValue;
  final Object? Function() getValue;
  final void Function(Object? next) setValue;
  final bool Function()? visibleWhen;

  /// Slider bounds and formatting metadata.
  final double? min;
  final double? max;
  final double? step;
  final String unit;
  final String Function(double value)? valueFormatter;
  final String Function(double value)? zhValueFormatter;

  /// Formats a numeric slider [value] in the active UI language.
  String formatSliderValue(double value, {required bool chinese}) {
    final fn = chinese && zhValueFormatter != null
        ? zhValueFormatter
        : valueFormatter;
    if (fn != null) return fn(value);
    return '${defaultValue is int ? value.round() : value.toStringAsFixed(1)}$unit';
  }

  /// Choice options when [kind] == [KitSettingKind.choice].
  final List<KitSettingChoice> choices;

  /// Optional key under `settings` in exported single-file JSON profiles.
  /// Defaults to [id] for non-action entries unless explicitly omitted via `''`.
  final String? profileKey;

  final String? actionLabel;
  final String? zhActionLabel;
  final bool renderInSection;
  final int order;

  String? get effectiveProfileKey {
    if (kind == KitSettingKind.action) return null;
    if (profileKey != null) {
      final k = profileKey!.trim();
      return k.isEmpty ? null : k;
    }
    return id;
  }

  bool get isVisible => visibleWhen == null ? true : visibleWhen!();

  String displayTitle({required bool chinese}) =>
      chinese && zhTitle.isNotEmpty ? zhTitle : title;

  String displaySubtitle({required bool chinese}) =>
      chinese && zhSubtitle.isNotEmpty ? zhSubtitle : subtitle;

  String displayGroup({required bool chinese}) =>
      chinese && zhGroup.isNotEmpty ? zhGroup : group;

  /// Whether the live value currently differs from [defaultValue].
  bool get isModified {
    if (kind == KitSettingKind.action) return false;
    return !_valuesEqual(getValue(), defaultValue);
  }

  /// Restores this setting back to [defaultValue].
  void reset() {
    if (kind == KitSettingKind.action) return;
    setValue(defaultValue);
  }

  /// Validates and coerces an untrusted JSON value before calling [setValue].
  /// Returns true if accepted and applied.
  bool applyProfileValue(Object? raw) {
    switch (kind) {
      case KitSettingKind.action:
        return false;
      case KitSettingKind.toggle:
        if (raw is! bool) return false;
        setValue(raw);
        return true;
      case KitSettingKind.slider:
        if (raw is! num || !raw.isFinite) return false;
        var v = raw.toDouble();
        if (min != null && v < min!) v = min!;
        if (max != null && v > max!) v = max!;
        setValue(defaultValue is int ? v.round() : v);
        return true;
      case KitSettingKind.choice:
        for (final c in choices) {
          if (_valuesEqual(c.value, raw)) {
            setValue(c.value);
            return true;
          }
        }
        return false;
      case KitSettingKind.text:
        if (raw == null) {
          setValue('');
          return true;
        }
        if (raw is! String) return false;
        setValue(raw);
        return true;
    }
  }

  KitSettingsSearchItem toSearchItem() => KitSettingsSearchItem(
    label: title,
    zhLabel: zhTitle,
    section: group,
    zhSection: zhGroup,
    focusId: id,
    keywords: <String>[
      ...keywords,
      if (subtitle.isNotEmpty) subtitle,
      if (zhSubtitle.isNotEmpty) zhSubtitle,
    ],
  );

  static bool _valuesEqual(Object? a, Object? b) {
    if (identical(a, b)) return true;
    if (a is num && b is num) {
      return (a.toDouble() - b.toDouble()).abs() <= 1e-6;
    }
    return a == b;
  }
}

/// One change previewed before importing a single-file JSON profile.
class KitProfileDiffItem {
  const KitProfileDiffItem({
    required this.entryId,
    required this.title,
    required this.zhTitle,
    required this.currentValue,
    required this.incomingValue,
  });

  final String entryId;
  final String title;
  final String zhTitle;
  final Object? currentValue;
  final Object? incomingValue;
}

/// Outcome returned by [KitSettingSchemaRegistry.importProfileJson].
class KitProfileImportResult {
  const KitProfileImportResult({
    required this.ok,
    this.appliedCount = 0,
    this.skippedKeys = const <String>[],
    this.presetId,
    this.extras = const <String, Object?>{},
    this.error,
  });

  final bool ok;
  final int appliedCount;
  final List<String> skippedKeys;
  final String? presetId;
  final Map<String, Object?> extras;
  final String? error;
}

/// Current schema version of exported single-file Denial Shell profiles.
const int kKitShellProfileSchemaVersion = 1;

/// Pure-Dart central registry for all declarative shell settings.
class KitSettingSchemaRegistry {
  KitSettingSchemaRegistry();

  final Map<String, KitSettingEntry> _entries = <String, KitSettingEntry>{};
  final List<void Function()> _listeners = <void Function()>[];

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  /// Notifies observers (e.g. sidebar modified-count badges and schema views)
  /// that one or more underlying values changed.
  void notifyValuesChanged() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  void register(Iterable<KitSettingEntry> items) {
    var changed = false;
    for (final item in items) {
      if (item.id.trim().isEmpty) continue;
      _entries[item.id] = item;
      changed = true;
    }
    if (changed) notifyValuesChanged();
  }

  void unregister(String id) {
    if (_entries.remove(id) != null) {
      notifyValuesChanged();
    }
  }

  void clear() {
    if (_entries.isEmpty) return;
    _entries.clear();
    notifyValuesChanged();
  }

  KitSettingEntry? byId(String id) => _entries[id];

  List<KitSettingEntry> get all {
    final list = _entries.values.toList(growable: false)
      ..sort((a, b) {
        final byOrder = a.order.compareTo(b.order);
        return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
      });
    return list;
  }

  List<KitSettingEntry> forSection(
    String sectionId, {
    bool visibleOnly = true,
  }) {
    final list = <KitSettingEntry>[
      for (final e in _entries.values)
        if (e.sectionId == sectionId && (!visibleOnly || e.isVisible)) e,
    ]..sort((a, b) {
        final byOrder = a.order.compareTo(b.order);
        return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
      });
    return list;
  }

  /// Groups entries in [sectionId] preserving order of first appearance.
  List<({String group, String zhGroup, List<KitSettingEntry> entries})>
  groupsForSection(String sectionId, {bool visibleOnly = true}) {
    final items = forSection(sectionId, visibleOnly: visibleOnly);
    final map = <String, ({String zh, List<KitSettingEntry> items})>{};
    for (final item in items) {
      final bucket = map.putIfAbsent(
        item.group,
        () => (zh: item.zhGroup, items: <KitSettingEntry>[]),
      );
      bucket.items.add(item);
    }
    return <({String group, String zhGroup, List<KitSettingEntry> entries})>[
      for (final e in map.entries)
        (group: e.key, zhGroup: e.value.zh, entries: e.value.items),
    ];
  }

  List<KitSettingEntry> get modifiedEntries => <KitSettingEntry>[
    for (final e in all)
      if (e.isModified) e,
  ];

  int modifiedCountForSection(String sectionId) {
    var count = 0;
    for (final e in _entries.values) {
      if (e.sectionId == sectionId && e.isModified) count++;
    }
    return count;
  }

  int get totalModifiedCount {
    var count = 0;
    for (final e in _entries.values) {
      if (e.isModified) count++;
    }
    return count;
  }

  /// Updates [id] to [nextValue] optimistically and records a reversible
  /// transaction on [undoStack] (defaults to [kitSettingsUndo]) when changed.
  bool setValueWithUndo(
    String id,
    Object? nextValue, {
    KitSettingsUndoStack? undoStack,
    bool showBanner = false,
  }) {
    final entry = _entries[id];
    if (entry == null || entry.kind == KitSettingKind.action) return false;
    final prev = entry.getValue();
    if (KitSettingEntry._valuesEqual(prev, nextValue)) return false;
    entry.setValue(nextValue);
    notifyValuesChanged();
    (undoStack ?? kitSettingsUndo).push(
      KitSettingsUndoAction(
        id: 'set:$id',
        label: 'Updated ${entry.title}',
        zhLabel: '已修改 ${entry.zhTitle.isNotEmpty ? entry.zhTitle : entry.title}',
        undo: () {
          entry.setValue(prev);
          notifyValuesChanged();
        },
        redo: () {
          entry.setValue(nextValue);
          notifyValuesChanged();
        },
      ),
      showBanner: showBanner,
    );
    return true;
  }

  bool resetEntry(
    String id, {
    KitSettingsUndoStack? undoStack,
    bool recordUndo = true,
  }) {
    final entry = _entries[id];
    if (entry == null || !entry.isModified) return false;
    final prev = entry.getValue();
    entry.reset();
    notifyValuesChanged();
    if (recordUndo) {
      (undoStack ?? kitSettingsUndo).push(
        KitSettingsUndoAction(
          id: 'reset:$id',
          label: 'Reset ${entry.title}',
          zhLabel: '已恢复 ${entry.zhTitle.isNotEmpty ? entry.zhTitle : entry.title}',
          undo: () {
            entry.setValue(prev);
            notifyValuesChanged();
          },
          redo: () {
            entry.reset();
            notifyValuesChanged();
          },
        ),
      );
    }
    return true;
  }

  int resetSection(
    String sectionId, {
    KitSettingsUndoStack? undoStack,
    bool recordUndo = true,
  }) {
    final snapshot = <({KitSettingEntry entry, Object? prev})>[];
    for (final e in _entries.values) {
      if (e.sectionId == sectionId && e.isModified) {
        snapshot.add((entry: e, prev: e.getValue()));
        e.reset();
      }
    }
    if (snapshot.isEmpty) return 0;
    notifyValuesChanged();
    if (recordUndo) {
      final n = snapshot.length;
      (undoStack ?? kitSettingsUndo).push(
        KitSettingsUndoAction(
          id: 'reset_section:$sectionId',
          label: 'Reset $n setting${n == 1 ? '' : 's'}',
          zhLabel: '已恢复本页 $n 项默认',
          undo: () {
            for (final item in snapshot) {
              item.entry.setValue(item.prev);
            }
            notifyValuesChanged();
          },
          redo: () {
            for (final item in snapshot) {
              item.entry.reset();
            }
            notifyValuesChanged();
          },
        ),
      );
    }
    return snapshot.length;
  }

  int resetAll({
    KitSettingsUndoStack? undoStack,
    bool recordUndo = true,
  }) {
    final snapshot = <({KitSettingEntry entry, Object? prev})>[];
    for (final e in _entries.values) {
      if (e.isModified) {
        snapshot.add((entry: e, prev: e.getValue()));
        e.reset();
      }
    }
    if (snapshot.isEmpty) return 0;
    notifyValuesChanged();
    if (recordUndo) {
      final n = snapshot.length;
      (undoStack ?? kitSettingsUndo).push(
        KitSettingsUndoAction(
          id: 'reset_all',
          label: 'Reset all $n settings',
          zhLabel: '已恢复全部 $n 项默认设置',
          undo: () {
            for (final item in snapshot) {
              item.entry.setValue(item.prev);
            }
            notifyValuesChanged();
          },
          redo: () {
            for (final item in snapshot) {
              item.entry.reset();
            }
            notifyValuesChanged();
          },
        ),
      );
    }
    return snapshot.length;
  }

  /// Real full-text search across every registered [KitSettingEntry].
  List<KitSettingsSearchMatch> search(
    String query, {
    required bool chinese,
    int maxResults = 32,
  }) {
    final terms = query
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList(growable: false);
    if (terms.isEmpty) return const <KitSettingsSearchMatch>[];

    final matches = <KitSettingsSearchMatch>[];
    for (final entry in _entries.values) {
      if (!entry.isVisible) continue;
      final primary = entry.displayTitle(chinese: chinese).toLowerCase();
      final other = entry.displayTitle(chinese: !chinese).toLowerCase();
      final group =
          '${entry.group} ${entry.zhGroup} ${entry.subtitle} ${entry.zhSubtitle}'
              .toLowerCase();
      final kw = entry.keywords.join(' ').toLowerCase();
      final haystack = '$primary $other $group $kw ${entry.id.toLowerCase()}';
      if (!terms.every(haystack.contains)) continue;

      var score = 0;
      for (final term in terms) {
        if (primary == term) {
          score += 120;
        } else if (primary.startsWith(term)) {
          score += 80;
        } else if (primary.contains(term)) {
          score += 55;
        } else if (other.contains(term)) {
          score += 40;
        } else if (kw.contains(term)) {
          score += 25;
        } else {
          score += 12;
        }
      }
      matches.add(
        KitSettingsSearchMatch(
          pageId: entry.sectionId,
          item: entry.toSearchItem(),
          score: score,
        ),
      );
    }
    matches.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return a.item
          .displayLabel(chinese: chinese)
          .compareTo(b.item.displayLabel(chinese: chinese));
    });
    return matches.length > maxResults
        ? matches.sublist(0, maxResults)
        : matches;
  }

  /// Serializes all registered profile-backed settings + [activePresetId] +
  /// optional [extras] into one clean, human-readable shareable JSON profile.
  String exportProfileJson({
    required String activePresetId,
    String? name,
    Map<String, Object?> extras = const <String, Object?>{},
    DateTime Function()? clock,
  }) {
    final settingsMap = <String, Object?>{};
    for (final entry in all) {
      final key = entry.effectiveProfileKey;
      if (key == null) continue;
      settingsMap[key] = entry.getValue();
    }
    final payload = <String, Object?>{
      'format': 'denial-shell-profile',
      'schemaVersion': kKitShellProfileSchemaVersion,
      if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
      'preset': activePresetId,
      'exportedAt': (clock ?? DateTime.now)().toUtc().toIso8601String(),
      'settings': settingsMap,
      if (extras.isNotEmpty) 'extras': extras,
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Map<String, KitSettingEntry> _entriesByProfileKey() {
    final map = <String, KitSettingEntry>{};
    for (final e in _entries.values) {
      final key = e.effectiveProfileKey;
      if (key != null) map[key] = e;
    }
    return map;
  }

  /// Previews which registered settings would change if [rawJson] were imported.
  ({String? presetId, List<KitProfileDiffItem> changes, String? error})
  diffProfileJson(String rawJson) {
    final parsed = _parseProfileEnvelope(rawJson);
    if (parsed.error != null) {
      return (
        presetId: null,
        changes: const <KitProfileDiffItem>[],
        error: parsed.error,
      );
    }
    final byKey = _entriesByProfileKey();
    final changes = <KitProfileDiffItem>[];
    for (final item in parsed.settings.entries) {
      final entry = byKey[item.key];
      if (entry == null) continue;
      final current = entry.getValue();
      if (!KitSettingEntry._valuesEqual(current, item.value)) {
        changes.add(
          KitProfileDiffItem(
            entryId: entry.id,
            title: entry.title,
            zhTitle: entry.zhTitle,
            currentValue: current,
            incomingValue: item.value,
          ),
        );
      }
    }
    return (presetId: parsed.presetId, changes: changes, error: null);
  }

  /// Validates and imports a single-file JSON profile produced by
  /// [exportProfileJson].
  KitProfileImportResult importProfileJson(
    String rawJson, {
    void Function(String presetId)? onPreset,
  }) {
    final parsed = _parseProfileEnvelope(rawJson);
    if (parsed.error != null) {
      return KitProfileImportResult(ok: false, error: parsed.error);
    }
    if (parsed.presetId != null && parsed.presetId!.isNotEmpty) {
      onPreset?.call(parsed.presetId!);
    }
    final byKey = _entriesByProfileKey();
    var applied = 0;
    final skipped = <String>[];
    for (final item in parsed.settings.entries) {
      final entry = byKey[item.key];
      if (entry == null || !entry.applyProfileValue(item.value)) {
        skipped.add(item.key);
      } else {
        applied++;
      }
    }
    if (applied > 0) notifyValuesChanged();
    return KitProfileImportResult(
      ok: true,
      appliedCount: applied,
      skippedKeys: List<String>.unmodifiable(skipped),
      presetId: parsed.presetId,
      extras: parsed.extras,
    );
  }

  ({
    String? presetId,
    Map<String, Object?> settings,
    Map<String, Object?> extras,
    String? error,
  })
  _parseProfileEnvelope(String rawJson) {
    final trimmed = rawJson.trim();
    if (trimmed.isEmpty) {
      return (
        presetId: null,
        settings: const <String, Object?>{},
        extras: const <String, Object?>{},
        error: 'Empty profile JSON',
      );
    }
    Object? decoded;
    try {
      decoded = jsonDecode(trimmed);
    } on FormatException catch (e) {
      return (
        presetId: null,
        settings: const <String, Object?>{},
        extras: const <String, Object?>{},
        error: 'Invalid JSON: ${e.message}',
      );
    }
    if (decoded is! Map) {
      return (
        presetId: null,
        settings: const <String, Object?>{},
        extras: const <String, Object?>{},
        error: 'Profile root must be a JSON object',
      );
    }
    final ver = decoded['schemaVersion'];
    if (ver is num && ver.round() > kKitShellProfileSchemaVersion) {
      return (
        presetId: null,
        settings: const <String, Object?>{},
        extras: const <String, Object?>{},
        error: 'Unsupported profile schemaVersion: $ver',
      );
    }
    final rawSettings = decoded['settings'];
    if (rawSettings != null && rawSettings is! Map) {
      return (
        presetId: null,
        settings: const <String, Object?>{},
        extras: const <String, Object?>{},
        error: 'Profile "settings" must be a JSON object',
      );
    }
    final settings = <String, Object?>{
      if (rawSettings is Map)
        for (final e in rawSettings.entries)
          if (e.key is String) e.key as String: e.value,
    };
    final rawExtras = decoded['extras'];
    final extras = <String, Object?>{
      if (rawExtras is Map)
        for (final e in rawExtras.entries)
          if (e.key is String) e.key as String: e.value,
    };
    final presetRaw = decoded['preset']?.toString().trim();
    return (
      presetId: (presetRaw != null && presetRaw.isNotEmpty) ? presetRaw : null,
      settings: settings,
      extras: extras,
      error: null,
    );
  }
}

/// Shared single-schema Settings registry across the Denial Shell plugin.
final KitSettingSchemaRegistry kitSettingSchema = KitSettingSchemaRegistry();
