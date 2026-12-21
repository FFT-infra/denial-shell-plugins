/// Pure-Dart multi-instance `ShellManifest` v1 schema and external runtime
/// state store for declarative shell surfaces (bars, docks, panels, drawers,
/// islands, desktop layers, OSDs, and screen corners).
///
/// Kept 100% pure-data and JSON-serializable (zero Flutter callbacks or Widget
/// references) so native plugins, user `~/.config/denial/` manifests, and
/// future QuickJS / Luau script layers share one clean contract.
library;

import 'dart:math' as math;

export 'shell_screen_frame.dart';



/// Semantic role of a declarative surface instance inside a [ShellManifest].
enum ShellSurfaceRole {
  bar,
  dock,
  panel,
  drawer,
  island,
  desktopLayer,
  osd,
  screenCorners;

  static ShellSurfaceRole parse(Object? raw) {
    if (raw is String) {
      for (final v in values) {
        if (v.name == raw) return v;
      }
    }
    return ShellSurfaceRole.panel;
  }

  /// Default compositor layer aligned with Denial `0.6.14` `ShellSurfaceLayer`.
  ShellSurfaceLayerSpec get defaultLayer => switch (this) {
    ShellSurfaceRole.desktopLayer => ShellSurfaceLayerSpec.desktop,
    ShellSurfaceRole.panel ||
    ShellSurfaceRole.drawer ||
    ShellSurfaceRole.osd => ShellSurfaceLayerSpec.overlay,
    ShellSurfaceRole.bar ||
    ShellSurfaceRole.dock ||
    ShellSurfaceRole.island ||
    ShellSurfaceRole.screenCorners => ShellSurfaceLayerSpec.aboveWindows,
  };
}

/// Target compositor layer aligned with Denial `0.6.14` (`desktop`,
/// `desktopControls`, `aboveWindows`) plus `overlay` (`showKitLayer`).
enum ShellSurfaceLayerSpec {
  desktop,
  desktopControls,
  aboveWindows,
  overlay;

  static ShellSurfaceLayerSpec parse(
    Object? raw, {
    ShellSurfaceLayerSpec fallback = ShellSurfaceLayerSpec.overlay,
  }) {
    if (raw is String) {
      for (final v in values) {
        if (v.name == raw) return v;
      }
    }
    return fallback;
  }
}

/// Screen anchor determining how an `anchor`-mode surface positions itself.
enum ShellSurfaceAnchor {
  topLeading,
  topCenter,
  topTrailing,
  bottomLeading,
  bottomCenter,
  bottomTrailing,
  leftFullHeight,
  rightFullHeight,
  leftCenter,
  rightCenter,
  center,
  fullScreen;

  static ShellSurfaceAnchor parse(Object? raw) {
    if (raw is String) {
      for (final v in values) {
        if (v.name == raw) return v;
      }
    }
    return ShellSurfaceAnchor.topTrailing;
  }
}

/// Visual backdrop material requested by a surface instance.
enum ShellSurfaceMaterial {
  inherit,
  liquidGlass,
  blur,
  solid,
  translucent,
  frameless,
  wallpaperAdaptive;

  static ShellSurfaceMaterial parse(Object? raw) {
    if (raw is String) {
      for (final v in values) {
        if (v.name == raw) return v;
      }
    }
    return ShellSurfaceMaterial.inherit;
  }
}

/// Optional screen-edge flush/concave attachment for a surface.
enum ShellEdgeAttachment {
  none,
  topEdge,
  bottomEdge,
  leftEdge,
  rightEdge;

  static ShellEdgeAttachment parse(Object? raw) {
    if (raw is String) {
      for (final v in values) {
        if (v.name == raw) return v;
      }
    }
    return ShellEdgeAttachment.none;
  }
}

/// Multi-monitor output selection scope for a surface or `ScreenCorners`.
enum ShellOutputScope {
  all,
  primary,
  active,
  include,
  exclude;

  static ShellOutputScope parse(Object? raw) {
    if (raw is String) {
      for (final v in values) {
        if (v.name == raw) return v;
      }
    }
    return ShellOutputScope.all;
  }
}

/// Coordinate placement model for a [ShellSurfaceSpec].
enum ShellPlacementMode {
  edge,
  anchor,
  relative;

