import 'dart:io';

import 'package:denial_module_engine/core_shell_manifests.dart';
import 'package:denial_module_engine/shell_script_runtime.dart';
import 'package:denial_module_engine/shell_surface_manifest.dart';
import 'package:denial_services/shell_action_envelope.dart';
import 'package:denial_services/shell_data_bus.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('stage4e_examples_test failed: $message');
  }
}

Directory _findExamplesDirectory() {
  for (final start in <Directory>[
    Directory.current.absolute,
    File.fromUri(Platform.script).parent.absolute,
  ]) {
    var dir = start;
    for (var i = 0; i < 6; i++) {
      final candidate = Directory('${dir.path}/examples');
      if (candidate.existsSync()) return candidate;
      final parent = dir.parent;
      if (parent.path == dir.path) break;
      dir = parent;
    }
  }
  throw StateError(
    'Could not locate repo examples/ directory from ${Directory.current.path}',
  );
}

const Set<String> _expectedPackIds = <String>{
  'desktop_ambient_suite',
  'dms_pro',
  'caelestia_pro',
  'pomodoro_dashtab',
  'quick_calc_launcher',
};

void _testDiscoveryMetadataAndInstaller(Directory examplesDir) {
  final discovery = discoverScriptPacks(examplesDir);
  _expect(
    discovery.errors.isEmpty,
    'Zero discovery errors in examples/: ${discovery.errors.map((e) => "${e.id}: ${e.message}").join("; ")}',
  );
  final byId = <String, ScriptPackMeta>{
    for (final p in discovery.packs) p.id: p,
  };
  for (final id in _expectedPackIds) {
    _expect(byId.containsKey(id), 'Expected example pack "$id" discovered');
  }
  _expect(byId['desktop_ambient_suite']!.mode == ScriptPackMode.widget, 'desktop_ambient_suite is widget');
  _expect(byId['dms_pro']!.mode == ScriptPackMode.shell, 'dms_pro is shell');
  _expect(byId['caelestia_pro']!.mode == ScriptPackMode.shell, 'caelestia_pro is shell');
  _expect(byId['pomodoro_dashtab']!.mode == ScriptPackMode.widget, 'pomodoro_dashtab is widget');
  _expect(
    byId['pomodoro_dashtab']!.contributions.dashTabs.contains('pomodoro'),
    'pomodoro_dashtab declares dashTabs contribution',
  );
  _expect(byId['quick_calc_launcher']!.mode == ScriptPackMode.service, 'quick_calc_launcher is service');
  _expect(
    byId['quick_calc_launcher']!.contributions.launcherSource &&
        byId['quick_calc_launcher']!.contributions.launcherPrefix == '=',
    'quick_calc_launcher declares = launcherSource contribution',
  );

  // Enforce minimal honest permissions & zero middle dots across all example files.
  for (final pack in discovery.packs) {
    _expect(!pack.permissions.contains('*'), '${pack.id} must not request wildcard *');
    _expect(
      !pack.permissions.contains('system.exec'),
      '${pack.id} must not request unused system.exec',
    );
    final bundle = loadScriptModuleBundle(
      packId: pack.id,
      packDirectory: Directory(pack.directoryPath),
      entryRelativePath: pack.mainFile,
    );
    _expect(
      bundle.files.length >= 2,
      '${pack.id} must be modular multi-file CommonJS (found ${bundle.files.length} files)',
    );
    for (final entity in Directory(pack.directoryPath).listSync(recursive: true)) {
      if (entity is! File) continue;
      final text = entity.readAsStringSync();
      _expect(
        !text.contains('\u00b7'),
        'Found forbidden middle dot in ${entity.path}',
      );
    }
  }

  // Test local pack installer copies safely into temp plugin root.
  final tmpRoot = Directory.systemTemp.createTempSync('denial_install_test_');
  try {
    final res = installLocalScriptPack(
      rootDirectory: tmpRoot,
      sourcePath: byId['dms_pro']!.directoryPath,
    );
    _expect(res.packId == 'dms_pro' && res.groupFolder == 'shells', 'Installed shell into shells/dms_pro');
    _expect(File('${res.directoryPath}/bar.js').existsSync(), 'Copied modular bar.js');
    final extRes = installLocalScriptPack(
      rootDirectory: tmpRoot,
      sourcePath: byId['pomodoro_dashtab']!.directoryPath,
    );
    _expect(
      extRes.packId == 'pomodoro_dashtab' && extRes.groupFolder == 'extensions',
      'Installed widget into extensions/pomodoro_dashtab',
    );
    var rejectedMissing = false;
    try {
      installLocalScriptPack(rootDirectory: tmpRoot, sourcePath: '${tmpRoot.path}/nope');
    } on FileSystemException {
      rejectedMissing = true;
    }
    _expect(rejectedMissing, 'Installer rejects missing source directory');
  } finally {
    tmpRoot.deleteSync(recursive: true);
  }
}

