import 'package:denial_design/kit_style.dart';
import 'package:denial_services/kit_action_registry.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dock_look.dart';
import 'dock_metrics.dart';
import 'dock_settings.dart';

export 'dock_settings.dart';

final dockSettingsProvider =
    AsyncNotifierProvider<DockSettingsController, DockSettings>(
      DockSettingsController.new,
    );

class DockSettingsController extends AsyncNotifier<DockSettings> {
  late DockPreferencesStore _store;
  Future<void> _writes = Future.value();
  DockSettings? _pendingWrite;
  bool _writeScheduled = false;

  @override
  Future<DockSettings> build() {
    _store = DockPreferencesStore(DockPreferencesStore.defaultFile());
    return _store.read();
  }

  Future<void> togglePin(DockPin pin, {required bool pinned}) =>
      _updatePins((pins) {
        final key = normalizeAppId(pin.appId);
        final without = pins
            .where((existing) => normalizeAppId(existing.appId) != key)
            .toList();
        return pinned ? [...without, pin] : without;
      });

  /// Moves a pinned entry to [to] using remove-then-insert order, matching the
  /// dock's drag preview.
  Future<void> movePin(int from, int to) => _updatePins((pins) {
    if (from < 0 || from >= pins.length) return pins;
    final copy = [...pins];
    final item = copy.removeAt(from);
    copy.insert(to.clamp(0, copy.length), item);
    return copy;
  });

  /// Pins a running application at [to], so dropping it among the pins keeps
  /// the drop position instead of appending it.
  Future<void> insertPin(DockPin pin, int to) => _updatePins((pins) {
    final key = normalizeAppId(pin.appId);
    final copy = pins
        .where((existing) => normalizeAppId(existing.appId) != key)
        .toList();
    copy.insert(to.clamp(0, copy.length), pin);
    return copy;
  });

  Future<void> setVisibility(DockVisibilityMode visibility) =>
      _update((current) => current.copyWith(visibility: visibility));

  Future<void> setClickAction(DockClickAction action) =>
      _update((current) => current.copyWith(clickAction: action));

  Future<void> setIconSize(double size) =>
      _update((current) => current.copyWith(iconSize: size));

  Future<void> setMagnification({required bool magnification}) =>
      _update((current) => current.copyWith(magnification: magnification));

  Future<void> setMagnificationAmount(double amount) =>
      _update((current) => current.copyWith(magnificationAmount: amount));

  Future<void> setPosition(DockPosition position) =>
      _update((current) => current.copyWith(position: position));

  Future<void> setIconMode(DockIconMode mode) =>
      _update((current) => current.copyWith(iconMode: mode));

  Future<void> setAppearance(DockAppearance appearance) =>
      _update((current) => current.copyWith(appearance: appearance));

  Future<void> setIconOpacity(double opacity) =>
      _update((current) => current.copyWith(iconOpacity: opacity));

  Future<void> setTintColor(String? color) => _update(
    (current) => color == null
        ? current.copyWith(clearTint: true)
        : current.copyWith(tintColor: normalizeTintColor(color)),
  );

  Future<void> setRevealIndicator({required bool show}) =>
      _update((current) => current.copyWith(revealIndicator: show));

  Future<void> setLaunchFeedback(DockLaunchFeedback feedback) =>
      _update((current) => current.copyWith(launchFeedback: feedback));

  Future<void> setIndicatorStyle(DockIndicatorStyle style) =>
      _update((current) => current.copyWith(indicatorStyle: style));

  Future<void> setMultiWindowDots(bool enabled) =>
      _update((current) => current.copyWith(multiWindowDots: enabled));

  /// Puts values a look brings back on the look's own; [keys] are the
  /// names [DockMetrics] knows them under.
  Future<void> followLook(List<String> keys) => _update((current) {
    var next = current;
    var look = current.look;
    for (final key in keys) {
      next = next.following(key);
      look = DockLook.withOverride(look, key, null);
    }
    return next.copyWith(look: look);
  });

  /// What the pointer does to an icon: grow it, light it up, or neither.
  Future<void> setHoverFeedback({
    required bool magnify,
    required bool highlight,
  }) => _update(
    (current) => current.copyWith(
      magnification: magnify,
      look: DockLook.withOverride(
        current.look,
        DockMetrics.highlightKey,
        highlight,
      ),
    ),
  );

