import 'dart:math' as math;

import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/surfaces.dart' show ShellLayoutSettings;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter/widgets.dart';

import '../bar_settings.dart';
import '../bar_tokens.dart';
import '../island/island.dart';
import '../island/island_options.dart';
import 'shell_manifest_work_area.dart';

/// Resolved per-surface, per-output configuration for a `bar.strip` surface.
class BarStripResolvedInstance {
  const BarStripResolvedInstance({
    required this.hidden,
    required this.settings,
    required this.thickness,
    required this.side,
    this.backgroundOpacity,
    this.customBorderRadius,
    this.lengthPercent,
    this.align,
    this.capsuleGroups = const <BarCapsuleGroupSpec>[],
    this.islandHeightOverride,
    this.material,
  });

  final bool hidden;
  final BarSettings settings;
  final double thickness;
  final PanelEdge side;
  final double? backgroundOpacity;
  final BorderRadius? customBorderRadius;
  final double? lengthPercent;
  final String? align;
  final List<BarCapsuleGroupSpec> capsuleGroups;
  final double? islandHeightOverride;
  final ShellSurfaceMaterial? material;
}

BarSide _barSideFromEdge(ShellSurfaceEdge edge) => switch (edge) {
  ShellSurfaceEdge.top => BarSide.top,
  ShellSurfaceEdge.bottom => BarSide.bottom,
  ShellSurfaceEdge.left => BarSide.left,
  ShellSurfaceEdge.right => BarSide.right,
};

BarAutoHideMode _autoHideFromSpec(
  ShellAutoHideMode mode,
  BarAutoHideMode fallback,
) => switch (mode) {
  ShellAutoHideMode.always => BarAutoHideMode.always,
  ShellAutoHideMode.smart => BarAutoHideMode.dodgeActive,
  ShellAutoHideMode.dodge => BarAutoHideMode.dodgeAll,
  ShellAutoHideMode.never =>
    fallback == BarAutoHideMode.never ? BarAutoHideMode.never : fallback,
};

BarPartPill _pillForFlag(bool enabled, BarPartPill current) => enabled
    ? (current == BarPartPill.none ? BarPartPill.uniform : current)
    : BarPartPill.none;

BarShape? _shapeForInstance(String raw) => switch (raw) {
  'strip' || 'docked' => BarShape.strip,
  'floating' => BarShape.floating,
  'islands' || 'pill' => BarShape.islands,
  _ => BarShape.parse(raw),
};

BarZones _zonesWithOverrides({
  required BarZones base,
  List<String>? left,
  List<String>? center,
  List<String>? right,
}) => BarZones(
  start: left ?? base.start,
  center: center ?? base.center,
  end: right ?? base.end,
  partOptions: base.partOptions,
).sanitized();

BorderRadius? _cornersFrom({
  required double fallback,
  double? tl,
  double? tr,
  double? bl,
  double? br,
}) {
  if (tl == null && tr == null && bl == null && br == null) return null;
  return BorderRadius.only(
    topLeft: Radius.circular(tl ?? fallback),
    topRight: Radius.circular(tr ?? fallback),
    bottomLeft: Radius.circular(bl ?? fallback),
    bottomRight: Radius.circular(br ?? fallback),
  );
}

Map<String, Map<String, Object?>> _mergeInstancePartOptions({
  required BarSettings base,
  required bool isPrimary,
  required Map<String, Map<String, Object?>> instPartOptions,
  required Map<String, Map<String, Object?>> instPartGestures,
}) {
  if (instPartOptions.isEmpty && instPartGestures.isEmpty && isPrimary) {
    return base.effectivePartOptions;
  }
  final merged = <String, Map<String, Object?>>{};
  if (isPrimary) {
    for (final e in base.effectivePartOptions.entries) {
      merged[e.key] = Map<String, Object?>.of(e.value);
    }
  }
  for (final e in instPartOptions.entries) {
    final prev = merged[e.key] ?? const <String, Object?>{};
    merged[e.key] = <String, Object?>{...prev, ...e.value};
  }
  for (final e in instPartGestures.entries) {
    if (e.value.isEmpty) continue;
    final prev = merged[e.key] ?? const <String, Object?>{};
    merged[e.key] = <String, Object?>{
      ...prev,
      'gestures': Map<String, Object?>.of(e.value),
    };
  }
  return <String, Map<String, Object?>>{
    for (final e in merged.entries)
      if (e.value.isNotEmpty) e.key: Map<String, Object?>.unmodifiable(e.value),
  };
}

