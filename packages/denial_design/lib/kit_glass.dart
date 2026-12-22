import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:denial_flutter_sdk/effects.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import 'continuous_corners.dart';
import 'kit_control_math.dart';
import 'kit_material.dart';
import 'kit_motion.dart';
import 'kit_sdf.dart';
import 'kit_style.dart';
import 'src/kit_glass_frame.dart';

/// The material of [tier] in the look and the appearance in force.
KitMaterial kitMaterialOf(BuildContext context, KitTier tier) =>
    KitStyle.of(context).materials
        .tier(tier)
        .of(dark: context.shellTheme.brightness == Brightness.dark);

/// [tone] as a colour, under [theme] and [style].
Color kitToneColor(KitTone tone, ShellThemeData theme, KitStyle style) {
  final alpha = tone.alpha;
  final Color base;
  switch (tone.role) {
    case null:
      return Color(0xff000000 | tone.rgb).withValues(alpha: alpha ?? 1);
    case KitRole.panel:
      base = style.panelFill(theme.panelColor(theme.colors.panelBackground));
    case KitRole.surface:
      base = theme.panelColor(theme.colors.surfaceContainer);
    case KitRole.border:
      base = style.border(theme);
    case KitRole.hairline:
      base = theme.colors.hairline;
    case KitRole.shadow:
      base = theme.colors.shadow;
  }
  return alpha == null ? base : base.withValues(alpha: alpha);
}

typedef _Line = ({
  Color color,
  double width,
  KitEdges edges,
  double tail,
  double reach,
});

_Line? _lineOf(KitLine? line, ShellThemeData theme, KitStyle style) {
  if (line == null) return null;
  final width = line.width ?? style.borderWidth;
  if (width <= 0) return null;
  return (
    color: kitToneColor(line.tone, theme, style),
    width: width,
    edges: line.edges,
    tail: line.tail,
    reach: line.reach,
  );
}

/// A [KitMaterial] drawn: the shadow and the outer line under it, the clip,
/// the backdrop blurred and saturated, the fill, and the inner line.
///
/// How the backdrop is filtered follows [KitBlurMath.plan]. Where the plan
/// leaves the blur to the shell, this is the shell's own [ShellBackdropBlur]
/// and nothing differs from a surface the shell draws. Where the material
/// names a sigma and the shell is in its blur mode, the same engine filter
/// is built here at that sigma, with the sampling quality of the blur level
/// the user chose, and the saturation is composed into it so the screen is
/// still read back once. With transparency turned off nothing is filtered.
class KitGlass extends StatelessWidget {
  const KitGlass({
    required this.material,
    required this.radius,
    this.child,
    this.fill,
    this.minOpacity = 0,
    this.elevation = 1,
    this.blurScale = 1,
    this.blur = true,
    this.grouped = false,
    this.fade,
    this.condenseOpen = false,
    this.fadeFocusBlur = 0,
    this.focusBlurEnabled = true,
    this.hover = 0.0,
    this.hoverOrigin,
    this.hoverDarken = false,
    this.press = 0.0,
    this.pressOrigin,
    this.separate,
    this.overrideLiquidAlpha = false,
    this.hudPill = false,
    this.tier = KitTier.popover,
    this.surfaceId,
    this.surfaceMode,
    this.convexityOverride,
    this.opticalSizeHint,
    this.clipPath,
    super.key,
  });

  final KitMaterial material;

  /// The corner radius as drawn, already through the look's scale.
  final double radius;
  final Widget? child;

  /// Replaces the material's fill, opacity included.
  final Color? fill;

  /// Floor for the opacity of the material's own fill.
  final double minOpacity;

  /// Scales a shadow that follows the look.
  final double elevation;

  /// A share of the material's blur.
  final double blurScale;

  /// False draws the fill alone, no less solid than the material's
  /// [KitMaterial.solid], for a surface that is moving: nothing reads the
  /// screen back then.
  final bool blur;

  /// Shares one backdrop with the other grouped surfaces under the nearest
  /// [BackdropGroup]. They must not overlap, and must be of one material.
  final bool grouped;

  /// Fades the shadow, the backdrop and the content together.
  final Animation<double>? fade;

  /// When true and [fade] is actively advancing (`AnimationStatus.forward`),
  /// runs the 2-stage macOS 26 Tahoe optical condensation sequence: a clear,
  /// colorless optical blur lens establishes first (`0..24%`), followed by
  /// refractive bevels, smoked glass density, and crisp foreground ink locking
  /// into focus (`16..94%`).
  final bool condenseOpen;

  /// Optional foreground optical defocus sigma (`> 0`) during [fade], pulling
  /// foreground controls cleanly into sharp focus as the glass condenses.
  final double fadeFocusBlur;

  /// Dynamically enables/disables [fadeFocusBlur] without changing the widget
  /// tree depth (so morph transitions avoid unnecessary foreground blur passes).
  final bool focusBlurEnabled;

  /// Continuous `0..1` pointer hover intensity for foreground radial sheen
  /// and specular rim lift without reconfiguring BackdropFilter uniforms.
  final double hover;

  /// Local `-1..1` normalized pointer origin for radial hover sheen.
  final Alignment? hoverOrigin;

  /// When true, applies a restrained dark spotlight over opaque white plates
  /// (such as active macOS Control Centre discs) instead of white-on-white.
  final bool hoverDarken;

