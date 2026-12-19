part of 'desktop_icons_layer.dart';

typedef _DragFormationMember = ({DesktopFileItem item, Offset relativeOffset});

typedef _DropSettleData = ({
  int seq,
  Offset fromTopLeft,
  Offset toTopLeft,
  List<DesktopFileItem> pile,
  int count,
  bool absorbIntoTarget,
  Set<String> settlingIds,
});

class _DesktopPositionedShellTile extends StatelessWidget {
  const _DesktopPositionedShellTile({
    required this.entryId,
    required this.rect,
    required this.active,
    required this.captureKeyboard,
    required this.animatePosition,
    required this.child,
    this.expandForRename = false,
    this.expandForSelected = false,
    super.key,
  });

  final String entryId;
  final DesktopGridRect rect;
  final bool active;
  final bool captureKeyboard;
  final bool animatePosition;
  final bool expandForRename;
  final bool expandForSelected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final padX = expandForRename ? 24.0 : 0.0;
    final padBottom = expandForRename
        ? 34.0
        : (expandForSelected ? 34.0 : 0.0);
    final left = rect.left.roundToDouble() - padX;
    final top = rect.top.roundToDouble();
    final content = Padding(
      padding: expandForRename
          ? EdgeInsets.fromLTRB(padX, 0, padX, padBottom)
          : EdgeInsets.zero,
      child: child,
    );
    final region = ShellInputRegion(
      debugLabel: 'denial_shell.desktop.icon.$entryId',
      active: active,
      keyboardPolicy: captureKeyboard
          ? ShellKeyboardPolicy.capture
          : ShellKeyboardPolicy.none,
      child: content,
    );
    // Always keep the same widget tree structure (`AnimatedPositioned` ->
    // `Align` -> `ShellInputRegion`) so toggling selection or drag state never
    // disposes the tile's `GestureDetector` mid-gesture. Using top-aligned loose
    // height also ensures `ShellInputRegion` tightly wraps the painted tile
    // height when a long selected macSplit label expands, instead of casting an
    // invisible click-stealing apron over the icon below.
    return AnimatedPositioned(
      duration: (animatePosition && !expandForRename && !expandForSelected)
          ? const Duration(milliseconds: 230)
          : Duration.zero,
      curve: (animatePosition && !expandForRename && !expandForSelected)
          ? Curves.easeOutCubic
          : Curves.linear,
      left: left,
      top: top,
      width: rect.width + padX * 2,
      height: rect.height + padBottom,
      child: Align(alignment: Alignment.topCenter, child: region),
    );
  }
}

class _DesktopItemGestureWrapper extends StatelessWidget {
  const _DesktopItemGestureWrapper({
    required this.item,
    required this.rect,
    required this.isRenaming,
    required this.isDraggedOut,
    required this.isSettling,
    required this.isCut,
    required this.isLaunching,
    required this.selected,
    required this.hasDesktopFocus,
    required this.isDropTarget,
    required this.style,
    required this.sizePreset,
    required this.dimensions,
    required this.onRenameSubmitted,
    required this.onRenameCancelled,
    required this.onTapDown,
    required this.onTapUp,
    required this.onSecondaryTapUp,
    required this.onPanStart,
    required this.onPanUpdate,
    required this.onPanEnd,
    required this.onPanCancel,
    this.renameController,
    this.renameFocusNode,
  });

  final DesktopFileItem item;
  final DesktopGridRect rect;
  final bool isRenaming;
  final bool isDraggedOut;
  final bool isSettling;
  final bool isCut;
  final bool isLaunching;
  final bool selected;
  final bool hasDesktopFocus;
  final bool isDropTarget;
  final DesktopIconsVisualStyle style;
  final DesktopIconsSizePreset sizePreset;
  final DesktopIconDimensions dimensions;
  final TextEditingController? renameController;
  final FocusNode? renameFocusNode;
  final ValueChanged<String> onRenameSubmitted;
  final VoidCallback onRenameCancelled;
  final VoidCallback onTapDown;
  final ValueChanged<bool> onTapUp;
  final ValueChanged<Offset> onSecondaryTapUp;
  final ValueChanged<Offset> onPanStart;
  final ValueChanged<Offset> onPanUpdate;
  final VoidCallback onPanEnd;
  final VoidCallback onPanCancel;

