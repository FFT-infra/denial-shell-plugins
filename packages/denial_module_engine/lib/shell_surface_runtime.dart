/// External pure-Dart runtime surface store ([ShellSurfaceRuntimeStore]) and
/// declarative manifest registry ([ShellManifestRegistry]).
library;

import 'package:denial_design/kit_panel_place.dart' show KitEdge;

import 'desktop_pack_loader.dart' show desktopSlotOverrides;
import 'island_engine.dart';
import 'kit_options.dart';
import 'mod_registry.dart';
import 'mod_schema.dart';
import 'shell_manifest_store.dart';
import 'shell_surface_instances.dart';
import 'shell_surface_manifest.dart';

export 'kit_reserve.dart';
export 'shell_surface_runtime_buckets.dart';

/// External pure-Dart runtime state store keyed by `(outputName, surfaceId)`,
/// keeping subpage stacks, visibility/hide state, editing state, `edgeSlide`
/// spring continuity, `tileMorph` anchors, per-surface [IslandEngine],
/// per-surface [ShellTrayFoldState], per-surface [ShellDockSurfaceRuntime],
/// bar display mode, and active edge reservations strictly outside Flutter
/// widget trees.
class ShellSurfaceRuntimeStore {
  final Map<String, List<String>> _subpageStacks = <String, List<String>>{};
  final Map<String, Map<String, Object?>> _localState =
      <String, Map<String, Object?>>{};
  final Set<String> _hiddenSurfaces = <String>{};
  final Set<String> _editingSurfaces = <String>{};
  final Map<String, ({double value, double velocity})> _edgeSlideMotion =
      <String, ({double value, double velocity})>{};
  final Map<
    String,
    ({double left, double top, double width, double height, double radius})
  >
  _subpageAnchors =
      <
        String,
        ({double left, double top, double width, double height, double radius})
      >{};
  final Map<String, IslandEngine> _islandEngines = <String, IslandEngine>{};
  final Map<String, ShellTrayFoldState> _trayStates =
      <String, ShellTrayFoldState>{};
  final Map<String, ShellDockSurfaceRuntime> _dockRuntimes =
      <String, ShellDockSurfaceRuntime>{};
  ShellBarModeState? _barModeState;
  bool? _notificationMergedOverride;
  List<ShellSurfaceReservationSnapshot> _activeReservations =
      const <ShellSurfaceReservationSnapshot>[];
  bool _reservationsManaged = false;
  final List<void Function()> _listeners = <void Function()>[];
  final List<void Function()> _hostStateListeners = <void Function()>[];

  static String _bucketKey(String outputName, String surfaceId) =>
      '$outputName::$surfaceId';

  ShellBarModeState get _barState => _barModeState ??= ShellBarModeState();

  /// Per-instance [IslandEngine] isolated by `(outputName, surfaceId)`.
  IslandEngine islandEngine(String surfaceId, {String outputName = ''}) =>
      _islandEngines.putIfAbsent(
        _bucketKey(outputName, surfaceId),
        IslandEngine.new,
      );

  /// Per-instance tray collapse & arrangement state isolated by [surfaceId].
  ShellTrayFoldState trayState([String surfaceId = 'primary']) =>
      _trayStates.putIfAbsent(
        surfaceId,
        () => ShellTrayFoldState(surfaceId),
      );

  /// Per-instance dock layout & host runtime bucket isolated by [surfaceId].
  ShellDockSurfaceRuntime dockRuntime([String surfaceId = 'primary']) =>
      _dockRuntimes.putIfAbsent(
        surfaceId,
        () => ShellDockSurfaceRuntime(
          surfaceId,
          onHostStateChanged: _notifyHostStateListeners,
        ),
      );

  void addHostStateListener(void Function() listener) {
    if (!_hostStateListeners.contains(listener)) {
      _hostStateListeners.add(listener);
    }
  }

  void removeHostStateListener(void Function() listener) =>
      _hostStateListeners.remove(listener);

  void _notifyHostStateListeners() {
    for (final listener in List<void Function()>.of(_hostStateListeners)) {
      listener();
    }
  }

  Iterable<ShellDockSurfaceRuntime> get allDockRuntimes =>
      _dockRuntimes.values;

  ShellBarModeState get barModeState => _barState;

  void notifyTrayFocusChanged() {
    for (final state in _trayStates.values.toList(growable: false)) {
      state.notifyFocusChanged();
    }
  }

  KitBarMode get barMode => _barState.mode;

