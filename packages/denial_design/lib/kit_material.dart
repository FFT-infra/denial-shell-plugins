/// The surfaces the dock and the top bar draw on, as data: how much each one
/// blurs and saturates what is behind it, what it is filled with, its lines
/// and its shadow. A look carries one table of them, so a new look is a new
/// table and no widget changes.
///
/// No Flutter import, so the numbers and the arithmetic run as an ordinary
/// Dart test. `kit_glass.dart` turns a material into paint.
library;

/// Whether the Control Centre card face uses Stagecraft's native hardware
/// `ImageFilterConfig.glass` pipeline with calibrated black tint (`0.134`),
/// `-0.20` brightness, `1.77` saturation, and neutral white fill (`0.123`).
///
/// Using `ui.ImageFilter.compose(ColorFilter.matrix, blur)` triggers a full
/// Flutter engine composition fallback (`material filter`, ~132ms raster),
/// whereas `ImageFilterConfig.glass` composites in Stagecraft hardware (~1.5ms)
/// while algebraically expressing the same `0.123 + 0.608 * sat1.77(c)` curve.
const bool kitCcLevelsFace = true;

/// Which material rendering pipeline draws a surface's backdrop and rims.
///
/// Named [KitSurfaceMode] (avoiding collision with [KitLook.liquid] motion).
enum KitSurfaceMode {
  /// Follow Denial's system transparency mode (`ShellBackdropBlur`) & opacity.
  system,

  /// Liquid Glass via `ImageFilterConfig.glass`, reading refraction, thickness,
  /// lighting, and quality live from Denial's `theme.glass` scaled by [KitTier].
  liquidGlass,

  /// Measured frosted glass: fixed sigma + Rec.709 saturation + specular rims.
  glass,

  /// Pure Gaussian blur (`ImageFilterConfig.blur`, saturation 1.0) + hairline.
  blur,

  /// Solid opaque surface with no backdrop filter.
  solid;

  static KitSurfaceMode? tryParse(Object? value) {
    if (value is! String) return null;
    for (final mode in values) {
      if (mode.name == value) return mode;
    }
    return null;
  }
}

/// Effective surface material mode after applying optional battery-saver
/// downgrade (switches heavy `liquidGlass` to grouped `blur` on low battery).
KitSurfaceMode resolveEffectiveSurfaceMode({
  required KitSurfaceMode configured,
  required bool batterySaver,
  required bool lowBattery,
}) =>
    configured == KitSurfaceMode.liquidGlass && batterySaver && lowBattery
        ? KitSurfaceMode.blur
        : configured;

/// Liquid Glass tint & optical tuning preset (macOS 26 Clear / Tinted / Custom).
enum KitGlassPreset {
  /// Follows Denial's native system `theme.glass` parameters live.
  system,

  /// Authentic macOS 26 Tahoe Clear Liquid Glass: lighter tint, crisp refraction.
  clear,

  /// Authentic macOS 26 Tahoe Tinted Liquid Glass: denser frosted legibility.
  tinted,

  /// User-defined opacity and refraction strength multipliers.
  custom;

  static KitGlassPreset? tryParse(Object? value) {
    if (value is! String) return null;
    for (final preset in values) {
      if (preset.name == value) return preset;
    }
    return null;
  }
}

/// What a surface is for. Each has its own material in every look.
enum KitTier { dock, popover, menu, card }

/// Per-tier blur & refraction multipliers when rendering [KitSurfaceMode.liquidGlass].
({double blurScale, double glassStrength}) kitLiquidGlassTierScale(KitTier tier) =>
    switch (tier) {
      KitTier.dock => (blurScale: 0.42, glassStrength: 0.78),
      KitTier.popover => (blurScale: 0.95, glassStrength: 0.95),
      KitTier.menu => (blurScale: 1.0, glassStrength: 0.58),
      KitTier.card => (blurScale: 0.90, glassStrength: 0.78),
    };

/// Optional per-surface Liquid Glass optical overrides for a single [KitTier].
///
/// Any null field inherits the corresponding global setting (`kitGlassFrost`,
/// `kitGlassRefraction`, `kitGlassRim`, `kitGlassBlur`, `kitGlassConvexity`,
/// `kitGlassDispersion`, or `kitGlassSaturation`).
class KitGlassSurfaceOverride {
  const KitGlassSurfaceOverride({
    this.frost,
    this.refraction,
    this.rim,
    this.blur,
    this.convexity,
    this.dispersion,
    this.saturation,
  });

  static const KitGlassSurfaceOverride empty = KitGlassSurfaceOverride();

  /// Per-surface Clear (0.0) <-> Tinted (1.0) frost level, or null to follow
  /// global `kitGlassFrost`.
  final double? frost;

  /// Per-surface edge refraction multiplier (0.0..1.5), or null to follow
  /// global `kitGlassRefraction`.
  final double? refraction;

  /// Per-surface specular rim multiplier (0.0..1.5), or null to follow global
  /// `kitGlassRim`.
  final double? rim;

  /// Per-surface backdrop blur multiplier (0.5..1.5), or null to follow global
  /// `kitGlassBlur`.
  final double? blur;

  /// Per-surface 3D convex pillow bevel multiplier (0.0..1.5), or null to
  /// follow global `kitGlassConvexity`.
  final double? convexity;

  /// Per-surface chromatic prism edge dispersion (0.0..1.0), or null to follow
  /// global `kitGlassDispersion`.
  final double? dispersion;

  /// Per-surface backdrop saturation multiplier (0.6..2.0), or null to follow
  /// global `kitGlassSaturation`.
  final double? saturation;

  bool get isEmpty =>
      frost == null &&
      refraction == null &&
      rim == null &&
      blur == null &&
      convexity == null &&
      dispersion == null &&
      saturation == null;

  bool get hasOverrides => !isEmpty;

  static double? _clampOrNull(double? v, double min, double max) =>
      v == null || !v.isFinite ? null : v.clamp(min, max).toDouble();

  static double? _readNum(Object? raw, double min, double max) =>
      raw is num && raw.isFinite ? raw.toDouble().clamp(min, max).toDouble() : null;

  KitGlassSurfaceOverride normalized() => KitGlassSurfaceOverride(
    frost: _clampOrNull(frost, 0.0, 1.0),
    refraction: _clampOrNull(refraction, 0.0, 1.5),
    rim: _clampOrNull(rim, 0.0, 1.5),
    blur: _clampOrNull(blur, 0.5, 1.5),
    convexity: _clampOrNull(convexity, 0.0, 1.5),
    dispersion: _clampOrNull(dispersion, 0.0, 1.0),
    saturation: _clampOrNull(saturation, 0.6, 2.0),
  );

  KitGlassSurfaceOverride copyWith({
    double? Function()? frost,
    double? Function()? refraction,
    double? Function()? rim,
    double? Function()? blur,
    double? Function()? convexity,
    double? Function()? dispersion,
    double? Function()? saturation,
  }) => KitGlassSurfaceOverride(
    frost: frost != null ? frost() : this.frost,
    refraction: refraction != null ? refraction() : this.refraction,
    rim: rim != null ? rim() : this.rim,
    blur: blur != null ? blur() : this.blur,
    convexity: convexity != null ? convexity() : this.convexity,
    dispersion: dispersion != null ? dispersion() : this.dispersion,
    saturation: saturation != null ? saturation() : this.saturation,
  ).normalized();

  Map<String, double> toJson() => <String, double>{
    'frost': ?frost,
    'refraction': ?refraction,
    'rim': ?rim,
    'blur': ?blur,
    'convexity': ?convexity,
    'dispersion': ?dispersion,
    'saturation': ?saturation,
  };

  static KitGlassSurfaceOverride fromJson(Object? raw) {
    if (raw is! Map) return empty;
    return KitGlassSurfaceOverride(
      frost: _readNum(raw['frost'], 0.0, 1.0),
      refraction: _readNum(raw['refraction'], 0.0, 1.5),
      rim: _readNum(raw['rim'], 0.0, 1.5),
      blur: _readNum(raw['blur'], 0.5, 1.5),
      convexity: _readNum(raw['convexity'], 0.0, 1.5),
      dispersion: _readNum(raw['dispersion'], 0.0, 1.0),
      saturation: _readNum(raw['saturation'], 0.6, 2.0),
    );
  }

