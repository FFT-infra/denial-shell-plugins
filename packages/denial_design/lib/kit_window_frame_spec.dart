/// Pure-Dart visual, geometry, and interaction specification for unified
/// data-driven `ShellWindowFrame` window chrome.
///
/// Built-in presets (`macos`, `windows`, `omarchy`, `capsule`, `material`) and
/// external desktop packs (such as Windows 7 Aero or Windows XP Luna) all drive
/// `ShellPersonaWindowFrame` exclusively through [KitWindowFrameSpec] data,
/// with zero hardcoded preset branching in the renderer.
///
/// Kept strictly free of Flutter imports so unit tests execute under `dart`.
library;

import 'dart:math' as math;

import 'kit_panel_style.dart' show KitShellArchetype;

/// Legacy 3-way structural chrome style retained only for migration helpers.
enum KitWindowFrameStyle {
  macos,
  windows,
  omarchy,
}

/// Which side of the title bar houses the window caption buttons.
enum KitWindowCaptionSide {
  left,
  right;

  static KitWindowCaptionSide parse(
    Object? raw, {
    KitWindowCaptionSide fallback = KitWindowCaptionSide.right,
  }) {
    if (raw is String) {
      for (final item in values) {
        if (item.name == raw) return item;
      }
    }
    return fallback;
  }
}

/// Horizontal alignment of the title text inside the title bar.
enum KitWindowTitleAlign {
  left,
  center,
  right;

  static KitWindowTitleAlign parse(
    Object? raw, {
    KitWindowTitleAlign fallback = KitWindowTitleAlign.left,
  }) {
    if (raw is String) {
      for (final item in values) {
        if (item.name == raw) return item;
      }
    }
    return fallback;
  }
}

/// Visual geometry and paint pipeline for caption buttons.
enum KitWindowButtonStyle {
  /// Circular macOS traffic lights with optional group-hover glyphs.
  trafficLights,

  /// Full-height flat Windows 11 Fluent buttons.
  fluent,

  /// Classic 3D beveled glossy buttons (Windows XP Luna / retro desktop packs).
  bevel,

  /// Top-anchored translucent glass buttons with glow hover (Windows 7 Aero).
  aero,

  /// Compact sharp/rounded monochrome buttons (Omarchy / Capsule / Material).
  compact;

  static KitWindowButtonStyle parse(
    Object? raw, {
    KitWindowButtonStyle fallback = KitWindowButtonStyle.compact,
  }) {
    if (raw is String) {
      for (final item in values) {
        if (item.name == raw) return item;
      }
    }
    return fallback;
  }
}

/// Semantic window action assigned to one caption button slot.
enum KitWindowButtonKind {
  close,
  minimize,
  maximize;

  static KitWindowButtonKind? tryParse(Object? raw) {
    if (raw is! String) return null;
    for (final item in values) {
      if (item.name == raw) return item;
    }
    return null;
  }
}

/// Background fill pipeline for the window title bar and frame edges.
enum KitWindowFrameMaterial {
  /// Single solid/translucent color fill.
  solid,

  /// Multi-stop linear gradient fill (e.g. Windows XP Luna glossy blue bar).
  gradient,

  /// Translucent glass fill with diagonal specular gloss bands and inner bevel
  /// highlight (e.g. Windows 7 Aero).
  aeroGlass;

  static KitWindowFrameMaterial parse(
    Object? raw, {
    KitWindowFrameMaterial fallback = KitWindowFrameMaterial.solid,
  }) {
    if (raw is String) {
      for (final item in values) {
        if (item.name == raw) return item;
      }
    }
    return fallback;
  }
}

int? _parseArgb(Object? raw) {
  if (raw is int) return raw & 0xFFFFFFFF;
  if (raw is String) {
    final s = raw.trim().replaceFirst('#', '').replaceFirst('0x', '');
    if (s.length == 6) {
      final rgb = int.tryParse(s, radix: 16);
      if (rgb != null) return 0xFF000000 | rgb;
    } else if (s.length == 8) {
      final argb = int.tryParse(s, radix: 16);
      if (argb != null) return argb & 0xFFFFFFFF;
    }
  }
  return null;
}

String _formatArgb(int argb) =>
    '#${(argb & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0').toUpperCase()}';

double _clampDouble(Object? raw, double min, double max, double fallback) {
  if (raw is! num || !raw.isFinite) return fallback;
  return raw.toDouble().clamp(min, max).toDouble();
}

int _clampInt(Object? raw, int min, int max, int fallback) {
  if (raw is! num || !raw.isFinite) return fallback;
  return raw.round().clamp(min, max);
}

/// Pure-Dart multi-stop linear gradient specification for title bars & borders.
class KitWindowFrameGradient {
  const KitWindowFrameGradient({
    required this.colors,
    this.stops,
    this.angleDeg = 90.0,
  });

  /// ARGB color stops (minimum 2 colors when rendered).
  final List<int> colors;

  /// Optional normalized positions in `[0.0, 1.0]`, matching [colors.length].
  final List<double>? stops;

  /// Linear angle in degrees (`0` = left->right, `90` = top->bottom).
  final double angleDeg;

  Map<String, Object?> toJson() => <String, Object?>{
    'colors': <String>[for (final c in colors) _formatArgb(c)],
    if (stops != null) 'stops': stops,
    if (angleDeg != 90.0) 'angleDeg': angleDeg,
  };

  static KitWindowFrameGradient? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final rawColors = raw['colors'];
    if (rawColors is! List || rawColors.length < 2) return null;
    final parsed = <int>[];
    for (final c in rawColors) {
      final v = _parseArgb(c);
      if (v != null) parsed.add(v);
    }
    if (parsed.length < 2) return null;
    List<double>? parsedStops;
    final rawStops = raw['stops'];
    if (rawStops is List && rawStops.length == parsed.length) {
      final list = <double>[];
      var valid = true;
      for (final s in rawStops) {
        if (s is! num || !s.isFinite) {
          valid = false;
          break;
        }
        list.add(s.toDouble().clamp(0.0, 1.0).toDouble());
      }
      if (valid) parsedStops = List<double>.unmodifiable(list);
    }
    return KitWindowFrameGradient(
      colors: List<int>.unmodifiable(parsed),
      stops: parsedStops,
      angleDeg: _clampDouble(raw['angleDeg'], -360.0, 360.0, 90.0),
    );
  }
}

/// Pure-Dart color state block for one `(dark/light, active/inactive)` variant.
class KitWindowFrameStateColors {
  const KitWindowFrameStateColors({
    required this.barArgb,
    required this.borderArgb,
    required this.textArgb,
    required this.buttonHoverArgb,
    required this.closeHoverBgArgb,
    required this.closeHoverFgArgb,
    this.barGradient,
    this.borderGradient,
    this.innerBorderArgb,
    this.outerBorderArgb,
    this.textShadowArgb,
    this.textGlowArgb,
    this.buttonBgArgb,
    this.buttonBorderArgb,
    this.buttonPressedArgb,
    this.closeBgArgb,
    this.closeGlowArgb,
    this.trafficCloseArgb = 0xFFFF5F57,
    this.trafficMinimizeArgb = 0xFFFEBC2E,
    this.trafficZoomArgb = 0xFF28C840,
    this.trafficGlyphArgb = 0xB8000000,
    this.useAccentBorder = false,
  });

  final int barArgb;
  final KitWindowFrameGradient? barGradient;
  final int borderArgb;
  final KitWindowFrameGradient? borderGradient;
  final int? innerBorderArgb;
  final int? outerBorderArgb;
  final int textArgb;
  final int? textShadowArgb;
  final int? textGlowArgb;
  final int? buttonBgArgb;
  final int? buttonBorderArgb;
  final int buttonHoverArgb;
  final int? buttonPressedArgb;
  final int? closeBgArgb;
  final int closeHoverBgArgb;
  final int closeHoverFgArgb;
  final int? closeGlowArgb;
  final int trafficCloseArgb;
  final int trafficMinimizeArgb;
  final int trafficZoomArgb;
  final int trafficGlyphArgb;
  final bool useAccentBorder;

