/// Reusable surface chrome, positioning, gesture, and launcher-panel helpers
/// shared by `dock_container_surface.dart` and `dock_container_drag_actions.dart`.
library;

import 'dart:async';

import 'package:denial_design/kit_glass.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/surfaces.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_services/kit_requests.dart';
import 'package:flutter/gestures.dart'
    show PointerScrollEvent, kMiddleMouseButton;
import 'package:flutter/material.dart';

import 'dock_ink.dart';
import 'dock_layout.dart';
import 'dock_look.dart';
import 'dock_sections.dart';
import 'dock_settings.dart';

/// Toggles the active manifest's `launcherPanel` surface when one exists (e.g.
/// Start Menu), otherwise routes through [KitRequests.triggerSearch] (Omni
/// Launcher when enabled, falling back to `services.toggleLauncher`).
void toggleDockLauncherOrSurface(ShellServices services) {
  final activeId = shellManifestRegistry.activeOverrideId ?? kitPreset.value;
  final surface = shellManifestRegistry.resolveSurfaceForSlot(
    activeId,
    'launcherPanel',
  );
  if (surface != null) {
    unawaited(
      shellActions.dispatch(
        ShellActionEnvelope(
          id: 'surface.toggle',
          params: <String, Object?>{'surfaceId': surface.id},
        ),
      ),
    );
    return;
  }
  switch (kitDockLauncherAction.value) {
    case 'launchpad':
      unawaited(
        shellActions.dispatch(const ShellActionEnvelope(id: 'launchpad.toggle')),
      );
      return;
    case 'spotlight_apps':
      unawaited(
        shellActions.dispatch(
          const ShellActionEnvelope(
            id: 'omni_launcher.toggle',
            params: <String, Object?>{'mode': 'apps'},
          ),
        ),
      );
      return;
    case 'system_launcher':
      services.toggleLauncher();
      return;
    case 'spotlight':
    default:
      KitRequests.triggerSearch(fallback: services.toggleLauncher);
      return;
  }
}

/// Toggles the active manifest's `launcherContextMenu` surface (e.g. Windows 11
/// Start button right-click Win+X Power User menu) when declared, returning
/// `true` if handled or `false` so callers fall back to the regular Dock menu.
bool toggleDockLauncherContextMenu({double? anchorX}) {
  final activeId = shellManifestRegistry.activeOverrideId ?? kitPreset.value;
  final surface = shellManifestRegistry.resolveSurfaceForSlot(
    activeId,
    'launcherContextMenu',
  );
  if (surface == null) return false;
  unawaited(
    shellActions.dispatch(
      ShellActionEnvelope(
        id: 'surface.toggle',
        params: <String, Object?>{
          'surfaceId': surface.id,
          if (anchorX != null) 'anchorX': anchorX,
        },
      ),
    ),
  );
  return true;
}

/// Computes which trailing app slot indices must fold into an overflow button
/// when the row exceeds [available] pixels.
({List<int> dropPositions, List<int> foldedEntries, int insertPos})?
computeDockOverflowFold({
  required List<double> slotHalves,
  required List<int?> appEntryIndices,
  required double available,
  required double endPadding,
  required double gap,
  required double fitted,
}) {
  double totalWidth(List<double> halves) {
    if (halves.isEmpty) return 0;
    var w = endPadding * 2 + gap * (halves.length - 1);
    for (final h in halves) {
      w += h * 2;
    }
    return w;
  }

  if (totalWidth(slotHalves) <= available) return null;
  final appIndices = <int>[
    for (var i = 0; i < appEntryIndices.length; i++)
      if (appEntryIndices[i] != null) i,
  ];
  if (appIndices.isEmpty) return null;
  final firstAppPos = appIndices.first;
  final mutableHalves = List<double>.of(slotHalves);
  final dropPositions = <int>[];
  final foldedEntries = <int>[];
  while (totalWidth(mutableHalves) + fitted + gap > available &&
      appIndices.isNotEmpty) {
    final dropAt = appIndices.removeLast();
    mutableHalves.removeAt(dropAt);
    dropPositions.add(dropAt);
    foldedEntries.insert(0, appEntryIndices[dropAt]!);
  }
  if (foldedEntries.isEmpty) return null;
  final insertPos = appIndices.isEmpty ? firstAppPos : appIndices.last + 1;
  return (
    dropPositions: dropPositions,
    foldedEntries: foldedEntries,
    insertPos: insertPos,
  );
}

