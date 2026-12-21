import 'dart:math' as math;

import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart' show ShellDragRect;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

import 'dock_look_style.dart';
import 'dock_mac_icons.dart'
    show DockStackIcon, DockStackOpenIcon, DockStackPreview;
import 'dock_menu.dart';
import 'dock_mime_icons.dart';
import 'dock_pile.dart';
import 'dock_settings.dart' show DockPosition, DockStackMode;
import 'dock_stack_callout.dart';
import 'dock_stack_fan.dart';
import 'dock_stack_files.dart';
import 'dock_stack_grid.dart';
import 'dock_stack_layout.dart';
import 'dock_stack_style.dart';
import 'dock_stack_thumbs.dart';
import 'dock_stack_tiles.dart';

/// Animated fan row positioned along the arc and telescoping out of [icon].
class DockStackFanRow extends StatelessWidget {
  const DockStackFanRow({
    required this.layout,
    required this.index,
    required this.icon,
    required this.rowProgress,
    required this.closing,
    required this.lit,
    required this.lifting,
    required this.dropTarget,
    this.stacked = true,
    super.key,
  });

  final DockStackLayout layout;
  final int index;
  final Rect icon;
  final double rowProgress;
  final bool closing;
  final bool lit;
  final bool lifting;
  final bool dropTarget;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final row = layout.rows[index];
    final box = layout.fan[index];
    final t = rowProgress.clamp(0.0, 1.0);
    final dyT = closing ? t : rowProgress.clamp(0.0, 1.02);
    final arcT = math.pow(t, 1.35).toDouble();
    final centre = Offset(box.centerX, box.centerY);
    final thumb = DockStackFan.thumbSize;
    final sign = layout.iconLeading ? -1.0 : 1.0;
    final cardFrom = Offset(sign * (box.width - thumb) / 2, 0);
    final pivot = Offset(sign * box.width / 2, 0);
    Offset cardRel(double scale, double angle) {
      final v = cardFrom - pivot;
      final cos = math.cos(angle);
      final sin = math.sin(angle);
      final turned =
          pivot + Offset(v.dx * cos - v.dy * sin, v.dx * sin + v.dy * cos);
      return turned * scale;
    }

