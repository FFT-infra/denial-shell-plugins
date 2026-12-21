import 'dart:math' as math;

import 'package:denial_design/kit_controls.dart' show KitSegmentOption;
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart' show showKitDialog;
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/tile_pack.dart' show TileSize;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show CcTileOptionSchemaCatalog, CcTilePagePartition;
import 'package:denial_module_engine/kit_options_ui.dart' show KitOptionsEditor;
import 'package:denial_module_engine/kit_tiles.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../cc_menubar_linkage.dart';
import '../l10n.dart';
import '../panels/widgets.dart' show barIconForName;
import 'cc_layout_store.dart';

const String ccTileOptionsDialogKey = 'denial_topbar.cc_tile_options';

/// Opens an anchored per-tile inline configuration dialog alongside the active
/// Control Center (`closeOpenPanel: false`) embedding [KitOptionsEditor] for
/// [CcTileOptionSchemaCatalog.schemaFor], footprint Size switcher, Pin to Top
/// Bar toggle, Multi-Page placement controls, and Remove.
void showCcTileOptionsPopover({
  required WidgetRef ref,
  required BuildContext context,
  required String tileId,
  required Rect anchor,
  required ActiveCcLayoutConfig layoutConfig,
  required List<TileSize> availableSizes,
  required TileSize currentSize,
}) {
  final media = MediaQuery.maybeSizeOf(context);
  final screenW = math.max(media?.width ?? 1280.0, 480.0);
  final screenH = math.max(media?.height ?? 800.0, 400.0);
  const dialogW = 336.0;
  final placeLeft = anchor.left >= dialogW + 24;
  final placeRight = !placeLeft && (screenW - anchor.right) >= dialogW + 24;
  final targetX = placeLeft
      ? anchor.left - dialogW / 2 - 14
      : placeRight
      ? anchor.right + dialogW / 2 + 14
      : screenW * 0.5;
  final ax = ((targetX / screenW) * 2 - 1).clamp(-0.92, 0.92);
  final ay = ((anchor.center.dy / screenH) * 2 - 1).clamp(-0.68, 0.68);
  showKitDialog(
    ref: ref,
    keyName: ccTileOptionsDialogKey,
    debugLabel: 'CC Tile Options $tileId',
    closeOpenPanel: false,
    width: dialogW,
    radius: 18,
    alignment: Alignment(ax, ay),
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
    builder: (ctx, close) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: math.min(540.0, screenH - 72)),
      child: SingleChildScrollView(
        child: _CcTileOptionsPopoverBody(
          tileId: tileId,
          layoutConfig: layoutConfig,
          availableSizes: availableSizes,
          initialSize: currentSize,
          onClose: close,
        ),
      ),
    ),
  );
}

class _CcTileOptionsPopoverBody extends ConsumerWidget {
  const _CcTileOptionsPopoverBody({
    required this.tileId,
    required this.layoutConfig,
    required this.availableSizes,
    required this.initialSize,
    required this.onClose,
  });

  final String tileId;
  final ActiveCcLayoutConfig layoutConfig;
  final List<TileSize> availableSizes;
  final TileSize initialSize;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final notifier = ref.read(barSettingsProvider.notifier);

    final regSpec = kitTileRegistry.byId(tileId);
    final title = regSpec != null && regSpec.isCustom
        ? regSpec.title
        : context.tr(regSpec?.title ?? tileId);
    final order = readCcControls(settings, layoutConfig);
    final sizes = readCcTileSizes(settings, layoutConfig);
    final curSize = sizes['cc.$tileId'] ?? initialSize;
    final pages = CcTilePagePartition.splitPages(
      order,
      maxItemsPerPage: layoutConfig.pageCapacity,
      keepEmptyExplicitPages: true,
    );
    final currentPage = CcTilePagePartition.pageOfTile(
      order,
      tileId,
      maxItemsPerPage: layoutConfig.pageCapacity,
      keepEmptyExplicitPages: true,
    );

    final optKey = 'cc.tile.$tileId';
    final storedOpts = settings.partOptionsFor(optKey);
    final schema = CcTileOptionSchemaCatalog.schemaFor(tileId, chinese: zh);
    final defaults = CcTileOptionSchemaCatalog.defaultsFor(tileId);
    final link = ccMenuBarLinkFor(tileId);

