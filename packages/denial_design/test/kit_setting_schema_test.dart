import 'dart:convert';
import 'dart:io';

import 'package:denial_design/kit_setting_schema.dart';
import 'package:denial_design/kit_settings_order.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('kit_setting_schema_test failed: $message');
  }
}

void main() {
  // 1. Canonical flat 9-section IA & empty legacy aliases.
  _expect(
    kitCanonicalSettingsHubIds.length == 9 &&
        kitCanonicalSettingsHubIds.first == 'appearance' &&
        kitCanonicalSettingsHubIds.last == 'advanced',
    'canonical flat 9-section settings list starts with appearance and ends with advanced',
  );
  _expect(
    kitSettingsPageAliases.isEmpty && kitSettingsPageTabAliases.isEmpty,
    'legacy settings page alias debt removed',
  );

  // 2. Single-schema registry: visibility, modified tracking, reset, and search.
  var blurStrength = 1.0;
  var batterySaver = false;
  var surfaceMode = 'auto';
  var customLabel = 'hello';
  var showAdvancedSlider = true;

  final reg = KitSettingSchemaRegistry();
  reg.register(<KitSettingEntry>[
    KitSettingEntry(
      id: 'appearance.blur',
      sectionId: 'appearance',
      group: 'Glass',
      zhGroup: '玻璃材质',
      title: 'Backdrop Blur',
      zhTitle: '背景模糊',
      subtitle: 'Adjust blur strength',
      zhSubtitle: '调节模糊强度',
      keywords: const <String>['gaussian', 'sigma', '高斯'],
      kind: KitSettingKind.slider,
      defaultValue: 1.0,
      min: 0.3,
      max: 1.6,
      getValue: () => blurStrength,
      setValue: (v) => blurStrength = (v as num).toDouble(),
      visibleWhen: () => showAdvancedSlider,
      order: 10,
    ),
    KitSettingEntry(
      id: 'appearance.battery_saver',
      sectionId: 'appearance',
      group: 'Power',
      zhGroup: '性能与省电',
      title: 'Battery Saver',
      zhTitle: '低电量省电',
      kind: KitSettingKind.toggle,
      defaultValue: false,
      getValue: () => batterySaver,
      setValue: (v) => batterySaver = v == true,
      order: 20,
    ),
    KitSettingEntry(
      id: 'appearance.surface_mode',
      sectionId: 'appearance',
      group: 'Glass',
      zhGroup: '玻璃材质',
      title: 'Surface Mode',
      zhTitle: '表面模式',
      kind: KitSettingKind.choice,
      defaultValue: 'auto',
      choices: const <KitSettingChoice>[
        KitSettingChoice(value: 'auto', label: 'Auto', zhLabel: '自动'),
        KitSettingChoice(value: 'solid', label: 'Solid', zhLabel: '实色'),
      ],
      getValue: () => surfaceMode,
      setValue: (v) => surfaceMode = v as String,
      order: 30,
    ),
    KitSettingEntry(
      id: 'bar.custom_label',
      sectionId: 'bar',
      group: 'Clock',
      zhGroup: '时钟',
      title: 'Custom Label',
      zhTitle: '自定义文字',
      kind: KitSettingKind.text,
      defaultValue: 'hello',
      getValue: () => customLabel,
      setValue: (v) => customLabel = v as String,
      order: 40,
    ),
  ]);

  _expect(reg.totalModifiedCount == 0, 'starts unmodified');
  _expect(reg.forSection('appearance').length == 3, '3 visible appearance entries');

  // Conditional visibleWhen hides slider from section & search.
  showAdvancedSlider = false;
  _expect(reg.forSection('appearance').length == 2, 'visibleWhen filters hidden entry');
  _expect(
    reg.search('gaussian', chinese: false).isEmpty,
    'hidden entry omitted from full-text search',
  );
  showAdvancedSlider = true;

  // Full-text search hits both English and Chinese keywords/titles.
  final zhHits = reg.search('高斯', chinese: true);
  _expect(
    zhHits.length == 1 &&
        zhHits.first.pageId == 'appearance' &&
        zhHits.first.item.focusId == 'appearance.blur',
    'Chinese keyword search jumps directly to appearance.blur',
  );
  final enHits = reg.search('battery', chinese: false);
  _expect(
    enHits.length == 1 && enHits.first.item.focusId == 'appearance.battery_saver',
    'English title search hits appearance.battery_saver',
  );

  // Modified tracking & single-item / section reset.
  blurStrength = 1.4;
  batterySaver = true;
  customLabel = 'world';
  _expect(reg.modifiedCountForSection('appearance') == 2, '2 modified in appearance');
  _expect(reg.modifiedCountForSection('bar') == 1, '1 modified in bar');
  _expect(reg.totalModifiedCount == 3, '3 total modified');

  _expect(reg.resetEntry('appearance.blur'), 'resetEntry returns true');
  _expect((blurStrength - 1.0).abs() < 1e-6, 'blur reset to default');
  _expect(reg.resetSection('appearance') == 1, 'resetSection resets remaining 1 item');
  _expect(!batterySaver && reg.modifiedCountForSection('appearance') == 0, 'appearance clean');

  // 3. Single-file JSON Profile export, diff preview, and validated import.
  surfaceMode = 'solid';
  blurStrength = 1.35;
  final exported = reg.exportProfileJson(
    activePresetId: 'capsule',
    name: 'Desk Minimal',
    extras: const <String, Object?>{'bar': <String, Object?>{'shape': 'floating'}},
  );
  final decoded = jsonDecode(exported) as Map<String, Object?>;
  _expect(
    decoded['format'] == 'denial-shell-profile' &&
        decoded['schemaVersion'] == kKitShellProfileSchemaVersion &&
        decoded['preset'] == 'capsule',
    'exported profile JSON contains expected envelope',
  );

  // Reset everything, then verify diff + import restores state cleanly.
  reg.resetAll();
  _expect(reg.totalModifiedCount == 0, 'resetAll cleared all customizations');

  final diff = reg.diffProfileJson(exported);
  _expect(
    diff.error == null && diff.presetId == 'capsule' && diff.changes.length == 3,
    'diffProfileJson previews exact 3 setting changes: ${diff.changes.length}',
  );

  String? appliedPreset;
  final imported = reg.importProfileJson(
    exported,
    onPreset: (p) => appliedPreset = p,
  );
  _expect(
    imported.ok &&
        appliedPreset == 'capsule' &&
        imported.appliedCount == 4 &&
        surfaceMode == 'solid' &&
        (blurStrength - 1.35).abs() < 1e-6 &&
        customLabel == 'world',
    'importProfileJson restores preset and all 4 settings',
  );

  // Rejects bad JSON, newer schemaVersion, invalid choices, and clamps slider bounds.
  _expect(!reg.importProfileJson('{not-json').ok, 'invalid JSON rejected');
  _expect(
    !reg.importProfileJson('{"schemaVersion": 999, "settings": {}}').ok,
    'future schemaVersion rejected',
  );
  final clamped = reg.importProfileJson(
    jsonEncode(<String, Object?>{
      'schemaVersion': 1,
      'settings': <String, Object?>{
        'appearance.blur': 99.0,
        'appearance.surface_mode': 'not_a_real_choice',
        'unknown.key': true,
      },
    }),
  );
  _expect(
    clamped.ok &&
        (blurStrength - 1.6).abs() < 1e-6 &&
        surfaceMode == 'solid' &&
        clamped.skippedKeys.length == 2,
    'slider clamped to max and invalid choice / unknown key skipped safely',
  );

  final bilingualSlider = KitSettingEntry(
    id: 'test.bilingual_slider',
    sectionId: 'appearance',
    group: 'Test',
    zhGroup: '测试',
    title: 'Speed',
    zhTitle: '速度',
    kind: KitSettingKind.slider,
    defaultValue: 1.0,
    min: 0.5,
    max: 2.0,
    valueFormatter: (v) => '${v.toStringAsFixed(1)}x Default',
    zhValueFormatter: (v) => '${v.toStringAsFixed(1)}x 标准',
    getValue: () => 1.0,
    setValue: (_) {},
  );
  _expect(
    bilingualSlider.formatSliderValue(1.0, chinese: false) == '1.0x Default' &&
        bilingualSlider.formatSliderValue(1.0, chinese: true) == '1.0x 标准',
    'bilingual slider formatter selects EN/ZH cleanly',
  );

  stdout.writeln('kit_setting_schema_test passed');
}
