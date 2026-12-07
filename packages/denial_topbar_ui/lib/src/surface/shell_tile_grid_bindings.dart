import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/continuous_corners.dart';
import 'package:denial_design/kit_glass.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_settings.dart' show openKitSettingsPage;
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/tile_pack.dart'
    show TileSize, parseTileSizes, writeTileSizes;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show
        KitModPanelScope,
        KitModTileGridBinding,
        KitModTileGridBoundState,
        kitModTileGridBindings;
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellActionEnvelope, kitModules, shellActions, shellSurfaceRuntime;
import 'package:denial_module_engine/kit_tiles.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:denial_services/tray_names.dart' show trayNames, trayUsage;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../l10n.dart';
import '../panels/nc_motion.dart';
import '../panels/nc_parts.dart' show NcLook, NcMenu, NcMenuItem;
import '../panels/widgets.dart';
import '../panels/world_clock_card.dart'
    show parseWorldClockCities, worldClockCities, worldClockCitiesToJson;
import 'shell_cc_tile_atom.dart';

bool _tileGridBindingsRegistered = false;

/// Registers generic Layer-4 persistence bindings (`'controls'` & `'widgets'`)
/// for declarative [KitModNodeKind.tileGrid] nodes, connecting them cleanly to
/// [barSettingsProvider] with zero `native*Builder` closures.
void registerShellTileGridBindings(ShellServices services) {
  if (_tileGridBindingsRegistered) return;
  _tileGridBindingsRegistered = true;
  kitModTileGridBindings
    ..register('controls', _ControlsGridBinding(services))
    ..register('widgets', _WidgetsGridBinding(services));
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
  'powermode' => const TileSize(2, 1),
  'dark' ||
  'night' ||
  'screenshot' ||
  'power' ||
  'lock' ||
  'desktop' ||
  'search' ||
  'settings' ||
  'colorpicker' ||
  'clipboard' ||
  'wallpaper' ||
  'rotateLock' ||
  'shortcuts' => const TileSize(1, 1),
  _ => () {
    final spec = kitTileRegistry.byId(id);
    return spec != null
        ? TileSize(spec.defaultSize.w, spec.defaultSize.h)
        : const TileSize(2, 1);
  }(),
};

