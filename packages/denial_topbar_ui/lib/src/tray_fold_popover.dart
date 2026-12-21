import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_springs.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_button.dart';
import 'bar_settings.dart';
import 'l10n.dart';
import 'panels/tray_overflow_grid_popover.dart';
import 'tray_fold_drag.dart';
import 'tray_fold_ops.dart';

/// Collapse/expand trigger button (chevron, double-chevron, dots, or overflow
/// drop target) for `TrayFoldBar`.
class TrayFoldHandle extends ConsumerWidget {
  const TrayFoldHandle({
    required this.isPopupButton,
    required this.dividerKey,
    required this.popupAnchorKey,
    required this.horizontal,
    required this.hostEdge,
    required this.crossExtent,
    required this.ink,
    required this.settings,
    required this.open,
    required this.popupOpen,
    required this.showAlwaysHidden,
    required this.hovered,
    required this.arrangeMode,
    required this.dragModifierDown,
    required this.draggingAny,
    required this.hasAlwaysHiddenEntries,
    required this.onTap,
    required this.onDoubleTap,
    required this.onScrollHandle,
    required this.onOpenHandleMenu,
    super.key,
  });

  final bool isPopupButton;
  final Key? dividerKey;
  final GlobalKey? popupAnchorKey;
  final bool horizontal;
  final TrayHostEdge hostEdge;
  final double crossExtent;
  final Color ink;
  final BarSettings settings;
  final bool open;
  final bool popupOpen;
  final bool showAlwaysHidden;
  final bool hovered;
  final bool arrangeMode;
  final bool dragModifierDown;
  final bool draggingAny;
  final bool hasAlwaysHiddenEntries;
  final VoidCallback onTap;
  final VoidCallback onDoubleTap;
  final ValueChanged<PointerSignalEvent> onScrollHandle;
  final ValueChanged<Offset> onOpenHandleMenu;

