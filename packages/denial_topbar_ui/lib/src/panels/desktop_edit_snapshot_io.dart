import 'package:denial_design/kit_edit_mode.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../surface/shell_desktop_widgets_store.dart';
import 'desktop_edit_profile_bar.dart' show restoreMonitorOverridesSnapshot;

/// Captures a complete transactional [KitDesktopEditSnapshot] across Top Bar,
/// Dock, Multi-Display Overrides, Surface Instances, Panels, Materials, and
/// Desktop Layer Widgets.
KitDesktopEditSnapshot captureDesktopEditSnapshot(
  BarSettings settings, {
  KitBarMode? barModeOverride,
  bool? dockEnabledOverride,
  Map<String, Object?>? dockPatch,
}) {
  final dock = shellSurfaceRuntime.dockRuntime();
  final dockExtras = <String, Object?>{...dock.extras, ...?dockPatch};
  final dockLayout = <String, Object?>{...?dock.layout, ...dockExtras};
  return KitDesktopEditSnapshot(
    barModeKey: (barModeOverride ?? shellSurfaceRuntime.barMode).key,
    dockEnabled: dockEnabledOverride ?? kitDockEnabled.value,
    barLayout: settings.layoutJson(),
    dockLayout: dockLayout,
    desktopWidgets: snapshotUserDesktopWidgetsJson(),
    desktopGeo: snapshotAllDesktopSurfaceGeo(),
    surfaceInstances: shellSurfaceInstances.toJsonList(),
    monitorOverrides: <String, Object?>{
      'monitorSyncEnabled': kitMonitorSyncEnabled.value,
      'barMonitorScope': kitBarMonitorScope.value.name,
      'barMonitorOverrides': <String, Object?>{
        for (final e in kitBarMonitorOverrides.value.entries)
          e.key: e.value.toJson(),
      },
      'dockMonitorOverrides': <String, Object?>{
        for (final e in kitDockMonitorOverrides.value.entries)
          e.key: e.value.toJson(),
      },
      'islandMonitorOverrides': <String, Object?>{
        for (final e in kitIslandMonitorOverrides.value.entries)
          e.key: e.value.toJson(),
      },
    },
    dockExtraState: dockExtras,
    panelLayoutState: <String, Object?>{
      'controls': List<String>.of(settings.controls),
      'tileSizes': List<String>.of(settings.tileSizes),
      'widgets': List<String>.of(settings.widgets),
      'ncWidgetColumns': settings.ncWidgetColumns,
      'statusOrder': List<String>.of(settings.statusOrder),
      'ncShowDndToggle': settings.ncShowDndToggle,
      'ncShowFilterBar': settings.ncShowFilterBar,
    },
    materialOverrides: <String, Object?>{
      'surfaceMode': kitSurfaceMode.value?.name,
      'panelStyle': kitPanelStyle.value?.name,
      'widgetStyle': kitWidgetStyle.value?.name,
      'glassPreset': kitGlassPreset.value.name,
      'glassFrost': kitGlassFrost.value,
      'glassRefraction': kitGlassRefraction.value,
      'glassRim': kitGlassRim.value,
      'glassBlur': kitGlassBlur.value,
      'glassConvexity': kitGlassConvexity.value,
      'glassDispersion': kitGlassDispersion.value,
      'glassSaturation': kitGlassSaturation.value,
      'glassFollowSystem': kitGlassFollowSystem.value,
      'glassSurfaces': <String, Object?>{
        for (final e in kitGlassSurfaces.value.entries)
          e.key.name: e.value.toJson(),
      },
      'glassSurfaceById': <String, Object?>{
        for (final sid in kitGlassSurfaces.overriddenSurfaceIds)
          sid: kitGlassSurfaces.rawOfSurface(sid).toJson(),
      },
    },
  );
}

