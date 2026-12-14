part of 'dock_item.dart';

extension _DockItemMotion on _DockItemWidgetState {
  /// A mouse and a trackpad steer a cursor. Everything else lands on the
  /// icon directly, and may only be passing over it.
  DockPointerKind _pointerKind(PointerDeviceKind kind) => switch (kind) {
    PointerDeviceKind.mouse ||
    PointerDeviceKind.trackpad => DockPointerKind.precise,
    _ => DockPointerKind.touch,
  };

  void _pointerDown(PointerDownEvent event) {
    // A second finger must not take over an icon another one already holds.
    if (_press == DockPress.lifted || _press == DockPress.dragging) return;
    // The pan's start position is unreliable in this shell (the button
    // pointer begins at the scene origin), but the down event carries the
    // real grab point.
    _downPosition = event.position;
    _downButtons = event.buttons;
    _longPressTimer?.cancel();
    _longPressTimer = null;
    _longPressFired = false;
    _touchSwipeFired = false;
    _press = null;
    if (event.buttons != kPrimaryButton) return;
    _pressDown();
    _press = DockPress.down;
    _pressKind = _pointerKind(event.kind);
    _pressPointer = event.pointer;
    if (_pressKind == DockPointerKind.touch) {
      if (widget.arranging && widget.onDragStart != null && !widget.dragging) {
        _press = DockPress.lifted;
        widget.onDragStart!(event.position);
      } else {
        _longPressTimer = Timer(
          Duration(milliseconds: widget.touchLongPressMs),
          _pointerRested,
        );
      }
    }
  }

  /// The finger or pen has stayed on the icon for the long-press time.
  void _pointerRested() {
    _longPressTimer = null;
    final press = _press;
    final origin = _downPosition;
    if (!mounted || press == null || origin == null) return;
    if (DockDrag.pressRested(press, _pressKind) != DockPress.lifted) return;
    // Whatever the release does now, it is not a click.
    _longPressFired = true;
    switch (widget.touchLongPressAction) {
      case DockTouchLongPressAction.menuOnly:
        _press = null;
        _openMenu();
        return;
      case DockTouchLongPressAction.previews:
        _press = null;
        if (widget.windows.isNotEmpty) {
          _showPreviews(fromTouch: true);
        } else {
          _openMenu();
        }
        return;
      case DockTouchLongPressAction.dragOnly:
      case DockTouchLongPressAction.menuAndDrag:
        break;
    }
    final start = widget.onDragStart;
    if (start == null) {
      if (widget.touchLongPressAction == DockTouchLongPressAction.dragOnly) {
        _press = null;
        return;
      }
      // Locked items cannot be picked up, so there is nothing to tell apart
      // and the menu opens under the finger, as it does without the lock.
      _press = null;
      _openMenu();
      return;
    }
    if (widget.dragging) {
      // Another icon is already in the air; this hold must not steer it.
      _press = null;
      return;
    }
    _press = DockPress.lifted;
    // The container draws the icon raised off the row, exactly as it does for
    // a drag. That lift is the cue that the hold has armed.
    start(origin);
  }

