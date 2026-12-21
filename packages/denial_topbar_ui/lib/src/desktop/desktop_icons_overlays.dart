part of 'desktop_icons_layer.dart';

void _trashPathsWithToast(List<String> paths, {required bool zh}) {
  unawaited(() async {
    final res = await shellDesktopFilesService.trashItems(paths);
    if (!res.ok) {
      shellToastStore.show(
        title: zh ? '移到废纸篓失败' : 'Move to Trash Failed',
        body: res.error ?? '',
        icon: 'warning',
        tone: 'error',
      );
    }
  }());
}

bool _commitDropOntoItemTarget(
  DesktopFileItem target,
  List<String> realPaths, {
  required bool zh,
  bool copy = false,
  bool smartSameFsMove = false,
}) {
  if (target.kind == DesktopItemKind.virtualTrash) {
    unawaited(shellDesktopFilesService.trashItems(realPaths));
    return true;
  }
  if (target.kind == DesktopItemKind.directory ||
      target.kind == DesktopItemKind.virtualHome) {
    unawaited(() async {
      final res = smartSameFsMove
          ? await shellDesktopFilesService.importIntoFolder(
              realPaths,
              target.path,
              forceCopy: copy,
            )
          : (copy
                ? await shellDesktopFilesService.copyIntoFolder(
                    realPaths,
                    target.path,
                  )
                : await shellDesktopFilesService.moveIntoFolder(
                    realPaths,
                    target.path,
                  ));
      if (!res.ok) {
        shellToastStore.show(
          title: copy
              ? (zh ? '复制到文件夹失败' : 'Copy Failed')
              : (zh ? '移入文件夹失败' : 'Move Failed'),
          body: res.error ?? '',
          icon: 'warning',
          tone: 'error',
        );
      }
    }());
    return true;
  }
  if (target.kind == DesktopItemKind.desktopEntry &&
      target.desktopUrl.isEmpty &&
      target.path.startsWith('/')) {
    unawaited(() async {
      final ok = await openPathsWithDesktopFile(target.path, realPaths);
      shellToastStore.show(
        title: ok
            ? (zh ? '已用“${target.displayName}”打开' : 'Opened with ${target.displayName}')
            : (zh ? '无法用“${target.displayName}”打开' : 'Failed to Open with ${target.displayName}'),
        body: realPaths.length == 1
            ? realPaths.first.split('/').last
            : (zh ? '${realPaths.length} 个项目' : '${realPaths.length} items'),
        icon: ok ? 'file' : 'warning',
        tone: ok ? 'neutral' : 'error',
      );
    }());
    return true;
  }
  return false;
}

/// Computes workArea-relative freeform coordinates for all laid-out items after
/// dragging [dragIds] (preserving exact relative offsets from [leaderId] and
/// freezing all untouched items at their current positions).
Map<String, DesktopFreePos> _computeFreeformDroppedPositions({
  required DesktopIconsLayoutResult layout,
  required String leaderId,
  required Set<String> dragIds,
  required Offset releaseTopLeft,
}) {
  final m = layout.metrics;
  final leaderRect = layout.rects[leaderId];
  final updates = <String, DesktopFreePos>{
    for (final e in layout.rects.entries)
      e.key: DesktopFreePos(
        e.value.left - m.workArea.left,
        e.value.top - m.workArea.top,
      ),
  };
  updates[leaderId] = DesktopIconsGridEngine.clampFreePos(
    dx: releaseTopLeft.dx - m.workArea.left,
    dy: releaseTopLeft.dy - m.workArea.top,
    metrics: m,
  );
  for (final id in dragIds) {
    if (id == leaderId) continue;
    final orig = layout.rects[id];
    final rel = (orig != null && leaderRect != null)
        ? Offset(orig.left - leaderRect.left, orig.top - leaderRect.top)
        : Offset.zero;
    updates[id] = DesktopIconsGridEngine.clampFreePos(
      dx: releaseTopLeft.dx + rel.dx - m.workArea.left,
      dy: releaseTopLeft.dy + rel.dy - m.workArea.top,
      metrics: m,
    );
  }
  return updates;
}

/// Places a newly created desktop item at [atLocalPos] in either freeform or
/// snap-to-grid mode (matching macOS Finder / calico right-click creation UX).
void _placeCreatedItemAt({
  required String itemId,
  required Offset atLocalPos,
  required String layoutKey,
  required DesktopIconsLayoutResult layout,
  required bool snapToGrid,
}) {
  _placeCreatedItemsAt(
    itemIds: <String>[itemId],
    atLocalPos: atLocalPos,
    layoutKey: layoutKey,
    layout: layout,
    snapToGrid: snapToGrid,
  );
}

/// Pre-places one or more newly landed desktop items at [atLocalPos] before
/// `refresh()` runs so icons render directly in their target slots with zero
/// 1-frame jump to the default auto-arrange corner. Returns each item's
/// resolved local top-left coordinate for landing settle animation.
Map<String, Offset> _placeCreatedItemsAt({
  required List<String> itemIds,
  required Offset atLocalPos,
  required String layoutKey,
  required DesktopIconsLayoutResult layout,
  required bool snapToGrid,
}) {
  final targets = <String, Offset>{};
  if (itemIds.isEmpty) return targets;
  final m = layout.metrics;
  if (!snapToGrid) {
    final freeUpdates = <String, DesktopFreePos>{};
    for (var i = 0; i < itemIds.length; i++) {
      final col = i % 4;
      final row = i ~/ 4;
      final free = DesktopIconsGridEngine.clampFreePos(
        dx: atLocalPos.dx - m.cellWidth * 0.5 - m.workArea.left + col * 24.0,
        dy: atLocalPos.dy - m.cellHeight * 0.5 - m.workArea.top + row * 24.0,
        metrics: m,
      );
      freeUpdates[itemIds[i]] = free;
      targets[itemIds[i]] = Offset(
        m.workArea.left + free.dx,
        m.workArea.top + free.dy,
      );
    }
    if (freeUpdates.isNotEmpty) {
      saveDesktopIconFreePositionsForLayout(layoutKey, freeUpdates);
    }
    return targets;
  }

  final occupied = Set<DesktopGridCoord>.of(layout.coords.values);
  final gridUpdates = <String, DesktopGridCoord>{};
  for (final id in itemIds) {
    final cell = DesktopIconsGridEngine.nearestFreeCellForPoint(
      x: atLocalPos.dx,
      y: atLocalPos.dy,
      metrics: m,
      occupied: occupied,
      blocked: layout.blockedCells,
    );
    if (cell == null) continue;
    occupied.add(cell);
    gridUpdates[id] = cell;
    final r = m.rectForCell(cell);
    targets[id] = Offset(r.left.roundToDouble(), r.top.roundToDouble());
  }
  if (gridUpdates.isNotEmpty) {
    saveDesktopIconPositionsForLayout(layoutKey, gridUpdates);
  }
  return targets;
}

void _applyPlaceCommandArg({
  required String arg,
  required List<DesktopFileItem> items,
  required String layoutKey,
}) {
  final parts = arg.split(RegExp(r'\s+'));
  if (parts.length < 3) return;
  final dx = double.tryParse(parts[parts.length - 2]);
  final dy = double.tryParse(parts.last);
  final nameQuery = parts.sublist(0, parts.length - 2).join(' ');
  final target = _findDesktopItem(items, nameQuery);
  if (target == null || dx == null || dy == null) return;
  setKitDesktopIconsSnapToGrid(false);
  setKitDesktopIconsAutoArrange(false);
  saveDesktopIconFreePositionsForLayout(
    layoutKey,
    <String, DesktopFreePos>{target.id: DesktopFreePos(dx, dy)},
  );
}

extension _DesktopIconsDragHandlers on _DesktopIconsLayerState {
  void _startItemDrag(
    String leaderId,
    Offset localPos,
    DesktopGridRect leaderRect,
  ) {
    final ids = _selectedIds.contains(leaderId)
        ? Set<String>.of(_selectedIds)
        : <String>{leaderId};
    _dragLeaderId = leaderId;
    _dragIds = ids;
    _dragStartLocal = localPos;
    _dragLastPointerLocal = localPos;
    _dragGrabOffset = Offset(
      localPos.dx - leaderRect.left,
      localPos.dy - leaderRect.top,
    );
    _dragActive = false;
    _crossSurfaceStarted = false;
    _dragCollapsedNotifier.value = false;
    _dragCopyModeNotifier.value = false;
    _dragPileCache = const <DesktopFileItem>[];
    _dragFormationCache = const <_DragFormationMember>[];
    _hoverDropTargetId = null;
    _hoverDropCell = null;
    _springOpenedTargetIds.clear();
    _dragSnapCellNotifier.value = null;
    if (!_setsEqual(_selectedIds, ids)) {
      _mutateState(() {
        _selectedIds
          ..clear()
          ..addAll(ids);
      });
    }
  }

