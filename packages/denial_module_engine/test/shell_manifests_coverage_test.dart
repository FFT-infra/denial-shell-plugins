import 'package:denial_design/kit_panel_style.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/preset_popover_packs.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw StateError('Assertion failed: $msg');
}

void _walkNodes(KitModNode node, void Function(KitModNode n) visit) {
  visit(node);
  for (final c in node.children) {
    _walkNodes(c, visit);
  }
}

void main() {
  registerCoreShellManifests();

  const allManifestIds = <String>[
    'mac',
    'denial',
    'windows',
    'gnome',
    'plasma',
    'cosmic',
    'cutefish',
    'dms',
    'noctalia',
    'caelestia',
    'hyprpanel',
    'omarchy',
    'axshell',
    'clavis',
    'material',
  ];

  const requiredSubpages = <String>[
    'wifi',
    'bluetooth',
    'sound',
    'display',
    'battery',
    'powermode',
    'media',
    'caffeine',
    'timer',
    'clipboard',
    'input',
    'shortcuts',
    'vitals',
  ];

  for (final id in allManifestIds) {
    final manifest = shellManifestRegistry.resolve(id);
    _expect(manifest != null, 'Missing built-in manifest for "$id"');
    final cc = manifest!.surfaceBySlot('primaryPanel');
    final nc = manifest.surfaceBySlot('notificationPanel');
    _expect(cc != null, 'Manifest "$id" missing primaryPanel');
    _expect(nc != null, 'Manifest "$id" missing notificationPanel');
    _expect(
      cc!.root.children.isNotEmpty || (cc.root.atomId?.isNotEmpty ?? false),
      'Manifest "$id" primaryPanel has empty root',
    );
    _expect(
      nc!.root.children.isNotEmpty || (nc.root.atomId?.isNotEmpty ?? false),
      'Manifest "$id" notificationPanel has empty root',
    );
    for (final sub in requiredSubpages) {
      _expect(
        cc.subpages.containsKey(sub),
        'Manifest "$id" primaryPanel missing subpage "$sub"',
      );
    }
  }

  // Preset alias mapping.
  for (final alias in const <String>[
    'macos',
    'segments',
    'compact',
    'unified',
    'tablet',
    'blank',
  ]) {
    _expect(
      shellManifestRegistry.resolve(alias)?.id == 'mac',
      'Alias "$alias" must resolve to "mac"',
    );
  }
  _expect(
    shellManifestRegistry.resolve('windows')?.id == 'taskbar',
    'Alias "windows" must resolve to "taskbar"',
  );
  _expect(
    shellManifestRegistry.resolve('noctalia')?.id == 'capsule',
    'Alias "noctalia" must resolve to "capsule"',
  );
  _expect(
    shellManifestRegistry.resolve('dms')?.id == 'material',
    'Alias "dms" must resolve to "material"',
  );

  // macOS Tahoe single-core Control Centre + Notification Centre contract.
  final mac = shellManifestRegistry.resolve('mac')!;
  final macCc = mac.surfaceById('mac.control_center')!;
  _expect(
    macCc.material == ShellSurfaceMaterial.frameless,
    'mac.control_center must be frameless floating glass',
  );
  _expect(
    macCc.config['subpageTransition'] == 'tileMorph',
    'mac.control_center must use tileMorph subpage transition',
  );
  _expect(
    macCc.config['subpageMaterial'] == 'convexGlass',
    'mac.control_center subpages must use convexGlass shell',
  );
  _expect(
    macCc.config['highContrastDarkGlass'] == true &&
        macCc.config['edgeScrim'] != true &&
        macCc.config['featheredBlur'] != true,
    'mac.control_center must enable highContrastDarkGlass without heavy full-panel backdrop blur or dark edgeScrim curtain',
  );
  _expect(
    macCc.config['popSubpageOnOutsideTap'] == false &&
        (macCc.config['outsideEdgeBuffer'] as num? ?? 0) >= 60 &&
        (macCc.config['subpageOutsideEdgeBuffer'] as num? ?? 0) >= 60 &&
        macCc.insets.top >= 8 &&
        macCc.insets.right >= 12 &&
        macCc.config['hideSubpageBackButton'] == true,
    'mac.control_center must dismiss on far outside tap, keep top/right outer buffer insets (>=8/12) and macOS-aligned 64px outer edge buffer on root and subpages, and hide subpage back button',
  );
  _expect(
    macCc.root.children.any(
      (n) =>
          n.kind == KitModNodeKind.tileGrid &&
          n.atomOptions['binding'] == 'controls',
    ),
    'mac.control_center must bind tileGrid to controls',
  );

  final macNc = mac.surfaceById('mac.notification_center')!;
  _expect(
    macNc.role == ShellSurfaceRole.drawer,
    'mac.notification_center must be drawer role',
  );
  _expect(
    macNc.chrome.motion == 'edgeSlide',
    'mac.notification_center must use edgeSlide motion',
  );
  _expect(
    macNc.config['edgeScrim'] == true &&
        macNc.config['deferHeavyChildren'] == true,
    'mac.notification_center must enable edgeScrim and deferHeavyChildren',
  );

  // JSON round-trip fidelity for macShellManifest.
  final decoded = ShellManifest.fromJson(mac.toJson());
  _expect(decoded != null, 'JSON round-trip returned null');
  _expect(decoded!.id == 'mac', 'JSON round-trip id mismatch');
  _expect(
    decoded.surfaceById('mac.control_center')?.subpages.length ==
        macCc.subpages.length,
    'JSON round-trip subpage count mismatch',
  );
  _expect(
    decoded.surfaceById('mac.notification_center')?.chrome.motion ==
        'edgeSlide',
    'JSON round-trip edgeSlide mismatch',
  );

  // User surface override clone + lookup round-trip.
  final overrideId = ShellManifestRegistry.userModuleIdForSlot(
    'mac',
    'primaryPanel',
  );
  kitModules.remove(overrideId);
  _expect(
    !shellManifestRegistry.hasUserSurfaceOverride('mac', 'primaryPanel'),
    'Override should initially be absent',
  );
  final cloned = shellManifestRegistry.cloneSurfaceToUser(
    'mac',
    'primaryPanel',
  );
  _expect(cloned != null && cloned.id == overrideId, 'Clone id mismatch');
  _expect(
    shellManifestRegistry.hasUserSurfaceOverride('mac', 'primaryPanel'),
    'Override must be detected after clone',
  );
  final resolved = shellManifestRegistry.resolveSurfaceForSlot(
    'mac',
    'primaryPanel',
  );
  _expect(resolved != null, 'resolveSurfaceForSlot failed with user override');
  kitModules.remove(overrideId);

  // Subpage anchor runtime round-trip.
  shellSurfaceRuntime.setSubpageAnchor(
    'DP-1',
    'mac.control_center',
    left: 100,
    top: 40,
    width: 148,
    height: 64,
    radius: 32,
  );
  final anchor = shellSurfaceRuntime.subpageAnchor('DP-1', 'mac.control_center');
  _expect(
    anchor != null &&
        anchor.left == 100 &&
        anchor.width == 148 &&
        anchor.radius == 32,
    'subpageAnchor round-trip failed',
  );
  shellSurfaceRuntime.clearOutput('DP-1');
  _expect(
    shellSurfaceRuntime.subpageAnchor('DP-1', 'mac.control_center') == null,
    'clearOutput must remove subpageAnchor',
  );

  // Verify retired invalid toggle IDs (`dnd.toggle` / `power.mode`) are gone
  // from all 15 manifests, and Windows 11 Quick Settings renders compact tiles.
  for (final mid in shellManifestRegistry.registeredIds) {
    final manifest = shellManifestRegistry.resolve(mid)!;
    for (final surface in manifest.surfaces) {
      _walkNodes(surface.root, (n) {
        _expect(
          n.atomId != 'dnd.toggle' && n.atomId != 'power.mode',
          'Manifest "${manifest.id}" (${surface.id}) must not use invalid atomId "${n.atomId}"',
        );
      });
    }
  }
  final winManifest = shellManifestRegistry.resolve('windows')!;
  final winStart = winManifest.surfaceById('windows.start_menu');
  final winWidgets = winManifest.surfaceById('windows.widgets_board');
  final winCc = winManifest.surfaceById('windows.quick_settings')!;
  final winNc = winManifest.surfaceById('windows.notifications')!;
  _expect(
    winStart != null &&
        winStart.slot == 'launcherPanel' &&
        winStart.root.atomId == 'start.menu',
    'windows.start_menu must register launcherPanel with start.menu atom',
  );
  _expect(
    winWidgets != null && winWidgets.slot == 'widgetsPanel',
    'windows.widgets_board must register widgetsPanel slot',
  );
  final winNodes = <KitModNode>[];
  _walkNodes(winCc.root, winNodes.add);
  _expect(
    winNodes.any(
          (n) =>
              n.kind == KitModNodeKind.tileGrid &&
              n.atomOptions['binding'] == 'controls' &&
              n.atomOptions['tileSkin'] == 'fluent' &&
              n.columns == 3,
        ) &&
        winNodes.any((n) => n.atomId == 'qs.fluent_sliders') &&
        winNodes.any((n) => n.atomId == 'qs.battery_footer'),
    'windows.quick_settings must use 3-column fluent tileGrid, qs.fluent_sliders, and qs.battery_footer',
  );
  final winNcAtoms = <KitModNode>[];
  _walkNodes(winNc.root, (n) {
    if (n.kind == KitModNodeKind.atom) winNcAtoms.add(n);
  });
  _expect(
    winNc.material == ShellSurfaceMaterial.frameless &&
        winNc.config['preserveFrameless'] == true &&
        winNcAtoms.any((n) => n.atomId == 'notifications.feed') &&
        winNcAtoms.any((n) => n.atomId == 'calendar.focus_card'),
    'windows.notifications must be a frameless 2-card split with notifications.feed and calendar.focus_card',
  );

  // Verify PresetPopoverPacks across all 13 kinds x all 15 archetypes (195 cases).
  for (final kind in KitPopoverKind.values) {
    for (final arch in KitShellArchetype.values) {
      final pack = PresetPopoverPacks.resolve(kind, arch);
      final ids = <String>[];
      _walkNodes(pack.spec.root, (n) {
        if (n.kind == KitModNodeKind.atom && n.atomId.isNotEmpty) {
          ids.add(n.atomId);
        }
      });
      _expect(
        ids.isNotEmpty,
        'PresetPopoverPacks(${kind.name}, ${arch.name}) produced zero atoms',
      );
      if (kind == KitPopoverKind.media) {
        final expectHeader = arch != KitShellArchetype.macos;
        _expect(
          ids.contains('media.header') == expectHeader,
          'PresetPopoverPacks(media, ${arch.name}) header mismatch ($expectHeader)',
        );
      }
    }
  }

  // Verify stepped-back / outside-tap subpage stack + editing + multi-output isolation.
  shellSurfaceRuntime.clearOutput('DP-1');
  shellSurfaceRuntime.clearOutput('HDMI-1');
  shellSurfaceRuntime.pushSubpage('mac.control_center', 'wifi', outputName: 'DP-1');
  shellSurfaceRuntime.pushSubpage('mac.control_center', 'sound', outputName: 'DP-1');
  shellSurfaceRuntime.setEditing('DP-1', 'mac.control_center', true);
  _expect(
    shellSurfaceRuntime.activeSubpage('mac.control_center', outputName: 'DP-1') ==
        'sound',
    'Expected top subpage "sound" on DP-1',
  );
  _expect(
    shellSurfaceRuntime.activeSubpage('mac.control_center', outputName: 'HDMI-1') ==
        null,
    'Subpage stack must stay isolated per output',
  );
  _expect(
    shellSurfaceRuntime.popSubpage('mac.control_center', outputName: 'DP-1'),
    'First popSubpage must pop "sound"',
  );
  _expect(
    shellSurfaceRuntime.activeSubpage('mac.control_center', outputName: 'DP-1') ==
        'wifi',
    'Expected "wifi" after first pop',
  );
  _expect(
    shellSurfaceRuntime.popSubpage('mac.control_center', outputName: 'DP-1'),
    'Second popSubpage must pop "wifi" back to root',
  );
  _expect(
    shellSurfaceRuntime.activeSubpage('mac.control_center', outputName: 'DP-1') ==
        null,
    'Expected root after second pop',
  );
  _expect(
    !shellSurfaceRuntime.popSubpage('mac.control_center', outputName: 'DP-1'),
    'Third popSubpage at root must return false',
  );
  _expect(
    shellSurfaceRuntime.isEditing('DP-1', 'mac.control_center'),
    'Editing mode remains active until stepped exit',
  );
  shellSurfaceRuntime.setEditing('DP-1', 'mac.control_center', false);
  _expect(
    !shellSurfaceRuntime.isEditing('DP-1', 'mac.control_center'),
    'Editing mode must exit cleanly',
  );
  shellSurfaceRuntime.clearOutput('DP-1');

  // Stage 3C: Verify all 15 built-in manifests declare multi-instance Chrome
  // surfaces (primaryBar, primaryDock, primaryOsd + island on mac/denial/axshell).
  for (final id in allManifestIds) {
    final manifest = shellManifestRegistry.resolve(id)!;
    final bar = manifest.surfaces
        .where((s) => s.slot == 'primaryBar')
        .firstOrNull;
    final dock = manifest.surfaceBySlot('primaryDock');
    final osd = manifest.surfaceBySlot('primaryOsd');
    final singleBottomTaskbar =
        manifest.id == 'taskbar' || manifest.id == 'plasma';
    _expect(
      bar != null &&
          bar.role == ShellSurfaceRole.bar &&
          (singleBottomTaskbar ? !bar.enabled : bar.enabled),
      'Manifest "$id" primaryBar enabled state matches bottom-taskbar contract',
    );
    _expect(
      dock != null && dock.role == ShellSurfaceRole.dock,
      'Manifest "$id" missing primaryDock (role: dock)',
    );
    _expect(
      osd != null && osd.role == ShellSurfaceRole.osd,
      'Manifest "$id" missing primaryOsd (role: osd)',
    );
    final expectsIsland = id == 'mac' || id == 'denial';
    final hasIsland = manifest.surfaces.any(
      (s) => s.role == ShellSurfaceRole.island,
    );
    _expect(
      !expectsIsland || hasIsland,
      'Manifest "$id" missing Dynamic Island surface',
    );
  }

  // Stage 3C: Verify multi-instance reservation stacking (2 stacked bars on
  // top + 2 docks + desktop-layer widgets) and per-surfaceId state isolation.
  final multiManifest = ShellManifest(
    id: 'test_multi',
    surfaces: const <ShellSurfaceSpec>[
      ShellSurfaceSpec(
        id: 'bar_top_1',
        slot: 'primaryBar',
        role: ShellSurfaceRole.bar,
        placement: ShellSurfacePlacementSpec.edge(
          edge: ShellSurfaceEdge.top,
          order: 0,
          thickness: 32,
        ),
        lifecycle: ShellSurfaceLifecycleSpec(reserveWorkArea: true),
        root: KitModNode(
          id: 'r_b1',
          kind: KitModNodeKind.atom,
          atomId: 'bar.strip',
        ),
      ),
      ShellSurfaceSpec(
        id: 'bar_top_2',
        role: ShellSurfaceRole.bar,
        placement: ShellSurfacePlacementSpec.edge(
          edge: ShellSurfaceEdge.top,
          order: 1,
          thickness: 24,
        ),
        lifecycle: ShellSurfaceLifecycleSpec(reserveWorkArea: true),
        root: KitModNode(
          id: 'r_b2',
          kind: KitModNodeKind.atom,
          atomId: 'bar.zone_layout',
        ),
      ),
      ShellSurfaceSpec(
        id: 'dock_bottom',
        slot: 'primaryDock',
        role: ShellSurfaceRole.dock,
        placement: ShellSurfacePlacementSpec.edge(
          edge: ShellSurfaceEdge.bottom,
          order: 0,
          thickness: 64,
        ),
        lifecycle: ShellSurfaceLifecycleSpec(reserveWorkArea: true),
        root: KitModNode(
          id: 'r_d1',
          kind: KitModNodeKind.atom,
          atomId: 'dock.surface',
        ),
      ),
      ShellSurfaceSpec(
        id: 'dock_right',
        role: ShellSurfaceRole.dock,
        placement: ShellSurfacePlacementSpec.edge(
          edge: ShellSurfaceEdge.right,
          order: 0,
          thickness: 52,
        ),
        lifecycle: ShellSurfaceLifecycleSpec(reserveWorkArea: true),
        root: KitModNode(
          id: 'r_d2',
          kind: KitModNodeKind.atom,
          atomId: 'dock.surface',
        ),
      ),
      ShellSurfaceSpec(
        id: 'desktop_clock',
        role: ShellSurfaceRole.desktopLayer,
        layer: ShellSurfaceLayerSpec.desktop,
        placement: ShellSurfacePlacementSpec.relative(
          xNorm: 0.5,
          yNorm: 0.16,
          width: 300,
          height: 120,
        ),
        lifecycle: ShellSurfaceLifecycleSpec(
          reserveWorkArea: false,
          clickThrough: true,
        ),
        root: KitModNode(
          id: 'r_dc',
          kind: KitModNodeKind.atom,
          atomId: 'bar.clock',
        ),
      ),
    ],
  );
  final multiRes = resolveManifestReservations(
    manifest: multiManifest,
    outputs: const <ShellOutputDescriptor>[
      ShellOutputDescriptor(name: 'DP-1', isPrimary: true, isActive: true),
    ],
  );
  _expect(
    multiRes.primary != null &&
        multiRes.primary!.edge == ShellSurfaceEdge.top &&
        (multiRes.primary!.thickness - 56.0).abs() < 1e-4,
    'Expected stacked top bars 32+24=56, got ${multiRes.primary?.thickness}',
  );
  _expect(
    (multiRes.edgeOffsetFor('DP-1', 'bar_top_1') - 0.0).abs() < 1e-4 &&
        (multiRes.edgeOffsetFor('DP-1', 'bar_top_2') - 32.0).abs() < 1e-4,
    'Stacked bar edgeOffsets must be 0 and 32',
  );
  _expect(
    multiRes.extra.any(
          (e) =>
              e.edge == ShellSurfaceEdge.bottom &&
              (e.thickness - 64.0).abs() < 1e-4,
        ) &&
        multiRes.extra.any(
          (e) =>
              e.edge == ShellSurfaceEdge.right &&
              (e.thickness - 52.0).abs() < 1e-4,
        ),
    'Multi-dock reservations must preserve both bottom (64) and right (52)',
  );

  // Per-surfaceId isolation for IslandEngine & ShellTrayFoldState.
  final engA = shellSurfaceRuntime.islandEngine('island_a', outputName: 'DP-1');
  final engB = shellSurfaceRuntime.islandEngine('island_b', outputName: 'DP-1');
  engA.expand();
  _expect(engA.expanded && !engB.expanded, 'IslandEngine must stay isolated');
  final trayA = shellSurfaceRuntime.trayState('bar_a');
  final trayB = shellSurfaceRuntime.trayState('bar_b');
  trayA.setArrangeMode(true);
  _expect(
    trayA.arrangeMode && !trayB.arrangeMode,
    'ShellTrayFoldState must stay isolated per surfaceId',
  );

  // Active runtime manifest override must supersede preset fallback without
  // overwriting built-in preset resolution, and clear cleanly.
  shellManifestRegistry.setActiveOverride(multiManifest);
  _expect(
    shellManifestRegistry.resolveActive('mac')?.id == 'test_multi' &&
        shellManifestRegistry.resolve('mac')?.id == 'mac',
    'resolveActive must return active override while preserving built-in resolve',
  );
  shellManifestRegistry.clearActiveOverride();
  _expect(
    shellManifestRegistry.resolveActive('mac')?.id == 'mac' &&
        shellManifestRegistry.activeOverrideId == null,
    'clearActiveOverride must restore resolveActive("mac") to "mac"',
  );
  shellManifestRegistry.clearOverride('test_multi');
}