  Future<void> setHoverPreviews({required bool enabled}) =>
      _update((current) => current.copyWith(hoverPreviews: enabled));

  Future<void> setPreviewStyle(DockPreviewStyle style) =>
      _update((current) => current.copyWith(previewStyle: style));

  Future<void> setDimInactivePinned({required bool dim}) =>
      _update((current) => current.copyWith(dimInactivePinned: dim));

  /// Sets one value of the capsule's look, or puts it back on the preset
  /// when [value] is null. Structural bar keys (`shape`, `taskTitles`) apply
  /// across looks; cosmetic look overrides stay scoped to the active style.
  Future<void> setLook(String key, Object? value) => _update((current) {
    if (key == DockLook.shapeKey || key == DockMetrics.taskTitlesKey) {
      return current.copyWith(
        look: DockLook.withOverride(current.look, key, value),
      );
    }
    final styleId = kitStyle.value.id;
    final scoped = DockLook.withOverride(
      current.lookByStyle[styleId] ?? const <String, Object?>{},
      key,
      value,
    );
    final nextMap = <String, Map<String, Object?>>{...current.lookByStyle};
    if (scoped.isEmpty) {
      nextMap.remove(styleId);
    } else {
      nextMap[styleId] = scoped;
    }
    return current.copyWith(
      // Clearing a value also clears one an older version kept for every look.
      look: value == null
          ? DockLook.withOverride(current.look, key, null)
          : current.look,
      lookByStyle: Map.unmodifiable(nextMap),
    );
  });

  /// Puts backplate cosmetic overrides back on the preset of the active look.
  Future<void> resetLook() => _update((current) {
    final styleId = kitStyle.value.id;
    final nextMap = <String, Map<String, Object?>>{...current.lookByStyle}
      ..remove(styleId);
    return current.copyWith(
      look: <String, Object?>{
        for (final key in const [DockLook.shapeKey, DockMetrics.taskTitlesKey])
          if (current.look.containsKey(key)) key: current.look[key],
      },
      lookByStyle: Map.unmodifiable(nextMap),
    );
  });

  /// Restores Dock behaviour, style, and layout settings to defaults while
  /// preserving the user's pinned apps, folders, and files.
  Future<void> resetAllDefaults() => _update(
    (current) => DockSettings.defaults.copyWith(
      pinned: current.pinned,
      folders: current.folders,
      files: current.files,
      accessoryOrder: current.accessoryOrder,
      customShortcuts: current.customShortcuts,
      appGroups: current.appGroups,
      recentsOrder: current.recentsOrder,
      parkedRecents: current.parkedRecents,
      dismissedSuggestions: current.dismissedSuggestions,
    ),
  );

  Future<void> upsertAppGroup(DockAppGroup group) =>
      _update((current) => current.withUpsertedAppGroup(group));

  Future<void> removeAppGroup(String id) =>
      _update((current) => current.withoutAppGroup(id));

  Future<void> removeAppFromGroup(String groupId, String appId) =>
      _update((current) => current.withoutAppInGroup(groupId, appId));

  Future<void> setPreviewDelayMs(int delay) =>
      _update((current) => current.copyWith(previewDelayMs: delay));

  Future<void> setPreviewHover(DockPreviewHover hover) =>
      _update((current) => current.copyWith(previewHover: hover));

  Future<void> setScrollReversed({required bool reversed}) =>
      _update((current) => current.copyWith(scrollReversed: reversed));

  Future<void> setScrollWraps({required bool wraps}) =>
      _update((current) => current.copyWith(scrollWraps: wraps));

  Future<void> setShowBadges({required bool show}) =>
      _update((current) => current.copyWith(showBadges: show));

  Future<void> setShowSuggestions({required bool show}) =>
      _update((current) => current.copyWith(showSuggestions: show));

  Future<void> setRecentCount(int count) =>
      _update((current) => current.copyWith(recentCount: count));

  /// Saves the unpinned section and the ids parked outside it. Skipped when
  /// nothing moved, so the dock can call it from a build without writing on
  /// every frame.
  Future<void> setRecentsOrder(List<String> order, List<String> parked) =>
      _update((current) {
        if (_sameOrder(current.recentsOrder, order) &&
            _sameOrder(current.parkedRecents, parked)) {
          return current;
        }
        return current.copyWith(
          recentsOrder: List.unmodifiable(order),
          parkedRecents: List.unmodifiable(parked),
        );
      });

