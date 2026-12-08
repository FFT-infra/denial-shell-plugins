import 'dart:convert';
import 'dart:io';

import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_studio_ui/studio_material_targets.dart';
import 'package:denial_studio_ui/studio_script_pack_bridge.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('e3_studio_sync_and_material_test failed: $message');
  }
}

Future<void> _testClonerSurfacesJsonBlueprintAndSync(Directory tmp) async {
  final clone = cloneManifestToScriptPack(
    rootDirectory: tmp,
    manifest: macShellManifest,
    targetId: 'cloned_mac_e3',
  );
  _expect(
    clone.files.contains('surfaces.json') && !clone.files.contains('surfaces.js'),
    'cloner files list emits surfaces.json instead of surfaces.js',
  );
  _expect(
    !File('${clone.directoryPath}/surfaces.js').existsSync(),
    'no surfaces.js written on new clone',
  );

  final surfacesRaw =
      File('${clone.directoryPath}/surfaces.json').readAsStringSync();
  final decoded = jsonDecode(surfacesRaw) as Map<String, Object?>;
  _expect(
    decoded['settingsBlueprint'] is Map &&
        (decoded['settingsBlueprint'] as Map).isNotEmpty,
    'cloned surfaces.json preserves macShellManifest settingsBlueprint',
  );
  final indexJs = File('${clone.directoryPath}/index.js').readAsStringSync();
  _expect(
    indexJs.contains("require('./surfaces.json')") &&
        indexJs.contains('settings.defineLayout(pack.settingsBlueprint)') &&
        indexJs.contains('settingsBlueprint: pack.settingsBlueprint'),
    'index.js loads ./surfaces.json and forwards settingsBlueprint',
  );

  final meta = ScriptPackMeta(
    id: clone.packId,
    name: 'Cloned Mac',
    zhName: '克隆 Mac',
    mode: ScriptPackMode.shell,
    directoryPath: clone.directoryPath,
    entryFilePath: '${clone.directoryPath}/index.js',
  );
  final reg = ShellManifestRegistry();
  final mgr = ShellScriptManager(rootDirectory: tmp, registry: reg);
  final session = StudioScriptPackSession(meta, scriptManager: mgr, registry: reg);

  _expect(
    session.syncMode == StudioPackSyncMode.declarativeJson && !session.isCodeOwned,
    'cloned surfaces.json pack detected as declarativeJson',
  );

  final surfacesList = decoded['surfaces'] as List;
  final firstSurfaceId = (surfacesList.first as Map)['id'] as String;
  final loaded = session.loadLiveSurfaceAsModSpec(surfaceId: firstSurfaceId);
  _expect(loaded != null, 'loads surface from disk surfaces.json');

  final edited = loaded!.copyWith(
    root: const KitModNode(
      id: 'e3_updated_root',
      kind: KitModNodeKind.row,
      children: <KitModNode>[
        KitModNode(id: 'e3_clk', kind: KitModNodeKind.text, text: '{{time.hhmm}}'),
      ],
    ),
  );
  final res = await session.applyVisualTreeToPack(
    edited,
    host: edited.hosts.first,
    surfaceId: firstSurfaceId,
    reload: false,
  );
  _expect(
    res.ok &&
        res.targetFile == 'surfaces.json' &&
        res.syncMode == StudioPackSyncMode.declarativeJson,
    'visual tree patches surfaces.json cleanly',
  );

  final afterRaw =
      File('${clone.directoryPath}/surfaces.json').readAsStringSync();
  final afterDecoded = jsonDecode(afterRaw) as Map<String, Object?>;
  _expect(
    afterDecoded['settingsBlueprint'] is Map &&
        (afterDecoded['settingsBlueprint'] as Map).isNotEmpty &&
        afterDecoded['look'] == decoded['look'],
    'patching surfaces.json preserves settingsBlueprint and look',
  );
  final reloaded = session.loadLiveSurfaceAsModSpec(surfaceId: firstSurfaceId);
  _expect(
    reloaded != null && reloaded.root.findById('e3_clk')?.text == '{{time.hhmm}}',
    'reloaded surface reflects updated tree in surfaces.json',
  );
}

