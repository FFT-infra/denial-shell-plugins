part of 'dock_settings.dart';

extension DockSettingsOps on DockSettings {
  /// The dock's arrangement under the keys a shell preset names: what the
  /// two ends hold, the shape, how the applications are aligned, and the two
  /// switches a taskbar turns. [styleId] is the look of the shell in force,
  /// which decides the shape the user has not set.
  Map<String, Object?> layoutJson(String? styleId) => <String, Object?>{
    'leading': zones.leading,
    'trailing': zones.trailing,
    'shape': lookFor(styleId).shape.name,
    'align': align.key,
    'magnification': metricsFor(styleId).magnify,
    'visibility': visibility.key,
    'showMinimizedWindows': showMinimizedWindows,
  };

  /// These settings with the layout keys [changes] names laid over them.
  /// Keys it leaves out, and values of the wrong kind, change nothing. The
  /// older side settings follow the zones, so the two never disagree.
  DockSettings withLayout(Map<String, Object?> changes) {
    var next = this;
    if (changes['leading'] is List || changes['trailing'] is List) {
      final placed = DockZones.stored(
        changes['leading'],
        changes['trailing'],
        fallback: zones,
      );
      final extras = placed.leads(DockPart.stacks) ?? placed.leads(DockPart.trash);
      next = next.copyWith(
        zones: placed,
        launcherSide: DockSettings._sideOf(placed.leads(DockPart.launcher)),
        extrasSide: DockSettings._sideOf(extras),
        showTrash: extras == null ? null : placed.contains(DockPart.trash),
      );
    }
    final shape = changes['shape'];
    if (shape == DockShape.bar.name || shape == DockShape.floating.name) {
      final look = Map<String, Object?>.of(next.look);
      // Floating is what every preset of the look is, so it needs no
      // override; a stored one would only pin the shape against the look.
      if (shape == DockShape.bar.name) {
        look[DockLook.shapeKey] = shape;
      } else {
        look.remove(DockLook.shapeKey);
      }
      next = next.copyWith(look: look);
    }
    final magnify = changes['magnification'];
    final visible = changes['visibility'];
    final showMin = changes['showMinimizedWindows'];
    final pos = changes['position'];
    final iconSizeRaw = changes['iconSize'];
    final magAmtRaw = changes['magnificationAmount'];
    final rawPins = changes['pins'];
    if (rawPins is List) {
      final parsedPins = <DockPin>[];
      final seenPins = <String>{};
      for (final entry in rawPins) {
        if (entry is! Map) continue;
        final id = entry['id']?.toString() ?? '';
        final appId = entry['appId']?.toString() ?? '';
        final name = entry['name']?.toString() ?? '';
        if (id.isEmpty ||
            appId.isEmpty ||
            !seenPins.add(normalizeAppId(appId))) {
          continue;
        }
        parsedPins.add(
          DockPin(id: id, appId: appId, name: name.isEmpty ? appId : name),
        );
      }
      next = next.copyWith(pinned: List<DockPin>.unmodifiable(parsedPins));
    }
    final rawFolders = changes['folders'];
    if (rawFolders is List) {
      final parsedFolders = <DockFolder>[];
      final seenFolders = <String>{};
      for (final entry in rawFolders) {
        final folder = DockFolder.fromJson(entry);
        if (folder != null &&
            seenFolders.add(normalizeFolderPath(folder.path))) {
          parsedFolders.add(folder);
        }
      }
      next = next.copyWith(
        folders: List<DockFolder>.unmodifiable(parsedFolders),
      );
    }
    final rawGroups = changes['appGroups'];
    if (rawGroups is List) {
      final parsedGroups = <DockAppGroup>[];
      final seenGroups = <String>{};
      for (final entry in rawGroups) {
        final group = DockAppGroup.fromJson(entry);
        if (group != null && seenGroups.add(group.id)) {
          parsedGroups.add(group);
        }
      }
      next = next.copyWith(
        appGroups: List<DockAppGroup>.unmodifiable(parsedGroups),
      );
    }
    return next.copyWith(
      align: changes.containsKey('align')
          ? DockAlign.parse(changes['align'])
          : null,
      position: pos is String ? DockPosition.parse(pos) : null,
      iconSize: iconSizeRaw is num && iconSizeRaw.isFinite
          ? iconSizeRaw
              .toDouble()
              .clamp(DockSettings.minIconSize, DockSettings.maxIconSize)
              .toDouble()
          : null,
      magnificationAmount: magAmtRaw is num && magAmtRaw.isFinite
          ? magAmtRaw
              .toDouble()
              .clamp(
                DockSettings.minMagnificationAmount,
                DockSettings.maxMagnificationAmount,
              )
              .toDouble()
          : null,
      magnification: magnify is bool ? magnify : null,
      visibility: visible is String ? DockVisibilityMode.parse(visible) : null,
      showMinimizedWindows: showMin is bool ? showMin : null,
    );
  }


