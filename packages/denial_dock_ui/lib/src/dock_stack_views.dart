import 'dart:math' as math;

import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/material.dart';

import 'dock_look_style.dart';
import 'dock_menu.dart';
import 'dock_pile.dart';
import 'dock_settings.dart' show DockPosition;
import 'dock_stack_callout.dart';
import 'dock_stack_fan.dart';
import 'dock_stack_files.dart';
import 'dock_stack_grid.dart';
import 'dock_stack_layout.dart';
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

    final isCover = index < DockPile.count;
    final pile = isCover ? index : DockPile.count - 1;
    final pileCentre = Offset(
      icon.center.dx + icon.width * DockPile.offset(pile).dx,
      icon.center.dy + icon.width * (0.02 + DockPile.offset(pile).dy),
    );
    final angle = box.angle * arcT;
    final from =
        icon.width * DockPile.edge(pile) * (isCover ? 1.0 : 0.90) / thumb;
    final scale = from + (1 - from) * t;
    final settledCard = centre + cardRel(1, box.angle);
    final cardNow = Offset(
      pileCentre.dx + (settledCard.dx - pileCentre.dx) * arcT,
      pileCentre.dy + (settledCard.dy - pileCentre.dy) * dyT,
    );
    final travel = cardNow - cardRel(scale, angle);
    final label = ((t - 0.14) / 0.72).clamp(0.0, 1.0);
    final cardAlpha = isCover ? 1.0 : (t / 0.30).clamp(0.0, 1.0);
    final rowAlpha = lifting ? 0.35 : cardAlpha;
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
    required this.onDismiss,
    required this.onOpenFolder,
    required this.onActivateRow,
    required this.onOpenEntry,
    super.key,
  });

  final DockStackLayout layout;
  final String? activeTitle;
  final String openLabel;
  final ScrollController scrollController;
  final bool showHiddenFiles;
  final bool zh;
  final VoidCallback onDismiss;
  final VoidCallback onOpenFolder;
  final ValueChanged<DockStackRow> onActivateRow;
  final ValueChanged<DockStackEntry> onOpenEntry;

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
          child: SingleChildScrollView(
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
                  for (final row in layout.rows) _buildListRow(row),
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
        const SizedBox(height: 2),
      ],
    );
  }

  Widget _buildListRow(DockStackRow row) {
    final entry = row.entry;
    if (entry == null) {
      return DockMenuRow(label: row.label, onTap: onDismiss);
    }
    if (entry.isDirectory) {
      return DockMenuSubmenuRow(
        icon: Icons.folder_rounded,
        label: entry.name,
        submenu: (_) => DockStackAsyncDirectoryMenu(
          path: entry.path,
          depth: 0,
          showHiddenFiles: showHiddenFiles,
          zh: zh,
          onOpenEntry: (e) {
            onOpenEntry(e);
            onDismiss();
          },
        ),
      );
    }
    return DockMenuRow(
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
      onTap: () => onActivateRow(row),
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
    required this.breadcrumb,
    required this.zh,
    required this.hovered,
    required this.selected,
    required this.dragging,
    required this.dragFrom,
    required this.dragTo,
    required this.onDrillBack,
    super.key,
  });

  final DockStackLayout layout;
  final double scrollOffset;
  final ScrollController scrollController;
  final bool drilled;
  final String breadcrumb;
  final bool zh;
  final int? hovered;
  final int selected;
  final bool dragging;
  final int? dragFrom;
  final int? dragTo;
  final VoidCallback onDrillBack;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final width = layout.width;
    final max = math.max(0.0, layout.contentHeight - layout.height);
    final scroll = scrollOffset.clamp(0.0, max);
    final header = drilled ? 32.0 : 0.0;
    final minTop = scroll - DockStackGrid.cell;
    final maxTop = scroll + layout.height + DockStackGrid.cell;
    return Column(
      children: <Widget>[
        if (drilled)
          SizedBox(
            height: header,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: <Widget>[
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
                  ),
                  Expanded(
                    child: Center(
                      child: Text(
                        breadcrumb,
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
      ],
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
      height: layout.height + headerOffset + tailHeight,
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
