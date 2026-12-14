/// Pure-Dart macOS input source badge & label formatters (no Flutter imports,
/// unit-testable directly with standalone `dart`).

/// Formats a macOS-style input source badge (`拼`, `ABC`, `中`, `あ`, `한`, or
/// uppercase layout code) from a `ShellDataBus` `keyboard` topic map.
String formatMacImeBadge(Map<String, Object?> data) {
  final imActive = data['imActive'] == true;
  final imName = (data['imName']?.toString() ?? '').trim();
  if (imActive) {
    final lower = imName.toLowerCase();
    if (lower.isEmpty ||
        lower.contains('pinyin') ||
        lower.contains('rime') ||
        lower.contains('shuangpin') ||
        lower.contains('wubi') ||
        lower.contains('sunpinyin') ||
        lower.contains('googlepinyin')) {
      return '拼';
    }
    if (lower.contains('zh') ||
        lower.contains('chinese') ||
        lower.contains('cangjie')) {
      return '中';
    }
    if (lower.contains('mozc') ||
        lower.contains('anthy') ||
        lower.contains('kkc') ||
        lower.contains('jp')) {
      return 'あ';
    }
    if (lower.contains('hangul') || lower.contains('kr')) {
      return '한';
    }
    return imName.length <= 3
        ? imName.toUpperCase()
        : imName.substring(0, 2).toUpperCase();
  }
  final layout = (data['layout']?.toString() ?? '').trim();
  final lowerLayout = layout.toLowerCase();
  if (lowerLayout.isEmpty ||
      lowerLayout == 'us' ||
      lowerLayout == 'en' ||
      lowerLayout.startsWith('us_') ||
      lowerLayout.startsWith('en_')) {
    return 'ABC';
  }
  final seg = layout.split(RegExp(r'[-_(: ]')).first.trim();
  if (seg.isEmpty) return 'ABC';
  return seg.length <= 3 ? seg.toUpperCase() : seg.substring(0, 2).toUpperCase();
}

/// Formats a friendly input source label for the centered macOS IME Switch HUD.
String formatMacImeLabel(Map<String, Object?> data, {required bool zh}) {
  final imActive = data['imActive'] == true;
  final imName = (data['imName']?.toString() ?? '').trim();
  if (imActive) {
    final lower = imName.toLowerCase();
    if (lower.contains('pinyin') || lower.contains('shuangpin')) {
      return zh ? '简体拼音' : 'Pinyin';
    }
    if (lower.contains('rime')) return zh ? '中州韵 (Rime)' : 'Rime';
    if (lower.contains('wubi')) return zh ? '五笔输入法' : 'Wubi';
    if (lower.contains('mozc') || lower.contains('anthy')) {
      return zh ? '日语输入法' : 'Japanese';
    }
    if (lower.contains('hangul')) return zh ? '韩语输入法' : 'Korean';
    if (imName.isNotEmpty) return imName;
    return zh ? '中文输入法' : 'Input Method';
  }
  final layoutLabel = (data['layoutLabel']?.toString() ?? '').trim();
  final layout = (data['layout']?.toString() ?? '').trim().toLowerCase();
  if (layout.isEmpty || layout == 'us' || layout == 'en') {
    return zh ? 'ABC 英文' : 'ABC';
  }
  if (layoutLabel.isNotEmpty) return layoutLabel;
  return formatMacImeBadge(data);
}
