import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:denial_module_engine/kit_options.dart';
import 'package:denial_module_engine/mod_schema.dart';
import 'package:denial_module_engine/shell_script_runtime.dart';
import 'package:denial_module_engine/shell_surface_manifest.dart';
import 'package:denial_services/shell_action_envelope.dart';
import 'package:denial_services/shell_data_bus.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('script_stage4c_commit2_test failed: $message');
  }
}

void _testAssetResolverSecurity() {
  final tmp = Directory.systemTemp.createTempSync('denial_asset_test_');
  try {
    final packDir = Directory('${tmp.path}/pack')..createSync();
    final asset = File('${packDir.path}/icons/logo.svg')
      ..createSync(recursive: true)
      ..writeAsStringSync('<svg/>');
    final outside = File('${tmp.path}/secret.svg')..writeAsStringSync('<svg/>');
    final symlink = Link('${packDir.path}/icons/escape.svg');
    try {
      symlink.createSync(outside.path);
    } on FileSystemException {
      // Symlinks might not be allowed in some environments.
    }

    KitModAssetResolver.registerPackRoot('demo', packDir.path);
    final ok = KitModAssetResolver.resolveUrlOrPath('pack://demo/icons/logo.svg');
    _expect(
      ok == asset.resolveSymbolicLinksSync(),
      'Expected pack://demo/icons/logo.svg to resolve cleanly, got $ok',
    );
    _expect(
      KitModAssetResolver.resolveUrlOrPath('pack://demo/../secret.svg') == null,
      'Must reject .. traversal in pack:// URI',
    );
    _expect(
      KitModAssetResolver.resolveUrlOrPath('pack://demo/icons/escape.svg') == null,
      'Must reject symlink escape outside pack root',
    );
  } finally {
    KitModAssetResolver.unregisterPackRoot('demo');
    tmp.deleteSync(recursive: true);
  }
}

void _testCanvasTransformAndImageSchema() {
  final cmds = KitModCanvasCommand.parseList(<Object?>[
    <String, Object?>{'op': 'save'},
    <String, Object?>{'op': 'translate', 'x': 12, 'y': 24},
    <String, Object?>{'op': 'rotate', 'deg': 45},
    <String, Object?>{'op': 'scale', 'x': 1.5, 'y': 1.5},
    <String, Object?>{'op': 'image', 'src': 'pack://demo/bg.png', 'w': 64, 'h': 32},
    <String, Object?>{'op': 'text', 'text': 'Hi', 'valign': 'middle', 'maxWidth': 100, 'tabularFigures': true},
    <String, Object?>{'op': 'restore'},
  ]);
  _expect(cmds.length == 7, 'Expected 7 canvas commands, got ${cmds.length}');
  _expect(cmds[0].kind == KitModCanvasCommandKind.save, 'Expected save');
  _expect(cmds[1].kind == KitModCanvasCommandKind.translate, 'Expected translate');
  _expect(cmds[2].kind == KitModCanvasCommandKind.rotate, 'Expected rotate');
  _expect(cmds[3].kind == KitModCanvasCommandKind.scale, 'Expected scale');
  _expect(cmds[4].kind == KitModCanvasCommandKind.image, 'Expected image');
  _expect(cmds[6].kind == KitModCanvasCommandKind.restore, 'Expected restore');
}

void _testExtendedOptionsAndVisibleWhen() {
  final colorOpt = KitPartOption.color(
    key: 'accent',
    label: 'Accent',
    defaultValue: '#4DA3FF',
    visibleWhen: <String, Object?>{'mode': 'custom'},
  );
  final listOpt = KitPartOption.stringList(
    key: 'tags',
    label: 'Tags',
    defaultValue: const <String>['a'],
  );
  final secretOpt = KitPartOption.secret(
    key: 'token',
    label: 'Token',
    maxLength: 8,
  );
  _expect(colorOpt.sanitize('#ff00aa') == '#ff00aa', 'Color hex should sanitize');
  _expect(colorOpt.sanitize('bad') == '#4DA3FF', 'Invalid color falls back');
  _expect(!colorOpt.isVisibleWith(<String, Object?>{'mode': 'auto'}), 'Hidden when mode=auto');
  _expect(colorOpt.isVisibleWith(<String, Object?>{'mode': 'custom'}), 'Shown when mode=custom');
  _expect(
    (listOpt.sanitize(<Object?>[' x ', '', 'y']) as List).length == 2,
    'stringList strips empty strings',
  );
  _expect(
    secretOpt.sanitize('1234567890') == '12345678',
    'secret enforces maxLength',
  );
}

void _testFineGrainedScriptBus() {
  final bus = ShellDataBus();
  var alphaCount = 0;
  var betaCount = 0;
  var allCount = 0;
  final s1 = bus.subscribe(<String>['script.alpha.count'], () => alphaCount++);
  final s2 = bus.subscribe(<String>['script.beta.count'], () => betaCount++);
  final s3 = bus.subscribe(<String>['script'], () => allCount++);

  bus.publishScript('alpha', 'count', 1);
  _expect(alphaCount == 1 && betaCount == 0 && allCount == 1, 'Fine-grained isolation alpha');
  bus.publishScript('beta', 'count', 2);
  _expect(alphaCount == 1 && betaCount == 1 && allCount == 2, 'Fine-grained isolation beta');

  s1.cancel();
  s2.cancel();
  s3.cancel();
}

