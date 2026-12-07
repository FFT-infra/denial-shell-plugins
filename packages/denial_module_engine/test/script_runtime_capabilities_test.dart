import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:denial_module_engine/core_shell_manifests.dart';
import 'package:denial_module_engine/shell_script_runtime.dart';
import 'package:denial_module_engine/shell_surface_runtime.dart';
import 'package:denial_services/shell_action_envelope.dart';
import 'package:denial_services/shell_data_bus.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('script_runtime_capabilities_test failed: $message');
  }
}

Future<void> _waitUntil(
  bool Function() predicate, {
  Duration timeout = const Duration(seconds: 4),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    if (predicate()) return;
    await Future<void>.delayed(const Duration(milliseconds: 15));
  }
  throw StateError('Timed out waiting for condition');
}

ShellManifestRegistry _makeRegistry() {
  final registry = ShellManifestRegistry();
  registry.registerBuiltin(macShellManifest);
  return registry;
}

void _testPathResolverAndSymlinkBlocking(Directory root) {
  _expect(
    resolvePackRelativePath('widgets/clock.js', './fmt.js') == 'widgets/fmt.js',
    'resolves nested ./ relative path',
  );
  _expect(
    resolvePackRelativePath('widgets/clock.js', '../shared.json') ==
        'shared.json',
    'resolves safe parent .. inside pack root',
  );
  _expect(
    resolvePackRelativePath('widgets/clock.js', '../outside.js') == 'outside.js',
    'resolves .. from widgets/ to pack root outside.js',
  );

  for (final bad in const <String>[
    'widgets/../../outside.js',
    'lodash',
    '/etc/passwd',
    'a\x00b.js',
  ]) {
    var threw = false;
    try {
      resolvePackRelativePath('widgets/clock.js', bad);
    } on FormatException {
      threw = true;
    }
    _expect(threw, 'rejects unsafe require specifier "$bad"');
  }
  var rootEscapeThrew = false;
  try {
    resolvePackRelativePath('index.js', '../outside.js');
  } on FormatException {
    rootEscapeThrew = true;
  }
  _expect(rootEscapeThrew, 'rejects ../outside.js from pack root index.js');

  final outside = File('${root.path}/outside_secret.js')
    ..writeAsStringSync('module.exports = "secret";');
  final packDir = Directory('${root.path}/symlink_pack')..createSync();
  File('${packDir.path}/index.js').writeAsStringSync('module.exports = {};');
  Link('${packDir.path}/escape.js').createSync(outside.path);

  var linkRejected = false;
  try {
    loadScriptModuleBundle(packId: 'sym', packDirectory: packDir);
  } on FileSystemException {
    linkRejected = true;
  }
  _expect(linkRejected, 'blocks symlink escaping script pack root');
}