  DockSettings copyWith({
    List<DockPin>? pinned,
    DockVisibilityMode? visibility,
    DockClickAction? clickAction,
    double? iconSize,
    bool? magnification,
    double? magnificationAmount,
    DockPosition? position,
    DockIconMode? iconMode,
    DockAppearance? appearance,
    double? iconOpacity,
    String? tintColor,
    bool clearTint = false,
    bool? revealIndicator,
    DockLaunchFeedback? launchFeedback,
    DockIndicatorStyle? indicatorStyle,
    bool? multiWindowDots,
    Set<String>? chosen,
    bool? hoverPreviews,
    DockPreviewStyle? previewStyle,
    bool? dimInactivePinned,
    DockPreviewHover? previewHover,
    bool? showBadges,
    bool? showSuggestions,
    DockScrollAction? scrollAction,
    bool? scrollReversed,
    bool? scrollWraps,
    DockSide? launcherSide,
    DockSide? extrasSide,
    bool? showTrash,
    List<DockFolder>? folders,
    List<DockFile>? files,
    List<String>? accessoryOrder,
    List<String>? dismissedSuggestions,
    int? recentCount,
    List<String>? recentsOrder,
    List<String>? parkedRecents,
    DockMiddleClickAction? middleClickAction,
    DockHideScope? hideScope,
    int? revealDelayMs,
    int? hideDelayMs,
    int? previewDelayMs,
    Map<String, Object?>? look,
    Map<String, Map<String, Object?>>? lookByStyle,
    bool? showProgress,
    bool? showAttention,
    bool? showDesktopActions,
    bool? showActionToasts,
    bool? showAudioIndicator,
    bool? lockItems,
    bool? currentWorkspaceOnly,
    bool? previewMiddleClose,
    bool? avoidReservedEdge,
    bool? allMonitors,
    DockMonitorMode? monitorMode,
    bool? showMinimizedWindows,
    DockZones? zones,
    bool clearZones = false,
    DockAlign? align,
    int? labelDwellMs,
    double? maxScale,
    double? magnificationRadius,
    double? liftRatio,
    DockHoverAnimationStyle? hoverAnimationStyle,
    bool? showUnpinnedRunning,
    bool? currentMonitorOnly,
    int? previewMaxColumns,
    bool? previewShowCloseButton,
    DockModifierClickAction? shiftClickAction,
    DockModifierClickAction? ctrlClickAction,
    DockModifierClickAction? altClickAction,
    DockModifierClickAction? metaClickAction,
    DockEmptyClickAction? emptyClickAction,
    DockHotkeyAction? hotkeyAction,
    double? cornerRadiusOverride,
    bool clearCornerRadiusOverride = false,
    double? floatingMarginOverride,
    bool clearFloatingMarginOverride = false,
    bool? distinctFocusedIndicator,
    List<DockCustomShortcut>? customShortcuts,
    List<DockAppGroup>? appGroups,
    int? previewHoverDelayMs,
    double? previewThumbSize,
    DockIndicatorPosition? indicatorPosition,
    double? indicatorSize,
    DockAttentionStyle? attentionStyle,
    double? autoHideEdgeDepth,
    double? baseInset,
    bool? touchEdgeSwipeReveal,
    double? touchEdgeSwipeThreshold,
    bool? touchMagnify,
    int? touchLongPressMs,
    DockTouchLongPressAction? touchLongPressAction,
    DockTouchSwipeAction? touchSwipeInwardAction,
    double? touchHitSlop,
    bool? folderShowHiddenFiles,
    int? folderMaxFanItems,
    int? folderGridColumns,
    DockEmptyClickAction? emptyDoubleClickAction,
    DockEmptyScrollAction? emptyScrollAction,
    KitPartGestures? Function()? dividerGestures,
    KitPartGestures? Function()? plateGestures,
  }) => DockSettings(
    pinned: pinned ?? this.pinned,
    visibility: visibility ?? this.visibility,
    clickAction: clickAction ?? this.clickAction,
    iconSize: DockSettings.clampIconSize(iconSize ?? this.iconSize),
    magnification: magnification ?? this.magnification,
    magnificationAmount: DockSettings.clampMagnification(
      magnificationAmount ?? this.magnificationAmount,
    ),
    position: position ?? this.position,
    iconMode: iconMode ?? this.iconMode,
    appearance: appearance ?? this.appearance,
    iconOpacity: DockSettings.clampIconOpacity(iconOpacity ?? this.iconOpacity),
    tintColor: clearTint ? null : (tintColor ?? this.tintColor),
    revealIndicator: revealIndicator ?? this.revealIndicator,
    launchFeedback: launchFeedback ?? this.launchFeedback,
    indicatorStyle: indicatorStyle ?? this.indicatorStyle,
    multiWindowDots: multiWindowDots ?? this.multiWindowDots,
    hoverPreviews: hoverPreviews ?? this.hoverPreviews,
    previewStyle: previewStyle ?? this.previewStyle,
    dimInactivePinned: dimInactivePinned ?? this.dimInactivePinned,
    previewHover: previewHover ?? this.previewHover,
    showBadges: showBadges ?? this.showBadges,
    showSuggestions: showSuggestions ?? this.showSuggestions,
    scrollAction: scrollAction ?? this.scrollAction,
    scrollReversed: scrollReversed ?? this.scrollReversed,
    scrollWraps: scrollWraps ?? this.scrollWraps,
    launcherSide: launcherSide ?? this.launcherSide,
    extrasSide: extrasSide ?? this.extrasSide,
    showTrash: showTrash ?? this.showTrash,
    folders: folders ?? this.folders,
    files: files ?? this.files,
    accessoryOrder: accessoryOrder ?? this.accessoryOrder,
    dismissedSuggestions: dismissedSuggestions ?? this.dismissedSuggestions,
    recentCount: DockSettings.clampRecentCount(recentCount ?? this.recentCount),
    recentsOrder: recentsOrder ?? this.recentsOrder,
    parkedRecents: parkedRecents ?? this.parkedRecents,
    middleClickAction: middleClickAction ?? this.middleClickAction,
    hideScope: hideScope ?? this.hideScope,
    revealDelayMs: DockSettings.clampDelay(
      revealDelayMs ?? this.revealDelayMs,
      DockSettings.maxRevealDelayMs,
    ),
    hideDelayMs: DockSettings.clampDelay(hideDelayMs ?? this.hideDelayMs, DockSettings.maxHideDelayMs),
    previewDelayMs: DockSettings.clampDelay(
      previewDelayMs ?? this.previewDelayMs,
      DockSettings.maxPreviewDelayMs,
    ),
    showProgress: showProgress ?? this.showProgress,
    showAttention: showAttention ?? this.showAttention,
    showDesktopActions: showDesktopActions ?? this.showDesktopActions,
    showActionToasts: showActionToasts ?? this.showActionToasts,
    showAudioIndicator: showAudioIndicator ?? this.showAudioIndicator,
    lockItems: lockItems ?? this.lockItems,
    currentWorkspaceOnly: currentWorkspaceOnly ?? this.currentWorkspaceOnly,
    previewMiddleClose: previewMiddleClose ?? this.previewMiddleClose,
    avoidReservedEdge: avoidReservedEdge ?? this.avoidReservedEdge,
    monitorMode:
        monitorMode ??
        (allMonitors != null
            ? (allMonitors ? DockMonitorMode.all : DockMonitorMode.primaryOnly)
            : this.monitorMode),
    showMinimizedWindows: showMinimizedWindows ?? this.showMinimizedWindows,
    look: look ?? this.look,
    lookByStyle: lookByStyle ?? this.lookByStyle,
    // Setting one of these values is choosing it over the look's.
    chosen:
        chosen ??
        (iconSize == null &&
                magnification == null &&
                magnificationAmount == null &&
                indicatorStyle == null
            ? this.chosen
            : Set<String>.unmodifiable(<String>{
                ...this.chosen,
                if (iconSize != null) DockMetrics.iconSizeKey,
                if (magnification != null) DockMetrics.magnifyKey,
                if (magnificationAmount != null) DockMetrics.magnifyAmountKey,
                if (indicatorStyle != null) DockMetrics.indicatorKey,
              })),
    explicitZones: clearZones
        ? null
        : (zones ??
              _zonesAfter(
                launcherSide: launcherSide,
                extrasSide: extrasSide,
                showTrash: showTrash,
              )),
    align: align ?? this.align,
    labelDwellMs: DockSettings.clampLabelDwellMs(labelDwellMs ?? this.labelDwellMs),
    maxScale: DockSettings.clampMaxScale(maxScale ?? this.maxScale),
    magnificationRadius: DockSettings.clampMagnificationRadius(
      magnificationRadius ?? this.magnificationRadius,
    ),
    liftRatio: DockSettings.clampLiftRatio(liftRatio ?? this.liftRatio),
    hoverAnimationStyle: hoverAnimationStyle ?? this.hoverAnimationStyle,
    showUnpinnedRunning: showUnpinnedRunning ?? this.showUnpinnedRunning,
    currentMonitorOnly: currentMonitorOnly ?? this.currentMonitorOnly,
    previewMaxColumns: DockSettings.clampPreviewMaxColumns(
      previewMaxColumns ?? this.previewMaxColumns,
    ),
    previewShowCloseButton:
        previewShowCloseButton ?? this.previewShowCloseButton,
    shiftClickAction: shiftClickAction ?? this.shiftClickAction,
    ctrlClickAction: ctrlClickAction ?? this.ctrlClickAction,
    altClickAction: altClickAction ?? this.altClickAction,
    metaClickAction: metaClickAction ?? this.metaClickAction,
    emptyClickAction: emptyClickAction ?? this.emptyClickAction,
    hotkeyAction: hotkeyAction ?? this.hotkeyAction,
    cornerRadiusOverride: clearCornerRadiusOverride
        ? null
        : DockSettings.clampOptionalRadius(cornerRadiusOverride ?? this.cornerRadiusOverride),
    floatingMarginOverride: clearFloatingMarginOverride
        ? null
        : DockSettings.clampOptionalMargin(
            floatingMarginOverride ?? this.floatingMarginOverride,
          ),
    distinctFocusedIndicator:
        distinctFocusedIndicator ?? this.distinctFocusedIndicator,
    customShortcuts: customShortcuts ?? this.customShortcuts,
    appGroups: appGroups ?? this.appGroups,
    previewHoverDelayMs: DockSettings.clampPreviewHoverDelayMs(
      previewHoverDelayMs ?? this.previewHoverDelayMs,
    ),
    previewThumbSize: DockSettings.clampPreviewThumbSize(
      previewThumbSize ?? this.previewThumbSize,
    ),
    indicatorPosition: indicatorPosition ?? this.indicatorPosition,
    indicatorSize: DockSettings.clampIndicatorSize(indicatorSize ?? this.indicatorSize),
    attentionStyle: attentionStyle ?? this.attentionStyle,
    autoHideEdgeDepth: DockSettings.clampAutoHideEdgeDepth(
      autoHideEdgeDepth ?? this.autoHideEdgeDepth,
    ),
    baseInset: DockSettings.clampBaseInset(baseInset ?? this.baseInset),
    touchEdgeSwipeReveal: touchEdgeSwipeReveal ?? this.touchEdgeSwipeReveal,
    touchEdgeSwipeThreshold: DockSettings.clampTouchEdgeSwipeThreshold(
      touchEdgeSwipeThreshold ?? this.touchEdgeSwipeThreshold,
    ),
    touchMagnify: touchMagnify ?? this.touchMagnify,
    touchLongPressMs: DockSettings.clampTouchLongPressMs(
      touchLongPressMs ?? this.touchLongPressMs,
    ),
    touchLongPressAction: touchLongPressAction ?? this.touchLongPressAction,
    touchSwipeInwardAction:
        touchSwipeInwardAction ?? this.touchSwipeInwardAction,
    touchHitSlop: DockSettings.clampTouchHitSlop(touchHitSlop ?? this.touchHitSlop),
    folderShowHiddenFiles:
        folderShowHiddenFiles ?? this.folderShowHiddenFiles,
    folderMaxFanItems: DockSettings.clampFolderMaxFanItems(
      folderMaxFanItems ?? this.folderMaxFanItems,
    ),
    folderGridColumns: DockSettings.clampFolderGridColumns(
      folderGridColumns ?? this.folderGridColumns,
    ),
    emptyDoubleClickAction:
        emptyDoubleClickAction ?? this.emptyDoubleClickAction,
    emptyScrollAction: emptyScrollAction ?? this.emptyScrollAction,
    dividerGestures: dividerGestures != null
        ? dividerGestures()
        : this.dividerGestures,
    plateGestures: plateGestures != null
        ? plateGestures()
        : this.plateGestures,
  );

