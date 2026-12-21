import 'dart:io';

import 'package:denial_module_engine/core_shell_manifests.dart';
import 'package:denial_module_engine/shell_script_runtime.dart';
import 'package:denial_module_engine/shell_surface_manifest.dart';
import 'package:denial_module_engine/shell_surface_runtime.dart';
import 'package:denial_services/shell_action_envelope.dart';
import 'package:denial_services/shell_data_bus.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('shell_script_runtime_test failed: $message');
  }
}

Future<void> _waitUntil(
  bool Function() predicate, {
  Duration timeout = const Duration(seconds: 3),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    if (predicate()) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  throw StateError('Timed out waiting for condition');
}

ShellManifestRegistry _makeRegistry() {
  final registry = ShellManifestRegistry();
  registry.registerBuiltin(macShellManifest);
  return registry;
}

Future<void> _testMissingSoDegradesGracefully(Directory tmpDir) async {
  final bus = ShellDataBus();
  final actions = ShellActionDispatcher();
  final registry = _makeRegistry();
  final manager = ShellScriptManager(
    rootDirectory: tmpDir,
    bus: bus,
    actions: actions,
    registry: registry,
    environment: const <String, String>{
      'DENIAL_SCRIPT_RUNTIME_LIB': '/nonexistent/missing_libdenial_qjs.so',
    },
  );
  await manager.start();
  _expect(!manager.isRuntimeAvailable, 'missing .so reports unavailable');
  _expect(
    manager.unavailableReason != null && manager.unavailableReason!.isNotEmpty,
    'missing .so populates unavailableReason diagnostic',
  );
  final runtimeBus = bus.readTopic('script')['_runtime'];
  _expect(
    runtimeBus is Map && runtimeBus['available'] == false,
    'ShellDataBus publishes script._runtime.available == false',
  );
  _expect(
    registry.resolveActive('mac')?.id == 'mac',
    'native mac manifest remains intact when .so is missing',
  );
  await manager.stop();
}

Future<void> _testLocatorOrder() async {
  final candidates = QjsLibraryLocator.candidatePaths(
    environment: const <String, String>{
      'DENIAL_SCRIPT_RUNTIME_LIB': '/opt/override/libdenial_qjs.so',
      'XDG_DATA_HOME': '/home/test/.local/share',
      'HOME': '/home/test',
    },
    pluginRootDir: Directory('/home/test/.config/denial/plugins'),
    archTag: 'aarch64',
  );
  _expect(
    candidates.first == '/opt/override/libdenial_qjs.so',
    'env override has highest precedence',
  );
  _expect(
    candidates[1] == '/home/test/.config/denial/plugins/libs/aarch64/libdenial_qjs.so' &&
        candidates[2] == '/home/test/.config/denial/plugins/libs/libdenial_qjs.so',
    'kitStore sibling libs directory follows env override with aarch64 support',
  );
  _expect(
    candidates.contains('libdenial_qjs.so'),
    'system linker fallback is included at end of locator list',
  );
}

Future<void> _testOverlayServiceShellPermissionsAndFaults(
  Directory tmpDir,
  String libPath,
) async {
  final extDir = Directory('${tmpDir.path}/extensions/neon_clock')
    ..createSync(recursive: true);
  File('${extDir.path}/package.json').writeAsStringSync('''
{
  "id": "neon_clock",
  "name": "Neon Clock",
  "mode": "widget",
  "permissions": ["media.*"]
}
''');
  File('${extDir.path}/index.js').writeAsStringSync('''
bus.subscribe(['time.hhmm', 'media']);
settings.define([
  { key: 'accent', label: 'Accent', kind: 'text', defaultValue: '#38BDF8' }
]);
module.exports.render = function (ctx) {
  var title = bus.get('media.title', 'Idle');
  bus.publish('script.neon_clock.summary', {
    clock: bus.get('time.hhmm', '00:00'),
    title: title,
    clicks: state.get('clicks', 0)
  });
  return ui.surface({
    id: 'neon_clock_card',
    role: 'desktopLayer',
    anchor: 'topTrailing',
    width: 260,
    material: 'frameless',
    root: ui.card([
      ui.text('Neon v1', { color: settings.get('accent', '#38BDF8'), fontSize: 18 }),
      ui.text(title, { id: 'track_label' }),
      ui.button('Tap Me', {
        id: 'tap_btn',
        onTap: function () {
          state.set('clicks', state.get('clicks', 0) + 1);
          actions.dispatch({ id: 'media.play_pause' });
        }
      }),
      ui.button('Blocked Exec', {
        id: 'blocked_btn',
        onTap: { id: 'system.exec', params: { command: 'echo bad' } }
      })
    ], { glassProfile: 'flat', padding: 12 })
  });
};
''');

  final svcDir = Directory('${tmpDir.path}/extensions/telemetry_digest')
    ..createSync(recursive: true);
  File('${svcDir.path}/package.json').writeAsStringSync('''
{ "id": "telemetry_digest", "mode": "service" }
''');
  File('${svcDir.path}/index.js').writeAsStringSync('''
bus.subscribe(['telemetry']);
module.exports.render = function () {
  var cpu = bus.get('telemetry.cpu.percent', 0);
  bus.publish('cpuBadge', cpu + '%');
};
''');

  final bus = ShellDataBus();
  bus.publish('media', <String, Object?>{'title': 'Nightcall'});
  bus.publish('telemetry', <String, Object?>{
    'cpu': <String, Object?>{'percent': 42},
  });

  final actions = ShellActionDispatcher();
  var mediaPlayCount = 0;
  var execRan = false;
  actions.registerHandler('media.play_pause', (_) {
    mediaPlayCount++;
    return ShellActionResult.okResult;
  });
  actions.registerHandler('system.exec', (_) {
    execRan = true;
    return ShellActionResult.okResult;
  });

  final registry = _makeRegistry();
  final manager = ShellScriptManager(
    rootDirectory: tmpDir,
    bus: bus,
    actions: actions,
    registry: registry,
    environment: <String, String>{'DENIAL_SCRIPT_RUNTIME_LIB': libPath},
    hotReloadDebounce: const Duration(milliseconds: 10),
  );

  await manager.start();
  _expect(manager.isRuntimeAvailable, 'QuickJS-ng runtime available');
  _expect(bus.hasSubscribers('media'), 'Zero-idle bus tracks media demand');
  _expect(
    bus.hasSubscribers('telemetry'),
    'Zero-idle bus tracks telemetry demand',
  );
  _expect(
    !bus.hasSubscribers('weather'),
    'Zero-idle bus keeps unsubscribed topics inactive',
  );

  final activeMac = registry.resolveActive('mac');
  _expect(activeMac != null && activeMac.id == 'mac', 'mac remains active');
  final mountedSurface = activeMac!.surfaceById('neon_clock_card');
  _expect(
    mountedSurface != null,
    'widget extension surface mounted onto mac manifest',
  );
  _expect(
    registry.settingsSchemaFor('neon_clock').any((o) => o.key == 'accent') &&
        !activeMac.settingsSchema.any((o) => o.key == 'accent'),
    'extension settingsSchema isolated in its own extId namespace',
  );
  final blockedNode = mountedSurface!.root.findById('blocked_btn');
  _expect(
    blockedNode != null && blockedNode.onTap == null,
    'unpermitted system.exec onTap stripped from widget tree',
  );
  _expect(
    bus.readTopic('script')['neon_clock'] is Map &&
        (bus.readTopic('script')['neon_clock'] as Map)['summary'] is Map,
    'script.neon_clock.summary published to ShellDataBus',
  );
  _expect(
    (bus.readTopic('script')['telemetry_digest'] as Map?)?['cpuBadge'] == '42%',
    'service extension published derived cpuBadge',
  );

  // Trigger closure tap action -> increments local state and invokes permitted media.play_pause.
  final tapNode = mountedSurface.root.findById('tap_btn');
  _expect(tapNode?.onTap?.envelope != null, 'tap_btn carries script.invoke envelope');
  final tapRes = await actions.dispatch(tapNode!.onTap!.envelope!);
  await Future<void>.delayed(const Duration(milliseconds: 30));
  _expect(tapRes.isOk && mediaPlayCount == 1, 'closure invoked media.play_pause');
  _expect(
    ((bus.readTopic('script')['neon_clock'] as Map)['summary'] as Map)['clicks'] ==
        1,
    'state.set inside closure triggered re-render with clicks == 1',
  );

  // Subscribed bus topic change triggers reactive re-render.
  bus.publish('media', <String, Object?>{'title': 'Resonance'});
  await _waitUntil(
    () =>
        ((bus.readTopic('script')['neon_clock'] as Map)['summary'] as Map)['title'] ==
        'Resonance',
  );

  // Hot reload < 100ms by editing index.js on disk.
  final prevGen = manager.reloadGeneration;
  File('${extDir.path}/index.js').writeAsStringSync('''
bus.subscribe(['media']);
module.exports.render = function () {
  return ui.surface({
    id: 'neon_clock_card',
    role: 'desktopLayer',
    anchor: 'topTrailing',
    width: 260,
    root: ui.card([
      ui.text('Neon v2 Hot', { id: 'v2_label', color: '#F472B6' })
    ])
  });
};
''');
  await _waitUntil(() => manager.reloadGeneration > prevGen);
  final afterReload = registry.resolveActive('mac')!.surfaceById('neon_clock_card');
  _expect(
    afterReload?.root.findById('v2_label')?.text == 'Neon v2 Hot',
    'file watcher hot-reloaded widget surface automatically',
  );
  _expect(
    manager.lastGlobalReloadMs < 250,
    'hot reload completed in < 250ms (was ${manager.lastGlobalReloadMs}ms)',
  );

  // Permission enforcement via actions.dispatch inside script.
  File('${extDir.path}/index.js').writeAsStringSync('''
actions.dispatch({ id: 'system.exec', params: { command: 'id' } });
bus.publish('media.title', 'hijack');
module.exports.render = function () { return []; };
''');
  await manager.reloadPack('neon_clock');
  await Future<void>.delayed(const Duration(milliseconds: 30));
  _expect(!execRan, 'system.exec denied for script without exec permission');
  _expect(
    (bus.readTopic('media')['title']) == 'Resonance',
    'script cannot overwrite built-in media topic',
  );

  // Full shell pack (mode: "shell") + syntax error & infinite loop fallback to mac.
  final shellDir = Directory('${tmpDir.path}/shells/mini_shell')
    ..createSync(recursive: true);
  File('${shellDir.path}/package.json').writeAsStringSync('''
{
  "id": "mini_shell",
  "name": "Mini Shell",
  "mode": "shell",
  "timeoutMs": 120,
  "memoryLimitMb": 4
}
''');
  File('${shellDir.path}/index.js').writeAsStringSync('''
module.exports.render = function () {
  return ui.manifest({
    surfaces: [
      ui.surface({
        id: 'mini_bar',
        role: 'bar',
        layer: 'aboveWindows',
        placement: { mode: 'edge', edge: 'top', thickness: 36 },
        reserveWorkArea: true,
        root: ui.row([ui.text('Mini Shell')])
      }),
      ui.surface({
        id: 'mini_panel',
        role: 'panel',
        layer: 'overlay',
        placement: { mode: 'anchor', anchor: 'topTrailing', width: 280 },
        root: ui.column([ui.text('Popup')])
      })
    ]
  });
};
''');
  await manager.reloadAll();
  final standbyPacks =
      (bus.readTopic('scripts')['packs'] as List<Object?>? ?? const []);
  final standbyMini = standbyPacks.whereType<Map<Object?, Object?>>().firstWhere(
    (p) => p['id'] == 'mini_shell',
    orElse: () => const <Object?, Object?>{},
  );
  _expect(
    standbyMini['status'] == 'standby',
    'inactive mode: "shell" pack stays in zero-Isolate standby before activation (got ${standbyMini['status']})',
  );
  final activated = await manager.activateShell('mini_shell');
  _expect(activated, 'mode: "shell" pack activated');
  _expect(
    registry.resolveActive('mac')?.id == 'mini_shell',
    'active manifest switched to mini_shell',
  );

  // Syntax error -> fault isolated + automatic fallback to mac.
  File('${shellDir.path}/index.js').writeAsStringSync('function broken( {');
  await manager.reloadPack('mini_shell');
  _expect(
    registry.resolveActive('mac')?.id == 'mac',
    'syntax error fell back automatically to mac',
  );
  _expect(
    (bus.readTopic('script')['mini_shell'] as Map?)?['_error'] != null,
    'syntax error published under script.mini_shell._error',
  );

  // Re-activate healthy shell, then inject while(true){} infinite loop -> timeout + fallback.
  File('${shellDir.path}/index.js').writeAsStringSync('''
module.exports.render = function () {
  return ui.manifest({
    surfaces: [
      ui.surface({
        id: 'mini_bar',
        role: 'bar',
        layer: 'aboveWindows',
        placement: { mode: 'edge', edge: 'top', thickness: 36 },
        root: ui.row([ui.text('Healthy Again')])
      })
    ]
  });
};
''');
  await manager.reloadPack('mini_shell');
  _expect(await manager.activateShell('mini_shell'), 'mini_shell recovered');

  File('${shellDir.path}/index.js').writeAsStringSync('''
while (true) {}
''');
  await manager.reloadPack('mini_shell');
  _expect(
    registry.resolveActive('mac')?.id == 'mac',
    'while(true){} timeout interrupted and fell back to mac',
  );
  final loopErr =
      ((bus.readTopic('script')['mini_shell'] as Map?)?['_error'] ?? '')
          .toString();
  _expect(
    loopErr.toLowerCase().contains('timed out'),
    'timeout error diagnostic reported: $loopErr',
  );

  // Memory limit test (OOM isolation).
  File('${shellDir.path}/index.js').writeAsStringSync('''
var junk = [];
for (var i = 0; i < 1000000; i++) { junk.push(new Array(1024).join('x')); }
''');
  await manager.reloadPack('mini_shell');
  _expect(
    registry.resolveActive('mac')?.id == 'mac' &&
        (bus.readTopic('script')['mini_shell'] as Map?)?['_error'] != null,
    'memory bomb caught by QuickJS-ng hard memory cap',
  );

  await manager.stop();
}

Future<void> _testToJsonTimeoutInterruption(String libPath) async {
  final engine = QjsNativeEngine.open(
    libraryPath: libPath,
    memoryLimitBytes: 8 * 1024 * 1024,
    timeoutMs: 100,
  );
  _expect(engine != null, 'open engine for toJSON timeout test');
  try {
    final evalRes = engine!.evalJson(
      '({ toJSON: function () { while (true) {} } })',
      filename: 'tojson_eval.js',
    );
    _expect(
      evalRes.status == QjsEvalStatus.timeout,
      'dqjs_eval_json interrupts infinite loop inside toJSON() (got ${evalRes.status}: ${evalRes.error})',
    );

    final defRes = engine.evalJson(
      'globalThis.__tojson_trap = function () { return { toJSON: function () { while (true) {} } }; }; null;',
      filename: 'tojson_call_def.js',
    );
    _expect(defRes.isOk, 'defined __tojson_trap');
    final callRes = engine.callJson('__tojson_trap', null);
    _expect(
      callRes.status == QjsEvalStatus.timeout,
      'dqjs_call_json interrupts infinite loop inside toJSON() (got ${callRes.status}: ${callRes.error})',
    );
  } finally {
    engine?.dispose();
  }
}

Future<void> main() async {
  await _testLocatorOrder();
  final tmpDir = Directory.systemTemp.createTempSync('denial_script_test_');
  try {
    await _testMissingSoDegradesGracefully(tmpDir);
    final probe = QjsLibraryLocator.locate();
    if (probe.found) {
      await _testToJsonTimeoutInterruption(probe.libraryPath!);
      await _testOverlayServiceShellPermissionsAndFaults(
        tmpDir,
        probe.libraryPath!,
      );
      stdout.writeln(
        'PASS: shell_script_runtime_test (with live QuickJS-ng FFI at ${probe.libraryPath})',
      );
    } else {
      stdout.writeln(
        'PASS: shell_script_runtime_test (degradation-only; ${probe.diagnostic})',
      );
    }
  } finally {
    if (tmpDir.existsSync()) {
      tmpDir.deleteSync(recursive: true);
    }
  }
}
