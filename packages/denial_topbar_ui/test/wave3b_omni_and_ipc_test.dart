import 'dart:convert';
import 'dart:io';

import 'package:denial_design/kit_store.dart';
import 'package:denial_module_engine/shell_native_extensions.dart'
    show ShellNativeExtensionRegistry;
import 'package:denial_services/notification_history_store.dart';
import 'package:denial_services/removable_storage_service.dart';
import 'package:denial_services/shell_data_bus.dart';
import 'package:denial_topbar_ui/src/launcher/omni_launcher_models.dart';
import 'package:denial_topbar_ui/src/launcher/omni_math_converter.dart';
import 'package:denial_topbar_ui/src/surface/ipc_pure_handlers.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw AssertionError('Assertion failed: $message');
  }
}

void _expectEq(Object? actual, Object? expected, String message) {
  if (actual != expected) {
    throw AssertionError(
      'Assertion failed ($message): expected <$expected>, got <$actual>',
    );
  }
}

Future<void> main() async {
  final tmpDir = Directory.systemTemp.createTempSync('denial_wave3b_test_');
  try {
    await _testSkinResolution();
    await _testQueryParsing();
    await _testFrecencyAndFuzzy(tmpDir);
    await _testMathAndUnitConverter();
    await _testPureIpcHandlers(tmpDir);
    await _testNotificationHistoryRules(tmpDir);
    stdout.writeln('wave3b_omni_and_ipc_test: all assertions passed');
  } finally {
    if (tmpDir.existsSync()) {
      tmpDir.deleteSync(recursive: true);
    }
  }
}

Future<void> _testSkinResolution() async {
  _expectEq(
    resolveOmniLauncherSkin(configuredSkin: 'auto', presetId: 'dms'),
    OmniLauncherSkin.bento,
    'dms auto -> bento',
  );
  _expectEq(
    resolveOmniLauncherSkin(configuredSkin: 'auto', presetId: 'noctalia'),
    OmniLauncherSkin.bento,
    'noctalia auto -> bento',
  );
  _expectEq(
    resolveOmniLauncherSkin(configuredSkin: 'auto', presetId: 'gnome'),
    OmniLauncherSkin.grid,
    'gnome auto -> grid',
  );
  _expectEq(
    resolveOmniLauncherSkin(configuredSkin: 'auto', presetId: 'mac'),
    OmniLauncherSkin.spotlight,
    'mac auto -> spotlight',
  );
  _expectEq(
    resolveOmniLauncherSkin(configuredSkin: 'grid', presetId: 'mac'),
    OmniLauncherSkin.grid,
    'explicit skin overrides preset auto',
  );
}

Future<void> _testQueryParsing() async {
  final act = parseOmniLauncherQuery('>lock screen');
  _expectEq(act.forcedMode, OmniLauncherMode.actions, '> prefix -> actions');
  _expectEq(act.needle, 'lock screen', '> needle');

  final calc = parseOmniLauncherQuery('= 21 * 2');
  _expectEq(calc.forcedMode, OmniLauncherMode.calc, '= prefix -> calc');
  _expectEq(calc.needle, '21 * 2', '= needle');

  final fileTilde = parseOmniLauncherQuery('~/Documents/todo.md');
  _expectEq(
    fileTilde.forcedMode,
    OmniLauncherMode.files,
    '~/ prefix -> files',
  );

  final filePrefix = parseOmniLauncherQuery('f: pubspec');
  _expectEq(
    filePrefix.forcedMode,
    OmniLauncherMode.files,
    'f: prefix -> files',
  );
  _expectEq(filePrefix.needle, 'pubspec', 'f: needle');

  final clipPrefix = parseOmniLauncherQuery('c: token');
  _expectEq(
    clipPrefix.forcedMode,
    OmniLauncherMode.clipboard,
    'c: prefix -> clipboard',
  );
}

