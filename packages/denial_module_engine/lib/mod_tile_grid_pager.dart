import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/tile_grid.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'cc_pager_layout.dart';

/// Reads tile grid configuration metadata inherited from [KitModTileGridScope].
class KitModTileGridConfig {
  const KitModTileGridConfig({
    required this.nodeId,
    required this.tileSkin,
    required this.layoutScope,
    required this.paginated,
    required this.pageCapacity,
    required this.defaultControls,
    required this.defaultTileSizes,
    required this.showEditFooter,
    this.columns = 4,
  });

  final String nodeId;
  final CcTileVisualSkin tileSkin;
  final String? layoutScope;
  final bool paginated;
  final int? pageCapacity;
  final List<String>? defaultControls;
  final Map<String, TileSize> defaultTileSizes;
  final bool showEditFooter;
  final int columns;

  static Map<String, TileSize> parseDefaultTileSizes(Object? raw) {
    if (raw is Map) {
      final out = <String, TileSize>{};
      for (final entry in raw.entries) {
        final k = entry.key?.toString().trim() ?? '';
        final v = entry.value?.toString().trim() ?? '';
        final m = RegExp(r'^([1-6])x([1-6])$').firstMatch(v);
        if (k.isNotEmpty && m != null) {
          out[k] = TileSize(int.parse(m.group(1)!), int.parse(m.group(2)!));
        }
      }
      return out;
    }
    if (raw is List) {
      final list = <String>[
        for (final item in raw)
          if (item is String && item.trim().isNotEmpty) item.trim(),
      ];
      return parseTileSizes(list);
    }
    return const <String, TileSize>{};
  }
}

/// Inherited config scope around a declarative [TileGrid] so bindings and tile
/// skins resolve preset defaults, skinning, and page metadata cleanly without
/// callbacks on [KitModPanelCallbacks].
class KitModTileGridScope extends InheritedWidget {
  const KitModTileGridScope({
    required this.config,
    required this.pageIndex,
    required this.pageCount,
    required super.child,
    super.key,
  });

  final KitModTileGridConfig config;
  final int pageIndex;
  final int pageCount;

  static KitModTileGridScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KitModTileGridScope>();

  @override
  bool updateShouldNotify(KitModTileGridScope oldWidget) =>
      oldWidget.config.nodeId != config.nodeId ||
      oldWidget.config.tileSkin != config.tileSkin ||
      oldWidget.config.layoutScope != config.layoutScope ||
      oldWidget.config.paginated != config.paginated ||
      oldWidget.config.pageCapacity != config.pageCapacity ||
      oldWidget.pageIndex != pageIndex ||
      oldWidget.pageCount != pageCount;
}

/// Computes packed height of a single [TileGrid] page so a horizontal
/// [PageView] inside a vertical [SingleChildScrollView] always receives bounded
/// height matching the active page cleanly.
double computeTileGridPageHeight({
  required List<Tile> tiles,
  required int columns,
  required double cellHeight,
  required double gap,
  double minEmptyHeight = 84.0,
}) {
  if (tiles.isEmpty) return minEmptyHeight;
  final packed = packTiles(<TileSize>[
    for (final t in tiles) t.size,
  ], columns);
  if (packed.rows <= 0) return minEmptyHeight;
  return packed.rows * cellHeight + (packed.rows - 1) * gap;
}

/// Smoothly paginated DMS-style `CcPager` + `CcPageDots` wrapper around
/// multiple [TileGrid] pages, plus Edit Mode page/footer controls.
class CcTilePagerView extends StatefulWidget {
  const CcTilePagerView({
    required this.pages,
    required this.buildPageGrid,
    required this.columns,
    required this.cellHeight,
    required this.gap,
    required this.editing,
    required this.showDots,
    required this.footer,
    this.onAddPage,
    this.onRemoveEmptyPage,
    super.key,
  });

  final List<List<Tile>> pages;
  final Widget Function(int pageIndex, List<Tile> pageTiles) buildPageGrid;
  final int columns;
  final double cellHeight;
  final double gap;
  final bool editing;
  final bool showDots;
  final Widget? footer;
  final VoidCallback? onAddPage;
  final void Function(int pageIndex)? onRemoveEmptyPage;

  @override
  State<CcTilePagerView> createState() => _CcTilePagerViewState();
}

class _CcTilePagerViewState extends State<CcTilePagerView> {
  late final PageController _controller = PageController();
  int _currentPage = 0;