  void _updateItemDrag({
    required Offset localPos,
    required DesktopIconsLayoutResult layout,
    required Map<String, DesktopFileItem> byId,
    required DesktopGridRect workArea,
  }) {
    if (_dragLeaderId == null || _dragStartLocal == null) return;
    if (!_dragActive && (localPos - _dragStartLocal!).distance < 4.5) return;

    _dragLastPointerLocal = localPos;
    final outOrigin = widget.env.output.logicalRect.topLeft;
    final globalPt = outOrigin + localPos;
    final realPaths = _extractRealPaths(_dragIds, byId);
    final outside = !workArea.containsPoint(localPos.dx, localPos.dy);
    final overAppWindow = _hitsVisibleWindow(localPos);
    final folderOrTrashHit = overAppWindow
        ? null
        : _hitTestFolderOrTrashTarget(
            localPos: localPos,
            dragIds: _dragIds,
            rects: layout.rects,
            byId: byId,
          );

    // Build pile & formation once on drag lift and hand off IMMEDIATELY to the
    // single top-layer drag ghost (`ShellCrossSurfaceDragGhostOverlay`). Because
    // ONE persistent widget carries the icon from first pixel to release across
    // desktop, app windows, top bar, and Dock, there is zero layer swap, zero
    // flicker, and authentic macOS 1.0x / 0.78-opacity Finder drag physics.
    if (!_crossSurfaceStarted) {
      _dragPileCache = _buildDragPile(_dragLeaderId!, _dragIds, byId);
      _dragFormationCache = _buildDragFormation(
        leaderId: _dragLeaderId!,
        dragIds: _dragIds,
        byId: byId,
        rects: layout.rects,
      );
      if (_dragPileCache.isNotEmpty) {
        _crossSurfaceStarted = true;
        final presetId = kitPreset.value;
        _beginCrossSurfaceFileDrag(
          leader: byId[_dragLeaderId!],
          dragIds: _dragIds,
          pile: _dragPileCache,
          formation: _dragFormationCache,
          realPaths: realPaths,
          originGlobalPt: outOrigin + _dragStartLocal!,
          currentGlobalPt: globalPt,
          grabOffset: _dragGrabOffset,
          style: effectiveDesktopIconsPolicy(presetId).visualStyle,
          sizePreset: effectiveDesktopIconsSize(presetId),
          dimensions: effectiveDesktopIconDimensions(presetId),
          collapsed: _dragCollapsedNotifier,
          copyMode: _dragCopyModeNotifier,
        );
      }
    } else {
      shellCrossSurfaceDragBus.updatePointer(
        ShellDragPoint(globalPt.dx, globalPt.dy),
      );
    }

    final isCopyMode =
        HardwareKeyboard.instance.isAltPressed && realPaths.isNotEmpty;
    if (_dragCopyModeNotifier.value != isCopyMode) {
      _dragCopyModeNotifier.value = isCopyMode;
    }

    final shouldCollapse =
        folderOrTrashHit != null ||
        shellCrossSurfaceDragBus.hover != null ||
        outside ||
        overAppWindow;
    if (_dragCollapsedNotifier.value != shouldCollapse) {
      _dragCollapsedNotifier.value = shouldCollapse;
    }

    final bypassSnap =
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isControlPressed;
    final snapToGrid =
        effectiveDesktopIconsSnapToGrid(kitPreset.value) && !bypassSnap;
    DesktopGridCoord? targetCell;
    if (snapToGrid &&
        !outside &&
        !overAppWindow &&
        folderOrTrashHit == null) {
      final occupied = <DesktopGridCoord>{
        for (final e in layout.coords.entries)
          if (!_dragIds.contains(e.key)) e.value,
      };
      final centerPt =
          localPos -
          _dragGrabOffset +
          Offset(layout.metrics.cellWidth * 0.5, layout.metrics.cellHeight * 0.5);
      targetCell = DesktopIconsGridEngine.nearestFreeCellForPoint(
        x: centerPt.dx,
        y: centerPt.dy,
        metrics: layout.metrics,
        occupied: occupied,
        blocked: layout.blockedCells,
      );
    }

    final snapCell = (snapToGrid && targetCell != null && folderOrTrashHit == null)
        ? layout.metrics.rectForCell(targetCell)
        : null;
    if (_hoverDropCell != targetCell) {
      _hoverDropCell = targetCell;
      _dragSnapCellNotifier.value = snapCell;
    }
    if (!_dragActive || _hoverDropTargetId != folderOrTrashHit) {
      _updateSpringLoadFolder(folderOrTrashHit, byId);
      _mutateState(() {
        _dragActive = true;
        _hoverDropTargetId = folderOrTrashHit;
      });
    }
  }

  String? _currentSpringLoadHoverId() =>
      (_dragActive ? _hoverDropTargetId : null) ??
      _busDropHoverTargetId ??
      _externalDropHoverTargetId;

