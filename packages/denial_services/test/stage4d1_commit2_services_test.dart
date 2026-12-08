import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_store.dart';
import 'package:denial_services/detached_run.dart';
import 'package:denial_services/keyboard_ime_probe.dart';
import 'package:denial_services/kit_palette_export.dart';
import 'package:denial_services/linux_shell_data.dart';
import 'package:denial_services/night_light_state.dart';
import 'package:denial_services/vpn_service.dart';
import 'package:denial_services/wallpaper_hct.dart';
import 'package:denial_services/weather_service.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('stage4d1_commit2_services_test failed: $message');
  }
}

Future<void> _testVpnEscapedColonAndWireGuard() async {
  // 1. Escaped colons & backslashes in nmcli terse output
  final cols = splitNmcliTerseLine(r'corp\:east\\hq:vpn:activated');
  _expect(cols.length == 3, 'Expected 3 columns, got ${cols.length}');
  _expect(cols[0] == r'corp:east\hq', 'Unexpected unescaped name: ${cols[0]}');

  final nm = parseNmcliVpnConnections(
    r'office\:us-west:vpn:activated' '\n'
    r'home\:wg0:wireguard:disconnected' '\n'
    'eth0:802-3-ethernet:activated',
  );
  _expect(nm.length == 2, 'Expected 2 VPN entries, got ${nm.length}');
  _expect(nm[0].name == 'office:us-west' && nm[0].active && nm[0].managedByNm,
      'office:us-west should parse cleanly');
  _expect(nm[1].name == 'home:wg0' && !nm[1].active && nm[1].kind == 'wireguard',
      'home:wg0 should parse cleanly');

  // 2. Standalone WireGuard discovery + show parsing
  final tmp = Directory.systemTemp.createTempSync('denial_wg_test_');
  try {
    File('${tmp.path}/wg0.conf').writeAsStringSync('[Interface]\n');
    File('${tmp.path}/work_eu.conf').writeAsStringSync('[Interface]\n');
    File('${tmp.path}/-bad.conf').writeAsStringSync('[Interface]\n');
    final discovered = discoverWireGuardConfigNames(configDir: tmp);
    _expect(
      discovered.length == 2 &&
          discovered.contains('wg0') &&
          discovered.contains('work_eu'),
      'Expected valid WireGuard configs only, got $discovered',
    );
    final parsed = parseWireGuardShowOutput('wg0\n', configNames: discovered);
    final wg0 = parsed.firstWhere((e) => e.name == 'wg0');
    final work = parsed.firstWhere((e) => e.name == 'work_eu');
    _expect(wg0.active && !wg0.managedByNm, 'wg0 should be active standalone');
    _expect(!work.active && !work.managedByNm, 'work_eu should be inactive');
  } finally {
    tmp.deleteSync(recursive: true);
  }

  // 3. Standalone WireGuard toggle falls back to wg-quick up/down
  final invoked = <String>[];
  Future<DetachedResult> mockRunner(
    String program,
    List<String> args, {
    Duration? timeout,
  }) async {
    invoked.add('$program ${args.join(' ')}');
    if (program == 'nmcli') return const (exitCode: 10, stdout: '');
    if (program == 'wg-quick') return const (exitCode: 0, stdout: '');
    return const (exitCode: 127, stdout: '');
  }

  final upOk = await connectVpnProfile(
    name: 'wg0',
    kind: 'wireguard',
    managedByNm: false,
    runner: mockRunner,
  );
  _expect(upOk, 'Standalone wg-quick up should succeed');
  _expect(
    invoked.contains('wg-quick up wg0'),
    'Expected wg-quick up wg0 invocation: $invoked',
  );

  final downOk = await disconnectVpnProfile(
    name: 'wg0',
    kind: 'wireguard',
    managedByNm: false,
    runner: mockRunner,
  );
  _expect(downOk, 'Standalone wg-quick down should succeed');
  _expect(
    invoked.contains('wg-quick down wg0'),
    'Expected wg-quick down wg0 invocation: $invoked',
  );

  final unsafeRejected = await connectVpnProfile(
    name: '--evil',
    kind: 'wireguard',
    runner: mockRunner,
  );
  _expect(!unsafeRejected, 'Flag-like VPN name must be rejected');
}

