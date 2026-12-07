import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/services.dart' show LaunchableApplication;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/widgets.dart';

import 'dock_look.dart';
import 'dock_settings.dart';

/// Resolved per-surface, per-output configuration for [DockContainer].
class DockResolvedInstance {
  const DockResolvedInstance({
    required this.hidden,
    required this.settings,
    this.backgroundOpacity,
    this.customCorners,
    this.shapeOverride,
  });

  final bool hidden;
  final DockSettings settings;
  final double? backgroundOpacity;
  final BorderRadius? customCorners;
  final DockShape? shapeOverride;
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
  List<String>? embeddedWidgets,
  bool? showTrash,
}) {
  var next = base;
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

/// Combines global [baseSettings], optional per-`surfaceId`
/// [ShellSurfaceInstanceConfig], and per-monitor [KitDockMonitorOverride] for
/// one Dock host on [outputName].
DockResolvedInstance resolveDockInstanceConfig({
  required DockSettings baseSettings,
  required String surfaceId,
  required ShellSurfaceSpec? surface,
  required String outputName,
  required List<LaunchableApplication> catalog,
}) {
  final isPrimary = surface == null || surface.slot == 'primaryDock';
  final inst =
      (surface != null ? shellSurfaceInstances.byId(surface.id) : null) ??
      shellSurfaceInstances.byId(surfaceId);

  if ((surface != null && !surface.enabled) || (inst != null && !inst.enabled)) {
    return DockResolvedInstance(hidden: true, settings: baseSettings);
  }

  final monOv =
      isPrimary ? kitDockMonitorOverrides.of(outputName) : KitDockMonitorOverride.empty;
  final applyMon = isPrimary && (!kitMonitorSyncEnabled.value || monOv.hasOverrides);
  if (applyMon && monOv.hidden) {
    return DockResolvedInstance(hidden: true, settings: baseSettings);
  }

  var settings = baseSettings;
  double? bgOpacity;
  DockShape? shapeOverride;

  if (inst != null) {
    bgOpacity = inst.backgroundOpacity;
    shapeOverride = _shapeFromString(inst.shape);
    final pinnedIds = inst.pinnedApps;
    final nextZones = _zonesWithEmbeddedWidgets(
      base: settings.zones,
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

  final defaultRadius =
      settings.cornerRadiusOverride ?? DockLook.mac.radius;
  final customCorners = _cornersFrom(
    fallback: defaultRadius,
    tl: (applyMon ? monOv.radiusTopLeft : null) ?? inst?.radiusTopLeft,
    tr: (applyMon ? monOv.radiusTopRight : null) ?? inst?.radiusTopRight,
    bl: (applyMon ? monOv.radiusBottomLeft : null) ?? inst?.radiusBottomLeft,
    br: (applyMon ? monOv.radiusBottomRight : null) ?? inst?.radiusBottomRight,
  );

  return DockResolvedInstance(
    hidden: false,
    settings: settings,
    backgroundOpacity: bgOpacity,
    customCorners: customCorners,
    shapeOverride: shapeOverride,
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
