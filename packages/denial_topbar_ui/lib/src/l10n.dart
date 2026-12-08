import 'package:denial_design/kit_l10n.dart'
    show kitLanguageCode, kitLookupTranslation;
import 'package:flutter/widgets.dart';

import 'l10n/tables.dart';

extension BarL10n on BuildContext {
  /// The label for [en] in the shell's active language; `{}` takes [arg].
  String tr(String en, [Object? arg]) {
    final code = kitLanguageCode(this);
    final text = barLabels[code]?[en] ?? kitLookupTranslation(code, en);
    return arg == null ? text : text.replaceAll('{}', '$arg');
  }
}