Future<void> _testKeyboardImeIbusFallback() async {
  final direct = parseIbusEngineOutput('xkb:us::eng\n');
  _expect(direct.available && !direct.imActive && direct.imName == 'xkb:us::eng',
      'xkb engine should report direct input');
  final cjk = parseIbusEngineOutput('libpinyin\n');
  _expect(cjk.available && cjk.imActive && cjk.imName == 'libpinyin',
      'libpinyin should report active IME');

  final tmp = Directory.systemTemp.createTempSync('denial_ime_leds_');
  try {
    final caps = Directory('${tmp.path}/input0::capslock')..createSync();
    File('${caps.path}/brightness').writeAsStringSync('1\n');

    var activeIbusEngine = 'xkb:us::eng';
    Future<DetachedResult> mockImeRunner(
      String program,
      List<String> args, {
      Duration? timeout,
      int? maxOutputBytes,
    }) async {
      if (program == 'fcitx5-remote') return const (exitCode: 127, stdout: '');
      if (program == 'ibus' && args.length == 1 && args.first == 'engine') {
        return (exitCode: 0, stdout: '$activeIbusEngine\n');
      }
      if (program == 'ibus' && args.first == 'list-engine') {
        return const (exitCode: 0, stdout: 'xkb:us::eng\nlibpinyin\n');
      }
      if (program == 'ibus' && args.length == 2 && args.first == 'engine') {
        activeIbusEngine = args[1];
        return const (exitCode: 0, stdout: '');
      }
      return const (exitCode: 127, stdout: '');
    }

    final before = await probeKeyboardIme(ledsRoot: tmp, runner: mockImeRunner);
    _expect(
      !before.fcitxAvailable &&
          before.ibusAvailable &&
          before.imeBackend == 'ibus' &&
          !before.imActive &&
          before.capsLock,
      'IBus fallback probe failed',
    );

    final toggledOn = await toggleInputMethod(runner: mockImeRunner);
    _expect(toggledOn && activeIbusEngine == 'libpinyin',
        'IBus toggle should activate libpinyin');
    final after = await probeKeyboardIme(ledsRoot: tmp, runner: mockImeRunner);
    _expect(after.imActive && after.imName == 'libpinyin',
        'IBus active state should reflect libpinyin');
  } finally {
    tmp.deleteSync(recursive: true);
  }
}

Future<void> _testNightLightPersistenceConcurrencyRollback() async {
  final tmp = Directory.systemTemp.createTempSync('denial_nl_test_');
  try {
    final storeFile = File('${tmp.path}/kit.json');
    final store = KitStore(storeFile);
    final gate = Completer<bool>();
    var backendCalls = 0;

    final c1 = NightLightCoordinator(
      store: store,
      applyBackend: (cfg) {
        backendCalls++;
        if (backendCalls == 1) return gate.future;
        return Future<bool>.value(cfg.kelvin >= 2000);
      },
    );

    // Concurrent _busy guard
    final first = c1.setConfig(
      isEnabled: true,
      nextKelvin: 3400,
      nextGamma: 1.15,
      nextContrast: 1.05,
      nextSchedule: const NightLightSchedule(
        enabled: true,
        startHour: 22,
        startMinute: 30,
        endHour: 6,
        endMinute: 30,
      ),
    );
    _expect(c1.isBusy, 'Coordinator should be busy during backend call');
    final overlapping = await c1.setConfig(nextKelvin: 2800);
    _expect(!overlapping, 'Overlapping setConfig must be rejected while busy');
    gate.complete(true);
    _expect(await first, 'First setConfig should succeed');
    _expect(!c1.isBusy, 'Coordinator should clear busy flag');

    // Persistence across fresh coordinator & store reload
    final store2 = KitStore(storeFile);
    final c2 = NightLightCoordinator(
      store: store2,
      applyBackend: (_) async => false,
    );
    final hydrated = c2.hydrate();
    _expect(
      hydrated.kelvin == 3400 &&
          (hydrated.gamma - 1.15).abs() < 1e-6 &&
          (hydrated.contrast - 1.05).abs() < 1e-6 &&
          hydrated.schedule.enabled &&
          hydrated.schedule.startHour == 22 &&
          hydrated.schedule.startMinute == 30,
      'Hydrated NightLight config mismatch: ${hydrated.toJson()}',
    );
    _expect(
      hydrated.schedule.isActiveAt(DateTime(2026, 1, 1, 23, 0)),
      'Overnight schedule should be active at 23:00',
    );
    _expect(
      !hydrated.schedule.isActiveAt(DateTime(2026, 1, 1, 14, 0)),
      'Overnight schedule should be inactive at 14:00',
    );

    // Atomic rollback on backend failure
    final failResult = await c2.setConfig(
      isEnabled: true,
      nextKelvin: 1900,
      nextGamma: 1.5,
      nextContrast: 1.3,
    );
    _expect(!failResult, 'Failed backend apply should return false');
    _expect(
      !c2.state.enabled &&
          c2.state.kelvin == 3400 &&
          (c2.state.gamma - 1.15).abs() < 1e-6 &&
          (c2.state.contrast - 1.05).abs() < 1e-6,
      'Failed setConfig must roll back all values atomically',
    );
  } finally {
    tmp.deleteSync(recursive: true);
  }
}

