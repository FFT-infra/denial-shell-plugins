/// Pure-Dart surface categorization helper for Studio 2.0 `Material` tab,
/// grouping active Bar / Dock / Island / Panel / Card targets by `surfaceId`
/// so optical glass parameters tune each surface independently.
library;

import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_module_engine/kit_module_schema.dart';

/// Five visual surface categories exposed in Studio Material Overrides.
enum StudioMaterialCategory {
  bar(KitTier.dock, 'Bar', '顶栏与边栏'),
  dock(KitTier.dock, 'Dock', '程序坞'),
  island(KitTier.popover, 'Island', '灵动岛'),
  panel(KitTier.popover, 'Panel', '控制与通知面板'),
  card(KitTier.card, 'Card', '桌面卡片与小组件');

  const StudioMaterialCategory(this.fallbackTier, this.labelEn, this.labelZh);

  final KitTier fallbackTier;
  final String labelEn;
  final String labelZh;

  String label({required bool chinese}) => chinese ? labelZh : labelEn;
}

/// One concrete `surfaceId` entry selectable in `StudioMaterialOverridesTab`.
class StudioMaterialSurfaceTarget {
  const StudioMaterialSurfaceTarget({
    required this.surfaceId,
    required this.label,
    required this.category,
    this.instanceConfig,
  });

  final String surfaceId;
  final String label;
  final StudioMaterialCategory category;
  final ShellSurfaceInstanceConfig? instanceConfig;

  bool get supportsInstanceChrome =>
      category == StudioMaterialCategory.bar ||
      category == StudioMaterialCategory.dock ||
      category == StudioMaterialCategory.island;
}

/// Extracts persisted desktop widget IDs from `kitStore.read()['desktopWidgets']`.
List<String> extractDesktopWidgetIdsFromStore(Map<String, dynamic> store) {
  final raw = store['desktopWidgets'];
  if (raw is! List) return const <String>[];
  final ids = <String>[];
  for (final entry in raw) {
    if (entry is Map && entry['id'] is String) {
      final clean = (entry['id'] as String).trim();
      if (clean.isNotEmpty) ids.add(clean);
    }
  }
  return List<String>.unmodifiable(ids);
}

/// Collects deduplicated per-`surfaceId` targets grouped cleanly into
/// `Bar`, `Dock`, `Island`, `Panel`, and `Card`.
List<StudioMaterialSurfaceTarget> collectStudioMaterialTargets({
  required ShellManifest? manifest,
  required List<ShellSurfaceInstanceConfig> instances,
  List<String> desktopWidgetIds = const <String>[],
  List<String> overriddenSurfaceIds = const <String>[],
}) {
  final byId = <String, StudioMaterialSurfaceTarget>{};

  for (final inst in instances) {
    final category = switch (inst.kind) {
      ShellSurfaceInstanceKind.bar => StudioMaterialCategory.bar,
      ShellSurfaceInstanceKind.dock => StudioMaterialCategory.dock,
      ShellSurfaceInstanceKind.island => StudioMaterialCategory.island,
    };
    byId[inst.surfaceId] = StudioMaterialSurfaceTarget(
      surfaceId: inst.surfaceId,
      label: inst.name.trim().isNotEmpty ? inst.name.trim() : inst.surfaceId,
      category: category,
      instanceConfig: inst,
    );
  }

  if (manifest != null) {
    for (final s in manifest.surfaces) {
      if (byId.containsKey(s.id) || s.role == ShellSurfaceRole.screenCorners) {
        continue;
      }
      final category = switch (s.role) {
        ShellSurfaceRole.bar => StudioMaterialCategory.bar,
        ShellSurfaceRole.dock => StudioMaterialCategory.dock,
        ShellSurfaceRole.island => StudioMaterialCategory.island,
        ShellSurfaceRole.desktopLayer => StudioMaterialCategory.card,
        ShellSurfaceRole.panel ||
        ShellSurfaceRole.drawer ||
        ShellSurfaceRole.osd ||
        ShellSurfaceRole.screenCorners => StudioMaterialCategory.panel,
      };
      final supportsChrome =
          category == StudioMaterialCategory.bar ||
          category == StudioMaterialCategory.dock ||
          category == StudioMaterialCategory.island;
      byId[s.id] = StudioMaterialSurfaceTarget(
        surfaceId: s.id,
        label: s.id,
        category: category,
        instanceConfig: supportsChrome
            ? ShellSurfaceInstanceConfig.fromManifestSurface(s)
            : null,
      );
    }
  }

  final hasIsland = byId.values.any(
    (t) => t.category == StudioMaterialCategory.island,
  );
  if (!hasIsland) {
    byId['island.home'] = const StudioMaterialSurfaceTarget(
      surfaceId: 'island.home',
      label: 'island.home',
      category: StudioMaterialCategory.island,
    );
  }

  for (final id in desktopWidgetIds) {
    final clean = id.trim();
    if (clean.isEmpty) continue;
    final sid = clean.startsWith('user.desktop.')
        ? clean
        : 'user.desktop.$clean';
    byId.putIfAbsent(
      sid,
      () => StudioMaterialSurfaceTarget(
        surfaceId: sid,
        label: clean,
        category: StudioMaterialCategory.card,
      ),
    );
  }

  for (final sid in overriddenSurfaceIds) {
    final clean = sid.trim();
    if (clean.startsWith('user.desktop.') && !byId.containsKey(clean)) {
      byId[clean] = StudioMaterialSurfaceTarget(
        surfaceId: clean,
        label: clean.substring('user.desktop.'.length),
        category: StudioMaterialCategory.card,
      );
    }
  }

  return List<StudioMaterialSurfaceTarget>.unmodifiable(byId.values);
}
