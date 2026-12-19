part of 'dock_container.dart';

/// Surface placement, capsule chrome, and label helpers for [_DockContainerState].
extension _DockContainerSurface on _DockContainerState {
  Widget _revealHandle(ShellThemeData theme) => buildDockRevealHandle(
    theme: theme,
    position: _position,
    vertical: _vertical,
    iconSize: _iconSize,
  );

  Widget _placeInSurface({
    required double main,
    required double cross,
    required double mainExtent,
    required double crossExtent,
    required Widget child,
  }) => placeInDockSurface(
    position: _position,
    main: main,
    cross: cross,
    mainExtent: mainExtent,
    crossExtent: crossExtent,
    child: child,
  );

  Rect? _trashSlotRect(
    List<_SlotSpec> specs,
    DockLayoutFrame frame, {
    List<double> offsets = const <double>[],
  }) {
    for (var i = 0; i < specs.length; i++) {
      if (specs[i].kind != _SlotKind.trash) continue;
      final base = frame.slots[i];
      final shift = i < offsets.length ? offsets[i] : 0.0;
      final shifted = shift == 0.0
          ? base
          : DockSlotLayout(
              restCenter: base.restCenter,
              center: base.center + shift,
              restHalf: base.restHalf,
              half: base.half,
              scale: base.scale,
            );
      return computeDockTrashSlotRect(
        position: _position,
        output: _output,
        surfaceHeight: _surfaceHeight,
        capsuleCross: _capsuleCross,
        padding: _look.padding,
        slot: shifted,
      );
    }
    return null;
  }

  void _publishMinimizeTargets(
    List<_SlotSpec> specs,
    DockLayoutFrame frame,
    List<_DockEntry> entries,
  ) {
    final edge = switch (_position) {
      DockPosition.bottom => GenieDockEdge.bottom,
      DockPosition.top => GenieDockEdge.top,
      DockPosition.left => GenieDockEdge.left,
      DockPosition.right => GenieDockEdge.right,
    };
    final appRects = <String, GenieRect>{};
    final minRects = <int, GenieRect>{};
    GenieRect? trashRect;
    GenieRect? lastSlotRect;
    for (var i = 0; i < specs.length && i < frame.slots.length; i++) {
      final spec = specs[i];
      final r = computeDockTrashSlotRect(
        position: _position,
        output: _output,
        surfaceHeight: _surfaceHeight,
        capsuleCross: _capsuleCross,
        padding: _look.padding,
        slot: frame.slots[i],
      );
      final gr = GenieRect(r.left, r.top, r.width, r.height);
      lastSlotRect = gr;
      if (spec.kind == _SlotKind.app &&
          spec.entry != null &&
          spec.entry! < entries.length) {
        final appId = entries[spec.entry!].appId.trim().toLowerCase();
        if (appId.isNotEmpty) appRects[appId] = gr;
      } else if (spec.kind == _SlotKind.minimized &&
          spec.minimizedWindow != null) {
        minRects[spec.minimizedWindow!.id] = gr;
      } else if (spec.kind == _SlotKind.trash) {
        trashRect = gr;
      }
    }
    final fallback =
        trashRect != null
            ? GenieRect(
                _position == DockPosition.bottom || _position == DockPosition.top
                    ? math.max(_output.left + 8, trashRect.left - _iconSize * 0.9)
                    : trashRect.left,
                _position == DockPosition.left || _position == DockPosition.right
                    ? math.max(_output.top + 8, trashRect.top - _iconSize * 0.9)
                    : trashRect.top,
                trashRect.width,
                trashRect.height,
              )
            : (lastSlotRect ??
                  GenieRect(
                    _output.left + _output.width * 0.65,
                    _output.bottom - _iconSize - 12,
                    _iconSize,
                    _iconSize,
                  ));
    DockMinimizeBridge.publishTargets(
      DockMinimizeMonitorTargets(
        monitorId: widget.monitorId,
        edge: edge,
        fallbackRect: fallback,
        appRects: appRects,
        minimizedWindowRects: minRects,
      ),
    );
  }

