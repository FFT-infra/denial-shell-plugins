part of 'dock_container.dart';

/// Drag-reorder, window management, and slot building for [_DockContainerState].
extension _DockContainerDragActions on _DockContainerState {
  void _startDrag(
    _DockEntry entry,
    int entryIndex,
    int pinIndex,
    Offset screenPointer,
  ) {
    if (_dragKey != null) return;
    final pointer = _toShell(screenPointer);
    final slotIndex = _entrySlots[entryIndex];
    final slot = slotIndex == null ? null : _frame?.slots[slotIndex];
    _dragKey = appIdentity(entry.appId);
    _dragNewPin = entry.pin == null
        ? DockPin(
            id: entry.launchId ?? entry.appId,
            appId: entry.appId,
            name: entry.name,
          )
        : null;
    _dragFrom = entry.pin == null ? -1 : pinIndex;
    _dragTo = _dragFrom;
    _dragRecentFrom = entry.pin == null
        ? _builtEntries.take(entryIndex).where((c) => !c.pinned).length
        : -1;
    _dragRecentTo = _dragRecentFrom;
    _dragDx = 0;
    _dragDy = 0;
    final mainCenter = slot?.center ?? _capsuleStart;
    final crossCenter = _capsuleCross + _look.padding + _halfIcon;
    _dragOriginX = switch (_position) {
      DockPosition.bottom || DockPosition.top => _output.left + mainCenter,
      DockPosition.left => _output.left + crossCenter,
      DockPosition.right => _output.right - crossCenter,
    };
    _dragOriginY = switch (_position) {
      DockPosition.bottom => _output.top + _surfaceHeight - crossCenter,
      DockPosition.top => _output.top + crossCenter,
      DockPosition.left || DockPosition.right => _output.top + mainCenter,
    };
    // Denial starts the button pointer at the scene origin, so a grab that
    // reports (0,0) is anchored on the icon instead of the screen corner.
    final grabIsPlausible = _output.contains(pointer);
    _dragStartX = grabIsPlausible ? pointer.dx : _dragOriginX;
    _dragStartY = grabIsPlausible ? pointer.dy : _dragOriginY;
    _settledDisplayPins = null;
    _settledRecentsKeys = null;
    _appDragCollapse = 0.0;
    _appDragCollapseTarget = 0.0;
    _hoverTarget = 0;
    _insideCapsule = false;
    _syncLabel();
    _refreshState(() {});
    _ensureTicker();
    _evaluateHide();
  }

