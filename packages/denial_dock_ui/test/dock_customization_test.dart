import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:denial_dock_ui/src/dock_click.dart';
import 'package:denial_dock_ui/src/dock_extras.dart';
import 'package:denial_dock_ui/src/dock_hotkeys.dart';
import 'package:denial_dock_ui/src/dock_look.dart';
import 'package:denial_dock_ui/src/dock_metrics.dart';
import 'package:denial_dock_ui/src/dock_settings.dart';
import 'package:denial_dock_ui/src/dock_stack_fan.dart';
import 'package:denial_dock_ui/src/dock_stack_files.dart';
import 'package:denial_dock_ui/src/dock_stack_grid.dart';
import 'package:denial_dock_ui/src/dock_windows.dart';

Future<void> main() async {
  // 1. Defaults for all deep customization settings.
  const defaults = DockSettings.defaults;
  _expect(
    defaults.labelDwellMs == DockSettings.defaultLabelDwellMs &&
        defaults.labelDwellMs == 250,
    'default labelDwellMs',
  );
  _expect(
    defaults.maxScale == DockSettings.defaultMaxScale &&
        defaults.maxScale == 1.6,
    'default maxScale',
  );
  _expect(
    defaults.magnificationRadius == DockSettings.defaultMagnificationRadius &&
        defaults.magnificationRadius == 140.0,
    'default magnificationRadius',
  );
  _expect(
    defaults.liftRatio == DockSettings.defaultLiftRatio &&
        defaults.liftRatio == 0.25,
    'default liftRatio',
  );
  _expect(
    defaults.hoverAnimationStyle == DockHoverAnimationStyle.magnify,
    'default hoverAnimationStyle',
  );
  _expect(defaults.showUnpinnedRunning, 'default showUnpinnedRunning');
  _expect(!defaults.currentMonitorOnly, 'default currentMonitorOnly');
  _expect(
    defaults.previewMaxColumns == DockSettings.defaultPreviewMaxColumns &&
        defaults.previewMaxColumns == 4,
    'default previewMaxColumns',
  );
  _expect(defaults.previewShowCloseButton, 'default previewShowCloseButton');
  _expect(
    defaults.shiftClickAction == DockModifierClickAction.newWindow,
    'default shiftClickAction',
  );
  _expect(
    defaults.ctrlClickAction == DockModifierClickAction.none,
    'default ctrlClickAction',
  );
  _expect(
    defaults.emptyClickAction == DockEmptyClickAction.none,
    'default emptyClickAction',
  );
  _expect(
    defaults.hotkeyAction == DockHotkeyAction.activate,
    'default hotkeyAction',
  );
  _expect(defaults.cornerRadiusOverride == null, 'default cornerRadiusOverride');
  _expect(
    defaults.floatingMarginOverride == null,
    'default floatingMarginOverride',
  );
  _expect(
    defaults.distinctFocusedIndicator,
    'default distinctFocusedIndicator',
  );

  // 2. Enum parse roundtrips and fallbacks.
  for (final style in DockHoverAnimationStyle.values) {
    _expect(
      DockHoverAnimationStyle.parse(style.key) == style,
      'hover style roundtrip ${style.key}',
    );
  }
  _expect(
    DockHoverAnimationStyle.parse('invalid') == DockHoverAnimationStyle.magnify,
    'hover style fallback',
  );
  for (final action in DockModifierClickAction.values) {
    _expect(
      DockModifierClickAction.parse(action.key) == action,
      'modifier click roundtrip ${action.key}',
    );
  }
  _expect(
    DockModifierClickAction.parse(
          'invalid',
          fallback: DockModifierClickAction.newWindow,
        ) ==
        DockModifierClickAction.newWindow,
    'modifier click explicit fallback',
  );
  for (final empty in DockEmptyClickAction.values) {
    _expect(
      DockEmptyClickAction.parse(empty.key) == empty,
      'empty click roundtrip ${empty.key}',
    );
  }
  for (final hotkey in DockHotkeyAction.values) {
    _expect(
      DockHotkeyAction.parse(hotkey.key) == hotkey,
      'hotkey action roundtrip ${hotkey.key}',
    );
  }

  // 3. Clamping and copyWith clear flags.
  _expect(DockSettings.clampLabelDwellMs(-50) == 0, 'clamp dwell min');
  _expect(DockSettings.clampLabelDwellMs(9999) == 1000, 'clamp dwell max');
  _expect(DockSettings.clampMaxScale(0.2) == 1.1, 'clamp maxScale min');
  _expect(DockSettings.clampMaxScale(9.0) == 2.4, 'clamp maxScale max');
  _expect(
    DockSettings.clampMagnificationRadius(5) == 60.0,
    'clamp radius min',
  );
  _expect(
    DockSettings.clampMagnificationRadius(999) == 280.0,
    'clamp radius max',
  );
  _expect(DockSettings.clampLiftRatio(-1) == 0.0, 'clamp lift min');
  _expect(DockSettings.clampLiftRatio(3) == 0.6, 'clamp lift max');
  _expect(DockSettings.clampPreviewMaxColumns(0) == 1, 'clamp cols min');
  _expect(DockSettings.clampPreviewMaxColumns(20) == 8, 'clamp cols max');
  _expect(
    DockSettings.clampOptionalRadius(null) == null &&
        DockSettings.clampOptionalRadius(-5) == 0.0 &&
        DockSettings.clampOptionalRadius(90) == 40.0,
    'clamp optional radius',
  );
  _expect(
    DockSettings.clampOptionalMargin(null) == null &&
        DockSettings.clampOptionalMargin(-5) == 0.0 &&
        DockSettings.clampOptionalMargin(90) == 40.0,
    'clamp optional margin',
  );

  final customized = defaults.copyWith(
    labelDwellMs: 400,
    maxScale: 2.0,
    magnificationRadius: 210,
    liftRatio: 0.4,
    hoverAnimationStyle: DockHoverAnimationStyle.hop,
    showUnpinnedRunning: false,
    currentMonitorOnly: true,
    previewMaxColumns: 3,
    previewShowCloseButton: false,
    shiftClickAction: DockModifierClickAction.close,
    ctrlClickAction: DockModifierClickAction.previews,
    emptyClickAction: DockEmptyClickAction.launcher,
    hotkeyAction: DockHotkeyAction.previews,
    cornerRadiusOverride: 18,
    floatingMarginOverride: 12,
    distinctFocusedIndicator: false,
    zones: const DockZones(
      leading: [DockPart.launcher, DockPart.spacer],
      trailing: [DockPart.divider, DockPart.stacks, DockPart.trash],
    ),
    folders: const [
      DockFolder(
        path: '/home/me/Downloads',
        label: 'Downloads',
        view: DockStackMode.grid,
        sort: DockStackSortMode.modified,
        stacked: false,
      ),
    ],
  );
  _expect(customized.cornerRadiusOverride == 18, 'copyWith radius override');
  _expect(
    customized.floatingMarginOverride == 12,
    'copyWith margin override',
  );
  _expect(customized.explicitZones != null, 'copyWith explicitZones');

  final cleared = customized.copyWith(
    clearCornerRadiusOverride: true,
    clearFloatingMarginOverride: true,
    clearZones: true,
  );
  _expect(cleared.cornerRadiusOverride == null, 'clear radius override');
  _expect(cleared.floatingMarginOverride == null, 'clear margin override');
  _expect(cleared.explicitZones == null, 'clear explicitZones');

  // 4. Legacy look['magnifyRange'] migration vs explicit magnificationRadius.
  final legacyRadius = DockSettings.fromJson({
    'look': {DockLook.magnifyRangeKey: 220},
  });
  _expect(
    legacyRadius.magnificationRadius == 220.0,
    'legacy look.magnifyRange migrates when magnificationRadius is absent',
  );
  final explicitOverridesLegacy = DockSettings.fromJson({
    'magnificationRadius': 175,
    'look': {DockLook.magnifyRangeKey: 220},
  });
  _expect(
    explicitOverridesLegacy.magnificationRadius == 175.0,
    'explicit magnificationRadius wins over legacy look.magnifyRange',
  );

  // Garbage JSON falls back safely and clamps out-of-range numbers.
  final parsedClamped = DockSettings.fromJson({
    'labelDwellMs': -99,
    'maxScale': 99,
    'magnificationRadius': 12,
    'liftRatio': 5,
    'hoverAnimationStyle': 'bounce',
    'previewMaxColumns': 99,
    'cornerRadiusOverride': -4,
    'floatingMarginOverride': 100,
    'shiftClickAction': 42,
  });
  _expect(parsedClamped.labelDwellMs == 0, 'fromJson clamps dwell');
  _expect(parsedClamped.maxScale == 2.4, 'fromJson clamps maxScale');
  _expect(
    parsedClamped.magnificationRadius == 60.0,
    'fromJson clamps magnificationRadius',
  );
  _expect(parsedClamped.liftRatio == 0.6, 'fromJson clamps liftRatio');
  _expect(
    parsedClamped.hoverAnimationStyle == DockHoverAnimationStyle.magnify,
    'fromJson invalid hoverAnimationStyle falls back',
  );
  _expect(parsedClamped.previewMaxColumns == 8, 'fromJson clamps preview cols');
  _expect(
    parsedClamped.cornerRadiusOverride == 0.0 &&
        parsedClamped.floatingMarginOverride == 40.0,
    'fromJson clamps optional overrides',
  );
  _expect(
    parsedClamped.shiftClickAction == DockModifierClickAction.newWindow,
    'fromJson invalid shiftClickAction keeps default newWindow',
  );

  // File roundtrip through DockPreferencesStore preserves unknown keys and all new fields.
  final tempDir = Directory.systemTemp.createTempSync('dock_custom_test_');
  try {
    final prefsFile = File('${tempDir.path}/denial_dock.json');
    prefsFile.writeAsStringSync(jsonEncode({'customPluginKey': 'keepMe'}));
    final store = DockPreferencesStore(prefsFile);
    await store.write(customized);
    final raw = jsonDecode(prefsFile.readAsStringSync()) as Map<String, dynamic>;
    _expect(raw['customPluginKey'] == 'keepMe', 'unknown JSON key survives');
    final reloaded = await store.read();
    _expect(
      reloaded.labelDwellMs == 400 &&
          reloaded.maxScale == 2.0 &&
          reloaded.magnificationRadius == 210.0 &&
          reloaded.liftRatio == 0.4 &&
          reloaded.hoverAnimationStyle == DockHoverAnimationStyle.hop &&
          !reloaded.showUnpinnedRunning &&
          reloaded.currentMonitorOnly &&
          reloaded.previewMaxColumns == 3 &&
          !reloaded.previewShowCloseButton &&
          reloaded.shiftClickAction == DockModifierClickAction.close &&
          reloaded.ctrlClickAction == DockModifierClickAction.previews &&
          reloaded.emptyClickAction == DockEmptyClickAction.launcher &&
          reloaded.hotkeyAction == DockHotkeyAction.previews &&
          reloaded.cornerRadiusOverride == 18.0 &&
          reloaded.floatingMarginOverride == 12.0 &&
          !reloaded.distinctFocusedIndicator &&
          reloaded.explicitZones == customized.explicitZones &&
          reloaded.folders.length == 1 &&
          reloaded.folders.first.view == DockStackMode.grid &&
          reloaded.folders.first.sort == DockStackSortMode.modified &&
          !reloaded.folders.first.stacked,
      'DockPreferencesStore roundtrips all new settings and folder options',
    );

    // 5. DockExtras.presetFolders with controlled HOME directory.
    final homeDir = Directory('${tempDir.path}/home')..createSync();
    Directory('${homeDir.path}/Downloads').createSync();
    Directory('${homeDir.path}/Pictures').createSync();
    final allPresets = DockExtras.presetFolders(
      env: {'HOME': homeDir.path},
      existingOnly: false,
    );
    _expect(
      allPresets.map((p) => p.id).toList().join(',') ==
          'downloads,documents,pictures,desktop,home',
      'presetFolders returns all 5 standard presets in order',
    );
    final existingPresets = DockExtras.presetFolders(
      env: {'HOME': homeDir.path},
      existingOnly: true,
    );
    _expect(
      existingPresets.map((p) => p.id).toList().join(',') ==
          'downloads,pictures,home',
      'presetFolders filters to existing directories when existingOnly=true',
    );
  } finally {
    tempDir.deleteSync(recursive: true);
  }

  // 6. DockMetrics.maxScaleFor respects custom ceiling when magnify=true only.
  _expect(
    (DockMetrics.mac.maxScaleFor(2.1) -
                (1.0 + (2.1 - 1.0) * DockMetrics.mac.magnifyAmount))
            .abs() <
        1e-9,
    'DockMetrics.maxScaleFor applies custom peakScale',
  );
  _expect(
    DockMetrics.soft.maxScaleFor(2.1) == 1.0,
    'DockMetrics.maxScaleFor stays 1.0 when magnify=false',
  );

  // 7. DockClick modifier and hotkey resolvers.
  _expect(
    DockClick.resolveModifier(
          shift: false,
          ctrl: false,
          shiftAction: DockModifierClickAction.newWindow,
          ctrlAction: DockModifierClickAction.close,
          hasWindows: true,
        ) ==
        DockModifierResult.normal,
    'no modifier yields normal click',
  );
  _expect(
    DockClick.resolveModifier(
          shift: true,
          ctrl: false,
          shiftAction: DockModifierClickAction.newWindow,
          ctrlAction: DockModifierClickAction.close,
          hasWindows: false,
        ) ==
        DockModifierResult.newWindow,
    'shift newWindow works even with no windows',
  );
  _expect(
    DockClick.resolveModifier(
          shift: true,
          ctrl: false,
          shiftAction: DockModifierClickAction.minimize,
          ctrlAction: DockModifierClickAction.none,
          hasWindows: false,
        ) ==
        DockModifierResult.nothing,
    'window-only modifier yields nothing when hasWindows=false',
  );
  _expect(
    DockClick.resolveModifier(
          shift: false,
          ctrl: true,
          shiftAction: DockModifierClickAction.newWindow,
          ctrlAction: DockModifierClickAction.previews,
          hasWindows: true,
        ) ==
        DockModifierResult.previews,
    'ctrl previews yields previews when hasWindows=true',
  );
  _expect(
    DockClick.resolveHotkey(
          action: DockHotkeyAction.activate,
          hasWindows: false,
        ) ==
        DockClickKind.activate &&
        DockClick.resolveHotkey(
          action: DockHotkeyAction.previews,
          hasWindows: true,
        ) ==
            DockClickKind.previews &&
        DockClick.resolveHotkey(
          action: DockHotkeyAction.previews,
          hasWindows: false,
        ) ==
            DockClickKind.activate &&
        DockClick.resolveHotkey(
          action: DockHotkeyAction.newWindow,
          hasWindows: true,
        ) ==
            DockClickKind.nothing,
    'DockClick.resolveHotkey handles all DockHotkeyAction modes',
  );

  // 8. DockWindows.onMonitor filters out other monitors but keeps unmapped windows.
  final monitorFiltered = DockWindows.onMonitor<int>(
    [1, 2, 3],
    idOf: (id) => id,
    monitorById: const {1: 10, 2: 20},
    monitorId: 10,
  );
  _expect(
    monitorFiltered.length == 2 &&
        monitorFiltered[0] == 1 &&
        monitorFiltered[1] == 3,
    'DockWindows.onMonitor keeps same-monitor and unmapped windows',
  );

  // 9. DockExtras.forceQuitCandidates sanitizes appId / desktop / execProgram.
  final candidates = DockExtras.forceQuitCandidates(
    appId: 'org.mozilla.firefox.desktop',
    execProgram: '/usr/lib/firefox/firefox-bin',
  );
  _expect(
    candidates.contains('firefox-bin') &&
        candidates.contains('firefox') &&
        !candidates.contains('org'),
    'forceQuitCandidates extracts safe binary names ($candidates)',
  );

  // 10. DockHotkeys commands stream emits toggleVisibility and toggleAutoHide.
  final received = <DockCommand>[];
  final sub = DockHotkeys.commands.listen(received.add);
  DockHotkeys.toggleVisibility(monitorId: 2);
  DockHotkeys.toggleAutoHide();
  await Future<void>.delayed(Duration.zero);
  await sub.cancel();
  _expect(
    received.length == 2 &&
        received[0].kind == DockCommandKind.toggleVisibility &&
        received[0].monitorId == 2 &&
        received[1].kind == DockCommandKind.toggleAutoHide &&
        received[1].monitorId == null,
    'DockHotkeys.commands emits toggleVisibility and toggleAutoHide',
  );

  // 11. Wave 3A: DockCustomShortcut & deeper Dock customization settings.
  _expect(
    defaults.customShortcuts.isEmpty &&
        defaults.previewHoverDelayMs == 300 &&
        defaults.previewThumbSize == 180.0 &&
        defaults.indicatorPosition == DockIndicatorPosition.edge &&
        defaults.indicatorSize == 1.0 &&
        defaults.attentionStyle == DockAttentionStyle.bounce &&
        defaults.autoHideEdgeDepth == 12.0 &&
        defaults.baseInset == 10.0,
    'Wave 3A defaults',
  );

  for (final pos in DockIndicatorPosition.values) {
    _expect(
      DockIndicatorPosition.parse(pos.key) == pos,
      'indicatorPosition roundtrip ${pos.key}',
    );
  }
  _expect(
    DockIndicatorPosition.parse('under-icon') ==
        DockIndicatorPosition.underIcon,
    'indicatorPosition alias under-icon',
  );
  for (final attn in DockAttentionStyle.values) {
    _expect(
      DockAttentionStyle.parse(attn.key) == attn,
      'attentionStyle roundtrip ${attn.key}',
    );
  }
  _expect(
    DockScrollAction.parse('volume') == DockScrollAction.volume &&
        DockScrollAction.volume.key == 'volume',
    'DockScrollAction.volume roundtrip',
  );

  _expect(
    DockSettings.clampPreviewHoverDelayMs(-10) == 0 &&
        DockSettings.clampPreviewHoverDelayMs(9999) == 1200 &&
        DockSettings.clampPreviewThumbSize(20) == 110.0 &&
        DockSettings.clampPreviewThumbSize(999) == 320.0 &&
        DockSettings.clampIndicatorSize(0.1) == 0.6 &&
        DockSettings.clampIndicatorSize(5.0) == 1.8 &&
        DockSettings.clampAutoHideEdgeDepth(1) == 4.0 &&
        DockSettings.clampAutoHideEdgeDepth(99) == 32.0 &&
        DockSettings.clampBaseInset(-5) == 0.0 &&
        DockSettings.clampBaseInset(99) == 32.0,
    'Wave 3A clamping bounds',
  );

  const cmdShortcut = DockCustomShortcut(
    id: 'term',
    label: 'Terminal',
    command: 'foot',
    iconName: 'terminal',
  );
  const urlShortcut = DockCustomShortcut(
    id: 'docs',
    label: 'Docs',
    command: 'https://example.com',
    iconName: 'globe',
    isUrl: true,
  );
  _expect(
    DockCustomShortcut.fromJson(cmdShortcut.toJson()) == cmdShortcut &&
        DockCustomShortcut.fromJson(urlShortcut.toJson()) == urlShortcut &&
        DockCustomShortcut.fromJson({'label': 'No command'}) == null &&
        DockCustomShortcut.fromJson({'command': '   '}) == null,
    'DockCustomShortcut JSON roundtrip and invalid rejection',
  );

  final wave3 = defaults
      .withCustomShortcut(cmdShortcut)
      .withCustomShortcut(urlShortcut)
      .withCustomShortcut(cmdShortcut.copyWith(label: 'Shell'))
      .copyWith(
        scrollAction: DockScrollAction.volume,
        previewHoverDelayMs: 450,
        previewThumbSize: 240,
        indicatorPosition: DockIndicatorPosition.underIcon,
        indicatorSize: 1.4,
        attentionStyle: DockAttentionStyle.glow,
        autoHideEdgeDepth: 20,
        baseInset: 16,
      );
  _expect(
    wave3.customShortcuts.length == 2 &&
        wave3.customShortcuts[0].label == 'Shell' &&
        wave3.customShortcuts[1] == urlShortcut &&
        wave3.hasExtras,
    'withCustomShortcut updates in place and marks hasExtras',
  );
  _expect(
    wave3.withoutCustomShortcut('term').customShortcuts.length == 1,
    'withoutCustomShortcut removes by id',
  );

  final wave3Dir = Directory.systemTemp.createTempSync('dock_wave3_test_');
  try {
    final file = File('${wave3Dir.path}/denial_dock.json');
    final store = DockPreferencesStore(file);
    await store.write(wave3);
    final loaded = await store.read();
    _expect(
      loaded.customShortcuts.length == 2 &&
          loaded.customShortcuts[0].label == 'Shell' &&
          loaded.customShortcuts[1] == urlShortcut &&
          loaded.scrollAction == DockScrollAction.volume &&
          loaded.previewHoverDelayMs == 450 &&
          loaded.previewThumbSize == 240.0 &&
          loaded.indicatorPosition == DockIndicatorPosition.underIcon &&
          loaded.indicatorSize == 1.4 &&
          loaded.attentionStyle == DockAttentionStyle.glow &&
          loaded.autoHideEdgeDepth == 20.0 &&
          loaded.baseInset == 16.0,
      'DockPreferencesStore roundtrips Wave 3A customShortcuts and settings',
    );
  } finally {
    wave3Dir.deleteSync(recursive: true);
  }

  // Wave 5: MonitorMode, EmptyDoubleClick/Scroll, Folder hidden/fan/grid limits.
  _expect(
    defaults.monitorMode == DockMonitorMode.all &&
        defaults.allMonitors &&
        !defaults.folderShowHiddenFiles &&
        defaults.folderMaxFanItems == 10 &&
        defaults.folderGridColumns == 5 &&
        defaults.emptyDoubleClickAction == DockEmptyClickAction.none &&
        defaults.emptyScrollAction == DockEmptyScrollAction.none,
    'Wave 5 defaults',
  );
  _expect(
    DockSettings.fromJson({'allMonitors': false}).monitorMode ==
            DockMonitorMode.primaryOnly &&
        DockSettings.fromJson({
              'allMonitors': false,
              'monitorMode': 'followCursor',
            }).monitorMode ==
            DockMonitorMode.followCursor,
    'legacy allMonitors migrates cleanly and monitorMode overrides',
  );
  final wave5 = defaults.copyWith(
    monitorMode: DockMonitorMode.followCursor,
    folderShowHiddenFiles: true,
    folderMaxFanItems: 99,
    folderGridColumns: 1,
    emptyDoubleClickAction: DockEmptyClickAction.overview,
    emptyScrollAction: DockEmptyScrollAction.volume,
  );
  _expect(
    wave5.monitorMode == DockMonitorMode.followCursor &&
        !wave5.allMonitors &&
        wave5.folderShowHiddenFiles &&
        wave5.folderMaxFanItems == DockSettings.maxFolderMaxFanItems &&
        wave5.folderGridColumns == DockSettings.minFolderGridColumns &&
        wave5.emptyDoubleClickAction == DockEmptyClickAction.overview &&
        wave5.emptyScrollAction == DockEmptyScrollAction.volume,
    'Wave 5 copyWith and clamping',
  );
  final wave5Dir = Directory.systemTemp.createTempSync('dock_wave5_test_');
  try {
    final jsonFile = File('${wave5Dir.path}/denial_dock.json');
    final store = DockPreferencesStore(jsonFile);
    await store.write(wave5);
    final loaded = await store.read();
    _expect(
      loaded.monitorMode == DockMonitorMode.followCursor &&
          loaded.folderShowHiddenFiles &&
          loaded.folderMaxFanItems == DockSettings.maxFolderMaxFanItems &&
          loaded.folderGridColumns == DockSettings.minFolderGridColumns &&
          loaded.emptyDoubleClickAction == DockEmptyClickAction.overview &&
          loaded.emptyScrollAction == DockEmptyScrollAction.volume,
      'DockPreferencesStore roundtrips Wave 5 settings',
    );

    final folder = Directory('${wave5Dir.path}/stack')..createSync();
    File('${folder.path}/visible.txt').writeAsStringSync('a');
    File('${folder.path}/.hidden.txt').writeAsStringSync('b');
    _expect(
      DockStackFiles.list(folder.path).map((e) => e.name).join(',') ==
          'visible.txt',
      'DockStackFiles.list hides dotfiles by default',
    );
    _expect(
      DockStackFiles.list(
            folder.path,
            includeHidden: true,
          ).map((e) => e.name).toSet().containsAll(<String>{
            'visible.txt',
            '.hidden.txt',
          }),
      'DockStackFiles.list(includeHidden: true) includes dotfiles',
    );
    _expect(
      DockStackFan.fitRows(bottom: 2000, top: 0, maxRows: 6) == 6 &&
          !DockStackFan.fits(files: 6, bottom: 2000, top: 0, maxRows: 6) &&
          DockStackFan.fits(files: 5, bottom: 2000, top: 0, maxRows: 6),
      'DockStackFan honors custom maxRows limit',
    );
    _expect(
      DockStackGrid.layout(
            count: 20,
            width: 1000,
            maxHeight: 1000,
            maxColumns: 3,
          ).columns ==
          3,
      'DockStackGrid.layout honors custom maxColumns limit',
    );
  } finally {
    wave5Dir.deleteSync(recursive: true);
  }
}

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}
