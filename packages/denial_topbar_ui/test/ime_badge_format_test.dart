import '../lib/src/surface/ime_badge_format.dart';

void _expect(bool ok, String msg) {
  if (!ok) throw StateError('FAIL: $msg');
}

void main() {
  // Style parsing defaults cleanly to capsule and accepts all aliases.
  _expect(
    ImeSwitchHudStyle.parse(null) == ImeSwitchHudStyle.capsule &&
        ImeSwitchHudStyle.parse('capsule') == ImeSwitchHudStyle.capsule &&
        ImeSwitchHudStyle.parse('switcher') == ImeSwitchHudStyle.switcher &&
        ImeSwitchHudStyle.parse('list') == ImeSwitchHudStyle.switcher &&
        ImeSwitchHudStyle.parse('card') == ImeSwitchHudStyle.card &&
        ImeSwitchHudStyle.parse('off') == ImeSwitchHudStyle.off,
    'ImeSwitchHudStyle.parse handles all variants and defaults to capsule',
  );

  // Compact square glyph matches macOS Sonoma/Tahoe (`A` for ABC/US, `拼` for Pinyin).
  _expect(
    formatMacImeGlyph(<String, Object?>{'imActive': false, 'layout': 'us'}) ==
            'A' &&
        formatMacImeGlyph(<String, Object?>{
              'imActive': true,
              'imName': 'pinyin',
            }) ==
            '拼' &&
        formatMacImeGlyph(<String, Object?>{
              'imActive': true,
              'imName': 'mozc',
            }) ==
            'あ' &&
        formatMacImeGlyph(<String, Object?>{
              'imActive': false,
              'layout': 'de',
            }) ==
            'DE',
    'formatMacImeGlyph formats A / CJK / 2-letter layout codes',
  );

  // Clean concise label for ABC and Chinese Pinyin.
  _expect(
    formatMacImeLabel(
              <String, Object?>{'imActive': false, 'layout': 'us'},
              zh: true,
            ) ==
            'ABC 英文' &&
        formatMacImeLabel(
              <String, Object?>{'imActive': false, 'layout': 'us'},
              zh: false,
            ) ==
            'ABC' &&
        formatMacImeLabel(
              <String, Object?>{'imActive': true, 'imName': 'pinyin'},
              zh: true,
            ) ==
            '简体拼音',
    'formatMacImeLabel produces ABC and Pinyin labels',
  );

  // Switcher source list always contains ABC + IME with exactly one selected.
  final zhSources = buildMacImeSwitchSources(
    activeGlyph: '拼',
    activeLabel: '简体拼音',
    imActive: true,
    zh: true,
  );
  _expect(
    zhSources.length == 2 &&
        zhSources.where((s) => s.selected).length == 1 &&
        zhSources.first.glyph == 'A' &&
        !zhSources.first.selected &&
        zhSources.last.glyph == '拼' &&
        zhSources.last.selected,
    'buildMacImeSwitchSources highlights active IME in 2-source list',
  );

  final enSources = buildMacImeSwitchSources(
    activeGlyph: 'A',
    activeLabel: 'ABC',
    imActive: false,
    zh: true,
    rememberedImName: 'rime',
  );
  _expect(
    enSources.length == 2 &&
        enSources.first.selected &&
        enSources.first.label == 'ABC' &&
        !enSources.last.selected &&
        enSources.last.label == '中州韵 (Rime)',
    'buildMacImeSwitchSources preserves remembered IME when switched to ABC',
  );

  final filteredKeyboard = buildMacImeSwitchSources(
    activeGlyph: 'A',
    activeLabel: 'ABC',
    imActive: false,
    zh: true,
    rememberedImName: 'keyboard-us',
  );
  _expect(
    filteredKeyboard.length == 2 &&
        filteredKeyboard.last.glyph == '拼' &&
        filteredKeyboard.last.label == '简体拼音',
    'buildMacImeSwitchSources ignores fcitx keyboard-us layout as IME name',
  );

  print('ime_badge_format_test: ALL PASSED');
}
