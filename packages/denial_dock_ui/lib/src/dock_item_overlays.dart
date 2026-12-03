part of 'dock_item.dart';

/// Context menu and window preview overlay builders for [_DockItemWidgetState].
extension _DockItemOverlays on _DockItemWidgetState {
  /// The gap between panel and dock, as an input region. Without it the
  /// pointer crossing to a preview reports a leave and a retracted dock slides
  /// away; it stops at the dock edge so it never takes the icon's hover.
  Rect _bridgeRect(Rect panel, Rect anchor, Rect output) {
    const reach = 12.0;
    final strip = switch (widget.position) {
      DockPosition.bottom => Rect.fromLTWH(
        panel.left,
        panel.bottom,
        panel.width,
        (anchor.top - panel.bottom).clamp(0.0, reach),
      ),
      DockPosition.top => Rect.fromLTWH(
        panel.left,
        anchor.bottom,
        panel.width,
        (panel.top - anchor.bottom).clamp(0.0, reach),
      ),
      DockPosition.left => Rect.fromLTWH(
        panel.right,
        panel.top,
        (anchor.left - panel.right).clamp(0.0, reach),
        panel.height,
      ),
      DockPosition.right => Rect.fromLTWH(
        anchor.right,
        panel.top,
        (panel.left - anchor.right).clamp(0.0, reach),
        panel.height,
      ),
    };
    if (strip.width <= 0 || strip.height <= 0) return Rect.zero;
    final clipped = strip.intersect(output);
    return clipped.isEmpty ? Rect.zero : clipped;
  }

  Widget _bridgeStrip(Rect rect) {
    if (rect.isEmpty) return const SizedBox.shrink();
    return Positioned.fromRect(
      rect: rect,
      child: ShellInputRegion(
        debugLabel: 'Dock preview bridge',
        child: MouseRegion(
          onEnter: (_) => _setPreviewsHovered(true),
          onExit: (_) => _setPreviewsHovered(false),
          child: const ColoredBox(color: Color(0x00000000)),
        ),
      ),
    );
  }

  ({Rect anchor, Rect output}) _geometry(OverlayChildLayoutInfo layout) {
    final anchor = MatrixUtils.transformRect(
      layout.childPaintTransform,
      Offset.zero & layout.childSize,
    );
    final scene = Offset.zero & layout.overlaySize;
    final bounds = widget.monitorBounds;
    final output = bounds == null ? scene : bounds.intersect(scene);
    return (anchor: anchor, output: output.isEmpty ? scene : output);
  }

  ApplicationWindow? get _targetWindow {
    if (widget.windows.isEmpty) return null;
    for (final window in widget.windows) {
      if (window.active) return window;
    }
    return widget.windows.first;
  }

  IconData _desktopActionIcon(DesktopAction action) {
    final hint = '${action.icon ?? ''} ${action.id}'.toLowerCase();
    if (hint.contains('trash') ||
        hint.contains('delete') ||
        hint.contains('uninstall') ||
        hint.contains('remove')) {
      return Icons.delete_outline;
    }
    if (hint.contains('private') ||
        hint.contains('incognito') ||
        hint.contains('secret')) {
      return Icons.visibility_off_outlined;
    }
    if (hint.contains('new-window') ||
        hint.contains('window-new') ||
        hint.contains('window')) {
      return Icons.open_in_new;
    }
    if (hint.contains('tab')) return Icons.tab_outlined;
    if (hint.contains('pref') ||
        hint.contains('setting') ||
        hint.contains('config')) {
      return Icons.tune_outlined;
    }
    if (hint.contains('mail') || hint.contains('compose')) {
      return Icons.mail_outline;
    }
    if (hint.contains('profile') || hint.contains('user')) {
      return Icons.person_outline;
    }
    return Icons.bolt_outlined;
  }

