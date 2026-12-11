/// Pure-Dart Mandarin pinyin reading and acronym helpers for Omni Launcher
/// search matching.
///
/// Kept free of Flutter imports so unit tests execute directly under `dart`.
library;

import 'omni_pinyin_table.dart';

final RegExp _kNotWord = RegExp(r'[^a-z0-9]+');

/// Whether [text] holds at least one Chinese character covered by the Unihan
/// reading table (`U+4E00..U+9FFF`).
bool omniHasChinese(String text) =>
    text.runes.any((rune) => omniPinyinReadingFor(rune) != null);

/// What [text]'s Chinese runs are typed as on a pinyin keyboard: each run gives
/// its full spelling followed by its initials, so "中文输入" yields
/// `"zhongwenshuru zwsr"`.
///
/// Latin letters and punctuation end a run and contribute nothing so plain
/// Latin names stay untouched.
String omniPinyinOf(String text) {
  final parts = <String>[];
  var full = StringBuffer();
  var initials = StringBuffer();
  void flush() {
    if (full.isNotEmpty) parts.add(full.toString());
    if (initials.isNotEmpty) parts.add(initials.toString());
    full = StringBuffer();
    initials = StringBuffer();
  }

  for (final rune in text.runes) {
    final reading = omniPinyinReadingFor(rune);
    if (reading == null) {
      flush();
      continue;
    }
    full.write(reading);
    initials.write(reading[0]);
  }
  flush();
  return parts.join(' ');
}

/// Returns [text] followed by its pinyin readings when it contains Chinese,
/// otherwise returns [text] unchanged.
String omniSearchablePinyinText(String text) {
  if (text.isEmpty) return text;
  final pinyin = omniPinyinOf(text);
  return pinyin.isEmpty ? text : '$text $pinyin';
}

/// First letters of each alphanumeric word in [title]:
/// `"Visual Studio Code"` yields `"vsc"`.
String omniAcronymOf(String title) {
  final out = StringBuffer();
  for (final part in title.toLowerCase().trim().split(_kNotWord)) {
    if (part.isNotEmpty) out.write(part[0]);
  }
  return out.toString();
}
