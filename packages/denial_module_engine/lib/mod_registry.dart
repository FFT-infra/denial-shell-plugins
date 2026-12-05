/// Process-wide persistent registry of user and preset declarative modules.
library;

import 'package:denial_design/kit_store.dart';

import 'mod_blueprints.dart';
import 'mod_schema.dart';

/// Shared registry of user-authored composable declarative modules and their
/// persistent local state, backed by `denial_shell_kit.json`.
final KitModRegistry kitModules = KitModRegistry._();

class KitModRegistry {
  KitModRegistry._() {
    reloadFromStore();
  }

  final List<KitModSpec> _modules = <KitModSpec>[];
  final Map<String, Map<String, Object?>> _stateByModule =
      <String, Map<String, Object?>>{};
  final List<void Function()> _listeners = <void Function()>[];

  /// When false (used by isolated unit tests), mutations stay in memory without
  /// overwriting the host's `denial_shell_kit.json`.
  bool persistToStore = true;

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final fn in List<void Function()>.of(_listeners)) {
      fn();
    }
  }

  List<KitModSpec> get all => List<KitModSpec>.unmodifiable(_modules);

  KitModSpec? byId(String id) {
    for (final m in _modules) {
      if (m.id == id) return m;
    }
    return null;
  }

  String freshId(String seed) {
    final slug = seed
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final base = slug.isEmpty ? 'mod' : slug;
    final taken = <String>{for (final m in _modules) m.id};
    var candidate = 'mod.$base';
    var n = 2;
    while (taken.contains(candidate)) {
      candidate = 'mod.${base}_$n';
      n++;
    }
    return candidate;
  }

  void reloadFromStore() {
    final raw = kitStore.read();
    loadJson(raw['declarativeModules']);
    final savedState = raw['declarativeModuleState'];
    _stateByModule.clear();
    if (savedState is Map) {
      for (final entry in savedState.entries) {
        if (entry.key is String && entry.value is Map) {
          _stateByModule[entry.key as String] = <String, Object?>{
            for (final kv in (entry.value as Map).entries)
              if (kv.key is String) kv.key as String: kv.value,
          };
        }
      }
    }
  }

  void loadJson(Object? raw, {bool persist = false}) {
    _modules.clear();
    final seen = <String>{};
    if (raw is List) {
      for (final entry in raw) {
        final spec = KitModSpec.fromJson(entry);
        if (spec != null && seen.add(spec.id)) {
          _modules.add(spec);
        }
      }
    }
    if (persist) {
      _persistModules();
    }
    _notify();
  }

  void upsert(KitModSpec spec) {
    final idx = _modules.indexWhere((m) => m.id == spec.id);
    if (idx >= 0) {
      _modules[idx] = spec;
    } else {
      _modules.add(spec);
    }
    _persistModules();
    _notify();
  }

  void remove(String id) {
    final before = _modules.length;
    _modules.removeWhere((m) => m.id == id);
    _stateByModule.remove(id);
    if (_modules.length != before) {
      _persistModules();
      _persistState();
      _notify();
    }
  }

  Map<String, Object?> stateFor(KitModSpec spec) => <String, Object?>{
    ...spec.initialState,
    ...?_stateByModule[spec.id],
  };

  void setStateKey(String moduleId, String key, Object? value) {
    final map = _stateByModule.putIfAbsent(moduleId, () => <String, Object?>{});
    map[key] = value;
    _persistState();
    _notify();
  }

  void toggleStateKey(KitModSpec spec, String key) {
    final cur = stateFor(spec)[key];
    final next = !(cur == true || cur == 'true' || (cur is num && cur != 0));
    setStateKey(spec.id, key, next);
  }

  void incrementStateKey(KitModSpec spec, String key, num delta) {
    final cur = stateFor(spec)[key];
    final base = cur is num ? cur : 0;
    setStateKey(spec.id, key, base + delta);
  }

  void _persistModules() {
    if (!persistToStore) return;
    kitStore.put('declarativeModules', exportJson());
  }

  /// Exports every declarative module in canonical JSON form for preset bundles.
  List<Map<String, Object?>> exportJson() => <Map<String, Object?>>[
    for (final m in _modules) m.toJson(),
  ];

  /// Idempotently converts any legacy V1 custom bar modules, Control Centre
  /// tiles, widgets, or quick actions into canonical [KitModSpec] entries
  /// without duplicating already-migrated IDs. Returns the number of newly
  /// migrated modules.
  int migrateLegacy({
    Iterable<Object?> barModules = const <Object?>[],
    Iterable<Object?> ccTiles = const <Object?>[],
    Iterable<Object?> customWidgets = const <Object?>[],
    Iterable<Object?> quickActions = const <Object?>[],
    bool persist = true,
  }) {
    final existingIds = <String>{for (final m in _modules) m.id};
    var added = 0;
    for (final raw in barModules) {
      final spec = KitModLegacyMigrator.fromBarModuleJson(raw);
      if (spec != null && existingIds.add(spec.id)) {
        _modules.add(spec);
        added++;
      }
    }
    for (final raw in ccTiles) {
      final spec = KitModLegacyMigrator.fromCcTileJson(raw);
      if (spec != null && existingIds.add(spec.id)) {
        _modules.add(spec);
        added++;
      }
    }
    for (final raw in customWidgets) {
      final spec = KitModLegacyMigrator.fromWidgetJson(raw);
      if (spec != null && existingIds.add(spec.id)) {
        _modules.add(spec);
        added++;
      }
    }
    for (final raw in quickActions) {
      final spec = KitModLegacyMigrator.fromQuickActionJson(raw);
      if (spec != null && existingIds.add(spec.id)) {
        _modules.add(spec);
        added++;
      }
    }
    if (added > 0) {
      if (persist) _persistModules();
      _notify();
    }
    return added;
  }

  void _persistState() {
    if (!persistToStore) return;
    kitStore.put('declarativeModuleState', _stateByModule);
  }
}

