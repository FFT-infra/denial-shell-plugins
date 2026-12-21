part of 'dock_container.dart';

/// Context menu layout and action builder for [_DockContainerState].
extension _DockContainerMenu on _DockContainerState {
  Future<void> _pickAndPinFolder({required bool chinese}) async {
    final provider = await DockFilePicker.findProvider();
    if (provider == null) {
      if (mounted) _openSettings(pageId: 'dock');
      return;
    }
    final picked = await DockFilePicker.pickFolder(chinese: chinese);
    if (!mounted || picked == null) return;
    await ref
        .read(dockSettingsProvider.notifier)
        .addFolder(
          DockFolder(
            path: picked,
            label: DockFilePicker.displayLabel(picked),
          ),
        );
  }

  Future<void> _pickAndPinFile({required bool chinese}) async {
    final provider = await DockFilePicker.findProvider();
    if (provider == null) {
      if (mounted) _openSettings(pageId: 'dock');
      return;
    }
    final picked = await DockFilePicker.pickFile(chinese: chinese);
    if (!mounted || picked == null) return;
    await ref
        .read(dockSettingsProvider.notifier)
        .addFile(
          DockFile(
            path: picked,
            label: DockFilePicker.displayLabel(picked),
          ),
        );
  }

  Widget _buildDockMenu(BuildContext context, OverlayChildLayoutInfo layout) {
    final chinese = kitIsChinese(context);
    final anchor = MatrixUtils.transformRect(
      layout.childPaintTransform,
      Offset.zero & layout.childSize,
    );
    final scene = Offset.zero & layout.overlaySize;
    final onOutput = anchor.intersect(scene);
    final visible = onOutput.isEmpty ? scene : onOutput;
    final capsuleTopScene = anchor.top + _surfaceHeight - _capsuleFar;
    final capsuleBottomTopScene = anchor.top + _capsuleFar;
    final capsuleLeftScene = _position == DockPosition.right
        ? anchor.left + _surfaceWidth - _capsuleFar
        : anchor.left + _capsuleCross;
    final capsuleRightScene = _position == DockPosition.right
        ? anchor.left + _surfaceWidth - _capsuleCross
        : anchor.left + _capsuleFar;
    final menuAnchorRect = switch (_position) {
      DockPosition.bottom => Rect.fromLTWH(
        anchor.left + _menuAnchor,
        capsuleTopScene,
        1,
        1,
      ),
      DockPosition.top => Rect.fromLTWH(
        anchor.left + _menuAnchor,
        capsuleBottomTopScene,
        1,
        1,
      ),
      DockPosition.left => Rect.fromLTWH(
        capsuleRightScene,
        anchor.top + _menuAnchor,
        0,
        0,
      ),
      DockPosition.right => Rect.fromLTWH(
        capsuleLeftScene,
        anchor.top + _menuAnchor,
        0,
        0,
      ),
    };
    final smart = _settings.visibility == DockVisibilityMode.smart;
    final magnifies = _fit.magnify;
    final maxHeight = switch (_position) {
      DockPosition.bottom => math.max(0.0, capsuleTopScene - visible.top - 16),
      DockPosition.top =>
        math.max(0.0, visible.bottom - capsuleBottomTopScene - 16),
      DockPosition.left || DockPosition.right =>
        math.max(0.0, visible.height - 16),
    };
    final arch = KitStyle.of(context).archetype;
    final pack = PresetDockSystemMenuPacks.resolve(arch);
    final menuData = DockSystemMenuData(
      fromLauncher: _menuFromLauncher,
      autoHideOn: smart,
      magnificationOn: magnifies,
      position: _position,
      arranging: _arranging,
      dockShape: _look.shape,
      monitorId: widget.monitorId,
      aboutSupported: KitRequests.answered,
      onCloseMenu: _closeDockMenu,
      onOpenAbout: () {
        _closeDockMenu();
        KitRequests.send(KitRequests.about, monitorId: widget.monitorId);
      },
      onOpenSystemSettings: () {
        _closeDockMenu();
        ref
            .read(denialBridgeProvider)
            .launchApplication(kitSystemSettingsCommand());
      },
      onOpenDesktopSettings: () => _openSettings(pageId: 'desktop'),
      onToggleAutoHide: () {
        _closeDockMenu();
        unawaited(
          setDockInstanceAutoHide(
            ref,
            widget.surfaceId,
            smart ? DockVisibilityMode.always : DockVisibilityMode.smart,
            surface: widget.surface,
          ),
        );
      },
      onToggleMagnification: () {
        _closeDockMenu();
        unawaited(
          setDockInstanceMagnification(
            ref,
            widget.surfaceId,
            magnification: !magnifies,
            surface: widget.surface,
          ),
        );
      },
      onSetPosition: (option) {
        _closeDockMenu();
        unawaited(
          setDockInstancePosition(
            ref,
            widget.surfaceId,
            option,
            surface: widget.surface,
          ),
        );
      },
      onToggleArrange: () {
        _closeDockMenu();
        _toggleArranging();
      },
      onPickFolder: () {
        _closeDockMenu();
        unawaited(_pickAndPinFolder(chinese: chinese));
      },
      onPickFile: () {
        _closeDockMenu();
        unawaited(_pickAndPinFile(chinese: chinese));
      },
      onToggleEditMode: () {
        _closeDockMenu();
        kitDesktopEditSelected.value = 'dock';
        KitRequests.send(
          KitRequests.editDesktopMode,
          monitorId: widget.monitorId,
        );
      },
      onOpenDockSettings: () => _openSettings(pageId: 'dock'),
    );
    final maxWidth = math.max(0.0, visible.width - 16);
    final fitWidth = measureDockSystemMenuWidth(
      context,
      spec: pack.spec,
      data: menuData,
      minWidth: KitStyle.of(context).chrome.dockMenuMinWidth,
      maxWidth: math.min(268.0, maxWidth),
    );
    final width = math.min(fitWidth, maxWidth);
    final placement = dockMenuAnchor(
      anchor: menuAnchorRect,
      output: visible,
      width: width,
      position: _position,
    );
    if (placement == null) return const SizedBox.shrink();
    return ShellInputRegion(
      debugLabel: 'Dock menu',
      pointerPolicy: ShellPointerPolicy.fullScene,
      keyboardPolicy: ShellKeyboardPolicy.capture,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _closeDockMenu,
        },
        child: Focus(
          autofocus: true,
          child: Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (event) {
                    if (event.buttons == kSecondaryMouseButton &&
                        _menuFromLauncher &&
                        _isGlobalPointInCapsule(event.position)) {
                      return;
                    }
                    DockOverlayDismissTracker.record(event.position);
                    _closeDockMenu();
                  },
                  child: const ColoredBox(color: Color(0x00000000)),
                ),
              ),
              DockMenuLayer(
                anchor: placement,
                overlaySize: layout.overlaySize,
                child: DockMenuPanel(
                  radius: dockMenuRadius(context),
                  maxHeight: maxHeight,
                  tail: _look.shape == DockShape.bar
                      ? DockMenuTail.none
                      : placement.tail,
                  tailAlignment: placement.tailAlignment,
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: DeclarativeDockSystemMenu(
                        spec: pack.spec,
                        data: menuData,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DockTickNotifier extends ChangeNotifier {
  void bump() => notifyListeners();
}

/// Observes compositor window geometry in isolation so 1px window drags only
/// re-evaluate Dock auto-hide / defloat collision without rebuilding the Dock.
class _DockCollisionObserver extends ConsumerWidget {
  const _DockCollisionObserver({
    required this.dockRect,
    required this.position,
    required this.edgeMargin,
    required this.autoHideEdgeDepth,
    required this.origin,
    required this.effectiveScale,
    required this.monitorId,
    required this.workspaceId,
    required this.outputScale,
    required this.outputWidth,
    required this.desktopVisible,
    required this.hideScope,
    required this.visibility,
    required this.defloatOnTouch,
    required this.activeIds,
    required this.previousConflict,
    required this.previousDefloatConflict,
    required this.ready,
    required this.onChanged,
  });

  final Rect dockRect;
  final DockPosition position;
  final double edgeMargin;
  final double autoHideEdgeDepth;
  final Offset origin;
  final double effectiveScale;
  final int monitorId;
  final int workspaceId;
  final double outputScale;
  final double outputWidth;
  final bool desktopVisible;
  final DockHideScope hideScope;
  final DockVisibilityMode visibility;
  final bool defloatOnTouch;
  final Set<int> activeIds;
  final bool Function() previousConflict;
  final bool Function() previousDefloatConflict;
  final bool ready;
  final void Function({
    required bool wantsHidden,
    required bool defloatTouch,
    required bool ready,
  })
  onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final denialWindows = ref.watch(userAppWindowsProvider);
    final conflict = DockAutoHide.hasConflict(
      windows: denialWindows,
      trigger: ShellScale.toScreen(
        DockAutoHide.intentionalOverlap(
          dockRect,
          position: position,
          depth: autoHideEdgeDepth,
        ),
        origin,
        effectiveScale,
      ),
      release: ShellScale.toScreen(dockRect, origin, effectiveScale),
      previousConflict: previousConflict(),
      monitorId: monitorId,
      workspaceId: workspaceId,
      outputScale: outputScale,
      outputWidth: outputWidth,
      desktopVisible: desktopVisible,
      scope: hideScope,
      activeIds: activeIds,
    );
    var defloatTouch = false;
    if (defloatOnTouch &&
        visibility == DockVisibilityMode.always &&
        !desktopVisible) {
      if (conflict) {
        defloatTouch = true;
      } else {
        final pad = edgeMargin + 4.0;
        final touchRect = switch (position) {
          DockPosition.bottom => Rect.fromLTRB(
            dockRect.left,
            dockRect.top - pad,
            dockRect.right,
            dockRect.bottom,
          ),
          DockPosition.top => Rect.fromLTRB(
            dockRect.left,
            dockRect.top,
            dockRect.right,
            dockRect.bottom + pad,
          ),
          DockPosition.left => Rect.fromLTRB(
            dockRect.left,
            dockRect.top,
            dockRect.right + pad,
            dockRect.bottom,
          ),
          DockPosition.right => Rect.fromLTRB(
            dockRect.left - pad,
            dockRect.top,
            dockRect.right,
            dockRect.bottom,
          ),
        };
        final screenTouch = ShellScale.toScreen(
          touchRect,
          origin,
          effectiveScale,
        );
        defloatTouch = DockAutoHide.hasConflict(
          windows: denialWindows,
          trigger: screenTouch,
          release: screenTouch,
          previousConflict: previousDefloatConflict(),
          monitorId: monitorId,
          workspaceId: workspaceId,
          outputScale: outputScale,
          outputWidth: outputWidth,
          desktopVisible: desktopVisible,
          scope: DockHideScope.all,
          activeIds: activeIds,
        );
      }
    }
    onChanged(
      wantsHidden: DockVisibility.wantsHidden(
        mode: visibility,
        conflict: conflict,
      ),
      defloatTouch: defloatTouch,
      ready: ready,
    );
    return const SizedBox.shrink();
  }
}


extension _DockContainerInteractions on _DockContainerState {
  void _onDebug(List<String> words) {
    if (!mounted || !widget.environment.isMainOutput) return;
    final number = words.length > 1 ? int.tryParse(words[1]) ?? 0 : 0;
    switch (words.first) {
      case 'settings':
        if (words.length > 1 && int.tryParse(words[1]) == null) {
          _openSettings(pageId: words[1]);
        } else {
          _openSettings(page: number);
        }
      case 'click':
        _onHotkey((slot: number, monitorId: widget.monitorId));
      case 'dockmenu':
        _openDockMenu((_vertical ? _surfaceHeight : _surfaceWidth) / 2);
      case 'iconmode':
        if (words.length > 1) {
          unawaited(
            ref
                .read(dockSettingsProvider.notifier)
                .setIconMode(DockIconMode.parse(words[1])),
          );
        }
      case 'emptytrashdialog':
        _showEmptyTrashDialog(count: 1, onConfirm: () async {});
      case 'close':
        _closeDockMenu();
        closeKitDialog('denial_dock.empty_trash_confirm');
        closeAllKitDialogs();
        closeKitSettings();
    }
  }

  void _onKitRequest(({String name, int? monitorId}) request) {
    if (!mounted) return;
    final monitor = request.monitorId;
    if (monitor == null
        ? !widget.environment.isMainOutput
        : monitor != widget.monitorId) {
      return;
    }
    switch (request.name) {
      case KitRequests.openDockMenu:
        _openDockMenu((_vertical ? _surfaceHeight : _surfaceWidth) / 2);
      case KitRequests.toggleDockMagnify:
        unawaited(
          setDockInstanceMagnification(
            ref,
            widget.surfaceId,
            magnification: !_fit.magnify,
            surface: widget.surface,
          ),
        );
      case KitRequests.toggleDockAutoHide:
        final current = _settings.visibility;
        final next = current == DockVisibilityMode.always
            ? (_lastHideMode ?? DockVisibilityMode.smart)
            : DockVisibilityMode.always;
        if (current != DockVisibilityMode.always) {
          _lastHideMode = current;
        }
        unawaited(
          setDockInstanceAutoHide(
            ref,
            widget.surfaceId,
            next,
            surface: widget.surface,
          ),
        );
      case KitRequests.toggleDockVisibility:
        final curEnabled = _isPrimaryDock
            ? kitDockEnabled.value
            : (shellSurfaceInstances.byId(widget.surfaceId)?.enabled ?? true);
        setDockInstanceVisibilityEnabled(
          ref,
          widget.surfaceId,
          !curEnabled,
          surface: widget.surface,
        );
    }
  }
  void _syncCursorMonitor(DockMonitorMode mode) {
    if (mode != DockMonitorMode.followCursor) {
      if (_cursorMonitorSub != null) {
        unawaited(_cursorMonitorSub?.cancel());
        _cursorMonitorSub = null;
      }
      return;
    }
    if (_cursorMonitorSub != null) return;
    _cursorMonitorSub = ref.read(denialBridgeProvider).cursorPositions.listen((
      point,
    ) {
      if (!mounted) return;
      int? hitMonitor;
      for (final out in _outputRects) {
        if (out.logicalRect.contains(point)) {
          hitMonitor = out.monitorId;
          break;
        }
      }
      if (hitMonitor == null) return;
      final onThis = hitMonitor == widget.monitorId;
      if (onThis != _cursorOnThisOutput) {
        _refreshState(() => _cursorOnThisOutput = onThis);
      }
    });
  }

  void _onCommand(DockCommand command) {
    if (!mounted) return;
    final monitor = command.monitorId;
    if (monitor == null
        ? !widget.environment.isMainOutput
        : monitor != widget.monitorId) {
      return;
    }
    switch (command.kind) {
      case DockCommandKind.toggleVisibility:
        break;
      case DockCommandKind.toggleAutoHide:
        final current = _settings.visibility;
        final next = current == DockVisibilityMode.always
            ? (_lastHideMode ?? DockVisibilityMode.smart)
            : DockVisibilityMode.always;
        if (current != DockVisibilityMode.always) {
          _lastHideMode = current;
        }
        unawaited(
          setDockInstanceAutoHide(
            ref,
            widget.surfaceId,
            next,
            surface: widget.surface,
          ),
        );
    }
  }

  void _onHotkey(DockHotkey request) {
    final monitor = request.monitorId;
    if (monitor == null
        ? !widget.environment.isMainOutput
        : monitor != widget.monitorId) {
      return;
    }
    final entries = _builtEntries;
    if (request.slot < 1 || request.slot > entries.length) return;
    _activation.value = (
      key: appIdentity(entries[request.slot - 1].appId),
      serial: (_activation.value?.serial ?? 0) + 1,
    );
  }

  void _tapEdge(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.touch &&
        event.kind != PointerDeviceKind.stylus &&
        event.kind != PointerDeviceKind.invertedStylus) {
      return;
    }
    _edgeSwipeStart = event.position;
    _edgeSwipeActed = false;
    if (_reveal > 0.5) return;
    _revealByTouch();
  }

  void _revealByTouch() {
    _revealTimer?.cancel();
    _revealTimer = null;
    _requestReveal(1);
    _ensureTicker();
    _edgeTapHold = true;
    _edgeTapTimer?.cancel();
    _edgeTapTimer = Timer(const Duration(seconds: 4), () {
      _edgeTapTimer = null;
      if (!mounted) return;
      _edgeTapHold = false;
      _evaluateHide();
    });
    _evaluateHide();
  }

  void _dismissByTouch() {
    _revealTimer?.cancel();
    _revealTimer = null;
    _edgeTapTimer?.cancel();
    _edgeTapTimer = null;
    _edgeTapHold = false;
    _insideCapsule = false;
    _edgeHover = false;
    _touchScrubbing = false;
    _hoverTarget = 0;
    _syncLabel();
    _requestReveal(0);
    _ensureTicker();
  }

  void _onEdgePointerMove(PointerMoveEvent event) {
    if (event.kind != PointerDeviceKind.touch &&
        event.kind != PointerDeviceKind.stylus &&
        event.kind != PointerDeviceKind.invertedStylus) {
      return;
    }
    if (!_settings.touchEdgeSwipeReveal || _edgeSwipeActed) return;
    final start = _edgeSwipeStart;
    if (start == null) return;
    final delta = event.position - start;
    final dir = DockTouchMath.classifyEdgeSwipe(
      _position,
      dx: delta.dx,
      dy: delta.dy,
      threshold: _settings.touchEdgeSwipeThreshold,
    );
    if (dir == DockSwipeDirection.inward && _reveal < 0.5) {
      _edgeSwipeActed = true;
      _revealByTouch();
    } else if (dir == DockSwipeDirection.outward &&
        _reveal > 0.5 &&
        _settings.visibility != DockVisibilityMode.always) {
      _edgeSwipeActed = true;
      _dismissByTouch();
    }
  }

  void _onEdgePointerEnd(PointerEvent _) {
    _edgeSwipeStart = null;
    _edgeSwipeActed = false;
  }

  void _onCapsuleTouchDown(PointerDownEvent event) {
    if (event.kind == PointerDeviceKind.mouse) return;
    _capsuleSwipeStart = event.position;
    _capsuleSwipeActed = false;
    if (_settings.touchMagnify && _dragKey == null) {
      final local = _vertical ? event.localPosition.dy : event.localPosition.dx;
      _pointerTarget = _capsuleStart + local;
      _hoverTarget = _overPart(_pointerTarget) ? 0 : 1;
      _touchScrubbing = true;
      _ensureTicker();
      _syncLabel();
    }
  }

  void _onCapsuleTouchMove(PointerMoveEvent event) {
    if (event.kind == PointerDeviceKind.mouse || _dragKey != null) return;
    final start = _capsuleSwipeStart;
    if (_settings.touchEdgeSwipeReveal &&
        !_capsuleSwipeActed &&
        start != null &&
        _settings.visibility != DockVisibilityMode.always) {
      final delta = event.position - start;
      if (DockTouchMath.classifyEdgeSwipe(
            _position,
            dx: delta.dx,
            dy: delta.dy,
            threshold: _settings.touchEdgeSwipeThreshold,
          ) ==
          DockSwipeDirection.outward) {
        _capsuleSwipeActed = true;
        _dismissByTouch();
        return;
      }
    }
    if (_settings.touchMagnify) {
      final local = _vertical ? event.localPosition.dy : event.localPosition.dx;
      _pointerTarget = _capsuleStart + local;
      _hoverTarget = _overPart(_pointerTarget) ? 0 : 1;
      _touchScrubbing = true;
      _ensureTicker();
      _syncLabel();
    }
  }

  void _onCapsuleTouchEnd(PointerEvent event) {
    if (event.kind == PointerDeviceKind.mouse) return;
    _capsuleSwipeStart = null;
    _capsuleSwipeActed = false;
    if (_touchScrubbing) {
      _touchScrubbing = false;
      if (!_overlayHold && !_menuOpen) {
        _hoverTarget = 0;
        _ensureTicker();
      }
      _syncLabel();
    }
  }

  void _handleCollisionUpdate({
    required bool wantsHidden,
    required bool defloatTouch,
    required bool ready,
  }) {
    final wasBootResolved = _bootResolved;
    final prevReveal = _reveal;
    _syncConflict(wantsHidden, ready: ready);
    _requestFloat(defloatTouch ? 0.0 : 1.0);
    if (!wasBootResolved &&
        _bootResolved &&
        (_reveal - prevReveal).abs() > 1e-3) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _animTick.bump();
      });
    }
  }

  /// Hide only after a short, stable overlap; reveal as soon as the space is
  /// free. A window parked on the boundary must not make the dock flap.
  /// [ready] is false until the saved settings are in, so a dock saved as
  /// retracted opens retracted instead of flashing out and sliding back.
  void _syncConflict(bool conflict, {required bool ready}) {
    if (!_bootResolved) {
      if (!ready) return;
      _bootResolved = true;
      _conflict = conflict;
      _reveal = conflict ? 0 : 1;
      _revealTarget = _reveal;
      return;
    }
    if (_conflict == conflict) return;
    _conflict = conflict;
    _evaluateHide();
  }

  void _evaluateHide() {
    _hideTimer?.cancel();
    _hideTimer = null;
    if (!_conflict || _held) {
      // A cursor parked on the screen edge pulls the dock out only after a
      // short pause (reference: smartHideHoverShowDelay), so brushing past the
      // edge does not flash the capsule.
      if (_conflict && _edgeHover && !_pointerOverDock && _revealTarget < 0.5) {
        _revealTimer ??= Timer(
          Duration(milliseconds: _settings.revealDelayMs),
          () {
            _revealTimer = null;
            if (!mounted) return;
            _requestReveal(1);
            _evaluateHide();
          },
        );
        return;
      }
      _revealTimer?.cancel();
      _revealTimer = null;
      _requestReveal(1);
      return;
    }
    _hideTimer = Timer(Duration(milliseconds: _settings.hideDelayMs), () {
      if (!mounted) return;
      if (_conflict && !_held) {
        _revealTarget = 0;
        _ensureTicker();
      }
    });
  }

  void _onHover(PointerEvent event) {
    _insideCapsule = true;
    _revealTarget = 1;
    _updateHover(event);
  }

  void _onBottomHover(PointerEvent event) {
    _bottomHover = true;
    _updateHover(event);
    if (_parting.externalDragActive.value) {
      final local = _vertical ? event.localPosition.dy : event.localPosition.dx;
      _parting.updateExternalPointer(_capsuleStart + local);
    }
  }

  void _updateHover(PointerEvent event) {
    final local = _vertical ? event.localPosition.dy : event.localPosition.dx;
    _pointerTarget = _capsuleStart + local;
    // A part is not an icon: over one the row stays at rest.
    _hoverTarget = _pointerOverDock && !_overPart(_pointerTarget) ? 1 : 0;
    _ensureTicker();
    _syncLabel();
    _evaluateHide();
  }

  bool _overPart(double pointer) {
    final nearest = _frame?.nearest(pointer);
    if (nearest == null) return false;
    final (index, slot, distance) = nearest;
    return index < _builtSpecs.length &&
        _builtSpecs[index].kind == _SlotKind.part &&
        distance <= slot.half;
  }

  void _moveMinimizedWindow(int id, int delta) {
    _refreshState(() {
      _minimizedOrder = DockWindows.moveMinimizedWindowId(
        _minimizedOrder,
        id,
        delta,
      );
    });
  }

  Future<void> _openDroppedFile(String appId, String path) async {
    final launched = await DockMimeDrop.openDroppedPath(appId, path);
    if (!launched) {
      await DockExtras.openPathWithApp(path, appId);
    }
  }

  Future<void> _adjustVolume(int direction) async {
    final bridge = ref.read(denialBridgeProvider);
    final current = await bridge.readAudioLevel();
    if (!mounted) return;
    final base = current ?? 0.5;
    final nextPercent = ((base - direction * 0.05).clamp(0.0, 1.0) * 100)
        .round()
        .clamp(0, 100);
    bridge.setAudioLevel(nextPercent, requestSerial: ++_audioRequestSerial);
  }

  /// Wheel over the capsule background, which only sees events the icons did
  /// not claim.
  void _onCapsuleScroll(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final settings = _settings;
    final useVolume =
        settings.emptyScrollAction == DockEmptyScrollAction.volume ||
        (settings.emptyScrollAction == DockEmptyScrollAction.none &&
            settings.scrollAction == DockScrollAction.volume);
    if (useVolume) {
      final step = _scrollGate.feed(
        event.scrollDelta.dy,
        event.timeStamp.inMilliseconds,
      );
      if (step == null) return;
      final direction = settings.scrollReversed ? -step : step;
      GestureBinding.instance.pointerSignalResolver.register(event, (_) {
        unawaited(_adjustVolume(direction));
      });
      return;
    }
    final useWorkspace =
        settings.emptyScrollAction == DockEmptyScrollAction.switchWorkspace ||
        (settings.emptyScrollAction == DockEmptyScrollAction.none &&
            settings.scrollAction == DockScrollAction.switchWorkspace);
    if (!useWorkspace) return;
    final status = _workspaceStatus;
    if (status.count <= 1) return;
    final step = _scrollGate.feed(
      event.scrollDelta.dy,
      event.timeStamp.inMilliseconds,
    );
    if (step == null) return;
    final direction = settings.scrollReversed ? -step : step;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      final target = nextWorkspace(
        count: status.count,
        active: status.active,
        step: direction,
        wrap: settings.scrollWraps,
      );
      if (target == null) return;
      widget.services.switchWorkspace(
        monitorId: widget.monitorId,
        workspaceId: target,
      );
    });
  }

  void _onExit(PointerExitEvent event) {
    _insideCapsule = false;
    // Hold the magnification wave under an open context menu / preview panel,
    // matching macOS Dock right-click behavior.
    if (!_pointerOverDock && !_overlayHold && !_menuOpen) {
      _hoverTarget = 0;
      _ensureTicker();
    }
    if (!_pointerOverDock) {
      _parting.onExternalDragEnded(exitOnly: true);
    }
    _syncLabel();
    _evaluateHide();
  }

  void _onBottomExit(PointerExitEvent event) {
    _bottomHover = false;
    if (!_pointerOverDock && !_overlayHold && !_menuOpen) {
      _hoverTarget = 0;
      _ensureTicker();
    }
    if (!_pointerOverDock) {
      _parting.onExternalDragEnded(exitOnly: true);
    }
    _syncLabel();
    _evaluateHide();
  }

  void _onEdgeEnter(PointerEnterEvent event) {
    if (_edgeHover) return;
    _edgeHover = true;
    _evaluateHide();
  }

  void _onEdgeExit(PointerExitEvent event) {
    _revealTimer?.cancel();
    _revealTimer = null;
    if (!_edgeHover) return;
    _edgeHover = false;
    _evaluateHide();
  }

  bool _isGlobalPointInCapsule(Offset globalPos) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return false;
    final local = box.globalToLocal(globalPos);
    final frame = _frame;
    final capsuleExtent = frame?.extent ?? 0;
    if (capsuleExtent <= 0) return false;
    final rect = switch (_position) {
      DockPosition.bottom => Rect.fromLTWH(
        _capsuleStart,
        _surfaceHeight - _capsuleFar,
        capsuleExtent,
        _capsuleHeight,
      ),
      DockPosition.top => Rect.fromLTWH(
        _capsuleStart,
        _capsuleCross,
        capsuleExtent,
        _capsuleHeight,
      ),
      DockPosition.left => Rect.fromLTWH(
        _capsuleCross,
        _capsuleStart,
        _capsuleHeight,
        capsuleExtent,
      ),
      DockPosition.right => Rect.fromLTWH(
        _surfaceWidth - _capsuleFar,
        _capsuleStart,
        _capsuleHeight,
        capsuleExtent,
      ),
    };
    return rect.inflate(16).contains(local);
  }

  void _releaseOverlayMagnification() {
    if (_overlayHold || _menuOpen) return;
    final dismissPos = DockOverlayDismissTracker.takeRecent();
    if (dismissPos != null && _isGlobalPointInCapsule(dismissPos)) {
      final box = context.findRenderObject();
      if (box is RenderBox && box.hasSize) {
        final local = box.globalToLocal(dismissPos);
        _pointerTarget = _vertical ? local.dy : local.dx;
      }
      _insideCapsule = true;
      _hoverTarget = _overPart(_pointerTarget) ? 0 : 1;
      _ensureTicker();
      return;
    }
    if (!_pointerOverDock && !_touchScrubbing) {
      _hoverTarget = 0;
      _ensureTicker();
    }
  }

  void _setOverlayHold(bool hold) {
    final was = _overlayHold;
    _overlayHolds = math.max(0, _overlayHolds + (hold ? 1 : -1));
    if (was == _overlayHold) return;
    if (!_overlayHold) {
      _releaseOverlayMagnification();
    }
    _syncLabel();
    _evaluateHide();
  }

  void _setPreviewOwner(String? appId) {
    if (_previewOwner == appId) return;
    _refreshState(() => _previewOwner = appId);
  }

  /// The label appears after a 250 ms dwell on the same slot. Once visible it
  /// follows the pointer between icons without restarting the delay, which is
  /// what makes sliding along the row readable.
  void _syncLabel() {
    // A name bubble under a menu or a window preview only repeats what the
    // overlay already says, and it sits between the icon and the panel.
    final key =
        !_anyInternalDrag &&
            !_overlayHold &&
            _hover >= 0.2
        ? _currentLabelKey()
        : null;
    if (key == _labelKey) {
      if (key == null && _labelShown) {
        _refreshState(() => _labelShown = false);
      }
      return;
    }
    _labelKey = key;
    _labelTimer?.cancel();
    _labelTimer = null;
    if (key == null) {
      if (_labelShown) _refreshState(() => _labelShown = false);
      return;
    }
    if (_labelShown) return;
    final dwellMs = _settings.labelDwellMs;
    if (dwellMs <= 0) {
      _refreshState(() => _labelShown = true);
      return;
    }
    final expected = key;
    _labelTimer = Timer(Duration(milliseconds: dwellMs), () {
      _labelTimer = null;
      if (!mounted || _labelKey != expected) return;
      _refreshState(() => _labelShown = true);
    });
  }

  String? _currentLabelKey() {
    final frame = _frame;
    if (frame == null || frame.slots.isEmpty) return null;
    final offsets = _lastSlotOffsets;
    var bestIndex = -1;
    var bestDistance = double.infinity;
    for (var i = 0; i < frame.slots.length; i++) {
      final shift = i < offsets.length ? offsets[i] : 0.0;
      final d = (_pointer - (frame.slots[i].center + shift)).abs();
      if (d < bestDistance) {
        bestDistance = d;
        bestIndex = i;
      }
    }
    if (bestIndex < 0) return null;
    final slot = frame.slots[bestIndex];
    if (bestDistance > slot.half + 20) return null;
    final label = bestIndex < _labels.length ? _labels[bestIndex] : null;
    return label?.key;
  }

}
