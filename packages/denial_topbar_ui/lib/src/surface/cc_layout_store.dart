import 'dart:collection';

import 'package:denial_design/tile_pack.dart'
    show TileSize, parseTileSizes, writeTileSizes;
import 'package:denial_module_engine/kit_module_runtime.dart'
    show
        CcTilePagePartition,
        CcTileVisualSkin,
        KitModTileGridConfig,
        KitModTileGridScope;
import 'package:denial_module_engine/kit_module_schema.dart'
    show KitModNode, KitModNodeKind, shellManifestRegistry;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter/widgets.dart';

import '../bar_settings.dart';

/// Resolved preset-scoped or global Control Center layout profile.
class ActiveCcLayoutConfig {
  const ActiveCcLayoutConfig({
    required this.layoutScope,
    required this.defaultControlsList,
    required this.defaultTileSizes,
    required this.tileSkin,
    this.inheritGlobalControls = false,
    this.paginated = false,
    this.pageCapacity,
  });

  final String? layoutScope;
  final List<String> defaultControlsList;
  final Map<String, TileSize> defaultTileSizes;
  final CcTileVisualSkin tileSkin;

  /// Whether this Control Center grid inherits the shared top-level
  /// `settings.controls` / `settings.tileSizes` when no scoped override exists.
  /// Driven by `atomOptions['inheritGlobalControls']` (or automatically enabled
  /// for Liquid Glass grids without an explicit `defaultControls` override), so
  /// custom desktop packs never depend on hardcoded preset IDs like `'mac'`.
  final bool inheritGlobalControls;
  final bool paginated;
  final int? pageCapacity;

  String get storageKey =>
      layoutScope == null ? '_global' : 'cc.preset.$layoutScope';

  String? get partOptionsId =>
      layoutScope == null ? null : 'cc.preset.$layoutScope';
}

class _CcResetBackup {
  const _CcResetBackup({
    required this.controls,
    required this.tileSizes,
    required this.presetEntry,
    required this.tileOptions,
  });

  final List<String>? controls;
  final List<String> tileSizes;
  final Map<String, Object?>? presetEntry;
  final Map<String, Map<String, Object?>> tileOptions;
}

/// Notifies bound Control Center grids when the Undo Restore availability shifts.
final ValueNotifier<int> ccResetUndoRevision = ValueNotifier<int>(0);
final Map<String, _CcResetBackup> _ccResetBackups = <String, _CcResetBackup>{};

bool canUndoCcReset(String storageKey) =>
    _ccResetBackups.containsKey(storageKey);

/// Resolves [ActiveCcLayoutConfig] from the nearest [KitModTileGridScope] or,
/// when called outside the grid (e.g. Control Gallery), from the active manifest.
ActiveCcLayoutConfig resolveActiveCcLayoutConfig([BuildContext? context]) {
  final scopeCfg = context == null
      ? null
      : KitModTileGridScope.maybeOf(context)?.config;
  if (scopeCfg != null) {
    final inheritsGlobal =
        scopeCfg.tileSkin == CcTileVisualSkin.liquidGlass &&
        scopeCfg.defaultControls == null;
    return ActiveCcLayoutConfig(
      layoutScope: scopeCfg.layoutScope,
      defaultControlsList: scopeCfg.defaultControls ?? defaultControls,
      defaultTileSizes: scopeCfg.defaultTileSizes,
      tileSkin: scopeCfg.tileSkin,
      inheritGlobalControls: inheritsGlobal,
      paginated: scopeCfg.paginated,
      pageCapacity: scopeCfg.pageCapacity,
    );
  }
  final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
  final primary = manifest?.surfaceBySlot('primaryPanel');
  final node = primary == null ? null : _findControlsGridNode(primary.root);
  if (node == null) {
    return const ActiveCcLayoutConfig(
      layoutScope: null,
      defaultControlsList: defaultControls,
      defaultTileSizes: <String, TileSize>{},
      tileSkin: CcTileVisualSkin.liquidGlass,
      inheritGlobalControls: true,
    );
  }
  final scope = node.atomOptions['layoutScope']?.toString().trim() ?? '';
  final rawDef = node.atomOptions['defaultControls'];
  final defs = rawDef is List
      ? List<String>.unmodifiable(<String>[
          for (final v in rawDef)
            if (v is String && v.trim().isNotEmpty) v.trim(),
        ])
      : defaultControls;
  final skin = CcTileVisualSkin.parse(node.atomOptions['tileSkin']);
  final rawInherit = node.atomOptions['inheritGlobalControls'];
  final inheritsGlobal = rawInherit is bool
      ? rawInherit
      : (skin == CcTileVisualSkin.liquidGlass && rawDef == null);
  final rawCap =
      node.atomOptions['maxItemsPerPage'] ?? node.atomOptions['pageSize'];
  return ActiveCcLayoutConfig(
    layoutScope: scope.isEmpty ? null : scope,
    defaultControlsList: defs,
    defaultTileSizes: KitModTileGridConfig.parseDefaultTileSizes(
      node.atomOptions['defaultTileSizes'],
    ),
    tileSkin: skin,
    inheritGlobalControls: inheritsGlobal,
    paginated: node.atomOptions['paginated'] == true,
    pageCapacity: rawCap is num && rawCap.isFinite && rawCap.round() > 0
        ? rawCap.round()
        : null,
  );
}

