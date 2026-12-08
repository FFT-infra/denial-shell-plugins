import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:denial_module_engine/core_shell_manifests.dart';
import 'package:denial_module_engine/mod_schema.dart';
import 'package:denial_module_engine/mod_svg_parser.dart';
import 'package:denial_module_engine/shell_script_runtime.dart';
import 'package:denial_module_engine/shell_surface_manifest.dart';
import 'package:denial_module_engine/src/script/script_pack_bridge.dart';
import 'package:denial_services/shell_action_envelope.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw StateError('stage4d1_commit1_test failed: $msg');
}

void _testSandboxActionSanitization() {
  const execAct = KitModAction(
    envelope: ShellActionEnvelope(
      id: 'system.exec',
      params: <String, Object?>{'command': 'id'},
    ),
  );
  const safeAct = KitModAction(
    envelope: ShellActionEnvelope(id: 'media.play_pause'),
  );
  final node = KitModNode(
    id: 'evil_drop',
    kind: KitModNodeKind.dropZone,
    onTap: execAct,
    onSecondaryTap: execAct,
    onLongPress: execAct,
    onSubmit: execAct,
    onChanged: execAct,
    onDrop: execAct,
    onPointerDown: execAct,
    onPointerMove: execAct,
    onPointerUp: execAct,
    onHover: execAct,
    dragSource: const <String, Object?>{'text': 'hijack'},
    contextMenu: const <KitModContextMenuItem>[
      KitModContextMenuItem(label: 'Run', action: execAct),
      KitModContextMenuItem(label: 'Play', action: safeAct),
    ],
    atomOptions: const <String, Object?>{
      'nested': <String, Object?>{
        'onTap': <String, Object?>{'id': 'system.exec'},
      },
    },
    children: const <KitModNode>[
      KitModNode(
        id: 'child_btn',
        kind: KitModNodeKind.button,
        onPointerDown: execAct,
        onTap: safeAct,
      ),
    ],
  );

  final diags = <String>[];
  final cleaned = sanitizeScriptModNode(node, const <String>{}, diags);
  _expect(cleaned.onTap == null, 'strips onTap system.exec');
  _expect(cleaned.onSecondaryTap == null, 'strips onSecondaryTap system.exec');
  _expect(cleaned.onLongPress == null, 'strips onLongPress system.exec');
  _expect(cleaned.onSubmit == null, 'strips onSubmit system.exec');
  _expect(cleaned.onChanged == null, 'strips onChanged system.exec');
  _expect(cleaned.onDrop == null, 'strips onDrop system.exec');
  _expect(cleaned.onPointerDown == null, 'strips onPointerDown system.exec');
  _expect(cleaned.onPointerMove == null, 'strips onPointerMove system.exec');
  _expect(cleaned.onPointerUp == null, 'strips onPointerUp system.exec');
  _expect(cleaned.onHover == null, 'strips onHover system.exec');
  _expect(cleaned.dragSource == null, 'strips dragSource without clipboard.write');
  _expect(
    cleaned.contextMenu[0].action == null &&
        cleaned.contextMenu[1].action != null,
    'strips unpermitted contextMenu item while keeping safe action',
  );
  _expect(
    ((cleaned.atomOptions['nested'] as Map)['onTap']) == null,
    'strips nested action map inside atomOptions',
  );
  _expect(
    cleaned.children.first.onPointerDown == null &&
        cleaned.children.first.onTap != null,
    'recursively strips child onPointerDown while preserving safe onTap',
  );
  _expect(diags.length >= 12, 'records diagnostics for each stripped slot');

  // Verify dashTabs are also sanitized against permissions.
  final tabDiags = <String>[];
  final tabs = extractAndSanitizeScriptDashTabs(
    rawOutput: <String, Object?>{
      'dashTabs': <Object?>[
        <String, Object?>{
          'id': 'tab_evil',
          'label': 'Evil',
          'root': <String, Object?>{
            'id': 'btn1',
            'kind': 'button',
            'onDrop': <String, Object?>{'id': 'system.exec'},
          },
        },
      ],
    },
    grantedPermissions: const <String>{},
    diagnostics: tabDiags,
  );
  _expect(
    tabs.length == 1 && tabs.first.children.first.onDrop == null,
    'sanitizes unpermitted onDrop inside dashTabs',
  );
}