/// Computes [DockSpread] for a bar-shaped dock honoring generic `dock.flex`
/// zones (far-leading + centered/start + far-trailing) cleanly.
DockSpread? computeDockBarSpread({
  required DockLook look,
  required DockSettings settings,
  required int appCount,
  required bool firstIsLauncher,
  required bool secondIsDivider,
}) {
  if (look.shape != DockShape.bar || settings.align == DockAlign.packed) {
    return null;
  }
  final ends = DockSections.ends(entryCount: appCount, settings: settings);
  final centered = settings.align == DockAlign.center;
  if (settings.zones.leading.contains(DockPart.flex)) {
    return DockSpread(
      leading: ends.leading,
      trailing: ends.trailing,
      centered: centered,
    );
  }
  final legacyCenteredStart =
      centered &&
      kitStyle.value.archetype == KitShellArchetype.windows &&
      firstIsLauncher &&
      (ends.leading == 1 || (ends.leading == 2 && secondIsDivider));
  return DockSpread(
    leading: legacyCenteredStart ? 0 : ends.leading,
    trailing: ends.trailing,
    centered: centered,
  );
}

Widget buildDockRevealHandle({
  required ShellThemeData theme,
  required DockPosition position,
  required bool vertical,
  required double iconSize,
}) => Align(
  alignment: switch (position) {
    DockPosition.bottom => Alignment.bottomCenter,
    DockPosition.top => Alignment.topCenter,
    DockPosition.left => Alignment.centerLeft,
    DockPosition.right => Alignment.centerRight,
  },
  child: Padding(
    padding: const EdgeInsets.all(2),
    child: SizedBox(
      width: vertical ? 4 : iconSize * 1.6,
      height: vertical ? iconSize * 1.6 : 4,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colors.textPrimary.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(kitStyle.value.pill(4)),
        ),
      ),
    ),
  ),
);

Widget placeInDockSurface({
  required DockPosition position,
  required double main,
  required double cross,
  required double mainExtent,
  required double crossExtent,
  required Widget child,
}) => switch (position) {
  DockPosition.bottom => Positioned(
    left: main,
    bottom: cross,
    width: mainExtent,
    height: crossExtent,
    child: child,
  ),
  DockPosition.top => Positioned(
    left: main,
    top: cross,
    width: mainExtent,
    height: crossExtent,
    child: child,
  ),
  DockPosition.left => Positioned(
    left: cross,
    top: main,
    width: crossExtent,
    height: mainExtent,
    child: child,
  ),
  DockPosition.right => Positioned(
    right: cross,
    top: main,
    width: crossExtent,
    height: mainExtent,
    child: child,
  ),
};

Widget buildDockAnimatedSlot({
  required DockPosition position,
  required Duration duration,
  required Curve curve,
  required double main,
  required double cross,
  required double mainExtent,
  required double crossExtent,
  required Widget child,
  Key? key,
}) => switch (position) {
  DockPosition.bottom => AnimatedPositioned(
    key: key,
    duration: duration,
    curve: curve,
    left: main,
    bottom: cross,
    width: mainExtent,
    height: crossExtent,
    child: child,
  ),
  DockPosition.top => AnimatedPositioned(
    key: key,
    duration: duration,
    curve: curve,
    left: main,
    top: cross,
    width: mainExtent,
    height: crossExtent,
    child: child,
  ),
  DockPosition.left => AnimatedPositioned(
    key: key,
    duration: duration,
    curve: curve,
    top: main,
    left: cross,
    height: mainExtent,
    width: crossExtent,
    child: child,
  ),
  DockPosition.right => AnimatedPositioned(
    key: key,
    duration: duration,
    curve: curve,
    top: main,
    right: cross,
    height: mainExtent,
    width: crossExtent,
    child: child,
  ),
};

