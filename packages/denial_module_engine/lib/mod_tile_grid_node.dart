import 'dart:math' as math;

import 'package:denial_design/tile_grid.dart';
import 'package:flutter/widgets.dart';

import 'mod_eval.dart';
import 'mod_registry.dart';
import 'mod_schema.dart';
import 'shell_surface_manifest.dart';

typedef KitModChildBuilder =
    Widget Function(
      BuildContext context,
      KitModNode node,
      Map<String, Object?> evalContext,
    );

/// Parses a `WxH` footprint token (e.g. `'2x1'`) into a [TileSize].
TileSize? _parseSingleTileSize(Object? raw) {
  if (raw is! String) return null;
  final m = RegExp(r'^([1-6])x([1-6])$').firstMatch(raw.trim());
  if (m == null) return null;
  return TileSize(int.parse(m.group(1)!), int.parse(m.group(2)!));
}

TileSize _defaultSizeForNode(KitModNode node) {
  final byStr = _parseSingleTileSize(node.atomOptions['size']);
  if (byStr != null) return byStr;
  final rawW = node.atomOptions['w'];
  final rawH = node.atomOptions['h'];
  final w = rawW is num && rawW.isFinite ? rawW.round().clamp(1, 6) : 1;
  final h = rawH is num && rawH.isFinite ? rawH.round().clamp(1, 6) : 1;
  return TileSize(w, h);
}

List<TileSize>? _supportedSizesForNode(KitModNode node) {
  final raw = node.atomOptions['supportedSizes'];
  if (raw is! List) return null;
  final out = <TileSize>[];
  for (final item in raw) {
    final parsed = _parseSingleTileSize(item);
    if (parsed != null) out.add(parsed);
  }
  return out.isEmpty ? null : out;
}

/// Declarative editable tile grid primitive (C3 + C4) wrapping
/// [TileGrid] from `denial_design`.
///
/// Injects `tile: {w, h, id, editing}` into each child's evaluation context so
/// child trees adapt between footprints (e.g. `1x1` icon-only vs `2x1` pill)
/// purely via `visibleWhen: "tile.w >= 2"` without Dart widget subclasses.
Widget buildKitModTileGrid(
  BuildContext context, {
  required KitModSpec spec,
  required KitModNode node,
  required Map<String, Object?> evalContext,
  required KitModChildBuilder buildChild,
  required bool interactive,
  required bool isEditorSelect,
  required String outputName,
  required String surfaceId,
}) {
  final cols = node.columns.clamp(1, 6);
  final gap = node.gap;
  final editable =
      interactive &&
      !isEditorSelect &&
      node.atomOptions['editable'] != false;
  final showEntrance = node.atomOptions['showEntrance'] != false;
  final rawCellH = node.atomOptions['cellHeight'];
  final explicitCellH = rawCellH is num && rawCellH.isFinite
      ? rawCellH.toDouble()
      : null;
  final rawAspect = node.atomOptions['cellAspect'];
  final cellAspect = rawAspect is num && rawAspect.isFinite && rawAspect > 0.2
      ? rawAspect.toDouble()
      : 1.0;

  final bool editing;
  if (!editable) {
    editing = false;
  } else if (node.valueExpr.trim().isNotEmpty) {
    editing = evalKitModBool(node.valueExpr, evalContext);
  } else if (surfaceId.isNotEmpty) {
    editing = shellSurfaceRuntime.isEditing(outputName, surfaceId);
  } else {
    editing = kitModules.stateFor(spec)['${node.id}.editing'] == true;
  }

  final orderKey = '${node.id}.order';
  final sizesKey = '${node.id}.sizes';
  final removedKey = '${node.id}.removed';

  Map<String, Object?> stateBag() => surfaceId.isNotEmpty
      ? shellSurfaceRuntime.localState(outputName, surfaceId)
      : kitModules.stateFor(spec);

  void writeBag(String key, Object? value) {
    if (surfaceId.isNotEmpty) {
      shellSurfaceRuntime.setLocalState(outputName, surfaceId, key, value);
    } else {
      kitModules.setStateKey(spec.id, key, value);
    }
  }

  final bag = stateBag();
  final removedRaw = bag[removedKey];
  final removedIds = <String>{
    if (removedRaw is List)
      for (final item in removedRaw)
        if (item is String) item,
  };
  final sizesRaw = bag[sizesKey];
  final customSizes = sizesRaw is List
      ? parseTileSizes(<String>[
          for (final item in sizesRaw)
            if (item is String) item,
        ])
      : const <String, TileSize>{};
  final orderRaw = bag[orderKey];
  final customOrder = orderRaw is List
      ? <String>[
          for (final item in orderRaw)
            if (item is String) item,
        ]
      : const <String>[];

  // Filter visible & non-removed children, then apply custom order.
  final byId = <String, KitModNode>{};
  final defaultOrder = <String>[];
  for (final child in node.children) {
    if (!isEditorSelect && removedIds.contains(child.id)) continue;
    if (!isEditorSelect &&
        child.visibleWhen.isNotEmpty &&
        !evalKitModBool(child.visibleWhen, evalContext)) {
      continue;
    }
    byId[child.id] = child;
    defaultOrder.add(child.id);
  }
  final orderedIds = <String>[
    for (final id in customOrder)
      if (byId.containsKey(id)) id,
    for (final id in defaultOrder)
      if (!customOrder.contains(id)) id,
  ];

  void persistSize(String tileId, TileSize next) {
    final merged = Map<String, TileSize>.of(customSizes)..[tileId] = next;
    writeBag(sizesKey, writeTileSizes(merged));
  }

  return LayoutBuilder(
    builder: (ctx, constraints) {
      final availW = constraints.maxWidth.isFinite && constraints.maxWidth > 0
          ? constraints.maxWidth
          : (node.width ?? 320.0);
      final cellW = math.max(
        32.0,
        (availW - (cols - 1) * gap) / cols,
      );
      final cellH = explicitCellH ?? math.max(32.0, cellW / cellAspect);

      final tiles = <Tile>[
        for (final id in orderedIds)
          () {
            final child = byId[id]!;
            final size = customSizes[id] ?? _defaultSizeForNode(child);
            final supported = _supportedSizesForNode(child);
            final childCtx = <String, Object?>{
              ...evalContext,
              'tile': <String, Object?>{
                'id': id,
                'w': size.w,
                'h': size.h,
                'editing': editing,
              },
            };
            return Tile(
              id: id,
              size: size,
              supportedSizes: supported,
              onResizeTo: editable && supported != null && supported.length > 1
                  ? (next) => persistSize(id, next)
                  : null,
              child: buildChild(ctx, child, childCtx),
            );
          }(),
      ];

      return TileGrid(
        tiles: tiles,
        columns: cols,
        cell: Size(cellW, cellH),
        gap: gap,
        editing: editing,
        showEntrance: showEntrance && !isEditorSelect,
        onReorder: (nextOrder) => writeBag(orderKey, nextOrder),
        onRemove: (tileId) {
          final nextRemoved = <String>[...removedIds, tileId];
          writeBag(removedKey, nextRemoved);
        },
        onRequestEdit: editable
            ? () {
                if (surfaceId.isNotEmpty) {
                  shellSurfaceRuntime.setEditing(outputName, surfaceId, true);
                } else {
                  kitModules.setStateKey(spec.id, '${node.id}.editing', true);
                }
              }
            : null,
      );
    },
  );
}
