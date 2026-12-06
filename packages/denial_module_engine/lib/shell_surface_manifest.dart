/// Pure-Dart multi-instance `ShellManifest` v1 schema and external runtime
/// state store for declarative shell surfaces.
library;

import 'dart:convert';

import 'mod_schema.dart';
import 'shell_surface_placement.dart';

export 'shell_surface_placement.dart';

/// Current highest supported `ShellManifest.schemaVersion`.
const int kSupportedShellManifestSchemaVersion = 1;

/// Pure-data subpage inside a declarative panel or drawer surface, allowing
/// drill-in navigation without hardcoded Flutter route classes.
class ShellPanelSubpageSpec {
  const ShellPanelSubpageSpec({
    required this.id,
    required this.title,
    required this.zhTitle,
    required this.root,
    this.width,
  });

  final String id;
  final String title;
  final String zhTitle;
  final KitModNode root;
  final double? width;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    'zhTitle': zhTitle,
    if (width != null) 'width': width,
    'root': root.toJson(),
  };

  static ShellPanelSubpageSpec? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    if (id.isEmpty) return null;
    final rootRaw = raw['root'];
    if (rootRaw is! Map) return null;
    return ShellPanelSubpageSpec(
      id: id,
      title: raw['title']?.toString() ?? id,
      zhTitle: raw['zhTitle']?.toString() ?? raw['title']?.toString() ?? id,
      width: (raw['width'] as num?)?.toDouble(),
      root: KitModNode.fromJson(rootRaw, fallbackId: 'sub_$id'),
    );
  }
}

Map<String, Object?> _shallowCopyMap(Object? raw) {
  if (raw is! Map) return const <String, Object?>{};
  return Map<String, Object?>.unmodifiable(<String, Object?>{
    for (final e in raw.entries)
      if (e.key is String) e.key as String: e.value,
  });
}

/// Pure-data specification for one surface instance inside a [ShellManifest].
class ShellSurfaceSpec {
  const ShellSurfaceSpec({
    required this.id,
    required this.role,
    required this.root,
    this.slot = '',
    ShellSurfaceLayerSpec? layer,
    this.enabled = true,
    this.outputs = const ShellOutputSelector(),
    this.placement = const ShellSurfacePlacementSpec(),
    this.lifecycle = const ShellSurfaceLifecycleSpec(),
    this.chrome = const ShellSurfaceChromeSpec(),
    this.config = const <String, Object?>{},
    this.initialState = const <String, Object?>{},
    this.dataSources = const <KitModDataSource>[],
    this.subpages = const <String, ShellPanelSubpageSpec>{},
    this.states = const <String, KitModNode>{},
    this.perOutputOverrides = const <String, Map<String, Object?>>{},
    this.extensions = const <String, Object?>{},
  }) : _explicitLayer = layer;

  final String id;
  final String slot;
  final ShellSurfaceRole role;
  final ShellSurfaceLayerSpec? _explicitLayer;
  final bool enabled;
  final ShellOutputSelector outputs;
  final ShellSurfacePlacementSpec placement;
  final ShellSurfaceLifecycleSpec lifecycle;
  final ShellSurfaceChromeSpec chrome;
  final Map<String, Object?> config;
  final Map<String, Object?> initialState;
  final List<KitModDataSource> dataSources;
  final KitModNode root;
  final Map<String, ShellPanelSubpageSpec> subpages;
  final Map<String, KitModNode> states;
  final Map<String, Map<String, Object?>> perOutputOverrides;
  final Map<String, Object?> extensions;

  ShellSurfaceLayerSpec get layer => _explicitLayer ?? role.defaultLayer;

  // Convenient accessors keeping host widgets concise.
  ShellSurfaceAnchor get anchor => placement.anchor;
  ShellEdgeAttachment get edgeAttachment => chrome.edgeAttachment;
  ShellSurfaceMaterial get material => chrome.material;
  double? get width => placement.width;
  double? get height => placement.height;
  double? get maxWidth => placement.maxWidth;
  double? get maxHeight => placement.maxHeight;
  ShellSurfaceInsets get insets => placement.insets;
  double get cornerRadius => chrome.cornerRadius;
  double get concaveRadius => chrome.concaveRadius;
  double get padding => chrome.padding;
  bool get dismissOnOutsideTap => lifecycle.dismissOnOutsideTap;
  double get scrimOpacity => chrome.scrimOpacity;
  bool get reserveWorkArea => lifecycle.reserveWorkArea;
  bool get autoHide => lifecycle.autoHide != ShellAutoHideMode.never;

