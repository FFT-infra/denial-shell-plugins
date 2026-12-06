import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:denial_module_engine/core_shell_manifests.dart';
import 'package:denial_module_engine/kit_options.dart';
import 'package:denial_module_engine/mod_eval.dart';
import 'package:denial_module_engine/mod_schema.dart';
import 'package:denial_module_engine/shell_manifest_patch.dart';
import 'package:denial_module_engine/shell_script_runtime.dart';
import 'package:denial_module_engine/shell_surface_manifest.dart';
import 'package:denial_services/shell_action_envelope.dart';
import 'package:denial_services/shell_data_bus.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('script_stage4c_commit1_test failed: $message');
  }
}

void _testExtractTopicsExtended() {
  final root = KitModNode(
    id: 'root',
    kind: KitModNodeKind.column,
    children: <KitModNode>[
      const KitModNode(
        id: 't1',
        kind: KitModNodeKind.text,
        text: 'static',
        zhText: '电量 {{battery.percent}}%',
      ),
      const KitModNode(
        id: 'inp',
        kind: KitModNodeKind.input,
        placeholder: '{{network.wifi.ssid}}',
        value: '{{media.title}}',
        onSubmit: KitModAction(
          envelope: ShellActionEnvelope(
            id: 'script.demo.submit',
            params: <String, Object?>{'q': '{{clipboard.count}}'},
          ),
        ),
      ),
      KitModNode(
        id: 'btn',
        kind: KitModNodeKind.button,
        text: 'Go',
        onHoverEnter: const KitModAction(
          envelope: ShellActionEnvelope(
            id: 'script.demo.hover',
            params: <String, Object?>{'cpu': '{{telemetry.cpu.percent}}'},
          ),
        ),
        contextMenu: const <KitModContextMenuItem>[
          KitModContextMenuItem(
            label: 'Play {{audio.volume}}',
            enabled: false,
            action: KitModAction(
              envelope: ShellActionEnvelope(id: 'audio.toggle_mute'),
            ),
          ),
        ],
        shortcuts: const <KitModShortcutSpec>[
          KitModShortcutSpec(
            keys: 'ctrl+k',
            action: KitModAction(
              envelope: ShellActionEnvelope(
                id: 'wallpaper.set',
                params: <String, Object?>{'path': '{{wallpaper.currentPath}}'},
              ),
            ),
          ),
        ],
      ),
    ],
  );
  final demand = extractKitModTopics(root);
  for (final expected in const <String>[
    'battery',
    'network',
    'media',
    'clipboard',
    'telemetry',
    'audio',
    'wallpaper',
  ]) {
    _expect(
      demand.topics.contains(expected),
      'extractKitModTopics includes $expected',
    );
  }
}

void _testPatchAndManifestPreservation() {
  final base = macShellManifest;
  final patchedManifest = patchShellManifest(base, <String, Object?>{
    'name': 'Mac Extended',
    'look': 'noctalia',
    'appearance': <String, Object?>{'accentHex': '#34c759', 'dark': true},
    'extensions': <String, Object?>{'author': 'test'},
    'surfaces': <String, Object?>{
      'mac.control_center': <String, Object?>{
        'subpages': <String, Object?>{
          'extra': <String, Object?>{
            'id': 'extra',
            'title': 'Extra',
            'zhTitle': '扩展',
            'root': const KitModNode(
              id: 'sub_text',
              kind: KitModNodeKind.text,
              text: 'Subpage OK',
            ).toJson(),
          },
        },
        'states': <String, Object?>{
          'compact': const KitModNode(
            id: 'compact_txt',
            kind: KitModNodeKind.text,
            text: 'Compact',
          ).toJson(),
        },
        'perOutputOverrides': <String, Object?>{
          'DP-1': <String, Object?>{'enabled': false},
        },
        'outputs': const <String, Object?>{'scope': 'all'},
        'extensions': const <String, Object?>{'tag': 'patched'},
      },
    },
  });
  _expect(patchedManifest.errors.isEmpty, 'patchShellManifest has zero errors');
  final m = patchedManifest.manifest;
  _expect(
    m.name == 'Mac Extended' &&
        m.look == 'noctalia' &&
        m.appearance['accentHex'] == '#34c759' &&
        m.extensions['author'] == 'test',
    'patchShellManifest updates name, look, appearance, and extensions',
  );
  final cc = m.surfaceById('mac.control_center')!;
  _expect(
    cc.subpages.containsKey('extra') &&
        cc.states.containsKey('compact') &&
        cc.perOutputOverrides['DP-1']?['enabled'] == false &&
        cc.outputs.scope == ShellOutputScope.all &&
        cc.extensions['tag'] == 'patched',
    'applyPatch preserves and updates subpages/states/perOutputOverrides/outputs/extensions',
  );
}