  static bool _nearOrNull(double? a, double? b) =>
      a == b || (a != null && b != null && (a - b).abs() < 1e-4);

  @override
  bool operator ==(Object other) =>
      other is KitGlassSurfaceOverride &&
      _nearOrNull(frost, other.frost) &&
      _nearOrNull(refraction, other.refraction) &&
      _nearOrNull(rim, other.rim) &&
      _nearOrNull(blur, other.blur) &&
      _nearOrNull(convexity, other.convexity) &&
      _nearOrNull(dispersion, other.dispersion) &&
      _nearOrNull(saturation, other.saturation);

  @override
  int get hashCode => Object.hash(
    frost?.toStringAsFixed(4),
    refraction?.toStringAsFixed(4),
    rim?.toStringAsFixed(4),
    blur?.toStringAsFixed(4),
    convexity?.toStringAsFixed(4),
    dispersion?.toStringAsFixed(4),
    saturation?.toStringAsFixed(4),
  );
}

/// Continuous macOS Liquid Glass optical parameters resolved from a single
/// `frost` axis (`0.0` Clear crystal -> `1.0` Tinted frost) and [KitTier].
class KitLiquidGlassTuning {
  const KitLiquidGlassTuning({
    required this.blurSigma,
    required this.fillOpacity,
    required this.refraction,
    required this.dispersion,
    required this.saturation,
    required this.tintStrength,
    required this.thickness,
    required this.bevelWidthScale,
    required this.refractionDepthScale,
    required this.rimWidth,
    required this.rimFalloff,
    required this.lightIntensity,
    required this.edgeStrength,
    required this.oppositeLightStrength,
    required this.innerRimAlpha,
    required this.innerRimWidth,
    required this.innerRimTail,
    required this.innerRimReach,
    required this.outerRimAlpha,
    required this.outerRimWidth,
    this.convexity = 0.0,
    this.bevelDepthPx = 0.0,
  });

  final double blurSigma;
  final double fillOpacity;
  final double refraction;
  final double dispersion;
  final double saturation;
  final double tintStrength;
  final double thickness;
  final double bevelWidthScale;
  final double refractionDepthScale;
  final double rimWidth;
  final double rimFalloff;
  final double lightIntensity;
  final double edgeStrength;
  final double oppositeLightStrength;
  final double innerRimAlpha;
  final double innerRimWidth;
  final double innerRimTail;
  final double innerRimReach;
  final double outerRimAlpha;
  final double outerRimWidth;

  /// Effective 3D convex crystal pillow bevel intensity (`0.0..1.6`).
  final double convexity;

  /// Logical-pixel width of the curved inner refractive bevel cushion.
  final double bevelDepthPx;
}

double _lerpNum(double a, double b, double t) => a + (b - a) * t;

/// Computes 3D convex crystal pillow bevel intensity for independent floating
/// glass tiles (Control Centre modules and Module Studio `convex` cards).
/// General sheet popovers (Wi-Fi/Sound), menus, and Dock stay flat/sleek by
/// default unless customized explicitly.
double kitResolveControlCenterConvexity({
  required double frost,
  double convexityScale = 1.0,
}) =>
    (_lerpNum(0.68, 0.42, frost.clamp(0.0, 1.0).toDouble()) *
            convexityScale.clamp(0.0, 1.5).toDouble())
        .clamp(0.0, 1.6)
        .toDouble();

/// Computes macOS 26 size-adaptive Liquid Glass thickness, bevel, and
/// refraction scaling based on the control's short-edge logical dimension
/// (`shortEdgePt`), aligned with CoreAnimation's observed control-size bands:
/// - Compact pills (`<= 36 pt`, e.g. Edit Controls): thinner prism (`0.56x`)
///   so small pills stay crisp without corner distortion.
/// - 1-row tiles (`66 pt`, 1x1 circle / 2x1 pill / 4x1 slider): `0.72x`
///   thickness so small circular controls avoid fish-eyeing.
/// - 2x2 square cards (`144 pt`, Media / Stage Manager): `0.92x` plush pillow.
/// - Large subpage sheets (`>= 280 pt`, Wi-Fi / Bluetooth detail): calm
///   architectural bezel (`0.76x` thickness, `0.82x` refraction).
({double thicknessScale, double bevelScale, double refractionScale})
kitResolveSizeAdaptiveGlassScales(double? shortEdgePt) {
  if (shortEdgePt == null || !shortEdgePt.isFinite || shortEdgePt <= 0) {
    return (thicknessScale: 1.0, bevelScale: 1.0, refractionScale: 1.0);
  }
  final s = shortEdgePt.clamp(24.0, 480.0).toDouble();
  if (s <= 36.0) {
    return (thicknessScale: 0.56, bevelScale: 0.68, refractionScale: 0.85);
  }
  if (s <= 66.0) {
    final t = (s - 36.0) / 30.0;
    return (
      thicknessScale: _lerpNum(0.56, 0.72, t),
      bevelScale: _lerpNum(0.68, 0.82, t),
      refractionScale: _lerpNum(0.85, 0.92, t),
    );
  }
  if (s <= 144.0) {
    final t = (s - 66.0) / 78.0;
    return (
      thicknessScale: _lerpNum(0.72, 0.92, t),
      bevelScale: _lerpNum(0.82, 0.94, t),
      refractionScale: _lerpNum(0.92, 0.98, t),
    );
  }
  if (s <= 280.0) {
    final t = (s - 144.0) / 136.0;
    return (
      thicknessScale: _lerpNum(0.92, 0.76, t),
      bevelScale: _lerpNum(0.94, 0.78, t),
      refractionScale: _lerpNum(0.98, 0.82, t),
    );
  }
  return (thicknessScale: 0.76, bevelScale: 0.78, refractionScale: 0.82);
}

/// Resolves Control Centre Stagecraft glass brightness along the continuous
/// Clear (`0.0`) to Tinted (`1.0`) frost curve within Denial's real engine
/// clamp (`[-0.20, 0.20]`) so Clear stays luminous crystal over bright windows
/// while Tinted deepens cleanly into calm frost.
double kitResolveControlCenterBrightness({
  required double frost,
  bool systemDark = false,
}) {
  final f = frost.clamp(0.0, 1.0).toDouble();
  return systemDark ? _lerpNum(-0.165, -0.200, f) : _lerpNum(-0.155, -0.195, f);
}

/// Resolves Stagecraft glass brightness (`[-0.20, 0.20]`) for macOS Liquid Glass
/// surfaces. Light surfaces keep a subtle luminous lift (`+0.032 -> 0.0`), while
/// Dark surfaces clamp bright windows behind them into smoked charcoal (approximating
/// macOS Dark `DarkenOpacity` / `MaxLuma`) instead of washing out to gray.
double kitResolveLiquidGlassBrightness({
  required double frost,
  required KitTier tier,
  required bool dark,
  bool controlCenter = false,
  bool systemDark = false,
  bool hudPill = false,
}) {
  if (controlCenter) {
    return kitResolveControlCenterBrightness(
      frost: frost,
      systemDark: systemDark,
    );
  }
  final f = frost.clamp(0.0, 1.0).toDouble();
  if (hudPill) {
    // Calibrated from macOS 27 NSGlassEffectView.Style.clear + 3-stop color-bar
    // measurements (`light_0.5`: B=31.9 W=205.3, `dark_0.5`: B=31.9 W=205.0 —
    // appearance-invariant clear smoked glass across Light and Dark).
    return _lerpNum(-0.100, -0.135, f);
  }
  if (!dark) return 0.032 * (1.0 - f);
  return switch (tier) {
    KitTier.dock => _lerpNum(-0.08, -0.12, f),
    _ => _lerpNum(-0.13, -0.16, f),
  };
}