Rect computeDockTrashSlotRect({
  required DockPosition position,
  required Rect output,
  required double surfaceHeight,
  required double capsuleCross,
  required double padding,
  required DockSlotLayout slot,
}) {
  final extent = slot.half * 2;
  final near = capsuleCross + padding;
  return switch (position) {
    DockPosition.bottom => Rect.fromLTWH(
      output.left + slot.center - slot.half,
      output.top + surfaceHeight - near - extent,
      extent,
      extent,
    ),
    DockPosition.top => Rect.fromLTWH(
      output.left + slot.center - slot.half,
      output.top + near,
      extent,
      extent,
    ),
    DockPosition.left => Rect.fromLTWH(
      output.left + near,
      output.top + slot.center - slot.half,
      extent,
      extent,
    ),
    DockPosition.right => Rect.fromLTWH(
      output.right - near - extent,
      output.top + slot.center - slot.half,
      extent,
      extent,
    ),
  };
}

Color computeDockPartInk({
  required BuildContext context,
  required ShellThemeData theme,
  required DockLook look,
  required Map<String, Object?> chosen,
  required Color backdrop,
  bool Function({
    required double fill,
    required double opacity,
    required double backdrop,
    required bool themeDark,
  })
  lightInk = DockInk.lightInk,
}) {
  final style = KitStyle.of(context);
  final base = kitMaterialOf(context, KitTier.dock);
  final isBar = look.shape == DockShape.bar && !look.defloatOnTouch;
  final useBarBlur = isBar && style.look.surfaceMode == KitSurfaceMode.blur;
  final macDockLiquid =
      !useBarBlur &&
      style.surfaceMode == KitSurfaceMode.liquidGlass &&
      !style.usesSystemGlass;
  final own = base.fill.fixed
      ? (macDockLiquid && theme.brightness == Brightness.light
            ? const Color(0xFF787E88).withValues(alpha: base.fill.alpha ?? 0.16)
            : kitToneColor(base.fill, theme, style))
      : null;
  final surface = useBarBlur
      ? theme.colors.panelBackground
      : theme.colors.surfaceContainer;
  final fill = own != null && !chosen.containsKey(DockLook.tintKey)
      ? own
      : switch (look.tint) {
          DockTint.theme => surface,
          DockTint.accent => Color.alphaBlend(
            theme.kitAccent.withValues(alpha: 0.30),
            surface,
          ),
          DockTint.custom => Color.lerp(
            const Color(0xFF000000),
            const Color(0xFFFFFFFF),
            look.tintShade,
          )!,
        };
  final alpha = own != null && !chosen.containsKey(DockLook.opacityKey)
      ? own.a
      : look.opacity ?? theme.effectivePanelOpacity;
  final dark = theme.brightness == Brightness.dark;
  final light = lightInk(
    fill: DockInk.luminance(fill.r, fill.g, fill.b),
    opacity: alpha,
    backdrop: DockInk.luminance(backdrop.r, backdrop.g, backdrop.b),
    themeDark: dark,
  );
  if (light == dark) return theme.colors.textPrimary;
  return light ? const Color(0xF2FFFFFF) : const Color(0xE6000000);
}

