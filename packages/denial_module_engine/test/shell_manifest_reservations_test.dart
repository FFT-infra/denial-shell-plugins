import 'package:denial_design/kit_panel_place.dart' show KitEdge;
import 'package:denial_module_engine/kit_module_schema.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('shell_manifest_reservations_test failed: $message');
  }
}

void main() {
  const outputs = <ShellOutputDescriptor>[
    ShellOutputDescriptor(
      name: 'eDP-2',
      isPrimary: true,
      isActive: true,
      logicalWidth: 1920,
      logicalHeight: 1080,
      relativeScale: 1.0,
    ),
    ShellOutputDescriptor(
      name: 'DP-1',
      isPrimary: false,
      isActive: false,
      logicalWidth: 2560,
      logicalHeight: 1440,
      relativeScale: 1.25,
    ),
    ShellOutputDescriptor(
      name: 'VIRTUAL-INPUT',
      inputOnly: true,
    ),
  ];

  // 1. Stacked double top bars (`order: 0, 1`) + primary-only dock + autoHide
  //    surface excluded + relativeScale multiplier + multi-output grouping.
  final manifest = ShellManifest(
    id: 'test.multi_surface',
    surfaces: <ShellSurfaceSpec>[
      const ShellSurfaceSpec(
        id: 'bar.top.main',
        role: ShellSurfaceRole.bar,
        layer: ShellSurfaceLayerSpec.aboveWindows,
        outputs: ShellOutputSelector(scope: ShellOutputScope.all),
        placement: ShellSurfacePlacementSpec.edge(
          edge: ShellSurfaceEdge.top,
          order: 0,
          thickness: 32,
          insets: ShellSurfaceInsets(top: 4),
        ),
        lifecycle: ShellSurfaceLifecycleSpec(
          reserveWorkArea: true,
          workAreaStackMode: ShellWorkAreaStackMode.stack,
          autoHide: ShellAutoHideMode.never,
        ),
        root: KitModNode(id: 'b1', kind: KitModNodeKind.row),
      ),
      const ShellSurfaceSpec(
        id: 'bar.top.ticker',
        role: ShellSurfaceRole.bar,
        layer: ShellSurfaceLayerSpec.aboveWindows,
        outputs: ShellOutputSelector(scope: ShellOutputScope.primary),
        placement: ShellSurfacePlacementSpec.edge(
          edge: ShellSurfaceEdge.top,
          order: 1,
          thickness: 24,
        ),
        lifecycle: ShellSurfaceLifecycleSpec(
          reserveWorkArea: true,
          workAreaStackMode: ShellWorkAreaStackMode.stack,
          autoHide: ShellAutoHideMode.never,
        ),
        root: KitModNode(id: 'b2', kind: KitModNodeKind.row),
      ),
      const ShellSurfaceSpec(
        id: 'dock.bottom.main',
        role: ShellSurfaceRole.dock,
        layer: ShellSurfaceLayerSpec.aboveWindows,
        outputs: ShellOutputSelector(scope: ShellOutputScope.primary),
        placement: ShellSurfacePlacementSpec.edge(
          edge: ShellSurfaceEdge.bottom,
          order: 0,
          thickness: 64,
          insets: ShellSurfaceInsets(bottom: 8),
        ),
        lifecycle: ShellSurfaceLifecycleSpec(
          reserveWorkArea: true,
          autoHide: ShellAutoHideMode.never,
        ),
        root: KitModNode(id: 'd1', kind: KitModNodeKind.row),
      ),
      const ShellSurfaceSpec(
        id: 'dock.right.smart',
        role: ShellSurfaceRole.dock,
        layer: ShellSurfaceLayerSpec.aboveWindows,
        outputs: ShellOutputSelector(scope: ShellOutputScope.all),
        placement: ShellSurfacePlacementSpec.edge(
          edge: ShellSurfaceEdge.right,
          order: 0,
          thickness: 52,
        ),
        lifecycle: ShellSurfaceLifecycleSpec(
          reserveWorkArea: true,
          autoHide: ShellAutoHideMode.smart,
        ),
        root: KitModNode(id: 'd2', kind: KitModNodeKind.row),
      ),
      const ShellSurfaceSpec(
        id: 'desktop.clock',
        role: ShellSurfaceRole.desktopLayer,
        layer: ShellSurfaceLayerSpec.desktop,
        placement: ShellSurfacePlacementSpec.relative(xNorm: 0.5, yNorm: 0.2),
        lifecycle: ShellSurfaceLifecycleSpec(reserveWorkArea: true),
        root: KitModNode(id: 'c1', kind: KitModNodeKind.column),
      ),
    ],
  );

  final res = resolveManifestReservations(
    manifest: manifest,
    outputs: outputs,
  );

  // eDP-2 top: (32 + 4) + 24 = 60; bottom: 64 + 8 = 72; right: excluded (smart).
  // DP-1 top: (32 + 4) * 1.25 = 45; bottom: none (primary only).
  _expect(
    res.perOutputByEdge['eDP-2']?[ShellSurfaceEdge.top] == 60.0,
    'eDP-2 stacks both top bars (36 + 24 = 60)',
  );
  _expect(
    res.edgeOffsetFor('eDP-2', 'bar.top.main') == 0.0 &&
        res.edgeOffsetFor('eDP-2', 'bar.top.ticker') == 36.0,
    'second top bar receives inward edgeOffset == 36',
  );
  _expect(
    res.perOutputByEdge['eDP-2']?[ShellSurfaceEdge.bottom] == 72.0,
    'eDP-2 bottom dock reserves 72',
  );
  _expect(
    res.perOutputByEdge['eDP-2']?[ShellSurfaceEdge.right] == null,
    'autoHide == smart surface does not reserve work area',
  );
  _expect(
    res.perOutputByEdge['DP-1']?[ShellSurfaceEdge.top] == 45.0,
    'DP-1 top bar scales by relativeScale 1.25 (36 * 1.25 = 45)',
  );
  _expect(
    res.perOutputByEdge['VIRTUAL-INPUT'] == null,
    'inputOnly output ignored',
  );
  final workAreaEdp = res.workAreaFor(outputs[0]);
  _expect(
    workAreaEdp.top == 60.0 && workAreaEdp.height == 1080.0 - 60.0 - 72.0,
    'workAreaFor subtracts active edge reservations',
  );

  // 2. Uniform reservations across all outputs collapse outputNames to [].
  final uniformManifest = ShellManifest(
    id: 'test.uniform',
    surfaces: const <ShellSurfaceSpec>[
      ShellSurfaceSpec(
        id: 'bar.all',
        role: ShellSurfaceRole.bar,
        placement: ShellSurfacePlacementSpec.edge(
          edge: ShellSurfaceEdge.top,
          thickness: 34,
        ),
        lifecycle: ShellSurfaceLifecycleSpec(reserveWorkArea: true),
        root: KitModNode(id: 'u1', kind: KitModNodeKind.row),
      ),
    ],
  );
  final uniformOutputs = const <ShellOutputDescriptor>[
    ShellOutputDescriptor(name: 'eDP-2', isPrimary: true),
    ShellOutputDescriptor(name: 'DP-1'),
  ];
  final uniformRes = resolveManifestReservations(
    manifest: uniformManifest,
    outputs: uniformOutputs,
  );
  _expect(
    uniformRes.primary != null &&
        uniformRes.primary!.edge == ShellSurfaceEdge.top &&
        uniformRes.primary!.thickness == 34.0 &&
        uniformRes.primary!.outputNames.isEmpty &&
        uniformRes.extra.isEmpty,
    'uniform top bar across all outputs produces outputNames: []',
  );

  // 2b. Per-surface runtime snapshots preserve exact surface ownership without
  //     polluting compositor edge totals (macOS, Windows, same-edge Bar+Dock,
  //     top-dock+bottom-bar, multi-bar, and multi-dock).
  final macRuntime = ShellSurfaceRuntimeStore()
    ..setActiveReservations(
      res.toRuntimeSnapshots(totalRealOutputs: 2),
      managed: true,
    );
  _expect(
    macRuntime.reservationsManaged &&
        macRuntime.barThicknessForEdge(KitEdge.top, outputName: 'eDP-2') ==
            60.0 &&
        macRuntime.barThicknessForEdge(KitEdge.top, outputName: 'DP-1') ==
            45.0 &&
        macRuntime.barThicknessForEdge(KitEdge.bottom, outputName: 'eDP-2') ==
            0.0 &&
        macRuntime.reservedEdgeInsetFor(
              KitEdge.bottom,
              outputName: 'eDP-2',
              surfaceId: 'dock.bottom.main',
            ) ==
            0.0,
    'stacked top bars sum cleanly and dock on bottom never avoids itself',
  );

  // 2c. Windows taskbar (bar hidden, dock sole bottom surface): compositor
  //     gets bottom 48 as primary, runtime marks managed and gives dock 0 inset.
  final windowsManifest = ShellManifest(
    id: 'test.windows',
    surfaces: const <ShellSurfaceSpec>[
      ShellSurfaceSpec(
        id: 'windows.dock',
        role: ShellSurfaceRole.dock,
        placement: ShellSurfacePlacementSpec.edge(
          edge: ShellSurfaceEdge.bottom,
          thickness: 48,
        ),
        lifecycle: ShellSurfaceLifecycleSpec(reserveWorkArea: true),
        root: KitModNode(id: 'wd', kind: KitModNodeKind.row),
      ),
    ],
  );
  final winRes = resolveManifestReservations(
    manifest: windowsManifest,
    outputs: const <ShellOutputDescriptor>[
      ShellOutputDescriptor(name: 'DSI-1', isPrimary: true),
    ],
  );
  final winRuntime = ShellSurfaceRuntimeStore()
    ..setActiveReservations(
      winRes.toRuntimeSnapshots(totalRealOutputs: 1),
      managed: true,
    );
  _expect(
    winRes.primary?.edge == ShellSurfaceEdge.bottom &&
        winRes.primary?.thickness == 48.0 &&
        winRuntime.reservationsManaged &&
        winRuntime.barThicknessForEdge(KitEdge.bottom, outputName: 'DSI-1') ==
            0.0 &&
        winRuntime.reservedEdgeInsetFor(
              KitEdge.bottom,
              outputName: 'DSI-1',
              surfaceId: 'windows.dock',
            ) ==
            0.0,
    'Windows sole bottom dock reserves 48 for compositor but gets 0 self-inset',
  );

  // 2d. Same-edge Bar + Dock (stacked): compositor gets sum (86), dock gets
  //     only bar thickness (32), never counting itself.
  final sameEdgeManifest = ShellManifest(
    id: 'test.same_edge',
    surfaces: const <ShellSurfaceSpec>[
      ShellSurfaceSpec(
        id: 'bar.bottom',
        role: ShellSurfaceRole.bar,
        placement: ShellSurfacePlacementSpec.edge(
          edge: ShellSurfaceEdge.bottom,
          order: 0,
          thickness: 32,
        ),
        lifecycle: ShellSurfaceLifecycleSpec(reserveWorkArea: true),
        root: KitModNode(id: 'sb1', kind: KitModNodeKind.row),
      ),
      ShellSurfaceSpec(
        id: 'dock.bottom',
        role: ShellSurfaceRole.dock,
        placement: ShellSurfacePlacementSpec.edge(
          edge: ShellSurfaceEdge.bottom,
          order: 1,
          thickness: 54,
        ),
        lifecycle: ShellSurfaceLifecycleSpec(reserveWorkArea: true),
        root: KitModNode(id: 'sd1', kind: KitModNodeKind.row),
      ),
      ShellSurfaceSpec(
        id: 'dock.bottom.2',
        role: ShellSurfaceRole.dock,
        placement: ShellSurfacePlacementSpec.edge(
          edge: ShellSurfaceEdge.bottom,
          order: 2,
          thickness: 40,
        ),
        lifecycle: ShellSurfaceLifecycleSpec(reserveWorkArea: true),
        root: KitModNode(id: 'sd2', kind: KitModNodeKind.row),
      ),
    ],
  );
  final sameEdgeRes = resolveManifestReservations(
    manifest: sameEdgeManifest,
    outputs: const <ShellOutputDescriptor>[
      ShellOutputDescriptor(name: 'eDP-2', isPrimary: true),
    ],
  );
  final sameEdgeRt = ShellSurfaceRuntimeStore()
    ..setActiveReservations(
      sameEdgeRes.toRuntimeSnapshots(totalRealOutputs: 1),
      managed: true,
    );
  _expect(
    sameEdgeRes.primary?.thickness == 126.0 &&
        sameEdgeRt.barThicknessForEdge(KitEdge.bottom, outputName: 'eDP-2') ==
            32.0 &&
        sameEdgeRt.reservedEdgeInsetFor(
              KitEdge.bottom,
              outputName: 'eDP-2',
              surfaceId: 'dock.bottom',
            ) ==
            32.0 &&
        sameEdgeRt.reservedEdgeInsetFor(
              KitEdge.bottom,
              outputName: 'eDP-2',
              surfaceId: 'dock.bottom.2',
            ) ==
            86.0,
    'same-edge bar + two docks stack cleanly with zero self-avoidance',
  );

  // 2e. Top dock + bottom bar: top sorts into primary for compositor, yet
  //     runtime keeps exact ownership so top dock gets 0 inset.
  final topDockManifest = ShellManifest(
    id: 'test.top_dock',
    surfaces: const <ShellSurfaceSpec>[
      ShellSurfaceSpec(
        id: 'bar.bottom',
        role: ShellSurfaceRole.bar,
        placement: ShellSurfacePlacementSpec.edge(
          edge: ShellSurfaceEdge.bottom,
          thickness: 32,
        ),
        lifecycle: ShellSurfaceLifecycleSpec(reserveWorkArea: true),
        root: KitModNode(id: 'tb', kind: KitModNodeKind.row),
      ),
      ShellSurfaceSpec(
        id: 'dock.top',
        role: ShellSurfaceRole.dock,
        placement: ShellSurfacePlacementSpec.edge(
          edge: ShellSurfaceEdge.top,
          thickness: 52,
        ),
        lifecycle: ShellSurfaceLifecycleSpec(reserveWorkArea: true),
        root: KitModNode(id: 'td', kind: KitModNodeKind.row),
      ),
    ],
  );
  final topDockRes = resolveManifestReservations(
    manifest: topDockManifest,
    outputs: const <ShellOutputDescriptor>[
      ShellOutputDescriptor(name: 'eDP-2', isPrimary: true),
    ],
  );
  final topDockRt = ShellSurfaceRuntimeStore()
    ..setActiveReservations(
      topDockRes.toRuntimeSnapshots(totalRealOutputs: 1),
      managed: true,
    );
  _expect(
    topDockRes.primary?.edge == ShellSurfaceEdge.top &&
        topDockRt.reservedEdgeInsetFor(
              KitEdge.top,
              outputName: 'eDP-2',
              surfaceId: 'dock.top',
            ) ==
            0.0 &&
        topDockRt.barThicknessForEdge(KitEdge.bottom, outputName: 'eDP-2') ==
            32.0,
    'top dock sorted into primary still keeps dock ownership and 0 self-inset',
  );

  // 3. `max` stackMode takes maximum instead of summing, and runtime-hidden
  //    surfaces drop their reservation.
  final maxManifest = ShellManifest(
    id: 'test.max_mode',
    surfaces: const <ShellSurfaceSpec>[
      ShellSurfaceSpec(
        id: 'bar.a',
        role: ShellSurfaceRole.bar,
        placement: ShellSurfacePlacementSpec.edge(
          edge: ShellSurfaceEdge.top,
          order: 0,
          thickness: 30,
        ),
        lifecycle: ShellSurfaceLifecycleSpec(
          reserveWorkArea: true,
          workAreaStackMode: ShellWorkAreaStackMode.max,
        ),
        root: KitModNode(id: 'ma', kind: KitModNodeKind.row),
      ),
      ShellSurfaceSpec(
        id: 'bar.b',
        role: ShellSurfaceRole.bar,
        placement: ShellSurfacePlacementSpec.edge(
          edge: ShellSurfaceEdge.top,
          order: 1,
          thickness: 42,
        ),
        lifecycle: ShellSurfaceLifecycleSpec(
          reserveWorkArea: true,
          workAreaStackMode: ShellWorkAreaStackMode.max,
        ),
        root: KitModNode(id: 'mb', kind: KitModNodeKind.row),
      ),
    ],
  );
  final runtime = ShellSurfaceRuntimeStore();
  final maxRes = resolveManifestReservations(
    manifest: maxManifest,
    outputs: const <ShellOutputDescriptor>[
      ShellOutputDescriptor(name: 'eDP-2', isPrimary: true),
    ],
    runtime: runtime,
  );
  _expect(
    maxRes.primary?.thickness == 42.0,
    'workAreaStackMode.max picks max(30, 42) == 42',
  );
  runtime.setHidden('eDP-2', 'bar.b', true);
  final afterHide = resolveManifestReservations(
    manifest: maxManifest,
    outputs: const <ShellOutputDescriptor>[
      ShellOutputDescriptor(name: 'eDP-2', isPrimary: true),
    ],
    runtime: runtime,
  );
  _expect(
    afterHide.primary?.thickness == 30.0,
    'runtime-hidden surface drops its reservation',
  );

  // 4. Reachability rescue check flags outputs with zero persistent surfaces.
  final emptyManifest = const ShellManifest(id: 'test.empty');
  final reachEmpty = ShellManifestGuard.checkOutputReachability(
    manifest: emptyManifest,
    output: outputs[0],
    totalOutputCount: 2,
  );
  _expect(
    reachEmpty.needsRescueBar && reachEmpty.persistentSurfaceIds.isEmpty,
    'empty manifest triggers rescue bar guardrail',
  );
  final reachOk = ShellManifestGuard.checkOutputReachability(
    manifest: manifest,
    output: outputs[0],
    totalOutputCount: 2,
  );
  _expect(
    !reachOk.needsRescueBar &&
        reachOk.persistentSurfaceIds.contains('bar.top.main'),
    'manifest with enabled bar passes reachability check',
  );
}