  KitWindowFramePalette resolve({
    required int accentArgb,
    KitWindowFrameMaterial material = KitWindowFrameMaterial.solid,
    double aeroGlossOpacity = 0.0,
  }) {
    final resolvedBorder = useAccentBorder
        ? (0xFF000000 | (accentArgb & 0x00FFFFFF))
        : borderArgb;
    return KitWindowFramePalette(
      barArgb: barArgb,
      barGradient: barGradient,
      borderArgb: resolvedBorder,
      borderGradient: borderGradient,
      innerBorderArgb: innerBorderArgb,
      outerBorderArgb: outerBorderArgb,
      textArgb: textArgb,
      textShadowArgb: textShadowArgb,
      textGlowArgb: textGlowArgb,
      buttonBgArgb: buttonBgArgb,
      buttonBorderArgb: buttonBorderArgb,
      buttonHoverArgb: buttonHoverArgb,
      buttonPressedArgb: buttonPressedArgb,
      closeBgArgb: closeBgArgb,
      closeHoverBgArgb: closeHoverBgArgb,
      closeHoverFgArgb: closeHoverFgArgb,
      closeGlowArgb: closeGlowArgb,
      trafficCloseArgb: trafficCloseArgb,
      trafficMinimizeArgb: trafficMinimizeArgb,
      trafficZoomArgb: trafficZoomArgb,
      trafficGlyphArgb: trafficGlyphArgb,
      material: material,
      aeroGlossOpacity: aeroGlossOpacity,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'bar': _formatArgb(barArgb),
    if (barGradient != null) 'barGradient': barGradient!.toJson(),
    'border': _formatArgb(borderArgb),
    if (borderGradient != null) 'borderGradient': borderGradient!.toJson(),
    if (innerBorderArgb != null) 'innerBorder': _formatArgb(innerBorderArgb!),
    if (outerBorderArgb != null) 'outerBorder': _formatArgb(outerBorderArgb!),
    'text': _formatArgb(textArgb),
    if (textShadowArgb != null) 'textShadow': _formatArgb(textShadowArgb!),
    if (textGlowArgb != null) 'textGlow': _formatArgb(textGlowArgb!),
    if (buttonBgArgb != null) 'buttonBg': _formatArgb(buttonBgArgb!),
    if (buttonBorderArgb != null)
      'buttonBorder': _formatArgb(buttonBorderArgb!),
    'buttonHover': _formatArgb(buttonHoverArgb),
    if (buttonPressedArgb != null)
      'buttonPressed': _formatArgb(buttonPressedArgb!),
    if (closeBgArgb != null) 'closeBg': _formatArgb(closeBgArgb!),
    'closeHoverBg': _formatArgb(closeHoverBgArgb),
    'closeHoverFg': _formatArgb(closeHoverFgArgb),
    if (closeGlowArgb != null) 'closeGlow': _formatArgb(closeGlowArgb!),
    'trafficClose': _formatArgb(trafficCloseArgb),
    'trafficMinimize': _formatArgb(trafficMinimizeArgb),
    'trafficZoom': _formatArgb(trafficZoomArgb),
    'trafficGlyph': _formatArgb(trafficGlyphArgb),
    if (useAccentBorder) 'useAccentBorder': true,
  };

  static KitWindowFrameStateColors fromJson(
    Object? raw, {
    required KitWindowFrameStateColors fallback,
  }) {
    if (raw is! Map) return fallback;
    return KitWindowFrameStateColors(
      barArgb: _parseArgb(raw['bar']) ?? fallback.barArgb,
      barGradient: raw.containsKey('barGradient')
          ? KitWindowFrameGradient.fromJson(raw['barGradient'])
          : fallback.barGradient,
      borderArgb: _parseArgb(raw['border']) ?? fallback.borderArgb,
      borderGradient: raw.containsKey('borderGradient')
          ? KitWindowFrameGradient.fromJson(raw['borderGradient'])
          : fallback.borderGradient,
      innerBorderArgb: raw.containsKey('innerBorder')
          ? _parseArgb(raw['innerBorder'])
          : fallback.innerBorderArgb,
      outerBorderArgb: raw.containsKey('outerBorder')
          ? _parseArgb(raw['outerBorder'])
          : fallback.outerBorderArgb,
      textArgb: _parseArgb(raw['text']) ?? fallback.textArgb,
      textShadowArgb: raw.containsKey('textShadow')
          ? _parseArgb(raw['textShadow'])
          : fallback.textShadowArgb,
      textGlowArgb: raw.containsKey('textGlow')
          ? _parseArgb(raw['textGlow'])
          : fallback.textGlowArgb,
      buttonBgArgb: raw.containsKey('buttonBg')
          ? _parseArgb(raw['buttonBg'])
          : fallback.buttonBgArgb,
      buttonBorderArgb: raw.containsKey('buttonBorder')
          ? _parseArgb(raw['buttonBorder'])
          : fallback.buttonBorderArgb,
      buttonHoverArgb:
          _parseArgb(raw['buttonHover']) ?? fallback.buttonHoverArgb,
      buttonPressedArgb: raw.containsKey('buttonPressed')
          ? _parseArgb(raw['buttonPressed'])
          : fallback.buttonPressedArgb,
      closeBgArgb: raw.containsKey('closeBg')
          ? _parseArgb(raw['closeBg'])
          : fallback.closeBgArgb,
      closeHoverBgArgb:
          _parseArgb(raw['closeHoverBg']) ?? fallback.closeHoverBgArgb,
      closeHoverFgArgb:
          _parseArgb(raw['closeHoverFg']) ?? fallback.closeHoverFgArgb,
      closeGlowArgb: raw.containsKey('closeGlow')
          ? _parseArgb(raw['closeGlow'])
          : fallback.closeGlowArgb,
      trafficCloseArgb:
          _parseArgb(raw['trafficClose']) ?? fallback.trafficCloseArgb,
      trafficMinimizeArgb:
          _parseArgb(raw['trafficMinimize']) ?? fallback.trafficMinimizeArgb,
      trafficZoomArgb:
          _parseArgb(raw['trafficZoom']) ?? fallback.trafficZoomArgb,
      trafficGlyphArgb:
          _parseArgb(raw['trafficGlyph']) ?? fallback.trafficGlyphArgb,
      useAccentBorder: raw['useAccentBorder'] is bool
          ? raw['useAccentBorder'] as bool
          : fallback.useAccentBorder,
    );
  }
}

/// Pure-Dart resolved ARGB color & material palette for one concrete window
/// frame build state (`dark`, `active`, `accentArgb`).
class KitWindowFramePalette {
  const KitWindowFramePalette({
    required this.barArgb,
    required this.borderArgb,
    required this.textArgb,
    required this.buttonHoverArgb,
    required this.closeHoverBgArgb,
    required this.closeHoverFgArgb,
    required this.trafficCloseArgb,
    required this.trafficMinimizeArgb,
    required this.trafficZoomArgb,
    required this.trafficGlyphArgb,
    this.barGradient,
    this.borderGradient,
    this.innerBorderArgb,
    this.outerBorderArgb,
    this.textShadowArgb,
    this.textGlowArgb,
    this.buttonBgArgb,
    this.buttonBorderArgb,
    this.buttonPressedArgb,
    this.closeBgArgb,
    this.closeGlowArgb,
    this.material = KitWindowFrameMaterial.solid,
    this.aeroGlossOpacity = 0.0,
  });

  final int barArgb;
  final KitWindowFrameGradient? barGradient;
  final int borderArgb;
  final KitWindowFrameGradient? borderGradient;
  final int? innerBorderArgb;
  final int? outerBorderArgb;
  final int textArgb;
  final int? textShadowArgb;
  final int? textGlowArgb;
  final int? buttonBgArgb;
  final int? buttonBorderArgb;
  final int buttonHoverArgb;
  final int? buttonPressedArgb;
  final int? closeBgArgb;
  final int closeHoverBgArgb;
  final int closeHoverFgArgb;
  final int? closeGlowArgb;
  final int trafficCloseArgb;
  final int trafficMinimizeArgb;
  final int trafficZoomArgb;
  final int trafficGlyphArgb;
  final KitWindowFrameMaterial material;
  final double aeroGlossOpacity;