  bool _onSpringLoadSpaceKey(KeyEvent event) {
    if (!mounted ||
        !kitDesktopIconsSpringLoadFolders.value ||
        _springLoadTargetId == null) {
      return false;
    }
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.space) {
      return false;
    }
    final targetId = _springLoadTargetId;
    final target = targetId != null ? _layoutCache?.byId[targetId] : null;
    if (target == null || _currentSpringLoadHoverId() != target.id) {
      return false;
    }
    _triggerSpringLoadOpen(target);
    return true;
  }

  void _cancelSpringLoadFolder() {
    _springLoadTimer?.cancel();
    _springLoadTimer = null;
    _springLoadTickTimer?.cancel();
    _springLoadTickTimer = null;
    _springBlinkTimer?.cancel();
    _springBlinkTimer = null;
    _springLoadStartedAt = null;
    if (_springSpaceKeyBound) {
      HardwareKeyboard.instance.removeHandler(_onSpringLoadSpaceKey);
      _springSpaceKeyBound = false;
    }
    if (_springBlinkHiddenTargetId != null) {
      _springBlinkHiddenTargetId = null;
      if (mounted) _mutateState(() {});
    }
    if (_springLoadTargetId != null) {
      _springLoadTargetId = null;
      shellCrossSurfaceDragBus.setSpringLoadProgress(null, 0.0);
    }
  }

  void _triggerSpringLoadOpen(DesktopFileItem target) {
    if (!mounted ||
        _springOpenedTargetIds.contains(target.id) ||
        _springBlinkTimer != null) {
      return;
    }
    _springLoadTimer?.cancel();
    _springLoadTimer = null;
    _springLoadTickTimer?.cancel();
    _springLoadTickTimer = null;
    _springLoadStartedAt = null;
    if (_springSpaceKeyBound) {
      HardwareKeyboard.instance.removeHandler(_onSpringLoadSpaceKey);
      _springSpaceKeyBound = false;
    }
    shellCrossSurfaceDragBus.setSpringLoadProgress(null, 0.0);

    // Authentic macOS Finder double-blink (OFF -> ON -> OFF -> open) over
    // 180ms: unmistakable confirmation before launching the file manager,
    // while still letting the user release to drop cleanly if they abort.
    const step = Duration(milliseconds: DesktopSpringLoadSchedule.blinkStepMs);
    var phase = 0;
    _mutateState(() => _springBlinkHiddenTargetId = target.id);
    _springBlinkTimer = Timer.periodic(step, (timer) {
      if (!mounted || _currentSpringLoadHoverId() != target.id) {
        _cancelSpringLoadFolder();
        return;
      }
      phase++;
      if (phase == 1) {
        _mutateState(() => _springBlinkHiddenTargetId = null);
      } else if (phase == 2) {
        _mutateState(() => _springBlinkHiddenTargetId = target.id);
      } else {
        timer.cancel();
        _springBlinkTimer = null;
        _springLoadTargetId = null;
        _springOpenedTargetIds.add(target.id);
        final keepDetached =
            _dragActive &&
            _crossSurfaceStarted &&
            !shellCrossSurfaceDragBus.isNativeHandoffActive;
        _mutateState(() {
          _springBlinkHiddenTargetId = null;
          if (_hoverDropTargetId == target.id) _hoverDropTargetId = null;
          if (_busDropHoverTargetId == target.id) _busDropHoverTargetId = null;
        });
        if (keepDetached) {
          // Keep internal desktop drags alive across focus/pointer loss when
          // the external file manager window maps over the desktop, so
          // ShellOutboundDragHandoffController can seamlessly hand off to
          // native Wayland DnD into the newly opened folder window.
          _enterDetachedDesktopDrag();
        }
        unawaited(shellDesktopFilesService.openItem(target));
      }
    });
  }

  void _updateSpringLoadFolder(
    String? targetId,
    Map<String, DesktopFileItem> byId,
  ) {
    if (!kitDesktopIconsSpringLoadFolders.value) {
      _cancelSpringLoadFolder();
      return;
    }
    final target = targetId != null ? byId[targetId] : null;
    final canSpring =
        target != null &&
        !_springOpenedTargetIds.contains(target.id) &&
        (target.kind == DesktopItemKind.directory ||
            target.kind == DesktopItemKind.virtualHome) &&
        target.path.startsWith('/');
    if (!canSpring) {
      _cancelSpringLoadFolder();
      return;
    }
    if (_springLoadTargetId == target.id &&
        ((_springLoadTimer?.isActive ?? false) ||
            (_springBlinkTimer?.isActive ?? false))) {
      return;
    }
    _cancelSpringLoadFolder();
    _springLoadTargetId = target.id;
    _springLoadStartedAt = DateTime.now();
    if (!_springSpaceKeyBound) {
      HardwareKeyboard.instance.addHandler(_onSpringLoadSpaceKey);
      _springSpaceKeyBound = true;
    }
    final totalDelayMs = DesktopSpringLoadSchedule.clampDelayMs(
      kitDesktopIconsSpringLoadDelayMs.value,
    );
    final springKey = 'desktop.folder:${target.id}';
    // Opt-in macOS Finder spring-loaded folders: hold quietly during the calm
    // grace window so quick drops never flash a countdown, then fill the ring
    // smoothly before double-blinking and opening the folder with live drag
    // handoff (or immediately on Space).
    _springLoadTickTimer = Timer.periodic(
      const Duration(milliseconds: 40),
      (_) {
        final started = _springLoadStartedAt;
        if (!mounted ||
            !kitDesktopIconsSpringLoadFolders.value ||
            _currentSpringLoadHoverId() != target.id ||
            started == null) {
          _cancelSpringLoadFolder();
          return;
        }
        final elapsed = DateTime.now().difference(started).inMilliseconds;
        final progress = DesktopSpringLoadSchedule.ringProgress(
          elapsedMs: elapsed,
          totalDelayMs: totalDelayMs,
        );
        shellCrossSurfaceDragBus.setSpringLoadProgress(
          progress > 0.0 ? springKey : null,
          progress,
        );
      },
    );
    _springLoadTimer = Timer(Duration(milliseconds: totalDelayMs), () {
      if (!mounted ||
          !kitDesktopIconsSpringLoadFolders.value ||
          _currentSpringLoadHoverId() != target.id) {
        _cancelSpringLoadFolder();
        return;
      }
      _triggerSpringLoadOpen(target);
    });
  }

  void _triggerDropSettle({
    required Offset fromTopLeft,
    required Offset toTopLeft,
    required List<DesktopFileItem> pile,
    required int count,
    required bool absorbIntoTarget,
    required Set<String> settlingIds,
  }) {
    if (pile.isEmpty) return;
    _settleTimer?.cancel();
    final seq = ++_settleSeq;
    _dropSettleNotifier.value = (
      seq: seq,
      fromTopLeft: fromTopLeft,
      toTopLeft: toTopLeft,
      pile: pile,
      count: count,
      absorbIntoTarget: absorbIntoTarget,
      settlingIds: settlingIds,
    );
    _settleTimer = Timer(
      Duration(milliseconds: absorbIntoTarget ? 185 : 200),
      () {
        if (!mounted || _dropSettleNotifier.value?.seq != seq) return;
        _dropSettleNotifier.value = null;
        if (settlingIds.isNotEmpty) {
          // The glide already showed the landing spot; reveal the real tiles
          // there directly instead of animating them over from the old slot.
          _instantPositionOnNextBuild = true;
          _mutateState(() {});
        }
      },
    );
  }

  void _endItemDrag({
    required DesktopIconsLayoutResult layout,
    required Map<String, DesktopFileItem> byId,
    required DesktopGridRect workArea,
    required String layoutKey,
    required bool validDisplaySize,
    required bool zh,
  }) {
    _teardownDetachedDesktopDrag();
    final active = _dragActive;
    final leaderId = _dragLeaderId;
    final dragIds = Set<String>.of(_dragIds);
    final dropTargetId = _hoverDropTargetId;
    final dropCell = _hoverDropCell;
    final wasCross = _crossSurfaceStarted;
    final lastLocal = _dragLastPointerLocal ?? _dragStartLocal ?? Offset.zero;
    final releaseTopLeft = lastLocal - _dragGrabOffset;
    final releasedOutsideOrApp =
        !workArea.containsPoint(lastLocal.dx, lastLocal.dy) ||
        _hitsVisibleWindow(lastLocal);
    final pile = _dragPileCache.isNotEmpty
        ? _dragPileCache
        : (leaderId != null
              ? _buildDragPile(leaderId, dragIds, byId)
              : const <DesktopFileItem>[]);

    final isCopyDrop = HardwareKeyboard.instance.isAltPressed;
    final bypassSnap =
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isControlPressed;

    final handoffActive =
        wasCross && shellCrossSurfaceDragBus.isNativeHandoffActive;
    _cancelSpringLoadFolder();
    _springOpenedTargetIds.clear();
    _dragSnapCellNotifier.value = null;
    if (!handoffActive) {
      _dragCollapsedNotifier.value = false;
      _dragCopyModeNotifier.value = false;
    } else {
      _dragCollapsedNotifier.value = true;
    }
    _dragPileCache = const <DesktopFileItem>[];
    _dragFormationCache = const <_DragFormationMember>[];
    // Land the tiles exactly where they were released: no glide back to the
    // old slot and over to the new one. Saving the positions below bumps the
    // revision synchronously, so the very next frame already carries the new
    // coordinates and renders them without animation.
    _instantPositionOnNextBuild = true;
    _mutateState(() {
      _dragLeaderId = null;
      _dragIds = const <String>{};
      _dragStartLocal = null;
      _dragLastPointerLocal = null;
      _dragActive = false;
      _crossSurfaceStarted = false;
      _hoverDropTargetId = null;
      _hoverDropCell = null;
    });

    if (wasCross) {
      if (shellCrossSurfaceDragBus.isNativeHandoffActive) {
        // Compositor-mirrored Wayland drag owns the ghost until release; keep
        // the desktop icon at its original spot and leave the ghost running.
        return;
      }
      if (shellCrossSurfaceDragBus.isDragging) {
        if (shellCrossSurfaceDragBus.hover != null &&
            shellCrossSurfaceDragBus.endDrag(commit: true)) {
          return;
        }
        if (releasedOutsideOrApp && dropTargetId == null) {
          // Released over top bar / app window / Dock without a drop target:
          // macOS Finder snaps the translucent icon smoothly back to origin
          // instead of teleporting it to the screen edge.
          shellCrossSurfaceDragBus.endDrag(
            commit: false,
            outcomeOverride: ShellDragEndOutcome.snapBack,
          );
          return;
        }
        // Released on the desktop canvas: close the drag ghost immediately so
        // the real tile appears cleanly at the drop spot without double image.
        shellCrossSurfaceDragBus.endDrag(
          commit: false,
          outcomeOverride: ShellDragEndOutcome.dropped,
        );
      } else if (shellCrossSurfaceDragBus.lastEnded?.outcome ==
          ShellDragEndOutcome.dropped) {
        // Already handed off to an external Wayland DnD session; keep the
        // desktop icon at its original spot instead of moving it under the app.
        return;
      }
    }
    if (!active || leaderId == null) return;

    if (dropTargetId != null) {
      final target = byId[dropTargetId];
      final targetRect = layout.rects[dropTargetId];
      final realPaths = _extractRealPaths(dragIds, byId);
      if (target != null && realPaths.isNotEmpty) {
        if (targetRect != null && pile.isNotEmpty) {
          _triggerDropSettle(
            fromTopLeft: releaseTopLeft,
            toTopLeft: Offset(targetRect.left, targetRect.top),
            pile: pile,
            count: dragIds.length,
            absorbIntoTarget: true,
            settlingIds: const <String>{},
          );
        }
        if (_commitDropOntoItemTarget(
          target,
          realPaths,
          zh: zh,
          copy: isCopyDrop,
        )) {
          _mutateState(() => _selectedIds.clear());
          return;
        }
      }
    }

    // macOS Finder Option+Drag onto the desktop canvas duplicates the dragged
    // items and places the new copy at the drop spot instead of moving originals.
    if (isCopyDrop) {
      final realPaths = _extractRealPaths(dragIds, byId);
      if (realPaths.isNotEmpty) {
        final effectiveSnap =
            effectiveDesktopIconsSnapToGrid(kitPreset.value) && !bypassSnap;
        unawaited(() async {
          final res = await shellDesktopFilesService.duplicateItems(realPaths);
          if (!res.ok || !mounted) return;
          await shellDesktopFilesService.refresh();
          if (!mounted) return;
          if (realPaths.length == 1 && res.path != null && validDisplaySize) {
            final base = res.path!.split('/').last;
            final createdId = 'file:$base';
            _placeCreatedItemAt(
              itemId: createdId,
              atLocalPos: lastLocal,
              layoutKey: layoutKey,
              layout: layout,
              snapToGrid: effectiveSnap,
            );
            _mutateState(() {
              _selectedIds
                ..clear()
                ..add(createdId);
            });
          }
        }());
        return;
      }
    }

    final snapToGrid =
        effectiveDesktopIconsSnapToGrid(kitPreset.value) && !bypassSnap;
    if (!snapToGrid && validDisplaySize) {
      // Freeform: the ghost already sits at the clamped release point, so the
      // tiles simply appear there. No pile settle, no double image.
      if (effectiveDesktopIconsAutoArrange(kitPreset.value)) {
        setKitDesktopIconsAutoArrange(false);
      }
      saveDesktopIconFreePositionsForLayout(
        layoutKey,
        _computeFreeformDroppedPositions(
          layout: layout,
          leaderId: leaderId,
          dragIds: dragIds,
          releaseTopLeft: releaseTopLeft,
        ),
      );
      return;
    }

    final effectiveDropCell =
        dropCell ??
        (snapToGrid && !releasedOutsideOrApp && dropTargetId == null
            ? DesktopIconsGridEngine.nearestFreeCellForPoint(
                x:
                    lastLocal.dx -
                    _dragGrabOffset.dx +
                    layout.metrics.cellWidth * 0.5,
                y:
                    lastLocal.dy -
                    _dragGrabOffset.dy +
                    layout.metrics.cellHeight * 0.5,
                metrics: layout.metrics,
                occupied: <DesktopGridCoord>{
                  for (final e in layout.coords.entries)
                    if (!dragIds.contains(e.key)) e.value,
                },
                blocked: layout.blockedCells,
              )
            : null);
    if (effectiveDropCell != null && validDisplaySize) {
      final targetRect = layout.metrics.rectForCell(effectiveDropCell);
      // Only run the single-tile settle glide when dragging one item; multi-
      // item formations already show each tile at its relative drop spot, so
      // collapsing them into a single leader pile for 185ms would pop awkwardly.
      if (dragIds.length == 1 && pile.isNotEmpty) {
        _triggerDropSettle(
          fromTopLeft: releaseTopLeft,
          toTopLeft: Offset(
            targetRect.left.roundToDouble(),
            targetRect.top.roundToDouble(),
          ),
          pile: pile,
          count: dragIds.length,
          absorbIntoTarget: false,
          settlingIds: dragIds,
        );
      }
      final updates = _computeRelativeDroppedGridCoords(
        layout: layout,
        leaderId: leaderId,
        dragIds: dragIds,
        dropCell: effectiveDropCell,
      );
      if (effectiveDesktopIconsAutoArrange(kitPreset.value)) {
        setKitDesktopIconsAutoArrange(false);
      }
      saveDesktopIconPositionsForLayout(layoutKey, updates);
    }
  }
}

