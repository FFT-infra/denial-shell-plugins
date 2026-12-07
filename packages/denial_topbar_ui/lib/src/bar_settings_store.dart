part of 'bar_settings.dart';

extension BarSettingsWriter on BarSettings {
  void writeJson(Map<String, dynamic> json) {
    json['shape'] = shape.key;
    json['barSide'] = barSide.key;
    json['layout'] = layout.key;
    json['cap'] = cap.key;
    json['ground'] = ground.key;
    json['groundOpacity'] = groundOpacity;
    json['groundTint'] = groundTint.key;
    json['inkMode'] = inkMode.key;
    json['borderWidth'] = borderWidth;
    json['hairline'] = hairline;
    json['borderColour'] = borderColour.key;
    json['textScale'] = textScale;
    json['partGap'] = partGap;
    json['edgeMargin'] = edgeMargin;
    if (endInset == null) {
      json.remove('endInset');
    } else {
      json['endInset'] = endInset;
    }
    json['contentPadding'] = contentPadding;
    json['cornerRadius'] = cornerRadius;
    json['partPill'] = partPill.key;
    if (barHeight == null) {
      json.remove('barHeight');
    } else {
      json['barHeight'] = barHeight;
    }
    json['concaveEdge'] = concaveEdge;
    json['islandNotch'] = islandNotch;
    json['islandEnabled'] = islandEnabled;
    json['islandHoverPeek'] = islandHoverPeek;
    json['islandHoverFade'] = islandHoverFade;
    json['islandCursorAbsorb'] = islandCursorAbsorb;
    json['islandNoticeSeconds'] = islandNoticeSeconds;
    json['islandFadeDelayMs'] = islandFadeDelayMs;
    json['islandLongPressMs'] = islandLongPressMs;
    json['islandHoverIntentMs'] = islandHoverIntentMs;
    json['islandLeaveGraceMs'] = islandLeaveGraceMs;
    json['islandHudHoldMs'] = islandHudHoldMs;
    json['islandStatusHoldMs'] = islandStatusHoldMs;
    json['islandScrollAction'] = islandScrollAction.key;
    json['islandScrollStep'] = islandScrollStep;
    json['islandLyricsEnabled'] = islandLyricsEnabled;
    json['islandOnlineLyrics'] = islandOnlineLyrics;
    json['islandCompactLyrics'] = islandCompactLyrics;
    if (islandNotchLabel == null) {
      json.remove('islandNotchLabel');
    } else {
      json['islandNotchLabel'] = islandNotchLabel;
    }
    json['islandWidth'] = islandWidth;
    json['islandTimerSet'] = islandTimerSet;
    json['activityMedia'] = activityMedia;
    json['activityCharging'] = activityCharging;
    json['activityNotifications'] = activityNotifications;
    json['workspacePlacement'] = workspacePlacement.key;
    json['showSystemMenu'] = showSystemMenu;
    json['showAppMenu'] = showAppMenu;
    json['showClockDate'] = showClockDate;
    json['clockShowDate'] = clockShowDate;
    json['showTray'] = showTray;
    json['showWifi'] = showWifi;
    json['showVolume'] = showVolume;
    json['volumeVisibility'] = volumeVisibility.key;
    if (mediaVisibility == BarStatusVisibility.always) {
      json.remove('mediaVisibility');
    } else {
      json['mediaVisibility'] = mediaVisibility.key;
    }
    json['focusVisibility'] = focusVisibility.key;
    json['displayVisibility'] = displayVisibility.key;
    json['showBattery'] = showBattery;
    json['showBatteryPercent'] = showBatteryPercent;
    json['showNotifications'] = showNotifications;
    json['showControlCenter'] = showControlCenter;
    json['showSettingsButton'] = showSettingsButton;
    json['barAutoHideMode'] = barAutoHideMode.key;
    json['autoHide'] = autoHide;
    json['autoHideDelayMs'] = autoHideDelayMs;
    json['barRevealDelayMs'] = barRevealDelayMs;
    json['barHideDelayMs'] = barHideDelayMs;
    json['recentsClearedAt'] = recentsClearedAt;
    json['trayColour'] = trayColour;
    json['mergedNotificationCenter'] = mergedNotificationCenter;
    json['collapseItems'] = collapseItems;
    json['collapseAutoSeconds'] = collapseAutoSeconds;
    json['trayFold'] = trayFold.key;
    json['trayShown'] = List<String>.of(trayShown);
    json['trayAlwaysHidden'] = List<String>.of(trayAlwaysHidden);
    json['trayOrder'] = List<String>.of(trayOrder);
    json['trayShowDivider'] = trayShowDivider;
    json['trayHighlightHidden'] = trayHighlightHidden;
    json['trayInlineHoverExpand'] = trayInlineHoverExpand;
    json['trayExpandOnScroll'] = trayExpandOnScroll;
    json['trayAutoRehideOnOutsideClick'] = trayAutoRehideOnOutsideClick;
    json['trayCollapseBuiltinStatus'] = trayCollapseBuiltinStatus;
    json['trayAutoHideByFreq'] = trayAutoHideByFreq;
    json['trayAutoHideThreshold'] = trayAutoHideThreshold;
    json['trayEnableAlwaysHidden'] = trayEnableAlwaysHidden;
    json['trayDragModifier'] = trayDragModifier.key;
    json['trayShowAllOnDrag'] = trayShowAllOnDrag;
    json['trayModClickAlwaysHidden'] = trayModClickAlwaysHidden;
    json['trayDoubleClickAlwaysHidden'] = trayDoubleClickAlwaysHidden;
    json['trayHoverDelayMs'] = trayHoverDelayMs;
    json['trayDividerStyle'] = trayDividerStyle.key;
    if (trayChevronStyle == null) {
      json.remove('trayChevronStyle');
    } else {
      json['trayChevronStyle'] = trayChevronStyle!.key;
    }
    json['trayRehideStrategy'] = trayRehideStrategy.key;
    json['trayTempShowSeconds'] = trayTempShowSeconds;
    json['trayFloatingLocation'] = trayFloatingLocation.key;
    json['trayItemSpacingOffset'] = trayItemSpacingOffset;
    json['trayHideAppMenusWhenCrowded'] = trayHideAppMenusWhenCrowded;
    json['traySurfaceAttentionItems'] = traySurfaceAttentionItems;
    if (!trayPopoutOnAttention) {
      json.remove('trayPopoutOnAttention');
    } else {
      json['trayPopoutOnAttention'] = true;
    }
    json['showBluetooth'] = showBluetooth;
    json['showKeyboard'] = showKeyboard;
    json['keyboardAlwaysShow'] = keyboardAlwaysShow;
    json['showSearch'] = showSearch;
    json['showClipboard'] = showClipboard;
    json['clipboardLimit'] = clipboardLimit;
    json['bellShowUnreadCount'] = bellShowUnreadCount;
    json['activityHud'] = activityHud;
    json['workspaceScroll'] = workspaceScroll;
    json['workspaceScrollWrap'] = workspaceScrollWrap;
    json['workspaceScrollReverse'] = workspaceScrollReverse;
    json['workspaceShowEmpty'] = workspaceShowEmpty;
    json['workspacePreview'] = workspacePreview;
    json['workspacePreviewDelayMs'] = workspacePreviewDelayMs;
    json['workspacePreviewHoverClose'] = workspacePreviewHoverClose;
    json['workspacePreviewLeaveGraceMs'] = workspacePreviewLeaveGraceMs;
    json['workspacePreviewMode'] = workspacePreviewMode.key;
    json['workspaceTapActiveOpensOverview'] = workspaceTapActiveOpensOverview;
    json['workspaceShowWindowDots'] = workspaceShowWindowDots;
    if (workspaceNames.isEmpty) {
      json.remove('workspaceNames');
    } else {
      json['workspaceNames'] = WorkspaceNames.toJson(workspaceNames);
    }
    json['overviewShowMinimised'] = overviewShowMinimised;
    json['overviewMiddleClickCloses'] = overviewMiddleClickCloses;
    json['overviewLiveCurrentWorkspace'] = overviewLiveCurrentWorkspace;
    json['overviewLiveOtherWorkspaces'] = overviewLiveOtherWorkspaces;
    json['overviewLiveLimit'] = overviewLiveLimit;
    json['overviewCloseOnSwitch'] = overviewCloseOnSwitch;
    json['overviewShowWindowTitles'] = overviewShowWindowTitles.key;
    json['overviewCardSize'] = overviewCardSize.key;
    json['overviewShowWallpaper'] = overviewShowWallpaper;
    json['overviewCardWidth'] = overviewCardWidth;
    json['clockWeekday'] = clockWeekday;
    json['clockShowWeekday'] = clockShowWeekday;
    json['clockFormat24h'] = clockFormat24h;
    json['clockShowSeconds'] = clockShowSeconds;
    if (clockCustomFormat == null) {
      json.remove('clockCustomFormat');
    } else {
      json['clockCustomFormat'] = clockCustomFormat;
    }
    json['windowTitleMaxWidth'] = windowTitleMaxWidth;
    json['windowTitleShowIcon'] = windowTitleShowIcon;
    json['vitalsMetrics'] = List<String>.of(vitalsMetrics);
    json['vitalsShowIcons'] = vitalsShowIcons;
    if (!widgetPeek) {
      json.remove('widgetPeek');
    } else {
      json['widgetPeek'] = true;
    }
    json['statusScrollVolumeStep'] = statusScrollVolumeStep;
    json['statusScrollBrightnessStep'] = statusScrollBrightnessStep;
    json['activityRecording'] = activityRecording;
    json['activityStatus'] = activityStatus;
    json['activityTimer'] = activityTimer;
    json['activityProgress'] = activityProgress;
    json['islandSplit'] = islandSplit;
    json['islandSwipe'] = islandSwipe;
    json['islandHome'] = islandHome;
    json['showRecording'] = showRecording;
    json['showMic'] = showMic;
    json['barTooltipEnabled'] = barTooltipEnabled;
    json['tooltips'] = tooltips;
    json['barTooltipDelayMs'] = barTooltipDelayMs;
    json['barShowAppIcon'] = barShowAppIcon;
    json['barCompactMode'] = barCompactMode;
    json['barStatusScrollActions'] = barStatusScrollActions;
    json['systemMenuIcon'] = systemMenuIcon;
    if (systemMenuIconPath.isEmpty) {
      json.remove('systemMenuIconPath');
    } else {
      json['systemMenuIconPath'] = systemMenuIconPath;
    }
    json['systemMenuIconColorful'] = systemMenuIconColorful;
    json['systemMenuShowShellSettings'] = systemMenuShowShellSettings;
    json['systemMenuShowWallpaper'] = systemMenuShowWallpaper;
    json['systemMenuShowCaffeine'] = systemMenuShowCaffeine;
    json['systemMenuShowShortcuts'] = systemMenuShowShortcuts;
    if (aboutImagePath.isEmpty) {
      json.remove('aboutImagePath');
    } else {
      json['aboutImagePath'] = aboutImagePath;
    }
    json['aboutImageFit'] = aboutImageFit;
    json['aboutImageHeight'] = aboutImageHeight;
    json['aboutImageRadius'] = aboutImageRadius;
    json['aboutFields'] = List<String>.of(aboutFields);
    json['barEmptyDoubleClickAction'] = barEmptyDoubleClickAction.key;
    json['barEmptyMiddleClickAction'] = barEmptyMiddleClickAction.key;
    json['barEmptyScrollAction'] = barEmptyScrollAction.key;
    json['recentPlaces'] = recentPlaces;
    json['trayHidden'] = trayHidden;
    json['trayNever'] = trayNever;
    json['tileSizes'] = tileSizes;
    json['controls'] = controls;
    json['widgets'] = widgets;
    json['statusOrder'] = statusOrder;
    json['workspaceStyle'] = workspaceStyle.name;
    json['workspaceIndicatorStyle'] = workspaceIndicatorStyle.key;
    json
      ..remove('ccCustomTiles')
      ..remove('customBarModules')
      ..remove('quickActionsCustom');
    json['ncWidgetColumns'] = ncWidgetColumns;
    json['ncShowDndToggle'] = ncShowDndToggle;
    json['ncShowFilterBar'] = ncShowFilterBar;
    if (ccShowPowerRow == null) {
      json.remove('ccShowPowerRow');
    } else {
      json['ccShowPowerRow'] = ccShowPowerRow;
    }
    json['ccSliderReading'] = ccSliderReading.key;
    json['ccDetailLayout'] = ccDetailLayout.key;
    json['ccGlassContrast'] = ccGlassContrast.key;
    if (ccOpenMotion == BarCcOpenMotion.dissolve) {
      json.remove('ccOpenMotion');
    } else {
      json['ccOpenMotion'] = ccOpenMotion.key;
    }
    if (popoverMotion == BarPopoverMotion.subtle) {
      json.remove('popoverMotion');
    } else {
      json['popoverMotion'] = popoverMotion.key;
    }
    json['popoverNetworkDetails'] = popoverNetworkDetails;
    if (widgetOptions.isEmpty) {
      json.remove('widgetOptions');
    } else {
      json['widgetOptions'] = <String, Map<String, Object?>>{
        for (final entry in widgetOptions.entries)
          entry.key: Map<String, Object?>.of(entry.value),
      };
    }
    final effPartOptions = effectivePartOptions;
    if (effPartOptions.isEmpty) {
      json.remove('partOptions');
    } else {
      json['partOptions'] = BarZones.partOptionsToJson(effPartOptions);
    }
    // A bar that was never arranged keeps no zones, so it goes on following
    // the settings above.
    final zones = explicitZones;
    if (zones == null) {
      json
        ..remove('start')
        ..remove('center')
        ..remove('end');
    } else {
      json['start'] = zones.start;
      json['center'] = zones.center;
      json['end'] = zones.end;
    }
  }
}