Future<void> _testPalette13AppsDeployRollbackAndHooks() async {
  // 1. All 13 apps present including niri + qt6ct complete color groups
  const expectedApps = <String>{
    'kitty',
    'alacritty',
    'ghostty',
    'foot',
    'wezterm',
    'gtk3',
    'gtk4',
    'qt',
    'btop',
    'fuzzel',
    'rofi',
    'hyprland',
    'niri',
  };
  final actualApps = kBuiltinPaletteTemplates.map((e) => e.appId).toSet();
  _expect(
    actualApps.containsAll(expectedApps) && actualApps.length >= 22,
    'Expected >= 22 apps including original 13, got $actualApps',
  );

  // 2. Shell-arg hook parser with quotes & && chains
  final parsedHooks = parsePaletteHookCommands(
    'notify-send "Palette Ready" \'Dark Mode\' && killall -USR1 kitty && echo a\\ b',
  );
  _expect(parsedHooks.length == 3, 'Expected 3 chained commands');
  _expect(
    parsedHooks[0].length == 3 &&
        parsedHooks[0][0] == 'notify-send' &&
        parsedHooks[0][1] == 'Palette Ready' &&
        parsedHooks[0][2] == 'Dark Mode',
    'Quoted arguments broken: ${parsedHooks[0]}',
  );
  _expect(
    parsedHooks[2].length == 2 && parsedHooks[2][1] == 'a b',
    'Backslash-escaped space broken: ${parsedHooks[2]}',
  );

  // 3. Real opt-in deployment + qt6ct 3 groups + gsettings + timestamped backup/rollback
  const tokens = KitPaletteTokens(
    dark: true,
    accentHex: '#4da3ff',
    accentTextHex: '#001a33',
    surfaceHex: '#10141c',
    panelHex: '#181e28',
    inkHex: '#eef2f8',
    mutedHex: '#9aa5b5',
    borderHex: '#2c3545',
  );
  final scheme = WallpaperHctScheme.fromSeed(0xff4da3ff, dark: true);

  final tmp = Directory.systemTemp.createTempSync('denial_pal_deploy_');
  try {
    final cacheDir = Directory('${tmp.path}/cache')..createSync();
    final cfgDir = Directory('${tmp.path}/config')..createSync();
    final existingKitty = File('${cfgDir.path}/kitty/denial-palette.conf')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('# user original kitty\n');

    final ranCommands = <String>[];
    final ok = await KitPaletteExport.exportIfEnabled(
      enabled: true,
      tokens: tokens,
      hct: scheme,
      cacheDir: cacheDir,
      configDir: cfgDir,
      deployApps: const <String>{'kitty', 'qt', 'niri'},
      useSymlink: false,
      syncGsettings: true,
      hookCommandString: 'echo "hello world" && echo second',
      commandRunner: (program, args, {timeout}) async {
        ranCommands.add('$program:${args.join('|')}');
        return const (exitCode: 0, stdout: '');
      },
    );
    _expect(ok, 'exportIfEnabled with deployApps should succeed');

    final qtText = File('${cfgDir.path}/qt6ct/colors/denial.conf')
        .readAsStringSync();
    _expect(
      qtText.contains('active_colors=') &&
          qtText.contains('inactive_colors=') &&
          qtText.contains('disabled_colors=') &&
          !qtText.contains('{{'),
      'qt6ct.conf must emit active/inactive/disabled colors cleanly',
    );

    final niriText = File('${cfgDir.path}/niri/denial-palette.kdl')
        .readAsStringSync();
    _expect(niriText.contains('focus-ring') && !niriText.contains('{{'),
        'niri template must deploy cleanly');

    _expect(
      ranCommands.contains(
        'gsettings:set|org.gnome.desktop.interface|color-scheme|prefer-dark',
      ),
      'gsettings prefer-dark should be executed: $ranCommands',
    );
    _expect(
      ranCommands.contains('echo:hello world') &&
          ranCommands.contains('echo:second'),
      'Chained quoted hooks should execute cleanly: $ranCommands',
    );

    // Restore backup must restore pre-existing kitty config and remove new qt/niri files
    final restored = await KitPaletteExport.restoreLastBackup(cacheDir: cacheDir);
    _expect(restored >= 3, 'Expected >= 3 restored targets, got $restored');
    _expect(
      existingKitty.readAsStringSync() == '# user original kitty\n',
      'Original kitty config must be restored',
    );
    _expect(
      !File('${cfgDir.path}/niri/denial-palette.kdl').existsSync(),
      'Newly created niri file should be removed on rollback',
    );
  } finally {
    tmp.deleteSync(recursive: true);
  }
}

