/// Pure Stagecraft / Impeller backdrop resolution, liquid-glass filter
/// construction, and fill-alpha math extracted from [KitGlass].
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import '../kit_material.dart';
import '../kit_style.dart';

/// Builds the [ImageFilterConfig] for a Liquid Glass surface driven either by
/// Denial's native `theme.glass` or the continuous `kitGlassFrost` curve.
ImageFilterConfig kitLiquidGlassFilterFor(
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
}) {
  final g = theme.glass;
  final s = strength.clamp(0.0, 1.0).toDouble();
  final cs = (colorStrength ?? s).clamp(0.0, 1.0).toDouble();
  final p = press.clamp(0.0, 1.0).toDouble();
  final unfocused = focusExpand
      ? (1.0 - fadeProgress.clamp(0.0, 1.0)).toDouble()
      : 0.0;
  final bevelFocusScale = 1.0 + 0.55 * unfocused * unfocused;
  final rimFocusScale = 1.0 - 0.38 * unfocused;
  final dark = theme.brightness == Brightness.dark;
  final accentTint = kitGlassTint.value;
  final effectiveCornerRadius =
      opticalSizeHint != null && opticalSizeHint > 0
      ? math.min(cornerRadius, opticalSizeHint * 0.5)
      : cornerRadius;
  final corner = effectiveCornerRadius > 0
      ? Radius.circular(effectiveCornerRadius)
      : Radius.zero;

  if (useSystemGlass) {
    final tintColor = accentTint
        ? theme.kitAccent
        : ((controlCenter ? systemDark : dark)
              ? const Color(0xff1e1e24)
              : const Color(0xffffffff));
    return ImageFilterConfig.glass(
      sigmaX: sigma,
      sigmaY: sigma,
      topLeft: corner,
      topRight: corner,
      bottomRight: corner,
      bottomLeft: corner,
      downsampleScale: g.quality,
      thickness: g.thickness,
      refraction: (g.refraction * s + 0.24 * p).clamp(
        ShellGlassConfiguration.minimumRefraction,
        ShellGlassConfiguration.maximumRefraction,
      ),
      dispersion: g.dispersion,
      saturation: kitSaturate.value ? 1 + (g.saturation - 1) * cs : 1,
      tint: tintColor,
      tintStrength: (g.tintStrength * cs).clamp(
        ShellGlassConfiguration.minimumTintStrength,
        ShellGlassConfiguration.maximumTintStrength,
      ),
      brightness: (g.brightness * cs + 0.032 * p).clamp(
        ShellGlassConfiguration.minimumBrightness,
        ShellGlassConfiguration.maximumBrightness,
      ),
      lightAngle: g.lightAngle * math.pi / 180,
      lightIntensity: (g.lightIntensity * s + 0.34 * p).clamp(
        ShellGlassConfiguration.minimumLightIntensity,
        ShellGlassConfiguration.maximumLightIntensity,
      ),
      edgeStrength: (g.edgeStrength * s + 0.30 * p).clamp(
        ShellGlassConfiguration.minimumEdgeStrength,
        ShellGlassConfiguration.maximumEdgeStrength,
      ),
      bevelWidthScale: (g.bevelWidthScale * (1.0 + 0.20 * p) * bevelFocusScale)
          .clamp(
            ShellGlassConfiguration.minimumBevelWidthScale,
            ShellGlassConfiguration.maximumBevelWidthScale,
          ),
      refractionDepthScale: g.refractionDepthScale,
      rimWidth: g.rimWidth,
      rimFalloff: (g.rimFalloff * rimFocusScale).clamp(
        ShellGlassConfiguration.minimumRimFalloff,
        ShellGlassConfiguration.maximumRimFalloff,
      ),
      oppositeLightStrength: (g.oppositeLightStrength + 0.16 * p).clamp(
        ShellGlassConfiguration.minimumOppositeLightStrength,
        ShellGlassConfiguration.maximumOppositeLightStrength,
      ),
    );
  }

  final frost = kitEffectiveGlassFrost(tier, surfaceId: surfaceId);
  final tuning =
      macTuning ??
      kitResolveEffectiveMacLiquidGlass(
        tier,
        surfaceId: surfaceId,
        dark: dark,
        controlCenter: controlCenter,
        systemDark: systemDark,
        hudPill: hudPill,
      );
  final tintDark = controlCenter ? systemDark : dark;
  final tintColor = accentTint
      ? theme.kitAccent
      : (controlCenter || hudPill)
      ? const Color(0xff000000)
      : (tintDark ? const Color(0xff1c1c1e) : const Color(0xffffffff));
  final sizeScales = kitResolveSizeAdaptiveGlassScales(opticalSizeHint);
  return ImageFilterConfig.glass(
    sigmaX: sigma,
    sigmaY: sigma,
    topLeft: corner,
    topRight: corner,
    bottomRight: corner,
    bottomLeft: corner,
    downsampleScale: g.quality,
    thickness: (tuning.thickness * sizeScales.thicknessScale).clamp(
      ShellGlassConfiguration.minimumThickness,
      ShellGlassConfiguration.maximumThickness,
    ),
    refraction: (tuning.refraction * sizeScales.refractionScale * s + 0.24 * p)
        .clamp(
          ShellGlassConfiguration.minimumRefraction,
          ShellGlassConfiguration.maximumRefraction,
        ),
    dispersion: (tuning.dispersion * s).clamp(
      ShellGlassConfiguration.minimumDispersion,
      ShellGlassConfiguration.maximumDispersion,
    ),
    saturation: kitSaturate.value
        ? (1 + (tuning.saturation - 1) * cs).clamp(
            ShellGlassConfiguration.minimumSaturation,
            ShellGlassConfiguration.maximumSaturation,
          )
        : 1,
    tint: tintColor,
    tintStrength: (tuning.tintStrength * cs * (accentTint ? 1.45 : 1.0)).clamp(
      ShellGlassConfiguration.minimumTintStrength,
      ShellGlassConfiguration.maximumTintStrength,
    ),
    brightness:
        (kitResolveLiquidGlassBrightness(
                  frost: frost,
                  tier: tier,
                  dark: dark,
                  controlCenter: controlCenter,
                  systemDark: systemDark,
                  hudPill: hudPill,
                ) *
                cs +
                (controlCenter ? 0.028 * p : 0.032 * p))
            .clamp(
              ShellGlassConfiguration.minimumBrightness,
              ShellGlassConfiguration.maximumBrightness,
            ),
    // macOS 26/27 Control Centre tiles, horizontal Dock capsules, and Clear OSD
    // pills use a vertical (90 deg, 12 & 6 o'clock) symmetric specular axis so
    // adaptive rim glow highlights top/bottom horizontal bevels evenly.
    lightAngle: (controlCenter || tier == KitTier.dock || hudPill)
        ? math.pi / 2
        : g.lightAngle * math.pi / 180,
    lightIntensity: (tuning.lightIntensity * s + 0.34 * p).clamp(
      ShellGlassConfiguration.minimumLightIntensity,
      ShellGlassConfiguration.maximumLightIntensity,
    ),
    edgeStrength: (tuning.edgeStrength * s + 0.30 * p).clamp(
      ShellGlassConfiguration.minimumEdgeStrength,
      ShellGlassConfiguration.maximumEdgeStrength,
    ),
    bevelWidthScale:
        (tuning.bevelWidthScale *
                sizeScales.bevelScale *
                (1.0 + 0.20 * p) *
                bevelFocusScale)
            .clamp(
              ShellGlassConfiguration.minimumBevelWidthScale,
              ShellGlassConfiguration.maximumBevelWidthScale,
            ),
    refractionDepthScale: tuning.refractionDepthScale.clamp(
      ShellGlassConfiguration.minimumRefractionDepthScale,
      ShellGlassConfiguration.maximumRefractionDepthScale,
    ),
    rimWidth: tuning.rimWidth.clamp(
      ShellGlassConfiguration.minimumRimWidth,
      ShellGlassConfiguration.maximumRimWidth,
    ),
    rimFalloff: (tuning.rimFalloff * rimFocusScale).clamp(
      ShellGlassConfiguration.minimumRimFalloff,
      ShellGlassConfiguration.maximumRimFalloff,
    ),
    oppositeLightStrength: (tuning.oppositeLightStrength * s + 0.16 * p).clamp(
      ShellGlassConfiguration.minimumOppositeLightStrength,
      ShellGlassConfiguration.maximumOppositeLightStrength,
    ),
  );
}