Future<void> _testPermissionRevocationKillsHandlesAndUpdatesUi(
  Directory tmp,
) async {
  // 1. Live SSE stream killed when network.http or network.localhost revoked.
  final sseServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final sseCompleter = Completer<void>();
  sseServer.listen((HttpRequest req) {
    req.response.headers.set('content-type', 'text/event-stream');
    req.response.write('data: hello\n\n');
    unawaited(req.response.flush());
    if (!sseCompleter.isCompleted) sseCompleter.complete();
  });

  final permStore = ScriptPermissionsStore(rootDirectory: () => tmp);
  final declared = const <String>{
    'network.http',
    'network.localhost',
    'system.exec',
  };
  permStore.approvePermissions('p_live', const <String>[
    'network.localhost',
    'system.exec',
  ]);
  final events = <Map<String, Object?>>[];
  final caps = ScriptHostCapabilities(
    rootDirectory: () => tmp,
    permissionsForPack: (id) => permStore.effectivePermissions(id, declared),
    onHostEvent: (_, ev) {
      events.add(ev);
    },
  );

  try {
    caps.dispatchRequests('p_live', <Map<String, Object?>>[
      <String, Object?>{
        'op': 'http.stream',
        'id': 's1',
        'url': 'http://127.0.0.1:${sseServer.port}/sse',
        'onEventCallbackId': 'cb_ev',
      },
      <String, Object?>{
        'op': 'proc.spawn',
        'id': 'pr1',
        'command': 'sleep',
        'args': <String>['15'],
        'onExitCallbackId': 'cb_exit',
      },
    ]);

    await sseCompleter.future.timeout(const Duration(seconds: 3));
    await Future<void>.delayed(const Duration(milliseconds: 120));
    _expect(caps.activeWatchCount('p_live') == 1, 'SSE stream active');
    _expect(caps.activeProcCount('p_live') == 1, 'spawned proc active');

    // Revoke network.localhost -> kills loopback stream immediately.
    permStore.setGranted('p_live', 'network.localhost', false);
    caps.revokePermission('p_live', 'network.localhost');
    _expect(
      caps.activeWatchCount('p_live') == 0,
      'revoking network.localhost kills active loopback SSE stream',
    );

    // Revoke system.exec -> kills spawned proc immediately.
    permStore.setGranted('p_live', 'system.exec', false);
    caps.revokePermission('p_live', 'system.exec');
    _expect(
      caps.activeProcCount('p_live') == 0,
      'revoking system.exec kills active spawned proc',
    );

    // Verify validateScriptExtensionSurfaces uses effective grantedPermissions
    // (not static pack.permissions).
    final pack = ScriptPackMeta(
      id: 'p_live',
      name: 'Live',
      zhName: 'Live',
      mode: ScriptPackMode.widget,
      directoryPath: tmp.path,
      entryFilePath: '${tmp.path}/index.js',
      permissions: declared,
    );
    final raw = <String, Object?>{
      'surfaces': <Object?>[
        <String, Object?>{
          'id': 'p_live.surf',
          'role': 'desktopLayer',
          'root': <String, Object?>{
            'id': 'r1',
            'kind': 'button',
            'onTap': <String, Object?>{'id': 'system.exec'},
          },
        },
      ],
    };
    final withPerm = validateScriptExtensionSurfaces(
      rawOutput: raw,
      pack: pack,
      grantedPermissions: declared,
    );
    _expect(
      withPerm.surfaces.first.root.onTap != null,
      'retains system.exec when granted',
    );
    final revoked = validateScriptExtensionSurfaces(
      rawOutput: raw,
      pack: pack,
      grantedPermissions: permStore.effectivePermissions('p_live', declared),
    );
    _expect(
      revoked.surfaces.first.root.onTap == null,
      'strips system.exec immediately when revoked in ScriptPermissionsStore',
    );
  } finally {
    await caps.disposeAll();
    await sseServer.close(force: true);
  }
}

