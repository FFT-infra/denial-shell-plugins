import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/services.dart' show LaunchableApplication;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/widgets.dart';

import 'dock_instance_mutations.dart' show isPrimaryDockSurfaceId;
import 'dock_look.dart';
import 'dock_settings.dart';

/// Resolved per-surface, per-output configuration for [DockContainer].
class DockResolvedInstance {
  const DockResolvedInstance({
    required this.hidden,
    required this.settings,
    this.isPrimary = true,
    this.backgroundOpacity,
    this.customCorners,
    this.shapeOverride,
    this.dockOrder,
    this.material,
  });

  final bool hidden;
  final DockSettings settings;
  final bool isPrimary;
  final double? backgroundOpacity;
  final BorderRadius? customCorners;
  final DockShape? shapeOverride;
  final List<DockOrderItem>? dockOrder;
  final ShellSurfaceMaterial? material;
}

DockPosition _positionFromEdge(ShellSurfaceEdge edge) => switch (edge) {
  ShellSurfaceEdge.top => DockPosition.top,
  ShellSurfaceEdge.left => DockPosition.left,
  ShellSurfaceEdge.right => DockPosition.right,
  ShellSurfaceEdge.bottom => DockPosition.bottom,
};

DockVisibilityMode _visibilityFromAutoHide(ShellAutoHideMode mode) =>
    switch (mode) {
      ShellAutoHideMode.never => DockVisibilityMode.always,
      ShellAutoHideMode.always => DockVisibilityMode.persistent,
      ShellAutoHideMode.smart ||
      ShellAutoHideMode.dodge => DockVisibilityMode.smart,
    };

DockShape? _shapeFromString(String raw) => switch (raw.trim()) {
  'strip' || 'docked' || 'bar' => DockShape.bar,
  'floating' || 'pill' => DockShape.floating,
  _ => null,
};

List<DockPin> _pinsFromAppIds(
  List<String> appIds,
  List<DockPin> existingPins,
  List<LaunchableApplication> catalog,
) {
  final byExisting = <String, DockPin>{
    for (final p in existingPins) appIdentity(p.appId): p,
  };
  final byCatalog = <String, LaunchableApplication>{
    for (final app in catalog) ...<String, LaunchableApplication>{
      appIdentity(app.id): app,
      appIdentity(app.appId): app,
    },
  };
  final out = <DockPin>[];
  final seen = <String>{};
  for (final raw in appIds) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) continue;
    final id = appIdentity(trimmed);
    if (!seen.add(id)) continue;
    final prev = byExisting[id];
    if (prev != null) {
      out.add(prev);
      continue;
    }
    final app = byCatalog[id];
    out.add(
      DockPin(
        id: app?.id ?? trimmed,
        appId: app?.appId ?? trimmed,
        name: app?.name ?? trimmed.split('.').first,
      ),
    );
  }
  return List<DockPin>.unmodifiable(out);
}

DockZones _zonesWithEmbeddedWidgets({
  required DockZones base,
  required bool isPrimary,
  List<String>? embeddedWidgets,
  bool? showTrash,
}) {
  var next = isPrimary
      ? base
      : DockZones(
          leading: <String>[
            for (final id in base.leading)
              if (DockPart.own(id)) id,
          ],
          trailing: <String>[
            for (final id in base.trailing)
              if (DockPart.own(id)) id,
          ],
        );
  if (showTrash != null) {
    next = showTrash ? next : next.without(DockPart.trash);
  }
  if (embeddedWidgets != null) {
    final clean = <String>[
      for (final w in embeddedWidgets)
        if (w.trim().isNotEmpty) w.trim(),
    ];
    final trailing = <String>[
      ...next.trailing,
      for (final w in clean)
        if (!next.contains(w)) w,
    ];
    next = DockZones(leading: next.leading, trailing: trailing).sanitized();
  }
  return next;
}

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

double? _optDouble(Object? raw) => raw is num ? raw.toDouble() : null;

bool? _optBool(Object? raw) => raw is bool ? raw : null;

List<String>? _optStringList(Object? raw) {
  if (raw is! List) return null;
  return List<String>.unmodifiable(<String>[
    for (final item in raw)
      if (item != null && item.toString().trim().isNotEmpty)
        item.toString().trim(),
  ]);
}

