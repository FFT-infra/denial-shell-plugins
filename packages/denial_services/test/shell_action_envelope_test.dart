import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_services/shell_action_envelope.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('shell_action_envelope_test failed: $message');
  }
}

Future<void> main() async {
  // 1. JSON round-trip with params & target.
  const original = ShellActionEnvelope(
    id: 'audio.app_set_volume',
    params: <String, Object?>{'streamId': 42, 'volume': 65},
    target: ShellActionTarget(
      surfaceId: 'panel.dash',
      outputName: 'DP-1',
      monitorId: 1,
    ),
  );
  final restored = ShellActionEnvelope.fromJson(original.toJson());
  _expect(
    restored == original &&
        restored!.target?.surfaceId == 'panel.dash' &&
        restored.target?.outputName == 'DP-1' &&
        restored.target?.monitorId == 1,
    'ShellActionEnvelope JSON round-trip preserves id, params, and target',
  );

  // 2. Recursive template expansion in params.
  const templated = ShellActionEnvelope(
    id: 'audio.app_set_volume',
    params: <String, Object?>{
      'streamId': '{{item.id}}',
      'nested': <String, Object?>{'label': 'Vol {{value}}%'},
      'items': <Object?>['{{media.title}}', 99],
    },
  );
  final expanded = templated.resolveTemplates((tpl) {
    return tpl
        .replaceAll('{{item.id}}', '42')
        .replaceAll('{{value}}', '80')
        .replaceAll('{{media.title}}', 'Neon');
  });
  _expect(
    expanded.intParam('streamId') == 42 &&
        (expanded.params['nested'] as Map)['label'] == 'Vol 80%' &&
        (expanded.params['items'] as List).first == 'Neon',
    'resolveTemplates recursively expands nested params',
  );

  // 3. IPC parser supports both JSON params and plain raw args.
  final ipcJson = ShellActionEnvelope.parseIpcCommand(
    'action audio.app_set_volume {"streamId":42,"volume":65,"target":{"outputName":"eDP-2"}}',
  );
  _expect(
    ipcJson != null &&
        ipcJson.id == 'audio.app_set_volume' &&
        ipcJson.intParam('streamId') == 42 &&
        ipcJson.intParam('volume') == 65 &&
        ipcJson.target?.outputName == 'eDP-2',
    'parseIpcCommand decodes JSON object into params and target',
  );
  final ipcPlain = ShellActionEnvelope.parseIpcCommand(
    'action system.exec notify-send hello world',
  );
  _expect(
    ipcPlain != null &&
        ipcPlain.id == 'system.exec' &&
        ipcPlain.stringParam('command', fallbackToArg: true) ==
            'notify-send hello world',
    'parseIpcCommand preserves plain multi-word raw arg',
  );

  // 4. Canonical alias resolution across legacy camelCase and v0 dot IDs.
  _expect(
    ShellActionDispatcher.normalizeActionId('toggleDnd') ==
            'notifications.toggle_dnd' &&
        ShellActionDispatcher.normalizeActionId('system.dnd') ==
            'notifications.toggle_dnd' &&
        ShellActionDispatcher.normalizeActionId('toggleWifi') ==
            'network.wifi_toggle' &&
        ShellActionDispatcher.normalizeActionId('custom.command') ==
            'system.exec' &&
        ShellActionDispatcher.normalizeActionId('shell.preset') ==
            'shell.apply_manifest',
    'canonicalAliases unify legacy camelCase and v0 IDs onto v1 IDs',
  );

  // 5. Script capability permission guardrails (§4.3).
  final legacy = KitActionRegistry.withBuiltins();
  final dispatcher = ShellActionDispatcher(legacyRegistry: legacy);
  var execRan = false;
  var surfaceRan = false;
  var wifiRan = false;
  dispatcher.registerHandler('system.exec', (_) {
    execRan = true;
    return ShellActionResult.okResult;
  });
  dispatcher.registerHandler('surface.toggle', (_) {
    surfaceRan = true;
    return ShellActionResult.okResult;
  });
  dispatcher.registerHandler('network.wifi_toggle', (_) {
    wifiRan = true;
    return ShellActionResult.okResult;
  });

  // Safe UI actions allowed by default for scripts.
  final scriptUi = await dispatcher.dispatch(
    const ShellActionEnvelope(
      id: 'surface.toggle',
      params: <String, Object?>{'surfaceId': 'panel.dash'},
    ),
    caller: ShellActionCaller.script,
  );
  _expect(scriptUi.isOk && surfaceRan, 'scripts may invoke surface.* by default');

  // Privileged actions denied by default for scripts.
  final scriptExecDenied = await dispatcher.dispatch(
    const ShellActionEnvelope(
      id: 'system.exec',
      params: <String, Object?>{'command': 'echo nope'},
    ),
    caller: ShellActionCaller.script,
  );
  _expect(
    scriptExecDenied.status == ShellActionStatus.denied && !execRan,
    'scripts cannot run system.exec without explicit permission',
  );
  final scriptWifiDenied = await dispatcher.dispatch(
    const ShellActionEnvelope(id: 'toggleWifi'),
    caller: ShellActionCaller.script,
  );
  _expect(
    scriptWifiDenied.status == ShellActionStatus.denied && !wifiRan,
    'legacy alias toggleWifi is still gated as network.wifi_toggle for scripts',
  );

  // Granting explicit permissions unlocks them.
  final scriptExecAllowed = await dispatcher.dispatch(
    const ShellActionEnvelope(
      id: 'system.exec',
      params: <String, Object?>{'command': 'echo ok'},
    ),
    caller: ShellActionCaller.script,
    grantedPermissions: const <String>{'exec'},
  );
  final scriptWifiAllowed = await dispatcher.dispatch(
    const ShellActionEnvelope(id: 'network.wifi_toggle'),
    caller: ShellActionCaller.script,
    grantedPermissions: const <String>{'network.*'},
  );
  _expect(
    scriptExecAllowed.isOk && execRan && scriptWifiAllowed.isOk && wifiRan,
    'granted permissions unlock privileged actions for scripts',
  );

  // 6. Legacy fallback interop with KitActionRegistry.
  String? legacySeenArg;
  legacy.registerHandler('panel.settings', (arg, {monitorId}) {
    legacySeenArg = arg;
    return true;
  });
  final viaLegacy = await dispatcher.dispatch(
    const ShellActionEnvelope(
      id: 'panel.settings',
      params: <String, Object?>{'page': 'bar.items'},
    ),
  );
  _expect(
    viaLegacy.isOk && legacySeenArg == 'bar.items',
    'ShellActionDispatcher falls back to legacy KitActionRegistry handlers',
  );
}
