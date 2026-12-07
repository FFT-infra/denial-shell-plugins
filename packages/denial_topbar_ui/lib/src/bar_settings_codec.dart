part of 'bar_settings.dart';

BarSettings _barSettingsFromJson(Map<String, dynamic> json) {
    bool flag(String key, bool fallback) =>
        json[key] is bool ? json[key] as bool : fallback;
    double within(String key, double min, double max, double fallback) {
      final value = json[key];
      if (value is! num || value.isNaN) return fallback;
      return value.toDouble().clamp(min, max);
    }

    int whole(String key, int min, int max, int fallback) {
      final value = json[key];
      if (value is! num || !value.isFinite) return fallback;
      return value.round().clamp(min, max);
    }

    String? optionalText(String key) {
      final value = json[key];
      return value is String ? _normalizeOptionalText(value) : null;
    }

    List<String> ids(String key, List<String> fallback) {
      final value = json[key];
      if (value is! List) return fallback;
      return <String>{
        for (final id in value)
          if (id is String) id,
      }.toList();
    }

    List<String> parts(String key) => <String>[
      if (json[key] case final List<dynamic> list)
        for (final id in list)
          if (id is String) id,
    ];

    final parsedPartOptions = BarZones.parsePartOptions(json['partOptions']);
    final hasZones =
        json['start'] is List || json['center'] is List || json['end'] is List;
    final parsedZones = hasZones
        ? BarZones(
            start: parts('start'),
            center: parts('center'),
            end: parts('end'),
            partOptions: parsedPartOptions,
          ).sanitized()
        : null;

    final parsedWorkspaceStyle = json['workspaceStyle'] == 'numbers'
        ? BarWorkspaceStyle.numbers
        : BarWorkspaceStyle.dots;
    final parsedIndicatorStyle = json.containsKey('workspaceIndicatorStyle')
        ? WorkspaceLabelStyle.parse(
            json['workspaceIndicatorStyle'],
            fallback: parsedWorkspaceStyle == BarWorkspaceStyle.numbers
                ? WorkspaceLabelStyle.numbers
                : WorkspaceLabelStyle.dots,
          )
        : (parsedWorkspaceStyle == BarWorkspaceStyle.numbers
              ? WorkspaceLabelStyle.numbers
              : WorkspaceLabelStyle.dots);

    final parsedAutoHideMode =
        BarAutoHideMode.tryParse(json['barAutoHideMode']) ??
        (flag('autoHide', false)
            ? BarAutoHideMode.always
            : BarAutoHideMode.never);

    final revealFallback = json['autoHideDelayMs'] is num &&
            (json['autoHideDelayMs'] as num).isFinite
        ? (json['autoHideDelayMs'] as num)
              .round()
              .clamp(BarMetric.barRevealDelayMsMin, BarMetric.barRevealDelayMsMax)
        : BarMetric.barRevealDelayMs;

    final rawVitals = json['vitalsMetrics'];
    final parsedVitals = rawVitals is List
        ? List<String>.unmodifiable(<String>{
            for (final item in rawVitals)
              if (item is String && item.trim().isNotEmpty) item.trim(),
          })
        : defaultVitalsMetrics;

    return BarSettings(
      explicitZones: parsedZones,
      partOptions: parsedPartOptions,
      // A file from before shapes says attached or floating.
      shape:
          BarShape.parse(json['shape']) ??
          (BarLayout.parse(json['layout']) == BarLayout.floating
              ? BarShape.floating
              : BarShape.strip),
      barSide: BarSide.parse(json['barSide']),
      cap: BarCap.parse(json['cap']),
      ground: BarGround.parse(json['ground']),
      groundOpacity: within(
        'groundOpacity',
        BarMetric.opacityMin,
        BarMetric.opacityMax,
        BarMetric.opacity,
      ),
      groundTint: BarGroundTint.parse(json['groundTint']),
      inkMode: BarInkMode.parse(json['inkMode']),
      // A file from before widths says only whether there is a hairline.
      borderWidth: within(
        'borderWidth',
        BarMetric.borderWidthMin,
        BarMetric.borderWidthMax,
        flag('hairline', false) ? BarMetric.hairline : 0,
      ),
      borderColour: BarBorderColour.parse(json['borderColour']),
      textScale: within(
        'textScale',
        BarMetric.textScaleMin,
        BarMetric.textScaleMax,
        BarMetric.textScale,
      ),
      partGap: within(
        'partGap',
        BarMetric.partGapMin,
        BarMetric.partGapMax,
        BarMetric.partGap,
      ),
      edgeMargin: within(
        'edgeMargin',
        BarMetric.edgeMarginMin,
        BarMetric.edgeMarginMax,
        BarMetric.edgeMargin,
      ),
      endInset: json['endInset'] is num
          ? within('endInset', BarMetric.endInsetMin, BarMetric.endInsetMax, 0)
          : null,
      contentPadding: within(
        'contentPadding',
        BarMetric.contentPaddingMin,
        BarMetric.contentPaddingMax,
        BarMetric.contentPadding,
      ),
      cornerRadius: within(
        'cornerRadius',
        BarMetric.cornerRadiusMin,
        BarMetric.cornerRadiusMax,
        BarMetric.cornerRadius,
      ),
      partPill: BarPartPill.parse(json['partPill']),
      barHeight: json['barHeight'] is num
          ? within(
              'barHeight',
              BarMetric.barHeightMin,
              BarMetric.barHeightMax,
              BarMetric.barHeightMin,
            )
          : null,
      concaveEdge: flag('concaveEdge', false),
      islandNotch: flag('islandNotch', false),
      islandEnabled: flag('islandEnabled', true),
      islandHoverPeek: flag('islandHoverPeek', false),
      islandHoverFade: flag('islandHoverFade', false),
      islandCursorAbsorb: flag('islandCursorAbsorb', true),
      islandNoticeSeconds: (json['islandNoticeSeconds'] is num)
          ? (json['islandNoticeSeconds'] as num).round().clamp(2, 12)
          : 5,
      islandFadeDelayMs: whole(
        'islandFadeDelayMs',
        BarMetric.islandFadeDelayMsMin,
        BarMetric.islandFadeDelayMsMax,
        BarMetric.islandFadeDelayMs,
      ),
      islandLongPressMs: whole(
        'islandLongPressMs',
        BarMetric.islandLongPressMsMin,
        BarMetric.islandLongPressMsMax,
        BarMetric.islandLongPressMs,
      ),
      islandHoverIntentMs: whole(
        'islandHoverIntentMs',
        BarMetric.islandHoverIntentMsMin,
        BarMetric.islandHoverIntentMsMax,
        BarMetric.islandHoverIntentMs,
      ),
      islandLeaveGraceMs: whole(
        'islandLeaveGraceMs',
        BarMetric.islandLeaveGraceMsMin,
        BarMetric.islandLeaveGraceMsMax,
        BarMetric.islandLeaveGraceMs,
      ),
      islandHudHoldMs: whole(
        'islandHudHoldMs',
        BarMetric.islandHudHoldMsMin,
        BarMetric.islandHudHoldMsMax,
        BarMetric.islandHudHoldMs,
      ),
      islandStatusHoldMs: whole(
        'islandStatusHoldMs',
        BarMetric.islandStatusHoldMsMin,
        BarMetric.islandStatusHoldMsMax,
        BarMetric.islandStatusHoldMs,
      ),
      islandScrollAction: BarIslandScrollAction.parse(
        json['islandScrollAction'],
      ),
      islandScrollStep: within(
        'islandScrollStep',
        BarMetric.islandScrollStepMin,
        BarMetric.islandScrollStepMax,
        BarMetric.islandScrollStep,
      ),
      islandLyricsEnabled: flag('islandLyricsEnabled', true),
      islandOnlineLyrics: flag('islandOnlineLyrics', false),
      islandCompactLyrics: flag('islandCompactLyrics', false),
      islandNotchLabel: optionalText('islandNotchLabel'),
      islandWidth: whole(
        'islandWidth',
        BarMetric.islandWidthMin,
        BarMetric.islandWidthMax,
        BarMetric.islandWidth,
      ),
      islandTimerSet: whole(
        'islandTimerSet',
        0,
        BarMetric.islandTimerSets.length - 1,
        1,
      ),
      activityMedia: flag('activityMedia', true),
      activityCharging: flag('activityCharging', true),
      activityNotifications: flag('activityNotifications', true),
      workspacePlacement: BarWorkspacePlacement.parse(
        json['workspacePlacement'],
      ),
      showSystemMenu: flag('showSystemMenu', true),
      showAppMenu: flag('showAppMenu', true),
      clockShowDate: json['clockShowDate'] is bool
          ? json['clockShowDate'] as bool
          : flag('showClockDate', true),
      showTray: flag('showTray', true),
      showWifi: flag('showWifi', true),
      volumeVisibility: json.containsKey('volumeVisibility')
          ? BarStatusVisibility.parse(json['volumeVisibility'])
          : (flag('showVolume', true)
                ? BarStatusVisibility.always
                : BarStatusVisibility.never),
      mediaVisibility: BarStatusVisibility.parse(json['mediaVisibility']),
      focusVisibility: json.containsKey('focusVisibility')
          ? BarStatusVisibility.parse(json['focusVisibility'])
          : BarStatusVisibility.whenActive,
      displayVisibility: json.containsKey('displayVisibility')
          ? BarStatusVisibility.parse(json['displayVisibility'])
          : BarStatusVisibility.never,
      showBattery: flag('showBattery', true),
      showBatteryPercent: flag('showBatteryPercent', false),
      showNotifications: flag('showNotifications', true),
      showControlCenter: flag('showControlCenter', true),
      showSettingsButton: flag('showSettingsButton', false),
      barAutoHideMode: parsedAutoHideMode,
      autoHideDelayMs: clampAutoHideDelay(json['autoHideDelayMs']),
      barRevealDelayMs: whole(
        'barRevealDelayMs',
        BarMetric.barRevealDelayMsMin,
        BarMetric.barRevealDelayMsMax,
        revealFallback,
      ),
      barHideDelayMs: whole(
        'barHideDelayMs',
        BarMetric.barHideDelayMsMin,
        BarMetric.barHideDelayMsMax,
        BarMetric.barHideDelayMs,
      ),
      recentsClearedAt: json['recentsClearedAt'] is int
          ? json['recentsClearedAt'] as int
          : 0,
      trayColour: flag('trayColour', false),
      mergedNotificationCenter: flag('mergedNotificationCenter', true),
      collapseItems: flag('collapseItems', false),
      collapseAutoSeconds: json['collapseAutoSeconds'] is num
          ? (json['collapseAutoSeconds'] as num).round().clamp(0, 120)
          : 15,
      trayFold: BarTrayFold.parse(json['trayFold']),
      trayShown: Set<String>.unmodifiable(ids('trayShown', const <String>[])),
      trayAlwaysHidden: Set<String>.unmodifiable(
        ids('trayAlwaysHidden', const <String>[]),
      ),
      trayOrder: List<String>.unmodifiable(ids('trayOrder', const <String>[])),
      trayShowDivider:
          json.containsKey('trayDividerStyle') && flag('trayShowDivider', false),
      trayHighlightHidden:
          json.containsKey('trayDividerStyle') &&
          flag('trayHighlightHidden', false),
      trayInlineHoverExpand: flag('trayInlineHoverExpand', false),
      trayExpandOnScroll: flag('trayExpandOnScroll', true),
      trayAutoRehideOnOutsideClick: flag('trayAutoRehideOnOutsideClick', true),
      trayCollapseBuiltinStatus: flag('trayCollapseBuiltinStatus', false),
      trayAutoHideByFreq: flag('trayAutoHideByFreq', false),
      trayAutoHideThreshold: whole('trayAutoHideThreshold', 1, 20, 3),
      trayEnableAlwaysHidden: flag('trayEnableAlwaysHidden', true),
      trayDragModifier: BarTrayDragModifier.parse(json['trayDragModifier']),
      trayShowAllOnDrag: flag('trayShowAllOnDrag', true),
      trayModClickAlwaysHidden: flag('trayModClickAlwaysHidden', true),
      trayDoubleClickAlwaysHidden: flag('trayDoubleClickAlwaysHidden', true),
      trayHoverDelayMs: whole('trayHoverDelayMs', 0, 1000, 150),
      trayDividerStyle: BarTrayDividerStyle.parse(json['trayDividerStyle']),
      trayChevronStyle: BarTrayChevronStyle.parseNullable(
        json['trayChevronStyle'],
      ),
      trayRehideStrategy: BarTrayRehideStrategy.parse(
        json['trayRehideStrategy'],
      ),
      trayTempShowSeconds: whole('trayTempShowSeconds', 0, 30, 8),
      trayFloatingLocation: BarTrayFloatingLocation.parse(
        json['trayFloatingLocation'],
      ),
      trayItemSpacingOffset: json['trayItemSpacingOffset'] is num
          ? (json['trayItemSpacingOffset'] as num)
                .toDouble()
                .clamp(-2.0, 8.0)
                .toDouble()
          : 0.0,
      trayHideAppMenusWhenCrowded: flag('trayHideAppMenusWhenCrowded', false),
      traySurfaceAttentionItems: flag('traySurfaceAttentionItems', false),
      trayPopoutOnAttention: flag('trayPopoutOnAttention', false),
      showBluetooth: flag('showBluetooth', true),
      showKeyboard: flag('showKeyboard', true),
      keyboardAlwaysShow: flag('keyboardAlwaysShow', false),
      showSearch: flag('showSearch', true),
      showClipboard: flag('showClipboard', false),
      clipboardLimit: whole(
        'clipboardLimit',
        BarMetric.clipboardLimitMin,
        BarMetric.clipboardLimitMax,
        BarMetric.clipboardLimit,
      ),
      bellShowUnreadCount: flag('bellShowUnreadCount', true),
      activityHud: flag('activityHud', true),
      workspaceScroll: flag('workspaceScroll', true),
      workspaceScrollWrap: flag('workspaceScrollWrap', true),
      workspaceScrollReverse: flag('workspaceScrollReverse', false),
      workspaceShowEmpty: flag('workspaceShowEmpty', true),
      workspacePreview: flag('workspacePreview', true),
      workspacePreviewDelayMs: whole(
        'workspacePreviewDelayMs',
        BarMetric.workspacePreviewDelayMsMin,
        BarMetric.workspacePreviewDelayMsMax,
        BarMetric.workspacePreviewDelayMs,
      ),
      workspacePreviewHoverClose: flag('workspacePreviewHoverClose', true),
      workspacePreviewLeaveGraceMs: whole(
        'workspacePreviewLeaveGraceMs',
        BarMetric.workspacePreviewLeaveGraceMsMin,
        BarMetric.workspacePreviewLeaveGraceMsMax,
        BarMetric.workspacePreviewLeaveGraceMs,
      ),
      workspacePreviewMode: BarWorkspacePreviewMode.parse(
        json['workspacePreviewMode'],
      ),
      workspaceTapActiveOpensOverview: flag(
        'workspaceTapActiveOpensOverview',
        true,
      ),
      workspaceShowWindowDots: flag('workspaceShowWindowDots', true),
      workspaceNames: WorkspaceNames.fromJson(json['workspaceNames']),
      overviewShowMinimised: flag('overviewShowMinimised', true),
      overviewMiddleClickCloses: flag('overviewMiddleClickCloses', true),
      overviewLiveCurrentWorkspace: flag('overviewLiveCurrentWorkspace', true),
      overviewLiveOtherWorkspaces: flag('overviewLiveOtherWorkspaces', true),
      overviewLiveLimit: whole(
        'overviewLiveLimit',
        BarMetric.overviewLiveLimitMin,
        BarMetric.overviewLiveLimitMax,
        BarMetric.overviewLiveLimit,
      ),
      overviewCloseOnSwitch: flag('overviewCloseOnSwitch', true),
      overviewShowWindowTitles: BarOverviewWindowTitles.parse(
        json['overviewShowWindowTitles'],
      ),
      overviewCardSize: BarOverviewCardSize.parse(json['overviewCardSize']),
      overviewShowWallpaper: flag('overviewShowWallpaper', true),
      overviewCardWidth: within('overviewCardWidth', 200, 420, 300),
      clockShowWeekday: json['clockShowWeekday'] is bool
          ? json['clockShowWeekday'] as bool
          : flag('clockWeekday', true),
      clockFormat24h: flag('clockFormat24h', true),
      clockShowSeconds: flag('clockShowSeconds', false),
      clockCustomFormat: optionalText('clockCustomFormat'),
      windowTitleMaxWidth: within(
        'windowTitleMaxWidth',
        BarMetric.windowTitleMaxWidthMin,
        BarMetric.windowTitleMaxWidthMax,
        BarMetric.windowTitleMaxWidth,
      ),
      windowTitleShowIcon: flag('windowTitleShowIcon', true),
      vitalsMetrics: parsedVitals,
      vitalsShowIcons: flag('vitalsShowIcons', true),
      widgetPeek: flag('widgetPeek', false),
      statusScrollVolumeStep: within(
        'statusScrollVolumeStep',
        BarMetric.statusScrollStepMin,
        BarMetric.statusScrollStepMax,
        BarMetric.statusScrollStep,
      ),
      statusScrollBrightnessStep: within(
        'statusScrollBrightnessStep',
        BarMetric.statusScrollStepMin,
        BarMetric.statusScrollStepMax,
        BarMetric.statusScrollStep,
      ),
      workspaceStyle: parsedWorkspaceStyle,
      workspaceIndicatorStyle: parsedIndicatorStyle,
      activityRecording: flag('activityRecording', true),
      activityStatus: flag('activityStatus', true),
      activityTimer: flag('activityTimer', true),
      activityProgress: flag('activityProgress', true),
      islandSplit: flag('islandSplit', true),
      islandSwipe: flag('islandSwipe', true),
      islandHome: flag('islandHome', true),
      showRecording: flag('showRecording', true),
      showMic: flag('showMic', true),
      barTooltipEnabled: json['barTooltipEnabled'] is bool
          ? json['barTooltipEnabled'] as bool
          : flag('tooltips', true),
      barTooltipDelayMs: whole(
        'barTooltipDelayMs',
        BarMetric.barTooltipDelayMsMin,
        BarMetric.barTooltipDelayMsMax,
        BarMetric.barTooltipDelayMs,
      ),
      barShowAppIcon: flag('barShowAppIcon', false),
      barCompactMode: flag('barCompactMode', false),
      barStatusScrollActions: flag('barStatusScrollActions', true),
      systemMenuIcon: sanitizeSystemMenuIcon(json['systemMenuIcon']),
      systemMenuIconPath: json['systemMenuIconPath'] is String
          ? (json['systemMenuIconPath'] as String).trim()
          : '',
      systemMenuIconColorful: flag('systemMenuIconColorful', false),
      systemMenuShowShellSettings: flag('systemMenuShowShellSettings', true),
      systemMenuShowWallpaper: flag('systemMenuShowWallpaper', false),
      systemMenuShowCaffeine: flag('systemMenuShowCaffeine', false),
      systemMenuShowShortcuts: flag('systemMenuShowShortcuts', false),
      aboutImagePath: json['aboutImagePath'] is String
          ? (json['aboutImagePath'] as String).trim()
          : '',
      aboutImageFit: _sanitizeAboutImageFit(json['aboutImageFit']),
      aboutImageHeight: within(
        'aboutImageHeight',
        BarMetric.aboutImageHeightMin,
        BarMetric.aboutImageHeightMax,
        BarMetric.aboutImageHeight,
      ),
      aboutImageRadius: within(
        'aboutImageRadius',
        BarMetric.aboutImageRadiusMin,
        BarMetric.aboutImageRadiusMax,
        BarMetric.aboutImageRadius,
      ),
      aboutFields: _sanitizeAboutFields(json['aboutFields']),
      barEmptyDoubleClickAction: BarEmptyClickAction.parse(
        json['barEmptyDoubleClickAction'],
      ),
      barEmptyMiddleClickAction: BarEmptyClickAction.parse(
        json['barEmptyMiddleClickAction'],
      ),
      barEmptyScrollAction: BarEmptyScrollAction.parse(
        json['barEmptyScrollAction'],
      ),
      recentPlaces: flag('recentPlaces', true),
      trayHidden: ids('trayHidden', const <String>[]),
      trayNever: ids('trayNever', const <String>[]),
      tileSizes: ids('tileSizes', const <String>[]),
      controls: () {
        final raw = ids('controls', defaultControls);
        if (raw.length == _legacyDefaultControls.length &&
            [
              for (var i = 0; i < raw.length; i++)
                raw[i] == _legacyDefaultControls[i],
            ].every((ok) => ok)) {
          return defaultControls;
        }
        return raw;
      }(),
      widgets: ids('widgets', defaultWidgets),
      statusOrder: ids('statusOrder', defaultStatusOrder),
      ncWidgetColumns: whole(
        'ncWidgetColumns',
        BarMetric.ncWidgetColumnsMin,
        BarMetric.ncWidgetColumnsMax,
        BarMetric.ncWidgetColumns,
      ),
      ncShowDndToggle: flag('ncShowDndToggle', true),
      ncShowFilterBar: flag('ncShowFilterBar', false),
      ccShowPowerRow: json['ccShowPowerRow'] is bool
          ? json['ccShowPowerRow'] as bool
          : null,
      ccSliderReading: BarCcSliderReading.parse(json['ccSliderReading']),
      ccDetailLayout: BarCcDetailLayout.parse(json['ccDetailLayout']),
      ccGlassContrast: BarCcGlassContrast.parse(json['ccGlassContrast']),
      ccOpenMotion: BarCcOpenMotion.parse(json['ccOpenMotion']),
      popoverMotion: BarPopoverMotion.parse(json['popoverMotion']),
      popoverNetworkDetails: flag('popoverNetworkDetails', false),
      widgetOptions: parseScopedOptionMaps(json['widgetOptions']),
    );
  }