DockVisibilityMode? _optVisibility(Object? raw) {
  if (raw is bool) {
    return raw ? DockVisibilityMode.smart : DockVisibilityMode.always;
  }
  if (raw is String) {
    switch (raw.trim()) {
      case 'always':
        return DockVisibilityMode.persistent;
      case 'smart':
      case 'dodge':
        return DockVisibilityMode.smart;
      case 'never':
        return DockVisibilityMode.always;
    }
  }
  return null;
}

/// Combines global [baseSettings], optional per-`surfaceId`
/// [ShellSurfaceInstanceConfig], and per-monitor [KitDockMonitorOverride] +
/// per-`(surfaceId, outputName)` `monitorOverrides[outputName]` for one Dock host.
DockResolvedInstance resolveDockInstanceConfig({
  required DockSettings baseSettings,
  required String surfaceId,
  required ShellSurfaceSpec? surface,
  required String outputName,
  required List<LaunchableApplication> catalog,
}) {
  final isPrimary = isPrimaryDockSurfaceId(surfaceId, surface: surface);
  final inst =
      (surface != null ? shellSurfaceInstances.byId(surface.id) : null) ??
      shellSurfaceInstances.byId(surfaceId);

  if ((surface != null && !surface.enabled) || (inst != null && !inst.enabled)) {
    return DockResolvedInstance(
      hidden: true,
      settings: baseSettings,
      isPrimary: isPrimary,
    );
  }

  final rawInstMon =
      outputName.isNotEmpty ? inst?.monitorOverrides[outputName] : null;
  final hasInstMon = rawInstMon != null && rawInstMon.isNotEmpty;
  if (hasInstMon && rawInstMon['hidden'] == true) {
    return DockResolvedInstance(
      hidden: true,
      settings: baseSettings,
      isPrimary: isPrimary,
    );
  }

  final monOv =
      isPrimary ? kitDockMonitorOverrides.of(outputName) : KitDockMonitorOverride.empty;
  final applyMon = isPrimary && (!kitMonitorSyncEnabled.value || monOv.hasOverrides);
  if (applyMon && monOv.hidden) {
    return DockResolvedInstance(
      hidden: true,
      settings: baseSettings,
      isPrimary: isPrimary,
    );
  }

  var settings = baseSettings;
  double? bgOpacity;
  DockShape? shapeOverride;
  List<DockOrderItem>? dockOrder = inst?.dockOrder;
  ShellSurfaceMaterial? material = inst?.material;

  if (inst != null) {
    bgOpacity = inst.backgroundOpacity;
    shapeOverride = _shapeFromString(inst.shape);
    final pinnedIds = inst.pinnedApps;
    final nextZones = _zonesWithEmbeddedWidgets(
      base: settings.zones,
      isPrimary: isPrimary,
      embeddedWidgets: inst.embeddedWidgets,
      showTrash: inst.showTrash,
    );
    settings = settings.copyWith(
      pinned: pinnedIds == null
          ? null
          : _pinsFromAppIds(pinnedIds, settings.pinned, catalog),
      iconSize: inst.iconSize ?? settings.iconSize,
      position: _positionFromEdge(inst.edge),
      visibility: _visibilityFromAutoHide(inst.autoHide),
      showUnpinnedRunning: inst.showRunningApps ?? settings.showUnpinnedRunning,
      showTrash: inst.showTrash ?? settings.showTrash,
      magnification: inst.magnification ?? settings.magnification,
      zones: nextZones,
    );
  } else if (!isPrimary) {
    settings = settings.copyWith(
      zones: _zonesWithEmbeddedWidgets(
        base: settings.zones,
        isPrimary: false,
      ),
    );
  }

  if (applyMon && monOv.hasOverrides) {
    if (monOv.backgroundOpacity != null) bgOpacity = monOv.backgroundOpacity;
    settings = settings.copyWith(
      pinned: monOv.pinned == null
          ? null
          : _pinsFromAppIds(monOv.pinned!, settings.pinned, catalog),
      iconSize: monOv.iconSize ?? settings.iconSize,
      position: monOv.position != null
          ? DockPosition.parse(monOv.position)
          : settings.position,
      visibility: monOv.autoHide != null
          ? (monOv.autoHide!
                ? DockVisibilityMode.smart
                : DockVisibilityMode.always)
          : settings.visibility,
    );
  }

  if (hasInstMon) {
    final monOpacity = _optDouble(rawInstMon['backgroundOpacity']);
    if (monOpacity != null) bgOpacity = monOpacity.clamp(0.0, 1.0);
    final monShapeRaw = rawInstMon['shape']?.toString();
    if (monShapeRaw != null) {
      final parsedShape = _shapeFromString(monShapeRaw);
      if (parsedShape != null) shapeOverride = parsedShape;
    }
    final monPins =
        _optStringList(rawInstMon['pinnedApps']) ??
        _optStringList(rawInstMon['pinned']);
    final monWidgets = _optStringList(rawInstMon['embeddedWidgets']);
    final monShowTrash = _optBool(rawInstMon['showTrash']);
    final monShowRunning = _optBool(rawInstMon['showRunningApps']);
    final monMag = _optBool(rawInstMon['magnification']);
    final monIconSize = _optDouble(rawInstMon['iconSize']);
    final monPosRaw =
        rawInstMon['position']?.toString() ?? rawInstMon['edge']?.toString();
    final monVis = _optVisibility(rawInstMon['autoHide']);
    final monOrder = parseDockOrderList(rawInstMon['dockOrder']);
    if (monOrder != null) dockOrder = monOrder;
    if (rawInstMon['material'] != null) {
      material = ShellSurfaceMaterial.parse(rawInstMon['material']);
    }

    settings = settings.copyWith(
      pinned: monPins == null
          ? null
          : _pinsFromAppIds(monPins, settings.pinned, catalog),
      iconSize: monIconSize?.clamp(24.0, 88.0).toDouble() ?? settings.iconSize,
      position: monPosRaw != null
          ? DockPosition.parse(monPosRaw)
          : settings.position,
      visibility: monVis ?? settings.visibility,
      showUnpinnedRunning: monShowRunning ?? settings.showUnpinnedRunning,
      showTrash: monShowTrash ?? settings.showTrash,
      magnification: monMag ?? settings.magnification,
      zones: (monWidgets != null || monShowTrash != null)
          ? _zonesWithEmbeddedWidgets(
              base: settings.zones,
              isPrimary: isPrimary,
              embeddedWidgets: monWidgets,
              showTrash: monShowTrash,
            )
          : settings.zones,
    );
  }

  final defaultRadius =
      settings.cornerRadiusOverride ?? DockLook.mac.radius;
  final customCorners = _cornersFrom(
    fallback: defaultRadius,
    tl:
        _optDouble(rawInstMon?['radiusTopLeft']) ??
        (applyMon ? monOv.radiusTopLeft : null) ??
        inst?.radiusTopLeft,
    tr:
        _optDouble(rawInstMon?['radiusTopRight']) ??
        (applyMon ? monOv.radiusTopRight : null) ??
        inst?.radiusTopRight,
    bl:
        _optDouble(rawInstMon?['radiusBottomLeft']) ??
        (applyMon ? monOv.radiusBottomLeft : null) ??
        inst?.radiusBottomLeft,
    br:
        _optDouble(rawInstMon?['radiusBottomRight']) ??
        (applyMon ? monOv.radiusBottomRight : null) ??
        inst?.radiusBottomRight,
  );

  return DockResolvedInstance(
    hidden: false,
    settings: settings,
    isPrimary: isPrimary,
    backgroundOpacity: bgOpacity,
    customCorners: customCorners,
    shapeOverride: shapeOverride,
    dockOrder: dockOrder,
    material: material,
  );
}

/// Applies resolved opacity and shape overrides on top of [baseLook].
DockLook resolveEffectiveDockLook(
  DockLook baseLook,
  DockResolvedInstance resolved,
) {
  var next = baseLook;
  if (resolved.backgroundOpacity != null) {
    next = DockLook.resolve(next, <String, Object?>{
      DockLook.opacityKey: resolved.backgroundOpacity!,
    });
  }
  if (resolved.shapeOverride != null) {
    next = DockLook.resolve(next, <String, Object?>{
      DockLook.shapeKey: resolved.shapeOverride!.name,
    });
  }
  return next;
}

/// Marks overridden capsule attributes in `chosen` so [buildDockCapsuleSurface]
/// honors explicit per-instance/per-monitor opacity even under Liquid Glass.
Map<String, Object?> effectiveDockChosen(
  Map<String, Object?> chosen,
  DockResolvedInstance resolved,
) {
  if (resolved.backgroundOpacity == null) return chosen;
  return <String, Object?>{
    ...chosen,
    DockLook.opacityKey: resolved.backgroundOpacity,
  };
}
