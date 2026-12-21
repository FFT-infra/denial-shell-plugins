import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_preferences.dart';
import 'bar_settings.dart';
import 'l10n.dart';
import 'panels/tray_overflow_grid_popover.dart';
import 'tray_fold_ops.dart';

/// Builds or refreshes the floating drag-ghost capsule overlay entry.
OverlayEntry? showOrUpdateTrayDragGhost({
  required BuildContext context,
  required OverlayEntry? currentEntry,
  required String label,
  required Offset? Function() getPointerGlobal,
  required TrayItemTier? Function() getDropTier,
}) {
  if (currentEntry != null) {
    currentEntry.markNeedsBuild();
    return currentEntry;
  }
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return null;
  final entry = OverlayEntry(
    builder: (ctx) {
      final at = getPointerGlobal();
      if (at == null) return const SizedBox.shrink();
      final style = KitStyle.of(ctx);
      final theme = ctx.shellTheme;
      final accent = style.accent(theme);
      final dark = theme.brightness == Brightness.dark;
      final tierLabel = switch (getDropTier()) {
        TrayItemTier.alwaysHidden => ctx.tr('Always Hidden'),
        TrayItemTier.hidden => ctx.tr('Hidden'),
        TrayItemTier.shown => ctx.tr('Shown'),
        _ => '',
      };
      return Positioned(
        left: (at.dx - 48).clamp(4.0, double.infinity),
        top: at.dy + 14,
        child: IgnorePointer(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: dark
                  ? const Color(0xe624262c)
                  : const Color(0xf0f4f6fa),
              borderRadius: BorderRadius.circular(style.corner(8)),
              border: Border.all(
                color: accent.withValues(alpha: 0.72),
                width: 1,
              ),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  label,
                  maxLines: 1,
                  style: BarType.caption.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: theme.colors.textPrimary,
                    decoration: TextDecoration.none,
                  ),
                ),
                if (tierLabel.isNotEmpty) ...<Widget>[
                  const SizedBox(width: 6),
                  Text(
                    tierLabel,
                    maxLines: 1,
                    style: BarType.caption.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: accent,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
  overlay.insert(entry);
  return entry;
}

/// Resolves the target `(tier, indexInTier)` for a live bar drag at [globalPos].
({TrayItemTier tier, int indexInTier}) resolveTrayBarDropTarget({
  required Offset globalPos,
  required bool horizontal,
  required bool sectionsExpanded,
  required bool showAlwaysTier,
  required GlobalKey alwaysHiddenDividerKey,
  required GlobalKey dividerKey,
  required GlobalKey shownZoneKey,
  required Map<String, GlobalKey> itemKeys,
  required List<TrayFoldEntry> alwaysHiddenEntries,
  required List<TrayFoldEntry> hiddenEntries,
  required List<TrayFoldEntry> shownEntries,
}) {
  final ahDivBox =
      alwaysHiddenDividerKey.currentContext?.findRenderObject() as RenderBox?;
  final divBox = dividerKey.currentContext?.findRenderObject() as RenderBox?;
  final pointerCoord = horizontal ? globalPos.dx : globalPos.dy;

  TrayItemTier targetTier;
  if (!sectionsExpanded) {
    targetTier = TrayItemTier.shown;
  } else if (showAlwaysTier &&
      ahDivBox != null &&
      ahDivBox.hasSize &&
      pointerCoord <
          (horizontal
              ? ahDivBox.localToGlobal(ahDivBox.size.center(Offset.zero)).dx
              : ahDivBox.localToGlobal(ahDivBox.size.center(Offset.zero)).dy)) {
    targetTier = TrayItemTier.alwaysHidden;
  } else if (divBox != null && divBox.hasSize) {
    final divCenter = divBox.localToGlobal(divBox.size.center(Offset.zero));
    final beforeMain = pointerCoord < (horizontal ? divCenter.dx : divCenter.dy);
    targetTier = beforeMain ? TrayItemTier.hidden : TrayItemTier.shown;
  } else {
    final shownBox =
        shownZoneKey.currentContext?.findRenderObject() as RenderBox?;
    if (shownBox != null &&
        shownBox.hasSize &&
        (shownBox.localToGlobal(Offset.zero) & shownBox.size).contains(
          globalPos,
        )) {
      targetTier = TrayItemTier.shown;
    } else {
      targetTier = TrayItemTier.hidden;
    }
  }

  final bucket = switch (targetTier) {
    TrayItemTier.alwaysHidden => alwaysHiddenEntries,
    TrayItemTier.hidden => hiddenEntries,
    _ => shownEntries,
  };
  var index = bucket.length;
  for (var i = 0; i < bucket.length; i++) {
    final box =
        itemKeys[bucket[i].instanceId]?.currentContext?.findRenderObject()
            as RenderBox?;
    if (box == null || !box.hasSize) continue;
    final center = box.localToGlobal(box.size.center(Offset.zero));
    final centerCoord = horizontal ? center.dx : center.dy;
    if (pointerCoord < centerCoord) {
      index = i;
      break;
    }
  }
  return (tier: targetTier, indexInTier: index);
}

/// Persists a committed drag drop inside `TrayFoldBar`.
void commitTrayBarItemDrop(
  WidgetRef ref, {
  required BarSettings settings,
  required String key,
  required TrayItemTier tier,
  required int indexInTier,
  required bool wasShowingAlways,
  required List<TrayFoldEntry> alwaysHiddenEntries,
  required List<TrayFoldEntry> hiddenEntries,
  required List<TrayFoldEntry> shownEntries,
}) {
  final alwaysKeys = wasShowingAlways
      ? <String>[for (final e in alwaysHiddenEntries) e.key]
      : const <String>[];
  final hiddenKeys = <String>[for (final e in hiddenEntries) e.key];
  final shownKeys = <String>[for (final e in shownEntries) e.key];
  final combinedKeys = <String>[...alwaysKeys, ...hiddenKeys, ...shownKeys];
  final targetGlobalIndex = switch (tier) {
    TrayItemTier.alwaysHidden => indexInTier,
    TrayItemTier.hidden => alwaysKeys.length + indexInTier,
    _ => alwaysKeys.length + hiddenKeys.length + indexInTier,
  };
  final effectiveTier =
      isTrayNonCollapsibleKey(key) &&
          (tier == TrayItemTier.hidden || tier == TrayItemTier.alwaysHidden)
      ? TrayItemTier.shown
      : (!settings.trayEnableAlwaysHidden && tier == TrayItemTier.alwaysHidden
            ? TrayItemTier.hidden
            : tier);
  updateTrayOrder(
    ref,
    key: key,
    targetIndex: targetGlobalIndex,
    targetTier: effectiveTier,
    currentKeys: combinedKeys,
  );
}

/// Applies one [steps]-slot divider drag across the Always Hidden or Hidden/Shown boundary.
void applyTrayDividerDragStep(
  WidgetRef ref, {
  required bool alwaysHiddenBoundary,
  required int steps,
  required List<TrayFoldEntry> alwaysHiddenEntries,
  required List<TrayFoldEntry> hiddenEntries,
  required List<TrayFoldEntry> shownEntries,
}) {
  if (alwaysHiddenBoundary) {
    ref.read(barSettingsProvider.notifier).save(
          (cur) => cur.withTrayRulesUpdate(
            shiftTrayAlwaysHiddenDivider(
              delta: steps,
              alwaysHiddenKeys: <String>[
                for (final e in alwaysHiddenEntries) e.key,
              ],
              hiddenKeys: <String>[for (final e in hiddenEntries) e.key],
              order: cur.trayOrder,
              shown: cur.trayShown,
              hidden: cur.trayHidden.toSet(),
              alwaysHidden: cur.trayAlwaysHidden,
              never: cur.trayNever.toSet(),
            ),
          ),
        );
  } else {
    shiftTrayBarDivider(
      ref,
      delta: steps,
      shownKeys: <String>[for (final e in shownEntries) e.key],
      hiddenKeys: <String>[for (final e in hiddenEntries) e.key],
    );
  }
}

/// Wraps one `TrayFoldEntry` with modifier-gated drag, overflow drag,
/// Shift+Right-click tier menu, and insertion caret rendering.
class TrayFoldItemTile extends ConsumerWidget {
  const TrayFoldItemTile({
    required this.itemKey,
    required this.entry,
    required this.index,
    required this.zoneTier,
    required this.settings,
    required this.horizontal,
    required this.spacing,
    required this.popupMode,
    required this.canDrag,
    required this.absorbChild,
    required this.isDragging,
    required this.draggingAny,
    required this.showCaretBefore,
    required this.onArmAutoHide,
    required this.onStartDrag,
    required this.onUpdateDrag,
    required this.onEndDrag,
    super.key,
  });

  final GlobalKey itemKey;
  final TrayFoldEntry entry;
  final int index;
  final TrayItemTier zoneTier;
  final BarSettings settings;
  final bool horizontal;
  final double spacing;
  final bool popupMode;
  final bool canDrag;
  final bool absorbChild;
  final bool isDragging;
  final bool draggingAny;
  final bool showCaretBefore;
  final VoidCallback onArmAutoHide;
  final void Function(TrayFoldEntry entry, Offset globalPos) onStartDrag;
  final void Function(Offset globalPos) onUpdateDrag;
  final void Function(bool commit) onEndDrag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget child = KeyedSubtree(
      key: itemKey,
      child: AnimatedOpacity(
        duration: KitMotion.duration(context, KitMotion.fill),
        opacity: isDragging ? 0.28 : 1.0,
        child: AbsorbPointer(
          absorbing: absorbChild,
          child: entry.builder(context),
        ),
      ),
    );

    child = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        onArmAutoHide();
        if (event.kind != PointerDeviceKind.mouse ||
            (event.buttons & kSecondaryMouseButton) == 0) {
          return;
        }
        final shiftHeld = HardwareKeyboard.instance.isShiftPressed;
        // Built-in status items own their native macOS right-click menu
        // ("Remove" or Always/When Active/Never); keep Shift+Right-click for
        // folding tier management on both tray and collapsible status icons.
        if (shiftHeld) {
          showTrayItemTierMenu(
            context: context,
            ref: ref,
            key: entry.key,
            title: entry.title,
            settings: settings,
            globalPosition: event.position,
            vertical: !horizontal,
          );
        }
      },
      child: child,
    );

    if (canDrag) {
      child = MouseRegion(
        cursor: draggingAny
            ? SystemMouseCursors.grabbing
            : SystemMouseCursors.grab,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          supportedDevices: const <PointerDeviceKind>{PointerDeviceKind.mouse},
          onPanStart: (d) => onStartDrag(entry, d.globalPosition),
          onPanUpdate: (d) => onUpdateDrag(d.globalPosition),
          onPanEnd: (_) => onEndDrag(true),
          onPanCancel: () => onEndDrag(false),
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            supportedDevices: const <PointerDeviceKind>{
              PointerDeviceKind.touch,
              PointerDeviceKind.stylus,
            },
            onLongPressStart: (d) => onStartDrag(entry, d.globalPosition),
            onLongPressMoveUpdate: (d) => onUpdateDrag(d.globalPosition),
            onLongPressEnd: (_) => onEndDrag(true),
            onLongPressCancel: () => onEndDrag(false),
            child: child,
          ),
        ),
      );
    } else if (popupMode &&
        zoneTier == TrayItemTier.shown &&
        !isTrayNonCollapsibleKey(entry.key)) {
      final dragPayload = TrayOverflowDragItem(
        key: entry.key,
        title: entry.title,
        fromOverflow: false,
        sniId: entry.sniId,
      );
      child = Draggable<TrayOverflowDragItem>(
        data: dragPayload,
        maxSimultaneousDrags: 1,
        onDragStarted: () => activeTrayOverflowDrag.value = dragPayload,
        onDragEnd: (_) {
          if (activeTrayOverflowDrag.value?.key == dragPayload.key) {
            activeTrayOverflowDrag.value = null;
          }
        },
        feedback: IgnorePointer(
          child: Opacity(opacity: 0.9, child: entry.builder(context)),
        ),
        childWhenDragging: Opacity(opacity: 0.3, child: child),
        child: child,
      );
    }

    if (!showCaretBefore) return child;
    final accent = KitStyle.of(context).accent(context.shellTheme);
    final caret = Container(
      width: horizontal ? 2.5 : 14,
      height: horizontal ? 14 : 2.5,
      decoration: BoxDecoration(
        color: accent,
        borderRadius: BorderRadius.circular(2),
      ),
    );
    return Flex(
      direction: horizontal ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        caret,
        SizedBox.square(dimension: math.max(1, spacing * 0.5)),
        child,
      ],
    );
  }
}

