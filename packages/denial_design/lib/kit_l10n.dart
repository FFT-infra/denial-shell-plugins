import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/widgets.dart';

import 'kit_l10n_locales.dart';
import 'kit_store.dart';

export 'kit_l10n_locales.dart' show normalizeKitLocaleCode;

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

/// Persisted, live-rebuilding locale override notifier (`''` = follow system
/// locale, or an ISO-639-1 language code such as `'en'` / `'zh'`).
///
/// Assigning [value] normalizes the code, persists it to [kitStore], forwards
/// the change to the host compositor sync hook when registered, and schedules a
/// full shell widget-tree rebuild so every surface, popover, and settings page
/// switches language immediately without requiring a restart.
class KitLocaleOverrideNotifier extends ValueNotifier<String> {
  KitLocaleOverrideNotifier._()
    : super(
        normalizeKitLocaleCode(KitStore.textOf(kitStore.read(), 'localeOverride')),
      );

  void Function(String code)? _hostSync;
  bool _rebuildQueued = false;

  /// Registers (or clears) the callback that mirrors user locale overrides into
  /// Denial's native `ShellLocalePreference` (`shellSettingsProvider`).
  void registerHostSync(void Function(String code)? sync) {
    _hostSync = sync;
  }

  @override
  set value(String next) {
    final clean = normalizeKitLocaleCode(next);
    if (clean == super.value) return;
    super.value = clean;
    kitStore.put('localeOverride', clean.isEmpty ? null : clean);
    _hostSync?.call(clean);
    _scheduleRebuildEverything();
  }

  /// Applies a locale change originating from Denial's native Settings without
  /// echoing back to [_hostSync].
  void syncFromHost(String code) {
    final clean = normalizeKitLocaleCode(code);
    if (clean == super.value) return;
    super.value = clean;
    kitStore.put('localeOverride', clean.isEmpty ? null : clean);
    _scheduleRebuildEverything();
  }

  void _scheduleRebuildEverything() {
    try {
      final binding = WidgetsBinding.instance;
      if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
        if (_rebuildQueued) return;
        _rebuildQueued = true;
        binding.addPostFrameCallback((_) {
          _rebuildQueued = false;
          _markAllElementsNeedsBuild();
        });
      } else {
        _markAllElementsNeedsBuild();
      }
    } catch (_) {
      // Pure-Dart / unbound test environments have no WidgetsBinding yet.
    }
  }

  static void _markAllElementsNeedsBuild() {
    void visit(Element element) {
      element.markNeedsBuild();
      element.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
  }
}

/// Optional user locale override (`''` = follow system locale, or an ISO-639-1
/// language code such as `'en'`, `'zh'`, `'ja'`, `'ko'`, `'de'`, `'fr'`, `'es'`).
final KitLocaleOverrideNotifier kitLocaleOverride =
    KitLocaleOverrideNotifier._();

/// Updates, persists, and broadcasts [kitLocaleOverride].
void setKitLocaleOverride(String code) {
  kitLocaleOverride.value = code;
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
  final code = normalizeKitLocaleCode(langCode);
  final resolved = code == 'en' || code.isEmpty
      ? text
      : (_extraTables[code]?[text] ?? _builtinTables[code]?[text] ?? text);
  return arg == null ? resolved : resolved.replaceFirst('{}', arg);
}

String _platformLanguageCode() {
  try {
    final code = WidgetsBinding.instance.platformDispatcher.locale.languageCode
        .toLowerCase();
    if (code.isNotEmpty) return code;
  } catch (_) {
    // Fallback when no WidgetsBinding is initialized.
  }
  return 'en';
}

/// Active shell UI language code respecting [kitLocaleOverride] before the
/// ambient Flutter [Localizations] locale.
///
/// Always registers a dependency on [Localizations] so ambient Denial locale
/// changes trigger rebuilds cleanly even while transitioning out of an override.
String kitLanguageCode(BuildContext context) {
  final ambient = Localizations.maybeLocaleOf(context);
  final override = normalizeKitLocaleCode(kitLocaleOverride.value);
  if (override.isNotEmpty) return override;
  final code = ambient?.languageCode.toLowerCase();
  if (code != null && code.isNotEmpty) return code;
  return _platformLanguageCode();
}

/// Active shell UI language code for non-widget contexts (e.g. action handlers)
/// without a [BuildContext].
String kitEffectiveLanguageCode() {
  final override = normalizeKitLocaleCode(kitLocaleOverride.value);
  if (override.isNotEmpty) return override;
  return _platformLanguageCode();
}

/// Whether the active locale is Chinese (for widget trees with [BuildContext]).
bool kitIsChinese(BuildContext context) => kitLanguageCode(context) == 'zh';

/// Whether the active locale is Chinese (for non-widget action/service code).
bool kitIsChineseNoContext() => kitEffectiveLanguageCode() == 'zh';

/// Shared multi-language lookup for shell-wide concepts (looks, palettes,
/// settings chrome, and canonical terms) across `en`, `zh`, `ja`, `ko`, `de`,
/// `fr`, `es`, plus plugin-registered locale tables.
String kitTr(BuildContext context, String text, [String? arg]) =>
    kitLookupTranslation(kitLanguageCode(context), text, arg);
