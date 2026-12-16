import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_services/kit_requests.dart';
import 'package:denial_services/shell_data_bus.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('Assertion failed: $message');
}

Future<void> main() async {
  // 1. Built-in catalog completeness and uniqueness.
  final ids = <String>{};
  for (final spec in kitActions.specs) {
    _expect(ids.add(spec.id), 'duplicate builtin action id: ${spec.id}');
    _expect(spec.label(chinese: false).trim().isNotEmpty, 'en label: ${spec.id}');
    _expect(spec.label(chinese: true).trim().isNotEmpty, 'zh label: ${spec.id}');
  }
  for (final category in KitActionCategory.values) {
    _expect(
      kitActions.byCategory(category).isNotEmpty,
      'category $category has at least one built-in action',
    );
  }
  for (final requiredId in const <String>[
    'launchpad.toggle',
    'stage_manager.toggle',
    'desktop.reveal',
  ]) {
    _expect(
      ids.contains(requiredId),
      'built-in registry includes $requiredId',
    );
  }

  // 2. KitActionBinding JSON round-trip and invalid handling.
  const withoutArg = KitActionBinding(actionId: 'panel.control_center');
  _expect(
    KitActionBinding.fromJson(withoutArg.toJson()) == withoutArg,
    'binding round-trips without arg',
  );
  const withArg = KitActionBinding(
    actionId: 'custom.command',
    arg: 'notify-send hello',
  );
  _expect(
    KitActionBinding.fromJson(withArg.toJson()) == withArg,
    'binding round-trips with arg',
  );
  _expect(
    KitActionBinding.fromJson(null) == KitActionBinding.none &&
        KitActionBinding.fromJson(<String, Object?>{'actionId': '  '}) ==
            KitActionBinding.none,
    'invalid binding JSON yields none',
  );
  _expect(KitActionBinding.none.isNone, 'none reports isNone');

  // 3. Registry handler override & identity-safe unregistration.
  final registry = KitActionRegistry.withBuiltins();
  final recordedRequests = <KitRequest>[];
  final sub = KitRequests.stream.listen(recordedRequests.add);
  try {
    // Fallback dispatches mapped KitRequests with monitorId.
    final fallbackOk = await registry.invoke(
      'panel.control_center',
      monitorId: 2,
    );
    await Future<void>.delayed(Duration.zero);
    _expect(fallbackOk, 'fallback invoke succeeds');
    _expect(
      recordedRequests.length == 1 &&
          recordedRequests.first.name == KitRequests.controlCentre &&
          recordedRequests.first.monitorId == 2,
      'fallback dispatches onto KitRequests.stream',
    );

    // Local handler overrides KitRequests fallback.
    String? seenArg;
    int? seenMonitor;
    Future<bool> handler1(String? arg, {int? monitorId}) async {
      seenArg = arg;
      seenMonitor = monitorId;
      return true;
    }

    Future<bool> handler2(String? arg, {int? monitorId}) async => false;

    registry.registerHandler('panel.control_center', handler1);
    _expect(registry.hasHandler('panel.control_center'), 'handler registered');
    final directOk = await registry.invoke(
      'panel.control_center',
      arg: 'quick',
      monitorId: 3,
    );
    await Future<void>.delayed(Duration.zero);
    _expect(
      directOk && seenArg == 'quick' && seenMonitor == 3,
      'registered handler receives arg and monitorId',
    );
    _expect(
      recordedRequests.length == 1,
      'registered handler overrides KitRequests fallback',
    );

    // Stale unregistration does not remove replacement handler.
    registry.registerHandler('panel.control_center', handler2);
    registry.unregisterHandler('panel.control_center', handler1);
    _expect(
      registry.hasHandler('panel.control_center'),
      'unregister ignores non-matching handler instance',
    );
    final secondOk = await registry.invoke('panel.control_center');
    _expect(!secondOk, 'replacement handler executes and returns false');
    registry.unregisterHandler('panel.control_center', handler2);
    _expect(
      !registry.hasHandler('panel.control_center'),
      'matching handler unregisters cleanly',
    );

    // Custom / unknown / none invocations.
    final customMiss = await registry.invoke('custom.command', arg: 'echo hi');
    _expect(!customMiss, 'custom action without handler returns false');
    final unknownMiss = await registry.invoke('does.not.exist');
    _expect(!unknownMiss, 'unknown action returns false');
    final noneMiss = await registry.invokeBinding(KitActionBinding.none);
    _expect(!noneMiss, 'none binding returns false');
  } finally {
    await sub.cancel();
  }

  // 4. IPC parseCommand.
  _expect(
    registry.parseCommand('action panel.control_center') ==
        const KitActionBinding(actionId: 'panel.control_center'),
    'parseCommand parses action without arg',
  );
  _expect(
    registry.parseCommand('action custom.command echo hello world') ==
        const KitActionBinding(
          actionId: 'custom.command',
          arg: 'echo hello world',
        ),
    'parseCommand preserves multi-word arg',
  );
  _expect(
    registry.parseCommand('panel.notifications') ==
        const KitActionBinding(actionId: 'panel.notifications'),
    'parseCommand works without leading action keyword',
  );
  _expect(
    registry.parseCommand('   ') == null &&
        registry.parseCommand('action   ') == null,
    'parseCommand rejects blank commands',
  );

  // 5. Built-in edit mode, Dock surface actions & per-widget KitPartGestures round-trip.
  _expect(
    registry.byId('system.edit_mode')?.requestName ==
        KitRequests.editDesktopMode,
    'system.edit_mode maps to KitRequests.editDesktopMode',
  );
  _expect(
    registry.byId('dock.open_menu')?.requestName == KitRequests.openDockMenu &&
        registry.byId('dock.toggle_magnify')?.requestName ==
            KitRequests.toggleDockMagnify,
    'dock.open_menu and dock.toggle_magnify map to KitRequests constants',
  );
  const gestures = KitPartGestures(
    onDoubleClick: KitActionBinding(actionId: 'dock.toggle_magnify'),
    onMiddleClick: KitActionBinding(actionId: 'system.caffeine'),
    onRightClick: KitActionBinding(actionId: 'dock.open_menu'),
    onScrollUp: KitActionBinding(actionId: 'workspace.prev'),
    onScrollDown: KitActionBinding(actionId: 'workspace.next'),
  );
  _expect(gestures.hasAny && !KitPartGestures.empty.hasAny, 'hasAny checks bindings');
  _expect(
    KitPartGestures.fromJson(gestures.toJson()) == gestures,
    'KitPartGestures round-trips via JSON including onDoubleClick',
  );

  // 6. defaultShortcut, shortcutSpecs, listeners, and scripts bus topic.
  var listenerCalls = 0;
  void onSpecChange() => listenerCalls++;
  registry.addListener(onSpecChange);
  registry.registerSpec(
    const KitActionSpec(
      id: 'script.demo.ping',
      category: KitActionCategory.custom,
      labelEn: 'Demo Ping',
      labelZh: '演示触发',
      defaultShortcut: 'Super+Shift+P',
    ),
  );
  _expect(listenerCalls == 1, 'registerSpec notifies listeners');
  _expect(
    registry.shortcutSpecs.any(
      (s) => s.id == 'script.demo.ping' && s.defaultShortcut == 'Super+Shift+P',
    ),
    'shortcutSpecs includes specs declaring defaultShortcut',
  );
  registry.unregisterSpec('script.demo.ping');
  _expect(listenerCalls == 2, 'unregisterSpec notifies listeners');
  _expect(
    registry.shortcutSpecs.every((s) => s.id != 'script.demo.ping'),
    'unregisterSpec removes shortcutSpec',
  );

  // 7. buildKitContextMenuShellCommand prevents shell injection from .desktop metadata.
  final shellExec = buildKitContextMenuShellCommand(
    'Copy::wl-copy "{appId}" && notify-send {appName} \'{launchId}\'',
    appId: 'org.evil"; touch /tmp/pwn; #',
    appName: r'Bad $(id) `uname`',
    launchId: "evil'id.desktop",
  );
  _expect(shellExec.label == 'Copy', 'shell command extracts label');
  _expect(
    !shellExec.command.contains('touch /tmp/pwn') &&
        !shellExec.command.contains(r'$(id)') &&
        shellExec.command.contains(r'$DENIAL_APP_ID') &&
        shellExec.command.contains(r'$DENIAL_APP_NAME') &&
        shellExec.command.contains(r'$DENIAL_LAUNCH_ID') &&
        shellExec.environment['DENIAL_APP_ID'] == 'org.evil"; touch /tmp/pwn; #' &&
        shellExec.environment['DENIAL_APP_NAME'] == r'Bad $(id) `uname`' &&
        shellExec.environment['DENIAL_LAUNCH_ID'] == "evil'id.desktop",
    'context menu shell command isolates untrusted values in env vars: ${shellExec.command}',
  );
  registry.removeListener(onSpecChange);
  _expect(
    ShellDataBus.builtinTopics.contains('scripts'),
    'ShellDataBus.builtinTopics reserves scripts topic',
  );
}