  /// Stored zones after one of the side settings changed: the part the
  /// setting speaks of moves, everything else keeps its place.
  DockZones? _zonesAfter({
    DockSide? launcherSide,
    DockSide? extrasSide,
    bool? showTrash,
  }) {
    var zones = explicitZones;
    if (zones == null) return null;
    if (launcherSide != null && launcherSide != this.launcherSide) {
      zones = zones.withLauncher(leading: DockSettings._leads(launcherSide));
    }
    final extras = extrasSide ?? this.extrasSide;
    final trash = showTrash ?? this.showTrash;
    if (extras != this.extrasSide || trash != this.showTrash) {
      zones = zones.withExtras(leading: DockSettings._leads(extras), trash: trash);
    }
    return zones;
  }


  DockSettings withFolder(DockFolder folder) {
    final path = normalizeFolderPath(folder.path);
    if (path.isEmpty) return this;
    final existed = folders.any(
      (existing) => normalizeFolderPath(existing.path) == path,
    );
    final without = folders
        .where((existing) => normalizeFolderPath(existing.path) != path)
        .toList();
    final label = folder.label.trim();
    final nextFolders = List<DockFolder>.unmodifiable([
      ...without,
      DockFolder(
        path: path,
        label: label.isEmpty ? folderLabel(path) : label,
        view: folder.view,
        sort: folder.sort,
        order: folder.order,
        stacked: folder.stacked,
      ),
    ]);
    final key = DockAccessoryKey.folderKey(path);
    final nextOrder = !existed && accessoryOrder.isNotEmpty
        ? DockAccessoryKey.normalizeOrder(
            folders: nextFolders,
            files: files,
            customShortcuts: customShortcuts,
            accessoryOrder: [...accessoryOrder, key],
          )
        : accessoryOrder;
    return copyWith(folders: nextFolders, accessoryOrder: nextOrder);
  }

