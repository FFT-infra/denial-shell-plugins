import 'package:denial_design/kit_material.dart';

void _expect(bool ok, String what) {
  if (!ok) throw StateError(what);
}

bool _near(double a, double b, [double by = 1e-9]) => (a - b).abs() <= by;

void main() {
  // The shell snaps backdrop strength to one of 32 steps with one step as the least.
  _expect(_near(KitBlurMath.sigmaAt(1, 14), 14), 'full strength');
  _expect(
    _near(KitBlurMath.sigmaAt(1.6 / 6, 6), 6 * 9 / 32),
    '1.6 of 6 snaps to 9/32',
  );
  _expect(_near(KitBlurMath.sigmaAt(0.001, 6), 6 / 32), 'one step at least');
  _expect(KitBlurMath.sigmaAt(0, 6) == 0, 'nothing stays nothing');

  const menu = KitMaterial(fill: KitTone(0x494b53, 0.63), sigma: 13);
  const shell = KitMaterial(fill: KitTone.of(KitRole.panel));

  // Blur mode: a material with a sigma gets exactly it, whatever the level.
  for (final base in const <double>[6, 14]) {
    final plan = KitBlurMath.plan(
      menu,
      enabled: true,
      glass: false,
      base: base,
    );
    _expect(plan.direct && plan.sigma == 13, 'direct at $base');
  }
  _expect(
    KitBlurMath.plan(menu, enabled: true, glass: false, base: 6, scale: 0.5)
            .sigma ==
        6.5,
    'a caller scales the sigma',
  );

  // Glass mode: a measured material keeps its own sigma, uncapped.
  for (final base in const <double>[0, 10, 26]) {
    final lens = KitBlurMath.plan(menu, enabled: true, glass: true, base: base);
    _expect(
      lens.direct && lens.sigma == menu.sigma,
      'glass at $base leaves a measured sigma alone',
    );
  }

  // Liquid Glass mode produces a direct plan with tier-scaled strength & sigma.
  final lg = KitBlurMath.plan(
    shell,
    enabled: true,
    glass: true,
    base: 10,
    mode: KitSurfaceMode.liquidGlass,
    tier: KitTier.popover,
  );
  _expect(
    lg.direct && lg.blurs && lg.mode == KitSurfaceMode.liquidGlass && lg.sigma > 0,
    'liquid glass direct plan',
  );

  // Solid mode disables blur even when system transparency is enabled.
  final solid = KitBlurMath.plan(
    menu,
    enabled: true,
    glass: true,
    base: 14,
    mode: KitSurfaceMode.solid,
  );
  _expect(!solid.blurs && solid.sigma == 0, 'solid mode never blurs');

  // Transparency off: nothing blurs, whatever the material asks.
  for (final material in const <KitMaterial>[menu, shell]) {
    for (final glass in const <bool>[false, true]) {
      final plan = KitBlurMath.plan(
        material,
        enabled: false,
        glass: glass,
        base: 6,
      );
      _expect(!plan.blurs && plan.sigma == 0, 'off is off');
    }
  }

  // A material without a sigma follows the shell, as it always did.
  final follow = KitBlurMath.plan(shell, enabled: true, glass: false, base: 14);
  _expect(
    !follow.direct && follow.strength == 1 && follow.sigma == 14,
    'the shell blur at full',
  );
  final part = KitBlurMath.plan(
    shell,
    enabled: true,
    glass: false,
    base: 6,
    scale: 0.65,
  );
  _expect(!part.direct && part.strength == 0.65, 'a share of the shell blur');
  _expect(
    !KitBlurMath.plan(shell, enabled: true, glass: false, base: 6, scale: 0)
        .blurs,
    'a share of nothing',
  );

  // Every table has every tier in both appearances, with numbers that draw.
  for (final table in KitMaterials.all) {
    for (final tier in KitTier.values) {
      for (final dark in const <bool>[true, false]) {
        final m = table.tier(tier).of(dark: dark);
        final what = '$tier dark=$dark';
        final alpha = m.fill.alpha;
        _expect(m.fill.fixed == (alpha != null), 'fill of $what');
        _expect(alpha == null || (alpha > 0 && alpha <= 1), 'alpha of $what');
        _expect(m.sigma == null || m.sigma! > 0, 'sigma of $what');
        _expect(m.saturation >= 1 && m.saturation <= 3, 'saturation of $what');
        _expect(m.solid > 0 && m.solid <= 1, 'solid of $what');
        for (final line in <KitLine?>[m.outer, m.inner]) {
          _expect(line == null || (line.width ?? 1) > 0, 'line of $what');
        }
      }
    }
    final layout = table.cardLayout;
    _expect(
      layout.width > 0 && layout.dim > 0 && layout.dim < 1 && layout.peek > 0,
      'card layout',
    );
  }

  // The shell's table leaves everything to the theme and the look.
  for (final tier in KitTier.values) {
    final pair = KitMaterials.shell.tier(tier);
    _expect(identical(pair.dark, pair.light), 'shell $tier is one material');
    _expect(
      pair.dark.sigma == null &&
          pair.dark.strength == 1 &&
          pair.dark.saturation == 1 &&
          !pair.dark.fill.fixed &&
          pair.dark.outer == null,
      'shell $tier follows the shell',
    );
  }
  final panel = KitMaterials.shell.popover.dark;
  _expect(
    panel.radius == null &&
        panel.inner!.width == null &&
        panel.inner!.tone.role == KitRole.border &&
        panel.shadow!.byLook &&
        panel.shadow!.tone.alpha == 0.30 &&
        panel.shadow!.blur == 36 &&
        panel.shadow!.dy == 14,
    'the shell popover keeps the old card',
  );

  // The measured table, spot checked against the report it came from.
  const mac = KitMaterials.mac;
  _expect(
    mac.dock.dark.sigma == 1.6 &&
        mac.dock.dark.fill.rgb == 0x222222 &&
        mac.dock.dark.fill.alpha == 0.36 &&
        mac.dock.light.fill.rgb == 0x979797 &&
        mac.dock.light.fill.alpha == 0.25 &&
        mac.dock.dark.radius == 20 &&
        mac.dock.dark.shadow == null &&
        mac.dock.dark.inner!.edges == KitEdges.topBottom &&
        mac.dock.dark.outer!.edges == KitEdges.ends,
    'mac dock',
  );
  _expect(
    mac.popover.dark.fill.rgb == 0x454545 &&
        mac.popover.dark.sigma == 10 &&
        mac.popover.dark.radius == 18 &&
        mac.popover.dark.outer!.width == 0.5 &&
        mac.popover.dark.inner!.width == 1 &&
        mac.popover.dark.shadow!.dy == 8 &&
        mac.menu.dark.sigma == 13 &&
        mac.menu.dark.radius == 13 &&
        mac.card.light.sigma == 12 &&
        mac.card.dark.radius == 28,
    'mac popover, menu and card',
  );
  final cards = mac.cardLayout;
  _expect(
    cards.width == 344 &&
        cards.gap == 6 &&
        cards.edge == 16 &&
        cards.peek == 8 &&
        cards.inset == 10 &&
        cards.dim == 0.20,
    'mac card layout',
  );

  // A box shadow's radius and the sigma the engine blurs it with.
  _expect(
    _near(const KitShadow(KitTone(0, 1), blur: 13, dy: 0).sigma, 8, 0.01),
    'a radius of 13 is a sigma of 8',
  );

  // copyWith replaces what it is given and can clear a line.
  final bare = mac.dock.dark.copyWith(sigma: 3, outer: () => null);
  _expect(
    bare.sigma == 3 &&
        bare.outer == null &&
        bare.inner == mac.dock.dark.inner &&
        bare.saturation == 2.0,
    'copyWith',
  );

  // Five-mode surface material resolution.
  final sysPlan = KitBlurMath.plan(
    mac.popover.dark,
    enabled: true,
    glass: true,
    base: 10,
    mode: KitSurfaceMode.system,
  );
  _expect(
    !sysPlan.direct && sysPlan.mode == KitSurfaceMode.system && sysPlan.blurs,
    'system mode delegates to ShellBackdropBlur even for sigma materials',
  );
  final lgDock = KitBlurMath.plan(
    mac.dock.dark,
    enabled: true,
    glass: true,
    base: 10,
    mode: KitSurfaceMode.liquidGlass,
    tier: KitTier.dock,
  );
  final lgPop = KitBlurMath.plan(
    mac.popover.dark,
    enabled: true,
    glass: true,
    base: 10,
    mode: KitSurfaceMode.liquidGlass,
    tier: KitTier.popover,
  );
  _expect(
    lgDock.direct &&
        lgDock.mode == KitSurfaceMode.liquidGlass &&
        lgDock.blurs &&
        lgDock.sigma < lgPop.sigma &&
        lgDock.strength < lgPop.strength,
    'liquidGlass scales blur and refraction strength by tier',
  );
  final blurPlan = KitBlurMath.plan(
    shell,
    enabled: true,
    glass: false,
    base: 12,
    mode: KitSurfaceMode.blur,
  );
  _expect(
    blurPlan.direct &&
        blurPlan.mode == KitSurfaceMode.blur &&
        blurPlan.sigma == 12,
    'pure blur mode builds direct blur filter',
  );
  final solidPlan = KitBlurMath.plan(
    mac.popover.dark,
    enabled: true,
    glass: true,
    base: 10,
    mode: KitSurfaceMode.solid,
  );
  _expect(
    !solidPlan.blurs && solidPlan.mode == KitSurfaceMode.solid,
    'solid mode builds no filter',
  );
  final sysOffLg = KitBlurMath.plan(
    mac.popover.dark,
    enabled: false,
    glass: true,
    base: 10,
    mode: KitSurfaceMode.liquidGlass,
  );
  _expect(
    !sysOffLg.blurs && sysOffLg.mode == KitSurfaceMode.solid,
    'system transparency off forces solid even under liquidGlass',
  );
  for (final tier in KitTier.values) {
    final hcPlan = KitBlurMath.plan(
      mac.popover.dark,
      enabled: true,
      glass: true,
      base: 10,
      mode: KitSurfaceMode.liquidGlass,
      tier: tier,
      highContrast: true,
    );
    _expect(
      !hcPlan.blurs && hcPlan.mode == KitSurfaceMode.solid,
      'Increase Contrast forces opaque solid fallback for $tier',
    );
  }

  // Continuous Clear <-> Tinted curve scales blur/opacity up and refraction down.
  for (final tier in KitTier.values) {
    final clear = kitResolveMacLiquidGlass(frost: 0.0, tier: tier);
    final mid = kitResolveMacLiquidGlass(frost: 0.25, tier: tier);
    final tinted = kitResolveMacLiquidGlass(frost: 1.0, tier: tier);
    _expect(
      clear.blurSigma < mid.blurSigma && mid.blurSigma < tinted.blurSigma,
      '$tier blurSigma increases monotonically with frost',
    );
    _expect(
      clear.fillOpacity < mid.fillOpacity &&
          mid.fillOpacity < tinted.fillOpacity,
      '$tier fillOpacity increases monotonically with frost',
    );
    _expect(
      clear.refraction > mid.refraction && mid.refraction > tinted.refraction,
      '$tier refraction decreases smoothly from clear to tinted',
    );
  }

  // macOS per-surface glass personality: menus stay substantially calmer and
  // keep lower corner refraction than floating popovers across all 3 stops.
  for (final frost in const <double>[0.0, 0.5, 1.0]) {
    final menuLight = kitResolveMacLiquidGlass(
      frost: frost,
      tier: KitTier.menu,
      dark: false,
    );
    final menuDark = kitResolveMacLiquidGlass(
      frost: frost,
      tier: KitTier.menu,
      dark: true,
    );
    final pop = kitResolveMacLiquidGlass(
      frost: frost,
      tier: KitTier.popover,
      dark: false,
    );
    final card = kitResolveMacLiquidGlass(
      frost: frost,
      tier: KitTier.card,
      dark: false,
    );
    _expect(
      menuLight.fillOpacity > menuDark.fillOpacity &&
          menuLight.fillOpacity > card.fillOpacity,
      'menu keeps higher legibility opacity than card at frost=$frost',
    );
    _expect(
      menuLight.refraction < card.refraction &&
          card.refraction < pop.refraction,
      'refraction escalates cleanly menu < card < popover at frost=$frost',
    );
    _expect(
      menuLight.thickness < pop.thickness &&
          menuLight.bevelWidthScale < pop.bevelWidthScale &&
          menuLight.refractionDepthScale < pop.refractionDepthScale,
      'menu avoids thick popover fish-eye corner bevels at frost=$frost',
    );
  }
  final popClear = kitResolveMacLiquidGlass(
    frost: 0.0,
    tier: KitTier.popover,
    dark: false,
  );
  final popTinted = kitResolveMacLiquidGlass(
    frost: 1.0,
    tier: KitTier.popover,
    dark: false,
  );
  _expect(
    popClear.fillOpacity >= 0.40 &&
        popClear.fillOpacity <= 0.48 &&
        popTinted.fillOpacity > 0.72,
    'popover spans macOS 27 regular clear (0.44) to frosted sheet (0.80)',
  );

  // HUD Clear Liquid Glass pill calibrated to macOS 27 NSGlassEffectView.Style.clear
  // + 3-stop color-bar measurements: crisp 3pt Clear blur -> 18pt Tinted frost,
  // deep 20pt lens rim, neutral saturation (1.0), and appearance-invariant curve.
  final hudClearLight = kitResolveMacLiquidGlass(
    frost: 0.0,
    tier: KitTier.popover,
    dark: false,
    hudPill: true,
  );
  final hudTintedLight = kitResolveMacLiquidGlass(
    frost: 1.0,
    tier: KitTier.popover,
    dark: false,
    hudPill: true,
  );
  final hudClearDark = kitResolveMacLiquidGlass(
    frost: 0.0,
    tier: KitTier.popover,
    dark: true,
    hudPill: true,
  );
  final hudBriLight = kitResolveLiquidGlassBrightness(
    frost: 0.0,
    tier: KitTier.popover,
    dark: false,
    hudPill: true,
  );
  final hudBriDark = kitResolveLiquidGlassBrightness(
    frost: 0.0,
    tier: KitTier.popover,
    dark: true,
    hudPill: true,
  );
  final hudTransferSlopeLight =
      (1.0 - hudClearLight.fillOpacity) *
      (1.0 - hudClearLight.tintStrength) *
      (1.0 + hudBriLight);
  _expect(
    _near(hudClearLight.blurSigma, 3.0, 0.2) &&
        hudClearLight.blurSigma < hudTintedLight.blurSigma &&
        hudTintedLight.blurSigma >= 16.0 &&
        hudClearLight.fillOpacity >= 0.10 &&
        hudClearLight.fillOpacity <= 0.15 &&
        hudTintedLight.fillOpacity <= 0.26 &&
        hudClearLight.fillOpacity < hudTintedLight.fillOpacity &&
        hudClearLight.refraction >= 0.40 &&
        hudClearLight.refraction > hudTintedLight.refraction &&
        _near(hudClearLight.saturation, 1.0, 0.01) &&
        hudClearLight.rimWidth >= 2.0 &&
        hudClearLight.innerRimReach >= 5.5 &&
        hudClearLight.outerRimAlpha >= 0.18 &&
        _near(hudClearDark.fillOpacity, hudClearLight.fillOpacity, 0.005) &&
        _near(hudBriDark, hudBriLight, 0.005) &&
        hudTransferSlopeLight >= 0.64 &&
        hudTransferSlopeLight <= 0.72,
    'HUD Clear pill reproduces macOS 27 3-stop Clear Liquid Glass curve and frost ramp',
  );

  // Control Centre floating glass responds smoothly across Clear / Balanced / Tinted.
  final ccGlassClear = kitResolveMacLiquidGlass(
    frost: 0.0,
    tier: KitTier.popover,
    controlCenter: true,
  );
  final ccGlassMid = kitResolveMacLiquidGlass(
    frost: 0.5,
    tier: KitTier.popover,
    controlCenter: true,
  );
  final ccGlassTinted = kitResolveMacLiquidGlass(
    frost: 1.0,
    tier: KitTier.popover,
    controlCenter: true,
  );
  _expect(
    ccGlassClear.blurSigma >= 12.0 &&
        ccGlassClear.blurSigma < ccGlassMid.blurSigma &&
        ccGlassMid.blurSigma < ccGlassTinted.blurSigma &&
        ccGlassTinted.blurSigma >= 22.0,
    'Control Centre blurSigma ramps monotonically from 12+ Clear to heavy Tinted frost',
  );
  _expect(
    ccGlassClear.fillOpacity < ccGlassMid.fillOpacity &&
        ccGlassMid.fillOpacity < ccGlassTinted.fillOpacity &&
        ccGlassTinted.fillOpacity <= 0.30 &&
        ccGlassClear.convexity <= 0.75 &&
        ccGlassClear.tintStrength < ccGlassTinted.tintStrength &&
        ccGlassClear.refraction > ccGlassTinted.refraction &&
        ccGlassClear.saturation > ccGlassTinted.saturation &&
        ccGlassTinted.saturation >= 1.5 &&
        ccGlassClear.innerRimAlpha >= 0.40 &&
        ccGlassClear.innerRimWidth >= 0.70 &&
        ccGlassClear.outerRimAlpha <= 0.06 &&
        ccGlassClear.rimWidth >= 2.0 &&
        ccGlassClear.rimFalloff <= 0.75 &&
        ccGlassClear.bevelDepthPx >= 12.0,
    'Control Centre preserves 3D Liquid Glass meniscus, translucent chroma, and specular rim across Clear to Tinted',
  );
  final ccBriLight0 = kitResolveControlCenterBrightness(
    frost: 0.0,
    systemDark: false,
  );
  final ccBriLight1 = kitResolveControlCenterBrightness(
    frost: 1.0,
    systemDark: false,
  );
  final ccBriDark0 = kitResolveControlCenterBrightness(
    frost: 0.0,
    systemDark: true,
  );
  final ccBriDark1 = kitResolveControlCenterBrightness(
    frost: 1.0,
    systemDark: true,
  );
  _expect(
    ccBriLight0 > ccBriLight1 &&
        ccBriLight0 >= -0.18 &&
        ccBriLight1 >= -0.25 &&
        ccBriDark0 > ccBriDark1 &&
        ccBriDark1 >= -0.25 &&
        _near(
          ccGlassClear.convexity,
          kitResolveControlCenterConvexity(frost: 0.0),
        ) &&
        _near(
          ccGlassTinted.convexity,
          kitResolveControlCenterConvexity(frost: 1.0),
        ),
    'Control Centre brightness and convexity stay aligned across Clear to Tinted',
  );

  // Size-adaptive Liquid Glass scaling across compact pills, 1-row tiles,
  // 2x2 cards, and large subpage sheets.
  final szNull = kitResolveSizeAdaptiveGlassScales(null);
  final szPill = kitResolveSizeAdaptiveGlassScales(32.0);
  final szRow = kitResolveSizeAdaptiveGlassScales(66.0);
  final szCard = kitResolveSizeAdaptiveGlassScales(144.0);
  final szSheet = kitResolveSizeAdaptiveGlassScales(342.0);
  _expect(
    szNull.thicknessScale == 1.0 &&
        szNull.bevelScale == 1.0 &&
        szNull.refractionScale == 1.0 &&
        szPill.thicknessScale < szRow.thicknessScale &&
        szRow.thicknessScale < szCard.thicknessScale &&
        szSheet.thicknessScale < szCard.thicknessScale &&
        szSheet.refractionScale < szCard.refractionScale,
    'size-adaptive glass scales thin compact pills, plush 2x2 cards, and serene subpage sheets',
  );

  // Per-surface override serialization, normalization & clamping.
  const emptyOv = KitGlassSurfaceOverride.empty;
  _expect(emptyOv.isEmpty && !emptyOv.hasOverrides, 'empty surface override');
  final parsedOv = KitGlassSurfaceOverride.fromJson(<String, Object?>{
    'frost': 1.4,
    'refraction': -0.2,
    'rim': 0.8,
    'blur': 0.2,
    'convexity': 2.5,
    'dispersion': 1.8,
    'saturation': 0.2,
  });
  _expect(
    parsedOv.hasOverrides &&
        parsedOv.frost == 1.0 &&
        parsedOv.refraction == 0.0 &&
        _near(parsedOv.rim!, 0.8) &&
        parsedOv.blur == 0.5 &&
        parsedOv.convexity == 1.5 &&
        parsedOv.dispersion == 1.0 &&
        _near(parsedOv.saturation!, 0.6),
    'surface override clamps out-of-range JSON values',
  );
  final roundTripOv = KitGlassSurfaceOverride.fromJson(parsedOv.toJson());
  _expect(roundTripOv == parsedOv, 'surface override JSON round-trip');
  final clearedOv = parsedOv.copyWith(
    frost: () => null,
    refraction: () => null,
    rim: () => null,
    blur: () => null,
    convexity: () => null,
    dispersion: () => null,
    saturation: () => null,
  );
  _expect(clearedOv.isEmpty, 'clearing all fields yields empty override');

  // Dispersion, saturation scaling, and dark-mode smoked glass brightness.
  final dockPrism = kitResolveMacLiquidGlass(
    frost: 0.0,
    tier: KitTier.dock,
    dark: false,
    dispersion: 0.35,
    saturationScale: 1.5,
  );
  final dockBase = kitResolveMacLiquidGlass(
    frost: 0.0,
    tier: KitTier.dock,
    dark: false,
  );
  _expect(
    _near(dockPrism.dispersion, 0.35) &&
        dockBase.dispersion == 0.0 &&
        dockPrism.saturation > dockBase.saturation &&
        dockPrism.saturation <= 2.0,
    'dispersion and saturationScale propagate cleanly within bounds',
  );
  final darkPopBri0 = kitResolveLiquidGlassBrightness(
    frost: 0.0,
    tier: KitTier.popover,
    dark: true,
  );
  final darkPopBri1 = kitResolveLiquidGlassBrightness(
    frost: 1.0,
    tier: KitTier.popover,
    dark: true,
  );
  final lightPopBri0 = kitResolveLiquidGlassBrightness(
    frost: 0.0,
    tier: KitTier.popover,
    dark: false,
  );
  final darkDockBri0 = kitResolveLiquidGlassBrightness(
    frost: 0.0,
    tier: KitTier.dock,
    dark: true,
  );
  _expect(
    lightPopBri0 > 0.0 &&
        darkPopBri0 < -0.10 &&
        darkPopBri1 < darkPopBri0 &&
        darkDockBri0 < 0.0 &&
        darkDockBri0 > darkPopBri0,
    'dark liquid glass clamps bright backdrops while light glass keeps subtle lift',
  );

  // Non-CC tiers default convexity to 0.0 (sleek sheet glass without pillow bulge);
  // floating Control Centre modules opt in via `kitResolveControlCenterConvexity`.
  final ccClear = kitResolveControlCenterConvexity(frost: 0.0);
  final ccMid = kitResolveControlCenterConvexity(frost: 0.5);
  final ccTinted = kitResolveControlCenterConvexity(frost: 1.0);
  final ccFlat = kitResolveControlCenterConvexity(frost: 0.0, convexityScale: 0.0);
  final popSheet = kitResolveMacLiquidGlass(frost: 0.0, tier: KitTier.popover);
  final popBoosted = kitResolveMacLiquidGlass(
    frost: 0.0,
    tier: KitTier.popover,
    convexityScale: 1.5,
  );
  _expect(
    ccFlat == 0.0 &&
        ccClear > ccMid &&
        ccMid > ccTinted &&
        ccTinted > 0.35 &&
        popSheet.convexity == 0.0 &&
        popSheet.bevelDepthPx > 8.0 &&
        (popBoosted.thickness - popSheet.thickness).abs() < 1e-9 &&
        (popBoosted.bevelWidthScale - popSheet.bevelWidthScale).abs() < 1e-9,
    'convexity is scoped to CC: Clear has strong bevel, Tinted softens, and popovers stay 0.0',
  );

  // Optional low-battery glass saver only downgrades liquidGlass to blur when
  // both batterySaver=true and lowBattery=true.
  _expect(
    resolveEffectiveSurfaceMode(
          configured: KitSurfaceMode.liquidGlass,
          batterySaver: false,
          lowBattery: true,
        ) ==
        KitSurfaceMode.liquidGlass,
    'battery saver off preserves liquidGlass even on low battery',
  );
  _expect(
    resolveEffectiveSurfaceMode(
          configured: KitSurfaceMode.liquidGlass,
          batterySaver: true,
          lowBattery: false,
        ) ==
        KitSurfaceMode.liquidGlass,
    'battery saver keeps liquidGlass when battery is healthy/charging',
  );
  _expect(
    resolveEffectiveSurfaceMode(
          configured: KitSurfaceMode.liquidGlass,
          batterySaver: true,
          lowBattery: true,
        ) ==
        KitSurfaceMode.blur,
    'battery saver downgrades liquidGlass to grouped blur on low battery',
  );
  _expect(
    resolveEffectiveSurfaceMode(
          configured: KitSurfaceMode.solid,
          batterySaver: true,
          lowBattery: true,
        ) ==
        KitSurfaceMode.solid,
    'battery saver leaves non-liquidGlass surface modes untouched',
  );
}
