import 'dart:convert';
import 'dart:io';

import 'package:denial_services/kit_palette_export.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('kit_palette_export_test failed: $message');
}

Future<void> main() async {
  const sample = KitPaletteTokens(
    dark: true,
    accentHex: '#0a84ff',
    accentTextHex: '#ffffff',
    surfaceHex: '#1c1c1e',
    panelHex: '#2c2c2e',
    inkHex: '#f5f5f7',
    mutedHex: '#98989d',
    borderHex: '#ffffff24',
    lookId: 'clavis',
  );

  _expect(
    KitPaletteTokens.hexRgb(0xff0a84ff) == '#0a84ff',
    'hexRgb formats 6 hex digits cleanly',
  );
  _expect(
    KitPaletteTokens.hexRgba(0x80ffffff) == '#ffffff80',
    'hexRgba encodes alpha channel cleanly',
  );

  final decoded = jsonDecode(KitPaletteExport.formatJson(sample)) as Map;
  _expect(
    decoded['accent'] == '#0a84ff' &&
        decoded['brightness'] == 'dark' &&
        decoded['look'] == 'clavis',
    'JSON palette export round-trips semantic tokens',
  );

  final css = KitPaletteExport.formatCss(sample);
  _expect(
    css.contains('@define-color denial_accent #0a84ff;') &&
        css.contains('--denial-accent: #0a84ff;'),
    'CSS palette export includes both GTK @define-color and CSS variables',
  );

  final tmp = await Directory.systemTemp.createTemp('denial_palette_test_');
  try {
    final disabledOk = await KitPaletteExport.exportIfEnabled(
      enabled: false,
      tokens: sample,
      cacheDir: tmp,
    );
    _expect(
      !disabledOk && !await File('${tmp.path}/palette.json').exists(),
      'disabled exporter performs zero filesystem writes',
    );

    final enabledOk = await KitPaletteExport.exportIfEnabled(
      enabled: true,
      tokens: sample,
      cacheDir: tmp,
    );
    _expect(
      enabledOk &&
          await File('${tmp.path}/palette.json').exists() &&
          await File('${tmp.path}/palette.css').exists(),
      'enabled exporter writes palette.json and palette.css cleanly',
    );
  } finally {
    await tmp.delete(recursive: true);
  }

  stdout.writeln('All kit_palette_export tests passed.');
}