  void _pointerMove(PointerMoveEvent event) {
    final press = _press;
    final origin = _downPosition;
    // A mouse is followed by the pan recogniser below.
    if (press == null ||
        origin == null ||
        _pressKind != DockPointerKind.touch ||
        event.pointer != _pressPointer) {
      return;
    }
    final delta = event.position - origin;
    if (!_touchSwipeFired &&
        !widget.arranging &&
        (press == DockPress.down || press == DockPress.swipe) &&
        widget.touchSwipeInwardAction != DockTouchSwipeAction.none &&
        DockTouchMath.isInwardIconSwipe(
          widget.position,
          dx: delta.dx,
          dy: delta.dy,
          threshold: widget.touchEdgeSwipeThreshold,
        )) {
      _touchSwipeFired = true;
      _longPressFired = true;
      _longPressTimer?.cancel();
      _longPressTimer = null;
      _press = DockPress.swipe;
      switch (widget.touchSwipeInwardAction) {
        case DockTouchSwipeAction.previews:
          if (widget.windows.isNotEmpty) {
            _showPreviews(fromTouch: true);
          } else {
            unawaited(_launch());
          }
        case DockTouchSwipeAction.newWindow:
          unawaited(_launch());
        case DockTouchSwipeAction.menu:
          _openMenu();
        case DockTouchSwipeAction.none:
          break;
      }
      return;
    }
    final next = DockDrag.leftRest(delta.distance)
        ? DockDrag.pressTravelled(press, _pressKind)
        : press;
    _press = next;
    switch (next) {
      case DockPress.swipe:
        _longPressTimer?.cancel();
        _longPressTimer = null;
      case DockPress.lifted || DockPress.dragging:
        // Fed from the raw pointer: the pan recogniser waits out its own,
        // wider touch slop, which would hold the lifted icon still and then
        // make it jump.
        widget.onDragUpdate?.call(event.position);
      case DockPress.down:
        break;
    }
  }

  void _pointerUp(PointerEvent event, {required bool cancelled}) {
    final press = _press;
    if (press != null &&
        _pressKind == DockPointerKind.touch &&
        event.pointer != _pressPointer) {
      return;
    }
    _pressUp();
    _longPressTimer?.cancel();
    _longPressTimer = null;
    _press = null;
    _downPosition = null;
    _downButtons = 0;
    // A mouse drag is ended by the pan recogniser below.
    if (press == null || _pressKind != DockPointerKind.touch) return;
    final end = DockDrag.pressReleased(press);
    if (end == DockPressEnd.none) return;
    if (cancelled) {
      // A touch the system took away decided nothing, so nothing is dropped.
      widget.onDragCancel?.call();
      return;
    }
    switch (end) {
      case DockPressEnd.menu:
        widget.onDragCancel?.call();
        if (widget.touchLongPressAction != DockTouchLongPressAction.dragOnly) {
          _openMenu();
        }
      case DockPressEnd.drop:
        widget.onDragEnd?.call();
      case DockPressEnd.none:
        break;
    }
  }

  void _pressDown() {
    _pressTimer?.cancel();
    if (!_pressed) _refreshItemState(() => _pressed = true);
  }

  void _pressUp() {
    if (!_pressed) return;
    _pressTimer?.cancel();
    _pressTimer = Timer(const Duration(milliseconds: 45), () {
      if (mounted && _pressed) _refreshItemState(() => _pressed = false);
    });
  }

  /// The application's windows in the order a click or a wheel turn steps
  /// through them, which must not change as windows come to the front.
  List<ApplicationWindow> get _cycleWindows =>
      DockClick.stable(widget.windows, (window) => window.id);