  static bool _sameOrder(List<String> first, List<String> second) {
    if (first.length != second.length) return false;
    for (var i = 0; i < first.length; i++) {
      if (first[i] != second[i]) return false;
    }
    return true;
  }

  Future<void> setScrollAction(DockScrollAction action) =>
      _update((current) => current.copyWith(scrollAction: action));

  Future<void> setMiddleClickAction(DockMiddleClickAction action) =>
      _update((current) => current.copyWith(middleClickAction: action));

  Future<void> setHideScope(DockHideScope scope) =>
      _update((current) => current.copyWith(hideScope: scope));

  Future<void> setRevealDelayMs(int delay) =>
      _update((current) => current.copyWith(revealDelayMs: delay));

  Future<void> setHideDelayMs(int delay) =>
      _update((current) => current.copyWith(hideDelayMs: delay));

  Future<void> setShowProgress({required bool show}) =>
      _update((current) => current.copyWith(showProgress: show));

  Future<void> setShowAttention({required bool show}) =>
      _update((current) => current.copyWith(showAttention: show));

  Future<void> setShowDesktopActions({required bool show}) =>
      _update((current) => current.copyWith(showDesktopActions: show));

  Future<void> setShowActionToasts({required bool show}) =>
      _update((current) => current.copyWith(showActionToasts: show));

  Future<void> setShowAudioIndicator({required bool show}) =>
      _update((current) => current.copyWith(showAudioIndicator: show));

  Future<void> setLockItems({required bool locked}) =>
      _update((current) => current.copyWith(lockItems: locked));

  Future<void> setCurrentWorkspaceOnly({required bool only}) =>
      _update((current) => current.copyWith(currentWorkspaceOnly: only));

  Future<void> setPreviewMiddleClose({required bool close}) =>
      _update((current) => current.copyWith(previewMiddleClose: close));

  Future<void> setAvoidReservedEdge({required bool avoid}) =>
      _update((current) => current.copyWith(avoidReservedEdge: avoid));

  /// Lays a layout another plugin asked for, such as a shell preset, over
  /// the settings. See [DockSettings.withLayout].
  Future<void> applyLayout(Map<String, Object?> changes) =>
      _update((current) => current.withLayout(changes));

  Future<void> setLauncherSide(DockSide side) =>
      _update((current) => current.copyWith(launcherSide: side));

  Future<void> setExtrasSide(DockSide side) =>
      _update((current) => current.copyWith(extrasSide: side));

  Future<void> setShowTrash({required bool show}) =>
      _update((current) => current.copyWith(showTrash: show));

  Future<void> addFolder(DockFolder folder) =>
      _update((current) => current.withFolder(folder));

  Future<void> removeFolder(String path) =>
      _update((current) => current.withoutFolder(path));

  Future<void> addFile(DockFile file) =>
      _update((current) => current.withFile(file));

  Future<void> removeFile(String path) =>
      _update((current) => current.withoutFile(path));

  Future<void> insertAccessoriesAt({
    List<DockFolder> folders = const <DockFolder>[],
    List<DockFile> files = const <DockFile>[],
    List<String> orderedKeys = const <String>[],
    int insertIndex = -1,
  }) => _update(
    (current) => current.withInsertedAccessoriesAt(
      foldersToAdd: folders,
      filesToAdd: files,
      orderedKeys: orderedKeys,
      insertIndex: insertIndex,
    ),
  );

  Future<void> reorderAccessory(String key, int targetIndex) => _update(
    (current) => current.withReorderedAccessory(key, targetIndex),
  );

  Future<void> setFolderView(String path, DockStackMode view) =>
      _update((current) => current.withFolderStack(path, view: view));

  Future<void> setFolderStacked(String path, bool stacked) =>
      _update((current) => current.withFolderStack(path, stacked: stacked));

  Future<void> setFolderSort(String path, DockStackSortMode sort) =>
      _update((current) => current.withFolderStack(path, sort: sort));

  Future<void> setAllMonitors({required bool all}) => _update(
    (current) => current.copyWith(
      monitorMode: all ? DockMonitorMode.all : DockMonitorMode.primaryOnly,
    ),
  );

  Future<void> setMonitorMode(DockMonitorMode mode) =>
      _update((current) => current.copyWith(monitorMode: mode));