extension _DesktopIconsOverlayLaunchers on _DesktopIconsLayerState {
  void _openBlankMenu(
    Offset globalAnchor,
    Offset localAnchor,
    String presetId,
    String layoutKey,
    bool zh, {
    DesktopIconsLayoutResult? layout,
  }) {
    final snapToGrid = effectiveDesktopIconsSnapToGrid(presetId);
    _mutateState(() => _selectedIds.clear());
    showDesktopBlankContextMenu(
      ref: ref,
      globalAnchor: globalAnchor,
      presetId: presetId,
      layoutKey: layoutKey,
      zh: zh,
      onNewFolder: () => unawaited(
        _createAndRename(
          () => shellDesktopFilesService.createNewFolder(zh: zh),
          atLocalPos: localAnchor,
          layoutKey: layoutKey,
          layout: layout,
          snapToGrid: snapToGrid,
        ),
      ),
      onNewTextFile: () => unawaited(
        _createAndRename(
          () => shellDesktopFilesService.createNewTextFile(zh: zh),
          atLocalPos: localAnchor,
          layoutKey: layoutKey,
          layout: layout,
          snapToGrid: snapToGrid,
        ),
      ),
      onNewMarkdownFile: () => unawaited(
        _createAndRename(
          () => shellDesktopFilesService.createNewMarkdownFile(zh: zh),
          atLocalPos: localAnchor,
          layoutKey: layoutKey,
          layout: layout,
          snapToGrid: snapToGrid,
        ),
      ),
    );
  }

  void _openQuickLookFor(
    DesktopFileItem item,
    List<DesktopFileItem> allItems,
    bool zh,
  ) {
    toggleDesktopQuickLookDialog(
      ref: ref,
      item: item,
      allItems: allItems,
      zh: zh,
      onOpen: (active) => _openItems(<DesktopFileItem>[active]),
      onSelectItem: (active) {
        _mutateState(() {
          _selectionAnchorId = active.id;
          _selectedIds
            ..clear()
            ..add(active.id);
        });
      },
    );
  }

  void _openItemMenu(
    DesktopFileItem item,
    Offset globalAnchor,
    Map<String, DesktopFileItem> byId,
    List<DesktopFileItem> allItems,
    DesktopIconsPresetPolicy policy,
    bool zh,
  ) {
    _slowRenameTimer?.cancel();
    if (!_selectedIds.contains(item.id)) {
      _mutateState(() {
        _selectedIds
          ..clear()
          ..add(item.id);
      });
    }
    final targets = <DesktopFileItem>[
      for (final id in _selectedIds)
        if (byId[id] != null) byId[id]!,
    ];
    showDesktopItemContextMenu(
      ref: ref,
      globalAnchor: globalAnchor,
      item: item,
      targets: targets.isEmpty ? <DesktopFileItem>[item] : targets,
      policy: policy,
      zh: zh,
      onOpen: _openItems,
      onQuickLook: (it) => _openQuickLookFor(it, allItems, zh),
      onRename: _beginRename,
      onTrash: () => _trashSelected(byId, zh),
      onNewFolderWithSelection: (paths) => unawaited(
        _createAndRename(
          () => shellDesktopFilesService.createNewFolderWithItems(paths, zh: zh),
        ),
      ),
      onSelectCreatedPath: (createdPath) {
        final base = createdPath.split('/').last;
        if (base.isEmpty) return;
        final id = 'file:$base';
        _mutateState(() {
          _selectionAnchorId = id;
          _selectedIds
            ..clear()
            ..add(id);
        });
      },
    );
  }
}

const List<String> _kDesktopExternalDropMimes = <String>[
  'text/uri-list',
  'image/png',
  'image/jpeg',
  'image/webp',
  'text/plain;charset=utf-8',
  'text/plain',
];

extension _DesktopIconsBusDropTarget on _DesktopIconsLayerState {
  String get _desktopBusSurfaceId => 'desktop.icons.${widget.env.output.name}';