  void _syncAccessoryParting(
    List<_SlotSpec> specs,
    DockLayoutFrame frame,
    DockSettings settings,
    double surfaceMain,
  ) {
    final accIndices = <int>[];
    final accKeys = <String>[];
    final folderSlots = <int, ({String path, String label})>{};
    for (var i = 0; i < specs.length; i++) {
      final spec = specs[i];
      if (spec.kind == _SlotKind.folder && spec.folder != null) {
        accIndices.add(i);
        accKeys.add(DockAccessoryKey.folderKey(spec.folder!.path));
        folderSlots[i] = (path: spec.folder!.path, label: spec.folder!.label);
      } else if (spec.kind == _SlotKind.file && spec.file != null) {
        accIndices.add(i);
        accKeys.add(DockAccessoryKey.fileKey(spec.file!.path));
      } else if (spec.kind == _SlotKind.shortcut && spec.shortcut != null) {
        accIndices.add(i);
        accKeys.add(DockAccessoryKey.shortcutKey(spec.shortcut!.id));
      }
    }
    final extrasLeading =
        settings.zones.leads(DockPart.stacks) ??
        (settings.extrasSide == DockSide.left);
    final isBarSpread =
        _spreadFor(specs) != null &&
        frame.capsuleStart == 0 &&
        (frame.extent - surfaceMain).abs() < 0.5;
    final virtualBoundary = _virtualAccessoryBoundary(specs, extrasLeading);
    final dividerBeforeBoundary =
        virtualBoundary > 0 &&
        virtualBoundary <= specs.length &&
        specs[virtualBoundary - 1].kind == _SlotKind.divider;
    _parting.syncFrame(
      frame: frame,
      accessorySlotIndices: accIndices,
      accessoryKeys: accKeys,
      folderSlots: folderSlots,
      virtualBoundarySlotIndex: virtualBoundary,
      dividerBeforeBoundary: dividerBeforeBoundary,
      slotStep: DockAccessoryPartingMath.slotStepFor(
        iconSize: _iconSize,
        gap: _look.gap,
      ),
      isBarSpread: isBarSpread,
      extrasLeading: extrasLeading,
    );
  }

  int _virtualAccessoryBoundary(List<_SlotSpec> specs, bool extrasLeading) {
    if (!extrasLeading) {
      for (var i = 0; i < specs.length; i++) {
        final s = specs[i];
        if ((s.kind == _SlotKind.divider && s.dividerKey == 'minimized') ||
            s.kind == _SlotKind.minimized ||
            s.kind == _SlotKind.trash) {
          return i;
        }
      }
      return specs.length;
    }
    for (var i = 0; i < specs.length; i++) {
      final s = specs[i];
      if (s.kind == _SlotKind.trash ||
          (s.kind == _SlotKind.divider && s.dividerKey == 'leading')) {
        return i;
      }
    }
    return 0;
  }

  double? _firstAppCenter(DockLayoutFrame frame, List<_SlotSpec> specs) {
    for (var i = 0; i < specs.length; i++) {
      if (specs[i].kind == _SlotKind.app) return frame.slots[i].center;
    }
    return null;
  }

  int? _indexForKey(String? key) {
    if (key == null) return null;
    for (var i = 0; i < _labels.length; i++) {
      if (_labels[i]?.key == key) return i;
    }
    return null;
  }

  Color _partInk(BuildContext context, ShellThemeData theme) =>
      computeDockPartInk(
        context: context,
        theme: theme,
        look: _look,
        chosen: _chosenLook,
        backdrop: _liveBackdrop ?? _backdrop,
        lightInk: DockInk.lightInk,
      );

  Widget _capsuleSurface(BuildContext context, ShellThemeData theme) {
    final surface = buildDockCapsuleSurface(
      context: context,
      theme: theme,
      look: _look,
      chosen: _chosenLook,
      effectiveCorner: _effectiveCorner,
      customCorners: _customCorners,
      surfaceId: widget.surfaceId,
      surfaceMaterial: _resolvedMaterial,
      backdropBusyness: _liveBackdropBusyness,
      shadowPainter: (corner) => _CapsuleShadowPainter(
        radius: corner,
        color: theme.colors.shadow,
        strength: _look.shadow * _reveal.clamp(0.0, 1.0),
      ),
    );
    final shouldSample =
        _reveal > 0.05 &&
        _resolvedMaterial != ShellSurfaceMaterial.solid &&
        _resolvedMaterial != ShellSurfaceMaterial.frameless;
    if (!shouldSample) return surface;
    return BackdropSampler(
      columns: _vertical ? 1 : 4,
      rows: _vertical ? 4 : 1,
      interval: const Duration(milliseconds: 150),
      child: surface,
      builder: (_, sample, child) {
        _onDockBackdropSample(sample);
        return child!;
      },
    );
  }

  /// Half width of a divider's hit area. Slots sit 8 px apart, so the handle
  /// never reaches into an icon's own region.
  double get _dividerReach =>
      math.max(6.0, _fit.dividerSpan * _spacing / 2) + _settings.touchHitSlop;

  Widget _dividerHandle(Color color, {required double surfaceMain}) =>
      buildDockDividerHandle(
        position: _position,
        color: color,
        gestures: _settings.effectiveDividerGestures(),
        monitorId: widget.monitorId,
        locked: _settings.lockItems,
        onOpenMenu: () => _openDockMenu(surfaceMain),
        onStartResize: () {
          _resizing = true;
          _dragIconSize = _iconSize;
        },
        onResizeDelta: (delta) {
          if (_resizing) _resizeFromDivider(delta);
        },
        onCommitResize: _commitIconSize,
      );

