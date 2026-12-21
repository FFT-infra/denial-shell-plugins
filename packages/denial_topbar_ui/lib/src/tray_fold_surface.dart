import 'package:denial_design/kit_layer.dart' show closeKitPanel;
import 'package:denial_design/kit_springs.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellTrayFoldState;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_settings.dart';
import 'panels/tray_overflow_grid_popover.dart';
import 'tray_fold_drag.dart';
import 'tray_fold_ops.dart';
import 'tray_fold_popover.dart';

/// Encapsulates active item and divider drag state for `TrayFoldBar`.
class TrayFoldDragSession {
  final GlobalKey alwaysHiddenDividerKey = GlobalKey();
  final GlobalKey dividerKey = GlobalKey();
  final GlobalKey shownZoneKey = GlobalKey();
  final Map<String, GlobalKey> itemKeys = <String, GlobalKey>{};

  OverlayEntry? _dragGhostEntry;
  String? draggingKey;
  String? draggingTitle;
  bool draggingDivider = false;
  bool draggingAlwaysDivider = false;
  double dividerDragAccum = 0;
  TrayItemTier? dropTier;
  int? dropIndexInTier;
  Offset? lastPointerGlobal;

  bool get isDraggingAny =>
      draggingKey != null || draggingDivider || draggingAlwaysDivider;

  GlobalKey keyForEntry(TrayFoldEntry entry) =>
      itemKeys.putIfAbsent(entry.instanceId, GlobalKey.new);

  void pruneItemKeys({
    required List<TrayFoldEntry> hiddenEntries,
    required List<TrayFoldEntry> alwaysHiddenEntries,
    required List<TrayFoldEntry> shownEntries,
  }) {
    final activeIds = <String>{
      for (final e in hiddenEntries) e.instanceId,
      for (final e in alwaysHiddenEntries) e.instanceId,
      for (final e in shownEntries) e.instanceId,
    };
    itemKeys.removeWhere((key, _) => !activeIds.contains(key));
  }

  void showOrUpdateGhost(
    BuildContext context,
    Offset globalPos,
    String label,
  ) {
    lastPointerGlobal = globalPos;
    _dragGhostEntry = showOrUpdateTrayDragGhost(
      context: context,
      currentEntry: _dragGhostEntry,
      label: label,
      getPointerGlobal: () => lastPointerGlobal,
      getDropTier: () => dropTier,
    );
  }

  void removeGhost() {
    _dragGhostEntry?.remove();
    _dragGhostEntry = null;
  }

  void updateDropTarget({
    required Offset globalPos,
    required bool horizontal,
    required bool sectionsExpanded,
    required bool showAlwaysTier,
    required List<TrayFoldEntry> alwaysHiddenEntries,
    required List<TrayFoldEntry> hiddenEntries,
    required List<TrayFoldEntry> shownEntries,
  }) {
    final target = resolveTrayBarDropTarget(
      globalPos: globalPos,
      horizontal: horizontal,
      sectionsExpanded: sectionsExpanded,
      showAlwaysTier: showAlwaysTier,
      alwaysHiddenDividerKey: alwaysHiddenDividerKey,
      dividerKey: dividerKey,
      shownZoneKey: shownZoneKey,
      itemKeys: itemKeys,
      alwaysHiddenEntries: alwaysHiddenEntries,
      hiddenEntries: hiddenEntries,
      shownEntries: shownEntries,
    );
    dropTier = target.tier;
    dropIndexInTier = target.indexInTier;
  }

