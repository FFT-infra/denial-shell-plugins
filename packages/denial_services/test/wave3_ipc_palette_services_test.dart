import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:denial_design/kit_store.dart';
import 'package:denial_services/kit_ipc.dart';
import 'package:denial_services/kit_palette_export.dart';
import 'package:denial_services/shell_ipc_config_ops.dart';
import 'package:denial_services/wallpaper_hct.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('wave3_ipc_palette_services_test failed: $message');
  }
}

Future<void> _testIpcPersistentSubscribeStream() async {
  final tmp = await Directory.systemTemp.createTemp('denial_w3_ipc_');
  final sockPath = '${tmp.path}/shell.sock';
  final ipcFile = '${tmp.path}/shell.ipc';
  final server = KitIpcServer(socketPath: sockPath, ipcFilePath: ipcFile);

  try {
    await server.start((cmd) {
      if (cmd.verb == 'ping') return 'pong';
      return 'ok:${cmd.verb}';
    });

    final subSocket = await Socket.connect(
      InternetAddress(sockPath, type: InternetAddressType.unix),
      0,
    );
    final lines = <Map<String, Object?>>[];
    final subAck = Completer<void>();
    final gotWorkspaces = Completer<void>();
    final gotBusMedia = Completer<void>();

    var buf = '';
    final streamSub = subSocket.listen((bytes) {
      buf += utf8.decode(bytes, allowMalformed: true);
      while (buf.contains('\n')) {
        final idx = buf.indexOf('\n');
        final raw = buf.substring(0, idx).trim();
        buf = buf.substring(idx + 1);
        if (raw.isEmpty) continue;
        final decoded = jsonDecode(raw) as Map<String, Object?>;
        lines.add(decoded);
        if (decoded['event'] == 'subscribed' && !subAck.isCompleted) {
          subAck.complete();
        } else if (decoded['event'] == 'workspaces' &&
            !gotWorkspaces.isCompleted) {
          gotWorkspaces.complete();
        } else if (decoded['event'] == 'bus.media' && !gotBusMedia.isCompleted) {
          gotBusMedia.complete();
        }
      }
    });

    // Half-close write side after subscribing to verify server keeps streaming.
    subSocket.write('subscribe workspaces bus\n');
    await subSocket.flush();
    await subSocket.close();

    await subAck.future.timeout(const Duration(seconds: 3));
    _expect(
      server.subscriberCount == 1,
      'Expected 1 registered subscriber, got ${server.subscriberCount}',
    );

    server.publishEvent('notifications', const <String, Object?>{'id': 99});
    server.publishEvent('workspaces', const <String, Object?>{'active': 2});
    server.publishEvent('bus.media', const <String, Object?>{'playing': true});

    await Future.wait(<Future<void>>[
      gotWorkspaces.future,
      gotBusMedia.future,
    ]).timeout(const Duration(seconds: 3));

    final events = lines.map((e) => e['event']).toList();
    _expect(
      events.contains('subscribed') &&
          events.contains('workspaces') &&
          events.contains('bus.media') &&
          !events.contains('notifications'),
      'Topic filtering mismatch: $events',
    );

    // Request-response channel remains intact concurrently.
    final reqSocket = await Socket.connect(
      InternetAddress(sockPath, type: InternetAddressType.unix),
      0,
    );
    reqSocket.write('ping\n');
    await reqSocket.flush();
    await reqSocket.close();
    final reply = await utf8.decodeStream(reqSocket);
    _expect(reply.trim() == 'pong', 'Normal request-response failed: $reply');

    await streamSub.cancel();
    subSocket.destroy();
  } finally {
    await server.stop();
    _expect(
      server.subscriberCount == 0,
      'stop() must clear all subscribers',
    );
    if (await tmp.exists()) await tmp.delete(recursive: true);
  }
}

