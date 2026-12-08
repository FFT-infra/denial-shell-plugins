import 'package:denial_module_engine/kit_module_schema.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('e1_multi_instance_isolation_test failed: $message');
  }
}

void main() {
  final prevPersist = shellSurfaceInstances.persistToStore;
  final prevSnapshot = shellSurfaceInstances.toJsonList();
  shellSurfaceInstances.persistToStore = false;

  try {
    shellSurfaceInstances.clearAll();

    // 1. Default Dock config leaves dockOrder == null (zero-drift JSON).
    const defaultDock = ShellSurfaceInstanceConfig(
      surfaceId: 'dock',
      kind: ShellSurfaceInstanceKind.dock,
      name: 'Dock',
    );
    final defaultJson = defaultDock.toJson();
    _expect(
      !defaultJson.containsKey('dockOrder') &&
          !defaultJson.containsKey('material') &&
          !defaultJson.containsKey('monitorOverrides') &&
          !defaultJson.containsKey('partOptions') &&
          !defaultJson.containsKey('partGestures'),
      'zero-drift default omits unset E1 fields from JSON',
    );

    // 2. Two Docks stay strictly isolated across pinnedApps, embeddedWidgets,
    // dockOrder, material, and per-output monitorOverrides.
    const dockPrimary = ShellSurfaceInstanceConfig(
      surfaceId: 'dock',
      kind: ShellSurfaceInstanceKind.dock,
      name: 'Primary Dock',
      pinnedApps: <String>['org.mozilla.firefox', 'kitty'],
      material: ShellSurfaceMaterial.liquidGlass,
      monitorOverrides: <String, Map<String, Object?>>{
        'DP-1': <String, Object?>{'iconSize': 48.0, 'hidden': false},
      },
    );
    final dockSecondary = ShellSurfaceInstanceConfig(
      surfaceId: 'dock-2',
      kind: ShellSurfaceInstanceKind.dock,
      name: 'Top Widgets Dock',
      edge: ShellSurfaceEdge.top,
      pinnedApps: const <String>['org.gnome.Nautilus'],
      embeddedWidgets: const <String>['clock', 'media'],
      material: ShellSurfaceMaterial.blur,
      dockOrder: deriveDefaultDockOrder(
        pinnedAppIds: const <String>['org.gnome.Nautilus'],
        embeddedWidgets: const <String>['clock', 'media'],
        showTrash: false,
        showRunningApps: false,
      ),
      monitorOverrides: const <String, Map<String, Object?>>{
        'DP-1': <String, Object?>{'iconSize': 34.0, 'hidden': true},
      },
    );

    shellSurfaceInstances.upsert(dockPrimary);
    shellSurfaceInstances.upsert(dockSecondary);

    final loadedPrimaryDock = shellSurfaceInstances.byId('dock');
    final loadedSecondaryDock = shellSurfaceInstances.byId('dock-2');
    _expect(
      loadedPrimaryDock?.dockOrder == null &&
          loadedPrimaryDock?.pinnedApps?.length == 2 &&
          loadedPrimaryDock?.material == ShellSurfaceMaterial.liquidGlass &&
          loadedPrimaryDock?.monitorOverrides['DP-1']?['iconSize'] == 48.0,
      'primary dock unaffected by secondary dock overrides',
    );
    _expect(
      loadedSecondaryDock?.dockOrder != null &&
          loadedSecondaryDock!.pinnedApps?.single == 'org.gnome.Nautilus' &&
          loadedSecondaryDock.material == ShellSurfaceMaterial.blur &&
          loadedSecondaryDock.monitorOverrides['DP-1']?['hidden'] == true,
      'secondary dock stores isolated pins, mixed order, material, monitorOverrides',
    );

    // 3. Two Bars stay isolated across partOptions, partGestures, and
    // per-output monitorOverrides.
    const barPrimary = ShellSurfaceInstanceConfig(
      surfaceId: 'primary',
      kind: ShellSurfaceInstanceKind.bar,
      name: 'Top Bar',
      partOptions: <String, Map<String, Object?>>{
        'clock': <String, Object?>{'showSeconds': false},
      },
    );
    const barSecondary = ShellSurfaceInstanceConfig(
      surfaceId: 'bar-2',
      kind: ShellSurfaceInstanceKind.bar,
      name: 'Bottom Bar',
      edge: ShellSurfaceEdge.bottom,
      material: ShellSurfaceMaterial.solid,
      partOptions: <String, Map<String, Object?>>{
        'clock': <String, Object?>{'showSeconds': true, 'format': 'HH:mm:ss'},
      },
      partGestures: <String, Map<String, Object?>>{
        'clock': <String, Object?>{'middleClick': 'toggle_caffeine'},
      },
      monitorOverrides: <String, Map<String, Object?>>{
        'eDP-1': <String, Object?>{'barHeight': 26.0, 'backgroundOpacity': 0.9},
      },
    );
    shellSurfaceInstances.upsert(barPrimary);
    shellSurfaceInstances.upsert(barSecondary);

    _expect(
      shellSurfaceInstances.byId('primary')?.partOptions['clock']?['showSeconds'] ==
              false &&
          shellSurfaceInstances.byId('primary')!.partGestures.isEmpty &&
          shellSurfaceInstances.byId('bar-2')?.partOptions['clock']?['showSeconds'] ==
              true &&
          shellSurfaceInstances
                  .byId('bar-2')
                  ?.partGestures['clock']?['middleClick'] ==
              'toggle_caffeine' &&
          shellSurfaceInstances.byId('bar-2')?.monitorOverrides['eDP-1']?['barHeight'] ==
              26.0,
      'bar instances isolate partOptions, partGestures, and monitorOverrides',
    );

    // 4. Two Standalone Islands isolate monitorOverrides & modules by surfaceId.
    const islandA = ShellSurfaceInstanceConfig(
      surfaceId: 'island-1',
      kind: ShellSurfaceInstanceKind.island,
      name: 'Media Island',
      islandMode: 'topFloating',
      cardModules: <String>['media'],
      monitorOverrides: <String, Map<String, Object?>>{
        'DP-1': <String, Object?>{'hidden': true},
      },
    );
    const islandB = ShellSurfaceInstanceConfig(
      surfaceId: 'island-2',
      kind: ShellSurfaceInstanceKind.island,
      name: 'HUD Island',
      islandMode: 'cornerHud',
      cardModules: <String>['timer', 'home'],
      monitorOverrides: <String, Map<String, Object?>>{
        'DP-1': <String, Object?>{'height': 42.0, 'hidden': false},
      },
    );
    shellSurfaceInstances.upsert(islandA);
    shellSurfaceInstances.upsert(islandB);

    final rtA = shellSurfaceInstances.byId('island-1');
    final rtB = shellSurfaceInstances.byId('island-2');
    _expect(
      rtA?.monitorOverrides['DP-1']?['hidden'] == true &&
          rtB?.monitorOverrides['DP-1']?['hidden'] == false &&
          rtB?.monitorOverrides['DP-1']?['height'] == 42.0 &&
          rtA?.cardModules?.single == 'media' &&
          rtB?.cardModules?.length == 2,
      'standalone islands isolate monitorOverrides and cardModules per surfaceId',
    );
  } finally {
    shellSurfaceInstances.loadFromJson(prevSnapshot);
    shellSurfaceInstances.persistToStore = prevPersist;
  }
}
