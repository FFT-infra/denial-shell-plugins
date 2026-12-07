import 'dart:convert';
import 'dart:io';

import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_studio_ui/studio_databus_helpers.dart';
import 'package:denial_studio_ui/studio_script_pack_bridge.dart';
import 'package:denial_studio_ui/studio_surface_exporter.dart';
import 'package:denial_studio_ui/studio_tree_ops.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('studio2_tree_and_export_test failed: $message');
  }
}

void _expectThrowsArgumentError(void Function() fn, String label) {
  var threw = false;
  try {
    fn();
  } on ArgumentError {
    threw = true;
  }
  _expect(threw, 'Expected ArgumentError for $label');
}

KitModNode _sampleTree() => const KitModNode(
  id: 'root',
  kind: KitModNodeKind.column,
  children: <KitModNode>[
    KitModNode(
      id: 'col_a',
      kind: KitModNodeKind.column,
      children: <KitModNode>[
        KitModNode(id: 'leaf_1', kind: KitModNodeKind.text, text: 'First'),
        KitModNode(id: 'leaf_2', kind: KitModNodeKind.text, text: 'Second'),
      ],
    ),
    KitModNode(
      id: 'card_b',
      kind: KitModNodeKind.card,
      children: <KitModNode>[
        KitModNode(id: 'icon_1', kind: KitModNodeKind.icon, icon: 'cpu'),
      ],
    ),
  ],
);

void _testMoveAndInsertTreeOps() {
  final tree = _sampleTree();
  _expect(canAcceptChildNode(KitModNodeKind.column), 'column accepts children');
  _expect(canAcceptChildNode(KitModNodeKind.card), 'card accepts children');
  _expect(!canAcceptChildNode(KitModNodeKind.text), 'text rejects children');
  _expect(!canAcceptChildNode(KitModNodeKind.icon), 'icon rejects children');

  final movedBefore = moveModNodeInTree(
    tree,
    draggedId: 'leaf_2',
    targetId: 'leaf_1',
    position: ModTreeDropPosition.before,
  );
  _expect(
    movedBefore.findById('col_a')!.children.map((c) => c.id).join(',') == 'leaf_2,leaf_1',
    'leaf_2 should move before leaf_1',
  );

  final movedAfter = moveModNodeInTree(
    tree,
    draggedId: 'leaf_1',
    targetId: 'icon_1',
    position: ModTreeDropPosition.after,
  );
  _expect(
    movedAfter.findById('col_a')!.children.map((c) => c.id).join(',') == 'leaf_2' &&
        movedAfter.findById('card_b')!.children.map((c) => c.id).join(',') == 'icon_1,leaf_1',
    'leaf_1 should move after icon_1 inside card_b',
  );

  final nestedInside = moveModNodeInTree(
    tree,
    draggedId: 'leaf_2',
    targetId: 'card_b',
    position: ModTreeDropPosition.inside,
  );
  _expect(
    nestedInside.findById('card_b')!.children.length == 2 &&
        nestedInside.findById('card_b')!.children.last.id == 'leaf_2',
    'leaf_2 should nest inside card_b',
  );

  // Descendant-cycle prevention, self-drop, and non-container inside guards.
  final nestedTree = moveModNodeInTree(
    tree,
    draggedId: 'card_b',
    targetId: 'col_a',
    position: ModTreeDropPosition.inside,
  );
  final cycleAttempt = moveModNodeInTree(
    nestedTree,
    draggedId: 'col_a',
    targetId: 'icon_1',
    position: ModTreeDropPosition.inside,
  );
  _expect(cycleAttempt.toJson().toString() == nestedTree.toJson().toString(), 'Cycle drop guard');
  _expect(
    moveModNodeInTree(tree, draggedId: 'col_a', targetId: 'col_a', position: ModTreeDropPosition.inside)
            .toJson()
            .toString() ==
        tree.toJson().toString(),
    'Self drop guard',
  );
  _expect(
    moveModNodeInTree(tree, draggedId: 'icon_1', targetId: 'leaf_1', position: ModTreeDropPosition.inside)
            .toJson()
            .toString() ==
        tree.toJson().toString(),
    'Non-container leaf inside guard',
  );

  final inserted = insertModNodeInTree(
    tree,
    newNode: const KitModNode(id: 'badge_new', kind: KitModNodeKind.text, text: 'New'),
    targetId: 'leaf_2',
    position: ModTreeDropPosition.before,
  );
  _expect(
    inserted.findById('col_a')!.children.map((c) => c.id).join(',') == 'leaf_1,badge_new,leaf_2',
    'New node should insert before leaf_2',
  );
}