  static ShellPlacementMode parse(Object? raw) {
    if (raw is String) {
      for (final v in values) {
        if (v.name == raw) return v;
      }
    }
    return ShellPlacementMode.anchor;
  }
}

/// Physical output edge for `edge`-mode surfaces and work-area reservations.
enum ShellSurfaceEdge {
  top,
  bottom,
  left,
  right;

  bool get isHorizontal =>
      this == ShellSurfaceEdge.top || this == ShellSurfaceEdge.bottom;

  static ShellSurfaceEdge parse(Object? raw) {
    if (raw is String) {
      for (final v in values) {
        if (v.name == raw) return v;
      }
    }
    return ShellSurfaceEdge.top;
  }
}

/// Length policy along an edge strip (`full`, `content`, or `percent`).
enum ShellSurfaceLengthMode {
  full,
  content,
  percent;

  static ShellSurfaceLengthMode parse(Object? raw) {
    if (raw is String) {
      for (final v in values) {
        if (v.name == raw) return v;
      }
    }
    return ShellSurfaceLengthMode.full;
  }
}

/// Reference coordinate box for `relative`-mode placement.
enum ShellCoordSpace {
  workArea,
  output;

  static ShellCoordSpace parse(Object? raw) {
    if (raw is String) {
      for (final v in values) {
        if (v.name == raw) return v;
      }
    }
    return ShellCoordSpace.workArea;
  }
}

/// How multiple reserving surfaces on the same `(output, edge)` combine.
enum ShellWorkAreaStackMode {
  stack,
  max;

  static ShellWorkAreaStackMode parse(Object? raw) {
    if (raw is String) {
      for (final v in values) {
        if (v.name == raw) return v;
      }
    }
    return ShellWorkAreaStackMode.stack;
  }
}

/// Per-instance auto-hide policy replacing global bar/dock singletons.
enum ShellAutoHideMode {
  never,
  always,
  smart,
  dodge;

  static ShellAutoHideMode parse(Object? raw) {
    if (raw is bool) {
      return raw ? ShellAutoHideMode.always : ShellAutoHideMode.never;
    }
    if (raw is String) {
      for (final v in values) {
        if (v.name == raw) return v;
      }
    }
    return ShellAutoHideMode.never;
  }
}

