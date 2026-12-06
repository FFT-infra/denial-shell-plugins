import 'dart:async';
import 'dart:io';

import 'package:denial_module_engine/core_shell_manifests.dart';
import 'package:denial_module_engine/shell_script_runtime.dart';
import 'package:denial_module_engine/shell_surface_runtime.dart';
import 'package:denial_services/shell_action_envelope.dart';
import 'package:denial_services/shell_data_bus.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw StateError('script_stage4b2_test failed: $msg');
}

void _testSymlinkAncestorWriteEscape(Directory root) {
  final caps = ScriptHostCapabilities(
    rootDirectory: () => root,
    permissionsForPack: (_) => const <String>{},
    onHostEvent: (_, __) {},
  );

  // Create internal pack data root and a symlink inside it pointing outside.
  final dataDir = Directory('${root.path}/script_data/pack_a')
    ..createSync(recursive: true);
  final outsideDir = Directory('${root.path}/outside_target')..createSync();
  Link('${dataDir.path}/escape_dir').createSync(outsideDir.path);

  var blocked = false;
  try {
    caps.resolvePackFsPath(
      packId: 'pack_a',
      rawPath: 'escape_dir/new_file.txt',
      write: true,
      permissions: const <String>{},
    );
  } on FileSystemException {
    blocked = true;
  }
  _expect(
    blocked,
    'blocks writing non-existent file inside symlink ancestor escaping data dir',
  );

  final okRes = caps.executeFsSync('pack_a', const <String, Object?>{
    'op': 'fs.writeText',
    'path': 'nested/sub/ok.txt',
    'text': 'safe-nested',
  });
  _expect(
    okRes['ok'] == true &&
        File('${dataDir.path}/nested/sub/ok.txt').readAsStringSync() ==
            'safe-nested',
    'allows writing non-existent nested file inside pack data dir',
  );
}

void _testDbusArgInjectionGuards() {
  final good = buildScriptDbusCallArgs(const <String, Object?>{
    'destination': 'org.freedesktop.Notifications',
    'path': '/org/freedesktop/Notifications',
    'interface': 'org.freedesktop.Notifications',
    'method': 'GetServerInformation',
  });
  _expect(good.error == null && good.args != null, 'builds valid dbus call');
  final dashDashIdx = good.args!.indexOf('--');
  _expect(
    dashDashIdx > 0 && good.args![dashDashIdx + 1] == 'org.freedesktop.Notifications',
    'inserts -- before positional busctl arguments',
  );

  for (final badField in const <Map<String, Object?>>[
    <String, Object?>{
      'destination': '--help',
      'path': '/a',
      'interface': 'a.b',
      'method': 'Foo',
    },
    <String, Object?>{
      'destination': 'a.b',
      'path': '-bad',
      'interface': 'a.b',
      'method': 'Foo',
    },
    <String, Object?>{
      'destination': 'a.b',
      'path': '/a',
      'interface': '--evil',
      'method': 'Foo',
    },
    <String, Object?>{
      'destination': 'a.b',
      'path': '/a',
      'interface': 'a.b',
      'method': '-method',
    },
    <String, Object?>{
      'destination': 'a.b',
      'path': '/a',
      'interface': 'a.b',
      'method': 'Foo',
      'signature': '-s',
    },
  ]) {
    final res = buildScriptDbusCallArgs(badField);
    _expect(
      res.args == null && res.error != null,
      'rejects dash-prefixed dbus arg in $badField',
    );
  }
}

