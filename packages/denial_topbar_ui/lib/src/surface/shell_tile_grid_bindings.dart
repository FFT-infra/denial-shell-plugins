import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/continuous_corners.dart';
import 'package:denial_design/kit_glass.dart';
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_settings.dart' show openKitSettingsPage;
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/tile_grid.dart' show TileDirectDragMode;
import 'package:denial_design/tile_pack.dart'
    show TileSize, parseTileSizes, writeTileSizes;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show
        CcTilePagePartition,
        KitModPanelScope,
        KitModTileGridBinding,
        KitModTileGridBoundState,
        kitModTileGridBindings;
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellActionEnvelope,
        ShellActionTarget,
        ShellDragEndOutcome,
        ShellDragPayload,
        ShellDragPayloadKind,
        ShellDragPoint,
        kitModules,
        shellActions,
        shellCrossSurfaceDragBus,
        shellSurfaceRuntime;
import 'package:denial_module_engine/kit_tiles.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:denial_services/tray_names.dart' show trayNames, trayUsage;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_menu.dart'
    show BarMenuEntry, BarMenuHeader, BarMenuItem, BarMenuSeparator;
import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../bar_status_drag_link.dart' show ccBarDragBridge;
import '../cc_menubar_linkage.dart';
import '../l10n.dart';
import '../panels/control_gallery.dart' show controlGalleryInlineStateKey;
import '../panels/nc_motion.dart';
import '../panels/nc_parts.dart' show NcLook;
import '../panels/widgets.dart';
import '../panels/world_clock_card.dart'
    show parseWorldClockCities, worldClockCities, worldClockCitiesToJson;
import 'cc_grid_drop_target.dart';
import 'cc_layout_store.dart';
import 'cc_tile_options_popover.dart';
import 'panel_context_menu.dart';
import 'shell_cc_tile_atom.dart';

bool _tileGridBindingsRegistered = false;
_ControlsGridBinding? _activeControlsBinding;

/// Opens the panel-scoped Liquid Glass context menu or tile config for Control
/// Centre tile [tileId] via [KitModTileGridBinding.onSecondaryTap].
bool openControlCenterTileContextMenu(String tileId) =>
    _activeControlsBinding?.openTileMenuById(tileId) ?? false;

/// Registers generic Layer-4 persistence bindings (`'controls'` & `'widgets'`)
/// for declarative [KitModNodeKind.tileGrid] nodes, connecting them cleanly to
/// [barSettingsProvider] with zero `native*Builder` closures.
void registerShellTileGridBindings(ShellServices services) {
  if (_tileGridBindingsRegistered) return;
  _tileGridBindingsRegistered = true;
  final controls = _ControlsGridBinding(services);
  _activeControlsBinding = controls;
  kitModTileGridBindings
    ..register('controls', controls)
    ..register('widgets', _WidgetsGridBinding(services));
}

class _BindingRefScope extends InheritedWidget {
  const _BindingRefScope({required this.ref, required super.child});

  final WidgetRef ref;

  static WidgetRef? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_BindingRefScope>()?.ref;

  @override
  bool updateShouldNotify(_BindingRefScope oldWidget) => ref != oldWidget.ref;
}

TileSize _naturalCcSize(String id) => switch (id) {
  'media' => const TileSize(2, 2),
  'display' || 'sound' || 'session' || 'tray' => const TileSize(4, 1),
  'wifi' ||
  'bluetooth' ||
  'focus' ||
  'recording' ||
  'battery' ||
  'timer' ||
  'caffeine' ||
  'powermode' ||
  'weather' ||
  'vitals' => const TileSize(2, 1),
  _ => () {
    final spec = kitTileRegistry.byId(id);
    return spec != null
        ? TileSize(spec.defaultSize.w, spec.defaultSize.h)
        : const TileSize(1, 1);
  }(),
};

List<String> _foldedTrayForControlCenter(
  WidgetRef ref,
  ShellServices services,
  BarSettings settings,
) {
  if (settings.trayFoldInForce != BarTrayFold.controlCenter) {
    return const <String>[];
  }
  final trayIds = ref.watch(services.trayItemIds);
  if (trayIds.isEmpty) return const <String>[];
  trayNames.resolve(trayIds);
  return partitionTrayIds(
    trayIds,
    settings: settings,
    resolveKey: (id) => trayNames.of(id).key,
    usageCounts: trayUsage.counts,
  ).folded;
}