Widget buildDockCapsuleSurface({
  required BuildContext context,
  required ShellThemeData theme,
  required DockLook look,
  required Map<String, Object?> chosen,
  required double effectiveCorner,
  required CustomPainter Function(double corner) shadowPainter,
  BorderRadius? customCorners,
  String? surfaceId,
  ShellSurfaceMaterial? surfaceMaterial,
  double backdropBusyness = 0.0,
}) {
  final style = KitStyle.of(context);
  final corner = customCorners != null
      ? (customCorners.topLeft.x +
                customCorners.topRight.x +
                customCorners.bottomLeft.x +
                customCorners.bottomRight.x) /
            4.0
      : style.outer(theme, effectiveCorner);
  final base = kitMaterialOf(context, KitTier.dock);
  final isBar = look.shape == DockShape.bar && !look.defloatOnTouch;
  final useBarBlur = isBar && style.look.surfaceMode == KitSurfaceMode.blur;
  final macDockLiquid =
      !useBarBlur &&
      style.surfaceMode == KitSurfaceMode.liquidGlass &&
      !style.usesSystemGlass;
  final own = base.fill.fixed
      ? (macDockLiquid && theme.brightness == Brightness.light
            ? const Color(0xFF787E88).withValues(alpha: base.fill.alpha ?? 0.16)
            : kitToneColor(base.fill, theme, style))
      : null;
  final surface = useBarBlur
      ? theme.colors.panelBackground
      : theme.colors.surfaceContainer;
  final fill = own != null && !chosen.containsKey(DockLook.tintKey)
      ? own
      : switch (look.tint) {
          DockTint.theme => surface,
          DockTint.accent => Color.alphaBlend(
            theme.kitAccent.withValues(alpha: 0.30),
            surface,
          ),
          DockTint.custom => Color.lerp(
            const Color(0xFF000000),
            const Color(0xFFFFFFFF),
            look.tintShade,
          )!,
        };
  final alpha = own != null && !chosen.containsKey(DockLook.opacityKey)
      ? own.a
      : look.opacity ?? theme.effectivePanelOpacity;
  final effectiveAlpha = switch (surfaceMaterial) {
    ShellSurfaceMaterial.solid =>
      chosen.containsKey(DockLook.opacityKey) ? alpha : 1.0,
    ShellSurfaceMaterial.translucent =>
      chosen.containsKey(DockLook.opacityKey) ? alpha : 0.88,
    _ => alpha,
  };
  final KitSurfaceMode? effectiveSurfaceMode = switch (surfaceMaterial) {
    ShellSurfaceMaterial.liquidGlass => KitSurfaceMode.liquidGlass,
    ShellSurfaceMaterial.blur => KitSurfaceMode.blur,
    ShellSurfaceMaterial.wallpaperAdaptive => KitSurfaceMode.glass,
    ShellSurfaceMaterial.solid ||
    ShellSurfaceMaterial.translucent => KitSurfaceMode.solid,
    _ => useBarBlur ? KitSurfaceMode.blur : null,
  };
  if (surfaceMaterial == ShellSurfaceMaterial.frameless ||
      (effectiveAlpha <= 0.001 && !look.border && look.shadow <= 0)) {
    return const SizedBox.expand();
  }
  final inner = base.inner;
  final material = base.copyWith(
    sigma: look.blurSigma,
    outer: !look.border || isBar ? () => null : null,
    inner: () => !look.border
        ? null
        : look.accentBorder
        ? KitLine(const KitTone.of(KitRole.border), width: look.borderWidth)
        : inner == null
        ? null
        : KitLine(
            inner.tone,
            width: look.borderWidth,
            edges: isBar ? KitEdges.all : inner.edges,
            tail: isBar ? 0 : inner.tail,
            reach: isBar ? 0 : inner.reach,
          ),
  );
  final fade = ShellSurfacePresentation.opacityOf(context);
  final bool allowBusyBoost =
      !chosen.containsKey(DockLook.opacityKey) &&
      surfaceMaterial != ShellSurfaceMaterial.solid &&
      surfaceMaterial != ShellSurfaceMaterial.frameless;
  final double busyBoost = allowBusyBoost
      ? DockInk.busynessAlphaBoost(
          backdropBusyness,
          isLiquidGlass: macDockLiquid,
          isDark: theme.brightness == Brightness.dark,
        )
      : 0.0;
  final double plateAlpha = macDockLiquid
      ? effectiveAlpha
      : (effectiveAlpha + busyBoost).clamp(0.0, 0.92);
  final double liquidMinOpacity = macDockLiquid && busyBoost > 0
      ? (KitGlass.liquidGlassOpacity(
              theme,
              tier: KitTier.dock,
              surfaceId: surfaceId,
              systemDark: theme.brightness == Brightness.dark,
              useSystemGlass: style.usesSystemGlass,
            ) +
            busyBoost)
            .clamp(0.0, 0.92)
      : 0.0;
  final Widget glassPlate = KitGlass(
    material: material,
    radius: corner,
    fill: fill.withValues(alpha: plateAlpha),
    minOpacity: liquidMinOpacity,
    blurScale: macDockLiquid
        ? (chosen.containsKey(DockLook.blurKey)
              ? (look.blur / DockLook.mac.blur).clamp(0.0, 2.0)
              : 1.0)
        : (look.blurSigma == null ? look.blur : 1),
    overrideLiquidAlpha:
        macDockLiquid && chosen.containsKey(DockLook.opacityKey),
    surfaceMode: effectiveSurfaceMode,
    convexityOverride: useBarBlur ? 0.0 : null,
    separate: true,
    fade: fade,
    tier: KitTier.dock,
    surfaceId: surfaceId,
  );
  final plate = RepaintBoundary(
    child: customCorners == null
        ? glassPlate
        : ClipRRect(borderRadius: customCorners, child: glassPlate),
  );
  if (look.shadow <= 0) return plate;
  return Stack(
    fit: StackFit.expand,
    clipBehavior: Clip.none,
    children: <Widget>[
      IgnorePointer(
        child: FadeTransition(
          opacity: fade,
          child: CustomPaint(painter: shadowPainter(corner)),
        ),
      ),
      plate,
    ],
  );
}