/// Target fill alpha for a [KitSurfaceMode.liquidGlass] surface.
double kitLiquidGlassOpacity(
  ShellThemeData theme, {
  required KitTier tier,
  String? surfaceId,
  bool controlCenter = false,
  bool systemDark = false,
  bool hudPill = false,
  bool useSystemGlass = false,
  KitLiquidGlassTuning? macTuning,
  double minOpacity = 0,
}) {
  final dark = theme.brightness == Brightness.dark;
  if (useSystemGlass) {
    final sysAlpha = theme.glass.opacity.clamp(0.12, 0.72).toDouble();
    final target = switch (tier) {
      KitTier.dock => (sysAlpha * 0.65).clamp(0.10, 0.34),
      KitTier.menu => math.max(sysAlpha, dark ? 0.50 : 0.62),
      _ => sysAlpha,
    };
    return math.max(minOpacity, target);
  }
  final tuning =
      macTuning ??
      kitResolveEffectiveMacLiquidGlass(
        tier,
        surfaceId: surfaceId,
        dark: dark,
        controlCenter: controlCenter,
        systemDark: systemDark,
        hudPill: hudPill,
      );
  return math.max(minOpacity, tuning.fillOpacity);
}

/// Applies the canonical [KitSurfaceMode.liquidGlass] fill-alpha rule to [base].
Color kitApplyLiquidAlpha(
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
}) {
  final target = kitLiquidGlassOpacity(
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
  if (!useSystemGlass) {
    return base.withValues(alpha: target);
  }
  return base.a > target ? base.withValues(alpha: target) : base;
}

/// The filter for a blur or measured glass surface.
ImageFilterConfig kitStandardGlassFilterFor(
  ShellThemeData theme, {
  required double sigma,
  required double saturation,
  double cornerRadius = 0,
}) {
  if (saturation == 1 || !kitSaturate.value) {
    return ImageFilterConfig.blur(
      sigmaX: sigma,
      sigmaY: sigma,
      tileMode: ui.TileMode.clamp,
      downsampleScale: theme.backdropBlurDownsampleScale,
    );
  }
  final corner = cornerRadius > 0
      ? Radius.circular(cornerRadius)
      : Radius.zero;
  return ImageFilterConfig.glass(
    sigmaX: sigma,
    sigmaY: sigma,
    topLeft: corner,
    topRight: corner,
    bottomRight: corner,
    bottomLeft: corner,
    downsampleScale: theme.backdropBlurDownsampleScale,
    thickness: 0,
    refraction: 0,
    dispersion: 0,
    saturation: saturation,
    tint: const Color(0x00000000),
    tintStrength: 0,
    brightness: 0,
    lightAngle: 0,
    lightIntensity: 0,
    edgeStrength: 0,
    bevelWidthScale: 1,
    refractionDepthScale: 1,
    rimWidth: 0,
    rimFalloff: 1,
    oppositeLightStrength: 0,
  );
}

/// Shared backdrop resolution used across all five material modes.
({KitBlurPlan plan, ImageFilterConfig? directConfig}) kitResolveGlassBackdrop(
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
}) {
  final theme = context.shellTheme;
  final style = KitStyle.of(context);
  final highContrast = MediaQuery.maybeOf(context)?.highContrast ?? false;
  final glassMode = theme.transparencyMode == ShellTransparencyMode.glass;
  final requestedMode = surfaceMode ?? style.surfaceMode;
  final systemEnabled =
      !highContrast &&
      theme.backdropBlurEnabled &&
      theme.transparencyMode != ShellTransparencyMode.off;
  final useSystemGlass = style.usesSystemGlass;
  final resolvedMacTuning = useSystemGlass
      ? null
      : (macTuning ??
            kitResolveEffectiveMacLiquidGlass(
              tier,
              surfaceId: surfaceId,
              dark: theme.brightness == Brightness.dark,
              controlCenter: controlCenter,
              systemDark: systemDark,
              hudPill: hudPill,
            ));
  final plan = KitBlurMath.plan(
    material,
    enabled: systemEnabled,
    glass: glassMode,
    base: requestedMode == KitSurfaceMode.liquidGlass || glassMode
        ? (resolvedMacTuning?.blurSigma ?? theme.glass.blurSigma)
        : theme.backdropBlurSigma,
    scale: blurScale,
    mode: requestedMode,
    tier: tier,
    highContrast: highContrast,
  );
  if (!plan.blurs || !plan.direct || plan.mode == KitSurfaceMode.solid) {
    return (plan: plan, directConfig: null);
  }
  final effectiveScale = KitScaleScope.effectiveOf(context);
  final sigma =
      plan.mode == KitSurfaceMode.glass &&
          material.sigma != null &&
          effectiveScale > 1e-3
      ? plan.sigma / effectiveScale
      : (plan.mode == KitSurfaceMode.liquidGlass &&
            resolvedMacTuning != null &&
            effectiveScale > 1e-3)
      ? (resolvedMacTuning.blurSigma * blurScale) / effectiveScale
      : plan.sigma;
  final resolvedStrength = effectScale != null && blurScale > 1e-4
      ? (plan.strength * (effectScale / blurScale)).clamp(0.0, 1.0).toDouble()
      : plan.strength;
  final resolvedColorStrength = colorScale != null && blurScale > 1e-4
      ? (plan.strength * (colorScale / blurScale)).clamp(0.0, 1.0).toDouble()
      : resolvedStrength;
  final ImageFilterConfig glassConfig = switch (plan.mode) {
    KitSurfaceMode.liquidGlass => kitLiquidGlassFilterFor(
      theme,
      sigma: sigma,
      cornerRadius: radius,
      tier: tier,
      surfaceId: surfaceId,
      controlCenter: controlCenter,
      systemDark: systemDark,
      hudPill: hudPill,
      useSystemGlass: useSystemGlass,
      macTuning: resolvedMacTuning,
      strength: resolvedStrength,
      colorStrength: resolvedColorStrength,
      press: press,
      fadeProgress: fadeProgress,
      focusExpand: focusExpand,
      opticalSizeHint: opticalSizeHint,
    ),
    KitSurfaceMode.blur => kitStandardGlassFilterFor(
      theme,
      sigma: sigma,
      saturation: 1.0,
      cornerRadius: radius,
    ),
    _ => kitStandardGlassFilterFor(
      theme,
      sigma: sigma,
      saturation: material.saturation,
      cornerRadius: radius,
    ),
  };
  return (plan: plan, directConfig: glassConfig);
}