  /// Applies shallow `perOutputOverrides[outputName]` (`enabled`, `placement`,
  /// `lifecycle`, `chrome`, `config`) and returns the resolved spec for that
  /// output, or `this` when no override exists.
  ShellSurfaceSpec resolvedForOutput(String outputName) {
    final patch = perOutputOverrides[outputName];
    if (patch == null || patch.isEmpty) return this;
    final nextPlacement = patch['placement'] is Map
        ? ShellSurfacePlacementSpec.fromJson(<String, Object?>{
            ...placement.toJson(),
            for (final e in (patch['placement'] as Map).entries)
              if (e.key is String) e.key as String: e.value,
          })
        : placement;
    final nextLifecycle = patch['lifecycle'] is Map
        ? ShellSurfaceLifecycleSpec.fromJson(<String, Object?>{
            ...lifecycle.toJson(),
            for (final e in (patch['lifecycle'] as Map).entries)
              if (e.key is String) e.key as String: e.value,
          })
        : lifecycle;
    final nextChrome = patch['chrome'] is Map
        ? ShellSurfaceChromeSpec.fromJson(<String, Object?>{
            ...chrome.toJson(),
            for (final e in (patch['chrome'] as Map).entries)
              if (e.key is String) e.key as String: e.value,
          })
        : chrome;
    final nextConfig = patch['config'] is Map
        ? Map<String, Object?>.unmodifiable(<String, Object?>{
            ...config,
            for (final e in (patch['config'] as Map).entries)
              if (e.key is String) e.key as String: e.value,
          })
        : config;
    return ShellSurfaceSpec(
      id: id,
      slot: slot,
      role: role,
      layer: _explicitLayer,
      enabled: patch['enabled'] is bool ? patch['enabled'] as bool : enabled,
      outputs: outputs,
      placement: nextPlacement,
      lifecycle: nextLifecycle,
      chrome: nextChrome,
      config: nextConfig,
      initialState: initialState,
      dataSources: dataSources,
      root: root,
      subpages: subpages,
      states: states,
      perOutputOverrides: perOutputOverrides,
      extensions: extensions,
    );
  }