void _testShellIpcConfigOps() {
  _expect(parseCliValueLiteral('true') == true, 'parse true');
  _expect(parseCliValueLiteral('false') == false, 'parse false');
  _expect(parseCliValueLiteral('null') == null, 'parse null');
  _expect(parseCliValueLiteral('42') == 42, 'parse int');
  _expect(parseCliValueLiteral('-3.25') == -3.25, 'parse double');
  _expect(parseCliValueLiteral('dark') == 'dark', 'parse string');

  final arr = parseCliValueLiteral('[1, "two", true]') as List<Object?>;
  _expect(arr.length == 3 && arr[1] == 'two', 'parse JSON array');
  final obj = parseCliValueLiteral('{"enabled":true}') as Map<String, Object?>;
  _expect(obj['enabled'] == true, 'parse JSON object');

  final original = <String, Object?>{
    'theme': <String, Object?>{'dark': true, 'accent': '#0a84ff'},
    'bars': <Object?>[
      <String, Object?>{'height': 36},
    ],
  };

  _expect(
    readDottedPath(original, 'theme.accent') == '#0a84ff',
    'read nested map',
  );
  _expect(
    readDottedPath(original, 'bars.0.height') == 36,
    'read list element field',
  );
  _expect(readDottedPath(original, 'missing.path') == null, 'missing null');

  final updated = writeDottedPath(original, 'theme.dark', false);
  final created = writeDottedPath(updated, 'dock.autohide.delayMs', 250);
  _expect(
    readDottedPath(original, 'theme.dark') == true,
    'writeDottedPath must not mutate original input',
  );
  _expect(
    readDottedPath(created, 'theme.dark') == false &&
        readDottedPath(created, 'dock.autohide.delayMs') == 250,
    'writeDottedPath creates intermediate maps cleanly',
  );

  final flat = flattenDottedPaths(created, prefix: 'dock');
  _expect(
    flat['dock.autohide.delayMs'] == 250 && flat.length == 1,
    'flattenDottedPaths prefix filter failed: $flat',
  );
}