double? _barOptDouble(Object? raw) => raw is num ? raw.toDouble() : null;

bool? _barOptBool(Object? raw) => raw is bool ? raw : null;

List<String>? _barOptStrings(Object? raw) {
  if (raw is! List) return null;
  return List<String>.unmodifiable(<String>[
    for (final e in raw)
      if (e != null && e.toString().trim().isNotEmpty) e.toString().trim(),
  ]);
}

/// Resolves the effective [BarStripResolvedInstance] for `(surfaceId, outputName)`
/// combining global [baseSettings], per-instance [ShellSurfaceInstanceConfig],
/// per-monitor [KitBarMonitorOverride] + `inst.monitorOverrides[outputName]`,
/// and [KitIslandMonitorOverride].
BarStripResolvedInstance resolveBarStripInstance({
  required String surfaceId,
  required ShellSurfaceSpec? surface,
  required String outputName,
  required bool isMainOutput,
  required int monitorId,
  required int? activeMonitorId,
  required BarSettings baseSettings,
  required ShellLayoutSettings layout,
  required bool isOverrideActive,
}) {
  final isPrimary = surface == null || surface.slot == 'primaryBar';
  final inst = shellSurfaceInstances.byId(surfaceId);

  if (surface != null && !surface.enabled) {
    return BarStripResolvedInstance(
      hidden: true,
      settings: baseSettings,
      thickness: layout.systemBarThickness,
      side: PanelEdge.top,
    );
  }
  if (inst != null && !inst.enabled) {
    return BarStripResolvedInstance(
      hidden: true,
      settings: baseSettings,
      thickness: inst.thickness,
      side: PanelEdge.top,
    );
  }

  if (isPrimary) {
    final monScope = kitBarMonitorScope.value;
    if (monScope == KitMonitorScope.primaryOnly && !isMainOutput) {
      return BarStripResolvedInstance(
        hidden: true,
        settings: baseSettings,
        thickness: layout.systemBarThickness,
        side: PanelEdge.top,
      );
    }
    if (monScope == KitMonitorScope.activeMonitorOnly) {
      final isActiveMonitor = activeMonitorId != null
          ? activeMonitorId == monitorId
          : isMainOutput;
      if (!isActiveMonitor) {
        return BarStripResolvedInstance(
          hidden: true,
          settings: baseSettings,
          thickness: layout.systemBarThickness,
          side: PanelEdge.top,
        );
      }
    }
  }

  final rawInstMon =
      outputName.isNotEmpty ? inst?.monitorOverrides[outputName] : null;
  final hasInstMon = rawInstMon != null && rawInstMon.isNotEmpty;
  if (hasInstMon && rawInstMon['hidden'] == true) {
    return BarStripResolvedInstance(
      hidden: true,
      settings: baseSettings,
      thickness: inst?.thickness ?? layout.systemBarThickness,
      side: PanelEdge.top,
    );
  }

  final monOv =
      isPrimary ? kitBarMonitorOverrides.of(outputName) : KitBarMonitorOverride.empty;
  final applyMon = isPrimary && (!kitMonitorSyncEnabled.value || monOv.hasOverrides);
  if (applyMon && monOv.hidden) {
    return BarStripResolvedInstance(
      hidden: true,
      settings: baseSettings,
      thickness: layout.systemBarThickness,
      side: PanelEdge.top,
    );
  }

  var settings = baseSettings;
  double? bgOpacity;
  ShellSurfaceMaterial? material = inst?.material;
  if (inst != null) {
    final hasZones =
        inst.leftItems != null ||
        inst.centerItems != null ||
        inst.rightItems != null;
    final nextShape =
        _shapeForInstance(inst.shape) ??
        (inst.hasCustomCorners && settings.shape == BarShape.strip
            ? BarShape.floating
            : settings.shape);
    final allowSecondaryIsland =
        isPrimary ||
        (inst.centerItems?.contains(BarPart.island) ?? false) ||
        surface.config['allowIsland'] == true;
    bgOpacity = inst.backgroundOpacity;
    settings = settings.copyWith(
      barHeight: inst.thickness,
      barSide: _barSideFromEdge(inst.edge),
      shape: nextShape,
      partPill: inst.partPill != null
          ? _pillForFlag(inst.partPill!, settings.partPill)
          : (inst.shape == 'pill' ? BarPartPill.uniform : settings.partPill),
      textScale: inst.textScale ?? settings.textScale,
      partOptions: _mergeInstancePartOptions(
        base: settings,
        isPrimary: isPrimary,
        instPartOptions: inst.partOptions,
        instPartGestures: inst.partGestures,
      ),
      zones: hasZones
          ? _zonesWithOverrides(
              base: settings.zones,
              left: inst.leftItems,
              center: inst.centerItems,
              right: inst.rightItems,
            )
          : settings.explicitZones,
      ground: bgOpacity == null
          ? settings.ground
          : (bgOpacity <= 0.005
                ? BarGround.none
                : (settings.ground == BarGround.none
                      ? BarGround.plate
                      : settings.ground)),
      groundOpacity: bgOpacity ?? settings.groundOpacity,
      barAutoHideMode: isPrimary
          ? _autoHideFromSpec(inst.autoHide, settings.barAutoHideMode)
          : switch (inst.autoHide) {
              ShellAutoHideMode.always => BarAutoHideMode.always,
              ShellAutoHideMode.smart => BarAutoHideMode.dodgeActive,
              ShellAutoHideMode.dodge => BarAutoHideMode.dodgeAll,
              ShellAutoHideMode.never => BarAutoHideMode.never,
            },
      islandEnabled: allowSecondaryIsland ? settings.islandEnabled : false,
    );
  } else if (!isPrimary) {
    final cfg = surface.config;
    settings = settings.copyWith(
      barHeight: surface.placement.thickness,
      barSide: _barSideFromEdge(surface.placement.edge),
      islandEnabled: cfg['allowIsland'] == true ? settings.islandEnabled : false,
      partOptions: const <String, Map<String, Object?>>{},
    );
  }

  double? islandHeightOverride;
  if (applyMon && monOv.hasOverrides) {
    final zo = monOv.zoneOverrides;
    if (monOv.backgroundOpacity != null) bgOpacity = monOv.backgroundOpacity;
    settings = settings.copyWith(
      barHeight: monOv.barHeight ?? settings.barHeight,
      textScale: monOv.textScale ?? settings.textScale,
      barSide: monOv.barSide != null
          ? BarSide.parse(monOv.barSide)
          : settings.barSide,
      shape: monOv.shape != null
          ? (BarShape.parse(monOv.shape) ?? settings.shape)
          : (monOv.hasCustomCorners && settings.shape == BarShape.strip
                ? BarShape.floating
                : settings.shape),
      islandEnabled: monOv.hideIsland ? false : settings.islandEnabled,
      partPill: monOv.partPill != null
          ? _pillForFlag(monOv.partPill!, settings.partPill)
          : settings.partPill,
      ground: bgOpacity == null
          ? settings.ground
          : (bgOpacity <= 0.005
                ? BarGround.none
                : (settings.ground == BarGround.none
                      ? BarGround.plate
                      : settings.ground)),
      groundOpacity: bgOpacity ?? settings.groundOpacity,
      autoHide: monOv.autoHide,
      zones: zo != null && zo.isNotEmpty
          ? _zonesWithOverrides(
              base: settings.zones,
              left: zo['left'],
              center: zo['center'],
              right: zo['right'],
            )
          : settings.explicitZones,
    );
  }

  if (hasInstMon) {
    final monOpacity = _barOptDouble(rawInstMon['backgroundOpacity']);
    if (monOpacity != null) bgOpacity = monOpacity.clamp(0.0, 1.0);
    final monHeight =
        _barOptDouble(rawInstMon['barHeight']) ??
        _barOptDouble(rawInstMon['thickness']);
    final monScale = _barOptDouble(rawInstMon['textScale']);
    final monSideRaw =
        rawInstMon['barSide']?.toString() ?? rawInstMon['edge']?.toString();
    final monShapeRaw = rawInstMon['shape']?.toString();
    final monHideIsland = _barOptBool(rawInstMon['hideIsland']);
    final monPill = _barOptBool(rawInstMon['partPill']);
    final monAutoHide = _barOptBool(rawInstMon['autoHide']);
    final monMaterialRaw = rawInstMon['material'];
    if (monMaterialRaw != null) {
      material = ShellSurfaceMaterial.parse(monMaterialRaw);
    }
    final rawZoneMap = rawInstMon['zoneOverrides'] is Map
        ? rawInstMon['zoneOverrides'] as Map
        : null;
    final monLeft =
        _barOptStrings(rawInstMon['leftItems']) ??
        _barOptStrings(rawZoneMap?['left']);
    final monCenter =
        _barOptStrings(rawInstMon['centerItems']) ??
        _barOptStrings(rawZoneMap?['center']);
    final monRight =
        _barOptStrings(rawInstMon['rightItems']) ??
        _barOptStrings(rawZoneMap?['right']);
    final hasMonZones = monLeft != null || monCenter != null || monRight != null;

    settings = settings.copyWith(
      barHeight: monHeight ?? settings.barHeight,
      textScale: monScale ?? settings.textScale,
      barSide: monSideRaw != null ? BarSide.parse(monSideRaw) : settings.barSide,
      shape: monShapeRaw != null
          ? (_shapeForInstance(monShapeRaw) ?? settings.shape)
          : settings.shape,
      islandEnabled: monHideIsland == true ? false : settings.islandEnabled,
      partPill: monPill != null
          ? _pillForFlag(monPill, settings.partPill)
          : settings.partPill,
      ground: bgOpacity == null
          ? settings.ground
          : (bgOpacity <= 0.005
                ? BarGround.none
                : (settings.ground == BarGround.none
                      ? BarGround.plate
                      : settings.ground)),
      groundOpacity: bgOpacity ?? settings.groundOpacity,
      autoHide: monAutoHide ?? settings.autoHide,
      zones: hasMonZones
          ? _zonesWithOverrides(
              base: settings.zones,
              left: monLeft,
              center: monCenter,
              right: monRight,
            )
          : settings.explicitZones,
    );
  }

  if (isPrimary) {
    final primaryIslandSpec =
        shellManifestRegistry.resolveActive(kitPreset.value)?.surfaceBySlot('primaryIsland');
    final islandInst = primaryIslandSpec == null
        ? null
        : shellSurfaceInstances.byId(primaryIslandSpec.id);
    if (islandInst != null &&
        (!islandInst.enabled ||
            (islandInst.islandMode != null && islandInst.islandMode != 'bar'))) {
      settings = settings.copyWith(islandEnabled: false);
    }
    final islandOv = kitIslandMonitorOverrides.of(outputName);
    final applyIsland =
        !kitMonitorSyncEnabled.value || islandOv.hasOverrides;
    if (applyIsland && islandOv.hasOverrides) {
      if (islandOv.hidden ||
          (islandOv.placement != null && islandOv.placement != 'bar')) {
        settings = settings.copyWith(islandEnabled: false);
      }
      if (islandOv.height != null) {
        islandHeightOverride = islandOv.height;
      }
    }
  }

  final side = resolveBarStripPanelEdge(
    surface: surface,
    configuredSide: settings.barSide,
    layout: layout,
    isOverrideActive: isOverrideActive,
  );

  final lockThickness = surface?.config['lockThickness'] == true;
  final effectiveThickness =
      _barOptDouble(rawInstMon?['barHeight']) ??
      _barOptDouble(rawInstMon?['thickness']) ??
      ((applyMon && monOv.barHeight != null)
          ? monOv.barHeight!
          : inst != null
          ? inst.thickness
          : (!isPrimary || (isOverrideActive && lockThickness)) &&
                surface != null &&
                surface.placement.thickness > 0
          ? surface.placement.thickness
          : (settings.barHeight ?? layout.systemBarThickness));

  final attached = settings.shape == BarShape.strip;
  final fallbackCorner =
      attached || settings.cap == BarCap.square ? 0.0 : settings.cornerRadius;
  final customBorderRadius = _cornersFrom(
    fallback: fallbackCorner,
    tl:
        _barOptDouble(rawInstMon?['radiusTopLeft']) ??
        (applyMon ? monOv.radiusTopLeft : null) ??
        inst?.radiusTopLeft,
    tr:
        _barOptDouble(rawInstMon?['radiusTopRight']) ??
        (applyMon ? monOv.radiusTopRight : null) ??
        inst?.radiusTopRight,
    bl:
        _barOptDouble(rawInstMon?['radiusBottomLeft']) ??
        (applyMon ? monOv.radiusBottomLeft : null) ??
        inst?.radiusBottomLeft,
    br:
        _barOptDouble(rawInstMon?['radiusBottomRight']) ??
        (applyMon ? monOv.radiusBottomRight : null) ??
        inst?.radiusBottomRight,
  );

  final lengthPercent =
      _barOptDouble(rawInstMon?['lengthPercent']) ??
      inst?.lengthPercent ??
      (surface?.placement.lengthMode == ShellSurfaceLengthMode.percent
          ? surface?.placement.lengthPercent
          : null);
  final align =
      rawInstMon?['align']?.toString() ??
      inst?.align ??
      surface?.placement.align;

  return BarStripResolvedInstance(
    hidden: side == PanelEdge.hidden,
    settings: settings,
    thickness: effectiveThickness,
    side: side == PanelEdge.hidden ? PanelEdge.top : side,
    backgroundOpacity: bgOpacity,
    customBorderRadius: customBorderRadius,
    lengthPercent: lengthPercent,
    align: align,
    capsuleGroups: inst?.capsuleGroups ?? const <BarCapsuleGroupSpec>[],
    islandHeightOverride: islandHeightOverride,
    material: material,
  );
}

