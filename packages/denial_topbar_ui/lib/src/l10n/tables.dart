import 'zh.dart';

/// Full-parity bar translation tables by language code. English is the source
/// text; partial/core multi-language locales (`ja`, `ko`, `de`, `fr`, `es`)
/// and plugin-registered tables resolve via `kitLookupTranslation` in `l10n.dart`.
const Map<String, Map<String, String>> barLabels =
    <String, Map<String, String>>{'zh': zh};