  @override
  void didUpdateWidget(CcTilePagerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final count = widget.pages.length;
    if (widget.editing && count > oldWidget.pages.length && count > 1) {
      final lastPage = count - 1;
      _currentPage = lastPage;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller.hasClients) {
          _controller.animateToPage(
            lastPage,
            duration: KitMotion.duration(
              context,
              const Duration(milliseconds: 240),
            ),
            curve: KitMotion.outCubic,
          );
        }
      });
      return;
    }
    final maxIdx = math.max(0, count - 1);
    if (_currentPage > maxIdx) {
      _currentPage = maxIdx;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller.hasClients) {
          _controller.jumpToPage(maxIdx);
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _goToPage(int index) {
    final target = index.clamp(0, math.max(0, widget.pages.length - 1)).toInt();
    if (target == _currentPage) return;
    setState(() => _currentPage = target);
    if (_controller.hasClients) {
      _controller.animateToPage(
        target,
        duration: KitMotion.duration(context, const Duration(milliseconds: 240)),
        curve: KitMotion.outCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = widget.pages;
    final count = pages.length;
    final activeIdx = _currentPage.clamp(0, math.max(0, count - 1)).toInt();
    final activeHeight = computeTileGridPageHeight(
      tiles: pages.isEmpty ? const <Tile>[] : pages[activeIdx],
      columns: widget.columns,
      cellHeight: widget.cellHeight,
      gap: widget.gap,
    );

    final Widget pagerBody;
    if (count <= 1) {
      pagerBody = pages.isEmpty
          ? const SizedBox.shrink()
          : widget.buildPageGrid(0, pages.first);
    } else {
      pagerBody = AnimatedContainer(
        duration: KitMotion.duration(context, const Duration(milliseconds: 220)),
        curve: KitMotion.outCubic,
        height: activeHeight + 4,
        child: PageView.builder(
          controller: _controller,
          itemCount: count,
          onPageChanged: (idx) {
            if (idx != _currentPage && mounted) {
              setState(() => _currentPage = idx);
            }
          },
          itemBuilder: (ctx, idx) {
            final pageTiles = pages[idx];
            if (pageTiles.isEmpty && widget.editing) {
              final zh = kitIsChinese(ctx);
              final theme = ctx.shellTheme;
              return Container(
                alignment: Alignment.center,
                margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(
                    KitStyle.of(ctx).corner(14),
                  ),
                  border: Border.all(
                    color: theme.colors.textPrimary.withValues(alpha: 0.16),
                    width: 0.9,
                  ),
                  color: theme.colors.textPrimary.withValues(alpha: 0.04),
                ),
                child: Text(
                  zh
                      ? '第 ${idx + 1} 页为空，可右键磁贴移动到此页'
                      : 'Page ${idx + 1} is empty - right-click any tile to move it here',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: theme.colors.textSecondary,
                    decoration: TextDecoration.none,
                  ),
                ),
              );
            }
            return Align(
              alignment: Alignment.topCenter,
              child: widget.buildPageGrid(idx, pageTiles),
            );
          },
        ),
      );
    }

    final activeIsEmpty =
        pages.isNotEmpty && pages[activeIdx].isEmpty && count > 1;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        pagerBody,
        if (count > 1 || (widget.editing && widget.showDots)) ...<Widget>[
          const SizedBox(height: 8),
          CcPageDotsRow(
            pageCount: count,
            currentPage: activeIdx,
            editing: widget.editing,
            canRemoveEmptyPage: activeIsEmpty,
            onSelectPage: _goToPage,
            onAddPage: widget.onAddPage,
            onRemoveEmptyPage: activeIsEmpty && widget.onRemoveEmptyPage != null
                ? () => widget.onRemoveEmptyPage!(activeIdx)
                : null,
          ),
        ],
        if (widget.footer != null) ...<Widget>[
          const SizedBox(height: 10),
          widget.footer!,
        ],
      ],
    );
  }
}

/// DMS-style clickable pill page dots bar (`CcPageDots`) with prev/next arrows
/// and Edit Mode page add/delete controls.
class CcPageDotsRow extends StatelessWidget {
  const CcPageDotsRow({
    required this.pageCount,
    required this.currentPage,
    required this.editing,
    required this.canRemoveEmptyPage,
    required this.onSelectPage,
    this.onAddPage,
    this.onRemoveEmptyPage,
    super.key,
  });

  final int pageCount;
  final int currentPage;
  final bool editing;
  final bool canRemoveEmptyPage;
  final ValueChanged<int> onSelectPage;
  final VoidCallback? onAddPage;
  final VoidCallback? onRemoveEmptyPage;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final zh = kitIsChinese(context);
    final multi = pageCount > 1;