  ({bool open, bool showAlwaysHidden}) startItemDrag({
    required BuildContext context,
    required TrayFoldEntry entry,
    required Offset globalPos,
    required bool horizontal,
    required bool open,
    required bool arrangeMode,
    required bool isDragRevealing,
    required bool showAlwaysHidden,
    required bool popupOpen,
    required BarSettings settings,
    required ShellTrayFoldState trayState,
    required List<TrayFoldEntry> alwaysHiddenEntries,
    required List<TrayFoldEntry> hiddenEntries,
    required List<TrayFoldEntry> shownEntries,
  }) {
    if (popupOpen) closeKitPanel('tray');
    trayState.setDraggingActive(true);
    draggingKey = entry.key;
    draggingTitle = entry.title;
    final nextOpen = settings.trayShowAllOnDrag ? true : open;
    final nextAlways = settings.trayShowAllOnDrag
        ? settings.trayEnableAlwaysHidden
        : showAlwaysHidden;
    lastPointerGlobal = globalPos;
    updateDropTarget(
      globalPos: globalPos,
      horizontal: horizontal,
      sectionsExpanded: nextOpen || arrangeMode || isDragRevealing,
      showAlwaysTier:
          settings.trayEnableAlwaysHidden &&
          (nextAlways || arrangeMode || isDragRevealing),
      alwaysHiddenEntries: alwaysHiddenEntries,
      hiddenEntries: hiddenEntries,
      shownEntries: shownEntries,
    );
    showOrUpdateGhost(context, globalPos, entry.title);
    return (open: nextOpen, showAlwaysHidden: nextAlways);
  }

  void updateItemDrag({
    required BuildContext context,
    required Offset globalPos,
    required bool horizontal,
    required bool open,
    required bool arrangeMode,
    required bool isDragRevealing,
    required bool showAlwaysHidden,
    required BarSettings settings,
    required List<TrayFoldEntry> alwaysHiddenEntries,
    required List<TrayFoldEntry> hiddenEntries,
    required List<TrayFoldEntry> shownEntries,
  }) {
    lastPointerGlobal = globalPos;
    updateDropTarget(
      globalPos: globalPos,
      horizontal: horizontal,
      sectionsExpanded: open || arrangeMode || isDragRevealing,
      showAlwaysTier:
          settings.trayEnableAlwaysHidden &&
          (showAlwaysHidden || arrangeMode || isDragRevealing),
      alwaysHiddenEntries: alwaysHiddenEntries,
      hiddenEntries: hiddenEntries,
      shownEntries: shownEntries,
    );
    showOrUpdateGhost(context, globalPos, draggingTitle ?? '');
  }

  void finishItemDrag(
    WidgetRef ref, {
    required bool commit,
    required bool wasShowingAlways,
    required BarSettings settings,
    required ShellTrayFoldState trayState,
    required List<TrayFoldEntry> alwaysHiddenEntries,
    required List<TrayFoldEntry> hiddenEntries,
    required List<TrayFoldEntry> shownEntries,
  }) {
    final key = draggingKey;
    final tier = dropTier;
    final indexInTier = dropIndexInTier;
    removeGhost();
    trayState.setDraggingActive(false);
    draggingKey = null;
    draggingTitle = null;
    dropTier = null;
    dropIndexInTier = null;
    lastPointerGlobal = null;
    if (!commit || key == null || tier == null || indexInTier == null) return;
    commitTrayBarItemDrop(
      ref,
      settings: settings,
      key: key,
      tier: tier,
      indexInTier: indexInTier,
      wasShowingAlways: wasShowingAlways,
      alwaysHiddenEntries: alwaysHiddenEntries,
      hiddenEntries: hiddenEntries,
      shownEntries: shownEntries,
    );
  }

  void startDividerDrag({required bool alwaysHiddenBoundary}) {
    draggingDivider = !alwaysHiddenBoundary;
    draggingAlwaysDivider = alwaysHiddenBoundary;
    dividerDragAccum = 0;
  }

  void stepDividerDrag(
    WidgetRef ref, {
    required Offset delta,
    required bool horizontal,
    required List<TrayFoldEntry> alwaysHiddenEntries,
    required List<TrayFoldEntry> hiddenEntries,
    required List<TrayFoldEntry> shownEntries,
  }) {
    if (!draggingDivider && !draggingAlwaysDivider) return;
    dividerDragAccum += horizontal ? delta.dx : delta.dy;
    const stepPx = 24.0;
    if (dividerDragAccum.abs() < stepPx) return;
    final steps = (dividerDragAccum / stepPx).truncate();
    dividerDragAccum -= steps * stepPx;
    applyTrayDividerDragStep(
      ref,
      alwaysHiddenBoundary: draggingAlwaysDivider,
      steps: steps,
      alwaysHiddenEntries: alwaysHiddenEntries,
      hiddenEntries: hiddenEntries,
      shownEntries: shownEntries,
    );
  }