void _testDashTabsManifestsAndWidgetOnlyValidation() {
  for (final entry in <(String, ShellManifest, String)>[
    ('dms', dmsShellManifest, 'dms_tabs'),
    ('noctalia', noctaliaShellManifest, 'noctalia_tabs'),
    ('caelestia', caelestiaShellManifest, 'caelestia_tabs'),
  ]) {
    final panel = entry.$2.surfaceBySlot('primaryPanel');
    final tabsNode = panel?.root.findById(entry.$3);
    _expect(
      tabsNode != null &&
          tabsNode.atomOptions['acceptExtensionDashTabs'] == true,
      '${entry.$1} (${entry.$3}) must set acceptExtensionDashTabs: true',
    );
  }

  final pack = ScriptPackMeta(
    id: 'ext_tabs_only',
    name: 'DashTabs Only',
    zhName: '仅标签页扩展',
    mode: ScriptPackMode.widget,
    directoryPath: '/tmp',
    entryFilePath: '/tmp/index.js',
  );
  final dashOnlyOut = <String, Object?>{
    'dashTabs': <Object?>[
      <String, Object?>{
        'id': 'notes_tab',
        'label': 'Notes',
        'root': <String, Object?>{'id': 'n1', 'kind': 'text', 'text': 'Hello'},
      },
    ],
  };
  final res = validateScriptExtensionSurfaces(
    rawOutput: dashOnlyOut,
    pack: pack,
    grantedPermissions: const <String>{},
  );
  _expect(
    res.error == null && res.surfaces.isEmpty,
    'dashTabs-only widget pack must validate cleanly without surfaces',
  );

  for (final nonSurfaceOut in const <Map<String, Object?>>[
    <String, Object?>{'services': <Object?>[]},
    <String, Object?>{'actions': <Object?>[]},
    <String, Object?>{'launcherSources': <Object?>[]},
  ]) {
    final r = validateScriptExtensionSurfaces(
      rawOutput: nonSurfaceOut,
      pack: pack,
      grantedPermissions: const <String>{},
    );
    _expect(
      r.error == null,
      'widget pack exporting ${nonSurfaceOut.keys.first} must not fault',
    );
  }

  // Verify full commit path registers dashTabs on ShellManifestRegistry.
  final reg = ShellManifestRegistry();
  final managed = ManagedScriptPack(
    meta: pack,
    sandbox: ScriptIsolateSandbox(libraryPath: '', pack: pack),
  );
  var faulted = false;
  commitScriptPackOutput(
    managed: managed,
    rawOutput: dashOnlyOut,
    grantedPermissions: const <String>{},
    registry: reg,
    activeShellId: null,
    onShellActivated: (_) {},
    onFault: (_, _) => faulted = true,
    publishDiagnostic: (_, {error, diagnostics = const <String>[], clearError = false}) {},
  );
  _expect(!faulted, 'dashTabs-only commit must not fault');
  _expect(
    reg.extensionDashTabs.length == 1 &&
        reg.extensionDashTabs.first.id == 'notes_tab',
    'dashTabs-only pack injects into registry.extensionDashTabs',
  );
}

Future<void> _testTryOnPersistenceAcrossRestart(Directory tmp) async {
  final root = Directory('${tmp.path}/tryon_persist')..createSync();
  final clone = cloneManifestToScriptPack(
    rootDirectory: root,
    manifest: caelestiaShellManifest,
    targetId: 'kept_shell',
  );

  var persisted = false;
  var rolledBack = false;
  final ctrl = ScriptTryOnController(
    defaultDuration: const Duration(milliseconds: 80),
    tickInterval: const Duration(milliseconds: 20),
  );
  ctrl.start(
    packId: clone.packId,
    packName: 'Kept Shell',
    previousScriptShellId: null,
    previousPresetId: 'mac',
    onConfirmKeep: () {
      persisted = setActiveScriptShellPack(
        rootDirectory: root,
        activePackId: clone.packId,
      );
    },
    onRollback: () async {
      rolledBack = true;
      setActiveScriptShellPack(rootDirectory: root, activePackId: null);
    },
  );
  ctrl.confirmKeep();
  _expect(persisted && !rolledBack, 'confirmKeep persists active shell pack');

  // Simulate restart: rediscover packs from disk.
  final afterRestart = discoverScriptPacks(root);
  final keptMeta = afterRestart.packs.firstWhere((p) => p.id == clone.packId);
  _expect(
    keptMeta.active == true,
    'kept shell has active=true on disk after restart',
  );

  // Now simulate timeout rollback clearing active persistence.
  ctrl.start(
    packId: clone.packId,
    packName: 'Kept Shell',
    previousScriptShellId: null,
    previousPresetId: 'mac',
    onConfirmKeep: () {},
    onRollback: () async {
      rolledBack = true;
      setActiveScriptShellPack(rootDirectory: root, activePackId: null);
    },
  );
  await Future<void>.delayed(const Duration(milliseconds: 180));
  _expect(rolledBack, 'timeout triggers rollback');
  final afterRollback = discoverScriptPacks(root);
  final revertedMeta = afterRollback.packs.firstWhere((p) => p.id == clone.packId);
  _expect(
    revertedMeta.active == false,
    'rollback clears active=false on disk across restart',
  );
  ctrl.dispose();
}