class _ControlsGridBinding extends KitModTileGridBinding {
  _ControlsGridBinding(this.services);

  final ShellServices services;
  final Map<String, GlobalKey> _tileKeys = <String, GlobalKey>{};

  GlobalKey _keyForTile(String id) =>
      _tileKeys.putIfAbsent(id, () => GlobalKey(debugLabel: 'cc_tile:$id'));

  bool openTileMenuById(String tileId) {
    final key = _tileKeys[tileId];
    final ctx = key?.currentContext;
    if (ctx == null || !ctx.mounted) return false;
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return false;
    final topLeft = box.localToGlobal(Offset.zero);
    onSecondaryTap(
      ctx,
      tileId,
      Rect.fromLTWH(topLeft.dx, topLeft.dy, box.size.width, box.size.height),
    );
    return true;
  }

  @override
  Widget wrapBuilder({
    required BuildContext context,
    required Widget Function(BuildContext ctx, KitModTileGridBoundState state)
    builder,
  }) => ValueListenableBuilder<int>(
    valueListenable: ccResetUndoRevision,
    builder: (revCtx, _, _) => Consumer(
      builder: (ctx, ref, _) {
        final cfg = resolveActiveCcLayoutConfig(ctx);
        final settings =
            ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
        final rawOrder = readCcControls(settings, cfg);
        final rawSizes = readCcTileSizes(settings, cfg);
        final hasBattery = ref.watch(
          services.battery.select((b) => b.capacity != null),
        );
        final showPower =
            settings.ccShowPowerRow ?? KitStyle.of(ctx).ccShowPowerRow;
        final foldedTray = _foldedTrayForControlCenter(ref, services, settings);

        final order = <String>[];
        final sizes = <String, TileSize>{};
        final supported = <String, List<TileSize>>{};
        for (final id in rawOrder) {
          if (CcTilePagePartition.isPageBreakMarker(id)) {
            order.add(id);
            continue;
          }
          if (id == 'battery' && !hasBattery) continue;
          if (id == 'session' && !showPower) continue;
          if (id == 'tray') continue;
          order.add(id);
          final nat = _naturalCcSize(id);
          final sup = supportedSizesForTilePopover(id);
          final stored = rawSizes['cc.$id'] ?? nat;
          final clamped = sup.any((s) => s.w == stored.w && s.h == stored.h)
              ? stored
              : nat;
          sizes[id] = clamped;
          if (sup.length > 1) supported[id] = sup;
        }
        if (foldedTray.isNotEmpty) {
          order.add('tray');
          sizes['tray'] = const TileSize(4, 1);
        }

        return _BindingRefScope(
          ref: ref,
          child: CcGridDropTarget(
            layoutConfig: cfg,
            child: Builder(
              builder: (scopedCtx) => builder(
                scopedCtx,
                KitModTileGridBoundState(
                  order: order,
                  sizes: sizes,
                  supportedSizesById: supported,
                  canUndoReset: canUndoCcReset(cfg.storageKey),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );

  void _save(BuildContext context, BarSettings Function(BarSettings s) fn) {
    final container = ProviderScope.containerOf(context, listen: false);
    container.read(barSettingsProvider.notifier).save(fn);
  }

  @override
  void onReorder(BuildContext context, List<String> nextOrder) {
    final cfg = resolveActiveCcLayoutConfig(context);
    final persisted = <String>[
      for (final id in nextOrder)
        if (id != 'tray') id,
    ];
    _save(context, (s) => writeCcControls(s, cfg, persisted));
  }

  @override
  void onResize(BuildContext context, String id, TileSize nextSize) {
    if (id == 'tray') return;
    final cfg = resolveActiveCcLayoutConfig(context);
    _save(context, (s) => writeCcTileSize(s, cfg, id, nextSize));
  }

  @override
  void onRemove(BuildContext context, String id) {
    if (id == 'tray') return;
    final cfg = resolveActiveCcLayoutConfig(context);
    _save(context, (s) => removeCcTile(s, cfg, id));
  }

  @override
  void onAddTile(BuildContext context) {
    final cb = KitModPanelScope.of(context);
    final sid = cb.surfaceId ?? '';
    final out = cb.output?.name ?? '';
    if (sid.isNotEmpty) {
      shellSurfaceRuntime.setEditing(out, sid, true);
      shellSurfaceRuntime.setLocalState(
        out,
        sid,
        controlGalleryInlineStateKey,
        true,
      );
      return;
    }
    unawaited(
      shellActions.dispatch(
        const ShellActionEnvelope(
          id: 'dialog.open',
          params: <String, Object?>{'kind': 'controlGallery'},
        ),
      ),
    );
  }

  @override
  void onResetDefault(BuildContext context) {
    final cfg = resolveActiveCcLayoutConfig(context);
    _save(context, (s) => resetActiveCcLayout(s, cfg));
  }

  @override
  void onUndoReset(BuildContext context) {
    final cfg = resolveActiveCcLayoutConfig(context);
    _save(context, (s) => undoActiveCcReset(s, cfg));
  }

  @override
  bool canUndoReset(BuildContext context) =>
      canUndoCcReset(resolveActiveCcLayoutConfig(context).storageKey);

  @override
  void onAddPage(BuildContext context) {
    final cfg = resolveActiveCcLayoutConfig(context);
    _save(context, (s) {
      final cur = readCcControls(s, cfg);
      final next = CcTilePagePartition.insertPageBreak(
        cur,
        maxItemsPerPage: cfg.pageCapacity,
      );
      return writeCcControls(s, cfg, next);
    });
  }

  @override
  void onRemovePage(BuildContext context, int pageIndex) {
    final cfg = resolveActiveCcLayoutConfig(context);
    _save(context, (s) {
      final cur = readCcControls(s, cfg);
      final next = CcTilePagePartition.removePage(
        cur,
        pageIndex,
        maxItemsPerPage: cfg.pageCapacity,
      );
      return writeCcControls(s, cfg, next);
    });
  }

  @override
  void onMoveTileToPage(BuildContext context, String id, int targetPage) {
    final cfg = resolveActiveCcLayoutConfig(context);
    _save(context, (s) {
      final cur = readCcControls(s, cfg);
      final next = CcTilePagePartition.moveTileToPage(
        cur,
        id,
        targetPage,
        maxItemsPerPage: cfg.pageCapacity,
      );
      return writeCcControls(s, cfg, next);
    });
  }

  @override
  Widget? buildDynamicItem(
    BuildContext context, {
    required String id,
    required TileSize size,
    required double cellWidth,
    required bool editing,
  }) {
    if (CcTilePagePartition.isPageBreakMarker(id)) return null;
    if (id == 'tray') {
      return Consumer(
        builder: (_, ref, _) {
          final settings =
              ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
          final folded = _foldedTrayForControlCenter(ref, services, settings);
          return ShellCcTileAtom(
            tileId: id,
            size: size,
            services: services,
            trayFolded: folded,
          );
        },
      );
    }
    return KeyedSubtree(
      key: _keyForTile(id),
      child: ShellCcTileAtom(tileId: id, size: size, services: services),
    );
  }

  @override
  void onSecondaryTap(BuildContext context, String id, Rect anchor) {
    if (id == 'tray' || CcTilePagePartition.isPageBreakMarker(id)) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final settings =
        container.read(barSettingsProvider).value ?? BarSettings.defaults;
    final cfg = resolveActiveCcLayoutConfig(context);
    final rawSizes = readCcTileSizes(settings, cfg);
    final nat = _naturalCcSize(id);
    final sup = supportedSizesForTilePopover(id);
    final cur = rawSizes['cc.$id'] ?? nat;
    final cb = KitModPanelScope.of(context);
    final sid = cb.surfaceId ?? '';
    final out = cb.output?.name ?? '';
    final editing = sid.isNotEmpty && shellSurfaceRuntime.isEditing(out, sid);
    final ref = _BindingRefScope.maybeOf(context);
    final zh = kitIsChinese(context);

    void openOptions() {
      if (ref == null) return;
      showCcTileOptionsPopover(
        ref: ref,
        context: context,
        tileId: id,
        anchor: anchor,
        layoutConfig: cfg,
        availableSizes: sup,
        currentSize: cur,
      );
    }

    if (editing && ref != null) {
      openOptions();
      return;
    }

    final menuHost = PanelContextMenuScope.maybeOf(context);
    if (menuHost == null) {
      openOptions();
      return;
    }

    String sizeLabel(TileSize sz) => switch ((sz.w, sz.h)) {
      (1, 1) => context.tr('Small'),
      (2, 1) => context.tr('Medium'),
      (2, 2) => context.tr('Large'),
      _ => '${sz.w}×${sz.h}',
    };

    final link = ccMenuBarLinkFor(id);
    final subpageId = ccTileSubpageId(id);
    final isCompact1x1 = cur.w == 1 && cur.h == 1;
    final curOrder = readCcControls(settings, cfg);
    final pages = CcTilePagePartition.splitPages(
      curOrder,
      maxItemsPerPage: cfg.pageCapacity,
      keepEmptyExplicitPages: true,
    );
    final curPage = CcTilePagePartition.pageOfTile(
      curOrder,
      id,
      maxItemsPerPage: cfg.pageCapacity,
      keepEmptyExplicitPages: true,
    );

    final entries = <BarMenuEntry>[
      if (ref != null) ...<BarMenuEntry>[
        BarMenuItem(
          label: zh ? '配置磁贴选项…' : 'Configure Tile Options…',
          onSelected: openOptions,
        ),
        const BarMenuSeparator(),
      ],
      if (sup.length > 1) ...<BarMenuEntry>[
        BarMenuHeader(context.tr('Size')),
        for (final sz in sup)
          BarMenuItem(
            label: sizeLabel(sz),
            checked: sz.w == cur.w && sz.h == cur.h,
            onSelected: () => onResize(context, id, sz),
          ),
        const BarMenuSeparator(),
      ],
      if (cfg.paginated || pages.length > 1) ...<BarMenuEntry>[
        BarMenuHeader(zh ? '移动到分页' : 'Move to Page'),
        for (var i = 0; i < pages.length; i++)
          BarMenuItem(
            label: zh ? '第 ${i + 1} 页' : 'Page ${i + 1}',
            checked: i == curPage,
            onSelected: () => onMoveTileToPage(context, id, i),
          ),
        BarMenuItem(
          label: zh ? '+ 移动到新分页' : '+ Move to New Page',
          onSelected: () => onMoveTileToPage(context, id, pages.length),
        ),
        const BarMenuSeparator(),
      ],
      if (link != null) ...<BarMenuEntry>[
        if (link.kind == CcMenuBarLinkKind.binary)
          () {
            final shown = isCcTileShownInMenuBar(settings, id);
            return BarMenuItem(
              label: context.tr(
                shown ? 'Remove from Menu Bar' : 'Add to Menu Bar',
              ),
              onSelected: () => _save(
                context,
                (s) => applyCcTileMenuBarToggle(s, id, visible: !shown),
              ),
            );
          }()
        else ...<BarMenuEntry>[
          BarMenuHeader(context.tr('Show in Menu Bar')),
          for (final entry in const <(BarStatusVisibility, String)>[
            (BarStatusVisibility.always, 'Always Show'),
            (BarStatusVisibility.whenActive, 'Show When Active'),
            (BarStatusVisibility.never, "Don't Show"),
          ])
            BarMenuItem(
              label: context.tr(entry.$2),
              checked: ccTileMenuBarVisibility(settings, id) == entry.$1,
              onSelected: () => _save(
                context,
                (s) => applyCcTileMenuBarVisibility(s, id, entry.$1),
              ),
            ),
        ],
        const BarMenuSeparator(),
      ],
      if (isCompact1x1 && subpageId != null && sid.isNotEmpty) ...<BarMenuEntry>[
        BarMenuItem(
          label: context.tr('Open Details'),
          onSelected: () {
            shellSurfaceRuntime.setSubpageAnchor(
              out,
              sid,
              left: anchor.left,
              top: anchor.top,
              width: math.max(anchor.width, 64),
              height: math.max(anchor.height, 64),
              radius: KitStyle.of(context).corner(24),
            );
            unawaited(
              shellActions.dispatch(
                ShellActionEnvelope(
                  id: 'surface.push_subpage',
                  params: <String, Object?>{'subpageId': subpageId},
                  target: ShellActionTarget(
                    surfaceId: sid,
                    outputName: out.isEmpty ? null : out,
                  ),
                ),
              ),
            );
          },
        ),
        const BarMenuSeparator(),
      ],
      if (sid.isNotEmpty)
        BarMenuItem(
          label: context.tr(editing ? 'Done' : 'Edit Controls'),
          onSelected: () => shellSurfaceRuntime.setEditing(out, sid, !editing),
        ),
      BarMenuItem(
        label: context.tr('Remove'),
        onSelected: () => onRemove(context, id),
      ),
    ];

    menuHost.show(globalPosition: anchor.topLeft, entries: entries);
  }

  @override
  TileDirectDragMode directDragModeFor(String id) {
    if (!isCcTileMenuBarLinkable(id)) return TileDirectDragMode.none;
    if (id == 'display' || id == 'sound') {
      return TileDirectDragMode.verticalPullOut;
    }
    return TileDirectDragMode.anyDirection;
  }

  @override
  void onTileDragUpdate(
    BuildContext context,
    String id,
    Offset globalPosition,
  ) {
    ccBarDragBridge.updateDrag(id, globalPosition);
    final point = ShellDragPoint(globalPosition.dx, globalPosition.dy);
    final active = shellCrossSurfaceDragBus.activePayload;
    if (active == null ||
        active.kind != ShellDragPayloadKind.ccTile ||
        active.id != id) {
      final spec = kitTileRegistry.byId(id);
      final rawTitle = spec?.title ?? id;
      final label = context.tr(rawTitle);
      final cb = KitModPanelScope.of(context);
      final sid = cb.surfaceId ?? '';
      final out = cb.output?.name ?? '';
      final editing =
          sid.isNotEmpty && shellSurfaceRuntime.isEditing(out, sid);
      shellCrossSurfaceDragBus.beginDrag(
        ShellDragPayload(
          kind: ShellDragPayloadKind.ccTile,
          id: id,
          sourceSurfaceId: 'controlCenter',
          label: label,
          iconName: spec?.iconName ?? id,
          extra: <String, Object?>{'direct': !editing},
        ),
        point,
      );
    } else {
      shellCrossSurfaceDragBus.updatePointer(point);
    }
  }

  @override
  bool onTileDragDrop(
    BuildContext context,
    String id,
    Offset globalPosition,
  ) {
    if (ccBarDragBridge.completeDrop(id, globalPosition)) {
      shellCrossSurfaceDragBus.endDrag(
        commit: false,
        outcomeOverride: ShellDragEndOutcome.dropped,
      );
      return true;
    }
    return shellCrossSurfaceDragBus.isDragging &&
        shellCrossSurfaceDragBus.endDrag(commit: true);
  }

  @override
  void onTileDragCancel(BuildContext context) {
    ccBarDragBridge.cancelDrag();
    if (shellCrossSurfaceDragBus.activePayload?.kind ==
        ShellDragPayloadKind.ccTile) {
      shellCrossSurfaceDragBus.cancelDrag();
    }
  }
}

class _WidgetsGridBinding extends KitModTileGridBinding {
  const _WidgetsGridBinding(this.services);

  final ShellServices services;

  @override
  Widget wrapBuilder({
    required BuildContext context,
    required Widget Function(BuildContext ctx, KitModTileGridBoundState state)
    builder,
  }) => Consumer(
    builder: (ctx, ref, _) {
      final settings =
          ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
      final rawSizes = parseTileSizes(settings.tileSizes);
      final columns = settings.ncWidgetColumns.clamp(
        BarMetric.ncWidgetColumnsMin,
        BarMetric.ncWidgetColumnsMax,
      );
      final order = <String>[];
      final sizes = <String, TileSize>{};
      final supported = <String, List<TileSize>>{};
      for (final id in settings.widgets) {
        final sz = widgetTileSize(id, rawSizes);
        if (sz == null) continue;
        order.add(id);
        sizes[id] = sz;
        final sup = widgetSupportedTileSizes(id);
        if (sup.length > 1) supported[id] = sup;
      }
      final cellW = columns == NcMotion.widgetColumns
          ? NcMotion.widgetCell(356)
          : math.max(120.0, (356 - (columns - 1) * NcMotion.widgetGap) / columns);
      final cellH = columns == 1
          ? NcMotion.widgetCell(356)
          : (columns == 3 ? math.max(cellW, 148.0) : cellW);
      return builder(
        ctx,
        KitModTileGridBoundState(
          order: order,
          sizes: sizes,
          columnsOverride: columns,
          cellHeightOverride: cellH,
          supportedSizesById: supported,
        ),
      );
    },
  );

  @override
  void onReorder(BuildContext context, List<String> nextOrder) {
    final container = ProviderScope.containerOf(context, listen: false);
    container
        .read(barSettingsProvider.notifier)
        .save((s) => s.copyWith(widgets: nextOrder));
  }

  @override
  void onResize(BuildContext context, String id, TileSize nextSize) {
    final container = ProviderScope.containerOf(context, listen: false);
    container
        .read(barSettingsProvider.notifier)
        .save(
          (s) => s.copyWith(
            tileSizes: writeTileSizes(<String, TileSize>{
              ...parseTileSizes(s.tileSizes),
              'w.$id': nextSize,
            }),
          ),
        );
  }

  @override
  void onRemove(BuildContext context, String id) {
    final container = ProviderScope.containerOf(context, listen: false);
    container
        .read(barSettingsProvider.notifier)
        .save(
          (s) => s.copyWith(
            widgets: <String>[
              for (final other in s.widgets)
                if (other != id) other,
            ],
          ),
        );
  }

  @override
  Widget? buildDynamicItem(
    BuildContext context, {
    required String id,
    required TileSize size,
    required double cellWidth,
    required bool editing,
  }) => ShellNcWidgetCard(id: id, services: services, cellWidth: cellWidth);

  @override
  void onSecondaryTap(BuildContext context, String id, Rect anchor) {
    final menuHost = PanelContextMenuScope.maybeOf(context);
    if (menuHost == null) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final settings =
        container.read(barSettingsProvider).value ?? BarSettings.defaults;
    final sizes = parseTileSizes(settings.tileSizes);
    final spec = kitWidgetRegistry.byId(id);
    if (spec == null) return;
    final cur = resolveWidgetSize(id, sizes) ?? spec.defaultSize;
    final cb = KitModPanelScope.of(context);
    final sid = cb.surfaceId ?? '';
    final out = cb.output?.name ?? '';
    final editing = sid.isNotEmpty && shellSurfaceRuntime.isEditing(out, sid);

    final entries = <BarMenuEntry>[
      if (spec.supportedSizes.length > 1) ...<BarMenuEntry>[
        BarMenuHeader(context.tr('Size')),
        for (final sz in spec.supportedSizes)
          BarMenuItem(
            label: '${context.tr(sz.label)} (${sz.gridLabel})',
            checked: sz == cur,
            onSelected: () => onResize(context, id, TileSize(sz.w, sz.h)),
          ),
        const BarMenuSeparator(),
      ],
      if (id == 'clock')
        BarMenuItem(
          label: context.tr(
            widgetClockDigital.value ? 'Analog Clock' : 'Digital Clock',
          ),
          onSelected: () {
            final next = !widgetClockDigital.value;
            setWidgetClockDigital(next);
            container
                .read(barSettingsProvider.notifier)
                .save((s) => s.withWidgetOption('clock', 'digital', next));
          },
        ),
      if (id == 'worldclock')
        BarMenuItem(
          label: context.tr('Configure Cities…'),
          onSelected: () {
            final opts = settings.widgetOptionsFor('worldclock');
            final fromOpts = parseWorldClockCities(opts['cities']);
            unawaited(
              shellActions.dispatch(
                const ShellActionEnvelope(
                  id: 'dialog.open',
                  params: <String, Object?>{'kind': 'worldClockCities'},
                ),
              ),
            );
            if (!shellActions.hasHandler('dialog.open') &&
                fromOpts.isEmpty &&
                worldClockCities.value.isNotEmpty) {
              final _ = worldClockCitiesToJson(worldClockCities.value);
            }
          },
        ),
      if (spec.isCustom) ...<BarMenuEntry>[
        BarMenuItem(
          label: context.tr('Edit Widget'),
          onSelected: () {
            unawaited(
              shellActions.dispatch(
                const ShellActionEnvelope(id: 'surface.close'),
              ),
            );
            if (shellActions.hasHandler('panel.settings')) {
              unawaited(
                shellActions.dispatch(
                  ShellActionEnvelope(
                    id: 'panel.settings',
                    params: <String, Object?>{
                      'page': 'control_center',
                      'tab': 'tiles',
                    },
                  ),
                ),
              );
            } else {
              openKitSettingsPage('control_center', tab: 'tiles');
            }
          },
        ),
        BarMenuItem(
          label: context.tr('Delete Custom Widget'),
          onSelected: () {
            onRemove(context, id);
            kitModules.remove(id);
          },
        ),
      ],
      BarMenuItem(
        label: context.tr(
          KitStyle.of(context).widgetStyle == KitWidgetStyle.glass
              ? 'Use Color Cards'
              : 'Use Glass Cards',
        ),
        onSelected: () => kitWidgetStyle.value =
            KitStyle.of(context).widgetStyle == KitWidgetStyle.glass
            ? KitWidgetStyle.color
            : KitWidgetStyle.glass,
      ),
      if (sid.isNotEmpty)
        BarMenuItem(
          label: context.tr(editing ? 'Done' : 'Edit Widgets'),
          onSelected: () => shellSurfaceRuntime.setEditing(out, sid, !editing),
        ),
      const BarMenuSeparator(),
      BarMenuItem(
        label: context.tr('Remove Widget'),
        onSelected: () => onRemove(context, id),
      ),
    ];

    menuHost.show(globalPosition: anchor.topLeft, entries: entries);
  }
}

class ShellNcWidgetCard extends ConsumerWidget {
  const ShellNcWidgetCard({
    required this.id,
    required this.services,
    required this.cellWidth,
    super.key,
  });

  final String id;
  final ShellServices services;
  final double cellWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final floating = KitModPanelScope.of(context).floatingGlass;
    final wStyle = style.widgetStyle;
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final sizes = parseTileSizes(settings.tileSizes);
    final resolvedSize = resolveWidgetSize(id, sizes);
    if (resolvedSize == null) return const SizedBox.shrink();

    final fill = widgetPlate(id, theme, style: wStyle);
    final child = buildBarWidget(
      id,
      services,
      cellWidth,
      size: resolvedSize,
      widgetStyle: wStyle,
      options: settings.widgetOptionsFor(id),
      onOptionsChanged: (next) => ref
          .read(barSettingsProvider.notifier)
          .save((s) => s.withWidgetOptions(id, next)),
      onClosePanel: () => unawaited(
        shellActions.dispatch(const ShellActionEnvelope(id: 'surface.close')),
      ),
    );
    final radius = style.outer(theme, NcLook.widgetRadius);
    if (fill == null && wStyle == KitWidgetStyle.glass && floating) {
      return Listener(
        behavior: HitTestBehavior.opaque,
        child: KitGlass(
          material: kitMaterialOf(context, KitTier.card),
          tier: KitTier.card,
          radius: radius,
          grouped: false,
          child: child,
        ),
      );
    }
    final shape = ContinuousCorners(radius: radius);
    return Listener(
      behavior: HitTestBehavior.opaque,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: shape,
          color: fill ?? NcLook.widgetFill(theme),
          shadows: !floating ? null : style.cast(NcLook.widgetShadow(theme)),
        ),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: ShapeDecoration(
            shape: ContinuousCorners(
              radius: shape.radius,
              side: style.flat
                  ? BorderSide(color: theme.colors.hairline)
                  : BorderSide(color: theme.colors.hairlineSoft, width: 0.5),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