  /// A divider drag away from the screen edge grows the icons, the way the
  /// Dock's own separator resizes it.
  void _resizeFromDivider(Offset delta) {
    final step = switch (_position) {
      DockPosition.bottom => -delta.dy,
      DockPosition.top => delta.dy,
      DockPosition.left => delta.dx,
      DockPosition.right => -delta.dx,
    };
    // Whole pixels: a sub-pixel drag would otherwise rebuild the dock and
    // resize every icon texture on every pointer event.
    final next = DockSettings.clampIconSize((_iconSize + step).roundToDouble());
    if (next == _iconSize) return;
    _refreshState(() => _dragIconSize = next);
  }

  void _commitIconSize() {
    _resizing = false;
    final size = _dragIconSize;
    if (size == null) return;
    unawaited(
      setDockInstanceIconSize(
        ref,
        widget.surfaceId,
        size,
        surface: widget.surface,
      ),
    );
  }

  Widget? _slotChild(
    BuildContext context, {
    required _SlotSpec spec,
    required DockSlotLayout slot,
    required int slotIndex,
    double mainOffset = 0.0,
    required List<_DockEntry> entries,
    required Map<String, int> badges,
    required Map<String, LauncherEntry> launcherEntries,
    required Set<String> attentionAppIds,
    required String audio,
    required bool dragging,
    required String launcherLabel,
    required DockSettings settings,
    required Color tintColor,
    required bool chinese,
    required List<({int monitorId, String name})> outputs,
    required Map<int, int> workspaceByWindowId,
  }) {
    final main = slot.center + mainOffset - _capsuleStart - slot.half;
    final extent = slot.half * 2;
    final lift = (slot.scale - 1.0) * _iconSize * settings.liftRatio;
    final isCollapsing =
        _appDragCollapse > 0.001 || _appDragCollapseTarget > 0.5;
    // Neighbours ease into their new slot while an icon is being dragged,
    // matching the reorder animation in the reference docks. During active
    // pull-out collapse (`_appDragCollapse`), `mainOffset` already animates
    // smoothly per frame in lockstep with the capsule width, so disable nested
    // `AnimatedPositioned` lag to prevent icons colliding with dividers.
    final shuffle = dragging && !isCollapsing
        ? KitMotion.duration(context, KitMotion.enter)
        : Duration.zero;
    // A liquid look lets a neighbour run a hair past its new slot and come
    // back; the other eases straight into it.
    final shuffleCurve = KitMotion.settleCurve(context);
    Widget slotAt({
      required double cross,
      required double mainExtent,
      required double crossExtent,
      required Widget child,
      Key? key,
    }) => buildDockAnimatedSlot(
      key: key,
      position: _position,
      duration: shuffle,
      curve: shuffleCurve,
      main: main,
      cross: cross,
      mainExtent: mainExtent,
      crossExtent: crossExtent,
      child: child,
    );

    // The plate behind an item reaches halfway into the gap along the row,
    // and across it either the whole plate, for a dock that keeps the cell
    // of the application in front lit, or as far as the marker leaves room.
    final markerOffset = _look.padding - _fit.markerInset * _spacing;
    final plateCross = _fit.activePlate
        ? _look.padding
        : math.max(
            0.0,
            math.min(_look.gap / 2, markerOffset - _fit.markerSize / 2 - 1),
          );
    Widget cell(Widget child, {bool active = false}) => DockCell(
      hover: _fit.highlight && !dragging,
      active: _fit.activePlate && active,
      outline: _fit.highlightOutline,
      main: _look.gap / 2,
      cross: plateCross,
      vertical: _vertical,
      child: child,
    );

    Widget editWrap(DockEditSlotKind kind, String id, Widget w, {bool merge = false}) =>
        wrapDockSlotForEditAndMerge(
          context: context,
          ref: ref,
          slotKey: _editSlotKey('${kind.name}:$id'),
          surfaceId: widget.surfaceId,
          dockPosition: _position,
          hostExtent: _edgeInset + _capsuleHeight,
          monitorId: widget.monitorId,
          kind: kind,
          itemId: id,
          mergeActive: merge,
          child: w,
        );

    switch (spec.kind) {
      case _SlotKind.divider:
        // The line's length is a share of the plate, and it sits in the
        // middle of it.
        final line = _capsuleHeight * _fit.dividerLength;
        final inset = (_capsuleHeight - line) / 2;
        final dividerTheme = context.shellTheme;
        final dividerAlpha = _fit.dividerAlphaFor(
          dark: dividerTheme.brightness == Brightness.dark,
        );
        final handle = _dividerHandle(
          dividerAlpha == null
              ? dividerTheme.colors.hairline
              : dividerTheme.colors.textPrimary.withValues(
                  alpha: dividerAlpha,
                ),
          surfaceMain: slot.center,
        );
        return buildDockDividerSlot(
          position: _position,
          key: ValueKey('dock-divider-${spec.dividerKey ?? 'default'}'),
          main: main,
          half: slot.half,
          dividerReach: _dividerReach,
          inset: inset,
          line: line,
          handle: handle,
          duration: shuffle,
          curve: shuffleCurve,
        );
      case _SlotKind.spacer:
        return slotAt(
          key: ValueKey('dock-spacer-${spec.dividerKey ?? 'default'}'),
          cross: _look.padding,
          mainExtent: extent,
          crossExtent: _iconSize,
          child: const SizedBox.shrink(),
        );
      case _SlotKind.part:
        final id = spec.partId;
        if (id == null) return null;
        final theme = context.shellTheme;
        final partCross = _look.shape == DockShape.bar
            ? math.max(_iconSize, _capsuleHeight - 6)
            : _iconSize;
        final partInset = _look.shape == DockShape.bar
            ? (_capsuleHeight - partCross) / 2
            : _look.padding;
        return slotAt(
          key: ValueKey('dock-part-$id'),
          cross: partInset,
          mainExtent: extent,
          crossExtent: partCross,
          child: DockEmbeddedWidgetChip(
            surfaceId: widget.surfaceId,
            widgetId: id,
            vertical: _vertical,
            crossExtent: partCross,
            dockPosition: _position,
            monitorId: widget.monitorId,
            onExtent: (value) => _measuredPart(id, value),
            part: KitPartContext(
              edge: _kitEdge,
              axis: _vertical ? Axis.vertical : Axis.horizontal,
              crossExtent: partCross,
              ink: _partInk(context, theme),
              density: KitDensity.tile,
              host: KitHostKind.dock,
              hostExtent: _edgeInset + _capsuleHeight,
              siblings: _settings.zones.parts.toList(growable: false),
              monitorId: widget.monitorId,
              services: widget.services,
              environment: widget.environment,
            ),
          ),
        );
      case _SlotKind.launcher:
        return slotAt(
          key: const ValueKey('dock-launcher'),
          cross: _look.padding,
          mainExtent: extent,
          crossExtent: extent,
          child: editWrap(
            DockEditSlotKind.launcher,
            'launcher',
            cell(_LauncherItem(
            size: extent,
            lift: lift,
            position: _position,
            appearance: _settings.appearance,
            label: launcherLabel,
            onTap: () => toggleDockLauncherOrSurface(widget.services),
              onOpenMenu: () {
                final anchorX = _vertical ? null : slot.center;
                if (!toggleDockLauncherContextMenu(anchorX: anchorX)) {
                  _openDockMenu(slot.center, launcher: true);
                }
              },
            )),
          ),
        );
      case _SlotKind.folder:
        final folder = spec.folder;
        if (folder == null) return null;
        final folderKey = DockAccessoryKey.folderKey(folder.path);
        final triggers = _parting.folderTriggersFor(folder.path);
        return slotAt(
          key: ValueKey('dock-folder-${folder.path}'),
          cross: _look.padding,
          mainExtent: extent,
          crossExtent: extent,
          child: editWrap(
            DockEditSlotKind.folder,
            folder.path,
            DockAccessoryDragHandle(
              enabled: !settings.lockItems,
              isSource: _accDragKey == folderKey,
              touchLongPressMs: settings.touchLongPressMs,
              onDragStart: (pt) => _startAccDrag(spec, slotIndex, folderKey, pt),
              onDragUpdate: _updateAccDrag,
              onDragEnd: _endAccDrag,
              onDragCancel: _cancelAccDrag,
              child: DockFolderDropTarget(
                folder: folder,
                zh: chinese,
                vertical: _vertical,
                handleOwnDropTarget: false,
                externalHoveredOverride: _parting.isFolderExternalHovered(
                  folder.path,
                ),
                child: cell(DockFolderItem(
                  folder: folder,
                  size: extent,
                  lift: lift,
                  position: _position,
                  zh: chinese,
                  onRemove: () => unawaited(
                    ref.read(dockSettingsProvider.notifier).removeFolder(folder.path),
                  ),
                  onOverlayChanged: _setOverlayHold,
                  monitorBounds: _overlayOutput,
                  workArea: _overlayWorkArea,
                  appearance: _settings.appearance,
                  onOpenSettings: _openSettings,
                  onSetView: (view) => unawaited(
                    ref
                        .read(dockSettingsProvider.notifier)
                        .setFolderView(folder.path, view),
                  ),
                  onSetSort: (sort) => unawaited(
                    ref
                        .read(dockSettingsProvider.notifier)
                        .setFolderSort(folder.path, sort),
                  ),
                  onSetStacked: (stacked) => unawaited(
                    ref
                        .read(dockSettingsProvider.notifier)
                        .setFolderStacked(folder.path, stacked),
                  ),
                  onReorder: (order) => unawaited(
                    ref
                        .read(dockSettingsProvider.notifier)
                        .setFolderOrder(folder.path, order),
                  ),
                  trashRect: _trashRect,
                  touchLongPressMs: settings.touchLongPressMs,
                  touchHitSlop: settings.touchHitSlop,
                  touchEdgeSwipeThreshold: settings.touchEdgeSwipeThreshold,
                  showHiddenFiles: settings.folderShowHiddenFiles,
                  maxFanItems: settings.folderMaxFanItems,
                  maxGridColumns: settings.folderGridColumns,
                  springOpenTrigger: triggers.springOpen,
                  springCloseTrigger: triggers.springClose,
                  refreshTrigger: triggers.refresh,
                  externalDragActive: _parting.externalDragActive,
                )),
              ),
            ),
          ),
        );
      case _SlotKind.file:
        final file = spec.file;
        if (file == null) return null;
        final fileTile = DockFileItem(
          file: file,
          size: extent,
          lift: lift,
          position: _position,
          zh: chinese,
          appearance: _settings.appearance,
          monitorBounds: _overlayOutput,
          touchLongPressMs: settings.touchLongPressMs,
          onOpen: () => unawaited(DockExtras.openPath(file.path)),
          onReveal: () => unawaited(DockExtras.revealPath(file.path)),
          onRemove: () => unawaited(
            ref.read(dockSettingsProvider.notifier).removeFile(file.path),
          ),
          onOpenSettings: _openSettings,
          onOverlayChanged: _setOverlayHold,
        );
        final fileKey = DockAccessoryKey.fileKey(file.path);
        return slotAt(
          key: ValueKey('dock-file-${file.path}'),
          cross: _look.padding,
          mainExtent: extent,
          crossExtent: extent,
          child: editWrap(
            DockEditSlotKind.file,
            file.path,
            DockAccessoryDragHandle(
              enabled: !settings.lockItems,
              isSource: _accDragKey == fileKey,
              touchLongPressMs: settings.touchLongPressMs,
              onDragStart: (pt) => _startAccDrag(spec, slotIndex, fileKey, pt),
              onDragUpdate: _updateAccDrag,
              onDragEnd: _endAccDrag,
              onDragCancel: _cancelAccDrag,
              child: cell(fileTile),
            ),
          ),
        );
      case _SlotKind.appGroup:
        final group = spec.appGroup;
        if (group == null) return null;
        final catalogById = <String, LaunchableApplication>{
          for (final app in ref.read(widget.services.applications)) app.id: app,
        };
        return slotAt(
          key: ValueKey('dock-group-${group.id}'),
          cross: _look.padding,
          mainExtent: extent,
          crossExtent: extent,
          child: editWrap(
            DockEditSlotKind.appGroup,
            group.id,
            merge: _mergeDwell.activeMergeTargetId == group.id,
            cell(
            DockAppGroupItem(
              group: group,
              catalog: catalogById,
              services: widget.services,
              monitorId: widget.monitorId,
              size: extent,
              lift: lift,
              position: _position,
              zh: chinese,
              monitorBounds: _overlayOutput,
              onRemoveGroup: () => unawaited(
                ref.read(dockSettingsProvider.notifier).removeAppGroup(group.id),
              ),
              onRemoveApp: (appId) => unawaited(
                ref
                    .read(dockSettingsProvider.notifier)
                    .removeAppFromGroup(group.id, appId),
              ),
              onOpenSettings: _openSettings,
              onOverlayChanged: _setOverlayHold,
            ),
          ),
          ),
        );
      case _SlotKind.shortcut:
        final shortcut = spec.shortcut;
        if (shortcut == null) return null;
        final shortcutKey = DockAccessoryKey.shortcutKey(shortcut.id);
        return slotAt(
          key: ValueKey('dock-shortcut-${shortcut.id}'),
          cross: _look.padding,
          mainExtent: extent,
          crossExtent: extent,
          child: editWrap(
            DockEditSlotKind.shortcut,
            shortcut.id,
            DockAccessoryDragHandle(
              enabled: !settings.lockItems,
              isSource: _accDragKey == shortcutKey,
              touchLongPressMs: settings.touchLongPressMs,
              onDragStart: (pt) =>
                  _startAccDrag(spec, slotIndex, shortcutKey, pt),
              onDragUpdate: _updateAccDrag,
              onDragEnd: _endAccDrag,
              onDragCancel: _cancelAccDrag,
              child: cell(DockCustomShortcutItem(
                shortcut: shortcut,
                size: extent,
                lift: lift,
                position: _position,
                zh: chinese,
                appearance: _settings.appearance,
                monitorBounds: _overlayOutput,
                touchLongPressMs: settings.touchLongPressMs,
                onRun: () => unawaited(
                  DockExtras.launchCustomShortcut(
                    command: shortcut.command,
                    isUrl: shortcut.isUrl,
                  ),
                ),
                onRemove: () => unawaited(
                  ref
                      .read(dockSettingsProvider.notifier)
                      .removeCustomShortcut(shortcut.id),
                ),
                onOpenSettings: _openSettings,
                onOverlayChanged: _setOverlayHold,
              )),
            ),
          ),
        );
      case _SlotKind.trash:
        return slotAt(
          key: const ValueKey('dock-trash'),
          cross: _look.padding,
          mainExtent: extent,
          crossExtent: extent,
          child: editWrap(
            DockEditSlotKind.trash,
            'trash',
            cell(DockTrashItem(
            size: extent,
            lift: lift,
            position: _position,
            zh: chinese,
            onOverlayChanged: _setOverlayHold,
            monitorBounds: _overlayOutput,
            onOpenSettings: _openSettings,
            onFocusExistingTrash: _focusExistingTrashWindow,
            onWillLaunchTrash: _recordTrashLaunchSnapshot,
            onRequestEmptyTrash: (count, onConfirm) => _showEmptyTrashDialog(
              count: count,
              onConfirm: onConfirm,
            ),
            appearance: _settings.appearance,
            touchLongPressMs: settings.touchLongPressMs,
          )),
          ),
        );
      case _SlotKind.minimized:
        final win = spec.minimizedWindow;
        if (win == null) return null;
        final minIdx = _minimizedOrder.indexOf(win.id);
        final canEarlier = minIdx > 0;
        final canLater =
            minIdx >= 0 && minIdx < math.min(6, _minimizedOrder.length) - 1;
        return slotAt(
          key: ValueKey('dock-min-${win.id}'),
          cross: _look.padding,
          mainExtent: extent,
          crossExtent: extent,
          child: cell(_MinimizedWindowItem(
            window: win,
            size: extent,
            cardWidth: extent,
            lift: lift,
            position: _position,
            services: widget.services,
            monitorBounds: _overlayOutput,
            zh: chinese,
            touchLongPressMs: settings.touchLongPressMs,
            onOverlayChanged: _setOverlayHold,
            onRestore: () => _activateWindowCrossWorkspace(win.id),
            onClose: () => _closeWindows(<int>[win.id]),
            onMoveEarlier:
                canEarlier ? () => _moveMinimizedWindow(win.id, -1) : null,
            onMoveLater:
                canLater ? () => _moveMinimizedWindow(win.id, 1) : null,
            locked: settings.lockItems,
            onReorderStep: settings.lockItems
                ? null
                : (delta) => _moveMinimizedWindow(win.id, delta),
          )),
        );
      case _SlotKind.overflow:
        final folded = <_DockEntry>[
          for (final idx in spec.overflowEntries)
            if (idx >= 0 && idx < entries.length) entries[idx],
        ];
        if (folded.isEmpty) return null;
        return slotAt(
          key: const ValueKey('dock-overflow'),
          cross: _look.padding,
          mainExtent: extent,
          crossExtent: extent,
          child: cell(_OverflowAppsItem(
            entries: folded,
            size: extent,
            lift: lift,
            position: _position,
            services: widget.services,
            monitorId: widget.monitorId,
            monitorBounds: _overlayOutput,
            onOverlayChanged: _setOverlayHold,
            zh: chinese,
            onActivateWindow: _activateWindowCrossWorkspace,
          )),
        );
      case _SlotKind.app:
        final entryIndex = spec.entry!;
        final entry = entries[entryIndex];
        // The dragged source stays mounted but invisible: it owns the pan
        // recognizer, and unmounting it mid-gesture would kill the drag.
        final isSource = dragging && appIdentity(entry.appId) == _dragKey;
        final pinIndex = entries
            .take(entryIndex)
            .where((candidate) => candidate.pinned)
            .length;
        final identity = appIdentity(entry.appId);
        final launchIdentity = entry.launchId == null
            ? identity
            : appIdentity(entry.launchId!);
        final published =
            launcherEntries[identity] ?? launcherEntries[launchIdentity];
        final publishedCount = settings.showBadges
            ? published?.shownCount ?? 0
            : 0;
        bool? muted;
        if (audio.isNotEmpty && entry.windows.isNotEmpty) {
          for (final line in audio.split('\n')) {
            if (line.length < 2) continue;
            if (!DockWindows.ownsStream(
              line.substring(1),
              appId: entry.appId,
              name: entry.name,
            )) {
              continue;
            }
            // One audible stream is enough to call the application audible.
            muted = (muted ?? true) && line.startsWith('1');
          }
        }
        final taskCross = spec.titled && _vertical
            ? _verticalTaskCross
            : (spec.titled ? _iconSize : extent);
        return slotAt(
          key: ValueKey('dock-${entry.appId}'),
          cross: _look.padding,
          mainExtent: extent,
          crossExtent: taskCross,
          child: editWrap(
            DockEditSlotKind.app,
            entry.appId,
            merge: _mergeDwell.activeMergeTargetId == identity,
            DockAppDropTarget(
            appId: entry.appId,
            launchId: entry.launchId,
            appName: entry.name,
            windows: entry.windows,
            services: widget.services,
            onActivateWindow: _activateWindowCrossWorkspace,
            internalFileHovered:
                _accHoverAppId != null &&
                _accHoverAppId == (entry.launchId ?? entry.appId),
            zh: chinese,
            child: Opacity(
              opacity: isSource ? 0 : 1,
              child: cell(
                active:
                    entry.windows.any((window) => window.active) &&
                    settings.distinctFocusedIndicator,
                DockItemWidget(
              appId: entry.appId,
              launchId: entry.launchId,
              name: entry.name,
              windows: entry.windows,
              pinned: entry.pin != null,
              dragging: dragging,
              services: widget.services,
              monitorId: widget.monitorId,
              monitorBounds: _overlayOutput,
              position: _position,
              size: spec.titled ? _iconSize : extent,
              cellExtent: spec.titled
                  ? (_vertical ? _verticalTaskCross : extent)
                  : null,
              title: spec.titled ? _taskTitle(entry) : null,
              metrics: _fit,
              markerOffset: markerOffset,
              lift: lift,
              clickAction: settings.clickAction,
              scrollAction: settings.scrollAction,
              workspaceStatus: _workspaceStatus,
              scrollGate: _scrollGate,
              scrollReversed: settings.scrollReversed,
              scrollWraps: settings.scrollWraps,
              motion: _motion,
              // A look that does not hop answers a launch with the pulse.
              launchFeedback:
                  !_fit.hop && settings.launchFeedback == DockLaunchFeedback.hop
                  ? DockLaunchFeedback.pulse
                  : _motion.launchFeedback(settings.launchFeedback),
              indicatorStyle: _fit.indicator,
              markerColor: _look.markerColor,
              hoverPreviews: settings.hoverPreviews,
              previewStyle: settings.previewStyle,
              previewHover: settings.previewHover,
              previewDelayMs: settings.previewDelayMs,
              dockShape: _look.shape,
              dimInactivePinned: settings.dimInactivePinned,
              badge: publishedCount > 0
                  ? publishedCount
                  : badges[identity] ?? 0,
              progress: settings.showProgress ? published?.shownProgress : null,
              attention:
                  settings.showAttention &&
                  DockAttentionBridge.appWantsAttention(
                    appId: entry.appId,
                    launchId: entry.launchId,
                    entryWindows: entry.windows.map(
                      (w) => (
                        wantsAttention: w.wantsAttention,
                        active: w.active,
                      ),
                    ),
                    launcherEntry: published,
                    globalAttentionAppIds: attentionAppIds,
                  ),
              audioMuted: muted,
              onToggleAudioMute: muted == null
                  ? null
                  : () {
                      final streams = ref.read(appAudioProvider).streams;
                      final target = !(muted == true);
                      final idLower = entry.appId.toLowerCase();
                      final labelLower = entry.name.toLowerCase();
                      final notifier = ref.read(appAudioProvider.notifier);
                      for (final stream in streams) {
                        final sName = stream.name.toLowerCase();
                        final sApp = stream.appId.toLowerCase();
                        if ((sApp.isNotEmpty && sApp == idLower) ||
                            (labelLower.isNotEmpty &&
                                sName.contains(labelLower)) ||
                            (idLower.isNotEmpty &&
                                sName.contains(idLower.split('.').last))) {
                          notifier.setMuted(stream.id, target);
                        }
                      }
                    },
              middleClickAction: settings.middleClickAction,
              showDesktopActions: settings.showDesktopActions,
              previewMiddleClose: settings.previewMiddleClose,
              activation: _activation,
              iconMode: dockIconModeNow(settings),
              iconOpacity: settings.iconOpacity,
              tintColor: tintColor,
              onTogglePin: () => _togglePin(entry),
              onCloseWindows: _closeWindows,
              onOverlayChanged: _setOverlayHold,
              previewOwner: _previewOwner,
              onPreviewOwnerChanged: _setPreviewOwner,
              hoverAnimationStyle: settings.hoverAnimationStyle,
              previewMaxColumns: settings.previewMaxColumns,
              previewShowCloseButton: settings.previewShowCloseButton,
              shiftClickAction: settings.shiftClickAction,
              ctrlClickAction: settings.ctrlClickAction,
              altClickAction: settings.altClickAction,
              metaClickAction: settings.metaClickAction,
              hotkeyAction: settings.hotkeyAction,
              distinctFocusedIndicator: settings.distinctFocusedIndicator,
              previewHoverDelayMs: settings.previewHoverDelayMs,
              previewThumbSize: settings.previewThumbSize,
              indicatorPosition: settings.indicatorPosition,
              indicatorSize: settings.indicatorSize,
              attentionStyle: settings.attentionStyle,
              onAdjustVolume: _adjustVolume,
              arranging: _arranging,
              touchLongPressMs: settings.touchLongPressMs,
              touchLongPressAction: settings.touchLongPressAction,
              touchSwipeInwardAction: settings.touchSwipeInwardAction,
              touchEdgeSwipeThreshold: settings.touchEdgeSwipeThreshold,
              touchHitSlop: settings.touchHitSlop,
              outputs: outputs,
              workspaceByWindowId: workspaceByWindowId,
              onActivateWindow: _activateWindowCrossWorkspace,
              onMoveToWorkspace: _moveWindowToWorkspace,
              onMoveToOutput: _moveWindowToOutput,
              onForceQuit: () => _forceQuitApp(entry),
              onHideOthers: () => _hideOtherApps(entry),
              onDragStart: settings.lockItems
                  ? null
                  : (pointer) =>
                        _startDrag(entry, entryIndex, pinIndex, pointer),
              onDragUpdate: settings.lockItems ? null : _updateDrag,
              onDragEnd: settings.lockItems ? null : _endDrag,
              onDragCancel: settings.lockItems ? null : _cancelDrag,
              onEditModeTap: kitDesktopEditMode.value
                  ? () => kitDesktopEditSelected.value = 'dock'
                  : null,
            ),
              ),
            ),
          ),
          ),
        );
    }
  }