  /// Changes how one folder opens, leaving the others alone.
  DockSettings withFolderStack(
    String path, {
    DockStackMode? view,
    DockStackSortMode? sort,
    List<String>? order,
    bool? stacked,
  }) {
    final key = normalizeFolderPath(path);
    return copyWith(
      folders: List.unmodifiable([
        for (final folder in folders)
          if (normalizeFolderPath(folder.path) != key)
            folder
          else
            DockFolder(
              path: folder.path,
              label: folder.label,
              view: view ?? folder.view,
              sort: sort ?? folder.sort,
              order: order ?? folder.order,
              stacked: stacked ?? folder.stacked,
            ),
      ]),
    );
  }

  /// Adds or replaces a pinned file, keeping the others in place.
  DockSettings withFile(DockFile file) {
    final path = normalizeFolderPath(file.path);
    if (path.isEmpty) return this;
    final existed = files.any(
      (existing) => normalizeFolderPath(existing.path) == path,
    );
    final without = files
        .where((existing) => normalizeFolderPath(existing.path) != path)
        .toList();
    final label = file.label.trim();
    final nextFiles = List<DockFile>.unmodifiable([
      ...without,
      DockFile(path: path, label: label.isEmpty ? folderLabel(path) : label),
    ]);
    final key = DockAccessoryKey.fileKey(path);
    final nextOrder = !existed && accessoryOrder.isNotEmpty
        ? DockAccessoryKey.normalizeOrder(
            folders: folders,
            files: nextFiles,
            customShortcuts: customShortcuts,
            accessoryOrder: [...accessoryOrder, key],
          )
        : accessoryOrder;
    return copyWith(files: nextFiles, accessoryOrder: nextOrder);
  }