  List<Widget> _buildWindowList(bool chinese, ShellColorScheme colors) {
    if (widget.windows.isEmpty) return const <Widget>[];
    final shown = _shownWindows.take(8);
    return <Widget>[
      for (final window in shown)
        DockMenuRow(
          icon: window.minimized
              ? Icons.minimize_rounded
              : window.active
              ? Icons.check
              : Icons.crop_square,
          label: window.title.trim().isEmpty
              ? (chinese ? '未命名窗口' : 'Untitled window')
              : window.title,
          onMiddleTap: () {
            if (widget.windows.length <= 1) _closeOverlay();
            widget.onCloseWindows([window.id]);
          },
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_offWorkspaceOf(window) case final ws?)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Text(
                    'W$ws',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: colors.textTertiary,
                    ),
                  ),
                ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (window.minimized) {
                    _activateWindow(window.id);
                  } else {
                    widget.services.minimizeWindow(window.id);
                    _closeOverlay();
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Icon(
                    window.minimized
                        ? Icons.open_in_full_rounded
                        : Icons.remove_rounded,
                    size: 14,
                    color: colors.textSecondary,
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (widget.windows.length <= 1) _closeOverlay();
                  widget.onCloseWindows([window.id]);
                },
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          onTap: () {
            _closeOverlay();
            _activateWindow(window.id);
          },
        ),
      if (widget.windows.length > 8)
        DockMenuRow(
          icon: Icons.window_outlined,
          label: chinese ? '显示所有窗口' : 'Show all windows',
          onTap: _showPreviews,
        ),
    ];
  }

  List<Widget> _buildMoveSubmenus(bool chinese) {
    final target = _targetWindow;
    if (target == null) return const <Widget>[];
    final wsCount = widget.workspaceStatus.count;
    final canMoveWorkspace = wsCount > 1 && widget.onMoveToWorkspace != null;
    final canMoveOutput =
        widget.outputs.length > 1 && widget.onMoveToOutput != null;
    if (!canMoveWorkspace && !canMoveOutput) return const <Widget>[];
    final currentWorkspace = widget.workspaceByWindowId[target.id];
    return <Widget>[
      if (canMoveWorkspace)
        DockMenuSubmenuRow(
          icon: Icons.space_dashboard_outlined,
          label: chinese ? '移动到工作区' : 'Move to Workspace',
          submenu: (context) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var ws = 1; ws <= wsCount; ws++)
                DockMenuRow(
                  icon: Icons.looks_one_outlined,
                  label: chinese ? '工作区 $ws' : 'Workspace $ws',
                  selected: currentWorkspace == ws,
                  onTap: () {
                    _closeOverlay();
                    widget.onMoveToWorkspace!(target.id, ws);
                  },
                ),
            ],
          ),
        ),
      if (canMoveOutput)
        DockMenuSubmenuRow(
          icon: Icons.monitor_outlined,
          label: chinese ? '移动到显示器' : 'Move to Display',
          submenu: (context) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final output in widget.outputs)
                DockMenuRow(
                  icon: Icons.desktop_windows_outlined,
                  label: output.name,
                  selected: output.monitorId == widget.monitorId,
                  onTap: () {
                    _closeOverlay();
                    widget.onMoveToOutput!(target.id, output.monitorId);
                  },
                ),
            ],
          ),
        ),
    ];
  }

  Widget? _buildForceQuitRow(bool chinese) {
    final forceQuit = widget.onForceQuit;
    if (widget.windows.isEmpty || forceQuit == null) return null;
    return DockMenuRow(
      icon: Icons.dangerous_outlined,
      label: chinese ? '强制退出' : 'Force Quit',
      onTap: () {
        _closeOverlay();
        unawaited(forceQuit());
      },
    );
  }

  Widget _buildMenu(BuildContext context, OverlayChildLayoutInfo layout) {
    final geometry = _geometry(layout);
    final output = geometry.output;
    final theme = context.shellTheme;
    final colors = theme.colors;
    final chinese = Localizations.localeOf(context).languageCode == 'zh';
    final arch = KitStyle.of(context).archetype;
    final isWindows = arch == KitShellArchetype.windows;
    final isPlasma = arch == KitShellArchetype.plasma;
    final isGnome = arch == KitShellArchetype.gnome;
    final isTaskbarBar = widget.dockShape == DockShape.bar;
    final flatDesktopMenu =
        isWindows || isPlasma || isGnome || isTaskbarBar;
    final width = math.min(
      isWindows ? 252.0 : dockLookMetrics.menuWidth,
      math.max(0.0, output.width - 16),
    );
    final placement = dockMenuAnchor(
      anchor: geometry.anchor,
      output: output,
      width: width,
      position: widget.position,
    );
    if (placement == null) return const SizedBox.shrink();
    final maxHeight = switch (widget.position) {
      DockPosition.bottom => math.max(0.0, geometry.anchor.top - output.top - 16),
      DockPosition.top => math.max(0.0, output.bottom - geometry.anchor.bottom - 16),
      DockPosition.left || DockPosition.right => math.max(0.0, output.height - 16),
    };
    final radius = isWindows ? BorderRadius.circular(8) : dockMenuRadius(context);
    final pinLabel = isWindows || isTaskbarBar
        ? (widget.pinned
              ? (chinese ? '从任务栏取消固定' : 'Unpin from taskbar')
              : (chinese ? '固定到任务栏' : 'Pin to taskbar'))
        : isPlasma
        ? (widget.pinned
              ? (chinese ? '从任务管理器取消固定' : 'Unpin from Task Manager')
              : (chinese ? '固定到任务管理器' : 'Pin to Task Manager'))
        : isGnome
        ? (widget.pinned
              ? (chinese ? '取消固定' : 'Unpin')
              : (chinese ? '固定到常用栏' : 'Pin to Dash'))
        : (widget.pinned
              ? (chinese ? '从 Dock 中移除' : 'Remove from Dock')
              : (chinese ? '保留在 Dock' : 'Keep in Dock'));
    final closeLabel = isWindows || isTaskbarBar
        ? (widget.windows.length > 1
              ? (chinese ? '关闭全部窗口' : 'Close all windows')
              : (chinese ? '关闭窗口' : 'Close window'))
        : isPlasma
        ? (widget.windows.length > 1
              ? (chinese ? '关闭全部' : 'Close All')
              : (chinese ? '关闭' : 'Close'))
        : (chinese ? '退出' : 'Quit');
    return ShellInputRegion(
      debugLabel: 'Dock application menu',
      pointerPolicy: ShellPointerPolicy.fullScene,
      keyboardPolicy: ShellKeyboardPolicy.capture,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _closeOverlay,
        },
        child: Focus(
          autofocus: true,
          child: Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (event) {
                    // macOS behavior: repeated right-click on the same icon
                    // keeps its menu open and magnification rock-steady.
                    if (event.buttons == kSecondaryMouseButton &&
                        geometry.anchor.contains(event.position)) {
                      return;
                    }
                    DockOverlayDismissTracker.record(event.position);
                    _closeOverlay();
                  },
                  child: const ColoredBox(color: Color(0x00000000)),
                ),
              ),
              DockMenuLayer(
                anchor: placement,
                overlaySize: layout.overlaySize,
                child: DockMenuPanel(
                  radius: radius,
                  maxHeight: maxHeight,
                  tail: flatDesktopMenu ? DockMenuTail.none : placement.tail,
                  tailAlignment: placement.tailAlignment,
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: isWindows ? 0 : 4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (isWindows) ...[
                            if (widget.windows.isNotEmpty) ...[
                              DockMenuSectionLabel(
                                chinese ? '打开的窗口' : 'Open Windows',
                              ),
                              ..._buildWindowList(chinese, colors),
                              ..._buildMoveSubmenus(chinese),
                              const DockMenuSeparator(),
                            ],
                            if (_recentDocs.isNotEmpty) ...[
                              DockMenuSectionLabel(chinese ? '最近' : 'Recent'),
                              for (final doc in _recentDocs.take(5))
                                DockMenuRow(
                                  icon: Icons.insert_drive_file_outlined,
                                  label: doc.name,
                                  onTap: () {
                                    _closeOverlay();
                                    unawaited(DockExtras.openPath(doc.path));
                                  },
                                ),
                            ],
                            if (widget.showDesktopActions &&
                                (_desktopActions?.isNotEmpty ?? false)) ...[
                              if (_recentDocs.isNotEmpty) DockMenuSeparator(),
                              DockMenuSectionLabel(chinese ? '任务' : 'Tasks'),
                              for (final action
                                  in _desktopActions ?? const <DesktopAction>[])
                                DockMenuRow(
                                  icon: _desktopActionIcon(action),
                                  label: action.name,
                                  onTap: () {
                                    _closeOverlay();
                                    unawaited(DesktopActions.run(action));
                                  },
                                ),
                            ],
                            if (_recentDocs.isNotEmpty ||
                                (widget.showDesktopActions &&
                                    (_desktopActions?.isNotEmpty ?? false)))
                              DockMenuSeparator(),
                            Container(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              color: colors.surfaceContainerLow.withValues(
                                alpha: 0.65,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  DockMenuRow(
                                    leading: SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: widget.services
                                          .buildApplicationIcon(
                                            context,
                                            widget.appId,
                                          ),
                                    ),
                                    label: widget.name,
                                    onTap: () {
                                      _closeOverlay();
                                      _launch();
                                    },
                                  ),
                                  if (widget.windows.isNotEmpty)
                                    DockMenuRow(
                                      icon: Icons.open_in_new,
                                      label: chinese ? '新建窗口' : 'New Window',
                                      onTap: () {
                                        _closeOverlay();
                                        _launch();
                                      },
                                    ),
                                  DockMenuRow(
                                    icon: widget.pinned
                                        ? Icons.push_pin
                                        : Icons.push_pin_outlined,
                                    label: pinLabel,
                                    onTap: () {
                                      _closeOverlay();
                                      widget.onTogglePin();
                                    },
                                  ),
                                  if (widget.windows.isNotEmpty)
                                    DockMenuRow(
                                      icon: Icons.close_rounded,
                                      label: closeLabel,
                                      onTap: _closeWindows,
                                    ),
                                  ?_buildForceQuitRow(chinese),
                                ],
                              ),
                            ),
                          ] else ...[
                            if (!flatDesktopMenu)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
                                child: Text(
                                  widget.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.text.systemBarCaption.inLook
                                      .copyWith(color: colors.textTertiary),
                                ),
                              ),
                            ..._buildWindowList(chinese, colors),
                            ..._buildMoveSubmenus(chinese),
                            if (widget.windows.isNotEmpty) DockMenuSeparator(),
                            if (_recentDocs.isNotEmpty) ...[
                              DockMenuSectionLabel(
                                chinese ? '最近文档' : 'Recent Documents',
                              ),
                              for (final doc in _recentDocs.take(5))
                                DockMenuRow(
                                  icon: Icons.description_outlined,
                                  label: doc.name,
                                  onTap: () {
                                    _closeOverlay();
                                    unawaited(DockExtras.openPath(doc.path));
                                  },
                                ),
                              DockMenuSeparator(),
                            ],
                            if (flatDesktopMenu) ...[
                              if (widget.showDesktopActions)
                                for (final action
                                    in _desktopActions ??
                                        const <DesktopAction>[])
                                  DockMenuRow(
                                    icon: _desktopActionIcon(action),
                                    label: action.name,
                                    onTap: () {
                                      _closeOverlay();
                                      unawaited(DesktopActions.run(action));
                                    },
                                  ),
                              if (widget.showDesktopActions &&
                                  (_desktopActions?.isNotEmpty ?? false))
                                DockMenuSeparator(),
                              DockMenuRow(
                                icon: Icons.open_in_new,
                                label: widget.windows.isEmpty
                                    ? (chinese ? '打开' : 'Open')
                                    : (chinese ? '新建窗口' : 'New Window'),
                                onTap: () {
                                  _closeOverlay();
                                  _launch();
                                },
                              ),
                              DockMenuRow(
                                icon: widget.pinned
                                    ? Icons.push_pin
                                    : Icons.push_pin_outlined,
                                label: pinLabel,
                                onTap: () {
                                  _closeOverlay();
                                  widget.onTogglePin();
                                },
                              ),
                              if (isPlasma && widget.windows.isNotEmpty)
                                DockMenuRow(
                                  icon: Icons.vertical_align_bottom,
                                  label: widget.windows.length > 1
                                      ? (chinese
                                            ? '最小化全部窗口'
                                            : 'Minimize All')
                                      : (chinese ? '最小化' : 'Minimize'),
                                  onTap: _minimizeAll,
                                ),
                              if (widget.windows.isNotEmpty) ...[
                                DockMenuSeparator(),
                                DockMenuRow(
                                  icon: Icons.close,
                                  label: closeLabel,
                                  onTap: _closeWindows,
                                ),
                                ?_buildForceQuitRow(chinese),
                              ],
                            ] else ...[
                              DockMenuSubmenuRow(
                                icon: Icons.tune,
                                label: chinese ? '选项' : 'Options',
                                submenu: (context) => Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    DockMenuRow(
                                      icon: widget.pinned
                                          ? Icons.push_pin
                                          : Icons.push_pin_outlined,
                                      label: pinLabel,
                                      onTap: () {
                                        _closeOverlay();
                                        widget.onTogglePin();
                                      },
                                    ),
                                    if (widget.windows.isNotEmpty)
                                      DockMenuRow(
                                        icon: Icons.vertical_align_bottom,
                                        label: widget.windows.length > 1
                                            ? (chinese
                                                  ? '最小化全部窗口'
                                                  : 'Minimize all windows')
                                            : (chinese ? '最小化' : 'Minimize'),
                                        onTap: _minimizeAll,
                                      ),
                                    if (widget.windows.isNotEmpty)
                                      DockMenuRow(
                                        icon: Icons.close,
                                        label: widget.windows.length > 1
                                            ? (chinese
                                                  ? '关闭全部窗口'
                                                  : 'Close all windows')
                                            : (chinese
                                                  ? '关闭窗口'
                                                  : 'Close window'),
                                        onTap: _closeWindows,
                                      ),
                                  ],
                                ),
                              ),
                              DockMenuSeparator(),
                              DockMenuRow(
                                icon: Icons.open_in_new,
                                label: widget.windows.isEmpty
                                    ? (chinese ? '打开' : 'Open')
                                    : (chinese ? '新窗口' : 'New window'),
                                onTap: () {
                                  _closeOverlay();
                                  _launch();
                                },
                              ),
                              if (widget.showDesktopActions)
                                for (final action
                                    in _desktopActions ??
                                        const <DesktopAction>[])
                                  DockMenuRow(
                                    icon: _desktopActionIcon(action),
                                    label: action.name,
                                    onTap: () {
                                      _closeOverlay();
                                      unawaited(DesktopActions.run(action));
                                    },
                                  ),
                              if (widget.windows.isNotEmpty) ...[
                                DockMenuSeparator(),
                                DockMenuRow(
                                  icon: Icons.power_settings_new,
                                  label: closeLabel,
                                  onTap: _closeWindows,
                                ),
                                ?_buildForceQuitRow(chinese),
                              ],
                            ],
                          ],
                          if (_launchError case final error?)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
                              child: Text(
                                error,
                                style: theme.text.systemBarCaption.inLook
                                    .copyWith(
                                      color: colors.performanceWarning,
                                    ),
                              ),
                            ),
                        ],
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

  /// The rows the panel shows. While it is open this is the list captured at
  /// open time, so a window coming forward cannot reshuffle the rows; a window
  /// that closed in the meantime drops out without moving the others.
  List<ApplicationWindow> get _shownWindows {
    if (!_previewsOpen) return widget.windows;
    final live = {for (final window in widget.windows) window.id};
    return [
      for (final window in _previewWindows)
        if (live.contains(window.id)) window,
    ];
  }

  Widget _buildPreviews(BuildContext context, OverlayChildLayoutInfo layout) {
    final windows = _shownWindows;
    if (windows.isEmpty) {
      _clearEmphasis();
      return const SizedBox.shrink();
    }
    return widget.previewStyle == DockPreviewStyle.stack
        ? _buildPreviewStack(context, layout, windows)
        : _buildPreviewCards(context, layout, windows);
  }

  Widget _buildPreviewCards(
    BuildContext context,
    OverlayChildLayoutInfo layout,
    List<ApplicationWindow> windows,
  ) {
    final geometry = _geometry(layout);
    final output = geometry.output;
    final theme = context.shellTheme;
    final side = widget.position.isVertical;
    final available = math.max(0.0, output.width - 16);
    final maxHeight = math.min(
      200.0,
      side
          ? math.max(0.0, output.height - 16)
          : widget.position == DockPosition.top
          ? math.max(0.0, output.bottom - geometry.anchor.bottom - 40)
          : math.max(0.0, geometry.anchor.top - output.top - 40),
    );
    if (available <= 0 || maxHeight <= 0) {
      _clearEmphasis();
      return const SizedBox.shrink();
    }
    final arch = KitStyle.of(context).archetype;
    final headerOnTop = _isTaskbar;
    final cardRadius = arch == KitShellArchetype.windows
        ? 8.0
        : arch == KitShellArchetype.plasma
        ? 6.0
        : headerOnTop
        ? 8.0
        : 16.0;
    final sizes = [
      for (final window in windows)
        _previewSize(
          window.previewSize,
          math.min(widget.previewThumbSize, available),
          maxHeight,
        ),
    ];
    final cols = math.max(
      1,
      math.min(windows.length, widget.previewMaxColumns),
    );
    final rows = (windows.length / cols).ceil();
    final cardHeight = sizes
        .map((size) => size.height + (headerOnTop ? 30 : 22))
        .reduce(math.max);
    final rowWidths = <double>[
      for (var r = 0; r < rows; r++)
        () {
          final start = r * cols;
          final end = math.min(windows.length, start + cols);
          var w = 0.0;
          for (var i = start; i < end; i++) {
            w += sizes[i].width;
          }
          return w + (end - start - 1) * 8;
        }(),
    ];
    final contentWidth = rowWidths.reduce(math.max);
    final width = math.min(available, contentWidth + 16);
    final maxPanelHeight = side
        ? math.max(0.0, output.height - 16)
        : widget.position == DockPosition.top
        ? math.max(0.0, output.bottom - geometry.anchor.bottom - 24)
        : math.max(0.0, geometry.anchor.top - output.top - 24);
    final desiredHeight = rows * cardHeight + (rows - 1) * 8 + 16;
    final height = math.min(maxPanelHeight, desiredHeight);
    final left = switch (widget.position) {
      DockPosition.bottom || DockPosition.top =>
        (geometry.anchor.center.dx - width / 2).clamp(
          output.left + 8,
          math.max(output.left + 8, output.right - width - 8),
        ),
      DockPosition.left => math.max(
        output.left + 8,
        geometry.anchor.right + 12,
      ),
      DockPosition.right => math.max(
        output.left + 8,
        geometry.anchor.left - width - 12,
      ),
    };
    final top =
        (widget.position == DockPosition.bottom
                ? geometry.anchor.top - height - 12
                : widget.position == DockPosition.top
                ? geometry.anchor.bottom + 12
                : geometry.anchor.center.dy - height / 2)
            .clamp(
              output.top + 8,
              math.max(output.top + 8, output.bottom - height - 8),
            );
    final panel = Rect.fromLTWH(left.toDouble(), top.toDouble(), width, height);
    return Stack(
      children: [
        _bridgeStrip(_bridgeRect(panel, geometry.anchor, output)),
        Positioned.fromRect(
          rect: panel,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: 1),
            duration: KitMotion.duration(
              context,
              KitMotion.enterLarge,
            ),
            curve: KitMotion.outCubic,
            builder: (context, t, child) => Transform.scale(
              scale: 0.96 + 0.04 * t,
              alignment: switch (widget.position) {
                DockPosition.bottom => Alignment.bottomCenter,
                DockPosition.top => Alignment.topCenter,
                DockPosition.left => Alignment.centerLeft,
                DockPosition.right => Alignment.centerRight,
              },
              child: child,
            ),
            child: ShellInputRegion(
              debugLabel: 'Dock window previews',
              child: MouseRegion(
                onEnter: (_) => _setPreviewsHovered(true),
                onExit: (_) => _setPreviewsHovered(false),
                child: GlassCard(
                  tier: headerOnTop ? KitTier.popover : KitTier.menu,
                  radius: cardRadius,
                  blurStrength: 0.65,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: SingleChildScrollView(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var r = 0; r < rows; r++) ...[
                              if (r > 0) const SizedBox(height: 8),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  for (
                                    var index = r * cols;
                                    index <
                                        math.min(windows.length, (r + 1) * cols);
                                    index++
                                  ) ...[
                                    if (index > r * cols)
                                      const SizedBox(width: 8),
                                    SizedBox(
                                      width: sizes[index].width,
                                      height: cardHeight,
                                      child: _buildPreviewCard(
                                        context,
                                        theme: theme,
                                        arch: arch,
                                        window: windows[index],
                                        headerOnTop: headerOnTop,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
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
      ],
    );
  }

  String? _workspaceBadgeLabel(ApplicationWindow window) {
    final ws = _offWorkspaceOf(window);
    if (ws == null) return null;
    final chinese = Localizations.localeOf(context).languageCode == 'zh';
    return chinese ? '工作区 $ws' : 'WS $ws';
  }

  Widget _buildPreviewCard(
    BuildContext context, {
    required ShellThemeData theme,
    required KitShellArchetype arch,
    required ApplicationWindow window,
    required bool headerOnTop,
  }) {
    final workspaceTag = _workspaceBadgeLabel(window);
    return MouseRegion(
      onEnter: (_) => _previewHover(window.id, inside: true),
      onExit: (_) => _previewHover(window.id, inside: false),
      child: Semantics(
        label: window.title,
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _activateWindow(window.id),
          onTertiaryTapUp: widget.previewMiddleClose
              ? (_) => widget.onCloseWindows([window.id])
              : null,
          child: headerOnTop
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Windows 11 Fluent / Plasma top title bar:
                    // small icon + left-aligned title + optional × close button.
                    SizedBox(
                      height: 24,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: widget.services.buildApplicationIcon(
                              context,
                              widget.appId,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              window.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.text.systemBarCaption.inLook.copyWith(
                                fontSize: 11.5,
                                color: theme.colors.textPrimary,
                              ),
                            ),
                          ),
                          if (widget.previewShowCloseButton) ...[
                            const SizedBox(width: 4),
                            _WindowsPreviewCloseButton(
                              dangerRed: arch == KitShellArchetype.windows,
                              hitSlop: widget.touchHitSlop,
                              onTap: () => widget.onCloseWindows([window.id]),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _PreviewFrame(
                            radius: BorderRadius.circular(
                              arch == KitShellArchetype.windows ? 4 : 3,
                            ),
                            hovered: _hoverPreview == window.id,
                            active: window.active,
                            accent: theme.kitAccent,
                            child: ColoredBox(
                              color: theme.cardColor(
                                theme.colors.surfaceContainerHigh,
                              ),
                              child: widget.services.buildWindowPreview(
                                context,
                                window.id,
                              ),
                            ),
                          ),
                          if (workspaceTag != null)
                            Positioned(
                              top: 4,
                              left: 4,
                              child: _PreviewWorkspaceBadge(
                                label: workspaceTag,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _PreviewFrame(
                            radius: BorderRadius.circular(
                              kitStyle.value.radius(theme, 10),
                            ),
                            hovered: _hoverPreview == window.id,
                            accent: theme.kitAccent,
                            child: ColoredBox(
                              color: theme.cardColor(
                                theme.colors.surfaceContainerHigh,
                              ),
                              child: widget.services.buildWindowPreview(
                                context,
                                window.id,
                              ),
                            ),
                          ),
                          if (workspaceTag != null)
                            Positioned(
                              top: 4,
                              left: 4,
                              child: _PreviewWorkspaceBadge(
                                label: workspaceTag,
                              ),
                            ),
                          if (widget.previewShowCloseButton &&
                              (_hoverPreview == window.id ||
                                  _touchOpenedPreviews))
                            Positioned(
                              top: 4,
                              right: 4,
                              child: _PreviewCloseButton(
                                hitSlop: widget.touchHitSlop,
                                onTap: () => widget.onCloseWindows([window.id]),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      window.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: theme.text.systemBarCaption.inLook.copyWith(
                        color: theme.colors.textPrimary,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  /// The vertical style: a narrow column of rows anchored to the icon, each
  /// row a thumbnail with its title underneath and a close badge on hover.
  /// Omarchy's dock opens it after 300 ms, grows it out of the dock edge over
  /// 140 ms, and keeps it open for a single window too.
  Widget _buildPreviewStack(
    BuildContext context,
    OverlayChildLayoutInfo layout,
    List<ApplicationWindow> windows,
  ) {
    final geometry = _geometry(layout);
    final output = geometry.output;
    final theme = context.shellTheme;
    final side = widget.position.isVertical;
    const pad = 6.0;
    const gap = 6.0;
    const titleHeight = 15.0;
    final thumbWidth = math.min(
      widget.previewThumbSize,
      math.max(110.0, output.width - 32),
    );
    final maxThumbHeight = side
        ? math.max(
            0.0,
            (output.height - 48) / windows.length - titleHeight - gap,
          )
        : widget.position == DockPosition.top
        ? math.max(
            0.0,
            (output.bottom - geometry.anchor.bottom - 24) / windows.length -
                titleHeight -
                gap,
          )
        : math.max(
            0.0,
            (geometry.anchor.top - output.top - 24) / windows.length -
                titleHeight -
                gap,
          );
    if (maxThumbHeight <= 0) {
      _clearEmphasis();
      return const SizedBox.shrink();
    }
    final sizes = [
      for (final window in windows)
        _previewSize(window.previewSize, thumbWidth, maxThumbHeight),
    ];
    final width = sizes.map((size) => size.width).reduce(math.max) + pad * 2;
    final height =
        sizes.fold<double>(
          0.0,
          (sum, size) => sum + size.height + titleHeight,
        ) +
        gap * (sizes.length - 1) +
        pad * 2;
    final left = switch (widget.position) {
      DockPosition.bottom || DockPosition.top =>
        (geometry.anchor.center.dx - width / 2).clamp(
          output.left + 8,
          math.max(output.left + 8, output.right - width - 8),
        ),
      DockPosition.left => math.max(
        output.left + 8,
        geometry.anchor.right + 12,
      ),
      DockPosition.right => math.max(
        output.left + 8,
        geometry.anchor.left - width - 12,
      ),
    };
    final top =
        (side
                ? geometry.anchor.center.dy - height / 2
                : widget.position == DockPosition.top
                ? geometry.anchor.bottom + 12
                : geometry.anchor.top - height - 12)
            .clamp(
              output.top + 8,
              math.max(output.top + 8, output.bottom - height - 8),
            );
    final panel = Rect.fromLTWH(left.toDouble(), top.toDouble(), width, height);
    return Stack(
      children: [
        _bridgeStrip(_bridgeRect(panel, geometry.anchor, output)),
        Positioned.fromRect(
          rect: panel,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: 1),
            duration: KitMotion.duration(
              context,
              KitMotion.enterLarge,
            ),
            curve: KitMotion.outCubic,
            builder: (context, t, child) => Transform.scale(
              scale: 0.96 + 0.04 * t,
              alignment: switch (widget.position) {
                DockPosition.bottom => Alignment.bottomCenter,
                DockPosition.top => Alignment.topCenter,
                DockPosition.left => Alignment.centerLeft,
                DockPosition.right => Alignment.centerRight,
              },
              child: child,
            ),
            child: ShellInputRegion(
              debugLabel: 'Dock window previews',
              child: MouseRegion(
                onEnter: (_) => _setPreviewsHovered(true),
                onExit: (_) => _setPreviewsHovered(false),
                child: GlassCard(
                  radius: 16,
                  blurStrength: 0.65,
                  child: Padding(
                    padding: const EdgeInsets.all(pad),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (index, window) in windows.indexed) ...[
                          if (index > 0) const SizedBox(height: gap),
                          SizedBox(
                            height: sizes[index].height + titleHeight,
                            child: _PreviewRow(
                              window: window,
                              radius: BorderRadius.circular(kitStyle.value.radius(theme, 10)),
                              titleStyle: theme.text.systemBarCaption.inLook.copyWith(
                                color: theme.colors.textPrimary,
                              ),
                              preview: widget.services.buildWindowPreview(
                                context,
                                window.id,
                              ),
                              onActivate: () => _activateWindow(window.id),
                              onClose: () => widget.onCloseWindows([window.id]),
                              showCloseButton: widget.previewShowCloseButton,
                              alwaysShowCloseButton: _touchOpenedPreviews,
                              hitSlop: widget.touchHitSlop,
                              middleClose: widget.previewMiddleClose,
                              hovered: _hoverPreview == window.id,
                              workspaceTag: _workspaceBadgeLabel(window),
                              onHover: (inside) =>
                                  _previewHover(window.id, inside: inside),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
