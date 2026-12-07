import 'dart:math' as math;

import 'package:denial_design/kit_entrance.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_springs.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import 'bar_settings.dart';
import 'l10n.dart';
import 'workspace_overview_cards.dart';
import 'workspace_overview_layout.dart';
import 'workspace_overview_overlays.dart';

typedef WorkspaceThumbBuilder =
    Widget Function(
      DenialWindow window,
      OvRect rect, {
      required bool live,
      required bool current,
      bool ghost,
      bool movable,
    });

class WorkspaceOverviewCardTile extends StatelessWidget {
  const WorkspaceOverviewCardTile({
    required this.index,
    required this.activeSpace,
    required this.spaceCount,
    required this.grid,
    required this.gridKey,
    required this.bounds,
    required this.windows,
    required this.ghosts,
    required this.drag,
    required this.wallpaper,
    required this.barSettings,
    required this.buildThumb,
    required this.onGo,
    required this.onRemoveWorkspace,
    required this.onContextMenu,
    super.key,
  });

  final int index;
  final int activeSpace;
  final int spaceCount;
  final OverviewGrid grid;
  final GlobalKey gridKey;
  final Rect bounds;
  final List<DenialWindow> windows;
  final Map<int, DenialWindow> ghosts;
  final WorkspaceDragState? drag;
  final WorkspaceOutputWallpaper? wallpaper;
  final BarSettings barSettings;
  final WorkspaceThumbBuilder buildThumb;
  final ValueChanged<int> onGo;
  final VoidCallback onRemoveWorkspace;
  final void Function(int space, Offset globalPosition) onContextMenu;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final accent = style.accent(theme);
    final radius = style.radius(theme, 12);
    final inner = math.max(0.0, radius - 2);
    final frame = math.max(2.0, style.borderWidth);

    final space = index + 1;
    final rect = grid.cardRect(index);
    final active = space == activeSpace;
    final hot = drag != null && drag!.target == index;
    final mine = <DenialWindow>[
      for (final w in windows)
        if (w.workspaceId == space && !w.minimized) w,
    ];
    final gone = <DenialWindow>[
      for (final w in ghosts.values)
        if (w.workspaceId == space && !w.minimized) w,
    ];
    final allowLive = active
        ? barSettings.overviewLiveCurrentWorkspace
        : barSettings.overviewLiveOtherWorkspaces;

    OvRect place(DenialWindow w) => mapWindowToCard(
      window: workspaceOvRect(w.presentationCoordinateRect),
      screen: workspaceOvRect(bounds),
      cardWidth: rect.width,
      cardHeight: rect.height,
    );