  List<Rect> _readLiveWindowRects() {
    final s = ref.read(shellControllerProvider);
    final activeWs = ref
        .read(widget.services.workspace(widget.env.output.monitorId))
        .active;
    final rects = <Rect>[];
    for (final w in s.windows) {
      if (w.monitorId != widget.env.output.monitorId || w.minimized) continue;
      if (w.workspaceId > 0 && activeWs > 0 && w.workspaceId != activeWs) {
        continue;
      }
      final g = w.geometry;
      if (g != null && g.width > 1 && g.height > 1) {
        rects.add(g);
      }
    }
    return rects;
  }

  bool _hitsVisibleWindow(Offset localPos) {
    if (ref.read(widget.services.desktopVisible)) return false;
    if (_hasShellOverlayOpen) return true;
    final screenPos = widget.env.output.logicalRect.topLeft + localPos;
    for (final wr in _readLiveWindowRects()) {
      if (wr.inflate(2).contains(screenPos)) return true;
    }
    return false;
  }

  bool _hitsOutputWidget(Offset local) {
    for (final w in widget.outputWidgetBounds.values) {
      if (local.dx >= w.left &&
          local.dx <= w.left + w.width &&
          local.dy >= w.top &&
          local.dy <= w.top + w.height) {
        return true;
      }
    }
    return false;
  }

  bool _isEligibleExternalDropPoint(Offset local) =>
      _pointerOverDesktop &&
      !_hitsVisibleWindow(local) &&
      !_hitsOutputWidget(local);

  void _flashDropTarget(String targetId) {
    _dropPulseTimer?.cancel();
    _mutateState(() => _dropPulseTargetId = targetId);
    _dropPulseTimer = Timer(const Duration(milliseconds: 260), () {
      _dropPulseTimer = null;
      if (mounted && _dropPulseTargetId == targetId) {
        _mutateState(() => _dropPulseTargetId = null);
      }
    });
  }

  void _updateCanvasSnapSlotPreview(
    Offset? local, {
    bool copyBadge = false,
    Set<String> excludeIds = const <String>{},
    Offset? grabOffset,
    bool allowWhenAutoArrange = false,
  }) {
    if (_dragActive) return;
    final snap = _layoutCache;
    final snapToGrid = effectiveDesktopIconsSnapToGrid(kitPreset.value);
    final autoArrange = effectiveDesktopIconsAutoArrange(kitPreset.value);
    if (local == null ||
        snap == null ||
        !snapToGrid ||
        (autoArrange && !allowWhenAutoArrange)) {
      if (_dragSnapCellNotifier.value != null) {
        _dragSnapCellNotifier.value = null;
      }
      if (_snapPreviewCopyNotifier.value) {
        _snapPreviewCopyNotifier.value = false;
      }
      return;
    }
    final occupied = excludeIds.isEmpty
        ? snap.layout.coords.values.toSet()
        : <DesktopGridCoord>{
            for (final e in snap.layout.coords.entries)
              if (!excludeIds.contains(e.key)) e.value,
          };
    final ptX = grabOffset == null
        ? local.dx
        : local.dx - grabOffset.dx + snap.layout.metrics.cellWidth * 0.5;
    final ptY = grabOffset == null
        ? local.dy
        : local.dy - grabOffset.dy + snap.layout.metrics.cellHeight * 0.5;
    final cell = DesktopIconsGridEngine.nearestFreeCellForPoint(
      x: ptX,
      y: ptY,
      metrics: snap.layout.metrics,
      occupied: occupied,
      blocked: snap.layout.blockedCells,
    );
    final rect = cell != null ? snap.layout.metrics.rectForCell(cell) : null;
    if (_dragSnapCellNotifier.value != rect) {
      _dragSnapCellNotifier.value = rect;
    }
    final nextCopy = rect != null && copyBadge;
    if (_snapPreviewCopyNotifier.value != nextCopy) {
      _snapPreviewCopyNotifier.value = nextCopy;
    }
  }

  void _syncHoverSpringLoad(String? targetId) {
    final snap = _layoutCache;
    if (targetId == null || snap == null) {
      _cancelSpringLoadFolder();
      return;
    }
    _updateSpringLoadFolder(targetId, snap.byId);
  }

  bool _acceptsBusPayload(ShellDragPayload payload) {
    if (payload.sourceSurfaceId == 'desktop.icons') {
      // Accept a desktop-originated drag returning back over the desktop while
      // mirrored from a Wayland handoff so releasing repositions the icon(s).
      return shellCrossSurfaceDragBus.isNativeHandoffActive &&
          payload.extra['leaderId'] is String;
    }
    if (payload.clipboardEntryId != null) return true;
    if ((payload.kind == ShellDragPayloadKind.file ||
            payload.kind == ShellDragPayloadKind.dockFile) &&
        payload.filePaths.isNotEmpty) {
      return true;
    }
    if (payload.kind == ShellDragPayloadKind.text &&
        (payload.textPayload?.trim().isNotEmpty ?? false)) {
      return true;
    }
    final bytes = payload.extra['imageBytes'];
    return bytes is Uint8List && bytes.isNotEmpty;
  }

  void _registerDesktopBusDropTarget() {
    _unregisterDesktopBusDropTarget();
    final key = '$_desktopBusSurfaceId:files:${identityHashCode(this)}';
    _busDropTargetKey = key;
    shellCrossSurfaceDragBus.registerTarget(
      key,
      ShellCrossSurfaceDropTarget(
        surfaceId: _desktopBusSurfaceId,
        zone: 'files',
        outputName: widget.env.output.name,
        monitorId: widget.env.output.monitorId,
        priority: 8,
        accepts: _acceptsBusPayload,
        hitTest: (pos, payload) {
          if (!mounted || widget.editing || widget.occluded) return null;
          final outRect = widget.env.output.logicalRect;
          final global = Offset(pos.dx, pos.dy);
          if (!outRect.contains(global)) return null;
          final local = global - outRect.topLeft;
          if (_hitsVisibleWindow(local)) return null;
          final isSelfReposition = payload.sourceSurfaceId == 'desktop.icons';
          if (isSelfReposition &&
              !_effectiveWorkArea().containsPoint(local.dx, local.dy)) {
            return null;
          }
          _busDropLastLocalPos = local;
          final snap = _layoutCache;
          final selfDragIds = isSelfReposition
              ? _DesktopIconsDragBridge.extractSelfDragIds(payload)
              : const <String>{};
          final isFileDrag = payload.filePaths.isNotEmpty;
          final forceCopy = shellCrossSurfaceDragBus.isCopyModifierActive;
          final rawHitId = snap != null
              ? _hitTestFolderOrTrashTarget(
                  localPos: local,
                  dragIds: selfDragIds,
                  rects: snap.layout.rects,
                  byId: snap.byId,
                )
              : null;
          final rawTarget = rawHitId != null ? snap?.byId[rawHitId] : null;
          final validTarget =
              rawTarget != null &&
              (isFileDrag ||
                  rawTarget.kind == DesktopItemKind.directory ||
                  rawTarget.kind == DesktopItemKind.virtualHome);
          final folderOrTrashId = validTarget ? rawHitId : null;
          final zh = _lastZh;
          if (isSelfReposition) {
            final visual = payload.extra['desktopVisual'];
            if (visual is DesktopDragGhostVisual) {
              visual.collapsed.value = folderOrTrashId != null;
            }
          }
          if (folderOrTrashId != null && rawTarget != null) {
            final target = rawTarget;
            _updateCanvasSnapSlotPreview(null);
            if (target.kind == DesktopItemKind.virtualTrash) {
              return ShellDropHover(
                targetSurfaceId: _desktopBusSurfaceId,
                targetZone: folderOrTrashId,
                outputName: widget.env.output.name,
                monitorId: widget.env.output.monitorId,
                action: ShellDropAction.trash,
                actionLabel: zh ? '移到废纸篓' : 'Move to Trash',
              );
            }
            if (target.kind == DesktopItemKind.desktopEntry) {
              return ShellDropHover(
                targetSurfaceId: _desktopBusSurfaceId,
                targetZone: folderOrTrashId,
                outputName: widget.env.output.name,
                monitorId: widget.env.output.monitorId,
                action: ShellDropAction.openWith,
                actionLabel: zh
                    ? '用 ${target.displayName} 打开'
                    : 'Open with ${target.displayName}',
              );
            }
            final copyIntoFolder = forceCopy || !isFileDrag;
            return ShellDropHover(
              targetSurfaceId: _desktopBusSurfaceId,
              targetZone: folderOrTrashId,
              outputName: widget.env.output.name,
              monitorId: widget.env.output.monitorId,
              action: copyIntoFolder
                  ? ShellDropAction.copy
                  : ShellDropAction.move,
              actionLabel: copyIntoFolder
                  ? (zh
                        ? '拷贝到“${target.displayName}”'
                        : 'Copy to "${target.displayName}"')
                  : (zh
                        ? '移到“${target.displayName}”'
                        : 'Move to "${target.displayName}"'),
            );
          }
          if (isSelfReposition) {
            final grabOffset = _DesktopIconsDragBridge.extractSelfGrabOffset(
              payload,
            );
            _updateCanvasSnapSlotPreview(
              local,
              copyBadge: forceCopy,
              excludeIds: selfDragIds,
              grabOffset: grabOffset,
              allowWhenAutoArrange: true,
            );
            return ShellDropHover(
              targetSurfaceId: _desktopBusSurfaceId,
              targetZone: 'canvas',
              outputName: widget.env.output.name,
              monitorId: widget.env.output.monitorId,
              action: forceCopy ? ShellDropAction.copy : ShellDropAction.move,
            );
          }
          _updateCanvasSnapSlotPreview(local, copyBadge: forceCopy);
          final useMove = isFileDrag && !forceCopy;
          return ShellDropHover(
            targetSurfaceId: _desktopBusSurfaceId,
            targetZone: 'canvas',
            outputName: widget.env.output.name,
            monitorId: widget.env.output.monitorId,
            action: useMove ? ShellDropAction.move : ShellDropAction.copy,
            actionLabel: useMove
                ? (zh ? '移到桌面' : 'Move to Desktop')
                : (zh ? '放到桌面' : 'Copy to Desktop'),
          );
        },
        onDrop: _handleInternalBusFileDrop,
      ),
    );
  }