  DockSettings withoutFile(String path) {
    final norm = normalizeFolderPath(path);
    final key = DockAccessoryKey.fileKey(norm);
    return copyWith(
      files: List.unmodifiable(
        files.where((file) => normalizeFolderPath(file.path) != norm),
      ),
      accessoryOrder: accessoryOrder.isEmpty
          ? accessoryOrder
          : List.unmodifiable(
              accessoryOrder.where(
                (entry) => DockAccessoryKey.normalizeKey(entry) != key,
              ),
            ),
    );
  }

  /// Adds or replaces a custom command/URL shortcut, preserving order on edit.
  DockSettings withCustomShortcut(DockCustomShortcut shortcut) {
    final cmd = shortcut.command.trim();
    if (cmd.isEmpty) return this;
    final label = shortcut.label.trim().isEmpty ? cmd : shortcut.label.trim();
    final id = shortcut.id.trim().isEmpty
        ? 'shortcut_${cmd.hashCode.toUnsigned(32)}'
        : shortcut.id.trim();
    final cleaned = shortcut.copyWith(id: id, label: label, command: cmd);
    final idx = customShortcuts.indexWhere((s) => s.id == id);
    final next = <DockCustomShortcut>[...customShortcuts];
    if (idx >= 0) {
      next[idx] = cleaned;
    } else {
      next.add(cleaned);
    }
    final nextShortcuts = List<DockCustomShortcut>.unmodifiable(next);
    final nextOrder = idx < 0 && accessoryOrder.isNotEmpty
        ? DockAccessoryKey.normalizeOrder(
            folders: folders,
            files: files,
            customShortcuts: nextShortcuts,
            accessoryOrder: [
              ...accessoryOrder,
              DockAccessoryKey.shortcutKey(id),
            ],
          )
        : accessoryOrder;
    return copyWith(customShortcuts: nextShortcuts, accessoryOrder: nextOrder);
  }