  bool? get notificationCenterMerged => _notificationMergedOverride;

  void setNotificationCenterMerged(bool? merged) {
    if (_notificationMergedOverride == merged) return;
    _notificationMergedOverride = merged;
    _notify();
  }

  bool get dockAwaited => _barState.dockAwaited;

  void setBarMode(KitBarMode next) {
    if (_barState.setMode(next)) _notify();
  }

  void setDockAwaited(bool next) {
    if (_barState.setDockAwaited(next)) _notify();
  }

  KitBarMode effectiveBarMode({
    required bool dockEnabled,
    String dockSurfaceId = 'primary',
  }) => _barState.effective(
    dockEnabled: dockEnabled,
    dockAttached: dockRuntime(dockSurfaceId).attached,
  );

  List<ShellSurfaceReservationSnapshot> get activeReservations =>
      _activeReservations;

  /// True once the shell's work-area coordinator has taken ownership of
  /// publishing per-surface reservations (even when the active list is empty).
  bool get reservationsManaged => _reservationsManaged;

  void setActiveReservations(
    List<ShellSurfaceReservationSnapshot> next, {
    bool managed = true,
  }) {
    if (managed == _reservationsManaged &&
        ShellSurfaceReservationSnapshot.listEquals(next, _activeReservations)) {
      return;
    }
    _reservationsManaged = managed;
    _activeReservations = List<ShellSurfaceReservationSnapshot>.unmodifiable(
      next,
    );
    _notify();
  }

  ShellSurfaceReservationSnapshot? reservationForOwner(
    String ownerId, {
    String? outputName,
  }) {
    final out = outputName?.trim() ?? '';
    for (final r in _activeReservations) {
      if (r.ownerId == ownerId && r.appliesToOutput(out)) return r;
    }
    return null;
  }

  /// Effective non-dock bar/panel reservation thickness on [edge] for
  /// [outputName].
  double barThicknessForEdge(KitEdge edge, {String? outputName}) =>
      ShellSurfaceReservationSnapshot.barThicknessForEdge(
        _activeReservations,
        edge,
        outputName: outputName,
      );

  /// Effective inward inset on [edge] that [surfaceId] should stay clear of
  /// without ever counting itself.
  double reservedEdgeInsetFor(
    KitEdge edge, {
    String? outputName,
    String? surfaceId,
  }) => ShellSurfaceReservationSnapshot.reservedEdgeInsetFor(
    _activeReservations,
    edge,
    outputName: outputName,
    surfaceId: surfaceId,
  );

  List<String> subpageStack(String surfaceId, {String outputName = ''}) =>
      List<String>.unmodifiable(
        _subpageStacks[_bucketKey(outputName, surfaceId)] ?? const <String>[],
      );

  String? activeSubpage(String surfaceId, {String outputName = ''}) {
    final stack = _subpageStacks[_bucketKey(outputName, surfaceId)];
    if (stack == null || stack.isEmpty) return null;
    return stack.last;
  }

  /// Returns `true` if any mounted surface currently has an active subpage
  /// whose identifier contains [needle] (case-insensitive).
  bool hasActiveSubpageMatching(String needle) {
    final q = needle.trim().toLowerCase();
    if (q.isEmpty) return false;
    for (final stack in _subpageStacks.values) {
      if (stack.isNotEmpty && stack.last.toLowerCase().contains(q)) {
        return true;
      }
    }
    return false;
  }

  void pushSubpage(
    String surfaceId,
    String subpageId, {
    String outputName = '',
  }) {
    final key = _bucketKey(outputName, surfaceId);
    final stack = _subpageStacks.putIfAbsent(key, () => <String>[]);
    if (stack.isNotEmpty && stack.last == subpageId) return;
    stack.add(subpageId);
    _notify();
  }

  bool popSubpage(String surfaceId, {String outputName = ''}) {
    final key = _bucketKey(outputName, surfaceId);
    final stack = _subpageStacks[key];
    if (stack == null || stack.isEmpty) return false;
    stack.removeLast();
    if (stack.isEmpty) _subpageStacks.remove(key);
    _notify();
    return true;
  }

  void clearSubpages(String surfaceId, {String outputName = ''}) {
    if (_subpageStacks.remove(_bucketKey(outputName, surfaceId)) != null) {
      _notify();
    }
  }

  bool isHidden(String outputName, String surfaceId) =>
      _hiddenSurfaces.contains(_bucketKey(outputName, surfaceId));

