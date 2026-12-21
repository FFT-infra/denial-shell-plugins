import 'dart:convert';
import 'dart:io';

import 'package:denial_design/kit_chrome_spec.dart';
import 'package:denial_design/kit_look.dart';
import 'package:denial_design/kit_window_frame_spec.dart';
import 'package:denial_module_engine/desktop_pack_loader.dart';
import 'package:denial_module_engine/mac_shell_manifest.dart';
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_module_engine/shell_settings_blueprint.dart';
import 'package:denial_module_engine/shell_surface_manifest.dart';
import 'package:denial_module_engine/src/builtin_shell_packs.g.dart';
import 'package:denial_services/shell_ui_sounds.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('desktop_pack_loader_test: $message');
}

void main() {
  final root = Directory.systemTemp.createTempSync('denial_desktop_pack_test_');
  try {
    // 1. Author a 100% pure-JSON Windows 7 Aero desktop pack (ZERO Dart, ZERO JS).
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
        'base': 'windows',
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
    _expect(!win7.hasScript, 'pure-JSON pack requires zero JS');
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
    rt1.onApplyLookOverride = (l) {
      appliedLook = l;
    };
    rt1.onApplyWindowFrameOverride = (f) {
      appliedFrame = f;
    };
    rt1.onApplySoundsDir = (s) {
      appliedSounds = s;
    };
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

    // Cold-start restore on a brand-new runtime instance from persisted store key.
    final rt2 = DesktopPackRuntime();
    KitLook? restoredLook;
    KitWindowFrameSpec? restoredFrame;
    rt2.onApplyLookOverride = (l) {
      restoredLook = l;
    };
    rt2.onApplyWindowFrameOverride = (f) {
      restoredFrame = f;
    };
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

    // 7. Verify the shipped pure-JSON examples/shells/win7_aero pack loads with
    //    zero diagnostics and complete Aero window frame + look + manifest specs.
    final examplesDir = Directory('../../examples');
    if (Directory('${examplesDir.path}/shells/win7_aero').existsSync()) {
      final exampleScan = discoverDesktopPacks(examplesDir);
      final shippedWin7 = exampleScan.byId('win7_aero');
      _expect(
        shippedWin7 != null &&
            !shippedWin7.hasErrors &&
            !shippedWin7.hasScript,
        'shipped examples/shells/win7_aero pack loads cleanly with zero JS and zero errors',
      );
      _expect(
        shippedWin7!.windowFrame?.material == KitWindowFrameMaterial.aeroGlass &&
            shippedWin7.windowFrame?.buttonStyle == KitWindowButtonStyle.aero &&
            shippedWin7.windowFrame?.darkActive.barGradient != null &&
            shippedWin7.windowFrame?.lightActive.closeBgArgb != null,
        'shipped win7_aero window_frame.json parses Aero Glass gradient and red close button',
      );
      _expect(
        shippedWin7.look?.id == 'win7_aero' &&
            shippedWin7.look?.windowFrame?.id == 'win7_aero',
        'shipped win7_aero look.json links window_frame.json automatically',
      );
      _expect(
        shippedWin7.manifest?.surfaceBySlot('primaryBar') == null &&
            shippedWin7.manifest?.surfaceById('win7.bar.hidden')?.enabled ==
                false &&
            shippedWin7.manifest
                    ?.surfaceBySlot('primaryDock')
                    ?.placement
                    .thickness ==
                46.0 &&
            shippedWin7.manifest
                    ?.surfaceBySlot('primaryDock')
                    ?.placement
                    .reserveThickness ==
                40.0,
        'shipped win7_aero manifest.json disables top bar and configures 46px/40px protruding taskbar',
      );
      _expect(
        shippedWin7.manifest!.settingsSchema.length == 3 &&
            shippedWin7.look!.effectiveChrome.contextMenuStyle == 'taskbar' &&
            shippedWin7.look!.effectiveChrome.launcherSkin == 'fluent' &&
            shippedWin7.look!.effectiveChrome.desktopIconsPolicy == 'taskbar',
        'shipped win7_aero declares 3 pure-JSON settingsSchema toggles and full chrome interaction tokens',
      );
      final autoBp = resolveEffectiveSettingsBlueprint(
        manifest: shippedWin7.manifest,
        look: shippedWin7.look,
      );
      _expect(
        autoBp.hubOverrides['bar']?.hidden == true &&
            autoBp.hubOverrides['dock']?.zhTitle == '任务栏' &&
            !manifestSlotUsesBuiltinAtom(
              shippedWin7.manifest,
              'primaryDock',
              'dock.surface',
            ),
        'resolveEffectiveSettingsBlueprint auto-hides disabled bar and adapts custom taskbar terminology for external packs',
      );
    }

    // 8. 5-slot Orthogonal Composer: reproduce built-in macOS 1:1 from scratch
    //    into a self-contained directory pack with zero fallback to 'mac'.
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
          !myMacPack.hasScript &&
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
      'composed my_mac pack matches built-in macOS bar (28px wallpaperAdaptive), blueprint (菜单栏与灵动岛), CC (64px dead zone), and dock defaults 1:1',
    );
    final roundTrippedRecipe = readDesktopPackSlotRecipe(myMacPack);
    _expect(
      roundTrippedRecipe != null &&
          roundTrippedRecipe.panelFamily == 'mac' &&
          roundTrippedRecipe.windowFrameId == 'macos' &&
          roundTrippedRecipe.dockKind == 'dock',
      'composed pack persists and reloads its 5-slot composer recipe verbatim',
    );

    // 9. Orthogonal mix-and-match: macOS top bar + Windows taskbar + Omarchy
    //    Control Center + Win7 Aero Glass window frame + GNOME look.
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
        panelFamily: 'omarchy',
        windowFrameId: 'aero',
        lookId: 'gnome',
      ),
    );
    _expect(
      !hybridPack.hasErrors &&
          hybridPack.windowFrame?.material == KitWindowFrameMaterial.aeroGlass &&
          hybridPack.manifest?.surfaceBySlot('primaryPanel')?.chrome.cornerRadius ==
              0.0 &&
          hybridPack.manifest?.surfaceBySlot('primaryBar') != null &&
          hybridPack.manifest?.surfaceBySlot('primaryDock') != null,
      'orthogonal 5-slot composition mixes independent bar, taskbar, panel, Aero frame, and look cleanly',
    );

    // 10. Legacy userPresets auto-migration into standard directory packs.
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

    // 11. All 8 official single-folder styles (`repo/shells/<id>/`) parse
    //     through the exact same pure-JSON pipeline, stay canonically in sync
    //     with the embedded bundle, ship explicit chrome tokens, distinct
    //     window frames, and support user-layer override + restore.
    final builtinPacks = loadBuiltinDesktopPacks();
    _expect(
      builtinPacks.length == 8 &&
          builtinPacks.every(
            (p) =>
                p.isBuiltin &&
                !p.hasErrors &&
                !p.hasScript &&
                p.look != null &&
                p.look!.chrome != null &&
                p.windowFrame != null &&
                p.manifest != null &&
                readDesktopPackSlotRecipe(p) != null,
          ),
      'all 8 embedded official single-folder styles parse cleanly with explicit chrome, zero errors, and full 5-slot recipes',
    );
    final duxPack = builtinPacks.firstWhere((p) => p.id == 'material');
    final duxBarNode = duxPack.manifest?.surfaceBySlot('primaryBar')?.root;
    final duxCcNode = duxPack.manifest?.surfaceBySlot('primaryPanel')?.root;
    _expect(
      duxBarNode?.atomId == 'bar.pills' &&
          duxBarNode?.atomOptions['pillHeight'] == 28.0 &&
          duxBarNode?.atomOptions['borderless'] == true &&
          duxBarNode?.atomOptions['rightWidgets'] is List &&
          duxCcNode?.atomId == 'panel.tile_grid_2d' &&
          duxPack.manifest?.surfaceBySlot('notificationPanel')?.root.atomId ==
              'panel.notifications_grouped' &&
          duxPack.manifest?.surfaceBySlot('primaryOsd')?.root.atomId ==
              'osd.capsule' &&
          duxPack.windowFrame?.titleBarHeight == 0.0 &&
          duxPack.windowFrame?.borderLeft == 5.0 &&
          duxPack.windowFrame?.darkActive.borderGradient?.colors.length == 3 &&
          duxPack.look?.chrome?.workspaceStyle ==
              KitWorkspaceChromeStyle.tilingPill &&
          duxPack.manifest?.defaults['dockVisible'] == false &&
          (duxPack.manifest?.surfaceBySlot('primaryPanel')?.subpages.length ??
                  0) >=
              13,
      'Dux Shell (material) conforms to Desktop Pack Spec: generic capability atoms (bar.pills, panel.tile_grid_2d, panel.notifications_grouped, osd.capsule), full JSON atomOptions, 5px borderless gradient focus border, tilingPill chrome, dock hidden, and 13+ CC subpages',
    );
    // Copy-and-customize portability contract: copying shells/material/*.json
    // and editing ONLY JSON atomOptions + window_frame.json produces a distinct
    // customized Desktop Pack with zero Dart edits.
    final shellsMaterialDir = Directory('shells/material');
    if (shellsMaterialDir.existsSync()) {
      final customManifestMap =
          jsonDecode(File('shells/material/manifest.json').readAsStringSync())
              as Map<String, Object?>;
      customManifestMap['id'] = 'my_custom_dux';
      final customSurfaces =
          (customManifestMap['surfaces']! as List).cast<Map<String, Object?>>();
      final barRoot = customSurfaces.first['root']! as Map<String, Object?>;
      final barOpts = Map<String, Object?>.from(barRoot['atomOptions']! as Map);
      barOpts['pillHeight'] = 34.0;
      barOpts['borderless'] = false;
      barOpts['leftWidgets'] = <String>['launcher', 'workspaces'];
      barRoot['atomOptions'] = barOpts;
      final customFrameMap =
          jsonDecode(
                File('shells/material/window_frame.json').readAsStringSync(),
              )
              as Map<String, Object?>;
      customFrameMap['titleBarHeight'] = 28.0;
      customFrameMap['borders'] = <String, Object?>{
        'left': 3.0,
        'top': 3.0,
        'right': 3.0,
        'bottom': 3.0,
      };
      final customPackMap =
          jsonDecode(File('shells/material/pack.json').readAsStringSync())
              as Map<String, Object?>;
      customPackMap['id'] = 'my_custom_dux';
      final customPack = parseDesktopPackFromJsonStrings(
        fallbackId: 'my_custom_dux',
        packJson: jsonEncode(customPackMap),
        lookJson: File('shells/material/look.json').readAsStringSync(),
        windowFrameJson: jsonEncode(customFrameMap),
        manifestJson: jsonEncode(customManifestMap),
      )!;
      final customBarOpts =
          customPack.manifest?.surfaceBySlot('primaryBar')?.root.atomOptions ??
          const <String, Object?>{};
      _expect(
        !customPack.hasErrors &&
            customBarOpts['pillHeight'] == 34.0 &&
            customBarOpts['borderless'] == false &&
            (customBarOpts['leftWidgets'] as List).length == 2 &&
            customPack.windowFrame?.titleBarHeight == 28.0 &&
            customPack.windowFrame?.borderLeft == 3.0,
        'Copied shells/material/ Desktop Pack customizes bar.pills atomOptions and window_frame.json cleanly with zero Dart edits',
      );
    }
    _expect(
      builtinPacks.firstWhere((p) => p.id == 'plasma').windowFrame?.id ==
              'breeze' &&
          builtinPacks.firstWhere((p) => p.id == 'gnome').windowFrame?.id ==
              'adwaita' &&
          builtinPacks.firstWhere((p) => p.id == 'cosmic').windowFrame?.id ==
              'cosmic',
      'plasma, gnome, and cosmic ship distinct authentic window frames (breeze, adwaita, cosmic)',
    );

    final repoShellsDir = Directory('../../shells');
    if (repoShellsDir.existsSync()) {
      for (final embedded in kBuiltinShellPackFiles) {
        final onDiskDir = Directory('${repoShellsDir.path}/${embedded.id}');
        _expect(
          onDiskDir.existsSync(),
          'repo/shells/${embedded.id} exists on disk',
        );
        String canon(String path) =>
            jsonEncode(jsonDecode(File(path).readAsStringSync()));
        _expect(
          canon('${onDiskDir.path}/pack.json') == embedded.packJson &&
              canon('${onDiskDir.path}/look.json') == embedded.lookJson &&
              canon('${onDiskDir.path}/window_frame.json') ==
                  embedded.windowFrameJson &&
              canon('${onDiskDir.path}/manifest.json') == embedded.manifestJson,
          'repo/shells/${embedded.id} matches embedded kBuiltinShellPackFiles canonically',
        );
      }
    }

    // Verify user directory pack with same ID (`mac`) overrides the read-only
    // official `mac` style cleanly, and deleting it restores official `mac`.
    final overrideRoot = Directory('${root.path}/override_test')..createSync();
    final rtOverride = DesktopPackRuntime();
    final registeredBuiltins = <String>[];
    rtOverride.onRegisterBuiltinManifest = (m) => registeredBuiltins.add(m.id);
    rtOverride.scanAndRegister(overrideRoot, restoreActive: false);
    _expect(
      registeredBuiltins.length == 8 &&
          rtOverride.builtinById('mac')?.isBuiltin == true &&
          rtOverride.userOverrideForBuiltin('mac') == null,
      'DesktopPackRuntime registers all 8 official single-folder styles on boot',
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
      'user directory pack shells/mac/ cleanly overlays official mac style',
    );
    deleteDesktopPackDirectory(macOverride!);
    rtOverride.scanAndRegister(overrideRoot, restoreActive: false);
    _expect(
      rtOverride.userOverrideForBuiltin('mac') == null &&
          rtOverride.builtinPacks.firstWhere((p) => p.id == 'mac').isBuiltin,
      'deleting user override cleanly restores read-only official mac style',
    );

    stdout.writeln('All desktop_pack_loader_test cases passed.');
  } finally {
    root.deleteSync(recursive: true);
  }
}
