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

/// Live snapshot returned by a registered [KitModTileGridBinding] so a
/// declarative `tileGrid` node can reflect persisted user order, tile sizes,
/// dynamic gallery items, and right-click context menus without Layer-4 widget
/// builder closures on [KitModPanelCallbacks].
class KitModTileGridBoundState {
  const KitModTileGridBoundState({
    required this.order,
    required this.sizes,
    this.columnsOverride,
    this.cellHeightOverride,
    this.supportedSizesById = const <String, List<TileSize>>{},
  });

  final List<String> order;
  final Map<String, TileSize> sizes;
  final int? columnsOverride;
  final double? cellHeightOverride;
  final Map<String, List<TileSize>> supportedSizesById;
}

/// Generic host persistence & item-factory binding for [KitModNodeKind.tileGrid]
/// nodes declaring `atomOptions['binding']` (e.g. `'controls'` or `'widgets'`).
abstract class KitModTileGridBinding {
  const KitModTileGridBinding();

  Widget wrapBuilder({
    required BuildContext context,
    required Widget Function(BuildContext ctx, KitModTileGridBoundState state)
    builder,
  });

  void onReorder(BuildContext context, List<String> nextOrder);
  void onResize(BuildContext context, String id, TileSize nextSize);
  void onRemove(BuildContext context, String id);

  Widget? buildDynamicItem(
    BuildContext context, {
    required String id,
    required TileSize size,
    required double cellWidth,
    required bool editing,
  });

  void onSecondaryTap(BuildContext context, String id, Rect anchor) {}

  void onTileDragUpdate(
    BuildContext context,
    String id,
    Offset globalPosition,
  ) {}

  bool onTileDragDrop(
    BuildContext context,
    String id,
    Offset globalPosition,
  ) => false;

  void onTileDragCancel(BuildContext context) {}
}

/// Process-wide registry of generic `tileGrid` persistence bindings.
class KitModTileGridBindingRegistry extends ChangeNotifier {
  final Map<String, KitModTileGridBinding> _bindings =
      <String, KitModTileGridBinding>{};

  KitModTileGridBinding? byId(String id) => _bindings[id];

  void register(String id, KitModTileGridBinding binding) {
    if (identical(_bindings[id], binding)) return;
    _bindings[id] = binding;
    notifyListeners();
  }
}

final KitModTileGridBindingRegistry kitModTileGridBindings =
    KitModTileGridBindingRegistry();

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