/// Computes unified Liquid Glass optical parameters along a single continuous
/// `Clear (0.0) <-> Tinted (1.0)` curve calibrated to macOS's distinct
/// per-surface glass variants:
/// - [KitTier.dock]: clear flat-slab glass with low blur and calm edge refraction.
/// - [KitTier.menu]: high-legibility regular frosted glass for Dock/bar/context
///   menus with minimal corner refraction (zero fish-eye distortion).
/// - [KitTier.popover]: expressive 3D convex sculptural Liquid Glass for Control
///   Centre, HUDs, and menu-bar popovers.
/// - [KitTier.card]: balanced medium-refraction glass for desktop widgets,
///   notification cards, and glass bar backdrops.
KitLiquidGlassTuning kitResolveMacLiquidGlass({
  required double frost,
  required KitTier tier,
  bool dark = false,
  bool controlCenter = false,
  bool systemDark = false,
  bool hudPill = false,
  double refractionScale = 1.0,
  double rimScale = 1.0,
  double blurScale = 1.0,
  double convexityScale = 1.0,
  double dispersion = 0.0,
  double saturationScale = 1.0,
}) {
  final f = frost.clamp(0.0, 1.0).toDouble();
  final r = refractionScale.clamp(0.0, 1.5).toDouble();
  final rim = rimScale.clamp(0.0, 1.5).toDouble();
  final b = blurScale.clamp(0.3, 2.0).toDouble();
  final c = convexityScale.clamp(0.0, 1.5).toDouble();
  final d = dispersion.clamp(0.0, 1.0).toDouble();
  final sat = saturationScale.clamp(0.6, 2.0).toDouble();
  final ({
    double sigmaMin,
    double sigmaMax,
    double opMin,
    double opMax,
    double refrMin,
    double refrMax,
    double thickMin,
    double thickMax,
    double bevelMin,
    double bevelMax,
    double depthMin,
    double depthMax,
    double lightMin,
    double lightMax,
    double edgeMin,
    double edgeMax,
    double oppMin,
    double oppMax,
    double innerAlphaMin,
    double innerAlphaMax,
    double innerWidthMin,
    double innerWidthMax,
    double innerTailMin,
    double innerTailMax,
    double innerReachMin,
    double innerReachMax,
    double outerAlphaMin,
    double outerAlphaMax,
    double rimWidthMin,
    double rimWidthMax,
    double tintMin,
    double tintMax,
    double satMin,
    double satMax,
    double convexMin,
    double convexMax,
    double bevelPxMin,
    double bevelPxMax,
  }) spec = switch (tier) {
    KitTier.dock => (
      // Calibrated to macOS Dock bar Clear (6.1pt blur, 20pt refractive
      // lip, crisp white tint) to Tinted curve: keeps text legible behind Clear
      // and Balanced docks while giving the top/bottom edges expressive liquid
      // refraction.
      sigmaMin: 2.0,
      sigmaMax: 14.0,
      opMin: dark ? 0.06 : 0.12,
      opMax: dark ? 0.16 : 0.24,
      refrMin: 0.56,
      refrMax: 0.20,
      thickMin: 22.0,
      thickMax: 14.0,
      bevelMin: 1.15,
      bevelMax: 0.78,
      depthMin: 1.35,
      depthMax: 0.85,
      lightMin: 0.88,
      lightMax: 0.50,
      edgeMin: 0.84,
      edgeMax: 0.46,
      oppMin: 0.60,
      oppMax: 0.32,
      innerAlphaMin: 0.56,
      innerAlphaMax: 0.28,
      innerWidthMin: 0.92,
      innerWidthMax: 0.64,
      innerTailMin: 0.06,
      innerTailMax: 0.02,
      innerReachMin: 4.2,
      innerReachMax: 1.8,
      outerAlphaMin: 0.16,
      outerAlphaMax: 0.10,
      rimWidthMin: 1.00,
      rimWidthMax: 0.68,
      tintMin: 0.0,
      tintMax: 0.02,
      satMin: 1.24,
      satMax: 1.10,
      convexMin: 0.0,
      convexMax: 0.0,
      bevelPxMin: 0.0,
      bevelPxMax: 0.0,
    ),
    KitTier.menu => (
      // Calibrated from macOS 27 NSGlassEffectView (style=0) + 3-stop color-bar
      // Apple Menu captures (Light B=164->201 W=247 sigma=9.5->12pt; Dark B=56 W=77).
      sigmaMin: 9.5,
      sigmaMax: 18.0,
      opMin: dark ? 0.46 : 0.56,
      opMax: dark ? 0.76 : 0.82,
      refrMin: 0.14,
      refrMax: 0.04,
      thickMin: 10.0,
      thickMax: 7.0,
      bevelMin: 0.64,
      bevelMax: 0.42,
      depthMin: 0.62,
      depthMax: 0.38,
      lightMin: 0.66,
      lightMax: 0.30,
      edgeMin: 0.58,
      edgeMax: 0.26,
      oppMin: 0.40,
      oppMax: 0.16,
      innerAlphaMin: 0.68,
      innerAlphaMax: 0.32,
      innerWidthMin: 0.92,
      innerWidthMax: 0.62,
      innerTailMin: 0.04,
      innerTailMax: 0.018,
      innerReachMin: 3.2,
      innerReachMax: 1.5,
      outerAlphaMin: dark ? 0.28 : 0.18,
      outerAlphaMax: dark ? 0.20 : 0.12,
      rimWidthMin: 0.85,
      rimWidthMax: 0.58,
      tintMin: 0.015,
      tintMax: 0.08,
      satMin: 1.20,
      satMax: 1.08,
      convexMin: 0.0,
      convexMax: 0.0,
      bevelPxMin: 0.0,
      bevelPxMax: 0.0,
    ),
    KitTier.popover =>
      hudPill
          // Calibrated from macOS 27 NSGlassEffectView.Style.clear + 3-stop
          // color-bar captures (`0.0 Clear` crisp 3pt water glass -> `0.5` 8pt ->
          // `1.0 Tinted` 18pt frost; invariant across Light/Dark: B~32, W~205).
          ? (
              sigmaMin: 3.0,
              sigmaMax: 18.0,
              opMin: 0.125,
              opMax: 0.220,
              refrMin: 0.48,
              refrMax: 0.14,
              thickMin: 20.0,
              thickMax: 10.0,
              bevelMin: 1.12,
              bevelMax: 0.58,
              depthMin: 1.18,
              depthMax: 0.62,
              lightMin: 0.56,
              lightMax: 0.26,
              edgeMin: 0.48,
              edgeMax: 0.24,
              oppMin: 0.88,
              oppMax: 0.48,
              innerAlphaMin: 0.46,
              innerAlphaMax: 0.24,
              innerWidthMin: 1.05,
              innerWidthMax: 0.75,
              innerTailMin: 0.36,
              innerTailMax: 0.16,
              innerReachMin: 6.5,
              innerReachMax: 3.8,
              outerAlphaMin: dark ? 0.20 : 0.24,
              outerAlphaMax: dark ? 0.15 : 0.18,
              rimWidthMin: 2.40,
              rimWidthMax: 1.40,
              tintMin: 0.135,
              tintMax: 0.200,
              satMin: 1.00,
              satMax: 1.06,
              convexMin: 0.0,
              convexMax: 0.0,
              bevelPxMin: 0.0,
              bevelPxMax: 0.0,
            )
          : controlCenter
          // Control Centre floating modules preserve macOS Tahoe's calibrated
          // bidirectional levels face (luminous translucent white veil over
          // high-chroma refracted backdrop) and restrained 3D convex meniscus
          // while ramping optical blur (12.0 -> 24.0), black tint compression,
          // and gentle frost fill (0.105 -> 0.255) across Clear, Balanced, and
          // Tinted without ever burying background color under opaque gray.
          ? (
              sigmaMin: 12.0,
              sigmaMax: 24.0,
              opMin: 0.105,
              opMax: systemDark ? 0.215 : 0.255,
              refrMin: 0.34,
              refrMax: 0.24,
              thickMin: 21.0,
              thickMax: 17.0,
              bevelMin: 0.96,
              bevelMax: 0.84,
              depthMin: 0.96,
              depthMax: 0.76,
              lightMin: 1.28,
              lightMax: 1.06,
              edgeMin: 1.12,
              edgeMax: 0.94,
              oppMin: 1.00,
              oppMax: 0.96,
              innerAlphaMin: 0.86,
              innerAlphaMax: 0.68,
              innerWidthMin: 1.00,
              innerWidthMax: 0.88,
              innerTailMin: 0.0,
              innerTailMax: 0.0,
              innerReachMin: 0.0,
              innerReachMax: 0.0,
              outerAlphaMin: 0.045,
              outerAlphaMax: 0.045,
              rimWidthMin: 2.15,
              rimWidthMax: 1.75,
              tintMin: 0.115,
              tintMax: 0.215,
              satMin: 1.77,
              satMax: 1.64,
              convexMin: 0.68,
              convexMax: 0.42,
              bevelPxMin: 13.5,
              bevelPxMax: 10.0,
            )
          // General floating sheet popovers (Wi-Fi, Sound, Bluetooth, Spotlight,
          // Cmd+Tab): calibrated from macOS 27 NSGlassEffectView (style=0:
          // B=0.40 W=0.96 + fill 0.0->0.2->0.5) & 3-stop color-bar captures
          // (`0.44 -> 0.80` light, `0.40 -> 0.78` dark, blur `9.0 -> 18.0`).
          : (
              sigmaMin: 9.0,
              sigmaMax: 18.0,
              opMin: dark ? 0.40 : 0.44,
              opMax: dark ? 0.78 : 0.80,
              refrMin: 0.30,
              refrMax: 0.09,
              thickMin: 15.0,
              thickMax: 9.5,
              bevelMin: 0.82,
              bevelMax: 0.56,
              depthMin: 0.88,
              depthMax: 0.58,
              lightMin: 0.90,
              lightMax: 0.44,
              edgeMin: 0.82,
              edgeMax: 0.38,
              oppMin: 0.60,
              oppMax: 0.28,
              innerAlphaMin: 0.58,
              innerAlphaMax: 0.28,
              innerWidthMin: 0.88,
              innerWidthMax: 0.60,
              innerTailMin: 0.035,
              innerTailMax: 0.015,
              innerReachMin: 3.4,
              innerReachMax: 1.8,
              outerAlphaMin: dark ? 0.12 : 0.06,
              outerAlphaMax: dark ? 0.06 : 0.04,
              rimWidthMin: 0.95,
              rimWidthMax: 0.60,
              tintMin: 0.015,
              tintMax: 0.09,
              satMin: 1.18,
              satMax: 1.08,
              convexMin: 0.0,
              convexMax: 0.0,
              bevelPxMin: 0.0,
              bevelPxMax: 0.0,
            ),
    KitTier.card => (
      // Calibrated from macOS 27 Notification Center cards & banners over
      // 3-stop color bars: keeps clean legibility at Clear (0.0) without dark
      // stripes punching through notification text.
      sigmaMin: 9.0,
      sigmaMax: 20.0,
      opMin: dark ? 0.34 : 0.44,
      opMax: dark ? 0.64 : 0.74,
      refrMin: 0.22,
      refrMax: 0.07,
      thickMin: 14.0,
      thickMax: 9.0,
      bevelMin: 0.76,
      bevelMax: 0.50,
      depthMin: 0.78,
      depthMax: 0.52,
      lightMin: 0.82,
      lightMax: 0.40,
      edgeMin: 0.78,
      edgeMax: 0.36,
      oppMin: 0.54,
      oppMax: 0.24,
      innerAlphaMin: 0.60,
      innerAlphaMax: 0.26,
      innerWidthMin: 0.96,
      innerWidthMax: 0.62,
      innerTailMin: 0.05,
      innerTailMax: 0.02,
      innerReachMin: 3.8,
      innerReachMax: 1.6,
      outerAlphaMin: 0.16,
      outerAlphaMax: 0.06,
      rimWidthMin: 0.95,
      rimWidthMax: 0.65,
      tintMin: 0.02,
      tintMax: 0.10,
      satMin: 1.18,
      satMax: 1.08,
      convexMin: 0.0,
      convexMax: 0.0,
      bevelPxMin: 0.0,
      bevelPxMax: 0.0,
    ),
  };

  final baseRefraction = _lerpNum(spec.refrMin, spec.refrMax, f);
  final baseThickness = _lerpNum(spec.thickMin, spec.thickMax, f);
  final baseBevel = _lerpNum(spec.bevelMin, spec.bevelMax, f);
  final baseDepth = _lerpNum(spec.depthMin, spec.depthMax, f);
  final baseLight = _lerpNum(spec.lightMin, spec.lightMax, f);
  final baseEdge = _lerpNum(spec.edgeMin, spec.edgeMax, f);
  final baseOppLight = _lerpNum(spec.oppMin, spec.oppMax, f);
  final baseInnerAlpha = _lerpNum(spec.innerAlphaMin, spec.innerAlphaMax, f);
  final baseOuterAlpha = _lerpNum(spec.outerAlphaMin, spec.outerAlphaMax, f);
  final baseConvex = _lerpNum(spec.convexMin, spec.convexMax, f);
  final baseBevelPx = _lerpNum(spec.bevelPxMin, spec.bevelPxMax, f);
  // Scale lens geometry gently around baseline 1.0; only surfaces that opt in
  // (Control Centre floating cards, per-surface convexity overrides, or
  // explicit `convex` cards) apply the 3D pillow cushion (`bevelDepthPx` falls
  // back to the canonical popover pillow depth when an external override opts in).
  final convexLensGain = baseConvex > 0.001 ? 0.72 + 0.28 * c : 1.0;
  final double resolvedConvexity = (baseConvex * c).clamp(0.0, 1.6).toDouble();
  final double resolvedBevelPx =
      ((baseBevelPx > 0 ? baseBevelPx : _lerpNum(11.0, 5.8, f)) * convexLensGain)
          .clamp(0.0, 22.0)
          .toDouble();

  return KitLiquidGlassTuning(
    blurSigma: (_lerpNum(spec.sigmaMin, spec.sigmaMax, f) * b)
        .clamp(1.5, 42.0)
        .toDouble(),
    fillOpacity: _lerpNum(spec.opMin, spec.opMax, f),
    refraction: (baseRefraction * r).clamp(0.0, 1.0).toDouble(),
    dispersion: d,
    saturation: (_lerpNum(spec.satMin, spec.satMax, f) * sat)
        .clamp(0.5, 2.0)
        .toDouble(),
    tintStrength: _lerpNum(spec.tintMin, spec.tintMax, f),
    thickness: (_lerpNum(6.0, baseThickness, r) * convexLensGain)
        .clamp(4.0, 64.0)
        .toDouble(),
    bevelWidthScale: (_lerpNum(0.35, baseBevel, r) * convexLensGain)
        .clamp(0.35, 2.5)
        .toDouble(),
    refractionDepthScale: (_lerpNum(0.25, baseDepth, r) * convexLensGain)
        .clamp(0.25, 2.5)
        .toDouble(),
    rimWidth: _lerpNum(spec.rimWidthMin, spec.rimWidthMax, f),
    rimFalloff: controlCenter
        ? _lerpNum(0.68, 0.90, f)
        : hudPill
        ? _lerpNum(0.55, 0.90, f)
        : _lerpNum(1.10, 1.55, f),
    lightIntensity: (baseLight * rim).clamp(0.0, 2.0).toDouble(),
    edgeStrength: (baseEdge * rim).clamp(0.0, 2.0).toDouble(),
    oppositeLightStrength: (baseOppLight * rim).clamp(0.0, 2.0).toDouble(),
    innerRimAlpha: (baseInnerAlpha * rim).clamp(0.0, 1.0).toDouble(),
    innerRimWidth: _lerpNum(spec.innerWidthMin, spec.innerWidthMax, f),
    innerRimTail: _lerpNum(spec.innerTailMin, spec.innerTailMax, f),
    innerRimReach: _lerpNum(spec.innerReachMin, spec.innerReachMax, f),
    outerRimAlpha: (baseOuterAlpha * rim).clamp(0.0, 1.0).toDouble(),
    outerRimWidth: controlCenter ? 0.50 : _lerpNum(0.60, 0.45, f),
    convexity: resolvedConvexity,
    bevelDepthPx: resolvedBevelPx,
  );
}

