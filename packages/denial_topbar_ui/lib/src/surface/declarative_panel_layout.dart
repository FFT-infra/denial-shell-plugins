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
    required this.ncLayout,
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
  final KitNcLayout ncLayout;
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
          if (anchorRect != null && surface.config['fixedAnchor'] != true) {
            nearCenterDx = anchorRect.center.dx;
          }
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
    final keepFrameless =
        surface.config['preserveFrameless'] == true &&
        material == ShellSurfaceMaterial.frameless;
    final keepFixedAnchor = surface.config['fixedAnchor'] == true;
    if ((kitPanelStyle.value != null || look.panelStyle != null) &&
        look.ncLayout != KitNcLayout.sideDrawer &&
        look.ncLayout != KitNcLayout.bottomCard &&
        look.ncPlacement != KitNcPlacement.sideDrawer) {
      switch (style.panelStyle) {
        case KitPanelStyle.floating:
          material = ShellSurfaceMaterial.frameless;
          edgeAttachment = ShellEdgeAttachment.none;
        case KitPanelStyle.framed:
          if (material == ShellSurfaceMaterial.frameless && !keepFrameless) {
            material = resolveEffectiveSurfaceMaterial(
              ShellSurfaceMaterial.inherit,
              style,
            );
          }
          edgeAttachment = ShellEdgeAttachment.none;
        case KitPanelStyle.anchored:
          if (material == ShellSurfaceMaterial.frameless && !keepFrameless) {
            material = resolveEffectiveSurfaceMaterial(
              ShellSurfaceMaterial.inherit,
              style,
            );
          }
          if (anchorRect != null && !keepFixedAnchor) {
            nearCenterDx = anchorRect.center.dx;
          }
        case KitPanelStyle.attached:
          if (material == ShellSurfaceMaterial.frameless && !keepFrameless) {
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
    switch (look.ncLayout) {
      case KitNcLayout.floatingColumn:
        material = ShellSurfaceMaterial.frameless;
        motion = 'edgeSlide';
      case KitNcLayout.framedPanel:
        if (material == ShellSurfaceMaterial.frameless && !keepFrameless) {
          material = resolveEffectiveSurfaceMaterial(
            ShellSurfaceMaterial.inherit,
            style,
          );
        }
      case KitNcLayout.dualPane:
        if (material == ShellSurfaceMaterial.frameless && !keepFrameless) {
          material = resolveEffectiveSurfaceMaterial(
            ShellSurfaceMaterial.inherit,
            style,
          );
        }
        edgeAttachment = ShellEdgeAttachment.none;
        motion = 'springPop';
        width = math.max(width ?? 420.0, 580.0);
      case KitNcLayout.bottomCard:
        if (material == ShellSurfaceMaterial.frameless && !keepFrameless) {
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

  if (surface.config['anchorToTrigger'] == true && anchorRect != null) {
    nearCenterDx = anchorRect.center.dx;
  }
  final explicitSubTransition = surface.config['subpageTransition'];
  if (explicitSubTransition is String &&
      explicitSubTransition.trim().isNotEmpty) {
    subpageTransition = explicitSubTransition.trim();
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
    ncLayout: style.ncLayout,
  );
}

bool _isNcWidgetNode(KitModNode node) =>
    node.kind == KitModNodeKind.tileGrid ||
    node.atomId == 'nc.widget_card' ||
    node.id.contains('nc_widgets');

/// Adapts a Notification Centre surface for `merged` toggle and `dualPane`
/// side-by-side presentation while staying pure declarative data transformation.
ShellSurfaceSpec adaptNcSurfaceForLayout({
  required ShellSurfaceSpec surface,
  required EffectivePanelLayout layout,
  required bool merged,
}) {
  if (surface.slot != 'notificationPanel' ||
      surface.root.kind != KitModNodeKind.column) {
    return surface;
  }
  final dualPane = merged && layout.ncLayout == KitNcLayout.dualPane;
  if (merged && !dualPane) return surface;

  if (!merged) {
    final filtered = surface.root.children
        .where((c) => !_isNcWidgetNode(c))
        .toList(growable: false);
    return surface.copyWith(
      root: surface.root.copyWith(
        children: List<KitModNode>.unmodifiable(filtered),
      ),
    );
  }

  final widgetNodes = surface.root.children
      .where(_isNcWidgetNode)
      .toList(growable: false);
  final notifNodes = surface.root.children
      .where((c) => !_isNcWidgetNode(c))
      .toList(growable: false);
  if (widgetNodes.isEmpty || notifNodes.isEmpty) return surface;

  final dualRoot = KitModNode(
    id: '${surface.root.id}_dual_row',
    kind: KitModNodeKind.row,
    gap: 14,
    align: 'start',
    children: <KitModNode>[
      KitModNode(
        id: '${surface.root.id}_left_widgets',
        kind: KitModNodeKind.column,
        flex: 5,
        gap: 10,
        align: 'stretch',
        children: List<KitModNode>.unmodifiable(widgetNodes),
      ),
      KitModNode(
        id: '${surface.root.id}_right_notifs',
        kind: KitModNodeKind.column,
        flex: 6,
        gap: 10,
        align: 'stretch',
        children: List<KitModNode>.unmodifiable(notifNodes),
      ),
    ],
  );
  return surface.copyWith(root: dualRoot);
}

Widget wrapDeclarativeMotion({
  required Widget child,
  required Animation<double> animation,
  required ShellSurfaceAnchor anchor,
  required BarCcOpenMotion openMotion,
  required bool fadeOpacity,
  KitPanelEntry panelEntry = KitPanelEntry.grow,
  Size panelBead = const Size(0.94, 0.94),
}) {
  if (openMotion == BarCcOpenMotion.instant) {
    return child;
  }
  final isFluentSlide = panelEntry == KitPanelEntry.slide;
  // Floating Liquid Glass Control Centre in macOS dissolve mode condenses and
  // dissolves purely in place via per-tile KitGlass.condenseOpen without
  // vertical drop or outer scale transforms.
  if (openMotion == BarCcOpenMotion.dissolve &&
      !fadeOpacity &&
      !isFluentSlide) {
    return child;
  }
  final curve = isFluentSlide
      ? const Cubic(0.1, 0.9, 0.2, 1.0)
      : switch (openMotion) {
          BarCcOpenMotion.softBloom => Curves.easeOutCubic,
          BarCcOpenMotion.cascade => Curves.easeOutQuart,
          BarCcOpenMotion.spring => Curves.easeOutBack,
          BarCcOpenMotion.dissolve ||
          BarCcOpenMotion.instant => Curves.easeOutCubic,
        };
  final progress = CurvedAnimation(parent: animation, curve: curve);
  final animated = AnimatedBuilder(
    animation: progress,
    builder: (context, inner) {
      final t = progress.value;
      var dx = switch (anchor) {
        ShellSurfaceAnchor.leftFullHeight ||
        ShellSurfaceAnchor.leftCenter => (t - 1.0) * 28.0,
        ShellSurfaceAnchor.rightFullHeight ||
        ShellSurfaceAnchor.rightCenter => (1.0 - t) * 28.0,
        _ => 0.0,
      };
      var dy = switch (anchor) {
        ShellSurfaceAnchor.topLeading ||
        ShellSurfaceAnchor.topCenter ||
        ShellSurfaceAnchor.topTrailing => (1.0 - t) * -10.0,
        ShellSurfaceAnchor.bottomLeading ||
        ShellSurfaceAnchor.bottomCenter ||
        ShellSurfaceAnchor.bottomTrailing =>
          (1.0 - t) * (isFluentSlide ? 32.0 : 10.0),
        _ => 0.0,
      };
      if (isFluentSlide && dy == 0.0 && dx == 0.0) {
        dy = (1.0 - t) * 24.0;
      }
      final baseScale = switch (openMotion) {
        BarCcOpenMotion.softBloom => 0.94 + 0.06 * t,
        BarCcOpenMotion.cascade => 0.96 + 0.04 * t,
        BarCcOpenMotion.spring => 0.90 + 0.10 * t,
        BarCcOpenMotion.dissolve || BarCcOpenMotion.instant => 1.0,
      };
      final sx = switch (panelEntry) {
        KitPanelEntry.grow =>
          panelBead.width.clamp(0.4, 1.0) +
              (1.0 - panelBead.width.clamp(0.4, 1.0)) * t,
        KitPanelEntry.zoom => 0.86 + 0.14 * t,
        KitPanelEntry.slide => 1.0,
        KitPanelEntry.fade => baseScale,
      };
      final sy = switch (panelEntry) {
        KitPanelEntry.grow =>
          panelBead.height.clamp(0.3, 1.0) +
              (1.0 - panelBead.height.clamp(0.3, 1.0)) * t,
        KitPanelEntry.zoom => 0.86 + 0.14 * t,
        KitPanelEntry.slide => 1.0,
        KitPanelEntry.fade => baseScale,
      };
      Widget out = Transform.translate(offset: Offset(dx, dy), child: inner);
      if ((sx - 1.0).abs() > 0.001 || (sy - 1.0).abs() > 0.001) {
        final pivot = switch (anchor) {
          ShellSurfaceAnchor.topLeading => Alignment.topLeft,
          ShellSurfaceAnchor.topTrailing => Alignment.topRight,
          ShellSurfaceAnchor.bottomLeading => Alignment.bottomLeft,
          ShellSurfaceAnchor.bottomCenter => Alignment.bottomCenter,
          ShellSurfaceAnchor.bottomTrailing => Alignment.bottomRight,
          ShellSurfaceAnchor.leftCenter ||
          ShellSurfaceAnchor.leftFullHeight => Alignment.centerLeft,
          ShellSurfaceAnchor.rightCenter ||
          ShellSurfaceAnchor.rightFullHeight => Alignment.centerRight,
          ShellSurfaceAnchor.center ||
          ShellSurfaceAnchor.fullScreen => Alignment.center,
          ShellSurfaceAnchor.topCenter => Alignment.topCenter,
        };
        out = Transform(
          transform: Matrix4.diagonal3Values(sx, sy, 1.0),
          alignment: pivot,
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
  Key? key,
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
      key: key,
      left: left,
      top: isBottom ? null : topPad,
      bottom: isBottom ? bottomPad : null,
      child: sized,
    );
  }
  return switch (anchor) {
    ShellSurfaceAnchor.leftFullHeight => Positioned(
      key: key,
      left: leftPad,
      top: topPad,
      bottom: bottomPad,
      width: width,
      child: child,
    ),
    ShellSurfaceAnchor.rightFullHeight => Positioned(
      key: key,
      right: rightPad,
      top: topPad,
      bottom: bottomPad,
      width: width,
      child: child,
    ),
    ShellSurfaceAnchor.fullScreen => Positioned(
      key: key,
      left: leftPad,
      right: rightPad,
      top: topPad,
      bottom: bottomPad,
      child: child,
    ),
    ShellSurfaceAnchor.topLeading => Positioned(
      key: key,
      left: leftPad,
      top: topPad,
      child: sized,
    ),
    ShellSurfaceAnchor.topCenter => Positioned(
      key: key,
      left: leftPad,
      right: rightPad,
      top: topPad,
      child: Align(alignment: Alignment.topCenter, child: sized),
    ),
    ShellSurfaceAnchor.topTrailing => Positioned(
      key: key,
      right: rightPad,
      top: topPad,
      child: sized,
    ),
    ShellSurfaceAnchor.leftCenter => Positioned(
      key: key,
      left: leftPad,
      top: topPad,
      bottom: bottomPad,
      child: Align(alignment: Alignment.centerLeft, child: sized),
    ),
    ShellSurfaceAnchor.center => Positioned(
      key: key,
      left: leftPad,
      right: rightPad,
      top: topPad,
      bottom: bottomPad,
      child: Align(alignment: Alignment.center, child: sized),
    ),
    ShellSurfaceAnchor.rightCenter => Positioned(
      key: key,
      right: rightPad,
      top: topPad,
      bottom: bottomPad,
      child: Align(alignment: Alignment.centerRight, child: sized),
    ),
    ShellSurfaceAnchor.bottomLeading => Positioned(
      key: key,
      left: leftPad,
      bottom: bottomPad,
      child: sized,
    ),
    ShellSurfaceAnchor.bottomCenter => Positioned(
      key: key,
      left: leftPad,
      right: rightPad,
      bottom: bottomPad,
      child: Align(alignment: Alignment.bottomCenter, child: sized),
    ),
    ShellSurfaceAnchor.bottomTrailing => Positioned(
      key: key,
      right: rightPad,
      bottom: bottomPad,
      child: sized,
    ),
  };
}

/// Computes the screen-space outer edge buffer rectangle around a floating
/// panel's visible face (matching real macOS Control Centre's 64pt NSPanel
/// hit-test dead zone on normal/large displays), clamped away from whichever
/// screen edge hosts the active bar and gracefully capped on compact displays
/// (e.g. 1280x720 / 1366x768) so the dead zone never swallows the remaining
/// dismissible desktop strip outside the panel.
Rect resolveOutsideEdgeBufferRect({
  required Rect faceScreenRect,
  required double bufferPx,
  required double scale,
  required Offset outputOrigin,
  required Size outputSize,
  required PanelEdge barSide,
  required double barExtent,
}) {
  final desired = bufferPx * scale;
  final outLeft = outputOrigin.dx;
  final outTop = outputOrigin.dy;
  final outRight = outLeft + outputSize.width * scale;
  final outBottom = outTop + outputSize.height * scale;
  final barScaled = barExtent * scale;

  // On open desktop sides wider than `desired`, never consume more than 25% of
  // the remaining space between the panel face and the screen edge. Narrow
  // anchor-edge gaps (<= desired, such as the 12px right inset on macOS CC)
  // keep full `desired` so edge micro-misses stay absorbed just like macOS.
  double capSide(double remaining) {
    if (remaining <= desired) return desired;
    return math.min(desired, remaining * 0.25);
  }

  final leftBuf = capSide(math.max(0.0, faceScreenRect.left - outLeft));
  final topBuf = capSide(math.max(0.0, faceScreenRect.top - outTop));
  final rightBuf = capSide(math.max(0.0, outRight - faceScreenRect.right));
  final bottomBuf = capSide(math.max(0.0, outBottom - faceScreenRect.bottom));

  final rawLeft = faceScreenRect.left - leftBuf;
  final rawTop = faceScreenRect.top - topBuf;
  final rawRight = faceScreenRect.right + rightBuf;
  final rawBottom = faceScreenRect.bottom + bottomBuf;

  final left = barSide == PanelEdge.left
      ? math.max(rawLeft, outLeft + barScaled)
      : rawLeft;
  final top = barSide == PanelEdge.top
      ? math.max(rawTop, outTop + barScaled)
      : rawTop;
  final right = barSide == PanelEdge.right
      ? math.min(rawRight, outRight - barScaled)
      : rawRight;
  final bottom = barSide == PanelEdge.bottom
      ? math.min(rawBottom, outBottom - barScaled)
      : rawBottom;
  return Rect.fromLTRB(left, top, right, bottom);
}

const Set<String> _selfHeadedShellSubpageAtoms = <String>{
  'caffeine.panel',
  'timer.panel',
  'clipboard.feed',
  'input.touchpad',
  'shortcuts.list',
  'vitals.monitor',
  'wifi.header',
  'bluetooth.header',
  'audio.master',
  'display.brightness',
  'battery.summary',
  'power.profiles',
  'media.header',
  'focus.panel',
};

/// Returns true when [sub] renders its own integrated title + back button
/// (preventing duplicate outer/inner back bars on native detail subpages).
bool isSelfHeadedShellSubpage(ShellPanelSubpageSpec sub) {
  bool checkNode(KitModNode node, int depth) {
    if (depth > 3) return false;
    if (node.kind == KitModNodeKind.atom) {
      final id = node.atomId;
      return id.endsWith('.subpage') ||
          _selfHeadedShellSubpageAtoms.contains(id);
    }
    if (node.children.isEmpty) return false;
    return checkNode(node.children.first, depth + 1);
  }

  return checkNode(sub.root, 0);
}