  /// Continuous `0..1` interactive press intensity for live Liquid Glass
  /// optical bloom (brightness, light intensity, refraction, bevel highlight).
  final double press;

  /// Local `-1..1` normalized pointer origin for radial specular bloom on press.
  final Alignment? pressOrigin;

  /// Whether the fill and the content are painted after the backdrop, out
  /// of the filter's own layer. Unless said, a steady surface does and a
  /// fading one carries them through the fade inside it.
  final bool? separate;

  /// When true under [KitSurfaceMode.liquidGlass], skips [applyLiquidAlpha] and
  /// preserves the caller's explicit [fill] opacity.
  final bool overrideLiquidAlpha;

  /// When true under [KitSurfaceMode.liquidGlass], uses macOS 27's
  /// `NSGlassEffectView.Style.clear` pill optical curve (low blur, deep lens
  /// rim refraction, neutral saturation, and vertical rim highlight).
  final bool hudPill;

  /// Surface tier used to scale [KitSurfaceMode.liquidGlass] thickness/blur.
  final KitTier tier;

  /// Optional surfaceId for per-instance optical overrides in [kitGlassSurfaces].
  final String? surfaceId;

  /// Optional per-surface override; null reads the active [KitStyle.surfaceMode].
  final KitSurfaceMode? surfaceMode;

  /// Optional per-card override for 3D convex crystal pillow bevel intensity
  /// (`0.0` = flat glass, `1.0` = standard macOS convex, `1.2+` = pronounced).
  /// Null follows the active [KitLiquidGlassTuning.convexity].
  final double? convexityOverride;

  /// Optional short-edge logical dimension (in pt) for macOS 26 size-adaptive
  /// Liquid Glass thickness, bevel, and refraction scaling.
  final double? opticalSizeHint;

  /// Optional custom unified silhouette clipper (e.g. a rounded callout menu
  /// panel fused with its pointer tail). When provided, the backdrop filter and
  /// glass fill clip seamlessly to [clipPath] with no interior seam, leaving
  /// outer shadow and rim painting to the caller.
  final CustomClipper<Path>? clipPath;

  /// The filter for a Liquid Glass surface driven either by Denial's native
  /// `theme.glass` (when [useSystemGlass] is true) or by the plugin's
  /// continuous `Clear <-> Tinted` macOS 26 Tahoe curve ([kitGlassFrost]),
  /// clamping all shader parameters to official [ShellGlassConfiguration]
  /// bounds so Vulkan Stagecraft renders cleanly with zero fallbacks.
  static ImageFilterConfig liquidGlassFilterFor(
    ShellThemeData theme, {
    required double sigma,
    required double cornerRadius,
    KitTier tier = KitTier.popover,
    String? surfaceId,
    bool controlCenter = false,
    bool systemDark = false,
    bool hudPill = false,
    bool useSystemGlass = false,
    KitLiquidGlassTuning? macTuning,
    double strength = 1.0,
    double? colorStrength,
    double press = 0.0,
    double fadeProgress = 1.0,
    bool focusExpand = false,
    double? opticalSizeHint,
  }) => kitLiquidGlassFilterFor(
    theme,
    sigma: sigma,
    cornerRadius: cornerRadius,
    tier: tier,
    surfaceId: surfaceId,
    controlCenter: controlCenter,
    systemDark: systemDark,
    hudPill: hudPill,
    useSystemGlass: useSystemGlass,
    macTuning: macTuning,
    strength: strength,
    colorStrength: colorStrength,
    press: press,
    fadeProgress: fadeProgress,
    focusExpand: focusExpand,
    opticalSizeHint: opticalSizeHint,
  );

  /// Target fill alpha for a [KitSurfaceMode.liquidGlass] surface, derived
  /// either from Denial's native `theme.glass.opacity` (when [useSystemGlass]
  /// is true) or from the plugin's continuous [kitGlassFrost] curve.
  static double liquidGlassOpacity(
    ShellThemeData theme, {
    required KitTier tier,
    String? surfaceId,
    bool controlCenter = false,
    bool systemDark = false,
    bool hudPill = false,
    bool useSystemGlass = false,
    KitLiquidGlassTuning? macTuning,
    double minOpacity = 0,
  }) => kitLiquidGlassOpacity(
    theme,
    tier: tier,
    surfaceId: surfaceId,
    controlCenter: controlCenter,
    systemDark: systemDark,
    hudPill: hudPill,
    useSystemGlass: useSystemGlass,
    macTuning: macTuning,
    minOpacity: minOpacity,
  );

  /// Applies the canonical [KitSurfaceMode.liquidGlass] fill-alpha rule to
  /// [base] so every glass plate (`KitGlass`, `NcPlate`, etc.) tracks the
  /// active system or [kitGlassFrost] opacity seamlessly.
  static Color applyLiquidAlpha(
    Color base,
    ShellThemeData theme, {
    required KitTier tier,
    String? surfaceId,
    bool controlCenter = false,
    bool systemDark = false,
    bool hudPill = false,
    bool useSystemGlass = false,
    KitLiquidGlassTuning? macTuning,
    double minOpacity = 0,
  }) => kitApplyLiquidAlpha(
    base,
    theme,
    tier: tier,
    surfaceId: surfaceId,
    controlCenter: controlCenter,
    systemDark: systemDark,
    hudPill: hudPill,
    useSystemGlass: useSystemGlass,
    macTuning: macTuning,
    minOpacity: minOpacity,
  );