Future<void> _testCodeOwnedPackNeverWritesStudioLayout(Directory tmp) async {
  final packDir = Directory('${tmp.path}/extensions/dynamic_js_pack')
    ..createSync(recursive: true);
  File('${packDir.path}/package.json').writeAsStringSync(
    '{"id":"dynamic_js_pack","name":"Dynamic Pack","mode":"widget","main":"index.js"}\n',
  );
  File('${packDir.path}/index.js').writeAsStringSync(
    'module.exports = function () { return { surfaces: [{ id: "dyn.card", role: "desktopLayer", root: { id: "r", kind: "text", text: "Hi" } }] }; };\n',
  );

  final meta = ScriptPackMeta(
    id: 'dynamic_js_pack',
    name: 'Dynamic Pack',
    zhName: '动态包',
    mode: ScriptPackMode.widget,
    directoryPath: packDir.path,
    entryFilePath: '${packDir.path}/index.js',
  );
  final reg = ShellManifestRegistry();
  final mgr = ShellScriptManager(rootDirectory: tmp, registry: reg);
  final session = StudioScriptPackSession(meta, scriptManager: mgr, registry: reg);

  _expect(
    session.syncMode == StudioPackSyncMode.codeOwned && session.isCodeOwned,
    'dynamic JS pack without surfaces.json/.js detected as codeOwned',
  );

  const edited = KitModSpec(
    id: 'pack.dynamic_js_pack.dyn.card',
    name: 'Dynamic Card',
    description: 'Dynamic test',
    icon: 'code',
    hosts: <KitModHost>{KitModHost.widget},
    root: KitModNode(id: 'r', kind: KitModNodeKind.text, text: 'Edited'),
  );
  final res = await session.applyVisualTreeToPack(
    edited,
    host: KitModHost.widget,
    surfaceId: 'dyn.card',
    reload: false,
  );
  _expect(
    !res.ok && res.isCodeOwned && res.syncMode == StudioPackSyncMode.codeOwned,
    'codeOwned pack rejects visual tree overwrite cleanly',
  );
  _expect(
    !File('${packDir.path}/studio_layout.json').existsSync(),
    'never creates dead studio_layout.json file',
  );
}

void _testMaterialSurfaceCategorization() {
  final desktopIds = extractDesktopWidgetIdsFromStore(<String, dynamic>{
    'desktopWidgets': <Object?>[
      <String, Object?>{'id': 'clock_1', 'kind': 'clock'},
      <String, Object?>{'id': 'weather_la', 'kind': 'weather'},
    ],
  });
  _expect(
    desktopIds.length == 2 && desktopIds.contains('weather_la'),
    'extractDesktopWidgetIdsFromStore extracts desktop widget ids',
  );

  final extraBarInstance = ShellSurfaceInstanceConfig(
    surfaceId: 'bar.secondary',
    kind: ShellSurfaceInstanceKind.bar,
    name: 'Secondary Bar',
  );
  final extraDockInstance = ShellSurfaceInstanceConfig(
    surfaceId: 'dock.side',
    kind: ShellSurfaceInstanceKind.dock,
    name: 'Side Dock',
  );
  final targets = collectStudioMaterialTargets(
    manifest: macShellManifest,
    instances: <ShellSurfaceInstanceConfig>[extraBarInstance, extraDockInstance],
    desktopWidgetIds: desktopIds,
    overriddenSurfaceIds: const <String>['user.desktop.clock_1'],
  );

  final bars = targets.where((t) => t.category == StudioMaterialCategory.bar).toList();
  final docks = targets.where((t) => t.category == StudioMaterialCategory.dock).toList();
  final islands =
      targets.where((t) => t.category == StudioMaterialCategory.island).toList();
  final panels =
      targets.where((t) => t.category == StudioMaterialCategory.panel).toList();
  final cards = targets.where((t) => t.category == StudioMaterialCategory.card).toList();

  _expect(
    bars.any((t) => t.surfaceId == 'bar.secondary') &&
        docks.any((t) => t.surfaceId == 'dock.side') &&
        islands.isNotEmpty &&
        panels.isNotEmpty &&
        cards.any((t) => t.surfaceId == 'user.desktop.clock_1') &&
        cards.any((t) => t.surfaceId == 'user.desktop.weather_la'),
    'collectStudioMaterialTargets cleanly splits Bar/Dock/Island/Panel/Card targets',
  );
  _expect(
    StudioMaterialCategory.bar.fallbackTier == KitTier.dock &&
        StudioMaterialCategory.dock.fallbackTier == KitTier.dock &&
        StudioMaterialCategory.island.fallbackTier == KitTier.popover &&
        StudioMaterialCategory.panel.fallbackTier == KitTier.popover &&
        StudioMaterialCategory.card.fallbackTier == KitTier.card,
    'category fallbackTier mapping matches design spec',
  );
}

Future<void> main() async {
  final tmp = Directory.systemTemp.createTempSync('denial_e3_test_');
  try {
    await _testClonerSurfacesJsonBlueprintAndSync(tmp);
    await _testCodeOwnedPackNeverWritesStudioLayout(tmp);
    _testMaterialSurfaceCategorization();
    stdout.writeln('e3_studio_sync_and_material_test: ALL PASS');
  } finally {
    tmp.deleteSync(recursive: true);
  }
}