/// A colour the theme or the look decides when the material is drawn.
enum KitRole {
  /// The shell's panel colour at the shell's panel opacity, made solid by a
  /// look that blurs nothing.
  panel,

  /// The theme's surface colour, as the dock has always been filled.
  surface,

  /// The line the look draws around a panel: a hairline, or its accent.
  border,

  /// The theme's hairline, whatever the look.
  hairline,

  /// The theme's shadow colour.
  shadow,
}

/// A colour of a material: fixed, or one of the theme's.
class KitTone {
  /// [rgb] is 0xRRGGBB.
  const KitTone(this.rgb, double this.alpha) : role = null;

  /// The theme's colour for [role]. With [alpha] the colour takes that
  /// opacity in place of its own.
  const KitTone.of(KitRole this.role, {this.alpha}) : rgb = 0;

  static const int black = 0x000000;
  static const int white = 0xffffff;

  final int rgb;
  final double? alpha;
  final KitRole? role;

  bool get fixed => role == null;
}

/// Which sides of a surface a line runs along. On a surface that stands
/// upright (a dock on a side edge) the two swap, so [topBottom] is always
/// the long sides.
enum KitEdges { all, topBottom, ends, specular }

/// A line along a surface's edge.
///
/// A line that is not all the way round fades out along the corners. With a
/// [tail] it also glows inward: [tail] is the opacity of that glow at the
/// line, falling to nothing [reach] further in. That is how a rim that
/// catches light looks: one bright pixel and a soft slope behind it.
class KitLine {
  const KitLine(
    this.tone, {
    this.width,
    this.edges = KitEdges.all,
    this.tail = 0,
    this.reach = 0,
  });

