part of 'dock_settings.dart';

DockSettings _dockSettingsFromJson(Map<String, dynamic> json) {
    final stored = json['pinnedApplications'];
    final seen = <String>{};
    final pins = <DockPin>[];
    if (stored is List) {
      for (final entry in stored) {
        if (entry is! Map) continue;
        final id = entry['id'];
        final appId = entry['appId'];
        final name = entry['name'];
        if (id is! String ||
            id.isEmpty ||
            appId is! String ||
            appId.isEmpty ||
            name is! String ||
            !seen.add(normalizeAppId(appId))) {
          continue;
        }
        pins.add(DockPin(id: id, appId: appId, name: name));
      }
    }
    final storedFiles = json['files'];
    final files = <DockFile>[];
    final seenFiles = <String>{};
    if (storedFiles is List) {
      for (final entry in storedFiles) {
        final file = DockFile.fromJson(entry);
        if (file == null) continue;
        if (!seenFiles.add(file.path)) continue;
        files.add(file);
      }
    }
    final storedFolders = json['folders'];
    final folders = <DockFolder>[];
    final seenFolders = <String>{};
    if (storedFolders is List) {
      for (final entry in storedFolders) {
        final folder = DockFolder.fromJson(entry);
        if (folder == null) continue;
        if (!seenFolders.add(normalizeFolderPath(folder.path))) continue;
        folders.add(folder);
      }
    }
    final storedShortcuts = json['customShortcuts'];
    final customShortcuts = <DockCustomShortcut>[];
    final seenShortcuts = <String>{};
    if (storedShortcuts is List) {
      for (final entry in storedShortcuts) {
        final shortcut = DockCustomShortcut.fromJson(entry);
        if (shortcut == null) continue;
        if (!seenShortcuts.add(shortcut.id)) continue;
        customShortcuts.add(shortcut);
      }
    }
    final storedAccessoryOrder = json['accessoryOrder'];
    final accessoryOrder = <String>[];
    final seenAccessoryOrder = <String>{};
    if (storedAccessoryOrder is List) {
      for (final entry in storedAccessoryOrder) {
        if (entry is! String) continue;
        final normalized = DockAccessoryKey.normalizeKey(entry);
        if (normalized == null) continue;
        if (seenAccessoryOrder.add(normalized)) accessoryOrder.add(normalized);
      }
    }
    final storedGroups = json['appGroups'];
    final appGroups = <DockAppGroup>[];
    final seenGroups = <String>{};
    if (storedGroups is List) {
      for (final entry in storedGroups) {
        final group = DockAppGroup.fromJson(entry);
        if (group == null) continue;
        if (!seenGroups.add(group.id)) continue;
        appGroups.add(group);
      }
    }
    final storedDismissed = json['dismissedSuggestions'];
    final dismissed = <String>[];
    if (storedDismissed is List) {
      for (final entry in storedDismissed) {
        if (entry is! String || entry.trim().isEmpty) continue;
        final key = appIdentity(entry);
        if (dismissed.contains(key)) continue;
        dismissed.add(key);
      }
    }
    final order = _identityList(json['recentsOrder']);
    final parked = [
      for (final id in _identityList(json['parkedRecents']))
        if (!order.contains(id)) id,
    ];
    final iconSize = json['iconSize'];
    final amount = json['magnificationAmount'];
    final storedChosen = json['chosen'];
    // A file from before the looks had metrics of their own names no
    // choices: a value that is not what every dock started with is taken
    // for the user's, and the rest follow the look.
    final chosen = storedChosen is List
        ? <String>{
            for (final entry in storedChosen)
              if (entry is String) entry,
          }
        : <String>{
            if (iconSize is num &&
                DockSettings.clampIconSize(iconSize.toDouble()) != DockSettings.defaultIconSize)
              DockMetrics.iconSizeKey,
            if (json['magnification'] == false) DockMetrics.magnifyKey,
            if (amount is num && DockSettings.clampMagnification(amount.toDouble()) != 0.6)
              DockMetrics.magnifyAmountKey,
            if (DockIndicatorStyle.parse(
                  json['indicatorStyle'] ??
                      (json['showIndicators'] == false ? 'none' : null),
                ) !=
                DockIndicatorStyle.dot)
              DockMetrics.indicatorKey,
          };
    return DockSettings(
      // An explicit empty list means the user removed every pin.
      pinned: stored is List ? List.unmodifiable(pins) : DockSettings.defaultPins,
      visibility: DockVisibilityMode.parse(json['visibility']),
      clickAction: DockClickAction.parse(json['clickAction']),
      iconSize: DockSettings.clampIconSize(
        iconSize is num ? iconSize.toDouble() : DockSettings.defaultIconSize,
      ),
      magnification: json['magnification'] is bool
          ? json['magnification'] as bool
          : true,
      magnificationAmount: DockSettings.clampMagnification(
        json['magnificationAmount'] is num
            ? (json['magnificationAmount'] as num).toDouble()
            : 0.6,
      ),
      position: DockPosition.parse(json['position']),
      iconMode: DockIconMode.parse(json['iconMode']),
      appearance: DockAppearance.parse(json['appearance']),
      iconOpacity: DockSettings.clampIconOpacity(
        json['iconOpacity'] is num
            ? (json['iconOpacity'] as num).toDouble()
            : 1.0,
      ),
      tintColor: normalizeTintColor(json['tintColor']),
      revealIndicator: json['revealIndicator'] is bool
          ? json['revealIndicator'] as bool
          : true,
      launchFeedback: DockLaunchFeedback.parse(
        json['launchFeedback'] ??
            (json['bounceOnLaunch'] is bool
                ? (json['bounceOnLaunch'] as bool ? 'hop' : 'none')
                : null),
      ),
      indicatorStyle: DockIndicatorStyle.parse(
        json['indicatorStyle'] ??
            (json['showIndicators'] is bool
                ? (json['showIndicators'] as bool ? 'dot' : 'none')
                : null),
      ),
      multiWindowDots: json['multiWindowDots'] == true,
      hoverPreviews: json['hoverPreviews'] is bool
          ? json['hoverPreviews'] as bool
          : true,
      previewStyle: DockPreviewStyle.parse(json['previewStyle']),
      dimInactivePinned: json['dimInactivePinned'] is bool
          ? json['dimInactivePinned'] as bool
          : false,
      previewHover: DockPreviewHover.parse(
        json['previewHover'],
        legacy: json['hoverFocusPreview'],
      ),
      showBadges: json['showBadges'] is bool
          ? json['showBadges'] as bool
          : true,
      showSuggestions: json['showSuggestions'] is bool
          ? json['showSuggestions'] as bool
          : true,
      scrollAction: DockScrollAction.parse(json['scrollAction']),
      scrollReversed: json['scrollReversed'] is bool
          ? json['scrollReversed'] as bool
          : false,
      scrollWraps: json['scrollWraps'] is bool
          ? json['scrollWraps'] as bool
          : false,
      launcherSide: DockSide.parse(
        json['launcherSide'],
        fallback: DockSide.left,
      ),
      extrasSide: DockSide.parse(json['extrasSide']),
      showTrash: json['showTrash'] is bool ? json['showTrash'] as bool : true,
      folders: List.unmodifiable(folders),
      files: List.unmodifiable(files),
      accessoryOrder: List.unmodifiable(accessoryOrder),
      dismissedSuggestions: List.unmodifiable(dismissed),
      recentCount: DockSettings.clampRecentCount(
        json['recentCount'] is num
            ? (json['recentCount'] as num).toInt()
            : DockSettings.defaultRecentCount,
      ),
      recentsOrder: List.unmodifiable(order),
      parkedRecents: List.unmodifiable(parked),
      middleClickAction: DockMiddleClickAction.parse(json['middleClickAction']),
      hideScope: DockHideScope.parse(json['hideScope']),
      revealDelayMs: DockSettings.clampDelay(
        json['revealDelayMs'] is num
            ? (json['revealDelayMs'] as num).toInt()
            : DockSettings.defaultRevealDelayMs,
        DockSettings.maxRevealDelayMs,
      ),
      hideDelayMs: DockSettings.clampDelay(
        json['hideDelayMs'] is num
            ? (json['hideDelayMs'] as num).toInt()
            : DockSettings.defaultHideDelayMs,
        DockSettings.maxHideDelayMs,
      ),
      previewDelayMs: DockSettings.clampDelay(
        json['previewDelayMs'] is num
            ? (json['previewDelayMs'] as num).toInt()
            : DockSettings.defaultPreviewDelayMs,
        DockSettings.maxPreviewDelayMs,
      ),
      showProgress: json['showProgress'] is bool
          ? json['showProgress'] as bool
          : true,
      showAttention: json['showAttention'] is bool
          ? json['showAttention'] as bool
          : true,
      showDesktopActions: json['showDesktopActions'] is bool
          ? json['showDesktopActions'] as bool
          : true,
      showActionToasts: json['showActionToasts'] is bool
          ? json['showActionToasts'] as bool
          : false,
      showAudioIndicator: json['showAudioIndicator'] is bool
          ? json['showAudioIndicator'] as bool
          : false,
      lockItems: json['lockItems'] is bool ? json['lockItems'] as bool : false,
      currentWorkspaceOnly: json['currentWorkspaceOnly'] is bool
          ? json['currentWorkspaceOnly'] as bool
          : false,
      previewMiddleClose: json['previewMiddleClose'] is bool
          ? json['previewMiddleClose'] as bool
          : false,
      avoidReservedEdge: json['avoidReservedEdge'] is bool
          ? json['avoidReservedEdge'] as bool
          : true,
      monitorMode: DockMonitorMode.parse(
        json['monitorMode'],
        fallback: json['allMonitors'] == false
            ? DockMonitorMode.primaryOnly
            : DockMonitorMode.all,
      ),
      showMinimizedWindows: json['showMinimizedWindows'] is bool
          ? json['showMinimizedWindows'] as bool
          : true,
      look: DockLook.cleaned(json['look']),
      lookByStyle: DockSettings._cleanedLookByStyle(json['lookByStyle']),
      chosen: Set<String>.unmodifiable(chosen),
      explicitZones: json['leading'] is List || json['trailing'] is List
          ? DockZones.stored(
              json['leading'],
              json['trailing'],
              fallback: const DockZones(),
            )
          : null,
      align: DockAlign.parse(json['align']),
      labelDwellMs: DockSettings.clampLabelDwellMs(
        json['labelDwellMs'] is num
            ? (json['labelDwellMs'] as num).toInt()
            : DockSettings.defaultLabelDwellMs,
      ),
      maxScale: DockSettings.clampMaxScale(
        json['maxScale'] is num
            ? (json['maxScale'] as num).toDouble()
            : DockSettings.defaultMaxScale,
      ),
      magnificationRadius: DockSettings.clampMagnificationRadius(
        json['magnificationRadius'] is num
            ? (json['magnificationRadius'] as num).toDouble()
            : (json['look'] is Map &&
                      (json['look'] as Map)[DockLook.magnifyRangeKey] is num
                  ? ((json['look'] as Map)[DockLook.magnifyRangeKey] as num)
                        .toDouble()
                  : DockSettings.defaultMagnificationRadius),
      ),
      liftRatio: DockSettings.clampLiftRatio(
        json['liftRatio'] is num
            ? (json['liftRatio'] as num).toDouble()
            : DockSettings.defaultLiftRatio,
      ),
      hoverAnimationStyle: DockHoverAnimationStyle.parse(
        json['hoverAnimationStyle'],
      ),
      showUnpinnedRunning: json['showUnpinnedRunning'] is bool
          ? json['showUnpinnedRunning'] as bool
          : true,
      currentMonitorOnly: json['currentMonitorOnly'] is bool
          ? json['currentMonitorOnly'] as bool
          : false,
      previewMaxColumns: DockSettings.clampPreviewMaxColumns(
        json['previewMaxColumns'] is num
            ? (json['previewMaxColumns'] as num).toInt()
            : DockSettings.defaultPreviewMaxColumns,
      ),
      previewShowCloseButton: json['previewShowCloseButton'] is bool
          ? json['previewShowCloseButton'] as bool
          : true,
      shiftClickAction: DockModifierClickAction.parse(
        json['shiftClickAction'],
        fallback: DockModifierClickAction.newWindow,
      ),
      ctrlClickAction: DockModifierClickAction.parse(
        json['ctrlClickAction'],
        fallback: DockModifierClickAction.none,
      ),
      altClickAction: DockModifierClickAction.parse(
        json['altClickAction'],
        fallback: DockModifierClickAction.none,
      ),
      metaClickAction: DockModifierClickAction.parse(
        json['metaClickAction'],
        fallback: DockModifierClickAction.showInFiles,
      ),
      emptyClickAction: DockEmptyClickAction.parse(json['emptyClickAction']),
      hotkeyAction: DockHotkeyAction.parse(json['hotkeyAction']),
      cornerRadiusOverride: DockSettings.clampOptionalRadius(
        json['cornerRadiusOverride'] is num
            ? (json['cornerRadiusOverride'] as num).toDouble()
            : null,
      ),
      floatingMarginOverride: DockSettings.clampOptionalMargin(
        json['floatingMarginOverride'] is num
            ? (json['floatingMarginOverride'] as num).toDouble()
            : (json['edgeDistance'] is num
                  ? (json['edgeDistance'] as num).toDouble()
                  : null),
      ),
      distinctFocusedIndicator: json['distinctFocusedIndicator'] is bool
          ? json['distinctFocusedIndicator'] as bool
          : true,
      customShortcuts: List.unmodifiable(customShortcuts),
      appGroups: List.unmodifiable(appGroups),
      previewHoverDelayMs: DockSettings.clampPreviewHoverDelayMs(
        json['previewHoverDelayMs'] is num
            ? (json['previewHoverDelayMs'] as num).toInt()
            : DockSettings.defaultPreviewHoverDelayMs,
      ),
      previewThumbSize: DockSettings.clampPreviewThumbSize(
        json['previewThumbSize'] is num
            ? (json['previewThumbSize'] as num).toDouble()
            : DockSettings.defaultPreviewThumbSize,
      ),
      indicatorPosition: DockIndicatorPosition.parse(
        json['indicatorPosition'],
      ),
      indicatorSize: DockSettings.clampIndicatorSize(
        json['indicatorSize'] is num
            ? (json['indicatorSize'] as num).toDouble()
            : DockSettings.defaultIndicatorSize,
      ),
      attentionStyle: DockAttentionStyle.parse(json['attentionStyle']),
      autoHideEdgeDepth: DockSettings.clampAutoHideEdgeDepth(
        json['autoHideEdgeDepth'] is num
            ? (json['autoHideEdgeDepth'] as num).toDouble()
            : DockSettings.defaultAutoHideEdgeDepth,
      ),
      baseInset: DockSettings.clampBaseInset(
        json['baseInset'] is num
            ? (json['baseInset'] as num).toDouble()
            : DockSettings.defaultBaseInset,
      ),
      touchEdgeSwipeReveal: json['touchEdgeSwipeReveal'] is bool
          ? json['touchEdgeSwipeReveal'] as bool
          : true,
      touchEdgeSwipeThreshold: DockSettings.clampTouchEdgeSwipeThreshold(
        json['touchEdgeSwipeThreshold'] is num
            ? (json['touchEdgeSwipeThreshold'] as num).toDouble()
            : DockSettings.defaultTouchEdgeSwipeThreshold,
      ),
      touchMagnify: json['touchMagnify'] is bool
          ? json['touchMagnify'] as bool
          : true,
      touchLongPressMs: DockSettings.clampTouchLongPressMs(
        json['touchLongPressMs'] is num
            ? (json['touchLongPressMs'] as num).toInt()
            : DockSettings.defaultTouchLongPressMs,
      ),
      touchLongPressAction: DockTouchLongPressAction.parse(
        json['touchLongPressAction'],
      ),
      touchSwipeInwardAction: DockTouchSwipeAction.parse(
        json['touchSwipeInwardAction'],
      ),
      touchHitSlop: DockSettings.clampTouchHitSlop(
        json['touchHitSlop'] is num
            ? (json['touchHitSlop'] as num).toDouble()
            : DockSettings.defaultTouchHitSlop,
      ),
      folderShowHiddenFiles: json['folderShowHiddenFiles'] is bool
          ? json['folderShowHiddenFiles'] as bool
          : false,
      folderMaxFanItems: DockSettings.clampFolderMaxFanItems(
        json['folderMaxFanItems'] is num
            ? (json['folderMaxFanItems'] as num).toInt()
            : DockSettings.defaultFolderMaxFanItems,
      ),
      folderGridColumns: DockSettings.clampFolderGridColumns(
        json['folderGridColumns'] is num
            ? (json['folderGridColumns'] as num).toInt()
            : DockSettings.defaultFolderGridColumns,
      ),
      emptyDoubleClickAction: DockEmptyClickAction.parse(
        json['emptyDoubleClickAction'],
      ),
      emptyScrollAction: DockEmptyScrollAction.parse(
        json['emptyScrollAction'],
      ),
      dividerGestures: json['dividerGestures'] is Map
          ? KitPartGestures.fromJson(json['dividerGestures'])
          : null,
      plateGestures: json['plateGestures'] is Map
          ? KitPartGestures.fromJson(json['plateGestures'])
          : null,
    );
  }