    Widget arrowButton(IconData icon, bool enabled, VoidCallback onTap) =>
        Pressable(
          onTap: enabled ? onTap : null,
          scale: Pressable.small,
          shape: BorderRadius.circular(style.corner(8)),
          child: Opacity(
            opacity: enabled ? 0.85 : 0.25,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(icon, size: 11, color: theme.colors.textPrimary),
            ),
          ),
        );

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (multi)
          arrowButton(
            KitIcons.chevronLeft,
            currentPage > 0,
            () => onSelectPage(currentPage - 1),
          ),
        const SizedBox(width: 4),
        for (var i = 0; i < pageCount; i++)
          Pressable(
            onTap: () => onSelectPage(i),
            scale: Pressable.small,
            shape: BorderRadius.circular(999),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
              child: AnimatedContainer(
                duration: KitMotion.duration(
                  context,
                  const Duration(milliseconds: 180),
                ),
                curve: KitMotion.outCubic,
                width: i == currentPage ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: i == currentPage
                      ? accent
                      : theme.colors.textPrimary.withValues(alpha: 0.26),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          ),
        const SizedBox(width: 4),
        if (multi)
          arrowButton(
            KitIcons.chevronRight,
            currentPage + 1 < pageCount,
            () => onSelectPage(currentPage + 1),
          ),
        if (editing && onAddPage != null) ...<Widget>[
          const SizedBox(width: 6),
          _FooterActionChip(
            icon: Icons.add_rounded,
            label: zh ? '分页' : 'Page',
            onTap: onAddPage!,
            compact: true,
          ),
        ],
        if (editing && canRemoveEmptyPage && onRemoveEmptyPage != null) ...<Widget>[
          const SizedBox(width: 4),
          _FooterActionChip(
            icon: Icons.delete_outline_rounded,
            label: zh ? '删空页' : 'Del Page',
            onTap: onRemoveEmptyPage!,
            compact: true,
          ),
        ],
      ],
    );
  }
}

/// Shared Edit Mode footer bar (`+ Add Tile`, `Restore Default`, optional
/// `Undo Restore` banner, `+ Page`, and `Done`) for editable Control Center
/// tile grids.
class CcTileEditFooterBar extends StatelessWidget {
  const CcTileEditFooterBar({
    required this.canUndoReset,
    required this.onAddTile,
    required this.onRestoreDefault,
    required this.onUndoReset,
    required this.onDone,
    this.onAddPage,
    super.key,
  });

  final bool canUndoReset;
  final VoidCallback? onAddTile;
  final VoidCallback? onRestoreDefault;
  final VoidCallback? onUndoReset;
  final VoidCallback onDone;
  final VoidCallback? onAddPage;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final zh = kitIsChinese(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (canUndoReset && onUndoReset != null) ...<Widget>[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(style.corner(10)),
              border: Border.all(color: accent.withValues(alpha: 0.35), width: 0.8),
            ),
            child: Row(
              children: <Widget>[
                Icon(Icons.undo_rounded, size: 13.5, color: accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    zh ? '已还原默认配置' : 'Restored preset defaults',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: theme.colors.textPrimary, decoration: TextDecoration.none),
                  ),
                ),
                Pressable(
                  onTap: onUndoReset,
                  scale: Pressable.small,
                  shape: BorderRadius.circular(style.corner(8)),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(style.corner(8))),
                    child: Text(
                      zh ? '撤销还原' : 'Undo Restore',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: style.onAccent(theme), decoration: TextDecoration.none),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          runSpacing: 6,
          children: <Widget>[
            if (onAddTile != null)
              _FooterActionChip(
                icon: Icons.add_rounded,
                label: zh ? '添加磁贴' : 'Add Tile',
                onTap: onAddTile!,
              ),
            if (onAddPage != null)
              _FooterActionChip(
                icon: Icons.note_add_outlined,
                label: zh ? '新增分页' : 'Add Page',
                onTap: onAddPage!,
              ),
            if (onRestoreDefault != null)
              _FooterActionChip(
                icon: Icons.restore_rounded,
                label: zh ? '还原默认' : 'Restore Default',
                onTap: onRestoreDefault!,
              ),
            _FooterActionChip(
              icon: Icons.check_rounded,
              label: zh ? '完成' : 'Done',
              primary: true,
              onTap: onDone,
            ),
          ],
        ),
      ],
    );
  }
}

class _FooterActionChip extends StatelessWidget {
  const _FooterActionChip({required this.icon, required this.label, required this.onTap, this.primary = false, this.compact = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final rad = style.corner(style.square ? 4 : (compact ? 10 : 12));
    final fg = primary ? style.onAccent(theme) : theme.colors.textPrimary;
    final bg = primary ? accent : theme.colors.textPrimary.withValues(alpha: 0.09);

    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: !primary,
      shape: BorderRadius.circular(rad),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 10, vertical: compact ? 3 : 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(rad),
          border: primary
              ? null
              : style.controlLine(theme) ??
                    Border.all(color: theme.colors.textPrimary.withValues(alpha: 0.12), width: 0.8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: compact ? 11 : 12.5, color: fg),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(fontSize: compact ? 10.5 : 11.5, fontWeight: FontWeight.w600, color: fg, decoration: TextDecoration.none),
            ),
          ],
        ),
      ),
    );
  }
}
