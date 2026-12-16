import 'dart:math' as math;

import 'package:denial_design/tile_grid.dart';
import 'package:flutter/widgets.dart';

import 'cc_pager_layout.dart';
import 'mod_eval.dart';
import 'mod_registry.dart';
import 'mod_schema.dart';
import 'mod_tile_grid_pager.dart';
import 'shell_surface_manifest.dart';

export 'mod_tile_grid_pager.dart'
    show
        CcPageDotsRow,
        CcTileEditFooterBar,
        CcTilePagerView,
        KitModTileGridConfig,
        KitModTileGridScope;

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
    this.canUndoReset = false,
    this.tileSkinOverride,
  });

  final List<String> order;
  final Map<String, TileSize> sizes;
  final int? columnsOverride;
  final double? cellHeightOverride;
  final Map<String, List<TileSize>> supportedSizesById;
  final bool canUndoReset;
  final CcTileVisualSkin? tileSkinOverride;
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

  /// Controls whether non-editing tiles can be dragged directly out of the grid
  /// (for example dragging macOS Control Center tiles straight to the Menu Bar).
  TileDirectDragMode directDragModeFor(String id) => TileDirectDragMode.none;

  /// Opens the tile gallery / picker for this grid when `+ Add Tile` is clicked.
  void onAddTile(BuildContext context) {}

  /// Restores the active preset's curated defaults, saving an undo snapshot.
  void onResetDefault(BuildContext context) {}

  /// Restores the state saved right before the latest [onResetDefault] call.
  void onUndoReset(BuildContext context) {}

  bool canUndoReset(BuildContext context) => false;

  /// Appends or inserts a blank page break in the editable multi-page grid.
  void onAddPage(BuildContext context) {}

  /// Removes empty page [pageIndex] (or merges its items safely).
  void onRemovePage(BuildContext context, int pageIndex) {}

  /// Moves [id] to 0-based [targetPage] in multi-page mode.
  void onMoveTileToPage(BuildContext context, String id, int targetPage) {}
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

final Map<String, ({Object? order, Object? sizes, Object? removed})>
_unboundResetBackups =
    <String, ({Object? order, Object? sizes, Object? removed})>{};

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

KitModTileGridConfig _parseGridConfig(KitModNode node) {
  final rawScope = node.atomOptions['layoutScope']?.toString().trim() ?? '';
  final rawCap =
      node.atomOptions['maxItemsPerPage'] ?? node.atomOptions['pageSize'];
  final cap = rawCap is num && rawCap.isFinite && rawCap.round() > 0
      ? rawCap.round()
      : null;
  final rawDefaults = node.atomOptions['defaultControls'];
  final defaultControls = rawDefaults is List
      ? List<String>.unmodifiable(<String>[
          for (final item in rawDefaults)
            if (item is String && item.trim().isNotEmpty) item.trim(),
        ])
      : null;
  return KitModTileGridConfig(
    nodeId: node.id,
    tileSkin: CcTileVisualSkin.parse(node.atomOptions['tileSkin']),
    layoutScope: rawScope.isEmpty ? null : rawScope,
    paginated: node.atomOptions['paginated'] == true,
    pageCapacity: cap,
    defaultControls: defaultControls,
    defaultTileSizes: KitModTileGridConfig.parseDefaultTileSizes(
      node.atomOptions['defaultTileSizes'],
    ),
    showEditFooter: node.atomOptions['showEditFooter'] != false,
    columns: node.columns.clamp(1, 6),
  );
}