    final isCover = stacked && index < DockPile.count;
    final pile = isCover ? index : DockPile.count - 1;
    final pileCentre = stacked
        ? Offset(
            icon.center.dx + icon.width * DockPile.offset(pile).dx,
            icon.center.dy + icon.width * (0.02 + DockPile.offset(pile).dy),
          )
        : icon.center;
    final angle = box.angle * arcT;
    final from = stacked
        ? icon.width * DockPile.edge(pile) * (isCover ? 1.0 : 0.90) / thumb
        : icon.width * 0.86 / thumb;
    final scale = from + (1 - from) * t;
    final settledCard = centre + cardRel(1, box.angle);
    final cardNow = Offset(
      pileCentre.dx + (settledCard.dx - pileCentre.dx) * arcT,
      pileCentre.dy + (settledCard.dy - pileCentre.dy) * dyT,
    );
    final travel = cardNow - cardRel(scale, angle);
    final label = ((t - 0.14) / 0.72).clamp(0.0, 1.0);
    // Cover cards stay opaque until `DockStackIcon` underneath has reached full
    // opacity (`t <= 0.07`), then dissolve to `0` by `t = 0.01` so the final
    // portal unmount is a 0-pixel no-op.
    final cardAlpha = isCover
        ? ((t - 0.01) / 0.06).clamp(0.0, 1.0)
        : stacked
        ? ((t - 0.04) / 0.26).clamp(0.0, 1.0)
        : ((t - 0.04) / 0.18).clamp(0.0, 1.0);
    final fanFactor = isCover ? ((t - 0.04) / 0.66).clamp(0.0, 1.0) : 1.0;
    final rowAlpha = lifting ? 0.35 : cardAlpha;
    if (rowAlpha <= 0.002 && label <= 0.002) {
      return const SizedBox.shrink();
    }
    return Positioned(
      left: 0,
      top: 0,
      child: RepaintBoundary(
        child: Transform.translate(
          offset: travel - Offset(box.width / 2, box.height / 2),
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: lit ? 1 : 0),
            duration: KitMotion.duration(context, KitMotion.fade),
            curve: KitMotion.out,
            builder: (context, hover, _) => Transform.scale(
              scale: scale * (1 + (DockStackFan.hoverScale - 1) * hover),
              child: IgnorePointer(
                child: SizedBox(
                  width: box.width,
                  height: box.height,
                  child: DockStackRowTile(
                    row: row,
                    theme: theme,
                    hover: hover,
                    tilt: angle,
                    label: label,
                    cardOpacity: rowAlpha,
                    labelOpacity: rowAlpha * label,
                    fanFactor: fanFactor,
                    pileLayer: isCover ? index : null,
                    dropTarget: dropTarget,
                    iconLeading: layout.iconLeading,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Static inner body of a List-mode stack panel.
class DockStackListContent extends StatelessWidget {
  const DockStackListContent({
    required this.layout,
    required this.activeTitle,
    required this.openLabel,
    required this.scrollController,
    required this.showHiddenFiles,
    required this.zh,
    required this.selectedIndex,
    required this.onDismiss,
    required this.onOpenFolder,
    required this.onOpenPath,
    required this.onActivateRow,
    required this.onOpenEntry,
    required this.onSecondaryTapEntry,
    super.key,
  });

  final DockStackLayout layout;
  final String? activeTitle;
  final String openLabel;
  final ScrollController scrollController;
  final bool showHiddenFiles;
  final bool zh;
  final int selectedIndex;
  final VoidCallback onDismiss;
  final VoidCallback onOpenFolder;
  final ValueChanged<String> onOpenPath;
  final ValueChanged<DockStackRow> onActivateRow;
  final ValueChanged<DockStackEntry> onOpenEntry;
  final void Function(DockStackEntry entry, Offset globalPos)
  onSecondaryTapEntry;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (activeTitle case final title?)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.text.systemBarCaption.inLook.copyWith(
                color: theme.colors.textTertiary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        Expanded(
          child: layout.rows.isEmpty
              ? Center(
                  child: Text(
                    zh ? '文件夹是空的' : 'Empty folder',
                    style: theme.text.systemBarCaption.inLook.copyWith(
                      color: theme.colors.textTertiary,
                    ),
                  ),
                )
              : SingleChildScrollView(
                  controller: scrollController,
                  physics: layout.scrolls
                      ? const ClampingScrollPhysics()
                      : const NeverScrollableScrollPhysics(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        for (var i = 0; i < layout.rows.length; i++)
                          _buildListRow(
                            context,
                            layout.rows[i],
                            i == selectedIndex,
                          ),
                      ],
                    ),
                  ),
                ),
        ),
        const DockMenuSeparator(),
        DockMenuRow(
          icon: Icons.open_in_new_rounded,
          label: openLabel,
          onTap: onOpenFolder,
        ),
        const SizedBox(height: 6),
      ],
    );
  }

  ShellDragRect? _listPanelBounds(BuildContext context) {
    final ro = context.findRenderObject();
    if (ro is! RenderBox || !ro.hasSize) return null;
    final tl = ro.localToGlobal(Offset.zero);
    return ShellDragRect(
      left: tl.dx,
      top: tl.dy,
      width: ro.size.width,
      height: ro.size.height,
    );
  }

  Widget _buildListRow(
    BuildContext context,
    DockStackRow row,
    bool highlighted,
  ) {
    final entry = row.entry;
    if (entry == null) {
      return DockMenuRow(
        label: row.label,
        highlighted: highlighted,
        onTap: onDismiss,
      );
    }
    if (entry.isDirectory) {
      return DockStackEntryDragWrapper(
        entry: entry,
        panelBoundsOf: () => _listPanelBounds(context),
        child: DockMenuSubmenuRow(
          icon: Icons.folder_rounded,
          label: entry.name,
          highlighted: highlighted,
          onTap: () => onOpenPath(entry.path),
          onSecondaryTapUp: (pos) => onSecondaryTapEntry(entry, pos),
          submenu: (_) => DockStackAsyncDirectoryMenu(
            path: entry.path,
            depth: 0,
            showHiddenFiles: showHiddenFiles,
            zh: zh,
            onOpenEntry: (e) {
              onOpenEntry(e);
              onDismiss();
            },
            onOpenFolder: onOpenPath,
          ),
        ),
      );
    }
    return DockStackEntryDragWrapper(
      entry: entry,
      panelBoundsOf: () => _listPanelBounds(context),
      child: DockMenuRow(
        leading: SizedBox.square(
          dimension: 20,
          child: Center(
            child: DockStackItemIcon(
              entry: entry,
              thumbnail: row.thumbnail,
              size: 19,
              preserveAspect: true,
            ),
          ),
        ),
        label: entry.name,
        highlighted: highlighted,
        onTap: () => onActivateRow(row),
        onSecondaryTapUp: (pos) => onSecondaryTapEntry(entry, pos),
      ),
    );
  }
}

/// Static inner body of a Grid-mode stack panel, virtualized to visible rows.
class DockStackGridContent extends StatelessWidget {
  const DockStackGridContent({
    required this.layout,
    required this.scrollOffset,
    required this.scrollController,
    required this.drilled,
    required this.activeTitle,
    required this.breadcrumb,
    required this.openLabel,
    required this.zh,
    required this.hovered,
    required this.selected,
    required this.dragging,
    required this.dragFrom,
    required this.dragTo,
    required this.onDrillBack,
    required this.onOpenFolder,
    super.key,
  });

  final DockStackLayout layout;
  final double scrollOffset;
  final ScrollController scrollController;
  final bool drilled;
  final String? activeTitle;
  final String breadcrumb;
  final String openLabel;
  final bool zh;
  final int? hovered;
  final int selected;
  final bool dragging;
  final int? dragFrom;
  final int? dragTo;
  final VoidCallback onDrillBack;
  final VoidCallback onOpenFolder;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final width = layout.width;
    final max = math.max(0.0, layout.contentHeight - layout.height);
    final scroll = scrollOffset.clamp(0.0, max);
    final hasTitle = activeTitle != null && activeTitle!.isNotEmpty;
    final showHeader = drilled || hasTitle;
    final header = showHeader ? DockStackLayoutSolver.gridHeaderHeight : 0.0;
    final minTop = scroll - DockStackGrid.cell;
    final maxTop = scroll + layout.height + DockStackGrid.cell;
    return Column(
      children: <Widget>[
        if (showHeader)
          SizedBox(
            height: header,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: <Widget>[
                  if (drilled)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onDrillBack,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                        child: Icon(
                          Icons.arrow_back_ios_new_rounded,
                          size: 13,
                          color: theme.kitAccent,
                        ),
                      ),
                    )
                  else
                    const SizedBox(width: 21),
                  Expanded(
                    child: Center(
                      child: Text(
                        drilled ? breadcrumb : activeTitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.text.systemBarCaption.inLook.copyWith(
                          color: theme.colors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 21),
                ],
              ),
            ),
          ),
        Expanded(
          child: layout.rows.isEmpty
              ? Center(
                  child: Text(
                    zh ? '文件夹是空的' : 'Empty folder',
                    style: theme.text.systemBarCaption.inLook.copyWith(
                      color: theme.colors.textTertiary,
                    ),
                  ),
                )
              : SingleChildScrollView(
                  controller: scrollController,
                  physics: layout.scrolls
                      ? const ClampingScrollPhysics()
                      : const NeverScrollableScrollPhysics(),
                  child: SizedBox(
                    width: width,
                    height: layout.contentHeight,
                    child: Stack(
                      children: <Widget>[
                        for (final cell in layout.grid)
                          if (cell.top + cell.size >= minTop &&
                              cell.top <= maxTop)
                            Positioned(
                              left: cell.left,
                              top: cell.top,
                              width: cell.size,
                              height: cell.size,
                              child: IgnorePointer(
                                child: DockStackGridCellTile(
                                  row: layout.rows[cell.index],
                                  theme: theme,
                                  lit:
                                      hovered == cell.index ||
                                      selected == cell.index,
                                  lifting: dragFrom == cell.index,
                                  dropTarget:
                                      dragging &&
                                      dragTo == cell.index &&
                                      dragFrom != cell.index,
                                ),
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
        ),
        SizedBox(
          height: DockStackLayoutSolver.gridFooterHeight,
          child: Column(
            children: <Widget>[
              Container(
                height: 0.75,
                margin: const EdgeInsets.symmetric(horizontal: 10),
                color: theme.colors.hairlineSoft,
              ),
              Expanded(
                child: _DockGridOpenFooterButton(
                  label: openLabel,
                  onTap: onOpenFolder,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DockGridOpenFooterButton extends StatefulWidget {
  const _DockGridOpenFooterButton({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  State<_DockGridOpenFooterButton> createState() =>
      _DockGridOpenFooterButtonState();
}

class _DockGridOpenFooterButtonState extends State<_DockGridOpenFooterButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final hot = _hovered || _pressed;
    final ink = theme.colors.textPrimary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.fromLTRB(8, 3, 8, 4),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(kitStyle.value.corner(8)),
            color: hot
                ? (dark
                      ? Colors.white.withValues(alpha: _pressed ? 0.16 : 0.10)
                      : Colors.black.withValues(alpha: _pressed ? 0.10 : 0.06))
                : Colors.transparent,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.max,
            children: <Widget>[
              SizedBox(
                width: 13,
                height: 13,
                child: CustomPaint(
                  painter: DockCurvedOpenArrowPainter(
                    ink.withValues(alpha: 0.84),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.text.systemBarCaption.inLook.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: ink.withValues(alpha: 0.90),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Animated callout panel wrapper shared by List and Grid stack views.
class DockStackCalloutPanel extends StatelessWidget {
  const DockStackCalloutPanel({
    required this.layout,
    required this.anchor,
    required this.position,
    required this.hasSideEdge,
    required this.headerOffset,
    this.footerOffset = 0,
    required this.tailSpan,
    required this.baseRadius,
    required this.panelProgress,
    required this.content,
    super.key,
  });

  final DockStackLayout layout;
  final Rect anchor;
  final DockPosition position;
  final bool hasSideEdge;
  final double headerOffset;
  final double footerOffset;
  final double tailSpan;
  final double baseRadius;
  final double panelProgress;
  final Widget content;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final showBottomTail = position == DockPosition.bottom && !hasSideEdge;
    final tailHeight = showBottomTail ? tailSpan : 0.0;
    final tailCenterX = anchor.center.dx - layout.origin.dx;
    final tailAlign = (tailCenterX / math.max(1.0, layout.width)).clamp(
      0.08,
      0.92,
    );
    final panelRadius = kitStyle.value.outer(theme, baseRadius);
    final panelAlpha = (panelProgress / 0.42).clamp(0.0, 1.0);
    return Positioned(
      left: layout.origin.dx,
      top: layout.origin.dy - headerOffset,
      width: layout.width,
      height: layout.height + headerOffset + footerOffset + tailHeight,
      child: Transform.scale(
        scale: 0.08 + 0.92 * panelProgress,
        alignment: position == DockPosition.top
            ? Alignment(tailAlign * 2 - 1, -1)
            : Alignment(tailAlign * 2 - 1, 1),
        child: DockStackCalloutSurface(
          theme: theme,
          radius: panelRadius,
          tailHeight: tailHeight,
          tailCenterX: tailCenterX,
          opacity: panelAlpha,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(panelRadius),
            child: content,
          ),
        ),
      ),
    );
  }
}

/// Renders a macOS folder stack tile in the Dock and handles the seamless
/// cross-fade hand-off between `DockStackIcon` (resting pile / blue folder)
/// and `DockStackOpenIcon` (`v` chevron squircle) while the stack opens/closes.
class DockStackFolderFace extends StatelessWidget {
  const DockStackFolderFace({
    required this.size,
    required this.position,
    required this.folderPath,
    required this.entries,
    required this.stacked,
    required this.pressed,
    required this.fanOpen,
    required this.openProgress,
    required this.activeMode,
    required this.maxFanItems,
    super.key,
  });

  final double size;
  final DockPosition position;
  final String folderPath;
  final List<DockStackEntry> entries;
  final bool stacked;
  final bool pressed;
  final bool fanOpen;
  final ValueListenable<double> openProgress;
  final DockStackMode activeMode;
  final int maxFanItems;

  List<DockStackPreview> _buildPreviews() {
    if (!stacked) return const <DockStackPreview>[];
    final coverEntries = entries.take(DockPile.count).toList(growable: false);
    return <DockStackPreview>[
      for (final entry in coverEntries)
        () {
          final thumbPath = entry.isDirectory
              ? null
              : DockStackThumbs.preview(entry.path);
          return DockStackPreview(
            folder: entry.isDirectory,
            filePath: entry.isDirectory ? null : entry.path,
            mimeIconPath: entry.isDirectory
                ? null
                : DockMimeIcons.iconPathCached(entry.path),
            extension: entry.isDirectory ? null : entry.extension,
            path: thumbPath,
            aspectRatio: thumbPath == null
                ? null
                : DockStackThumbs.aspectRatioCached(thumbPath),
            icon: entry.isDirectory ? null : stackFileIcon(entry.extension),
            color: entry.isDirectory ? null : stackFileColor(entry.extension),
          );
        }(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final previews = _buildPreviews();
    if (!fanOpen) {
      return DockStackIcon(
        key: const ValueKey('stack-pile'),
        size: size,
        previews: previews,
        folderPath: folderPath,
        pressed: pressed,
      );
    }
    final quarterTurns = switch (position) {
      DockPosition.bottom => 0,
      DockPosition.top => 2,
      DockPosition.left => 1,
      DockPosition.right => 3,
    };
    final maybeGridOrList =
        activeMode == DockStackMode.grid ||
        activeMode == DockStackMode.list ||
        entries.length + 1 > maxFanItems;
    final stackedPile = stacked && previews.isNotEmpty;
    return ValueListenableBuilder<double>(
      valueListenable: openProgress,
      builder: (context, p, _) {
        final double openAlpha;
        final double pileOpacity;
        if (maybeGridOrList) {
          openAlpha = (p * 2.4).clamp(0.0, 1.0);
          pileOpacity = (1.0 - openAlpha).clamp(0.0, 1.0);
        } else if (stackedPile) {
          openAlpha = ((p - 0.10) / 0.32).clamp(0.0, 1.0);
          pileOpacity = ((0.14 - p) / 0.10).clamp(0.0, 1.0);
        } else {
          openAlpha = ((p - 0.12) / 0.32).clamp(0.0, 1.0);
          pileOpacity = ((0.22 - p) / 0.16).clamp(0.0, 1.0);
        }
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: <Widget>[
            if (pileOpacity > 0.001)
              Opacity(
                opacity: pileOpacity,
                child: DockStackIcon(
                  key: const ValueKey('stack-pile'),
                  size: size,
                  previews: previews,
                  folderPath: folderPath,
                  pressed: pressed,
                ),
              ),
            if (openAlpha > 0.001)
              Opacity(
                opacity: openAlpha,
                child: DockStackOpenIcon(
                  key: const ValueKey('stack-open'),
                  size: size,
                  quarterTurns: quarterTurns,
                ),
              ),
          ],
        );
      },
    );
  }
}