void _testDashTabsAndPanelSlots() {
  final reg = ShellManifestRegistry();
  reg.setExtensionDashTabs('ext_a', <KitModNode>[
    const KitModNode(id: 'ext_tab_1', kind: KitModNodeKind.column, text: 'Notes'),
  ]);
  _expect(reg.extensionDashTabs.length == 1, 'Extension dashTab should register');

  reg.setExtensionSurfaces('ext_b', <ShellSurfaceSpec>[
    ShellSurfaceSpec(
      id: 'ext_b_cc',
      role: ShellSurfaceRole.panel,
      slot: 'customSlot',
      root: const KitModNode(id: 'cc_root', kind: KitModNodeKind.column),
    ),
  ]);
  final resolved = reg.resolveSurfaceForSlot('mac', 'customSlot');
  _expect(resolved?.id == 'ext_b_cc', 'resolveSurfaceForSlot falls back to extension slot');

  reg.removeExtensionSurfaces('ext_a');
  reg.removeExtensionSurfaces('ext_b');
  _expect(reg.extensionDashTabs.isEmpty, 'DashTabs should clear on extension removal');
}

Future<void> _testLiveSandboxReloadStateAndActionPromise() async {
  final tmp = Directory.systemTemp.createTempSync('denial_stage4c2_');
  try {
    final extDir = Directory('${tmp.path}/extensions/ext_demo')
      ..createSync(recursive: true);
    File('${extDir.path}/package.json').writeAsStringSync(
      jsonEncode(<String, Object?>{
        'id': 'ext_demo',
        'name': 'Stage 4C Demo',
        'mode': 'widget',
        'permissions': <String>['system.notify'],
      }),
    );
    File('${extDir.path}/index.js').writeAsStringSync(r'''
      var reloaded = false;
      var unloaded = false;
      module.exports = {
        onBeforeReload: function () {
          state.set('savedCounter', (state.get('savedCounter', 0) || 0) + 10);
        },
        onUnload: function () {
          unloaded = true;
        },
        render: function (ctx) {
          return {
            dashTabs: [
              { id: 'tab_demo', label: 'Demo', root: ui.markdown('# Hello') }
            ],
            surfaces: [
              ui.surface({
                id: 'demo_surface',
                role: 'desktopLayer',
                root: ui.dropZone([
                  ui.select({
                    id: 'sel_1',
                    options: [{ value: 'a', label: 'A' }],
                    selectedValue: 'a'
                  }),
                  ui.image(ctx.pack.assetUrl('icon.svg')),
                  ui.text('counter=' + String(state.get('savedCounter', 0)))
                ], {
                  mimeTypes: ['text/uri-list'],
                  translateX: 4,
                  scale: 1.0,
                  tooltip: 'Drop here'
                })
              })
            ]
          };
        }
      };
    ''');

    final bus = ShellDataBus();
    final actions = ShellActionDispatcher();
    actions.registerHandler('demo.echo', (env) async {
      return ShellActionResult.ok(<String, Object?>{'echo': env.stringParam('msg') ?? ''});
    });
    final reg = ShellManifestRegistry();
    final manager = ShellScriptManager(
      rootDirectory: tmp,
      bus: bus,
      actions: actions,
      registry: reg,
    );
    await manager.start(owner: Object());
    if (!manager.isRuntimeAvailable) {
      stdout.writeln('SKIP live QuickJS Stage 4C Commit 2 tests (libdenial_qjs.so unavailable)');
      await manager.stop();
      return;
    }

    final status = manager.statusSnapshot();
    final packs = status['packs'] as List;
    _expect(packs.length == 1, 'Expected 1 loaded pack, got ${packs.length}');
    _expect(reg.extensionDashTabs.length == 1, 'Expected JS dashTab registered');
    final surf = reg.extensionSurfaces['ext_demo']?.first;
    _expect(surf != null, 'Expected demo_surface registered');
    _expect(surf!.root.kind == KitModNodeKind.dropZone, 'Expected dropZone root');
    _expect(surf.root.tooltip == 'Drop here', 'Expected tooltip preserved');
    _expect(surf.root.translateX == 4, 'Expected translateX preserved');

    // Rewrite index.js keeping _localState across hot reload
    File('${extDir.path}/index.js').writeAsStringSync(r'''
      var promiseResult = null;
      actions.dispatch('demo.echo', { msg: 'ok42' }).then(function (res) {
        promiseResult = res;
        bus.publish('echoOk', res && res.data && res.data.echo);
      });
      module.exports = function (ctx) {
        return ui.surface({
          id: 'demo_surface',
          role: 'desktopLayer',
          root: ui.text('after_reload=' + String(state.get('savedCounter', 0)))
        });
      };
    ''');
    await manager.reloadPack('ext_demo');
    await Future<void>.delayed(const Duration(milliseconds: 120));
    final reloadedSurf = reg.extensionSurfaces['ext_demo']?.first;
    _expect(
      reloadedSurf?.root.text == 'after_reload=10',
      'Hot reload must preserve savedCounter via onBeforeReload, got ${reloadedSurf?.root.text}',
    );
    final scriptSnap = bus.readTopic('script')['ext_demo'] as Map?;
    _expect(
      scriptSnap?['echoOk'] == 'ok42',
      'actions.dispatch Promise should resolve with action data, got $scriptSnap',
    );

    await manager.stop();
  } finally {
    tmp.deleteSync(recursive: true);
  }
}

Future<void> main() async {
  _testAssetResolverSecurity();
  _testCanvasTransformAndImageSchema();
  _testExtendedOptionsAndVisibleWhen();
  _testFineGrainedScriptBus();
  _testDashTabsAndPanelSlots();
  await _testLiveSandboxReloadStateAndActionPromise();
  stdout.writeln('script_stage4c_commit2_test passed');
}
