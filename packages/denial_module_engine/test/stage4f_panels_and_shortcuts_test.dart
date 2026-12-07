import 'dart:convert';
import 'dart:io';

import 'package:denial_module_engine/core_shell_manifests.dart';
import 'package:denial_module_engine/shell_script_runtime.dart';
import 'package:denial_module_engine/shell_surface_manifest.dart';
import 'package:denial_module_engine/src/script/script_pack_bridge.dart';
import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_services/shell_action_envelope.dart';
import 'package:denial_services/shell_data_bus.dart';

void _expect(bool cond, String msg) {
  if (!cond) {
    throw StateError('stage4f_panels_and_shortcuts_test failed: $msg');
  }
}

Future<void> _testPanelValidationAndRegistryResolution() async {
  final pack = ScriptPackMeta(
    id: 'panel_pack',
    name: 'Panel Pack',
    zhName: '面板扩展',
    mode: ScriptPackMode.widget,
    directoryPath: '/tmp',
    entryFilePath: '/tmp/index.js',
    permissions: const <String>{},
    contributions: const ScriptPackContributions(
      panelSlots: <String>['quickDrawer'],
      actions: <ScriptActionContribution>[
        ScriptActionContribution(
          id: 'script.panel_pack.ping',
          title: 'Ping Panel',
          shortcut: 'Ctrl+Alt+P',
        ),
        ScriptActionContribution(
          id: 'script.panel_pack.panel.quickDrawer',
          shortcut: 'Super+D',
        ),
      ],
    ),
  );

  // 1. Collects BOTH `panels` (bare ui node in Map form) and `surfaces`,
  // defaulting panel role/layer/slot/id/placement/chrome cleanly and stripping
  // ungranted `system.exec` inside panels.
  final validated = validateScriptExtensionSurfaces(
    rawOutput: <String, Object?>{
      'surfaces': <Object?>[
        <String, Object?>{
          'id': 'panel_pack.desktop_badge',
          'role': 'desktopLayer',
          'root': <String, Object?>{'id': 'b1', 'kind': 'text', 'text': 'Badge'},
        },
      ],
      'panels': <String, Object?>{
        'quickDrawer': <String, Object?>{
          'id': 'panel_root',
          'kind': 'column',
          'children': <Object?>[
            <String, Object?>{
              'id': 'danger_btn',
              'kind': 'button',
              'text': 'Run',
              'onTap': <String, Object?>{'id': 'system.exec'},
            },
          ],
        },
      },
    },
    pack: pack,
    grantedPermissions: const <String>{},
  );

  _expect(validated.error == null, 'panels + surfaces validate without error');
  _expect(
    validated.surfaces.length == 2,
    'retains both desktop surface and panel surface (got ${validated.surfaces.length})',
  );
  final panelSurf = validated.surfaces.where((s) => s.slot == 'quickDrawer').first;
  _expect(
    panelSurf.id == 'script.panel_pack.panel.quickDrawer' &&
        panelSurf.role == ShellSurfaceRole.panel &&
        panelSurf.layer == ShellSurfaceLayerSpec.aboveWindows &&
        panelSurf.placement.width == 340 &&
        panelSurf.chrome.padding == 12,
    'applies panel role/layer/id/placement/chrome defaults to bare ui panel',
  );
  _expect(
    panelSurf.root.children.first.onTap == null,
    'sanitizes privileged action inside contributed panel',
  );

  // 2. Also supports `panels` as a List alongside surface matching panelSlots.
  final listValidated = validateScriptExtensionSurfaces(
    rawOutput: <String, Object?>{
      'panels': <Object?>[
        <String, Object?>{
          'slot': 'quickDrawer',
          'root': <String, Object?>{'id': 'r', 'kind': 'text', 'text': 'ListPanel'},
        },
      ],
    },
    pack: pack,
    grantedPermissions: const <String>{},
  );
  _expect(
    listValidated.error == null &&
        listValidated.surfaces.length == 1 &&
        listValidated.surfaces.first.id == 'script.panel_pack.panel.quickDrawer' &&
        listValidated.surfaces.first.role == ShellSurfaceRole.panel &&
        listValidated.surfaces.first.layer == ShellSurfaceLayerSpec.aboveWindows,
    'normalizes List-form panels entry with panel defaults',
  );

  // 3. Registry resolves extension panels via both slot and canonical surface ID.
  final registry = ShellManifestRegistry()..registerBuiltin(macShellManifest);
  registry.setExtensionSurfaces(pack.id, validated.surfaces);
  _expect(
    registry.resolveSurfaceForSlot('mac', 'quickDrawer')?.id ==
        'script.panel_pack.panel.quickDrawer',
    'resolveSurfaceForSlot resolves extension panel by slot',
  );
  _expect(
    registry
            .resolveSurfaceForSlot(
              'mac',
              'script.panel_pack.panel.quickDrawer',
            )
            ?.slot ==
        'quickDrawer',
    'resolveSurfaceForSlot resolves extension panel by canonical id',
  );
  _expect(
    registry
            .resolveActive('mac')
            ?.surfaceById('script.panel_pack.panel.quickDrawer') !=
        null,
    'resolveActive merges extension panel onto active manifest',
  );

  // 4. registerPackContributions / unregisterPackContributions + dispatch.
  final actionRegistry = KitActionRegistry();
  final dispatcher = ShellActionDispatcher();
  String? toggledTarget;
  dispatcher.registerHandler('surface.toggle', (env) async {
    toggledTarget = env.stringParam('surfaceId', fallbackToArg: true);
    return ShellActionResult.okResult;
  });

  final managed = ManagedScriptPack(
    meta: pack,
    sandbox: ScriptIsolateSandbox(libraryPath: '/nonexistent', pack: pack),
  )..lastExtensionSurfaces = validated.surfaces;

  registerPackContributions(
    pack,
    actionRegistry: actionRegistry,
    actions: dispatcher,
    managed: managed,
  );

  final panelSpec = actionRegistry.byId('script.panel_pack.panel.quickDrawer');
  _expect(
    panelSpec != null &&
        panelSpec.category == KitActionCategory.panel &&
        panelSpec.defaultShortcut == 'Super+D',
    'merges panel slot category with shortcut metadata',
  );
  final pingSpec = actionRegistry.byId('script.panel_pack.ping');
  _expect(
    pingSpec != null &&
        pingSpec.labelEn == 'Ping Panel' &&
        pingSpec.defaultShortcut == 'Ctrl+Alt+P',
    'registers action shortcut spec with title and defaultShortcut',
  );

  final toggleRes = await dispatcher.dispatch(
    const ShellActionEnvelope(id: 'script.panel_pack.panel.quickDrawer'),
  );
  _expect(
    toggleRes.isOk && toggledTarget == 'script.panel_pack.panel.quickDrawer',
    'dispatching panel action forwards canonical panel id to surface.toggle',
  );

  unregisterPackContributions(
    pack,
    actionRegistry: actionRegistry,
    actions: dispatcher,
    managed: managed,
  );
  _expect(
    actionRegistry.byId('script.panel_pack.panel.quickDrawer') == null &&
        actionRegistry.byId('script.panel_pack.ping') == null &&
        !dispatcher.hasHandler('script.panel_pack.panel.quickDrawer'),
    'unregisterPackContributions removes panel handlers, action specs, and shortcuts',
  );
}