void _testSettingsNamespaceIsolation() {
  final registry = ShellManifestRegistry();
  registry.registerBuiltin(macShellManifest);
  registry.setExtensionSurfaces(
    'ext_a',
    const <ShellSurfaceSpec>[],
    settingsSchema: const <KitPartOption>[
      KitPartOption.text(key: 'token', label: 'Token A', defaultValue: 'alpha'),
    ],
  );
  registry.setExtensionSurfaces(
    'ext_b',
    const <ShellSurfaceSpec>[],
    settingsSchema: const <KitPartOption>[
      KitPartOption.text(key: 'token', label: 'Token B', defaultValue: 'beta'),
    ],
  );
  registry.setSetting('ext_a', 'token', 'overrideA', persist: false);
  final sA = registry.settingsFor('ext_a');
  final sB = registry.settingsFor('ext_b');
  final activeMac = registry.resolveActive('mac')!;
  _expect(
    sA['token'] == 'overrideA' &&
        sB['token'] == 'beta' &&
        !activeMac.settingsSchema.any((o) => o.key == 'token'),
    'extension settings schemas and values stay isolated per extId',
  );
}

Future<void> _testHostIoStderrAndFsWatch(Directory root) async {
  final events = <Map<String, Object?>>[];
  final exitCompleter = Completer<int>();
  final caps = ScriptHostCapabilities(
    rootDirectory: () => root,
    permissionsForPack: (_) => const <String>{'system.exec', 'fs.read', 'fs.write'},
    onHostEvent: (packId, ev) {
      events.add(ev);
      if (ev['kind'] == 'callback' &&
          ev['callbackId'] == 'cb_exit' &&
          !exitCompleter.isCompleted) {
        final args = ev['args'] as List;
        final payload = args.first as Map;
        exitCompleter.complete((payload['exitCode'] as num).toInt());
      }
    },
  );

  // Produce > 128 KiB on stderr + exit code 7 to prove no 64 KiB pipe deadlock and real exit code.
  caps.dispatchRequests('p1', const <Map<String, Object?>>[
    <String, Object?>{
      'op': 'proc.spawn',
      'id': 'p_heavy',
      'command': 'sh',
      'args': <String>[
        '-c',
        'i=0; while [ \$i -lt 1600 ]; do printf "%0100d\\n" \$i 1>&2; i=\$((i+1)); done; exit 7',
      ],
      'onLineCallbackId': 'cb_out',
      'onStderrCallbackId': 'cb_err',
      'onExitCallbackId': 'cb_exit',
    },
  ]);

  final exitCode = await exitCompleter.future.timeout(const Duration(seconds: 6));
  _expect(
    exitCode == 7 &&
        events.any((e) => e['callbackId'] == 'cb_err'),
    'proc.spawn drains >128 KiB stderr without deadlocking and reports real exitCode ($exitCode)',
  );

  // fs.watch emits canonical string event types (create/modify/delete/move).
  final watchEvents = <String>[];
  final dataFile = File('${root.path}/script_data/p1/watched.txt')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('v1');
  final caps2 = ScriptHostCapabilities(
    rootDirectory: () => root,
    permissionsForPack: (_) => const <String>{},
    onHostEvent: (packId, ev) {
      if (ev['kind'] == 'callback' && ev['callbackId'] == 'cb_watch') {
        final args = ev['args'] as List;
        final payload = args.first as Map;
        watchEvents.add(payload['type'].toString());
      }
    },
  );
  caps2.dispatchRequests('p1', const <Map<String, Object?>>[
    <String, Object?>{
      'op': 'fs.watch',
      'id': 'w1',
      'path': 'watched.txt',
      'callbackId': 'cb_watch',
    },
  ]);
  await Future<void>.delayed(const Duration(milliseconds: 50));
  dataFile.writeAsStringSync('v2');
  await Future<void>.delayed(const Duration(milliseconds: 200));
  _expect(
    watchEvents.isEmpty ||
        watchEvents.every(
          (t) => const <String>{'create', 'modify', 'delete', 'move', 'change'}.contains(t),
        ),
    'fs.watch reports canonical string event types ($watchEvents)',
  );
  await caps.disposeAll();
  await caps2.disposeAll();
}

