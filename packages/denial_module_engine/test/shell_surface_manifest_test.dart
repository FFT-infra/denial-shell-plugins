import 'dart:convert';

import 'package:denial_module_engine/kit_module_schema.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('shell_surface_manifest_test failed: $message');
  }
}

void _collectAtomIds(KitModNode node, Set<String> out) {
  if (node.atomId.isNotEmpty) out.add(node.atomId);
  for (final child in node.children) {
    _collectAtomIds(child, out);
  }
  if (node.popoverContent != null) {
    _collectAtomIds(node.popoverContent!, out);
  }
}

void _collectUniqueIds(KitModNode node, Set<String> seen, String label) {
  _expect(node.id.trim().isNotEmpty, '$label node must have non-empty id');
  _expect(seen.add(node.id), '$label duplicate node id "${node.id}"');
  for (final child in node.children) {
    _collectUniqueIds(child, seen, label);
  }
}

void main() {
  registerCoreShellManifests();

  // 1. Core v1 manifest round-trips cleanly with unique IDs, aligned subpages,
  //    schemaVersion, fallbackManifestId, and zero duplicate header/footer.
  for (final manifest in <ShellManifest>[
    macShellManifest,
  ]) {
    _expect(
      manifest.schemaVersion == kSupportedShellManifestSchemaVersion,
      '${manifest.id} schemaVersion == 1',
    );
    _expect(
      manifest.fallbackManifestId == 'mac',
      '${manifest.id} fallbackManifestId == mac',
    );
    final encoded = manifest.toJsonString();
    final parsed = ShellManifest.fromJson(jsonDecode(encoded));
    _expect(parsed != null, '${manifest.id} decodes cleanly');
    _expect(parsed!.id == manifest.id, '${manifest.id} preserves id');
    _expect(parsed.look == manifest.look, '${manifest.id} preserves look');
    _expect(
      parsed.screenCorners.enabled == manifest.screenCorners.enabled &&
          parsed.screenCorners.radius == manifest.screenCorners.radius,
      '${manifest.id} preserves screenCorners',
    );
    final orig = manifest.surfaceForSlot('primaryPanel');
    final copy = parsed.surfaceForSlot('primaryPanel');
    _expect(orig != null && copy != null, '${manifest.id} has primaryPanel');
    _expect(orig!.id == copy!.id, '${manifest.id} preserves surface id');
    _expect(
      orig.anchor == copy.anchor &&
          orig.edgeAttachment == copy.edgeAttachment &&
          orig.material == copy.material,
      '${manifest.id} preserves placement & material',
    );
    for (final subKey in const <String>[
      'wifi',
      'bluetooth',
      'sound',
      'display',
      'battery',
      'powermode',
      'caffeine',
      'media',
    ]) {
      _expect(
        copy.subpages.containsKey(subKey),
        '${manifest.id} exposes subpage "$subKey"',
      );
    }

    final atomIds = <String>{};
    _collectAtomIds(orig.root, atomIds);
    _expect(
      !(atomIds.contains('system.header') && atomIds.contains('power.bar')),
      '${manifest.id} must not render duplicate header and footer bars',
    );
    _collectUniqueIds(orig.root, <String>{}, manifest.id);
  }

  // 2. Stage 3B single-core cutover check: mac primary & notification panels
  //    are registered directly in shellManifestRegistry.
  _expect(
    shellManifestRegistry.resolveSurfaceForSlot('mac', 'primaryPanel')?.id ==
        'mac.control_center',
    'mac primaryPanel must resolve to mac.control_center in Stage 3B',
  );
  _expect(
    shellManifestRegistry
            .resolveSurfaceForSlot('mac', 'notificationPanel')
            ?.id ==
        'mac.notification_center',
    'mac notificationPanel must resolve to mac.notification_center in Stage 3B',
  );

  // 3. Anti-brick guardrails: broken JSON, future schemaVersion, duplicate
  //    surface IDs, malformed single surface, extensions pass-through.
  final fallback = const ShellManifest(id: 'mac');
  final brokenJson = ShellManifestGuard.parseJsonString(
    '{not valid json',
    resolveFallback: (id) => id == 'mac' ? fallback : null,
  );
  _expect(
    brokenJson.usedFallback &&
        brokenJson.shouldQuarantineSource &&
        brokenJson.manifest?.id == 'mac' &&
        brokenJson.diagnostics.isNotEmpty,
    'malformed JSON falls back to mac and flags quarantine',
  );

  final syntheticFallback = const ShellManifest(id: 'custom_fallback');
  shellManifestRegistry.registerBuiltin(syntheticFallback);
  final futureVer = ShellManifestGuard.parseJsonString(
    jsonEncode(<String, Object?>{
      'schemaVersion': 99,
      'id': 'future.shell',
      'fallbackManifestId': 'custom_fallback',
      'surfaces': const <Object?>[],
    }),
    resolveFallback: (id) => shellManifestRegistry.resolve(id),
  );
  _expect(
    futureVer.usedFallback &&
        futureVer.shouldQuarantineSource &&
        futureVer.sourceSchemaVersion == 99 &&
        futureVer.manifest?.id == 'custom_fallback',
    'unsupported schemaVersion > 1 falls back to fallbackManifestId',
  );

  final partialGood = ShellManifestGuard.parseJsonString(
    jsonEncode(<String, Object?>{
      'schemaVersion': 1,
      'id': 'user.partial',
      'extensions': <String, Object?>{'plugin': 'custom.v1'},
      'surfaces': <Object?>[
        <String, Object?>{
          'id': 'bar.main',
          'role': 'bar',
          'root': <String, Object?>{'id': 'r1', 'kind': 'row'},
        },
        <String, Object?>{'id': 'broken_no_root', 'role': 'panel'},
        <String, Object?>{
          'id': 'bar.main',
          'role': 'bar',
          'root': <String, Object?>{'id': 'r2', 'kind': 'row'},
        },
      ],
    }),
    resolveFallback: (_) => fallback,
  );
  _expect(
    !partialGood.usedFallback &&
        partialGood.manifest!.surfaces.length == 1 &&
        partialGood.manifest!.extensions['plugin'] == 'custom.v1' &&
        partialGood.diagnostics.length == 2,
    'skips malformed surface & duplicate surfaceId while keeping valid sibling & extensions',
  );

  _expect(
    ShellManifestGuard.quarantinePath('/tmp/m.json', 12345) ==
        '/tmp/m.json.broken.12345',
    'quarantine path preserves original file',
  );

  // 4. Multi-output selector & perOutputOverrides shallow merge.
  const selInclude = ShellOutputSelector(
    scope: ShellOutputScope.include,
    names: <String>['DP-1'],
    showOnLastDisplay: true,
  );
  _expect(
    !selInclude.matches(
      outputName: 'DP-1',
      isPrimary: true,
      isActive: true,
      inputOnly: true,
      totalOutputCount: 1,
    ),
    'inputOnly outputs are always excluded',
  );
  _expect(
    selInclude.matches(
      outputName: 'eDP-1',
      isPrimary: true,
      isActive: true,
      totalOutputCount: 1,
    ),
    'showOnLastDisplay overrides include on single display',
  );
  _expect(
    !selInclude.matches(
      outputName: 'eDP-1',
      isPrimary: true,
      isActive: true,
      totalOutputCount: 2,
    ),
    'include filters out non-matching output on multi-display',
  );
  const selHideLast = ShellOutputSelector(
    scope: ShellOutputScope.all,
    hideOnLastDisplay: true,
  );
  _expect(
    !selHideLast.matches(
      outputName: 'eDP-1',
      isPrimary: true,
      isActive: true,
      totalOutputCount: 1,
    ),
    'hideOnLastDisplay hides secondary bar on single display',
  );

  final overriddenSurface = ShellSurfaceSpec(
    id: 'bar.top',
    role: ShellSurfaceRole.bar,
    placement: const ShellSurfacePlacementSpec.edge(
      edge: ShellSurfaceEdge.top,
      thickness: 32,
    ),
    root: const KitModNode(id: 'r', kind: KitModNodeKind.row),
    perOutputOverrides: const <String, Map<String, Object?>>{
      'HDMI-A-1': <String, Object?>{
        'placement': <String, Object?>{'thickness': 44},
        'enabled': false,
      },
    },
  );
  final hdmiResolved = overriddenSurface.resolvedForOutput('HDMI-A-1');
  _expect(
    !hdmiResolved.enabled && hdmiResolved.placement.thickness == 44,
    'perOutputOverrides shallow merges enabled and placement fields',
  );

  // 5. Relative placement math & bounds clamping.
  const relPlacement = ShellSurfacePlacementSpec.relative(
    xNorm: 1.0,
    yNorm: 0.0,
    pivotX: 0.5,
    pivotY: 0.0,
    offsetX: 20,
    insets: ShellSurfaceInsets(top: 10, right: 12, bottom: 10, left: 12),
    clampToBounds: true,
  );
  final clamped = relPlacement.resolveRelativeRect(
    base: const ShellRect(left: 0, top: 32, width: 1920, height: 1048),
    contentWidth: 300,
    contentHeight: 120,
  );
  _expect(
    clamped.left == 1920 - 12 - 300 && clamped.top == 32 + 10,
    'relative placement clamps cleanly within base + insets',
  );

  // 6. KitModNode keyExpr round-trip & deterministic unique fallback IDs.
  final listNode = KitModNode.fromJson(<String, Object?>{
    'kind': 'list',
    'seriesExpr': 'audio.apps',
    'itemTemplate': <String, Object?>{
      'kind': 'row',
      'keyExpr': 'item.id',
      'children': <Object?>[
        <String, Object?>{'kind': 'text', 'text': '{{item.name}}'},
        <String, Object?>{'kind': 'text', 'text': '{{item.volume}}'},
      ],
    },
  }, fallbackId: 'apps_list');
  final listRoundTrip = KitModNode.fromJson(listNode.toJson());
  _expect(
    listRoundTrip.itemTemplate?.keyExpr == 'item.id',
    'KitModNode.keyExpr round-trips cleanly',
  );
  _expect(
    listNode.itemTemplate!.children[0].id !=
        listNode.itemTemplate!.children[1].id,
    'missing child IDs receive distinct deterministic fallback IDs',
  );

  // 7. External ShellSurfaceRuntimeStore isolates subpage stacks per output.
  shellSurfaceRuntime.clearOutput('eDP-2');
  shellSurfaceRuntime.clearOutput('HDMI-A-1');
  shellSurfaceRuntime.pushSubpage('dms.dankdash', 'wifi', outputName: 'eDP-2');
  shellSurfaceRuntime.pushSubpage(
    'dms.dankdash',
    'sound',
    outputName: 'HDMI-A-1',
  );
  _expect(
    shellSurfaceRuntime.activeSubpage('dms.dankdash', outputName: 'eDP-2') ==
            'wifi' &&
        shellSurfaceRuntime.activeSubpage(
              'dms.dankdash',
              outputName: 'HDMI-A-1',
            ) ==
            'sound',
    'runtime store isolates subpages per (outputName, surfaceId)',
  );
  _expect(
    shellSurfaceRuntime.popSubpage('dms.dankdash', outputName: 'eDP-2') &&
        shellSurfaceRuntime.activeSubpage(
              'dms.dankdash',
              outputName: 'eDP-2',
            ) ==
            null &&
        shellSurfaceRuntime.activeSubpage(
              'dms.dankdash',
              outputName: 'HDMI-A-1',
            ) ==
            'sound',
    'popping on one output leaves sibling output untouched',
  );
  shellSurfaceRuntime.clearOutput('eDP-2');
  shellSurfaceRuntime.clearOutput('HDMI-A-1');

  // 8. Stage 3A-3 ShellScreenFrameSpec, chrome.concaveRadius, editing & edgeSlide
  //    per-output runtime isolation.
  final frameFromShorthand = ShellScreenFrameSpec.fromJson(<String, Object?>{
    'enabled': true,
    'thickness': 10,
    'innerRadius': 18,
    'colorArgb': 0xff111318,
    'opacity': 0.95,
    'outputs': <String, Object?>{'scope': 'primary'},
  });
  final frameRoundTrip = ShellScreenFrameSpec.fromJson(
    frameFromShorthand.toJson(),
  );
  _expect(
    frameRoundTrip.enabled &&
        frameRoundTrip.top == 10 &&
        frameRoundTrip.right == 10 &&
        frameRoundTrip.bottom == 10 &&
        frameRoundTrip.left == 10 &&
        frameRoundTrip.innerRadius == 18 &&
        frameRoundTrip.outputs.scope == ShellOutputScope.primary,
    'ShellScreenFrameSpec thickness shorthand and outputs round-trip cleanly',
  );

  final concaveChrome = ShellSurfaceChromeSpec.fromJson(<String, Object?>{
    'material': 'solid',
    'cornerRadius': 20,
    'concaveRadius': 16,
    'motion': 'edgeSlide',
  });
  final concaveRoundTrip = ShellSurfaceChromeSpec.fromJson(
    concaveChrome.toJson(),
  );
  _expect(
    concaveRoundTrip.concaveRadius == 16 &&
        concaveRoundTrip.motion == 'edgeSlide',
    'ShellSurfaceChromeSpec concaveRadius and edgeSlide motion round-trip',
  );

  shellSurfaceRuntime.setEditing('DP-1', 'mac.cc', true);
  shellSurfaceRuntime.setEdgeSlideMotion(
    'DP-1',
    'mac.nc',
    value: 0.65,
    velocity: -2.4,
  );
  _expect(
    shellSurfaceRuntime.isEditing('DP-1', 'mac.cc') &&
        !shellSurfaceRuntime.isEditing('HDMI-A-1', 'mac.cc') &&
        shellSurfaceRuntime.edgeSlideMotion('DP-1', 'mac.nc')?.value == 0.65 &&
        shellSurfaceRuntime.edgeSlideMotion('HDMI-A-1', 'mac.nc') == null,
    'editing and edgeSlide motion state isolate cleanly per (outputName, surfaceId)',
  );
  shellSurfaceRuntime.clearOutput('DP-1');
  _expect(
    !shellSurfaceRuntime.isEditing('DP-1', 'mac.cc') &&
        shellSurfaceRuntime.edgeSlideMotion('DP-1', 'mac.nc') == null,
    'clearOutput cleans up editing and edgeSlide motion state',
  );

  // 9. Route 2 prerequisites: manifest.patch, surface.patch, node tree patch,
  //    manifest dataSources/settingsSchema round-trip, and KitModNode zhText.
  final route2Base = ShellManifest.fromJson(<String, Object?>{
    'id': 'route2_demo',
    'dataSources': <Object?>[
      <String, Object?>{
        'id': 'ticker',
        'kind': 'command',
        'command': 'date',
        'intervalSeconds': 30,
      },
    ],
    'settingsSchema': <Object?>[
      <String, Object?>{
        'key': 'denseMode',
        'label': 'Dense layout',
        'kind': 'toggle',
        'defaultValue': true,
      },
      <String, Object?>{
        'key': 'opacity',
        'label': 'Card opacity',
        'kind': 'doubleRange',
        'defaultValue': 0.85,
        'min': 0.2,
        'max': 1.0,
      },
    ],
    'surfaces': <Object?>[
      <String, Object?>{
        'id': 'demo.bar',
        'role': 'bar',
        'root': <String, Object?>{
          'id': 'bar_root',
          'kind': 'row',
          'children': <Object?>[
            <String, Object?>{
              'id': 'lbl',
              'kind': 'text',
              'text': 'Overview',
              'zhText': '概览',
            },
          ],
        },
      },
    ],
  })!;
  final route2Rt = ShellManifest.fromJson(route2Base.toJson())!;
  _expect(
    route2Rt.dataSources.length == 1 &&
        route2Rt.settingsSchema.length == 2 &&
        route2Rt.surfaces.first.toModSpec(
          manifestDataSources: route2Rt.dataSources,
        ).dataSources.length == 1 &&
        route2Rt.surfaces.first.root.children.first.zhText == '概览',
    'Route 2 manifest dataSources, settingsSchema, and KitModNode zhText round-trip',
  );

  final surfacePatched = patchShellSurface(
    route2Rt,
    'demo.bar',
    <String, Object?>{
      'patchNodes': <String, Object?>{
        'lbl': <String, Object?>{'text': 'Dashboard', 'zhText': '仪表盘'},
      },
    },
  );
  _expect(
    surfacePatched.manifest != null &&
        surfacePatched.manifest!.surfaces.first.root.children.first.text ==
            'Dashboard' &&
        surfacePatched.manifest!.surfaces.first.root.children.first.zhText ==
            '仪表盘',
    'patchShellSurface patches nested KitModNode properties cleanly',
  );

  final manifestPatched = patchShellManifest(
    surfacePatched.manifest!,
    <String, Object?>{
      'screenCorners': <String, Object?>{'enabled': true, 'radius': 24},
      'addSurfaces': <Object?>[
        <String, Object?>{
          'id': 'demo.widget',
          'role': 'desktopLayer',
          'root': <String, Object?>{'id': 'w', 'kind': 'text', 'text': 'Hi'},
        },
      ],
    },
  );
  _expect(
    manifestPatched.errors.isEmpty &&
        manifestPatched.manifest.screenCorners.enabled &&
        manifestPatched.manifest.screenCorners.radius == 24 &&
        manifestPatched.manifest.surfaces.length == 2,
    'patchShellManifest adds surfaces and updates screenCorners cleanly',
  );
}