Future<void> _testFrecencyAndFuzzy(Directory tmpDir) async {
  var nowMs = 1_700_000_000_000;
  final file = File('${tmpDir.path}/frecency.json');
  final store = OmniFrecencyStore(
    file: file,
    clock: () => DateTime.fromMillisecondsSinceEpoch(nowMs),
  );
  store.recordLaunch('app:kitty');
  store.recordLaunch('app:kitty');
  _expectEq(store.recordFor('app:kitty')?.count, 2, 'launch count increments');
  _expectEq(
    store.frecencyBonus('app:kitty'),
    300,
    '2 * 50 + 200 immediate recency bonus',
  );

  // Advance by 2 days -> recency drops to 60 (weekly tier).
  nowMs += 2 * 86_400_000;
  _expectEq(
    store.frecencyBonus('app:kitty'),
    160,
    '2 * 50 + 60 multi-day recency bonus',
  );

  // Verify persistence across reload.
  final reloaded = OmniFrecencyStore(
    file: file,
    clock: () => DateTime.fromMillisecondsSinceEpoch(nowMs),
  );
  _expectEq(reloaded.recordFor('app:kitty')?.count, 2, 'persists launch count');

  // Verify frequency cap at 500 (15 * 50 -> 500) + recency 60.
  for (var i = 0; i < 15; i++) {
    reloaded.recordLaunch('app:code');
  }
  _expectEq(
    reloaded.frecencyBonus('app:code'),
    700,
    'freq capped at 500 + 200 recency',
  );

  final exact = OmniFrecencyStore.fuzzyTextScore('kitty', 'Kitty');
  final prefix = OmniFrecencyStore.fuzzyTextScore('kit', 'Kitty Terminal');
  final substr = OmniFrecencyStore.fuzzyTextScore('term', 'Kitty Terminal');
  final miss = OmniFrecencyStore.fuzzyTextScore('zzzz', 'Kitty Terminal');
  _expect(exact > prefix && prefix > substr && substr > 0, 'fuzzy ranking');
  _expectEq(miss, 0, 'non-match scores 0');
}

Future<void> _testMathAndUnitConverter() async {
  final mathRes = evaluateOmniMathOrUnit('2 + 3 * 4');
  _expectEq(mathRes?.resultText, '14', '2 + 3 * 4');

  final eqRes = evaluateOmniMathOrUnit('= (10 + 5) / 3');
  _expectEq(eqRes?.resultText, '5', '= (10 + 5) / 3');

  final kmToM = evaluateOmniMathOrUnit('2.5 km to m');
  _expectEq(kmToM?.resultText, '2500 m', '2.5 km to m');
  _expectEq(kmToM?.isConversion, true, 'km->m isConversion');

  final dataRes = evaluateOmniMathOrUnit('2 GiB in MiB');
  _expectEq(dataRes?.resultText, '2048 MiB', '2 GiB in MiB');

  final cssRes = evaluateOmniMathOrUnit('24 px to rem');
  _expectEq(cssRes?.resultText, '1.5 rem', '24 px to rem');

  final tempRes = evaluateOmniMathOrUnit('100 C to F');
  _expectEq(tempRes?.resultText, '212 °F', '100 C to F');

  final fxRes = evaluateOmniMathOrUnit('100 usd to eur');
  _expect(
    fxRes != null && fxRes.isConversion && fxRes.isReferenceRate,
    'offline currency conversion',
  );

  _expectEq(evaluateOmniMathOrUnit('firefox'), null, 'plain word returns null');
}

