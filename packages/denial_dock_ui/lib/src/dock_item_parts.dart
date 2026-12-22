part of 'dock_item.dart';

/// One row of the vertical preview style. The close badge only appears while
/// the row is hovered, so the column stays quiet.
class _PreviewRow extends StatelessWidget {
  const _PreviewRow({
    required this.window,
    required this.radius,
    required this.hovered,
    required this.titleStyle,
    required this.preview,
    required this.onActivate,
    required this.onClose,
    required this.showCloseButton,
    this.alwaysShowCloseButton = false,
    this.hitSlop = 0,
    required this.middleClose,
    required this.onHover,
    this.workspaceTag,
  });

  final bool showCloseButton;
  final bool alwaysShowCloseButton;
  final double hitSlop;
  final bool middleClose;

  final ApplicationWindow window;
  final BorderRadius radius;
  final bool hovered;
  final Widget preview;
  final TextStyle titleStyle;
  final VoidCallback onActivate;
  final VoidCallback onClose;
  final ValueChanged<bool> onHover;
  final String? workspaceTag;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return MouseRegion(
      onEnter: (_) => onHover(true),
      onExit: (_) => onHover(false),
      child: Semantics(
        label: window.title,
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onActivate,
          onTertiaryTapUp: middleClose ? (_) => onClose() : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: _PreviewFrame(
                        radius: radius,
                        hovered: hovered,
                        accent: theme.kitAccent,
                        child: ColoredBox(
                          color: theme.cardColor(
                            theme.colors.surfaceContainerHigh,
                          ),
                          child: preview,
                        ),
                      ),
                    ),
                    if (workspaceTag != null)
                      Positioned(
                        top: 4,
                        left: 4,
                        child: _PreviewWorkspaceBadge(label: workspaceTag!),
                      ),
                    if (showCloseButton && (hovered || alwaysShowCloseButton))
                      Positioned(
                        top: 4,
                        right: 4,
                        child: _PreviewCloseButton(
                          hitSlop: hitSlop,
                          onTap: onClose,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 11,
                child: Text(
                  window.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: titleStyle.copyWith(fontSize: 11),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PreviewWorkspaceBadge extends StatelessWidget {
  const _PreviewWorkspaceBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xA6000000),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: const Color(0x2EFFFFFF),
          width: 0.6,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        child: Text(
          label,
          maxLines: 1,
          style: const TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            color: Color(0xFFFFFFFF),
            height: 1.05,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    ),
  );
}

/// One thumbnail; the pointer resting on it lifts it and draws an accent ring.
class _PreviewFrame extends StatelessWidget {
  const _PreviewFrame({
    required this.radius,
    required this.hovered,
    required this.accent,
    required this.child,
    this.active = false,
  });

  final BorderRadius radius;
  final bool hovered;
  final bool active;
  final Color accent;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: hovered ? 1 : 0),
      duration: KitMotion.duration(context, KitMotion.fade),
      curve: KitMotion.outCubic,
      builder: (context, t, child) => Transform.scale(
        scale: 1 + 0.02 * t,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipRRect(borderRadius: radius, child: child),
            if (active || t > 0)
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(
                      color: accent.withValues(
                        alpha: math.max(active ? 0.42 : 0.0, 0.9 * t),
                      ),
                      width: t > 0 ? 1.5 : 1,
                    ),
                  ),
                ),
              ),
            if (active)
              Positioned(
                left: 14,
                right: 14,
                bottom: 2,
                child: IgnorePointer(
                  child: Container(
                    height: 2,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      child: child,
    );
  }
}

class _PreviewCloseButton extends StatelessWidget {
  const _PreviewCloseButton({required this.onTap, this.hitSlop = 0});