Future<void> _testPaletteTemplatesInjectorAndRollback() async {
  // 1. 22+ built-in templates render cleanly with zero unresolved tokens.
  const expectedNewApps = <String>{
    'vscode',
    'neovim',
    'zed',
    'emacs',
    'helix',
    'fcitx5',
    'firefox',
    'cava',
    'sway',
    'starship',
    'mango',
  };
  final appIds = kBuiltinPaletteTemplates.map((e) => e.appId).toSet();
  _expect(
    kBuiltinPaletteTemplates.length >= 22 && appIds.containsAll(expectedNewApps),
    'Expected >= 22 templates including all new targets, got $appIds',
  );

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
  final colorMap = tokens.toTemplateColors(scheme);
  for (final tpl in kBuiltinPaletteTemplates) {
    final rendered = renderPaletteTemplate(tpl.template, colorMap);
    _expect(
      !rendered.contains('{{') && !rendered.contains('}}'),
      'Unresolved token in ${tpl.appId}: $rendered',
    );
  }

  // 2. Idempotent marked-block config injection across all 3 comment styles.
  for (final style in PaletteMarkerStyle.values) {
    const base = 'user_setting = 1\n';
    final once = upsertMarkedConfigBlock(
      base,
      line: 'include denial-palette',
      style: style,
    );
    final twice = upsertMarkedConfigBlock(
      once,
      line: 'include denial-palette',
      style: style,
    );
    _expect(once == twice, 'Marked block must be idempotent for $style');
    _expect(
      once.contains('user_setting = 1') &&
          '>>> denial-palette >>>'.allMatches(once).length == 1,
      'User content preserved and single marker block emitted for $style',
    );
  }

  // 3. Custom @output: directive parsing and strict configDir confinement.
  final tmp = await Directory.systemTemp.createTemp('denial_w3_pal_');
  try {
    final cacheDir = Directory('${tmp.path}/cache')..createSync();
    final cfgDir = Directory('${tmp.path}/config')..createSync();
    final tplDir = Directory('${tmp.path}/templates')..createSync();

    _expect(
      resolveConfinedConfigOutputFile('../outside.conf', cfgDir) == null &&
          resolveConfinedConfigOutputFile('foo/../../escape.conf', cfgDir) ==
              null &&
          resolveConfinedConfigOutputFile('/etc/passwd', cfgDir) == null,
      'Path traversal outside configDir must be rejected',
    );
    final outsideDir = Directory('${tmp.path}/outside_target')..createSync();
    Link('${cfgDir.path}/evil_link').createSync(outsideDir.path);
    _expect(
      resolveConfinedConfigOutputFile('evil_link/pwn.conf', cfgDir) == null,
      'Symlink escaping configDir must be rejected',
    );
    final confined = resolveConfinedConfigOutputFile(
      r'$XDG_CONFIG_HOME/custom/app.conf',
      cfgDir,
    );
    _expect(
      confined != null && confined.path == '${cfgDir.path}/custom/app.conf',
      'Confined XDG_CONFIG_HOME output path mismatch: ${confined?.path}',
    );

    File('${tplDir.path}/my-zed.json.tmpl').writeAsStringSync(
      '// @output: zed/custom-theme.json\n'
      '{"accent": "{{colors.primary}}"}\n',
    );
    File('${tplDir.path}/evil.txt.tmpl').writeAsStringSync(
      '# @output: ../escape.txt\n'
      'BAD={{colors.primary}}\n',
    );

    final existingKittyConf = File('${cfgDir.path}/kitty/kitty.conf')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('font_size 13\n');

    final store = KitStore(File('${tmp.path}/kit.json'));
    savePaletteDeployPrefs(
      apps: const <String>{'kitty', 'vscode'},
      injectApps: const <String>{'kitty', 'niri', 'gtk4'},
      useSymlink: false,
      syncGsettings: false,
      store: store,
    );
    final prefs = readPaletteDeployPrefs(store: store);
    _expect(
      prefs.apps.containsAll(const <String>{'kitty', 'vscode'}) &&
          prefs.injectApps.containsAll(const <String>{'kitty', 'niri', 'gtk4'}),
      'Deploy/inject prefs round-trip failed',
    );

    final signals = <String>[];
    final ok = await KitPaletteExport.exportIfEnabled(
      enabled: true,
      tokens: tokens,
      hct: scheme,
      cacheDir: cacheDir,
      customTemplatesDir: tplDir,
      configDir: cfgDir,
      deployApps: prefs.apps,
      injectApps: prefs.injectApps,
      commandRunner: (program, args, {timeout}) async {
        signals.add('$program ${args.join(' ')}');
        return const (exitCode: 0, stdout: '');
      },
    );
    _expect(ok, 'exportIfEnabled with custom output + injectApps failed');

    _expect(
      existingKittyConf.readAsStringSync().contains('# >>> denial-palette >>>') &&
          existingKittyConf.readAsStringSync().contains('font_size 13'),
      'kitty.conf should receive marked block preserving font_size',
    );
    _expect(
      File('${cfgDir.path}/niri/config.kdl')
          .readAsStringSync()
          .contains('// >>> denial-palette >>>'),
      'niri/config.kdl should receive slash marked block',
    );
    _expect(
      File('${cfgDir.path}/gtk-4.0/gtk.css')
          .readAsStringSync()
          .contains('/* >>> denial-palette >>> */'),
      'gtk-4.0/gtk.css should receive css marked block',
    );
    final customZed = File('${cfgDir.path}/zed/custom-theme.json');
    _expect(
      customZed.existsSync() &&
          (jsonDecode(customZed.readAsStringSync()) as Map)['accent'] != null,
      'Custom .tmpl @output deployed valid JSON',
    );
    _expect(
      !File('${tmp.path}/escape.txt').existsSync(),
      'Traversal custom .tmpl output must never be written',
    );
    _expect(
      signals.contains('pkill -USR1 -x kitty'),
      'Reload signal for kitty should fire: $signals',
    );

    final restored = await KitPaletteExport.restoreLastBackup(cacheDir: cacheDir);
    _expect(restored >= 5, 'Expected >= 5 restored items, got $restored');
    _expect(
      existingKittyConf.readAsStringSync() == 'font_size 13\n',
      'kitty.conf must roll back to exact original content',
    );
    _expect(
      !File('${cfgDir.path}/niri/config.kdl').existsSync() &&
          !File('${cfgDir.path}/gtk-4.0/gtk.css').existsSync() &&
          !customZed.existsSync() &&
          !File('${cfgDir.path}/Code/User/denial-palette.json').existsSync(),
      'Newly created deploy/inject/custom files must be removed on rollback',
    );
  } finally {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  }
}

