import 'dart:io';

import 'package:denial_design/kit_palette.dart';
import 'package:denial_design/kit_settings_order.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw StateError('FAIL: $msg');
}

void main() {
  // 1. Seed hex palette derivation.
  _expect(kitPaletteFromSeedHex('not-a-hex') == null, 'rejects invalid hex');
  final pal = kitPaletteFromSeedHex('#7fbbb3');
  _expect(pal != null, 'derives palette from valid hex');
  _expect(pal!.dark.background != pal.light.background, 'distinct dark/light bg');
  _expect(pal.dark.accent != 0 && pal.light.accent != 0, 'non-zero accents');

  // 2. KitSettingsToggleRegistry search & write.
  final reg = KitSettingsToggleRegistry();
  var flag = false;
  reg.register(
    KitSettingsToggleEntry(
      id: 'test.flag',
      pageId: 'shell.appearance',
      label: 'Dynamic Wallpaper',
      zhLabel: '动态壁纸',
      keywords: const <String>['video', 'shader'],
      read: () => flag,
      write: (v) => flag = v,
    ),
  );
  _expect(reg.search('动态').length == 1, 'matches zhLabel');
  _expect(reg.search('shader').length == 1, 'matches keywords');
  reg.byId('test.flag')!.write(true);
  _expect(reg.byId('test.flag')!.read() == true, 'writes live toggle');

  stdout.writeln('kit_palette_seed_test: ALL PASSED');
}
