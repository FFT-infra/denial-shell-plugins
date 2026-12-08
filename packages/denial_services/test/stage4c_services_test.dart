import 'dart:io';

import 'package:denial_services/keyboard_ime_probe.dart';
import 'package:denial_services/kit_palette_export.dart';
import 'package:denial_services/linux_shell_data.dart';
import 'package:denial_services/night_light_lut.dart';
import 'package:denial_services/vpn_service.dart';
import 'package:denial_services/wallpaper_hct.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw StateError('stage4c_services_test failed: $msg');
}

void _testNightLightLut() {
  final warm = kelvinToRgb(1800);
  final neutral = kelvinToRgb(6500);
  _expect(warm.r > warm.b, '1800K should have stronger red than blue');
  _expect(warm.b < neutral.b, '1800K should reduce blue vs 6500K');
  _expect(neutral.r == 1.0 && neutral.g == 1.0 && neutral.b == 1.0, '6500K neutral');

  final lut = generateCubeLut(size: 5, kelvin: 3200, gamma: 1.1, contrast: 1.05);
  final lines = lut.trim().split('\n');
  _expect(lines.first.contains('TITLE'), 'LUT missing TITLE');
  _expect(lines.any((l) => l == 'LUT_3D_SIZE 5'), 'LUT missing size 5');
  final dataLines = lines.where(
    (l) => !l.startsWith('TITLE') && !l.startsWith('DOMAIN') && !l.startsWith('LUT_3D_SIZE'),
  );
  _expect(dataLines.length == 125, 'Expected 5^3 = 125 LUT rows, got ${dataLines.length}');
}

void _testKeyboardLedAndVpnParsers() {
  final tmp = Directory.systemTemp.createTempSync('denial_kbd_test_');
  try {
    final caps = Directory('${tmp.path}/input3::capslock')..createSync();
    File('${caps.path}/brightness').writeAsStringSync('1\n');
    final numDir = Directory('${tmp.path}/input3::numlock')..createSync();
    File('${numDir.path}/brightness').writeAsStringSync('0\n');
    final leds = readKeyboardLedStates(ledsRoot: tmp);
    _expect(leds.capsLock && !leds.numLock, 'CapsLock=true, NumLock=false expected');
  } finally {
    tmp.deleteSync(recursive: true);
  }

  final nm = parseNmcliVpnConnections(
    'corp-vpn:vpn:activated\nhome-wg:wireguard:disconnected\nwifi0:802-11-wireless:activated',
  );
  _expect(nm.length == 2, 'Should parse 2 VPN/WireGuard NM entries');
  _expect(nm[0].active && nm[0].kind == 'nm-vpn', 'corp-vpn active nm-vpn');
  _expect(!nm[1].active && nm[1].kind == 'wireguard', 'home-wg inactive wireguard');

  final ts = parseTailscaleStatusJson(
    '{"BackendState":"Running","Self":{"HostName":"builder","TailscaleIPs":["100.64.0.1"]}}',
  );
  _expect(ts != null && ts.active && ts.detail == '100.64.0.1', 'Tailscale active IP');

  final wg = parseWireGuardLinkOutput('12: wg0: <POINTOPOINT,NOARP,UP> mtu 1420 state UNKNOWN');
  _expect(wg.length == 1 && wg.first.name == 'wg0' && wg.first.active, 'WireGuard wg0 active');

  final pac = parsePacmanUpdates('mesa 24.0.1-1 -> 24.0.2-1\nwaybar 0.10.0 -> 0.11.0');
  _expect(pac.length == 2 && pac.first.name == 'mesa' && pac.first.version == '24.0.2-1', 'Pacman parser');
}

Future<void> _testPaletteTemplatesAndBackup() async {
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
  final ansi = buildHarmonizedAnsiPalette(scheme);
  _expect(ansi.length == 16, 'Expected 16 ANSI colors');
  _expect(ansi.toSet().length >= 14, 'ANSI 16 colors should be distinct, got ${ansi.toSet().length}');

  final colorMap = tokens.toTemplateColors(scheme);
  final rendered = renderPaletteTemplate(
    'fg={{colors.primary.upper}} strip={{colors.primary.strip | upper}} a={{colors.surface.strip | alpha(0.5)}}',
    colorMap,
  );
  _expect(!rendered.contains('{{'), 'Template tokens should all resolve: $rendered');

  _expect(kBuiltinPaletteTemplates.length >= 22, 'Expected >= 22 app templates');

  final tmp = Directory.systemTemp.createTempSync('denial_pal_test_');
  try {
    final cacheDir = Directory('${tmp.path}/cache')..createSync();
    final tplDir = Directory('${tmp.path}/templates')..createSync();
    File('${cacheDir.path}/kitty.conf').writeAsStringSync('# old kitty\n');
    File('${tplDir.path}/custom.txt.tpl').writeAsStringSync('COLOR={{colors.color11.strip}}\n');

    final ok = await KitPaletteExport.exportIfEnabled(
      enabled: true,
      tokens: tokens,
      hct: scheme,
      cacheDir: cacheDir,
      customTemplatesDir: tplDir,
    );
    _expect(ok, 'exportIfEnabled should succeed');
    final kitty = File('${cacheDir.path}/kitty.conf').readAsStringSync();
    _expect(kitty.contains('color14 ') && kitty.contains('color15 '), 'Kitty must export all 16 ANSI colors');
    final customOut = File('${cacheDir.path}/custom.txt').readAsStringSync();
    _expect(customOut.startsWith('COLOR=') && !customOut.contains('{{'), 'Custom template rendered');
    _expect(File('${cacheDir.path}/kitty.conf.bak').existsSync(), '.bak backup created before overwrite');

    final restoredCount = await KitPaletteExport.restoreLastBackup(cacheDir: cacheDir);
    _expect(restoredCount == 1, 'Expected 1 backed up file restored');
    _expect(File('${cacheDir.path}/kitty.conf').readAsStringSync() == '# old kitty\n', 'Undo restored original');
  } finally {
    tmp.deleteSync(recursive: true);
  }
}

Future<void> main() async {
  _testNightLightLut();
  _testKeyboardLedAndVpnParsers();
  await _testPaletteTemplatesAndBackup();
  stdout.writeln('stage4c_services_test passed');
}