  /// Legacy helper resolving from the 3-way [KitWindowFrameStyle] enum.
  static KitWindowFramePalette resolve({
    required KitWindowFrameStyle style,
    required bool dark,
    required bool active,
    required int accentArgb,
  }) => KitWindowFrameSpec.fromStyle(style).resolvePalette(
    dark: dark,
    active: active,
    accentArgb: accentArgb,
  );
}

/// Pure-Dart, JSON-serializable specification describing every aspect of a
/// decorated window frame: margins, corners, borders, gradients, Aero gloss,
/// 9-slice bitmap skinning, typography, and caption button layout/styling.
class KitWindowFrameSpec {
  const KitWindowFrameSpec({
    required this.id,
    required this.darkActive,
    required this.darkInactive,
    required this.lightActive,
    required this.lightInactive,
    this.titleBarHeight = 36.0,
    this.maximizedTitleBarHeight,
    this.borderLeft = 1.0,
    this.borderRight = 1.0,
    this.borderBottom = 1.0,
    this.borderTop = 1.0,
    this.resizeReach = 12.0,
    this.cornerRadiusTop = 10.0,
    this.cornerRadiusBottom = 10.0,
    this.material = KitWindowFrameMaterial.solid,
    this.aeroGlossOpacity = 0.0,
    this.nineSliceImage = '',
    this.nineSliceInsets = const <double>[],
    this.showAppIcon = false,
    this.appIconSize = 16.0,
    this.titleAlign = KitWindowTitleAlign.center,
    this.titleFontSize = 13.0,
    this.titleFontWeight = 500,
    this.titleFontFamily,
    this.titleShadowBlur = 0.0,
    this.titleShadowOffsetY = 0.0,
    this.activeAccentStripWidth = 0.0,
    this.buttonSide = KitWindowCaptionSide.left,
    this.buttonStyle = KitWindowButtonStyle.trafficLights,
    this.buttonOrder = const <KitWindowButtonKind>[
      KitWindowButtonKind.close,
      KitWindowButtonKind.minimize,
      KitWindowButtonKind.maximize,
    ],
    this.buttonWidth = 14.0,
    this.closeButtonWidth,
    this.buttonHeight,
    this.buttonRadius = 6.0,
    this.buttonGap = 8.0,
    this.buttonEdgePadding = 12.0,
    this.buttonTopAnchored = false,
    this.showGlyphsOnGroupHoverOnly = true,
    this.enableQuickTileOnZoom = true,
  });

  final String id;
  final double titleBarHeight;
  final double? maximizedTitleBarHeight;
  final double borderLeft;
  final double borderRight;
  final double borderBottom;
  final double borderTop;
  final double resizeReach;
  final double cornerRadiusTop;
  final double cornerRadiusBottom;
  final KitWindowFrameMaterial material;
  final double aeroGlossOpacity;
  final String nineSliceImage;
  final List<double> nineSliceInsets;
  final bool showAppIcon;
  final double appIconSize;
  final KitWindowTitleAlign titleAlign;
  final double titleFontSize;
  final int titleFontWeight;
  final String? titleFontFamily;
  final double titleShadowBlur;
  final double titleShadowOffsetY;
  final double activeAccentStripWidth;
  final KitWindowCaptionSide buttonSide;
  final KitWindowButtonStyle buttonStyle;
  final List<KitWindowButtonKind> buttonOrder;
  final double buttonWidth;
  final double? closeButtonWidth;
  final double? buttonHeight;
  final double buttonRadius;
  final double buttonGap;
  final double buttonEdgePadding;
  final bool buttonTopAnchored;
  final bool showGlyphsOnGroupHoverOnly;
  final bool enableQuickTileOnZoom;
  final KitWindowFrameStateColors darkActive;
  final KitWindowFrameStateColors darkInactive;
  final KitWindowFrameStateColors lightActive;
  final KitWindowFrameStateColors lightInactive;

  /// Effective top margin requested from the compositor (`borderTop + titleBarHeight`
  /// when top border is distinct from the title bar, or `titleBarHeight` when
  /// standard 1px hairline border is integrated inside the 36px margin).
  double get effectiveTopMargin =>
      math.max(24.0, titleBarHeight + (borderTop > 1.0 ? borderTop : 0.0));

  double get effectiveMaximizedTopMargin =>
      math.max(24.0, maximizedTitleBarHeight ?? titleBarHeight);

  bool get hasAccentBorder =>
      darkActive.useAccentBorder || lightActive.useAccentBorder;

  KitWindowFramePalette resolvePalette({
    required bool dark,
    required bool active,
    required int accentArgb,
  }) {
    final state = dark
        ? (active ? darkActive : darkInactive)
        : (active ? lightActive : lightInactive);
    return state.resolve(
      accentArgb: accentArgb,
      material: material,
      aeroGlossOpacity: aeroGlossOpacity,
    );
  }

  /// macOS Tahoe traffic-light window frame (live AppKit NSWindow baseline:
  /// 32 pt standard titled bar, 14 pt orbs with 9 pt gap and 9 pt concentric
  /// edge padding: 9 + 14 + 9 = 32 pt).
  static const KitWindowFrameSpec macos = KitWindowFrameSpec(
    id: 'macos',
    titleBarHeight: 32.0,
    borderLeft: 1.0,
    borderRight: 1.0,
    borderBottom: 1.0,
    borderTop: 1.0,
    cornerRadiusTop: 14.0,
    cornerRadiusBottom: 14.0,
    showAppIcon: false,
    titleAlign: KitWindowTitleAlign.center,
    titleFontSize: 13.0,
    titleFontWeight: 600,
    buttonSide: KitWindowCaptionSide.left,
    buttonStyle: KitWindowButtonStyle.trafficLights,
    buttonOrder: <KitWindowButtonKind>[
      KitWindowButtonKind.close,
      KitWindowButtonKind.minimize,
      KitWindowButtonKind.maximize,
    ],
    buttonWidth: 14.0,
    buttonHeight: 32.0,
    buttonRadius: 7.0,
    buttonGap: 9.0,
    buttonEdgePadding: 9.0,
    showGlyphsOnGroupHoverOnly: true,
    enableQuickTileOnZoom: true,
    darkActive: KitWindowFrameStateColors(
      barArgb: 0xF52C2F37,
      barGradient: KitWindowFrameGradient(
        colors: <int>[0xF7343740, 0xF5272A32],
        angleDeg: 90.0,
      ),
      borderArgb: 0x2EFFFFFF,
      textArgb: 0xEBFFFFFF,
      buttonHoverArgb: 0x1AFFFFFF,
      closeHoverBgArgb: 0xFFFF5F57,
      closeHoverFgArgb: 0xFF4D0000,
      trafficCloseArgb: 0xFFFF5F57,
      trafficMinimizeArgb: 0xFFFEBC2E,
      trafficZoomArgb: 0xFF28C840,
      trafficGlyphArgb: 0xB8000000,
    ),
    darkInactive: KitWindowFrameStateColors(
      barArgb: 0xF222242A,
      borderArgb: 0x1EFFFFFF,
      textArgb: 0x6EFFFFFF,
      buttonHoverArgb: 0x1AFFFFFF,
      closeHoverBgArgb: 0xFFFF5F57,
      closeHoverFgArgb: 0xFF4D0000,
      trafficCloseArgb: 0xFF4A4D55,
      trafficMinimizeArgb: 0xFF4A4D55,
      trafficZoomArgb: 0xFF4A4D55,
      trafficGlyphArgb: 0x66000000,
    ),
    lightActive: KitWindowFrameStateColors(
      barArgb: 0xF8F2F3F6,
      barGradient: KitWindowFrameGradient(
        colors: <int>[0xFAF8F9FB, 0xF8ECEEF2],
        angleDeg: 90.0,
      ),
      borderArgb: 0x22000000,
      textArgb: 0xE6141518,
      buttonHoverArgb: 0x12000000,
      closeHoverBgArgb: 0xFFFF5F57,
      closeHoverFgArgb: 0xFF4D0000,
      trafficCloseArgb: 0xFFFF5F57,
      trafficMinimizeArgb: 0xFFFEBC2E,
      trafficZoomArgb: 0xFF28C840,
      trafficGlyphArgb: 0xB8000000,
    ),
    lightInactive: KitWindowFrameStateColors(
      barArgb: 0xF5EFEFF3,
      borderArgb: 0x16000000,
      textArgb: 0x6E141518,
      buttonHoverArgb: 0x12000000,
      closeHoverBgArgb: 0xFFFF5F57,
      closeHoverFgArgb: 0xFF4D0000,
      trafficCloseArgb: 0xFFC7C7CC,
      trafficMinimizeArgb: 0xFFC7C7CC,
      trafficZoomArgb: 0xFFC7C7CC,
      trafficGlyphArgb: 0x66000000,
    ),
  );