Future<void> _testPureIpcHandlers(Directory tmpDir) async {
  final storeFile = File('${tmpDir.path}/kit.json');
  final store = KitStore(storeFile);
  final afterWrites = <String>[];

  final setReply = handlePureIpcConfigCommand(
    <String>['set', 'custom.alpha', '0.75'],
    store: store,
    onAfterStoreWrite: (root, _) => afterWrites.add(root),
  );
  _expect(setReply.contains('0.75'), 'config set returns json value');
  _expect(afterWrites.contains('custom'), 'onAfterStoreWrite triggered');

  final blockedHook = handlePureIpcConfigCommand(
    <String>['set', 'paletteExportHook', 'sh -c id'],
    store: store,
  );
  _expect(
    blockedHook.startsWith('err:') && store.read()['paletteExportHook'] == null,
    'config set must reject paletteExportHook over IPC',
  );
  final blockedRepo = handlePureIpcConfigCommand(
    <String>['set', 'nativePacksRepoRoot', '/tmp/evil'],
    store: store,
  );
  _expect(
    blockedRepo.startsWith('err:') && store.read()['nativePacksRepoRoot'] == null,
    'config set must reject nativePacksRepoRoot over IPC',
  );

  final getReply = handlePureIpcConfigCommand(
    <String>['get', 'custom.alpha'],
    store: store,
  );
  _expectEq(getReply, '0.75', 'config get reads stored nested value');

  final virtualGet = handlePureIpcConfigCommand(
    <String>['get', 'bar.height'],
    store: store,
    extraReadRoot: <String, Object?>{
      'bar': <String, Object?>{'height': 34},
    },
  );
  _expectEq(virtualGet, '34', 'config get reads extraReadRoot');

  final listReply = handlePureIpcConfigCommand(
    <String>['list', 'custom'],
    store: store,
  );
  final listDecoded = jsonDecode(listReply) as Map<String, Object?>;
  _expectEq(listDecoded['custom.alpha'], 0.75, 'config list prefix');

  final resetReply = handlePureIpcConfigCommand(
    <String>['reset', 'custom.alpha'],
    store: store,
  );
  _expect(resetReply.startsWith('ok:'), 'config reset succeeds');
  _expectEq(store.read()['custom'], null, 'empty parent map pruned on reset');

  final missingReset = handlePureIpcConfigCommand(
    <String>['reset', 'custom.missing'],
    store: store,
  );
  _expect(
    missingReset.startsWith('err:'),
    'resetting nonexistent dotted path returns err, got $missingReset',
  );

  store.put('bars', <Object?>[
    <String, Object?>{'height': 36, 'edge': 'top'},
  ]);
  final listReset = handlePureIpcConfigCommand(
    <String>['reset', 'bars.0.height'],
    store: store,
  );
  _expect(listReset.startsWith('ok:'), 'config reset handles list indices');
  final barsAfter = store.read()['bars'] as List<Object?>;
  final firstBar = barsAfter.first as Map<Object?, Object?>;
  _expect(
    !firstBar.containsKey('height') && firstBar['edge'] == 'top',
    'list element key removed while preserving sibling keys: $barsAfter',
  );

  // Pack IPC handler against isolated native extension registry.
  final registry = ShellNativeExtensionRegistry();
  final packList = await handlePureIpcPackCommand(<String>['list'], registry);
  _expectEq(packList, '[]', 'empty native pack list');
  final packStatus = await handlePureIpcPackCommand(
    <String>['status'],
    registry,
  );
  _expectEq(
    (jsonDecode(packStatus) as Map<String, Object?>)['nativePackCount'],
    0,
    'empty native pack status count',
  );
  final mutateReply = await handlePureIpcPackCommand(
    <String>['enable', 'nonexistent'],
    registry,
  );
  _expect(
    mutateReply.startsWith('err:'),
    'unsupported pack subcommand returns err',
  );

  // Palette IPC handler.
  final palOk = await handlePureIpcPaletteCommand(
    <String>['export'],
    onExport: () async => true,
    onRestore: () async => 3,
  );
  _expectEq(palOk, 'ok: exported', 'palette export ok');
  final palRestore = await handlePureIpcPaletteCommand(
    <String>['restore'],
    onExport: () async => true,
    onRestore: () async => 3,
  );
  _expectEq(
    (jsonDecode(palRestore) as Map<String, Object?>)['restored'],
    3,
    'palette restore count',
  );

  // USB IPC handler with mock lsblk/udisksctl runner.
  final bus = ShellDataBus();
  final cmds = <String>[];
  final storage = RemovableStorageService(
    bus: bus,
    runner: (prog, args, {timeout}) async {
      cmds.add('$prog ${args.join(' ')}');
      if (prog == 'lsblk') {
        return (
          exitCode: 0,
          stdout: jsonEncode(<String, Object?>{
            'blockdevices': <Object?>[
              <String, Object?>{
                'name': 'sdb',
                'path': '/dev/sdb',
                'rm': true,
                'hotplug': true,
                'tran': 'usb',
                'type': 'disk',
                'model': 'FlashDrive',
                'children': <Object?>[
                  <String, Object?>{
                    'name': 'sdb1',
                    'path': '/dev/sdb1',
                    'pkname': 'sdb',
                    'label': 'USB_DISK',
                    'fstype': 'vfat',
                    'size': 8000000000,
                    'mountpoints': <String>['/run/media/user/USB_DISK'],
                    'type': 'part',
                  },
                ],
              },
            ],
          }),
        );
      }
      return (exitCode: 0, stdout: 'ok');
    },
  );
  final usbList = await handlePureIpcUsbCommand(<String>['list'], storage);
  final drives = jsonDecode(usbList) as List<Object?>;
  _expectEq(drives.length, 1, 'usb list parses 1 drive');
  final usbEject = await handlePureIpcUsbCommand(
    <String>['eject', '/dev/sdb1'],
    storage,
  );
  _expect(usbEject.startsWith('ok:'), 'usb eject succeeds');
  _expect(
    cmds.any((c) => c.contains('udisksctl unmount -b /dev/sdb1')),
    'unmount called',
  );
  _expect(
    cmds.any((c) => c.contains('udisksctl power-off -b /dev/sdb')),
    'power-off parent device called',
  );
  storage.dispose();
}