    void saveTileOptionMap(Map<String, Object?> next) {
      final cleaned = <String, Object?>{};
      for (final e in next.entries) {
        if (defaults[e.key] != e.value) cleaned[e.key] = e.value;
      }
      notifier.save((s) => s.withPartOptions(optKey, cleaned));
    }

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                barIconForName(regSpec?.iconName, fallback: BarIcons.squareGrid),
                size: 16,
                color: accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.title.copyWith(
                        fontSize: 13.5,
                        color: theme.colors.textPrimary,
                      ),
                    ),
                    Text(
                      zh ? '磁贴选项与排版' : 'Tile Options & Layout',
                      style: BarType.caption.copyWith(
                        fontSize: 10.5,
                        color: theme.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Pressable(
                onTap: () {
                  onClose();
                  notifier.save((s) => removeCcTile(s, layoutConfig, tileId));
                },
                scale: Pressable.small,
                wash: true,
                shape: BorderRadius.circular(style.corner(8)),
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: Icon(
                    Icons.delete_outline_rounded,
                    size: 15,
                    color: const Color(0xffff453a),
                  ),
                ),
              ),
              const SizedBox(width: 2),
              Pressable(
                onTap: onClose,
                scale: Pressable.small,
                wash: true,
                shape: style.disc(24),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    KitIcons.xmark,
                    size: 12,
                    color: theme.colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (availableSizes.length > 1) ...<Widget>[
            KitSettingsSection(
              title: zh ? '磁贴尺寸' : 'Tile Size',
              children: <Widget>[
                _CcOptionChipRow(
                  label: zh ? '网格尺寸' : 'Footprint',
                  children: <Widget>[
                    for (final sz in availableSizes)
                      KitSettingsChip(
                        label: '${sz.w}×${sz.h}',
                        selected: sz.w == curSize.w && sz.h == curSize.h,
                        onTap: () => notifier.save(
                          (s) => writeCcTileSize(s, layoutConfig, tileId, sz),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          if (link != null) ...<Widget>[
            KitSettingsSection(
              title: zh ? '顶栏联动' : 'Top Bar Linkage',
              children: <Widget>[
                if (link.kind == CcMenuBarLinkKind.binary)
                  KitSettingsToggle(
                    label: zh ? '固定到顶栏状态区' : 'Pin to Top Bar',
                    value: isCcTileShownInMenuBar(settings, tileId),
                    onChanged: (v) => notifier.save(
                      (s) => applyCcTileMenuBarToggle(s, tileId, visible: v),
                    ),
                  )
                else
                  KitSettingsSegmentedRow<BarStatusVisibility>(
                    label: zh ? '顶栏显示规则' : 'Bar Visibility',
                    value:
                        ccTileMenuBarVisibility(settings, tileId) ??
                        BarStatusVisibility.never,
                    expanded: true,
                    options: <KitSegmentOption<BarStatusVisibility>>[
                      KitSegmentOption<BarStatusVisibility>(
                        value: BarStatusVisibility.always,
                        label: zh ? '总是' : 'Always',
                      ),
                      KitSegmentOption<BarStatusVisibility>(
                        value: BarStatusVisibility.whenActive,
                        label: zh ? '活动时' : 'Active',
                      ),
                      KitSegmentOption<BarStatusVisibility>(
                        value: BarStatusVisibility.never,
                        label: zh ? '不显示' : 'Hide',
                      ),
                    ],
                    onChanged: (v) => notifier.save(
                      (s) => applyCcTileMenuBarVisibility(s, tileId, v),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          if (layoutConfig.paginated || pages.length > 1) ...<Widget>[
            KitSettingsSection(
              title: zh ? '分页位置' : 'Page Placement',
              children: <Widget>[
                _CcOptionChipRow(
                  label: zh ? '移动到分页' : 'Move to Page',
                  children: <Widget>[
                    for (var i = 0; i < pages.length; i++)
                      KitSettingsChip(
                        label: zh ? '第 ${i + 1} 页' : 'Page ${i + 1}',
                        selected: i == currentPage,
                        onTap: () {
                          final moved = CcTilePagePartition.moveTileToPage(
                            order,
                            tileId,
                            i,
                            maxItemsPerPage: layoutConfig.pageCapacity,
                          );
                          notifier.save(
                            (s) => writeCcControls(s, layoutConfig, moved),
                          );
                        },
                      ),
                    KitSettingsChip(
                      label: zh ? '+ 新页面' : '+ New Page',
                      selected: false,
                      onTap: () {
                        final moved = CcTilePagePartition.moveTileToPage(
                          order,
                          tileId,
                          pages.length,
                          maxItemsPerPage: layoutConfig.pageCapacity,
                        );
                        notifier.save(
                          (s) => writeCcControls(s, layoutConfig, moved),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          KitOptionsEditor(
            title: zh ? '功能选项' : 'Tile Options',
            schema: schema,
            values: storedOpts,
            defaults: defaults,
            onReset: storedOpts.isNotEmpty
                ? () => saveTileOptionMap(const <String, Object?>{})
                : null,
            onChanged: saveTileOptionMap,
          ),
        ],
      ),
    );
  }
}

/// Resolves the supported [TileSize] list offered inside [showCcTileOptionsPopover].
List<TileSize> supportedSizesForTilePopover(String id) {
  switch (id) {
    case 'media':
      return const <TileSize>[
        TileSize(2, 1),
        TileSize(2, 2),
        TileSize(4, 1),
        TileSize(4, 2),
      ];
    case 'display':
    case 'sound':
      return const <TileSize>[TileSize(2, 1), TileSize(4, 1)];
    case 'session':
    case 'tray':
      return const <TileSize>[TileSize(4, 1)];
    case 'desktop':
    case 'weather':
    case 'vitals':
      return const <TileSize>[
        TileSize(1, 1),
        TileSize(2, 1),
        TileSize(2, 2),
      ];
    default:
      final spec = kitTileRegistry.byId(id);
      if (spec != null && spec.supportedSizes.isNotEmpty) {
        return <TileSize>[
          for (final s in spec.supportedSizes) TileSize(s.w, s.h),
        ];
      }
      return const <TileSize>[TileSize(1, 1), TileSize(2, 1)];
  }
}

class _CcOptionChipRow extends StatelessWidget {
  const _CcOptionChipRow({required this.label, required this.children});

  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(label, style: KitSettingsType.note(context)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: children),
        ],
      ),
    );
  }
}
