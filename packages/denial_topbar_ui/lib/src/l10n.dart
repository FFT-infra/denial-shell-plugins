import 'package:denial_design/kit_l10n.dart'
    show kitLanguageCode, kitLookupTranslation;
import 'package:denial_flutter_sdk/localization.dart'
    show
        AppLocalizations,
        DenialLocalizationsBuildContext,
        lookupAppLocalizations;
import 'package:flutter/widgets.dart';

import 'l10n/tables.dart';

/// Resolves Denial's [AppLocalizations] respecting `kitLocaleOverride` so
/// localized weekdays/months stay aligned with the active shell UI language.
AppLocalizations kitAppL10n(BuildContext context) {
  final code = kitLanguageCode(context);
  final ambient =
      Localizations.maybeLocaleOf(context)?.languageCode.toLowerCase();
  if (code == ambient) return context.l10n;
  if (code == 'zh') return lookupAppLocalizations(const Locale('zh'));
  if (code == 'en') return lookupAppLocalizations(const Locale('en'));
  return context.l10n;
}

extension BarL10n on BuildContext {
  /// The label for [en] in the shell's active language; `{}` takes [arg].
  String tr(String en, [Object? arg]) {
    final code = kitLanguageCode(this);
    final text = barLabels[code]?[en] ?? kitLookupTranslation(code, en);
    return arg == null ? text : text.replaceAll('{}', '$arg');
  }

  /// Denial [AppLocalizations] aligned with the shell's active language.
  AppLocalizations get kitL10n => kitAppL10n(this);
}
