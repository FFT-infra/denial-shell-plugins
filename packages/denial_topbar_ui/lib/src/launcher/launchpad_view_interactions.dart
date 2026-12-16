part of 'launchpad_view.dart';

extension _LaunchpadViewInteractions on _LaunchpadViewState {
  void _updateItemDrag(Offset localPos, Size screen) {
    if (_dragEntry == null) return;
    final entry = _dragEntry!;
    final globalPos = _localToGlobal(localPos);
    if (!entry.isFolder && !_batchMode) {
      final app = _lastAppById[entry.appId!];
      final nearDockEdge = localPos.dy >= screen.height - 82;
      if (nearDockEdge && !_crossDragActive) {
        _crossDragActive = true;
        shellCrossSurfaceDragBus.beginDrag(
          ShellDragPayload(
            kind: ShellDragPayloadKind.launcherApp,
            id: entry.appId!,
            sourceSurfaceId: 'omni.launchpad',
            label: app?.name ?? entry.appId!,
            extra: <String, Object?>{'appId': app?.appId ?? entry.appId!},
          ),
          ShellDragPoint(globalPos.dx, globalPos.dy),
        );
      } else if (_crossDragActive) {
        if (!nearDockEdge) {
          _crossDragActive = false;
          shellCrossSurfaceDragBus.cancelDrag();
        } else {
          shellCrossSurfaceDragBus.updatePointer(
            ShellDragPoint(globalPos.dx, globalPos.dy),
          );
        }
      }
    }

    const edgeZone = 62.0;
    final nextEdgeDir = localPos.dx < edgeZone
        ? -1
        : (localPos.dx > screen.width - edgeZone ? 1 : 0);
    if (nextEdgeDir != _edgeFlipDir) {
      _edgeFlipDir = nextEdgeDir;
      _edgeFlipTimer?.cancel();
      if (nextEdgeDir != 0) {
        _edgeFlipTimer = Timer.periodic(
          const Duration(milliseconds: 650),
          (_) {
            if (!mounted || _pointerMode != _PointerMode.itemDrag) return;
            final maxPages = _lastPages.length + 1;
            final next = (_currentPage + _edgeFlipDir).clamp(0, maxPages - 1);
            if (next != _currentPage) {
              KitHaptics.tick();
              _goToPage(next, maxPages);
            }
          },
        );
      }
    }

    int? nextMergePage;
    int? nextMergeLocal;
    int? nextReorderLocal;
    final hit = _hitTestGridSlot(localPos);
    if (hit != null) {
      final pageItems = _currentPage < _lastPages.length
          ? _lastPages[_currentPage]
          : const <LaunchpadGridEntry>[];
      if (hit.local < pageItems.length) {
        final target = pageItems[hit.local];
        final isSelf =
            target.key == entry.key || _batchSelectedKeys.contains(target.key);
        if (!isSelf && hit.inMergeBox && !entry.isFolder) {
          nextMergePage = _currentPage;
          nextMergeLocal = hit.local;
        } else {
          nextReorderLocal = hit.local;
        }
      } else {
        nextReorderLocal = pageItems.length;
      }
    }

    _mutate(() {
      _cursor = null;
      _dragPointerGlobal = localPos;
      _dragMergeTargetPage = nextMergePage;
      _dragMergeTargetLocal = nextMergeLocal;
      _dragHoverReorderLocal = nextMergeLocal == null ? nextReorderLocal : null;
    });
  }