  /// Windows 11 Fluent caption bar with left icon/title and right 46px controls.
  static const KitWindowFrameSpec windows = KitWindowFrameSpec(
    id: 'windows',
    titleBarHeight: 36.0,
    borderLeft: 1.0,
    borderRight: 1.0,
    borderBottom: 1.0,
    borderTop: 1.0,
    cornerRadiusTop: 8.0,
    cornerRadiusBottom: 8.0,
    showAppIcon: true,
    appIconSize: 16.0,
    titleAlign: KitWindowTitleAlign.left,
    titleFontSize: 12.5,
    titleFontWeight: 400,
    buttonSide: KitWindowCaptionSide.right,
    buttonStyle: KitWindowButtonStyle.fluent,
    buttonOrder: <KitWindowButtonKind>[
      KitWindowButtonKind.minimize,
      KitWindowButtonKind.maximize,
      KitWindowButtonKind.close,
    ],
    buttonWidth: 46.0,
    buttonRadius: 0.0,
    buttonGap: 0.0,
    buttonEdgePadding: 0.0,
    showGlyphsOnGroupHoverOnly: false,
    enableQuickTileOnZoom: true,
    darkActive: KitWindowFrameStateColors(
      barArgb: 0xFF202020,
      borderArgb: 0x3DFFFFFF,
      textArgb: 0xF5FFFFFF,
      buttonHoverArgb: 0x19FFFFFF,
      closeHoverBgArgb: 0xFFC42B1C,
      closeHoverFgArgb: 0xFFFFFFFF,
    ),
    darkInactive: KitWindowFrameStateColors(
      barArgb: 0xFF1C1C1C,
      borderArgb: 0x1EFFFFFF,
      textArgb: 0x80FFFFFF,
      buttonHoverArgb: 0x19FFFFFF,
      closeHoverBgArgb: 0xFFC42B1C,
      closeHoverFgArgb: 0xFFFFFFFF,
      trafficCloseArgb: 0xFF4A4D55,
      trafficMinimizeArgb: 0xFF4A4D55,
      trafficZoomArgb: 0xFF4A4D55,
    ),
    lightActive: KitWindowFrameStateColors(
      barArgb: 0xFFF3F3F3,
      borderArgb: 0x28000000,
      textArgb: 0xEB1A1A1A,
      buttonHoverArgb: 0x11000000,
      closeHoverBgArgb: 0xFFC42B1C,
      closeHoverFgArgb: 0xFFFFFFFF,
    ),
    lightInactive: KitWindowFrameStateColors(
      barArgb: 0xFFF9F9F9,
      borderArgb: 0x16000000,
      textArgb: 0x751A1A1A,
      buttonHoverArgb: 0x11000000,
      closeHoverBgArgb: 0xFFC42B1C,
      closeHoverFgArgb: 0xFFFFFFFF,
      trafficCloseArgb: 0xFFC7C7CC,
      trafficMinimizeArgb: 0xFFC7C7CC,
      trafficZoomArgb: 0xFFC7C7CC,
    ),
  );

  /// Omarchy sharp 0px monochrome tiling bar with active accent border & strip.
  static const KitWindowFrameSpec omarchy = KitWindowFrameSpec(
    id: 'omarchy',
    titleBarHeight: 34.0,
    borderLeft: 2.0,
    borderRight: 2.0,
    borderBottom: 2.0,
    borderTop: 2.0,
    cornerRadiusTop: 0.0,
    cornerRadiusBottom: 0.0,
    showAppIcon: true,
    appIconSize: 15.0,
    titleAlign: KitWindowTitleAlign.left,
    titleFontSize: 12.0,
    titleFontWeight: 600,
    activeAccentStripWidth: 3.0,
    buttonSide: KitWindowCaptionSide.right,
    buttonStyle: KitWindowButtonStyle.compact,
    buttonOrder: <KitWindowButtonKind>[
      KitWindowButtonKind.minimize,
      KitWindowButtonKind.maximize,
      KitWindowButtonKind.close,
    ],
    buttonWidth: 34.0,
    buttonRadius: 0.0,
    buttonGap: 0.0,
    buttonEdgePadding: 0.0,
    showGlyphsOnGroupHoverOnly: false,
    enableQuickTileOnZoom: false,
    darkActive: KitWindowFrameStateColors(
      barArgb: 0xFF14161B,
      borderArgb: 0xFF7AA2F7,
      textArgb: 0xF5FFFFFF,
      buttonHoverArgb: 0x22FFFFFF,
      closeHoverBgArgb: 0xFFD9383A,
      closeHoverFgArgb: 0xFFFFFFFF,
      useAccentBorder: true,
    ),
    darkInactive: KitWindowFrameStateColors(
      barArgb: 0xFF0E1014,
      borderArgb: 0x33FFFFFF,
      textArgb: 0x6EFFFFFF,
      buttonHoverArgb: 0x22FFFFFF,
      closeHoverBgArgb: 0xFFD9383A,
      closeHoverFgArgb: 0xFFFFFFFF,
      trafficCloseArgb: 0xFF4A4D55,
      trafficMinimizeArgb: 0xFF4A4D55,
      trafficZoomArgb: 0xFF4A4D55,
    ),
    lightActive: KitWindowFrameStateColors(
      barArgb: 0xFFF5F6F8,
      borderArgb: 0xFF34548A,
      textArgb: 0xEB101216,
      buttonHoverArgb: 0x18000000,
      closeHoverBgArgb: 0xFFD9383A,
      closeHoverFgArgb: 0xFFFFFFFF,
      useAccentBorder: true,
    ),
    lightInactive: KitWindowFrameStateColors(
      barArgb: 0xFFE7E9EE,
      borderArgb: 0x24000000,
      textArgb: 0x6E101216,
      buttonHoverArgb: 0x18000000,
      closeHoverBgArgb: 0xFFD9383A,
      closeHoverFgArgb: 0xFFFFFFFF,
      trafficCloseArgb: 0xFFC7C7CC,
      trafficMinimizeArgb: 0xFFC7C7CC,
      trafficZoomArgb: 0xFFC7C7CC,
    ),
  );