void _testWeatherIconsAndDynamicPkgManager() {
  // Weather WMO icon mapping fixes
  for (final rainCode in const <int>[51, 55, 61, 63, 65, 80, 81, 82]) {
    final desc = describeWmoCode(rainCode);
    _expect(
      desc.iconName != 'bolt.fill' && desc.iconName.contains('cloud.'),
      'Rain/shower code $rainCode must NOT use bolt.fill: ${desc.iconName}',
    );
  }
  for (final snowCode in const <int>[71, 73, 75, 77, 85, 86]) {
    final desc = describeWmoCode(snowCode);
    _expect(
      desc.iconName == 'cloud.snow.fill' && desc.iconName != 'moon.fill',
      'Snow code $snowCode must use cloud.snow.fill: ${desc.iconName}',
    );
  }
  _expect(
    describeWmoCode(95).iconName == 'cloud.bolt.rain.fill',
    'Thunderstorm should use cloud.bolt.rain.fill',
  );

  // APT parser + dynamic package manager resolution
  final apt = parseAptUpdates(
    'Listing... Done\n'
    'curl/noble-updates 8.5.0-2ubuntu10.4 amd64 [upgradable from: 8.5.0-2ubuntu10.3]\n'
    'mesa-vulkan-drivers/noble 24.0.9 amd64 [upgradable from: 24.0.5]\n',
  );
  _expect(apt.length == 2 && apt.first.name == 'curl' && apt.first.source == 'apt',
      'APT updates parser failed');

  final archRes = resolveSystemPackageManager(
    dnfAvailable: false,
    archAvailable: true,
    yayAvailable: false,
    paruAvailable: true,
    aptAvailable: false,
    flatpakAvailable: true,
    dnfCount: 0,
    pacmanCount: 4,
    aurCount: 2,
    aptCount: 0,
    flatpakCount: 1,
  );
  _expect(
    archRes.primaryId == 'paru' &&
        archRes.upgradeCommand == 'paru -Syu && flatpak update -y',
    'Arch+Paru resolution mismatch: ${archRes.upgradeCommand}',
  );

  final aptRes = resolveSystemPackageManager(
    dnfAvailable: false,
    archAvailable: false,
    yayAvailable: false,
    paruAvailable: false,
    aptAvailable: true,
    flatpakAvailable: false,
    dnfCount: 0,
    pacmanCount: 0,
    aurCount: 0,
    aptCount: 3,
    flatpakCount: 0,
  );
  _expect(
    aptRes.primaryId == 'apt' &&
        aptRes.upgradeCommand == 'sudo apt update && sudo apt upgrade -y',
    'APT resolution mismatch: ${aptRes.upgradeCommand}',
  );
}

Future<void> main() async {
  await _testVpnEscapedColonAndWireGuard();
  await _testKeyboardImeIbusFallback();
  await _testNightLightPersistenceConcurrencyRollback();
  await _testPalette13AppsDeployRollbackAndHooks();
  _testWeatherIconsAndDynamicPkgManager();
  stdout.writeln('stage4d1_commit2_services_test passed');
}
