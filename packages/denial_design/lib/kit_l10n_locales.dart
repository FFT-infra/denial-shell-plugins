/// Multi-language translation tables (`zh`, `ja`, `ko`, `de`, `fr`, `es`)
/// shared across Denial Shell chrome, Settings hubs, Live Desktop Studio,
/// Control Center, Notification Center, Top Bar, Dock, and OSD surfaces.
library;

export 'l10n/de.dart';
export 'l10n/es.dart';
export 'l10n/fr.dart';
export 'l10n/ja.dart';
export 'l10n/ko.dart';
export 'l10n/zh.dart';

/// Normalizes a raw locale preference (`''`, `'system'`, `'zh_CN'`, `'en-US'`,
/// etc.) to either `''` (follow system locale) or a lowercase ISO-639-1 primary
/// language code such as `'zh'` or `'en'`.
String normalizeKitLocaleCode(String? raw) {
  if (raw == null) return '';
  final clean = raw.trim().toLowerCase();
  if (clean.isEmpty ||
      clean == 'system' ||
      clean == 'auto' ||
      clean == 'default') {
    return '';
  }
  final sep = clean.indexOf(RegExp(r'[-_]'));
  return sep == -1 ? clean : clean.substring(0, sep);
}