  static IconData _iconFor(TrayChevronGlyphKind kind) => switch (kind) {
    TrayChevronGlyphKind.chevronUp => BarIcons.chevronUp,
    TrayChevronGlyphKind.chevronDown => BarIcons.chevronDown,
    TrayChevronGlyphKind.chevronLeft => BarIcons.chevronLeft,
    TrayChevronGlyphKind.chevronRight => BarIcons.chevronRight,
    TrayChevronGlyphKind.doubleChevronLeft => BarIcons.chevronLeft2,
    TrayChevronGlyphKind.doubleChevronRight => BarIcons.chevronRight2,
    TrayChevronGlyphKind.dots => BarIcons.ellipsis,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = KitStyle.of(context);
    final accent = style.accent(context.shellTheme);
    final activeOpen = isPopupButton ? popupOpen : open;
    final chevronStyle = resolveEffectiveTrayChevronStyle(
      presetId: kitPreset.value,
      chromeStyle: kitStyle.hasManifestOverride
          ? style.chrome.contextMenuStyle
          : null,
      popupMode: isPopupButton,
      userOverride: settings.trayChevronStyle,
      legacyDividerStyleKey: settings.trayDividerStyle.key,
    );
    final resolved = resolveTrayChevronGlyph(
      edge: hostEdge,
      chevronStyle: chevronStyle,
      expanded: activeOpen,
    );
    final showNoneHidden =
        resolved.autoHideWhenIdle &&
        !activeOpen &&
        !hovered &&
        !arrangeMode &&
        !dragModifierDown &&
        !draggingAny;
    final iconColor = (showAlwaysHidden && !isPopupButton)
        ? accent
        : ink.withValues(alpha: 0.86);

    Widget glyph;
    if (resolved.baseGlyph == TrayChevronGlyphKind.dots) {
      glyph = isPopupButton
          ? BarGlyph(BarIcons.ellipsis, size: 12, color: iconColor)
          : AnimatedScale(
              duration: KitMotion.duration(context, KitMotion.tap),
              scale: activeOpen ? 1.25 : 1.0,
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: iconColor,
                  borderRadius: style.disc(6),
                ),
              ),
            );
    } else if (chevronStyle == BarTrayChevronStyle.doubleChevron) {
      final chevron = Icon(
        _iconFor(resolved.effectiveGlyph),
        size: 12,
        color: iconColor,
      );
      glyph = resolved.quarterTurns == 0
          ? chevron
          : RotatedBox(quarterTurns: resolved.quarterTurns, child: chevron);
    } else {
      glyph = AnimatedRotation(
        duration: KitMotion.duration(
          context,
          const Duration(milliseconds: 200),
        ),
        curve: KitMotion.outCubic,
        turns: activeOpen ? resolved.openTurns : 0.0,
        child: BarGlyph(
          _iconFor(resolved.baseGlyph),
          size: 12,
          color: iconColor,
        ),
      );
    }

    if (resolved.autoHideWhenIdle) {
      glyph = AnimatedOpacity(
        duration: KitMotion.duration(context, KitMotion.tap),
        curve: KitMotion.outCubic,
        opacity: showNoneHidden ? 0.0 : 1.0,
        child: glyph,
      );
    }

    final tooltip = showAlwaysHidden && !isPopupButton
        ? context.tr('Hide Always Hidden')
        : (hasAlwaysHiddenEntries && settings.trayEnableAlwaysHidden
              ? '${context.tr(activeOpen ? 'Collapse' : 'Expand')} (${context.tr('Shift+Click for Always Hidden')})'
              : context.tr(activeOpen ? 'Collapse' : 'Expand'));

    Widget handle = KeyedSubtree(
      key: isPopupButton ? null : dividerKey,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerSignal: onScrollHandle,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onDoubleTap: onDoubleTap,
          onSecondaryTapUp: (d) => onOpenHandleMenu(d.globalPosition),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: <Widget>[
              BarButton(
                key: isPopupButton ? popupAnchorKey : null,
                onTap: onTap,
                open: isPopupButton ? popupOpen : false,
                ink: ink,
                width: horizontal ? (isPopupButton ? 26 : 22) : crossExtent,
                tooltip: tooltip,
                padding: EdgeInsets.zero,
                child: glyph,
              ),
              if (arrangeMode)
                Positioned(
                  top: 2,
                  right: 2,
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: style.disc(5),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (isPopupButton) {
      final baseHandle = handle;
      handle = DragTarget<TrayOverflowDragItem>(
        onWillAcceptWithDetails: (details) =>
            !details.data.fromOverflow &&
            !isTrayNonCollapsibleKey(details.data.key),
        onAcceptWithDetails: (details) =>
            persistFoldTrayItemToOverflow(ref, details.data.key),
        builder: (context, candidates, _) {
          final active = candidates.isNotEmpty;
          if (!active) return baseHandle;
          return DecoratedBox(
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(style.corner(6)),
              border: Border.all(
                color: accent.withValues(alpha: 0.78),
                width: 1,
              ),
            ),
            child: baseHandle,
          );
        },
      );
    }
    return handle;
  }
}

/// Smoothly reveals or collapses an inline tray band using scale, opacity,
/// layout factor, and a feathered leading/trailing edge gradient mask.
class TraySlideReveal extends StatelessWidget {
  const TraySlideReveal({
    required this.t,
    required this.opening,
    required this.active,
    required this.moving,
    required this.horizontal,
    required this.child,
    super.key,
  });

  final double t;
  final bool opening;
  final bool active;
  final bool moving;
  final bool horizontal;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (t <= 0.001 && !active && !moving) {
      return Offstage(offstage: true, child: child);
    }
    if (t >= 0.999 && active && !moving) {
      return child;
    }
    if (t <= 0.001) {
      return Offstage(offstage: true, child: child);
    }
    final scale = 0.85 + 0.15 * t;
    final opacity = opening
        ? (t / 0.45).clamp(0.0, 1.0)
        : (t / 0.65).clamp(0.0, 1.0);
    final edgeAlpha = ((t - 0.72) / 0.28).clamp(0.0, 1.0);
    final slideChild = Transform.scale(
      scale: scale,
      alignment: horizontal ? Alignment.centerLeft : Alignment.topCenter,
      child: Opacity(opacity: opacity, child: child),
    );
    final aligned = Align(
      alignment: horizontal ? Alignment.centerLeft : Alignment.topCenter,
      widthFactor: horizontal ? t : null,
      heightFactor: horizontal ? null : t,
      child: slideChild,
    );
    final Widget feathered = edgeAlpha >= 0.995
        ? aligned
        : ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (Rect bounds) {
              final extent = horizontal ? bounds.width : bounds.height;
              if (extent <= 1.0) {
                return const LinearGradient(
                  colors: <Color>[Colors.white, Colors.white],
                ).createShader(bounds);
              }
              final stop = (1.0 - math.min(28.0 / extent, 0.6)).clamp(
                0.0,
                0.99,
              );
              return LinearGradient(
                begin: horizontal ? Alignment.centerLeft : Alignment.topCenter,
                end: horizontal
                    ? Alignment.centerRight
                    : Alignment.bottomCenter,
                stops: <double>[0.0, stop, 1.0],
                colors: <Color>[
                  Colors.white,
                  Colors.white,
                  Colors.white.withValues(alpha: edgeAlpha),
                ],
              ).createShader(bounds);
            },
            child: aligned,
          );
    return ClipRect(child: feathered);
  }
}

