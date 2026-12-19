part of 'desktop_icons_layer.dart';

/// Detached cross-surface drag continuation and native-mirror return-to-desktop
/// repositioning for [_DesktopIconsLayerState].
extension _DesktopIconsDragBridge on _DesktopIconsLayerState {
  static Set<String> extractSelfDragIds(ShellDragPayload payload) {
    final raw = payload.extra['dragIds'];
    if (raw is List) {
      return <String>{
        for (final v in raw)
          if (v is String && v.isNotEmpty) v,
      };
    }
    final leader = payload.extra['leaderId'];
    if (leader is String && leader.isNotEmpty) return <String>{leader};
    return const <String>{};
  }

  static Offset extractSelfGrabOffset(ShellDragPayload payload) {
    final gx = payload.extra['grabOffsetX'];
    final gy = payload.extra['grabOffsetY'];
    if (gx is num && gy is num && gx.isFinite && gy.isFinite) {
      return Offset(gx.toDouble(), gy.toDouble());
    }
    return Offset.zero;
  }

  void _onItemDragCancelled({
    required DesktopIconsLayoutResult layout,
    required Map<String, DesktopFileItem> byId,
    required DesktopGridRect workArea,
    required String layoutKey,
    required bool validDisplaySize,
    required bool zh,
  }) {
    if (_dragActive &&
        _crossSurfaceStarted &&
        !shellCrossSurfaceDragBus.isNativeHandoffActive &&
        shellCrossSurfaceDragBus.isDragging) {
      // Crossing from ShellSurfaceLayer.desktop into an aboveWindows surface
      // (Dock, Top Bar, Island) can cancel the originating tile's
      // GestureDetector while the mouse button is still held down. Continue
      // tracking live compositor cursor coordinates so dragging back to the
      // desktop moves the icon cleanly instead of prematurely snapping back.
      _enterDetachedDesktopDrag();
      return;
    }
    _endItemDrag(
      layout: layout,
      byId: byId,
      workArea: workArea,
      layoutKey: layoutKey,
      validDisplaySize: validDisplaySize,
      zh: zh,
    );
  }

  void _enterDetachedDesktopDrag() {
    if (_detachedDragActive || !mounted) return;
    _detachedDragActive = true;
    _detachedDragStartedAt = DateTime.now();
    final bridge = ref.read(denialBridgeProvider);
    _detachedDragCursorSub = bridge.cursorPositions.listen(
      _onDetachedDragCursorPos,
    );
    GestureBinding.instance.pointerRouter.addGlobalRoute(
      _onDetachedDragPointerEvent,
    );
    _detachedDragPointerBound = true;
    HardwareKeyboard.instance.addHandler(_onDetachedDragKeyEvent);
    _detachedDragKeyBound = true;
    _bumpDetachedDragWatchdog();
  }

  void _bumpDetachedDragWatchdog() {
    _detachedDragWatchdog?.cancel();
    _detachedDragWatchdog = Timer(const Duration(seconds: 15), () {
      _finishDetachedDesktopDrag(cancelled: true);
    });
  }

  void _teardownDetachedDesktopDrag() {
    _detachedDragActive = false;
    _detachedDragStartedAt = null;
    _detachedDragWatchdog?.cancel();
    _detachedDragWatchdog = null;
    _detachedDragCursorSub?.cancel();
    _detachedDragCursorSub = null;
    if (_detachedDragPointerBound) {
      GestureBinding.instance.pointerRouter.removeGlobalRoute(
        _onDetachedDragPointerEvent,
      );
      _detachedDragPointerBound = false;
    }
    if (_detachedDragKeyBound) {
      HardwareKeyboard.instance.removeHandler(_onDetachedDragKeyEvent);
      _detachedDragKeyBound = false;
    }
  }

  void _onDetachedDragCursorPos(Offset globalPos) {
    if (!_detachedDragActive || !mounted) return;
    if (shellCrossSurfaceDragBus.isNativeHandoffActive ||
        !shellCrossSurfaceDragBus.isDragging) {
      _teardownDetachedDesktopDrag();
      return;
    }
    _bumpDetachedDragWatchdog();
    final snap = _layoutCache;
    if (snap == null) return;
    final outOrigin = widget.env.output.logicalRect.topLeft;
    _updateItemDrag(
      localPos: globalPos - outOrigin,
      layout: snap.layout,
      byId: snap.byId,
      workArea: _effectiveWorkArea(),
    );
  }

  void _onDetachedDragPointerEvent(PointerEvent event) {
    if (!_detachedDragActive || !mounted) return;
    if (event is PointerUpEvent || event is PointerDownEvent) {
      _finishDetachedDesktopDrag();
      return;
    }
    if (event is PointerHoverEvent && event.buttons == 0) {
      final started = _detachedDragStartedAt;
      if (started != null &&
          DateTime.now().difference(started).inMilliseconds >= 80) {
        _finishDetachedDesktopDrag();
      }
    }
  }