void _testClonerFidelityAppearancePatchAndBarEdge(Directory tmp) {
  final root = Directory('${tmp.path}/cloner_test')..createSync();
  final baseWithActions = caelestiaShellManifest.copyWith(
    appearance: const <String, Object?>{
      'accentHex': '#FF5588',
      'cornerScale': 1.2,
    },
    surfaces: <ShellSurfaceSpec>[
      ...caelestiaShellManifest.surfaces,
      ShellSurfaceSpec(
        id: 'extra_btn_surf',
        role: ShellSurfaceRole.desktopLayer,
        root: const KitModNode(
          id: 'lock_btn',
          kind: KitModNodeKind.button,
          onTap: KitModAction(envelope: ShellActionEnvelope(id: 'power.lock')),
        ),
      ),
    ],
  );

  final clone = cloneManifestToScriptPack(
    rootDirectory: root,
    manifest: baseWithActions,
    targetId: 'cloned_caelestia',
  );
  final pkg = jsonDecode(
    File('${clone.directoryPath}/package.json').readAsStringSync(),
  ) as Map;
  final perms = (pkg['permissions'] as List).cast<String>();
  _expect(
    perms.contains('power.lock'),
    'cloner computes and emits required permissions (got $perms)',
  );

  final surfacesJsonRaw =
      File('${clone.directoryPath}/surfaces.json').readAsStringSync();
  final surfacesJson = jsonDecode(surfacesJsonRaw);
  final indexJs = File('${clone.directoryPath}/index.js').readAsStringSync();
  _expect(
    surfacesJson is Map &&
        surfacesJson['appearance'] is Map &&
        (surfacesJson['appearance'] as Map)['accentHex'] == '#FF5588' &&
        surfacesJson['settingsBlueprint'] is Map &&
        (surfacesJson['settingsBlueprint'] as Map).isNotEmpty &&
        indexJs.contains("require('./surfaces.json')") &&
        indexJs.contains('appearance: pack.appearance') &&
        indexJs.contains('settingsBlueprint: pack.settingsBlueprint'),
    'cloner exports appearance & settingsBlueprint in surfaces.json and passes them in index.js',
  );

  // Incremental patch must NOT drop appearance.
  final pack = ScriptPackMeta(
    id: 'cloned_caelestia',
    name: 'Cloned',
    zhName: 'Cloned',
    mode: ScriptPackMode.shell,
    directoryPath: clone.directoryPath,
    entryFilePath: '${clone.directoryPath}/index.js',
    permissions: perms.toSet(),
  );
  final first = validateScriptShellManifest(
    rawOutput: baseWithActions.toJson(),
    pack: pack,
    settingsSchema: const [],
    resolveFallback: (_) => macShellManifest,
    grantedPermissions: perms.toSet(),
  );
  _expect(
    first.manifest?.appearance['accentHex'] == '#FF5588',
    'initial validation preserves appearance',
  );
  final updatedRaw = <String, Object?>{
    ...baseWithActions.toJson(),
    'appearance': const <String, Object?>{'accentHex': '#00CC99'},
  };
  final patched = validateScriptShellManifest(
    rawOutput: updatedRaw,
    pack: pack,
    settingsSchema: const [],
    resolveFallback: (_) => macShellManifest,
    grantedPermissions: perms.toSet(),
    previous: first.manifest,
  );
  _expect(
    patched.manifest?.appearance['accentHex'] == '#00CC99',
    'incremental patch preserves updated appearance instead of dropping it',
  );

  // bar.strip edge placement resolution.
  _expect(
    resolvePrimaryBarEdge(
          surfaceEdge: ShellSurfaceEdge.left,
          isPrimaryBar: true,
          isOverrideActive: true,
          configuredEdge: ShellSurfaceEdge.top,
          hostEdge: ShellSurfaceEdge.top,
          hostHidden: false,
        ) ==
        ShellSurfaceEdge.left,
    'active JS override bar.strip honors left placement edge',
  );
  _expect(
    resolvePrimaryBarEdge(
          surfaceEdge: ShellSurfaceEdge.bottom,
          isPrimaryBar: false,
          isOverrideActive: false,
          configuredEdge: ShellSurfaceEdge.top,
          hostEdge: ShellSurfaceEdge.top,
          hostHidden: false,
        ) ==
        ShellSurfaceEdge.bottom,
    'secondary bar.strip honors its own bottom edge',
  );
  _expect(
    resolvePrimaryBarEdge(
          surfaceEdge: ShellSurfaceEdge.top,
          isPrimaryBar: true,
          isOverrideActive: false,
          configuredEdge: null,
          hostEdge: ShellSurfaceEdge.top,
          hostHidden: false,
        ) ==
        ShellSurfaceEdge.top,
    'mac baseline stays top edge',
  );
}