  /// Whether a surface should clip/paint with continuous-curvature superellipse
  /// corners rather than circular [RRect] corners.
  static bool usesContinuousCorners({
    required bool continuous,
    required bool filtered,
    required KitSurfaceMode mode,
  }) => continuous && !filtered;

  /// Shared backdrop resolution used by [KitGlass], `NcPlate`, and
  /// `BarGroundLayer` so all surfaces obey the exact same five-mode material
  /// pipeline, [KitScaleScope] sigma compensation, and Stagecraft fast path.
  static ({KitBlurPlan plan, ImageFilterConfig? directConfig}) resolveBackdrop(
    BuildContext context, {
    required KitMaterial material,
    required double radius,
    required KitTier tier,
    String? surfaceId,
    KitSurfaceMode? surfaceMode,
    bool controlCenter = false,
    bool systemDark = false,
    bool hudPill = false,
    KitLiquidGlassTuning? macTuning,
    double blurScale = 1,
    double? effectScale,
    double? colorScale,
    double press = 0.0,
    double fadeProgress = 1.0,
    bool focusExpand = false,
    double? opticalSizeHint,
  }) => kitResolveGlassBackdrop(
    context,
    material: material,
    radius: radius,
    tier: tier,
    surfaceId: surfaceId,
    surfaceMode: surfaceMode,
    controlCenter: controlCenter,
    systemDark: systemDark,
    hudPill: hudPill,
    macTuning: macTuning,
    blurScale: blurScale,
    effectScale: effectScale,
    colorScale: colorScale,
    press: press,
    fadeProgress: fadeProgress,
    focusExpand: focusExpand,
    opticalSizeHint: opticalSizeHint,
  );

  /// The filter for a blur or measured glass the kit carries out itself.
  static ImageFilterConfig filterFor(
    ShellThemeData theme, {
    required double sigma,
    required double saturation,
    double cornerRadius = 0,
  }) => kitStandardGlassFilterFor(
    theme,
    sigma: sigma,
    saturation: saturation,
    cornerRadius: cornerRadius,
  );

  @override
  Widget build(BuildContext context) {
    final fade = this.fade;
    if (fade == null) {
      return _buildGlass(context, 1.0, child);
    }
    final cachedChild = child == null ? null : RepaintBoundary(child: child);
    return AnimatedBuilder(
      animation: fade,
      child: cachedChild,
      builder: (context, builtChild) =>
          _buildGlass(context, fade.value.clamp(0.0, 1.0), builtChild),
    );
  }

