import 'dart:convert';
import 'dart:io';

import 'package:denial_topbar/src/bar_settings.dart';

Future<void> main() async {
  const defaults = BarSettings.defaults;
  _expect(defaults.layout == BarLayout.attached, 'default layout');
  // macOS 27 draws no bar background by default.
  _expect(defaults.ground == BarGround.none, 'default ground');
  _expect(defaults.groundOpacity == 0.55, 'default opacity');
  _expect(defaults.islandEnabled, 'default island');
  _expect(!defaults.islandHoverFade, 'default island hover fade off');
  _expect(defaults.islandCursorAbsorb, 'default island cursor absorb on');
  _expect(
    defaults.workspacePlacement == BarWorkspacePlacement.island,
    'default workspace placement',
  );
  _expect(!defaults.showBatteryPercent, 'default battery percent');
  _expect(defaults.showVolume, 'default volume item');
  _expect(!defaults.autoHide, 'default auto hide');
  _expect(
    defaults.barAutoHideMode == BarAutoHideMode.never,
    'default auto hide mode',
  );
  _expect(defaults.trayFold == BarTrayFold.inline, 'default tray fold');

  // New defaults.
  _expect(
    defaults.workspacePreview &&
        defaults.workspacePreviewDelayMs == 320 &&
        defaults.workspacePreviewHoverClose &&
        defaults.workspacePreviewLeaveGraceMs == 220 &&
        defaults.workspacePreviewMode == BarWorkspacePreviewMode.overview &&
        defaults.workspaceTapActiveOpensOverview &&
        defaults.workspaceScrollWrap &&
        !defaults.workspaceScrollReverse &&
        defaults.workspaceShowEmpty &&
        defaults.workspaceIndicatorStyle == WorkspaceLabelStyle.dots &&
        defaults.workspaceShowWindowDots &&
        defaults.workspaceNames.isEmpty &&
        defaults.overviewLiveCurrentWorkspace &&
        defaults.overviewLiveLimit == 6 &&
        defaults.overviewCloseOnSwitch &&
        defaults.overviewShowWindowTitles == BarOverviewWindowTitles.hover &&
        defaults.overviewCardSize == BarOverviewCardSize.standard &&
        defaults.overviewShowWallpaper,
    'workspace & overview defaults',
  );
  _expect(
    defaults.barRevealDelayMs == 120 &&
        defaults.barHideDelayMs == 700 &&
        defaults.clockFormat24h &&
        !defaults.clockShowSeconds &&
        defaults.clockShowWeekday &&
        defaults.clockShowDate &&
        defaults.clockCustomFormat == null &&
        defaults.windowTitleMaxWidth == 220.0 &&
        defaults.windowTitleShowIcon &&
        defaults.vitalsMetrics.join(',') == 'cpu,ram,temp' &&
        defaults.vitalsShowIcons &&
        defaults.statusScrollVolumeStep == 0.05 &&
        defaults.statusScrollBrightnessStep == 0.05 &&
        !defaults.keyboardAlwaysShow &&
        defaults.bellShowUnreadCount &&
        defaults.clipboardLimit == 30,
    'bar behavior defaults',
  );
  _expect(
    defaults.islandHoverIntentMs == 180 &&
        defaults.islandLeaveGraceMs == 120 &&
        defaults.islandHudHoldMs == 2000 &&
        defaults.islandStatusHoldMs == 2600 &&
        defaults.islandScrollAction == BarIslandScrollAction.volume &&
        defaults.islandScrollStep == 0.05 &&
        defaults.islandLyricsEnabled &&
        !defaults.islandOnlineLyrics &&
        defaults.islandNotchLabel == null,
    'island defaults',
  );
  _expect(
    defaults.ccCustomTiles.isEmpty &&
        defaults.customBarModules.isEmpty &&
        defaults.quickActionsCustom.isEmpty &&
        defaults.barTooltipEnabled &&
        defaults.tooltips &&
        defaults.barTooltipDelayMs == 600 &&
        !defaults.barShowAppIcon &&
        !defaults.barCompactMode &&
        defaults.ncWidgetColumns == 2 &&
        defaults.ncShowDndToggle &&
        defaults.widgetOptions.isEmpty &&
        defaults.partOptions.isEmpty &&
        defaults.trayShown.isEmpty &&
        defaults.trayAlwaysHidden.isEmpty &&
        defaults.trayOrder.isEmpty &&
        !defaults.trayShowDivider &&
        !defaults.trayHighlightHidden &&
        !defaults.trayInlineHoverExpand &&
        defaults.trayExpandOnScroll &&
        defaults.trayAutoRehideOnOutsideClick &&
        !defaults.trayCollapseBuiltinStatus &&
        defaults.ccOpenMotion == BarCcOpenMotion.dissolve,
    'cc / nc / widget / wave-3a / wave-4a defaults',
  );

  // Legacy autoHide migration & constructor compatibility.
  const legacyConstAutoHide = BarSettings(autoHide: true);
  _expect(
    legacyConstAutoHide.autoHide &&
        legacyConstAutoHide.barAutoHideMode == BarAutoHideMode.always,
    'const BarSettings(autoHide: true) maps to always',
  );
  final legacyJsonAutoHide = BarSettings.fromJson(<String, dynamic>{
    'autoHide': true,
  });
  _expect(
    legacyJsonAutoHide.autoHide &&
        legacyJsonAutoHide.barAutoHideMode == BarAutoHideMode.always,
    'fromJson autoHide: true migrates to always',
  );
  final dodgeMode = BarSettings.fromJson(<String, dynamic>{
    'barAutoHideMode': 'dodgeActive',
    'autoHide': false,
  });
  _expect(
    dodgeMode.barAutoHideMode == BarAutoHideMode.dodgeActive &&
        dodgeMode.autoHide,
    'explicit barAutoHideMode takes precedence and updates autoHide getter',
  );
  _expect(
    !dodgeMode.copyWith(autoHide: false).autoHide &&
        dodgeMode.copyWith(autoHide: false).barAutoHideMode ==
            BarAutoHideMode.never,
    'copyWith(autoHide: false) disables auto-hide mode',
  );

  _expect(
    BarTrayFold.parse('popover') == BarTrayFold.popover &&
        BarTrayFold.parse('floatingBar') == BarTrayFold.floatingBar &&
        BarTrayFold.parse('controlCenter') == BarTrayFold.controlCenter &&
        BarTrayFold.parse('hover') == BarTrayFold.hover &&
        BarTrayFold.parse('nonsense') == BarTrayFold.inline,
    'tray fold parsing and fallback',
  );
  _expect(
    BarWorkspacePreviewMode.parse('focusedSpace') ==
            BarWorkspacePreviewMode.focusedSpace &&
        BarWorkspacePreviewMode.parse('tooltip') ==
            BarWorkspacePreviewMode.tooltip &&
        BarWorkspacePreviewMode.parse('bad') ==
            BarWorkspacePreviewMode.overview,
    'workspace preview mode parsing',
  );
  _expect(
    BarOverviewWindowTitles.parse('always') ==
            BarOverviewWindowTitles.always &&
        BarOverviewWindowTitles.parse('never') ==
            BarOverviewWindowTitles.never &&
        BarOverviewWindowTitles.parse('bad') == BarOverviewWindowTitles.hover,
    'overview window titles parsing',
  );
  _expect(
    BarOverviewCardSize.parse('compact') == BarOverviewCardSize.compact &&
        BarOverviewCardSize.parse('large') == BarOverviewCardSize.large &&
        BarOverviewCardSize.parse('bad') == BarOverviewCardSize.standard,
    'overview card size parsing',
  );
  _expect(
    BarAutoHideMode.parse('dodgeMaximized') == BarAutoHideMode.dodgeMaximized &&
        BarAutoHideMode.parse('dodgeAll') == BarAutoHideMode.dodgeAll &&
        BarAutoHideMode.parse('bad') == BarAutoHideMode.never,
    'auto-hide mode parsing',
  );
  _expect(
    BarIslandScrollAction.parse('brightness') ==
            BarIslandScrollAction.brightness &&
        BarIslandScrollAction.parse('track') == BarIslandScrollAction.track &&
        BarIslandScrollAction.parse('none') == BarIslandScrollAction.none &&
        BarIslandScrollAction.parse('bad') == BarIslandScrollAction.volume,
    'island scroll action parsing',
  );

  final partAll = partitionTrayIds(
    const <String>['a', 'b', 'c'],
    settings: const BarSettings(collapseItems: true, trayNever: <String>['c']),
    resolveKey: (id) => id,
  );
  _expect(
    partAll.visible.isEmpty &&
        partAll.folded.length == 2 &&
        !partAll.folded.contains('c'),
    'collapseItems folds all non-never icons when none set to hidden',
  );
  final partMixed = partitionTrayIds(
    const <String>['a', 'b', 'c'],
    settings: const BarSettings(
      collapseItems: true,
      trayHidden: <String>['b'],
      trayNever: <String>['c'],
    ),
    resolveKey: (id) => id,
  );
  _expect(
    partMixed.visible.isEmpty &&
        partMixed.folded.length == 2 &&
        partMixed.folded.contains('a') &&
        partMixed.folded.contains('b') &&
        !partMixed.folded.contains('c'),
    'collapseItems folds all non-never icons even when trayHidden is set',
  );
  final partHiddenOnly = partitionTrayIds(
    const <String>['a', 'b', 'c'],
    settings: const BarSettings(
      collapseItems: false,
      trayHidden: <String>['b'],
      trayNever: <String>['c'],
    ),
    resolveKey: (id) => id,
  );
  _expect(
    partHiddenOnly.visible.single == 'a' && partHiddenOnly.folded.single == 'b',
    'explicit trayHidden keeps other icons visible when collapseItems is off',
  );

  // Every value that comes from outside is clamped on the way in, so a hand
  // edit or an older build cannot put the bar in a state the UI cannot draw.
  _expect(
    BarSettings.fromJson(<String, dynamic>{'groundOpacity': 3}).groundOpacity ==
        1,
    'opacity ceiling',
  );
  _expect(
    BarSettings.fromJson(<String, dynamic>{'groundOpacity': -1})
            .groundOpacity ==
        0.05,
    'opacity floor',
  );
  _expect(
    BarSettings.fromJson(<String, dynamic>{'islandNoticeSeconds': 400})
            .islandNoticeSeconds ==
        12,
    'notice seconds ceiling',
  );
  _expect(
    BarSettings.fromJson(<String, dynamic>{}).islandFadeDelayMs == 600 &&
        BarSettings.fromJson(<String, dynamic>{}).islandLongPressMs == 280,
    'island timings default in an older save',
  );
  _expect(
    BarSettings.fromJson(<String, dynamic>{
              'islandFadeDelayMs': 5,
              'islandLongPressMs': 9000,
            }).islandFadeDelayMs ==
            200 &&
        BarSettings.fromJson(<String, dynamic>{
              'islandFadeDelayMs': 5,
              'islandLongPressMs': 9000,
            }).islandLongPressMs ==
            600,
    'island timings stay in range',
  );

  // Clamping of all newly added bounded settings (both fromJson and copyWith).
  final clampedLow = BarSettings.fromJson(<String, dynamic>{
    'workspacePreviewDelayMs': -10,
    'workspacePreviewLeaveGraceMs': 5,
    'overviewLiveLimit': -2,
    'barRevealDelayMs': -5,
    'barHideDelayMs': 10,
    'windowTitleMaxWidth': 10,
    'statusScrollVolumeStep': 0.0,
    'statusScrollBrightnessStep': -1.0,
    'clipboardLimit': 1,
    'islandHoverIntentMs': -5,
    'islandLeaveGraceMs': 2,
    'islandHudHoldMs': 10,
    'islandStatusHoldMs': 20,
    'islandScrollStep': 0.0,
    'ncWidgetColumns': 0,
    'barTooltipDelayMs': -5,
  });
  _expect(
    clampedLow.workspacePreviewDelayMs == 0 &&
        clampedLow.workspacePreviewLeaveGraceMs == 50 &&
        clampedLow.overviewLiveLimit == 0 &&
        clampedLow.barRevealDelayMs == 0 &&
        clampedLow.barHideDelayMs == 100 &&
        clampedLow.windowTitleMaxWidth == 80.0 &&
        clampedLow.statusScrollVolumeStep == 0.01 &&
        clampedLow.statusScrollBrightnessStep == 0.01 &&
        clampedLow.clipboardLimit == 5 &&
        clampedLow.islandHoverIntentMs == 0 &&
        clampedLow.islandLeaveGraceMs == 30 &&
        clampedLow.islandHudHoldMs == 500 &&
        clampedLow.islandStatusHoldMs == 500 &&
        clampedLow.islandScrollStep == 0.01 &&
        clampedLow.ncWidgetColumns == 1 &&
        clampedLow.barTooltipDelayMs == 0,
    'new settings floor clamping',
  );

  final clampedHigh = BarSettings.fromJson(<String, dynamic>{
    'workspacePreviewDelayMs': 9999,
    'workspacePreviewLeaveGraceMs': 9999,
    'overviewLiveLimit': 99,
    'barRevealDelayMs': 9999,
    'barHideDelayMs': 9999,
    'windowTitleMaxWidth': 999,
    'statusScrollVolumeStep': 2.0,
    'statusScrollBrightnessStep': 2.0,
    'clipboardLimit': 500,
    'islandHoverIntentMs': 9999,
    'islandLeaveGraceMs': 9999,
    'islandHudHoldMs': 99999,
    'islandStatusHoldMs': 99999,
    'islandScrollStep': 1.0,
    'ncWidgetColumns': 9,
    'barTooltipDelayMs': 5000,
  });
  _expect(
    clampedHigh.workspacePreviewDelayMs == 1500 &&
        clampedHigh.workspacePreviewLeaveGraceMs == 1000 &&
        clampedHigh.overviewLiveLimit == 8 &&
        clampedHigh.barRevealDelayMs == 1000 &&
        clampedHigh.barHideDelayMs == 4000 &&
        clampedHigh.windowTitleMaxWidth == 500.0 &&
        clampedHigh.statusScrollVolumeStep == 0.25 &&
        clampedHigh.statusScrollBrightnessStep == 0.25 &&
        clampedHigh.clipboardLimit == 100 &&
        clampedHigh.islandHoverIntentMs == 800 &&
        clampedHigh.islandLeaveGraceMs == 600 &&
        clampedHigh.islandHudHoldMs == 6000 &&
        clampedHigh.islandStatusHoldMs == 8000 &&
        clampedHigh.islandScrollStep == 0.25 &&
        clampedHigh.ncWidgetColumns == 3 &&
        clampedHigh.barTooltipDelayMs == 2000,
    'new settings ceiling clamping',
  );

  _expect(
    defaults.copyWith(overviewLiveLimit: 0).overviewLiveLimit == 0 &&
        defaults.copyWith(overviewLiveLimit: 9).overviewLiveLimit == 8 &&
        defaults.copyWith(barTooltipDelayMs: -1).barTooltipDelayMs == 0 &&
        defaults.copyWith(barTooltipDelayMs: 9999).barTooltipDelayMs == 2000,
    'copyWith clamps overviewLiveLimit 0..8 and barTooltipDelayMs 0..2000',
  );

  // barTooltipEnabled / tooltips sync.
  _expect(
    !defaults.copyWith(tooltips: false).barTooltipEnabled &&
        !defaults.copyWith(barTooltipEnabled: false).tooltips &&
        !BarSettings.fromJson(<String, dynamic>{'tooltips': false})
            .barTooltipEnabled,
    'barTooltipEnabled stays synced with legacy tooltips flag',
  );

  // Custom bar module & quick action helpers.
  final withMods = defaults
      .withCustomBarModule(<String, Object?>{
        'id': 'weather_pill',
        'label': 'Weather',
        'command': 'curl -s wttr.in?format=1',
      })
      .withCustomBarModule(<String, Object?>{
        'id': 'custom.weather_pill',
        'label': 'Weather Updated',
        'command': 'echo 24C',
      })
      .withQuickActionCustom(<String, Object?>{
        'id': 'qa_term',
        'label': 'Terminal',
        'iconName': 'terminal',
        'command': 'foot',
      });
  _expect(
    withMods.customBarModules.length == 1 &&
        withMods.customBarModule('weather_pill')?['label'] ==
            'Weather Updated' &&
        withMods.withoutCustomBarModule('custom.weather_pill')
            .customBarModules
            .isEmpty &&
        withMods.quickActionsCustom.length == 1 &&
        withMods.withoutQuickActionCustom('qa_term')
            .quickActionsCustom
            .isEmpty,
    'custom bar module and quick action helpers work',
  );

  final timings = <String, dynamic>{};
  const BarSettings(
    islandFadeDelayMs: 900,
    islandLongPressMs: 400,
  ).writeJson(timings);
  _expect(
    BarSettings.fromJson(timings).islandFadeDwell ==
            const Duration(milliseconds: 900) &&
        BarSettings.fromJson(timings).islandLongPress ==
            const Duration(milliseconds: 400),
    'island timings round trip',
  );
  _expect(
    BarSettings.fromJson(<String, dynamic>{'autoHideDelayMs': -5})
            .autoHideDelayMs ==
        barAutoHideDelayMin,
    'auto hide delay floor',
  );
  _expect(
    BarSettings.fromJson(<String, dynamic>{'layout': 'nonsense'}).layout ==
        BarLayout.attached,
    'unknown layout falls back',
  );

  // Workspace indicator style & legacy workspaceStyle sync.
  _expect(
    BarSettings.fromJson(<String, dynamic>{'workspaceStyle': 'numbers'})
            .workspaceIndicatorStyle ==
        WorkspaceLabelStyle.numbers,
    'legacy workspaceStyle numbers migrates indicator style',
  );
  final roman = defaults.copyWith(
    workspaceIndicatorStyle: WorkspaceLabelStyle.roman,
  );
  _expect(
    roman.workspaceIndicatorStyle == WorkspaceLabelStyle.roman &&
        roman.workspaceStyle == BarWorkspaceStyle.numbers,
    'indicator style roman keeps workspaceStyle non-dots',
  );

  final root = _scratchRoot();
  final directory = Directory(
    '${root.path}/topbar-settings-${DateTime.now().microsecondsSinceEpoch}',
  )..createSync(recursive: true);
  try {
    final file = File('${directory.path}/denial_topbar.json');
    final store = BarPreferencesStore(file);

    // Unknown keys survive a write so an older build cannot erase a setting
    // that a newer one added.
    file.writeAsStringSync(
      jsonEncode(<String, dynamic>{'futureKey': 42, 'layout': 'floating'}),
    );
    final loaded = await store.read();
    _expect(loaded.layout == BarLayout.floating, 'read floating layout');
    final settings = loaded.copyWith(
      ground: BarGround.glass,
      workspacePlacement: BarWorkspacePlacement.trailing,
      showBatteryPercent: true,
      showVolume: false,
    );
    await store.write(settings);

    final written = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    _expect(written['futureKey'] == 42, 'unknown key preserved');
    _expect(written['layout'] == 'floating', 'round-trip layout');
    _expect(written['ground'] == 'glass', 'round-trip ground');
    _expect(
      written['workspacePlacement'] == 'trailing',
      'round-trip workspace placement',
    );
    _expect(
      written['showBatteryPercent'] == true,
      'round-trip battery percent',
    );
    _expect(written['showVolume'] == false, 'round-trip volume item');

    final reread = await BarPreferencesStore(file).read();
    _expect(reread.ground == BarGround.glass, 'read back ground');
    _expect(reread.islandEnabled, 'read back island');
    _expect(!reread.showVolume, 'read back volume item');
    _expect(
      reread.workspacePlacement == BarWorkspacePlacement.trailing,
      'read back workspace placement',
    );
    _expect(reread.islandSplit && reread.islandHome, 'new island defaults');
    _expect(reread.trayHidden.isEmpty && reread.showMic, 'new item defaults');
    await BarPreferencesStore(file).write(
      reread
          .copyWith(
            islandHome: false,
            islandHoverFade: true,
            islandCursorAbsorb: false,
            activityTimer: false,
            collapseItems: true,
            trayFold: BarTrayFold.controlCenter,
            overviewShowMinimised: false,
            overviewMiddleClickCloses: false,
            overviewLiveCurrentWorkspace: false,
            overviewLiveOtherWorkspaces: false,
            overviewLiveLimit: 8,
            overviewCloseOnSwitch: false,
            overviewShowWindowTitles: BarOverviewWindowTitles.always,
            overviewCardSize: BarOverviewCardSize.large,
            overviewShowWallpaper: false,
            workspacePreviewDelayMs: 480,
            workspacePreviewHoverClose: false,
            workspacePreviewLeaveGraceMs: 350,
            workspacePreviewMode: BarWorkspacePreviewMode.tooltip,
            workspaceTapActiveOpensOverview: false,
            workspaceScrollWrap: false,
            workspaceScrollReverse: true,
            workspaceShowEmpty: false,
            workspaceIndicatorStyle: WorkspaceLabelStyle.kanji,
            workspaceShowWindowDots: false,
            barAutoHideMode: BarAutoHideMode.dodgeMaximized,
            barRevealDelayMs: 250,
            barHideDelayMs: 1200,
            clockFormat24h: false,
            clockShowSeconds: true,
            clockShowWeekday: false,
            clockShowDate: false,
            clockCustomFormat: 'HH:mm:ss',
            windowTitleMaxWidth: 340,
            windowTitleShowIcon: false,
            vitalsMetrics: const <String>['cpu', 'gpu', 'net'],
            vitalsShowIcons: false,
            statusScrollVolumeStep: 0.1,
            statusScrollBrightnessStep: 0.08,
            keyboardAlwaysShow: true,
            bellShowUnreadCount: false,
            clipboardLimit: 50,
            islandHoverIntentMs: 240,
            islandLeaveGraceMs: 180,
            islandHudHoldMs: 3000,
            islandStatusHoldMs: 4000,
            islandScrollAction: BarIslandScrollAction.track,
            islandScrollStep: 0.1,
            islandLyricsEnabled: false,
            islandOnlineLyrics: true,
            islandNotchLabel: 'Denial',
            ccCustomTiles: const <Map<String, Object?>>[
              <String, Object?>{
                'id': 'custom.term',
                'label': 'Terminal',
                'command': 'foot',
              },
            ],
            ncWidgetColumns: 3,
            ncShowDndToggle: false,
            trayHidden: const <String>['nm-applet'],
            trayNever: const <String>['magpie'],
            trayShown: const <String>{'status.wifi'},
            trayAlwaysHidden: const <String>{'obs'},
            trayOrder: const <String>['obs', 'nm-applet', 'status.wifi'],
            trayShowDivider: true,
            trayHighlightHidden: true,
            trayInlineHoverExpand: true,
            trayExpandOnScroll: false,
            trayAutoRehideOnOutsideClick: false,
            trayCollapseBuiltinStatus: true,
            ccOpenMotion: BarCcOpenMotion.softBloom,
            tileSizes: const <String>['cc.wifi:1x1'],
            barTooltipEnabled: false,
            barTooltipDelayMs: 950,
            barShowAppIcon: true,
            barCompactMode: true,
          )
          .withCustomBarModule(<String, Object?>{
            'id': 'custom.uptime',
            'label': 'Uptime',
            'command': 'uptime -p',
            'intervalSeconds': 30,
          })
          .withQuickActionCustom(<String, Object?>{
            'id': 'qa_files',
            'label': 'Files',
            'iconName': 'folder',
            'command': 'nautilus',
          })
          .withWorkspaceName(1, 'Code')
          .withWorkspaceName(2, 'Web')
          .withWidgetOption('weather', 'city', 'Tokyo')
          .withPartOption(BarPart.clock, 'showSeconds', true),
    );
    final again = await BarPreferencesStore(file).read();
    _expect(
      !again.islandHome &&
          !again.activityTimer &&
          again.islandHoverFade &&
          !again.islandCursorAbsorb &&
          again.islandHoverIntentMs == 240 &&
          again.islandLeaveGraceMs == 180 &&
          again.islandHudHoldMs == 3000 &&
          again.islandStatusHoldMs == 4000 &&
          again.islandScrollAction == BarIslandScrollAction.track &&
          again.islandScrollStep == 0.1 &&
          !again.islandLyricsEnabled &&
          again.islandOnlineLyrics &&
          again.islandNotchLabel == 'Denial',
      'island settings persist',
    );
    _expect(
      !again.overviewShowMinimised &&
          !again.overviewMiddleClickCloses &&
          !again.overviewLiveCurrentWorkspace &&
          !again.overviewLiveOtherWorkspaces &&
          again.overviewLiveLimit == 8 &&
          !again.overviewCloseOnSwitch &&
          again.overviewShowWindowTitles == BarOverviewWindowTitles.always &&
          again.overviewCardSize == BarOverviewCardSize.large &&
          !again.overviewShowWallpaper,
      'overview settings persist',
    );
    _expect(
      again.workspacePreviewDelayMs == 480 &&
          !again.workspacePreviewHoverClose &&
          again.workspacePreviewLeaveGraceMs == 350 &&
          again.workspacePreviewMode == BarWorkspacePreviewMode.tooltip &&
          !again.workspaceTapActiveOpensOverview &&
          !again.workspaceScrollWrap &&
          again.workspaceScrollReverse &&
          !again.workspaceShowEmpty &&
          again.workspaceIndicatorStyle == WorkspaceLabelStyle.kanji &&
          !again.workspaceShowWindowDots &&
          again.workspaceName(1) == 'Code' &&
          again.workspaceName(2) == 'Web',
      'workspace settings persist',
    );
    _expect(
      again.barAutoHideMode == BarAutoHideMode.dodgeMaximized &&
          again.autoHide &&
          again.barRevealDelayMs == 250 &&
          again.barHideDelayMs == 1200 &&
          !again.clockFormat24h &&
          again.clockShowSeconds &&
          !again.clockShowWeekday &&
          !again.clockWeekday &&
          !again.clockShowDate &&
          !again.showClockDate &&
          again.clockCustomFormat == 'HH:mm:ss' &&
          again.windowTitleMaxWidth == 340 &&
          !again.windowTitleShowIcon &&
          again.vitalsMetrics.join(',') == 'cpu,gpu,net' &&
          !again.vitalsShowIcons &&
          again.statusScrollVolumeStep == 0.1 &&
          again.statusScrollBrightnessStep == 0.08 &&
          again.keyboardAlwaysShow &&
          !again.bellShowUnreadCount &&
          again.clipboardLimit == 50,
      'bar behavior settings persist',
    );
    _expect(
      again.ccCustomTiles.length == 1 &&
          again.ccCustomTiles.single['command'] == 'foot' &&
          again.customBarModules.length == 1 &&
          again.customBarModule('custom.uptime')?['command'] == 'uptime -p' &&
          again.quickActionsCustom.length == 1 &&
          again.quickActionsCustom.single['command'] == 'nautilus' &&
          !again.barTooltipEnabled &&
          !again.tooltips &&
          again.barTooltipDelayMs == 950 &&
          again.barShowAppIcon &&
          again.barCompactMode &&
          again.ncWidgetColumns == 3 &&
          !again.ncShowDndToggle &&
          again.widgetOptionsFor('weather')['city'] == 'Tokyo' &&
          again.partOptionsFor(BarPart.clock)['showSeconds'] == true,
      'cc / nc / widget / part / wave-3a options persist',
    );
    _expect(
      again.trayFold == BarTrayFold.controlCenter &&
          again.trayHidden.single == 'nm-applet' &&
          again.trayNever.single == 'magpie' &&
          again.trayShown.single == 'status.wifi' &&
          again.trayAlwaysHidden.single == 'obs' &&
          again.trayOrder.join(',') == 'obs,nm-applet,status.wifi' &&
          again.trayShowDivider &&
          again.trayHighlightHidden &&
          again.trayInlineHoverExpand &&
          !again.trayExpandOnScroll &&
          !again.trayAutoRehideOnOutsideClick &&
          again.trayCollapseBuiltinStatus &&
          again.ccOpenMotion == BarCcOpenMotion.softBloom &&
          again.tileSizes.single == 'cc.wifi:1x1',
      'tray sections, collapse rules, and tile sizes persist',
    );

    // Full portable bundle export / import round-trip.
    final customWidgetDefs = <Map<String, Object?>>[
      <String, Object?>{
        'id': 'custom.disk_io',
        'title': 'Disk IO',
        'kind': 'command',
        'command': 'iostat',
      },
    ];
    final bundle = jsonDecode(
      jsonEncode(again.exportBundle(customWidgets: customWidgetDefs)),
    ) as Map<String, dynamic>;
    for (final requiredKey in const <String>[
      'controls',
      'widgets',
      'tileSizes',
      'customWidgets',
      'ccCustomTiles',
      'customBarModules',
      'partOptions',
      'widgetOptions',
      'workspaceNames',
      'quickActionsCustom',
    ]) {
      _expect(bundle.containsKey(requiredKey), 'bundle carries $requiredKey');
    }
    final imported = BarSettings.fromBundle(bundle);
    final importedCustomWidgets = BarSettings.bundleCustomWidgets(bundle);
    _expect(
      imported.controls.join(',') == again.controls.join(',') &&
          imported.widgets.join(',') == again.widgets.join(',') &&
          imported.tileSizes.single == 'cc.wifi:1x1' &&
          importedCustomWidgets.length == 1 &&
          importedCustomWidgets.single['id'] == 'custom.disk_io' &&
          imported.ccCustomTiles.single['id'] == 'custom.term' &&
          imported.customBarModule('custom.uptime')?['label'] == 'Uptime' &&
          imported.partOptionsFor(BarPart.clock)['showSeconds'] == true &&
          imported.widgetOptionsFor('weather')['city'] == 'Tokyo' &&
          imported.workspaceName(1) == 'Code' &&
          imported.quickActionsCustom.single['id'] == 'qa_files' &&
          !imported.barTooltipEnabled &&
          imported.barTooltipDelayMs == 950 &&
          imported.barShowAppIcon &&
          imported.barCompactMode &&
          imported.trayFold == BarTrayFold.controlCenter &&
          imported.trayShown.single == 'status.wifi' &&
          imported.trayAlwaysHidden.single == 'obs' &&
          imported.trayOrder.join(',') == 'obs,nm-applet,status.wifi' &&
          imported.trayShowDivider &&
          imported.trayHighlightHidden &&
          imported.trayInlineHoverExpand &&
          !imported.trayExpandOnScroll &&
          !imported.trayAutoRehideOnOutsideClick &&
          imported.trayCollapseBuiltinStatus &&
          imported.ccOpenMotion == BarCcOpenMotion.softBloom,
      'exportBundle / fromBundle round-trips losslessly',
    );

    // Clearing optional string fields via copyWith(..., null) persists removal.
    final cleared = again.copyWith(
      clockCustomFormat: null,
      islandNotchLabel: null,
    );
    await BarPreferencesStore(file).write(cleared);
    final rereadCleared = await BarPreferencesStore(file).read();
    _expect(
      rereadCleared.clockCustomFormat == null &&
          rereadCleared.islandNotchLabel == null,
      'optional strings clear cleanly',
    );

    // Bar gestures, system menu, status scroll, and About dialog persistence + clamping.
    _expect(
      defaults.barStatusScrollActions &&
          defaults.systemMenuIcon == 'auto' &&
          defaults.systemMenuIconPath.isEmpty &&
          !defaults.systemMenuIconColorful &&
          defaults.systemMenuShowShellSettings &&
          !defaults.systemMenuShowWallpaper &&
          !defaults.systemMenuShowCaffeine &&
          !defaults.systemMenuShowShortcuts &&
          defaults.aboutImagePath.isEmpty &&
          defaults.aboutImageFit == 'contain' &&
          defaults.aboutImageHeight == BarMetric.aboutImageHeight &&
          defaults.aboutImageRadius == BarMetric.aboutImageRadius &&
          defaults.aboutFields.join(',') == defaultAboutFields.join(',') &&
          defaults.barEmptyDoubleClickAction == BarEmptyClickAction.none &&
          defaults.barEmptyMiddleClickAction == BarEmptyClickAction.none &&
          defaults.barEmptyScrollAction == BarEmptyScrollAction.none,
      'about, system menu, and gesture defaults',
    );
    final customized = defaults.copyWith(
      barStatusScrollActions: false,
      systemMenuIcon: 'apple',
      systemMenuIconPath: '  /tmp/my-logo.png  ',
      systemMenuIconColorful: true,
      systemMenuShowShellSettings: false,
      systemMenuShowWallpaper: true,
      systemMenuShowCaffeine: true,
      systemMenuShowShortcuts: true,
      aboutImagePath: '  /tmp/custom-device.png  ',
      aboutImageFit: 'cover',
      aboutImageHeight: 999,
      aboutImageRadius: -12,
      aboutFields: const <String>['chip', 'bogusField', 'os', 'chip'],
      barEmptyDoubleClickAction: BarEmptyClickAction.overview,
      barEmptyMiddleClickAction: BarEmptyClickAction.toggleTrayFold,
      barEmptyScrollAction: BarEmptyScrollAction.switchWorkspace,
    );
    _expect(
      !customized.barStatusScrollActions &&
          customized.systemMenuIcon == 'apple' &&
          customized.systemMenuIconPath == '/tmp/my-logo.png' &&
          customized.systemMenuIconColorful &&
          defaults.copyWith(systemMenuIcon: 'invalid-icon').systemMenuIcon ==
              'auto' &&
          !customized.systemMenuShowShellSettings &&
          customized.systemMenuShowWallpaper &&
          customized.systemMenuShowCaffeine &&
          customized.systemMenuShowShortcuts &&
          customized.aboutImagePath == '/tmp/custom-device.png' &&
          customized.aboutImageFit == 'cover' &&
          customized.aboutImageHeight == BarMetric.aboutImageHeightMax &&
          customized.aboutImageRadius == BarMetric.aboutImageRadiusMin &&
          customized.aboutFields.join(',') == 'chip,os' &&
          BarEmptyClickAction.parse('commandPalette') ==
              BarEmptyClickAction.none,
      'about clamping, field sanitization, and removed commandPalette fallback',
    );
    await BarPreferencesStore(file).write(customized);
    final rereadCustom = await BarPreferencesStore(file).read();
    _expect(
      !rereadCustom.barStatusScrollActions &&
          rereadCustom.systemMenuIcon == 'apple' &&
          rereadCustom.systemMenuIconPath == '/tmp/my-logo.png' &&
          rereadCustom.systemMenuIconColorful &&
          !rereadCustom.systemMenuShowShellSettings &&
          rereadCustom.systemMenuShowWallpaper &&
          rereadCustom.systemMenuShowCaffeine &&
          rereadCustom.systemMenuShowShortcuts &&
          rereadCustom.aboutImagePath == '/tmp/custom-device.png' &&
          rereadCustom.aboutImageFit == 'cover' &&
          rereadCustom.aboutImageHeight == BarMetric.aboutImageHeightMax &&
          rereadCustom.aboutImageRadius == BarMetric.aboutImageRadiusMin &&
          rereadCustom.aboutFields.join(',') == 'chip,os' &&
          rereadCustom.barEmptyDoubleClickAction ==
              BarEmptyClickAction.overview &&
          rereadCustom.barEmptyMiddleClickAction ==
              BarEmptyClickAction.toggleTrayFold &&
          rereadCustom.barEmptyScrollAction ==
              BarEmptyScrollAction.switchWorkspace,
      'about, system menu, and gestures round-trip',
    );

    _expect(
      !defaults.popoverNetworkDetails,
      'popoverNetworkDetails defaults to false for clean macOS popover rows',
    );
    final customDetails = defaults.copyWith(popoverNetworkDetails: true);
    await BarPreferencesStore(file).write(customDetails);
    _expect(
      (await BarPreferencesStore(file).read()).popoverNetworkDetails == true,
      'popoverNetworkDetails round-trips true',
    );
    _expect(
      !defaults.islandCompactLyrics,
      'islandCompactLyrics defaults to false to preserve compact media layout',
    );
    final withCompactLyrics = defaults.copyWith(islandCompactLyrics: true);
    await BarPreferencesStore(file).write(withCompactLyrics);
    _expect(
      (await BarPreferencesStore(file).read()).islandCompactLyrics == true,
      'islandCompactLyrics round-trips true',
    );

    final customTray = defaults.copyWith(
      trayEnableAlwaysHidden: false,
      trayDragModifier: BarTrayDragModifier.superKey,
      trayShowAllOnDrag: false,
      trayModClickAlwaysHidden: false,
      trayDoubleClickAlwaysHidden: false,
      trayHoverDelayMs: 450,
      trayDividerStyle: BarTrayDividerStyle.dot,
      trayRehideStrategy: BarTrayRehideStrategy.focusedApp,
      trayTempShowSeconds: 14,
      trayFloatingLocation: BarTrayFloatingLocation.mousePointer,
      trayItemSpacingOffset: 3,
      trayHideAppMenusWhenCrowded: true,
      traySurfaceAttentionItems: true,
      barEmptyDoubleClickAction: BarEmptyClickAction.toggleTrayAlwaysHidden,
      barEmptyMiddleClickAction: BarEmptyClickAction.searchTrayItems,
    );
    await BarPreferencesStore(file).write(customTray);
    final rereadTray = await BarPreferencesStore(file).read();
    _expect(
      rereadTray.trayEnableAlwaysHidden == false &&
          rereadTray.trayDragModifier == BarTrayDragModifier.superKey &&
          rereadTray.trayShowAllOnDrag == false &&
          rereadTray.trayModClickAlwaysHidden == false &&
          rereadTray.trayDoubleClickAlwaysHidden == false &&
          rereadTray.trayHoverDelayMs == 450 &&
          rereadTray.trayDividerStyle == BarTrayDividerStyle.dot &&
          rereadTray.trayRehideStrategy == BarTrayRehideStrategy.focusedApp &&
          rereadTray.trayTempShowSeconds == 14 &&
          rereadTray.trayFloatingLocation ==
              BarTrayFloatingLocation.mousePointer &&
          rereadTray.trayItemSpacingOffset == 3.0 &&
          rereadTray.trayHideAppMenusWhenCrowded == true &&
          rereadTray.traySurfaceAttentionItems == true &&
          rereadTray.barEmptyDoubleClickAction ==
              BarEmptyClickAction.toggleTrayAlwaysHidden &&
          rereadTray.barEmptyMiddleClickAction ==
              BarEmptyClickAction.searchTrayItems,
      'tray Ice/Thaw customization fields round-trip',
    );

    // Widget Peek mode & built-in status visibility modes.
    _expect(BarSettings.defaults.widgetPeek == false, 'widgetPeek defaults off');
    final peekSettings = BarSettings.defaults.copyWith(widgetPeek: true);
    await BarPreferencesStore(file).write(peekSettings);
    final rereadPeek = await BarPreferencesStore(file).read();
    _expect(rereadPeek.widgetPeek == true, 'widgetPeek round-trips');
    final hiddenWifi = rereadPeek.withStatusItemVisible('wifi', false);
    _expect(hiddenWifi.showWifi == false, 'withStatusItemVisible hides wifi');

    _expect(
      BarSettings.defaults.volumeVisibility == BarStatusVisibility.always &&
          BarSettings.defaults.keyboardVisibility ==
              BarStatusVisibility.whenActive &&
          BarSettings.defaults.mediaVisibility == BarStatusVisibility.always,
      'dynamic built-in status visibility defaults',
    );
    final dynVis = BarSettings.defaults
        .withVolumeVisibility(BarStatusVisibility.whenActive)
        .withKeyboardVisibility(BarStatusVisibility.always)
        .withMediaVisibility(BarStatusVisibility.whenActive);
    _expect(
      dynVis.showVolume &&
          dynVis.volumeVisibility == BarStatusVisibility.whenActive &&
          dynVis.showKeyboard &&
          dynVis.keyboardAlwaysShow &&
          dynVis.keyboardVisibility == BarStatusVisibility.always &&
          dynVis.mediaVisibility == BarStatusVisibility.whenActive,
      'dynamic built-in visibility helpers stay synced with legacy bools',
    );
    await BarPreferencesStore(file).write(dynVis);
    final rereadDyn = await BarPreferencesStore(file).read();
    _expect(
      rereadDyn.volumeVisibility == BarStatusVisibility.whenActive &&
          rereadDyn.keyboardVisibility == BarStatusVisibility.always &&
          rereadDyn.mediaVisibility == BarStatusVisibility.whenActive,
      'dynamic built-in status visibility round-trips',
    );
    final legacySoundOff = BarSettings.fromJson(<String, dynamic>{
      'showVolume': false,
    });
    _expect(
      legacySoundOff.volumeVisibility == BarStatusVisibility.never &&
          !legacySoundOff.showVolume,
      'legacy showVolume: false migrates to volumeVisibility.never',
    );
    _expect(
      !barHudShouldRouteToTopRight(islandInBar: true, activityEnabled: true) &&
          barHudShouldRouteToTopRight(
            islandInBar: false,
            activityEnabled: true,
          ) &&
          !barHudShouldRouteToTopRight(
            islandInBar: false,
            activityEnabled: false,
          ) &&
          !barHudShouldRouteToTopRight(
            islandInBar: false,
            activityEnabled: true,
            panelCoversHud: true,
          ),
      'top-right Tahoe HUD activates only when Dynamic Island is off and not covered',
    );

    stdout.writeln('All top bar settings tests passed.');
  } finally {
    directory.deleteSync(recursive: true);
  }
}

/// Scratch space in the system temp directory.
Directory _scratchRoot() => Directory.systemTemp;

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}