  void clearDividerDrag() {
    draggingDivider = false;
    draggingAlwaysDivider = false;
    dividerDragAccum = 0;
  }
}

/// Composes the outer interactive [TrayFoldBar] flex, hover drawer, and arrange
/// pulse wrapper.
Widget buildTrayFoldBarShell({
  required GlobalKey rootKey,
  required bool horizontal,
  required double crossExtent,
  required double spacing,
  required Color ink,
  required BarSettings settings,
  required TrayHostEdge hostEdge,
  required List<TrayFoldEntry> alwaysHiddenEntries,
  required List<TrayFoldEntry> hiddenEntries,
  required List<TrayFoldEntry> shownEntries,
  required TrayFoldDragSession drag,
  required KitSprings expandSprings,
  required KitSpring expandSpring,
  required KitSpring alwaysSpring,
  required Animation<double> arrangePulse,
  required bool open,
  required bool openNow,
  required bool alwaysNow,
  required bool popupMode,
  required bool popupOpen,
  required GlobalKey? popupAnchorKey,
  required bool showAlwaysHidden,
  required bool hovered,
  required bool hoverDrawer,
  required bool arrangeMode,
  required bool dragModifierDown,
  required bool isDragRevealing,
  required bool canDrag,
  required bool absorbChild,
  required bool hasFolded,
  required bool showPopupButton,
  required bool showInlineControls,
  required VoidCallback onHandleTap,
  required VoidCallback onHandleDoubleTap,
  required VoidCallback onArmAutoHide,
  required void Function(bool inside) onHoverChanged,
  required void Function(TrayFoldEntry entry, Offset globalPos) onStartDrag,
  required void Function(Offset globalPos) onUpdateDrag,
  required void Function(bool commit) onEndDrag,
  required ValueChanged<PointerSignalEvent> onScrollHandle,
  required ValueChanged<Offset> onOpenHandleMenu,
  required void Function({required bool alwaysHiddenBoundary}) onStartDividerDrag,
  required ValueChanged<Offset> onUpdateDividerDrag,
  required VoidCallback onEndDividerDrag,
}) {
  Widget buildHandle(bool isPopup) => TrayFoldHandle(
    isPopupButton: isPopup,
    dividerKey: drag.dividerKey,
    popupAnchorKey: popupAnchorKey,
    horizontal: horizontal,
    hostEdge: hostEdge,
    crossExtent: crossExtent,
    ink: ink,
    settings: settings,
    open: open,
    popupOpen: popupOpen,
    showAlwaysHidden: showAlwaysHidden,
    hovered: hovered,
    arrangeMode: arrangeMode,
    dragModifierDown: dragModifierDown,
    draggingAny: drag.draggingKey != null,
    hasAlwaysHiddenEntries: alwaysHiddenEntries.isNotEmpty,
    onTap: onHandleTap,
    onDoubleTap: onHandleDoubleTap,
    onScrollHandle: onScrollHandle,
    onOpenHandleMenu: onOpenHandleMenu,
  );

  final Widget? expandedChild = showInlineControls
      ? TrayExpandedInlineBand(
          horizontal: horizontal,
          crossExtent: crossExtent,
          spacing: spacing,
          ink: ink,
          settings: settings,
          alwaysHiddenEntries: alwaysHiddenEntries,
          hiddenEntries: hiddenEntries,
          drag: drag,
          expandSprings: expandSprings,
          alwaysSpring: alwaysSpring,
          showAlwaysTier: alwaysNow,
          hasFolded: hasFolded,
          isDragRevealing: isDragRevealing,
          arrangeMode: arrangeMode,
          popupMode: popupMode,
          canDrag: canDrag,
          absorbChild: absorbChild,
          onArmAutoHide: onArmAutoHide,
          onStartDrag: onStartDrag,
          onUpdateDrag: onUpdateDrag,
          onEndDrag: onEndDrag,
          onScrollHandle: onScrollHandle,
          onOpenHandleMenu: onOpenHandleMenu,
          onStartDividerDrag: onStartDividerDrag,
          onUpdateDividerDrag: onUpdateDividerDrag,
          onEndDividerDrag: onEndDividerDrag,
        )
      : null;

  Widget row = Flex(
    direction: horizontal ? Axis.horizontal : Axis.vertical,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      if (showPopupButton) buildHandle(true),
      if (showInlineControls) ...<Widget>[
        AnimatedBuilder(
          animation: expandSprings,
          child: expandedChild ?? const SizedBox.shrink(),
          builder: (context, child) => TraySlideReveal(
            t: expandSpring.value.clamp(0.0, 1.0),
            opening: expandSpring.target >= 0.5,
            active: openNow,
            moving: expandSprings.moving,
            horizontal: horizontal,
            child: child!,
          ),
        ),
        buildHandle(false),
      ],
      TrayFoldShownZone(
        shownZoneKey: drag.shownZoneKey,
        shownEntries: shownEntries,
        horizontal: horizontal,
        spacing: spacing,
        settings: settings,
        popupMode: popupMode,
        canDrag: canDrag,
        absorbChild: absorbChild,
        drag: drag,
        onArmAutoHide: onArmAutoHide,
        onStartDrag: onStartDrag,
        onUpdateDrag: onUpdateDrag,
        onEndDrag: onEndDrag,
      ),
    ],
  );

  if (hoverDrawer && showInlineControls) {
    row = TrayHoverDrawerShell(
      expandSprings: expandSprings,
      expandSpring: expandSpring,
      horizontal: horizontal,
      hovered: hovered,
      ink: ink,
      child: row,
    );
  }
  if (arrangeMode) {
    row = TrayArrangePulseShell(arrangePulse: arrangePulse, child: row);
  }
  return KeyedSubtree(
    key: rootKey,
    child: MouseRegion(
      onEnter: (_) => onHoverChanged(true),
      onExit: (_) => onHoverChanged(false),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => onArmAutoHide(),
        onPointerMove: (event) {
          if (drag.draggingKey != null &&
              drag.lastPointerGlobal != event.position) {
            onUpdateDrag(event.position);
          }
        },
        child: row,
      ),
    ),
  );
}