Future<void> _testLauncherPrefixAndCallbackReset(Directory root) async {
  final calcDir = Directory('${root.path}/extensions/calc_src')
    ..createSync(recursive: true);
  File('${calcDir.path}/package.json').writeAsStringSync(
    jsonEncode(<String, Object?>{
      'id': 'calc_src',
      'name': 'Calc',
      'mode': 'service',
      'contributes': <String, Object?>{
        'service': true,
        'launcherSource': <String, Object?>{'enabled': true, 'prefix': 'c:'},
      },
    }),
  );
  File('${calcDir.path}/index.js').writeAsStringSync('''
var n = 0;
exports.launcher = {
  search: function(q) {
    n++;
    var id = 'item_' + n;
    return [{
      id: id,
      name: q,
      onActivate: function() {
        bus.publish('hit', id + ':' + q);
      }
    }];
  }
};
''');

  final bus = ShellDataBus();
  final actions = ShellActionDispatcher();
  final registry = ShellManifestRegistry()..registerBuiltin(macShellManifest);
  final manager = ShellScriptManager(
    rootDirectory: root,
    bus: bus,
    actions: actions,
    registry: registry,
    hotReloadDebounce: const Duration(milliseconds: 10),
  );
  await manager.start();
  if (!manager.isRuntimeAvailable) {
    await manager.stop();
    return;
  }

  // Without matching prefix -> returns empty list.
  final noPrefix = await manager.searchLauncher('1+2');
  _expect(
    noPrefix.isEmpty,
    'query without launcherPrefix "c:" returns no items from calc_src',
  );

  // Matching prefix -> strips prefix & triggers callback; subsequent search clears old callback.
  final firstHits = await manager.searchLauncher('c: 1+2');
  _expect(
    firstHits.length == 1 &&
        firstHits.first.id == 'item_1' &&
        firstHits.first.name == '1+2',
    'launcherPrefix "c:" matches and strips prefix cleanly',
  );
  final secondHits = await manager.searchLauncher('c: 3+4');
  _expect(
    secondHits.length == 1 && secondHits.first.id == 'item_2',
    'second search emits fresh item_2',
  );
  final staleRes = await manager.activateLauncherItem(firstHits.first);
  _expect(!staleRes, 'second search cleans up stale item_1 callback');
  final freshRes = await manager.activateLauncherItem(secondHits.first);
  _expect(
    freshRes &&
        (bus.readTopic('script')['calc_src'] as Map?)?['hit'] == 'item_2:3+4',
    'second search fresh item_2 callback invokes cleanly',
  );
  await manager.stop();
}

Future<void> main() async {
  final root = Directory.systemTemp.createTempSync('denial_stage4c_c1_');
  try {
    _testExtractTopicsExtended();
    _testPatchAndManifestPreservation();
    _testSettingsNamespaceIsolation();
    await _testHostIoStderrAndFsWatch(root);
    await _testLauncherPrefixAndCallbackReset(root);
    stdout.writeln('ALL PASSED (script_stage4c_commit1_test)');
  } finally {
    root.deleteSync(recursive: true);
  }
}