void _testSurfaceExporterRoundTrip() {
  final mod = KitModSpec(
    id: 'demo.bar_status',
    name: 'Demo Bar',
    description: 'Exporter test',
    icon: 'cpu',
    hosts: const <KitModHost>{KitModHost.bar, KitModHost.widget},
    root: _sampleTree(),
  );
  const wifiPage = ShellPanelSubpageSpec(
    id: 'wifi',
    title: 'Wi-Fi Networks',
    zhTitle: '无线网络',
    root: KitModNode(id: 'wifi_root', kind: KitModNodeKind.text, text: 'SSID'),
  );
  const btPage = ShellPanelSubpageSpec(
    id: 'bluetooth',
    title: 'Bluetooth Devices',
    zhTitle: '蓝牙设备',
    root: KitModNode(id: 'bt_root', kind: KitModNodeKind.text, text: 'Devices'),
  );

  final surface = buildExportableShellSurfaceSpec(
    mod: mod,
    surfaceId: 'demo.surface.bottom',
    slot: 'statusStrip',
    role: ShellSurfaceRole.bar,
    edge: ShellSurfaceEdge.bottom,
    thickness: 40,
    material: ShellSurfaceMaterial.liquidGlass,
    cornerRadius: 16,
    subpages: const <String, ShellPanelSubpageSpec>{'wifi': wifiPage, 'bluetooth': btPage},
  );

  final rt = ShellSurfaceSpec.fromJson(jsonDecode(exportSurfaceBundleJson(surface)));
  _expect(rt != null, 'ShellSurfaceSpec.fromJson must succeed');
  _expect(rt!.id == 'demo.surface.bottom' && rt.slot == 'statusStrip' && rt.role == ShellSurfaceRole.bar, 'Identity/role preserved');
  _expect(
    rt.placement.mode == ShellPlacementMode.edge &&
        rt.placement.edge == ShellSurfaceEdge.bottom &&
        rt.placement.thickness == 40 &&
        rt.chrome.edgeAttachment == ShellEdgeAttachment.bottomEdge &&
        rt.chrome.cornerRadius == 16,
    'Edge placement and chrome must round-trip',
  );
  _expect(
    rt.subpages.length == 2 &&
        rt.subpages['wifi']?.title == 'Wi-Fi Networks' &&
        rt.subpages['bluetooth']?.root.id == 'bt_root' &&
        rt.root.findById('leaf_2')?.text == 'Second',
    'Subpages and root tree must round-trip cleanly',
  );

  final manifestJson = exportSurfaceBundleJson(surface, asFullManifest: true, manifestId: 'demo.manifest', manifestName: 'Demo Manifest');
  final parsedManifest = ShellManifest.fromJson(jsonDecode(manifestJson));
  _expect(
    parsedManifest != null && parsedManifest.id == 'demo.manifest' && parsedManifest.surfaceById('demo.surface.bottom')?.subpages.length == 2,
    'Full manifest export must round-trip via ShellManifest.fromJson',
  );

  final tmp = Directory.systemTemp.createTempSync('denial_studio_export_');
  try {
    final diskRes = exportSurfaceExtensionPackToDisk(
      rootDirectory: tmp,
      surface: surface,
      packId: 'my_demo_ext',
      name: 'My Demo Ext',
    );
    _expect(
      diskRes.packId == 'my_demo_ext' &&
          File('${diskRes.directoryPath}/package.json').existsSync() &&
          File('${diskRes.directoryPath}/surfaces.json').existsSync() &&
          File('${diskRes.directoryPath}/index.js').existsSync(),
      'Disk export must create valid extension pack skeleton',
    );
  } finally {
    tmp.deleteSync(recursive: true);
  }
}

