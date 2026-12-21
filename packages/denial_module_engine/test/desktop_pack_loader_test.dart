import 'dart:convert';
import 'dart:io';

import 'package:denial_design/kit_look.dart';
import 'package:denial_design/kit_window_frame_spec.dart';
import 'package:denial_module_engine/core_shell_manifests.dart';
import 'package:denial_module_engine/desktop_pack_loader.dart';
import 'package:denial_module_engine/mod_schema.dart';
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_module_engine/shell_settings_blueprint.dart';
import 'package:denial_module_engine/shell_surface_manifest.dart';
import 'package:denial_services/shell_ui_sounds.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('desktop_pack_loader_test: $message');
}

void main() {
  registerCoreShellManifests();
  final root = Directory.systemTemp.createTempSync('denial_desktop_pack_test_');
  try {
    // 1. Author a 100% pure-JSON Windows 7 Aero desktop pack (zero Dart, zero JS).
    final win7Dir = Directory('${root.path}/shells/win7-aero')
      ..createSync(recursive: true);
    Directory('${win7Dir.path}/sounds').createSync();
    Directory('${win7Dir.path}/app-themes').createSync();
    File('${win7Dir.path}/sounds/startup.wav').writeAsBytesSync(<int>[1, 2, 3]);
    File('${win7Dir.path}/app-themes/gtk4.css')
        .writeAsStringSync('window { border-radius: 8px; }\n');
    File('${win7Dir.path}/pack.json').writeAsStringSync(
      jsonEncode(<String, Object?>{
        'id': 'win7-aero',
        'name': 'Windows 7 Aero',
        'zhName': 'Windows 7 Aero 毛玻璃',
        'version': '1.0.0',
        'slots': <String>['windowFrame', 'primaryDock'],
      }),
    );
    File('${win7Dir.path}/window_frame.json').writeAsStringSync(
      jsonEncode(<String, Object?>{
        'id': 'win7_aero',
        'base': 'windows',
        'titleBarHeight': 32,
        'borders': <String, Object?>{'left': 6, 'top': 4, 'right': 6, 'bottom': 6},
        'material': 'aeroGlass',
        'aeroGlossOpacity': 0.32,
        'buttonStyle': 'aero',
        'closeButtonWidth': 48,
        'buttonTopAnchored': true,
      }),
    );
    File('${win7Dir.path}/look.json').writeAsStringSync(
      jsonEncode(<String, Object?>{
        'id': 'win7-aero',
        'label': 'Windows 7 Aero',
        'base': 'mac',
        'chrome': <String, Object?>{
          'settingsSkin': 'fluent',
          'dockTerminology': 'taskbar',
          'dockPreviewRadius': 8,
        },
      }),
    );
    File('${win7Dir.path}/manifest.json').writeAsStringSync(
      jsonEncode(<String, Object?>{
        'id': 'win7-aero',
        'schemaVersion': 1,
        'name': 'Windows 7 Aero',
        'surfaces': <Object?>[
          <String, Object?>{
            'id': 'win7.taskbar',
            'slot': 'primaryDock',
            'role': 'dock',
            'placement': <String, Object?>{
              'mode': 'edge',
              'edge': 'bottom',
              'thickness': 46,
              'reserveThickness': 40,
            },
            'lifecycle': <String, Object?>{'reserveWorkArea': true},
            'root': <String, Object?>{
              'id': 'tb_root',
              'kind': 'row',
              'children': <Object?>[
                <String, Object?>{
                  'id': 'start_orb',
                  'kind': 'button',
                  'text': 'Start',
                  'gradient': <String, Object?>{
                    'type': 'radial',
                    'colors': <String>['#FF7CE0FF', '#FF1D6FB8', '#FF0D3566'],
                  },
                },
                <String, Object?>{
                  'id': 'win_list',
                  'kind': 'list',
                  'direction': 'horizontal',
                  'seriesExpr': 'windows.items',
                  'itemTemplate': <String, Object?>{
                    'id': 'win_btn',
                    'kind': 'button',
                    'text': '{{item.title}}',
                  },
                },
              ],
            },
          },
        ],
      }),
    );

    // 2. Author a broken single-slot pack to verify fault isolation.
    final brokenDir = Directory('${root.path}/slots/broken-frame')
      ..createSync(recursive: true);
    File('${brokenDir.path}/pack.json')
        .writeAsStringSync('{"id": "broken-frame", "kind": "slot"}');
    File('${brokenDir.path}/window_frame.json').writeAsStringSync('{not valid json');

    final scan = discoverDesktopPacks(root);
    final win7 = scan.byId('win7-aero');
    _expect(win7 != null, 'discovers pure-JSON Windows 7 Aero pack');
    _expect(!win7!.hasErrors, 'valid Win7 Aero pack has 0 diagnostics');
    _expect(
      win7.windowFrame?.material == KitWindowFrameMaterial.aeroGlass &&
          win7.windowFrame?.closeButtonWidth == 48.0,
      'loads window_frame.json Aero glass spec',
    );
    _expect(
      win7.manifest?.surfaceBySlot('primaryDock')?.placement.reserveThickness ==
          40.0,
      'loads manifest.json protruding taskbar with 40px reserveThickness',
    );
    _expect(
      ShellUiSounds.resolveSoundFile(
            ShellSoundCue.startup,
            packDir: win7.soundsDirPath,
          )?.endsWith('startup.wav') ==
          true,
      'resolves pack-local startup.wav sound cue',
    );
    final autoBp = resolveEffectiveSettingsBlueprint(
      manifest: win7.manifest,
      look: win7.look,
    );
    _expect(
      autoBp.hubOverrides['bar']?.hidden == true &&
          autoBp.hubOverrides['dock']?.zhTitle == '任务栏',
      'resolveEffectiveSettingsBlueprint auto-hides disabled bar and adapts taskbar terminology',
    );

    final broken = scan.byId('broken-frame');
    _expect(
      broken != null && broken.hasErrors && broken.windowFrame == null,
      'malformed slot JSON records clear diagnostic without throwing',
    );

    // 3. Single-slot mix-and-match: macOS base + win7-aero windowFrame override.
    final slots = DesktopSlotOverrideRegistry()..registerPacks(scan.packs);
    slots.setSlotOverride('windowFrame', 'win7-aero', persist: false);
    final composed = slots.composeManifest(
      macShellManifest,
      baseLook: KitLook.mac,
    );
    _expect(
      composed.windowFrame?.id == 'win7_aero',
      'single-slot windowFrame override takes precedence over macOS base',
    );
    _expect(
      composed.surfaceBySlot('primaryPanel')?.id ==
          macShellManifest.surfaceBySlot('primaryPanel')?.id,
      'non-overridden macOS slots remain untouched',
    );

    // 4. Atomic app-themes backup and byte-for-byte restore.
    final fakeConfig = Directory('${root.path}/config')..createSync();
    final fakeBackup = Directory('${root.path}/backups');
    final origGtk4 = File('${fakeConfig.path}/gtk-4.0/gtk.css')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('/* user original gtk4 */\n');
    final linker = DesktopAppThemeLinker(
      configHome: fakeConfig,
      backupDir: fakeBackup,
    );
    _expect(
      linker.applyPackThemes(packId: 'win7-aero', themes: win7.appThemes),
      'applies pack gtk4.css with backup',
    );
    _expect(
      origGtk4.readAsStringSync().contains('border-radius: 8px'),
      'pack gtk4.css written to config target',
    );
    _expect(linker.restoreOriginalThemes(), 'restores original theme backup');
    _expect(
      origGtk4.readAsStringSync() == '/* user original gtk4 */\n',
      'original user gtk4.css restored byte-for-byte',
    );

    // 5. One-click clone of built-in macOS preset into pure-JSON pack directory.
    final cloned = clonePresetToDesktopPack(
      rootDirectory: root,
      manifest: macShellManifest,
      look: KitLook.mac,
    );
    _expect(
      cloned.id == 'custom_mac' &&
          !cloned.hasErrors &&
          cloned.look != null &&
          cloned.windowFrame != null &&
          cloned.manifest != null,
      'cloning built-in mac preset produces complete reloadable JSON pack',
    );

    // 6. DesktopPackRuntime activation + cold-start persistence + clean deactivate.
    final rt1 = DesktopPackRuntime();
    KitLook? appliedLook;
    KitWindowFrameSpec? appliedFrame;
    String? appliedSounds;
    String? appliedManifestId;
    rt1.onApplyLookOverride = (l) => appliedLook = l;
    rt1.onApplyWindowFrameOverride = (f) => appliedFrame = f;
    rt1.onApplySoundsDir = (s) => appliedSounds = s;
    rt1.onSetActiveManifest = (m, {required bool persist}) {
      appliedManifestId = m.id;
    };
    rt1.onClearActiveManifest = ({required bool persist}) {
      appliedManifestId = null;
    };

    rt1.scanAndRegister(root, restoreActive: false);
    final win7Pack = rt1.byId('win7-aero')!;
    rt1.activate(win7Pack, persist: true, playStartupSound: false);
    _expect(
      rt1.activePackId == 'win7-aero' &&
          KitLook.builtin('win7-aero') != null &&
          appliedLook?.id == 'win7-aero' &&
          appliedFrame?.material == KitWindowFrameMaterial.aeroGlass &&
          appliedManifestId == 'win7-aero' &&
          appliedSounds != null,
      'DesktopPackRuntime activates look, windowFrame, sounds, and manifest cleanly',
    );

    // Cold-start restore on a fresh runtime instance from persisted store key.
    final rt2 = DesktopPackRuntime();
    KitLook? restoredLook;
    KitWindowFrameSpec? restoredFrame;
    rt2.onApplyLookOverride = (l) => restoredLook = l;
    rt2.onApplyWindowFrameOverride = (f) => restoredFrame = f;
    rt2.scanAndRegister(root, restoreActive: true);
    _expect(
      rt2.activePackId == 'win7-aero' &&
          restoredLook?.id == 'win7-aero' &&
          restoredFrame?.id == 'win7_aero',
      'DesktopPackRuntime restores active external pack across cold starts',
    );

    rt2.deactivate(persist: true, clearManifestOverride: true);
    _expect(
      rt2.activePackId == null &&
          restoredLook == null &&
          restoredFrame == null,
      'DesktopPackRuntime deactivate clears persisted state and host overrides',
    );

    // 7. 5-slot Orthogonal Composer: reproduce core macOS 1:1 from scratch.
    final myMacRecipe = DesktopPackSlotRecipe.fromBuiltinPreset(
      ShellPreset.mac,
      id: 'my_mac',
      name: 'My macOS',
      zhName: '我的 macOS',
    );
    final myMacPack = composeDesktopPackFromRecipe(
      rootDirectory: root,
      recipe: myMacRecipe,
    );
    _expect(
      myMacPack.id == 'my_mac' &&
          !myMacPack.hasErrors &&
          myMacPack.windowFrame?.buttonStyle ==
              KitWindowButtonStyle.trafficLights &&
          myMacPack.windowFrame?.buttonSide == KitWindowCaptionSide.left,
      'composed my_mac directory pack has authentic macOS traffic lights and zero errors',
    );
    _expect(
      myMacPack.manifest?.surfaceBySlot('primaryPanel')?.config['outsideEdgeBuffer'] ==
              64.0 &&
          myMacPack.manifest?.surfaceBySlot('primaryBar')?.placement.thickness ==
              28.0 &&
          myMacPack.manifest?.surfaceBySlot('primaryBar')?.chrome.material ==
              ShellSurfaceMaterial.wallpaperAdaptive &&
          myMacPack.manifest?.settingsBlueprint?.overrideFor('bar')?.zhTitle ==
              '菜单栏与灵动岛' &&
          myMacPack.manifest?.settingsBlueprint?.overrideFor('dock')?.zhTitle ==
              '程序坞' &&
          myMacPack.manifest?.surfaceBySlot('primaryDock') != null &&
          (myMacPack.manifest?.defaults['dock'] as Map?)?['shape'] == 'floating' &&
          ((myMacPack.manifest?.defaults['dock'] as Map?)?['trailing'] as List?)
                  ?.contains('dock.trash') ==
              true,
      'composed my_mac pack matches core macOS bar, blueprint, CC, and dock defaults 1:1',
    );
    final roundTrippedRecipe = readDesktopPackSlotRecipe(myMacPack);
    _expect(
      roundTrippedRecipe != null &&
          roundTrippedRecipe.panelFamily == 'mac' &&
          roundTrippedRecipe.windowFrameId == 'macos' &&
          roundTrippedRecipe.dockKind == 'dock',
      'composed pack persists and reloads its 5-slot composer recipe verbatim',
    );

    // 8. Orthogonal mix-and-match with a dynamically registered plugin panel
    //    manifest + look + Aero Glass window frame.
    const synthPluginId = 'synth_omarchy';
    final synthManifest = const ShellManifest(
      id: synthPluginId,
      look: synthPluginId,
      surfaces: <ShellSurfaceSpec>[
        ShellSurfaceSpec(
          id: 'synth.panel',
          slot: 'primaryPanel',
          role: ShellSurfaceRole.panel,
          chrome: ShellSurfaceChromeSpec(cornerRadius: 0.0),
          root: KitModNode(id: 'sp_root', kind: KitModNodeKind.column),
        ),
      ],
    );
    final synthLook = const KitLook(
      id: synthPluginId,
      label: 'Synth Omarchy',
    );
    final synthPreset = ShellPreset(
      id: synthPluginId,
      label: 'Synth Omarchy',
      zhLabel: '合成极简',
      look: synthPluginId,
      bar: ShellPreset.mac.bar,
      dock: ShellPreset.mac.dock,
    );
    shellManifestRegistry.registerBuiltin(synthManifest);
    KitLook.registerBuiltin(synthLook);
    ShellPreset.registerBuiltin(synthPreset);
    try {
      final presetJson = synthPreset.toJson();
      _expect(
        presetJson['zhLabel'] == '合成极简' &&
            ShellPreset.fromJson(presetJson)?.zhLabel == '合成极简',
        'ShellPreset zhLabel round-trips through JSON',
      );
      final pluginRecipe = DesktopPackSlotRecipe.fromBuiltinPreset(synthPreset);
      _expect(
        pluginRecipe.panelFamily == synthPluginId,
        'fromBuiltinPreset resolves registered plugin panelFamily dynamically',
      );
      final hybridPack = composeDesktopPackFromRecipe(
        rootDirectory: root,
        recipe: const DesktopPackSlotRecipe(
          id: 'hybrid_aero',
          name: 'Hybrid Aero',
          barEdge: 'top',
          barShape: 'strip',
          includeIsland: true,
          barStart: <String>['system', 'workspaces'],
          barCenter: <String>['island'],
          barEnd: <String>['status', 'clock'],
          dockKind: 'taskbar',
          dockEdge: 'bottom',
          dockLeading: <String>['dock.launcher', 'taskbar.search_pill'],
          dockTrailing: <String>['status.tray', 'taskbar.clock_stacked'],
          panelFamily: synthPluginId,
          windowFrameId: 'aero',
          lookId: synthPluginId,
        ),
      );
      _expect(
        !hybridPack.hasErrors &&
            hybridPack.windowFrame?.material == KitWindowFrameMaterial.aeroGlass &&
            hybridPack.manifest?.surfaceBySlot('primaryPanel')?.chrome.cornerRadius ==
                0.0 &&
            hybridPack.manifest?.surfaceBySlot('primaryBar') != null &&
            hybridPack.manifest?.surfaceBySlot('primaryDock') != null,
        'orthogonal composition mixes bar, taskbar, plugin panel, Aero frame, and plugin look',
      );
    } finally {
      ShellPreset.unregisterBuiltin(synthPluginId);
      KitLook.unregisterBuiltin(synthPluginId);
    }

    // 9. Legacy userPresets auto-migration into standard directory packs.
    final legacyUser = ShellPreset(
      id: 'user_legacy_1',
      label: 'Legacy Style 1',
      group: ShellPresetGroup.user,
      look: 'mac',
      barMode: 'shown',
      dockVisible: true,
      bar: ShellPreset.mac.bar,
      dock: ShellPreset.mac.dock,
    );
    final removedIds = <String>[];
    final migratedIds = migrateLegacyUserPresetsToDesktopPacks(
      rootDirectory: root,
      userPresets: <ShellPreset>[legacyUser],
      onMigrated: removedIds.add,
    );
    _expect(
      migratedIds.length == 1 &&
          removedIds.length == 1 &&
          discoverDesktopPacks(root).byId(migratedIds.first) != null,
      'legacy userPresets migrate cleanly into self-contained directory desktop packs',
    );

    // 10. User directory pack shells/mac/ overlays core mac cleanly, and
    //     deleting it restores clean non-overridden state.
    final overrideRoot = Directory('${root.path}/override_test')..createSync();
    final rtOverride = DesktopPackRuntime();
    rtOverride.scanAndRegister(overrideRoot, restoreActive: false);
    _expect(
      rtOverride.userOverrideForBuiltin('mac') == null,
      'clean root has no user override for mac',
    );

    composeDesktopPackFromRecipe(
      rootDirectory: overrideRoot,
      recipe: DesktopPackSlotRecipe.fromBuiltinPreset(
        ShellPreset.mac,
        id: 'mac',
        name: 'Custom Mac Override',
        zhName: '我的 macOS 覆盖版',
      ),
      overwriteExisting: true,
    );
    rtOverride.scanAndRegister(overrideRoot, restoreActive: false);
    final macOverride = rtOverride.userOverrideForBuiltin('mac');
    _expect(
      macOverride != null &&
          macOverride.overridesBuiltin &&
          !macOverride.isBuiltin &&
          macOverride.zhName == '我的 macOS 覆盖版',
      'user directory pack shells/mac/ cleanly flags overridesBuiltin',
    );
    _expect(
      deleteDesktopPackDirectory(macOverride!),
      'deleteDesktopPackDirectory removes user pack cleanly',
    );
    rtOverride.scanAndRegister(overrideRoot, restoreActive: false);
    _expect(
      rtOverride.userOverrideForBuiltin('mac') == null,
      'deleting user override clears overridesBuiltin',
    );

    stdout.writeln('All desktop_pack_loader_test cases passed.');
  } finally {
    root.deleteSync(recursive: true);
  }
}