  Widget _buildGlass(BuildContext context, double alpha, Widget? passedChild) {
    final status = fade?.status;
    final bool closing = status == AnimationStatus.reverse;
    if (alpha <= 0.002) {
      // Keep the subtree mounted and laid out at zero paint/raster cost so
      // cross-fading faces and initial frames never re-inflate on transition.
      return Visibility(
        visible: false,
        maintainState: true,
        maintainAnimation: true,
        maintainSize: true,
        child: passedChild ?? const SizedBox.expand(),
      );
    }
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final material = this.material;
    // Keep foreground controls out of the backdrop filter's intermediate layer
    // (matching Denial SDK's ShellBackdropBlur.separateChild guidance).
    final separate = this.separate ?? true;
    final systemDark =
        MediaQuery.maybeOf(context)?.platformBrightness == Brightness.dark;
    final fading = alpha < 0.999;
    final bool opticalWave =
        fadeFocusBlur > 0 && focusBlurEnabled && !KitMotion.reduced(context);
    final bool condensing =
        condenseOpen &&
        status == AnimationStatus.forward &&
        !KitMotion.reduced(context);
    double phase(double v, double a, double b) =>
        b <= a ? (v >= b ? 1.0 : 0.0) : ((v - a) / (b - a)).clamp(0.0, 1.0);

    final double blurAlpha;
    final double effectAlpha;
    final double colorAlpha;
    final double rimAlpha;
    final double fillAlpha;
    final double outerShadowAlpha;
    final double contentAlpha;
    final double focusSigma;
    if (!fading) {
      blurAlpha = 1.0;
      effectAlpha = 1.0;
      colorAlpha = 1.0;
      rimAlpha = 1.0;
      fillAlpha = 1.0;
      outerShadowAlpha = 1.0;
      contentAlpha = 1.0;
      focusSigma = 0.0;
    } else if (alpha <= 0.008) {
      // Pre-warm floor (alpha = 0.004): mounts ClipRRect + BackdropFilter +
      // KitSdfSurface upfront with imperceptible blur/alpha so Frame 0 never
      // flashes solid white/blurred blocks while Stagecraft compiles shaders.
      blurAlpha = 0.004;
      effectAlpha = 0.0;
      colorAlpha = 0.0;
      rimAlpha = 0.0;
      fillAlpha = 0.0;
      outerShadowAlpha = 0.0;
      contentAlpha = (!closing && condenseOpen) ? 0.004 : 0.0;
      focusSigma = 0.0;
    } else if (condensing) {
      // Matched to 120fps macOS Control Centre open telemetry:
      // optical blur, refractive lens, and Stagecraft tonal darkening ramp
      // together from Frame 1 so early frames never flash bleached white before
      // icons & neutral fill bloom cleanly into focus.
      final t = ((alpha - 0.008) / 0.991).clamp(0.0, 1.0);
      final blurLead = Curves.easeOutCubic.transform(phase(t, 0.0, 0.18));
      blurAlpha = 0.86 * blurLead + 0.14 * phase(t, 0.18, 1.0);
      final body = Curves.easeOutCubic.transform(phase(t, 0.08, 0.84));
      final lensLead = Curves.easeOutCubic.transform(phase(t, 0.0, 0.18));
      effectAlpha = 0.46 * lensLead + 0.54 * body;
      colorAlpha = 0.56 * blurLead + 0.44 * body;
      fillAlpha = body;
      rimAlpha = Curves.easeOutCubic.transform(phase(t, 0.14, 0.86));
      outerShadowAlpha = body * body;
      contentAlpha = Curves.easeOutCubic.transform(phase(t, 0.10, 0.86));
      focusSigma = opticalWave && contentAlpha > 0.002
          ? fadeFocusBlur * math.pow(1.0 - t, 1.15).toDouble()
          : 0.0;
    } else if (closing) {
      // macOS close: optical blur, lens, color, fill, rim and ink dissolve
      // briskly from Frame 1 (reverse t: 1 -> 0 through easeInQuad yields an
      // ease-out visual exit) so no lingering blurred shell outlives the icons.
      final t = ((alpha - 0.008) / 0.991).clamp(0.0, 1.0);
      final drop = Curves.easeInQuad.transform(t);
      blurAlpha = drop;
      effectAlpha = drop;
      colorAlpha = drop;
      rimAlpha = drop;
      fillAlpha = drop;
      outerShadowAlpha = drop * drop;
      contentAlpha = drop;
      focusSigma = 0.0;
    } else if (!opticalWave) {
      final t = ((alpha - 0.008) / 0.991).clamp(0.0, 1.0);
      blurAlpha = math.pow(t, 0.78).toDouble();
      effectAlpha = t;
      colorAlpha = t;
      rimAlpha = t;
      fillAlpha = t;
      outerShadowAlpha = t * t;
      contentAlpha = t;
      focusSigma = 0.0;
    } else {
      final t = ((alpha - 0.008) / 0.991).clamp(0.0, 1.0);
      blurAlpha = math.pow(t, 0.72).toDouble();
      effectAlpha = t;
      colorAlpha = t;
      rimAlpha = t;
      fillAlpha = t;
      outerShadowAlpha = t * t;
      contentAlpha = ((t - 0.04) / 0.96).clamp(0.0, 1.0);
      focusSigma = contentAlpha <= 0.002
          ? 0.0
          : fadeFocusBlur * math.pow(1.0 - t, 1.15).toDouble();
    }
    final h = hover.clamp(0.0, 1.0).toDouble();
    final p = press.clamp(0.0, 1.0).toDouble();
    final sheen = kitGlassPointerSheen(
      hover: h,
      press: p,
      hoverX: hoverOrigin?.x ?? 0.0,
      hoverY: hoverOrigin?.y ?? 0.0,
      pressX: pressOrigin?.x ?? 0.0,
      pressY: pressOrigin?.y ?? 0.0,
      darken: hoverDarken,
    );
    final fadeProgress = !fading
        ? 1.0
        : alpha <= 0.008
        ? 0.0
        : condensing
        ? colorAlpha
        : ((alpha - 0.008) / 0.991).clamp(0.0, 1.0);
    final macTuning = style.usesSystemGlass
        ? null
        : kitResolveEffectiveMacLiquidGlass(
            tier,
            surfaceId: surfaceId,
            dark: theme.brightness == Brightness.dark,
            controlCenter: convexityOverride != null,
            systemDark: systemDark,
            hudPill: hudPill,
          );
    final resolved = resolveBackdrop(
      context,
      material: material,
      radius: radius,
      tier: tier,
      surfaceId: surfaceId,
      surfaceMode: surfaceMode,
      controlCenter: convexityOverride != null,
      systemDark: systemDark,
      hudPill: hudPill,
      macTuning: macTuning,
      blurScale: fading ? blurScale * blurAlpha : blurScale,
      effectScale: fading ? blurScale * effectAlpha : null,
      colorScale: fading ? blurScale * colorAlpha : null,
      press: p,
      fadeProgress: fadeProgress,
      focusExpand: condensing,
      opticalSizeHint: opticalSizeHint,
    );
    final plan = resolved.plan;
    var tone = fill;
    if (tone == null) {
      tone = kitToneColor(material.fill, theme, style);
      if (tone.a < minOpacity) tone = tone.withValues(alpha: minOpacity);
    }
    // Under liquidGlass, align backing fill alpha with either Denial's native
    // `theme.glass.opacity` (when following system) or the continuous
    // `kitGlassFrost` Clear-to-Tinted curve.
    if (plan.mode == KitSurfaceMode.liquidGlass &&
        blur &&
        minOpacity < 0.94 &&
        !overrideLiquidAlpha) {
      tone = applyLiquidAlpha(
        tone,
        theme,
        tier: tier,
        surfaceId: surfaceId,
        controlCenter: convexityOverride != null,
        systemDark: systemDark,
        hudPill: hudPill,
        useSystemGlass: style.usesSystemGlass,
        macTuning: macTuning,
        minOpacity: minOpacity,
      );
    }
    final filtered =
        blur && plan.blurs && tone.a < 1 && plan.mode != KitSurfaceMode.solid;
    // Solid mode is fully opaque so sharp text behind the surface never bleeds
    // through; a moving/unblurred glass surface still raises fill to solid floor.
    if (plan.mode == KitSurfaceMode.solid) {
      tone = tone.withValues(alpha: 1);
    } else if (!filtered &&
        (!blur || (fill == null && material.fill.fixed)) &&
        tone.a < material.solid) {
      tone = tone.withValues(alpha: material.solid);
    }
    if (fading) {
      tone = tone.withValues(alpha: tone.a * fillAlpha);
    }

    final cast = material.shadow;
    final lift = cast == null || !cast.byLook ? 1.0 : elevation;
    final strength = cast == null || !cast.byLook ? 1.0 : style.shadow;
    final shadowTone = cast == null
        ? null
        : kitToneColor(cast.tone, theme, style);
    final shadows = <BoxShadow>[
      if (cast != null && shadowTone != null && strength > 0)
        BoxShadow(
          color: shadowTone.withValues(
            alpha: shadowTone.a * strength * outerShadowAlpha,
          ),
          blurRadius: cast.blur * lift,
          offset: Offset(0, cast.dy * lift),
        ),
    ];
    // Liquid Glass draws its own refractive specular rim in the Vulkan shader,
    // while GLES fallback relies on a clean subtle glass outline & highlight rim.
    final suppressRims = filtered && plan.mode == KitSurfaceMode.liquidGlass;
    final pureBlur = filtered && plan.mode == KitSurfaceMode.blur;
    final darkSurface = theme.brightness == Brightness.dark;
    final highContrast = MediaQuery.maybeOf(context)?.highContrast ?? false;
    _Line? scaleLine(_Line? l, double lineAlpha) {
      if (l == null || !fading) return l;
      return (
        color: l.color.withValues(alpha: l.color.a * lineAlpha),
        width: l.width,
        edges: l.edges,
        tail: l.tail,
        reach: l.reach,
      );
    }

    // Keep the delicate outer dark hairline enabled on Control Centre cards
    // so they separate cleanly over white and bright backgrounds.
    final macRim = suppressRims && !style.usesSystemGlass
        ? (macTuning ??
              kitResolveEffectiveMacLiquidGlass(
                tier,
                surfaceId: surfaceId,
                dark: darkSurface,
                controlCenter: convexityOverride != null,
                systemDark: systemDark,
                hudPill: hudPill,
              ))
        : null;
    final outer = scaleLine(
      highContrast
          ? _lineOf(
              KitLine(
                KitTone(
                  darkSurface ? KitTone.white : KitTone.black,
                  darkSurface ? 0.54 : 0.50,
                ),
                width: 1.0,
                edges: KitEdges.all,
              ),
              theme,
              style,
            )
          : suppressRims
          ? (tier == KitTier.dock || material.outer == null
                ? null
                : _lineOf(
                    KitLine(
                      KitTone(
                        KitTone.black,
                        macRim?.outerRimAlpha ?? (darkSurface ? 0.14 : 0.10),
                      ),
                      width: macRim?.outerRimWidth ?? 0.55,
                      edges: KitEdges.all,
                    ),
                    theme,
                    style,
                  ))
          : pureBlur
          ? null
          : _lineOf(material.outer, theme, style),
      outerShadowAlpha,
    );
    _Line? boostPointerLine(_Line? l) {
      if (l == null ||
          (sheen.rimAlphaBoost <= 0.001 &&
              sheen.rimTailBoost <= 0.001 &&
              sheen.rimReachBoost <= 0.001)) {
        return l;
      }
      return (
        color: l.color.withValues(
          alpha: (l.color.a + sheen.rimAlphaBoost).clamp(0.0, 1.0),
        ),
        width: l.width,
        edges: l.edges,
        tail: l.tail + sheen.rimTailBoost,
        reach: l.reach + sheen.rimReachBoost,
      );
    }

    final inner = boostPointerLine(
      scaleLine(
        suppressRims
            ? (material.inner == null
                  ? null
                  : _lineOf(
                      KitLine(
                        KitTone(
                          KitTone.white,
                          macRim?.innerRimAlpha ?? (darkSurface ? 0.52 : 0.65),
                        ),
                        width: macRim?.innerRimWidth ?? 0.90,
                        edges: hudPill
                            ? material.inner!.edges
                            : KitEdges.specular,
                        tail: macRim?.innerRimTail ?? 0.08,
                        reach: macRim?.innerRimReach ?? 6.0,
                      ),
                      theme,
                      style,
                    ))
            : pureBlur
            ? (material.inner == null
                  ? null
                  : _lineOf(
                      const KitLine(KitTone.of(KitRole.hairline), width: 1),
                      theme,
                      style,
                    ))
            : _lineOf(material.inner, theme, style),
        rimAlpha,
      ),
    );
    final corners = BorderRadius.circular(radius);
    final useContinuous = usesContinuousCorners(
      continuous: material.continuous,
      filtered: filtered,
      mode: plan.mode,
    );
    final bool outerOnlyShadow =
        kitCcLevelsFace && convexityOverride != null && shadows.isNotEmpty;
    final Widget? outerRim = outer == null || outerOnlyShadow
        ? null
        : KitSdfSurface(
            radius: radius,
            continuous: useContinuous,
            fill: const Color(0x00000000),
            strokeColor: outer.color,
            strokeWidth: outer.width,
            outside: true,
            edges: outer.edges,
            tail: 0,
            reach: 0,
            fallback: (canvas, size) => _strokeLine(
              canvas,
              Offset.zero & size,
              radius,
              useContinuous,
              outer,
              outside: true,
            ),
          );
    final Widget under = outerOnlyShadow
        ? CustomPaint(
            painter: _OuterShadowPainter(
              radius: radius,
              shadows: shadows,
              hairlineColor: outer?.color,
              hairlineWidth: outer?.width ?? 0.0,
            ),
          )
        : DecoratedBox(
            decoration: ShapeDecoration(
              // Always use a hardware RRect shape for soft blurred drop shadows so
              // Impeller uses its analytical RRect shadow fast path.
              shape: RoundedRectangleBorder(borderRadius: corners),
              shadows: shadows,
            ),
            child: outerRim,
          );

    final Color resolvedTone = tone;
    final Widget? content = passedChild;
    Widget? fadedChild = content;
    if (content != null && fade != null) {
      final bool filterActive = opticalWave && focusSigma > 0.22;
      final Widget innerChild = fadeFocusBlur > 0
          ? ImageFiltered(
              enabled: filterActive,
              imageFilter: ui.ImageFilter.blur(
                sigmaX: filterActive ? focusSigma : 0.0,
                sigmaY: filterActive ? focusSigma : 0.0,
              ),
              child: content,
            )
          : content;
      // Only foreground content (isolated inside `separate` / `surface`) uses
      // compositor `FadeTransition` (`OpacityLayer`), keeping `BackdropFilter`
      // completely outside any `OpacityLayer` so backdrop sampling never cuts.
      fadedChild = separate
          ? FadeTransition(
              opacity: AlwaysStoppedAnimation<double>(contentAlpha),
              child: innerChild,
            )
          : Opacity(opacity: contentAlpha, child: innerChild);
    }
    if (fadedChild != null && sheen.centerAlpha > 0.001) {
      final sheenColor = hoverDarken
          ? const Color(0xff000000)
          : const Color(0xffffffff);
      final transparentSheen = sheenColor.withValues(alpha: 0.0);
      fadedChild = DecoratedBox(
        position: hoverDarken
            ? DecorationPosition.foreground
            : DecorationPosition.background,
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(sheen.originX, sheen.originY),
            radius: sheen.radius,
            colors: <Color>[
              sheenColor.withValues(alpha: sheen.centerAlpha),
              sheenColor.withValues(alpha: sheen.midAlpha),
              transparentSheen,
            ],
            stops: const <double>[0.0, 0.55, 1.0],
          ),
        ),
        child: fadedChild,
      );
    }
    final double rawConvexity = suppressRims
        ? (convexityOverride?.clamp(0.0, 1.6).toDouble() ??
              macRim?.convexity ??
              0.0)
        : 0.0;
    final double effectiveConvexity = rawConvexity > 0.001
        ? ((rawConvexity + 0.20 * p) * (fading ? rimAlpha : 1.0))
              .clamp(0.0, 1.8)
              .toDouble()
        : 0.0;
    final sizeScales = kitResolveSizeAdaptiveGlassScales(opticalSizeHint);
    final double effectiveBevelWidth = effectiveConvexity > 0.001
        ? ((macRim?.bevelDepthPx ?? 0.0) * sizeScales.bevelScale)
        : 0.0;
    final double touchGlintIntensity = hoverDarken
        ? 0.0
        : ((h * 0.65 + p * 1.0).clamp(0.0, 1.0) * (fading ? rimAlpha : 1.0));
    final Alignment touchGlintOrigin = Alignment(sheen.originX, sheen.originY);
    final customClip = clipPath;
    final Widget surface = customClip != null
        ? ColoredBox(
            color: resolvedTone,
            child: fadedChild ?? const SizedBox.expand(),
          )
        : KitSdfSurface(
            radius: radius,
            continuous: useContinuous,
            fill: resolvedTone,
            strokeColor: inner?.color ?? const Color(0x00000000),
            strokeWidth: inner?.width ?? 0,
            outside: false,
            edges: inner?.edges ?? KitEdges.all,
            tail: inner?.tail ?? 0,
            reach: inner?.reach ?? 0,
            convexity: effectiveConvexity,
            bevelWidth: effectiveBevelWidth,
            touchOrigin: touchGlintOrigin,
            touchIntensity: touchGlintIntensity,
            touchPress: hoverDarken ? 0.0 : p,
            fallback: (canvas, size) => _paintSurfaceFallback(
              canvas,
              size,
              radius: radius,
              continuous: useContinuous,
              fill: resolvedTone,
              line: inner,
              convexity: effectiveConvexity,
              bevelWidth: effectiveBevelWidth,
            ),
            child: fadedChild ?? const SizedBox.expand(),
          );
    Widget plate;
    if (filtered && plan.direct && resolved.directConfig != null) {
      final config = resolved.directConfig!;
      // Always use `srcOver` so `BackdropFilter` honours rounded `ClipRRect`
      // masks cleanly under both GLES and Vulkan without leaking square corner
      // bounding-box artifacts on circular/pill tiles when `fade == null`.
      final inside = separate ? const SizedBox.expand() : surface;
      const mode = ui.BlendMode.srcOver;
      // `ImageFilterConfig.glass` carries per-card corner radii and local
      // refraction geometry, so sharing a single `BackdropGroup` pass breaks
      // backdrop blur on floating multi-card surfaces (Control Centre / NC).
      final useGrouped = grouped && plan.mode != KitSurfaceMode.liquidGlass;
      final Widget backdrop = useGrouped
          ? BackdropFilter.grouped(
              filterConfig: config,
              blendMode: mode,
              child: inside,
            )
          : BackdropFilter(
              filterConfig: config,
              blendMode: mode,
              child: inside,
            );
      // Do NOT wrap `BackdropFilter` in `FadeTransition` / `OpacityLayer`:
      // toggling opacity (`1.0 <-> 0.999`) cuts off compositor backdrop
      // sampling and flashes the tile on click/fade. Fill, rims, shadows,
      // blurScale, and `fadedChild` already fade smoothly with `alpha`.
      plate = separate
          ? Stack(
              fit: StackFit.passthrough,
              children: [
                Positioned.fill(child: backdrop),
                surface,
              ],
            )
          : backdrop;
      if (customClip == null && !useContinuous) {
        plate = ClipRRect(
          borderRadius: corners,
          clipBehavior: Clip.antiAlias,
          child: plate,
        );
      }
    } else {
      plate = ShellBackdropBlur(
        blur: filtered,
        grouped: grouped && plan.mode != KitSurfaceMode.liquidGlass,
        strength: plan.strength.clamp(0.0, 1.0).toDouble(),
        separateChild: separate,
        borderRadius: customClip != null ? BorderRadius.zero : corners,
        child: surface,
      );
    }
    if (customClip != null) {
      return ClipPath(
        clipper: customClip,
        clipBehavior: Clip.antiAlias,
        child: plate,
      );
    }
    return Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(child: IgnorePointer(child: under)),
        if (useContinuous)
          ClipPath(
            clipper: ContinuousCornersClipper(radius: radius),
            child: plate,
          )
        else
          plate,
      ],
    );
  }
}