/// Atomic, plugin-owned preferences. Unknown keys survive an update and a
/// malformed file is surfaced instead of being silently replaced.
class DockPreferencesStore {
  DockPreferencesStore(this.file) : _io = KitJsonFileStore(file);

  final File file;
  final KitJsonFileStore _io;

  static File defaultFile() {
    final resolved = KitJsonFileStore.pluginFile('denial_dock.json');
    if (resolved == null) {
      throw const FileSystemException('No configuration directory');
    }
    return resolved;
  }

  Future<DockSettings> read() async =>
      DockSettings.fromJson(await _io.readAsync(strict: true));

  Future<void> write(DockSettings settings) async {
    final json = await _io.readAsync(strict: true);
    json['pinnedApplications'] = settings.pinned
        .map((pin) => pin.toJson())
        .toList();
    json['visibility'] = settings.visibility.key;
    json['clickAction'] = settings.clickAction.key;
    json['iconSize'] = settings.iconSize;
    json['magnification'] = settings.magnification;
    json['magnificationAmount'] = settings.magnificationAmount;
    json['position'] = settings.position.key;
    json['iconMode'] = settings.iconMode.key;
    json['appearance'] = settings.appearance.key;
    json['iconOpacity'] = settings.iconOpacity;
    if (settings.tintColor case final tint?) {
      json['tintColor'] = tint;
    } else {
      json.remove('tintColor');
    }
    json['revealIndicator'] = settings.revealIndicator;
    json['launchFeedback'] = settings.launchFeedback.key;
    json['indicatorStyle'] = settings.indicatorStyle.key;
    json['multiWindowDots'] = settings.multiWindowDots;
    json['hoverPreviews'] = settings.hoverPreviews;
    json['previewStyle'] = settings.previewStyle.key;
    json['dimInactivePinned'] = settings.dimInactivePinned;
    json['previewHover'] = settings.previewHover.key;
    json.remove('hoverFocusPreview');
    json.remove('bounceOnLaunch');
    json.remove('showIndicators');
    json['showBadges'] = settings.showBadges;
    json['showSuggestions'] = settings.showSuggestions;
    json['scrollAction'] = settings.scrollAction.key;
    json['scrollReversed'] = settings.scrollReversed;
    json['scrollWraps'] = settings.scrollWraps;
    json['launcherSide'] = settings.launcherSide.key;
    json['extrasSide'] = settings.extrasSide.key;
    json['showTrash'] = settings.showTrash;
    json['folders'] = settings.folders
        .map((folder) => folder.toJson())
        .toList();
    json['files'] = settings.files.map((file) => file.toJson()).toList();
    if (settings.accessoryOrder.isEmpty) {
      json.remove('accessoryOrder');
    } else {
      json['accessoryOrder'] = settings.accessoryOrder;
    }
    if (settings.dismissedSuggestions.isEmpty) {
      json.remove('dismissedSuggestions');
    } else {
      json['dismissedSuggestions'] = settings.dismissedSuggestions;
    }
    json['recentCount'] = settings.recentCount;
    if (settings.recentsOrder.isEmpty) {
      json.remove('recentsOrder');
    } else {
      json['recentsOrder'] = settings.recentsOrder;
    }
    if (settings.parkedRecents.isEmpty) {
      json.remove('parkedRecents');
    } else {
      json['parkedRecents'] = settings.parkedRecents;
    }
    json['middleClickAction'] = settings.middleClickAction.key;
    json['hideScope'] = settings.hideScope.key;
    json['revealDelayMs'] = settings.revealDelayMs;
    json['hideDelayMs'] = settings.hideDelayMs;
    json['previewDelayMs'] = settings.previewDelayMs;
    json['showProgress'] = settings.showProgress;
    json['showAttention'] = settings.showAttention;
    json['showDesktopActions'] = settings.showDesktopActions;
    json['showActionToasts'] = settings.showActionToasts;
    json['showAudioIndicator'] = settings.showAudioIndicator;
    json['lockItems'] = settings.lockItems;
    json['currentWorkspaceOnly'] = settings.currentWorkspaceOnly;
    json['previewMiddleClose'] = settings.previewMiddleClose;
    json['avoidReservedEdge'] = settings.avoidReservedEdge;
    json['monitorMode'] = settings.monitorMode.key;
    json['allMonitors'] = settings.allMonitors;
    json['showMinimizedWindows'] = settings.showMinimizedWindows;
    if (settings.look.isEmpty) {
      json.remove('look');
    } else {
      json['look'] = settings.look;
    }
    if (settings.lookByStyle.isEmpty) {
      json.remove('lookByStyle');
    } else {
      json['lookByStyle'] = settings.lookByStyle;
    }
    json['chosen'] = settings.chosen.toList()..sort();
    // A dock that never had its zones set keeps a file without them, and so
    // keeps following the side settings.
    final zones = settings.explicitZones;
    if (zones == null) {
      json.remove('leading');
      json.remove('trailing');
    } else {
      json['leading'] = zones.leading;
      json['trailing'] = zones.trailing;
    }
    if (settings.align == DockAlign.packed) {
      json.remove('align');
    } else {
      json['align'] = settings.align.key;
    }
    json['labelDwellMs'] = settings.labelDwellMs;
    json['maxScale'] = settings.maxScale;
    json['magnificationRadius'] = settings.magnificationRadius;
    json['liftRatio'] = settings.liftRatio;
    json['hoverAnimationStyle'] = settings.hoverAnimationStyle.key;
    json['showUnpinnedRunning'] = settings.showUnpinnedRunning;
    json['currentMonitorOnly'] = settings.currentMonitorOnly;
    json['previewMaxColumns'] = settings.previewMaxColumns;
    json['previewShowCloseButton'] = settings.previewShowCloseButton;
    json['shiftClickAction'] = settings.shiftClickAction.key;
    json['ctrlClickAction'] = settings.ctrlClickAction.key;
    json['altClickAction'] = settings.altClickAction.key;
    json['metaClickAction'] = settings.metaClickAction.key;
    json['emptyClickAction'] = settings.emptyClickAction.key;
    json['hotkeyAction'] = settings.hotkeyAction.key;
    if (settings.cornerRadiusOverride case final radius?) {
      json['cornerRadiusOverride'] = radius;
    } else {
      json.remove('cornerRadiusOverride');
    }
    if (settings.floatingMarginOverride case final margin?) {
      json['floatingMarginOverride'] = margin;
    } else {
      json.remove('floatingMarginOverride');
    }
    json['distinctFocusedIndicator'] = settings.distinctFocusedIndicator;
    if (settings.customShortcuts.isEmpty) {
      json.remove('customShortcuts');
    } else {
      json['customShortcuts'] = settings.customShortcuts
          .map((shortcut) => shortcut.toJson())
          .toList();
    }
    if (settings.appGroups.isEmpty) {
      json.remove('appGroups');
    } else {
      json['appGroups'] = settings.appGroups
          .map((group) => group.toJson())
          .toList();
    }
    json['previewHoverDelayMs'] = settings.previewHoverDelayMs;
    json['previewThumbSize'] = settings.previewThumbSize;
    json['indicatorPosition'] = settings.indicatorPosition.key;
    json['indicatorSize'] = settings.indicatorSize;
    json['attentionStyle'] = settings.attentionStyle.key;
    json['autoHideEdgeDepth'] = settings.autoHideEdgeDepth;
    json['baseInset'] = settings.baseInset;
    json['touchEdgeSwipeReveal'] = settings.touchEdgeSwipeReveal;
    json['touchEdgeSwipeThreshold'] = settings.touchEdgeSwipeThreshold;
    json['touchMagnify'] = settings.touchMagnify;
    json['touchLongPressMs'] = settings.touchLongPressMs;
    json['touchLongPressAction'] = settings.touchLongPressAction.key;
    json['touchSwipeInwardAction'] = settings.touchSwipeInwardAction.key;
    json['touchHitSlop'] = settings.touchHitSlop;
    json['folderShowHiddenFiles'] = settings.folderShowHiddenFiles;
    json['folderMaxFanItems'] = settings.folderMaxFanItems;
    json['folderGridColumns'] = settings.folderGridColumns;
    json['emptyDoubleClickAction'] = settings.emptyDoubleClickAction.key;
    json['emptyScrollAction'] = settings.emptyScrollAction.key;
    if (settings.dividerGestures case final dg?) {
      json['dividerGestures'] = dg.toJson();
    } else {
      json.remove('dividerGestures');
    }
    if (settings.plateGestures case final pg?) {
      json['plateGestures'] = pg.toJson();
    } else {
      json.remove('plateGestures');
    }
    await _io.writeAsync(json);
  }
}
