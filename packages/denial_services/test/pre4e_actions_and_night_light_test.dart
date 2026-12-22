import 'package:denial_design/kit_store.dart';
import 'package:denial_services/night_light_state.dart';
import 'package:denial_services/shell_action_envelope.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('pre4e_actions_and_night_light_test failed: $message');
  }
}

Future<void> main() async {
  // 1. Structural mutation actions blocked for scripts even under domain wildcards.
  final dispatcher = ShellActionDispatcher();
  var patchRan = false;
  var manifestPatchRan = false;
  var manifestLoadRan = false;
  var surfaceOpenRan = false;
  String? publishedPlugin;
  String? invokedScript;

  dispatcher.registerHandler('surface.patch', (_) {
    patchRan = true;
    return ShellActionResult.okResult;
  });
  dispatcher.registerHandler('manifest.patch', (_) {
    manifestPatchRan = true;
    return ShellActionResult.okResult;
  });
  dispatcher.registerHandler('manifest.load', (_) {
    manifestLoadRan = true;
    return ShellActionResult.okResult;
  });
  dispatcher.registerHandler('surface.open', (_) {
    surfaceOpenRan = true;
    return ShellActionResult.okResult;
  });
  dispatcher.registerHandler('script.publish', (env) {
    publishedPlugin = env.stringParam('pluginId');
    return ShellActionResult.okResult;
  });
  dispatcher.registerHandler('script.invoke', (env) {
    invokedScript = env.stringParam('scriptId');
    return ShellActionResult.okResult;
  });

  final denyPatch = await dispatcher.dispatch(
    const ShellActionEnvelope(id: 'surface.patch'),
    caller: ShellActionCaller.script,
    grantedPermissions: const <String>{'surface.*', 'manifest.*'},
    callerPackId: 'pack_a',
  );
  final denyManifestPatch = await dispatcher.dispatch(
    const ShellActionEnvelope(id: 'manifest.patch'),
    caller: ShellActionCaller.script,
    grantedPermissions: const <String>{'manifest.*'},
    callerPackId: 'pack_a',
  );
  final denyManifestLoad = await dispatcher.dispatch(
    const ShellActionEnvelope(id: 'manifest.load'),
    caller: ShellActionCaller.script,
    grantedPermissions: const <String>{'manifest.*'},
    callerPackId: 'pack_a',
  );
  _expect(
    denyPatch.status == ShellActionStatus.denied &&
        denyManifestPatch.status == ShellActionStatus.denied &&
        denyManifestLoad.status == ShellActionStatus.denied &&
        !patchRan &&
        !manifestPatchRan &&
        !manifestLoadRan,
    'surface.patch / manifest.patch / manifest.load are denied for scripts',
  );

  // Safe UI surface actions stay allowed for zero-permission scripts.
  final okSurfaceOpen = await dispatcher.dispatch(
    const ShellActionEnvelope(id: 'surface.open'),
    caller: ShellActionCaller.script,
    callerPackId: 'pack_a',
  );
  _expect(okSurfaceOpen.isOk && surfaceOpenRan, 'safe surface.open allowed for scripts');

  // 2. script.* namespace ownership checks.
  final crossPub = await dispatcher.dispatch(
    const ShellActionEnvelope(
      id: 'script.publish',
      params: <String, Object?>{'pluginId': 'pack_b', 'topic': 'x', 'value': 1},
    ),
    caller: ShellActionCaller.script,
    callerPackId: 'pack_a',
  );
  _expect(
    crossPub.status == ShellActionStatus.denied && publishedPlugin == null,
    'script.publish rejects cross-pack pluginId',
  );

  final ownPub = await dispatcher.dispatch(
    const ShellActionEnvelope(
      id: 'script.publish',
      params: <String, Object?>{'pluginId': 'pack_a', 'topic': 'x', 'value': 1},
    ),
    caller: ShellActionCaller.script,
    callerPackId: 'pack_a',
  );
  _expect(ownPub.isOk && publishedPlugin == 'pack_a', 'script.publish allows own pack');

  final crossInvoke = await dispatcher.dispatch(
    const ShellActionEnvelope(
      id: 'script.invoke',
      params: <String, Object?>{'scriptId': 'pack_b', 'handlerId': 'h_1'},
    ),
    caller: ShellActionCaller.script,
    callerPackId: 'pack_a',
  );
  _expect(
    crossInvoke.status == ShellActionStatus.denied && invokedScript == null,
    'script.invoke rejects cross-pack scriptId for script caller',
  );

  // UI caller invoking rendered node handler succeeds.
  final uiInvoke = await dispatcher.dispatch(
    const ShellActionEnvelope(
      id: 'script.invoke',
      params: <String, Object?>{'scriptId': 'pack_b', 'handlerId': 'h_1'},
    ),
    caller: ShellActionCaller.ui,
  );
  _expect(uiInvoke.isOk && invokedScript == 'pack_b', 'UI caller can invoke script.invoke');

  // JSON deserialization never allows spoofing verifiedCaller / verifiedCallerPackId.
  final forged = ShellActionEnvelope.fromJson(const <String, Object?>{
    'id': 'surface.patch',
    'verifiedCaller': 'ui',
    'verifiedCallerPackId': 'victim',
  });
  _expect(
    forged != null &&
        forged.verifiedCaller == null &&
        forged.verifiedCallerPackId == null,
    'ShellActionEnvelope.fromJson ignores verifiedCaller metadata',
  );

  // 3. NightLightCoordinator schedule boundary evaluation + manual override.
  var fakeNow = DateTime(2026, 6, 1, 22, 0);
  final backendCalls = <bool>[];
  final store = KitStore(null);
  final coord = NightLightCoordinator(
    store: store,
    clock: () => fakeNow,
    applyBackend: (cfg) async {
      backendCalls.add(cfg.enabled);
      return true;
    },
  );

  await coord.setConfig(
    nextSchedule: const NightLightSchedule(
      enabled: true,
      startHour: 21,
      startMinute: 0,
      endHour: 7,
      endMinute: 0,
    ),
  );
  _expect(!coord.state.enabled, 'starts disabled before first schedule evaluation');

  // 22:00 inside 21:00..07:00 -> enables automatically.
  final enabledBySched = await coord.evaluateSchedule(fakeNow);
  _expect(
    enabledBySched && coord.state.enabled && backendCalls.length == 1,
    'evaluateSchedule turns Night Light on inside active window',
  );

  // 22:30 manual override OFF -> respected while still inside same window.
  fakeNow = DateTime(2026, 6, 1, 22, 30);
  await coord.toggle();
  _expect(
    !coord.state.enabled && coord.hasManualOverride,
    'manual toggle OFF inside active window sets manual override',
  );

  fakeNow = DateTime(2026, 6, 1, 23, 0);
  final unchangedDuringOverride = await coord.evaluateSchedule(fakeNow);
  _expect(
    !unchangedDuringOverride && !coord.state.enabled,
    'evaluateSchedule respects manual override until boundary',
  );

  // 07:00 boundary crossed -> clears manual override.
  fakeNow = DateTime(2026, 6, 2, 7, 0);
  await coord.evaluateSchedule(fakeNow);
  _expect(
    !coord.hasManualOverride && !coord.state.enabled,
    'crossing end boundary clears manual override',
  );

  // 21:00 next evening -> automatically re-enables Night Light.
  fakeNow = DateTime(2026, 6, 2, 21, 0);
  final reenabled = await coord.evaluateSchedule(fakeNow);
  _expect(
    reenabled && coord.state.enabled,
    'crossing start boundary enables Night Light again',
  );

  // 07:05 next morning -> disables Night Light automatically.
  fakeNow = DateTime(2026, 6, 3, 7, 5);
  final disabledAtMorning = await coord.evaluateSchedule(fakeNow);
  _expect(
    disabledAtMorning && !coord.state.enabled,
    'crossing end boundary disables Night Light automatically',
  );

  // 4. Native Denial 0.7.7 mired warmth <-> Kelvin conversion and live sync.
  _expect(
    nightLightKelvinToWarmth(6500.0) == 0.0 &&
        nightLightKelvinToWarmth(2000.0) == 1.0,
    'mired warmth endpoints match 6500K..2000K',
  );
  final roundTripK = nightLightWarmthToKelvin(nightLightKelvinToWarmth(3500.0));
  _expect(
    (roundTripK - 3500.0).abs() < 0.5,
    'mired warmth round-trips Kelvin accurately ($roundTripK)',
  );
  _expect(
    NightLightSchedule.tryParseTime('21:30') == (21, 30) &&
        NightLightSchedule.tryParseTime('invalid') == null &&
        const NightLightSchedule(
          enabled: true,
          startHour: 7,
          startMinute: 5,
        ).startTimeString ==
            '07:05',
    'NightLightSchedule HH:MM format and parse helpers work',
  );

  final callsBeforeNativeSync = backendCalls.length;
  coord.syncFromNative(
    enabled: true,
    kelvin: 3400.0,
    schedule: const NightLightSchedule(
      enabled: true,
      startHour: 20,
      startMinute: 30,
      endHour: 6,
      endMinute: 45,
    ),
  );
  _expect(
    coord.state.enabled &&
        (coord.state.kelvin - 3400.0).abs() < 0.1 &&
        coord.state.schedule.startTimeString == '20:30' &&
        coord.state.schedule.endTimeString == '06:45' &&
        backendCalls.length == callsBeforeNativeSync,
    'syncFromNative mirrors state without feedback-looping backend',
  );

  print('pre4e_actions_and_night_light_test: all assertions passed');
}