  void _unregisterDesktopBusDropTarget() {
    if (_busDropTargetKey.isNotEmpty) {
      shellCrossSurfaceDragBus.unregisterTarget(_busDropTargetKey);
      _busDropTargetKey = '';
    }
  }

  void _onCrossSurfaceBusChanged() {
    if (!mounted) return;
    if (_detachedDragActive && shellCrossSurfaceDragBus.isNativeHandoffActive) {
      _teardownDetachedDesktopDrag();
      _cancelSpringLoadFolder();
      _dragSnapCellNotifier.value = null;
      _dragCollapsedNotifier.value = true;
      _dragPileCache = const <DesktopFileItem>[];
      _dragFormationCache = const <_DragFormationMember>[];
      _mutateState(() {
        _dragLeaderId = null;
        _dragIds = const <String>{};
        _dragStartLocal = null;
        _dragLastPointerLocal = null;
        _dragActive = false;
        _crossSurfaceStarted = false;
        _hoverDropTargetId = null;
        _hoverDropCell = null;
      });
      return;
    }
    // If an external Wayland handoff ended our active desktop drag mid-gesture,
    // reset local drag state immediately so source tiles never remain dimmed.
    if (_crossSurfaceStarted && !shellCrossSurfaceDragBus.isDragging) {
      _teardownDetachedDesktopDrag();
      _cancelSpringLoadFolder();
      _springOpenedTargetIds.clear();
      _dragSnapCellNotifier.value = null;
      _dragCollapsedNotifier.value = false;
      _dragCopyModeNotifier.value = false;
      _dragPileCache = const <DesktopFileItem>[];
      _dragFormationCache = const <_DragFormationMember>[];
      _mutateState(() {
        _dragLeaderId = null;
        _dragIds = const <String>{};
        _dragStartLocal = null;
        _dragLastPointerLocal = null;
        _dragActive = false;
        _crossSurfaceStarted = false;
        _hoverDropTargetId = null;
        _hoverDropCell = null;
      });
    }

    final hover = shellCrossSurfaceDragBus.hover;
    final overSelf = hover?.targetSurfaceId == _desktopBusSurfaceId;
    final nextTargetId =
        (overSelf && hover != null && hover.targetZone != 'canvas')
        ? hover.targetZone
        : null;
    final nextCanvas = overSelf && hover?.targetZone == 'canvas';
    if (!overSelf && !_dragActive && _externalDropHoverTargetId == null) {
      if (_busDropHoverCanvas) _updateCanvasSnapSlotPreview(null);
      if (_busDropHoverTargetId != null) _cancelSpringLoadFolder();
    } else if (nextTargetId != _busDropHoverTargetId) {
      _syncHoverSpringLoad(nextTargetId);
    }
    if (nextTargetId != _busDropHoverTargetId ||
        nextCanvas != _busDropHoverCanvas) {
      _mutateState(() {
        _busDropHoverTargetId = nextTargetId;
        _busDropHoverCanvas = nextCanvas;
      });
    }
  }

  void _handleInternalBusFileDrop(
    ShellDragPayload payload,
    ShellDropHover hover,
  ) {
    _cancelSpringLoadFolder();
    _updateCanvasSnapSlotPreview(null);
    if (payload.sourceSurfaceId == 'desktop.icons') {
      _commitSelfDesktopBusReposition(payload, hover, _busDropLastLocalPos);
      return;
    }
    final zh = _lastZh;
    final snap = _layoutCache;
    final dropLocal = _busDropLastLocalPos;
    final kb = HardwareKeyboard.instance;
    final forceCopy =
        shellCrossSurfaceDragBus.isCopyModifierActive ||
        kb.isAltPressed ||
        kb.isControlPressed;

    final paths = payload.filePaths;
    if (paths.isNotEmpty) {
      if (hover.targetZone != 'canvas' && snap != null) {
        final target = snap.byId[hover.targetZone];
        if (target != null) {
          _flashDropTarget(target.id);
          _commitDropOntoItemTarget(
            target,
            paths,
            zh: zh,
            copy: forceCopy && target.kind != DesktopItemKind.virtualTrash,
            smartSameFsMove: target.kind != DesktopItemKind.virtualTrash,
          );
          return;
        }
      }
      _landImportedPaths(
        paths,
        dropLocal: dropLocal,
        forceCopy: forceCopy,
      );
      return;
    }

    // Clipboard image bytes or text/URL dropped from Clipboard Popover / Spotlight.
    final targetDir = (hover.targetZone != 'canvas' && snap != null)
        ? () {
            final t = snap.byId[hover.targetZone];
            if (t != null &&
                (t.kind == DesktopItemKind.directory ||
                    t.kind == DesktopItemKind.virtualHome) &&
                t.path.startsWith('/')) {
              _flashDropTarget(t.id);
              return t.path;
            }
            return shellDesktopFilesService.desktopDir;
          }()
        : shellDesktopFilesService.desktopDir;

    final bytes = payload.extra['imageBytes'];
    if (bytes is Uint8List && bytes.isNotEmpty) {
      _landSavedDroppedContent(
        targetDir: targetDir,
        mimeType: 'image/png',
        data: bytes,
        dropLocal: dropLocal,
        zh: zh,
      );
      return;
    }

    final clipId = payload.clipboardEntryId;
    if (clipId != null) {
      _landClipboardHistoryDrop(
        clipId: clipId,
        fallbackText: payload.textPayload,
        hoveredTargetId: hover.targetZone != 'canvas' ? hover.targetZone : null,
        targetDir: targetDir,
        dropLocal: dropLocal,
        forceCopy: forceCopy,
        zh: zh,
      );
      return;
    }

    final text = payload.textPayload?.trim();
    if (text == null || text.isEmpty) return;
    _landSavedDroppedContent(
      targetDir: targetDir,
      mimeType: 'text/plain',
      data: Uint8List.fromList(utf8.encode(text)),
      dropLocal: dropLocal,
      zh: zh,
    );
  }