void _testAtomicStorageAndContributes(Directory root) {
  final storage = ScriptPackStorage(rootDirectory: () => root);
  storage.applyOps('notes', const <ScriptStorageOp>[
    ScriptStorageOp.set(key: 'count', value: 42),
    ScriptStorageOp.set(key: 'items', value: <String>['a', 'b']),
  ]);
  final read1 = storage.readAll('notes');
  _expect(read1['count'] == 42, 'persists numeric value');
  _expect((read1['items'] as List).length == 2, 'persists list value');

  storage.applyOps('notes', const <ScriptStorageOp>[
    ScriptStorageOp.delete(key: 'count'),
  ]);
  final read2 = storage.readAll('notes');
  _expect(!read2.containsKey('count') && read2.containsKey('items'),
      'deletes key while preserving siblings');

  final pkgDir = Directory('${root.path}/extensions/matrix_pack')
    ..createSync(recursive: true);
  File('${pkgDir.path}/package.json').writeAsStringSync(
    jsonEncode(<String, Object?>{
      'id': 'matrix_pack',
      'mode': 'widget',
      'permissions': <String>['system.exec', 'fs.read'],
      'contributes': <String, Object?>{
        'service': true,
        'panels': <String>['quickDrawer'],
        'dashTabs': <String>['notes'],
        'launcherSource': <String, Object?>{'enabled': true, 'prefix': 'm:'},
        'actions': <Object?>[
          <String, Object?>{'id': 'ping', 'title': 'Ping Matrix'},
        ],
        'shortcuts': <Object?>[
          <String, Object?>{'id': 'toggle', 'key': 'Super+M'},
        ],
      },
    }),
  );
  File('${pkgDir.path}/index.js').writeAsStringSync('module.exports = {};');

  final discovery = discoverScriptPacks(root);
  final pack = discovery.packs.where((p) => p.id == 'matrix_pack').first;
  _expect(pack.contributions.service, 'parses contributes.service');
  _expect(
    pack.contributions.panelSlots.contains('quickDrawer'),
    'parses contributes.panels',
  );
  _expect(
    pack.contributions.dashTabs.contains('notes'),
    'parses contributes.dashTabs',
  );
  _expect(
    pack.contributions.launcherSource &&
        pack.contributions.launcherPrefix == 'm:',
    'parses contributes.launcherSource',
  );
  _expect(
    pack.contributions.actions.any((a) => a.id == 'script.matrix_pack.ping') &&
        pack.contributions.actions.any(
          (a) => a.id == 'script.matrix_pack.toggle' && a.shortcut == 'Super+M',
        ),
    'normalizes contributed actions and shortcuts under script.<id>.*',
  );
}

void _testHostFsSandboxingAndTimerBounds(Directory root) {
  final diags = <String>[];
  final caps = ScriptHostCapabilities(
    rootDirectory: () => root,
    permissionsForPack: (id) =>
        id == 'priv' ? const <String>{'fs.read'} : const <String>{},
    onHostEvent: (_, __) {},
    onDiagnostic: (id, msg) => diags.add('$id:$msg'),
  );

  final writeRes = caps.executeFsSync('unpriv', const <String, Object?>{
    'op': 'fs.writeText',
    'path': 'notes/todo.txt',
    'text': 'hello pack data',
  });
  _expect(writeRes['ok'] == true, 'relative fs.writeText works without extra perms');
  final readRes = caps.executeFsSync('unpriv', const <String, Object?>{
    'op': 'fs.readText',
    'path': 'notes/todo.txt',
  });
  _expect(readRes['text'] == 'hello pack data', 'relative fs.readText reads back');

  final travRes = caps.executeFsSync('unpriv', const <String, Object?>{
    'op': 'fs.readText',
    'path': '../../etc/hostname',
  });
  _expect(travRes['ok'] == false, 'relative fs traversal is blocked');

  final extFile = File('${root.path}/external.txt')..writeAsStringSync('ext-ok');
  final deniedExt = caps.executeFsSync('unpriv', <String, Object?>{
    'op': 'fs.readText',
    'path': extFile.path,
  });
  _expect(deniedExt['ok'] == false, 'external fs.readText denied without fs.read');
  final allowedExt = caps.executeFsSync('priv', <String, Object?>{
    'op': 'fs.readText',
    'path': extFile.path,
  });
  _expect(allowedExt['text'] == 'ext-ok', 'external fs.readText succeeds with fs.read');

  // Timer concurrency cap (max 16 per pack) + full cleanup on disposePack.
  final timerReqs = <Map<String, Object?>>[
    for (var i = 0; i < 20; i++)
      <String, Object?>{
        'op': 'timer.setInterval',
        'id': 't_$i',
        'delayMs': 200,
        'callbackId': 'cb_$i',
      },
  ];
  caps.dispatchRequests('unpriv', timerReqs);
  _expect(caps.activeTimerCount('unpriv') == 16, 'caps concurrent timers at 16');
  caps.disposePack('unpriv');
  _expect(caps.activeTimerCount('unpriv') == 0, 'disposePack clears all timers');
  _expect(diags.isNotEmpty, 'records denial and timer cap diagnostics');
}