Future<void> _testTryOnControllerStateMachine() async {
  var rollbacks = 0;
  final ctrl = ScriptTryOnController(
    defaultDuration: const Duration(milliseconds: 60),
    tickInterval: const Duration(milliseconds: 15),
  );

  // 1. Timeout auto-rollback
  ctrl.start(
    packId: 'demo',
    packName: 'Demo',
    previousScriptShellId: null,
    previousPresetId: 'mac',
    onRollback: () async {
      rollbacks++;
    },
  );
  _expect(ctrl.isActive && ctrl.state.remainingSeconds >= 1, 'starts active');
  await Future<void>.delayed(const Duration(milliseconds: 180));
  _expect(!ctrl.isActive && rollbacks == 1, 'auto-rolls back after timeout');

  // 2. Confirm keep prevents rollback
  ctrl.start(
    packId: 'demo2',
    packName: 'Demo 2',
    previousScriptShellId: null,
    previousPresetId: 'mac',
    onRollback: () async {
      rollbacks++;
    },
  );
  ctrl.confirmKeep();
  await Future<void>.delayed(const Duration(milliseconds: 120));
  _expect(!ctrl.isActive && rollbacks == 1, 'confirmKeep prevents rollback');

  // 3. Explicit revertNow rolls back immediately
  ctrl.start(
    packId: 'demo3',
    packName: 'Demo 3',
    previousScriptShellId: null,
    previousPresetId: 'mac',
    onRollback: () async {
      rollbacks++;
    },
  );
  await ctrl.revertNow();
  _expect(!ctrl.isActive && rollbacks == 2, 'revertNow triggers immediate rollback');
  ctrl.dispose();
}

Future<void> _testPresetCloneAndLiveRoundTrip(Directory root) async {
  final clone = cloneManifestToScriptPack(
    rootDirectory: root,
    manifest: macShellManifest,
  );
  _expect(clone.packId == 'custom_mac', 'clones mac manifest as custom_mac');
  for (final f in const <String>[
    'package.json',
    'index.js',
    'surfaces.js',
    'settings.js',
  ]) {
    _expect(File('${clone.directoryPath}/$f').existsSync(), 'wrote $f');
  }

  _expect(
    setScriptPackEnabled(rootDirectory: root, packId: clone.packId, enabled: false),
    'toggles enabled=false in package.json',
  );
  final disabledDisc = discoverScriptPacks(root)
      .packs
      .where((p) => p.id == clone.packId)
      .first;
  _expect(!disabledDisc.enabled, 'discovery reflects enabled=false');
  _expect(
    setScriptPackEnabled(rootDirectory: root, packId: clone.packId, enabled: true),
    're-enables pack in package.json',
  );

  final probe = QjsLibraryLocator.locate();
  if (!probe.found) {
    stdout.writeln('SKIPPED live clone QuickJS load (${probe.diagnostic})');
    return;
  }

  final bus = ShellDataBus();
  final actions = ShellActionDispatcher();
  final registry = ShellManifestRegistry()..registerBuiltin(macShellManifest);
  final mgr = ShellScriptManager(
    rootDirectory: root,
    bus: bus,
    actions: actions,
    registry: registry,
  );
  await mgr.start();
  try {
    _expect(mgr.hasShellPack(clone.packId), 'manager discovered cloned shell');
    final ok = await mgr.activateShellWithTryOn(
      clone.packId,
      previousPresetId: 'mac',
      duration: const Duration(seconds: 5),
    );
    _expect(ok && mgr.activeShellId == clone.packId, 'tryOn activates cloned shell');
    _expect(
      mgr.settingsSchemaForPack(clone.packId).isNotEmpty,
      'cloned shell exports editable settingsSchema',
    );
    _expect(
      registry.activeOverrideId == clone.packId,
      'cloned shell replaces active override',
    );
    await mgr.tryOn.revertNow();
    _expect(
      mgr.activeShellId == null && registry.activeOverrideId == null,
      'revertNow restores mac shell',
    );
    final revertedPack = (mgr.statusSnapshot()['packs'] as List).first as Map;
    _expect(
      revertedPack['status'] == 'ready' && revertedPack['active'] == false,
      'reverted script shell status resets from active to ready',
    );
  } finally {
    await mgr.stop();
  }
}

Future<void> main() async {
  final tmp = Directory.systemTemp.createTempSync('denial_4b2_');
  try {
    _testSymlinkAncestorWriteEscape(tmp);
    _testDbusArgInjectionGuards();
    await _testTryOnControllerStateMachine();
    await _testPresetCloneAndLiveRoundTrip(tmp);
    stdout.writeln('script_stage4b2_test: ALL PASSED');
  } finally {
    tmp.deleteSync(recursive: true);
  }
}