Path _shape(Rect rect, double radius, bool continuous) => continuous
    ? continuousRoundedRectPath(rect, radius)
    : (Path()
        ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius))));

/// Strokes [line] along the edge of [rect]: outside it, or wholly inside so
/// a clip to the shape does not thin it. A line on some sides only fades out
/// across the corners.
void _strokeLine(
  Canvas canvas,
  Rect rect,
  double radius,
  bool continuous,
  _Line line, {
  required bool outside,
}) {
  final half = line.width / 2;
  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = line.width;
  if (line.edges == KitEdges.all) {
    paint.color = line.color;
  } else if (line.edges == KitEdges.specular) {
    final dim = line.color.withValues(alpha: line.color.a * 0.16);
    final bounce = line.color.withValues(alpha: line.color.a * 0.52);
    paint.shader = ui.Gradient.linear(
      rect.topLeft,
      rect.bottomRight,
      <Color>[line.color, dim, bounce],
      const <double>[0.0, 0.52, 1.0],
    );
  } else {
    final wide = rect.width >= rect.height;
    final length = wide ? rect.width : rect.height;
    if (length <= 0) return;
    final corner = (math.max(radius, 1) / length).clamp(0.0, 0.5).toDouble();
    final clear = line.color.withValues(alpha: 0);
    final atEnd = line.edges == KitEdges.ends ? line.color : clear;
    final between = line.edges == KitEdges.ends ? clear : line.color;
    paint.shader = ui.Gradient.linear(
      wide ? rect.centerLeft : rect.topCenter,
      wide ? rect.centerRight : rect.bottomCenter,
      <Color>[atEnd, between, between, atEnd],
      <double>[0, corner, 1 - corner, 1],
    );
  }
  canvas.drawPath(
    _shape(
      outside ? rect.inflate(half) : rect.deflate(half),
      math.max(0, outside ? radius + half : radius - half),
      continuous,
    ),
    paint,
  );
}

