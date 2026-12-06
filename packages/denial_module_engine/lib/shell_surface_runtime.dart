/// External pure-Dart runtime surface store ([ShellSurfaceRuntimeStore]) and
/// declarative manifest registry ([ShellManifestRegistry]).
library;

import 'mod_registry.dart';
import 'mod_schema.dart';
import 'shell_surface_manifest.dart';

/// External pure-Dart runtime state store keyed by `(outputName, surfaceId)`,
/// keeping subpage stacks, visibility/hide state, editing state, `edgeSlide`
/// spring continuity, `tileMorph` anchors, and instance-scoped state strictly
/// outside Flutter widget trees.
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
  final List<void Function()> _listeners = <void Function()>[];

  static String _bucketKey(String outputName, String surfaceId) =>
      '$outputName::$surfaceId';

  List<String> subpageStack(String surfaceId, {String outputName = ''}) =>
      List<String>.unmodifiable(
        _subpageStacks[_bucketKey(outputName, surfaceId)] ?? const <String>[],
      );

  String? activeSubpage(String surfaceId, {String outputName = ''}) {
    final stack = _subpageStacks[_bucketKey(outputName, surfaceId)];
    if (stack == null || stack.isEmpty) return null;
    return stack.last;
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
  final List<void Function()> _listeners = <void Function()>[];

  void registerBuiltin(ShellManifest manifest) {
    _builtins[manifest.id] = manifest;
    _notify();
  }

  void registerAlias(String aliasId, String targetId) {
    _aliases[aliasId] = targetId;
  }

  void setOverride(ShellManifest manifest) {
    _overrides[manifest.id] = manifest;
    _notify();
  }

  void clearOverride(String id) {
    if (_overrides.remove(id) != null) _notify();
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
    final surface = manifest?.surfaceForSlot(slot);
    if (surface == null) return null;
    final cid = manifest!.id;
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