Future<void> _testTrack2PalettePlacementAndIpcXdg() async {
  // 1. GTK CSS @import must be prepended before existing CSS rules.
  const cssBefore = 'window { background: #111; }\n';
  final gtkAfter = upsertMarkedConfigBlock(
    cssBefore,
    line: '@import url("denial-palette.css");',
    style: PaletteMarkerStyle.css,
    placement: PaletteInjectionPlacement.prepend,
  );
  _expect(
    gtkAfter.indexOf('@import url("denial-palette.css");') <
        gtkAfter.indexOf('window {'),
    'GTK CSS @import must precede rules: $gtkAfter',
  );

  // 2. Foot/Fuzzel INI injection must insert inside existing [main] section.
  const iniBefore = '[main]\nfont=monospace:size=11\n\n[colors]\nalpha=0.9\n';
  final iniAfter = upsertMarkedConfigBlock(
    iniBefore,
    line: 'include=/tmp/cfg/foot/denial-palette.ini',
    style: PaletteMarkerStyle.hash,
    placement: PaletteInjectionPlacement.iniSection,
    sectionHeader: '[main]',
  );
  _expect(
    iniAfter.indexOf('[main]') < iniAfter.indexOf('include=/tmp/cfg/foot') &&
        iniAfter.indexOf('include=/tmp/cfg/foot') < iniAfter.indexOf('[colors]'),
    'INI include must stay inside [main] before [colors]: $iniAfter',
  );

  // 3. Alacritty existing [general] + existing import array must NOT duplicate [general] or import.
  const alacrittyExisting =
      '[general]\nimport = ["/home/u/.config/alacritty/base.toml"]\n\n[font]\nsize = 12\n';
  final alacrittyUpdated = upsertAlacrittyImport(
    alacrittyExisting,
    '/tmp/cfg/alacritty/denial-palette.toml',
  );
  _expect(
    '[general]'.allMatches(alacrittyUpdated).length == 1 &&
        'import ='.allMatches(alacrittyUpdated).length == 1 &&
        alacrittyUpdated.contains('/home/u/.config/alacritty/base.toml') &&
        alacrittyUpdated.contains('/tmp/cfg/alacritty/denial-palette.toml'),
    'Alacritty merge must preserve single [general] and single import array: $alacrittyUpdated',
  );
  final alacrittyRemoved = removeAlacrittyImport(
    alacrittyUpdated,
    '/tmp/cfg/alacritty/denial-palette.toml',
  );
  _expect(
    !alacrittyRemoved.contains('/tmp/cfg/alacritty/denial-palette.toml') &&
        alacrittyRemoved.contains('/home/u/.config/alacritty/base.toml'),
    'Alacritty removal must drop only Denial path: $alacrittyRemoved',
  );

  // 4. Starship replaces existing root palette key and embeds [palettes.denial].
  const starshipExisting = 'palette = "catppuccin"\n\n[character]\nsuccess_symbol = ">"\n';
  final starshipUpdated = upsertStarshipPalette(
    starshipExisting,
    '[palettes.denial]\nprimary = "#4da3ff"\n',
  );
  _expect(
    RegExp(r'^palette\s*=', multiLine: true).allMatches(starshipUpdated).length == 1 &&
        starshipUpdated.contains('palette = "denial"') &&
        starshipUpdated.contains('[palettes.denial]'),
    'Starship must replace root palette key and embed [palettes.denial]: $starshipUpdated',
  );
  final starshipRemoved = removeStarshipPalette(starshipUpdated);
  _expect(
    !starshipRemoved.contains('palette = "denial"') &&
        !starshipRemoved.contains('[palettes.denial]') &&
        starshipRemoved.contains('[character]'),
    'Starship cleanup must remove both key and table: $starshipRemoved',
  );

  // 5. VS Code JSONC (comments + trailing comma) merges and uninjects cleanly.
  const vscodeJsonc = '''{
  // user comment with https://example.com
  "editor.fontSize": 14,
  /* block comment */
  "workbench.colorCustomizations": {
    "existing": "#111",
  },
}''';
  final merged = mergeVscodeColorCustomizations(
    vscodeJsonc,
    '{"workbench.colorCustomizations": {"focusBorder": "#4da3ff"}}',
  );
  _expect(
    merged != null &&
        merged.contains('"editor.fontSize": 14') &&
        merged.contains('"existing": "#111"') &&
        merged.contains('"focusBorder": "#4da3ff"'),
    'VS Code JSONC merge must preserve user settings: $merged',
  );
  final unmerged = removeVscodeColorCustomizations(merged!, const <String>[
    'focusBorder',
  ]);
  _expect(
    unmerged != null &&
        unmerged.contains('"existing": "#111"') &&
        !unmerged.contains('"focusBorder"'),
    'VS Code uninject must remove only Denial keys: $unmerged',
  );

  // 6. Unchecked inject target cleans up kitty + vscode cleanly.
  final tmp = await Directory.systemTemp.createTemp('denial-p2-uninject-');
  try {
    final cfgDir = Directory('${tmp.path}/cfg')..createSync(recursive: true);
    final cacheDir = Directory('${tmp.path}/cache')
      ..createSync(recursive: true);
    final kittyConf = File('${cfgDir.path}/kitty/kitty.conf')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        upsertMarkedConfigBlock(
          'font_size 12\n',
          line: 'include denial-palette.conf',
          style: PaletteMarkerStyle.hash,
        ),
      );
    final vscodeSettings = File('${cfgDir.path}/Code/User/settings.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(merged);
    await deployPaletteApps(
      deployApps: const <String>{'kitty'},
      injectApps: const <String>{},
      cacheDir: cacheDir,
      configDir: cfgDir,
      renderedByAppId: const <String, String>{'kitty': 'background #111\n'},
    );
    final cleaned = kittyConf.readAsStringSync();
    final cleanedVscode = vscodeSettings.readAsStringSync();
    _expect(
      cleaned.contains('font_size 12') &&
          !cleaned.contains('>>> denial-palette >>>'),
      'Unchecked inject app must remove marked block: $cleaned',
    );
    _expect(
      cleanedVscode.contains('"existing": "#111"') &&
          !cleanedVscode.contains('"focusBorder"'),
      'Unchecked vscode must remove Denial keys from settings.json: $cleanedVscode',
    );
  } finally {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  }

  // 6. kitIpcFilePath respects XDG_CONFIG_HOME.
  final xdgIpc = kitIpcFilePath(
    env: const <String, String>{
      'HOME': '/home/tester',
      'XDG_CONFIG_HOME': '/custom/xdg',
    },
  );
  _expect(
    xdgIpc == '/custom/xdg/denial/plugins/denial_shell.ipc',
    'kitIpcFilePath must honor XDG_CONFIG_HOME, got $xdgIpc',
  );
}

Future<void> main() async {
  await _testIpcPersistentSubscribeStream();
  _testShellIpcConfigOps();
  await _testPaletteTemplatesInjectorAndRollback();
  await _testTrack2PalettePlacementAndIpcXdg();
  stdout.writeln('wave3_ipc_palette_services_test passed');
}