/// Pure-Dart rectangle in logical display units (zero `dart:ui` import).
class ShellRect {
  const ShellRect({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  final double left;
  final double top;
  final double width;
  final double height;

  double get right => left + width;
  double get bottom => top + height;
}

/// Pure-data edge insets in logical pixels.
class ShellSurfaceInsets {
  const ShellSurfaceInsets({
    this.top = 0,
    this.right = 0,
    this.bottom = 0,
    this.left = 0,
  });

  const ShellSurfaceInsets.all(double value)
    : top = value,
      right = value,
      bottom = value,
      left = value;

  final double top;
  final double right;
  final double bottom;
  final double left;

  Map<String, Object?> toJson() => <String, Object?>{
    'top': top,
    'right': right,
    'bottom': bottom,
    'left': left,
  };

  static ShellSurfaceInsets fromJson(Object? raw) {
    if (raw is! Map) return const ShellSurfaceInsets();
    double read(String key) => (raw[key] as num?)?.toDouble() ?? 0;
    return ShellSurfaceInsets(
      top: read('top'),
      right: read('right'),
      bottom: read('bottom'),
      left: read('left'),
    );
  }
}

/// Multi-monitor output selector replacing scattered monitor override tables.
class ShellOutputSelector {
  const ShellOutputSelector({
    this.scope = ShellOutputScope.all,
    this.names = const <String>[],
    this.showOnLastDisplay = false,
    this.hideOnLastDisplay = false,
  });

  final ShellOutputScope scope;
  final List<String> names;
  final bool showOnLastDisplay;
  final bool hideOnLastDisplay;

  /// Pure-Dart match evaluation for a single output. Always excludes
  /// `inputOnly == true` virtual outputs.
  bool matches({
    required String outputName,
    required bool isPrimary,
    required bool isActive,
    bool inputOnly = false,
    int totalOutputCount = 1,
  }) {
    if (inputOnly) return false;
    final isSingleDisplay = totalOutputCount <= 1;
    if (isSingleDisplay && hideOnLastDisplay) return false;
    if (isSingleDisplay && showOnLastDisplay) return true;
    return switch (scope) {
      ShellOutputScope.all => true,
      ShellOutputScope.primary => isPrimary,
      ShellOutputScope.active => isActive,
      ShellOutputScope.include => names.contains(outputName),
      ShellOutputScope.exclude => !names.contains(outputName),
    };
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'scope': scope.name,
    if (names.isNotEmpty) 'names': names,
    if (showOnLastDisplay) 'showOnLastDisplay': true,
    if (hideOnLastDisplay) 'hideOnLastDisplay': true,
  };

  static ShellOutputSelector fromJson(Object? raw) {
    if (raw is! Map) return const ShellOutputSelector();
    final rawNames = raw['names'];
    final parsedNames = <String>[
      if (rawNames is List)
        for (final item in rawNames)
          if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
    return ShellOutputSelector(
      scope: ShellOutputScope.parse(raw['scope']),
      names: List<String>.unmodifiable(parsedNames),
      showOnLastDisplay: raw['showOnLastDisplay'] == true,
      hideOnLastDisplay: raw['hideOnLastDisplay'] == true,
    );
  }
}

/// Pure-data inner-rounded screen bezel overlay specification.
class ShellScreenCornersSpec {
  const ShellScreenCornersSpec({
    this.enabled = false,
    this.radius = 16,
    this.colorArgb = 0xff000000,
    this.opacity = 1.0,
    this.outputs = const ShellOutputSelector(),
  });

  final bool enabled;
  final double radius;
  final int colorArgb;
  final double opacity;
  final ShellOutputSelector outputs;

  Map<String, Object?> toJson() => <String, Object?>{
    'enabled': enabled,
    'radius': radius,
    'colorArgb': colorArgb,
    'opacity': opacity,
    'outputs': outputs.toJson(),
  };

  static ShellScreenCornersSpec fromJson(Object? raw) {
    if (raw is! Map) return const ShellScreenCornersSpec();
    return ShellScreenCornersSpec(
      enabled: raw['enabled'] == true,
      radius: ((raw['radius'] as num?)?.toDouble() ?? 16).clamp(0, 64),
      colorArgb: (raw['colorArgb'] as num?)?.toInt() ?? 0xff000000,
      opacity: ((raw['opacity'] as num?)?.toDouble() ?? 1.0).clamp(0.0, 1.0),
      outputs: ShellOutputSelector.fromJson(raw['outputs']),
    );
  }
}

/// Unified 3-mode surface placement (`edge` / `anchor` / `relative`).
class ShellSurfacePlacementSpec {
  const ShellSurfacePlacementSpec({
    this.mode = ShellPlacementMode.anchor,
    this.edge = ShellSurfaceEdge.top,
    this.order = 0,
    this.thickness = 32,
    this.reserveThickness,
    this.lengthMode = ShellSurfaceLengthMode.full,
    this.lengthPercent = 100,
    this.align = 'center',
    this.anchor = ShellSurfaceAnchor.topTrailing,
    this.anchorToTrigger = false,
    this.xNorm = 0.5,
    this.yNorm = 0.5,
    this.pivotX = 0.5,
    this.pivotY = 0.5,
    this.offsetX = 0,
    this.offsetY = 0,
    this.coordSpace = ShellCoordSpace.workArea,
    this.clampToBounds = true,
    this.width,
    this.height,
    this.maxWidth,
    this.maxHeight,
    this.insets = const ShellSurfaceInsets(),
  });

  const ShellSurfacePlacementSpec.edge({
    required this.edge,
    this.order = 0,
    this.thickness = 32,
    this.reserveThickness,
    this.lengthMode = ShellSurfaceLengthMode.full,
    this.lengthPercent = 100,
    this.align = 'center',
    this.insets = const ShellSurfaceInsets(),
    this.width,
    this.height,
    this.maxWidth,
    this.maxHeight,
  }) : mode = ShellPlacementMode.edge,
       anchor = ShellSurfaceAnchor.topLeading,
       anchorToTrigger = false,
       xNorm = 0.5,
       yNorm = 0.5,
       pivotX = 0.5,
       pivotY = 0.5,
       offsetX = 0,
       offsetY = 0,
       coordSpace = ShellCoordSpace.output,
       clampToBounds = true;

  const ShellSurfacePlacementSpec.anchor({
    required this.anchor,
    this.anchorToTrigger = false,
    this.width,
    this.height,
    this.maxWidth,
    this.maxHeight,
    this.insets = const ShellSurfaceInsets(),
  }) : mode = ShellPlacementMode.anchor,
       edge = ShellSurfaceEdge.top,
       order = 0,
       thickness = 32,
       reserveThickness = null,
       lengthMode = ShellSurfaceLengthMode.full,
       lengthPercent = 100,
       align = 'center',
       xNorm = 0.5,
       yNorm = 0.5,
       pivotX = 0.5,
       pivotY = 0.5,
       offsetX = 0,
       offsetY = 0,
       coordSpace = ShellCoordSpace.workArea,
       clampToBounds = true;

  const ShellSurfacePlacementSpec.relative({
    required this.xNorm,
    required this.yNorm,
    this.pivotX = 0.5,
    this.pivotY = 0.5,
    this.offsetX = 0,
    this.offsetY = 0,
    this.coordSpace = ShellCoordSpace.workArea,
    this.clampToBounds = true,
    this.width,
    this.height,
    this.maxWidth,
    this.maxHeight,
    this.insets = const ShellSurfaceInsets(),
  }) : mode = ShellPlacementMode.relative,
       edge = ShellSurfaceEdge.top,
       order = 0,
       thickness = 32,
       reserveThickness = null,
       lengthMode = ShellSurfaceLengthMode.content,
       lengthPercent = 100,
       align = 'center',
       anchor = ShellSurfaceAnchor.center,
       anchorToTrigger = false;

  final ShellPlacementMode mode;
  final ShellSurfaceEdge edge;
  final int order;
  final double thickness;

  /// Optional work-area reservation thickness decoupled from visual [thickness],
  /// allowing elements such as a protruding Start orb to extend past the
  /// reserved edge band without leaving a gap under maximized windows.
  final double? reserveThickness;
  final ShellSurfaceLengthMode lengthMode;
  final double lengthPercent;
  final String align;
  final ShellSurfaceAnchor anchor;
  final bool anchorToTrigger;
  final double xNorm;
  final double yNorm;
  final double pivotX;
  final double pivotY;
  final double offsetX;
  final double offsetY;
  final ShellCoordSpace coordSpace;
  final bool clampToBounds;
  final double? width;
  final double? height;
  final double? maxWidth;
  final double? maxHeight;
  final ShellSurfaceInsets insets;

  /// Resolves a resolution-independent rectangle in logical display space
  /// using the v1 normalized-pivot formula and optional bounds clamping.
  ShellRect resolveRelativeRect({
    required ShellRect base,
    required double contentWidth,
    required double contentHeight,
  }) {
    final safeW = math.max(
      1.0,
      maxWidth != null ? math.min(contentWidth, maxWidth!) : contentWidth,
    );
    final safeH = math.max(
      1.0,
      maxHeight != null ? math.min(contentHeight, maxHeight!) : contentHeight,
    );
    final rawLeft = base.left + base.width * xNorm - safeW * pivotX + offsetX;
    final rawTop = base.top + base.height * yNorm - safeH * pivotY + offsetY;
    if (!clampToBounds) {
      return ShellRect(left: rawLeft, top: rawTop, width: safeW, height: safeH);
    }
    final minLeft = base.left + insets.left;
    final maxLeft = math.max(minLeft, base.right - insets.right - safeW);
    final minTop = base.top + insets.top;
    final maxTop = math.max(minTop, base.bottom - insets.bottom - safeH);
    return ShellRect(
      left: rawLeft.clamp(minLeft, maxLeft),
      top: rawTop.clamp(minTop, maxTop),
      width: safeW,
      height: safeH,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'mode': mode.name,
    if (mode == ShellPlacementMode.edge) ...<String, Object?>{
      'edge': edge.name,
      'order': order,
      'thickness': thickness,
      if (reserveThickness != null) 'reserveThickness': reserveThickness,
      'lengthMode': lengthMode.name,
      'lengthPercent': lengthPercent,
      'align': align,
    },
    if (mode == ShellPlacementMode.anchor) ...<String, Object?>{
      'anchor': anchor.name,
      if (anchorToTrigger) 'anchorToTrigger': true,
    },
    if (mode == ShellPlacementMode.relative) ...<String, Object?>{
      'xNorm': xNorm,
      'yNorm': yNorm,
      'pivotX': pivotX,
      'pivotY': pivotY,
      if (offsetX != 0) 'offsetX': offsetX,
      if (offsetY != 0) 'offsetY': offsetY,
      'coordSpace': coordSpace.name,
      'clampToBounds': clampToBounds,
    },
    if (width != null) 'width': width,
    if (height != null) 'height': height,
    if (maxWidth != null) 'maxWidth': maxWidth,
    if (maxHeight != null) 'maxHeight': maxHeight,
    'insets': insets.toJson(),
  };

  static ShellSurfacePlacementSpec fromJson(Object? raw) {
    if (raw is! Map) return const ShellSurfacePlacementSpec();
    double? numOpt(String key) {
      final v = raw[key];
      return v is num && v.isFinite ? v.toDouble() : null;
    }

    return ShellSurfacePlacementSpec(
      mode: ShellPlacementMode.parse(raw['mode']),
      edge: ShellSurfaceEdge.parse(raw['edge']),
      order: (raw['order'] as num?)?.round() ?? 0,
      thickness: (numOpt('thickness') ?? 32).clamp(1, 512),
      reserveThickness: numOpt('reserveThickness')?.clamp(0, 512).toDouble(),
      lengthMode: ShellSurfaceLengthMode.parse(raw['lengthMode']),
      lengthPercent: (numOpt('lengthPercent') ?? 100).clamp(10, 100),
      align: raw['align'] is String ? raw['align'] as String : 'center',
      anchor: ShellSurfaceAnchor.parse(raw['anchor']),
      anchorToTrigger: raw['anchorToTrigger'] == true,
      xNorm: (numOpt('xNorm') ?? 0.5).clamp(0.0, 1.0),
      yNorm: (numOpt('yNorm') ?? 0.5).clamp(0.0, 1.0),
      pivotX: (numOpt('pivotX') ?? 0.5).clamp(0.0, 1.0),
      pivotY: (numOpt('pivotY') ?? 0.5).clamp(0.0, 1.0),
      offsetX: numOpt('offsetX') ?? 0,
      offsetY: numOpt('offsetY') ?? 0,
      coordSpace: ShellCoordSpace.parse(raw['coordSpace']),
      clampToBounds: raw['clampToBounds'] != false,
      width: numOpt('width'),
      height: numOpt('height'),
      maxWidth: numOpt('maxWidth'),
      maxHeight: numOpt('maxHeight'),
      insets: ShellSurfaceInsets.fromJson(raw['insets']),
    );
  }
}

/// Per-instance visibility, reservation, and interaction lifecycle rules.
class ShellSurfaceLifecycleSpec {
  const ShellSurfaceLifecycleSpec({
    this.reserveWorkArea = false,
    this.workAreaStackMode = ShellWorkAreaStackMode.stack,
    this.autoHide = ShellAutoHideMode.never,
    this.hideOnFullscreen = true,
    this.showInOverview = true,
    this.showOnDesktop = true,
    this.occupiesDesktop = false,
    this.clickThrough = false,
    this.dismissOnOutsideTap = true,
  });

  final bool reserveWorkArea;
  final ShellWorkAreaStackMode workAreaStackMode;
  final ShellAutoHideMode autoHide;
  final bool hideOnFullscreen;
  final bool showInOverview;
  final bool showOnDesktop;
  final bool occupiesDesktop;
  final bool clickThrough;
  final bool dismissOnOutsideTap;

  Map<String, Object?> toJson() => <String, Object?>{
    'reserveWorkArea': reserveWorkArea,
    'workAreaStackMode': workAreaStackMode.name,
    'autoHide': autoHide.name,
    'hideOnFullscreen': hideOnFullscreen,
    'showInOverview': showInOverview,
    'showOnDesktop': showOnDesktop,
    'occupiesDesktop': occupiesDesktop,
    'clickThrough': clickThrough,
    'dismissOnOutsideTap': dismissOnOutsideTap,
  };

  static ShellSurfaceLifecycleSpec fromJson(Object? raw) {
    if (raw is! Map) return const ShellSurfaceLifecycleSpec();
    return ShellSurfaceLifecycleSpec(
      reserveWorkArea: raw['reserveWorkArea'] == true,
      workAreaStackMode: ShellWorkAreaStackMode.parse(raw['workAreaStackMode']),
      autoHide: ShellAutoHideMode.parse(raw['autoHide']),
      hideOnFullscreen: raw['hideOnFullscreen'] != false,
      showInOverview: raw['showInOverview'] != false,
      showOnDesktop: raw['showOnDesktop'] != false,
      occupiesDesktop: raw['occupiesDesktop'] == true,
      clickThrough: raw['clickThrough'] == true,
      dismissOnOutsideTap: raw['dismissOnOutsideTap'] != false,
    );
  }
}

/// Per-instance chrome, material, corner geometry, and motion specification.
class ShellSurfaceChromeSpec {
  const ShellSurfaceChromeSpec({
    this.material = ShellSurfaceMaterial.inherit,
    this.cornerRadius = 18,
    this.concaveRadius = 0,
    this.padding = 14,
    this.edgeAttachment = ShellEdgeAttachment.none,
    this.scrimOpacity = 0.0,
    this.motion = 'subtle',
  });

  final ShellSurfaceMaterial material;
  final double cornerRadius;

  /// Optional inward concave fillet radius (`0..48` px) connecting an
  /// edge-attached surface seamlessly into the screen border or parent bar.
  final double concaveRadius;
  final double padding;
  final ShellEdgeAttachment edgeAttachment;
  final double scrimOpacity;
  final String motion;

  Map<String, Object?> toJson() => <String, Object?>{
    'material': material.name,
    'cornerRadius': cornerRadius,
    if (concaveRadius > 0) 'concaveRadius': concaveRadius,
    'padding': padding,
    'edgeAttachment': edgeAttachment.name,
    'scrimOpacity': scrimOpacity,
    'motion': motion,
  };

  static ShellSurfaceChromeSpec fromJson(Object? raw) {
    if (raw is! Map) return const ShellSurfaceChromeSpec();
    return ShellSurfaceChromeSpec(
      material: ShellSurfaceMaterial.parse(raw['material']),
      cornerRadius: ((raw['cornerRadius'] as num?)?.toDouble() ?? 18).clamp(
        0,
        128,
      ),
      concaveRadius: ((raw['concaveRadius'] as num?)?.toDouble() ?? 0).clamp(
        0,
        48,
      ),
      padding: ((raw['padding'] as num?)?.toDouble() ?? 14).clamp(0, 128),
      edgeAttachment: ShellEdgeAttachment.parse(raw['edgeAttachment']),
      scrimOpacity: ((raw['scrimOpacity'] as num?)?.toDouble() ?? 0.0).clamp(
        0.0,
        0.85,
      ),
      motion: raw['motion'] is String ? raw['motion'] as String : 'subtle',
    );
  }
}

/// Pure-Dart resolver for the effective screen edge of a `bar.strip` surface.
///
/// - Secondary bars (`!isPrimaryBar`) always follow [surfaceEdge].
/// - Active custom/JS shell overrides (`isOverrideActive`) always honor
///   [surfaceEdge] so cloned or scripted shells immediately move `bar.strip`
///   to `top`/`bottom`/`left`/`right`.
/// - Otherwise returns `null` when [hostHidden] is true, honors an explicit
///   user [configuredEdge], then any non-top manifest [surfaceEdge], and
///   finally [hostEdge].
ShellSurfaceEdge? resolvePrimaryBarEdge({
  required ShellSurfaceEdge? surfaceEdge,
  required bool isPrimaryBar,
  required bool isOverrideActive,
  required ShellSurfaceEdge? configuredEdge,
  required ShellSurfaceEdge? hostEdge,
  required bool hostHidden,
}) {
  if (!isPrimaryBar && surfaceEdge != null) return surfaceEdge;
  if (isOverrideActive && surfaceEdge != null) return surfaceEdge;
  if (hostHidden) return null;
  if (configuredEdge != null) return configuredEdge;
  if (surfaceEdge != null && surfaceEdge != ShellSurfaceEdge.top) {
    return surfaceEdge;
  }
  return hostEdge ?? surfaceEdge ?? ShellSurfaceEdge.top;
}