  void setHidden(String outputName, String surfaceId, bool hidden) {
    final key = _bucketKey(outputName, surfaceId);
    final changed = hidden
        ? _hiddenSurfaces.add(key)
        : _hiddenSurfaces.remove(key);
    if (changed) _notify();
  }

  Map<String, Object?> localState(String outputName, String surfaceId) =>
      Map<String, Object?>.unmodifiable(
        _localState[_bucketKey(outputName, surfaceId)] ??
            const <String, Object?>{},
      );

  void setLocalState(
    String outputName,
    String surfaceId,
    String key,
    Object? value,
  ) {
    final bucket = _localState.putIfAbsent(
      _bucketKey(outputName, surfaceId),
      () => <String, Object?>{},
    );
    if (bucket[key] == value) return;
    bucket[key] = value;
    _notify();
  }

  bool isEditing(String outputName, String surfaceId) =>
      _editingSurfaces.contains(_bucketKey(outputName, surfaceId));

  void setEditing(String outputName, String surfaceId, bool editing) {
    final key = _bucketKey(outputName, surfaceId);
    final changed = editing
        ? _editingSurfaces.add(key)
        : _editingSurfaces.remove(key);
    if (changed) _notify();
  }

  void clearAllEditing() {
    if (_editingSurfaces.isEmpty) return;
    _editingSurfaces.clear();
    _notify();
  }

  ({double value, double velocity})? edgeSlideMotion(
    String outputName,
    String surfaceId,
  ) => _edgeSlideMotion[_bucketKey(outputName, surfaceId)];

  void setEdgeSlideMotion(
    String outputName,
    String surfaceId, {
    required double value,
    required double velocity,
  }) {
    _edgeSlideMotion[_bucketKey(outputName, surfaceId)] = (
      value: value,
      velocity: velocity,
    );
  }

  void clearEdgeSlideMotion(String outputName, String surfaceId) {
    _edgeSlideMotion.remove(_bucketKey(outputName, surfaceId));
  }

  ({double left, double top, double width, double height, double radius})?
  subpageAnchor(String outputName, String surfaceId) =>
      _subpageAnchors[_bucketKey(outputName, surfaceId)];

  void setSubpageAnchor(
    String outputName,
    String surfaceId, {
    required double left,
    required double top,
    required double width,
    required double height,
    required double radius,
  }) {
    _subpageAnchors[_bucketKey(outputName, surfaceId)] = (
      left: left,
      top: top,
      width: width,
      height: height,
      radius: radius,
    );
  }

  void clearSubpageAnchor(String outputName, String surfaceId) {
    _subpageAnchors.remove(_bucketKey(outputName, surfaceId));
  }

  void clearOutput(String outputName) {
    final prefix = '$outputName::';
    var changed = false;
    for (final k
        in _subpageStacks.keys.where((k) => k.startsWith(prefix)).toList()) {
      _subpageStacks.remove(k);
      changed = true;
    }
    for (final k
        in _localState.keys.where((k) => k.startsWith(prefix)).toList()) {
      _localState.remove(k);
      changed = true;
    }
    for (final k
        in _hiddenSurfaces.where((k) => k.startsWith(prefix)).toList()) {
      _hiddenSurfaces.remove(k);
      changed = true;
    }
    for (final k
        in _editingSurfaces.where((k) => k.startsWith(prefix)).toList()) {
      _editingSurfaces.remove(k);
      changed = true;
    }
    for (final k
        in _edgeSlideMotion.keys.where((k) => k.startsWith(prefix)).toList()) {
      _edgeSlideMotion.remove(k);
    }
    for (final k
        in _subpageAnchors.keys.where((k) => k.startsWith(prefix)).toList()) {
      _subpageAnchors.remove(k);
    }
    for (final k
        in _islandEngines.keys.where((k) => k.startsWith(prefix)).toList()) {
      _islandEngines.remove(k);
    }
    if (changed) _notify();
  }

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void _notify() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }
}