/// Builds the [IslandOptions] and optional embedded [Island] widget for a bar.
({IslandOptions options, double islandHeight, Island? island})
buildBarStripEmbeddedIsland({
  required BuildContext context,
  required BarSettings settings,
  required PanelEdge side,
  required double bodyHeight,
  required double? islandHeightOverride,
  required KitBarMode mode,
  required dynamic services,
  required int monitorId,
  required ValueNotifier<double> islandReserved,
  required ValueNotifier<int> toggleSignal,
  required bool workspaceInIsland,
  required double islandWorkspaceWidth,
  required VoidCallback onControlCenter,
  required VoidCallback onClockTap,
  required Widget Function() buildWorkspaces,
  required String Function(BuildContext ctx, DateTime now) dateLabelFor,
}) {
  final islandPartOpts = settings.partOptionsFor(BarPart.island);
  final effectiveIslandSettings = islandPartOpts.isEmpty
      ? settings
      : settings.copyWith(
          islandHoverPeek: islandPartOpts['hoverPeek'] is bool
              ? islandPartOpts['hoverPeek'] as bool
              : null,
          islandHoverFade: islandPartOpts['hoverFade'] is bool
              ? islandPartOpts['hoverFade'] as bool
              : null,
          islandSplit: islandPartOpts['split'] is bool
              ? islandPartOpts['split'] as bool
              : null,
          islandWidth: (islandPartOpts['widthPercent'] as num?)?.round(),
        );
  final options = IslandOptions(
    effectiveIslandSettings,
    mode: mode,
    top: side == PanelEdge.top,
  );
  final islandHeight =
      islandHeightOverride ??
      (settings.islandNotch && side == PanelEdge.top
          ? math.max(BarTokens.islandMinHeight, bodyHeight)
          : math.max(
              BarTokens.islandMinHeight,
              math.min(BarTokens.islandHeight, bodyHeight - 5),
            ));
  final island = options.present
      ? Island(
          services: services,
          monitorId: monitorId,
          settings: options.effective,
          height: islandHeight,
          reserved: islandReserved,
          dateLabelFor: dateLabelFor,
          onControlCenter: onControlCenter,
          onNotifications: onClockTap,
          notch: settings.islandNotch && side == PanelEdge.top,
          toggleSignal: toggleSignal,
          workspace: workspaceInIsland ? buildWorkspaces() : null,
          workspaceWidth: workspaceInIsland ? islandWorkspaceWidth : 0.0,
        )
      : null;
  return (options: options, islandHeight: islandHeight, island: island);
}

/// Constrains and aligns a horizontal or vertical bar strip when
/// [lengthPercent] is below `100%`.
Widget wrapBarStripLengthAlign({
  required Widget child,
  required bool horizontal,
  required double? lengthPercent,
  required String? align,
}) {
  if (lengthPercent == null || lengthPercent >= 99.9) return child;
  final factor = (lengthPercent / 100.0).clamp(0.10, 1.0).toDouble();
  final alignment = horizontal
      ? switch (align) {
          'start' => Alignment.centerLeft,
          'end' => Alignment.centerRight,
          _ => Alignment.center,
        }
      : switch (align) {
          'start' => Alignment.topCenter,
          'end' => Alignment.bottomCenter,
          _ => Alignment.center,
        };
  return Align(
    alignment: alignment,
    child: FractionallySizedBox(
      widthFactor: horizontal ? factor : null,
      heightFactor: horizontal ? null : factor,
      child: child,
    ),
  );
}