/// Declarative editable tile grid primitive (C3 + C4) wrapping [TileGrid] from
/// `denial_design`.
///
/// Injects `tile: {w, h, id, editing}` into each child's evaluation context so
/// child trees adapt between footprints (`1x1` / `2x1` / `2x2` / `4x1`) purely
/// via data bindings without Dart widget subclasses.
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
  final bindingId = node.atomOptions['binding'];
  final binding = bindingId is String && bindingId.isNotEmpty
      ? kitModTileGridBindings.byId(bindingId)
      : null;

  Widget renderGrid(
    BuildContext ctx,
    KitModTileGridBoundState? bound,
  ) {
    final cols = (bound?.columnsOverride ?? node.columns).clamp(1, 6);
    final gap = node.gap;
    final editable =
        interactive &&
        !isEditorSelect &&
        node.atomOptions['editable'] != false;
    final showEntrance = node.atomOptions['showEntrance'] != false;
    final rawCellH = node.atomOptions['cellHeight'];
    final explicitCellH =
        bound?.cellHeightOverride ??
        (rawCellH is num && rawCellH.isFinite ? rawCellH.toDouble() : null);
    final rawAspect = node.atomOptions['cellAspect'];
    final cellAspect =
        rawAspect is num && rawAspect.isFinite && rawAspect > 0.2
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
      if (bound == null && removedRaw is List)
        for (final item in removedRaw)
          if (item is String) item,
    };
    final sizesRaw = bag[sizesKey];
    final customSizes = bound != null
        ? bound.sizes
        : (sizesRaw is List
              ? parseTileSizes(<String>[
                  for (final item in sizesRaw)
                    if (item is String) item,
                ])
              : const <String, TileSize>{});
    final orderRaw = bag[orderKey];
    final customOrder = bound != null
        ? bound.order
        : (orderRaw is List
              ? <String>[
                  for (final item in orderRaw)
                    if (item is String) item,
                ]
              : const <String>[]);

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

    final List<String> orderedIds;
    if (bound != null) {
      orderedIds = bound.order;
    } else {
      orderedIds = <String>[
        for (final id in customOrder)
          if (byId.containsKey(id)) id,
        for (final id in defaultOrder)
          if (!customOrder.contains(id)) id,
      ];
    }

    void persistSize(String tileId, TileSize next) {
      if (binding != null) {
        binding.onResize(ctx, tileId, next);
      } else {
        final merged = Map<String, TileSize>.of(customSizes)..[tileId] = next;
        writeBag(sizesKey, writeTileSizes(merged));
      }
    }

    return LayoutBuilder(
      builder: (lCtx, constraints) {
        final availW = constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : (node.width ?? 320.0);
        final cellW = math.max(32.0, (availW - (cols - 1) * gap) / cols);
        final cellH = explicitCellH ?? math.max(32.0, cellW / cellAspect);

        final tiles = <Tile>[];
        for (final id in orderedIds) {
          final childNode = byId[id];
          final size =
              customSizes[id] ??
              (childNode != null
                  ? _defaultSizeForNode(childNode)
                  : const TileSize(2, 1));
          final supported =
              bound?.supportedSizesById[id] ??
              (childNode != null ? _supportedSizesForNode(childNode) : null);
          Widget? builtChild;
          if (binding != null) {
            builtChild = binding.buildDynamicItem(
              lCtx,
              id: id,
              size: size,
              cellWidth: cellW,
              editing: editing,
            );
          }
          if (builtChild == null && childNode != null) {
            final childCtx = <String, Object?>{
              ...evalContext,
              'tile': <String, Object?>{
                'id': id,
                'w': size.w,
                'h': size.h,
                'editing': editing,
              },
            };
            builtChild = buildChild(lCtx, childNode, childCtx);
          }
          if (builtChild == null) continue;
          tiles.add(
            Tile(
              id: id,
              size: size,
              supportedSizes: supported,
              onResizeTo: editable && supported != null && supported.length > 1
                  ? (next) => persistSize(id, next)
                  : null,
              onSecondaryTap: binding != null && interactive && !isEditorSelect
                  ? (anchor) => binding.onSecondaryTap(lCtx, id, anchor)
                  : null,
              child: builtChild,
            ),
          );
        }

        return TileGrid(
          tiles: tiles,
          columns: cols,
          cell: Size(cellW, cellH),
          gap: gap,
          editing: editing,
          showEntrance: showEntrance && !isEditorSelect,
          onReorder: (nextOrder) {
            if (binding != null) {
              binding.onReorder(lCtx, nextOrder);
            } else {
              writeBag(orderKey, nextOrder);
            }
          },
          onRemove: (tileId) {
            if (binding != null) {
              binding.onRemove(lCtx, tileId);
            } else {
              writeBag(removedKey, <String>[...removedIds, tileId]);
            }
          },
          onTileDragUpdate: binding == null
              ? null
              : (id, pos) => binding.onTileDragUpdate(lCtx, id, pos),
          onTileDragDrop: binding == null
              ? null
              : (id, pos) => binding.onTileDragDrop(lCtx, id, pos),
          onTileDragCancel: binding == null
              ? null
              : () => binding.onTileDragCancel(lCtx),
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

  if (binding != null) {
    return binding.wrapBuilder(
      context: context,
      builder: (ctx, bound) => renderGrid(ctx, bound),
    );
  }
  return renderGrid(context, null);
}