/// Registry holding pure-data [ShellManifest] records (built-ins + overrides +
/// aliases) queried generically by manifest ID with zero preset hardcoding.
class ShellManifestRegistry {
  final Map<String, ShellManifest> _builtins = <String, ShellManifest>{};
  final Map<String, ShellManifest> _overrides = <String, ShellManifest>{};
  final Map<String, String> _aliases = <String, String>{};
  final Map<String, Map<String, Object?>> _manifestSettings =
      <String, Map<String, Object?>>{};
  final Map<String, List<ShellSurfaceSpec>> _extensionSurfaces =
      <String, List<ShellSurfaceSpec>>{};
  final Map<String, List<KitModNode>> _extensionDashTabs =
      <String, List<KitModNode>>{};
  final Map<String, List<KitPartOption>> _extensionSettingsSchemas =
      <String, List<KitPartOption>>{};
  final List<void Function()> _listeners = <void Function()>[];
  String? _activeOverrideId;
  bool _persistedLoaded = false;
  bool _hookedInstances = false;

  String? get activeOverrideId => _activeOverrideId;

  Map<String, List<ShellSurfaceSpec>> get extensionSurfaces =>
      Map<String, List<ShellSurfaceSpec>>.unmodifiable(_extensionSurfaces);

  void setExtensionSurfaces(
    String extensionId,
    List<ShellSurfaceSpec> surfaces, {
    List<KitPartOption> settingsSchema = const <KitPartOption>[],
  }) {
    final cleanId = extensionId.trim();
    if (cleanId.isEmpty) return;
    if (surfaces.isEmpty) {
      _extensionSurfaces.remove(cleanId);
    } else {
      _extensionSurfaces[cleanId] = List<ShellSurfaceSpec>.unmodifiable(
        surfaces,
      );
    }
    if (settingsSchema.isEmpty) {
      _extensionSettingsSchemas.remove(cleanId);
    } else {
      _extensionSettingsSchemas[cleanId] = List<KitPartOption>.unmodifiable(
        settingsSchema,
      );
    }
    _notify();
  }

  /// Registers dash tab nodes contributed by extension [extensionId].
  void setExtensionDashTabs(String extensionId, List<KitModNode> tabs) {
    final cleanId = extensionId.trim();
    if (cleanId.isEmpty) return;
    if (tabs.isEmpty) {
      _extensionDashTabs.remove(cleanId);
    } else {
      _extensionDashTabs[cleanId] = List<KitModNode>.unmodifiable(tabs);
    }
    _notify();
  }

  /// All active extension-contributed dash tab nodes in deterministic order.
  List<KitModNode> get extensionDashTabs {
    if (_extensionDashTabs.isEmpty) return const <KitModNode>[];
    final ids = _extensionDashTabs.keys.toList()..sort();
    return List<KitModNode>.unmodifiable(<KitModNode>[
      for (final id in ids) ..._extensionDashTabs[id]!,
    ]);
  }

  void removeExtensionSurfaces(String extensionId) {
    final cleanId = extensionId.trim();
    final removedSurf = _extensionSurfaces.remove(cleanId) != null;
    final removedSchema = _extensionSettingsSchemas.remove(cleanId) != null;
    final removedTabs = _extensionDashTabs.remove(cleanId) != null;
    if (removedSurf || removedSchema || removedTabs) _notify();
  }

  void clearAllExtensionSurfaces() {
    if (_extensionSurfaces.isEmpty &&
        _extensionSettingsSchemas.isEmpty &&
        _extensionDashTabs.isEmpty) {
      return;
    }
    _extensionSurfaces.clear();
    _extensionSettingsSchemas.clear();
    _extensionDashTabs.clear();
    _notify();
  }

  void registerBuiltin(ShellManifest manifest) {
    _builtins[manifest.id] = manifest;
    _notify();
  }

  void registerAlias(String aliasId, String targetId) {
    _aliases[aliasId] = targetId;
  }

  /// Loads persisted user manifest overrides & active override ID from disk
  /// once during startup, automatically quarantining invalid JSON files.
  List<String> loadPersistedOverrides() {
    if (_persistedLoaded) return const <String>[];
    _persistedLoaded = true;
    final loaded = loadPersistedManifestOverrides(resolve: resolve);
    for (final manifest in loaded.manifests) {
      _overrides[manifest.id] = manifest;
    }
    if (loaded.activeId != null && _overrides.containsKey(loaded.activeId)) {
      _activeOverrideId = loaded.activeId;
    }
    if (loaded.manifests.isNotEmpty || _activeOverrideId != null) {
      _notify();
    }
    return loaded.diagnostics;
  }

  void setOverride(ShellManifest manifest, {bool persist = false}) {
    _overrides[manifest.id] = manifest;
    if (persist) savePersistedManifestOverride(manifest);
    _notify();
  }