/// Opens the right-click context menu for a `TrayFoldBar` handle or divider.
void openTrayBarHandleMenu({
  required WidgetRef ref,
  required BarSettings settings,
  required Offset globalPosition,
  required bool popupMode,
  required bool popupOpen,
  required bool open,
  required bool showAlwaysHidden,
  required bool popupAlwaysHidden,
  required bool horizontal,
  required List<TrayFoldEntry> hiddenEntries,
  required List<TrayFoldEntry> alwaysHiddenEntries,
  required VoidCallback? onPopupTap,
  required VoidCallback onToggleInline,
  required VoidCallback onToggleInlineAlwaysHidden,
  required VoidCallback onEnablePopupAlwaysHidden,
  required VoidCallback onTogglePopupAlwaysHidden,
  VoidCallback? onOpenSettings,
}) {
  final alwaysRevealed = popupMode ? popupAlwaysHidden : showAlwaysHidden;
  showTrayHandleMenu(
    ref: ref,
    settings: settings,
    globalPosition: globalPosition,
    hasHidden: hiddenEntries.isNotEmpty,
    hasAlwaysHidden: alwaysHiddenEntries.isNotEmpty,
    expanded: popupMode ? popupOpen : open,
    alwaysHiddenRevealed: alwaysRevealed,
    onToggleExpand: () {
      if (popupMode) {
        onPopupTap?.call();
      } else {
        onToggleInline();
      }
    },
    onToggleAlwaysHidden: () {
      if (popupMode) {
        if (!popupOpen) {
          onEnablePopupAlwaysHidden();
          onPopupTap?.call();
        } else {
          onTogglePopupAlwaysHidden();
        }
      } else {
        onToggleInlineAlwaysHidden();
      }
    },
    vertical: !horizontal,
    onOpenSettings: onOpenSettings,
  );
}