/// Trailing insertion caret displayed at the end of a tier zone during drag.
class TrayDropEndCaret extends StatelessWidget {
  const TrayDropEndCaret({
    required this.visible,
    required this.horizontal,
    super.key,
  });

  final bool visible;
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    final accent = KitStyle.of(context).accent(context.shellTheme);
    return Padding(
      padding: horizontal
          ? const EdgeInsets.symmetric(horizontal: 2)
          : const EdgeInsets.symmetric(vertical: 2),
      child: Container(
        width: horizontal ? 2.5 : 14,
        height: horizontal ? 14 : 2.5,
        decoration: BoxDecoration(
          color: accent,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

/// Interactive draggable section delimiter separating Always Hidden / Hidden /
/// Shown tray tiers directly on the menu bar.
class TraySectionDivider extends StatelessWidget {
  const TraySectionDivider({
    required this.dividerKey,
    required this.alwaysHiddenBoundary,
    required this.visible,
    required this.horizontal,
    required this.crossExtent,
    required this.ink,
    required this.dividerStyle,
    required this.activeDrag,
    required this.targeted,
    required this.onScrollHandle,
    required this.onOpenHandleMenu,
    required this.onPanStart,
    required this.onPanUpdate,
    required this.onPanEnd,
    super.key,
  });

  final Key? dividerKey;
  final bool alwaysHiddenBoundary;
  final bool visible;
  final bool horizontal;
  final double crossExtent;
  final Color ink;
  final BarTrayDividerStyle dividerStyle;
  final bool activeDrag;
  final bool targeted;
  final ValueChanged<PointerSignalEvent> onScrollHandle;
  final ValueChanged<Offset> onOpenHandleMenu;
  final VoidCallback onPanStart;
  final ValueChanged<Offset> onPanUpdate;
  final VoidCallback onPanEnd;

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    final style = KitStyle.of(context);
    final accent = style.accent(context.shellTheme);

    // Real section divider marker (mirrors Ice ControlItem section delimiters),
    // never a fake skeleton placeholder.
    final lineColor = activeDrag || targeted
        ? accent
        : ink.withValues(alpha: alwaysHiddenBoundary ? 0.55 : 0.44);

    Widget glyph;
    if (dividerStyle == BarTrayDividerStyle.dot) {
      glyph = Container(
        width: 5,
        height: 5,
        decoration: BoxDecoration(
          color: lineColor,
          borderRadius: style.disc(5),
        ),
      );
    } else if (alwaysHiddenBoundary) {
      final icon = Icon(BarIcons.chevronLeft, size: 11, color: lineColor);
      glyph = horizontal ? icon : RotatedBox(quarterTurns: 1, child: icon);
    } else {
      glyph = AnimatedContainer(
        duration: KitMotion.duration(context, KitMotion.fill),
        width: horizontal ? (activeDrag ? 2.5 : 1.5) : 14,
        height: horizontal ? 14 : (activeDrag ? 2.5 : 1.5),
        decoration: BoxDecoration(
          color: lineColor,
          borderRadius: BorderRadius.circular(1),
        ),
      );
    }

    return KeyedSubtree(
      key: dividerKey,
      child: MouseRegion(
        cursor: horizontal
            ? SystemMouseCursors.resizeLeftRight
            : SystemMouseCursors.resizeUpDown,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerSignal: onScrollHandle,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onSecondaryTapUp: (d) => onOpenHandleMenu(d.globalPosition),
            onPanStart: (_) => onPanStart(),
            onPanUpdate: (d) => onPanUpdate(d.delta),
            onPanEnd: (_) => onPanEnd(),
            onPanCancel: onPanEnd,
            child: SizedBox(
              width: horizontal ? 12 : crossExtent,
              height: horizontal ? crossExtent : 12,
              child: Center(child: glyph),
            ),
          ),
        ),
      ),
    );
  }
}
