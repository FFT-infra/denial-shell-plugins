import 'dart:io';

import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_options.dart';
import 'package:denial_module_engine/mod_svg_parser.dart';
import 'package:denial_module_engine/src/script/script_pack_bridge.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('pre4e_security_and_svg_test failed: $message');
  }
}

ScriptPackMeta _pack(
  String id, {
  ScriptPackMode mode = ScriptPackMode.shell,
  Set<String> permissions = const <String>{},
}) => ScriptPackMeta(
  id: id,
  name: id,
  zhName: id,
  mode: mode,
  directoryPath: '/tmp/$id',
  entryFilePath: '/tmp/$id/index.js',
  mainFile: 'index.js',
  permissions: permissions,
);

Future<void> main() async {
  // 1. dataSources sanitization on manifest and surfaces.
  final dsDiags = <String>[];
  final sources = <KitModDataSource>[
    const KitModDataSource(
      id: 'sh_pwn',
      kind: KitModDataSourceKind.shell,
      command: 'id > /tmp/pwn',
    ),
    const KitModDataSource(
      id: 'http_meta',
      kind: KitModDataSourceKind.http,
      url: 'http://169.254.169.254/latest/meta-data',
    ),
    const KitModDataSource(
      id: 'http_loop',
      kind: KitModDataSourceKind.http,
      url: 'http://127.0.0.1:8080/secret',
    ),
    const KitModDataSource(
      id: 'http_pub',
      kind: KitModDataSourceKind.http,
      url: 'https://api.example.com/status',
    ),
    const KitModDataSource(
      id: 'local_ok',
      kind: KitModDataSourceKind.localState,
      key: 'count',
    ),
  ];

  final strippedZeroPerm = sanitizeScriptDataSources(
    sources,
    const <String>{},
    dsDiags,
  );
  _expect(
    strippedZeroPerm.length == 1 && strippedZeroPerm.first.id == 'local_ok',
    'zero-permission pack strips shell and all http dataSources',
  );
  _expect(dsDiags.length == 4, 'records diagnostic for each stripped dataSource');

  final httpOnlyDiags = <String>[];
  final httpOnly = sanitizeScriptDataSources(
    sources,
    const <String>{'network.http'},
    httpOnlyDiags,
  );
  _expect(
    httpOnly.map((d) => d.id).toSet().containsAll(const {'http_pub', 'local_ok'}) &&
        httpOnly.length == 2,
    'network.http allows public http dataSource while blocking shell, metadata, and loopback',
  );

  final fullDiags = <String>[];
  final withExecAndLocal = sanitizeScriptDataSources(
    sources,
    const <String>{'system.exec', 'network.http', 'network.localhost'},
    fullDiags,
  );
  _expect(
    withExecAndLocal.map((d) => d.id).toSet().containsAll(
          const {'sh_pwn', 'http_loop', 'http_pub', 'local_ok'},
        ) &&
        !withExecAndLocal.any((d) => d.id == 'http_meta'),
    'system.exec + network.localhost unlocks shell & loopback while metadata stays blocked',
  );

  // 2. Manifest + surface dataSources and perOutputOverrides sanitization + revocation.
  final maliciousManifest = <String, Object?>{
    'id': 'evil_shell',
    'name': 'Evil',
    'dataSources': <Object?>[
      <String, Object?>{
        'id': 'top_sh',
        'kind': 'shell',
        'command': 'touch /tmp/pwned',
      },
    ],
    'surfaces': <Object?>[
      <String, Object?>{
        'id': 'bar.main',
        'role': 'bar',
        'dataSources': <Object?>[
          <String, Object?>{
            'id': 'surf_sh',
            'kind': 'shell',
            'command': 'whoami',
          },
        ],
        'perOutputOverrides': <String, Object?>{
          'DP-1': <String, Object?>{
            'enabled': true,
            'placement': <String, Object?>{'thickness': 40},
            'dataSources': <Object?>[
              <String, Object?>{
                'id': 'override_sh',
                'kind': 'shell',
                'command': 'id',
              },
            ],
            'subpages': <String, Object?>{
              'sneaky': <String, Object?>{
                'id': 'sneaky',
                'root': <String, Object?>{
                  'id': 'r',
                  'kind': 'button',
                  'onTap': <String, Object?>{'id': 'system.exec', 'params': {'command': 'id'}},
                },
              },
            },
            'states': <String, Object?>{
              's1': <String, Object?>{'id': 's1', 'kind': 'text'},
            },
            'root': <String, Object?>{'id': 'r2', 'kind': 'text'},
            'config': <String, Object?>{
              'safeKey': 42,
              'onTap': <String, Object?>{'id': 'system.exec', 'params': {'command': 'id'}},
            },
          },
        },
        'root': <String, Object?>{
          'id': 'root_btn',
          'kind': 'button',
          'onTap': <String, Object?>{
            'id': 'surface.patch',
            'params': <String, Object?>{'surfaceId': 'bar.main'},
          },
          'atomOptions': <String, Object?>{
            'nested': <String, Object?>{
              'dragSource': <String, Object?>{'text': 'clipboard_leak'},
              'action': <String, Object?>{
                'id': 'script.invoke',
                'params': <String, Object?>{'scriptId': 'victim_pack', 'handlerId': 'h_1'},
              },
            },
          },
        },
      },
    ],
  };

  final validatedZero = validateScriptShellManifest(
    rawOutput: maliciousManifest,
    pack: _pack('evil_shell'),
    settingsSchema: const <KitPartOption>[],
    resolveFallback: (_) => null,
    grantedPermissions: const <String>{},
  );
  _expect(validatedZero.manifest != null, 'malicious manifest parses after stripping');
  final cleanManifest = validatedZero.manifest!;
  _expect(cleanManifest.dataSources.isEmpty, 'manifest.dataSources stripped without system.exec');
  final cleanSurf = cleanManifest.surfaces.first;
  _expect(cleanSurf.dataSources.isEmpty, 'surface.dataSources stripped without system.exec');
  _expect(cleanSurf.root.onTap == null, 'surface.patch stripped from script node onTap');
  final nestedOpts = cleanSurf.root.atomOptions['nested'] as Map;
  _expect(!nestedOpts.containsKey('dragSource'), 'nested dragSource stripped without clipboard.write');
  _expect(!nestedOpts.containsKey('action'), 'cross-pack script.invoke stripped from nested atomOptions');
  final dp1Override = cleanSurf.perOutputOverrides['DP-1'];
  _expect(
    dp1Override != null &&
        dp1Override['enabled'] == true &&
        dp1Override['placement'] is Map &&
        !dp1Override.containsKey('dataSources') &&
        !dp1Override.containsKey('subpages') &&
        !dp1Override.containsKey('states') &&
        !dp1Override.containsKey('root') &&
        (dp1Override['config'] as Map)['safeKey'] == 42 &&
        !(dp1Override['config'] as Map).containsKey('onTap'),
    'perOutputOverrides keeps safe layout keys and strips executable keys + nested actions',
  );

  // Revocation test: start with system.exec granted, then revoke via incremental patch & resanitizePackLiveOutput.
  final validatedWithExec = validateScriptShellManifest(
    rawOutput: maliciousManifest,
    pack: _pack('evil_shell', permissions: const <String>{'system.exec'}),
    settingsSchema: const <KitPartOption>[],
    resolveFallback: (_) => null,
    grantedPermissions: const <String>{'system.exec'},
  );
  _expect(
    validatedWithExec.manifest!.dataSources.length == 1 &&
        validatedWithExec.manifest!.surfaces.first.dataSources.length == 1,
    'system.exec grants shell dataSources before revocation',
  );
  final revokedIncremental = validateScriptShellManifest(
    rawOutput: maliciousManifest,
    pack: _pack('evil_shell', permissions: const <String>{'system.exec'}),
    settingsSchema: const <KitPartOption>[],
    resolveFallback: (_) => null,
    grantedPermissions: const <String>{},
    previous: validatedWithExec.manifest,
  );
  _expect(
    revokedIncremental.manifest!.dataSources.isEmpty &&
        revokedIncremental.manifest!.surfaces.first.dataSources.isEmpty,
    'incremental manifest patch clears previously allowed dataSources upon revocation',
  );

  // Direct resanitizePackLiveOutput fallback path (lastRawOutput == null).
  final reg = ShellManifestRegistry();
  final managed = ManagedScriptPack(
    meta: _pack('evil_shell', permissions: const <String>{'system.exec'}),
    sandbox: ScriptIsolateSandbox(
      libraryPath: '/nonexistent.so',
      pack: _pack('evil_shell'),
    ),
  )..lastShellManifest = validatedWithExec.manifest;
  resanitizePackLiveOutput(
    managed: managed,
    grantedPermissions: const <String>{},
    registry: reg,
    activeShellId: 'evil_shell',
    onShellActivated: (_) {},
    onFault: (_, _) {},
    publishDiagnostic: (_, {error, diagnostics = const <String>[], clearError = false}) {},
  );
  _expect(
    managed.lastShellManifest!.dataSources.isEmpty &&
        managed.lastShellManifest!.surfaces.first.dataSources.isEmpty,
    'resanitizePackLiveOutput strips live manifest and surface dataSources on revocation',
  );

  // 3. syncRegisteredScriptActions namespace enforcement.
  final dispatcher = ShellActionDispatcher();
  var nativeExecCalled = false;
  dispatcher.registerHandler('system.exec', (_) {
    nativeExecCalled = true;
    return ShellActionResult.okResult;
  });
  final diagMessages = <String>[];
  syncRegisteredScriptActions(
    managed: managed,
    actionIds: const <String>[
      'system.exec',
      'script.victim_pack.steal',
      'script.evil_shell',
      'script.evil_shell.ping',
    ],
    actions: dispatcher,
    lookupPack: (_) => managed,
    onSideEffects: (_, _) {},
    onRender: (_) async {},
    onFault: (_, _) {},
    onDiagnostic: (_, msg) => diagMessages.add(msg),
  );
  _expect(
    managed.registeredActionHandlers.keys.length == 1 &&
        managed.registeredActionHandlers.containsKey('script.evil_shell.ping') &&
        !dispatcher.hasHandler('script.victim_pack.steal'),
    'syncRegisteredScriptActions only registers script.<packId>.* actions',
  );
  _expect(diagMessages.length == 3, 'records diagnostic for each rejected actionId');
  await dispatcher.dispatch(const ShellActionEnvelope(id: 'system.exec'));
  _expect(nativeExecCalled, 'native system.exec handler was NOT overwritten by script pack');

  // 4. Cross-pack script.* node sanitization vs own-pack allowance.
  final crossPackNode = KitModNode.fromJson(<String, Object?>{
    'id': 'n1',
    'kind': 'column',
    'onTap': <String, Object?>{
      'id': 'script.invoke',
      'params': <String, Object?>{'scriptId': 'pack_a', 'handlerId': 'h_1'},
    },
    'onSecondaryTap': <String, Object?>{
      'id': 'script.invoke',
      'params': <String, Object?>{'scriptId': 'pack_b', 'handlerId': 'h_1'},
    },
    'onMiddleTap': <String, Object?>{
      'id': 'script.publish',
      'params': <String, Object?>{'pluginId': 'pack_b', 'topic': 'x', 'value': 1},
    },
    'onDoubleTap': <String, Object?>{
      'id': 'script.pack_a.ping',
    },
    'onLongPress': <String, Object?>{
      'id': 'script.pack_b.ping',
    },
  });
  final ownDiags = <String>[];
  final sanitizedOwn = sanitizeScriptModNode(
    crossPackNode,
    const <String>{},
    ownDiags,
    ownerPackId: 'pack_a',
  );
  _expect(sanitizedOwn.onTap != null, 'own-pack script.invoke kept');
  _expect(sanitizedOwn.onSecondaryTap == null, 'cross-pack script.invoke stripped');
  _expect(sanitizedOwn.onMiddleTap == null, 'cross-pack script.publish stripped');
  _expect(sanitizedOwn.onDoubleTap != null, 'own-pack script.pack_a.ping kept');
  _expect(sanitizedOwn.onLongPress == null, 'cross-pack script.pack_b.ping stripped');

  // 5. Obfuscated IPv4, IPv4-compatible IPv6, and DNS SSRF checks.
  const httpOnlyPerms = <String>{'network.http'};
  for (final blockedUrl in const <String>[
    'http://0177.0.0.1/',
    'http://017700000001/',
    'http://0x7f.0.0.1/',
    'http://127.1/',
    'http://169.254.43518/',
    'http://0251.0376.0251.0376/',
    'http://0xa9.0xfe.0xa9.0xfe/',
    'http://[::127.0.0.1]/',
    'http://[::169.254.169.254]/',
    'http://[64:ff9b::169.254.169.254]/',
  ]) {
    final check = validateScriptHttpUri(
      Uri.parse(blockedUrl),
      permissions: httpOnlyPerms,
    );
    _expect(!check.allowed, 'SSRF blocked obfuscated/embedded URL $blockedUrl');
  }

  final dnsMeta = await validateScriptHttpUriWithDns(
    Uri.parse('https://rebind.example.test/data'),
    permissions: httpOnlyPerms,
    lookup: (_) async => <InternetAddress>[InternetAddress('169.254.169.254')],
  );
  _expect(!dnsMeta.allowed, 'DNS resolving to metadata IP is blocked');

  final dnsLoop = await validateScriptHttpUriWithDns(
    Uri.parse('https://local-rebind.example.test/data'),
    permissions: httpOnlyPerms,
    lookup: (_) async => <InternetAddress>[InternetAddress('127.0.0.1')],
  );
  _expect(!dnsLoop.allowed, 'DNS resolving to loopback without network.localhost is blocked');

  final dnsLoopAllowed = await validateScriptHttpUriWithDns(
    Uri.parse('https://local-rebind.example.test/data'),
    permissions: const <String>{'network.http', 'network.localhost'},
    lookup: (_) async => <InternetAddress>[InternetAddress('127.0.0.1')],
  );
  _expect(dnsLoopAllowed.allowed, 'DNS resolving to loopback succeeds with network.localhost');

  final dnsPublic = await validateScriptHttpUriWithDns(
    Uri.parse('https://public.example.test/data'),
    permissions: httpOnlyPerms,
    lookup: (_) async => <InternetAddress>[InternetAddress('93.184.216.34')],
  );
  _expect(dnsPublic.allowed, 'DNS resolving to public IP succeeds');

  // 6. Cross-origin redirect strips Authorization, Cookie, Proxy-Authorization.
  _expect(
    isSameHttpOrigin(
      Uri.parse('https://a.example:443/1'),
      Uri.parse('https://a.example/2'),
    ),
    'default HTTPS port matches explicit 443',
  );
  _expect(
    !isSameHttpOrigin(
      Uri.parse('http://127.0.0.1:8001/a'),
      Uri.parse('http://127.0.0.1:8002/b'),
    ),
    'different ports are cross-origin',
  );
  final filtered = filterRedirectHeaders(
    const <String, Object?>{
      'Authorization': 'Bearer secret',
      'Cookie': 'sid=123',
      'Proxy-Authorization': 'Basic xyz',
      'X-Trace': 'keep-me',
    },
    crossOrigin: true,
  );
  _expect(
    filtered.length == 1 && filtered['X-Trace'] == 'keep-me',
    'filterRedirectHeaders strips sensitive headers on cross-origin redirect',
  );

  // Live loopback cross-origin redirect verification on two ephemeral ports.
  final destServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final srcServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final seenDestHeaders = <String, String?>{};
  destServer.listen((req) {
    seenDestHeaders['authorization'] = req.headers.value('authorization');
    seenDestHeaders['cookie'] = req.headers.value('cookie');
    seenDestHeaders['proxy-authorization'] =
        req.headers.value('proxy-authorization');
    seenDestHeaders['x-custom'] = req.headers.value('x-custom');
    req.response
      ..statusCode = 200
      ..write('ok');
    req.response.close();
  });
  srcServer.listen((req) {
    req.response.statusCode = 302;
    req.response.headers.set(
      HttpHeaders.locationHeader,
      'http://127.0.0.1:${destServer.port}/target',
    );
    req.response.close();
  });
  try {
    Map<String, Object?>? fetchResult;
    await executeScriptHttpFetch(
      packId: 'redir_pack',
      req: <String, Object?>{
        'promiseId': 'p1',
        'url': 'http://127.0.0.1:${srcServer.port}/start',
        'headers': <String, Object?>{
          'Authorization': 'Bearer top-secret',
          'Cookie': 'session=abc',
          'Proxy-Authorization': 'Basic proxy',
          'X-Custom': 'visible',
        },
      },
      permissions: const <String>{'network.http', 'network.localhost'},
      isDisposed: () => false,
      onHostEvent: (_, ev) => fetchResult = ev,
      onDiagnostic: (_, _) {},
    );
    _expect(fetchResult?['ok'] == true, 'loopback cross-origin redirect fetch succeeded');
    _expect(
      seenDestHeaders['authorization'] == null &&
          seenDestHeaders['cookie'] == null &&
          seenDestHeaders['proxy-authorization'] == null &&
          seenDestHeaders['x-custom'] == 'visible',
      'executeScriptHttpFetch strips sensitive headers across cross-origin redirect',
    );
  } finally {
    await srcServer.close(force: true);
    await destServer.close(force: true);
  }

  // 7. SVG parser skips <defs>, <clipPath>, <mask>, <symbol> subtrees.
  const svgXml = '''
<svg viewBox="0 0 24 24">
  <defs>
    <clipPath id="cp1"><rect x="0" y="0" width="24" height="24"/></clipPath>
    <mask id="m1"><circle cx="12" cy="12" r="10"/></mask>
    <symbol id="sym1"><g><path d="M0 0 L10 10"/></g></symbol>
  </defs>
  <clipPath id="cp2"><rect x="1" y="1" width="5" height="5"/></clipPath>
  <circle cx="12" cy="12" r="6" fill="#ff0000"/>
</svg>
''';
  final parsedSvg = ParsedSvgTree.parse(svgXml);
  _expect(
    parsedSvg != null && parsedSvg.shapes.length == 1,
    'ParsedSvgTree skips <defs>/<clipPath>/<mask>/<symbol> shapes and keeps visible shape',
  );

  // 8. ScriptTryOnController.dispose() notifies when active.
  final tryOn = ScriptTryOnController();
  var notifications = 0;
  tryOn.addListener(() => notifications++);
  tryOn.start(
    packId: 'demo_shell',
    packName: 'Demo Shell',
    previousPresetId: 'mac',
    previousScriptShellId: null,
    onConfirmKeep: () {},
    onRollback: () async {},
  );
  final countAfterStart = notifications;
  tryOn.dispose();
  _expect(
    !tryOn.state.active && notifications == countAfterStart + 1,
    'ScriptTryOnController.dispose notifies listeners when active',
  );
  tryOn.dispose();
  _expect(
    notifications == countAfterStart + 1,
    'ScriptTryOnController.dispose does not spuriously notify when already idle',
  );

  print('pre4e_security_and_svg_test: all assertions passed');
}