  void _handlePrimaryTap() {
    final keyboard = HardwareKeyboard.instance;
    final modifier = DockClick.resolveModifier(
      shift: keyboard.isShiftPressed,
      ctrl: keyboard.isControlPressed,
      alt: keyboard.isAltPressed,
      meta: keyboard.isMetaPressed,
      shiftAction: widget.shiftClickAction,
      ctrlAction: widget.ctrlClickAction,
      altAction: widget.altClickAction,
      metaAction: widget.metaClickAction,
      hasWindows: widget.windows.isNotEmpty,
    );
    switch (modifier) {
      case DockModifierResult.normal:
        _activate();
      case DockModifierResult.newWindow:
        unawaited(_launch());
      case DockModifierResult.minimize:
        final windows = widget.windows;
        if (windows.isEmpty) return;
        final activeIndex = DockClick.activeIndex(
          windows.map((window) => window.active),
        );
        final target = windows[activeIndex < 0 ? 0 : activeIndex];
        widget.services.minimizeWindow(target.id);
        _closeOverlay();
      case DockModifierResult.cycle:
        if (widget.windows.isNotEmpty) _runClickAction(DockClickAction.cycle);
      case DockModifierResult.raise:
        if (widget.windows.isNotEmpty) _runClickAction(DockClickAction.raise);
      case DockModifierResult.close:
        final windows = widget.windows;
        if (windows.isEmpty) return;
        final activeIndex = DockClick.activeIndex(
          windows.map((window) => window.active),
        );
        final target = windows[activeIndex < 0 ? 0 : activeIndex];
        _closeOverlay();
        widget.onCloseWindows([target.id]);
      case DockModifierResult.previews:
        if (_previewsOpen) {
          _closeOverlay();
        } else {
          _showPreviewTimer?.cancel();
          _showPreviewTimer = null;
          _showPreviews();
        }
      case DockModifierResult.showInFiles:
        _closeOverlay();
        unawaited(() async {
          final path =
              _desktopFilePath ??
              await DesktopActions.findFilePath([
                ?widget.launchId,
                widget.appId,
              ]);
          if (path != null && path.isNotEmpty) {
            _desktopFilePath = path;
            await showDockDesktopFileInFiles(path);
          }
        }());
      case DockModifierResult.hideOthers:
        _closeOverlay();
        widget.onHideOthers?.call();
        if (widget.windows.isNotEmpty) {
          _runClickAction(DockClickAction.raiseAll);
        }
      case DockModifierResult.nothing:
        break;
    }
  }

  /// Clicking an application follows macOS: a stopped application starts, a
  /// front-most one minimizes or cycles to its next window, and one in the
  /// background comes forward.
  void _activate() {
    if (_menuOpen) {
      _closeOverlay();
      return;
    }
    if (widget.windows.isEmpty) {
      _launch();
      return;
    }
    final clickAction =
        _isTaskbar &&
            widget.windows.length > 1 &&
            widget.clickAction == DockClickAction.minimize
        ? DockClickAction.previews
        : widget.clickAction;
    _runClickAction(clickAction);
  }

  void _runClickAction(DockClickAction clickAction) {
    final windows = _cycleWindows;
    if (windows.isEmpty) return;
    final activeIndex = DockClick.activeIndex(
      windows.map((window) => window.active),
    );
    final click = DockClick.resolve(
      action: clickAction,
      count: windows.length,
      activeIndex: activeIndex,
      minimized: windows.map((window) => window.minimized),
    );
    switch (click.kind) {
      case DockClickKind.previews:
        if (_previewsOpen) {
          _closeOverlay();
        } else {
          _showPreviewTimer?.cancel();
          _showPreviewTimer = null;
          _showPreviews();
        }
        return;
      case DockClickKind.activate:
        _requestActivateWindow(windows[click.index].id);
      case DockClickKind.raiseAll:
        final unminimized = windows.where((w) => !w.minimized).toList();
        final targets = unminimized.isNotEmpty ? unminimized : [windows.first];
        for (final w in targets) {
          _requestActivateWindow(w.id);
        }
      case DockClickKind.minimize:
        widget.services.minimizeWindow(windows[click.index].id);
      case DockClickKind.nothing:
        break;
    }
    _closeOverlay();
  }

  /// The middle button. With no window open every choice but "nothing" starts
  /// the application, since there is nothing to close or minimize.
  void _middleClick() {
    final action = widget.middleClickAction;
    if (action == DockMiddleClickAction.nothing) return;
    final windows = widget.windows;
    if (windows.isEmpty) {
      _activate();
      return;
    }
    final activeIndex = DockClick.activeIndex(
      windows.map((window) => window.active),
    );
    final target = windows[activeIndex < 0 ? 0 : activeIndex];
    switch (action) {
      case DockMiddleClickAction.newWindow:
        _launch();
      case DockMiddleClickAction.close:
        _closeOverlay();
        widget.onCloseWindows([target.id]);
      case DockMiddleClickAction.minimize:
        widget.services.minimizeWindow(target.id);
        _closeOverlay();
      case DockMiddleClickAction.nothing:
        break;
    }
  }

