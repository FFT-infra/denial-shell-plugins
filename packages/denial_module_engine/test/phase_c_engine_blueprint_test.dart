import 'dart:convert';

import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/shell_preset.dart';

void _expect(bool ok, String what) {
  if (!ok) throw StateError('FAILED: $what');
}

void main() {
  // 1. Core macShellManifest ships with authentic settingsBlueprint.
  final macBp = macShellManifest.settingsBlueprint;
  _expect(macBp != null && !macBp.isEmpty, 'macShellManifest has settingsBlueprint');
  _expect(
    macBp!.overrideFor('bar')?.zhTitle == '菜单栏与灵动岛' &&
        macBp.overrideFor('dock')?.zhTitle == '程序坞',
    'mac blueprint preserves macOS bilingual naming',
  );

  // 2. Synthetic taskbar manifest blueprint behavior & ShellManifestGuard round-trip.
  final syntheticTaskbar = ShellManifest(
    id: 'taskbar_synth',
    look: 'windows',
    fallbackManifestId: 'mac',
    settingsBlueprint: kWindowsSettingsBlueprint,
  );
  final winBp = syntheticTaskbar.settingsBlueprint!;
  _expect(
    !winBp.isHubVisible('bar', showAllUnderlying: false) &&
        winBp.isHubVisible('bar', showAllUnderlying: true),
    'Taskbar blueprint hides redundant bar hub by default while keeping it revealable',
  );
  _expect(
    !winBp.isTabVisible('bar', 'island', showAllUnderlying: false),
    'Taskbar blueprint hides Dynamic Island tab by default',
  );
  _expect(
    winBp.overrideFor('dock')?.zhTitle == '任务栏与开始菜单',
    'Taskbar blueprint adapts dock to 任务栏与开始菜单',
  );
  _expect(
    !winBp.isSectionVisible(
      'dock',
      'waveMagnification',
      showAllUnderlying: false,
    ),
    'Taskbar blueprint folds waveMagnification by default',
  );
  _expect(
    winBp.isTabVisible('bar', 'island', showAllUnderlying: true) &&
        winBp.isSectionVisible(
          'dock',
          'waveMagnification',
          showAllUnderlying: true,
        ),
    'showAllUnderlying reveals Taskbar hidden tabs & sections',
  );

  final guardRes = ShellManifestGuard.parseJsonString(
    syntheticTaskbar.toJsonString(),
    resolveFallback: (_) => null,
  );
  _expect(
    !guardRes.usedFallback &&
        guardRes.manifest?.settingsBlueprint?.overrideFor('bar')?.zhTitle ==
            '顶部栏（已隐藏）' &&
        guardRes.manifest?.settingsBlueprint?.overrideFor('bar')?.hidden ==
            true,
    'ShellManifestGuard preserves settingsBlueprint on JSON round-trip',
  );

  // 3. sanitizeScriptSettingsBlueprint preserves & bounds customSections to 24.
  final diags = <String>[];
  final parsedBp = sanitizeScriptSettingsBlueprint(<String, Object?>{
    'hubOverrides': <String, Object?>{
      'bar': <String, Object?>{
        'title': 'Ribbon',
        'zhTitle': '功能栏',
        'hiddenTabs': <String>['island'],
      },
    },
    'customSections': <Object?>[
      for (var i = 0; i < 30; i++)
        <String, Object?>{'id': 's_$i', 'hubId': 'bar', 'title': 'Sec $i'},
    ],
  }, diags);
  _expect(
    parsedBp != null &&
        parsedBp.overrideFor('bar')?.zhTitle == '功能栏' &&
        parsedBp.customSections.length == 24 &&
        diags.isNotEmpty,
    'blueprint sanitizer bounds customSections to 24 entries',
  );

  // 4. ShellPreset + ShellPresetFile round-trip preserves user settingsBlueprint.
  final userPreset = ShellPreset.fromJson(<String, Object?>{
    'id': 'preset-custom-1',
    'label': '极简办公',
    'look': 'mac',
    'barMode': 'shown',
    'bar': ShellPreset.mac.bar,
    'dock': ShellPreset.mac.dock,
    'settingsBlueprint': kWindowsSettingsBlueprint.toJson(),
  });
  _expect(userPreset != null, 'user preset parses with settingsBlueprint');
  final encodedFile = ShellPresetFile(userPreset!).encode();
  final decodedFile = ShellPresetFile.decode(encodedFile);
  _expect(
    decodedFile.preset.settingsBlueprint?.overrideFor('bar')?.zhTitle ==
            '顶部栏（已隐藏）' &&
        decodedFile.preset.settingsBlueprint?.overrideFor('bar')?.hidden ==
            true,
    'ShellPresetFile preserves settingsBlueprint on disk/clipboard round-trip',
  );

  // 5. Merge manifest + user preset blueprint cleanly.
  final merged = resolveEffectiveSettingsBlueprint(
    manifest: syntheticTaskbar,
    preset: userPreset.renamed(
      settingsBlueprint: const ShellSettingsBlueprint(
        hubOverrides: <String, ShellSettingsHubOverride>{
          'bar': ShellSettingsHubOverride(zhTitle: '我的任务栏'),
        },
      ),
    ),
  );
  _expect(
    merged.overrideFor('bar')?.zhTitle == '我的任务栏' &&
        !merged.isTabVisible('bar', 'island') &&
        merged.overrideFor('dock')?.zhTitle == '任务栏与开始菜单',
    'user preset settingsBlueprint overrides manifest title while keeping hiddenTabs & sibling overrides',
  );
  _expect(jsonDecode(jsonEncode(merged.toJson())) is Map, 'merged blueprint serializes');
}