List<TileSize>? _supportedCcSizes(String id) => switch (id) {
  'media' || 'display' || 'sound' || 'session' || 'tray' => null,
  'desktop' => const <TileSize>[TileSize(1, 1), TileSize(2, 1), TileSize(2, 2)],
  _ => const <TileSize>[TileSize(1, 1), TileSize(2, 1)],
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
  const _ControlsGridBinding(this.services);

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
      final hasBattery = ref.watch(
        services.battery.select((b) => b.capacity != null),
      );
      final showPower =
          settings.ccShowPowerRow ?? KitStyle.of(ctx).ccShowPowerRow;
      final foldedTray = _foldedTrayForControlCenter(ref, services, settings);

      final order = <String>[];
      final sizes = <String, TileSize>{};
      final supported = <String, List<TileSize>>{};
      for (final id in settings.controls) {
        if (id == 'battery' && !hasBattery) continue;
        if (id == 'session' && !showPower) continue;
        if (id == 'tray') continue;
        order.add(id);
        final nat = _naturalCcSize(id);
        final sup = _supportedCcSizes(id);
        final stored = rawSizes['cc.$id'] ?? nat;
        final clamped =
            sup == null || sup.any((s) => s.w == stored.w && s.h == stored.h)
            ? stored
            : nat;
        sizes[id] = clamped;
        if (sup != null) supported[id] = sup;
      }
      if (foldedTray.isNotEmpty) {
        order.add('tray');
        sizes['tray'] = const TileSize(4, 1);
      }

      return builder(
        ctx,
        KitModTileGridBoundState(
          order: order,
          sizes: sizes,
          supportedSizesById: supported,
        ),
      );
    },
  );

  @override
  void onReorder(BuildContext context, List<String> nextOrder) {
    final persisted = <String>[
      for (final id in nextOrder)
        if (id != 'tray') id,
    ];
    final container = ProviderScope.containerOf(context, listen: false);
    container
        .read(barSettingsProvider.notifier)
        .save((s) => s.copyWith(controls: persisted));
  }

  @override
  void onResize(BuildContext context, String id, TileSize nextSize) {
    if (id == 'tray') return;
    final container = ProviderScope.containerOf(context, listen: false);
    container
        .read(barSettingsProvider.notifier)
        .save(
          (s) => s.copyWith(
            tileSizes: writeTileSizes(<String, TileSize>{
              ...parseTileSizes(s.tileSizes),
              'cc.$id': nextSize,
            }),
          ),
        );
  }

  @override
  void onRemove(BuildContext context, String id) {
    if (id == 'tray') return;
    final container = ProviderScope.containerOf(context, listen: false);
    container
        .read(barSettingsProvider.notifier)
        .save(
          (s) => s.copyWith(
            controls: <String>[
              for (final other in s.controls)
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
  }) {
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
    return ShellCcTileAtom(tileId: id, size: size, services: services);
  }

  @override
  void onSecondaryTap(BuildContext context, String id, Rect anchor) {
    if (id == 'tray') return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final settings =
        container.read(barSettingsProvider).value ?? BarSettings.defaults;
    final rawSizes = parseTileSizes(settings.tileSizes);
    final nat = _naturalCcSize(id);
    final sup = _supportedCcSizes(id);
    final cur = rawSizes['cc.$id'] ?? nat;
    final cb = KitModPanelScope.of(context);
    final sid = cb.surfaceId ?? '';
    final out = cb.output?.name ?? '';
    final editing = sid.isNotEmpty && shellSurfaceRuntime.isEditing(out, sid);

    OverlayEntry? entry;
    void closeMenu() {
      entry?.remove();
      entry = null;
    }

    String sizeLabel(TileSize sz) => switch ((sz.w, sz.h)) {
      (1, 1) => '${context.tr('Small')} (1×1)',
      (2, 1) => '${context.tr('Medium')} (2×1)',
      (2, 2) => '${context.tr('Large')} (2×2)',
      _ => '${sz.w}×${sz.h}',
    };

    final items = <NcMenuItem>[
      if (sup != null && sup.length > 1)
        for (final sz in sup)
          NcMenuItem(
            label:
                '${sz.w == cur.w && sz.h == cur.h ? '✓ ' : '   '}${sizeLabel(sz)}',
            onTap: () => onResize(context, id, sz),
          ),
      if (sid.isNotEmpty)
        NcMenuItem(
          label: context.tr(editing ? 'Done' : 'Edit Controls'),
          onTap: () => shellSurfaceRuntime.setEditing(out, sid, !editing),
        ),
      NcMenuItem(
        label: context.tr('Remove'),
        onTap: () => onRemove(context, id),
      ),
    ];

    entry = OverlayEntry(
      builder: (_) => Stack(
        fit: StackFit.expand,
        children: <Widget>[
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: closeMenu,
            child: const SizedBox.expand(),
          ),
          NcMenu(
            anchor: anchor,
            items: items,
            onClose: closeMenu,
            keyboard: false,
          ),
        ],
      ),
    );
    overlay.insert(entry!);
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
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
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

    OverlayEntry? entry;
    void closeMenu() {
      entry?.remove();
      entry = null;
    }

    final items = <NcMenuItem>[
      if (spec.supportedSizes.length > 1)
        for (final sz in spec.supportedSizes)
          NcMenuItem(
            label:
                '${sz == cur ? '✓ ' : '   '}${context.tr(sz.label)} (${sz.gridLabel})',
            onTap: () => onResize(context, id, TileSize(sz.w, sz.h)),
          ),
      if (id == 'clock')
        NcMenuItem(
          label: context.tr(
            widgetClockDigital.value ? 'Analog Clock' : 'Digital Clock',
          ),
          onTap: () {
            final next = !widgetClockDigital.value;
            setWidgetClockDigital(next);
            container
                .read(barSettingsProvider.notifier)
                .save((s) => s.withWidgetOption('clock', 'digital', next));
          },
        ),
      if (id == 'worldclock')
        NcMenuItem(
          label: context.tr('Configure Cities…'),
          onTap: () {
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
              // Standalone preview fallback handled by host dialog router.
              final _ = worldClockCitiesToJson(worldClockCities.value);
            }
          },
        ),
      if (spec.isCustom) ...<NcMenuItem>[
        NcMenuItem(
          label: context.tr('Edit Widget'),
          onTap: () {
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
                      'page': 'shell.extensions',
                      'tab': 'studio',
                      'focusId': id,
                    },
                  ),
                ),
              );
            } else {
              openKitSettingsPage(
                'shell.extensions',
                tab: 'studio',
                focusId: id,
              );
            }
          },
        ),
        NcMenuItem(
          label: context.tr('Delete Custom Widget'),
          onTap: () {
            onRemove(context, id);
            kitModules.remove(id);
          },
        ),
      ],
      NcMenuItem(
        label: context.tr(
          KitStyle.of(context).widgetStyle == KitWidgetStyle.glass
              ? 'Use Color Cards'
              : 'Use Glass Cards',
        ),
        onTap: () => kitWidgetStyle.value =
            KitStyle.of(context).widgetStyle == KitWidgetStyle.glass
            ? KitWidgetStyle.color
            : KitWidgetStyle.glass,
      ),
      if (sid.isNotEmpty)
        NcMenuItem(
          label: context.tr(editing ? 'Done' : 'Edit Widgets'),
          onTap: () => shellSurfaceRuntime.setEditing(out, sid, !editing),
        ),
      NcMenuItem(
        label: context.tr('Remove Widget'),
        onTap: () => onRemove(context, id),
      ),
    ];

    entry = OverlayEntry(
      builder: (_) => Stack(
        fit: StackFit.expand,
        children: <Widget>[
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: closeMenu,
            child: const SizedBox.expand(),
          ),
          NcMenu(
            anchor: anchor,
            items: items,
            onClose: closeMenu,
            keyboard: false,
          ),
        ],
      ),
    );
    overlay.insert(entry!);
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