/// Renders one tier (`alwaysHidden`, `hidden`, or `shown`) of real tray tiles
/// with interactive spacing and trailing drop caret.
class TrayRealTierItems extends StatelessWidget {
  const TrayRealTierItems({
    required this.entries,
    required this.tier,
    required this.horizontal,
    required this.spacing,
    required this.settings,
    required this.popupMode,
    required this.canDrag,
    required this.absorbChild,
    required this.draggingKey,
    required this.dropTier,
    required this.dropIndexInTier,
    required this.keyForEntry,
    required this.onArmAutoHide,
    required this.onStartDrag,
    required this.onUpdateDrag,
    required this.onEndDrag,
    super.key,
  });

  final List<TrayFoldEntry> entries;
  final TrayItemTier tier;
  final bool horizontal;
  final double spacing;
  final BarSettings settings;
  final bool popupMode;
  final bool canDrag;
  final bool absorbChild;
  final String? draggingKey;
  final TrayItemTier? dropTier;
  final int? dropIndexInTier;
  final GlobalKey Function(TrayFoldEntry entry) keyForEntry;
  final VoidCallback onArmAutoHide;
  final void Function(TrayFoldEntry entry, Offset globalPos) onStartDrag;
  final void Function(Offset globalPos) onUpdateDrag;
  final void Function(bool commit) onEndDrag;

  @override
  Widget build(BuildContext context) {
    final effectiveGap = (spacing + settings.trayItemSpacingOffset).clamp(
      1.0,
      14.0,
    );
    return Flex(
      direction: horizontal ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 0; i < entries.length; i++) ...<Widget>[
          if (i > 0) SizedBox.square(dimension: effectiveGap),
          TrayFoldItemTile(
            itemKey: keyForEntry(entries[i]),
            entry: entries[i],
            index: i,
            zoneTier: tier,
            settings: settings,
            horizontal: horizontal,
            spacing: spacing,
            popupMode: popupMode,
            canDrag: canDrag,
            absorbChild: absorbChild,
            isDragging: draggingKey == entries[i].key,
            draggingAny: draggingKey != null,
            showCaretBefore:
                draggingKey != null &&
                dropTier == tier &&
                dropIndexInTier == i,
            onArmAutoHide: onArmAutoHide,
            onStartDrag: onStartDrag,
            onUpdateDrag: onUpdateDrag,
            onEndDrag: onEndDrag,
          ),
        ],
        TrayDropEndCaret(
          visible:
              draggingKey != null &&
              dropTier == tier &&
              dropIndexInTier == entries.length,
          horizontal: horizontal,
        ),
      ],
    );
  }
}

