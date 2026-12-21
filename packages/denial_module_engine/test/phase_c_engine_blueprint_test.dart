import 'dart:convert';

import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_options.dart';
import 'package:denial_module_engine/shell_preset.dart';

void _expect(bool ok, String what) {
  if (!ok) throw StateError('FAILED: $what');
}

void main() {
  // 1. taskbarShellManifest ships with authentic settingsBlueprint
  final winBp = taskbarShellManifest.settingsBlueprint;
  _expect(winBp != null && !winBp.isEmpty, 'taskbarShellManifest has settingsBlueprint');
  _expect(
    !winBp!.isHubVisible('bar', showAllUnderlying: false) &&
        winBp.isHubVisible('bar', showAllUnderlying: true),
    'Taskbar hides redundant bar hub by default while keeping it searchable/revealable',
  );
  _expect(
    !winBp.isTabVisible('bar', 'island', showAllUnderlying: false),
    'Taskbar hides Dynamic Island tab by default',
  );
  _expect(
    winBp.overrideFor('dock')?.zhTitle == '任务栏与开始菜单',
    'Taskbar adapts dock to 任务栏与开始菜单',
  );
  _expect(
    !winBp.isSectionVisible(
      'dock',
      'waveMagnification',
      showAllUnderlying: false,
    ),
    'Taskbar folds waveMagnification by default',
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

  // 2. ShellManifest + ShellManifestGuard round-trip preserves settingsBlueprint
  final guardRes = ShellManifestGuard.parseJsonString(
    taskbarShellManifest.toJsonString(),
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

  // 3. QuickJS-ng validateScriptShellManifest preserves & bounds settings.defineLayout
  const pack = ScriptPackMeta(
    id: 'my_custom_shell',
    name: 'My Custom Shell',
    zhName: '我的定制风格',
    mode: ScriptPackMode.shell,
    directoryPath: '/tmp/my_custom_shell',
    entryFilePath: '/tmp/my_custom_shell/index.js',
  );
  final scriptOut = <String, Object?>{
    'id': 'my_custom_shell',
    'surfaces': <Object?>[
      <String, Object?>{
        'id': 'bar.main',
        'role': 'bar',
        'root': <String, Object?>{'id': 'root', 'kind': 'row'},
      },
    ],
  };
  final scriptBp = <String, Object?>{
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
  };
  final validated = validateScriptShellManifest(
    rawOutput: scriptOut,
    pack: pack,
    settingsSchema: const <KitPartOption>[],
    settingsBlueprint: scriptBp,
    resolveFallback: (_) => null,
  );
  _expect(validated.error == null && validated.manifest != null, 'script manifest validates');
  final parsedBp = validated.manifest!.settingsBlueprint;
  _expect(
    parsedBp != null &&
        parsedBp.overrideFor('bar')?.zhTitle == '功能栏' &&
        parsedBp.customSections.length == 24,
    'script settings.defineLayout blueprint preserved and bounded to 24 customSections',
  );

  // 4. ShellPreset + ShellPresetFile round-trip preserves user settingsBlueprint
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

  // 5. Merge manifest + user preset blueprint cleanly
  final merged = resolveEffectiveSettingsBlueprint(
    manifest: taskbarShellManifest,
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
