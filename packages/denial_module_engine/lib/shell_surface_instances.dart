/// Pure-Dart per-`surfaceId` multi-instance configuration store for top bars,
/// docks, and standalone Dynamic Islands (`bar.strip`, `dock.surface`,
/// `island.host`), supporting dynamic creation, removal, and per-manifest
/// overrides with zero widget singletons.
library;

import 'package:denial_design/kit_store.dart';

import 'shell_surface_instance_config.dart';
import 'shell_surface_instance_types.dart';
import 'shell_surface_manifest.dart';

export 'shell_surface_instance_config.dart';
export 'shell_surface_instance_types.dart';

/// Pure-Dart persisted multi-instance store keyed by `surfaceId`, backed by
/// [KitStore] under `'shell.surface_instances'`.
class ShellSurfaceInstancesStore {
  ShellSurfaceInstancesStore({KitStore? store, this.persistToStore = true})
    : _store = store ?? kitStore {
    reloadFromStore();
  }

  static const String storeKey = 'shell.surface_instances';

  final KitStore _store;
  bool persistToStore;

  final List<ShellSurfaceInstanceConfig> _instances =
      <ShellSurfaceInstanceConfig>[];
  final List<void Function()> _listeners = <void Function()>[];

  List<ShellSurfaceInstanceConfig> get instances =>
      List<ShellSurfaceInstanceConfig>.unmodifiable(_instances);

  List<ShellSurfaceInstanceConfig> ofKind(ShellSurfaceInstanceKind kind) =>
      List<ShellSurfaceInstanceConfig>.unmodifiable(<ShellSurfaceInstanceConfig>[
        for (final item in _instances)
          if (item.kind == kind) item,
      ]);

  ShellSurfaceInstanceConfig? byId(String surfaceId) {
    for (final item in _instances) {
      if (item.surfaceId == surfaceId) return item;
    }
    return null;
  }

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  String freshId(ShellSurfaceInstanceKind kind, {String? seed}) {
    final prefix = switch (kind) {
      ShellSurfaceInstanceKind.bar => 'bar.user',
      ShellSurfaceInstanceKind.dock => 'dock.user',
      ShellSurfaceInstanceKind.island => 'island.user',
    };
    final slug = (seed ?? '')
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final base = slug.isEmpty ? prefix : '$prefix.$slug';
    final taken = <String>{for (final i in _instances) i.surfaceId};
    var index = 1;
    var candidate = slug.isEmpty ? '$base.$index' : base;
    while (taken.contains(candidate)) {
      index++;
      candidate = '$base.$index';
    }
    return candidate;
  }

  ShellSurfaceInstanceConfig createBar({
    String? name,
    ShellSurfaceEdge edge = ShellSurfaceEdge.bottom,
    double thickness = 32.0,
    bool reserveWorkArea = true,
    ShellOutputSelector outputs = const ShellOutputSelector(),
    List<String>? leftItems,
    List<String>? centerItems,
    List<String>? rightItems,
  }) {
    final id = freshId(ShellSurfaceInstanceKind.bar, seed: name);
    final index = ofKind(ShellSurfaceInstanceKind.bar).length + 1;
    final config = ShellSurfaceInstanceConfig(
      surfaceId: id,
      kind: ShellSurfaceInstanceKind.bar,
      name: (name != null && name.trim().isNotEmpty)
          ? name.trim()
          : 'Bar $index',
      enabled: true,
      userCreated: true,
      edge: edge,
      thickness: thickness,
      reserveWorkArea: reserveWorkArea,
      outputs: outputs,
      leftItems: leftItems ?? const <String>['workspaces', 'apps'],
      centerItems: centerItems ?? const <String>['clock'],
      rightItems: rightItems ?? const <String>['tray', 'controlCenter'],
    ).normalized();
    upsert(config);
    return config;
  }