  /// What a task button says: the title of the application's window in
  /// front, or of its first one, and the application's name when the window
  /// has none.
  static String _taskTitle(_DockEntry entry) {
    var window = entry.windows.first;
    for (final candidate in entry.windows) {
      if (candidate.active) {
        window = candidate;
        break;
      }
    }
    final title = window.title.trim();
    return title.isEmpty ? entry.name : title;
  }

  _LabelTarget? _labelForSlot(
    List<_SlotSpec> specs,
    int index,
    List<_DockEntry> entries,
    String launcherLabel,
    bool chinese, {
    double centerOffset = 0.0,
    required bool isTaskbar,
    required bool hoverPreviews,
    required DockPreviewStyle previewStyle,
  }) {
    final spec = specs[index];
    final center = (_frame?.slots[index].center ?? 0) + centerOffset;
    return switch (spec.kind) {
      _SlotKind.app => () {
        final entry = entries[spec.entry!];
        final wantsPreview =
            hoverPreviews &&
            ((isTaskbar || previewStyle == DockPreviewStyle.stack)
                ? entry.windows.isNotEmpty
                : entry.windows.length > 1);
        if (wantsPreview) return null;
        return _LabelTarget(
          // Keyed by application identity, not slot index: pinning or closing an
          // app shifts indices, and the label must not jump to a different name.
          key: 'app-${appIdentity(entry.appId)}',
          name: entry.name,
          center: center,
        );
      }(),
      _SlotKind.launcher =>
        _LabelTarget(key: 'launcher', name: launcherLabel, center: center),
      _SlotKind.appGroup => spec.appGroup == null
          ? null
          : _LabelTarget(
              key: 'group-${spec.appGroup!.id}',
              name: spec.appGroup!.name,
              center: center,
            ),
      _SlotKind.folder => spec.folder == null
          ? null
          : _LabelTarget(
              key: 'folder-${spec.folder!.path}',
              name: spec.folder!.label,
              center: center,
            ),
      _SlotKind.file => spec.file == null
          ? null
          : _LabelTarget(
              key: 'file-${spec.file!.path}',
              name: spec.file!.label,
              center: center,
            ),
      _SlotKind.shortcut => spec.shortcut == null
          ? null
          : _LabelTarget(
              key: 'shortcut-${spec.shortcut!.id}',
              name: spec.shortcut!.label,
              center: center,
            ),
      _SlotKind.trash => _LabelTarget(
        key: 'trash',
        name: chinese ? '回收站' : 'Trash',
        center: center,
      ),
      _SlotKind.minimized => spec.minimizedWindow == null
          ? null
          : _LabelTarget(
              key: 'min-${spec.minimizedWindow!.id}',
              name: spec.minimizedWindow!.title.trim().isEmpty
                  ? spec.minimizedWindow!.appId
                  : spec.minimizedWindow!.title,
              center: center,
            ),
      _SlotKind.overflow => _LabelTarget(
        key: 'overflow',
        name: chinese
            ? '更多应用 (${spec.overflowEntries.length})'
            : 'More Apps (${spec.overflowEntries.length})',
        center: center,
      ),
      _SlotKind.divider || _SlotKind.spacer || _SlotKind.part => null,
    };
  }
}

class _DockSurfaceGestureWrapper extends DockSurfaceGestureWrapper {
  const _DockSurfaceGestureWrapper({
    required super.gestures,
    required super.monitorId,
    required super.child,
    super.onOpenDockMenuAtPosition,
    super.fallbackTap,
    super.fallbackDoubleTap,
  }) : super(middleButtonMask: kMiddleMouseButton);

  @override
  KitActionRegistry? get actions => kitActions;
}