Future<void> _testScriptPackSessionContainmentAndSync() async {
  final tmp = Directory.systemTemp.createTempSync('denial_studio_pack_');
  try {
    final packDir = Directory('${tmp.path}/shells/my_shell')
      ..createSync(recursive: true);
    final outsideFile = File('${tmp.path}/outside_secret.js')
      ..writeAsStringSync('console.log("secret");');

    File('${packDir.path}/package.json').writeAsStringSync(
      '{"id":"my_shell","name":"My Shell","mode":"shell","main":"index.js"}\n',
    );
    File('${packDir.path}/index.js').writeAsStringSync(
      'var s = require("./surfaces.js"); module.exports = function () { return { surfaces: s.SURFACES }; };\n',
    );
    File('${packDir.path}/surfaces.js').writeAsStringSync(
      'exports.SURFACES = [\n  {\n    "id": "my_shell.bar",\n    "role": "bar",\n    "root": { "id": "old_root", "kind": "row" }\n  }\n];\n',
    );
    Directory('${packDir.path}/src').createSync();
    File('${packDir.path}/src/helpers.js').writeAsStringSync('exports.ok = true;\n');
    File('${packDir.path}/README.txt').writeAsStringSync('ignore non-js');

    final escapeLink = Link('${packDir.path}/escape.js');
    var createdSymlink = false;
    try {
      escapeLink.createSync(outsideFile.path);
      createdSymlink = true;
    } on FileSystemException {
      // Symlinks may be restricted in some environments.
    }

    final meta = ScriptPackMeta(
      id: 'my_shell',
      name: 'My Shell',
      zhName: '我的外壳',
      mode: ScriptPackMode.shell,
      directoryPath: packDir.path,
      entryFilePath: '${packDir.path}/index.js',
    );
    final reg = ShellManifestRegistry();
    final mgr = ShellScriptManager(rootDirectory: tmp, registry: reg);
    final session = StudioScriptPackSession(meta, scriptManager: mgr, registry: reg);

    _expect(session.resolveSafeFile('../outside_secret.js') == null, 'Reject ..');
    _expect(session.resolveSafeFile('src/../../outside_secret.js') == null, 'Reject nested ..');
    _expect(session.resolveSafeFile('/etc/passwd') == null, 'Reject absolute path');
    _expect(session.resolveSafeFile('.hidden.js') == null, 'Reject dotfile');
    _expect(session.resolveSafeFile('README.txt') == null, 'Reject non-js/json');
    if (createdSymlink) {
      _expect(session.resolveSafeFile('escape.js') == null, 'Reject escape symlink');
    }
    _expectThrowsArgumentError(() => session.readFile('../outside_secret.js'), 'readFile ..');
    _expectThrowsArgumentError(() => session.updateDraft('src/../../bad.js', 'hack'), 'updateDraft ..');

    final files = session.listEditableFiles();
    _expect(
      files.contains('index.js') &&
          files.contains('surfaces.js') &&
          files.contains('package.json') &&
          files.contains('src/helpers.js') &&
          !files.contains('README.txt') &&
          !files.contains('escape.js'),
      'Editable file list mismatch: $files',
    );

    // Dirty buffer, revert, and save.
    final initialIndex = session.readFile('index.js');
    _expect(!session.isDirty, 'Clean immediately after read');
    session.updateDraft('index.js', '$initialIndex// dirty\n');
    _expect(session.isFileDirty('index.js'), 'Dirty flag must reflect edit');
    _expect(session.revertFile('index.js') == initialIndex, 'Revert restores disk');
    _expect(!session.isDirty, 'Clean after revert');

    await session.saveFile('src/helpers.js', content: 'exports.ok = 42;\n', reload: false);
    _expect(
      File('${packDir.path}/src/helpers.js').readAsStringSync() ==
          'exports.ok = 42;\n',
      'saveFile must write inside pack directory',
    );

    // Bidirectional sync: apply new visual root back into surfaces.js.
    final updatedMod = KitModSpec(
      id: 'pack.my_shell.bar',
      name: 'My Shell Bar',
      description: 'Sync test',
      icon: 'cpu',
      hosts: const <KitModHost>{KitModHost.bar},
      root: const KitModNode(
        id: 'synced_row',
        kind: KitModNodeKind.row,
        children: <KitModNode>[
          KitModNode(id: 'clk', kind: KitModNodeKind.text, text: '{{time.hhmm}}'),
        ],
      ),
    );
    final syncRes = await session.applyVisualTreeToPack(
      updatedMod,
      host: KitModHost.bar,
      surfaceId: 'my_shell.bar',
      reload: false,
    );
    _expect(
      syncRes.ok && syncRes.targetFile == 'surfaces.js',
      'Should patch surfaces.js in place',
    );
    final reloaded = session.loadLiveSurfaceAsModSpec(surfaceId: 'my_shell.bar');
    _expect(
      reloaded != null && reloaded.root.findById('clk')?.text == '{{time.hhmm}}',
      'Disk fallback should reflect newly synced tree',
    );

    // Pure-Dart DataBus path helper sanity check.
    final paths = extractDataBusDottedPaths(
      const <String, Object?>{
        'media': <String, Object?>{'title': 'Track', 'playing': true},
      },
      'title',
    );
    _expect(
      paths.length == 1 && paths.first == 'media.title',
      'extractDataBusDottedPaths must match nested fields',
    );
  } finally {
    tmp.deleteSync(recursive: true);
  }
}

Future<void> main() async {
  _testMoveAndInsertTreeOps();
  _testSurfaceExporterRoundTrip();
  await _testScriptPackSessionContainmentAndSync();
  stdout.writeln('studio2_tree_and_export_test: ALL PASS');
}
