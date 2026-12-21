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

  Widget _buildMenu(BuildContext context, OverlayChildLayoutInfo layout) {
    final geometry = _geometry(layout);
    final output = geometry.output;
    final theme = context.shellTheme;
    final colors = theme.colors;
    final style = KitStyle.of(context);
    final chrome = style.chrome;
    final isTaskbarMenu = chrome.dockTerminology == KitDockTerminology.taskbar;
    final isTaskbarBar = widget.dockShape == DockShape.bar;
    final flatDesktopMenu =
        chrome.dockTerminology != KitDockTerminology.dock || isTaskbarBar;
    final pack = PresetDockMenuPacks.resolve(style.archetype);
    final isFinderMapped =
        kitDockFinderStyle.value && isDockFileManagerAppId(widget.appId);
    final homeDir = Platform.environment['HOME'] ?? '/';
    final zh = kitIsChinese(context);
    final finderActions = isFinderMapped
        ? <DesktopAction>[
            DesktopAction(
              id: 'finder-new-window',
              name: zh ? '新建访达窗口' : 'New Finder Window',
              argv: <String>['xdg-open', homeDir],
            ),
            DesktopAction(
              id: 'finder-go-downloads',
              name: zh ? '前往下载文件夹' : 'Go to Downloads',
              argv: <String>['xdg-open', '$homeDir/Downloads'],
            ),
          ]
        : const <DesktopAction>[];
    final combinedActions = <DesktopAction>[
      ...finderActions,
      ...(_desktopActions ?? const <DesktopAction>[]),
    ];
    final menuData = DockAppMenuData(
      appId: widget.appId,
      launchId: widget.launchId,
      name: isFinderMapped ? (zh ? '访达' : 'Finder') : widget.name,
      pinned: widget.pinned,
      windows: widget.windows,
      shownWindows: _shownWindows,
      desktopActions: combinedActions,
      recentDocs: _recentDocs,
      desktopFilePath: _desktopFilePath,
      autostartEnabled: _autostartEnabled,
      workspaceStatus: widget.workspaceStatus,
      workspaceByWindowId: widget.workspaceByWindowId,
      outputs: widget.outputs,
      monitorId: widget.monitorId,
      dockShape: widget.dockShape,
      showDesktopActions: widget.showDesktopActions,
      altPressed: HardwareKeyboard.instance.isAltPressed,
      offWorkspaceOf: _offWorkspaceOf,
      onCloseMenu: _closeOverlay,
      onActivateWindow: _activateWindow,
      onMinimizeWindow: widget.services.minimizeWindow,
      onMinimizeAll: _minimizeAll,
      onHideOthers: widget.onHideOthers == null
          ? null
          : () {
              _closeOverlay();
              widget.onHideOthers!();
            },
      onShowAll: _showAllWindows,
      onCloseWindows: widget.onCloseWindows,
      onForceQuit: widget.onForceQuit,
      onLaunch: _launch,
      onTogglePin: widget.onTogglePin,
      audioMuted: widget.audioMuted,
      onToggleAudioMute: widget.onToggleAudioMute,
      onToggleAutostart: () => unawaited(_toggleAutostart()),
      onShowPreviews: _showPreviews,
      onMoveToWorkspace: widget.onMoveToWorkspace,
      onMoveToOutput: widget.onMoveToOutput,
      onOpenRecentDoc: (doc) => unawaited(DockExtras.openPath(doc.path)),
      onRunDesktopAction: (action) => unawaited(DesktopActions.run(action)),
      onShowInFiles: () => unawaited(showDockDesktopFileInFiles(_desktopFilePath)),
      appIconBuilder: (context) =>
          widget.services.buildApplicationIcon(context, widget.appId),
    );
    final maxWidth = math.max(0.0, output.width - 16);
    final fitWidth = isTaskbarMenu
        ? 252.0
        : measureDockAppMenuWidth(
            context,
            spec: pack.spec,
            data: menuData,
            minWidth: 102,
            maxWidth: math.min(268.0, maxWidth),
          );
    final width = math.min(fitWidth, maxWidth);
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
    final radius = isTaskbarMenu ? BorderRadius.circular(8) : dockMenuRadius(context);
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
                      padding: EdgeInsets.symmetric(vertical: isTaskbarMenu ? 4 : 6),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          DeclarativeDockAppMenu(
                            spec: pack.spec,
                            data: menuData,
                          ),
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
    final chrome = KitStyle.of(context).chrome;
    final headerOnTop = _isTaskbar;
    final cardRadius = chrome.dockPreviewStyle == KitDockPreviewStyle.windows
        ? chrome.dockPreviewRadius
        : chrome.dockPreviewStyle == KitDockPreviewStyle.plasma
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
                                        chrome: chrome,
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
    final chinese = kitIsChinese(context);
    return chinese ? '工作区 $ws' : 'WS $ws';
  }

  Widget _buildPreviewCard(
    BuildContext context, {
    required ShellThemeData theme,
    required KitChromeSpec chrome,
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
                              dangerRed: chrome.dockPreviewCloseDangerRed,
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
                              chrome.dockPreviewCloseRadius,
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
