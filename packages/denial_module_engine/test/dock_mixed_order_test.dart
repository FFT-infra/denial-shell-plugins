import 'package:denial_module_engine/kit_module_schema.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('dock_mixed_order_test failed: $message');
  }
}

void main() {
  // 1. DockOrderItem JSON round-trip & options preservation.
  const widgetItem = DockOrderItem(
    id: 'widget:clock_1',
    kind: DockOrderItemKind.widget,
    refId: 'clock',
    options: <String, Object?>{'showSeconds': true, 'format24h': true},
  );
  final rtWidget = DockOrderItem.fromJson(widgetItem.toJson());
  _expect(rtWidget == widgetItem, 'DockOrderItem JSON roundtrip');
  _expect(
    rtWidget.hashCode == widgetItem.hashCode,
    'DockOrderItem hashCode stable',
  );

  // 2. Sanitization: singleton deduplication, canonical app deduplication,
  // multiple dividers/spacers/widgets with collision-free IDs.
  final rawList = <DockOrderItem>[
    const DockOrderItem(id: 'launcher', kind: DockOrderItemKind.launcher),
    const DockOrderItem(id: 'launcher_dup', kind: DockOrderItemKind.launcher),
    const DockOrderItem(
      id: 'app:firefox',
      kind: DockOrderItemKind.app,
      refId: 'firefox.desktop',
    ),
    const DockOrderItem(
      id: 'app:firefox_2',
      kind: DockOrderItemKind.app,
      refId: 'firefox',
    ),
    const DockOrderItem(id: 'div', kind: DockOrderItemKind.divider),
    const DockOrderItem(id: 'div', kind: DockOrderItemKind.divider),
    const DockOrderItem(
      id: 'widget:clock',
      kind: DockOrderItemKind.widget,
      refId: 'clock',
    ),
    const DockOrderItem(
      id: 'widget:empty',
      kind: DockOrderItemKind.widget,
      refId: '',
    ),
    const DockOrderItem(id: 'trash', kind: DockOrderItemKind.trash),
    const DockOrderItem(id: 'trash_2', kind: DockOrderItemKind.trash),
  ];
  final sanitized = sanitizeDockOrder(rawList);
  _expect(sanitized.length == 6, 'sanitizeDockOrder keeps 6 valid items');
  _expect(
    sanitized.where((i) => i.kind == DockOrderItemKind.launcher).length == 1,
    'singleton launcher deduplicated',
  );
  _expect(
    sanitized.where((i) => i.kind == DockOrderItemKind.app).length == 1,
    'canonical firefox.desktop vs firefox deduplicated',
  );
  _expect(
    sanitized.where((i) => i.kind == DockOrderItemKind.divider).length == 2 &&
        sanitized[2].id == 'div' &&
        sanitized[3].id == 'div_2',
    'duplicate divider ids made unique without dropping',
  );

  // 3. deriveDefaultDockOrder ordering.
  final derived = deriveDefaultDockOrder(
    pinnedAppIds: const <String>['kitty', 'chromium'],
    embeddedWidgets: const <String>['media', 'clock'],
    appGroupIds: const <String>['dev'],
    showTrash: true,
    showRunningApps: true,
    showMinimized: false,
  );
  _expect(
    derived.first.kind == DockOrderItemKind.launcher &&
        derived.last.kind == DockOrderItemKind.trash &&
        derived.any(
          (i) => i.kind == DockOrderItemKind.app && i.refId == 'kitty',
        ) &&
        derived.any(
          (i) => i.kind == DockOrderItemKind.widget && i.refId == 'media',
        ) &&
        derived.any(
          (i) => i.kind == DockOrderItemKind.appGroup && i.refId == 'dev',
        ),
    'deriveDefaultDockOrder preserves launcher/apps/groups/widgets/trash',
  );

  // 4. reorder / insert / remove helpers.
  final reordered = reorderDockOrder(derived, 0, derived.length - 1);
  _expect(
    reordered.last.kind == DockOrderItemKind.launcher,
    'reorderDockOrder moves item to target index',
  );
  final inserted = insertDockOrderItem(
    reordered,
    const DockOrderItem(
      id: 'spacer_test',
      kind: DockOrderItemKind.spacer,
    ),
    2,
  );
  _expect(
    inserted.length == reordered.length + 1 &&
        inserted[2].kind == DockOrderItemKind.spacer,
    'insertDockOrderItem inserts at clamped index',
  );
  final removed = removeDockOrderByRef(
    inserted,
    DockOrderItemKind.widget,
    'media',
  );
  _expect(
    !removed.any(
      (i) => i.kind == DockOrderItemKind.widget && i.refId == 'media',
    ),
    'removeDockOrderByRef removes target widget',
  );

  // 5. ShellSurfaceInstanceConfig round-trip with dockOrder, material,
  // partOptions, partGestures, and monitorOverrides.
  final cfg = ShellSurfaceInstanceConfig(
    surfaceId: 'dock-custom',
    kind: ShellSurfaceInstanceKind.dock,
    name: 'Mixed Dock',
    material: ShellSurfaceMaterial.liquidGlass,
    dockOrder: inserted,
    partOptions: const <String, Map<String, Object?>>{
      'clock': <String, Object?>{'showSeconds': true},
    },
    partGestures: const <String, Map<String, Object?>>{
      'clock': <String, Object?>{'scrollUp': 'next_track'},
    },
    monitorOverrides: const <String, Map<String, Object?>>{
      'DP-1': <String, Object?>{'iconSize': 56.0, 'hidden': false},
    },
  );
  final cfgJson = cfg.toJson();
  final cfgRoundtrip = ShellSurfaceInstanceConfig.fromJson(cfgJson);
  _expect(cfgRoundtrip == cfg, 'ShellSurfaceInstanceConfig E1 fields roundtrip');
  _expect(
    cfgRoundtrip?.hashCode == cfg.hashCode,
    'ShellSurfaceInstanceConfig hashCode stable with E1 fields',
  );
}