Map<String, Object?> _sampleBusSnapshot() => <String, Object?>{
  'time': <String, Object?>{
    'hhmm': '14:35',
    'hhmmss': '14:35:12',
    'hour': 14,
    'minute': 35,
    'second': 12,
    'weekday': 'Sunday',
    'day': '7',
    'month': 12,
    'year': 2026,
    'monthYear': 'Dec 2026',
  },
  'calendar': <String, Object?>{
    'available': true,
    'fileCount': 1,
    'todayCount': 1,
    'nextEvent': <String, Object?>{
      'title': 'Design Review',
      'timeLabel': '15:00 - 15:45',
      'location': 'Studio',
    },
    'todayEvents': <Object?>[
      <String, Object?>{
        'title': 'Design Review',
        'timeLabel': '15:00 - 15:45',
        'location': 'Studio',
      },
    ],
  },
  'media': <String, Object?>{
    'available': true,
    'playing': true,
    'title': 'Midnight City',
    'artist': 'M83',
    'album': 'Hurry Up',
    'artAccentHex': '#A78BFA',
    'spectrum': <double>[0.2, 0.5, 0.8, 0.6, 0.9, 0.4, 0.3, 0.7],
  },
  'lyrics': <String, Object?>{
    'available': true,
    'source': 'lrclib',
    'prev': 'Waiting in a car',
    'current': 'Waiting for a ride in the dark',
    'next': 'The night city grows',
  },
  'weather': <String, Object?>{
    'available': true,
    'city': 'Tokyo',
    'tempC': 17,
    'iconName': 'cloud.sun.fill',
    'daily': <Object?>[
      <String, Object?>{'date': '2026-12-07', 'highC': 18, 'lowC': 10, 'iconName': 'sun.max.fill'},
      <String, Object?>{'date': '2026-12-08', 'highC': 16, 'lowC': 9, 'iconName': 'cloud.rain.fill'},
    ],
  },
  'telemetry': <String, Object?>{
    'cpu': <String, Object?>{'percent': 18, 'tempC': 49},
    'memory': <String, Object?>{'ramPercent': 42},
  },
  'vpn': <String, Object?>{'connected': true, 'activeName': 'Tailscale'},
  'display': <String, Object?>{'nightLight': true, 'nightLightKelvin': 4200},
  'notifications': <String, Object?>{'unread': 2, 'dnd': false},
  'workspaces': <String, Object?>{
    'active': 1,
    'count': 4,
    'items': <Object?>[
      <String, Object?>{'id': 1, 'active': true, 'occupied': true},
      <String, Object?>{'id': 2, 'active': false, 'occupied': true},
      <String, Object?>{'id': 3, 'active': false, 'occupied': false},
    ],
  },
  'palette': <String, Object?>{
    'dark': true,
    'hct': <String, Object?>{'primary': '#38BDF8', 'surface': '#101817'},
  },
};