  /// Builds a [KitModSpec] wrapper referencing this surface's root, active
  /// subpage, or named state subtree so [KitModRenderer] renders it directly.
  KitModSpec toModSpec({String? subpageId, String? stateKey}) {
    final activeSub = subpageId == null ? null : subpages[subpageId];
    final stateNode = stateKey == null ? null : states[stateKey];
    final targetHost = switch (role) {
      ShellSurfaceRole.bar => KitModHost.bar,
      ShellSurfaceRole.dock => KitModHost.dock,
      ShellSurfaceRole.drawer => KitModHost.drawer,
      ShellSurfaceRole.island => KitModHost.island,
      ShellSurfaceRole.desktopLayer => KitModHost.widget,
      _ => KitModHost.controlCenter,
    };
    return KitModSpec(
      id: activeSub != null
          ? '$id.${activeSub.id}'
          : stateNode != null
          ? '$id@$stateKey'
          : id,
      name: activeSub?.title ?? id,
      hosts: <KitModHost>{targetHost},
      dataSources: dataSources,
      initialState: initialState,
      root: activeSub?.root ?? stateNode ?? root,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    if (slot.isNotEmpty) 'slot': slot,
    'role': role.name,
    'layer': layer.name,
    'enabled': enabled,
    'outputs': outputs.toJson(),
    'placement': placement.toJson(),
    'lifecycle': lifecycle.toJson(),
    'chrome': chrome.toJson(),
    if (config.isNotEmpty) 'config': config,
    if (initialState.isNotEmpty) 'initialState': initialState,
    if (dataSources.isNotEmpty)
      'dataSources': <Object?>[for (final d in dataSources) d.toJson()],
    'root': root.toJson(),
    if (subpages.isNotEmpty)
      'subpages': <String, Object?>{
        for (final entry in subpages.entries) entry.key: entry.value.toJson(),
      },
    if (states.isNotEmpty)
      'states': <String, Object?>{
        for (final entry in states.entries) entry.key: entry.value.toJson(),
      },
    if (perOutputOverrides.isNotEmpty)
      'perOutputOverrides': perOutputOverrides,
    if (extensions.isNotEmpty) 'extensions': extensions,
  };

  /// Parses structured v1 JSON (`placement`, `lifecycle`, `chrome`) as well as
  /// legacy Stage 2 flat keys (`anchor`, `material`, `width`, `insets`, etc.).
  static ShellSurfaceSpec? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    final rootRaw = raw['root'];
    if (id.isEmpty || rootRaw is! Map) return null;

    final role = ShellSurfaceRole.parse(raw['role']);
    final layer = raw['layer'] != null
        ? ShellSurfaceLayerSpec.parse(raw['layer'], fallback: role.defaultLayer)
        : role.defaultLayer;

    final placement = raw['placement'] is Map
        ? ShellSurfacePlacementSpec.fromJson(raw['placement'])
        : ShellSurfacePlacementSpec.fromJson(<String, Object?>{
            'mode': 'anchor',
            if (raw['anchor'] != null) 'anchor': raw['anchor'],
            if (raw['width'] != null) 'width': raw['width'],
            if (raw['height'] != null) 'height': raw['height'],
            if (raw['maxWidth'] != null) 'maxWidth': raw['maxWidth'],
            if (raw['maxHeight'] != null) 'maxHeight': raw['maxHeight'],
            if (raw['insets'] != null) 'insets': raw['insets'],
          });

    final lifecycle = raw['lifecycle'] is Map
        ? ShellSurfaceLifecycleSpec.fromJson(raw['lifecycle'])
        : ShellSurfaceLifecycleSpec.fromJson(<String, Object?>{
            if (raw['reserveWorkArea'] != null)
              'reserveWorkArea': raw['reserveWorkArea'],
            if (raw['autoHide'] != null) 'autoHide': raw['autoHide'],
            if (raw['dismissOnOutsideTap'] != null)
              'dismissOnOutsideTap': raw['dismissOnOutsideTap'],
          });

    final chrome = raw['chrome'] is Map
        ? ShellSurfaceChromeSpec.fromJson(raw['chrome'])
        : ShellSurfaceChromeSpec.fromJson(<String, Object?>{
            if (raw['material'] != null) 'material': raw['material'],
            if (raw['cornerRadius'] != null)
              'cornerRadius': raw['cornerRadius'],
            if (raw['padding'] != null) 'padding': raw['padding'],
            if (raw['edgeAttachment'] != null)
              'edgeAttachment': raw['edgeAttachment'],
            if (raw['scrimOpacity'] != null)
              'scrimOpacity': raw['scrimOpacity'],
          });

    final subs = <String, ShellPanelSubpageSpec>{};
    final rawSubs = raw['subpages'];
    if (rawSubs is Map) {
      for (final entry in rawSubs.entries) {
        final parsed = ShellPanelSubpageSpec.fromJson(entry.value);
        if (parsed != null) subs[entry.key.toString()] = parsed;
      }
    }

    final statesMap = <String, KitModNode>{};
    final rawStates = raw['states'];
    if (rawStates is Map) {
      for (final entry in rawStates.entries) {
        if (entry.value is Map) {
          final k = entry.key.toString();
          statesMap[k] = KitModNode.fromJson(
            entry.value,
            fallbackId: '${id}_state_$k',
          );
        }
      }
    }

    final overrides = <String, Map<String, Object?>>{};
    final rawOverrides = raw['perOutputOverrides'];
    if (rawOverrides is Map) {
      for (final entry in rawOverrides.entries) {
        if (entry.key is String && entry.value is Map) {
          overrides[entry.key as String] = _shallowCopyMap(entry.value);
        }
      }
    }

    final sources = <KitModDataSource>[];
    if (raw['dataSources'] is List) {
      for (final item in raw['dataSources'] as List) {
        final parsed = KitModDataSource.fromJson(item);
        if (parsed != null) sources.add(parsed);
      }
    }

    return ShellSurfaceSpec(
      id: id,
      slot: raw['slot']?.toString() ?? '',
      role: role,
      layer: layer,
      enabled: raw['enabled'] != false,
      outputs: ShellOutputSelector.fromJson(raw['outputs']),
      placement: placement,
      lifecycle: lifecycle,
      chrome: chrome,
      config: _shallowCopyMap(raw['config']),
      initialState: _shallowCopyMap(raw['initialState']),
      dataSources: List<KitModDataSource>.unmodifiable(sources),
      root: KitModNode.fromJson(rootRaw, fallbackId: '${id}_root'),
      subpages: Map<String, ShellPanelSubpageSpec>.unmodifiable(subs),
      states: Map<String, KitModNode>.unmodifiable(statesMap),
      perOutputOverrides: Map<String, Map<String, Object?>>.unmodifiable(
        overrides,
      ),
      extensions: _shallowCopyMap(raw['extensions']),
    );
  }
}