  final KitTone tone;

  /// Null takes the width the look gives its panel lines.
  final double? width;
  final KitEdges edges;
  final double tail;
  final double reach;
}

/// A shadow under a surface.
class KitShadow {
  const KitShadow(
    this.tone, {
    required this.blur,
    required this.dy,
    this.byLook = false,
  });

  final KitTone tone;

  /// The blur radius, as a box shadow counts it.
  final double blur;
  final double dy;

  /// Whether the look's own shadow strength scales it.
  final bool byLook;

  /// The Gaussian's sigma for [blur], by the engine's own rule.
  double get sigma => blur > 0 ? blur * 0.57735 + 0.5 : 0;
}

/// One surface in one appearance.
class KitMaterial {
  const KitMaterial({
    required this.fill,
    this.sigma,
    this.strength = 1,
    this.saturation = 1,
    this.radius,
    this.continuous = true,
    this.outer,
    this.inner,
    this.shadow,
    this.solid = 0.9,
  });

  /// The blur's sigma in logical pixels. Null follows the shell: the blur
  /// level the user chose, at [strength].
  final double? sigma;

  /// The share of the shell's own blur, where [sigma] is null.
  final double strength;

  final KitTone fill;

  /// How much the backdrop's colour is pushed away from its own grey before
  /// the fill goes over it; 1 leaves it alone.
  final double saturation;

  /// The corner radius this surface has when its owner names none.
  final double? radius;

  /// Continuous corners, or plain arcs.
  final bool continuous;

  /// A line just outside the edge, and one just inside.
  final KitLine? outer;
  final KitLine? inner;
  final KitShadow? shadow;

  /// The least the fill covers while the surface is told not to blur, as a
  /// card is while it moves.
  final double solid;

  KitMaterial copyWith({
    double? sigma,
    KitTone? fill,
    KitLine? Function()? outer,
    KitLine? Function()? inner,
  }) => KitMaterial(
    fill: fill ?? this.fill,
    sigma: sigma ?? this.sigma,
    strength: strength,
    saturation: saturation,
    radius: radius,
    continuous: continuous,
    outer: outer == null ? this.outer : outer(),
    inner: inner == null ? this.inner : inner(),
    shadow: shadow,
    solid: solid,
  );
}

/// A surface in the dark appearance and in the light one.
class KitMaterialPair {
  const KitMaterialPair({required this.dark, required this.light});

  const KitMaterialPair.same(KitMaterial both) : dark = both, light = both;

  final KitMaterial dark;
  final KitMaterial light;

  KitMaterial of({required bool dark}) => dark ? this.dark : light;
}

/// How a column of cards is laid out, which belongs with the card's
/// material: the two were measured together.
class KitCardLayout {
  const KitCardLayout({
    required this.width,
    required this.gap,
    required this.edge,
    required this.peek,
    required this.inset,
    required this.dim,
    required this.dimReach,
  });

  /// A card's width, the space between two, and from the screen's edge.
  final double width;
  final double gap;
  final double edge;

  /// A folded stack: how much of each card behind shows under the one in
  /// front, and how much narrower it is on either side.
  final double peek;
  final double inset;

  /// How dark the wallpaper gets behind the whole column, and how far past
  /// the cards that takes to fade out.
  final double dim;
  final double dimReach;
}

/// A look's materials.
class KitMaterials {
  const KitMaterials({
    required this.dock,
    required this.popover,
    required this.menu,
    required this.card,
    required this.cardLayout,
  });

  final KitMaterialPair dock;
  final KitMaterialPair popover;
  final KitMaterialPair menu;
  final KitMaterialPair card;
  final KitCardLayout cardLayout;

  KitMaterialPair tier(KitTier tier) => switch (tier) {
    KitTier.dock => dock,
    KitTier.popover => popover,
    KitTier.menu => menu,
    KitTier.card => card,
  };

  static const KitMaterial _shellPanel = KitMaterial(
    fill: KitTone.of(KitRole.panel),
    inner: KitLine(KitTone.of(KitRole.border)),
    shadow: KitShadow(
      KitTone.of(KitRole.shadow, alpha: 0.30),
      blur: 36,
      dy: 14,
      byLook: true,
    ),
  );