  Future<void> _launch() async {
    if (_launching) return;
    final chinese = kitIsChinese(context);
    final launchId = widget.launchId;
    if (launchId == null) {
      _launchError = chinese
          ? '这个窗口没有可用的启动项'
          : 'This window has no launch entry';
      _openMenu();
      return;
    }
    _refreshItemState(() {
      _launching = true;
      _launchFailed = false;
      _launchError = null;
    });
    if (widget.launchFeedback != DockLaunchFeedback.none) {
      _startLaunchFeedback();
    }
    var launched = false;
    try {
      launched = await widget.services.launchApplication(
        launchId,
        monitorId: widget.monitorId,
      );
    } on Object {
      launched = false;
    }
    if (!mounted) return;
    _refreshItemState(() {
      _launching = false;
      _launchFailed = !launched;
      if (!launched) {
        _launchError = chinese ? '无法启动应用' : 'Could not launch the application';
      }
    });
    if (!launched) _openMenu();
  }

  void _startLaunchFeedback() {
    _launchStartedAt = DateTime.now();
    _launchHopping = true;
    _launchPhase = 0;
    _launchLift = 0;
    _launchPulse = 1;
    _landingProgress = 1;
    _landingStartLift = 0;
    _launchLastTick = Duration.zero;
    if (!_launchTicker.isActive) _launchTicker.start();
  }

  /// Each frame asks the release rule whether the feedback may end. A window
  /// appearing ends it after the 500 ms floor; a failed launch ends it at once;
  /// a launch that never opens a window stops at the timeout.
  void _onLaunchTick(Duration elapsed) {
    if (_launchLastTick == Duration.zero) {
      _launchLastTick = elapsed;
      return;
    }
    final dt = (elapsed - _launchLastTick).inMicroseconds / 1000000.0;
    _launchLastTick = elapsed;
    // The hop's own clock runs at the shell's speed; the release rule keeps
    // its wall-clock floor, so a window appearing ends the feedback when it
    // appears at any speed.
    final hopDt = dt * KitMotion.speed;

    if (_launchHopping) {
      final started = _launchStartedAt ?? DateTime.now();
      final sinceStart = DateTime.now().difference(started);
      final done = DockLaunch.release(
        elapsed: sinceStart,
        windowReady: widget.windows.isNotEmpty,
        failed: _launchFailed,
      );
      if (!done) {
        if (widget.launchFeedback == DockLaunchFeedback.pulse) {
          // The feedback can turn from a hop into a pulse while it runs (the
          // reduced-motion setting does that), and a pulse stays on the row.
          _launchLift = 0;
          _launchPulse = DockLaunch.pulseOpacity(
            sinceStart.inMilliseconds / 1000.0,
          );
          _refreshItemState(() {});
          return;
        }
        _launchPhase = DockLaunch.advancePhase(_launchPhase, hopDt);
        _launchLift = DockLaunch.hopLift(_launchPhase, widget.size);
        _refreshItemState(() {});
        return;
      }
      _launchHopping = false;
      _launchPulse = 1;
      if (widget.launchFeedback == DockLaunchFeedback.pulse) {
        _launchLift = 0;
        _launchStartedAt = null;
        _launchTicker.stop();
        _launchLastTick = Duration.zero;
        _refreshItemState(() {});
        return;
      }
      _landingStartLift = _launchLift;
      _landingProgress = 0;
    }

    if (_landingProgress < 1) {
      _landingProgress = DockLaunch.advanceLanding(_landingProgress, hopDt);
      _launchLift = DockLaunch.landingLift(_landingStartLift, _landingProgress);
      _refreshItemState(() {});
      return;
    }

    _launchLift = 0;
    _launchPulse = 1;
    _launchStartedAt = null;
    _launchTicker.stop();
    _launchLastTick = Duration.zero;
    _refreshItemState(() {});
  }
}
