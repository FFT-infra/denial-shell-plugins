import 'dart:convert';

import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_options.dart';
import 'package:denial_module_engine/shell_preset.dart';

void _expect(bool ok, String what) {
  if (!ok) throw StateError('FAILED: $what');
}

void main() {
  // 1. windowsShellManifest ships with authentic settingsBlueprint
  final winBp = windowsShellManifest.settingsBlueprint;
  _expect(winBp != null && !winBp.isEmpty, 'windowsShellManifest has settingsBlueprint');
  _expect(
    winBp!.overrideFor('shell.bar')?.zhTitle == '任务栏与桌面',
    'Windows adapts shell.bar to 任务栏与桌面',
  );
  _expect(
    !winBp.isTabVisible('shell.bar', 'island', showAllUnderlying: false),
    'Windows hides Dynamic Island tab by default',
  );
  _expect(
    winBp.overrideFor('shell.dock')?.zhTitle == '任务栏与开始菜单',
    'Windows adapts shell.dock to 任务栏与开始菜单',
  );
  _expect(
    !winBp.isSectionVisible(
      'shell.dock',
      'waveMagnification',
      showAllUnderlying: false,
    ),
    'Windows folds waveMagnification by default',
  );
  _expect(
    winBp.isTabVisible('shell.bar', 'island', showAllUnderlying: true) &&
        winBp.isSectionVisible(
          'shell.dock',
          'waveMagnification',
          showAllUnderlying: true,
        ),
    'showAllUnderlying reveals Windows hidden tabs & sections',
  );

  // 2. ShellManifest + ShellManifestGuard round-trip preserves settingsBlueprint
  final guardRes = ShellManifestGuard.parseJsonString(
    windowsShellManifest.toJsonString(),
    resolveFallback: (_) => null,
  );
  _expect(
    !guardRes.usedFallback &&
        guardRes.manifest?.settingsBlueprint?.overrideFor('shell.bar')?.zhTitle ==
            '任务栏与桌面',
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
      'shell.bar': <String, Object?>{
        'title': 'Ribbon',
        'zhTitle': '功能栏',
        'hiddenTabs': <String>['island'],
      },
    },
    'customPages': <Object?>[
      for (var i = 0; i < 10; i++)
        <String, Object?>{'id': 'p_$i', 'title': 'Page $i'},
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
        parsedBp.overrideFor('shell.bar')?.zhTitle == '功能栏' &&
        parsedBp.customPages.length == 8,
    'script settings.defineLayout blueprint preserved and bounded to 8 customPages',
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
    decodedFile.preset.settingsBlueprint?.overrideFor('shell.bar')?.zhTitle ==
        '任务栏与桌面',
    'ShellPresetFile preserves settingsBlueprint on disk/clipboard round-trip',
  );

  // 5. Merge manifest + user preset blueprint cleanly
  final merged = resolveEffectiveSettingsBlueprint(
    manifest: windowsShellManifest,
    preset: userPreset.renamed(
      settingsBlueprint: const ShellSettingsBlueprint(
        hubOverrides: <String, ShellSettingsHubOverride>{
          'shell.bar': ShellSettingsHubOverride(zhTitle: '我的任务栏'),
        },
      ),
    ),
  );
  _expect(
    merged.overrideFor('shell.bar')?.zhTitle == '我的任务栏' &&
        !merged.isTabVisible('shell.bar', 'island') &&
        merged.overrideFor('shell.dock')?.zhTitle == '任务栏与开始菜单',
    'user preset settingsBlueprint overrides manifest title while keeping hiddenTabs & sibling overrides',
  );
  _expect(jsonDecode(jsonEncode(merged.toJson())) is Map, 'merged blueprint serializes');
}