  /// A point on the screen in the units the dock is laid out in, which the
  /// shell may draw larger than the screen's. The dock's surface covers its
  /// output, so its own corner is the output's.
  Offset _toShell(Offset screen) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return screen;
    return box.globalToLocal(screen) / _relativeScale + _output.topLeft;
  }

  void _updateDrag(Offset screenPointer) {
    if (_dragKey == null) return;
    if (!screenPointer.dx.isFinite || !screenPointer.dy.isFinite) return;
    // The button pointer emits a stray move at the scene origin; a real dock
    // drag never visits that corner.
    if (screenPointer.dx == 0 && screenPointer.dy == 0) return;
    final pointer = _toShell(screenPointer);
    _refreshState(() {
      _dragDx = pointer.dx - _dragStartX;
      _dragDy = pointer.dy - _dragStartY;
      _refreshDragTarget();
    });
  }

  /// Omarchy waits for 6 px of travel along the dock before a drag starts
  /// reordering, so a press that wobbles keeps the icon where it is.
  static const double _reorderSlop = 6.0;

  bool _dragWillRemoveCurrent() {
    final key = _dragKey;
    if (key == null) return false;
    _DockEntry? entry;
    for (final candidate in _builtEntries) {
      if (appIdentity(candidate.appId) == key) {
        entry = candidate;
        break;
      }
    }
    final isPinned = _dragFrom >= 0;
    final running = entry?.windows.isNotEmpty ?? false;
    final isSuggestion = !isPinned && !running;
    return DockDrag.removalFor(
          pinned: isPinned,
          suggestion: isSuggestion,
          running: running,
          outside: _dragOutside,
        ) !=
        DockRemoval.none;
  }

  void _refreshDragTarget() {
    if (_dragKey == null || _settling) return;
    final willRemove = _dragWillRemoveCurrent();
    final nextCollapse = willRemove ? 1.0 : 0.0;
    if ((_appDragCollapseTarget - nextCollapse).abs() > 0.001) {
      _appDragCollapseTarget = nextCollapse;
      KitHaptics.tick();
      _scheduleTicker();
    }
    if (willRemove) {
      if (_dragFrom < 0) {
        _dragTo = -1;
        _dragRecentTo = _dragRecentFrom;
      }
      _mergeDwell.updateHoverTarget(targetId: null, isGroup: false);
      return;
    }
    // Real macOS Dock never freezes App reorder parting to merge icons into a
    // folder; keep App-Group merge dwell strictly gated behind explicit Live
    // Edit Mode or holding Alt.
    final allowMerge =
        kitDesktopEditMode.value || HardwareKeyboard.instance.isAltPressed;
    final hit = (allowMerge && !_dragOutside && _dragInPinRegion)
        ? DockAppMergeDwellController.hitTestCenterZone(
            pointerMain: _dragLocalMain,
            targets: _mergeDwellTargets,
            excludeId: _dragKey,
          )
        : null;
    _mergeDwell.updateHoverTarget(
      targetId: hit?.id,
      isGroup: hit?.isGroup ?? false,
    );
    if (hit != null) {
      return;
    }
    final travel = _vertical ? _dragDy : _dragDx;
    if (travel.abs() < _reorderSlop) {
      _dragTo = _dragFrom;
      _dragRecentTo = _dragRecentFrom;
      return;
    }
    if (_dragFrom >= 0) {
      _dragRecentTo = -1;
      if (_pinCenters.isEmpty) return;
      _dragTo = DockDrag.insertionIndex(
        centers: _pinCenters,
        pointerX: _dragLocalMain,
        fallback: _dragFrom,
      );
      return;
    }
    if (_dragOutside) {
      _dragTo = -1;
      _dragRecentTo = _dragRecentFrom;
      return;
    }
    if (_dragInPinRegion && _dragNewPin != null) {
      _dragRecentTo = -1;
      _dragTo = _pinCenters.isEmpty
          ? 0
          : DockDrag.insertionIndex(
              centers: <double>[..._pinCenters, _appendCenter],
              pointerX: _dragLocalMain,
              fallback: _pinCenters.length,
            );
      return;
    }
    _dragTo = -1;
    _dragRecentTo = _recentCenters.length >= 2
        ? DockDrag.insertionIndex(
            centers: _recentCenters,
            pointerX: _dragLocalMain,
            fallback: _dragRecentFrom.clamp(0, _recentCenters.length - 1),
          )
        : _dragRecentFrom;
  }

  /// Applies either the settled snapshot or live drag reorder to the unpinned
  /// (recent/running) slice of [baseEntries] without disturbing pinned entries.
  List<_DockEntry> _applyRecentEntriesPreview(List<_DockEntry> baseEntries) {
    final settledKeys = _settling ? _settledRecentsKeys : null;
    final liveMove =
        !_settling &&
            _dragFrom < 0 &&
            _dragTo < 0 &&
            _dragRecentFrom >= 0 &&
            _dragRecentTo >= 0 &&
            _dragRecentTo != _dragRecentFrom
        ? (from: _dragRecentFrom, to: _dragRecentTo)
        : null;
    if (settledKeys == null && liveMove == null) return baseEntries;
    final pinned = <_DockEntry>[];
    final unpinned = <_DockEntry>[];
    for (final entry in baseEntries) {
      (entry.pinned ? pinned : unpinned).add(entry);
    }
    if (unpinned.length < 2) return baseEntries;
    if (settledKeys != null) {
      final byKey = <String, _DockEntry>{
        for (final entry in unpinned) appIdentity(entry.appId): entry,
      };
      final ordered = <_DockEntry>[];
      for (final key in settledKeys) {
        final match = byKey.remove(key);
        if (match != null) ordered.add(match);
      }
      ordered.addAll(byKey.values);
      return <_DockEntry>[...pinned, ...ordered];
    }
    return <_DockEntry>[
      ...pinned,
      ...DockDrag.moved(unpinned, liveMove!.from, liveMove.to),
    ];
  }

  /// Pins as they would look at the current drop position. A pinned source is
  /// moved; a running source is shown inserted at the drop slot.
  List<DockPin> _displayPins(List<DockPin> pins) {
    final to = _dragTo;
    if (to < 0) return pins;
    if (_dragFrom >= 0) return DockDrag.moved(pins, _dragFrom, to);
    final newPin = _dragNewPin;
    return newPin == null ? pins : DockDrag.inserted(pins, newPin, to);
  }

  void _endDrag() {
    if (_dragKey == null || _settling) return;
    final key = _dragKey!;
    final from = _dragFrom;
    final to = _dragTo;
    final outside = _dragOutside;
    if (!outside) {
      // The pointer is still over the capsule after release, but no new enter
      // event will arrive; keep the dock awake under it.
      _insideCapsule = true;
      _pointerTarget = _dragLocalMain;
      _pointer = _dragLocalMain;
      _ensureTicker();
    }

    DockPin? pin;
    final pins = _settings.pinned;
    for (final candidate in pins) {
      if (appIdentity(candidate.appId) == key) {
        pin = candidate;
        break;
      }
    }
    final newPin = _dragNewPin;
    _mergeDwell.evaluateAtCurrentClock();
    if (!outside && _mergeDwell.isMergeActive) {
      final mergeTargetId = _mergeDwell.activeMergeTargetId!;
      final mergeIsGroup = _mergeDwell.activeTargetIsGroup;
      final draggedPin = pin ?? newPin;
      if (draggedPin != null) {
        unawaited(
          mergeDockInstanceAppGroup(
            ref,
            widget.surfaceId,
            dragged: draggedPin,
            targetId: mergeTargetId,
            targetIsGroup: mergeIsGroup,
            surface: widget.surface,
          ),
        );
        _finishDrag();
        return;
      }
    }
    if (outside) {
      _DockEntry? entry;
      for (final candidate in _builtEntries) {
        if (appIdentity(candidate.appId) == key) {
          entry = candidate;
          break;
        }
      }
      // Dragging out drops a pin, or dismisses a suggestion whose app is not
      // running. A running app stays: the dock is the only way back to its
      // windows, so dropping it here must not lose them. The entry is read
      // here, at release, so a launch that happened mid-drag counts.
      switch (DockDrag.removalFor(
        pinned: pin != null,
        suggestion: entry?.suggestion ?? false,
        running: entry?.windows.isNotEmpty ?? false,
        outside: true,
      )) {
        case DockRemoval.unpin:
          final removedPin = pin!;
          final removedName = entry?.name ?? removedPin;
          unawaited(
            togglePinOnDockInstance(
              ref,
              widget.surfaceId,
              removedPin,
              pinned: false,
              surface: widget.surface,
              currentPins: pins,
            ),
          );
          if (dockActionToastsEnabled.value) {
            unawaited(
              shellActions.dispatch(
                ShellActionEnvelope(
                  id: 'toast.show',
                  params: <String, Object?>{
                    'title': kitTr(context, 'Unpin'),
                    'message': removedName,
                    'icon': 'pin.slash',
                    'durationMs': 5000,
                    'actionLabel': kitTr(context, 'Undo'),
                    'undoActionId': 'dock.toggle_pin',
                    'undoActionParams': <String, Object?>{
                      'appId': removedPin,
                      'pinned': true,
                    },
                  },
                ),
              ),
            );
          }
        case DockRemoval.dismissRecent:
          unawaited(
            removeRecentFromDockInstance(
              ref,
              widget.surfaceId,
              key,
              surface: widget.surface,
            ),
          );
        case DockRemoval.none:
          _beginSettleBack();
          return;
      }
      _finishDrag();
      return;
    }
    if (newPin != null) {
      if (to < 0) {
        final recentFrom = _dragRecentFrom;
        final recentTo = _dragRecentTo;
        if (recentFrom >= 0 &&
            recentTo >= 0 &&
            recentTo != recentFrom &&
            recentFrom < _recentsShown.length &&
            recentFrom < _baseUnpinnedKeys.length) {
          final nextOrder = DockDrag.reorderRecents(
            members: _recentsOrder,
            shown: _recentsShown,
            from: recentFrom,
            to: recentTo,
          );
          final settledKeys = DockDrag.moved(
            _baseUnpinnedKeys,
            recentFrom,
            recentTo,
          );
          _recentsOrder = nextOrder;
          unawaited(
            ref
                .read(dockSettingsProvider.notifier)
                .setRecentsOrder(nextOrder, _parkedRecents),
          );
          _beginSettleRecent(recentTo, settledKeys);
          return;
        }
        _beginSettleBack();
        return;
      }
      unawaited(
        insertDockInstancePin(
          ref,
          widget.surfaceId,
          newPin,
          to,
          surface: widget.surface,
          currentPins: pins,
        ),
      );
      _beginSettle(to);
      return;
    }
    if (pin == null || to < 0 || to == from) {
      _beginSettleBack();
      return;
    }
    unawaited(
      moveDockInstancePin(
        ref,
        widget.surfaceId,
        from,
        to,
        surface: widget.surface,
        currentPins: pins,
      ),
    );
    _beginSettle(to);
  }

  /// Puts a picked-up icon back where it came from. [_endDrag] is for a
  /// pointer that let go over the dock: it keeps the dock awake under that
  /// pointer until it leaves. A finger that held an icon and lifted off is
  /// gone, and no leave event follows it, so the dock would stay awake for
  /// good.
  void _cancelDrag() {
    if (_settling) return;
    _finishDrag();
  }

  double? _currentDragSlotRestCenter() {
    final frame = _frame;
    final key = _dragKey;
    if (frame == null || key == null) return null;
    for (var i = 0; i < _builtSpecs.length && i < frame.slots.length; i++) {
      final spec = _builtSpecs[i];
      if (spec.kind == _SlotKind.app &&
          spec.entry != null &&
          spec.entry! < _builtEntries.length &&
          appIdentity(_builtEntries[spec.entry!].appId) == key) {
        return frame.slots[i].restCenter;
      }
    }
    return null;
  }

  /// Commit the order, then glide the source from its release position into the
  /// slot it now occupies; the row keeps a gap there until the glide lands, so
  /// the icon never jumps back to its old slot.
  void _beginSettle(int to) {
    final fallback = to < _pinCenters.length ? _pinCenters[to] : _appendCenter;
    final target = _dragFrom < 0
        ? (_currentDragSlotRestCenter() ?? fallback)
        : fallback;
    _beginSettleToMain(
      target,
      displayPins: _displayPins(_settings.pinned),
    );
  }

  void _beginSettleRecent(int to, List<String> settledKeys) {
    final target = to >= 0 && to < _recentCenters.length
        ? _recentCenters[to]
        : (_currentDragSlotRestCenter() ?? _dragOriginMain);
    _beginSettleToMain(target, settledRecentsKeys: settledKeys);
  }

  void _beginSettleBack() {
    final target = _dragFrom >= 0 && _dragFrom < _pinCenters.length
        ? _pinCenters[_dragFrom]
        : (_dragRecentFrom >= 0 && _dragRecentFrom < _recentCenters.length
              ? _recentCenters[_dragRecentFrom]
              : (_currentDragSlotRestCenter() ?? _dragOriginMain));
    final settleTo = _vertical
        ? Offset(0, _output.top + target - _dragOriginY)
        : Offset(_output.left + target - _dragOriginX, 0);
    if ((Offset(_dragDx, _dragDy) - settleTo).distance < 2.0) {
      _finishDrag();
      return;
    }
    _beginSettleToMain(target);
  }

  void _beginSettleToMain(
    double target, {
    List<DockPin>? displayPins,
    List<String>? settledRecentsKeys,
  }) {
    _settledDisplayPins = displayPins;
    _settledRecentsKeys = settledRecentsKeys;
    _appDragCollapseTarget = 0.0;
    _settleFrom = Offset(_dragDx, _dragDy);
    _settleTo = _vertical
        ? Offset(0, _output.top + target - _dragOriginY)
        : Offset(_output.left + target - _dragOriginX, 0);
    _settleT = 0;
    _settling = true;
    _refreshState(() {});
    _ensureTicker();
    _evaluateHide();
  }

  void _finishDrag() {
    if (_dragKey == null) return;
    _mergeDwell.reset();
    _settling = false;
    _settleT = 0;
    _settledDisplayPins = null;
    _settledRecentsKeys = null;
    _appDragCollapse = 0.0;
    _appDragCollapseTarget = 0.0;
    _dragKey = null;
    _dragNewPin = null;
    _dragFrom = -1;
    _dragTo = -1;
    _dragRecentFrom = -1;
    _dragRecentTo = -1;
    _dragDx = 0;
    _dragDy = 0;
    _hoverTarget = _pointerOverDock ? 1 : 0;
    _refreshState(() {});
    _ensureTicker();
    _evaluateHide();
  }

  /// Starts a unified native pointer drag for a right-zone accessory (folder,
  /// file, or custom shortcut).
  void _startAccDrag(
    _SlotSpec spec,
    int slotIndex,
    String key,
    Offset screenPointer,
  ) {
    if (_accDragKey != null || _dragKey != null) return;
    if (!_parting.beginInternalReorder(key)) return;
    final pointer = _toShell(screenPointer);
    final slot = (slotIndex >= 0 && slotIndex < (_frame?.slots.length ?? 0))
        ? _frame!.slots[slotIndex]
        : null;
    _accDragKey = key;
    _accDragSpec = spec;
    _accDragDx = 0;
    _accDragDy = 0;
    _accSettling = false;
    _accSettleT = 0;
    _accHoverAppId = null;
    final mainCenter = slot?.center ?? _capsuleStart;
    final crossCenter = _capsuleCross + _look.padding + _halfIcon;
    _accDragOriginX = switch (_position) {
      DockPosition.bottom || DockPosition.top => _output.left + mainCenter,
      DockPosition.left => _output.left + crossCenter,
      DockPosition.right => _output.right - crossCenter,
    };
    _accDragOriginY = switch (_position) {
      DockPosition.bottom => _output.top + _surfaceHeight - crossCenter,
      DockPosition.top => _output.top + crossCenter,
      DockPosition.left || DockPosition.right => _output.top + mainCenter,
    };
    final grabIsPlausible = _output.contains(pointer);
    _accDragStartX = grabIsPlausible ? pointer.dx : _accDragOriginX;
    _accDragStartY = grabIsPlausible ? pointer.dy : _accDragOriginY;
    _hoverTarget = 0;
    _insideCapsule = false;
    _syncLabel();
    _refreshState(() {});
    _ensureTicker();
    _evaluateHide();
  }

  String? _hitCompatibleAppForFile(String filePath, double surfaceMain) {
    final frame = _frame;
    if (frame == null) return null;
    for (var i = 0; i < _builtSpecs.length && i < frame.slots.length; i++) {
      final spec = _builtSpecs[i];
      if (spec.kind != _SlotKind.app || spec.entry == null) continue;
      final shift = i < _lastSlotOffsets.length ? _lastSlotOffsets[i] : 0.0;
      final slot = frame.slots[i];
      if ((surfaceMain - (slot.center + shift)).abs() > slot.half) continue;
      final entry = _builtEntries[spec.entry!];
      final targetAppId = entry.launchId ?? entry.appId;
      if (DockMimeDrop.canAcceptDropSync(targetAppId, filePath)) {
        return targetAppId;
      }
      return null;
    }
    return null;
  }

  void _updateAccDrag(Offset screenPointer) {
    if (_accDragKey == null || _accSettling) return;
    if (!screenPointer.dx.isFinite || !screenPointer.dy.isFinite) return;
    if (screenPointer.dx == 0 && screenPointer.dy == 0) return;
    final pointer = _toShell(screenPointer);
    _refreshState(() {
      _accDragDx = pointer.dx - _accDragStartX;
      _accDragDy = pointer.dy - _accDragStartY;
      final outside = _accDragOutside;
      final filePath = _accDragSpec?.file?.path;
      _accHoverAppId = (!outside && filePath != null)
          ? _hitCompatibleAppForFile(filePath, _accDragLocalMain)
          : null;
      _parting.updateInternalReorderTarget(
        surfaceMain: _accDragLocalMain,
        collapsed: outside || _accHoverAppId != null,
      );
    });
  }

  void _endAccDrag() {
    if (_accDragKey == null || _accSettling) return;
    final key = _accDragKey!;
    final spec = _accDragSpec;
    final outside = _accDragOutside;
    final hoverApp = _accHoverAppId;
    final from = _parting.reorderFrom;
    final to = _parting.reorderTarget;
    if (!outside) {
      _insideCapsule = true;
      _pointerTarget = _accDragLocalMain;
      _pointer = _accDragLocalMain;
      _ensureTicker();
    }

    if (!outside && hoverApp != null && spec?.file != null) {
      final path = spec!.file!.path;
      unawaited(_openDroppedFile(hoverApp, path));
      _finishAccDrag();
      return;
    }

    if (outside && spec != null) {
      String? removedLabel;
      if (spec.kind == _SlotKind.folder && spec.folder != null) {
        removedLabel = spec.folder!.label;
        unawaited(
          ref.read(dockSettingsProvider.notifier).removeFolder(spec.folder!.path),
        );
      } else if (spec.kind == _SlotKind.file && spec.file != null) {
        removedLabel = spec.file!.label;
        unawaited(
          ref.read(dockSettingsProvider.notifier).removeFile(spec.file!.path),
        );
      } else if (spec.kind == _SlotKind.shortcut && spec.shortcut != null) {
        removedLabel = spec.shortcut!.label;
        unawaited(
          ref
              .read(dockSettingsProvider.notifier)
              .removeCustomShortcut(spec.shortcut!.id),
        );
      }
      if (removedLabel != null) {
        emitDockDropToast(
          title: kitTr(context, 'Removed {} from Dock', removedLabel),
          icon: 'pin.slash',
          tone: 'neutral',
        );
      }
      _finishAccDrag();
      return;
    }

    if (from >= 0 && to >= 0 && to != from) {
      unawaited(ref.read(dockSettingsProvider.notifier).reorderAccessory(key, to));
      _parting.beginInternalReorderSettle();
      _beginAccSettle(to);
      return;
    }
    if (from >= 0) {
      _parting.beginInternalReorderSettle();
      _beginAccSettle(from);
      return;
    }
    _finishAccDrag();
  }

  void _cancelAccDrag() {
    if (_accSettling) return;
    _finishAccDrag();
  }

  void _beginAccSettle(int targetIndex) {
    final target =
        _parting.restCenterForAccessoryIndex(targetIndex) ?? _accDragLocalMain;
    _accSettleFrom = Offset(_accDragDx, _accDragDy);
    _accSettleTo = _vertical
        ? Offset(0, _output.top + target - _accDragOriginY)
        : Offset(_output.left + target - _accDragOriginX, 0);
    _accSettleT = 0;
    _accSettling = true;
    _accHoverAppId = null;
    _refreshState(() {});
    _ensureTicker();
    _evaluateHide();
  }

  void _finishAccDrag() {
    if (_accDragKey == null && !_parting.isReordering) return;
    _parting.finishInternalReorder();
    _accSettling = false;
    _accSettleT = 0;
    _accDragKey = null;
    _accDragSpec = null;
    _accHoverAppId = null;
    _accDragDx = 0;
    _accDragDy = 0;
    _hoverTarget = _pointerOverDock ? 1 : 0;
    _refreshState(() {});
    _ensureTicker();
    _evaluateHide();
  }

  void _onExternalDesktopHover(double? surfaceMain) {
    if (surfaceMain == null) {
      if (_launcherDragHover || _launcherPartOpenTarget > 0.001) {
        _launcherDragHover = false;
        _launcherPartOpenTarget = 0.0;
        _scheduleTicker();
      }
      return;
    }
    final frame = _frame;
    if (frame == null) return;
    final restCenters = <double>[];
    final visualCenters = <double>[];
    for (var i = 0; i < _builtSpecs.length && i < frame.slots.length; i++) {
      final s = _builtSpecs[i];
      if (s.kind == _SlotKind.app &&
          s.entry != null &&
          _builtEntries[s.entry!].pinned) {
        restCenters.add(frame.slots[i].restCenter);
        final shift = i < _lastSlotOffsets.length ? _lastSlotOffsets[i] : 0.0;
        visualCenters.add(frame.slots[i].center + shift);
      }
    }
    final nextSlot = DockAccessoryPartingMath.computePartedInsertIndex(
      restCenters: restCenters,
      visualCenters: visualCenters,
      pointerMain: surfaceMain,
      currentSlot: _launcherInsertSlot,
      openness: _launcherPartOpen,
    );
    if (!_launcherDragHover && _launcherPartOpen <= 0.001) {
      _launcherPartAnimatedSlot = nextSlot.toDouble();
    }
    _launcherDragHover = true;
    _launcherInsertSlot = nextSlot;
    _launcherPartOpenTarget = 1.0;
    _scheduleTicker();
  }

  void _onExternalDesktopDrop(List<String> paths) {
    var insertAt = _launcherInsertSlot.clamp(0, _settings.pinned.length);
    _launcherDragHover = false;
    _launcherPartOpenTarget = 0.0;
    _scheduleTicker();
    final existing = _settings.pinned.map((p) => appIdentity(p.appId)).toSet();
    for (final raw in paths) {
      final parsed = DockFolderTransfer.parseDesktopPinSync(raw);
      if (parsed == null) continue;
      if (!existing.add(appIdentity(parsed.appId))) continue;
      unawaited(
        insertDockInstancePin(
          ref,
          widget.surfaceId,
          DockPin(id: parsed.id, appId: parsed.appId, name: parsed.name),
          insertAt++,
          surface: widget.surface,
          currentPins: _settings.pinned,
        ),
      );
    }
  }

  void _onLauncherCrossHover(Offset? scenePoint) {
    if (scenePoint == null) {
      if (_launcherDragHover || _launcherPartOpenTarget > 0.001) {
        _launcherDragHover = false;
        _launcherPartOpenTarget = 0.0;
        _scheduleTicker();
      }
      return;
    }
    final frame = _frame;
    if (frame == null) return;
    final shellPt = _toShell(scenePoint);
    final surfaceMain = _vertical
        ? shellPt.dy - _output.top
        : shellPt.dx - _output.left;
    final restCenters = <double>[];
    final visualCenters = <double>[];
    for (var i = 0; i < _builtSpecs.length && i < frame.slots.length; i++) {
      final s = _builtSpecs[i];
      if (s.kind == _SlotKind.app &&
          s.entry != null &&
          _builtEntries[s.entry!].pinned) {
        restCenters.add(frame.slots[i].restCenter);
        final shift = i < _lastSlotOffsets.length ? _lastSlotOffsets[i] : 0.0;
        visualCenters.add(frame.slots[i].center + shift);
      }
    }
    final nextSlot = DockAccessoryPartingMath.computePartedInsertIndex(
      restCenters: restCenters,
      visualCenters: visualCenters,
      pointerMain: surfaceMain,
      currentSlot: _launcherInsertSlot,
      openness: _launcherPartOpen,
    );
    if (!_launcherDragHover && _launcherPartOpen <= 0.001) {
      _launcherPartAnimatedSlot = nextSlot.toDouble();
    }
    _launcherDragHover = true;
    _launcherInsertSlot = nextSlot;
    _launcherPartOpenTarget = 1.0;
    _scheduleTicker();
  }

  void _onLauncherCrossDrop(DockPin pin, Offset? scenePoint) {
    if (scenePoint != null) _onLauncherCrossHover(scenePoint);
    final insertAt = _launcherInsertSlot.clamp(0, _settings.pinned.length);
    _launcherDragHover = false;
    _launcherPartOpenTarget = 0.0;
    _scheduleTicker();
    final alreadyPinned = _settings.pinned.any(
      (p) => appIdentity(p.appId) == appIdentity(pin.appId),
    );
    if (alreadyPinned) return;
    unawaited(
      insertDockInstancePin(
        ref,
        widget.surfaceId,
        pin,
        insertAt,
        surface: widget.surface,
        currentPins: _settings.pinned,
      ),
    );
  }

  /// Closes windows through the compositor's close request. The dock lists
  /// [ApplicationWindow]s, whose `id` is the compositor's `objectId`, so the
  /// matching shell window is what the controller accepts.
  void _closeWindows(List<int> objectIds) {
    final wanted = objectIds.toSet();
    final windows = ref.read(userAppWindowsProvider);
    final controller = ref.read(shellControllerProvider.notifier);
    for (final window in windows) {
      if (wanted.contains(window.objectId)) controller.closeWindow(window);
    }
  }

  void _cancelPendingActivation() {
    _pendingActivationFallback?.cancel();
    _pendingActivationFallback = null;
    _pendingActivationExpiry?.cancel();
    _pendingActivationExpiry = null;
    _pendingWindowActivation = null;
  }

  void _completePendingActivation() {
    final pending = _pendingWindowActivation;
    if (pending == null || !mounted) return;
    _cancelPendingActivation();
    widget.services.activateWindow(pending.windowId);
  }

  void _recordTrashLaunchSnapshot() {
    final windows = ref.read(userAppWindowsProvider);
    _preTrashLaunchWindowIds = <int>{for (final w in windows) w.objectId};
    _trashLaunchPendingUntil = DateTime.now().add(const Duration(seconds: 4));
  }

  void _syncTrackedTrashWindow() {
    final windows = ref.read(userAppWindowsProvider);
    if (_trackedTrashWindowId != null) {
      var alive = false;
      for (final w in windows) {
        if (w.objectId == _trackedTrashWindowId) {
          alive = true;
          break;
        }
      }
      if (!alive) _trackedTrashWindowId = null;
    }
    final before = _preTrashLaunchWindowIds;
    final until = _trashLaunchPendingUntil;
    if (before == null || until == null) return;
    if (DateTime.now().isAfter(until)) {
      _preTrashLaunchWindowIds = null;
      _trashLaunchPendingUntil = null;
      return;
    }
    final spawnedId = DockWindows.detectNewlySpawnedTrashWindowId(
      windows,
      beforeIds: before,
      idOf: (w) => w.objectId,
      appIdOf: (w) => w.appId,
      titleOf: (w) => w.title,
      defaultFileManagerId: DockExtras.cachedDefaultFileManagerId,
    );
    if (spawnedId != null) {
      _trackedTrashWindowId = spawnedId;
      _preTrashLaunchWindowIds = null;
      _trashLaunchPendingUntil = null;
    }
  }

  bool _focusExistingTrashWindow() {
    _syncTrackedTrashWindow();
    final activeWorkspace = _workspaceStatus.active > 0
        ? _workspaceStatus.active
        : widget.environment.workspaceId;
    final existingId = DockWindows.findTrashWindowId(
      ref.read(userAppWindowsProvider),
      idOf: (w) => w.objectId,
      appIdOf: (w) => w.appId,
      titleOf: (w) => w.title,
      workspaceOf: (w) => w.workspaceId,
      preferredWorkspace: activeWorkspace,
      defaultFileManagerId: DockExtras.cachedDefaultFileManagerId,
      trackedWindowId: _trackedTrashWindowId,
    );
    if (existingId == null) return false;
    _trackedTrashWindowId = existingId;
    _activateWindowCrossWorkspace(existingId);
    return true;
  }

  void _activateWindowCrossWorkspace(int windowId) {
    _cancelPendingActivation();
    final plan = DockWindows.planActivation(
      windowId: windowId,
      minimized: _latestMinimizedByWindowId[windowId] ?? false,
      targetWorkspace: _latestWorkspaceByWindowId[windowId],
      targetMonitor: _latestMonitorByWindowId[windowId],
      currentMonitor: widget.monitorId,
      currentWorkspace: _workspaceStatus.active > 0
          ? _workspaceStatus.active
          : widget.environment.workspaceId,
    );
    if (!plan.needsWorkspaceSwitch) {
      widget.services.activateWindow(windowId);
      return;
    }
    _pendingWindowActivation = (
      windowId: windowId,
      monitorId: plan.switchMonitorId,
      workspaceId: plan.switchWorkspaceId,
    );
    widget.services.switchWorkspace(
      monitorId: plan.switchMonitorId,
      workspaceId: plan.switchWorkspaceId,
    );
    // Complete automatically once the compositor applies the workspace switch;
    // keep a brief fallback timer for cross-monitor switches whose active
    // workspace updates on the other output, and expire if rejected.
    _pendingActivationFallback = Timer(
      const Duration(milliseconds: 90),
      _completePendingActivation,
    );
    _pendingActivationExpiry = Timer(
      const Duration(seconds: 1),
      _cancelPendingActivation,
    );
  }

  DenialWindow? _denialWindowFor(int objectId) {
    for (final window in ref.read(userAppWindowsProvider)) {
      if (window.objectId == objectId) return window;
    }
    return null;
  }

  void _moveWindowToWorkspace(int windowId, int workspaceId) {
    final window = _denialWindowFor(windowId);
    if (window == null) return;
    ref.read(denialBridgeProvider).moveWindowToWorkspace(
          window,
          monitorId: window.monitorId,
          workspaceId: workspaceId,
        );
  }

  void _moveWindowToOutput(int windowId, int monitorId) {
    final window = _denialWindowFor(windowId);
    if (window == null) return;
    ref
        .read(denialBridgeProvider)
        .moveWindowToOutput(window, monitorId: monitorId);
  }

  Future<void> _forceQuitApp(_DockEntry entry) async {
    final execProgram = await DesktopActions.loadExecProgram([
      ?entry.launchId,
      entry.appId,
    ]);
    await DockExtras.forceQuit(
      appId: entry.appId,
      launchId: entry.launchId,
      execProgram: execProgram,
    );
    if (!mounted) return;
    final ids = [for (final window in entry.windows) window.id];
    if (ids.isNotEmpty) _closeWindows(ids);
  }

  void _runEmptyAction(DockEmptyClickAction action) {
    switch (action) {
      case DockEmptyClickAction.none:
        break;
      case DockEmptyClickAction.launcher:
        widget.services.toggleLauncher();
      case DockEmptyClickAction.overview:
        widget.services.toggleDashboard();
    }
  }

  void _onEmptyTap() => _runEmptyAction(_settings.emptyClickAction);

  void _onEmptyDoubleTap() =>
      _runEmptyAction(_settings.emptyDoubleClickAction);

  void _togglePin(_DockEntry entry) {
    final pin = entry.pin;
    if (pin != null) {
      unawaited(
        togglePinOnDockInstance(
          ref,
          widget.surfaceId,
          pin,
          pinned: false,
          surface: widget.surface,
          currentPins: _settings.pinned,
        ),
      );
    } else {
      unawaited(
        togglePinOnDockInstance(
          ref,
          widget.surfaceId,
          DockPin(
            id: entry.launchId ?? entry.appId,
            appId: entry.appId,
            name: entry.name,
          ),
          pinned: true,
          surface: widget.surface,
          currentPins: _settings.pinned,
        ),
      );
    }
  }

  List<_DockEntry> _entries(
    DockSettings settings,
    List<LaunchableApplication> catalog,
    List<ApplicationWindow> windows,
    List<DockPin>? pinnedOrder,
    List<String> recents,
  ) {
    final byId = <String, LaunchableApplication>{};
    for (final app in catalog) {
      byId[appIdentity(app.id)] = app;
      byId[appIdentity(app.appId)] = app;
      for (final windowId in app.windowAppIds) {
        byId[appIdentity(windowId)] = app;
      }
    }

    final windowsByApp = <String, List<ApplicationWindow>>{};
    final appByGroup = <String, LaunchableApplication?>{};
    for (final window in windows) {
      final app = byId[appIdentity(window.appId)];
      final key = app == null ? appIdentity(window.appId) : appIdentity(app.id);
      windowsByApp.putIfAbsent(key, () => []).add(window);
      appByGroup[key] ??= app;
    }

    final entries = <_DockEntry>[];
    final seen = <String>{};
    for (final pin in pinnedOrder ?? settings.pinned) {
      final app = byId[appIdentity(pin.appId)] ?? byId[appIdentity(pin.id)];
      final key = app == null ? appIdentity(pin.appId) : appIdentity(app.id);
      if (!seen.add(key)) continue;
      entries.add(
        _DockEntry(
          appId: app?.appId ?? pin.appId,
          launchId: app?.id ?? (pin.id.isEmpty ? null : pin.id),
          name: app?.name ?? pin.name,
          windows: windowsByApp[key] ?? const [],
          pin: pin,
        ),
      );
    }
    // The unpinned section keeps its own membership, oldest first. A new app
    // joins at the end and holds that slot after it quits, so the row only
    // moves when a launch outgrows the limit and the oldest closed slot leaves.
    final running = <String>{};
    if (settings.showUnpinnedRunning) {
      for (final key in windowsByApp.keys) {
        if (seen.contains(key)) continue;
        final app = byId[key];
        running.add(app == null ? key : appIdentity(app.id));
      }
    }
    String canonicalKey(String raw) {
      final id = appIdentity(raw);
      final app = byId[id];
      return app == null ? id : appIdentity(app.id);
    }

    final removed = <String>{
      for (final raw in settings.dismissedSuggestions) canonicalKey(raw),
    };
    final count = settings.showSuggestions ? settings.recentCount : 0;
    final resolved = DockRecents.resolve(
      order: settings.recentsOrder,
      parked: settings.parkedRecents,
      running: running,
      recent: recents.reversed.map(_recentAppId),
      count: count,
      removed: removed,
      canonicalize: canonicalKey,
    );
    final shownCanonical = <String>[];
    final unpinnedKeys = <String>[];
    for (final key in resolved.shown) {
      final canonical = canonicalKey(key);
      if (!seen.add(canonical)) continue;
      final group = windowsByApp[canonical];
      final app = byId[canonical] ?? appByGroup[canonical];
      final windowsHere = group ?? const <ApplicationWindow>[];
      if (!settings.showUnpinnedRunning && windowsHere.isNotEmpty) continue;
      if (windowsHere.isEmpty && app == null) continue;
      final resolvedAppId = app?.appId ?? windowsHere.first.appId;
      shownCanonical.add(canonical);
      unpinnedKeys.add(appIdentity(resolvedAppId));
      entries.add(
        _DockEntry(
          appId: resolvedAppId,
          launchId: app?.id ?? windowsHere.firstOrNull?.appId,
          name: app?.name ?? windowsHere.first.title,
          windows: windowsHere,
          pin: null,
          suggestion: windowsHere.isEmpty,
        ),
      );
    }
    if (pinnedOrder == null) {
      _recentsOrder = resolved.members;
      _parkedRecents = resolved.parked;
      _recentsShown = shownCanonical;
      _baseUnpinnedKeys = unpinnedKeys;
    }
    return entries;
  }

  /// `desktop:foo.desktop` and `local:foo` both reduce to the app id the
  /// catalog is keyed by.
  static String _recentAppId(String recent) => appIdentity(recent);

  List<_SlotSpec> _specsFor(
    List<_DockEntry> entries,
    DockSettings settings, {
    List<ApplicationWindow> minimized = const <ApplicationWindow>[],
  }) {
    final customOrder = _resolvedDockOrder;
    if (customOrder != null) {
      final mixed = buildMixedDockSlots(
        dockOrder: customOrder,
        entryCount: entries.length,
        entryAppId: (index) => entries[index].appId,
        isPinned: (index) => entries[index].pinned,
        settings: settings,
        minimized: kitDockMinimizeIntoAppIcon.value
            ? const <ApplicationWindow>[]
            : minimized,
      );
      return <_SlotSpec>[
        for (final slot in mixed)
          _SlotSpec(
            kind: switch (slot.kind) {
              DockMixedSlotKind.app => _SlotKind.app,
              DockMixedSlotKind.appGroup => _SlotKind.appGroup,
              DockMixedSlotKind.launcher => _SlotKind.launcher,
              DockMixedSlotKind.folder => _SlotKind.folder,
              DockMixedSlotKind.file => _SlotKind.file,
              DockMixedSlotKind.shortcut => _SlotKind.shortcut,
              DockMixedSlotKind.minimized => _SlotKind.minimized,
              DockMixedSlotKind.trash => _SlotKind.trash,
              DockMixedSlotKind.divider => _SlotKind.divider,
              DockMixedSlotKind.spacer => _SlotKind.spacer,
              DockMixedSlotKind.part => _SlotKind.part,
            },
            titled:
                slot.kind == DockMixedSlotKind.app &&
                (_vertical
                    ? _verticalTaskCross > _iconSize
                    : _taskExtent > _iconSize) &&
                entries[slot.entryIndex!].windows.isNotEmpty,
            half: switch (slot.kind) {
              DockMixedSlotKind.divider => _fit.dividerSpan * _spacing / 2,
              DockMixedSlotKind.spacer => _iconSize * 0.25,
              DockMixedSlotKind.app
                  when !_vertical &&
                      _taskExtent > _iconSize &&
                      entries[slot.entryIndex!].windows.isNotEmpty =>
                _taskExtent / 2,
              DockMixedSlotKind.part =>
                (_partExtents[slot.partId] ?? _iconSize) / 2,
              _ => _iconSize / 2,
            },
            entry: slot.entryIndex,
            appGroup: slot.appGroup,
            folder: slot.folder,
            file: slot.file,
            shortcut: slot.shortcut,
            minimizedWindow: slot.minimizedWindow,
            dividerKey: slot.dividerKey,
            partId: slot.partId,
          ),
      ];
    }

    final sections = DockSections.build(
      entryCount: entries.length,
      isPinned: (index) => entries[index].pinned,
      settings: settings,
    );
    final slots = <_SlotSpec>[
      for (final section in sections)
        _SlotSpec(
          kind: switch (section.kind) {
            DockSlotKind.app => _SlotKind.app,
            DockSlotKind.launcher => _SlotKind.launcher,
            DockSlotKind.folder => _SlotKind.folder,
            DockSlotKind.file => _SlotKind.file,
            DockSlotKind.shortcut => _SlotKind.shortcut,
            DockSlotKind.trash => _SlotKind.trash,
            DockSlotKind.divider => _SlotKind.divider,
            DockSlotKind.spacer => _SlotKind.spacer,
            DockSlotKind.part => _SlotKind.part,
          },
          titled:
              section.kind == DockSlotKind.app &&
              (_vertical ? _verticalTaskCross > _iconSize : _taskExtent > _iconSize) &&
              entries[section.index!].windows.isNotEmpty,
          half: switch (section.kind) {
            DockSlotKind.divider => _fit.dividerSpan * _spacing / 2,
            DockSlotKind.spacer => _iconSize * 0.25,
            DockSlotKind.app
                when !_vertical &&
                    _taskExtent > _iconSize &&
                    entries[section.index!].windows.isNotEmpty =>
              _taskExtent / 2,
            // Until a part has been measured it holds one icon's room.
            DockSlotKind.part =>
              (_partExtents[section.partId] ?? _iconSize) / 2,
            _ => _iconSize / 2,
          },
          partId: section.partId,
          entry: section.index,
          folder: section.folder,
          file: section.file,
          shortcut: section.shortcut,
          dividerKey: section.dividerKey,
        ),
    ];
    if (settings.appGroups.isNotEmpty) {
      // Insert user-created App Folders right after pinned applications (or
      // before the first trailing section).
      var insertAt = slots.lastIndexWhere(
        (s) => s.kind == _SlotKind.app && entries[s.entry!].pinned,
      );
      insertAt = insertAt >= 0 ? insertAt + 1 : 0;
      final groupSlots = <_SlotSpec>[
        for (final group in settings.appGroups)
          _SlotSpec(
            kind: _SlotKind.appGroup,
            half: _iconSize / 2,
            appGroup: group,
          ),
      ];
      slots.insertAll(insertAt, groupSlots);
    }
    if (settings.showMinimizedWindows &&
        !kitDockMinimizeIntoAppIcon.value &&
        minimized.isNotEmpty) {
      // Insert minimized window thumbnail tiles right before the trash (or at
      // the trailing end), matching macOS Dock's minimized window section.
      var insertAt = slots.indexWhere((s) => s.kind == _SlotKind.trash);
      if (insertAt < 0) insertAt = slots.length;
      final minSlots = <_SlotSpec>[
        if (insertAt > 0 && slots[insertAt - 1].kind != _SlotKind.divider)
          _SlotSpec(
            kind: _SlotKind.divider,
            half: _fit.dividerSpan * _spacing / 2,
            dividerKey: 'minimized',
          ),
        for (final win in minimized.take(6))
          _SlotSpec(
            kind: _SlotKind.minimized,
            half: _iconSize / 2,
            minimizedWindow: win,
          ),
      ];
      slots.insertAll(insertAt, minSlots);
    }
    return slots;
  }

  /// Persists a recents section that changed this build. The write is skipped
  /// when the stored lists already match, so an idle dock never touches the
  /// file.
  void _saveRecentsOrder(DockSettings settings, {required bool ready}) {
    final order = _recentsOrder;
    final parked = _parkedRecents;
    // Before the file is read, `settings` is the default value and its empty
    // order would look like a change worth saving.
    if (!ready || !_isPrimaryDock) return;
    if (_sameOrder(settings.recentsOrder, order) &&
        _sameOrder(settings.parkedRecents, parked)) {
      return;
    }
    if (_recentsSaveScheduled) return;
    _recentsSaveScheduled = true;
    // Deferred out of build: the notifier's state change would rebuild the
    // dock mid-frame.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _recentsSaveScheduled = false;
      if (!mounted) return;
      unawaited(
        ref
            .read(dockSettingsProvider.notifier)
            .setRecentsOrder(_recentsOrder, _parkedRecents),
      );
    });
  }

  static bool _sameOrder(List<String> first, List<String> second) {
    if (first.length != second.length) return false;
    for (var i = 0; i < first.length; i++) {
      if (first[i] != second[i]) return false;
    }
    return true;
  }

  /// The slots for [entries] at a size the row fits its edge with. A row too
  /// long for the edge has its icons shrunk, the way the macOS Dock shrinks
  /// as it fills up; a bar that shows titles shares what room is left among
  /// the applications that have a window.
  List<_SlotSpec> _fitSpecs(
    double surfaceExtent,
    List<_DockEntry> entries,
    DockSettings settings, {
    List<ApplicationWindow> minimized = const <ApplicationWindow>[],
  }) {
    _fitIcon = null;
    _taskExtent = 0;
    _verticalTaskCross = 0;
    final asked = _iconSize;
    _spaceFor(asked);
    final specs = _specsFor(entries, settings, minimized: minimized);
    if (!surfaceExtent.isFinite || specs.isEmpty) return specs;
    final bar = _look.shape == DockShape.bar;
    // A floating capsule keeps clear of the screen's corners.
    final available = surfaceExtent - (bar ? 0 : 16);
    final icons = specs.where((spec) => spec.growable).length;
    var spacing = _look.endPadding * 2 + _look.gap * (specs.length - 1);
    var parts = 0.0;
    for (final spec in specs) {
      if (spec.kind == _SlotKind.divider || spec.kind == _SlotKind.spacer) {
        spacing += spec.half * 2;
      }
      if (spec.kind == _SlotKind.part) parts += spec.half * 2;
    }
    final fixed = parts + spacing;
    final fitted = DockLayout.fitIconSize(
      available: available,
      iconSize: asked,
      icons: icons,
      fixed: _fit.scaleSpacing ? parts : fixed,
      scaled: _fit.scaleSpacing ? spacing : 0,
      floor: DockMetrics.fitFloor,
    );
    if (fitted < asked) {
      _fitIcon = fitted;
      _spaceFor(fitted);
    }
    final candidate = fitted < asked
        ? _specsFor(entries, settings, minimized: minimized)
        : specs;
    final fold = computeDockOverflowFold(
      slotHalves: <double>[for (final s in candidate) s.half],
      appEntryIndices: <int?>[
        for (final s in candidate) s.kind == _SlotKind.app ? s.entry : null,
      ],
      available: available,
      endPadding: _look.endPadding,
      gap: _look.gap,
      fitted: fitted,
    );
    if (fold != null) {
      final mutable = List<_SlotSpec>.of(candidate);
      for (final dropAt in fold.dropPositions) {
        mutable.removeAt(dropAt);
      }
      mutable.insert(
        fold.insertPos,
        _SlotSpec(
          kind: _SlotKind.overflow,
          half: fitted / 2,
          overflowEntries: fold.foldedEntries,
        ),
      );
      return mutable;
    }
    if (fitted < asked) return candidate;
    if (!bar || !_fit.taskTitles) return specs;
    final tasks = specs
        .where(
          (spec) =>
              spec.kind == _SlotKind.app &&
              entries[spec.entry!].windows.isNotEmpty,
        )
        .length;
    if (_vertical) {
      if (tasks == 0) return specs;
      _verticalTaskCross = math.max(_iconSize, math.min(_fit.taskWidth, 152.0));
      return _specsFor(entries, settings, minimized: minimized);
    }
    final extent = DockLayout.taskExtent(
      available: available - fixed - (icons - tasks) * asked,
      tasks: tasks,
      icon: asked,
      widest: _fit.taskWidth,
    );
    if (extent <= asked) return specs;
    _taskExtent = extent;
    return _specsFor(entries, settings, minimized: minimized);
  }

  /// Spaces the row for icons of [size]: a look whose spacing follows its
  /// icons gets its plate, gaps and divider scaled with them.
  void _spaceFor(double size) {
    _spacing = _fit.spacingScale(size);
    _look = _spacing == 1
        ? _baseLook
        : DockLook.fitted(
            _baseLook,
            padding: _baseLook.padding * _spacing,
            gap: _baseLook.gap * _spacing,
            endInset: _baseLook.endInset * _spacing,
          );
  }

  DockLayoutFrame _layout(
    double surfaceExtent,
    List<_SlotSpec> specs, {
    required double hover,
  }) {
    final waveEnabled =
        kitStyle.value.chrome.dockWaveMagnification &&
        _settings.hoverAnimationStyle == DockHoverAnimationStyle.magnify &&
        _fit.magnify;
    return DockLayout.compute(
      surfaceExtent: surfaceExtent,
      slots: [
        for (final spec in specs)
          DockSlot(half: spec.half, growable: spec.growable),
      ],
      padding: _look.endPadding,
      gap: _look.gap,
      pointer: _pointer,
      hover: hover,
      maxScale: waveEnabled ? _fit.maxScaleFor(_settings.maxScale) : 1.0,
      radius: _settings.magnificationRadius,
      spread: _spreadFor(specs),
    );
  }

  /// How a dock lying along its whole edge shares the edge out, or null for
  /// one centred group: a floating capsule, and a bar set to stay packed.
  DockSpread? _spreadFor(List<_SlotSpec> specs) => computeDockBarSpread(
    look: _look,
    settings: _settings,
    appCount: specs.where((spec) => spec.kind == _SlotKind.app).length,
    firstIsLauncher: specs.isNotEmpty && specs.first.kind == _SlotKind.launcher,
    secondIsDivider: specs.length > 1 && specs[1].kind == _SlotKind.divider,
  );

}