  /// Rounded translucent modern Linux frame for Capsule / Noctalia / GNOME / COSMIC.
  static const KitWindowFrameSpec capsule = KitWindowFrameSpec(
    id: 'capsule',
    titleBarHeight: 36.0,
    borderLeft: 1.0,
    borderRight: 1.0,
    borderBottom: 1.0,
    borderTop: 1.0,
    cornerRadiusTop: 12.0,
    cornerRadiusBottom: 12.0,
    showAppIcon: false,
    titleAlign: KitWindowTitleAlign.center,
    titleFontSize: 13.0,
    titleFontWeight: 500,
    buttonSide: KitWindowCaptionSide.right,
    buttonStyle: KitWindowButtonStyle.compact,
    buttonOrder: <KitWindowButtonKind>[
      KitWindowButtonKind.minimize,
      KitWindowButtonKind.maximize,
      KitWindowButtonKind.close,
    ],
    buttonWidth: 28.0,
    buttonHeight: 24.0,
    buttonRadius: 12.0,
    buttonGap: 4.0,
    buttonEdgePadding: 8.0,
    showGlyphsOnGroupHoverOnly: false,
    enableQuickTileOnZoom: true,
    darkActive: KitWindowFrameStateColors(
      barArgb: 0xEC1E2028,
      borderArgb: 0x33FFFFFF,
      textArgb: 0xF0FFFFFF,
      buttonBgArgb: 0x12FFFFFF,
      buttonHoverArgb: 0x24FFFFFF,
      closeHoverBgArgb: 0xFFE05252,
      closeHoverFgArgb: 0xFFFFFFFF,
    ),
    darkInactive: KitWindowFrameStateColors(
      barArgb: 0xE6181A21,
      borderArgb: 0x1CFFFFFF,
      textArgb: 0x7AFFFFFF,
      buttonBgArgb: 0x0AFFFFFF,
      buttonHoverArgb: 0x1FFFFFFF,
      closeHoverBgArgb: 0xFFE05252,
      closeHoverFgArgb: 0xFFFFFFFF,
    ),
    lightActive: KitWindowFrameStateColors(
      barArgb: 0xF2F2F3F7,
      borderArgb: 0x24000000,
      textArgb: 0xE6181A20,
      buttonBgArgb: 0x0D000000,
      buttonHoverArgb: 0x1A000000,
      closeHoverBgArgb: 0xFFE05252,
      closeHoverFgArgb: 0xFFFFFFFF,
    ),
    lightInactive: KitWindowFrameStateColors(
      barArgb: 0xECE8EAF0,
      borderArgb: 0x14000000,
      textArgb: 0x70181A20,
      buttonBgArgb: 0x07000000,
      buttonHoverArgb: 0x14000000,
      closeHoverBgArgb: 0xFFE05252,
      closeHoverFgArgb: 0xFFFFFFFF,
    ),
  );

  /// Dynamic Material 3 tonal rounded window frame for `material` / `dms`.
  static const KitWindowFrameSpec materialTonal = KitWindowFrameSpec(
    id: 'material',
    titleBarHeight: 38.0,
    borderLeft: 1.0,
    borderRight: 1.0,
    borderBottom: 1.0,
    borderTop: 1.0,
    cornerRadiusTop: 14.0,
    cornerRadiusBottom: 14.0,
    showAppIcon: true,
    appIconSize: 16.0,
    titleAlign: KitWindowTitleAlign.left,
    titleFontSize: 13.0,
    titleFontWeight: 500,
    buttonSide: KitWindowCaptionSide.right,
    buttonStyle: KitWindowButtonStyle.compact,
    buttonOrder: <KitWindowButtonKind>[
      KitWindowButtonKind.minimize,
      KitWindowButtonKind.maximize,
      KitWindowButtonKind.close,
    ],
    buttonWidth: 28.0,
    buttonHeight: 24.0,
    buttonRadius: 12.0,
    buttonGap: 4.0,
    buttonEdgePadding: 8.0,
    showGlyphsOnGroupHoverOnly: false,
    enableQuickTileOnZoom: true,
    darkActive: KitWindowFrameStateColors(
      barArgb: 0xF21D1E24,
      borderArgb: 0x33FFFFFF,
      textArgb: 0xF0FFFFFF,
      buttonBgArgb: 0x14FFFFFF,
      buttonHoverArgb: 0x26FFFFFF,
      closeHoverBgArgb: 0xFFE5534B,
      closeHoverFgArgb: 0xFFFFFFFF,
    ),
    darkInactive: KitWindowFrameStateColors(
      barArgb: 0xEC16171C,
      borderArgb: 0x1AFFFFFF,
      textArgb: 0x7AFFFFFF,
      buttonBgArgb: 0x0AFFFFFF,
      buttonHoverArgb: 0x1CFFFFFF,
      closeHoverBgArgb: 0xFFE5534B,
      closeHoverFgArgb: 0xFFFFFFFF,
    ),
    lightActive: KitWindowFrameStateColors(
      barArgb: 0xF5F3F1F8,
      borderArgb: 0x22000000,
      textArgb: 0xE61C1B1F,
      buttonBgArgb: 0x0E000000,
      buttonHoverArgb: 0x1C000000,
      closeHoverBgArgb: 0xFFD93F3C,
      closeHoverFgArgb: 0xFFFFFFFF,
    ),
    lightInactive: KitWindowFrameStateColors(
      barArgb: 0xEFEBE8F2,
      borderArgb: 0x14000000,
      textArgb: 0x751C1B1F,
      buttonBgArgb: 0x07000000,
      buttonHoverArgb: 0x14000000,
      closeHoverBgArgb: 0xFFD93F3C,
      closeHoverFgArgb: 0xFFFFFFFF,
    ),
  );

  /// Niri-inspired compact dark translucent frame with signature diagonal
  /// yellow-to-cyan glowing active focus gradient border (`borderGradient`).
  static const KitWindowFrameSpec niri = kNiriWindowFrameSpec;

  /// Authentic KDE Plasma 6 Breeze frame with circular hover caption buttons.
  static const KitWindowFrameSpec breeze = kBreezeWindowFrameSpec;

  /// Authentic GNOME Adwaita HeaderBar frame with flat matte header.
  static const KitWindowFrameSpec adwaita = kAdwaitaWindowFrameSpec;

  /// Authentic Pop!_OS COSMIC frame with signature cyan-teal Active Hint border.
  static const KitWindowFrameSpec cosmic = kCosmicWindowFrameSpec;

  /// Built-in reference lookup by [KitWindowFrameStyle].
  static KitWindowFrameSpec fromStyle(KitWindowFrameStyle style) =>
      switch (style) {
        KitWindowFrameStyle.macos => macos,
        KitWindowFrameStyle.windows => windows,
        KitWindowFrameStyle.omarchy => omarchy,
      };

  /// Fallback resolution when a look has no explicit [windowFrame] attached.
  static KitWindowFrameSpec forArchetype(KitShellArchetype archetype) =>
      switch (archetype) {
        KitShellArchetype.macos ||
        KitShellArchetype.denial ||
        KitShellArchetype.cutefish => macos,
        KitShellArchetype.windows => windows,
        KitShellArchetype.plasma => breeze,
        KitShellArchetype.gnome => adwaita,
        KitShellArchetype.cosmic => cosmic,
        KitShellArchetype.omarchy => omarchy,
        KitShellArchetype.material || KitShellArchetype.dms => materialTonal,
        KitShellArchetype.hyprpanel ||
        KitShellArchetype.caelestia ||
        KitShellArchetype.noctalia ||
        KitShellArchetype.axshell ||
        KitShellArchetype.clavis => capsule,
      };

  /// Window frame specs registered at boot by compiled native extensions.
  static final Map<String, KitWindowFrameSpec> _registeredBuiltins =
      <String, KitWindowFrameSpec>{};

  /// Registers a compiled native window frame spec so it resolves through
  /// [byId] and [registeredBuiltins].
  static void registerBuiltin(KitWindowFrameSpec spec, {bool replace = true}) {
    final cleanId = spec.id.trim();
    if (cleanId.isEmpty) return;
    if (!replace && _registeredBuiltins.containsKey(cleanId)) return;
    _registeredBuiltins[cleanId] = spec;
  }

  /// Removes a dynamically registered native window frame spec by [id].
  static bool unregisterBuiltin(String id) =>
      _registeredBuiltins.remove(id.trim()) != null;

  /// All dynamically registered native window frame specs.
  static List<KitWindowFrameSpec> get registeredBuiltins =>
      List<KitWindowFrameSpec>.unmodifiable(_registeredBuiltins.values);