  void setActiveOverride(ShellManifest manifest, {bool persist = false}) {
    _overrides[manifest.id] = manifest;
    _activeOverrideId = manifest.id;
    if (persist) {
      savePersistedManifestOverride(manifest);
      setPersistedActiveManifestId(manifest.id);
    }
    _notify();
  }

  void clearActiveOverride({bool persist = false}) {
    if (_activeOverrideId == null) return;
    _activeOverrideId = null;
    if (persist) setPersistedActiveManifestId(null);
    _notify();
  }

  void clearOverride(String id, {bool persist = false}) {
    final removed = _overrides.remove(id) != null;
    final clearedActive = _activeOverrideId == id;
    if (clearedActive) _activeOverrideId = null;
    if (persist) {
      deletePersistedManifestOverride(id);
      if (clearedActive) setPersistedActiveManifestId(null);
    }
    if (removed || clearedActive) _notify();
  }

  void clearAllOverrides({bool persist = false}) {
    if (_overrides.isEmpty && _activeOverrideId == null && !persist) return;
    _overrides.clear();
    _activeOverrideId = null;
    if (persist) clearPersistedManifestOverrides();
    _notify();
  }

  Map<String, List<KitPartOption>> get extensionSettingsSchemas =>
      Map<String, List<KitPartOption>>.unmodifiable(_extensionSettingsSchemas);

  List<KitPartOption> settingsSchemaFor(String manifestOrExtId) {
    final extSchema = _extensionSettingsSchemas[manifestOrExtId];
    if (extSchema != null) return extSchema;
    return resolve(manifestOrExtId)?.settingsSchema ?? const <KitPartOption>[];
  }

  /// Resolves sanitized per-manifest or per-extension user settings combining
  /// `settingsSchema` defaults with persisted `kitStore` values.
  Map<String, Object?> settingsFor(String manifestId) {
    final cached = _manifestSettings[manifestId] ??=
        readPersistedManifestSettings(manifestId);
    final schema = settingsSchemaFor(manifestId);
    return resolveKitOptions(schema, const <String, Object?>{}, cached);
  }

  void setSetting(
    String manifestId,
    String key,
    Object? value, {
    bool persist = true,
  }) {
    final schema = settingsSchemaFor(manifestId);
    final current = Map<String, Object?>.of(
      _manifestSettings[manifestId] ?? readPersistedManifestSettings(manifestId),
    );
    final opt = schema.where((o) => o.key == key).firstOrNull;
    if (value == null) {
      current.remove(key);
    } else {
      current[key] = opt != null ? opt.sanitize(value) : value;
    }
    _manifestSettings[manifestId] = Map<String, Object?>.unmodifiable(current);
    if (persist) savePersistedManifestSettings(manifestId, current);
    _notify();
  }

  String canonicalId(String id) => _aliases[id] ?? id;

  ShellManifest? resolve(String id) {
    final direct = _overrides[id] ?? _builtins[id];
    if (direct != null) return direct;
    final aliased = _aliases[id];
    if (aliased != null) {
      return _overrides[aliased] ?? _builtins[aliased];
    }
    return null;
  }

  /// Resolves [id], falling back to [fallbackId] (e.g. active archetype) and
  /// finally `'mac'` so every preset opens cleanly on the unified single core.
  ShellManifest? resolveOrFallback(String id, {String? fallbackId}) =>
      resolve(id) ??
      (fallbackId != null ? resolve(fallbackId) : null) ??
      resolve('mac');

  /// Resolves the active runtime manifest: an IPC-installed active override
  /// takes precedence over persisted [presetId] without polluting user config,
  /// active extension overlays are merged non-destructively, and per-instance
  /// [shellSurfaceInstances] overrides and user-created surfaces are applied.
  ShellManifest? resolveActive(String presetId, {String? fallbackId}) {
    final activeId = _activeOverrideId;
    ShellManifest? base;
    if (activeId != null) {
      base = _overrides[activeId];
    }
    base ??= resolveOrFallback(presetId, fallbackId: fallbackId);
    if (base == null) return null;
    base = desktopSlotOverrides.composeManifest(base);
    final userInstances = shellSurfaceInstances.instances;
    if (_extensionSurfaces.isEmpty && userInstances.isEmpty) {
      return base;
    }
    final seenSurfaceIds = <String>{};
    final mergedSurfaces = <ShellSurfaceSpec>[];
    for (final s in base.surfaces) {
      final inst = shellSurfaceInstances.byId(s.id);
      final resolved = inst != null ? inst.applyToManifestSurface(s) : s;
      if (seenSurfaceIds.add(resolved.id)) {
        mergedSurfaces.add(resolved);
      }
    }
    final extSurfaceIds = _extensionSurfaces.keys.toList()..sort();
    for (final extId in extSurfaceIds) {
      for (final surface in _extensionSurfaces[extId]!) {
        if (seenSurfaceIds.add(surface.id)) {
          final inst = shellSurfaceInstances.byId(surface.id);
          mergedSurfaces.add(
            inst != null ? inst.applyToManifestSurface(surface) : surface,
          );
        }
      }
    }
    for (final inst in userInstances) {
      if (!inst.userCreated || !inst.enabled) continue;
      if (seenSurfaceIds.add(inst.surfaceId)) {
        mergedSurfaces.add(inst.toShellSurfaceSpec());
      }
    }
    return base.copyWith(
      surfaces: List<ShellSurfaceSpec>.unmodifiable(mergedSurfaces),
    );
  }