/// Top-level pure-data `ShellManifest` v1 describing all declarative surfaces,
/// screen corners, theme baseline, and anti-brick fallback for a desktop shell.
class ShellManifest {
  const ShellManifest({
    required this.id,
    this.schemaVersion = kSupportedShellManifestSchemaVersion,
    this.minEngineVersion,
    this.name,
    this.zhName,
    this.look,
    this.fallbackManifestId = 'mac',
    this.screenCorners = const ShellScreenCornersSpec(),
    this.screenFrame = const ShellScreenFrameSpec(),
    this.defaults = const <String, Object?>{},
    this.surfaces = const <ShellSurfaceSpec>[],
    this.extensions = const <String, Object?>{},
  });

  final int schemaVersion;
  final String? minEngineVersion;
  final String id;
  final String? name;
  final String? zhName;
  final String? look;
  final String fallbackManifestId;
  final ShellScreenCornersSpec screenCorners;
  final ShellScreenFrameSpec screenFrame;
  final Map<String, Object?> defaults;
  final List<ShellSurfaceSpec> surfaces;
  final Map<String, Object?> extensions;

  /// Legacy alias kept for Stage 2 callers.
  int get version => schemaVersion;

  ShellSurfaceSpec? surfaceById(String surfaceId) {
    for (final s in surfaces) {
      if (s.id == surfaceId) return s;
    }
    return null;
  }

  ShellSurfaceSpec? surfaceForSlot(String slot) {
    for (final s in surfaces) {
      if (s.enabled && s.slot == slot) return s;
    }
    return null;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'schemaVersion': schemaVersion,
    if (minEngineVersion != null && minEngineVersion!.isNotEmpty)
      'minEngineVersion': minEngineVersion,
    'id': id,
    if (name != null && name!.isNotEmpty) 'name': name,
    if (zhName != null && zhName!.isNotEmpty) 'zhName': zhName,
    if (look != null && look!.isNotEmpty) 'look': look,
    'fallbackManifestId': fallbackManifestId,
    'screenCorners': screenCorners.toJson(),
    if (screenFrame.enabled) 'screenFrame': screenFrame.toJson(),
    if (defaults.isNotEmpty) 'defaults': defaults,
    'surfaces': <Object?>[for (final s in surfaces) s.toJson()],
    if (extensions.isNotEmpty) 'extensions': extensions,
  };

  String toJsonString() => const JsonEncoder.withIndent('  ').convert(toJson());

