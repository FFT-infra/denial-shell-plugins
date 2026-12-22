import 'dart:math' as math;

import 'package:denial_flutter_sdk/panels.dart';
import 'package:denial_design/kit_layer.dart';
import 'package:denial_design/kit_style.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_preferences.dart';
import 'bar_settings.dart';
import 'bar_tokens.dart';

export 'package:denial_design/kit_layer.dart';

/// Where a bar panel sits along the bar.
enum BarPanelAnchor {
  /// A menu under its title.
  dropdown,

  /// A popover centred on its status item.
  centred,

  /// macOS status-item popover: leading-aligned to the icon when room permits,
  /// flipping to trailing-aligned to the icon when near the trailing edge.
  statusFlip,

  /// The notification column, at the screen's trailing side.
  clock,

  /// The control centre, at the screen's trailing side with its own inset.
  trailing,

  /// Centred horizontally on the screen (e.g. Ax-Shell's top-centre notch drawer).
  sceneCenter,
}

/// Opens one bar panel at a time; the open panel's own item closes it.
void showBarPanel({
  required WidgetRef ref,
  required String panelId,
  required GlobalKey anchor,
  required Widget Function(BuildContext context, VoidCallback close) builder,
  PanelEdge side = PanelEdge.top,
  double width = BarTokens.panelMaxWidth,
  bool glass = true,
  bool frameless = false,
  double? gap,
  BarPanelAnchor placement = BarPanelAnchor.dropdown,
  Color? fill,
  double? radius,
  double barHeight = BarTokens.height,
  double alignOffset = 0,
  bool? fadeOnly,
  Size? beadOverride,
  bool? cornerOriginOverride,
  Duration? openDuration,
  Duration? closeDuration,
  double settleDrop = 6,
}) {
  final menu = placement == BarPanelAnchor.dropdown;
  // The control centre is a sheet of round tiles and text, so it grows evenly
  // from the corner under its icon; an uneven start would squash both.
  final sheet = placement == BarPanelAnchor.trailing;
  final style = kitStyle.value;
  final bead = style.panelBead;
  final useBead = sheet && style.entry == KitPanelEntry.grow;
  final isStatusPopover = !frameless &&
      (placement == BarPanelAnchor.centred ||
          placement == BarPanelAnchor.statusFlip) &&
      panelId != 'spaces' &&
      fadeOnly == null &&
      beadOverride == null &&
      openDuration == null &&
      closeDuration == null;
  final barSettings = ref.read(barSettingsProvider).value;
  final popoverMotion = isStatusPopover
      ? (barSettings?.popoverMotion ?? BarPopoverMotion.subtle)
      : null;
  final defaultPopoverGap =
      placement == BarPanelAnchor.statusFlip &&
          (barSettings?.shape ?? BarShape.strip) == BarShape.strip
      ? (style.chrome.barMenuCompact ? 1.0 : BarTokens.statusPopoverAttachedGap)
      : BarTokens.popoverGap;
  final effectiveWidth = isStatusPopover &&
          style.chrome.popoverWidth != null &&
          panelId != 'shortcuts'
      ? style.chrome.popoverWidth!
      : width;
  final (
    bool? resolvedFadeOnly,
    Size? resolvedBead,
    Duration? resolvedOpen,
    Duration? resolvedClose,
    double resolvedSettleDrop,
  ) = switch (popoverMotion) {
    BarPopoverMotion.subtle => (
      true,
      null,
      Duration.zero,
      const Duration(milliseconds: 195),
      0.0,
    ),
    BarPopoverMotion.softBloom => (
      false,
      const Size.square(0.96),
      const Duration(milliseconds: 180),
      const Duration(milliseconds: 150),
      3.0,
    ),
    BarPopoverMotion.spring => (
      false,
      null,
      null,
      null,
      6.0,
    ),
    BarPopoverMotion.instant => (
      true,
      null,
      Duration.zero,
      Duration.zero,
      0.0,
    ),
    null => (fadeOnly, beadOverride, openDuration, closeDuration, settleDrop),
  };
  showKitPanel(
    ref: ref,
    panelId: panelId,
    debugLabel: 'Top bar $panelId',
    anchor: kitSceneRect(anchor),
    edge: side.kitEdge,
    hostExtent: barHeight,
    gap: gap ?? (menu ? (style.chrome.barMenuCompact ? 1.0 : BarTokens.menuDropOffsetY) : defaultPopoverGap),
    radius: radius ??
        (menu
            ? (style.chrome.barMenuCompact ? 13.0 : BarTokens.menuRadius)
            : (style.chrome.popoverWidth != null
                  ? 18.0
                  : BarTokens.popoverRadius)),
    width: effectiveWidth,
    kind: menu ? KitPanelKind.menu : KitPanelKind.popover,
    align: switch (placement) {
      BarPanelAnchor.dropdown => KitPanelAlign.anchorStart,
      BarPanelAnchor.centred => KitPanelAlign.anchorCenter,
      BarPanelAnchor.statusFlip => KitPanelAlign.anchorStartFlip,
      BarPanelAnchor.clock || BarPanelAnchor.trailing => KitPanelAlign.sceneEnd,
      BarPanelAnchor.sceneCenter => KitPanelAlign.sceneCenter,
    },
    alignOffset:
        alignOffset +
        switch (placement) {
          BarPanelAnchor.dropdown => BarTokens.menuDropOffsetX,
          BarPanelAnchor.statusFlip => BarTokens.statusPopoverInsetX,
          BarPanelAnchor.centred || BarPanelAnchor.sceneCenter => 0,
          BarPanelAnchor.clock => 8,
          BarPanelAnchor.trailing => BarTokens.controlCenterInset,
        },
    glass: glass,
    frameless: frameless,
    fill: fill,
    bead: resolvedBead ??
        (useBead
            ? Size.square(
                frameless
                    ? math.max(0.91, math.min(0.94, bead.width))
                    : math.max(0.94, math.max(bead.width, bead.height)),
              )
            : null),
    cornerOrigin: cornerOriginOverride ?? useBead,
    fadeOnly: resolvedFadeOnly,
    openDuration: resolvedOpen,
    closeDuration: resolvedClose,
    settleDrop: resolvedSettleDrop,
    builder: builder,
  );
}