  /// The shell's own surfaces, which the Denial, Soft and Terminal looks
  /// share. Everything comes from the theme and from the look's few
  /// numbers (how wide its line is, whether it fills solid, how much shadow
  /// it casts), so these are the values those looks have always drawn.
  static const KitMaterials shell = KitMaterials(
    dock: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.surface),
        radius: 20,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.hairline, alpha: 0.7), width: 1),
      ),
    ),
    popover: KitMaterialPair.same(_shellPanel),
    menu: KitMaterialPair.same(_shellPanel),
    card: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 22,
        inner: KitLine(KitTone.of(KitRole.hairline), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.2),
          blur: 13,
          dy: 4,
        ),
      ),
    ),
    cardLayout: KitCardLayout(
      width: 372,
      gap: 10,
      edge: 10,
      peek: 8,
      inset: 12,
      dim: 0.36,
      dimReach: 180,
    ),
  );

  /// Measured on macOS, from screenshots over a test wallpaper of hard
  /// edges, grey steps and pure colours. Each surface was fitted as
  ///
  ///     out = k * Sat(s) * blur(backdrop, sigma) + t
  ///
  /// on sRGB-encoded values, which is a fill of opacity 1 - k and colour
  /// t / (1 - k) over a blurred, saturated backdrop. Lengths are points,
  /// used here as logical pixels.
  ///
  /// The dark surfaces also lift their mid-tones (a curve near b^0.7). A
  /// colour matrix cannot bend: any gain and offset is only another fill,
  /// and a gain that clips would flatten the wallpaper's highlights. So
  /// mid-greys come out up to 4% darker than measured.
  static const KitMaterials mac = KitMaterials(
    dock: KitMaterialPair(
      dark: KitMaterial(
        sigma: 1.6,
        fill: KitTone(0x222222, 0.36),
        saturation: 2.0,
        radius: 20,
        outer: KitLine(
          KitTone(KitTone.black, 0.4),
          width: 0.5,
          edges: KitEdges.ends,
        ),
        inner: KitLine(
          KitTone(KitTone.white, 0.30),
          width: 1,
          edges: KitEdges.topBottom,
          tail: 0.07,
          reach: 7,
        ),
      ),
      light: KitMaterial(
        sigma: 1.6,
        fill: KitTone(0x979797, 0.25),
        saturation: 1.7,
        radius: 20,
        outer: KitLine(
          KitTone(KitTone.black, 0.4),
          width: 0.5,
          edges: KitEdges.ends,
        ),
        inner: KitLine(
          KitTone(KitTone.white, 0.5),
          width: 1,
          edges: KitEdges.topBottom,
          tail: 0.07,
          reach: 7,
        ),
      ),
    ),
    popover: KitMaterialPair(
      dark: KitMaterial(
        sigma: 10,
        fill: KitTone(0x454545, 0.72),
        saturation: 2.4,
        radius: 18,
        outer: KitLine(KitTone(KitTone.black, 0.76), width: 0.5),
        inner: KitLine(KitTone(KitTone.white, 0.12), width: 1),
        shadow: KitShadow(KitTone(KitTone.black, 0.24), blur: 28, dy: 8),
      ),
      light: KitMaterial(
        sigma: 10,
        fill: KitTone(0xf5f5f5, 0.57),
        saturation: 1.3,
        radius: 18,
        outer: KitLine(KitTone(KitTone.black, 0.28), width: 0.5),
        inner: KitLine(KitTone(KitTone.white, 0.6), width: 1),
        shadow: KitShadow(KitTone(KitTone.black, 0.16), blur: 26, dy: 8),
      ),
    ),
    // A menu's saturation could not be measured (too little colour behind
    // it), so it borrows the popover's.
    menu: KitMaterialPair(
      dark: KitMaterial(
        sigma: 13,
        fill: KitTone(0x494b53, 0.63),
        saturation: 2.4,
        radius: 13,
        outer: KitLine(KitTone(KitTone.black, 0.85), width: 0.5),
        inner: KitLine(KitTone(KitTone.white, 0.2), width: 1),
        shadow: KitShadow(KitTone(KitTone.black, 0.20), blur: 16, dy: 2),
      ),
      light: KitMaterial(
        sigma: 13,
        fill: KitTone(0xf9f9f9, 0.83),
        saturation: 1.3,
        radius: 13,
        outer: KitLine(KitTone(KitTone.black, 0.30), width: 0.5),
        inner: KitLine(KitTone(KitTone.white, 0.6), width: 1),
        shadow: KitShadow(KitTone(KitTone.black, 0.18), blur: 16, dy: 2),
      ),
    ),
    card: KitMaterialPair(
      dark: KitMaterial(
        sigma: 10,
        fill: KitTone(0x474747, 0.52),
        saturation: 1.7,
        radius: 28,
        inner: KitLine(
          KitTone(KitTone.white, 0.15),
          width: 1,
          edges: KitEdges.topBottom,
        ),
        shadow: KitShadow(KitTone(KitTone.black, 0.03), blur: 12, dy: 2),
      ),
      light: KitMaterial(
        sigma: 12,
        fill: KitTone(0xd7d7d7, 0.63),
        saturation: 1.8,
        radius: 28,
        outer: KitLine(KitTone(KitTone.black, 0.11), width: 0.5),
        inner: KitLine(KitTone(KitTone.white, 0.6), width: 1),
        shadow: KitShadow(KitTone(KitTone.black, 0.03), blur: 12, dy: 2),
      ),
    ),
    cardLayout: KitCardLayout(
      width: 344,
      gap: 6,
      edge: 16,
      peek: 8,
      inset: 10,
      dim: 0.20,
      dimReach: 100,
    ),
  );

  /// GNOME Adwaita: crisp rounded opaque popovers with subtle border & shadow.
  static const KitMaterials gnome = KitMaterials(
    dock: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.surface),
        radius: 22,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.58), width: 1),
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.surface),
        radius: 22,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.52), width: 1),
      ),
    ),
    popover: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 18,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.72), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.28),
          blur: 28,
          dy: 8,
          byLook: true,
        ),
        solid: 0.98,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 18,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.65), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.15),
          blur: 28,
          dy: 8,
          byLook: true,
        ),
        solid: 0.98,
      ),
    ),
    menu: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 12,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.72), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.26),
          blur: 22,
          dy: 6,
          byLook: true,
        ),
        solid: 0.98,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 12,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.65), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.14),
          blur: 22,
          dy: 6,
          byLook: true,
        ),
        solid: 0.98,
      ),
    ),
    card: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 16,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.70), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.22),
          blur: 18,
          dy: 4,
          byLook: true,
        ),
        solid: 0.98,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 16,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.62), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.12),
          blur: 18,
          dy: 4,
          byLook: true,
        ),
        solid: 0.98,
      ),
    ),
    cardLayout: KitCardLayout(
      width: 368,
      gap: 8,
      edge: 12,
      peek: 6,
      inset: 10,
      dim: 0.12,
      dimReach: 140,
    ),
  );

  /// Windows 11 Fluent Acrylic: creamy high-frost blurred 8 px rounded flyouts
  /// and crisp elevation hairlines matching Fluent 2 / WinUI 3.
  static const KitMaterials windows = KitMaterials(
    dock: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.surface),
        sigma: 28,
        radius: 0,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.62), width: 1),
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.surface),
        sigma: 28,
        radius: 0,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.56), width: 1),
      ),
    ),
    popover: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        sigma: 32,
        radius: 8,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.78), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.34),
          blur: 32,
          dy: 10,
          byLook: true,
        ),
        solid: 0.96,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        sigma: 32,
        radius: 8,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.70), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.18),
          blur: 32,
          dy: 10,
          byLook: true,
        ),
        solid: 0.96,
      ),
    ),
    menu: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        sigma: 30,
        radius: 8,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.76), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.30),
          blur: 24,
          dy: 8,
          byLook: true,
        ),
        solid: 0.96,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        sigma: 30,
        radius: 8,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.68), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.16),
          blur: 24,
          dy: 8,
          byLook: true,
        ),
        solid: 0.96,
      ),
    ),
    card: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        sigma: 30,
        radius: 8,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.74), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.26),
          blur: 20,
          dy: 6,
          byLook: true,
        ),
        solid: 0.96,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        sigma: 30,
        radius: 8,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.66), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.15),
          blur: 20,
          dy: 6,
          byLook: true,
        ),
        solid: 0.96,
      ),
    ),
    cardLayout: KitCardLayout(
      width: 360,
      gap: 8,
      edge: 12,
      peek: 6,
      inset: 10,
      dim: 0.08,
      dimReach: 120,
    ),
  );

  /// KDE Plasma Breeze: translucent blurred 6 px panels with crisp Breeze rim.
  static const KitMaterials plasma = KitMaterials(
    dock: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.surface),
        sigma: 10,
        radius: 8,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.60), width: 1),
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.surface),
        sigma: 10,
        radius: 8,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.54), width: 1),
      ),
    ),
    popover: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        sigma: 12,
        radius: 6,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.72), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.24),
          blur: 22,
          dy: 6,
          byLook: true,
        ),
        solid: 0.96,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        sigma: 12,
        radius: 6,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.65), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.14),
          blur: 22,
          dy: 6,
          byLook: true,
        ),
        solid: 0.96,
      ),
    ),
    menu: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        sigma: 12,
        radius: 6,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.72), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.22),
          blur: 18,
          dy: 4,
          byLook: true,
        ),
        solid: 0.96,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        sigma: 12,
        radius: 6,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.65), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.12),
          blur: 18,
          dy: 4,
          byLook: true,
        ),
        solid: 0.96,
      ),
    ),
    card: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        sigma: 12,
        radius: 6,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.70), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.20),
          blur: 16,
          dy: 4,
          byLook: true,
        ),
        solid: 0.96,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        sigma: 12,
        radius: 6,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.62), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.12),
          blur: 16,
          dy: 4,
          byLook: true,
        ),
        solid: 0.96,
      ),
    ),
    cardLayout: KitCardLayout(
      width: 356,
      gap: 8,
      edge: 12,
      peek: 6,
      inset: 10,
      dim: 0.10,
      dimReach: 120,
    ),
  );

  /// Material 3: generous rounded containers with borderless elevation.
  static const KitMaterials material = KitMaterials(
    dock: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.surface),
        radius: 16,
        continuous: true,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.surface),
        radius: 16,
        continuous: true,
      ),
    ),
    popover: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 24,
        continuous: true,
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.26),
          blur: 28,
          dy: 8,
          byLook: true,
        ),
        solid: 0.98,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 24,
        continuous: true,
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.14),
          blur: 28,
          dy: 8,
          byLook: true,
        ),
        solid: 0.98,
      ),
    ),
    menu: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 16,
        continuous: true,
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.24),
          blur: 20,
          dy: 6,
          byLook: true,
        ),
        solid: 0.98,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 16,
        continuous: true,
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.12),
          blur: 20,
          dy: 6,
          byLook: true,
        ),
        solid: 0.98,
      ),
    ),
    card: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 22,
        continuous: true,
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.20),
          blur: 18,
          dy: 4,
          byLook: true,
        ),
        solid: 0.98,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 22,
        continuous: true,
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.12),
          blur: 18,
          dy: 4,
          byLook: true,
        ),
        solid: 0.98,
      ),
    ),
    cardLayout: KitCardLayout(
      width: 368,
      gap: 8,
      edge: 12,
      peek: 6,
      inset: 10,
      dim: 0.16,
      dimReach: 140,
    ),
  );

  /// Noctalia Midnight: softly rounded edge-attached indigo/ivory panels.
  static const KitMaterials noctalia = KitMaterials(
    dock: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.surface),
        radius: 16,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.55), width: 1),
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.surface),
        radius: 16,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.50), width: 1),
      ),
    ),
    popover: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 14,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.70), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.22),
          blur: 18,
          dy: 6,
          byLook: true,
        ),
        solid: 0.96,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 14,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.62), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.12),
          blur: 18,
          dy: 6,
          byLook: true,
        ),
        solid: 0.96,
      ),
    ),
    menu: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 12,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.68), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.20),
          blur: 14,
          dy: 4,
          byLook: true,
        ),
        solid: 0.96,
      ),
    ),
    card: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 14,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.68), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.16),
          blur: 14,
          dy: 4,
          byLook: true,
        ),
        solid: 0.96,
      ),
    ),
    cardLayout: KitCardLayout(
      width: 356,
      gap: 8,
      edge: 12,
      peek: 6,
      inset: 10,
      dim: 0.14,
      dimReach: 130,
    ),
  );

  /// HyprPanel Catppuccin: compact 10 px flat dark/light module cards.
  static const KitMaterials hyprpanel = KitMaterials(
    dock: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.surface),
        radius: 12,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.65), width: 1),
      ),
    ),
    popover: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 10,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.72), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.16),
          blur: 14,
          dy: 4,
          byLook: true,
        ),
        solid: 0.97,
      ),
    ),
    menu: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 10,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.72), width: 1),
        solid: 0.97,
      ),
    ),
    card: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 10,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.72), width: 1),
        solid: 0.97,
      ),
    ),
    cardLayout: KitCardLayout(
      width: 356,
      gap: 8,
      edge: 10,
      peek: 6,
      inset: 10,
      dim: 0.12,
      dimReach: 120,
    ),
  );

  /// Caelestia: minimal fused rounded Material-tinted surfaces.
  static const KitMaterials caelestia = KitMaterials(
    dock: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.surface),
        radius: 18,
        continuous: true,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.55), width: 1),
      ),
    ),
    popover: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 18,
        continuous: true,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.65), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.22),
          blur: 20,
          dy: 6,
          byLook: true,
        ),
        solid: 0.96,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 18,
        continuous: true,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.58), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.12),
          blur: 20,
          dy: 6,
          byLook: true,
        ),
        solid: 0.96,
      ),
    ),
    menu: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 14,
        continuous: true,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.62), width: 1),
        solid: 0.96,
      ),
    ),
    card: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 16,
        continuous: true,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.62), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.16),
          blur: 14,
          dy: 4,
          byLook: true,
        ),
        solid: 0.96,
      ),
    ),
    cardLayout: KitCardLayout(
      width: 360,
      gap: 8,
      edge: 12,
      peek: 6,
      inset: 10,
      dim: 0.14,
      dimReach: 130,
    ),
  );

  /// Ax-Shell: pure-black (`#000000`) borderless pill-rounded notch-attached
  /// panels in dark mode paired with soft tonal cards in light mode.
  static const KitMaterials axshell = KitMaterials(
    dock: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone(0x000000, 0.96),
        radius: 18,
        continuous: true,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.surface),
        radius: 18,
        continuous: true,
      ),
    ),
    popover: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone(0x000000, 0.98),
        radius: 20,
        continuous: true,
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.28),
          blur: 24,
          dy: 8,
          byLook: true,
        ),
        solid: 0.98,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 20,
        continuous: true,
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.16),
          blur: 22,
          dy: 6,
          byLook: true,
        ),
        solid: 0.96,
      ),
    ),
    menu: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone(0x000000, 0.98),
        radius: 14,
        continuous: true,
        solid: 0.98,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 14,
        continuous: true,
        solid: 0.96,
      ),
    ),
    card: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone(0x000000, 0.98),
        radius: 16,
        continuous: true,
        solid: 0.98,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 16,
        continuous: true,
        solid: 0.96,
      ),
    ),
    cardLayout: KitCardLayout(
      width: 360,
      gap: 8,
      edge: 12,
      peek: 6,
      inset: 10,
      dim: 0.14,
      dimReach: 130,
    ),
  );

  /// Clavis: Quickshell translucent twilight cards with 10px M3 tonal corners.
  static const KitMaterials clavis = KitMaterials(
    dock: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.surface, alpha: 0.86),
        radius: 14,
        continuous: true,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.45), width: 1),
      ),
    ),
    popover: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.panel, alpha: 0.90),
        radius: 14,
        continuous: true,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.50), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.24),
          blur: 20,
          dy: 6,
          byLook: true,
        ),
        solid: 0.95,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel, alpha: 0.92),
        radius: 14,
        continuous: true,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.45), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.12),
          blur: 18,
          dy: 5,
          byLook: true,
        ),
        solid: 0.96,
      ),
    ),
    menu: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.panel, alpha: 0.92),
        radius: 12,
        continuous: true,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.48), width: 1),
        solid: 0.96,
      ),
    ),
    card: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.panel, alpha: 0.90),
        radius: 12,
        continuous: true,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.46), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.16),
          blur: 14,
          dy: 4,
          byLook: true,
        ),
        solid: 0.95,
      ),
    ),
    cardLayout: KitCardLayout(
      width: 360,
      gap: 8,
      edge: 12,
      peek: 6,
      inset: 10,
      dim: 0.12,
      dimReach: 120,
    ),
  );

  /// DMS: DankMaterialShell & Materia-wal compact warm frosted translucent surfaces.
  static const KitMaterials dms = KitMaterials(
    dock: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.surface, alpha: 0.80),
        radius: 16,
        continuous: true,
        sigma: 22,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.42), width: 1),
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.surface, alpha: 0.86),
        radius: 16,
        continuous: true,
        sigma: 22,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.38), width: 1),
      ),
    ),
    popover: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.panel, alpha: 0.84),
        radius: 16,
        continuous: true,
        sigma: 24,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.48), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.26),
          blur: 24,
          dy: 8,
          byLook: true,
        ),
        solid: 0.94,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel, alpha: 0.90),
        radius: 16,
        continuous: true,
        sigma: 22,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.40), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.14),
          blur: 20,
          dy: 6,
          byLook: true,
        ),
        solid: 0.95,
      ),
    ),
    menu: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.panel, alpha: 0.88),
        radius: 12,
        continuous: true,
        sigma: 20,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.44), width: 1),
        solid: 0.95,
      ),
    ),
    card: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.panel, alpha: 0.86),
        radius: 14,
        continuous: true,
        sigma: 22,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.44), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.18),
          blur: 16,
          dy: 4,
          byLook: true,
        ),
        solid: 0.94,
      ),
    ),
    cardLayout: KitCardLayout(
      width: 368,
      gap: 8,
      edge: 12,
      peek: 6,
      inset: 10,
      dim: 0.14,
      dimReach: 120,
    ),
  );

  /// Omarchy: zero-radius flat Tokyo Night / Jade Horse surfaces with zero shadow.
  /// Structural tokens:
  /// - Popups: 2px active border (`KitRole.border`).
  /// - Menu / launcher: foreground hairline border (not accent).
  /// - desktop cards: crisp 1px hairline so light host widgets never turn neon-bordered.
  static const KitMaterials omarchy = KitMaterials(
    dock: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.surface),
        radius: 0,
        continuous: false,
      ),
    ),
    popover: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 0,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.85), width: 2),
        solid: 0.98,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 0,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.85), width: 2),
        solid: 0.98,
      ),
    ),
    menu: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 0,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.85), width: 2),
        solid: 0.98,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 0,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.85), width: 2),
        solid: 0.98,
      ),
    ),
    card: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 0,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.hairline), width: 1),
        solid: 0.99,
      ),
    ),
    cardLayout: KitCardLayout(
      width: 348,
      gap: 6,
      edge: 10,
      peek: 4,
      inset: 8,
      dim: 0.05,
      dimReach: 40,
    ),
  );

  /// COSMIC: slightly-rounded 8 px flat charcoal/light slate surfaces.
  static const KitMaterials cosmic = KitMaterials(
    dock: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.surface),
        radius: 16,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.60), width: 1),
      ),
    ),
    popover: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 8,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.72), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.18),
          blur: 16,
          dy: 4,
          byLook: true,
        ),
        solid: 0.98,
      ),
    ),
    menu: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 8,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.72), width: 1),
        solid: 0.98,
      ),
    ),
    card: KitMaterialPair.same(
      KitMaterial(
        fill: KitTone.of(KitRole.panel),
        radius: 8,
        continuous: false,
        inner: KitLine(KitTone.of(KitRole.border, alpha: 0.72), width: 1),
        solid: 0.98,
      ),
    ),
    cardLayout: KitCardLayout(
      width: 352,
      gap: 8,
      edge: 10,
      peek: 6,
      inset: 10,
      dim: 0.08,
      dimReach: 100,
    ),
  );

  /// Cutefish OS: clean light frosted glass with crisp sky-blue accents.
  static const KitMaterials cutefish = KitMaterials(
    dock: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.surface),
        sigma: 12,
        saturation: 1.4,
        radius: 18,
        continuous: true,
        inner: KitLine(KitTone(KitTone.white, 0.14), width: 1),
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.surface),
        sigma: 12,
        saturation: 1.3,
        radius: 18,
        continuous: true,
        inner: KitLine(KitTone(KitTone.white, 0.55), width: 1),
      ),
    ),
    popover: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        sigma: 14,
        saturation: 1.4,
        radius: 16,
        continuous: true,
        inner: KitLine(KitTone(KitTone.white, 0.14), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.24),
          blur: 28,
          dy: 8,
          byLook: true,
        ),
        solid: 0.96,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        sigma: 14,
        saturation: 1.3,
        radius: 16,
        continuous: true,
        inner: KitLine(KitTone(KitTone.white, 0.62), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.12),
          blur: 28,
          dy: 8,
          byLook: true,
        ),
        solid: 0.96,
      ),
    ),
    menu: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        sigma: 14,
        saturation: 1.4,
        radius: 12,
        continuous: true,
        inner: KitLine(KitTone(KitTone.white, 0.14), width: 1),
        solid: 0.96,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        sigma: 14,
        saturation: 1.3,
        radius: 12,
        continuous: true,
        inner: KitLine(KitTone(KitTone.white, 0.62), width: 1),
        solid: 0.96,
      ),
    ),
    card: KitMaterialPair(
      dark: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        sigma: 14,
        saturation: 1.4,
        radius: 16,
        continuous: true,
        inner: KitLine(KitTone(KitTone.white, 0.14), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.16),
          blur: 18,
          dy: 4,
          byLook: true,
        ),
        solid: 0.96,
      ),
      light: KitMaterial(
        fill: KitTone.of(KitRole.panel),
        sigma: 14,
        saturation: 1.3,
        radius: 16,
        continuous: true,
        inner: KitLine(KitTone(KitTone.white, 0.62), width: 1),
        shadow: KitShadow(
          KitTone.of(KitRole.shadow, alpha: 0.10),
          blur: 18,
          dy: 4,
          byLook: true,
        ),
        solid: 0.96,
      ),
    ),
    cardLayout: KitCardLayout(
      width: 356,
      gap: 8,
      edge: 12,
      peek: 6,
      inset: 10,
      dim: 0.16,
      dimReach: 130,
    ),
  );

  /// Every table, for a test to walk.
  static const List<KitMaterials> all = <KitMaterials>[
    shell,
    mac,
    gnome,
    windows,
    plasma,
    material,
    noctalia,
    hyprpanel,
    caelestia,
    axshell,
    omarchy,
    cosmic,
    cutefish,
  ];
}