  bool _onDetachedDragKeyEvent(KeyEvent event) {
    if (!_detachedDragActive) return false;
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      _finishDetachedDesktopDrag(cancelled: true);
    }
    return false;
  }

  void _finishDetachedDesktopDrag({bool cancelled = false}) {
    if (!_detachedDragActive) return;
    _teardownDetachedDesktopDrag();
    if (!mounted) return;
    if (cancelled) {
      _cancelSpringLoadFolder();
      _springOpenedTargetIds.clear();
      _dragSnapCellNotifier.value = null;
      _dragCollapsedNotifier.value = false;
      _dragCopyModeNotifier.value = false;
      _dragPileCache = const <DesktopFileItem>[];
      _dragFormationCache = const <_DragFormationMember>[];
      final wasCross = _crossSurfaceStarted;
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
      if (wasCross && shellCrossSurfaceDragBus.isDragging) {
        shellCrossSurfaceDragBus.endDrag(
          commit: false,
          outcomeOverride: ShellDragEndOutcome.snapBack,
        );
      }
      return;
    }
    final snap = _layoutCache;
    if (snap == null) return;
    final outRect = widget.env.output.logicalRect;
    final validSize = outRect.width >= 320 && outRect.height >= 240;
    _endItemDrag(
      layout: snap.layout,
      byId: snap.byId,
      workArea: _effectiveWorkArea(),
      layoutKey: DesktopIconsGridEngine.layoutKeyForOutput(
        widget.env.output.name,
        outRect.width,
        outRect.height,
      ),
      validDisplaySize: validSize,
      zh: _lastZh,
    );
  }

  void _commitSelfDesktopBusReposition(
    ShellDragPayload payload,
    ShellDropHover hover,
    Offset? dropLocal,
  ) {
    final snap = _layoutCache;
    if (snap == null || dropLocal == null) return;
    final zh = _lastZh;
    final leaderId = payload.extra['leaderId'] as String?;
    final dragIds = extractSelfDragIds(payload);
    if (leaderId == null || dragIds.isEmpty) return;

    final kb = HardwareKeyboard.instance;
    final isCopyDrop =
        shellCrossSurfaceDragBus.isCopyModifierActive || kb.isAltPressed;
    final bypassSnap = kb.isMetaPressed || kb.isControlPressed;

    if (hover.targetZone != 'canvas') {
      final target = snap.byId[hover.targetZone];
      final realPaths = _extractRealPaths(dragIds, snap.byId);
      if (target != null && realPaths.isNotEmpty) {
        _flashDropTarget(target.id);
        if (_commitDropOntoItemTarget(
          target,
          realPaths,
          zh: zh,
          copy: isCopyDrop,
        )) {
          _mutateState(() => _selectedIds.clear());
        }
      }
      return;
    }

    final outRect = widget.env.output.logicalRect;
    final validDisplaySize = outRect.width >= 320 && outRect.height >= 240;
    if (!validDisplaySize) return;
    final layoutKey = DesktopIconsGridEngine.layoutKeyForOutput(
      widget.env.output.name,
      outRect.width,
      outRect.height,
    );
    final grabOffset = extractSelfGrabOffset(payload);
    final releaseTopLeft = dropLocal - grabOffset;
    final snapToGrid =
        effectiveDesktopIconsSnapToGrid(kitPreset.value) && !bypassSnap;

    if (isCopyDrop) {
      final realPaths = _extractRealPaths(dragIds, snap.byId);
      if (realPaths.isNotEmpty) {
        unawaited(() async {
          final res = await shellDesktopFilesService.duplicateItems(realPaths);
          if (!res.ok || !mounted) return;
          await shellDesktopFilesService.refresh();
          if (!mounted) return;
          if (realPaths.length == 1 && res.path != null) {
            final base = res.path!.split('/').last;
            final createdId = 'file:$base';
            _placeCreatedItemAt(
              itemId: createdId,
              atLocalPos: dropLocal,
              layoutKey: layoutKey,
              layout: snap.layout,
              snapToGrid: snapToGrid,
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

    _instantPositionOnNextBuild = true;
    if (effectiveDesktopIconsAutoArrange(kitPreset.value)) {
      setKitDesktopIconsAutoArrange(false);
    }
    if (!snapToGrid) {
      saveDesktopIconFreePositionsForLayout(
        layoutKey,
        _computeFreeformDroppedPositions(
          layout: snap.layout,
          leaderId: leaderId,
          dragIds: dragIds,
          releaseTopLeft: releaseTopLeft,
        ),
      );
      return;
    }
    final occupied = <DesktopGridCoord>{
      for (final e in snap.layout.coords.entries)
        if (!dragIds.contains(e.key)) e.value,
    };
    final dropCell = DesktopIconsGridEngine.nearestFreeCellForPoint(
      x: releaseTopLeft.dx + snap.layout.metrics.cellWidth * 0.5,
      y: releaseTopLeft.dy + snap.layout.metrics.cellHeight * 0.5,
      metrics: snap.layout.metrics,
      occupied: occupied,
      blocked: snap.layout.blockedCells,
    );
    if (dropCell != null) {
      saveDesktopIconPositionsForLayout(
        layoutKey,
        _computeRelativeDroppedGridCoords(
          layout: snap.layout,
          leaderId: leaderId,
          dragIds: dragIds,
          dropCell: dropCell,
        ),
      );
    }
  }
}