  void _landClipboardHistoryDrop({
    required int clipId,
    required String? fallbackText,
    required String? hoveredTargetId,
    required String targetDir,
    required Offset? dropLocal,
    required bool forceCopy,
    required bool zh,
  }) {
    unawaited(() async {
      final service = ref.read(clipboardHistoryServiceProvider);
      final entry = service.lastSnapshot?.entries
          .where((e) => e.id == clipId)
          .firstOrNull;
      final mimes = entry?.mimeTypes ?? const <String>[];
      if (mimes.contains('text/uri-list')) {
        try {
          final data = await service.readData(clipId, 'text/uri-list');
          if (!mounted) return;
          final rawLines = const LineSplitter()
              .convert(utf8.decode(data.bytes, allowMalformed: true))
              .map((l) => l.trim())
              .where((l) => l.isNotEmpty && !l.startsWith('#'))
              .toList(growable: false);
          if (rawLines.isNotEmpty) {
            final snap = _layoutCache;
            if (hoveredTargetId != null && snap != null) {
              final target = snap.byId[hoveredTargetId];
              final paths = <String>[
                for (final line in rawLines)
                  if (DesktopFilesService.decodeDroppedFilePath(line) != null)
                    DesktopFilesService.decodeDroppedFilePath(line)!,
              ];
              if (target != null && paths.isNotEmpty) {
                _flashDropTarget(target.id);
                _commitDropOntoItemTarget(
                  target,
                  paths,
                  zh: zh,
                  copy: true,
                  smartSameFsMove: false,
                );
                return;
              }
            }
            _landImportedPaths(rawLines, dropLocal: dropLocal, forceCopy: true);
            return;
          }
        } on Object {
          // Fall through to image/text decoding.
        }
      }

      const imageCandidates = <String>[
        'image/png',
        'image/jpeg',
        'image/webp',
        'image/gif',
      ];
      final imgMime = imageCandidates.where(mimes.contains).firstOrNull;
      if (imgMime != null) {
        try {
          final data = await service.readData(clipId, imgMime);
          if (mounted && data.bytes.isNotEmpty) {
            _landSavedDroppedContent(
              targetDir: targetDir,
              mimeType: imgMime,
              data: data.bytes,
              dropLocal: dropLocal,
              zh: zh,
            );
            return;
          }
        } on Object {
          // Fall through to text fallback.
        }
      }

      const textCandidates = <String>[
        'text/plain;charset=utf-8',
        'text/plain',
      ];
      final textMime = textCandidates.where(mimes.contains).firstOrNull;
      if (textMime != null) {
        try {
          final data = await service.readData(clipId, textMime);
          if (mounted && data.bytes.isNotEmpty) {
            _landSavedDroppedContent(
              targetDir: targetDir,
              mimeType: 'text/plain',
              data: data.bytes,
              dropLocal: dropLocal,
              zh: zh,
            );
            return;
          }
        } on Object {
          // Fall through to preview text.
        }
      }

      final fallback = fallbackText?.trim();
      if (mounted && fallback != null && fallback.isNotEmpty) {
        _landSavedDroppedContent(
          targetDir: targetDir,
          mimeType: 'text/plain',
          data: Uint8List.fromList(utf8.encode(fallback)),
          dropLocal: dropLocal,
          zh: zh,
        );
      }
    }());
  }

  void _landImportedPaths(
    List<String> rawPathsOrUris, {
    required Offset? dropLocal,
    required bool forceCopy,
  }) {
    final snap = _layoutCache;
    final outRect = widget.env.output.logicalRect;
    final layoutKey = DesktopIconsGridEngine.layoutKeyForOutput(
      widget.env.output.name,
      outRect.width,
      outRect.height,
    );
    final snapToGrid = effectiveDesktopIconsSnapToGrid(kitPreset.value);
    final autoArrange = effectiveDesktopIconsAutoArrange(kitPreset.value);

    unawaited(() async {
      final imported = await shellDesktopFilesService.importDroppedPaths(
        rawPathsOrUris,
        smartSameFsMove: !forceCopy,
        autoRefresh: false,
      );
      if (imported.isEmpty || !mounted) return;
      final itemIds = <String>[
        for (final p in imported)
          if (p.split('/').last.isNotEmpty) 'file:${p.split('/').last}',
      ];
      Map<String, Offset> targetPositions = const <String, Offset>{};
      if (!autoArrange && dropLocal != null && snap != null && itemIds.isNotEmpty) {
        targetPositions = _placeCreatedItemsAt(
          itemIds: itemIds,
          atLocalPos: dropLocal,
          layoutKey: layoutKey,
          layout: snap.layout,
          snapToGrid: snapToGrid,
        );
      }
      await shellDesktopFilesService.refresh();
      if (!mounted || itemIds.isEmpty) return;

      final byId = <String, DesktopFileItem>{
        for (final it in shellDesktopFilesService.items) it.id: it,
      };
      final pile = <DesktopFileItem>[
        for (final id in itemIds.take(3))
          if (byId[id] != null) byId[id]!,
      ];
      final firstTarget = targetPositions[itemIds.first];
      if (itemIds.length == 1 &&
          dropLocal != null &&
          firstTarget != null &&
          pile.isNotEmpty &&
          snap != null) {
        final m = snap.layout.metrics;
        final fromTopLeft = Offset(
          dropLocal.dx - m.cellWidth * 0.5,
          dropLocal.dy - m.cellHeight * 0.5,
        );
        if ((fromTopLeft - firstTarget).distance > 3.0) {
          _triggerDropSettle(
            fromTopLeft: fromTopLeft,
            toTopLeft: firstTarget,
            pile: pile,
            count: 1,
            absorbIntoTarget: false,
            settlingIds: <String>{itemIds.first},
          );
        }
      }
      _mutateState(() {
        _selectionAnchorId = itemIds.first;
        _selectedIds
          ..clear()
          ..addAll(itemIds);
      });
    }());
  }

  void _landSavedDroppedContent({
    required String targetDir,
    required String mimeType,
    required Uint8List data,
    required Offset? dropLocal,
    required bool zh,
  }) {
    final snap = _layoutCache;
    final outRect = widget.env.output.logicalRect;
    final layoutKey = DesktopIconsGridEngine.layoutKeyForOutput(
      widget.env.output.name,
      outRect.width,
      outRect.height,
    );
    final snapToGrid = effectiveDesktopIconsSnapToGrid(kitPreset.value);
    final autoArrange = effectiveDesktopIconsAutoArrange(kitPreset.value);

    unawaited(() async {
      final res = await saveDroppedContentToDirectory(
        targetDir: targetDir,
        mimeType: mimeType,
        data: data,
        zh: zh,
      );
      if (!res.ok || res.path == null || !mounted) return;
      final base = res.path!.split('/').last;
      final id = base.isNotEmpty ? 'file:$base' : null;
      Map<String, Offset> targetPositions = const <String, Offset>{};
      if (targetDir == shellDesktopFilesService.desktopDir &&
          id != null &&
          !autoArrange &&
          dropLocal != null &&
          snap != null) {
        targetPositions = _placeCreatedItemsAt(
          itemIds: <String>[id],
          atLocalPos: dropLocal,
          layoutKey: layoutKey,
          layout: snap.layout,
          snapToGrid: snapToGrid,
        );
      }
      await shellDesktopFilesService.refresh();
      if (!mounted || id == null || targetDir != shellDesktopFilesService.desktopDir) {
        return;
      }
      final created = shellDesktopFilesService.items
          .where((it) => it.id == id)
          .firstOrNull;
      final firstTarget = targetPositions[id];
      if (created != null &&
          dropLocal != null &&
          firstTarget != null &&
          snap != null) {
        final m = snap.layout.metrics;
        _triggerDropSettle(
          fromTopLeft: Offset(
            dropLocal.dx - m.cellWidth * 0.5,
            dropLocal.dy - m.cellHeight * 0.5,
          ),
          toTopLeft: firstTarget,
          pile: <DesktopFileItem>[created],
          count: 1,
          absorbIntoTarget: false,
          settlingIds: <String>{id},
        );
      }
      _mutateState(() {
        _selectionAnchorId = id;
        _selectedIds
          ..clear()
          ..add(id);
      });
    }());
  }

  void _performDesktopUndo(bool zh) {
    if (!shellDesktopUndoStack.canUndo) return;
    unawaited(() async {
      final res = await shellDesktopUndoStack.undoLast();
      if (res.ok) {
        await shellDesktopFilesService.refresh();
        shellToastStore.show(
          title: res.entry?.label(zh: zh) ?? (zh ? '已撤销' : 'Undone'),
          body: '',
          icon: 'undo',
        );
      } else {
        shellToastStore.show(
          title: zh ? '无法撤销' : 'Cannot Undo',
          body: res.error ?? '',
          icon: 'warning',
          tone: 'error',
        );
      }
    }());
  }

