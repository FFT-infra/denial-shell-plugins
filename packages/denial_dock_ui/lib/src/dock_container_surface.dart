part of 'dock_container.dart';

/// Surface placement, capsule chrome, and label helpers for [_DockContainerState].
extension _DockContainerSurface on _DockContainerState {
  /// A short bar on the screen edge while the dock is retracted, so a hidden
  /// dock still shows where it lives.
  Widget _revealHandle(ShellThemeData theme) => Align(
    alignment: switch (_position) {
      DockPosition.bottom => Alignment.bottomCenter,
      DockPosition.top => Alignment.topCenter,
      DockPosition.left => Alignment.centerLeft,
      DockPosition.right => Alignment.centerRight,
    },
    child: Padding(
      padding: const EdgeInsets.all(2),
      child: SizedBox(
        width: _vertical ? 4 : _iconSize * 1.6,
        height: _vertical ? _iconSize * 1.6 : 4,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colors.textPrimary.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(kitStyle.value.pill(4)),
          ),
        ),
      ),
    ),
  );

  /// Places a box on the dock's axis: [main] runs along the row, [cross] is
  /// the distance from the screen edge the dock is attached to.
  Widget _placeInSurface({
    required double main,
    required double cross,
    required double mainExtent,
    required double crossExtent,
    required Widget child,
  }) => switch (_position) {
    DockPosition.bottom => Positioned(
      left: main,
      bottom: cross,
      width: mainExtent,
      height: crossExtent,
      child: child,
    ),
    DockPosition.top => Positioned(
      left: main,
      top: cross,
      width: mainExtent,
      height: crossExtent,
      child: child,
    ),
    DockPosition.left => Positioned(
      left: cross,
      top: main,
      width: crossExtent,
      height: mainExtent,
      child: child,
    ),
    DockPosition.right => Positioned(
      right: cross,
      top: main,
      width: crossExtent,
      height: mainExtent,
      child: child,
    ),
  };


  /// Where the trash icon sits on screen, for the folder stack's drop target.
  /// A hidden trash returns null rather than a stale rectangle.
  Rect? _trashSlotRect(List<_SlotSpec> specs, DockLayoutFrame frame) {
    for (var i = 0; i < specs.length; i++) {
      if (specs[i].kind != _SlotKind.trash) continue;
      final slot = frame.slots[i];
      final extent = slot.half * 2;
      // The slot's near edge, measured from the dock's own edge inward.
      final near = _capsuleCross + _look.padding;
      return switch (_position) {
        DockPosition.bottom => Rect.fromLTWH(
          _output.left + slot.center - slot.half,
          _output.top + _surfaceHeight - near - extent,
          extent,
          extent,
        ),
        DockPosition.top => Rect.fromLTWH(
          _output.left + slot.center - slot.half,
          _output.top + near,
          extent,
          extent,
        ),
        DockPosition.left => Rect.fromLTWH(
          _output.left + near,
          _output.top + slot.center - slot.half,
          extent,
          extent,
        ),
        DockPosition.right => Rect.fromLTWH(
          _output.right - near - extent,
          _output.top + slot.center - slot.half,
          extent,
          extent,
        ),
      };
    }
    return null;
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

  /// The ink a part of another plugin is drawn in on the plate. The theme's
  /// own while it reads there; otherwise the opposite one, since a
  /// translucent plate over a dark wallpaper is dark in a light appearance
  /// too. The fill and its opacity are found the way [_capsuleSurface]
  /// finds them.
  Color _partInk(BuildContext context, ShellThemeData theme) {
    final chosen = _settings.look;
    final style = KitStyle.of(context);
    final base = kitMaterialOf(context, KitTier.dock);
    final macDockLiquid =
        style.surfaceMode == KitSurfaceMode.liquidGlass &&
        !style.usesSystemGlass;
    final own = base.fill.fixed
        ? (macDockLiquid && theme.brightness == Brightness.light
              ? const Color(0xFF3E4046)
              : kitToneColor(base.fill, theme, style))
        : null;
    final surface = theme.colors.surfaceContainer;
    final fill = own != null && !chosen.containsKey(DockLook.tintKey)
        ? own
        : switch (_look.tint) {
            DockTint.theme => surface,
            DockTint.accent => Color.alphaBlend(
              theme.kitAccent.withValues(alpha: 0.30),
              surface,
            ),
            DockTint.custom => Color.lerp(
              const Color(0xFF000000),
              const Color(0xFFFFFFFF),
              _look.tintShade,
            )!,
          };
    final alpha = own != null && !chosen.containsKey(DockLook.opacityKey)
        ? own.a
        : _look.opacity ?? theme.effectivePanelOpacity;
    final dark = theme.brightness == Brightness.dark;
    final light = DockInk.lightInk(
      fill: DockInk.luminance(fill.r, fill.g, fill.b),
      opacity: alpha,
      backdrop: DockInk.luminance(_backdrop.r, _backdrop.g, _backdrop.b),
      themeDark: dark,
    );
    if (light == dark) return theme.colors.textPrimary;
    return light ? const Color(0xF2FFFFFF) : const Color(0xE6000000);
  }

  /// The capsule's plate: the dock material of the look in force, with what
  /// [_look] says laid over it. The preset's numbers and the user's own
  /// settings both arrive through [_look]; the material gives what the
  /// settings have no word for, such as the saturation and the shape of the
  /// rim, and a fill of its own until the user picks a tint or an opacity.
  Widget _capsuleSurface(BuildContext context, ShellThemeData theme) {
    final look = _look;
    final chosen = _settings.look;
    final corner = KitStyle.of(context).outer(theme, _effectiveCorner);
    final style = KitStyle.of(context);
    final base = kitMaterialOf(context, KitTier.dock);
    final macDockLiquid =
        style.surfaceMode == KitSurfaceMode.liquidGlass &&
        !style.usesSystemGlass;
    final own = base.fill.fixed
        ? (macDockLiquid && theme.brightness == Brightness.light
              ? const Color(0xFF3E4046)
              : kitToneColor(base.fill, theme, style))
        : null;
    // The theme's fill is mixed from its own surface, not the glass backing:
    // that backing is a flat white or black chosen by the glass appearance
    // setting, so on a dark wallpaper it turned the dock into a pale bar
    // nothing else on screen shared. The surface colour already follows the
    // light or dark appearance.
    final surface = theme.colors.surfaceContainer;
    final fill = own != null && !chosen.containsKey(DockLook.tintKey)
        ? own
        : switch (look.tint) {
            DockTint.theme => surface,
            DockTint.accent => Color.alphaBlend(
              theme.kitAccent.withValues(alpha: 0.30),
              surface,
            ),
            DockTint.custom => Color.lerp(
              const Color(0xFF000000),
              const Color(0xFFFFFFFF),
              look.tintShade,
            )!,
          };
    // A look that names no opacity takes the system's panel opacity over its
    // whole range, so the dock is as clear or as solid as every other panel.
    final alpha = own != null && !chosen.containsKey(DockLook.opacityKey)
        ? own.a
        : look.opacity ?? theme.effectivePanelOpacity;
    if (alpha <= 0.001 && !look.border && look.shadow <= 0) {
      return const SizedBox.expand();
    }
    final inner = base.inner;
    final isBar = look.shape == DockShape.bar && !look.defloatOnTouch;
    final material = base.copyWith(
      // A preset that counts its blur in pixels has it drawn at that sigma;
      // any other is a share of the system's own blur.
      sigma: look.blurSigma,
      outer: !look.border || isBar ? () => null : null,
      inner: () => !look.border
          ? null
          : look.accentBorder
          ? KitLine(
              const KitTone.of(KitRole.border),
              width: look.borderWidth,
            )
          : inner == null
          ? null
          : KitLine(
              inner.tone,
              width: look.borderWidth,
              edges: isBar ? KitEdges.all : inner.edges,
              tail: isBar ? 0 : inner.tail,
              reach: isBar ? 0 : inner.reach,
            ),
    );
    // A glass surface owns the fade so the backdrop and foreground can fade
    // independently instead of being isolated in one opacity group.
    final fade = ShellSurfacePresentation.opacityOf(context);
    final plate = RepaintBoundary(
      child: KitGlass(
        material: material,
        radius: corner,
        fill: fill.withValues(alpha: alpha),
        blurScale: macDockLiquid
            ? (chosen.containsKey(DockLook.blurKey)
                  ? (look.blur / DockLook.mac.blur).clamp(0.0, 2.0)
                  : 1.0)
            : (look.blurSigma == null ? look.blur : 1),
        overrideLiquidAlpha:
            macDockLiquid && chosen.containsKey(DockLook.opacityKey),
        separate: true,
        fade: fade,
        tier: KitTier.dock,
      ),
    );
    if (look.shadow <= 0) return plate;
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        IgnorePointer(
          child: FadeTransition(
            opacity: fade,
            child: CustomPaint(
              painter: _CapsuleShadowPainter(
                radius: corner,
                color: theme.colors.shadow,
                // A retracted dock keeps a strip of itself just past the
                // edge, and its shadow would reach back onto the screen.
                strength: look.shadow * _reveal.clamp(0.0, 1.0),
              ),
            ),
          ),
        ),
        plate,
      ],
    );
  }

  /// Half width of a divider's hit area. Slots sit 8 px apart, so the handle
  /// never reaches into an icon's own region.
  double get _dividerReach =>
      math.max(6.0, _fit.dividerSpan * _spacing / 2) + _settings.touchHitSlop;

  Widget _dividerHandle(Color color, {required double surfaceMain}) {
    final vertical = !_position.isVertical;
    return MouseRegion(
      cursor: vertical
          ? SystemMouseCursors.resizeUpDown
          : SystemMouseCursors.resizeLeftRight,
      // A raw pointer listener, not a pan recogniser: the handle takes the
      // drag on the first pixel instead of waiting out the pan slop, while
      // universal KitPartGestures handle secondary/double/middle/scroll.
      child: _DockSurfaceGestureWrapper(
        gestures: _settings.effectiveDividerGestures(),
        monitorId: widget.monitorId,
        onOpenDockMenuAtPosition: (_) => _openDockMenu(surfaceMain),
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) {
            if (event.buttons != kPrimaryButton || _settings.lockItems) return;
            _resizing = true;
            _dragIconSize = _iconSize;
          },
          onPointerMove: (event) {
            if (_resizing) _resizeFromDivider(event.delta);
          },
          onPointerUp: (_) => _commitIconSize(),
          onPointerCancel: (_) => _commitIconSize(),
          child: Center(
            child: SizedBox(
              width: vertical ? 1 : double.infinity,
              height: vertical ? double.infinity : 1,
              child: ColoredBox(color: color),
            ),
          ),
        ),
      ),
    );
  }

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
    unawaited(ref.read(dockSettingsProvider.notifier).setIconSize(size));
  }

  Widget? _slotChild(
    BuildContext context, {
    required _SlotSpec spec,
    required DockSlotLayout slot,
    required List<_DockEntry> entries,
    required Map<String, int> badges,
    required Map<String, LauncherEntry> launcherEntries,
    required String audio,
    required bool dragging,
    required String launcherLabel,
    required DockSettings settings,
    required Color tintColor,
    required bool chinese,
    required List<({int monitorId, String name})> outputs,
    required Map<int, int> workspaceByWindowId,
  }) {
    final main = slot.center - _capsuleStart - slot.half;
    final extent = slot.half * 2;
    final lift = (slot.scale - 1.0) * _iconSize * settings.liftRatio;
    // Neighbours ease into their new slot while an icon is being dragged,
    // matching the reorder animation in the reference docks.
    final shuffle = dragging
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
    }) => switch (_position) {
      DockPosition.bottom => AnimatedPositioned(
        key: key,
        duration: shuffle,
        curve: shuffleCurve,
        left: main,
        bottom: cross,
        width: mainExtent,
        height: crossExtent,
        child: child,
      ),
      DockPosition.top => AnimatedPositioned(
        key: key,
        duration: shuffle,
        curve: shuffleCurve,
        left: main,
        top: cross,
        width: mainExtent,
        height: crossExtent,
        child: child,
      ),
      DockPosition.left => AnimatedPositioned(
        key: key,
        duration: shuffle,
        curve: shuffleCurve,
        top: main,
        left: cross,
        height: mainExtent,
        width: crossExtent,
        child: child,
      ),
      DockPosition.right => AnimatedPositioned(
        key: key,
        duration: shuffle,
        curve: shuffleCurve,
        top: main,
        right: cross,
        height: mainExtent,
        width: crossExtent,
        child: child,
      ),
    };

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
          surfaceMain: main + slot.half,
        );
        return switch (_position) {
          DockPosition.bottom => AnimatedPositioned(
            key: ValueKey('dock-divider-${spec.dividerKey ?? 'default'}'),
            duration: Duration.zero,
            left: main + slot.half - _dividerReach,
            bottom: inset,
            width: _dividerReach * 2,
            height: line,
            child: handle,
          ),
          DockPosition.top => AnimatedPositioned(
            key: ValueKey('dock-divider-${spec.dividerKey ?? 'default'}'),
            duration: Duration.zero,
            left: main + slot.half - _dividerReach,
            top: inset,
            width: _dividerReach * 2,
            height: line,
            child: handle,
          ),
          DockPosition.left => AnimatedPositioned(
            key: ValueKey('dock-divider-${spec.dividerKey ?? 'default'}'),
            duration: Duration.zero,
            top: main + slot.half - _dividerReach,
            left: inset,
            height: _dividerReach * 2,
            width: line,
            child: handle,
          ),
          DockPosition.right => AnimatedPositioned(
            key: ValueKey('dock-divider-${spec.dividerKey ?? 'default'}'),
            duration: Duration.zero,
            top: main + slot.half - _dividerReach,
            right: inset,
            height: _dividerReach * 2,
            width: line,
            child: handle,
          ),
        };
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
        return slotAt(
          key: ValueKey('dock-part-$id'),
          cross: _look.padding,
          mainExtent: extent,
          crossExtent: _iconSize,
          child: DockPartCell(
            id: id,
            vertical: _vertical,
            crossExtent: _iconSize,
            onExtent: (value) => _measuredPart(id, value),
            part: KitPartContext(
              edge: _kitEdge,
              axis: _vertical ? Axis.vertical : Axis.horizontal,
              crossExtent: _iconSize,
              ink: _partInk(context, theme),
              density: KitDensity.tile,
              host: KitHostKind.dock,
              // Where the capsule's far side rests, not where it is while
              // it slides: a panel hangs from the dock at rest.
              hostExtent: _edgeInset + _capsuleHeight,
              siblings: _settings.zones.parts.toList(growable: false),
              monitorId: widget.monitorId,
              services: widget.services,
              environment: widget.environment,
            ),
          ),
        );
      case _SlotKind.launcher:
        // A stable key keeps the launcher's menu state when a drag adds or
        // removes the divider and shifts this slot's index.
        return slotAt(
          key: const ValueKey('dock-launcher'),
          cross: _look.padding,
          mainExtent: extent,
          crossExtent: extent,
          child: cell(_LauncherItem(
            size: extent,
            lift: lift,
            position: _position,
            appearance: _settings.appearance,
            label: launcherLabel,
            onTap: widget.services.toggleLauncher,
            onOpenMenu: () => _openDockMenu(slot.center, launcher: true),
          )),
        );
      case _SlotKind.folder:
        final folder = spec.folder;
        if (folder == null) return null;
        return slotAt(
          key: ValueKey('dock-folder-${folder.path}'),
          cross: _look.padding,
          mainExtent: extent,
          crossExtent: extent,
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
          )),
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
        return slotAt(
          key: ValueKey('dock-file-${file.path}'),
          cross: _look.padding,
          mainExtent: extent,
          crossExtent: extent,
          child: cell(
            LongPressDraggable<String>(
              data: file.path,
              delay: Duration(
                milliseconds: settings.touchLongPressMs.clamp(220, 600),
              ),
              feedback: Material(
                color: Colors.transparent,
                child: Opacity(
                  opacity: 0.88,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: context.shellTheme.colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: KitStyle.of(context).accent(context.shellTheme),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.insert_drive_file_rounded,
                          size: 16,
                          color: KitStyle.of(
                            context,
                          ).accent(context.shellTheme),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          file.label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: context.shellTheme.colors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              child: fileTile,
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
          child: cell(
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
        );
      case _SlotKind.shortcut:
        final shortcut = spec.shortcut;
        if (shortcut == null) return null;
        return slotAt(
          key: ValueKey('dock-shortcut-${shortcut.id}'),
          cross: _look.padding,
          mainExtent: extent,
          crossExtent: extent,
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
        );
      case _SlotKind.trash:
        return slotAt(
          key: const ValueKey('dock-trash'),
          cross: _look.padding,
          mainExtent: extent,
          crossExtent: extent,
          child: cell(DockTrashItem(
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
          child: DragTarget<String>(
            onWillAcceptWithDetails: (details) => DockMimeDrop.canAcceptDropSync(
              entry.launchId ?? entry.appId,
              details.data,
            ),
            onAcceptWithDetails: (details) => unawaited(
              _openDroppedFile(entry.launchId ?? entry.appId, details.data),
            ),
            builder: (context, candidates, _) {
              final dropHover = candidates.isNotEmpty;
              return DecoratedBox(
                decoration: dropHover
                    ? BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: KitStyle.of(
                            context,
                          ).accent(context.shellTheme),
                          width: 2,
                        ),
                      )
                    : const BoxDecoration(),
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
              attention: settings.showAttention && (published?.urgent ?? false),
              audioMuted: muted,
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
              onDragStart: settings.lockItems
                  ? null
                  : (pointer) =>
                        _startDrag(entry, entryIndex, pinIndex, pointer),
              onDragUpdate: settings.lockItems ? null : _updateDrag,
              onDragEnd: settings.lockItems ? null : _endDrag,
              onDragCancel: settings.lockItems ? null : _cancelDrag,
            )),
          ),
              );
            },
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
    required bool isTaskbar,
    required bool hoverPreviews,
    required DockPreviewStyle previewStyle,
  }) {
    final spec = specs[index];
    final center = _frame?.slots[index].center ?? 0;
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
      _SlotKind.launcher => _LabelTarget(
        key: 'launcher',
        name: launcherLabel,
        center: center,
      ),
      _SlotKind.appGroup =>
        spec.appGroup == null
            ? null
            : _LabelTarget(
                key: 'group-${spec.appGroup!.id}',
                name: spec.appGroup!.name,
                center: center,
              ),
      _SlotKind.folder =>
        spec.folder == null
            ? null
            : _LabelTarget(
                key: 'folder-${spec.folder!.path}',
                name: spec.folder!.label,
                center: center,
              ),
      _SlotKind.file =>
        spec.file == null
            ? null
            : _LabelTarget(
                key: 'file-${spec.file!.path}',
                name: spec.file!.label,
                center: center,
              ),
      _SlotKind.shortcut =>
        spec.shortcut == null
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
      _SlotKind.minimized =>
        spec.minimizedWindow == null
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

/// Universal mouse & scroll gesture dispatcher for `dock.divider` & `dock.plate`.
class _DockSurfaceGestureWrapper extends StatefulWidget {
  const _DockSurfaceGestureWrapper({
    required this.gestures,
    required this.monitorId,
    required this.child,
    this.onOpenDockMenuAtPosition,
    this.fallbackTap,
    this.fallbackDoubleTap,
  });

  final KitPartGestures gestures;
  final int monitorId;
  final void Function(Offset localPosition)? onOpenDockMenuAtPosition;
  final VoidCallback? fallbackTap;
  final VoidCallback? fallbackDoubleTap;
  final Widget child;

  @override
  State<_DockSurfaceGestureWrapper> createState() =>
      _DockSurfaceGestureWrapperState();
}

class _DockSurfaceGestureWrapperState extends State<_DockSurfaceGestureWrapper> {
  DateTime? _lastScroll;

  void _fire(KitActionBinding binding, {Offset? localPosition}) {
    if (binding.isNone) return;
    if (binding.actionId == 'dock.open_menu' &&
        widget.onOpenDockMenuAtPosition != null) {
      widget.onOpenDockMenuAtPosition!(localPosition ?? Offset.zero);
      return;
    }
    unawaited(kitActions.invokeBinding(binding, monitorId: widget.monitorId));
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.gestures;
    Widget out = widget.child;
    if (!g.onMiddleClick.isNone ||
        !g.onScrollUp.isNone ||
        !g.onScrollDown.isNone) {
      out = Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: g.onMiddleClick.isNone
            ? null
            : (event) {
                if (event.buttons & kMiddleMouseButton != 0) {
                  _fire(g.onMiddleClick, localPosition: event.localPosition);
                }
              },
        onPointerSignal: g.onScrollUp.isNone && g.onScrollDown.isNone
            ? null
            : (event) {
                if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) {
                  return;
                }
                final now = DateTime.now();
                if (_lastScroll != null &&
                    now.difference(_lastScroll!) <
                        const Duration(milliseconds: 120)) {
                  return;
                }
                _lastScroll = now;
                _fire(
                  event.scrollDelta.dy < 0 ? g.onScrollUp : g.onScrollDown,
                  localPosition: event.localPosition,
                );
              },
        child: out,
      );
    }
    final tap = !g.onTap.isNone ? () => _fire(g.onTap) : widget.fallbackTap;
    final doubleTap = !g.onDoubleClick.isNone
        ? () => _fire(g.onDoubleClick)
        : widget.fallbackDoubleTap;
    final rightTap = !g.onRightClick.isNone
        ? (TapDownDetails d) =>
              _fire(g.onRightClick, localPosition: d.localPosition)
        : null;
    if (tap != null || doubleTap != null || rightTap != null) {
      out = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: tap,
        onDoubleTap: doubleTap,
        onSecondaryTapDown: rightTap,
        child: out,
      );
    }
    return out;
  }
}