/// Assembles the inline expanded band and optional chevron divider inside
/// `RepaintBoundary` for `TrayFoldBar`.
class TrayExpandedInlineBand extends StatelessWidget {
  const TrayExpandedInlineBand({
    required this.horizontal,
    required this.crossExtent,
    required this.spacing,
    required this.ink,
    required this.settings,
    required this.alwaysHiddenEntries,
    required this.hiddenEntries,
    required this.drag,
    required this.expandSprings,
    required this.alwaysSpring,
    required this.showAlwaysTier,
    required this.hasFolded,
    required this.isDragRevealing,
    required this.arrangeMode,
    required this.popupMode,
    required this.canDrag,
    required this.absorbChild,
    required this.onArmAutoHide,
    required this.onStartDrag,
    required this.onUpdateDrag,
    required this.onEndDrag,
    required this.onScrollHandle,
    required this.onOpenHandleMenu,
    required this.onStartDividerDrag,
    required this.onUpdateDividerDrag,
    required this.onEndDividerDrag,
    super.key,
  });

  final bool horizontal;
  final double crossExtent;
  final double spacing;
  final Color ink;
  final BarSettings settings;
  final List<TrayFoldEntry> alwaysHiddenEntries;
  final List<TrayFoldEntry> hiddenEntries;
  final TrayFoldDragSession drag;
  final KitSprings expandSprings;
  final KitSpring alwaysSpring;
  final bool showAlwaysTier;
  final bool hasFolded;
  final bool isDragRevealing;
  final bool arrangeMode;
  final bool popupMode;
  final bool canDrag;
  final bool absorbChild;
  final VoidCallback onArmAutoHide;
  final void Function(TrayFoldEntry entry, Offset globalPos) onStartDrag;
  final void Function(Offset globalPos) onUpdateDrag;
  final void Function(bool commit) onEndDrag;
  final ValueChanged<PointerSignalEvent> onScrollHandle;
  final ValueChanged<Offset> onOpenHandleMenu;
  final void Function({required bool alwaysHiddenBoundary}) onStartDividerDrag;
  final ValueChanged<Offset> onUpdateDividerDrag;
  final VoidCallback onEndDividerDrag;

  @override
  Widget build(BuildContext context) {
    final showChevronDivider =
        (settings.trayShowDivider || isDragRevealing || arrangeMode) &&
        settings.trayDividerStyle == BarTrayDividerStyle.chevron;
    final band = TrayExpandedSectionsBand(
      horizontal: horizontal,
      crossExtent: crossExtent,
      spacing: spacing,
      ink: ink,
      settings: settings,
      alwaysHiddenEntries: alwaysHiddenEntries,
      hiddenEntries: hiddenEntries,
      alwaysHiddenDividerKey: drag.alwaysHiddenDividerKey,
      expandSprings: expandSprings,
      alwaysSpring: alwaysSpring,
      showAlwaysTier: showAlwaysTier,
      isDragRevealing: isDragRevealing,
      arrangeMode: arrangeMode,
      popupMode: popupMode,
      canDrag: canDrag,
      absorbChild: absorbChild,
      draggingKey: drag.draggingKey,
      draggingAlwaysDivider: drag.draggingAlwaysDivider,
      dropTier: drag.dropTier,
      dropIndexInTier: drag.dropIndexInTier,
      keyForEntry: drag.keyForEntry,
      onArmAutoHide: onArmAutoHide,
      onStartDrag: onStartDrag,
      onUpdateDrag: onUpdateDrag,
      onEndDrag: onEndDrag,
      onScrollHandle: onScrollHandle,
      onOpenHandleMenu: onOpenHandleMenu,
      onStartAlwaysDividerDrag: () =>
          onStartDividerDrag(alwaysHiddenBoundary: true),
      onUpdateDividerDrag: onUpdateDividerDrag,
      onEndDividerDrag: onEndDividerDrag,
    );
    return RepaintBoundary(
      child: showChevronDivider
          ? Flex(
              direction: horizontal ? Axis.horizontal : Axis.vertical,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                band,
                TraySectionDivider(
                  dividerKey: null,
                  alwaysHiddenBoundary: false,
                  visible: hasFolded || arrangeMode || isDragRevealing,
                  horizontal: horizontal,
                  crossExtent: crossExtent,
                  ink: ink,
                  dividerStyle: settings.trayDividerStyle,
                  activeDrag: drag.draggingDivider,
                  targeted:
                      drag.draggingKey != null &&
                      drag.dropTier == TrayItemTier.hidden,
                  onScrollHandle: onScrollHandle,
                  onOpenHandleMenu: onOpenHandleMenu,
                  onPanStart: () =>
                      onStartDividerDrag(alwaysHiddenBoundary: false),
                  onPanUpdate: onUpdateDividerDrag,
                  onPanEnd: onEndDividerDrag,
                ),
              ],
            )
          : band,
    );
  }
}