Future<void> _testLiveQuickJsPanelsAndShortcuts(Directory tmpRoot) async {
  final probe = QjsLibraryLocator.locate();
  if (!probe.found) {
    stdout.writeln(
      'SKIPPED live QuickJS panel/shortcut test (${probe.diagnostic})',
    );
    return;
  }

  final extDir = Directory('${tmpRoot.path}/extensions/panel_live')
    ..createSync(recursive: true);
  File('${extDir.path}/package.json').writeAsStringSync(
    jsonEncode(<String, Object?>{
      'id': 'panel_live',
      'name': 'Live Panel Pack',
      'mode': 'widget',
      'contributes': <String, Object?>{
        'panels': <String>['inspector'],
        'actions': <Object?>[
          <String, Object?>{
            'id': 'bump',
            'title': 'Bump Counter',
            'shortcut': 'Ctrl+Alt+B',
          },
        ],
        'shortcuts': <Object?>[
          <String, Object?>{
            'action': 'panel.inspector',
            'shortcut': 'Super+I',
          },
        ],
      },
    }),
  );
  File('${extDir.path}/index.js').writeAsStringSync('''
let count = 0;
actions.register('bump', function () {
  count += 1;
  bus.publish('count', count);
  return { stateChanged: true };
});
module.exports = function () {
  return {
    panels: {
      inspector: ui.column([
        ui.text('Count: ' + count)
      ])
    }
  };
};
''');

  final bus = ShellDataBus();
  final actions = ShellActionDispatcher();
  final actionRegistry = KitActionRegistry();
  final surfaceRegistry = ShellManifestRegistry()
    ..registerBuiltin(macShellManifest);
  String? toggledSurface;
  actions.registerHandler('surface.toggle', (env) async {
    toggledSurface = env.stringParam('surfaceId', fallbackToArg: true);
    return ShellActionResult.okResult;
  });

  final manager = ShellScriptManager(
    rootDirectory: tmpRoot,
    bus: bus,
    actions: actions,
    actionRegistry: actionRegistry,
    registry: surfaceRegistry,
    hotReloadDebounce: const Duration(milliseconds: 20),
  );
  await manager.start();
  try {
    final resolvedPanel = surfaceRegistry.resolveSurfaceForSlot(
      'mac',
      'inspector',
    );
    _expect(
      resolvedPanel != null &&
          resolvedPanel.id == 'script.panel_live.panel.inspector' &&
          resolvedPanel.role == ShellSurfaceRole.panel,
      'live extension mounts panel slot into ShellManifestRegistry',
    );

    final bumpRes = await actions.dispatch(
      const ShellActionEnvelope(id: 'script.panel_live.bump'),
    );
    _expect(
      bumpRes.isOk &&
          (bus.readTopic('script')['panel_live'] as Map?)?['count'] == 1,
      'live contributed shortcut action executes JS handler',
    );

    final panelToggleRes = await actions.dispatch(
      const ShellActionEnvelope(id: 'script.panel_live.panel.inspector'),
    );
    _expect(
      panelToggleRes.isOk &&
          toggledSurface == 'script.panel_live.panel.inspector',
      'live panel action dispatches surface.toggle for mounted panel',
    );

    final scriptsSnap = bus.readTopic('scripts');
    final publishedShortcuts = scriptsSnap['shortcuts'] as List?;
    _expect(
      publishedShortcuts != null &&
          publishedShortcuts.any(
            (e) =>
                e is Map &&
                e['actionId'] == 'script.panel_live.bump' &&
                e['shortcut'] == 'Ctrl+Alt+B',
          ) &&
          publishedShortcuts.any(
            (e) =>
                e is Map &&
                e['actionId'] == 'script.panel_live.panel.inspector' &&
                e['shortcut'] == 'Super+I',
          ),
      'ShellDataBus scripts.shortcuts lists all active pack shortcuts ($publishedShortcuts)',
    );
    _expect(
      actionRegistry.shortcutSpecs.length == 2,
      'KitActionRegistry.shortcutSpecs holds 2 contributed shortcuts',
    );

    await manager.setPackEnabled('panel_live', false);
    final afterDisable = bus.readTopic('scripts')['shortcuts'] as List?;
    _expect(
      actionRegistry.shortcutSpecs.isEmpty &&
          !actions.hasHandler('script.panel_live.panel.inspector') &&
          (afterDisable?.isEmpty ?? true),
      'disabling pack cleans up shortcuts, bus snapshot, and panel handlers',
    );
  } finally {
    await manager.stop();
  }
}

Future<void> main() async {
  await _testPanelValidationAndRegistryResolution();
  final tmp = Directory.systemTemp.createTempSync('denial_stage4f_');
  try {
    await _testLiveQuickJsPanelsAndShortcuts(tmp);
    stdout.writeln('stage4f_panels_and_shortcuts_test: ALL PASSED');
  } finally {
    tmp.deleteSync(recursive: true);
  }
}