/// Restores all shell layout domains from [snap] atomically.
void applyDesktopEditSnapshot(WidgetRef ref, KitDesktopEditSnapshot snap) {
  shellSurfaceRuntime.setBarMode(KitBarMode.parse(snap.barModeKey));
  kitDockEnabled.value = snap.dockEnabled;
  ref.read(barSettingsProvider.notifier).save((cur) {
    var next = cur.withLayout(snap.barLayout);
    if (snap.panelLayoutState.isNotEmpty) {
      next = next.applyBundle(snap.panelLayoutState);
    }
    return next;
  });
  final mergedDock = <String, Object?>{
    ...snap.dockLayout,
    ...snap.dockExtraState,
  };
  if (mergedDock.isNotEmpty) {
    shellSurfaceRuntime.dockRuntime().apply(mergedDock);
  }
  if (snap.surfaceInstances.isNotEmpty ||
      shellSurfaceInstances.instances.isNotEmpty) {
    shellSurfaceInstances.loadFromJson(snap.surfaceInstances, persist: true);
  }
  if (snap.monitorOverrides.isNotEmpty) {
    restoreMonitorOverridesSnapshot(snap.monitorOverrides);
  }
  _restoreMaterialOverrides(snap.materialOverrides);
  restoreUserDesktopWidgetsJson(snap.desktopWidgets);
  restoreAllDesktopSurfaceGeo(snap.desktopGeo);
}

void _restoreMaterialOverrides(Map<String, Object?> mat) {
  if (mat.isEmpty) return;
  if (mat.containsKey('surfaceMode')) {
    kitSurfaceMode.value = KitSurfaceMode.tryParse(mat['surfaceMode']);
  }
  if (mat.containsKey('panelStyle')) {
    kitPanelStyle.value = KitPanelStyle.tryParse(mat['panelStyle']);
  }
  if (mat.containsKey('widgetStyle')) {
    kitWidgetStyle.value = KitWidgetStyle.tryParse(mat['widgetStyle']);
  }
  if (mat.containsKey('glassPreset')) {
    kitGlassPreset.value =
        KitGlassPreset.tryParse(mat['glassPreset']) ?? KitGlassPreset.system;
  }
  if (mat['glassFrost'] is num) {
    kitGlassFrost.value = (mat['glassFrost'] as num).toDouble();
  }
  if (mat['glassRefraction'] is num) {
    kitGlassRefraction.value = (mat['glassRefraction'] as num).toDouble();
  }
  if (mat['glassRim'] is num) {
    kitGlassRim.value = (mat['glassRim'] as num).toDouble();
  }
  if (mat['glassBlur'] is num) {
    kitGlassBlur.value = (mat['glassBlur'] as num).toDouble();
  }
  if (mat['glassConvexity'] is num) {
    kitGlassConvexity.value = (mat['glassConvexity'] as num).toDouble();
  }
  if (mat['glassDispersion'] is num) {
    kitGlassDispersion.value = (mat['glassDispersion'] as num).toDouble();
  }
  if (mat['glassSaturation'] is num) {
    kitGlassSaturation.value = (mat['glassSaturation'] as num).toDouble();
  }
  if (mat['glassFollowSystem'] is bool) {
    kitGlassFollowSystem.value = mat['glassFollowSystem'] as bool;
  }
  if (mat['glassSurfaces'] is Map) {
    final raw = mat['glassSurfaces'] as Map;
    final next = <KitTier, KitGlassSurfaceOverride>{};
    for (final tier in KitTier.values) {
      final ov = KitGlassSurfaceOverride.fromJson(raw[tier.name]);
      if (ov.hasOverrides) next[tier] = ov;
    }
    kitGlassSurfaces.value = next;
  }
  if (mat['glassSurfaceById'] is Map) {
    final rawById = mat['glassSurfaceById'] as Map;
    final wanted = <String>{
      for (final k in rawById.keys)
        if (k != null) k.toString(),
    };
    for (final existingId in kitGlassSurfaces.overriddenSurfaceIds) {
      if (!wanted.contains(existingId)) {
        kitGlassSurfaces.clearSurface(existingId);
      }
    }
    for (final entry in rawById.entries) {
      final sid = entry.key?.toString().trim() ?? '';
      if (sid.isEmpty) continue;
      final ov = KitGlassSurfaceOverride.fromJson(entry.value);
      kitGlassSurfaces.updateSurface(sid, (_) => ov);
    }
  } else {
    for (final existingId in kitGlassSurfaces.overriddenSurfaceIds) {
      kitGlassSurfaces.clearSurface(existingId);
    }
  }
}