  void _finishItemDrag({required bool zh}) {
    _edgeFlipTimer?.cancel();
    _edgeFlipDir = 0;

    final wasCrossDrag = _crossDragActive;
    if (_crossDragActive) {
      _crossDragActive = false;
      shellCrossSurfaceDragBus.endDrag(commit: true);
    }

    final entry = _dragEntry;
    final releasePos = _dragPointerGlobal;
    final fromPage = _dragSourcePage;
    final fromLocal = _dragSourceLocal;
    final handoffFolder = _handoffFromFolderId;
    final mergePage = _dragMergeTargetPage;
    final mergeLocal = _dragMergeTargetLocal;
    final reorderLocal = _dragHoverReorderLocal;
    final perPage = shellLaunchpadPrefs.perPage;

    final isBatchDrag =
        _batchMode &&
        entry != null &&
        !entry.isFolder &&
        _batchSelectedKeys.contains(entry.key) &&
        _batchSelectedKeys.length > 1;
    final batchKeys = isBatchDrag
        ? _batchSelectedKeys.toList()
        : const <String>[];
    final batchAppIds = isBatchDrag
        ? <String>[
            for (final k in batchKeys)
              if (k.startsWith('app:')) k.substring(4),
          ]
        : (entry != null && !entry.isFolder
              ? <String>[entry.appId!]
              : <String>[]);

    _mutate(() {
      _dragEntry = null;
      _dragSourcePage = null;
      _dragSourceLocal = null;
      _handoffFromFolderId = null;
      _dragPointerGlobal = null;
      _dragMergeTargetPage = null;
      _dragMergeTargetLocal = null;
      _dragHoverReorderLocal = null;
    });

    if (entry == null || releasePos == null || wasCrossDrag) return;

    final result = commitLaunchpadDragDrop(
      store: shellLaunchpadLayout,
      entry: entry,
      currentPage: _currentPage,
      currentPageLength: _currentPage < _lastPages.length
          ? _lastPages[_currentPage].length
          : 0,
      perPage: perPage,
      zh: zh,
      fromPage: fromPage,
      fromLocal: fromLocal,
      handoffFolderId: handoffFolder,
      mergePage: mergePage,
      mergeLocal: mergeLocal,
      reorderLocal: reorderLocal,
      isBatchDrag: isBatchDrag,
      batchKeys: batchKeys,
      batchAppIds: batchAppIds,
    );
    if (result.dest != null) KitHaptics.tick();
    if (isBatchDrag) _toggleBatchMode(false);
    final dest = result.dest;
    final merging = result.merging;

    final livePages = shellLaunchpadLayout.pages;
    final targetPage = (dest?.page ?? _currentPage).clamp(
      0,
      math.max<int>(0, livePages.length - 1),
    );
    _goToPage(targetPage, math.max(1, livePages.length));

    if (dest != null && shellLaunchpadPrefs.animationsEnabled) {
      final destRect = _cellLocalRect(dest.local);
      if (destRect != null) {
        _mutate(() {
          _landing = LaunchpadDragLandingState(
            entry: entry,
            iconId: entry.isFolder
                ? ''
                : (_lastAppById[entry.appId!]?.appId ?? entry.appId!),
            folderIconIds: entry.isFolder
                ? <String>[
                    for (final id in entry.folderAppIds)
                      _lastAppById[id]?.appId ?? id,
                  ]
                : const <String>[],
            fromCenter: releasePos,
            toCenter: Offset(destRect.center.dx, destRect.center.dy - 10),
            iconSize: _lastIconSize,
            merging: merging,
          );
        });
        _landingCtrl.forward(from: 0);
      }
    }
  }

  void _beginFolderHandoffDrag(
    String folderId,
    String appId,
    Offset globalPos,
  ) {
    _mutate(() {
      _openFolderId = null;
      _openFolderOriginRect = null;
      _pointerMode = _PointerMode.itemDrag;
      _suppressNextTap = true;
      _handoffFromFolderId = folderId;
      _dragSourcePage = null;
      _dragSourceLocal = null;
      _dragEntry = LaunchpadGridEntry.app(appId);
      _dragPointerGlobal = globalPos;
    });
  }

  void _showMenu(
    Offset anchor,
    List<LaunchpadMenuAction> actions, {
    bool isLocal = false,
  }) {
    _mutate(() {
      _menuAnchor = isLocal ? anchor : _globalToLocal(anchor);
      _menuActions = actions;
    });
  }

  void _pinAppToDock(String desktopId) {
    final app = _lastAppById[desktopId];
    unawaited(
      shellActions.dispatch(
        ShellActionEnvelope(
          id: 'dock.toggle_pin',
          params: <String, Object?>{
            'id': desktopId,
            'appId': app?.appId ?? desktopId,
            'name': app?.name ?? desktopId,
          },
        ),
      ),
    );
  }

