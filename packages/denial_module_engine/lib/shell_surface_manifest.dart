/// Pure-Dart multi-instance `ShellManifest` v1 schema and external runtime
/// state store for declarative shell surfaces.
library;

import 'dart:convert';

import 'package:denial_design/kit_settings_blueprint.dart';
import 'package:denial_design/kit_window_frame_spec.dart';

import 'desktop_icons_spec.dart';
import 'kit_options.dart';
import 'mod_schema.dart';
import 'shell_surface_placement.dart';

export 'shell_surface_placement.dart';
export 'shell_surface_runtime.dart';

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
    return applyPatch(patch);
  }

  /// Applies a shallow JSON patch map (`enabled`, `placement`, `lifecycle`,
  /// `chrome`, `config`) returning an updated immutable [ShellSurfaceSpec].
  ShellSurfaceSpec applyPatch(Map<String, Object?> patch) {
    if (patch.isEmpty) return this;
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
    final nextOutputs = patch['outputs'] is Map
        ? ShellOutputSelector.fromJson(patch['outputs'])
        : outputs;
    final nextRole = patch['role'] != null
        ? ShellSurfaceRole.parse(patch['role'])
        : role;
    final nextLayer = patch['layer'] != null
        ? ShellSurfaceLayerSpec.parse(patch['layer'], fallback: nextRole.defaultLayer)
        : _explicitLayer;
    final nextInitialState = patch['initialState'] is Map
        ? Map<String, Object?>.unmodifiable(<String, Object?>{
            ...initialState,
            for (final e in (patch['initialState'] as Map).entries)
              if (e.key is String) e.key as String: e.value,
          })
        : initialState;
    var nextDataSources = dataSources;
    if (patch['dataSources'] is List) {
      final parsedSources = <KitModDataSource>[];
      for (final raw in patch['dataSources'] as List) {
        final parsed = KitModDataSource.fromJson(raw);
        if (parsed != null) parsedSources.add(parsed);
      }
      nextDataSources = List<KitModDataSource>.unmodifiable(parsedSources);
    }
    var nextSubpages = subpages;
    if (patch['subpages'] is Map) {
      final map = <String, ShellPanelSubpageSpec>{};
      for (final entry in (patch['subpages'] as Map).entries) {
        final parsed = ShellPanelSubpageSpec.fromJson(entry.value);
        if (parsed != null) map[entry.key.toString()] = parsed;
      }
      nextSubpages = Map<String, ShellPanelSubpageSpec>.unmodifiable(map);
    }
    var nextStates = states;
    if (patch['states'] is Map) {
      final map = <String, KitModNode>{};
      for (final entry in (patch['states'] as Map).entries) {
        if (entry.value is Map) {
          final k = entry.key.toString();
          map[k] = KitModNode.fromJson(entry.value, fallbackId: '${id}_state_$k');
        }
      }
      nextStates = Map<String, KitModNode>.unmodifiable(map);
    }
    var nextOverrides = perOutputOverrides;
    if (patch['perOutputOverrides'] is Map) {
      final map = <String, Map<String, Object?>>{};
      for (final entry in (patch['perOutputOverrides'] as Map).entries) {
        if (entry.key is String && entry.value is Map) {
          map[entry.key as String] = _shallowCopyMap(entry.value);
        }
      }
      nextOverrides = Map<String, Map<String, Object?>>.unmodifiable(map);
    }
    final nextExtensions = patch['extensions'] is Map
        ? Map<String, Object?>.unmodifiable(<String, Object?>{
            ...extensions,
            for (final e in (patch['extensions'] as Map).entries)
              if (e.key is String) e.key as String: e.value,
          })
        : extensions;
    return ShellSurfaceSpec(
      id: id,
      slot: patch['slot'] is String ? patch['slot'] as String : slot,
      role: nextRole,
      layer: nextLayer,
      enabled: patch['enabled'] is bool ? patch['enabled'] as bool : enabled,
      outputs: nextOutputs,
      placement: nextPlacement,
      lifecycle: nextLifecycle,
      chrome: nextChrome,
      config: nextConfig,
      initialState: nextInitialState,
      dataSources: nextDataSources,
      root: root,
      subpages: nextSubpages,
      states: nextStates,
      perOutputOverrides: nextOverrides,
      extensions: nextExtensions,
    );
  }

  ShellSurfaceSpec copyWith({
    String? id,
    String? slot,
    ShellSurfaceRole? role,
    ShellSurfaceLayerSpec? layer,
    bool? enabled,
    ShellOutputSelector? outputs,
    ShellSurfacePlacementSpec? placement,
    ShellSurfaceLifecycleSpec? lifecycle,
    ShellSurfaceChromeSpec? chrome,
    Map<String, Object?>? config,
    Map<String, Object?>? initialState,
    List<KitModDataSource>? dataSources,
    KitModNode? root,
    Map<String, ShellPanelSubpageSpec>? subpages,
    Map<String, KitModNode>? states,
    Map<String, Map<String, Object?>>? perOutputOverrides,
    Map<String, Object?>? extensions,
  }) => ShellSurfaceSpec(
    id: id ?? this.id,
    slot: slot ?? this.slot,
    role: role ?? this.role,
    layer: layer ?? _explicitLayer,
    enabled: enabled ?? this.enabled,
    outputs: outputs ?? this.outputs,
    placement: placement ?? this.placement,
    lifecycle: lifecycle ?? this.lifecycle,
    chrome: chrome ?? this.chrome,
    config: config ?? this.config,
    initialState: initialState ?? this.initialState,
    dataSources: dataSources ?? this.dataSources,
    root: root ?? this.root,
    subpages: subpages ?? this.subpages,
    states: states ?? this.states,
    perOutputOverrides: perOutputOverrides ?? this.perOutputOverrides,
    extensions: extensions ?? this.extensions,
  );

  /// Builds a [KitModSpec] wrapper referencing this surface's root, active
  /// subpage, or named state subtree so [KitModRenderer] renders it directly.
  KitModSpec toModSpec({
    String? subpageId,
    String? stateKey,
    List<KitModDataSource> manifestDataSources = const <KitModDataSource>[],
  }) {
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
    final mergedSources = manifestDataSources.isEmpty
        ? dataSources
        : List<KitModDataSource>.unmodifiable(<KitModDataSource>[
            ...manifestDataSources,
            ...dataSources,
          ]);
    return KitModSpec(
      id: activeSub != null
          ? '$id.${activeSub.id}'
          : stateNode != null
          ? '$id@$stateKey'
          : id,
      name: activeSub?.title ?? id,
      hosts: <KitModHost>{targetHost},
      dataSources: mergedSources,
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

/// Typed opt-in capability flags declared on a [ShellManifest] so desktop
/// packs explicitly declare which shell-wide desktop features they enable
/// without relying on hardcoded preset ID checks in the host.
class ShellManifestCapabilities {
  const ShellManifestCapabilities({
    this.desktopWidgets = true,
    this.desktopRevealOnClick = true,
    this.stageManager = true,
    this.launchpad = true,
    this.hotCorners = true,
  });

  /// Clean baseline for non-macOS desktop packs where macOS-only global
  /// features stay disabled unless the pack explicitly opts in.
  static const ShellManifestCapabilities nonMacDefaults =
      ShellManifestCapabilities(
        desktopWidgets: false,
        desktopRevealOnClick: false,
        stageManager: false,
        launchpad: false,
        hotCorners: false,
      );

  final bool desktopWidgets;
  final bool desktopRevealOnClick;
  final bool stageManager;
  final bool launchpad;
  final bool hotCorners;

  bool get isDefault =>
      desktopWidgets &&
      desktopRevealOnClick &&
      stageManager &&
      launchpad &&
      hotCorners;

  ShellManifestCapabilities copyWith({
    bool? desktopWidgets,
    bool? desktopRevealOnClick,
    bool? stageManager,
    bool? launchpad,
    bool? hotCorners,
  }) => ShellManifestCapabilities(
    desktopWidgets: desktopWidgets ?? this.desktopWidgets,
    desktopRevealOnClick: desktopRevealOnClick ?? this.desktopRevealOnClick,
    stageManager: stageManager ?? this.stageManager,
    launchpad: launchpad ?? this.launchpad,
    hotCorners: hotCorners ?? this.hotCorners,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'desktopWidgets': desktopWidgets,
    'desktopRevealOnClick': desktopRevealOnClick,
    'stageManager': stageManager,
    'launchpad': launchpad,
    'hotCorners': hotCorners,
  };

  static ShellManifestCapabilities fromJson(
    Object? raw, {
    Map<String, Object?> legacyDefaults = const <String, Object?>{},
  }) {
    final map = raw is Map ? raw : null;
    bool b(String key, String legacyKey, bool fallback) {
      final v = map?[key];
      if (v is bool) return v;
      final lv = legacyDefaults[legacyKey];
      if (lv is bool) return lv;
      return fallback;
    }

    return ShellManifestCapabilities(
      desktopWidgets: b('desktopWidgets', 'desktopWidgetsEnabled', true),
      desktopRevealOnClick: b(
        'desktopRevealOnClick',
        'desktopRevealOnClick',
        true,
      ),
      stageManager: b('stageManager', 'stageManagerEnabled', true),
      launchpad: b('launchpad', 'launchpadEnabled', true),
      hotCorners: b('hotCorners', 'hotCornersEnabled', true),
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
    this.appearance = const <String, Object?>{},
    this.fallbackManifestId = 'mac',
    this.screenCorners = const ShellScreenCornersSpec(),
    this.screenFrame = const ShellScreenFrameSpec(),
    this.windowFrame,
    this.capabilities = const ShellManifestCapabilities(),
    this.desktopIconsPolicy,
    this.defaults = const <String, Object?>{},
    this.dataSources = const <KitModDataSource>[],
    this.settingsSchema = const <KitPartOption>[],
    this.settingsBlueprint,
    this.surfaces = const <ShellSurfaceSpec>[],
    this.extensions = const <String, Object?>{},
  });

  final int schemaVersion;
  final String? minEngineVersion;
  final String id;
  final String? name;
  final String? zhName;
  final String? look;
  final Map<String, Object?> appearance;
  final String fallbackManifestId;
  final ShellScreenCornersSpec screenCorners;
  final ShellScreenFrameSpec screenFrame;
  final KitWindowFrameSpec? windowFrame;
  final ShellManifestCapabilities capabilities;

  /// Optional plugin-owned desktop icon policy declaring default visibility,
  /// flow, visual language, and grid spacing without hardcoding preset IDs in
  /// `denial_module_engine`.
  final DesktopIconsPresetPolicy? desktopIconsPolicy;
  final Map<String, Object?> defaults;

  /// Shared manifest-wide data sources (Route 2 script/command pollers) passed
  /// down to hosted surfaces so multiple bars/panels share one definition.
  final List<KitModDataSource> dataSources;

  /// Declarative settings form schema auto-rendered in Settings -> Appearance.
  final List<KitPartOption> settingsSchema;

  /// Optional declarative settings layout blueprint adapting sidebar hub titles,
  /// hidden tabs/sections, and custom settings pages for this shell.
  final ShellSettingsBlueprint? settingsBlueprint;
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

  /// Alias of [surfaceForSlot] matching [surfaceById].
  ShellSurfaceSpec? surfaceBySlot(String slot) => surfaceForSlot(slot);

  ShellManifest copyWith({
    int? schemaVersion,
    String? minEngineVersion,
    String? id,
    String? name,
    String? zhName,
    String? look,
    Map<String, Object?>? appearance,
    String? fallbackManifestId,
    ShellScreenCornersSpec? screenCorners,
    ShellScreenFrameSpec? screenFrame,
    KitWindowFrameSpec? windowFrame,
    ShellManifestCapabilities? capabilities,
    DesktopIconsPresetPolicy? desktopIconsPolicy,
    Map<String, Object?>? defaults,
    List<KitModDataSource>? dataSources,
    List<KitPartOption>? settingsSchema,
    ShellSettingsBlueprint? settingsBlueprint,
    List<ShellSurfaceSpec>? surfaces,
    Map<String, Object?>? extensions,
  }) => ShellManifest(
    id: id ?? this.id,
    schemaVersion: schemaVersion ?? this.schemaVersion,
    minEngineVersion: minEngineVersion ?? this.minEngineVersion,
    name: name ?? this.name,
    zhName: zhName ?? this.zhName,
    look: look ?? this.look,
    appearance: appearance ?? this.appearance,
    fallbackManifestId: fallbackManifestId ?? this.fallbackManifestId,
    screenCorners: screenCorners ?? this.screenCorners,
    screenFrame: screenFrame ?? this.screenFrame,
    windowFrame: windowFrame ?? this.windowFrame,
    capabilities: capabilities ?? this.capabilities,
    desktopIconsPolicy: desktopIconsPolicy ?? this.desktopIconsPolicy,
    defaults: defaults ?? this.defaults,
    dataSources: dataSources ?? this.dataSources,
    settingsSchema: settingsSchema ?? this.settingsSchema,
    settingsBlueprint: settingsBlueprint ?? this.settingsBlueprint,
    surfaces: surfaces ?? this.surfaces,
    extensions: extensions ?? this.extensions,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'schemaVersion': schemaVersion,
    if (minEngineVersion != null && minEngineVersion!.isNotEmpty)
      'minEngineVersion': minEngineVersion,
    'id': id,
    if (name != null && name!.isNotEmpty) 'name': name,
    if (zhName != null && zhName!.isNotEmpty) 'zhName': zhName,
    if (look != null && look!.isNotEmpty) 'look': look,
    if (appearance.isNotEmpty) 'appearance': appearance,
    'fallbackManifestId': fallbackManifestId,
    'screenCorners': screenCorners.toJson(),
    if (screenFrame.enabled) 'screenFrame': screenFrame.toJson(),
    if (windowFrame != null) 'windowFrame': windowFrame!.toJson(),
    if (!capabilities.isDefault) 'capabilities': capabilities.toJson(),
    if (desktopIconsPolicy != null)
      'desktopIconsPolicy': desktopIconsPolicy!.toJson(),
    if (defaults.isNotEmpty) 'defaults': defaults,
    if (dataSources.isNotEmpty)
      'dataSources': <Object?>[for (final d in dataSources) d.toJson()],
    if (settingsSchema.isNotEmpty)
      'settingsSchema': <Object?>[for (final o in settingsSchema) o.toJson()],
    if (settingsBlueprint != null && !settingsBlueprint!.isEmpty)
      'settingsBlueprint': settingsBlueprint!.toJson(),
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
    final sources = <KitModDataSource>[];
    if (raw['dataSources'] is List) {
      for (final item in raw['dataSources'] as List) {
        final parsed = KitModDataSource.fromJson(item);
        if (parsed != null) sources.add(parsed);
      }
    }
    final schema = <KitPartOption>[];
    if (raw['settingsSchema'] is List) {
      for (final item in raw['settingsSchema'] as List) {
        final parsed = KitPartOption.fromJson(item);
        if (parsed != null) schema.add(parsed);
      }
    }
    final rawFallback = raw['fallbackManifestId']?.toString().trim();
    final defaultsMap = _shallowCopyMap(raw['defaults']);
    return ShellManifest(
      id: id,
      schemaVersion: schemaVersion,
      minEngineVersion: raw['minEngineVersion']?.toString(),
      name: raw['name']?.toString(),
      zhName: raw['zhName']?.toString(),
      look: raw['look']?.toString(),
      appearance: _shallowCopyMap(raw['appearance']),
      fallbackManifestId: rawFallback != null && rawFallback.isNotEmpty
          ? rawFallback
          : 'mac',
      screenCorners: ShellScreenCornersSpec.fromJson(raw['screenCorners']),
      screenFrame: ShellScreenFrameSpec.fromJson(raw['screenFrame']),
      windowFrame: KitWindowFrameSpec.fromJson(raw['windowFrame']),
      capabilities: ShellManifestCapabilities.fromJson(
        raw['capabilities'],
        legacyDefaults: defaultsMap,
      ),
      desktopIconsPolicy: DesktopIconsPresetPolicy.fromJson(
        raw['desktopIconsPolicy'],
      ),
      defaults: defaultsMap,
      dataSources: List<KitModDataSource>.unmodifiable(sources),
      settingsSchema: List<KitPartOption>.unmodifiable(schema),
      settingsBlueprint: ShellSettingsBlueprint.fromJson(
        raw['settingsBlueprint'],
      ),
      surfaces: List<ShellSurfaceSpec>.unmodifiable(list),
      extensions: _shallowCopyMap(raw['extensions']),
    );
  }
}