/// How a material's blur is carried out under the shell's settings.
class KitBlurPlan {
  const KitBlurPlan({
    required this.direct,
    required this.strength,
    required this.sigma,
    this.mode = KitSurfaceMode.system,
  });

  static const KitBlurPlan none = KitBlurPlan(
    direct: false,
    strength: 0,
    sigma: 0,
    mode: KitSurfaceMode.solid,
  );

  /// Whether the filter is built here at [sigma], or left to the shell's own
  /// backdrop at [strength].
  final bool direct;
  final double strength;

  /// The sigma that reaches the screen.
  final double sigma;

  /// The effective surface mode resolved against system transparency.
  final KitSurfaceMode mode;

  /// A glass with no frost of its own still bends and lights the backdrop.
  bool get blurs => switch (mode) {
    KitSurfaceMode.solid => false,
    KitSurfaceMode.liquidGlass => strength > 0,
    _ => direct ? sigma > 0 : strength > 0,
  };
}

/// The arithmetic between a material's blur request and the shell's backdrop.
///
/// In `system` mode, blur follows the shell's backdrop strength (`sigma = base
/// * strength`, snapped to 32 steps). In `glass`, `blur`, and `liquidGlass`
/// modes, the kit builds the engine filter directly at the resolved sigma and
/// saturation. With system transparency off, nothing blurs.
abstract final class KitBlurMath {
  /// The steps the shell snaps a strength to.
  static const int steps = 32;