/// Renders the expanded `alwaysHidden` + `hidden` inline bands (and highlight
/// pill when `trayHighlightHidden` is enabled).
class TrayExpandedSectionsBand extends StatelessWidget {
  const TrayExpandedSectionsBand({
    required this.horizontal,
    required this.crossExtent,
    required this.spacing,
    required this.ink,
    required this.settings,
    required this.alwaysHiddenEntries,
    required this.hiddenEntries,
    required this.alwaysHiddenDividerKey,
    required this.expandSprings,
    required this.alwaysSpring,
    required this.showAlwaysTier,
    required this.isDragRevealing,
    required this.arrangeMode,
    required this.popupMode,
    required this.canDrag,
    required this.absorbChild,
    required this.draggingKey,
    required this.draggingAlwaysDivider,
    required this.dropTier,
    required this.dropIndexInTier,
    required this.keyForEntry,
    required this.onArmAutoHide,
    required this.onStartDrag,
    required this.onUpdateDrag,
    required this.onEndDrag,
    required this.onScrollHandle,
    required this.onOpenHandleMenu,
    required this.onStartAlwaysDividerDrag,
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
  final GlobalKey alwaysHiddenDividerKey;
  final KitSprings expandSprings;
  final KitSpring alwaysSpring;
  final bool showAlwaysTier;
  final bool isDragRevealing;
  final bool arrangeMode;
  final bool popupMode;
  final bool canDrag;
  final bool absorbChild;
  final String? draggingKey;
  final bool draggingAlwaysDivider;
  final TrayItemTier? dropTier;
  final int? dropIndexInTier;
  final GlobalKey Function(TrayFoldEntry entry) keyForEntry;
  final VoidCallback onArmAutoHide;
  final void Function(TrayFoldEntry entry, Offset globalPos) onStartDrag;
  final void Function(Offset globalPos) onUpdateDrag;
  final void Function(bool commit) onEndDrag;
  final ValueChanged<PointerSignalEvent> onScrollHandle;
  final ValueChanged<Offset> onOpenHandleMenu;
  final VoidCallback onStartAlwaysDividerDrag;
  final ValueChanged<Offset> onUpdateDividerDrag;
  final VoidCallback onEndDividerDrag;

  @override
  Widget build(BuildContext context) {
    final style = KitStyle.of(context);
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final highlight = settings.trayHighlightHidden;
    final keepAlwaysWarm =
        settings.trayEnableAlwaysHidden &&
        (alwaysHiddenEntries.isNotEmpty || showAlwaysTier);
    final hasAnySectionContent =
        hiddenEntries.isNotEmpty ||
        (showAlwaysTier && alwaysHiddenEntries.isNotEmpty);

    final Widget? alwaysTierChild = keepAlwaysWarm
        ? Flex(
            direction: horizontal ? Axis.horizontal : Axis.vertical,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (alwaysHiddenEntries.isNotEmpty)
                TrayRealTierItems(
                  entries: alwaysHiddenEntries,
                  tier: TrayItemTier.alwaysHidden,
                  horizontal: horizontal,
                  spacing: spacing,
                  settings: settings,
                  popupMode: popupMode,
                  canDrag: canDrag,
                  absorbChild: absorbChild,
                  draggingKey: draggingKey,
                  dropTier: dropTier,
                  dropIndexInTier: dropIndexInTier,
                  keyForEntry: keyForEntry,
                  onArmAutoHide: onArmAutoHide,
                  onStartDrag: onStartDrag,
                  onUpdateDrag: onUpdateDrag,
                  onEndDrag: onEndDrag,
                )
              else
                TrayDropEndCaret(
                  visible:
                      draggingKey != null &&
                      dropTier == TrayItemTier.alwaysHidden &&
                      dropIndexInTier == 0,
                  horizontal: horizontal,
                ),
              TraySectionDivider(
                dividerKey: alwaysHiddenDividerKey,
                alwaysHiddenBoundary: true,
                visible:
                    alwaysHiddenEntries.isNotEmpty ||
                    isDragRevealing ||
                    arrangeMode,
                horizontal: horizontal,
                crossExtent: crossExtent,
                ink: ink,
                dividerStyle: settings.trayDividerStyle,
                activeDrag: draggingAlwaysDivider,
                targeted:
                    draggingKey != null &&
                    dropTier == TrayItemTier.alwaysHidden,
                onScrollHandle: onScrollHandle,
                onOpenHandleMenu: onOpenHandleMenu,
                onPanStart: onStartAlwaysDividerDrag,
                onPanUpdate: onUpdateDividerDrag,
                onPanEnd: onEndDividerDrag,
              ),
            ],
          )
        : null;

    // Real icons only — never draw fake wireframe skeleton placeholders.
    final row = Flex(
      direction: horizontal ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (alwaysTierChild != null)
          AnimatedBuilder(
            animation: expandSprings,
            child: alwaysTierChild,
            builder: (context, child) => TraySlideReveal(
              t: alwaysSpring.value.clamp(0.0, 1.0),
              opening: alwaysSpring.target >= 0.5,
              active: showAlwaysTier,
              moving: expandSprings.moving,
              horizontal: horizontal,
              child: child!,
            ),
          ),
        if (hiddenEntries.isNotEmpty)
          TrayRealTierItems(
            entries: hiddenEntries,
            tier: TrayItemTier.hidden,
            horizontal: horizontal,
            spacing: spacing,
            settings: settings,
            popupMode: popupMode,
            canDrag: canDrag,
            absorbChild: absorbChild,
            draggingKey: draggingKey,
            dropTier: dropTier,
            dropIndexInTier: dropIndexInTier,
            keyForEntry: keyForEntry,
            onArmAutoHide: onArmAutoHide,
            onStartDrag: onStartDrag,
            onUpdateDrag: onUpdateDrag,
            onEndDrag: onEndDrag,
          )
        else
          TrayDropEndCaret(
            visible:
                draggingKey != null &&
                dropTier == TrayItemTier.hidden &&
                dropIndexInTier == 0,
            horizontal: horizontal,
          ),
      ],
    );

    if (!hasAnySectionContent && !isDragRevealing && !arrangeMode) {
      return const SizedBox.shrink();
    }

    if (!highlight) return row;

    return Padding(
      padding: horizontal
          ? const EdgeInsets.only(left: 2, right: 2)
          : const EdgeInsets.only(top: 2, bottom: 2),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: ink.withValues(alpha: dark ? 0.11 : 0.08),
          borderRadius: BorderRadius.circular(style.corner(8)),
        ),
        child: Padding(
          padding: horizontal
              ? const EdgeInsets.symmetric(horizontal: 4, vertical: 1)
              : const EdgeInsets.symmetric(horizontal: 1, vertical: 4),
          child: row,
        ),
      ),
    );
  }
}

