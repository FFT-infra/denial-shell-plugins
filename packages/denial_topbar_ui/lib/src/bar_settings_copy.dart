part of 'bar_settings.dart';

extension BarSettingsCopy on BarSettings {
  BarSettings copyWith({
    BarShape? shape,
    BarSide? barSide,
    BarCap? cap,
    BarGround? ground,
    double? groundOpacity,
    BarGroundTint? groundTint,
    BarInkMode? inkMode,
    double? borderWidth,
    BarBorderColour? borderColour,
    double? textScale,
    double? partGap,
    double? edgeMargin,
    Object? endInset = _keep,
    double? contentPadding,
    double? cornerRadius,
    BarPartPill? partPill,
    Object? barHeight = _keep,
    bool? concaveEdge,
    bool? islandNotch,
    bool? islandEnabled,
    bool? islandHoverPeek,
    bool? islandHoverFade,
    bool? islandCursorAbsorb,
    int? islandNoticeSeconds,
    int? islandFadeDelayMs,
    int? islandLongPressMs,
    int? islandHoverIntentMs,
    int? islandLeaveGraceMs,
    int? islandHudHoldMs,
    int? islandStatusHoldMs,
    BarIslandScrollAction? islandScrollAction,
    double? islandScrollStep,
    bool? islandLyricsEnabled,
    bool? islandOnlineLyrics,
    bool? islandCompactLyrics,
    Object? islandNotchLabel = _keep,
    int? islandWidth,
    int? islandTimerSet,
    bool? activityMedia,
    bool? activityCharging,
    bool? activityNotifications,
    BarWorkspacePlacement? workspacePlacement,
    bool? showSystemMenu,
    bool? showAppMenu,
    bool? clockShowDate,
    bool? showClockDate,
    bool? showTray,
    bool? showWifi,
    BarStatusVisibility? volumeVisibility,
    bool? showVolume,
    BarStatusVisibility? mediaVisibility,
    BarStatusVisibility? focusVisibility,
    BarStatusVisibility? displayVisibility,
    bool? showBattery,
    bool? showBatteryPercent,
    bool? showNotifications,
    bool? showControlCenter,
    bool? showSettingsButton,
    BarAutoHideMode? barAutoHideMode,
    bool? autoHide,
    int? autoHideDelayMs,
    int? barRevealDelayMs,
    int? barHideDelayMs,
    int? recentsClearedAt,
    bool? trayColour,
    bool? mergedNotificationCenter,
    bool? collapseItems,
    int? collapseAutoSeconds,
    BarTrayFold? trayFold,
    Set<String>? trayShown,
    Set<String>? trayAlwaysHidden,
    List<String>? trayOrder,
    bool? trayShowDivider,
    bool? trayHighlightHidden,
    bool? trayInlineHoverExpand,
    bool? trayExpandOnScroll,
    bool? trayAutoRehideOnOutsideClick,
    bool? trayCollapseBuiltinStatus,
    bool? trayAutoHideByFreq,
    int? trayAutoHideThreshold,
    bool? trayEnableAlwaysHidden,
    BarTrayDragModifier? trayDragModifier,
    bool? trayShowAllOnDrag,
    bool? trayModClickAlwaysHidden,
    bool? trayDoubleClickAlwaysHidden,
    int? trayHoverDelayMs,
    BarTrayDividerStyle? trayDividerStyle,
    Object? trayChevronStyle = _keep,
    BarTrayRehideStrategy? trayRehideStrategy,
    int? trayTempShowSeconds,
    BarTrayFloatingLocation? trayFloatingLocation,
    double? trayItemSpacingOffset,
    bool? trayHideAppMenusWhenCrowded,
    bool? traySurfaceAttentionItems,
    bool? trayPopoutOnAttention,
    bool? showBluetooth,
    bool? showKeyboard,
    bool? keyboardAlwaysShow,
    bool? showSearch,
    bool? showClipboard,
    int? clipboardLimit,
    bool? bellShowUnreadCount,
    bool? activityHud,
    bool? workspaceScroll,
    bool? workspaceScrollWrap,
    bool? workspaceScrollReverse,
    bool? workspaceShowEmpty,
    bool? workspacePreview,
    int? workspacePreviewDelayMs,
    bool? workspacePreviewHoverClose,
    int? workspacePreviewLeaveGraceMs,
    BarWorkspacePreviewMode? workspacePreviewMode,
    bool? workspaceTapActiveOpensOverview,
    bool? workspaceShowWindowDots,
    Map<int, String>? workspaceNames,
    bool? overviewShowMinimised,
    bool? overviewMiddleClickCloses,
    bool? overviewLiveCurrentWorkspace,
    bool? overviewLiveOtherWorkspaces,
    int? overviewLiveLimit,
    bool? overviewCloseOnSwitch,
    BarOverviewWindowTitles? overviewShowWindowTitles,
    BarOverviewCardSize? overviewCardSize,
    bool? overviewShowWallpaper,
    double? overviewCardWidth,
    bool? clockShowWeekday,
    bool? clockWeekday,
    bool? clockFormat24h,
    bool? clockShowSeconds,
    Object? clockCustomFormat = _keep,
    double? windowTitleMaxWidth,
    bool? windowTitleShowIcon,
    List<String>? vitalsMetrics,
    bool? vitalsShowIcons,
    bool? widgetPeek,
    double? statusScrollVolumeStep,
    double? statusScrollBrightnessStep,
    BarWorkspaceStyle? workspaceStyle,
    WorkspaceLabelStyle? workspaceIndicatorStyle,
    bool? activityRecording,
    bool? activityStatus,
    bool? activityTimer,
    bool? activityProgress,
    bool? islandSplit,
    bool? islandSwipe,
    bool? islandHome,
    bool? showRecording,
    bool? showMic,
    bool? barTooltipEnabled,
    bool? tooltips,
    int? barTooltipDelayMs,
    bool? barShowAppIcon,
    bool? barCompactMode,
    bool? barStatusScrollActions,
    String? systemMenuIcon,
    String? systemMenuIconPath,
    bool? systemMenuIconColorful,
    bool? systemMenuShowShellSettings,
    bool? systemMenuShowWallpaper,
    bool? systemMenuShowCaffeine,
    bool? systemMenuShowShortcuts,
    String? aboutImagePath,
    String? aboutImageFit,
    double? aboutImageHeight,
    double? aboutImageRadius,
    List<String>? aboutFields,
    BarEmptyClickAction? barEmptyDoubleClickAction,
    BarEmptyClickAction? barEmptyMiddleClickAction,
    BarEmptyScrollAction? barEmptyScrollAction,
    bool? recentPlaces,
    List<String>? trayHidden,
    List<String>? trayNever,
    List<String>? tileSizes,
    List<String>? controls,
    List<String>? widgets,
    List<String>? statusOrder,
    int? ncWidgetColumns,
    bool? ncShowDndToggle,
    bool? ncShowFilterBar,
    Object? ccShowPowerRow = _keep,
    BarCcSliderReading? ccSliderReading,
    BarCcDetailLayout? ccDetailLayout,
    BarCcGlassContrast? ccGlassContrast,
    BarCcOpenMotion? ccOpenMotion,
    BarPopoverMotion? popoverMotion,
    bool? popoverNetworkDetails,
    Map<String, Map<String, Object?>>? widgetOptions,
    Map<String, Map<String, Object?>>? partOptions,
    Object? zones = _keep,
  }) {
    final nextAutoHideMode =
        barAutoHideMode ??
        (autoHide == null
            ? this.barAutoHideMode
            : (autoHide
                  ? (this.barAutoHideMode == BarAutoHideMode.never
                        ? BarAutoHideMode.always
                        : this.barAutoHideMode)
                  : BarAutoHideMode.never));

    final nextWorkspaceStyle =
        workspaceStyle ??
        (workspaceIndicatorStyle != null
            ? (workspaceIndicatorStyle == WorkspaceLabelStyle.dots
                  ? BarWorkspaceStyle.dots
                  : BarWorkspaceStyle.numbers)
            : this.workspaceStyle);

    final nextIndicatorStyle =
        workspaceIndicatorStyle ??
        (workspaceStyle != null
            ? (workspaceStyle == BarWorkspaceStyle.numbers
                  ? (this.workspaceIndicatorStyle == WorkspaceLabelStyle.dots
                        ? WorkspaceLabelStyle.numbers
                        : this.workspaceIndicatorStyle)
                  : WorkspaceLabelStyle.dots)
            : this.workspaceIndicatorStyle);

    final nextZones = identical(zones, _keep)
        ? explicitZones
        : zones as BarZones?;
    final nextPartOptions = partOptions != null
        ? BarZones.sanitizePartOptions(partOptions)
        : (nextZones != null &&
                  !identical(zones, _keep) &&
                  nextZones.partOptions.isNotEmpty
              ? nextZones.partOptions
              : this.partOptions);

    return BarSettings(
      shape: shape ?? this.shape,
      barSide: barSide ?? this.barSide,
      cap: cap ?? this.cap,
      ground: ground ?? this.ground,
      groundOpacity: groundOpacity ?? this.groundOpacity,
      groundTint: groundTint ?? this.groundTint,
      inkMode: inkMode ?? this.inkMode,
      borderWidth: borderWidth ?? this.borderWidth,
      borderColour: borderColour ?? this.borderColour,
      textScale: textScale ?? this.textScale,
      partGap: partGap ?? this.partGap,
      edgeMargin: edgeMargin ?? this.edgeMargin,
      endInset: identical(endInset, _keep) ? this.endInset : endInset as double?,
      contentPadding: contentPadding ?? this.contentPadding,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      partPill: partPill ?? this.partPill,
      barHeight: identical(barHeight, _keep)
          ? this.barHeight
          : (barHeight as double?)
                ?.clamp(BarMetric.barHeightMin, BarMetric.barHeightMax)
                .toDouble(),
      concaveEdge: concaveEdge ?? this.concaveEdge,
      islandNotch: islandNotch ?? this.islandNotch,
      islandEnabled: islandEnabled ?? this.islandEnabled,
      islandHoverPeek: islandHoverPeek ?? this.islandHoverPeek,
      islandHoverFade: islandHoverFade ?? this.islandHoverFade,
      islandCursorAbsorb: islandCursorAbsorb ?? this.islandCursorAbsorb,
      islandNoticeSeconds: islandNoticeSeconds ?? this.islandNoticeSeconds,
      islandFadeDelayMs: islandFadeDelayMs ?? this.islandFadeDelayMs,
      islandLongPressMs: islandLongPressMs ?? this.islandLongPressMs,
      islandHoverIntentMs: (islandHoverIntentMs ?? this.islandHoverIntentMs)
          .clamp(
            BarMetric.islandHoverIntentMsMin,
            BarMetric.islandHoverIntentMsMax,
          ),
      islandLeaveGraceMs: (islandLeaveGraceMs ?? this.islandLeaveGraceMs).clamp(
        BarMetric.islandLeaveGraceMsMin,
        BarMetric.islandLeaveGraceMsMax,
      ),
      islandHudHoldMs: (islandHudHoldMs ?? this.islandHudHoldMs).clamp(
        BarMetric.islandHudHoldMsMin,
        BarMetric.islandHudHoldMsMax,
      ),
      islandStatusHoldMs: (islandStatusHoldMs ?? this.islandStatusHoldMs).clamp(
        BarMetric.islandStatusHoldMsMin,
        BarMetric.islandStatusHoldMsMax,
      ),
      islandScrollAction: islandScrollAction ?? this.islandScrollAction,
      islandScrollStep: (islandScrollStep ?? this.islandScrollStep)
          .clamp(BarMetric.islandScrollStepMin, BarMetric.islandScrollStepMax)
          .toDouble(),
      islandLyricsEnabled: islandLyricsEnabled ?? this.islandLyricsEnabled,
      islandOnlineLyrics: islandOnlineLyrics ?? this.islandOnlineLyrics,
      islandCompactLyrics: islandCompactLyrics ?? this.islandCompactLyrics,
      islandNotchLabel: identical(islandNotchLabel, _keep)
          ? this.islandNotchLabel
          : _normalizeOptionalText(islandNotchLabel as String?),
      islandWidth: islandWidth ?? this.islandWidth,
      islandTimerSet: islandTimerSet ?? this.islandTimerSet,
      activityMedia: activityMedia ?? this.activityMedia,
      activityCharging: activityCharging ?? this.activityCharging,
      activityNotifications:
          activityNotifications ?? this.activityNotifications,
      workspacePlacement: workspacePlacement ?? this.workspacePlacement,
      showSystemMenu: showSystemMenu ?? this.showSystemMenu,
      showAppMenu: showAppMenu ?? this.showAppMenu,
      clockShowDate: showClockDate ?? clockShowDate ?? this.clockShowDate,
      showTray: showTray ?? this.showTray,
      showWifi: showWifi ?? this.showWifi,
      volumeVisibility:
          volumeVisibility ??
          (showVolume == null
              ? this.volumeVisibility
              : (showVolume
                    ? (this.volumeVisibility == BarStatusVisibility.never
                          ? BarStatusVisibility.always
                          : this.volumeVisibility)
                    : BarStatusVisibility.never)),
      mediaVisibility: mediaVisibility ?? this.mediaVisibility,
      focusVisibility: focusVisibility ?? this.focusVisibility,
      displayVisibility: displayVisibility ?? this.displayVisibility,
      showBattery: showBattery ?? this.showBattery,
      showBatteryPercent: showBatteryPercent ?? this.showBatteryPercent,
      showNotifications: showNotifications ?? this.showNotifications,
      showControlCenter: showControlCenter ?? this.showControlCenter,
      showSettingsButton: showSettingsButton ?? this.showSettingsButton,
      barAutoHideMode: nextAutoHideMode,
      autoHideDelayMs: autoHideDelayMs ?? this.autoHideDelayMs,
      barRevealDelayMs: (barRevealDelayMs ?? this.barRevealDelayMs).clamp(
        BarMetric.barRevealDelayMsMin,
        BarMetric.barRevealDelayMsMax,
      ),
      barHideDelayMs: (barHideDelayMs ?? this.barHideDelayMs).clamp(
        BarMetric.barHideDelayMsMin,
        BarMetric.barHideDelayMsMax,
      ),
      recentsClearedAt: recentsClearedAt ?? this.recentsClearedAt,
      trayColour: trayColour ?? this.trayColour,
      mergedNotificationCenter:
          mergedNotificationCenter ?? this.mergedNotificationCenter,
      collapseItems: collapseItems ?? this.collapseItems,
      collapseAutoSeconds: collapseAutoSeconds ?? this.collapseAutoSeconds,
      trayFold: trayFold ?? this.trayFold,
      trayShown: trayShown == null
          ? this.trayShown
          : Set<String>.unmodifiable(
              trayShown
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty),
            ),
      trayAlwaysHidden: trayAlwaysHidden == null
          ? this.trayAlwaysHidden
          : Set<String>.unmodifiable(
              trayAlwaysHidden
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty),
            ),
      trayOrder: trayOrder == null
          ? this.trayOrder
          : List<String>.unmodifiable(<String>{
              for (final s in trayOrder)
                if (s.trim().isNotEmpty) s.trim(),
            }),
      trayShowDivider: trayShowDivider ?? this.trayShowDivider,
      trayHighlightHidden: trayHighlightHidden ?? this.trayHighlightHidden,
      trayInlineHoverExpand:
          trayInlineHoverExpand ?? this.trayInlineHoverExpand,
      trayExpandOnScroll: trayExpandOnScroll ?? this.trayExpandOnScroll,
      trayAutoRehideOnOutsideClick:
          trayAutoRehideOnOutsideClick ?? this.trayAutoRehideOnOutsideClick,
      trayCollapseBuiltinStatus:
          trayCollapseBuiltinStatus ?? this.trayCollapseBuiltinStatus,
      trayAutoHideByFreq: trayAutoHideByFreq ?? this.trayAutoHideByFreq,
      trayAutoHideThreshold: (trayAutoHideThreshold ?? this.trayAutoHideThreshold)
          .clamp(1, 20),
      trayEnableAlwaysHidden:
          trayEnableAlwaysHidden ?? this.trayEnableAlwaysHidden,
      trayDragModifier: trayDragModifier ?? this.trayDragModifier,
      trayShowAllOnDrag: trayShowAllOnDrag ?? this.trayShowAllOnDrag,
      trayModClickAlwaysHidden:
          trayModClickAlwaysHidden ?? this.trayModClickAlwaysHidden,
      trayDoubleClickAlwaysHidden:
          trayDoubleClickAlwaysHidden ?? this.trayDoubleClickAlwaysHidden,
      trayHoverDelayMs: (trayHoverDelayMs ?? this.trayHoverDelayMs).clamp(
        0,
        1000,
      ),
      trayDividerStyle: trayDividerStyle ?? this.trayDividerStyle,
      trayChevronStyle: trayChevronStyle == _keep
          ? this.trayChevronStyle
          : trayChevronStyle as BarTrayChevronStyle?,
      trayRehideStrategy: trayRehideStrategy ?? this.trayRehideStrategy,
      trayTempShowSeconds: (trayTempShowSeconds ?? this.trayTempShowSeconds)
          .clamp(0, 30),
      trayFloatingLocation: trayFloatingLocation ?? this.trayFloatingLocation,
      trayItemSpacingOffset:
          (trayItemSpacingOffset ?? this.trayItemSpacingOffset)
              .clamp(-2.0, 8.0)
              .toDouble(),
      trayHideAppMenusWhenCrowded:
          trayHideAppMenusWhenCrowded ?? this.trayHideAppMenusWhenCrowded,
      traySurfaceAttentionItems:
          traySurfaceAttentionItems ?? this.traySurfaceAttentionItems,
      trayPopoutOnAttention:
          trayPopoutOnAttention ?? this.trayPopoutOnAttention,
      showBluetooth: showBluetooth ?? this.showBluetooth,
      showKeyboard: showKeyboard ?? this.showKeyboard,
      keyboardAlwaysShow: keyboardAlwaysShow ?? this.keyboardAlwaysShow,
      showSearch: showSearch ?? this.showSearch,
      showClipboard: showClipboard ?? this.showClipboard,
      clipboardLimit: (clipboardLimit ?? this.clipboardLimit).clamp(
        BarMetric.clipboardLimitMin,
        BarMetric.clipboardLimitMax,
      ),
      bellShowUnreadCount: bellShowUnreadCount ?? this.bellShowUnreadCount,
      activityHud: activityHud ?? this.activityHud,
      workspaceScroll: workspaceScroll ?? this.workspaceScroll,
      workspaceScrollWrap: workspaceScrollWrap ?? this.workspaceScrollWrap,
      workspaceScrollReverse:
          workspaceScrollReverse ?? this.workspaceScrollReverse,
      workspaceShowEmpty: workspaceShowEmpty ?? this.workspaceShowEmpty,
      workspacePreview: workspacePreview ?? this.workspacePreview,
      workspacePreviewDelayMs:
          (workspacePreviewDelayMs ?? this.workspacePreviewDelayMs).clamp(
            BarMetric.workspacePreviewDelayMsMin,
            BarMetric.workspacePreviewDelayMsMax,
          ),
      workspacePreviewHoverClose:
          workspacePreviewHoverClose ?? this.workspacePreviewHoverClose,
      workspacePreviewLeaveGraceMs:
          (workspacePreviewLeaveGraceMs ?? this.workspacePreviewLeaveGraceMs)
              .clamp(
                BarMetric.workspacePreviewLeaveGraceMsMin,
                BarMetric.workspacePreviewLeaveGraceMsMax,
              ),
      workspacePreviewMode: workspacePreviewMode ?? this.workspacePreviewMode,
      workspaceTapActiveOpensOverview:
          workspaceTapActiveOpensOverview ??
          this.workspaceTapActiveOpensOverview,
      workspaceShowWindowDots:
          workspaceShowWindowDots ?? this.workspaceShowWindowDots,
      workspaceNames: workspaceNames == null
          ? this.workspaceNames
          : WorkspaceNames.sanitize(workspaceNames),
      overviewShowMinimised:
          overviewShowMinimised ?? this.overviewShowMinimised,
      overviewMiddleClickCloses:
          overviewMiddleClickCloses ?? this.overviewMiddleClickCloses,
      overviewLiveCurrentWorkspace:
          overviewLiveCurrentWorkspace ?? this.overviewLiveCurrentWorkspace,
      overviewLiveOtherWorkspaces:
          overviewLiveOtherWorkspaces ?? this.overviewLiveOtherWorkspaces,
      overviewLiveLimit: (overviewLiveLimit ?? this.overviewLiveLimit).clamp(
        BarMetric.overviewLiveLimitMin,
        BarMetric.overviewLiveLimitMax,
      ),
      overviewCloseOnSwitch:
          overviewCloseOnSwitch ?? this.overviewCloseOnSwitch,
      overviewShowWindowTitles:
          overviewShowWindowTitles ?? this.overviewShowWindowTitles,
      overviewCardSize: overviewCardSize ?? this.overviewCardSize,
      overviewShowWallpaper:
          overviewShowWallpaper ?? this.overviewShowWallpaper,
      overviewCardWidth: (overviewCardWidth ?? this.overviewCardWidth)
          .clamp(200.0, 420.0)
          .toDouble(),
      clockShowWeekday:
          clockWeekday ?? clockShowWeekday ?? this.clockShowWeekday,
      clockFormat24h: clockFormat24h ?? this.clockFormat24h,
      clockShowSeconds: clockShowSeconds ?? this.clockShowSeconds,
      clockCustomFormat: identical(clockCustomFormat, _keep)
          ? this.clockCustomFormat
          : _normalizeOptionalText(clockCustomFormat as String?),
      windowTitleMaxWidth: (windowTitleMaxWidth ?? this.windowTitleMaxWidth)
          .clamp(
            BarMetric.windowTitleMaxWidthMin,
            BarMetric.windowTitleMaxWidthMax,
          )
          .toDouble(),
      windowTitleShowIcon: windowTitleShowIcon ?? this.windowTitleShowIcon,
      vitalsMetrics: vitalsMetrics == null
          ? this.vitalsMetrics
          : List<String>.unmodifiable(<String>{
              for (final metric in vitalsMetrics)
                if (metric.trim().isNotEmpty) metric.trim(),
            }),
      vitalsShowIcons: vitalsShowIcons ?? this.vitalsShowIcons,
      widgetPeek: widgetPeek ?? this.widgetPeek,
      statusScrollVolumeStep:
          (statusScrollVolumeStep ?? this.statusScrollVolumeStep)
              .clamp(BarMetric.statusScrollStepMin, BarMetric.statusScrollStepMax)
              .toDouble(),
      statusScrollBrightnessStep:
          (statusScrollBrightnessStep ?? this.statusScrollBrightnessStep)
              .clamp(BarMetric.statusScrollStepMin, BarMetric.statusScrollStepMax)
              .toDouble(),
      workspaceStyle: nextWorkspaceStyle,
      workspaceIndicatorStyle: nextIndicatorStyle,
      activityRecording: activityRecording ?? this.activityRecording,
      activityStatus: activityStatus ?? this.activityStatus,
      activityTimer: activityTimer ?? this.activityTimer,
      activityProgress: activityProgress ?? this.activityProgress,
      islandSplit: islandSplit ?? this.islandSplit,
      islandSwipe: islandSwipe ?? this.islandSwipe,
      islandHome: islandHome ?? this.islandHome,
      showRecording: showRecording ?? this.showRecording,
      showMic: showMic ?? this.showMic,
      barTooltipEnabled:
          tooltips ?? barTooltipEnabled ?? this.barTooltipEnabled,
      barTooltipDelayMs: (barTooltipDelayMs ?? this.barTooltipDelayMs).clamp(
        BarMetric.barTooltipDelayMsMin,
        BarMetric.barTooltipDelayMsMax,
      ),
      barShowAppIcon: barShowAppIcon ?? this.barShowAppIcon,
      barCompactMode: barCompactMode ?? this.barCompactMode,
      barStatusScrollActions:
          barStatusScrollActions ?? this.barStatusScrollActions,
      systemMenuIcon: systemMenuIcon == null
          ? this.systemMenuIcon
          : sanitizeSystemMenuIcon(systemMenuIcon),
      systemMenuIconPath: (systemMenuIconPath ?? this.systemMenuIconPath).trim(),
      systemMenuIconColorful:
          systemMenuIconColorful ?? this.systemMenuIconColorful,
      systemMenuShowShellSettings:
          systemMenuShowShellSettings ?? this.systemMenuShowShellSettings,
      systemMenuShowWallpaper:
          systemMenuShowWallpaper ?? this.systemMenuShowWallpaper,
      systemMenuShowCaffeine:
          systemMenuShowCaffeine ?? this.systemMenuShowCaffeine,
      systemMenuShowShortcuts:
          systemMenuShowShortcuts ?? this.systemMenuShowShortcuts,
      aboutImagePath: (aboutImagePath ?? this.aboutImagePath).trim(),
      aboutImageFit: aboutImageFit == null
          ? this.aboutImageFit
          : _sanitizeAboutImageFit(aboutImageFit),
      aboutImageHeight: (aboutImageHeight ?? this.aboutImageHeight).clamp(
        BarMetric.aboutImageHeightMin,
        BarMetric.aboutImageHeightMax,
      ),
      aboutImageRadius: (aboutImageRadius ?? this.aboutImageRadius).clamp(
        BarMetric.aboutImageRadiusMin,
        BarMetric.aboutImageRadiusMax,
      ),
      aboutFields: aboutFields == null
          ? this.aboutFields
          : _sanitizeAboutFields(aboutFields),
      barEmptyDoubleClickAction:
          barEmptyDoubleClickAction ?? this.barEmptyDoubleClickAction,
      barEmptyMiddleClickAction:
          barEmptyMiddleClickAction ?? this.barEmptyMiddleClickAction,
      barEmptyScrollAction: barEmptyScrollAction ?? this.barEmptyScrollAction,
      recentPlaces: recentPlaces ?? this.recentPlaces,
      trayHidden: trayHidden ?? this.trayHidden,
      trayNever: trayNever ?? this.trayNever,
      tileSizes: tileSizes ?? this.tileSizes,
      controls: controls ?? this.controls,
      widgets: widgets ?? this.widgets,
      statusOrder: statusOrder ?? this.statusOrder,
      ncWidgetColumns: (ncWidgetColumns ?? this.ncWidgetColumns).clamp(
        BarMetric.ncWidgetColumnsMin,
        BarMetric.ncWidgetColumnsMax,
      ),
      ncShowDndToggle: ncShowDndToggle ?? this.ncShowDndToggle,
      ncShowFilterBar: ncShowFilterBar ?? this.ncShowFilterBar,
      ccShowPowerRow: ccShowPowerRow == _keep
          ? this.ccShowPowerRow
          : ccShowPowerRow as bool?,
      ccSliderReading: ccSliderReading ?? this.ccSliderReading,
      ccDetailLayout: ccDetailLayout ?? this.ccDetailLayout,
      ccGlassContrast: ccGlassContrast ?? this.ccGlassContrast,
      ccOpenMotion: ccOpenMotion ?? this.ccOpenMotion,
      popoverMotion: popoverMotion ?? this.popoverMotion,
      popoverNetworkDetails:
          popoverNetworkDetails ?? this.popoverNetworkDetails,
      widgetOptions: widgetOptions == null
          ? this.widgetOptions
          : parseScopedOptionMaps(widgetOptions),
      partOptions: nextPartOptions,
      explicitZones: nextZones,
    );
  }

}
