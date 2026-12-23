part of 'launchpad_view.dart';

extension _LaunchpadViewInteractions on _LaunchpadViewState {
  Rect? _cellLocalRect(int localIndex) {
    final area = _gridAreaLocalRect();
    if (area == null) return null;
    final b = launchpadCellBounds(
      areaLeft: area.left,
      areaTop: area.top,
      areaWidth: area.width,
      areaHeight: area.height,
      horizPad: _lastHorizPad,
      columns: _lastCols,
      rows: _lastRows,
      localIndex: localIndex,
      columnSpacing: _lastColGap,
      rowSpacing: _lastRowGap,
    );
    return Rect.fromLTWH(b.left, b.top, b.width, b.height);
  }

  ({int local, bool inMergeBox})? _hitTestGridSlot(Offset localPos) {
    final area = _gridAreaLocalRect();
    if (area == null) return null;
    final prefs = shellLaunchpadPrefs;
    final currentMergeSlot =
        (_displayedPreview.isMerge && _displayedPreview.page == _currentPage)
        ? _displayedPreview.local
        : null;
    return launchpadHitTestSlot(
      posX: localPos.dx,
      posY: localPos.dy,
      areaLeft: area.left,
      areaTop: area.top,
      areaWidth: area.width,
      areaHeight: area.height,
      horizPad: _lastHorizPad,
      iconSize: _lastIconSize,
      columns: _lastCols,
      rows: _lastRows,
      columnSpacing: _lastColGap,
      rowSpacing: _lastRowGap,
      folderDropZoneScale: prefs.folderDropZoneScale,
      currentlyMergingSlot: currentMergeSlot,
    );
  }