/// Animated hover-pill background shell for `BarTrayFold.hover`.
class TrayHoverDrawerShell extends StatelessWidget {
  const TrayHoverDrawerShell({
    required this.expandSprings,
    required this.expandSpring,
    required this.horizontal,
    required this.hovered,
    required this.ink,
    required this.child,
    super.key,
  });

  final KitSprings expandSprings;
  final KitSpring expandSpring;
  final bool horizontal;
  final bool hovered;
  final Color ink;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final style = KitStyle.of(context);
    final dark = context.shellTheme.brightness == Brightness.dark;
    return AnimatedBuilder(
      animation: expandSprings,
      child: Padding(
        padding: horizontal
            ? const EdgeInsets.symmetric(horizontal: 2, vertical: 1)
            : const EdgeInsets.symmetric(horizontal: 1, vertical: 2),
        child: child,
      ),
      builder: (context, padded) {
        final t = expandSpring.value.clamp(0.0, 1.0);
        final idleAlpha = dark
            ? (hovered ? 0.07 : 0.045)
            : (hovered ? 0.055 : 0.035);
        final openAlpha = dark ? 0.105 : 0.075;
        final fillAlpha = idleAlpha + (openAlpha - idleAlpha) * t;
        final borderAlpha = (dark ? 0.14 : 0.10) * t;
        return DecoratedBox(
          decoration: BoxDecoration(
            color: ink.withValues(alpha: fillAlpha),
            borderRadius: BorderRadius.circular(style.corner(10)),
            border: borderAlpha > 0.005
                ? Border.all(
                    color: ink.withValues(alpha: borderAlpha),
                    width: 0.75,
                  )
                : null,
          ),
          child: padded,
        );
      },
    );
  }
}

/// Pulsing accent outline rendered around `TrayFoldBar` during arrange mode.
class TrayArrangePulseShell extends StatelessWidget {
  const TrayArrangePulseShell({
    required this.arrangePulse,
    required this.child,
    super.key,
  });

  final Animation<double> arrangePulse;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final style = KitStyle.of(context);
    final accent = style.accent(context.shellTheme);
    return AnimatedBuilder(
      animation: arrangePulse,
      builder: (context, inner) {
        final alpha = 0.35 + 0.45 * arrangePulse.value;
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(style.corner(9)),
            border: Border.all(
              color: accent.withValues(alpha: alpha),
              width: 1.2,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
            child: inner,
          ),
        );
      },
      child: child,
    );
  }
}
