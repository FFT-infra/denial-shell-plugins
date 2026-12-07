import 'dart:io';

import 'package:denial_design/kit_panel_place.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_module_engine/kit_module_schema.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('wave1_surface_instances_test failed: $message');
  }
}

void main() {
  // 1. BarCapsuleGroupSpec JSON round-trip and normalization.
  const group = BarCapsuleGroupSpec(
    id: 'sys_pill',
    members: <String>['audio', 'network', 'battery'],
    enabled: true,
    accordion: true,
    accordionDirection: 'start',
    accordionDelayMs: 240,
    accordionDurationMs: 300,
    radius: 16,
    opacity: 0.78,
    padding: 8,
  );
  final groupRoundtrip = BarCapsuleGroupSpec.fromJson(group.toJson());
  _expect(groupRoundtrip == group, 'BarCapsuleGroupSpec JSON roundtrip');
  _expect(
    groupRoundtrip.hashCode == group.hashCode,
    'BarCapsuleGroupSpec hashCode stable',
  );
  final groupClamped = const BarCapsuleGroupSpec(
    id: 'clamped',
    members: <String>[' clock ', ''],
    accordionDirection: 'invalid',
    accordionDelayMs: 99999,
    accordionDurationMs: -10,
    radius: 120,
    opacity: 2.5,
    padding: -5,
  ).normalized();
  _expect(
    groupClamped.members.length == 1 &&
        groupClamped.members.first == 'clock' &&
        groupClamped.accordionDirection == 'end' &&
        groupClamped.accordionDelayMs == 5000 &&
        groupClamped.accordionDurationMs == 0 &&
        groupClamped.radius == 80.0 &&
        groupClamped.opacity == 1.0 &&
        groupClamped.padding == 0.0,
    'BarCapsuleGroupSpec clamps bounds and cleans members',
  );

  // 2. Store CRUD + JSON persistence on temp directory (Bar / Dock / Island).
  final tmpDir = Directory.systemTemp.createTempSync('wave1_instances_');
  try {
    final tempStore = KitStore(File('${tmpDir.path}/denial_shell_kit.json'));
    final store = ShellSurfaceInstancesStore(store: tempStore);
    var notifyCount = 0;
    store.addListener(() => notifyCount++);

    final bar = store.createBar(
      name: 'Bottom Bar',
      edge: ShellSurfaceEdge.bottom,
      thickness: 34,
      reserveWorkArea: true,
      outputs: const ShellOutputSelector(
        scope: ShellOutputScope.include,
        names: <String>['DP-1'],
      ),
      leftItems: const <String>['workspaces'],
      centerItems: const <String>['clock'],
      rightItems: const <String>['tray', 'power'],
    );
    final dock = store.createDock(
      name: 'Side Dock',
      edge: ShellSurfaceEdge.left,
      thickness: 60,
      iconSize: 44,
      reserveWorkArea: true,
      autoHide: ShellAutoHideMode.never,
      outputs: const ShellOutputSelector(
        scope: ShellOutputScope.include,
        names: <String>['eDP-1'],
      ),
      pinnedApps: const <String>['kitty.desktop', 'firefox.desktop'],
      embeddedWidgets: const <String>['clock', 'battery', 'network'],
    );
    final island = store.createIsland(
      name: 'Corner HUD Island',
      islandMode: 'cornerHud',
      height: 36,
      outputs: const ShellOutputSelector(scope: ShellOutputScope.all),
      cardModules: const <String>['media', 'weather', 'timer'],
    );
    _expect(store.instances.length == 3, 'created 3 distinct instances');
    _expect(notifyCount == 3, 'create mutations trigger listener');
    _expect(
      store.ofKind(ShellSurfaceInstanceKind.bar).length == 1 &&
          store.ofKind(ShellSurfaceInstanceKind.dock).length == 1 &&
          store.ofKind(ShellSurfaceInstanceKind.island).length == 1,
      'ofKind filters instances accurately',
    );

    // Update bar with capsuleGroups and custom 4-corner radii + opacity.
    final updatedBar = bar.copyWith(
      backgroundOpacity: () => 0.82,
      radiusTopLeft: () => 12,
      radiusTopRight: () => 12,
      radiusBottomLeft: () => 0,
      radiusBottomRight: () => 0,
      capsuleGroups: <BarCapsuleGroupSpec>[group],
      partPill: () => true,
      textScale: () => 1.1,
    );
    store.upsert(updatedBar);

    // Reload from disk into a fresh store instance.
    final reloadedStore = ShellSurfaceInstancesStore(
      store: KitStore(File('${tmpDir.path}/denial_shell_kit.json')),
    );
    _expect(reloadedStore.instances.length == 3, 'reloaded 3 instances');
    _expect(
      reloadedStore.byId(bar.surfaceId) == updatedBar,
      'bar round-tripped through KitStore JSON',
    );
    _expect(
      reloadedStore.byId(dock.surfaceId) == dock &&
          (reloadedStore.byId(dock.surfaceId)?.embeddedWidgets?.length ?? 0) ==
              3,
      'dock embeddedWidgets round-tripped',
    );
    _expect(
      reloadedStore.byId(island.surfaceId) == island &&
          reloadedStore.byId(island.surfaceId)?.islandMode == 'cornerHud',
      'island mode round-tripped',
    );

    // Spec synthesis checks.
    final dockSpec = dock.toShellSurfaceSpec();
    _expect(
      dockSpec.role == ShellSurfaceRole.dock &&
          dockSpec.root.atomId == 'dock.surface' &&
          dockSpec.placement.edge == ShellSurfaceEdge.left &&
          dockSpec.config['embeddedWidgets'] is List,
      'dock toShellSurfaceSpec maps edge & atomId',
    );
    final islandSpec = island.toShellSurfaceSpec();
    _expect(
      islandSpec.role == ShellSurfaceRole.island &&
          islandSpec.root.atomId == 'island.host' &&
          islandSpec.placement.mode == ShellPlacementMode.relative &&
          islandSpec.config['placement'] == 'cornerHud',
      'island toShellSurfaceSpec maps cornerHud relative placement',
    );

    // Delete works.
    _expect(store.remove(island.surfaceId), 'remove returns true');
    _expect(!store.remove('nonexistent'), 'remove missing returns false');
    _expect(store.instances.length == 2, 'instance count after remove');
  } finally {
    tmpDir.deleteSync(recursive: true);
  }

  // 3. ShellManifestRegistry.resolveActive merges user-created surfaces and
  //    overrides preset surfaces while keeping `preset mac` intact.
  registerCoreShellManifests();
  final prevPersist = shellSurfaceInstances.persistToStore;
  final prevSnapshot = shellSurfaceInstances.toJsonList();
  try {
    shellSurfaceInstances.persistToStore = false;
    shellSurfaceInstances.clearAll();

    final cleanMac = shellManifestRegistry.resolveActive('mac')!;
    final cleanBar = cleanMac.surfaceForSlot('primaryBar')!;
    final cleanDock = cleanMac.surfaceForSlot('primaryDock')!;
    _expect(cleanBar.id == 'mac.topbar', 'mac baseline has mac.topbar');
    _expect(cleanDock.id == 'mac.dock', 'mac baseline has mac.dock');

    var registryNotifications = 0;
    void onReg() => registryNotifications++;
    shellManifestRegistry.addListener(onReg);

    // Override primary bar thickness & edge, and add a secondary bar + dock +
    // standalone island.
    final seededBar = ShellSurfaceInstanceConfig.fromManifestSurface(
      cleanBar,
    ).copyWith(thickness: 40, backgroundOpacity: () => 0.7);
    shellSurfaceInstances.upsert(seededBar);
    _expect(
      registryNotifications >= 1,
      'shellSurfaceInstances mutation forwards to ShellManifestRegistry',
    );

    final secBar = shellSurfaceInstances.createBar(
      name: 'DP-1 Secondary Bar',
      edge: ShellSurfaceEdge.bottom,
      thickness: 30,
      reserveWorkArea: true,
      outputs: const ShellOutputSelector(
        scope: ShellOutputScope.include,
        names: <String>['DP-1'],
      ),
    );
    final extraDock = shellSurfaceInstances.createDock(
      name: 'DP-1 Vertical Dock',
      edge: ShellSurfaceEdge.right,
      thickness: 58,
      reserveWorkArea: true,
      autoHide: ShellAutoHideMode.never,
      outputs: const ShellOutputSelector(
        scope: ShellOutputScope.include,
        names: <String>['DP-1'],
      ),
    );
    final extraIsland = shellSurfaceInstances.createIsland(
      name: 'Floating Island',
      islandMode: 'topFloating',
      height: 36,
    );

    final merged = shellManifestRegistry.resolveActive('mac')!;
    final mergedBar = merged.surfaceForSlot('primaryBar')!;
    _expect(
      mergedBar.id == 'mac.topbar' &&
          mergedBar.slot == 'primaryBar' &&
          mergedBar.root.atomId == 'bar.strip' &&
          mergedBar.placement.thickness == 40.0 &&
          mergedBar.config['backgroundOpacity'] == 0.7,
      'preset surface override keeps id/slot/root while updating thickness/config',
    );
    _expect(
      merged.surfaceById(secBar.surfaceId)?.role == ShellSurfaceRole.bar &&
          merged.surfaceById(extraDock.surfaceId)?.role ==
              ShellSurfaceRole.dock &&
          merged.surfaceById(extraIsland.surfaceId)?.role ==
              ShellSurfaceRole.island,
      'resolveActive appends user-created Bar/Dock/Island surfaces',
    );
    // Keep non-target preset surfaces intact.
    _expect(
      merged.surfaceForSlot('primaryPanel') != null &&
          merged.surfaceForSlot('notificationPanel') != null,
      'mac panels remain intact',
    );

    // 4. Multi-monitor resolveManifestReservations with merged manifest produces
    //    distinct per-output ShellEdgeReservationPlans and outputNames.
    const dualOutputs = <ShellOutputDescriptor>[
      ShellOutputDescriptor(
        name: 'eDP-1',
        isPrimary: true,
        isActive: true,
        logicalWidth: 1920,
        logicalHeight: 1080,
      ),
      ShellOutputDescriptor(
        name: 'DP-1',
        isPrimary: false,
        isActive: false,
        logicalWidth: 2560,
        logicalHeight: 1440,
      ),
    ];
    final res = resolveManifestReservations(
      manifest: merged,
      outputs: dualOutputs,
    );
    _expect(
      res.perOutputByEdge['eDP-1']?[ShellSurfaceEdge.top] == 40.0 &&
          res.perOutputByEdge['eDP-1']?[ShellSurfaceEdge.bottom] == null &&
          res.perOutputByEdge['eDP-1']?[ShellSurfaceEdge.right] == null,
      'eDP-1 reserves only overridden 40px top bar',
    );
    _expect(
      res.perOutputByEdge['DP-1']?[ShellSurfaceEdge.top] == 40.0 &&
          res.perOutputByEdge['DP-1']?[ShellSurfaceEdge.bottom] == 30.0 &&
          res.perOutputByEdge['DP-1']?[ShellSurfaceEdge.right] == 58.0,
      'DP-1 reserves top bar (40) + secondary bottom bar (30) + right dock (58)',
    );
    final bottomPlan = res.extra.firstWhere(
      (p) => p.edge == ShellSurfaceEdge.bottom,
    );
    final rightPlan = res.extra.firstWhere(
      (p) => p.edge == ShellSurfaceEdge.right,
    );
    _expect(
      res.primary?.edge == ShellSurfaceEdge.top &&
          res.primary!.outputNames.isEmpty &&
          bottomPlan.outputNames.length == 1 &&
          bottomPlan.outputNames.first == 'DP-1' &&
          rightPlan.outputNames.length == 1 &&
          rightPlan.outputNames.first == 'DP-1',
      'plans isolate outputNames per display accurately',
    );
    final dp1WorkArea = res.workAreaFor(dualOutputs[1]);
    _expect(
      dp1WorkArea.top == 40.0 &&
          dp1WorkArea.width == 2560.0 - 58.0 &&
          dp1WorkArea.height == 1440.0 - 40.0 - 30.0,
      'workAreaFor computes per-output bounds accurately',
    );

    // 5. ShellDockSurfaceRuntime per-output hostState tracking.
    final rt = ShellSurfaceRuntimeStore().dockRuntime('dock.multi');
    const stMain = KitHostState(edge: KitEdge.bottom, thickness: 68, pinned: true);
    const stAlt = KitHostState(edge: KitEdge.left, thickness: 56, pinned: false);
    rt.reportHostState(stMain, outputName: 'eDP-1', updateDefault: true);
    rt.reportHostState(stAlt, outputName: 'DP-1', updateDefault: false);
    _expect(
      rt.hostStateForOutput('eDP-1') == stMain &&
          rt.hostStateForOutput('DP-1') == stAlt &&
          rt.hostStateForOutput('HDMI-1') == stMain,
      'dockRuntime resolves per-output hostState with default fallback',
    );
    shellManifestRegistry.removeListener(onReg);
  } finally {
    shellSurfaceInstances.loadFromJson(prevSnapshot);
    shellSurfaceInstances.persistToStore = prevPersist;
  }
}