  static ShellManifest? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    if (id.isEmpty) return null;
    final rawVer = raw['schemaVersion'] ?? raw['version'];
    final schemaVersion = rawVer is num
        ? rawVer.toInt()
        : kSupportedShellManifestSchemaVersion;
    if (schemaVersion > kSupportedShellManifestSchemaVersion ||
        schemaVersion < 1) {
      return null;
    }
    final seenIds = <String>{};
    final list = <ShellSurfaceSpec>[];
    final rawSurfaces = raw['surfaces'];
    if (rawSurfaces is List) {
      for (final item in rawSurfaces) {
        final parsed = ShellSurfaceSpec.fromJson(item);
        if (parsed != null && seenIds.add(parsed.id)) {
          list.add(parsed);
        }
      }
    }
    final rawFallback = raw['fallbackManifestId']?.toString().trim();
    return ShellManifest(
      id: id,
      schemaVersion: schemaVersion,
      minEngineVersion: raw['minEngineVersion']?.toString(),
      name: raw['name']?.toString(),
      zhName: raw['zhName']?.toString(),
      look: raw['look']?.toString(),
      fallbackManifestId: rawFallback != null && rawFallback.isNotEmpty
          ? rawFallback
          : 'mac',
      screenCorners: ShellScreenCornersSpec.fromJson(raw['screenCorners']),
      screenFrame: ShellScreenFrameSpec.fromJson(raw['screenFrame']),
      defaults: _shallowCopyMap(raw['defaults']),
      surfaces: List<ShellSurfaceSpec>.unmodifiable(list),
      extensions: _shallowCopyMap(raw['extensions']),
    );
  }
}

/// External pure-Dart runtime state store keyed by `(outputName, surfaceId)`,
/// keeping subpage stacks, visibility/hide state, and instance-scoped state
/// strictly outside Flutter widget trees.
class ShellSurfaceRuntimeStore {
  final Map<String, List<String>> _subpageStacks = <String, List<String>>{};
  final Map<String, Map<String, Object?>> _localState =
      <String, Map<String, Object?>>{};
  final Set<String> _hiddenSurfaces = <String>{};
  final Set<String> _editingSurfaces = <String>{};
  final Map<String, ({double value, double velocity})> _edgeSlideMotion =
      <String, ({double value, double velocity})>{};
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

  /// Reads live spring continuity `(value, velocity)` for an `edgeSlide`
  /// surface instance (replacing legacy static `_liveValue`/`_liveVelocity`).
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

  void clearOutput(String outputName) {
    final prefix = '$outputName::';
    var changed = false;
    final subKeys = _subpageStacks.keys
        .where((k) => k.startsWith(prefix))
        .toList();
    for (final k in subKeys) {
      _subpageStacks.remove(k);
      changed = true;
    }
    final stateKeys = _localState.keys
        .where((k) => k.startsWith(prefix))
        .toList();
    for (final k in stateKeys) {
      _localState.remove(k);
      changed = true;
    }
    final hiddenKeys = _hiddenSurfaces
        .where((k) => k.startsWith(prefix))
        .toList();
    for (final k in hiddenKeys) {
      _hiddenSurfaces.remove(k);
      changed = true;
    }
    final editKeys = _editingSurfaces
        .where((k) => k.startsWith(prefix))
        .toList();
    for (final k in editKeys) {
      _editingSurfaces.remove(k);
      changed = true;
    }
    final slideKeys = _edgeSlideMotion.keys
        .where((k) => k.startsWith(prefix))
        .toList();
    for (final k in slideKeys) {
      _edgeSlideMotion.remove(k);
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

/// Registry holding pure-data [ShellManifest] records (built-ins + overrides)
/// queried generically by manifest ID with zero preset hardcoding in hosts.
class ShellManifestRegistry {
  final Map<String, ShellManifest> _builtins = <String, ShellManifest>{};
  final Map<String, ShellManifest> _overrides = <String, ShellManifest>{};
  final List<void Function()> _listeners = <void Function()>[];

  void registerBuiltin(ShellManifest manifest) {
    _builtins[manifest.id] = manifest;
    _notify();
  }

  void setOverride(ShellManifest manifest) {
    _overrides[manifest.id] = manifest;
    _notify();
  }

  void clearOverride(String id) {
    if (_overrides.remove(id) != null) _notify();
  }

  ShellManifest? resolve(String id) => _overrides[id] ?? _builtins[id];

  ShellSurfaceSpec? resolveSurfaceForSlot(String manifestId, String slot) =>
      resolve(manifestId)?.surfaceForSlot(slot);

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
