/// Pure-Dart macOS input source badge, glyph, style & source-list formatters
/// (no Flutter imports, unit-testable directly with standalone `dart`).

/// Selectable visual styles for the macOS-inspired IME switch HUD.
enum ImeSwitchHudStyle {
  /// Compact floating liquid-glass stadium pill modeled on macOS Sonoma /
  /// Sequoia / Tahoe (`24 pt` rounded square glyph badge + `13.5 pt` label).
  capsule('capsule'),

  /// Classic macOS `Control+Space` centered input-source switcher list card
  /// showing available sources with an animated active highlight pill.
  switcher('switcher'),

  /// Prominent centered frosted glass card (`64 pt` tall with title + caption).
  card('card'),

  /// Disables the IME switch HUD while leaving Caps/Num Lock LED OSD intact.
  off('off');

  const ImeSwitchHudStyle(this.id);

  final String id;

  static ImeSwitchHudStyle parse(Object? raw) {
    final s = raw?.toString().trim().toLowerCase() ?? '';
    return switch (s) {
      'switcher' || 'list' || 'panel' => ImeSwitchHudStyle.switcher,
      'card' || 'large' || 'center' => ImeSwitchHudStyle.card,
      'off' || 'none' || 'disabled' || 'false' => ImeSwitchHudStyle.off,
      _ => ImeSwitchHudStyle.capsule,
    };
  }

  String label({required bool zh}) => switch (this) {
    ImeSwitchHudStyle.capsule => zh ? '原生胶囊' : 'Capsule',
    ImeSwitchHudStyle.switcher => zh ? '列表切换' : 'Switcher',
    ImeSwitchHudStyle.card => zh ? '居中卡片' : 'Card',
    ImeSwitchHudStyle.off => zh ? '关闭' : 'Off',
  };
}

/// One entry shown inside the [ImeSwitchHudStyle.switcher] source list.
class ImeSwitchSourceOption {
  const ImeSwitchSourceOption({
    required this.id,
    required this.glyph,
    required this.label,
    required this.imActive,
    required this.selected,
  });

  final String id;
  final String glyph;
  final String label;
  final bool imActive;
  final bool selected;
}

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

/// Formats the compact single-character or 2-letter square glyph used inside
/// macOS Sonoma / Tahoe input-source pills (`A` for US/ABC, `拼`/`中`/`あ`/`한`
/// for CJK IMEs, or 2-letter uppercase layout code).
String formatMacImeGlyph(Map<String, Object?> data) {
  final badge = formatMacImeBadge(data);
  if (badge == 'ABC' || badge == 'US' || badge == 'EN') return 'A';
  if (badge.runes.length == 1) return badge;
  return badge.length <= 2 ? badge : badge.substring(0, 2);
}

/// Formats a friendly input source label for the macOS IME Switch HUD.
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

/// Builds an ordered, deduplicated list of input sources for the
/// [ImeSwitchHudStyle.switcher] panel so toggling between Latin keyboard
/// layouts and Fcitx5/IBus input methods renders a real macOS switcher list.
List<ImeSwitchSourceOption> buildMacImeSwitchSources({
  required String activeGlyph,
  required String activeLabel,
  required bool imActive,
  required bool zh,
  String? rememberedImName,
  List<({String layout, String label})> layouts =
      const <({String layout, String label})>[],
}) {
  final options = <ImeSwitchSourceOption>[];
  final seen = <String>{};

  void addOption(ImeSwitchSourceOption opt) {
    if (seen.add(opt.id)) options.add(opt);
  }

  if (layouts.isNotEmpty) {
    for (final l in layouts) {
      final m = <String, Object?>{
        'imActive': false,
        'layout': l.layout,
        'layoutLabel': l.label,
      };
      final lbl = formatMacImeLabel(m, zh: zh);
      final glyph = formatMacImeGlyph(m);
      final isSel = !imActive && (lbl == activeLabel || glyph == activeGlyph);
      addOption(
        ImeSwitchSourceOption(
          id: 'layout:${l.layout.toLowerCase()}',
          glyph: glyph,
          label: lbl,
          imActive: false,
          selected: isSel,
        ),
      );
    }
  } else {
    addOption(
      ImeSwitchSourceOption(
        id: 'layout:us',
        glyph: imActive ? 'A' : activeGlyph,
        label: imActive ? 'ABC' : activeLabel,
        imActive: false,
        selected: !imActive,
      ),
    );
  }

  bool isRealImName(String? raw) {
    final s = (raw ?? '').trim().toLowerCase();
    return s.isNotEmpty && s != 'keyboard' && !s.startsWith('keyboard-');
  }

  final imMap = <String, Object?>{
    'imActive': true,
    'imName': isRealImName(rememberedImName)
        ? rememberedImName!.trim()
        : 'pinyin',
  };
  final imLabel = imActive ? activeLabel : formatMacImeLabel(imMap, zh: zh);
  final imGlyph = imActive ? activeGlyph : formatMacImeGlyph(imMap);
  addOption(
    ImeSwitchSourceOption(
      id: 'ime:${imLabel.toLowerCase()}',
      glyph: imGlyph,
      label: imLabel,
      imActive: true,
      selected: imActive,
    ),
  );

  // Guarantee exactly one selected entry.
  if (!options.any((o) => o.selected) && options.isNotEmpty) {
    final first = options.first;
    options[0] = ImeSwitchSourceOption(
      id: first.id,
      glyph: first.glyph,
      label: first.label,
      imActive: first.imActive,
      selected: true,
    );
  }
  return options;
}