void _paintSurfaceFallback(
  Canvas canvas,
  Size size, {
  required double radius,
  required bool continuous,
  required Color fill,
  required _Line? line,
  double convexity = 0.0,
  double bevelWidth = 0.0,
}) {
  final rect = Offset.zero & size;
  if (!continuous && line == null && convexity <= 0.001) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      Paint()..color = fill,
    );
    return;
  }
  final shape = _shape(rect, radius, continuous);
  canvas.drawPath(shape, Paint()..color = fill);
  if (convexity > 0.001 && bevelWidth > 0.5) {
    final bw = bevelWidth.clamp(1.0, math.min(rect.width, rect.height) * 0.36);
    canvas
      ..save()
      ..clipPath(shape);
    canvas.drawPath(
      _shape(
        rect.deflate(bw * 0.25),
        math.max(0.0, radius - bw * 0.25),
        continuous,
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = bw * 0.55
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          rect.bottomCenter,
          <Color>[
            const Color(0xffffffff)
                .withValues(alpha: (0.14 * convexity).clamp(0.0, 0.26)),
            const Color(0x00000000),
            const Color(0xff0a0c12)
                .withValues(alpha: (0.20 * convexity).clamp(0.0, 0.34)),
          ],
          const <double>[0.0, 0.45, 1.0],
        ),
    );
    canvas.restore();
  }
  if (line == null) return;
  if (line.tail > 0 && line.reach > 0 && line.edges == KitEdges.topBottom) {
    // The glow behind a rim: from each long side inward.
    final wide = rect.width >= rect.height;
    final glow = line.color.withValues(alpha: line.tail);
    final clear = line.color.withValues(alpha: 0);
    canvas
      ..save()
      ..clipPath(shape);
    for (final far in const <bool>[false, true]) {
      final Rect band;
      final Offset from, to;
      if (wide) {
        final top = far ? rect.bottom - line.reach : rect.top;
        band = Rect.fromLTWH(rect.left, top, rect.width, line.reach);
        from = far ? band.bottomCenter : band.topCenter;
        to = far ? band.topCenter : band.bottomCenter;
      } else {
        final left = far ? rect.right - line.reach : rect.left;
        band = Rect.fromLTWH(left, rect.top, line.reach, rect.height);
        from = far ? band.centerRight : band.centerLeft;
        to = far ? band.centerLeft : band.centerRight;
      }
      canvas.drawRect(
        band,
        Paint()..shader = ui.Gradient.linear(from, to, <Color>[glow, clear]),
      );
    }
    canvas.restore();
  }
  _strokeLine(canvas, rect, radius, continuous, line, outside: false);
}