  /// The sigma the shell draws for [strength] of [base].
  static double sigmaAt(double strength, double base) {
    if (strength <= 0) return 0;
    final step = (strength.clamp(0.0, 1.0) * steps).round().clamp(1, steps);
    return base * step / steps;
  }

  /// [enabled] is false when the user turned transparency off; [glass] is
  /// the shell's glass mode; [base] is the sigma of the shell's own blur in
  /// the mode in force. [scale] is a caller's share of the material's blur.
  /// [mode] selects which rendering path to resolve; when omitted, a material
  /// naming [KitMaterial.sigma] uses [KitSurfaceMode.glass] and otherwise
  /// [KitSurfaceMode.system].
  static KitBlurPlan plan(
    KitMaterial material, {
    required bool enabled,
    required bool glass,
    required double base,
    double scale = 1,
    KitSurfaceMode? mode,
    KitTier tier = KitTier.popover,
    bool highContrast = false,
  }) {
    final requested =
        mode ??
        (material.sigma != null ? KitSurfaceMode.glass : KitSurfaceMode.system);
    if (!enabled ||
        highContrast ||
        requested == KitSurfaceMode.solid ||
        scale <= 0) {
      return KitBlurPlan.none;
    }
    switch (requested) {
      case KitSurfaceMode.solid:
        return KitBlurPlan.none;
      case KitSurfaceMode.system:
        if (base <= 0 && !glass) return KitBlurPlan.none;
        final strength = (material.strength * scale).clamp(0.0, 1.0).toDouble();
        return strength <= 0
            ? KitBlurPlan.none
            : KitBlurPlan(
                direct: false,
                strength: strength,
                sigma: sigmaAt(strength, base),
                mode: KitSurfaceMode.system,
              );
      case KitSurfaceMode.liquidGlass:
        final tierScale = kitLiquidGlassTierScale(tier);
        final strength = (material.strength * scale * tierScale.glassStrength)
            .clamp(0.0, 1.0)
            .toDouble();
        final baseSigma = (base > 0 ? base : 10.0) * tierScale.blurScale;
        final capped = material.sigma != null && material.sigma! < baseSigma
            ? material.sigma!
            : baseSigma;
        final sigma = capped * scale;
        return strength <= 0
            ? KitBlurPlan.none
            : KitBlurPlan(
                direct: true,
                strength: strength,
                sigma: sigma,
                mode: KitSurfaceMode.liquidGlass,
              );
      case KitSurfaceMode.glass:
      case KitSurfaceMode.blur:
        final rawSigma = material.sigma ?? (base > 0 ? base * material.strength : 0.0);
        final sigma = rawSigma * scale;
        if (sigma <= 0) return KitBlurPlan.none;
        return KitBlurPlan(
          direct: true,
          strength: 1,
          sigma: sigma,
          mode: requested,
        );
    }
  }
}