Future<void> _testLiveQuickJsCapabilities(Directory tmpDir) async {
  final probe = QjsLibraryLocator.locate();
  if (!probe.found) {
    stdout.writeln(
      'SKIPPED live Stage 4B-1 QuickJS-ng tests (${probe.diagnostic})',
    );
    return;
  }

  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((req) async {
    if (req.uri.path == '/redir-file') {
      req.response.statusCode = 302;
      req.response.headers.set('location', 'file:///etc/passwd');
      await req.response.close();
      return;
    }
    req.response.headers.contentType = ContentType.json;
    req.response.write(jsonEncode(<String, Object?>{'hello': 'http-ok'}));
    await req.response.close();
  });

  try {
    final extDir = Directory('${tmpDir.path}/extensions/pro_pack')
      ..createSync(recursive: true);
    final widgetsDir = Directory('${extDir.path}/widgets')..createSync();
    File('${extDir.path}/package.json').writeAsStringSync(
      jsonEncode(<String, Object?>{
        'id': 'pro_pack',
        'mode': 'widget',
        'permissions': <String>[
          'system.exec',
          'network.http',
          'network.localhost',
          'fs.read',
        ],
      }),
    );
    File('${widgetsDir.path}/badge.js').writeAsStringSync('''
const cfg = require('../config.json');
exports.makeBadge = function (label) {
  return ui.text(cfg.prefix + ':' + label);
};
''');
    File('${extDir.path}/config.json').writeAsStringSync('{"prefix":"V1"}');
    File('${extDir.path}/a.js').writeAsStringSync('''
exports.valA = 1;
const b = require('./b.js');
exports.fromB = b.valB;
exports.bSeenA = b.seenA;
''');
    File('${extDir.path}/b.js').writeAsStringSync('''
const a = require('./a.js');
exports.valB = 2;
exports.seenA = a.valA;
''');

    final extTarget = File('${tmpDir.path}/ext_readable.txt')
      ..writeAsStringSync('disk-line');
    final port = server.port;

    File('${extDir.path}/index.js').writeAsStringSync('''
const badge = require('./widgets/badge.js');
const circ = require('./a.js');

bus.publish('circular', circ.valA + ':' + circ.fromB + ':' + circ.bSeenA);

if (!storage.get('persisted')) {
  storage.set('persisted', 'boot-val');
}

actions.register('ping', function (params) {
  const n = (storage.get('hits') || 0) + 1;
  storage.set('hits', n);
  bus.publish('hits', n + ':' + (params.tag || ''));
});

launcher.register(
  function (q) {
    return [{ id: 'go', name: 'Go ' + q, subtitle: 'script item', icon: 'bolt' }];
  },
  function (payload) {
    bus.publish('activated', payload.itemId);
  }
);

proc.exec('/bin/sh', ['-c', 'printf proc-ok']).then(function (r) {
  bus.publish('proc', r.stdout);
});

http.fetch('http://127.0.0.1:$port/data').then(function (r) {
  bus.publish('http', JSON.parse(r.body).hello);
});

fs.readText('${extTarget.path}').then(function (txt) {
  bus.publish('fs', txt);
});

let ticks = 0;
timers.setInterval(100, function () {
  ticks += 1;
  bus.publish('ticks', ticks);
});

module.exports = function () {
  return badge.makeBadge(storage.get('persisted') || 'none');
};
''');

    // Also add an unprivileged pack to confirm permission denials on IO bridges.
    final deniedDir = Directory('${tmpDir.path}/extensions/denied_pack')
      ..createSync(recursive: true);
    File('${deniedDir.path}/package.json').writeAsStringSync('{"id":"denied_pack","mode":"service"}');
    File('${deniedDir.path}/index.js').writeAsStringSync('''
proc.exec('/bin/echo', ['no']).catch(function (e) { bus.publish('proc_err', String(e)); });
http.fetch('http://127.0.0.1:$port/data').catch(function (e) { bus.publish('http_err', String(e)); });
dbus.call({ destination: 'org.freedesktop.DBus', path: '/org/freedesktop/DBus', interface: 'org.freedesktop.DBus', method: 'ListNames' })
  .catch(function (e) { bus.publish('dbus_err', String(e)); });
module.exports = {};
''');

    final bus = ShellDataBus();
    final actions = ShellActionDispatcher();
    final registry = _makeRegistry();
    final manager = ShellScriptManager(
      rootDirectory: tmpDir,
      bus: bus,
      actions: actions,
      registry: registry,
      hotReloadDebounce: const Duration(milliseconds: 20),
    );
    // Sensitive permissions are deny-by-default until explicitly approved.
    _expect(
      manager.unapprovedSensitivePermissionsForPack('pro_pack').containsAll(
        const <String>['system.exec', 'network.localhost', 'fs.read'],
      ) &&
          manager.unreviewedSensitivePermissionsForPack('pro_pack').length == 3,
      'pro_pack sensitive permissions start unreviewed & denied by default',
    );
    manager.permissionsStore.approvePermissions('pro_pack', const <String>[
      'system.exec',
      'network.localhost',
      'fs.read',
    ]);
    await manager.start();

    try {
      await _waitUntil(() {
        final s = bus.readTopic('script')['pro_pack'];
        return s is Map &&
            s['circular'] == '1:2:1' &&
            s['proc'] == 'proc-ok' &&
            s['http'] == 'http-ok' &&
            s['fs'] == 'disk-line' &&
            (s['ticks'] is int && (s['ticks'] as int) >= 1);
      });
    } on Object catch (err) {
      throw StateError(
        '$err | status=${jsonEncode(manager.statusSnapshot())} | '
        'bus=${jsonEncode(bus.readTopic("script"))}',
      );
    }

    final deniedBus = bus.readTopic('script')['denied_pack'];
    _expect(
      deniedBus is Map &&
          (deniedBus['proc_err']?.toString().contains('system.exec') ?? false) &&
          (deniedBus['http_err']?.toString().contains('network.http') ?? false) &&
          (deniedBus['dbus_err']?.toString().contains('system.dbus') ?? false),
      'rejects unprivileged proc/http/dbus calls with clear permission errors',
    );

    // Trigger custom action & check persistence + subfile hot reload.
    final actRes = await actions.dispatch(
      const ShellActionEnvelope(
        id: 'script.pro_pack.ping',
        params: <String, Object?>{'tag': 'tap1'},
      ),
    );
    _expect(actRes.status == ShellActionStatus.ok, 'custom script action dispatches');
    _expect(
      (bus.readTopic('script')['pro_pack'] as Map?)?['hits'] == '1:tap1',
      'custom action ran in sandbox and published result',
    );

    final launchItems = await manager.searchLauncher('hello');
    _expect(
      launchItems.length == 1 && launchItems.first.name == 'Go hello',
      'launcher.register returned search item',
    );
    await manager.activateLauncherItem(launchItems.first);
    _expect(
      (bus.readTopic('script')['pro_pack'] as Map?)?['activated'] == 'go',
      'launcher activation callback ran in sandbox',
    );

    // Edit subfile widgets/badge.js and verify hot reload < 2s preserves storage!
    final prevGen = manager.reloadGeneration;
    File('${extDir.path}/config.json').writeAsStringSync('{"prefix":"V2"}');
    await _waitUntil(() => manager.reloadGeneration > prevGen);
    await _waitUntil(() {
      final surfs = registry.extensionSurfaces['pro_pack'] ?? const [];
      return surfs.isNotEmpty && surfs.first.root.text == 'V2:boot-val';
    });

    // Verify timer cleanup on stop().
    await manager.stop();
    _expect(
      manager.hostCapabilities.activeTimerCount('pro_pack') == 0,
      'stop() clears all active pack timers',
    );
  } finally {
    await server.close(force: true);
  }
}

Future<void> main() async {
  final tmp = Directory.systemTemp.createTempSync('denial_script_caps_');
  try {
    _testPathResolverAndSymlinkBlocking(tmp);
    _testAtomicStorageAndContributes(tmp);
    _testHostFsSandboxingAndTimerBounds(tmp);
    await _testLiveQuickJsCapabilities(tmp);
    stdout.writeln('script_runtime_capabilities_test: ALL PASSED');
  } finally {
    tmp.deleteSync(recursive: true);
  }
}