/// Renders the always-shown tray zone and accepts overflow promotion drops.
class TrayFoldShownZone extends ConsumerWidget {
  const TrayFoldShownZone({
    required this.shownZoneKey,
    required this.shownEntries,
    required this.horizontal,
    required this.spacing,
    required this.settings,
    required this.popupMode,
    required this.canDrag,
    required this.absorbChild,
    required this.drag,
    required this.onArmAutoHide,
    required this.onStartDrag,
    required this.onUpdateDrag,
    required this.onEndDrag,
    super.key,
  });

  final GlobalKey shownZoneKey;
  final List<TrayFoldEntry> shownEntries;
  final bool horizontal;
  final double spacing;
  final BarSettings settings;
  final bool popupMode;
  final bool canDrag;
  final bool absorbChild;
  final TrayFoldDragSession drag;
  final VoidCallback onArmAutoHide;
  final void Function(TrayFoldEntry entry, Offset globalPos) onStartDrag;
  final void Function(Offset globalPos) onUpdateDrag;
  final void Function(bool commit) onEndDrag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = KitStyle.of(context);
    final accent = style.accent(context.shellTheme);
    return KeyedSubtree(
      key: shownZoneKey,
      child: DragTarget<TrayOverflowDragItem>(
        onWillAcceptWithDetails: (details) =>
            popupMode && details.data.fromOverflow,
        onAcceptWithDetails: (details) =>
            persistPromoteTrayItemToBar(ref, details.data.key),
        builder: (context, candidates, _) {
          final promoting = candidates.isNotEmpty;
          final content = shownEntries.isNotEmpty
              ? TrayRealTierItems(
                  entries: shownEntries,
                  tier: TrayItemTier.shown,
                  horizontal: horizontal,
                  spacing: spacing,
                  settings: settings,
                  popupMode: popupMode,
                  canDrag: canDrag,
                  absorbChild: absorbChild,
                  draggingKey: drag.draggingKey,
                  dropTier: drag.dropTier,
                  dropIndexInTier: drag.dropIndexInTier,
                  keyForEntry: drag.keyForEntry,
                  onArmAutoHide: onArmAutoHide,
                  onStartDrag: onStartDrag,
                  onUpdateDrag: onUpdateDrag,
                  onEndDrag: onEndDrag,
                )
              : TrayDropEndCaret(
                  visible:
                      drag.draggingKey != null &&
                      drag.dropTier == TrayItemTier.shown &&
                      drag.dropIndexInTier == 0,
                  horizontal: horizontal,
                );
          if (!promoting) return content;
          return DecoratedBox(
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(style.corner(6)),
              border: Border.all(
                color: accent.withValues(alpha: 0.72),
                width: 1,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: content,
            ),
          );
        },
      ),
    );
  }
}