/// JSON file beside the dock's preferences. Unknown keys survive a write so an
/// older build cannot erase a newer setting.
class BarPreferencesStore {
  BarPreferencesStore(this.file) : _io = KitJsonFileStore(file);

  final File file;
  final KitJsonFileStore _io;

  static File defaultFile() {
    final resolved = KitJsonFileStore.pluginFile('denial_topbar.json');
    if (resolved == null) {
      throw const FileSystemException('No configuration directory');
    }
    return resolved;
  }

  Future<BarSettings> read() async {
    final raw = await _io.readAsync(strict: true);
    // One-shot silent migration of retired V1 custom entries into the single
    // canonical `kitModules` registry, then strip legacy keys from disk.
    final legacyBars = raw['customBarModules'];
    final legacyTiles = raw['ccCustomTiles'];
    final legacyActions = raw['quickActionsCustom'];
    final legacyWidgets = kitStore.read()['customWidgets'];
    final hasLegacy =
        (legacyBars is List && legacyBars.isNotEmpty) ||
        (legacyTiles is List && legacyTiles.isNotEmpty) ||
        (legacyActions is List && legacyActions.isNotEmpty) ||
        (legacyWidgets is List && legacyWidgets.isNotEmpty);
    if (hasLegacy) {
      kitModules.migrateLegacy(
        barModules: legacyBars is List ? legacyBars : const <Object?>[],
        ccTiles: legacyTiles is List ? legacyTiles : const <Object?>[],
        customWidgets: legacyWidgets is List ? legacyWidgets : const <Object?>[],
        quickActions: legacyActions is List ? legacyActions : const <Object?>[],
      );
      if (legacyWidgets is List) {
        kitStore.put('customWidgets', null);
      }
      raw
        ..remove('customBarModules')
        ..remove('ccCustomTiles')
        ..remove('quickActionsCustom');
      await _io.writeAsync(raw);
    }
    return BarSettings.fromJson(raw);
  }

  Future<void> write(BarSettings settings) async {
    final json = await _io.readAsync(strict: true);
    settings.writeJson(json);
    await _io.writeAsync(json);
  }
}