  final VoidCallback onTap;
  final double hitSlop;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final chinese = kitIsChinese(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.all(hitSlop.clamp(0.0, 12.0)),
        child: Semantics(
          label: chinese ? '关闭窗口' : 'Close window',
          button: true,
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              borderRadius: kitStyle.value.disc(18),
              color: theme.colors.background.withValues(alpha: 0.72),
              border: Border.all(color: theme.colors.hairline),
            ),
            child: Icon(
              Icons.close_rounded,
              size: 11,
              color: theme.colors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// One running marker. It grows in when its window appears, and its colour
/// eases when the application comes to the front or leaves it, so the row of
/// markers never blinks.
class _Dot extends StatelessWidget {
  const _Dot({required this.width, required this.height, required this.color});

  final double width;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(begin: 0, end: 1),
    duration: KitMotion.duration(context, KitMotion.fill),
    // Only a liquid look lets the marker pop past its size.
    curve: KitMotion.growCurve(context),
    builder: (context, grown, child) => Transform.scale(
      scale: grown,
      child: Opacity(opacity: grown.clamp(0.0, 1.0), child: child),
    ),
    child: TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: color),
      duration: KitMotion.duration(context, KitMotion.fill),
      curve: KitMotion.out,
      // The length eases too, so the marker of an application coming to
      // the front stretches into place; a liquid look lets it overshoot.
      builder: (context, shade, _) => AnimatedContainer(
        duration: KitMotion.duration(context, KitMotion.swap),
        curve: KitMotion.growCurve(context),
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(
            KitStyle.of(context).pill(math.min(width, height)),
          ),
          color: shade ?? color,
        ),
      ),
    ),
  );
}

/// The bar an application's own progress fills across the foot of its icon.
class _Progress extends StatelessWidget {
  const _Progress({
    required this.value,
    required this.height,
    required this.track,
    required this.fill,
  });

  final double value;
  final double height;
  final Color track;
  final Color fill;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(kitStyle.value.pill(height)),
    child: SizedBox(
      height: height,
      child: ColoredBox(
        color: track,
        child: FractionallySizedBox(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: value.clamp(0.0, 1.0),
          child: ColoredBox(color: fill),
        ),
      ),
    ),
  );
}

/// The unread count macOS paints on an icon's corner: a red pill that stays
/// round until the number needs room.
class _Badge extends StatelessWidget {
  const _Badge({required this.count, required this.size, required this.style});

  final int count;
  final double size;
  final TextStyle style;

  static const Color _red = Color(0xFFFF3B30);

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(minWidth: size, minHeight: size),
    padding: EdgeInsets.symmetric(horizontal: size * 0.28),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: _red,
      borderRadius: BorderRadius.circular(kitStyle.value.pill(size)),
    ),
    child: Text(
      count > 99 ? '99+' : '$count',
      maxLines: 1,
      style: style.copyWith(
        color: const Color(0xFFFFFFFF),
        fontSize: size * 0.52,
        fontWeight: FontWeight.w700,
        height: 1,
      ),
    ),
  );
}

Size _previewSize(Size source, double maxWidth, double maxHeight) {
  final ratio = !source.isEmpty && source.isFinite ? source.aspectRatio : 1.5;
  final height = math.min(maxHeight, maxWidth / ratio);
  return Size(height * ratio, height);
}

/// Top-right close button inside Windows 11 Fluent / Plasma taskbar window
/// thumbnail previews; highlights red (`#c42b1c`) on hover in Windows 11.
class _WindowsPreviewCloseButton extends StatefulWidget {
  const _WindowsPreviewCloseButton({
    required this.onTap,
    this.dangerRed = true,
    this.hitSlop = 0,
  });

  final VoidCallback onTap;
  final bool dangerRed;
  final double hitSlop;

  @override
  State<_WindowsPreviewCloseButton> createState() =>
      _WindowsPreviewCloseButtonState();
}

class _WindowsPreviewCloseButtonState
    extends State<_WindowsPreviewCloseButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final bg = _hovered
        ? (widget.dangerRed
              ? const Color(0xffc42b1c)
              : theme.colors.textPrimary.withValues(alpha: 0.14))
        : const Color(0x00000000);
    final fg = _hovered && widget.dangerRed
        ? const Color(0xffffffff)
        : theme.colors.textSecondary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: widget.hitSlop * 0.4),
          child: Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Icon(Icons.close_rounded, size: 13, color: fg),
          ),
        ),
      ),
    );
  }
}

