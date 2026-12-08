import 'dart:io';

import 'package:denial_design/kit_l10n_locales.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('kit_l10n_test failed: $message');
}

void main() {
  final tables = <String, Map<String, String>>{
    'ja': kitL10nJa,
    'ko': kitL10nKo,
    'de': kitL10nDe,
    'fr': kitL10nFr,
    'es': kitL10nEs,
  };
  const coreKeys = <String>[
    'Desktop Settings',
    'Control Centre',
    'Notification Centre',
    'Do Not Disturb',
    'Night Light',
    'Volume',
    'Brightness',
    'Calendar',
    'Weather',
    'Language',
  ];
  for (final entry in tables.entries) {
    _expect(
      entry.value.length >= 65,
      'Expected >= 65 translations in ${entry.key}, got ${entry.value.length}',
    );
    for (final k in coreKeys) {
      final v = entry.value[k];
      _expect(
        v != null && v.trim().isNotEmpty,
        'Missing core key "$k" in locale ${entry.key}',
      );
    }
  }
  stdout.writeln('kit_l10n_test passed');
}
