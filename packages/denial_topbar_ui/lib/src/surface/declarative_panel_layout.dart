import 'dart:math' as math;

import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/widgets.dart';

import '../bar_settings.dart';

/// Resolves effective surface backdrop material honoring user Look customization
/// (`kitSurfaceMode`, `style.look.surfaceMode`, `kitGlassFollowSystem`) over
/// preset manifest defaults for non-frameless / non-wallpaper-adaptive shells.
ShellSurfaceMaterial resolveEffectiveSurfaceMaterial(
  ShellSurfaceMaterial declared,
  KitStyle style,
) {
  if (declared == ShellSurfaceMaterial.frameless ||
      declared == ShellSurfaceMaterial.wallpaperAdaptive) {
    return declared;
  }
  final userCustomized =
      style.look.surfaceMode != null ||
      kitSurfaceMode.value != null ||
      kitGlassFollowSystem.value;
  if (declared == ShellSurfaceMaterial.inherit || userCustomized) {
    return switch (style.surfaceMode) {
      KitSurfaceMode.solid => ShellSurfaceMaterial.solid,
      KitSurfaceMode.blur || KitSurfaceMode.glass => ShellSurfaceMaterial.blur,
      KitSurfaceMode.liquidGlass ||
      KitSurfaceMode.system => ShellSurfaceMaterial.liquidGlass,
    };
  }
  return declared;
}

/// Flips edge-relative anchors automatically when the user moves the menu bar
/// to the bottom, left, or right screen edge (unless `fixedAnchor: true`).
ShellSurfaceAnchor adaptAnchorForBarSide(
  ShellSurfaceAnchor anchor,
  PanelEdge barSide,
) => switch (barSide) {
  PanelEdge.bottom => switch (anchor) {
    ShellSurfaceAnchor.topLeading => ShellSurfaceAnchor.bottomLeading,
    ShellSurfaceAnchor.topCenter => ShellSurfaceAnchor.bottomCenter,
    ShellSurfaceAnchor.topTrailing => ShellSurfaceAnchor.bottomTrailing,
    _ => anchor,
  },
  PanelEdge.left => switch (anchor) {
    ShellSurfaceAnchor.topLeading => ShellSurfaceAnchor.topLeading,
    ShellSurfaceAnchor.topCenter => ShellSurfaceAnchor.leftCenter,
    ShellSurfaceAnchor.topTrailing => ShellSurfaceAnchor.bottomLeading,
    _ => anchor,
  },
  PanelEdge.right => switch (anchor) {
    ShellSurfaceAnchor.topLeading => ShellSurfaceAnchor.topTrailing,
    ShellSurfaceAnchor.topCenter => ShellSurfaceAnchor.rightCenter,
    ShellSurfaceAnchor.topTrailing => ShellSurfaceAnchor.bottomTrailing,
    _ => anchor,
  },
  _ => anchor,
};

/// Derived runtime geometry, anchor, and transition config for a declarative
/// panel surface after applying `KitStyle`, Look overrides, `BarSettings`, and
/// active `barSide`.
class EffectivePanelLayout {
  const EffectivePanelLayout({
    required this.anchor,
    required this.edgeAttachment,
    required this.material,
    required this.width,
    required this.height,
    required this.maxHeight,
    required this.motion,
    required this.subpageTransition,
    required this.useEdgeSlide,
    required this.nearCenterDx,
  });

  final ShellSurfaceAnchor anchor;
  final ShellEdgeAttachment edgeAttachment;
  final ShellSurfaceMaterial material;
  final double? width;
  final double? height;
  final double? maxHeight;
  final String motion;
  final String subpageTransition;
  final bool useEdgeSlide;
  final double? nearCenterDx;
}