  @override
  Widget build(BuildContext context) {
    final tile = DesktopIconTile(
      item: item,
      style: style,
      sizePreset: sizePreset,
      dimensions: dimensions,
      selected: selected,
      hasDesktopFocus: hasDesktopFocus,
      isDropTarget: isDropTarget,
      isTrashDropTarget:
          isDropTarget && item.kind == DesktopItemKind.virtualTrash,
      isLaunching: isLaunching,
      isRenaming: isRenaming,
      renameController: renameController,
      renameFocusNode: renameFocusNode,
      onRenameSubmitted: onRenameSubmitted,
      onRenameCancelled: onRenameCancelled,
    );
    Widget visual = tile;
    if (isSettling) {
      visual = Opacity(opacity: 0.0, child: tile);
    } else if (isDraggedOut) {
      // Authentic macOS Finder keeps the source slot crisp while dragging the
      // translucent ghost, rather than turning the original slot into a faint
      // 28% washout.
      visual = Opacity(
        opacity: style == DesktopIconsVisualStyle.macSplit ? 0.92 : 0.45,
        child: tile,
      );
    } else if (isCut) {
      visual = Opacity(opacity: 0.48, child: tile);
    }
    final isRightLabel = dimensions.labelPosition == DesktopLabelPosition.right;
    final labelStart = dimensions.iconSize + (isRightLabel ? 8.0 : 10.0);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: isRenaming ? null : (_) => onTapDown(),
      onTapUp: isRenaming
          ? null
          : (d) => onTapUp(
              isRightLabel
                  ? d.localPosition.dx >= labelStart
                  : d.localPosition.dy >= labelStart,
            ),
      onSecondaryTapUp: (d) => onSecondaryTapUp(
        Offset(rect.left + d.localPosition.dx, rect.top + d.localPosition.dy),
      ),
      onPanStart: isRenaming
          ? null
          : (d) => onPanStart(
              Offset(
                rect.left + d.localPosition.dx,
                rect.top + d.localPosition.dy,
              ),
            ),
      onPanUpdate: isRenaming
          ? null
          : (d) => onPanUpdate(
              Offset(
                rect.left + d.localPosition.dx,
                rect.top + d.localPosition.dy,
              ),
            ),
      onPanEnd: isRenaming ? null : (_) => onPanEnd(),
      onPanCancel: isRenaming ? null : onPanCancel,
      child: visual,
    );
  }
}

class _DesktopDragSnapOverlay extends StatelessWidget {
  const _DesktopDragSnapOverlay({
    required this.listenable,
    required this.copyListenable,
    required this.style,
    required this.accent,
  });