  /// Resets transient interaction state when the permanently warm Launchpad
  /// host is re-presented (`warmOpenEpoch` incremented), preserving the warm
  /// mounted grid and cached bitmaps for instant 0ms re-open.
  void _onWarmReopen() {
    _closing = false;
    _edgeFlipTimer?.cancel();
    _longPressTimer?.cancel();
    _hoverPreviewTimer?.cancel();
    _creationHoldTimer?.cancel();
    _wheelSnapTimer?.cancel();
    _highlightTimer?.cancel();
    if (_crossDragActive) {
      _crossDragActive = false;
      shellCrossSurfaceDragBus.cancelDrag();
    }
    if (_dockPeeked) {
      _dockPeeked = false;
      shellLaunchpadRuntime.setDockPeek(false);
    }
    if (_searchCtrl.text.isNotEmpty) _searchCtrl.clear();
    _snapCtrl.stop();
    _landingCtrl.stop();
    _dissolveCtrl.stop();
    _mergeCtrl.stop();
    _jiggleCtrl.stop();
    _jiggleCtrl.value = 0.5;
    _dragPointerNotifier.value = null;
    final targetPage = shellLaunchpadPrefs.rememberLastPage
        ? shellLaunchpadLayout.lastPage
        : 0;
    final maxPages = math.max(1, _lastPages.length);
    final clampedPage = targetPage.clamp(0, maxPages - 1);
    _mutate(() {
      _currentPage = clampedPage;
      _openFolderId = null;
      _openFolderOriginRect = null;
      _openFolderEditName = false;
      _openFolderByKeyboard = false;
      _openFolderHighlightAppId = null;
      _menuActions = null;
      _menuAnchor = null;
      _cursor = null;
      _highlightedAppKey = null;
      _jiggleMode = false;
      _batchMode = false;
      _batchSelectedKeys.clear();
      _pointerMode = _PointerMode.idle;
      _pointerDownPos = null;
      _suppressNextTap = false;
      _dragEntry = null;
      _dragSourcePage = null;
      _dragSourceLocal = null;
      _handoffFromFolderId = null;
      _displayedPreview = const LaunchpadDropPreview.none();
      _pendingPreview = null;
      _holdCreationTargetKey = null;
      _edgeFlipDir = 0;
      _landing = null;
      _dissolve = null;
      _mergeLanding = null;
    });
    _scrollXNotifier.value = -clampedPage * _pageStride;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  /// Interruptible mid-flight drag-landing retargeting: grabbing a tile while
  /// its `180ms` landing glide is still in progress cancels the glide and
  /// immediately resumes dragging from the active pointer position.
  bool _tryInterceptMidFlightLanding(
    Offset localPos,
    Size screen,
    List<LaunchpadGridEntry> pageItems,
  ) {
    final active = _landing;
    if (active == null || active.merging || shellLaunchpadPrefs.lockLayout) {
      return false;
    }
    final t = Curves.easeOutCubic.transform(_landingCtrl.value);
    final curCenter = Offset.lerp(active.fromCenter, active.toCenter, t)!;
    if ((localPos - curCenter).distance > _lastIconSize * 0.72) {
      return false;
    }
    final localIdx = pageItems.indexWhere((e) => e.key == active.entry.key);
    if (localIdx < 0) return false;
    _landingCtrl.stop();
    _mutate(() {
      _landing = null;
      _pointerMode = _PointerMode.itemDrag;
      _suppressNextTap = true;
      _dragSourcePage = _currentPage;
      _dragSourceLocal = localIdx;
      _handoffFromFolderId = null;
      _dragEntry = pageItems[localIdx];
      _displayedPreview = const LaunchpadDropPreview.none();
      _pendingPreview = null;
      _cursor = null;
    });
    _updateItemDrag(localPos, screen);
    return true;
  }

  void _goToPage(int page, int maxPages, {bool animated = true}) {
    final target = page.clamp(0, math.max<int>(0, maxPages - 1)).toInt();
    final pageChanged = _currentPage != target;
    _currentPage = target;
    if (shellLaunchpadPrefs.rememberLastPage && target < _lastPages.length) {
      shellLaunchpadLayout.setLastPage(target);
    }
    final destX = -target * _pageStride;
    if (!animated || !shellLaunchpadPrefs.animationsEnabled) {
      _snapCtrl.stop();
      _scrollXNotifier.value = destX;
      if (pageChanged && mounted) _mutate(() {});
      return;
    }
    _snapFromX = _scrollXNotifier.value;
    _snapToX = destX;
    if (pageChanged && mounted) _mutate(() {});
    _snapCtrl.forward(from: 0);
  }

  void _applyRubberBandScroll(double rawOffset, int maxPages) {
    final minX = -math.max<int>(0, maxPages - 1) * _pageStride;
    const maxX = 0.0;
    double clamped = rawOffset;
    if (rawOffset > maxX) {
      clamped = maxX +
          launchpadRubberBand(
            rawOffset - maxX,
            limit: _lastViewportWidth * 0.22,
          );
    } else if (rawOffset < minX) {
      clamped = minX +
          launchpadRubberBand(
            rawOffset - minX,
            limit: _lastViewportWidth * 0.22,
          );
    }
    _scrollXNotifier.value = clamped;
  }

  void _handlePointerScroll(PointerScrollEvent event, int pageCount) {
    if (_openFolderId != null ||
        _menuActions != null ||
        _searchCtrl.text.isNotEmpty ||
        pageCount <= 1) {
      return;
    }
    final dx = event.scrollDelta.dx;
    final dy = event.scrollDelta.dy;
    final raw = dx.abs() > dy.abs() ? dx : dy;
    if (raw.abs() < 0.5) return;
    final dir = shellLaunchpadPrefs.naturalScrollPaging ? -1.0 : 1.0;
    final deltaX = raw * dir * 2.2 * shellLaunchpadPrefs.scrollSensitivity;

    if (!_wheelScrolling) {
      _snapCtrl.stop();
      _wheelScrolling = true;
      _wheelStartScrollX = _scrollXNotifier.value;
      _wheelAccumX = 0;
    }
    _wheelAccumX += deltaX;
    _wheelLastDelta = deltaX;
    _applyRubberBandScroll(_wheelStartScrollX + _wheelAccumX, pageCount);

    _wheelSnapTimer?.cancel();
    _wheelSnapTimer = Timer(const Duration(milliseconds: 130), () {
      if (!mounted) return;
      final threshold = _pageStride * 0.14;
      var target = _currentPage;
      if (_wheelAccumX < -threshold || _wheelLastDelta < -28) {
        target = _currentPage + 1;
      } else if (_wheelAccumX > threshold || _wheelLastDelta > 28) {
        target = _currentPage - 1;
      }
      _wheelScrolling = false;
      _wheelAccumX = 0;
      _goToPage(target, pageCount);
    });
  }

  void _handlePanZoomStart(PointerPanZoomStartEvent event, int pageCount) {
    if (_openFolderId != null ||
        _menuActions != null ||
        _searchCtrl.text.isNotEmpty ||
        pageCount <= 1) {
      return;
    }
    _snapCtrl.stop();
    _panZoomActive = true;
    _panZoomStartScrollX = _scrollXNotifier.value;
    _panZoomAccumX = 0;
    _panZoomLastDelta = 0;
  }

  void _handlePanZoomUpdate(PointerPanZoomUpdateEvent event, int pageCount) {
    if (!_panZoomActive || pageCount <= 1) return;
    final dir = shellLaunchpadPrefs.naturalScrollPaging ? 1.0 : -1.0;
    final deltaX =
        event.localPanDelta.dx * dir * shellLaunchpadPrefs.scrollSensitivity;
    if (deltaX.abs() < 0.2) return;
    _panZoomAccumX += deltaX;
    _panZoomLastDelta = deltaX;
    _applyRubberBandScroll(_panZoomStartScrollX + _panZoomAccumX, pageCount);
  }

  void _handlePanZoomEnd(PointerPanZoomEndEvent event, int pageCount) {
    if (!_panZoomActive) return;
    _panZoomActive = false;
    final threshold = _pageStride * 0.14;
    var target = _currentPage;
    if (_panZoomAccumX < -threshold || _panZoomLastDelta < -10) {
      target = _currentPage + 1;
    } else if (_panZoomAccumX > threshold || _panZoomLastDelta > 10) {
      target = _currentPage - 1;
    }
    _panZoomAccumX = 0;
    _goToPage(target, pageCount);
  }

  void _requestDropPreview(LaunchpadDropPreview requested) {
    final decision = decideLaunchpadDropPreviewTransition(
      displayed: _displayedPreview,
      pending: _pendingPreview,
      requested: requested,
    );
    if (decision.cancelPendingTimer) {
      _hoverPreviewTimer?.cancel();
      _hoverPreviewTimer = null;
      _pendingPreview = null;
    }
    if (decision.immediate != null &&
        decision.immediate != _displayedPreview) {
      _mutate(() => _displayedPreview = decision.immediate!);
    }
    if (decision.delayed != null) {
      final delayed = decision.delayed!;
      _pendingPreview = delayed;
      _hoverPreviewTimer = Timer(
        const Duration(milliseconds: kLaunchpadHoverUpdateDelayMs),
        () {
          if (!mounted || _pointerMode != _PointerMode.itemDrag) return;
          final ready = _pendingPreview;
          _pendingPreview = null;
          if (ready != null && ready != _displayedPreview) {
            _mutate(() => _displayedPreview = ready);
          }
        },
      );
    }
  }

  void _updateItemDrag(Offset localPos, Size screen) {
    if (_dragEntry == null) return;
    final entry = _dragEntry!;
    final globalPos = _localToGlobal(localPos);
    if (!entry.isFolder && !_batchMode) {
      final app = _lastAppById[entry.appId!];
      final wantDockPeek = _dockPeeked
          ? localPos.dy >= screen.height - 135
          : localPos.dy >= screen.height - 105;
      if (wantDockPeek != _dockPeeked) {
        _dockPeeked = wantDockPeek;
        shellLaunchpadRuntime.setDockPeek(wantDockPeek);
      }
      final nearDockEdge = _crossDragActive
          ? localPos.dy >= screen.height - 130
          : localPos.dy >= screen.height - 105;
      if (nearDockEdge && !_crossDragActive) {
        _mutate(() => _crossDragActive = true);
        shellCrossSurfaceDragBus.beginDrag(
          ShellDragPayload(
            kind: ShellDragPayloadKind.launcherApp,
            id: entry.appId!,
            sourceSurfaceId: 'omni.launchpad',
            label: app?.name ?? entry.appId!,
            extra: <String, Object?>{
              'appId': app?.appId ?? entry.appId!,
              'sourceIconSize': 70.0,
            },
          ),
          ShellDragPoint(globalPos.dx, globalPos.dy),
        );
      } else if (_crossDragActive) {
        if (!nearDockEdge) {
          _mutate(() => _crossDragActive = false);
          shellCrossSurfaceDragBus.cancelDrag();
        } else {
          shellCrossSurfaceDragBus.updatePointer(
            ShellDragPoint(globalPos.dx, globalPos.dy),
          );
        }
      }
    }

    // Move floating icon via ValueNotifier (zero full-tree setState at 120Hz).
    _dragPointerNotifier.value = localPos;

    final cardRect = _lastCardRect;
    final leftEdge = (cardRect?.left ?? 0.0) + 62.0;
    final rightEdge = (cardRect?.right ?? screen.width) - 62.0;
    final nextEdgeDir = localPos.dx < leftEdge
        ? -1
        : (localPos.dx > rightEdge ? 1 : 0);
    if (nextEdgeDir != _edgeFlipDir) {
      _mutate(() => _edgeFlipDir = nextEdgeDir);
      _edgeFlipTimer?.cancel();
      if (nextEdgeDir != 0) {
        _edgeFlipTimer = Timer.periodic(
          const Duration(milliseconds: kLaunchpadEdgeFlipIntervalMs),
          (_) {
            if (!mounted || _pointerMode != _PointerMode.itemDrag) return;
            final maxPages = _lastPages.length + 1;
            final next = (_currentPage + _edgeFlipDir).clamp(0, maxPages - 1);
            if (next != _currentPage) {
              KitHaptics.tick();
              _hoverPreviewTimer?.cancel();
              _pendingPreview = null;
              _displayedPreview = const LaunchpadDropPreview.none();
              _goToPage(next, maxPages);
            }
          },
        );
      }
    }

    LaunchpadDropPreview requested = const LaunchpadDropPreview.none();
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
          requested = LaunchpadDropPreview.merge(
            page: _currentPage,
            local: hit.local,
            targetKey: target.key,
          );
        } else if (!isSelf) {
          requested = LaunchpadDropPreview.insert(
            page: _currentPage,
            local: hit.local,
          );
        }
      } else {
        requested = LaunchpadDropPreview.insert(
          page: _currentPage,
          local: pageItems.length,
        );
      }
    }
    _requestDropPreview(requested);
  }

  void _finishItemDrag({required bool zh}) {
    _edgeFlipTimer?.cancel();
    _hoverPreviewTimer?.cancel();
    _hoverPreviewTimer = null;
    _edgeFlipDir = 0;

    final wasCrossDrag = _crossDragActive;
    if (_crossDragActive) {
      _crossDragActive = false;
      shellCrossSurfaceDragBus.endDrag(commit: true);
    }
    if (_dockPeeked) {
      _dockPeeked = false;
      shellLaunchpadRuntime.setDockPeek(false);
    }

    final entry = _dragEntry;
    final releasePos = _dragPointerNotifier.value;
    final fromPage = _dragSourcePage;
    final fromLocal = _dragSourceLocal;
    final handoffFolder = _handoffFromFolderId;

    // Single source of truth: commit strictly what is currently displayed
    // (or for a quick folder handoff inside the grid, the pending insert slot).
    var committedPreview = _displayedPreview;
    if (committedPreview.isNone &&
        handoffFolder != null &&
        _pendingPreview != null &&
        _pendingPreview!.isInsert) {
      committedPreview = _pendingPreview!;
    }
    final mergePage = committedPreview.isMerge ? committedPreview.page : null;
    final mergeLocal = committedPreview.isMerge ? committedPreview.local : null;
    final reorderLocal = committedPreview.isInsert
        ? committedPreview.local
        : (fromPage != null && fromLocal != null && _currentPage == fromPage
              ? fromLocal
              : null);
    final perPage = _lastPerPage;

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

    _dragPointerNotifier.value = null;
    _pendingPreview = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pointerMode == _PointerMode.idle) {
        _suppressNextTap = false;
      }
    });
    _mutate(() {
      _dragEntry = null;
      _dragSourcePage = null;
      _dragSourceLocal = null;
      _handoffFromFolderId = null;
      _displayedPreview = const LaunchpadDropPreview.none();
    });

    if (entry == null || releasePos == null || wasCrossDrag) return;

    // Snapshot merge target BEFORE store mutation for the 240ms dual-icon
    // 3x3 sub-slot merge choreography.
    final targetBeforeMerge =
        (mergePage != null &&
            mergeLocal != null &&
            mergePage < _lastPages.length &&
            mergeLocal < _lastPages[mergePage].length)
        ? _lastPages[mergePage][mergeLocal]
        : null;
    final targetCellBeforeMerge = mergeLocal != null
        ? _cellLocalRect(mergeLocal)
        : null;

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

    if (merging &&
        result.createdOrMergedFolderId != null &&
        targetBeforeMerge != null &&
        !entry.isFolder &&
        shellLaunchpadPrefs.animationsEnabled) {
      final destRect =
          (dest != null ? _cellLocalRect(dest.local) : null) ??
          targetCellBeforeMerge;
      if (destRect != null) {
        final folderKey = 'folder:${result.createdOrMergedFolderId}';
        final targetCenter = Offset(destRect.center.dx, destRect.center.dy - 10);
        _creationHoldTimer?.cancel();
        _mutate(() {
          _holdCreationTargetKey = null;
          _mergeLanding = LaunchpadFolderMergeState(
            folderKey: folderKey,
            folderCenter: targetCenter,
            iconSize: _lastIconSize,
            isNewFolder: !targetBeforeMerge.isFolder,
            targetAppIconId: !targetBeforeMerge.isFolder
                ? (_lastAppById[targetBeforeMerge.appId!]?.appId ??
                      targetBeforeMerge.appId!)
                : null,
            existingFolderIconIds: targetBeforeMerge.isFolder
                ? <String>[
                    for (final id in targetBeforeMerge.folderAppIds)
                      _lastAppById[id]?.appId ?? id,
                  ]
                : const <String>[],
            draggedIconId: _lastAppById[entry.appId!]?.appId ?? entry.appId!,
            draggedFromCenter: releasePos,
            liquidGlass: shellLaunchpadPrefs.folderLiquidGlass,
            lightText: _lastLightText,
          );
        });
        _mergeCtrl.forward(from: 0);
        return;
      }
    }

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
            liquidGlass: shellLaunchpadPrefs.folderLiquidGlass,
            lightText: _lastLightText,
          );
        });
        _landingCtrl.forward(from: 0);
      }
    }
  }

  void _dissolveFolderAnimated(LaunchpadGridEntry folder, int localIndex) {
    final folderId = folder.folderId;
    if (folderId == null) return;
    final folderRect = _cellLocalRect(localIndex);
    final folderAppIds = List<String>.of(folder.folderAppIds);
    final iconSize = _lastIconSize;
    final metrics = launchpadFolderPreviewMetrics(iconSize);

    shellLaunchpadLayout.dissolveFolder(
      folderId,
      perPage: _lastPerPage,
    );

    if (folderRect == null || !shellLaunchpadPrefs.animationsEnabled) return;
    final folderCenter = Offset(folderRect.center.dx, folderRect.center.dy - 10);
    final iconTopLeft = Offset(
      folderCenter.dx - iconSize / 2,
      folderCenter.dy - iconSize / 2,
    );
    final livePages = shellLaunchpadLayout.pages;
    final pageItems = _currentPage < livePages.length
        ? livePages[_currentPage]
        : const <LaunchpadGridEntry>[];
    final dissolveApps = <LaunchpadFolderDissolveApp>[];
    for (var i = 0; i < folderAppIds.length && i < 9; i++) {
      final appId = folderAppIds[i];
      final destIdx = pageItems.indexWhere(
        (e) => !e.isFolder && e.appId == appId,
      );
      if (destIdx < 0) continue;
      final destCell = _cellLocalRect(destIdx);
      final mini = metrics.miniIconRect(i);
      if (destCell == null || mini == null) continue;
      final fromRect = Rect.fromLTWH(
        iconTopLeft.dx + mini.left,
        iconTopLeft.dy + mini.top,
        mini.size,
        mini.size,
      );
      final toCenter = Offset(destCell.center.dx, destCell.center.dy - 10);
      final toRect = Rect.fromCenter(
        center: toCenter,
        width: iconSize,
        height: iconSize,
      );
      dissolveApps.add(
        LaunchpadFolderDissolveApp(
          appId: appId,
          iconId: _lastAppById[appId]?.appId ?? appId,
          fromRect: fromRect,
          toRect: toRect,
        ),
      );
    }
    if (dissolveApps.isEmpty) return;
    _mutate(() {
      _dissolve = LaunchpadFolderDissolveState(
        folderCenter: folderCenter,
        iconSize: iconSize,
        liquidGlass: shellLaunchpadPrefs.folderLiquidGlass,
        lightText: _lastLightText,
        apps: dissolveApps,
      );
    });
    _dissolveCtrl.forward(from: 0);
  }

  void _beginFolderHandoffDrag(
    String folderId,
    String appId,
    Offset globalPos,
  ) {
    _dragPointerNotifier.value = globalPos;
    _pendingPreview = null;
    _hoverPreviewTimer?.cancel();
    _mutate(() {
      _openFolderId = null;
      _openFolderOriginRect = null;
      _pointerMode = _PointerMode.itemDrag;
      _suppressNextTap = true;
      _handoffFromFolderId = folderId;
      _dragSourcePage = null;
      _dragSourceLocal = null;
      _dragEntry = LaunchpadGridEntry.app(appId);
      _displayedPreview = const LaunchpadDropPreview.none();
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

  String? _resolveDesktopFilePath(String appId) {
    final clean = appId.startsWith('desktop:') ? appId.substring(8) : appId;
    final candidates = <String>[
      if (clean.startsWith('/')) clean,
      '${Platform.environment['HOME'] ?? ''}/.local/share/applications/$clean',
      '/usr/share/applications/$clean',
      '/usr/local/share/applications/$clean',
      '/var/lib/flatpak/exports/share/applications/$clean',
      if (!clean.endsWith('.desktop')) ...<String>[
        '${Platform.environment['HOME'] ?? ''}/.local/share/applications/$clean.desktop',
        '/usr/share/applications/$clean.desktop',
      ],
    ];
    for (final path in candidates) {
      if (path.isNotEmpty && File(path).existsSync()) return path;
    }
    return null;
  }

  void _showAppMenu(
    String appId,
    Offset anchor, {
    String? insideFolderId,
    bool showInLayoutOption = false,
    bool isLocal = false,
    required bool zh,
  }) {
    final desktopPath = _resolveDesktopFilePath(appId);
    final pinInFolder =
        insideFolderId != null && shellLaunchpadPrefs.folderQuickLaunch;
    _showMenu(
      anchor,
      buildLaunchpadAppMenuActions(
        appId: appId,
        zh: zh,
        batchMode: _batchMode,
        insideFolderId: insideFolderId,
        desktopFilePath: desktopPath,
        isPinnedInFolder: pinInFolder
            ? shellLaunchpadLayout.isFolderQuickLaunchPinned(
                insideFolderId,
                appId,
              )
            : false,
        onTogglePinInFolder: pinInFolder
            ? () {
                KitHaptics.tick();
                shellLaunchpadLayout.toggleFolderQuickLaunchPin(
                  insideFolderId,
                  appId,
                );
              }
            : null,
        onRevealDesktopFile: desktopPath != null
            ? () {
                unawaited(_closeLaunchpad());
                openPath(File(desktopPath).parent.path);
              }
            : null,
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
  }

  void _showFolderMenu(
    LaunchpadGridEntry folder,
    int localIndex,
    Offset anchor, {
    required bool zh,
  }) {
    final pinnedSet = folder.pinnedQuickLaunchIds.toSet();
    final quickLaunch = shellLaunchpadPrefs.folderQuickLaunch
        ? <({String label, bool pinned, VoidCallback onLaunch})>[
            for (final id in folder.orderedQuickLaunchIds)
              (
                label: _lastAppById[id]?.name ?? id,
                pinned: pinnedSet.contains(id),
                onLaunch: () => _launchApp(id),
              ),
          ]
        : const <({String label, bool pinned, VoidCallback onLaunch})>[];
    _showMenu(
      anchor,
      buildLaunchpadFolderMenuActions(
        folderId: folder.folderId!,
        zh: zh,
        quickLaunchApps: quickLaunch,
        onOpen: () => _openFolder(folder.folderId!, localIndex: localIndex),
        onRename: () => _openFolder(
          folder.folderId!,
          localIndex: localIndex,
          startEditingName: true,
        ),
        onDissolve: () => _dissolveFolderAnimated(folder, localIndex),
      ),
    );
  }

  void _createFolderFromBatchSelection({required bool zh}) {
    final appIds = <String>[
      for (final key in _batchSelectedKeys)
        if (key.startsWith('app:')) key.substring(4),
    ];
    if (appIds.length < 2) return;
    final created = shellLaunchpadLayout.createFolderFromApps(
      appIds,
      defaultName: zh ? '新建文件夹' : 'New Folder',
      perPage: _lastPerPage,
    );
    if (created == null) return;
    KitHaptics.tick();
    _toggleBatchMode(false);
    _goToPage(created.page, math.max(1, shellLaunchpadLayout.pages.length));
    _openFolder(
      created.folderId,
      localIndex: created.local,
      startEditingName: true,
    );
  }

  void _showBlankMenu(Offset anchor, {required bool zh}) => _showMenu(
    anchor,
    buildLaunchpadBlankMenuActions(
      zh: zh,
      jiggleMode: _jiggleMode,
      onToggleEdit: () => _toggleBatchMode(!_jiggleMode),
      onSortAZ: () => shellLaunchpadLayout.alphabetizeOrder(
        (id) => _lastAppById[id]?.name ?? id,
        perPage: _lastPerPage,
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
    required LaunchpadLabelShadow labelShadow,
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
    labelShadow: labelShadow,
    lockLayout: prefs.lockLayout,
    folderLayoutMode: prefs.folderLayoutMode,
    labelWeight: prefs.labelWeight,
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
      final wasKeyboard = _openFolderByKeyboard;
      _openFolderId = null;
      _openFolderOriginRect = null;
      _openFolderEditName = false;
      _openFolderByKeyboard = false;
      _openFolderHighlightAppId = null;
      if (wasKeyboard && openFolderPage != null && openFolderLocal != null) {
        _cursor = LaunchpadGridCursor(openFolderPage, openFolderLocal);
      }
      _rootFocus.requestFocus();
    }),
  );

  Widget _buildLaunchpadSurfaceBody({
    required LaunchpadPrefsStore prefs,
    required bool windowed,
    required ({double width, double height}) winSize,
    required String query,
    required List<LaunchpadSearchHit> searchHits,
    required List<List<LaunchpadGridEntry>> pages,
    required Map<String, LaunchableApplication> appById,
    required int basePageCount,
    required int effectivePageCount,
    required double viewportWidth,
    required double topPad,
    required double topReserve,
    required double bottomReserve,
    required double horizPad,
    required double iconSize,
    required bool lightText,
    required LaunchpadLabelShadow labelShadow,
    required bool folderOpen,
    required bool zh,
  }) {
    final isSingleReorderPreview =
        _pointerMode == _PointerMode.itemDrag &&
        _dragEntry != null &&
        _displayedPreview.isInsert &&
        _dragSourcePage != null &&
        _dragSourceLocal != null &&
        !_batchMode &&
        _handoffFromFolderId == null;
    final previewPages = isSingleReorderPreview
        ? launchpadPreviewPagesWithPlan(
            canonicalPages: pages,
            fromPage: _dragSourcePage!,
            fromLocal: _dragSourceLocal!,
            toPage: _displayedPreview.page,
            toLocal: _displayedPreview.local,
            perPage: _lastPerPage,
          )?.pages
        : null;

    final mainChrome = LaunchpadMainChrome(
      gridAreaKey: _gridAreaKey,
      searchPillKey: _searchPillKey,
      rightToolsKey: _rightToolsKey,
      pageDotsKey: _pageDotsKey,
      effectiveColumns: _lastCols,
      effectiveRows: _lastRows,
      effectiveColGap: _lastColGap,
      effectiveRowGap: _lastRowGap,
      refreshSpinEpoch: _refreshSpinEpoch,
      searchController: _searchCtrl,
      searchFocus: _searchFocus,
      prefs: prefs,
      query: query,
      searchHits: searchHits,
      searchSelectedIndex: _searchSelectedIndex,
      pages: pages,
      previewPages: previewPages,
      appById: appById,
      services: widget.services,
      basePageCount: basePageCount,
      effectivePageCount: effectivePageCount,
      currentPage: _currentPage,
      viewportWidth: viewportWidth,
      pageStride: _pageStride,
      scrollOffsetXListenable: _scrollXNotifier,
      topPad: topPad,
      topReserve: topReserve,
      bottomReserve: bottomReserve,
      horizPad: horizPad,
      iconSize: iconSize,
      lightText: lightText,
      labelShadow: labelShadow,
      folderOpen: folderOpen,
      zh: zh,
      jiggleMode: _jiggleMode,
      batchMode: _batchMode,
      batchSelectedKeys: _batchSelectedKeys,
      isDraggingItem: _pointerMode == _PointerMode.itemDrag,
      dragEntry: _dragEntry,
      dragHoverReorderLocal:
          (_displayedPreview.isInsert && _displayedPreview.page == _currentPage)
          ? _displayedPreview.local
          : null,
      hiddenDissolveKeys: _dissolve?.hiddenAppKeys ?? const <String>{},
      hiddenMergeTargetKey: _mergeLanding?.folderKey,
      landingKey: _landing?.entry.key,
      openFolderId: _openFolderId,
      mergeTargetPage: _displayedPreview.isMerge ? _displayedPreview.page : null,
      mergeTargetLocal: _displayedPreview.isMerge
          ? _displayedPreview.local
          : null,
      holdCreationTargetKey: _holdCreationTargetKey,
      cursor: _cursor,
      highlightedAppKey: _highlightedAppKey,
      jiggleAnimation: _jiggleCtrl,
      onDoneEditing: () => _setJiggleMode(false),
      onCreateFolderFromBatch: () => _createFolderFromBatchSelection(zh: zh),
      onOpenSettings: _openSettings,
      onRefreshLayout: _refreshApps,
      onSelectPage: (p) => _goToPage(p, effectivePageCount),
      onLaunchApp: _launchApp,
      onSubmitSearch: () {
        if (searchHits.isEmpty) return;
        final idx = _searchSelectedIndex.clamp(0, searchHits.length - 1);
        _launchApp(searchHits[idx].app.id);
      },
      onHideApp: (id) {
        KitHaptics.tick();
        shellLaunchpadLayout.hideApp(id);
      },
      onSecondaryTapHit: (hit, pos) => _showAppMenu(
        hit.app.id,
        pos,
        showInLayoutOption: true,
        zh: zh,
      ),
      onTapEntry: (entry, localIdx) {
        if (_suppressNextTap) {
          _suppressNextTap = false;
          return;
        }
        if (_batchMode && !entry.isFolder) {
          _mutate(() {
            if (!_batchSelectedKeys.remove(entry.key)) {
              _batchSelectedKeys.add(entry.key);
            }
          });
          return;
        }
        if (_jiggleMode && !entry.isFolder) return;
        if (entry.isFolder) {
          _openFolder(entry.folderId!, localIndex: localIdx);
        } else {
          _launchApp(entry.appId!);
        }
      },
      onSecondaryTapEntry: (entry, localIdx, pos) {
        if (entry.isFolder) {
          _showFolderMenu(entry, localIdx, pos, zh: zh);
        } else {
          _showAppMenu(entry.appId!, pos, zh: zh);
        }
      },
      onSecondaryTapBlank: (pos) => _showBlankMenu(pos, zh: zh),
    );

    if (!windowed) return mainChrome;
    final fadeAnim = prefs.animationsEnabled ? _layerFadeAnim : null;
    final cardContent = fadeAnim != null
        ? FadeTransition(opacity: fadeAnim, child: mainChrome)
        : mainChrome;
    final cardTint = lightText
        ? const Color(0xFF141822)
        : const Color(0xFFF4F6FA);
    final targetAlpha = (prefs.scrimOpacity + 0.16).clamp(0.28, 0.72);
    final borderAlpha = lightText ? 0.24 : 0.65;
    final maxSigma = prefs.blurSigma.clamp(16.0, 36.0);

    Widget buildCard(double t) => ClipPath(
      clipper: ShapeBorderClipper(shape: ContinuousCorners(radius: 30)),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(
          sigmaX: math.max(0.5, maxSigma * t),
          sigmaY: math.max(0.5, maxSigma * t),
          tileMode: ui.TileMode.clamp,
        ),
        child: Container(
          width: winSize.width,
          height: winSize.height,
          decoration: ShapeDecoration(
            color: cardTint.withValues(alpha: targetAlpha * t),
            shape: ContinuousCorners(
              radius: 30,
              side: BorderSide(
                color: const Color(0xFFFFFFFF).withValues(
                  alpha: borderAlpha * t,
                ),
                width: 0.9,
              ),
            ),
            shadows: <BoxShadow>[
              BoxShadow(
                color: const Color(0xFF000000).withValues(alpha: 0.40 * t),
                blurRadius: 48,
                offset: const Offset(0, 20),
              ),
            ],
          ),
          child: cardContent,
        ),
      ),
    );

    return Center(
      child: RepaintBoundary(
        child: fadeAnim != null
            ? AnimatedBuilder(
                animation: fadeAnim,
                builder: (_, _) => buildCard(fadeAnim.value.clamp(0.0, 1.0)),
              )
            : buildCard(1.0),
      ),
    );
  }
}