  ShellSurfaceInstanceConfig createDock({
    String? name,
    ShellSurfaceEdge edge = ShellSurfaceEdge.bottom,
    double thickness = 68.0,
    double iconSize = 42.0,
    bool reserveWorkArea = false,
    ShellAutoHideMode autoHide = ShellAutoHideMode.smart,
    ShellOutputSelector outputs = const ShellOutputSelector(),
    List<String>? pinnedApps,
    List<String>? embeddedWidgets,
  }) {
    final id = freshId(ShellSurfaceInstanceKind.dock, seed: name);
    final index = ofKind(ShellSurfaceInstanceKind.dock).length + 1;
    final config = ShellSurfaceInstanceConfig(
      surfaceId: id,
      kind: ShellSurfaceInstanceKind.dock,
      name: (name != null && name.trim().isNotEmpty)
          ? name.trim()
          : 'Dock $index',
      enabled: true,
      userCreated: true,
      edge: edge,
      thickness: thickness,
      autoHide: autoHide,
      reserveWorkArea: reserveWorkArea,
      outputs: outputs,
      pinnedApps: pinnedApps,
      iconSize: iconSize,
      embeddedWidgets: embeddedWidgets,
    ).normalized();
    upsert(config);
    return config;
  }

  ShellSurfaceInstanceConfig createIsland({
    String? name,
    String islandMode = 'edgeNotch',
    double height = 34.0,
    ShellOutputSelector outputs = const ShellOutputSelector(),
    List<String>? cardModules,
  }) {
    final id = freshId(ShellSurfaceInstanceKind.island, seed: name);
    final index = ofKind(ShellSurfaceInstanceKind.island).length + 1;
    final config = ShellSurfaceInstanceConfig(
      surfaceId: id,
      kind: ShellSurfaceInstanceKind.island,
      name: (name != null && name.trim().isNotEmpty)
          ? name.trim()
          : 'Island $index',
      enabled: true,
      userCreated: true,
      edge: islandMode == 'bottomFloating'
          ? ShellSurfaceEdge.bottom
          : ShellSurfaceEdge.top,
      thickness: height,
      reserveWorkArea: false,
      outputs: outputs,
      islandMode: islandMode,
      cardModules: cardModules ?? const <String>['media', 'notifications'],
    ).normalized();
    upsert(config);
    return config;
  }

  void upsert(ShellSurfaceInstanceConfig config) {
    final norm = config.normalized();
    if (norm.surfaceId.isEmpty) return;
    final idx = _instances.indexWhere((i) => i.surfaceId == norm.surfaceId);
    if (idx >= 0) {
      if (_instances[idx] == norm) return;
      _instances[idx] = norm;
    } else {
      _instances.add(norm);
    }
    _persist();
    _notify();
  }

  bool remove(String surfaceId) {
    final before = _instances.length;
    _instances.removeWhere((i) => i.surfaceId == surfaceId);
    if (_instances.length == before) return false;
    _persist();
    _notify();
    return true;
  }

  void clearAll() {
    if (_instances.isEmpty) return;
    _instances.clear();
    _persist();
    _notify();
  }

  void loadFromJson(Object? raw, {bool persist = false}) {
    _instances.clear();
    final seen = <String>{};
    if (raw is List) {
      for (final item in raw) {
        final parsed = ShellSurfaceInstanceConfig.fromJson(item);
        if (parsed != null && seen.add(parsed.surfaceId)) {
          _instances.add(parsed);
        }
      }
    }
    if (persist) _persist();
    _notify();
  }

  List<Map<String, Object?>> toJsonList() => <Map<String, Object?>>[
    for (final item in _instances) item.toJson(),
  ];

  void reloadFromStore() {
    loadFromJson(_store.read()[storeKey]);
  }

  void _persist() {
    if (!persistToStore) return;
    _store.put(storeKey, toJsonList());
  }
}

/// Global pure-Dart per-`surfaceId` instance configuration store.
final ShellSurfaceInstancesStore shellSurfaceInstances =
    ShellSurfaceInstancesStore();