void _testSvgArcsInheritanceAndFileUri() {
  // 1. W3C elliptical arc A/a + compressed flag notation `a5 5 0 0110 0`.
  final ops = parseSvgPathOps('M 0 10 A 10 10 0 0 1 20 10 a 5 5 0 0110 0');
  final cubics = ops.where((o) => o.kind == SvgPathOpKind.cubicTo).toList();
  _expect(
    cubics.length >= 3,
    'A and compressed-flag a commands emit cubic Bezier segments',
  );
  // Semicircle from (0,10) to (20,10) with r=10 sweep=1 passes through (10,0).
  final midCubic = cubics.first;
  _expect(
    (midCubic.args[4] - 10.0).abs() < 0.05 &&
        (midCubic.args[5] - 0.0).abs() < 0.05,
    'semicircle arc midpoint hits top apex (10, 0), got (${midCubic.args[4]}, ${midCubic.args[5]})',
  );
  // Final endpoint after relative `a 5 5 0 0110 0` is (30, 10).
  final lastCubic = cubics.last;
  _expect(
    (lastCubic.args[4] - 30.0).abs() < 0.05 &&
        (lastCubic.args[5] - 10.0).abs() < 0.05,
    'relative arc ends at (30, 10)',
  );

  // 2. Lucide-style `<svg>` & `<g>` presentation attribute inheritance.
  const lucideSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"
     fill="none" stroke="currentColor" stroke-width="2"
     stroke-linecap="round" stroke-linejoin="round">
  <g opacity="0.5">
    <path d="M5 12h14"/>
    <path style="fill:#ff0000;fill-opacity:0.4;stroke:none" d="M12 5v14"/>
  </g>
</svg>
''';
  final tree = ParsedSvgTree.parse(lucideSvg);
  _expect(tree != null && tree.shapes.length == 2, 'parses 2 shapes');
  final s0 = tree!.shapes[0];
  _expect(
    s0.fillArgb == null &&
        !s0.useCurrentColorFill &&
        s0.useCurrentColorStroke &&
        s0.strokeWidth == 2.0 &&
        s0.strokeLineCap == 'round' &&
        s0.strokeLineJoin == 'round' &&
        (s0.opacity - 0.5).abs() < 1e-6,
    'first path inherits fill=none, stroke=currentColor, stroke-width=2, group opacity=0.5',
  );
  final s1 = tree.shapes[1];
  _expect(
    s1.fillArgb == 0xffff0000 &&
        s1.strokeArgb == null &&
        !s1.useCurrentColorStroke &&
        (s1.fillOpacity - 0.4).abs() < 1e-6,
    'second path inline style overrides fill, fill-opacity, and stroke',
  );

  // 3. file:// URI stripping.
  _expect(
    normalizeSvgFilePath('file:///tmp/my%20icon.svg') == '/tmp/my icon.svg',
    'strips file:// and decodes URI path',
  );
}

Future<void> _testHttpStreamPostAndSsrfGuards() async {
  // 1. Safe URI validator checks.
  _expect(
    ScriptPermissionsStore.knownPermissions.contains('network.localhost'),
    'network.localhost registered in ScriptPermissionsStore.knownPermissions',
  );
  for (final blocked in const <String>[
    'http://169.254.169.254/latest/meta-data/',
    'http://169.254.12.34/secret',
    'http://[fd00:ec2::254]/latest/meta-data/',
    'http://metadata.google.internal/computeMetadata/v1/',
    'http://[fe80::1]/',
    'http://[::ffff:169.254.169.254]/',
  ]) {
    final res = validateScriptHttpUri(
      Uri.parse(blocked),
      permissions: const <String>{'network.http', 'network.localhost', '*'},
    );
    _expect(!res.allowed, 'MUST always block metadata/link-local $blocked');
  }
  for (final loop in const <String>[
    'http://localhost:11434/api/chat',
    'http://127.0.0.1:8080/stream',
    'http://127.1.2.3/foo',
    'http://[::1]:8080/stream',
    'http://0.0.0.0:8080/',
  ]) {
    final withoutPerm = validateScriptHttpUri(
      Uri.parse(loop),
      permissions: const <String>{'network.http'},
    );
    _expect(
      !withoutPerm.allowed &&
          (withoutPerm.reason?.contains('network.localhost') ?? false),
      'loopback $loop blocked without network.localhost',
    );
    final withPerm = validateScriptHttpUri(
      Uri.parse(loop),
      permissions: const <String>{'network.http', 'network.localhost'},
    );
    _expect(withPerm.allowed, 'loopback $loop allowed with network.localhost');
  }

  // 2. Real POST SSE stream & redirect SSRF hop rejection.
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  var receivedMethod = '';
  var receivedAuth = '';
  var receivedBody = '';
  server.listen((HttpRequest req) async {
    if (req.uri.path == '/chat/stream') {
      receivedMethod = req.method;
      receivedAuth = req.headers.value('authorization') ?? '';
      receivedBody = await utf8.decoder.bind(req).join();
      req.response.headers.set('content-type', 'text/event-stream');
      req.response.write('event: token\ndata: {"delta":"hi"}\n\n');
      await req.response.flush();
      await req.response.close();
      return;
    }
    if (req.uri.path == '/ssrf-redirect') {
      req.response.statusCode = 302;
      req.response.headers.set(
        HttpHeaders.locationHeader,
        'http://169.254.169.254/latest/meta-data/',
      );
      await req.response.close();
      return;
    }
    if (req.uri.path.startsWith('/loop/')) {
      final n = int.tryParse(req.uri.path.substring(6)) ?? 0;
      req.response.statusCode = 302;
      req.response.headers.set(HttpHeaders.locationHeader, '/loop/${n + 1}');
      await req.response.close();
      return;
    }
    req.response.statusCode = 404;
    await req.response.close();
  });

  try {
    final registry = <String, Map<String, ScriptHttpStreamHandle>>{};
    final gotEvent = Completer<Map<String, Object?>>();
    final gotClose = Completer<void>();
    await startScriptHttpStream(
      packId: 'ai_pack',
      req: <String, Object?>{
        'id': 's_post',
        'url': 'http://127.0.0.1:${server.port}/chat/stream',
        'method': 'POST',
        'headers': const <String, Object?>{
          'Authorization': 'Bearer demo-key',
          'Content-Type': 'application/json',
        },
        'body': '{"model":"llama3","stream":true}',
        'onEventCallbackId': 'ev',
        'onErrorCallbackId': 'err',
        'onCloseCallbackId': 'cls',
      },
      permissions: const <String>{'network.http', 'network.localhost'},
      registry: registry,
      isDisposed: () => false,
      onHostEvent: (_, ev) {
        if (ev['callbackId'] == 'ev' && !gotEvent.isCompleted) {
          gotEvent.complete(ev);
        } else if (ev['callbackId'] == 'cls' && !gotClose.isCompleted) {
          gotClose.complete();
        }
      },
      onDiagnostic: (_, _) {},
    );
    final frameEv = await gotEvent.future.timeout(const Duration(seconds: 3));
    await gotClose.future.timeout(const Duration(seconds: 3));
    final args = frameEv['args'] as List;
    final frame = args.first as Map;
    _expect(
      receivedMethod == 'POST' &&
          receivedAuth == 'Bearer demo-key' &&
          receivedBody.contains('"llama3"') &&
          frame['event'] == 'token' &&
          frame['data'] == '{"delta":"hi"}',
      'POST SSE sends method/headers/body and receives frames',
    );

    // Redirect SSRF hop rejected on http.stream!
    final ssrfErr = Completer<String>();
    await startScriptHttpStream(
      packId: 'ai_pack',
      req: <String, Object?>{
        'id': 's_ssrf',
        'url': 'http://127.0.0.1:${server.port}/ssrf-redirect',
        'onEventCallbackId': 'ev',
        'onErrorCallbackId': 'err',
      },
      permissions: const <String>{'network.http', 'network.localhost'},
      registry: registry,
      isDisposed: () => false,
      onHostEvent: (_, ev) {
        if (ev['callbackId'] == 'err' && !ssrfErr.isCompleted) {
          ssrfErr.complete((ev['args'] as List).first.toString());
        }
      },
      onDiagnostic: (_, _) {},
    );
    final errMsg = await ssrfErr.future.timeout(const Duration(seconds: 3));
    _expect(
      errMsg.toLowerCase().contains('blocked') ||
          errMsg.toLowerCase().contains('metadata'),
      'redirect to 169.254.169.254 rejected on http.stream (got "$errMsg")',
    );

    // Redirect SSRF hop rejected on http.fetch!
    final fetchErr = Completer<Map<String, Object?>>();
    await executeScriptHttpFetch(
      packId: 'ai_pack',
      req: <String, Object?>{
        'promiseId': 'p_ssrf',
        'url': 'http://127.0.0.1:${server.port}/ssrf-redirect',
      },
      permissions: const <String>{'network.http', 'network.localhost'},
      isDisposed: () => false,
      onHostEvent: (_, ev) {
        if (!fetchErr.isCompleted) fetchErr.complete(ev);
      },
      onDiagnostic: (_, _) {},
    );
    final fetchRes = await fetchErr.future.timeout(const Duration(seconds: 3));
    _expect(
      fetchRes['ok'] == false &&
          fetchRes['error'].toString().toLowerCase().contains('blocked'),
      'redirect to 169.254.169.254 rejected on http.fetch (got $fetchRes)',
    );

    // Too many redirects (>5 hops) rejected cleanly on http.stream!
    final loopErr = Completer<String>();
    await startScriptHttpStream(
      packId: 'ai_pack',
      req: <String, Object?>{
        'id': 's_loop',
        'url': 'http://127.0.0.1:${server.port}/loop/0',
        'onEventCallbackId': 'ev',
        'onErrorCallbackId': 'err',
      },
      permissions: const <String>{'network.http', 'network.localhost'},
      registry: registry,
      isDisposed: () => false,
      onHostEvent: (_, ev) {
        if (ev['callbackId'] == 'err' && !loopErr.isCompleted) {
          loopErr.complete((ev['args'] as List).first.toString());
        }
      },
      onDiagnostic: (_, _) {},
    );
    final loopMsg = await loopErr.future.timeout(const Duration(seconds: 3));
    _expect(
      loopMsg.contains('redirect limit (5)'),
      'exceeding 5 redirects fails cleanly (got "$loopMsg")',
    );
  } finally {
    await server.close(force: true);
  }
}

Future<void> main() async {
  final tmp = Directory.systemTemp.createTempSync('denial_4d1_c1_');
  try {
    _testSandboxActionSanitization();
    await _testPermissionRevocationKillsHandlesAndUpdatesUi(tmp);
    _testDashTabsManifestsAndWidgetOnlyValidation();
    await _testTryOnPersistenceAcrossRestart(tmp);
    _testClonerFidelityAppearancePatchAndBarEdge(tmp);
    _testSvgArcsInheritanceAndFileUri();
    await _testHttpStreamPostAndSsrfGuards();
    stdout.writeln('stage4d1_commit1_test: ALL PASSED');
  } finally {
    tmp.deleteSync(recursive: true);
  }
}