  DockSettings withoutCustomShortcut(String id) {
    final key = DockAccessoryKey.shortcutKey(id);
    return copyWith(
      customShortcuts: List.unmodifiable(
        customShortcuts.where((shortcut) => shortcut.id != id),
      ),
      accessoryOrder: accessoryOrder.isEmpty
          ? accessoryOrder
          : List.unmodifiable(
              accessoryOrder.where(
                (entry) => DockAccessoryKey.normalizeKey(entry) != key,
              ),
            ),
    );
  }

  /// Inserts newly dropped folders and files sequentially at [insertIndex] in
  /// the mixed right-zone [accessoryOrder], preserving [orderedKeys] order.
  DockSettings withInsertedAccessoriesAt({
    List<DockFolder> foldersToAdd = const <DockFolder>[],
    List<DockFile> filesToAdd = const <DockFile>[],
    List<String> orderedKeys = const <String>[],
    int insertIndex = -1,
  }) {
    if (foldersToAdd.isEmpty && filesToAdd.isEmpty) return this;
    final existingFolderPaths = <String>{
      for (final f in folders) normalizeFolderPath(f.path),
    };
    final existingFilePaths = <String>{
      for (final f in files) normalizeFolderPath(f.path),
    };
    final nextFolders = <DockFolder>[...folders];
    for (final folder in foldersToAdd) {
      final norm = normalizeFolderPath(folder.path);
      if (norm.isEmpty || !existingFolderPaths.add(norm)) continue;
      final label = folder.label.trim();
      nextFolders.add(
        DockFolder(
          path: norm,
          label: label.isEmpty ? folderLabel(norm) : label,
          view: folder.view,
          sort: folder.sort,
          order: folder.order,
          stacked: folder.stacked,
        ),
      );
    }
    final nextFiles = <DockFile>[...files];
    for (final file in filesToAdd) {
      final norm = normalizeFolderPath(file.path);
      if (norm.isEmpty || !existingFilePaths.add(norm)) continue;
      final label = file.label.trim();
      nextFiles.add(
        DockFile(path: norm, label: label.isEmpty ? folderLabel(norm) : label),
      );
    }

    final baseOrder = List<String>.of(normalizedAccessoryOrder);
    final rawInsertedKeys = orderedKeys.isNotEmpty
        ? orderedKeys
        : <String>[
            for (final f in foldersToAdd) DockAccessoryKey.folderKey(f.path),
            for (final f in filesToAdd) DockAccessoryKey.fileKey(f.path),
          ];
    final keysToInsert = <String>[];
    final existingSet = baseOrder.toSet();
    for (final raw in rawInsertedKeys) {
      final key = DockAccessoryKey.normalizeKey(raw);
      if (key == null || !existingSet.add(key)) continue;
      keysToInsert.add(key);
    }
    final safeIndex = insertIndex < 0
        ? baseOrder.length
        : insertIndex.clamp(0, baseOrder.length);
    baseOrder.insertAll(safeIndex, keysToInsert);

    final finalFolders = List<DockFolder>.unmodifiable(nextFolders);
    final finalFiles = List<DockFile>.unmodifiable(nextFiles);
    final finalOrder = DockAccessoryKey.normalizeOrder(
      folders: finalFolders,
      files: finalFiles,
      customShortcuts: customShortcuts,
      accessoryOrder: baseOrder,
    );
    return copyWith(
      folders: finalFolders,
      files: finalFiles,
      accessoryOrder: finalOrder,
    );
  }

