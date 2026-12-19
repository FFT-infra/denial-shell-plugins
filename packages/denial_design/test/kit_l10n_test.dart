import 'dart:io';

import 'package:denial_design/kit_l10n_locales.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('kit_l10n_test failed: $message');
}

void main() {
  final tables = <String, Map<String, String>>{
    'zh': kitL10nZh,
    'ja': kitL10nJa,
    'ko': kitL10nKo,
    'de': kitL10nDe,
    'fr': kitL10nFr,
    'es': kitL10nEs,
  };
  const coreKeys = <String>[
    'Desktop Settings',
    'Appearance & Desktop',
    'Displays & Windows',
    'Notifications & Control',
    'Launcher & System',
    'Plugin Store',
    'Open Studio',
    'Control Centre',
    'Notification Centre',
    'Do Not Disturb',
    'Night Light',
    'Hot Corners',
    'Window Rules',
    'Volume',
    'Brightness',
    'Calendar',
    'Weather',
    'Language',
    'Undo',
    'Redo',
    'Capture Region',
    'Pick Color',
  ];
  final baselineKeys = kitL10nZh.keys.toSet();
  for (final entry in tables.entries) {
    _expect(
      entry.value.length >= 500,
      'Expected >= 500 translations in ${entry.key}, got ${entry.value.length}',
    );
    final keys = entry.value.keys.toSet();
    final missing = baselineKeys.difference(keys);
    final extra = keys.difference(baselineKeys);
    _expect(
      missing.isEmpty && extra.isEmpty,
      'Key set mismatch in ${entry.key}: missing=${missing.take(5)} extra=${extra.take(5)}',
    );
    for (final k in coreKeys) {
      final v = entry.value[k];
      _expect(
        v != null && v.trim().isNotEmpty,
        'Missing core key "$k" in locale ${entry.key}',
      );
    }
    for (final kv in entry.value.entries) {
      _expect(
        kv.value.trim().isNotEmpty,
        'Empty value for "${kv.key}" in locale ${entry.key}',
      );
      _expect(
        !kv.value.contains(String.fromCharCode(0x00b7)),
        'Disallowed middle dot in ${entry.key}["${kv.key}"]',
      );
    }
  }
  _expect(normalizeKitLocaleCode(null) == '', 'null normalizes to empty');
  _expect(normalizeKitLocaleCode('') == '', 'empty normalizes to empty');
  _expect(normalizeKitLocaleCode('system') == '', 'system normalizes to empty');
  _expect(normalizeKitLocaleCode('Auto') == '', 'Auto normalizes to empty');
  _expect(normalizeKitLocaleCode('zh_CN') == 'zh', 'zh_CN normalizes to zh');
  _expect(normalizeKitLocaleCode('zh-Hans') == 'zh', 'zh-Hans normalizes to zh');
  _expect(normalizeKitLocaleCode('EN-US') == 'en', 'EN-US normalizes to en');
  _expect(normalizeKitLocaleCode(' ja ') == 'ja', 'ja trims cleanly');
  stdout.writeln(
    'kit_l10n_test passed (${baselineKeys.length} keys x ${tables.length} locales)',
  );
}