Widget buildDockFileDragFeedback(BuildContext context, String label) {
  final theme = context.shellTheme;
  final accent = KitStyle.of(context).accent(theme);
  return Material(
    color: Colors.transparent,
    child: Opacity(
      opacity: 0.88,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: theme.colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: accent),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.insert_drive_file_rounded, size: 16, color: accent),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: theme.colors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget buildDockDividerSlot({
  required DockPosition position,
  required Key key,
  required double main,
  required double half,
  required double dividerReach,
  required double inset,
  required double line,
  required Widget handle,
  Duration duration = Duration.zero,
  Curve curve = Curves.linear,
}) => switch (position) {
  DockPosition.bottom => AnimatedPositioned(
    key: key,
    duration: duration,
    curve: curve,
    left: main + half - dividerReach,
    bottom: inset,
    width: dividerReach * 2,
    height: line,
    child: handle,
  ),
  DockPosition.top => AnimatedPositioned(
    key: key,
    duration: duration,
    curve: curve,
    left: main + half - dividerReach,
    top: inset,
    width: dividerReach * 2,
    height: line,
    child: handle,
  ),
  DockPosition.left => AnimatedPositioned(
    key: key,
    duration: duration,
    curve: curve,
    top: main + half - dividerReach,
    left: inset,
    height: dividerReach * 2,
    width: line,
    child: handle,
  ),
  DockPosition.right => AnimatedPositioned(
    key: key,
    duration: duration,
    curve: curve,
    top: main + half - dividerReach,
    right: inset,
    height: dividerReach * 2,
    width: line,
    child: handle,
  ),
};

Widget buildDockDividerHandle({
  required DockPosition position,
  required Color color,
  required KitPartGestures gestures,
  required int monitorId,
  required bool locked,
  required VoidCallback onOpenMenu,
  required VoidCallback onStartResize,
  required ValueChanged<Offset> onResizeDelta,
  required VoidCallback onCommitResize,
}) {
  final vertical = !position.isVertical;
  return MouseRegion(
    cursor: vertical
        ? SystemMouseCursors.resizeUpDown
        : SystemMouseCursors.resizeLeftRight,
    child: DockSurfaceGestureWrapper(
      gestures: gestures,
      monitorId: monitorId,
      onOpenDockMenuAtPosition: (_) => onOpenMenu(),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) {
          if (event.buttons != 1 || locked) return;
          onStartResize();
        },
        onPointerMove: (event) => onResizeDelta(event.delta),
        onPointerUp: (_) => onCommitResize(),
        onPointerCancel: (_) => onCommitResize(),
        child: Center(
          child: SizedBox(
            width: vertical ? 1 : double.infinity,
            height: vertical ? double.infinity : 1,
            child: ColoredBox(color: color),
          ),
        ),
      ),
    ),
  );
}