  Future<void> setShowMinimizedWindows({required bool show}) =>
      _update((current) => current.copyWith(showMinimizedWindows: show));

  Future<void> setLabelDwellMs(int ms) =>
      _update((current) => current.copyWith(labelDwellMs: ms));

  Future<void> setMaxScale(double scale) =>
      _update((current) => current.copyWith(maxScale: scale));

  Future<void> setMagnificationRadius(double radius) =>
      _update((current) => current.copyWith(magnificationRadius: radius));

  Future<void> setLiftRatio(double ratio) =>
      _update((current) => current.copyWith(liftRatio: ratio));

  Future<void> setHoverAnimationStyle(DockHoverAnimationStyle style) => _update(
    (current) => current.copyWith(
      hoverAnimationStyle: style,
      magnification: style == DockHoverAnimationStyle.magnify
          ? true
          : (style == DockHoverAnimationStyle.none ? false : null),
    ),
  );

  Future<void> setShowUnpinnedRunning({required bool show}) =>
      _update((current) => current.copyWith(showUnpinnedRunning: show));

  Future<void> setCurrentMonitorOnly({required bool only}) =>
      _update((current) => current.copyWith(currentMonitorOnly: only));

  Future<void> setPreviewMaxColumns(int columns) =>
      _update((current) => current.copyWith(previewMaxColumns: columns));

  Future<void> setPreviewShowCloseButton({required bool show}) =>
      _update((current) => current.copyWith(previewShowCloseButton: show));

  Future<void> setShiftClickAction(DockModifierClickAction action) =>
      _update((current) => current.copyWith(shiftClickAction: action));

  Future<void> setCtrlClickAction(DockModifierClickAction action) =>
      _update((current) => current.copyWith(ctrlClickAction: action));

  Future<void> setAltClickAction(DockModifierClickAction action) =>
      _update((current) => current.copyWith(altClickAction: action));

  Future<void> setMetaClickAction(DockModifierClickAction action) =>
      _update((current) => current.copyWith(metaClickAction: action));

  Future<void> setEmptyClickAction(DockEmptyClickAction action) =>
      _update((current) => current.copyWith(emptyClickAction: action));

  Future<void> setEmptyDoubleClickAction(DockEmptyClickAction action) =>
      _update((current) => current.copyWith(emptyDoubleClickAction: action));

  Future<void> setEmptyScrollAction(DockEmptyScrollAction action) =>
      _update((current) => current.copyWith(emptyScrollAction: action));

  Future<void> setDividerGestures(KitPartGestures? gestures) =>
      _update((current) => current.copyWith(dividerGestures: () => gestures));

  Future<void> setPlateGestures(KitPartGestures? gestures) =>
      _update((current) => current.copyWith(plateGestures: () => gestures));

  Future<void> setFolderShowHiddenFiles({required bool show}) =>
      _update((current) => current.copyWith(folderShowHiddenFiles: show));

  Future<void> setFolderMaxFanItems(int count) =>
      _update((current) => current.copyWith(folderMaxFanItems: count));

  Future<void> setFolderGridColumns(int columns) =>
      _update((current) => current.copyWith(folderGridColumns: columns));

  Future<void> setHotkeyAction(DockHotkeyAction action) =>
      _update((current) => current.copyWith(hotkeyAction: action));

  Future<void> setCornerRadiusOverride(double? radius) => _update(
    (current) => radius == null
        ? current.copyWith(clearCornerRadiusOverride: true)
        : current.copyWith(cornerRadiusOverride: radius),
  );

  Future<void> setFloatingMarginOverride(double? margin) => _update(
    (current) => margin == null
        ? current.copyWith(clearFloatingMarginOverride: true)
        : current.copyWith(floatingMarginOverride: margin),
  );

  Future<void> setDistinctFocusedIndicator({required bool distinct}) =>
      _update((current) => current.copyWith(distinctFocusedIndicator: distinct));

  Future<void> addCustomShortcut(DockCustomShortcut shortcut) =>
      _update((current) => current.withCustomShortcut(shortcut));

  Future<void> removeCustomShortcut(String id) =>
      _update((current) => current.withoutCustomShortcut(id));

  Future<void> setPreviewHoverDelayMs(int ms) =>
      _update((current) => current.copyWith(previewHoverDelayMs: ms));

  Future<void> setPreviewThumbSize(double size) =>
      _update((current) => current.copyWith(previewThumbSize: size));

