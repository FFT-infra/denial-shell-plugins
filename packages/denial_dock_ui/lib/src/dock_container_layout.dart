part of 'dock_container.dart';

extension _DockContainerLayout on _DockContainerState {
  Widget _buildDockViewport(
    BuildContext context, {
    required AsyncValue<DockSettings> storedSettings,
    required List<LaunchableApplication> catalog,
    required DockSettings settings,
    required List<({int monitorId, String name})> outputs,
    required List<ApplicationWindow> allWindows,
    required List<ApplicationWindow> windows,
    required Map<int, int> workspaceByWindowId,
    required Map<String, LauncherEntry> launcherEntries,
    required Set<String> attentionAppIds,
    required String audio,
    required List<String> recents,
  }) {
    final environment = widget.environment;
    final theme = context.shellTheme;
    final colors = theme.colors;
    final chinese = kitIsChinese(context);
    final launcherLabel = switch (KitStyle.of(context).chrome.dockLauncherStyle) {
      KitDockLauncherStyle.launchpad => chinese ? '启动台' : 'Launchpad',
      KitDockLauncherStyle.startMenu => chinese ? '开始' : 'Start',
      KitDockLauncherStyle.appGrid => chinese ? '显示应用' : 'Show Apps',
      KitDockLauncherStyle.cosmicDrawer => chinese ? '应用库' : 'App Library',
      KitDockLauncherStyle.launcher => chinese ? '应用启动器' : 'Launcher',
    };

    final rawMinimized = <ApplicationWindow>[
      for (final w in windows)
        if (w.minimized) w,
    ];
    final minById = <int, ApplicationWindow>{
      for (final w in rawMinimized) w.id: w,
    };
    final minOrder = DockWindows.syncMinimizedWindowOrder(
      _minimizedOrder,
      <int>[for (final w in rawMinimized) w.id],
    );
    _minimizedOrder = minOrder;
    final minimizedWindows = <ApplicationWindow>[
      for (final id in minOrder) ?minById[id],
    ];
    final baseEntries = _entries(settings, catalog, windows, null, recents);
    final badges = settings.showBadges
        ? DockBadges.counts(
            ref
                .watch(desktopNotificationsProvider.select((s) => s.history))
                .map(
                  (record) => (
                    desktopEntry: record.notification.desktopEntry,
                    appName: record.notification.appName,
                    unread: record.unread,
                  ),
                ),
            baseEntries.map(
              (entry) => (
                key: appIdentity(entry.appId),
                appId: entry.appId,
                launchId: entry.launchId,
                name: entry.name,
              ),
            ),
          )
        : const <String, int>{};
    final tintColor = dockTintColor(settings.tintColor, theme.kitAccent);
    final activeIds = <int>{
      for (final window in allWindows)
        if (window.active) window.id,
    };
    final labelChrome = KitStyle.of(context).chrome;
    final isTaskbar =
        _look.shape == DockShape.bar ||
        labelChrome.dockTerminology == KitDockTerminology.taskbar ||
        labelChrome.dockTerminology == KitDockTerminology.panel;
    final origin = widget.environment.output.logicalRect.topLeft;
    final effectiveScale = _effectiveScale;
    final needsWindowCollisionWatch =
        settings.visibility != DockVisibilityMode.always ||
        _look.defloatOnTouch;

    final viewport = LayoutBuilder(
      builder: (context, constraints) {
        _surfaceWidth = constraints.maxWidth;
        _surfaceHeight = constraints.maxHeight;
        final surfaceMain = _vertical ? _surfaceHeight : _surfaceWidth;
        final baseSpecs = _fitSpecs(
          surfaceMain,
          baseEntries,
          settings,
          minimized: minimizedWindows,
        );
        final restFrame = _layout(surfaceMain, baseSpecs, hover: 0);
        _publishMinimizeTargets(baseSpecs, restFrame, baseEntries);
        _saveRecentsOrder(settings, ready: !storedSettings.isLoading);

        // Collision uses the rectangle the dock would occupy at full reveal,
        // never the animated one, so a retracted dock still reports the space
        // it claims and a window parked there does not make it flap.
        final dockRect = DockAutoHide.visibleDockRect(
          output: _output,
          position: _position,
          // A bar holds its whole edge, wherever its icons end.
          extent: _look.shape == DockShape.bar ? surfaceMain : restFrame.extent,
          thickness: _capsuleHeight,
          inset: _edgeInset,
        );
        if (!needsWindowCollisionWatch) {
          _handleCollisionUpdate(
            wantsHidden: false,
            defloatTouch: false,
            ready: !storedSettings.isLoading,
          );
        }

        final animatedDock = AnimatedBuilder(
          animation: _animTick,
          builder: (context, _) {
            var entries = baseEntries;
            var specs = baseSpecs;
            if (_dragKey != null) {
              final displayPins = _settling
                  ? _settledDisplayPins
                  : (_dragTo >= 0 ? _displayPins(settings.pinned) : null);
              if (displayPins != null) {
                entries = _entries(
                  settings,
                  catalog,
                  windows,
                  displayPins,
                  recents,
                );
                specs = _specsFor(
                  entries,
                  settings,
                  minimized: minimizedWindows,
                );
              } else {
                final recentPreview = _applyRecentEntriesPreview(baseEntries);
                if (!identical(recentPreview, baseEntries)) {
                  entries = recentPreview;
                  specs = _specsFor(
                    entries,
                    settings,
                    minimized: minimizedWindows,
                  );
                }
              }
            }
            _builtEntries = entries;
            _builtSpecs = specs;
            _hasParts = specs.any((spec) => spec.kind == _SlotKind.part);

            final frame = _layout(
              surfaceMain,
              specs,
              hover: _hover,
            );
            _frame = frame;
            _syncAccessoryParting(specs, frame, settings, surfaceMain);
            final parting = _parting.computeFrameOffsets();
            final isBarSpread =
                _spreadFor(specs) != null &&
                frame.capsuleStart == 0 &&
                (frame.extent - surfaceMain).abs() < 0.5;
            final slotStep = DockAccessoryPartingMath.slotStepFor(
              iconSize: _iconSize,
              gap: _look.gap,
            );
            var extraCapsuleStartDelta = parting.capsuleStartDelta;
            var extraExtentDelta = parting.extentDelta;
            final combinedOffsets = List<double>.of(parting.offsets);
            if (_dragKey != null && _appDragCollapse > 0.001) {
              var dragSlot = -1;
              for (var i = 0; i < specs.length; i++) {
                if (specs[i].kind == _SlotKind.app &&
                    appIdentity(entries[specs[i].entry!].appId) == _dragKey) {
                  dragSlot = i;
                  break;
                }
              }
              if (dragSlot >= 0) {
                final collapse = DockAccessoryPartingMath.computeSlotCollapse(
                  slotCount: specs.length,
                  collapsedSlotIndex: dragSlot,
                  collapse: _appDragCollapse,
                  slotStep: slotStep,
                  isBarSpread: isBarSpread,
                );
                extraCapsuleStartDelta += collapse.capsuleStartDelta;
                extraExtentDelta += collapse.extentDelta;
                for (var i = 0; i < combinedOffsets.length; i++) {
                  combinedOffsets[i] += collapse.offsets[i];
                }
              }
            }
            if (_launcherPartOpen > 0.001 && !_anyInternalDrag) {
              final pinnedIndices = <int>[
                for (var i = 0; i < specs.length; i++)
                  if (specs[i].kind == _SlotKind.app &&
                      entries[specs[i].entry!].pinned)
                    i,
              ];
              final int leftBoundary;
              if (pinnedIndices.isNotEmpty) {
                leftBoundary = pinnedIndices.last + 1;
              } else {
                final firstApp = specs.indexWhere(
                  (s) => s.kind == _SlotKind.app,
                );
                if (firstApp >= 0) {
                  leftBoundary = firstApp;
                } else {
                  final leadDiv = specs.indexWhere(
                    (s) =>
                        s.kind == _SlotKind.divider &&
                        s.dividerKey == 'leading',
                  );
                  leftBoundary = leadDiv >= 0 ? leadDiv + 1 : 0;
                }
              }
              final leftPart = DockAccessoryPartingMath.computeLeftZoneParting(
                slotCount: specs.length,
                pinnedAppSlotIndices: pinnedIndices,
                virtualBoundarySlotIndex: leftBoundary,
                animatedInsertSlot: _launcherPartAnimatedSlot,
                openness: _launcherPartOpen,
                slotStep: slotStep,
                isBarSpread: isBarSpread,
              );
              extraCapsuleStartDelta += leftPart.capsuleStartDelta;
              extraExtentDelta += leftPart.extentDelta;
              for (var i = 0; i < combinedOffsets.length; i++) {
                combinedOffsets[i] += leftPart.offsets[i];
              }
            }
            _lastSlotOffsets = combinedOffsets;
            final capsuleExtent = frame.extent + extraExtentDelta;
            _capsuleStart = frame.capsuleStart + extraCapsuleStartDelta;
            _entrySlots = {
              for (var i = 0; i < specs.length; i++) ?specs[i].entry: i,
            };
            _labels = [
              for (var i = 0; i < specs.length; i++)
                _labelForSlot(
                  specs,
                  i,
                  entries,
                  launcherLabel,
                  chinese,
                  centerOffset: combinedOffsets[i],
                  isTaskbar: isTaskbar,
                  hoverPreviews: settings.hoverPreviews,
                  previewStyle: settings.previewStyle,
                ),
            ];
            final hideOffset =
                (1 - _reveal) * (_capsuleHeight + 14 + _edgeInset);
            _capsuleCross = _edgeInset - hideOffset;
            _capsuleFar = _capsuleCross + _capsuleHeight;
            _trashRect = _trashSlotRect(specs, frame, offsets: combinedOffsets);

            if (_dragKey != null) {
              final baseFrame = _layout(surfaceMain, baseSpecs, hover: 0);
              final pinCenters = [
                for (var i = 0; i < baseSpecs.length; i++)
                  if (baseSpecs[i].kind == _SlotKind.app &&
                      baseEntries[baseSpecs[i].entry!].pinned)
                    baseFrame.slots[i].center,
              ];
              final recentCenters = [
                for (var i = 0; i < baseSpecs.length; i++)
                  if (baseSpecs[i].kind == _SlotKind.app &&
                      !baseEntries[baseSpecs[i].entry!].pinned)
                    baseFrame.slots[i].center,
              ];
              double? recentsDividerCenter;
              for (var i = 0; i < baseSpecs.length; i++) {
                if (baseSpecs[i].kind == _SlotKind.divider &&
                    baseSpecs[i].dividerKey == 'pinned') {
                  recentsDividerCenter = baseFrame.slots[i].center;
                  break;
                }
              }
              if (recentsDividerCenter == null &&
                  pinCenters.isNotEmpty &&
                  recentCenters.isNotEmpty) {
                recentsDividerCenter =
                    (pinCenters.last + recentCenters.first) * 0.5;
              }
              // The last centre is where a new pin at the end would land, so a
              // running entry can be dropped after every existing pin.
              final firstApp = _firstAppCenter(baseFrame, baseSpecs);
              final appendCenter = pinCenters.isNotEmpty
                  ? pinCenters.last + _iconSize + _look.gap
                  : firstApp ??
                        baseFrame.capsuleStart + _look.endPadding + _halfIcon;
              _pinCenters = pinCenters;
              _recentCenters = recentCenters;
              _recentsDividerCenter = recentsDividerCenter;
              _appendCenter = appendCenter;
              _mergeDwellTargets = [
                for (var i = 0; i < specs.length; i++)
                  if (specs[i].kind == _SlotKind.app &&
                      entries[specs[i].entry!].pinned &&
                      appIdentity(entries[specs[i].entry!].appId) != _dragKey)
                    (
                      id: appIdentity(entries[specs[i].entry!].appId),
                      center: frame.slots[i].center,
                      half: frame.slots[i].half,
                      isGroup: false,
                    )
                  else if (specs[i].kind == _SlotKind.appGroup &&
                      specs[i].appGroup != null)
                    (
                      id: specs[i].appGroup!.id,
                      center: frame.slots[i].center,
                      half: frame.slots[i].half,
                      isGroup: true,
                    ),
              ];
              if (!_settling) _refreshDragTarget();
            }

            final labelIndex = _labelShown ? _indexForKey(_labelKey) : null;
            final label = labelIndex == null ? null : _labels[labelIndex];
            final labelSlot =
                labelIndex == null ? null : frame.slots[labelIndex];
            final labelLift = labelSlot == null
                ? 0.0
                : (labelSlot.scale - 1.0) * _iconSize * _settings.liftRatio;
            final touchLabelClear = DockTouchMath.labelClearOffset(
              touchActive: _touchScrubbing,
              iconSize: _iconSize,
            );
            final bubble = label == null
                ? null
                : _DockLabelBubble(
                    text: label.name,
                    iconSize: _iconSize * (labelSlot?.scale ?? 1.0),
                    // A caption over a bright wallpaper needs a solid ground; the
                    // panel's own translucency leaves the text fighting whatever
                    // is behind it.
                    background: theme
                        .panelColor(colors.surfaceContainer)
                        .withValues(alpha: 0.94),
                    border: colors.hairline,
                    foreground: colors.textPrimary,
                    horizontal: _vertical,
                    tailLeading:
                        _position == DockPosition.left ||
                        _position == DockPosition.top,
                    shape: _fit.label,
                    fontSize: _fit.labelFontSize,
                    weight: _fit.labelWeight,
                  );
            final nameLabel = bubble == null
                ? null
                : switch (_position) {
                    DockPosition.bottom => Positioned(
                      left: (label!.center - 110).clamp(
                        12.0,
                        math.max(12.0, _surfaceWidth - 232.0),
                      ),
                      bottom:
                          _capsuleCross +
                          _look.padding +
                          (labelSlot?.half ?? _halfIcon) * 2 +
                          labelLift +
                          touchLabelClear +
                          _fit.labelGap,
                      width: 220,
                      child: IgnorePointer(child: Center(child: bubble)),
                    ),
                    DockPosition.top => Positioned(
                      left: (label!.center - 110).clamp(
                        12.0,
                        math.max(12.0, _surfaceWidth - 232.0),
                      ),
                      top:
                          _capsuleCross +
                          _look.padding +
                          (labelSlot?.half ?? _halfIcon) * 2 +
                          labelLift +
                          touchLabelClear +
                          _fit.labelGap,
                      width: 220,
                      child: IgnorePointer(child: Center(child: bubble)),
                    ),
                    DockPosition.left => Positioned(
                      left: _capsuleFar + _fit.labelGap + 4 + touchLabelClear,
                      top: (label!.center - 14).clamp(
                        8.0,
                        math.max(8.0, _surfaceHeight - 36.0),
                      ),
                      width: 220,
                      child: IgnorePointer(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: bubble,
                        ),
                      ),
                    ),
                    DockPosition.right => Positioned(
                      right: _capsuleFar + _fit.labelGap + 4 + touchLabelClear,
                      top: (label!.center - 14).clamp(
                        8.0,
                        math.max(8.0, _surfaceHeight - 36.0),
                      ),
                      width: 220,
                      child: IgnorePointer(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: bubble,
                        ),
                      ),
                    ),
                  };

            _DockEntry? dragEntry;
            for (final entry in entries) {
              if (appIdentity(entry.appId) == _dragKey) {
                dragEntry = entry;
                break;
              }
            }
            final willRemove = !_settling && _dragWillRemoveCurrent();

            return OverlayPortal.overlayChildLayoutBuilder(
              controller: _menuPortal,
              overlayChildBuilder: (context, layout) => _menuOpen
                  ? _buildDockMenu(context, layout)
                  : const SizedBox.shrink(),
              child: Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  // A bar lies along the whole edge, so its plate is drawn behind
                  // the capsule at the surface's full length; the capsule keeps
                  // its own extent and everything in it stays where it was.
                  if (_look.shape == DockShape.bar)
                    _placeInSurface(
                      main: _look.defloatOnTouch ? _effectiveEdgeMargin : 0,
                      cross: _capsuleCross,
                      mainExtent: _look.defloatOnTouch
                          ? math.max(
                              0.0,
                              surfaceMain - _effectiveEdgeMargin * 2,
                            )
                          : surfaceMain,
                      crossExtent: _capsuleHeight,
                      child: IgnorePointer(
                        child: _capsuleSurface(context, theme),
                      ),
                    ),
                  if (_position == DockPosition.bottom)
                    _placeInSurface(
                      main: _capsuleStart,
                      cross: 0,
                      mainExtent: capsuleExtent,
                      crossExtent: _revealTarget > 0.5
                          ? _edgeInset + _capsuleHeight
                          : 0,
                      child: ShellInputRegion(
                        debugLabel: 'Dock bottom hover',
                        active: _revealTarget > 0.5,
                        child: MouseRegion(
                          opaque: false,
                          hitTestBehavior: HitTestBehavior.translucent,
                          onEnter: _onBottomHover,
                          onHover: _onBottomHover,
                          onExit: _onBottomExit,
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  _placeInSurface(
                    main: _capsuleStart,
                    cross: _capsuleCross,
                    mainExtent: capsuleExtent,
                    crossExtent: _capsuleHeight,
                    child: ShellInputRegion(
                      debugLabel: 'Dock capsule',
                      active: _reveal > 0.5,
                      child: MouseRegion(
                        onEnter: _onHover,
                        onHover: _onHover,
                        onExit: _onExit,
                        child: FocusScope(
                          onKeyEvent: (node, event) {
                            if (event is! KeyDownEvent) {
                              return KeyEventResult.ignored;
                            }
                            final key = event.logicalKey;
                            if ((!_vertical &&
                                    key == LogicalKeyboardKey.arrowRight) ||
                                (_vertical &&
                                    key == LogicalKeyboardKey.arrowDown)) {
                              node.nextFocus();
                              return KeyEventResult.handled;
                            }
                            if ((!_vertical &&
                                    key == LogicalKeyboardKey.arrowLeft) ||
                                (_vertical &&
                                    key == LogicalKeyboardKey.arrowUp)) {
                              node.previousFocus();
                              return KeyEventResult.handled;
                            }
                            return KeyEventResult.ignored;
                          },
                          child: Listener(
                            onPointerSignal: _onCapsuleScroll,
                            onPointerDown: _onCapsuleTouchDown,
                            onPointerMove: _onCapsuleTouchMove,
                            onPointerUp: _onCapsuleTouchEnd,
                            onPointerCancel: _onCapsuleTouchEnd,
                            child: DockIconStyleScope(
                              mode: dockIconModeNow(settings),
                              opacity: settings.iconOpacity,
                              accent: tintColor,
                              child: DockCrossSurfaceDropHost(
                                surfaceId: widget.surfaceId,
                                monitorId: widget.monitorId,
                                outputName: environment.output.name,
                                borderRadius: BorderRadius.circular(
                                  _effectiveCorner,
                                ),
                                onLauncherHover: _onLauncherCrossHover,
                                onLauncherDrop: _onLauncherCrossDrop,
                                child: DockAccessoryPartingHost(
                                  controller: _parting,
                                  vertical: _vertical,
                                  capsuleCross: _capsuleHeight,
                                  zh: chinese,
                                  onExitCapsule: _onPartingCapsuleExit,
                                  onExternalDesktopHover:
                                      _onExternalDesktopHover,
                                  onExternalDesktopDrop: _onExternalDesktopDrop,
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      Positioned.fill(
                                        child: _DockSurfaceGestureWrapper(
                                          gestures: settings
                                              .effectivePlateGesturesForChrome(
                                                KitStyle.of(context).chrome,
                                              ),
                                          monitorId: widget.monitorId,
                                          onOpenDockMenuAtPosition: (local) =>
                                              _openDockMenu(
                                                _capsuleStart +
                                                    (_vertical ? local.dy : local.dx),
                                              ),
                                          fallbackTap:
                                              settings.emptyClickAction ==
                                                  DockEmptyClickAction.none
                                              ? null
                                              : _onEmptyTap,
                                          fallbackDoubleTap:
                                              settings.emptyDoubleClickAction ==
                                                  DockEmptyClickAction.none
                                              ? null
                                              : _onEmptyDoubleTap,
                                          child: _look.shape == DockShape.bar
                                              ? const SizedBox.expand()
                                              : _capsuleSurface(context, theme),
                                        ),
                                      ),
                                      for (var i = 0; i < specs.length; i++)
                                        if (_slotChild(
                                              context,
                                              spec: specs[i],
                                              slot: frame.slots[i],
                                              slotIndex: i,
                                              mainOffset: combinedOffsets[i],
                                              entries: entries,
                                              badges: badges,
                                              launcherEntries: launcherEntries,
                                              attentionAppIds: attentionAppIds,
                                              audio: audio,
                                              dragging: _dragKey != null,
                                              launcherLabel: launcherLabel,
                                              settings: settings,
                                              tintColor: tintColor,
                                              chinese: chinese,
                                              outputs: outputs,
                                              workspaceByWindowId:
                                                  workspaceByWindowId,
                                            )
                                            case final Widget child)
                                          child,
                                    ],
                                  ),
                                ),
                            ),
                          ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (dragEntry != null)
                    Positioned(
                      left: _dragLocalX - _iconSize * 0.55,
                      top: _dragLocalY - _iconSize * 0.55,
                      width: _iconSize * 1.1,
                      height: _iconSize * 1.1,
                      child: IgnorePointer(
                        // The dragged source lifts off the dock: it grows slightly
                        // and turns translucent while held, as in the reference.
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0.0, end: 1.0),
                          duration: KitMotion.duration(context, KitMotion.fade),
                          curve: KitMotion.outCubic,
                          builder: (context, t, child) => Transform.scale(
                            scale: 1 + 0.10 * t,
                            child: Opacity(
                              opacity: 1 - 0.12 * t,
                              child: child,
                            ),
                          ),
                          child: DockIcon(
                            mode: dockIconModeNow(settings),
                            opacity: settings.iconOpacity,
                            accent: tintColor,
                            child: widget.services.buildApplicationIcon(
                              context,
                              dragEntry.appId,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (dragEntry != null && willRemove)
                    // Authentic macOS frosted "Remove" pill when pulling an
                    // icon out of the Dock to unpin it.
                    Positioned(
                      left: (_dragLocalX - 60).clamp(
                        8.0,
                        math.max(8.0, _surfaceWidth - 128.0),
                      ),
                      top: _vertical
                          ? (_dragLocalY + _iconSize * 0.75).clamp(
                              8.0,
                              math.max(8.0, _surfaceHeight - 48.0),
                            )
                          : (_dragLocalY - _iconSize * 1.15).clamp(
                              8.0,
                              math.max(8.0, _surfaceHeight - 48.0),
                            ),
                      width: 120,
                      child: IgnorePointer(
                        child: Center(
                          child: _DockLabelBubble(
                            text: kitTr(context, 'Remove'),
                            iconSize: _iconSize,
                            background: theme
                                .panelColor(colors.surfaceContainer)
                                .withValues(alpha: 0.94),
                            border: colors.hairline,
                            foreground: colors.textPrimary,
                            horizontal: _vertical,
                            tailLeading: _position == DockPosition.left,
                            shape: _fit.label,
                            fontSize: _fit.labelFontSize,
                            weight: _fit.labelWeight,
                          ),
                        ),
                      ),
                    ),
                  if (_accDragSpec != null)
                    Positioned(
                      left: _accDragLocalX - _iconSize * 0.55,
                      top: _accDragLocalY - _iconSize * 0.55,
                      width: _iconSize * 1.1,
                      height: _iconSize * 1.1,
                      child: IgnorePointer(
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0.0, end: 1.0),
                          duration: KitMotion.duration(context, KitMotion.fade),
                          curve: KitMotion.outCubic,
                          builder: (context, t, child) => Transform.scale(
                            scale: 1 + 0.08 * t,
                            child: Opacity(
                              opacity: 1 - 0.10 * t,
                              child: child,
                            ),
                          ),
                          child: Center(
                            child: DockIcon(
                              mode: dockIconModeNow(settings),
                              opacity: settings.iconOpacity,
                              accent: tintColor,
                              child: switch (_accDragSpec!.kind) {
                                _SlotKind.folder
                                    when _accDragSpec!.folder != null =>
                                  DockFolderDragArtwork(
                                    folder: _accDragSpec!.folder!,
                                    size: _iconSize,
                                    appearance: settings.appearance,
                                    showHiddenFiles:
                                        settings.folderShowHiddenFiles,
                                  ),
                                _SlotKind.file
                                    when _accDragSpec!.file != null =>
                                  DockFileDragArtwork(
                                    file: _accDragSpec!.file!,
                                    size: _iconSize,
                                    appearance: settings.appearance,
                                  ),
                                _SlotKind.shortcut
                                    when _accDragSpec!.shortcut != null =>
                                  DockShortcutDragArtwork(
                                    shortcut: _accDragSpec!.shortcut!,
                                    size: _iconSize,
                                  ),
                                _ => const SizedBox.shrink(),
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (_accDragSpec != null && _accDragOutside && !_accSettling)
                    Positioned(
                      left: (_accDragLocalX - 60).clamp(
                        8.0,
                        math.max(8.0, _surfaceWidth - 128.0),
                      ),
                      top: _vertical
                          ? (_accDragLocalY + _iconSize * 0.75).clamp(
                              8.0,
                              math.max(8.0, _surfaceHeight - 48.0),
                            )
                          : (_accDragLocalY - _iconSize * 1.15).clamp(
                              8.0,
                              math.max(8.0, _surfaceHeight - 48.0),
                            ),
                      width: 120,
                      child: IgnorePointer(
                        child: Center(
                          child: _DockLabelBubble(
                            text: kitTr(context, 'Remove'),
                            iconSize: _iconSize,
                            background: theme
                                .panelColor(colors.surfaceContainer)
                                .withValues(alpha: 0.94),
                            border: colors.hairline,
                            foreground: colors.textPrimary,
                            horizontal: _vertical,
                            tailLeading: _position == DockPosition.left,
                            shape: _fit.label,
                            fontSize: _fit.labelFontSize,
                            weight: _fit.labelWeight,
                          ),
                        ),
                      ),
                    ),
                  ?nameLabel,
                  if (settings.revealIndicator && _reveal < 0.5)
                    _placeInSurface(
                      main: 0,
                      cross: _position == DockPosition.bottom ? 0.0 : _reserved,
                      mainExtent: surfaceMain,
                      crossExtent: 8,
                      child: IgnorePointer(child: _revealHandle(theme)),
                    ),
                  () {
                    final bottomDock = _position == DockPosition.bottom;
                    final activeTouch = touchInput.value;
                    final touchWake =
                        settings.touchEdgeSwipeReveal &&
                        activeTouch &&
                        _reveal <= 0.5;
                    final edgeCross = bottomDock ? 0.0 : _reserved;
                    final edgeExtent = bottomDock
                        ? retractedEdgeStripExtent(
                            position: _position,
                            reserved: 0,
                            shellScale: effectiveScale,
                            touchEdgeSwipeReveal: settings.touchEdgeSwipeReveal,
                            touchHitSlop: settings.touchHitSlop,
                            activeTouchInput: touchWake,
                          )
                        : (_reveal > 0.5
                              ? math.max(
                                  _reserved > 0 ? 10.0 : 4.0,
                                  _capsuleCross - _reserved + 2.0,
                                )
                              : retractedEdgeStripExtent(
                                  position: _position,
                                  reserved: _reserved,
                                  shellScale: effectiveScale,
                                  touchEdgeSwipeReveal:
                                      settings.touchEdgeSwipeReveal,
                                  touchHitSlop: settings.touchHitSlop,
                                  activeTouchInput: activeTouch,
                                ));
                    final translucentBottom = bottomDock && !touchWake;
                    final edgeBehavior = translucentBottom
                        ? HitTestBehavior.translucent
                        : HitTestBehavior.opaque;
                    return _placeInSurface(
                      main: 0,
                      cross: edgeCross,
                      mainExtent: surfaceMain,
                      crossExtent: edgeExtent,
                      child: ShellInputRegion(
                        debugLabel: 'Dock reveal edge',
                        child: MouseRegion(
                          // Keep the final pixel translucent on bottom docks so
                          // `Dock bottom hover` below continues receiving hover
                          // events and maintains wave magnification to the edge.
                          opaque: !translucentBottom,
                          hitTestBehavior: edgeBehavior,
                          onEnter: _onEdgeEnter,
                          onExit: _onEdgeExit,
                          child: Listener(
                            behavior: edgeBehavior,
                            onPointerDown: _tapEdge,
                            onPointerMove: _onEdgePointerMove,
                            onPointerUp: _onEdgePointerEnd,
                            onPointerCancel: _onEdgePointerEnd,
                            child: translucentBottom
                                ? const SizedBox.expand()
                                : const ColoredBox(color: Color(0x01000000)),
                          ),
                        ),
                      ),
                    );
                  }(),
                ],
              ),
            );
          },
        );

        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            animatedDock,
            if (needsWindowCollisionWatch)
              Positioned(
                width: 0,
                height: 0,
                child: _DockCollisionObserver(
                  dockRect: dockRect,
                  position: _position,
                  edgeMargin:
                      settings.floatingMarginOverride ?? _look.edgeMargin,
                  autoHideEdgeDepth: settings.autoHideEdgeDepth,
                  origin: origin,
                  effectiveScale: effectiveScale,
                  monitorId: widget.monitorId,
                  workspaceId: environment.workspaceId,
                  outputScale:
                      environment.output.scale / environment.shellScale,
                  outputWidth: environment.screenRect.width,
                  desktopVisible: environment.desktopVisible,
                  hideScope: settings.hideScope,
                  visibility: settings.visibility,
                  defloatOnTouch: _look.defloatOnTouch,
                  activeIds: activeIds,
                  previousConflict: () => _conflict,
                  previousDefloatConflict: () => _floatTarget < 0.5,
                  ready: !storedSettings.isLoading,
                  onChanged: _handleCollisionUpdate,
                ),
              ),
          ],
        );
      },
    );
    return viewport;
  }
}