  /// Reorders an existing accessory entry (`folder:/path`, `file:/path`, or
  /// `shortcut:id`) to [targetIndex] inside the mixed right accessory zone.
  DockSettings withReorderedAccessory(String key, int targetIndex) {
    final normalized = DockAccessoryKey.normalizeKey(key);
    if (normalized == null) return this;
    final order = List<String>.of(normalizedAccessoryOrder);
    final fromIndex = order.indexOf(normalized);
    if (fromIndex < 0) return this;
    final item = order.removeAt(fromIndex);
    final safeTarget = targetIndex.clamp(0, order.length);
    order.insert(safeTarget, item);
    return copyWith(accessoryOrder: List<String>.unmodifiable(order));
  }

  DockSettings withUpsertedAppGroup(DockAppGroup group) {
    final name = group.name.trim();
    if (name.isEmpty) return this;
    final id = group.id.trim().isEmpty
        ? 'group_${name.hashCode.toUnsigned(32)}'
        : group.id.trim();
    final cleaned = group.copyWith(
      id: id,
      name: name,
      appIds: List<String>.unmodifiable(group.appIds.toSet()),
    );
    final idx = appGroups.indexWhere((g) => g.id == id);
    final next = <DockAppGroup>[...appGroups];
    if (idx >= 0) {
      next[idx] = cleaned;
    } else {
      next.add(cleaned);
    }
    return copyWith(appGroups: List.unmodifiable(next));
  }

  DockSettings withoutAppGroup(String id) => copyWith(
    appGroups: List.unmodifiable(appGroups.where((g) => g.id != id)),
  );

  DockSettings withoutAppInGroup(String groupId, String appId) {
    final idx = appGroups.indexWhere((g) => g.id == groupId);
    if (idx < 0) return this;
    final current = appGroups[idx];
    final nextApps = current.appIds
        .where((id) => id != appId)
        .toList(growable: false);
    final next = <DockAppGroup>[...appGroups];
    next[idx] = current.copyWith(appIds: List<String>.unmodifiable(nextApps));
    return copyWith(appGroups: List.unmodifiable(next));
  }

  DockSettings withoutFolder(String path) {
    final key = normalizeFolderPath(path);
    final accKey = DockAccessoryKey.folderKey(key);
    return copyWith(
      folders: List.unmodifiable(
        folders.where((folder) => normalizeFolderPath(folder.path) != key),
      ),
      accessoryOrder: accessoryOrder.isEmpty
          ? accessoryOrder
          : List.unmodifiable(
              accessoryOrder.where(
                (entry) => DockAccessoryKey.normalizeKey(entry) != accKey,
              ),
            ),
    );
  }

}
