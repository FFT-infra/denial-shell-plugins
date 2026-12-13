part of 'dock_container.dart';

extension _DockContainerActions on _DockContainerState {
  void _onAccessoryReorderPointer(Offset globalPos) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final local = box.globalToLocal(globalPos);
    final main = _vertical ? local.dy : local.dx;
    if (!main.isFinite) return;
    _pointerTarget = main;
    if (_hoverTarget < 1.0) _hoverTarget = 1.0;
    _ensureTicker();
  }

  void _ensureTicker() {
    if (_ticker.isActive) return;
    _lastTick = Duration.zero;
    _ticker.start();
  }

  /// Called from build, so the ticker start is deferred one frame.
  void _requestReveal(double target) {
    if ((_revealTarget - target).abs() < 0.001) return;
    _revealTarget = target;
    _scheduleTicker();
  }

  void _requestFloat(double target) {
    if ((_floatTarget - target).abs() < 0.001) return;
    _floatTarget = target;
    _scheduleTicker();
  }

  void _scheduleTicker() {
    if (_ticker.isActive || _tickerScheduled) return;
    _tickerScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _tickerScheduled = false;
      if (mounted) _ensureTicker();
    });
    SchedulerBinding.instance.scheduleFrame();
  }

  void _onTick(Duration elapsed) {
    if (_lastTick == Duration.zero) {
      _lastTick = elapsed;
      return;
    }
    final dt = (elapsed - _lastTick).inMicroseconds / 1000000.0;
    _lastTick = elapsed;
    final pointer = _motion.advance(
      _pointer,
      _pointerTarget,
      dt,
      // Cosine magnification response: the wave follows the pointer within
      // a few frames instead of trailing it.
      responseSeconds: 0.026,
    );
    final hover = _motion.advance(
      _hover,
      _hoverTarget,
      dt,
      responseSeconds: 0.055,
    );
    final reveal = _motion.advance(
      _reveal,
      _revealTarget,
      dt,
      responseSeconds: 0.10,
    );
    final floatFraction = _motion.advance(
      _floatFraction,
      _floatTarget,
      dt,
      responseSeconds: 0.10,
    );
    final partingSettled = _parting.advance(dt, motion: _motion);
    var dragDx = _dragDx;
    var dragDy = _dragDy;
    var settleFinished = false;
    if (_settling) {
      _settleT = _motion.glide(_settleT, dt, DockSettings.dragSettleSeconds);
      final t = _settleT.clamp(0.0, 1.0);
      final eased = KitMotion.outCubic.transform(t);
      dragDx = _settleFrom.dx + (_settleTo.dx - _settleFrom.dx) * eased;
      dragDy = _settleFrom.dy + (_settleTo.dy - _settleFrom.dy) * eased;
      settleFinished = t >= 1;
    }
    final nextReveal = (reveal - _revealTarget).abs() < 1e-3
        ? _revealTarget
        : reveal;
    final nextFloat = (floatFraction - _floatTarget).abs() < 1e-3
        ? _floatTarget
        : floatFraction;
    final settled =
        (pointer - _pointer).abs() < 0.001 &&
        (hover - _hover).abs() < 0.001 &&
        nextReveal == _revealTarget &&
        nextFloat == _floatTarget &&
        !_settling &&
        partingSettled;
    _pointer = pointer;
    _hover = hover;
    _reveal = nextReveal;
    _floatFraction = nextFloat;
    _dragDx = dragDx;
    _dragDy = dragDy;
    _syncLabel();
    _animTick.bump();
    if (settleFinished) _finishDrag();
    if (settled) {
      _ticker.stop();
      _lastTick = Duration.zero;
    }
  }

  void _openDockMenu(double surfaceMain, {bool launcher = false}) {
    if (_menuOpen) {
      return;
    }
    _menuAnchor = surfaceMain;
    _menuFromLauncher = launcher;
    _menuOpen = true;
    _menuPortal.show();
    _refreshState(() {});
    _evaluateHide();
  }

  void _closeDockMenu() {
    if (!_menuOpen) return;
    _menuPortal.hide();
    _menuOpen = false;
    _releaseOverlayMagnification();
    _refreshState(() {});
    _evaluateHide();
  }

  void _showEmptyTrashDialog({
    required int count,
    required Future<void> Function() onConfirm,
  }) {
    if (!mounted || count <= 0) return;
    final zh = kitIsChinese(context);
    showKitDialog(
      ref: ref,
      width: 296,
      radius: 26,
      minOpacity: 0.92,
      keyName: 'denial_dock.empty_trash_confirm',
      debugLabel: 'Empty Trash confirmation',
      builder: (_, close) => DockEmptyTrashDialog(
        zh: zh,
        onCancel: close,
        onConfirm: onConfirm,
      ),
    );
  }

  /// Opens the shell's settings window: at one of the dock's pages, or at
  /// its first page when [page] is null.
  ///
  /// The window is a managed shell popup, not an OverlayPortal menu, so the
  /// dock keeps its own hold: without it the capsule retracts behind the
  /// window when a window is parked on the dock strip.
  void _openSettings({int? page = 0, String? pageId}) {
    _closeDockMenu();
    showKitSettings(
      ref: ref,
      page: pageId ??
          (page == null
              ? null
              : dockSettingsPageInfo[page.clamp(
                  0,
                  dockSettingsPageInfo.length - 1,
                )].id),
    );
    if (_settingsOpen) return;
    _settingsOpen = true;
    _evaluateHide();
    // Subscribe directly to popup list changes instead of polling at 120ms so
    // the hold releases immediately when the settings popup closes.
    _settingsPopupSub?.close();
    _settingsPopupSub = ref.listenManual(shellPopupControllerProvider, (_, _) {
      if (!mounted) {
        _settingsPopupSub?.close();
        _settingsPopupSub = null;
        return;
      }
      final open = ref
          .read(shellPopupControllerProvider)
          .any((popup) => popup.keyName == kitSettingsKey);
      if (open) return;
      _settingsPopupSub?.close();
      _settingsPopupSub = null;
      _settingsOpen = false;
      _evaluateHide();
    });
  }

}