  /// Looks up a named built-in or native-extension window frame spec (`macos`,
  /// `windows`, `breeze`, `adwaita`, `cosmic`, `niri`, `omarchy`, `capsule`,
  /// `material`, or any spec registered via [registerBuiltin]).
  static KitWindowFrameSpec? byId(String? id) {
    if (id == null) return null;
    final dynamicSpec = _registeredBuiltins[id];
    if (dynamicSpec != null) return dynamicSpec;
    return switch (id) {
      'macos' || 'mac' => macos,
      'windows' || 'win11' || 'fluent' => windows,
      'breeze' || 'plasma' || 'kde' => breeze,
      'adwaita' || 'gnome' => adwaita,
      'cosmic' => cosmic,
      'niri' || 'niri_pills' || 'dux' => niri,
      'omarchy' => omarchy,
      'capsule' || 'noctalia' => capsule,
      'material' || 'dms' => materialTonal,
      _ => null,
    };
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'titleBarHeight': titleBarHeight,
    if (maximizedTitleBarHeight != null)
      'maximizedTitleBarHeight': maximizedTitleBarHeight,
    'borders': <String, double>{
      'left': borderLeft,
      'top': borderTop,
      'right': borderRight,
      'bottom': borderBottom,
    },
    'resizeReach': resizeReach,
    'cornerRadiusTop': cornerRadiusTop,
    'cornerRadiusBottom': cornerRadiusBottom,
    'material': material.name,
    if (aeroGlossOpacity > 0) 'aeroGlossOpacity': aeroGlossOpacity,
    if (nineSliceImage.isNotEmpty) 'nineSliceImage': nineSliceImage,
    if (nineSliceInsets.isNotEmpty) 'nineSliceInsets': nineSliceInsets,
    'showAppIcon': showAppIcon,
    'appIconSize': appIconSize,
    'titleAlign': titleAlign.name,
    'titleFontSize': titleFontSize,
    'titleFontWeight': titleFontWeight,
    if (titleFontFamily != null) 'titleFontFamily': titleFontFamily,
    if (titleShadowBlur > 0) 'titleShadowBlur': titleShadowBlur,
    if (titleShadowOffsetY != 0) 'titleShadowOffsetY': titleShadowOffsetY,
    if (activeAccentStripWidth > 0)
      'activeAccentStripWidth': activeAccentStripWidth,
    'buttonSide': buttonSide.name,
    'buttonStyle': buttonStyle.name,
    'buttonOrder': <String>[for (final k in buttonOrder) k.name],
    'buttonWidth': buttonWidth,
    if (closeButtonWidth != null) 'closeButtonWidth': closeButtonWidth,
    if (buttonHeight != null) 'buttonHeight': buttonHeight,
    'buttonRadius': buttonRadius,
    'buttonGap': buttonGap,
    'buttonEdgePadding': buttonEdgePadding,
    if (buttonTopAnchored) 'buttonTopAnchored': true,
    'showGlyphsOnGroupHoverOnly': showGlyphsOnGroupHoverOnly,
    'enableQuickTileOnZoom': enableQuickTileOnZoom,
    'darkActive': darkActive.toJson(),
    'darkInactive': darkInactive.toJson(),
    'lightActive': lightActive.toJson(),
    'lightInactive': lightInactive.toJson(),
  };