Future<void> _testQuickJsExecutionIfAvailable(Directory examplesDir) async {
  final probe = QjsLibraryLocator.locate();
  if (!probe.found || probe.libraryPath == null) {
    stdout.writeln('stage4e_examples_test: libdenial_qjs.so unavailable on this host; skipping live QuickJS exec');
    return;
  }
  final libPath = probe.libraryPath!;
  final discovery = discoverScriptPacks(examplesDir);
  final byId = <String, ScriptPackMeta>{
    for (final p in discovery.packs) p.id: p,
  };
  final sampleBus = _sampleBusSnapshot();

  // 1. Validate shell packs (`dms_pro`, `caelestia_pro`)
  for (final shellId in const <String>['dms_pro', 'caelestia_pro']) {
    final pack = byId[shellId]!;
    final sandbox = ScriptIsolateSandbox(libraryPath: libPath, pack: pack);
    try {
      final bundle = loadScriptModuleBundle(
        packId: pack.id,
        packDirectory: Directory(pack.directoryPath),
        entryRelativePath: pack.mainFile,
      );
      final loadRes = await sandbox.load(bundle: bundle);
      _expect(loadRes.ok, '$shellId load ok: ${loadRes.error}');
      _expect(loadRes.settingsSchema.isNotEmpty, '$shellId defines settingsSchema');

      final renderRes = await sandbox.render(
        busSnapshot: sampleBus,
        settings: const <String, Object?>{},
      );
      _expect(renderRes.ok, '$shellId render ok: ${renderRes.error}');

      final validated = validateScriptShellManifest(
        rawOutput: renderRes.output,
        pack: pack,
        settingsSchema: parseScriptSettingsSchema(loadRes.settingsSchema),
        resolveFallback: (id) => id == 'mac' ? macShellManifest : null,
      );
      _expect(
        validated.error == null && validated.manifest != null,
        '$shellId manifest valid: ${validated.error}',
      );
      _expect(
        validated.diagnostics.isEmpty,
        '$shellId zero sanitization warnings: ${validated.diagnostics.join("; ")}',
      );
      if (shellId == 'caelestia_pro') {
        _expect(
          validated.manifest!.screenFrame.enabled,
          'caelestia_pro enables continuous 4-edge screenFrame',
        );
      }
    } finally {
      await sandbox.dispose();
    }
  }

  // 2. Validate `desktop_ambient_suite` (3 surfaces, canvas + dropZone + dragSource)
  {
    final pack = byId['desktop_ambient_suite']!;
    final sandbox = ScriptIsolateSandbox(libraryPath: libPath, pack: pack);
    try {
      final bundle = loadScriptModuleBundle(
        packId: pack.id,
        packDirectory: Directory(pack.directoryPath),
        entryRelativePath: pack.mainFile,
      );
      final loadRes = await sandbox.load(bundle: bundle);
      _expect(loadRes.ok, 'desktop_ambient_suite load ok: ${loadRes.error}');
      final renderRes = await sandbox.render(
        busSnapshot: sampleBus,
        settings: const <String, Object?>{},
      );
      _expect(renderRes.ok, 'desktop_ambient_suite render ok: ${renderRes.error}');
      final validated = validateScriptExtensionSurfaces(
        rawOutput: renderRes.output,
        pack: pack,
      );
      _expect(
        validated.error == null && validated.surfaces.length == 3,
        'desktop_ambient_suite mounts 3 surfaces: ${validated.error}',
      );
      _expect(
        validated.diagnostics.isEmpty,
        'desktop_ambient_suite zero diagnostics: ${validated.diagnostics.join("; ")}',
      );
    } finally {
      await sandbox.dispose();
    }
  }

  // 3. Validate `pomodoro_dashtab` (0 surfaces + 1 dashTab)
  {
    final pack = byId['pomodoro_dashtab']!;
    final sandbox = ScriptIsolateSandbox(libraryPath: libPath, pack: pack);
    try {
      final bundle = loadScriptModuleBundle(
        packId: pack.id,
        packDirectory: Directory(pack.directoryPath),
        entryRelativePath: pack.mainFile,
      );
      final loadRes = await sandbox.load(bundle: bundle);
      _expect(loadRes.ok, 'pomodoro_dashtab load ok: ${loadRes.error}');
      final renderRes = await sandbox.render(
        busSnapshot: sampleBus,
        settings: const <String, Object?>{},
      );
      _expect(renderRes.ok, 'pomodoro_dashtab render ok: ${renderRes.error}');
      final surf = validateScriptExtensionSurfaces(
        rawOutput: renderRes.output,
        pack: pack,
      );
      _expect(surf.error == null && surf.surfaces.isEmpty, 'pomodoro_dashtab mounts 0 standalone surfaces');
      final diags = <String>[];
      final tabs = extractAndSanitizeScriptDashTabs(
        rawOutput: renderRes.output,
        grantedPermissions: pack.permissions,
        diagnostics: diags,
        ownerPackId: pack.id,
      );
      _expect(tabs.length == 1 && diags.isEmpty, 'pomodoro_dashtab emits 1 clean dashTab');
    } finally {
      await sandbox.dispose();
    }
  }

  // 4. Validate `quick_calc_launcher` through ShellScriptManager.searchLauncher
  final tmpRoot = Directory.systemTemp.createTempSync('denial_calc_mgr_');
  try {
    installLocalScriptPack(
      rootDirectory: tmpRoot,
      sourcePath: byId['quick_calc_launcher']!.directoryPath,
    );
    final bus = ShellDataBus();
    final actions = ShellActionDispatcher();
    final registry = ShellManifestRegistry()..registerBuiltin(macShellManifest);
    final manager = ShellScriptManager(
      rootDirectory: tmpRoot,
      bus: bus,
      actions: actions,
      registry: registry,
    );
    await manager.start();
    try {
      final mathItems = await manager.searchLauncher('= 24 * 60');
      _expect(
        mathItems.isNotEmpty && mathItems.first.name == '= 1440',
        'quick_calc_launcher evaluates = 24 * 60 -> 1440 (got ${mathItems.map((e) => e.name).toList()})',
      );
      final divItems = await manager.searchLauncher('= 1920 / 16');
      _expect(
        divItems.isNotEmpty && divItems.first.name == '= 120',
        'quick_calc_launcher evaluates = 1920 / 16 -> 120',
      );
      final tempItems = await manager.searchLauncher('= 72 f to c');
      _expect(
        tempItems.isNotEmpty && tempItems.first.name.contains('22.22'),
        'quick_calc_launcher converts = 72 f to c (got ${tempItems.map((e) => e.name).toList()})',
      );
      final fxItems = await manager.searchLauncher('= 100 usd');
      _expect(
        fxItems.length >= 2 && fxItems.first.actionId == 'clipboard.set_text',
        'quick_calc_launcher converts = 100 usd with clipboard.set_text action',
      );
    } finally {
      await manager.stop();
    }
  } finally {
    tmpRoot.deleteSync(recursive: true);
  }
}

Future<void> main() async {
  final examplesDir = _findExamplesDirectory();
  _testDiscoveryMetadataAndInstaller(examplesDir);
  await _testQuickJsExecutionIfAvailable(examplesDir);
  stdout.writeln('stage4e_examples_test passed');
}