EffectivePanelLayout resolveEffectivePanelLayout({
  required ShellSurfaceSpec surface,
  required KitStyle style,
  required BarSettings settings,
  required PanelEdge barSide,
  Rect? anchorRect,
}) {
  final look = style.look;
  final isCc = surface.slot == 'primaryPanel';
  final isNc = surface.slot == 'notificationPanel';

  var anchor = surface.config['fixedAnchor'] == true
      ? surface.anchor
      : adaptAnchorForBarSide(surface.anchor, barSide);
  var edgeAttachment = surface.edgeAttachment;
  var material = resolveEffectiveSurfaceMaterial(surface.material, style);
  var width = surface.width;
  var height = surface.height;
  var maxHeight = surface.maxHeight;
  var motion = surface.chrome.motion;
  var subpageTransition =
      surface.config['subpageTransition'] as String? ?? 'slide';
  double? nearCenterDx;

  if (isCc) {
    if (kitPanelStyle.value != null || look.panelStyle != null) {
      switch (style.panelStyle) {
        case KitPanelStyle.floating:
          material = ShellSurfaceMaterial.frameless;
          edgeAttachment = ShellEdgeAttachment.none;
        case KitPanelStyle.framed:
          if (material == ShellSurfaceMaterial.frameless) {
            material = resolveEffectiveSurfaceMaterial(
              ShellSurfaceMaterial.inherit,
              style,
            );
          }
          edgeAttachment = ShellEdgeAttachment.none;
        case KitPanelStyle.anchored:
          if (material == ShellSurfaceMaterial.frameless) {
            material = resolveEffectiveSurfaceMaterial(
              ShellSurfaceMaterial.inherit,
              style,
            );
          }
          if (anchorRect != null) nearCenterDx = anchorRect.center.dx;
        case KitPanelStyle.attached:
          if (material == ShellSurfaceMaterial.frameless) {
            material = resolveEffectiveSurfaceMaterial(
              ShellSurfaceMaterial.inherit,
              style,
            );
          }
          edgeAttachment = switch (barSide) {
            PanelEdge.top => ShellEdgeAttachment.topEdge,
            PanelEdge.bottom => ShellEdgeAttachment.bottomEdge,
            PanelEdge.left => ShellEdgeAttachment.leftEdge,
            PanelEdge.right => ShellEdgeAttachment.rightEdge,
            PanelEdge.hidden => ShellEdgeAttachment.none,
          };
      }
    }
    if (look.ccWidth != null) {
      width = look.ccWidth;
    }
    switch (look.ccPlacement) {
      case KitCcPlacement.centered:
        anchor = ShellSurfaceAnchor.center;
        edgeAttachment = ShellEdgeAttachment.none;
      case KitCcPlacement.trailing:
        anchor = adaptAnchorForBarSide(ShellSurfaceAnchor.topTrailing, barSide);
      case KitCcPlacement.trigger:
        if (anchorRect != null) nearCenterDx = anchorRect.center.dx;
      case null:
        break;
    }
    switch (settings.ccDetailLayout) {
      case BarCcDetailLayout.compactPopover:
        subpageTransition = 'tileMorph';
        maxHeight = math.min(maxHeight ?? 460.0, 460.0);
      case BarCcDetailLayout.fullPanel:
        subpageTransition = 'slide';
      case BarCcDetailLayout.followLook:
        break;
    }
  }

  if (isNc) {
    switch (look.ncLayout) {
      case KitNcLayout.floatingColumn:
        material = ShellSurfaceMaterial.frameless;
        motion = 'edgeSlide';
      case KitNcLayout.framedPanel:
        if (material == ShellSurfaceMaterial.frameless) {
          material = resolveEffectiveSurfaceMaterial(
            ShellSurfaceMaterial.inherit,
            style,
          );
        }
      case KitNcLayout.dualPane:
        if (material == ShellSurfaceMaterial.frameless) {
          material = resolveEffectiveSurfaceMaterial(
            ShellSurfaceMaterial.inherit,
            style,
          );
        }
        width = math.max(width ?? 420.0, 560.0);
      case KitNcLayout.bottomCard:
        if (material == ShellSurfaceMaterial.frameless) {
          material = resolveEffectiveSurfaceMaterial(
            ShellSurfaceMaterial.inherit,
            style,
          );
        }
        anchor = ShellSurfaceAnchor.bottomTrailing;
        edgeAttachment = ShellEdgeAttachment.none;
        motion = 'springPop';
      case KitNcLayout.sideDrawer:
        if (material == ShellSurfaceMaterial.frameless) {
          material = resolveEffectiveSurfaceMaterial(
            ShellSurfaceMaterial.inherit,
            style,
          );
        }
        anchor = barSide == PanelEdge.left
            ? ShellSurfaceAnchor.leftFullHeight
            : ShellSurfaceAnchor.rightFullHeight;
        edgeAttachment = barSide == PanelEdge.left
            ? ShellEdgeAttachment.leftEdge
            : ShellEdgeAttachment.rightEdge;
        motion = 'edgeSlide';
      case null:
        break;
    }

    switch (look.ncPlacement) {
      case KitNcPlacement.centered:
        anchor = ShellSurfaceAnchor.center;
        edgeAttachment = ShellEdgeAttachment.none;
      case KitNcPlacement.trailing:
        anchor = adaptAnchorForBarSide(ShellSurfaceAnchor.topTrailing, barSide);
      case KitNcPlacement.clock:
        if (anchorRect != null) nearCenterDx = anchorRect.center.dx;
      case KitNcPlacement.sideDrawer:
        anchor = barSide == PanelEdge.left
            ? ShellSurfaceAnchor.leftFullHeight
            : ShellSurfaceAnchor.rightFullHeight;
        edgeAttachment = barSide == PanelEdge.left
            ? ShellEdgeAttachment.leftEdge
            : ShellEdgeAttachment.rightEdge;
      case null:
        break;
    }
  }

  return EffectivePanelLayout(
    anchor: anchor,
    edgeAttachment: edgeAttachment,
    material: material,
    width: width,
    height: height,
    maxHeight: maxHeight,
    motion: motion,
    subpageTransition: subpageTransition,
    useEdgeSlide: motion == 'edgeSlide',
    nearCenterDx: nearCenterDx,
  );
}