  /// Parses [raw] JSON over [fallback] (or `byId(raw['base'])`). Never throws.
  static KitWindowFrameSpec? fromJson(
    Object? raw, {
    KitWindowFrameSpec? fallback,
  }) {
    if (raw is String) return byId(raw) ?? fallback;
    if (raw is! Map) return fallback;
    final base =
        byId(raw['base']?.toString()) ??
        byId(raw['id']?.toString()) ??
        fallback ??
        macos;
    final borders = raw['borders'] is Map ? raw['borders'] as Map : null;
    final uniformBorder = raw['borderWidth'];
    final bLeft = _clampDouble(
      borders?['left'] ?? uniformBorder,
      0.0,
      24.0,
      base.borderLeft,
    );
    final bTop = _clampDouble(
      borders?['top'] ?? uniformBorder,
      0.0,
      24.0,
      base.borderTop,
    );
    final bRight = _clampDouble(
      borders?['right'] ?? uniformBorder,
      0.0,
      24.0,
      base.borderRight,
    );
    final bBottom = _clampDouble(
      borders?['bottom'] ?? uniformBorder,
      0.0,
      24.0,
      base.borderBottom,
    );

    List<KitWindowButtonKind> order = base.buttonOrder;
    if (raw['buttonOrder'] is List) {
      final parsed = <KitWindowButtonKind>[];
      for (final item in raw['buttonOrder'] as List) {
        final k = KitWindowButtonKind.tryParse(item);
        if (k != null && !parsed.contains(k)) parsed.add(k);
      }
      if (parsed.isNotEmpty) order = List<KitWindowButtonKind>.unmodifiable(parsed);
    }

    List<double> sliceInsets = base.nineSliceInsets;
    if (raw['nineSliceInsets'] is List) {
      final list = <double>[];
      for (final item in raw['nineSliceInsets'] as List) {
        if (item is num && item.isFinite) {
          list.add(item.toDouble().clamp(0.0, 256.0).toDouble());
        }
      }
      if (list.length == 4) sliceInsets = List<double>.unmodifiable(list);
    }

    final rawFont = raw['titleFontFamily'];
    final fontFamily = rawFont is String && rawFont.trim().isNotEmpty
        ? rawFont.trim()
        : (raw.containsKey('titleFontFamily') ? null : base.titleFontFamily);

    final rawId = raw['id']?.toString().trim() ?? '';
    return KitWindowFrameSpec(
      id: rawId.isNotEmpty ? rawId : base.id,
      titleBarHeight: _clampDouble(
        raw['titleBarHeight'],
        0.0,
        72.0,
        base.titleBarHeight,
      ),
      maximizedTitleBarHeight: raw.containsKey('maximizedTitleBarHeight')
          ? (raw['maximizedTitleBarHeight'] is num
                ? _clampDouble(
                    raw['maximizedTitleBarHeight'],
                    0.0,
                    72.0,
                    base.titleBarHeight,
                  )
                : null)
          : base.maximizedTitleBarHeight,
      borderLeft: bLeft,
      borderTop: bTop,
      borderRight: bRight,
      borderBottom: bBottom,
      resizeReach: _clampDouble(raw['resizeReach'], 0.0, 32.0, base.resizeReach),
      cornerRadiusTop: _clampDouble(
        raw['cornerRadiusTop'] ?? raw['cornerRadius'],
        0.0,
        32.0,
        base.cornerRadiusTop,
      ),
      cornerRadiusBottom: _clampDouble(
        raw['cornerRadiusBottom'] ?? raw['cornerRadius'],
        0.0,
        32.0,
        base.cornerRadiusBottom,
      ),
      material: KitWindowFrameMaterial.parse(
        raw['material'],
        fallback: base.material,
      ),
      aeroGlossOpacity: _clampDouble(
        raw['aeroGlossOpacity'],
        0.0,
        1.0,
        base.aeroGlossOpacity,
      ),
      nineSliceImage: raw['nineSliceImage'] is String
          ? (raw['nineSliceImage'] as String).trim()
          : base.nineSliceImage,
      nineSliceInsets: sliceInsets,
      showAppIcon: raw['showAppIcon'] is bool
          ? raw['showAppIcon'] as bool
          : base.showAppIcon,
      appIconSize: _clampDouble(raw['appIconSize'], 10.0, 28.0, base.appIconSize),
      titleAlign: KitWindowTitleAlign.parse(
        raw['titleAlign'],
        fallback: base.titleAlign,
      ),
      titleFontSize: _clampDouble(
        raw['titleFontSize'],
        9.0,
        22.0,
        base.titleFontSize,
      ),
      titleFontWeight: _clampInt(
        raw['titleFontWeight'],
        100,
        900,
        base.titleFontWeight,
      ),
      titleFontFamily: fontFamily,
      titleShadowBlur: _clampDouble(
        raw['titleShadowBlur'],
        0.0,
        24.0,
        base.titleShadowBlur,
      ),
      titleShadowOffsetY: _clampDouble(
        raw['titleShadowOffsetY'],
        -8.0,
        8.0,
        base.titleShadowOffsetY,
      ),
      activeAccentStripWidth: _clampDouble(
        raw['activeAccentStripWidth'],
        0.0,
        12.0,
        base.activeAccentStripWidth,
      ),
      buttonSide: KitWindowCaptionSide.parse(
        raw['buttonSide'],
        fallback: base.buttonSide,
      ),
      buttonStyle: KitWindowButtonStyle.parse(
        raw['buttonStyle'],
        fallback: base.buttonStyle,
      ),
      buttonOrder: order,
      buttonWidth: _clampDouble(raw['buttonWidth'], 10.0, 72.0, base.buttonWidth),
      closeButtonWidth: raw.containsKey('closeButtonWidth')
          ? (raw['closeButtonWidth'] is num
                ? _clampDouble(raw['closeButtonWidth'], 12.0, 84.0, base.buttonWidth)
                : null)
          : base.closeButtonWidth,
      buttonHeight: raw.containsKey('buttonHeight')
          ? (raw['buttonHeight'] is num
                ? _clampDouble(raw['buttonHeight'], 12.0, 48.0, 22.0)
                : null)
          : base.buttonHeight,
      buttonRadius: _clampDouble(
        raw['buttonRadius'],
        0.0,
        24.0,
        base.buttonRadius,
      ),
      buttonGap: _clampDouble(raw['buttonGap'], 0.0, 24.0, base.buttonGap),
      buttonEdgePadding: _clampDouble(
        raw['buttonEdgePadding'],
        0.0,
        32.0,
        base.buttonEdgePadding,
      ),
      buttonTopAnchored: raw['buttonTopAnchored'] is bool
          ? raw['buttonTopAnchored'] as bool
          : base.buttonTopAnchored,
      showGlyphsOnGroupHoverOnly: raw['showGlyphsOnGroupHoverOnly'] is bool
          ? raw['showGlyphsOnGroupHoverOnly'] as bool
          : base.showGlyphsOnGroupHoverOnly,
      enableQuickTileOnZoom: raw['enableQuickTileOnZoom'] is bool
          ? raw['enableQuickTileOnZoom'] as bool
          : base.enableQuickTileOnZoom,
      darkActive: KitWindowFrameStateColors.fromJson(
        raw['darkActive'],
        fallback: base.darkActive,
      ),
      darkInactive: KitWindowFrameStateColors.fromJson(
        raw['darkInactive'],
        fallback: base.darkInactive,
      ),
      lightActive: KitWindowFrameStateColors.fromJson(
        raw['lightActive'],
        fallback: base.lightActive,
      ),
      lightInactive: KitWindowFrameStateColors.fromJson(
        raw['lightInactive'],
        fallback: base.lightInactive,
      ),
    );
  }
}

/// Borderless rounded frame with luminous 5px cyan-to-gold perimeter focus
/// gradient border (`borderGradient`), configurable via `window_frame.json`.
const KitWindowFrameSpec kNiriWindowFrameSpec = KitWindowFrameSpec(
  id: 'niri',
  titleBarHeight: 0.0,
  maximizedTitleBarHeight: 0.0,
  borderLeft: 5.0,
  borderRight: 5.0,
  borderBottom: 5.0,
  borderTop: 5.0,
  resizeReach: 10.0,
  cornerRadiusTop: 16.0,
  cornerRadiusBottom: 16.0,
  showAppIcon: true,
  appIconSize: 14.0,
  titleAlign: KitWindowTitleAlign.left,
  titleFontSize: 12.0,
  titleFontWeight: 500,
  buttonSide: KitWindowCaptionSide.right,
  buttonStyle: KitWindowButtonStyle.compact,
  buttonOrder: <KitWindowButtonKind>[
    KitWindowButtonKind.minimize,
    KitWindowButtonKind.maximize,
    KitWindowButtonKind.close,
  ],
  buttonWidth: 24.0,
  buttonHeight: 20.0,
  buttonRadius: 10.0,
  buttonGap: 4.0,
  buttonEdgePadding: 8.0,
  showGlyphsOnGroupHoverOnly: false,
  enableQuickTileOnZoom: true,
  darkActive: KitWindowFrameStateColors(
    barArgb: 0xEB232624,
    borderArgb: 0xFFA0D9E2,
    borderGradient: KitWindowFrameGradient(
      colors: <int>[0xFFA0D9E2, 0xFFD9D19B, 0xFFEDCE82],
      stops: <double>[0.0, 0.5, 1.0],
      angleDeg: 18.0,
    ),
    textArgb: 0xF0E6EDF5,
    buttonBgArgb: 0x16FFFFFF,
    buttonHoverArgb: 0x2EFFFFFF,
    closeHoverBgArgb: 0xFFE55353,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
  darkInactive: KitWindowFrameStateColors(
    barArgb: 0xE0101319,
    borderArgb: 0x4D475569,
    textArgb: 0x7A94A3B8,
    buttonBgArgb: 0x0AFFFFFF,
    buttonHoverArgb: 0x1FFFFFFF,
    closeHoverBgArgb: 0xFFE55353,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
  lightActive: KitWindowFrameStateColors(
    barArgb: 0xF2EEF2F6,
    borderArgb: 0xFF0891B2,
    borderGradient: KitWindowFrameGradient(
      colors: <int>[0xFFD4C64A, 0xFF14B8A6, 0xFF0284C7],
      stops: <double>[0.0, 0.5, 1.0],
      angleDeg: 135.0,
    ),
    textArgb: 0xE60F172A,
    buttonBgArgb: 0x0D000000,
    buttonHoverArgb: 0x1A000000,
    closeHoverBgArgb: 0xFFE55353,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
  lightInactive: KitWindowFrameStateColors(
    barArgb: 0xECE5E9F0,
    borderArgb: 0x3364748B,
    textArgb: 0x75334155,
    buttonBgArgb: 0x07000000,
    buttonHoverArgb: 0x14000000,
    closeHoverBgArgb: 0xFFE55353,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
);

/// Authentic KDE Plasma 6 Breeze frame with circular hover caption buttons,
/// centered title, app icon, and subtle Breeze blue active accent border.
const KitWindowFrameSpec kBreezeWindowFrameSpec = KitWindowFrameSpec(
  id: 'breeze',
  titleBarHeight: 34.0,
  borderLeft: 1.5,
  borderRight: 1.5,
  borderBottom: 1.5,
  borderTop: 1.5,
  cornerRadiusTop: 8.0,
  cornerRadiusBottom: 8.0,
  showAppIcon: true,
  appIconSize: 16.0,
  titleAlign: KitWindowTitleAlign.center,
  titleFontSize: 13.0,
  titleFontWeight: 500,
  buttonSide: KitWindowCaptionSide.right,
  buttonStyle: KitWindowButtonStyle.compact,
  buttonOrder: <KitWindowButtonKind>[
    KitWindowButtonKind.minimize,
    KitWindowButtonKind.maximize,
    KitWindowButtonKind.close,
  ],
  buttonWidth: 26.0,
  buttonHeight: 26.0,
  buttonRadius: 13.0,
  buttonGap: 4.0,
  buttonEdgePadding: 8.0,
  showGlyphsOnGroupHoverOnly: false,
  enableQuickTileOnZoom: true,
  darkActive: KitWindowFrameStateColors(
    barArgb: 0xF52A2E32,
    borderArgb: 0xCC3DAEE9,
    textArgb: 0xF2EFF0F1,
    buttonBgArgb: 0x00000000,
    buttonHoverArgb: 0x26EFF0F1,
    closeHoverBgArgb: 0xFFDA4453,
    closeHoverFgArgb: 0xFFFFFFFF,
    useAccentBorder: true,
  ),
  darkInactive: KitWindowFrameStateColors(
    barArgb: 0xF0232629,
    borderArgb: 0x33FFFFFF,
    textArgb: 0x80EFF0F1,
    buttonBgArgb: 0x00000000,
    buttonHoverArgb: 0x1AFFFFFF,
    closeHoverBgArgb: 0xFFDA4453,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
  lightActive: KitWindowFrameStateColors(
    barArgb: 0xF7EFF0F1,
    borderArgb: 0xCC3DAEE9,
    textArgb: 0xEB232629,
    buttonBgArgb: 0x00000000,
    buttonHoverArgb: 0x18000000,
    closeHoverBgArgb: 0xFFDA4453,
    closeHoverFgArgb: 0xFFFFFFFF,
    useAccentBorder: true,
  ),
  lightInactive: KitWindowFrameStateColors(
    barArgb: 0xF2E3E5E7,
    borderArgb: 0x24000000,
    textArgb: 0x7A232629,
    buttonBgArgb: 0x00000000,
    buttonHoverArgb: 0x12000000,
    closeHoverBgArgb: 0xFFDA4453,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
);

/// Authentic GNOME Adwaita HeaderBar frame with flat matte header, generous
/// 12px rounding, centered title, and circular pill close/min/max controls.
const KitWindowFrameSpec kAdwaitaWindowFrameSpec = KitWindowFrameSpec(
  id: 'adwaita',
  titleBarHeight: 38.0,
  borderLeft: 1.0,
  borderRight: 1.0,
  borderBottom: 1.0,
  borderTop: 1.0,
  cornerRadiusTop: 12.0,
  cornerRadiusBottom: 12.0,
  showAppIcon: false,
  titleAlign: KitWindowTitleAlign.center,
  titleFontSize: 13.0,
  titleFontWeight: 600,
  buttonSide: KitWindowCaptionSide.right,
  buttonStyle: KitWindowButtonStyle.compact,
  buttonOrder: <KitWindowButtonKind>[
    KitWindowButtonKind.minimize,
    KitWindowButtonKind.maximize,
    KitWindowButtonKind.close,
  ],
  buttonWidth: 24.0,
  buttonHeight: 24.0,
  buttonRadius: 12.0,
  buttonGap: 8.0,
  buttonEdgePadding: 10.0,
  showGlyphsOnGroupHoverOnly: false,
  enableQuickTileOnZoom: true,
  darkActive: KitWindowFrameStateColors(
    barArgb: 0xFF303030,
    borderArgb: 0x29FFFFFF,
    textArgb: 0xF5FFFFFF,
    buttonBgArgb: 0x18FFFFFF,
    buttonHoverArgb: 0x2EFFFFFF,
    closeHoverBgArgb: 0xFFC01C28,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
  darkInactive: KitWindowFrameStateColors(
    barArgb: 0xFF242424,
    borderArgb: 0x18FFFFFF,
    textArgb: 0x80FFFFFF,
    buttonBgArgb: 0x0EFFFFFF,
    buttonHoverArgb: 0x20FFFFFF,
    closeHoverBgArgb: 0xFFC01C28,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
  lightActive: KitWindowFrameStateColors(
    barArgb: 0xFFEBEBEB,
    borderArgb: 0x22000000,
    textArgb: 0xE6000000,
    buttonBgArgb: 0x12000000,
    buttonHoverArgb: 0x22000000,
    closeHoverBgArgb: 0xFFC01C28,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
  lightInactive: KitWindowFrameStateColors(
    barArgb: 0xFFF5F5F5,
    borderArgb: 0x14000000,
    textArgb: 0x7A000000,
    buttonBgArgb: 0x0A000000,
    buttonHoverArgb: 0x18000000,
    closeHoverBgArgb: 0xFFC01C28,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
);

/// Authentic Pop!_OS COSMIC frame featuring signature Active Hint cyan-teal
/// focus ring (`2px`), 10px corners, and compact title bar controls.
const KitWindowFrameSpec kCosmicWindowFrameSpec = KitWindowFrameSpec(
  id: 'cosmic',
  titleBarHeight: 34.0,
  borderLeft: 2.0,
  borderRight: 2.0,
  borderBottom: 2.0,
  borderTop: 2.0,
  cornerRadiusTop: 10.0,
  cornerRadiusBottom: 10.0,
  showAppIcon: false,
  titleAlign: KitWindowTitleAlign.center,
  titleFontSize: 13.0,
  titleFontWeight: 600,
  buttonSide: KitWindowCaptionSide.right,
  buttonStyle: KitWindowButtonStyle.compact,
  buttonOrder: <KitWindowButtonKind>[
    KitWindowButtonKind.minimize,
    KitWindowButtonKind.maximize,
    KitWindowButtonKind.close,
  ],
  buttonWidth: 26.0,
  buttonHeight: 24.0,
  buttonRadius: 12.0,
  buttonGap: 6.0,
  buttonEdgePadding: 8.0,
  showGlyphsOnGroupHoverOnly: false,
  enableQuickTileOnZoom: true,
  darkActive: KitWindowFrameStateColors(
    barArgb: 0xF520262B,
    borderArgb: 0xFF94EBEB,
    textArgb: 0xF2F2F5F7,
    buttonBgArgb: 0x14FFFFFF,
    buttonHoverArgb: 0x2994EBEB,
    closeHoverBgArgb: 0xFFE55353,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
  darkInactive: KitWindowFrameStateColors(
    barArgb: 0xEE181D21,
    borderArgb: 0x33FFFFFF,
    textArgb: 0x7AF2F5F7,
    buttonBgArgb: 0x0AFFFFFF,
    buttonHoverArgb: 0x1CFFFFFF,
    closeHoverBgArgb: 0xFFE55353,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
  lightActive: KitWindowFrameStateColors(
    barArgb: 0xF7F2F5F7,
    borderArgb: 0xFF008B9B,
    textArgb: 0xE6181D21,
    buttonBgArgb: 0x0D000000,
    buttonHoverArgb: 0x22008B9B,
    closeHoverBgArgb: 0xFFE55353,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
  lightInactive: KitWindowFrameStateColors(
    barArgb: 0xF0E6EAEE,
    borderArgb: 0x24000000,
    textArgb: 0x75181D21,
    buttonBgArgb: 0x07000000,
    buttonHoverArgb: 0x14000000,
    closeHoverBgArgb: 0xFFE55353,
    closeHoverFgArgb: 0xFFFFFFFF,
  ),
);

/// Legacy helper retained for backward compatibility with callers/tests.
KitWindowFrameStyle resolveKitWindowFrameStyle(KitShellArchetype archetype) =>
    switch (archetype) {
      KitShellArchetype.macos ||
      KitShellArchetype.denial ||
      KitShellArchetype.cutefish => KitWindowFrameStyle.macos,
      KitShellArchetype.windows ||
      KitShellArchetype.plasma => KitWindowFrameStyle.windows,
      KitShellArchetype.omarchy ||
      KitShellArchetype.hyprpanel ||
      KitShellArchetype.caelestia ||
      KitShellArchetype.noctalia ||
      KitShellArchetype.axshell ||
      KitShellArchetype.clavis ||
      KitShellArchetype.dms ||
      KitShellArchetype.material ||
      KitShellArchetype.gnome ||
      KitShellArchetype.cosmic => KitWindowFrameStyle.omarchy,
    };

/// Pure-Dart double-click detector for compositor-driven titlebar drag starts.
///
/// Because `beginWindowMove` must start on pointer-down, double-click detection
/// matches two presses close in time ([interval]) and distance ([slop]).
final class KitDoubleClickTracker {
  KitDoubleClickTracker({
    this.interval = const Duration(milliseconds: 400),
    this.slop = 6.0,
  });

  final Duration interval;
  final double slop;

  Duration? _lastTime;
  double _lastX = 0.0;
  double _lastY = 0.0;

  bool press(Duration time, double x, double y) {
    final lastTime = _lastTime;
    if (lastTime != null &&
        time >= lastTime &&
        time - lastTime <= interval &&
        (x - _lastX).abs() <= slop &&
        (y - _lastY).abs() <= slop) {
      _lastTime = null;
      return true;
    }
    _lastTime = time;
    _lastX = x;
    _lastY = y;
    return false;
  }

  void reset() {
    _lastTime = null;
  }
}