  final ValueNotifier<DesktopGridRect?> listenable;
  final ValueNotifier<bool> copyListenable;
  final DesktopIconsVisualStyle style;
  final Color accent;

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: IgnorePointer(
      child: AnimatedBuilder(
        animation: Listenable.merge(<Listenable>[listenable, copyListenable]),
        builder: (context, _) {
          final cell = listenable.value;
          if (cell == null) return const SizedBox.shrink();
          final showCopy = copyListenable.value;
          final isMac = style == DesktopIconsVisualStyle.macSplit;
          // macOS Finder uses an ultra-subtle landing hint rather than a harsh
          // blue wireframe box; Win11/Material/Omarchy match their skin borders.
          return Stack(
            children: <Widget>[
              AnimatedPositioned(
                duration: const Duration(milliseconds: 95),
                curve: Curves.easeOutCubic,
                left: cell.left.roundToDouble(),
                top: cell.top.roundToDouble(),
                width: cell.width,
                height: cell.height,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          color: isMac
                              ? const Color(0x14FFFFFF)
                              : accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(
                            style == DesktopIconsVisualStyle.omarchyMono
                                ? 0
                                : (isMac ? 9 : 6),
                          ),
                          border: Border.all(
                            color: isMac
                                ? const Color(0x2EFFFFFF)
                                : accent.withValues(alpha: 0.62),
                            width: isMac ? 0.9 : 1.2,
                          ),
                        ),
                      ),
                    ),
                    if (showCopy)
                      Positioned(
                        right: -4,
                        top: -4,
                        child: Container(
                          width: 18,
                          height: 18,
                          decoration: const BoxDecoration(
                            color: Color(0xFF30D158),
                            shape: BoxShape.circle,
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: Color(0x44000000),
                                blurRadius: 4,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            KitIcons.plus,
                            size: 11,
                            color: const Color(0xFFFFFFFF),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _DesktopMarqueeOverlay extends StatelessWidget {
  const _DesktopMarqueeOverlay({
    required this.listenable,
    required this.style,
    required this.accent,
  });

  final ValueNotifier<Rect?> listenable;
  final DesktopIconsVisualStyle style;
  final Color accent;

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: IgnorePointer(
      child: ValueListenableBuilder<Rect?>(
        valueListenable: listenable,
        builder: (context, r, _) {
          if (r == null || r.width <= 2 || r.height <= 2) {
            return const SizedBox.shrink();
          }
          return Stack(
            children: <Widget>[
              Positioned.fromRect(
                rect: r,
                child: Container(
                  decoration: BoxDecoration(
                    color: style == DesktopIconsVisualStyle.macSplit
                        ? const Color(0x29FFFFFF)
                        : accent.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(
                      style == DesktopIconsVisualStyle.omarchyMono ? 0 : 2.5,
                    ),
                    border: Border.all(
                      color: style == DesktopIconsVisualStyle.macSplit
                          ? const Color(0xADFFFFFF)
                          : accent.withValues(alpha: 0.85),
                      width: 1.0,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _DesktopDropSettleOverlay extends StatelessWidget {
  const _DesktopDropSettleOverlay({
    required this.settleListenable,
    required this.style,
    required this.sizePreset,
    required this.dimensions,
    required this.accent,
  });

  final ValueNotifier<_DropSettleData?> settleListenable;
  final DesktopIconsVisualStyle style;
  final DesktopIconsSizePreset sizePreset;
  final DesktopIconDimensions dimensions;
  final Color accent;

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: IgnorePointer(
      child: ValueListenableBuilder<_DropSettleData?>(
        valueListenable: settleListenable,
        builder: (context, settle, _) {
          if (settle == null || settle.pile.isEmpty) {
            return const SizedBox.shrink();
          }
          return TweenAnimationBuilder<double>(
            key: ValueKey<int>(settle.seq),
            tween: Tween<double>(begin: 0.0, end: 1.0),
            duration: Duration(
              milliseconds: settle.absorbIntoTarget ? 170 : 185,
            ),
            curve: Curves.easeOutCubic,
            builder: (context, t, child) {
              final pos = Offset.lerp(
                settle.fromTopLeft,
                settle.toTopLeft,
                t,
              )!;
              final scale = settle.absorbIntoTarget
                  ? ui.lerpDouble(0.88, 0.25, t)!
                  : 1.0;
              final opacity = settle.absorbIntoTarget
                  ? ui.lerpDouble(0.78, 0.0, t)!
                  : ui.lerpDouble(0.78, 1.0, t)!;
              return Stack(
                children: <Widget>[
                  Positioned(
                    left: pos.dx,
                    top: pos.dy,
                    width: dimensions.cellWidth,
                    height: dimensions.cellHeight,
                    child: Opacity(
                      opacity: opacity.clamp(0.0, 1.0),
                      child: Transform.scale(scale: scale, child: child),
                    ),
                  ),
                ],
              );
            },
            child: _DesktopDragPileArtwork(
              pile: settle.pile,
              count: settle.count,
              style: style,
              sizePreset: sizePreset,
              dimensions: dimensions,
              accent: accent,
            ),
          );
        },
      ),
    ),
  );
}

/// Authentic macOS Finder multi-item fanned drag pile with red count badge.
class _DesktopDragPileArtwork extends StatelessWidget {
  const _DesktopDragPileArtwork({
    required this.pile,
    required this.count,
    required this.style,
    required this.sizePreset,
    this.dimensions,
    required this.accent,
  });

  final List<DesktopFileItem> pile;
  final int count;
  final DesktopIconsVisualStyle style;
  final DesktopIconsSizePreset sizePreset;
  final DesktopIconDimensions? dimensions;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final isMac = style == DesktopIconsVisualStyle.macSplit;
    Widget ghostTile(DesktopFileItem it) => DesktopIconTile(
      item: it,
      style: style,
      sizePreset: sizePreset,
      dimensions: dimensions,
      selected: false,
      hasDesktopFocus: true,
      isDropTarget: false,
      isRenaming: false,
      isGhost: true,
    );
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        if (pile.length >= 3)
          Transform.translate(
            offset: const Offset(-6, 3),
            child: Transform.rotate(
              angle: -0.11,
              child: Opacity(opacity: 0.72, child: ghostTile(pile[2])),
            ),
          ),
        if (pile.length >= 2)
          Transform.translate(
            offset: const Offset(6, 2),
            child: Transform.rotate(
              angle: 0.085,
              child: Opacity(opacity: 0.85, child: ghostTile(pile[1])),
            ),
          ),
        ghostTile(pile.first),
        if (count > 1)
          Positioned(
            right: 4,
            top: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2),
              decoration: BoxDecoration(
                color: isMac ? const Color(0xFFFF3B30) : accent,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: const Color(0xEBFFFFFF),
                  width: 1.4,
                ),
                boxShadow: const <BoxShadow>[
                  BoxShadow(
                    color: Color(0x55000000),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Text(
                '$count',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