KitModNode? _findControlsGridNode(KitModNode root) {
  final queue = Queue<KitModNode>()..add(root);
  while (queue.isNotEmpty) {
    final cur = queue.removeFirst();
    if (cur.kind == KitModNodeKind.tileGrid &&
        cur.atomOptions['binding'] == 'controls') {
      return cur;
    }
    queue.addAll(cur.children);
  }
  return null;
}

/// Returns effective tile order (including explicit `pageBreak` markers) for [cfg].
List<String> readCcControls(BarSettings settings, ActiveCcLayoutConfig cfg) {
  final partId = cfg.partOptionsId;
  if (partId == null) return settings.controls;
  final raw = settings.partOptionsFor(partId)['controls'];
  if (raw is! List) {
    if (cfg.inheritGlobalControls) {
      return settings.controls;
    }
    return cfg.defaultControlsList;
  }
  final out = <String>[
    for (final item in raw)
      if (item is String && item.trim().isNotEmpty) item.trim(),
  ];
  return out;
}

/// Returns effective stored `cc.<tileId>` tile sizes merged onto [cfg] defaults.
Map<String, TileSize> readCcTileSizes(
  BarSettings settings,
  ActiveCcLayoutConfig cfg,
) {
  final partId = cfg.partOptionsId;
  if (partId == null) return parseTileSizes(settings.tileSizes);
  final raw = settings.partOptionsFor(partId)['tileSizes'];
  final Map<String, TileSize> parsed;
  if (raw is List) {
    parsed = parseTileSizes(<String>[
      for (final item in raw)
        if (item is String) item,
    ]);
  } else if (cfg.inheritGlobalControls) {
    parsed = parseTileSizes(settings.tileSizes);
  } else {
    parsed = const <String, TileSize>{};
  }
  final merged = <String, TileSize>{};
  for (final e in cfg.defaultTileSizes.entries) {
    final k = e.key.startsWith('cc.') ? e.key : 'cc.${e.key}';
    merged[k] = e.value;
  }
  for (final e in parsed.entries) {
    final k = e.key.startsWith('cc.') ? e.key : 'cc.${e.key}';
    merged[k] = e.value;
  }
  return merged;
}

BarSettings writeCcControls(
  BarSettings settings,
  ActiveCcLayoutConfig cfg,
  List<String> nextOrder,
) {
  final partId = cfg.partOptionsId;
  if (partId == null) return settings.copyWith(controls: nextOrder);
  return settings.withPartOption(partId, 'controls', nextOrder);
}

BarSettings writeCcTileSize(
  BarSettings settings,
  ActiveCcLayoutConfig cfg,
  String tileId,
  TileSize nextSize,
) {
  final partId = cfg.partOptionsId;
  final key = tileId.startsWith('cc.') ? tileId : 'cc.$tileId';
  if (partId == null) {
    return settings.copyWith(
      tileSizes: writeTileSizes(<String, TileSize>{
        ...parseTileSizes(settings.tileSizes),
        key: nextSize,
      }),
    );
  }
  final cur = readCcTileSizes(settings, cfg);
  cur[key] = nextSize;
  return settings.withPartOption(partId, 'tileSizes', writeTileSizes(cur));
}

BarSettings removeCcTile(
  BarSettings settings,
  ActiveCcLayoutConfig cfg,
  String tileId,
) {
  final next = CcTilePagePartition.removeTile(
    readCcControls(settings, cfg),
    tileId,
  );
  return writeCcControls(settings, cfg, next);
}

/// Restores [cfg] defaults while pushing a reversible undo snapshot.
BarSettings resetActiveCcLayout(
  BarSettings settings,
  ActiveCcLayoutConfig cfg,
) {
  final tileOpts = <String, Map<String, Object?>>{};
  for (final e in settings.effectivePartOptions.entries) {
    if (e.key.startsWith('cc.tile.')) {
      tileOpts[e.key] = Map<String, Object?>.of(e.value);
    }
  }
  final partId = cfg.partOptionsId;
  _ccResetBackups[cfg.storageKey] = _CcResetBackup(
    controls: partId == null ? List<String>.of(settings.controls) : null,
    tileSizes: partId == null ? List<String>.of(settings.tileSizes) : const <String>[],
    presetEntry: partId == null
        ? null
        : Map<String, Object?>.of(settings.partOptionsFor(partId)),
    tileOptions: tileOpts,
  );
  ccResetUndoRevision.value++;

  var next = settings;
  for (final k in tileOpts.keys) {
    next = next.withPartOptions(k, const <String, Object?>{});
  }
  if (partId == null) {
    final nonCc = <String, TileSize>{
      for (final e in parseTileSizes(next.tileSizes).entries)
        if (!e.key.startsWith('cc.')) e.key: e.value,
    };
    return next.copyWith(
      controls: defaultControls,
      tileSizes: writeTileSizes(nonCc),
    );
  }
  return next.withPartOptions(partId, const <String, Object?>{});
}

/// Reverts the latest [resetActiveCcLayout] snapshot for [cfg].
BarSettings undoActiveCcReset(BarSettings settings, ActiveCcLayoutConfig cfg) {
  final backup = _ccResetBackups.remove(cfg.storageKey);
  if (backup == null) return settings;
  ccResetUndoRevision.value++;

  var next = settings;
  for (final e in backup.tileOptions.entries) {
    next = next.withPartOptions(e.key, e.value);
  }
  final partId = cfg.partOptionsId;
  if (partId == null) {
    return next.copyWith(
      controls: backup.controls ?? next.controls,
      tileSizes: backup.tileSizes,
    );
  }
  return next.withPartOptions(
    partId,
    backup.presetEntry ?? const <String, Object?>{},
  );
}