/// Paints soft drop shadows and the outer hairline strictly *outside* the
/// card silhouette on Impeller's pure vector fast path (zero `MaskFilter.blur`,
/// zero `clipPath`, and zero concentric ring banding via 10 smooth overlapping
/// Gaussian-weighted strokes weighted vertically by any `offset.dy`).
class _OuterShadowPainter extends CustomPainter {
  const _OuterShadowPainter({
    required this.radius,
    required this.shadows,
    this.hairlineColor,
    this.hairlineWidth = 0.0,
  });

  final double radius;
  final List<BoxShadow> shadows;
  final Color? hairlineColor;
  final double hairlineWidth;

  // 10 cumulative concentric Gaussian strokes: outer-to-inner stacking makes
  // every step differ by < 0.015 alpha (sub-1/255 per band) with zero blur pass.
  static const List<(double widthScale, double alphaScale)> _rings =
      <(double, double)>[
        (1.00, 0.012),
        (0.86, 0.018),
        (0.73, 0.024),
        (0.61, 0.032),
        (0.50, 0.042),
        (0.40, 0.052),
        (0.31, 0.062),
        (0.22, 0.072),
        (0.14, 0.082),
        (0.07, 0.090),
      ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final baseRRect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final paint = Paint()..style = PaintingStyle.stroke;
    for (final s in shadows) {
      final a = s.color.a;
      if (a <= 0) continue;
      final spread = s.spreadRadius;
      if (s.blurRadius > 0.5) {
        final maxSpan = s.blurRadius.clamp(2.0, 24.0);
        final dyBias = (s.offset.dy / maxSpan).clamp(-1.0, 1.0);
        final topFactor = (1.0 - 0.85 * dyBias).clamp(0.12, 1.5);
        final botFactor = (1.0 + 0.35 * dyBias).clamp(0.12, 1.5);
        for (final (wScale, aScale) in _rings) {
          final w = (maxSpan * wScale).clamp(1.0, maxSpan);
          final midAlpha = a * aScale;
          if (dyBias.abs() > 0.02) {
            paint.shader = ui.Gradient.linear(
              Offset(rect.center.dx, rect.top - w),
              Offset(rect.center.dx, rect.bottom + w),
              <Color>[
                s.color.withValues(
                  alpha: (midAlpha * topFactor).clamp(0.0, 1.0),
                ),
                s.color.withValues(alpha: midAlpha),
                s.color.withValues(
                  alpha: (midAlpha * botFactor).clamp(0.0, 1.0),
                ),
              ],
              const <double>[0.0, 0.45, 1.0],
            );
          } else {
            paint
              ..shader = null
              ..color = s.color.withValues(alpha: midAlpha);
          }
          paint.strokeWidth = w;
          canvas.drawRRect(baseRRect.inflate(spread + w * 0.5), paint);
        }
        paint.shader = null;
      }
    }
    final hc = hairlineColor;
    if (hc != null && hc.a > 0 && hairlineWidth > 0) {
      paint
        ..shader = null
        ..strokeWidth = hairlineWidth
        ..color = hc;
      canvas.drawRRect(baseRRect.inflate(hairlineWidth * 0.5), paint);
    }
  }

  @override
  bool shouldRepaint(_OuterShadowPainter old) {
    if (radius != old.radius ||
        hairlineColor != old.hairlineColor ||
        hairlineWidth != old.hairlineWidth ||
        shadows.length != old.shadows.length) {
      return true;
    }
    for (var i = 0; i < shadows.length; i++) {
      if (shadows[i] != old.shadows[i]) return true;
    }
    return false;
  }
}
