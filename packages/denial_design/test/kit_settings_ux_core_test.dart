import 'dart:io';

import 'package:denial_design/kit_setting_schema.dart';
import 'package:denial_design/kit_settings_order.dart';
import 'package:denial_design/kit_settings_undo.dart';

void _expect(bool ok, String message) {
  if (!ok) throw StateError('kit_settings_ux_core_test failed: $message');
}

void main() {
  // 1. Undo/Redo stack: push, undo, redo, maxDepth, banner state, and schema integration.
  final undo = KitSettingsUndoStack(
    maxDepth: 3,
    bannerDuration: const Duration(seconds: 60),
  );
  var value = 10;
  var enabled = false;

  final schema = KitSettingSchemaRegistry();
  schema.register(<KitSettingEntry>[
    KitSettingEntry(
      id: 'demo.value',
      sectionId: 'appearance',
      group: 'Demo',
      zhGroup: '演示',
      title: 'Blur',
      zhTitle: '模糊',
      kind: KitSettingKind.slider,
      defaultValue: 10,
      min: 0,
      max: 100,
      getValue: () => value,
      setValue: (v) => value = (v as num).round(),
    ),
    KitSettingEntry(
      id: 'demo.enabled',
      sectionId: 'appearance',
      group: 'Demo',
      zhGroup: '演示',
      title: 'Battery Saver',
      zhTitle: '省电模式',
      kind: KitSettingKind.toggle,
      defaultValue: false,
      visibleWhen: () => kitSettingsContext.hasBattery,
      getValue: () => enabled,
      setValue: (v) => enabled = v == true,
    ),
  ]);

  _expect(
    schema.setValueWithUndo('demo.value', 42, undoStack: undo, showBanner: true),
    'setValueWithUndo returns true on change',
  );
  _expect(value == 42 && undo.canUndo && undo.bannerAction != null, 'value updated & undo recorded');
  _expect(undo.undo() && value == 10 && undo.canRedo && undo.bannerWasUndo, 'undo restores previous value');
  _expect(undo.redo() && value == 42 && !undo.bannerWasUndo, 'redo reapplies updated value');

  // Resetting section or all is instantly undoable without confirmation dialog.
  enabled = true;
  final resetCount = schema.resetSection('appearance', undoStack: undo);
  _expect(resetCount == 2 && value == 10 && !enabled, 'resetSection resets both modified entries');
  _expect(undo.undo() && value == 42 && enabled, 'Ctrl+Z after resetSection restores both values');

  // Bounded depth drops oldest entry cleanly.
  undo.clear();
  for (var i = 1; i <= 5; i++) {
    final prev = value;
    final next = i * 10;
    value = next;
    undo.push(
      KitSettingsUndoAction(
        label: 'step $i',
        zhLabel: '步骤 $i',
        undo: () => value = prev,
        redo: () => value = next,
      ),
    );
  }
  _expect(undo.undoDepth == 3, 'undo stack respects maxDepth=3');
  undo.clear();

  // 2. Context-aware filtering (`hasBattery`, `isMultiMonitor`, `isTaskbarMode`).
  kitSettingsContext.update(
    activePresetId: 'taskbar',
    monitorCount: 1,
    hasBattery: false,
    isDark: true,
  );
  _expect(
    !kitSettingsContext.hasBattery &&
        !kitSettingsContext.isMultiMonitor &&
        kitSettingsContext.isTaskbarMode,
    'context reflects desktop single-monitor taskbar mode',
  );
  _expect(
    schema.forSection('appearance').length == 1,
    'hasBattery=false hides battery-only setting automatically',
  );
  kitSettingsContext.update(
    activePresetId: 'mac',
    monitorCount: 2,
    hasBattery: true,
  );
  _expect(
    schema.forSection('appearance').length == 2 &&
        kitSettingsContext.isMultiMonitor,
    'hasBattery=true reveals battery setting and multi-monitor context',
  );

  // 3. Intent-Driven natural-language matching (Chinese & English).
  var executed = '';
  final intents = KitSettingsIntentRegistry();
  intents.register(<KitSettingsIntent>[
    KitSettingsIntent(
      id: 'eye_care',
      title: 'Warm Eye-Care Mode',
      zhTitle: '开启护眼暖光模式',
      subtitle: 'Enable Night Light',
      zhSubtitle: '立即开启护眼夜览',
      phrases: const <String>['太亮了', '刺眼', '护眼', 'too bright', 'eye strain'],
      featured: true,
      onExecute: () => executed = 'eye_care',
    ),
    KitSettingsIntent(
      id: 'battery',
      title: 'Battery Boost',
      zhTitle: '省电与流畅优化',
      subtitle: 'Reduce heavy blur',
      zhSubtitle: '降低玻璃开销',
      phrases: const <String>['省电', '卡顿', 'battery', 'lag'],
      onExecute: () => executed = 'battery',
    ),
  ]);

  final featured = intents.match('', chinese: true);
  _expect(
    featured.length == 1 && featured.first.intent.id == 'eye_care',
    'empty query surfaces featured intents',
  );
  final zhHit = intents.match('太亮了', chinese: true);
  _expect(
    zhHit.length == 1 && zhHit.first.intent.id == 'eye_care',
    'Chinese symptom phrase "太亮了" matches eye_care intent',
  );
  zhHit.first.intent.onExecute();
  _expect(executed == 'eye_care', 'intent executes cleanly');

  final enHit = intents.match('battery', chinese: false);
  _expect(
    enHit.length == 1 && enHit.first.intent.id == 'battery',
    'English goal phrase "battery" matches battery intent',
  );

  // Full Chinese natural-language sentences (no spaces) match via reverse
  // phrase containment and CJK bigram overlap.
  final zhSentenceHit = intents.match('屏幕太亮了想开护眼', chinese: true);
  _expect(
    zhSentenceHit.isNotEmpty && zhSentenceHit.first.intent.id == 'eye_care',
    'Chinese sentence without spaces matches eye_care via phrase containment',
  );
  final zhBigramHit = intents.match('暖光模式', chinese: true);
  _expect(
    zhBigramHit.isNotEmpty && zhBigramHit.first.intent.id == 'eye_care',
    'Chinese bigram query matches eye_care title cleanly',
  );

  // Toggle registry also matches Chinese sentences containing keywords.
  var toggleState = false;
  final toggles = KitSettingsToggleRegistry();
  toggles.register(
    KitSettingsToggleEntry(
      id: 'demo.trash',
      pageId: 'displays_windows',
      label: 'Show Desktop Trash',
      zhLabel: '显示桌面废纸篓',
      keywords: const <String>['trash', '废纸篓', '回收站'],
      read: () => toggleState,
      write: (v) => toggleState = v,
    ),
  );
  _expect(
    toggles.search('把废纸篓显示出来').length == 1,
    'toggle search matches Chinese sentence containing keyword',
  );

  stdout.writeln('kit_settings_ux_core_test passed');
}