Widget wrapDeclarativeMotion({
  required Widget child,
  required Animation<double> animation,
  required ShellSurfaceAnchor anchor,
  required BarCcOpenMotion openMotion,
  required bool fadeOpacity,
}) {
  if (openMotion == BarCcOpenMotion.instant) {
    return child;
  }
  final curve = switch (openMotion) {
    BarCcOpenMotion.softBloom => Curves.easeOutCubic,
    BarCcOpenMotion.cascade => Curves.easeOutQuart,
    BarCcOpenMotion.spring => Curves.easeOutBack,
    BarCcOpenMotion.dissolve || BarCcOpenMotion.instant => Curves.easeOutCubic,
  };
  final progress = CurvedAnimation(parent: animation, curve: curve);
  final animated = AnimatedBuilder(
    animation: progress,
    builder: (context, inner) {
      final t = progress.value;
      final dx = switch (anchor) {
        ShellSurfaceAnchor.leftFullHeight ||
        ShellSurfaceAnchor.leftCenter => (t - 1.0) * 28.0,
        ShellSurfaceAnchor.rightFullHeight ||
        ShellSurfaceAnchor.rightCenter => (1.0 - t) * 28.0,
        _ => 0.0,
      };
      final dy = switch (anchor) {
        ShellSurfaceAnchor.topLeading ||
        ShellSurfaceAnchor.topCenter ||
        ShellSurfaceAnchor.topTrailing => (1.0 - t) * -10.0,
        ShellSurfaceAnchor.bottomLeading ||
        ShellSurfaceAnchor.bottomCenter ||
        ShellSurfaceAnchor.bottomTrailing => (1.0 - t) * 10.0,
        _ => 0.0,
      };
      final scale = switch (openMotion) {
        BarCcOpenMotion.softBloom => 0.94 + 0.06 * t,
        BarCcOpenMotion.cascade => 0.96 + 0.04 * t,
        BarCcOpenMotion.spring => 0.90 + 0.10 * t,
        BarCcOpenMotion.dissolve || BarCcOpenMotion.instant => 1.0,
      };
      Widget out = Transform.translate(offset: Offset(dx, dy), child: inner);
      if (scale != 1.0) {
        out = Transform.scale(
          scale: scale,
          alignment: Alignment.topCenter,
          child: out,
        );
      }
      return out;
    },
    child: child,
  );
  if (!fadeOpacity) return animated;
  return FadeTransition(opacity: progress, child: animated);
}