    Widget? slot;
    if (drag != null && hot && drag!.point != null) {
      final size = place(drag!.window);
      final box = gridKey.currentContext?.findRenderObject();
      final at = box is RenderBox
          ? box.globalToLocal(drag!.at)
          : Offset.zero;
      slot = Positioned(
        left: (at.dx - rect.left - size.width / 2)
            .clamp(0.0, rect.width - size.width)
            .toDouble(),
        top: (at.dy - rect.top - size.height / 2)
            .clamp(0.0, rect.height - size.height)
            .toDouble(),
        width: size.width,
        height: size.height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(style.corner(5)),
            border: Border.all(color: accent, width: 1.5),
          ),
        ),
      );
    }

    final cardTitle = WorkspaceNames.formatCardTitle(
      space,
      names: barSettings.workspaceNames,
      defaultPrefix: context.tr('Desktop'),
      style: barSettings.workspaceIndicatorStyle,
    );

    return Positioned(
      left: rect.left,
      top: rect.top,
      width: rect.width,
      height: grid.cellHeight,
      child: KitEntranceItem(
        row: index ~/ grid.columns,
        col: index % grid.columns,
        child: Column(
          children: <Widget>[
            GestureDetector(
              onSecondaryTapUp: (d) => onContextMenu(space, d.globalPosition),
              child: Pressable(
                scale: Pressable.large,
                wash: true,
                shape: BorderRadius.circular(radius),
                onTap: () => onGo(space),
                child: AnimatedContainer(
                  duration: KitMotion.duration(context, KitMotion.fill),
                  width: rect.width,
                  height: rect.height,
                  decoration: BoxDecoration(
                    color: hot
                        ? accent.withValues(alpha: 0.16)
                        : ink.withValues(alpha: active ? 0.09 : 0.06),
                    borderRadius: BorderRadius.circular(radius),
                    border: Border.all(
                      color: hot
                          ? accent
                          : style.borderFromAccent
                          ? accent.withValues(alpha: 0.4)
                          : ink.withValues(alpha: 0.10),
                      width: hot ? frame : 1,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(inner),
                    child: Stack(
                      children: <Widget>[
                        if (wallpaper != null)
                          Positioned.fill(
                            child: WorkspaceCardWallpaper(
                              wallpaper: wallpaper!,
                              width: rect.width,
                              height: rect.height,
                            ),
                          ),
                        if (mine.isEmpty && gone.isEmpty)
                          Center(
                            child: Text(
                              WorkspaceNames.formatIndex(
                                space,
                                barSettings.workspaceIndicatorStyle ==
                                        WorkspaceLabelStyle.dots
                                    ? WorkspaceLabelStyle.numbers
                                    : barSettings.workspaceIndicatorStyle,
                              ),
                              style: BarType.caption.copyWith(
                                fontSize: rect.height * 0.34,
                                fontWeight: FontWeight.w600,
                                color: wallpaper != null
                                    ? const Color(
                                        0xffffffff,
                                      ).withValues(alpha: 0.38)
                                    : ink.withValues(alpha: 0.12),
                              ),
                            ),
                          ),
                        for (var i = 0; i < mine.length; i++)
                          buildThumb(
                            mine[i],
                            place(mine[i]),
                            current: active,
                            live:
                                workspaceHasSurface(mine[i]) &&
                                allowLive &&
                                overviewLiveSlot(
                                  i,
                                  mine.length,
                                  barSettings.overviewLiveLimit,
                                ),
                          ),
                        for (final w in gone)
                          buildThumb(
                            w,
                            place(w),
                            current: active,
                            live: false,
                            ghost: true,
                          ),
                        ?slot,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              height: grid.labelHeight,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onSecondaryTapUp: (d) => onContextMenu(space, d.globalPosition),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        cardTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BarType.caption.copyWith(
                          fontSize: 12,
                          fontWeight: active
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: active ? ink : theme.colors.textSecondary,
                        ),
                      ),
                    ),
                    if (space == spaceCount &&
                        spaceCount > minimumWorkspaceCount)
                      Pressable(
                        scale: Pressable.small,
                        wash: true,
                        shape: style.disc(21),
                        onTap: onRemoveWorkspace,
                        child: Padding(
                          padding: const EdgeInsets.all(5),
                          child: BarGlyph(
                            BarIcons.minus,
                            size: 11,
                            color: theme.colors.textSecondary,
                            semanticLabel: context.tr('Remove'),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class WorkspaceOverviewAddCard extends StatelessWidget {
  const WorkspaceOverviewAddCard({
    required this.spaceCount,
    required this.grid,
    required this.drag,
    required this.onAddWorkspace,
    super.key,
  });

  final int spaceCount;
  final OverviewGrid grid;
  final WorkspaceDragState? drag;
  final VoidCallback onAddWorkspace;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final accent = style.accent(theme);
    final radius = style.radius(theme, 12);
    final frame = math.max(2.0, style.borderWidth);
    final rect = grid.cardRect(spaceCount);
    final hot = drag != null && drag!.target == spaceCount;
    return Positioned(
      left: rect.left,
      top: rect.top,
      width: rect.width,
      height: rect.height,
      child: KitEntranceItem(
        row: spaceCount ~/ grid.columns,
        col: spaceCount % grid.columns,
        child: Pressable(
          scale: Pressable.large,
          wash: true,
          shape: BorderRadius.circular(radius),
          onTap: onAddWorkspace,
          child: AnimatedContainer(
            duration: KitMotion.duration(context, KitMotion.fill),
            decoration: BoxDecoration(
              color: hot
                  ? accent.withValues(alpha: 0.16)
                  : ink.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(
                color: hot ? accent : ink.withValues(alpha: 0.08),
                width: hot ? frame : 1,
              ),
            ),
            child: Center(
              child: BarGlyph(
                BarIcons.plus,
                size: math.min(22, rect.height * 0.3),
                color: hot ? accent : ink.withValues(alpha: 0.45),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class WorkspaceOverviewGridView extends StatelessWidget {
  const WorkspaceOverviewGridView({
    required this.services,
    required this.gridKey,
    required this.grid,
    required this.bounds,
    required this.activeSpace,
    required this.spaceCount,
    required this.canAdd,
    required this.selected,
    required this.selectedWindowId,
    required this.keysActive,
    required this.windows,
    required this.minimised,
    required this.ghosts,
    required this.drag,
    required this.wallpaper,
    required this.barSettings,
    required this.buildThumb,
    required this.onGo,
    required this.onAddWorkspace,
    required this.onRemoveWorkspace,
    required this.onCardContextMenu,
    super.key,
  });

  final ShellServices services;
  final GlobalKey gridKey;
  final OverviewGrid grid;
  final Rect bounds;
  final int activeSpace;
  final int spaceCount;
  final bool canAdd;
  final int selected;
  final int? selectedWindowId;
  final bool keysActive;
  final List<DenialWindow> windows;
  final List<DenialWindow> minimised;
  final Map<int, DenialWindow> ghosts;
  final WorkspaceDragState? drag;
  final WorkspaceOutputWallpaper? wallpaper;
  final BarSettings barSettings;
  final WorkspaceThumbBuilder buildThumb;
  final ValueChanged<int> onGo;
  final VoidCallback onAddWorkspace;
  final VoidCallback onRemoveWorkspace;
  final void Function(int space, Offset globalPosition) onCardContextMenu;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final accent = style.accent(theme);
    final radius = style.radius(theme, 12);
    final frame = math.max(2.0, style.borderWidth);
    final activeRect = grid.cardRect(
      (activeSpace - 1).clamp(0, grid.count - 1).toInt(),
    );
    final selectedRect = grid.cardRect(selected);
    final tuning = style.panelGrow;

    return Center(
      child: SizedBox(
        key: gridKey,
        width: grid.width,
        height: grid.height,
        child: KitEntrance(
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              for (var i = 0; i < spaceCount; i++)
                WorkspaceOverviewCardTile(
                  index: i,
                  activeSpace: activeSpace,
                  spaceCount: spaceCount,
                  grid: grid,
                  gridKey: gridKey,
                  bounds: bounds,
                  windows: windows,
                  ghosts: ghosts,
                  drag: drag,
                  wallpaper: wallpaper,
                  barSettings: barSettings,
                  buildThumb: buildThumb,
                  onGo: onGo,
                  onRemoveWorkspace: onRemoveWorkspace,
                  onContextMenu: onCardContextMenu,
                ),
              if (canAdd)
                WorkspaceOverviewAddCard(
                  spaceCount: spaceCount,
                  grid: grid,
                  drag: drag,
                  onAddWorkspace: onAddWorkspace,
                ),
              // The current workspace's frame travels between cards.
              Sprung(
                target: activeRect.left,
                tuning: tuning,
                tolerance: 0.05,
                builder: (context, x, _) => Sprung(
                  target: activeRect.top,
                  tuning: tuning,
                  tolerance: 0.05,
                  builder: (context, y, _) => Positioned(
                    left: x,
                    top: y,
                    width: activeRect.width,
                    height: activeRect.height,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(radius),
                          border: Border.all(color: accent, width: frame),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (keysActive && selectedWindowId == null)
                Positioned(
                  left: selectedRect.left - 4,
                  top: selectedRect.top - 4,
                  width: selectedRect.width + 8,
                  height: selectedRect.height + 8,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(
                          radius == 0 ? 0 : radius + 4,
                        ),
                        border: Border.all(
                          color: ink.withValues(alpha: 0.6),
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
              if (minimised.isNotEmpty)
                Positioned(
                  left: grid.pad,
                  right: grid.pad,
                  bottom: grid.pad,
                  height: OverviewTuning.minimisedRow - 14,
                  child: WorkspaceMinimisedRow(
                    windows: minimised,
                    ink: ink,
                    item: (window, size) => SizedBox(
                      width: size.width,
                      height: size.height,
                      child: Stack(
                        children: <Widget>[
                          buildThumb(
                            window,
                            OvRect(0, 0, size.width, size.height),
                            current: false,
                            live:
                                workspaceHasSurface(window) &&
                                barSettings.overviewLiveLimit > 0,
                            movable: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              WorkspaceDragFloatingOverlay(
                services: services,
                gridKey: gridKey,
                drag: drag,
                bounds: bounds,
                grid: grid,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