extension _DockItemInteractions on _DockItemWidgetState {
  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final action = widget.scrollAction;
    if (action == DockScrollAction.nothing) return;
    if (action == DockScrollAction.cycleWindows && widget.windows.isEmpty) {
      return;
    }
    if (action == DockScrollAction.switchWorkspace &&
        widget.workspaceStatus.count <= 1) {
      return;
    }
    if (action == DockScrollAction.volume && widget.onAdjustVolume == null) {
      return;
    }
    final step = widget.scrollGate.feed(
      event.scrollDelta.dy,
      event.timeStamp.inMilliseconds,
    );
    if (step == null) return;
    final direction = widget.scrollReversed ? -step : step;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      switch (action) {
        case DockScrollAction.nothing:
          return;
        case DockScrollAction.cycleWindows:
          final windows = _cycleWindows;
          final next = DockClick.scrollIndex(
            count: windows.length,
            activeIndex: DockClick.activeIndex(
              windows.map((window) => window.active),
            ),
            down: direction > 0,
          );
          if (next != null) _requestActivateWindow(windows[next].id);
        case DockScrollAction.switchWorkspace:
          final status = widget.workspaceStatus;
          final target = nextWorkspace(
            count: status.count,
            active: status.active,
            step: direction,
            wrap: widget.scrollWraps,
          );
          if (target == null) return;
          widget.services.switchWorkspace(
            monitorId: widget.monitorId,
            workspaceId: target,
          );
        case DockScrollAction.volume:
          widget.onAdjustVolume?.call(direction);
      }
    });
  }

  bool get _isTaskbar {
    final term = KitStyle.of(context).chrome.dockTerminology;
    return widget.dockShape == DockShape.bar ||
        term == KitDockTerminology.taskbar ||
        term == KitDockTerminology.panel;
  }

  /// Taskbar styles and stacked previews open on any running app (`>= 1`
  /// window); standard floating cards open when an app has `>= 2` windows.
  bool get _wantsPreviews =>
      widget.hoverPreviews &&
      ((_isTaskbar || widget.previewStyle == DockPreviewStyle.stack)
          ? widget.windows.isNotEmpty
          : widget.windows.length > 1);

  void _enter() {
    _hidePreviewTimer?.cancel();
    _hidePreviewTimer = null;
    _hoverRestPoint = null;
    if (!_itemHovered && !widget.dragging) {
      _itemHovered = true;
      switch (widget.hoverAnimationStyle) {
        case DockHoverAnimationStyle.hop:
          if (!widget.motion.reduced) {
            unawaited(_hoverAnim.forward(from: 0));
          }
        case DockHoverAnimationStyle.pulse:
          unawaited(_hoverAnim.repeat(reverse: true));
        case DockHoverAnimationStyle.magnify || DockHoverAnimationStyle.none:
          break;
      }
    }
    if (widget.dragging || _menuOpen || !_wantsPreviews) return;
    // Every icon waits out its own dwell; a neighbour that opened at once
    // flashed a panel for each icon the pointer crossed.
    if (_showPreviewTimer == null) _armPreviewTimer();
  }

  void _armPreviewTimer() {
    _showPreviewTimer?.cancel();
    _showPreviewTimer = Timer(Duration(milliseconds: widget.previewDelayMs), () {
      _showPreviewTimer = null;
      if (mounted && _wantsPreviews) _showPreviews();
    });
  }

  /// Restarts the dwell while the pointer is still travelling, so the clock
  /// measures rest instead of approach.
  void _restartPreviewOnMove(PointerHoverEvent event) {
    if (_showPreviewTimer == null || _previewsOpen) return;
    final last = _hoverRestPoint;
    _hoverRestPoint = event.position;
    if (last == null) return;
    if ((event.position - last).distance < _hoverRestExtent) return;
    _armPreviewTimer();
  }

  bool get _previewsHovered => _previewHoverDepth > 0;

  void _leave() {
    _showPreviewTimer?.cancel();
    _showPreviewTimer = null;
    if (_itemHovered) {
      _itemHovered = false;
      if (widget.hoverAnimationStyle == DockHoverAnimationStyle.pulse) {
        _hoverAnim
          ..stop()
          ..value = 0;
      }
    }
    if (!_previewsOpen) return;
    _scheduleHide();
  }

  /// Closes the panel shortly after the pointer leaves it, so the next icon's
  /// panel has to wait out its own dwell. Handing the open panel over instead
  /// left it on screen through that dwell and the swap read as no delay.
  void _scheduleHide() {
    _hidePreviewTimer?.cancel();
    _hidePreviewTimer = Timer(const Duration(milliseconds: 120), () {
      _hidePreviewTimer = null;
      if (!mounted || !_previewsOpen) return;
      if (_previewsHovered) return;
      _closeOverlay();
    });
  }

  void _setPreviewsHovered(bool inside) {
    final was = _previewsHovered;
    _previewHoverDepth = math.max(0, _previewHoverDepth + (inside ? 1 : -1));
    if (_previewsHovered) {
      _hidePreviewTimer?.cancel();
      _hidePreviewTimer = null;
    } else if (was) {
      _leave();
    }
  }

  void _showPreviews({bool fromTouch = false}) {
    if (_previewsOpen || widget.windows.isEmpty) return;
    _refreshItemState(() {
      _previewsOpen = true;
      _menuOpen = false;
      _touchOpenedPreviews = fromTouch;
      _previewWindows = widget.windows;
    });
    if (!_portal.isShowing) _portal.show();
    if (widget.previewStyle == DockPreviewStyle.stack) {
      widget.onPreviewOwnerChanged(widget.appId);
    }
    widget.onOverlayChanged(true);
  }

  void _openMenu() {
    _showPreviewTimer?.cancel();
    _showPreviewTimer = null;
    _hidePreviewTimer?.cancel();
    _clearEmphasis();
    if (!_focus.hasFocus) {
      _menuRequestedFocus = true;
    }
    _refreshItemState(() {
      _menuOpen = true;
      _previewsOpen = false;
      _keyFocused = false;
    });
    if (!_portal.isShowing) _portal.show();
    _focus.requestFocus();
    widget.onOverlayChanged(true);
    if (widget.showDesktopActions &&
        (_desktopActions == null ||
            _desktopActionsLocale != _effectiveDesktopActionsLocale())) {
      unawaited(_loadDesktopActions());
    }
    if (!_desktopFileProbed) {
      unawaited(_loadDesktopFilePath());
    }
    unawaited(_loadRecentDocs());
  }

  Future<void> _loadDesktopFilePath() async {
    _desktopFileProbed = true;
    final path = await DesktopActions.findFilePath([
      ?widget.launchId,
      widget.appId,
    ]);
    if (!mounted || path == null) return;
    final autostart = await DesktopActions.isAutostartEnabled(path);
    if (!mounted) return;
    _refreshItemState(() {
      _desktopFilePath = path;
      _autostartEnabled = autostart;
    });
  }

  Future<void> _toggleAutostart() async {
    final path = _desktopFilePath;
    if (path == null) return;
    final next = !_autostartEnabled;
    final ok = await DesktopActions.setAutostartEnabled(path, enabled: next);
    if (ok && mounted) {
      _refreshItemState(() => _autostartEnabled = next);
    }
  }

  Future<void> _loadRecentDocs() async {
    final docs = await DockRecentDocs.loadForApp(
      appId: widget.appId,
      name: widget.name,
    );
    if (!mounted) return;
    if (docs.length != _recentDocs.length ||
        (docs.isNotEmpty &&
            (_recentDocs.isEmpty || docs.first.path != _recentDocs.first.path))) {
      _refreshItemState(() => _recentDocs = docs);
    }
  }

  String _effectiveDesktopActionsLocale() {
    final override = kitLocaleOverride.value.trim();
    final locale = Localizations.maybeLocaleOf(context);
    final country = locale?.countryCode;
    return override.isNotEmpty
        ? (override == 'zh' ? 'zh_CN' : override)
        : (locale == null
              ? 'en'
              : (country == null || country.isEmpty
                    ? locale.languageCode
                    : '${locale.languageCode}_$country'));
  }

  Future<void> _loadDesktopActions() async {
    final effectiveLocale = _effectiveDesktopActionsLocale();
    final actions = await DesktopActions.load(
      [?widget.launchId, widget.appId],
      locale: effectiveLocale,
    );
    if (!mounted) return;
    _refreshItemState(() {
      _desktopActions = actions;
      _desktopActionsLocale = effectiveLocale;
    });
  }


  void _minimizeAll() {
    for (final window in widget.windows) {
      widget.services.minimizeWindow(window.id);
    }
    _closeOverlay();
  }

  void _showAllWindows() {
    for (final window in widget.windows) {
      _requestActivateWindow(window.id);
    }
    _closeOverlay();
  }

  void _requestActivateWindow(int id) {
    final handler = widget.onActivateWindow;
    if (handler != null) {
      handler(id);
    } else {
      widget.services.activateWindow(id);
    }
  }

  int? _offWorkspaceOf(ApplicationWindow window) {
    if (widget.workspaceStatus.count <= 1) return null;
    final ws = widget.workspaceByWindowId[window.id];
    if (ws == null || ws <= 0 || ws == widget.workspaceStatus.active) {
      return null;
    }
    return ws;
  }

  void _activateWindow(int id) {
    _requestActivateWindow(id);
    _closeOverlay();
  }

  /// The pointer reaching a window's preview, in either preview style.
  ///
  /// The accent ring marks the preview under the pointer and always shows: it
  /// says where the pointer is, which is useful whether or not the window
  /// takes focus.
  ///
  /// [DockSettings.previewHover] decides the rest. Highlighting fades the
  /// other windows and leaves focus and stacking alone, so moving away puts
  /// everything back; focusing switches for good.
  void _previewHover(int id, {required bool inside}) {
    _hoverSwitchTimer?.cancel();
    _hoverSwitchTimer = null;
    if (inside) {
      if (_hoverPreview != id) _refreshItemState(() => _hoverPreview = id);
      if (widget.previewHover == DockPreviewHover.nothing) return;
      if (widget.previewHover == DockPreviewHover.highlight) {
        _emphasisEnter(id);
        return;
      }
      // Windows and macOS never raise a window just because the pointer
      // crossed its thumbnail; a pointer sweeping the panel would otherwise
      // raise every window it passed. The ring follows at once, the switch
      // waits for the pointer to settle.
      _hoverSwitchTimer = Timer(
        Duration(milliseconds: widget.previewHoverDelayMs),
        () {
          _hoverSwitchTimer = null;
          if (!mounted || !_previewsOpen || _hoverPreview != id) return;
          _emphasisEnter(id);
          _requestActivateWindow(id);
        },
      );
      return;
    }
    if (_hoverPreview == id) _refreshItemState(() => _hoverPreview = null);
    _emphasisLeave(id);
  }

  void _emphasisEnter(int id) {
    final ws = widget.workspaceByWindowId[id];
    if (ws != null &&
        ws > 0 &&
        widget.workspaceStatus.active > 0 &&
        ws != widget.workspaceStatus.active) {
      return;
    }
    if (_emphasisWindow == id) return;
    _clearEmphasis();
    _emphasisWindow = id;
    _emphasisTimer = Timer(
      Duration(milliseconds: widget.previewHoverDelayMs),
      () {
        if (!mounted || _emphasisWindow != id) return;
        _emphasisRelease = widget.services.emphasizeWindow(
          id,
          monitorId: widget.monitorId,
        );
      },
    );
  }

  void _emphasisLeave(int id) {
    if (_emphasisWindow == id) _clearEmphasis();
  }

  void _clearEmphasis() {
    _hoverSwitchTimer?.cancel();
    _hoverSwitchTimer = null;
    _emphasisTimer?.cancel();
    _emphasisTimer = null;
    _emphasisWindow = null;
    _hoverPreview = null;
    final release = _emphasisRelease;
    _emphasisRelease = null;
    release?.call();
  }

  /// The running marker, resting on the plate under the icon. Dots count
  /// windows, up to three, as macOS does; a line is one bar the width of the
  /// icon, as GNOME and Plasma draw it; a pill is one short capsule. The
  /// marker of the application in front is longer where the look says so.
  Widget _buildIndicator({
    required Color color,
    required int count,
    required DockIndicatorStyle style,
    required bool front,
  }) {
    final metrics = widget.metrics;
    final bar =
        style == DockIndicatorStyle.line ||
        style == DockIndicatorStyle.segments;
    // A bar as thick as a dot would be a slab.
    final baseThickness = bar
        ? math.min(metrics.markerSize, 3.0)
        : metrics.markerSize;
    final thickness = baseThickness * widget.indicatorSize;
    // How far past the icon's edge the marker's far side lies.
    final reach = widget.markerOffset + thickness / 2;
    final horizontal = !widget.position.isVertical;
    final square = KitStyle.of(context).square;
    Widget along(Widget child, {double inset = 0}) {
      if (widget.indicatorPosition == DockIndicatorPosition.underIcon) {
        return switch (widget.position) {
          DockPosition.bottom => Positioned(
            left: inset,
            right: inset,
            bottom: 1,
            height: thickness,
            child: child,
          ),
          DockPosition.top => Positioned(
            left: inset,
            right: inset,
            top: 1,
            height: thickness,
            child: child,
          ),
          DockPosition.left => Positioned(
            top: inset,
            bottom: inset,
            left: 1,
            width: thickness,
            child: child,
          ),
          DockPosition.right => Positioned(
            top: inset,
            bottom: inset,
            right: 1,
            width: thickness,
            child: child,
          ),
        };
      }
      final opposite =
          widget.indicatorPosition == DockIndicatorPosition.opposite;
      return switch (widget.position) {
        DockPosition.bottom => Positioned(
          left: inset,
          right: inset,
          top: opposite ? -reach : null,
          bottom: opposite ? null : -reach,
          height: thickness,
          child: child,
        ),
        DockPosition.top => Positioned(
          left: inset,
          right: inset,
          bottom: opposite ? -reach : null,
          top: opposite ? null : -reach,
          height: thickness,
          child: child,
        ),
        DockPosition.left => Positioned(
          top: inset,
          bottom: inset,
          right: opposite ? -reach : null,
          left: opposite ? null : -reach,
          width: thickness,
          child: child,
        ),
        DockPosition.right => Positioned(
          top: inset,
          bottom: inset,
          left: opposite ? -reach : null,
          right: opposite ? null : -reach,
          width: thickness,
          child: child,
        ),
      };
    }
    if (bar) {
      final pieces = style == DockIndicatorStyle.segments
          ? math.min(4, math.max(1, count))
          : 1;
      final piece = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(square ? 0 : thickness / 2),
          color: color,
        ),
      );
      // One piece per window, as Windows' taskbar splits its underline.
      final bar = pieces == 1
          ? piece
          : Flex(
              direction: horizontal ? Axis.horizontal : Axis.vertical,
              children: [
                for (var i = 0; i < pieces; i++) ...[
                  if (i > 0) SizedBox.square(dimension: thickness),
                  Expanded(child: piece),
                ],
              ],
            );
      // A task button's bar runs under the whole button.
      return along(bar, inset: widget.title == null ? widget.size * 0.22 : 8);
    }
    final dashes = style == DockIndicatorStyle.dashes;
    final pill = style == DockIndicatorStyle.pill;
    final dotCount = pill
        ? 1
        : dashes
        ? math.min(4, math.max(1, count))
        : (widget.multiWindowDots ? math.min(3, math.max(1, count)) : 1);
    final stretch = front && dotCount == 1 ? metrics.markerFrontStretch : 1.0;
    final length =
        (dashes
            ? thickness * 2.2
            : pill
            ? metrics.markerLength * widget.indicatorSize
            : thickness) *
        stretch;
    final spacing = thickness * 0.45;
    return along(
      Center(
        child: Flex(
          direction: horizontal ? Axis.horizontal : Axis.vertical,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < dotCount; i++) ...[
              if (i > 0) SizedBox.square(dimension: spacing),
              _Dot(
                width: horizontal ? length : thickness,
                height: horizontal ? thickness : length,
                color: color,
              ),
            ],
          ],
        ),
      ),
    );
  }

}
