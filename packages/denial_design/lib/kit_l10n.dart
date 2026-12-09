import 'package:flutter/widgets.dart';

import 'kit_l10n_locales.dart';
import 'kit_store.dart';

/// Supported built-in shell UI language codes (`en` is the source fallback).
const List<String> kitSupportedLocaleCodes = <String>[
  'en',
  'zh',
  'ja',
  'ko',
  'de',
  'fr',
  'es',
];

/// Optional user locale override (`''` = follow system locale, or an ISO-639-1
/// language code such as `'en'`, `'zh'`, `'ja'`, `'ko'`, `'de'`, `'fr'`, `'es'`).
final ValueNotifier<String> kitLocaleOverride = ValueNotifier<String>(
  KitStore.textOf(kitStore.read(), 'localeOverride')?.trim().toLowerCase() ??
      '',
);

/// Updates and persists [kitLocaleOverride].
void setKitLocaleOverride(String code) {
  final clean = code.trim().toLowerCase();
  kitLocaleOverride.value = clean;
  kitStore.put('localeOverride', clean.isEmpty ? null : clean);
}

final Map<String, Map<String, String>> _extraTables =
    <String, Map<String, String>>{};

/// Registers or merges custom translation entries for [langCode] at runtime
/// (used by compiled native extensions or community locale packs).
void registerKitL10nTable(String langCode, Map<String, String> entries) {
  final code = langCode.trim().toLowerCase();
  if (code.isEmpty || entries.isEmpty) return;
  final bucket = _extraTables.putIfAbsent(code, () => <String, String>{});
  bucket.addAll(entries);
}

const Map<String, Map<String, String>> _builtinTables =
    <String, Map<String, String>>{
      'zh': kitL10nZh,
      'ja': kitL10nJa,
      'ko': kitL10nKo,
      'de': kitL10nDe,
      'fr': kitL10nFr,
      'es': kitL10nEs,
    };

/// Pure-Dart translation lookup for [langCode] and English source [text].
String kitLookupTranslation(String langCode, String text, [String? arg]) {
  final code = langCode.trim().toLowerCase();
  final resolved = code == 'en' || code.isEmpty
      ? text
      : (_extraTables[code]?[text] ?? _builtinTables[code]?[text] ?? text);
  return arg == null ? resolved : resolved.replaceFirst('{}', arg);
}

/// Active shell UI language code respecting [kitLocaleOverride] before the
/// ambient Flutter [Localizations] locale.
String kitLanguageCode(BuildContext context) {
  final override = kitLocaleOverride.value.trim().toLowerCase();
  if (override.isNotEmpty) return override;
  return Localizations.maybeLocaleOf(context)?.languageCode.toLowerCase() ??
      'en';
}

/// Whether the active locale is Chinese.
bool kitIsChinese(BuildContext context) => kitLanguageCode(context) == 'zh';

/// Shared multi-language lookup for shell-wide concepts (looks, palettes,
/// settings chrome, and canonical terms) across `en`, `zh`, `ja`, `ko`, `de`,
/// `fr`, `es`, plus plugin-registered locale tables.
String kitTr(BuildContext context, String text, [String? arg]) =>
    kitLookupTranslation(kitLanguageCode(context), text, arg);