/// Universal mouse & scroll gesture dispatcher for `dock.divider` & `dock.plate`.
class DockSurfaceGestureWrapper extends StatefulWidget {
  const DockSurfaceGestureWrapper({
    required this.gestures,
    required this.monitorId,
    required this.child,
    this.onOpenDockMenuAtPosition,
    this.fallbackTap,
    this.fallbackDoubleTap,
    this.middleButtonMask = kMiddleMouseButton,
    this.actions,
    super.key,
  });

  final KitPartGestures gestures;
  final int monitorId;
  final void Function(Offset localPosition)? onOpenDockMenuAtPosition;
  final VoidCallback? fallbackTap;
  final VoidCallback? fallbackDoubleTap;
  final int middleButtonMask;
  final KitActionRegistry? actions;
  final Widget child;

  @override
  State<DockSurfaceGestureWrapper> createState() =>
      _DockSurfaceGestureWrapperState();
}

class _DockSurfaceGestureWrapperState extends State<DockSurfaceGestureWrapper> {
  DateTime? _lastScroll;

  void _fire(KitActionBinding binding, {Offset? localPosition}) {
    if (binding.isNone) return;
    if (binding.actionId == 'dock.open_menu' &&
        widget.onOpenDockMenuAtPosition != null) {
      widget.onOpenDockMenuAtPosition!(localPosition ?? Offset.zero);
      return;
    }
    unawaited(
      (widget.actions ?? kitActions).invokeBinding(
        binding,
        monitorId: widget.monitorId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.gestures;
    Widget out = widget.child;
    if (!g.onMiddleClick.isNone ||
        !g.onScrollUp.isNone ||
        !g.onScrollDown.isNone) {
      out = Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: g.onMiddleClick.isNone
            ? null
            : (event) {
                if (event.buttons & widget.middleButtonMask != 0) {
                  _fire(g.onMiddleClick, localPosition: event.localPosition);
                }
              },
        onPointerSignal: g.onScrollUp.isNone && g.onScrollDown.isNone
            ? null
            : (event) {
                if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) {
                  return;
                }
                final now = DateTime.now();
                if (_lastScroll != null &&
                    now.difference(_lastScroll!) <
                        const Duration(milliseconds: 120)) {
                  return;
                }
                _lastScroll = now;
                _fire(
                  event.scrollDelta.dy < 0 ? g.onScrollUp : g.onScrollDown,
                  localPosition: event.localPosition,
                );
              },
        child: out,
      );
    }
    final tap = !g.onTap.isNone ? () => _fire(g.onTap) : widget.fallbackTap;
    final doubleTap = !g.onDoubleClick.isNone
        ? () => _fire(g.onDoubleClick)
        : widget.fallbackDoubleTap;
    final rightTap = !g.onRightClick.isNone
        ? (TapDownDetails d) =>
              _fire(g.onRightClick, localPosition: d.localPosition)
        : null;
    if (tap != null || doubleTap != null || rightTap != null) {
      out = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: tap,
        onDoubleTap: doubleTap,
        onSecondaryTapDown: rightTap,
        child: out,
      );
    }
    return out;
  }
}