Future<void> _testNotificationHistoryRules(Directory tmpDir) async {
  var nowMs = 1_700_000_100_000;
  final histFile = File('${tmpDir.path}/notifications.json');
  final store = NotificationHistoryStore(
    file: histFile,
    clock: () => DateTime.fromMillisecondsSinceEpoch(nowMs),
  );

  store.addRule(
    const NotificationFilterRule(
      id: 'mute_noisy',
      appPattern: 'NoisyApp',
      action: NotificationRuleAction.mute,
    ),
  );
  store.addRule(
    const NotificationFilterRule(
      id: 'pin_urgent',
      keywordPattern: 'deploy',
      action: NotificationRuleAction.pinTop,
    ),
  );

  final muted = store.record(
    appName: 'NoisyApp',
    summary: 'Ping',
    body: 'Ignore me',
  );
  _expectEq(muted, null, 'muted app is dropped');

  final normal = store.record(
    appName: 'Chat',
    summary: 'Hello',
    body: 'Normal msg',
  );
  _expect(normal != null && !normal.pinned, 'normal notification recorded');

  nowMs += 1000;
  final dup = store.record(
    appName: 'Chat',
    summary: 'Hello',
    body: 'Normal msg',
  );
  _expectEq(dup?.count, 2, 'duplicate notification increments count');

  nowMs += 1000;
  final pinned = store.record(
    appName: 'CI',
    summary: 'Deploy finished',
    body: 'Prod build green',
  );
  _expect(pinned != null && pinned.pinned, 'keyword pinTop rule pins item');

  final all = store.entries();
  _expectEq(all.length, 2, '2 non-muted entries stored');
  _expectEq(all.first.appName, 'CI', 'pinned entry sorts first');

  store.markRead(pinned!.id);
  final unread = store.entries(includeRead: false);
  _expectEq(unread.length, 1, 'includeRead=false filters read entries');
  _expectEq(unread.first.appName, 'Chat', 'unread entry is Chat');

  store.clear(keepPinned: true);
  final afterClear = store.entries();
  _expectEq(afterClear.length, 1, 'clear keepPinned retains pinned item');
  _expectEq(afterClear.first.appName, 'CI', 'retained item is pinned CI');
}