Widget positionDeclarativeSurface({
  required Widget child,
  required ShellSurfaceAnchor anchor,
  required double width,
  required double? height,
  required double leftPad,
  required double rightPad,
  required double topPad,
  required double bottomPad,
  required double sceneWidth,
  double? nearCenterDx,
}) {
  final sized = SizedBox(width: width, height: height, child: child);
  if (nearCenterDx != null &&
      anchor != ShellSurfaceAnchor.center &&
      anchor != ShellSurfaceAnchor.fullScreen &&
      anchor != ShellSurfaceAnchor.leftFullHeight &&
      anchor != ShellSurfaceAnchor.rightFullHeight) {
    final maxLeft = math.max(leftPad, sceneWidth - rightPad - width);
    final left = (nearCenterDx - width / 2).clamp(leftPad, maxLeft).toDouble();
    final isBottom =
        anchor == ShellSurfaceAnchor.bottomLeading ||
        anchor == ShellSurfaceAnchor.bottomCenter ||
        anchor == ShellSurfaceAnchor.bottomTrailing;
    return Positioned(
      left: left,
      top: isBottom ? null : topPad,
      bottom: isBottom ? bottomPad : null,
      child: sized,
    );
  }
  return switch (anchor) {
    ShellSurfaceAnchor.leftFullHeight => Positioned(
      left: leftPad,
      top: topPad,
      bottom: bottomPad,
      width: width,
      child: child,
    ),
    ShellSurfaceAnchor.rightFullHeight => Positioned(
      right: rightPad,
      top: topPad,
      bottom: bottomPad,
      width: width,
      child: child,
    ),
    ShellSurfaceAnchor.fullScreen => Positioned(
      left: leftPad,
      right: rightPad,
      top: topPad,
      bottom: bottomPad,
      child: child,
    ),
    ShellSurfaceAnchor.topLeading => Positioned(
      left: leftPad,
      top: topPad,
      child: sized,
    ),
    ShellSurfaceAnchor.topCenter => Positioned(
      left: leftPad,
      right: rightPad,
      top: topPad,
      child: Align(alignment: Alignment.topCenter, child: sized),
    ),
    ShellSurfaceAnchor.topTrailing => Positioned(
      right: rightPad,
      top: topPad,
      child: sized,
    ),
    ShellSurfaceAnchor.leftCenter => Positioned(
      left: leftPad,
      top: topPad,
      bottom: bottomPad,
      child: Align(alignment: Alignment.centerLeft, child: sized),
    ),
    ShellSurfaceAnchor.center => Positioned(
      left: leftPad,
      right: rightPad,
      top: topPad,
      bottom: bottomPad,
      child: Align(alignment: Alignment.center, child: sized),
    ),
    ShellSurfaceAnchor.rightCenter => Positioned(
      right: rightPad,
      top: topPad,
      bottom: bottomPad,
      child: Align(alignment: Alignment.centerRight, child: sized),
    ),
    ShellSurfaceAnchor.bottomLeading => Positioned(
      left: leftPad,
      bottom: bottomPad,
      child: sized,
    ),
    ShellSurfaceAnchor.bottomCenter => Positioned(
      left: leftPad,
      right: rightPad,
      bottom: bottomPad,
      child: Align(alignment: Alignment.bottomCenter, child: sized),
    ),
    ShellSurfaceAnchor.bottomTrailing => Positioned(
      right: rightPad,
      bottom: bottomPad,
      child: sized,
    ),
  };
}