  void _attachExternalDragCursorWatch() {
    final bridge = ref.read(denialBridgeProvider);
    _externalDragListenable = bridge.shellDrops.drag;
    _externalDragListenable!.addListener(_onExternalShellDragChanged);
  }

  void _detachExternalDragCursorWatch() {
    _externalDragListenable?.removeListener(_onExternalShellDragChanged);
    _externalDragListenable = null;
    _externalDragCursorSub?.cancel();
    _externalDragCursorSub = null;
    _refuseDirectExternalDrop();
  }

  void _refuseDirectExternalDrop() {
    if (_externalAcceptedDragId == null && _externalAcceptedMime == null) {
      return;
    }
    _externalAcceptedDragId = null;
    _externalAcceptedMime = null;
    if (mounted) {
      ref.read(denialBridgeProvider).shellDrops.refuse(_externalDropToken);
    }
  }

  void _onDesktopExternalPointerEnter(Offset local) {
    _pointerOverDesktop = true;
    _externalDropLastLocalPos = local;
    _syncDirectExternalDrop(local);
  }

  void _onDesktopExternalPointerHover(Offset local) {
    _pointerOverDesktop = true;
    _externalDropLastLocalPos = local;
    _syncDirectExternalDrop(local);
  }

  void _onDesktopExternalPointerExit() {
    _pointerOverDesktop = false;
    _refuseDirectExternalDrop();
    _cancelSpringLoadFolder();
    _springOpenedTargetIds.clear();
    _updateCanvasSnapSlotPreview(null);
    if (_externalDropHoverTargetId != null) {
      _mutateState(() => _externalDropHoverTargetId = null);
    }
  }

  void _syncDirectExternalDrop(Offset local) {
    if (!mounted || widget.editing || widget.occluded) {
      _refuseDirectExternalDrop();
      return;
    }
    final drops = ref.read(denialBridgeProvider).shellDrops;
    final drag = drops.drag.value;
    final isOwnMirrored =
        shellCrossSurfaceDragBus.isNativeHandoffActive &&
        shellCrossSurfaceDragBus.activePayload?.sourceSurfaceId ==
            'desktop.icons';
    if (drag == null ||
        isOwnMirrored ||
        !_isEligibleExternalDropPoint(local)) {
      _refuseDirectExternalDrop();
      return;
    }
    String? bestMime;
    for (final candidate in _kDesktopExternalDropMimes) {
      if (drag.mimeTypes.contains(candidate)) {
        bestMime = candidate;
        break;
      }
    }
    if (bestMime == null) {
      _refuseDirectExternalDrop();
      return;
    }
    if (_externalAcceptedDragId != drag.id ||
        _externalAcceptedMime != bestMime) {
      _externalAcceptedDragId = drag.id;
      _externalAcceptedMime = bestMime;
      drops.accept(_externalDropToken, bestMime, (mime, data) {
        if (!mounted) return;
        _externalAcceptedDragId = null;
        _externalAcceptedMime = null;
        _handleExternalDesktopDrop(ApplicationDrop(mime, data));
      });
    }
  }

  void _onExternalShellDragChanged() {
    if (!mounted) return;
    final active = _externalDragListenable?.value != null;
    final isOwnMirrored =
        shellCrossSurfaceDragBus.isNativeHandoffActive &&
        shellCrossSurfaceDragBus.activePayload?.sourceSurfaceId ==
            'desktop.icons';
    if (active && !isOwnMirrored) {
      _externalDragCursorSub ??= ref
          .read(denialBridgeProvider)
          .cursorPositions
          .listen(_onExternalDragCursorMove);
      final last = _externalDropLastLocalPos;
      if (_pointerOverDesktop && last != null) {
        _syncDirectExternalDrop(last);
      }
      return;
    }
    _externalDragCursorSub?.cancel();
    _externalDragCursorSub = null;
    _refuseDirectExternalDrop();
    _cancelSpringLoadFolder();
    _springOpenedTargetIds.clear();
    _updateCanvasSnapSlotPreview(null);
    if (_externalDropHoverTargetId != null) {
      _mutateState(() => _externalDropHoverTargetId = null);
    }
  }

  void _onExternalDragCursorMove(Offset globalPos) {
    if (!mounted || widget.editing || widget.occluded) return;
    final outRect = widget.env.output.logicalRect;
    if (!outRect.contains(globalPos)) {
      _refuseDirectExternalDrop();
      _cancelSpringLoadFolder();
      _updateCanvasSnapSlotPreview(null);
      if (_externalDropHoverTargetId != null) {
        _mutateState(() => _externalDropHoverTargetId = null);
      }
      return;
    }
    final local = globalPos - outRect.topLeft;
    _externalDropLastLocalPos = local;
    _syncDirectExternalDrop(local);

    final eligible = _isEligibleExternalDropPoint(local);
    final snap = _layoutCache;
    final hitId = (snap != null && eligible)
        ? _hitTestFolderOrTrashTarget(
            localPos: local,
            dragIds: const <String>{},
            rects: snap.layout.rects,
            byId: snap.byId,
          )
        : null;
    final kb = HardwareKeyboard.instance;
    final copyMod = kb.isAltPressed || kb.isControlPressed;
    if (hitId != null) {
      _updateCanvasSnapSlotPreview(null);
    } else if (eligible) {
      _updateCanvasSnapSlotPreview(local, copyBadge: copyMod);
    } else {
      _updateCanvasSnapSlotPreview(null);
    }
    if (hitId != _externalDropHoverTargetId) {
      _syncHoverSpringLoad(hitId);
      _mutateState(() => _externalDropHoverTargetId = hitId);
    }
  }

  void _handleExternalDesktopDrop(ApplicationDrop drop) {
    _cancelSpringLoadFolder();
    _updateCanvasSnapSlotPreview(null);
    final mime = drop.mimeType.trim().toLowerCase();
    final dropLocal = _externalDropLastLocalPos;
    final snap = _layoutCache;
    // Packet 3 (drag end) arrives before Packet 4 (transfer payload) and clears
    // `_externalDropHoverTargetId`, so re-resolve the exact hovered folder /
    // trash / app target from `dropLocal` if hover was already cleared.
    final hoveredTargetId =
        _externalDropHoverTargetId ??
        ((dropLocal != null && snap != null)
            ? _hitTestFolderOrTrashTarget(
                localPos: dropLocal,
                dragIds: const <String>{},
                rects: snap.layout.rects,
                byId: snap.byId,
              )
            : null);
    if (_externalDropHoverTargetId != null) {
      _mutateState(() => _externalDropHoverTargetId = null);
    }
    final zh = _lastZh;
    final kb = HardwareKeyboard.instance;
    final forceCopy = kb.isAltPressed || kb.isControlPressed;

    if (mime == 'text/uri-list') {
      final rawLines = const LineSplitter()
          .convert(utf8.decode(drop.data, allowMalformed: true))
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty && !l.startsWith('#'))
          .toList(growable: false);
      if (rawLines.isEmpty) return;
      final paths = <String>[
        for (final uri in drop.uris)
          if (uri.scheme == 'file') uri.toFilePath(),
      ];
      if (hoveredTargetId != null && snap != null && paths.isNotEmpty) {
        final target = snap.byId[hoveredTargetId];
        if (target != null) {
          _flashDropTarget(target.id);
          if (_commitDropOntoItemTarget(
            target,
            paths,
            zh: zh,
            copy: forceCopy && target.kind != DesktopItemKind.virtualTrash,
            smartSameFsMove: target.kind != DesktopItemKind.virtualTrash,
          )) {
            return;
          }
        }
      }
      _landImportedPaths(
        rawLines,
        dropLocal: dropLocal,
        forceCopy: forceCopy,
      );
      return;
    }

    // Raw image bytes or text/URL dropped from browsers or editors.
    final targetDir = (hoveredTargetId != null && snap != null)
        ? () {
            final t = snap.byId[hoveredTargetId];
            if (t != null &&
                (t.kind == DesktopItemKind.directory ||
                    t.kind == DesktopItemKind.virtualHome) &&
                t.path.startsWith('/')) {
              return t.path;
            }
            return shellDesktopFilesService.desktopDir;
          }()
        : shellDesktopFilesService.desktopDir;
    _landSavedDroppedContent(
      targetDir: targetDir,
      mimeType: mime,
      data: drop.data,
      dropLocal: dropLocal,
      zh: zh,
    );
  }
}