  static String userModuleIdForSlot(String manifestId, String slot) {
    final prefix = slot == 'notificationPanel' ? 'panel.nc' : 'panel.cc';
    return '$prefix.$manifestId';
  }

  bool hasUserSurfaceOverride(String manifestId, String slot) {
    final cid = canonicalId(manifestId);
    return kitModules.byId(userModuleIdForSlot(manifestId, slot)) != null ||
        kitModules.byId(userModuleIdForSlot(cid, slot)) != null;
  }

  KitModSpec? cloneSurfaceToUser(String manifestId, String slot) {
    final modId = userModuleIdForSlot(manifestId, slot);
    final existing = kitModules.byId(modId);
    if (existing != null) return existing;
    final manifest = resolveOrFallback(manifestId);
    final surface = manifest?.surfaceForSlot(slot);
    if (surface == null) return null;
    final label = manifest?.name ?? manifestId;
    final isNc = slot == 'notificationPanel';
    final spec = KitModSpec(
      id: modId,
      name: '$label ${isNc ? 'Notification Centre' : 'Control Centre'}',
      description:
          'Declarative ${isNc ? 'Notification Centre' : 'Control Centre'} layout for $label',
      icon: isNc ? 'bell.fill' : 'slider.horizontal.3',
      hosts: <KitModHost>{
        isNc ? KitModHost.drawer : KitModHost.controlCenter,
      },
      root: surface.root,
    );
    kitModules.upsert(spec);
    return spec;
  }

  ShellSurfaceSpec? resolveSurfaceForSlot(
    String manifestId,
    String slot, {
    String? fallbackArchetype,
  }) {
    final manifest = resolveOrFallback(
      manifestId,
      fallbackId: fallbackArchetype,
    );
    var surface = manifest?.surfaceForSlot(slot);
    if (surface == null) {
      final extIds = _extensionSurfaces.keys.toList()..sort();
      for (final extId in extIds) {
        for (final candidate in _extensionSurfaces[extId]!) {
          if (candidate.enabled && candidate.slot == slot) {
            surface = candidate;
            break;
          }
        }
        if (surface != null) break;
      }
      if (surface == null) {
        for (final extId in extIds) {
          for (final candidate in _extensionSurfaces[extId]!) {
            if (candidate.enabled && candidate.id == slot) {
              surface = candidate;
              break;
            }
          }
          if (surface != null) break;
        }
      }
    }
    if (surface == null) return null;
    final cid = manifest?.id ?? manifestId;
    final userOverride =
        kitModules.byId(userModuleIdForSlot(manifestId, slot)) ??
        (fallbackArchetype != null
            ? kitModules.byId(userModuleIdForSlot(fallbackArchetype, slot))
            : null) ??
        kitModules.byId(userModuleIdForSlot(cid, slot));
    if (userOverride == null) return surface;
    return surface.copyWith(root: userOverride.root);
  }

  List<String> get registeredIds => <String>{
    ..._builtins.keys,
    ..._overrides.keys,
  }.toList(growable: false);

  void addListener(void Function() listener) {
    if (!_hookedInstances) {
      _hookedInstances = true;
      shellSurfaceInstances.addListener(_notify);
    }
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void _notify() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }
}

/// Shared pure-Dart runtime surface store.
final ShellSurfaceRuntimeStore shellSurfaceRuntime = ShellSurfaceRuntimeStore();

/// Shared pure-Dart declarative manifest registry.
final ShellManifestRegistry shellManifestRegistry = ShellManifestRegistry();