/// Declarative editable tile grid primitive (C3 + C4) wrapping [TileGrid] from
/// `denial_design` with DMS-style [CcTilePagerView] multi-page support and
/// native [CcTileVisualSkin] propagation.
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
  final baseConfig = _parseGridConfig(node);

  Widget renderGrid(
    BuildContext ctx,
    KitModTileGridBoundState? bound,
  ) {
    final cols = (bound?.columnsOverride ?? node.columns).clamp(1, 6);
    final effectiveConfig = bound?.tileSkinOverride == null
        ? baseConfig
        : KitModTileGridConfig(
            nodeId: baseConfig.nodeId,
            tileSkin: bound!.tileSkinOverride!,
            layoutScope: baseConfig.layoutScope,
            paginated: baseConfig.paginated,
            pageCapacity: baseConfig.pageCapacity,
            defaultControls: baseConfig.defaultControls,
            defaultTileSizes: baseConfig.defaultTileSizes,
            showEditFooter: baseConfig.showEditFooter,
            columns: cols,
          );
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
    final backupKey = '${spec.id}::${node.id}';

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
          if (CcTilePagePartition.isPageBreakMarker(id) || byId.containsKey(id))
            id,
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

    final nonMarkerCount = orderedIds
        .where((id) => !CcTilePagePartition.isPageBreakMarker(id))
        .length;
    final hasExplicitBreaks = orderedIds.any(
      CcTilePagePartition.isPageBreakMarker,
    );
    final paginatedActive =
        effectiveConfig.paginated ||
        hasExplicitBreaks ||
        (effectiveConfig.pageCapacity != null &&
            nonMarkerCount > effectiveConfig.pageCapacity!);

    final rawPages = paginatedActive
        ? CcTilePagePartition.splitPages(
            orderedIds,
            maxItemsPerPage: effectiveConfig.pageCapacity,
            keepEmptyExplicitPages: editing,
          )
        : <List<String>>[
            <String>[
              for (final id in orderedIds)
                if (!CcTilePagePartition.isPageBreakMarker(id)) id,
            ],
          ];

    return LayoutBuilder(
      builder: (lCtx, constraints) {
        final availW = constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : (node.width ?? 320.0);
        final cellW = math.max(32.0, (availW - (cols - 1) * gap) / cols);
        final cellH = explicitCellH ?? math.max(32.0, cellW / cellAspect);

        final Map<String, BuildContext> tilePageContexts =
            <String, BuildContext>{};

        List<Tile> buildPageTiles(int pageIndex, List<String> pageIds) {
          final tiles = <Tile>[];
          for (final id in pageIds) {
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
                  'page': pageIndex,
                  'skin': effectiveConfig.tileSkin.name,
                },
              };
              builtChild = buildChild(lCtx, childNode, childCtx);
            }
            if (builtChild == null) continue;
            final leaf = builtChild;
            tiles.add(
              Tile(
                id: id,
                size: size,
                supportedSizes: supported,
                onResizeTo:
                    editable && supported != null && supported.length > 1
                    ? (next) => persistSize(id, next)
                    : null,
                onSecondaryTap:
                    binding != null && interactive && !isEditorSelect
                    ? (anchor) => binding.onSecondaryTap(
                        tilePageContexts[id] ?? lCtx,
                        id,
                        anchor,
                      )
                    : null,
                child: Builder(
                  builder: (tileCtx) {
                    tilePageContexts[id] = tileCtx;
                    return leaf;
                  },
                ),
              ),
            );
          }
          return tiles;
        }

        final pageTilesList = <List<Tile>>[
          for (var i = 0; i < rawPages.length; i++)
            buildPageTiles(i, rawPages[i]),
        ];

        Widget buildPageGrid(int pIdx, List<Tile> tiles) => KitModTileGridScope(
          config: effectiveConfig,
          pageIndex: pIdx,
          pageCount: pageTilesList.length,
          child: TileGrid(
            tiles: tiles,
            columns: cols,
            cell: Size(cellW, cellH),
            gap: gap,
            editing: editing,
            showEntrance: showEntrance && !isEditorSelect,
            onReorder: (nextPageOrder) {
              final nextFull = pageTilesList.length > 1 || hasExplicitBreaks
                  ? CcTilePagePartition.reorderWithinPage(
                      orderedIds,
                      pIdx,
                      nextPageOrder,
                      maxItemsPerPage: effectiveConfig.pageCapacity,
                      keepEmptyExplicitPages: editing,
                    )
                  : nextPageOrder;
              if (binding != null) {
                binding.onReorder(lCtx, nextFull);
              } else {
                writeBag(orderKey, nextFull);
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
            directDragModeFor: binding?.directDragModeFor,
            onRequestEdit: editable
                ? () {
                    if (surfaceId.isNotEmpty) {
                      shellSurfaceRuntime.setEditing(
                        outputName,
                        surfaceId,
                        true,
                      );
                    } else {
                      kitModules.setStateKey(
                        spec.id,
                        '${node.id}.editing',
                        true,
                      );
                    }
                  }
                : null,
          ),
        );

        void handleAddPage() {
          if (binding != null) {
            binding.onAddPage(lCtx);
          } else {
            final next = CcTilePagePartition.insertPageBreak(
              orderedIds,
              maxItemsPerPage: effectiveConfig.pageCapacity,
            );
            writeBag(orderKey, next);
          }
        }

        void handleRemoveEmptyPage(int pIdx) {
          if (binding != null) {
            binding.onRemovePage(lCtx, pIdx);
          } else {
            final next = CcTilePagePartition.removePage(
              orderedIds,
              pIdx,
              maxItemsPerPage: effectiveConfig.pageCapacity,
            );
            writeBag(orderKey, next);
          }
        }

        void handleRestoreDefault() {
          if (binding != null) {
            binding.onResetDefault(lCtx);
          } else {
            _unboundResetBackups[backupKey] = (
              order: bag[orderKey],
              sizes: bag[sizesKey],
              removed: bag[removedKey],
            );
            writeBag(orderKey, null);
            writeBag(sizesKey, null);
            writeBag(removedKey, null);
          }
        }

        void handleUndoReset() {
          if (binding != null) {
            binding.onUndoReset(lCtx);
          } else {
            final snap = _unboundResetBackups.remove(backupKey);
            if (snap == null) return;
            writeBag(orderKey, snap.order);
            writeBag(sizesKey, snap.sizes);
            writeBag(removedKey, snap.removed);
          }
        }

        void handleDone() {
          if (hasExplicitBreaks) {
            final pruned = CcTilePagePartition.removeEmptyPages(
              orderedIds,
              maxItemsPerPage: effectiveConfig.pageCapacity,
            );
            if (pruned.length != orderedIds.length) {
              if (binding != null) {
                binding.onReorder(lCtx, pruned);
              } else {
                writeBag(orderKey, pruned);
              }
            }
          }
          if (surfaceId.isNotEmpty) {
            shellSurfaceRuntime.setEditing(outputName, surfaceId, false);
          } else {
            kitModules.setStateKey(spec.id, '${node.id}.editing', false);
          }
        }

        final canUndo = binding != null
            ? (bound?.canUndoReset == true || binding.canUndoReset(lCtx))
            : _unboundResetBackups.containsKey(backupKey);

        final footer = editing && effectiveConfig.showEditFooter
            ? CcTileEditFooterBar(
                canUndoReset: canUndo,
                onAddTile: binding != null
                    ? () => binding.onAddTile(lCtx)
                    : null,
                onAddPage: paginatedActive || pageTilesList.length > 1
                    ? handleAddPage
                    : null,
                onRestoreDefault: handleRestoreDefault,
                onUndoReset: handleUndoReset,
                onDone: handleDone,
              )
            : null;

        final showDots =
            pageTilesList.length > 1 || (editing && effectiveConfig.paginated);

        if (!showDots && footer == null && pageTilesList.length <= 1) {
          if (pageTilesList.isEmpty) return const SizedBox.shrink();
          final grid = buildPageGrid(0, pageTilesList.first);
          final maxH = (node.atomOptions['maxGridHeight'] as num?)?.toDouble();
          if (maxH != null && maxH > 0) {
            return ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxH),
              child: SingleChildScrollView(child: grid),
            );
          }
          return grid;
        }

        return CcTilePagerView(
          pages: pageTilesList,
          buildPageGrid: buildPageGrid,
          columns: cols,
          cellHeight: cellH,
          gap: gap,
          editing: editing,
          showDots: showDots,
          footer: footer,
          onAddPage: paginatedActive || editing ? handleAddPage : null,
          onRemoveEmptyPage: handleRemoveEmptyPage,
        );
      },
    );
  }

  final inner = binding != null
      ? binding.wrapBuilder(
          context: context,
          builder: (ctx, bound) => renderGrid(ctx, bound),
        )
      : Builder(builder: (ctx) => renderGrid(ctx, null));

  return KitModTileGridScope(
    config: baseConfig,
    pageIndex: 0,
    pageCount: 1,
    child: inner,
  );
}