  void _showAppMenu(
    String appId,
    Offset anchor, {
    String? insideFolderId,
    bool showInLayoutOption = false,
    bool isLocal = false,
    required bool zh,
  }) => _showMenu(
    anchor,
    buildLaunchpadAppMenuActions(
      appId: appId,
      zh: zh,
      batchMode: _batchMode,
      insideFolderId: insideFolderId,
      showInLayoutOption: showInLayoutOption,
      onLaunch: () => _launchApp(appId),
      onPinToDock: () => _pinAppToDock(appId),
      onShowInLayout: () => _showInLayout(appId),
      onToggleBatch: () =>
          _toggleBatchMode(!_batchMode, initialKey: 'app:$appId'),
      onOpenSettings: _openSettings,
    ),
    isLocal: isLocal,
  );

  void _showFolderMenu(
    LaunchpadGridEntry folder,
    int localIndex,
    Offset anchor, {
    required bool zh,
  }) => _showMenu(
    anchor,
    buildLaunchpadFolderMenuActions(
      folderId: folder.folderId!,
      zh: zh,
      onOpen: () => _openFolder(folder.folderId!, localIndex: localIndex),
      onRename: () => _openFolder(
        folder.folderId!,
        localIndex: localIndex,
        startEditingName: true,
      ),
    ),
  );

  void _showBlankMenu(Offset anchor, {required bool zh}) => _showMenu(
    anchor,
    buildLaunchpadBlankMenuActions(
      zh: zh,
      jiggleMode: _jiggleMode,
      onToggleEdit: () => _toggleBatchMode(!_jiggleMode),
      onSortAZ: () => shellLaunchpadLayout.alphabetizeOrder(
        (id) => _lastAppById[id]?.name ?? id,
        perPage: shellLaunchpadPrefs.perPage,
      ),
      onOpenSettings: _openSettings,
    ),
  );

  Widget _buildFolderOverlay(
    LaunchpadGridEntry openFolder, {
    required List<LaunchableApplication> sortedApps,
    required double iconSize,
    required LaunchpadPrefsStore prefs,
    required bool lightText,
    required bool zh,
    required int? openFolderPage,
    required int? openFolderLocal,
  }) => LaunchpadFolderOverlay(
    folder: openFolder,
    appTitles: <String, String>{for (final a in sortedApps) a.id: a.name},
    appIconIds: <String, String>{for (final a in sortedApps) a.id: a.appId},
    services: widget.services,
    iconSize: iconSize,
    labelFontSize: prefs.labelFontSize,
    showLabels: prefs.showLabels,
    lightText: lightText,
    lockLayout: prefs.lockLayout,
    zh: zh,
    animationsEnabled: prefs.animationsEnabled,
    originRect: _openFolderOriginRect,
    startEditingName: _openFolderEditName,
    openedByKeyboard: _openFolderByKeyboard,
    highlightAppId: _openFolderHighlightAppId,
    onLaunchApp: _launchApp,
    onRename: (name) =>
        shellLaunchpadLayout.renameFolder(openFolder.folderId!, name),
    onReorderApp: (from, to) => shellLaunchpadLayout.reorderInsideFolder(
      openFolder.folderId!,
      from,
      to,
    ),
    onBeginHandoffDrag: (appId, pos) =>
        _beginFolderHandoffDrag(openFolder.folderId!, appId, pos),
    onSecondaryTapApp: (appId, pos) => _showAppMenu(
      appId,
      pos,
      insideFolderId: openFolder.folderId,
      isLocal: true,
      zh: zh,
    ),
    onClose: () => _mutate(() {
      _openFolderId = null;
      _openFolderOriginRect = null;
      _openFolderEditName = false;
      _openFolderByKeyboard = false;
      _openFolderHighlightAppId = null;
      if (openFolderPage != null && openFolderLocal != null) {
        _cursor = LaunchpadGridCursor(openFolderPage, openFolderLocal);
      }
      _rootFocus.requestFocus();
    }),
  );
}
