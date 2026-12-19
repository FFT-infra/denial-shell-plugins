import 'package:denial_design/kit_convex_glass.dart'
    show kitHighContrastDarkGlassColors;
import 'package:denial_design/kit_glass.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_surface_outline.dart';
import 'package:denial_design/kit_surface_outline_clipper.dart';
import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_flutter_sdk/wallpaper.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_ground.dart';
import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../bar_tokens.dart';
import '../bar_wallpaper_strip.dart';
import 'bar_backdrop_live_sampler.dart';
import 'declarative_panel_layout.dart';

/// Shared adaptive ink scope propagated by [BarChromeShell] to child atoms.
class BarChromeInkScope extends InheritedWidget {
  const BarChromeInkScope({
    required this.ink,
    required super.child,
    super.key,
  });

  final Color ink;

  static Color? maybeInkOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<BarChromeInkScope>()
      ?.ink;

  @override
  bool updateShouldNotify(BarChromeInkScope oldWidget) => ink != oldWidget.ink;
}

/// Generic strip/card Chrome shell supporting `wallpaperAdaptive` (`A2`
/// primitive: top/edge wallpaper strip contrast sensing + [BarFeather]护读渐变),
/// `blur`, `liquidGlass`, `solid`, `translucent`, and `frameless`.
class BarChromeShell extends ConsumerWidget {
  const BarChromeShell({
    required this.surface,
    required this.outputName,
    required this.edge,
    required this.thickness,
    required this.child,
    super.key,
  });

  final ShellSurfaceSpec surface;
  final String outputName;
  final PanelEdge edge;
  final double thickness;
  final Widget child;

  BorderRadius _radiusFor(double r) {
    final c = Radius.circular(r);
    return switch (surface.chrome.edgeAttachment) {
      ShellEdgeAttachment.none => BorderRadius.all(c),
      ShellEdgeAttachment.topEdge => BorderRadius.only(bottomLeft: c, bottomRight: c),
      ShellEdgeAttachment.bottomEdge => BorderRadius.only(topLeft: c, topRight: c),
      ShellEdgeAttachment.leftEdge => BorderRadius.only(topRight: c, bottomRight: c),
      ShellEdgeAttachment.rightEdge => BorderRadius.only(topLeft: c, bottomLeft: c),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final mat = resolveEffectiveSurfaceMaterial(surface.material, style);
    final outlineRaw =
        shellSurfaceInstances.byId(surface.id)?.outline ??
        surface.config['outline'];
    final outlineSpec = outlineRaw != null
        ? KitSurfaceOutlineSpec.fromJson(outlineRaw)
        : null;
    final effectiveCorner = outlineSpec?.shape == KitSurfaceOutlineShape.capsule
        ? 999.0
        : style.corner(surface.cornerRadius);
    final radius = _radiusFor(effectiveCorner);
    final wallpaper = ref.watch(wallpaperAccentProvider).color;

    if (mat == ShellSurfaceMaterial.wallpaperAdaptive) {
      final settings =
          ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
      final wallAssign = ref.watch(
        wallpaperControllerProvider.select((s) => s.assignment),
      );
      final scene = MediaQuery.sizeOf(context);
      final aspect = scene.height > 0 ? scene.width / scene.height : 1.5;
      final wallSample = BarWallpaperStripCache.sampleFor(
        resource: wallAssign.forOutput(outputName),
        alignment: wallAssign.alignmentForOutput(outputName),
        darkness: wallAssign.outputDarknessOverrides[outputName] ??
            wallAssign.allDarkness,
        zoom: wallAssign.zoomForOutput(outputName),
        side: edge,
        aspectRatio: aspect,
        outputName: outputName,
      );
      return LiveBarBackdropSampler(
        enabled: settings.inkMode == BarInkMode.auto,
        horizontal: edge.isHorizontal,
        cells: 4,
        builder: (context, liveSample, previousInk, rememberInk) {
          final sample = liveBackdropToBarSample(liveSample) ?? wallSample;
          final liveInk = settings.ground == BarGround.none
              ? resolveLiveBackdropInk(liveSample, previousInk: previousInk)
              : null;
          final ink =
              liveInk ??
              BarGroundLayer.inkFor(
                wallpaper,
                settings,
                theme,
                archetype: style.archetype,
                stripSample: sample,
                style: style,
              );
          rememberInk(ink);
          final ground = BarGroundLayer(
            settings: settings,
            borderRadius: radius,
            backdrop: wallpaper,
            stripSample: sample,
            side: edge,
            surfaceId: surface.id,
            surfaceMaterial: mat,
            outlineSpec: outlineSpec,
            child: BarChromeInkScope(
              ink: ink,
              child: Padding(
                padding: EdgeInsets.all(surface.padding),
                child: child,
              ),
            ),
          );
          final useFeather = settings.ground == BarGround.none;
          return Stack(
            fit: StackFit.passthrough,
            children: <Widget>[
              if (useFeather)
                Positioned.fill(
                  child: BarFeather(
                    tint: ink == const Color(0xffffffff)
                        ? const Color(BarTokens.plateDark)
                        : const Color(BarTokens.plateLight),
                    height: thickness,
                    visible: true,
                    side: edge,
                  ),
                ),
              ground,
            ],
          );
        },
      );
    }

    final isClearDarkWallDesktop =
        surface.layer == ShellSurfaceLayerSpec.desktop &&
        theme.brightness == Brightness.light &&
        mat != ShellSurfaceMaterial.solid &&
        mat != ShellSurfaceMaterial.translucent &&
        kitEffectiveGlassFrost(KitTier.card, surfaceId: surface.id) < 0.35 &&
        wallpaper.computeLuminance() < 0.34;
    final effectiveInk = isClearDarkWallDesktop
        ? kitHighContrastDarkGlassColors.textPrimary
        : theme.colors.textPrimary;
    Widget innerContent = BarChromeInkScope(ink: effectiveInk, child: child);
    if (isClearDarkWallDesktop) {
      innerContent = ShellTheme(
        data: theme.copyWith(colors: kitHighContrastDarkGlassColors),
        child: innerContent,
      );
    }
    final padded = Padding(
      padding: EdgeInsets.all(surface.padding),
      child: innerContent,
    );

    final Widget chrome = switch (mat) {
      ShellSurfaceMaterial.frameless => padded,
      ShellSurfaceMaterial.solid || ShellSurfaceMaterial.translucent => DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colors.panelBackground.withValues(
            alpha: mat == ShellSurfaceMaterial.solid ? 1.0 : 0.88,
          ),
          borderRadius: radius,
          border: Border.all(color: theme.colors.hairlineSoft, width: 0.8),
        ),
        child: ClipRRect(borderRadius: radius, child: padded),
      ),
      ShellSurfaceMaterial.blur ||
      ShellSurfaceMaterial.liquidGlass ||
      ShellSurfaceMaterial.inherit ||
      ShellSurfaceMaterial.wallpaperAdaptive => KitGlass(
        material: kitMaterialOf(context, KitTier.card),
        tier: KitTier.card,
        surfaceId: surface.id,
        radius: effectiveCorner,
        surfaceMode: mat == ShellSurfaceMaterial.blur
            ? KitSurfaceMode.blur
            : null,
        child: padded,
      ),
    };
    if (outlineSpec != null &&
        !outlineSpec.isStandard &&
        outlineSpec.shape != KitSurfaceOutlineShape.capsule) {
      return ClipPath(
        clipper: KitSurfaceOutlineClipper(outlineSpec),
        child: chrome,
      );
    }
    return chrome;
  }
}