  Future<void> setIndicatorPosition(DockIndicatorPosition pos) =>
      _update((current) => current.copyWith(indicatorPosition: pos));

  Future<void> setIndicatorSize(double size) =>
      _update((current) => current.copyWith(indicatorSize: size));

  Future<void> setAttentionStyle(DockAttentionStyle style) =>
      _update((current) => current.copyWith(attentionStyle: style));

  Future<void> setAutoHideEdgeDepth(double depth) =>
      _update((current) => current.copyWith(autoHideEdgeDepth: depth));

  Future<void> setBaseInset(double inset) =>
      _update((current) => current.copyWith(baseInset: inset));

  Future<void> setTouchEdgeSwipeReveal({required bool reveal}) =>
      _update((current) => current.copyWith(touchEdgeSwipeReveal: reveal));

  Future<void> setTouchEdgeSwipeThreshold(double threshold) =>
      _update((current) => current.copyWith(touchEdgeSwipeThreshold: threshold));

  Future<void> setTouchMagnify({required bool magnify}) =>
      _update((current) => current.copyWith(touchMagnify: magnify));

  Future<void> setTouchLongPressMs(int ms) =>
      _update((current) => current.copyWith(touchLongPressMs: ms));

  Future<void> setTouchLongPressAction(DockTouchLongPressAction action) =>
      _update((current) => current.copyWith(touchLongPressAction: action));

  Future<void> setTouchSwipeInwardAction(DockTouchSwipeAction action) =>
      _update((current) => current.copyWith(touchSwipeInwardAction: action));

  Future<void> setTouchHitSlop(double slop) =>
      _update((current) => current.copyWith(touchHitSlop: slop));

  Future<void> setZones(DockZones zones) => _update(
    (current) => current.withLayout(<String, Object?>{
      'leading': zones.leading,
      'trailing': zones.trailing,
    }),
  );

  Future<void> clearExplicitZones() =>
      _update((current) => current.copyWith(clearZones: true));

  /// Applies an atomic [DockSettings] mutation (such as drag-to-group merge or
  /// dissolving an App Folder back into pinned apps).
  Future<void> replaceSettings(
    DockSettings Function(DockSettings current) update,
  ) => _update(update);

  /// Saves a dragged order and switches the folder to it, since a custom order
  /// only means anything under the `manual` sort.
  Future<void> setFolderOrder(String path, List<String> order) => _update(
    (current) => current.withFolderStack(
      path,
      order: order,
      sort: DockStackSortMode.manual,
    ),
  );

  /// Drops an app from the unpinned section and keeps the launcher's recents
  /// from putting it back. It returns on its next launch, and quitting it
  /// afterwards leaves it in place.
  Future<void> removeRecent(String appId) {
    final key = appIdentity(appId);
    return _update(
      (current) => current.copyWith(
        recentsOrder: List.unmodifiable(
          current.recentsOrder.where((id) => appIdentity(id) != key),
        ),
        parkedRecents: List.unmodifiable(
          current.parkedRecents.where((id) => appIdentity(id) != key),
        ),
        dismissedSuggestions: current.dismissedSuggestions.contains(key)
            ? current.dismissedSuggestions
            : List.unmodifiable([...current.dismissedSuggestions, key]),
      ),
    );
  }

  Future<void> _updatePins(List<DockPin> Function(List<DockPin>) update) =>
      _update(
        (current) =>
            current.copyWith(pinned: List.unmodifiable(update(current.pinned))),
      );

  Future<void> _update(DockSettings Function(DockSettings) update) {
    if (!ref.mounted) return Future.value();
    // Until the file has been read there is nothing to update. Writing
    // defaults here would erase the stored settings.
    final current = state.value;
    if (current == null) return Future.value();
    final next = update(current);
    if (identical(next, current)) return Future.value();
    // Optimistically update UI state immediately so sliders and toggles stay
    // 120Hz responsive while disk persistence coalesces in the background.
    state = AsyncData(next);
    _pendingWrite = next;
    if (_writeScheduled) return _writes;
    _writeScheduled = true;
    final operation = _writes.then((_) async {
      while (_pendingWrite != null) {
        final snapshot = _pendingWrite!;
        _pendingWrite = null;
        await _store.write(snapshot);
      }
      _writeScheduled = false;
    });
    _writes = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {
        _writeScheduled = false;
      },
    );
    return operation;
  }
}
