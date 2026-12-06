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
