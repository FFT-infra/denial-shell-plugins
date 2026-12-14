part of 'dock_container.dart';

enum _SlotKind {
  app,
  appGroup,
  launcher,
  folder,
  file,
  shortcut,
  trash,
  minimized,
  overflow,
  divider,
  spacer,
  part,
}

class _SlotSpec {
  const _SlotSpec({
    required this.kind,
    required this.half,
    this.entry,
    this.appGroup,
    this.folder,
    this.file,
    this.shortcut,
    this.dividerKey,
    this.partId,
    this.minimizedWindow,
    this.overflowEntries = const <int>[],
    this.titled = false,
  });

  /// Whether this is a task button: an application's icon with its
  /// window's title beside it.
  final bool titled;

  final _SlotKind kind;
  final double half;
  final int? entry;
  final DockAppGroup? appGroup;
  final DockFolder? folder;
  final DockFile? file;
  final DockCustomShortcut? shortcut;
  final String? dividerKey;
  final String? partId;
  final ApplicationWindow? minimizedWindow;
  final List<int> overflowEntries;

  /// Whether the slot is one icon: it grows under the pointer and shrinks
  /// with the row.
  bool get growable =>
      kind != _SlotKind.divider &&
      kind != _SlotKind.spacer &&
      kind != _SlotKind.part &&
      !titled;
}

class _DockEntry {
  const _DockEntry({
    required this.appId,
    required this.launchId,
    required this.name,
    required this.windows,
    required this.pin,
    this.suggestion = false,
  });

  final String appId;
  final String? launchId;
  final String name;
  final List<ApplicationWindow> windows;
  final DockPin? pin;

  /// True for an entry the dock only shows because the launcher recorded a
  /// launch, so dragging it out can dismiss it without touching a pin.
  final bool suggestion;

  bool get pinned => pin != null;
}

class _LabelTarget {
  const _LabelTarget({
    required this.key,
    required this.name,
    required this.center,
  });

  final String key;
  final String name;
  final double center;
}

class _LauncherItem extends StatefulWidget {
  const _LauncherItem({
    required this.size,
    required this.lift,
    required this.position,
    required this.label,
    required this.onTap,
    required this.onOpenMenu,
    this.appearance = DockAppearance.macos,
  });

  final double size;
  final double lift;
  final DockPosition position;
  final String label;
  final DockAppearance appearance;
  final VoidCallback onTap;
  final VoidCallback onOpenMenu;

  @override
  State<_LauncherItem> createState() => _LauncherItemState();
}

class _LauncherItemState extends State<_LauncherItem> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  Widget _launcherArtwork(BuildContext context, ShellThemeData theme) {
    final style = KitStyle.of(context);
    return switch (style.dockLauncherIcon) {
      KitDockLauncherIcon.windows => DockWindowsStartIcon(
        size: widget.size,
        pressed: _pressed,
      ),
      KitDockLauncherIcon.gnome => DockGnomeAppsIcon(
        size: widget.size,
        ink: theme.colors.textPrimary,
        pressed: _pressed,
      ),
      KitDockLauncherIcon.plasma => DockPlasmaStartIcon(
        size: widget.size,
        ink: theme.colors.textPrimary,
        accent: style.accent(theme),
        pressed: _pressed,
      ),
      KitDockLauncherIcon.cutefish => DockCutefishLauncherIcon(
        size: widget.size,
        accent: style.accent(theme),
        pressed: _pressed,
      ),
      KitDockLauncherIcon.cosmic => DockTile(
        size: widget.size,
        accent: style.accent(theme),
        pressed: _pressed,
        child: Icon(
          Icons.grid_view_rounded,
          size: widget.size * 0.48,
          color: style.accent(theme),
        ),
      ),
      KitDockLauncherIcon.denial =>
        widget.appearance == DockAppearance.macos
            ? DockLaunchpadIcon(size: widget.size, pressed: _pressed)
            : DockTile(
                size: widget.size,
                accent: theme.kitAccent,
                pressed: _pressed,
                child: SizedBox.square(
                  dimension: widget.size * 0.42,
                  child: CustomPaint(
                    painter: _LauncherGlyphPainter(theme.kitAccent),
                  ),
                ),
              ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return Transform.translate(
      offset: switch (widget.position) {
        DockPosition.bottom => Offset(0, -widget.lift),
        DockPosition.top => Offset(0, widget.lift),
        DockPosition.left => Offset(widget.lift, 0),
        DockPosition.right => Offset(-widget.lift, 0),
      },
      child: Semantics(
        label: widget.label,
        button: true,
        child: Listener(
          onPointerDown: (_) => _setPressed(true),
          onPointerUp: (_) => _setPressed(false),
          onPointerCancel: (_) => _setPressed(false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            onSecondaryTapDown: (_) => widget.onOpenMenu(),
            child: DockIcon.maybeWrap(
              context,
              _launcherArtwork(context, theme),
            ),
          ),
        ),
      ),
    );
  }
}

/// A live thumbnail tile for a minimized window at the accessory end of the
/// dock, with a mini application icon badge in the corner, right-click menu,
/// and reorder actions.
class _MinimizedWindowItem extends StatefulWidget {
  const _MinimizedWindowItem({
    required this.window,
    required this.size,
    required this.cardWidth,
    required this.lift,
    required this.position,
    required this.services,
    required this.monitorBounds,
    required this.zh,
    required this.touchLongPressMs,
    required this.onOverlayChanged,
    required this.onRestore,
    required this.onClose,
    this.onMoveEarlier,
    this.onMoveLater,
    this.locked = false,
    this.onReorderStep,
  });

  final ApplicationWindow window;
  final double size;
  final double cardWidth;
  final double lift;
  final DockPosition position;
  final ShellServices services;
  final Rect monitorBounds;
  final bool zh;
  final int touchLongPressMs;
  final ValueChanged<bool> onOverlayChanged;
  final VoidCallback onRestore;
  final VoidCallback onClose;
  final VoidCallback? onMoveEarlier;
  final VoidCallback? onMoveLater;
  final bool locked;
  final ValueChanged<int>? onReorderStep;

  @override
  State<_MinimizedWindowItem> createState() => _MinimizedWindowItemState();
}

class _MinimizedWindowItemState extends State<_MinimizedWindowItem> {
  final OverlayPortalController _portal = OverlayPortalController();
  bool _pressed = false;
  bool _hovered = false;
  bool _dragging = false;
  double _dragAccum = 0;
  int _downButtons = 0;
  PointerDeviceKind _pressKind = PointerDeviceKind.mouse;
  bool _menuOpen = false;
  bool _animatingFlight = false;
  StreamSubscription<void>? _animSub;
  Timer? _longPressTimer;
  Offset? _downPosition;

  @override
  void initState() {
    super.initState();
    _animatingFlight = DockMinimizeBridge.isAnimating(widget.window.id);
    _animSub = DockMinimizeBridge.changes.listen((_) {
      if (!mounted) return;
      final next = DockMinimizeBridge.isAnimating(widget.window.id);
      if (next != _animatingFlight) {
        setState(() => _animatingFlight = next);
      }
    });
  }

  @override
  void didUpdateWidget(covariant _MinimizedWindowItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.window.id != widget.window.id) {
      _animatingFlight = DockMinimizeBridge.isAnimating(widget.window.id);
    }
  }

  @override
  void dispose() {
    _animSub?.cancel();
    _longPressTimer?.cancel();
    if (_menuOpen) widget.onOverlayChanged(false);
    super.dispose();
  }

  void _openMenu() {
    if (_menuOpen) return;
    setState(() => _menuOpen = true);
    if (!_portal.isShowing) _portal.show();
    widget.onOverlayChanged(true);
  }

  void _closeMenu() {
    if (!_menuOpen) return;
    setState(() => _menuOpen = false);
    _portal.hide();
    widget.onOverlayChanged(false);
  }

  Widget _buildMenu(BuildContext context, OverlayChildLayoutInfo layout) {
    final theme = context.shellTheme;
    final anchor = MatrixUtils.transformRect(
      layout.childPaintTransform,
      Offset.zero & layout.childSize,
    );
    final scene = Offset.zero & layout.overlaySize;
    final output = widget.monitorBounds.intersect(scene);
    final bounds = output.isEmpty ? scene : output;
    final width = math.min(
      dockLookMetrics.menuWidth,
      math.max(0.0, bounds.width - 16),
    );
    final maxHeight = switch (widget.position) {
      DockPosition.bottom => math.max(0.0, anchor.top - bounds.top - 16),
      DockPosition.top => math.max(0.0, bounds.bottom - anchor.bottom - 16),
      DockPosition.left || DockPosition.right => math.max(0.0, bounds.height - 16),
    };
    if (width <= 0 || maxHeight <= 0) return const SizedBox.shrink();
    final placement = dockMenuAnchor(
      anchor: anchor,
      output: bounds,
      width: width,
      position: widget.position,
    );
    if (placement == null) return const SizedBox.shrink();
    final title = widget.window.title.trim().isEmpty
        ? widget.window.appId
        : widget.window.title;
    return ShellInputRegion(
      debugLabel: 'Dock minimized window menu',
      pointerPolicy: ShellPointerPolicy.fullScene,
      keyboardPolicy: ShellKeyboardPolicy.capture,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _closeMenu,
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
                        anchor.contains(event.position)) {
                      return;
                    }
                    DockOverlayDismissTracker.record(event.position);
                    _closeMenu();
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
                  tail: placement.tail,
                  tailAlignment: placement.tailAlignment,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.text.systemBarCaption.inLook.copyWith(
                              color: theme.colors.textTertiary,
                            ),
                          ),
                        ),
                        DockMenuRow(
                          icon: Icons.open_in_full_rounded,
                          label: widget.zh ? '恢复窗口' : 'Restore Window',
                          onTap: () {
                            _closeMenu();
                            widget.onRestore();
                          },
                        ),
                        if (widget.onMoveEarlier != null)
                          DockMenuRow(
                            icon: Icons.arrow_back_rounded,
                            label: widget.zh ? '前移一位' : 'Move Earlier',
                            onTap: () {
                              _closeMenu();
                              widget.onMoveEarlier!();
                            },
                          ),
                        if (widget.onMoveLater != null)
                          DockMenuRow(
                            icon: Icons.arrow_forward_rounded,
                            label: widget.zh ? '后移一位' : 'Move Later',
                            onTap: () {
                              _closeMenu();
                              widget.onMoveLater!();
                            },
                          ),
                        const DockMenuSeparator(),
                        DockMenuRow(
                          icon: Icons.close_rounded,
                          label: widget.zh ? '关闭窗口' : 'Close Window',
                          onTap: () {
                            _closeMenu();
                            widget.onClose();
                          },
                        ),
                      ],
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

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final size = widget.size;
    final slotW = widget.cardWidth;
    final thumb = DockWindows.minimizedThumbnailSize(
      size,
      previewWidth: widget.window.previewSize.width,
      previewHeight: widget.window.previewSize.height,
    );
    final radius = math.max(6.5, size * 8.0 / 54.0);
    final badgeSize = (size * 0.40).roundToDouble();
    final body = MouseRegion(
      onEnter: (_) {
        if (!_hovered && mounted) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered && mounted) setState(() => _hovered = false);
      },
      child: AnimatedOpacity(
        opacity: _animatingFlight ? 0.0 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: AnimatedScale(
          scale: _animatingFlight
              ? 0.72
              : (_pressed ? 0.92 : (_hovered ? 1.05 : 1.0)),
          duration: const Duration(milliseconds: 160),
          curve: _animatingFlight ? Curves.easeOutCubic : Curves.easeOutBack,
          child: SizedBox(
          width: slotW,
          height: size,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Align(
                alignment: Alignment.center,
                child: SizedBox(
                  width: thumb.width,
                  height: thumb.height,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: ContinuousCorners(
                        radius: radius,
                        side: BorderSide(
                          color: dark
                              ? Colors.white.withValues(
                                  alpha: _hovered ? 0.34 : 0.22,
                                )
                              : Colors.white.withValues(
                                  alpha: _hovered ? 0.85 : 0.65,
                                ),
                          width: 0.9,
                        ),
                      ),
                      color: dark
                          ? const Color(0xFF202227)
                          : const Color(0xFFF6F7FA),
                      shadows: <BoxShadow>[
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: dark
                                ? (_hovered ? 0.48 : 0.36)
                                : (_hovered ? 0.26 : 0.18),
                          ),
                          blurRadius: _hovered ? 12 : 8,
                          offset: Offset(0, _hovered ? 4 : 2.5),
                        ),
                      ],
                    ),
                    child: ClipPath(
                      clipper: ShapeBorderClipper(
                        shape: ContinuousCorners(radius: radius),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          widget.services.buildWindowPreview(
                            context,
                            widget.window.id,
                          ),
                          // Subtle macOS top sheen across the glass thumbnail
                          IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: <Color>[
                                    Colors.white.withValues(
                                      alpha: dark ? 0.12 : 0.18,
                                    ),
                                    const Color(0x00FFFFFF),
                                  ],
                                  stops: const <double>[0.0, 0.35],
                                ),
                              ),
                            ),
                          ),
                          if (_pressed)
                            const ColoredBox(
                              color: Color.fromRGBO(0, 0, 0, 0.30),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: -1,
                bottom: -1,
                width: badgeSize,
                height: badgeSize,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(badgeSize * 0.24),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.34),
                        blurRadius: 5,
                        offset: const Offset(0, 1.5),
                      ),
                    ],
                  ),
                  child: widget.services.buildApplicationIcon(
                    context,
                    widget.window.appId,
                  ),
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _portal,
      overlayChildBuilder: (context, layout) =>
          _menuOpen ? _buildMenu(context, layout) : const SizedBox.shrink(),
      child: Transform.translate(
        offset: switch (widget.position) {
          DockPosition.bottom => Offset(0, -widget.lift),
          DockPosition.top => Offset(0, widget.lift),
          DockPosition.left => Offset(widget.lift, 0),
          DockPosition.right => Offset(-widget.lift, 0),
        },
        child: Listener(
          onPointerDown: (event) {
            _downButtons = event.buttons;
            _pressKind = event.kind;
            _downPosition = event.position;
            if (event.buttons == kPrimaryButton && !_pressed) {
              setState(() => _pressed = true);
            }
            if (event.kind != PointerDeviceKind.mouse &&
                event.buttons == kPrimaryButton) {
              _longPressTimer?.cancel();
              _longPressTimer = Timer(
                Duration(milliseconds: widget.touchLongPressMs),
                () {
                  _longPressTimer = null;
                  if (mounted) _openMenu();
                },
              );
            }
          },
          onPointerMove: (event) {
            if (_longPressTimer != null &&
                _downPosition != null &&
                (event.position - _downPosition!).distance > 6) {
              _longPressTimer?.cancel();
              _longPressTimer = null;
            }
          },
          onPointerUp: (_) {
            if (_pressed) setState(() => _pressed = false);
            _longPressTimer?.cancel();
            _longPressTimer = null;
            _downPosition = null;
          },
          onPointerCancel: (_) {
            if (_pressed) setState(() => _pressed = false);
            _longPressTimer?.cancel();
            _longPressTimer = null;
            _downPosition = null;
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (_menuOpen) {
                _closeMenu();
                return;
              }
              widget.onRestore();
            },
            onSecondaryTapDown: (_) =>
                _menuOpen ? _closeMenu() : _openMenu(),
            onPanStart: widget.locked || widget.onReorderStep == null
                ? null
                : (_) {
                    if (_downButtons != kPrimaryButton ||
                        _pressKind == PointerDeviceKind.touch) {
                      return;
                    }
                    _dragAccum = 0;
                    setState(() => _dragging = true);
                  },
            onPanUpdate: widget.locked || widget.onReorderStep == null
                ? null
                : (details) {
                    if (!_dragging || _pressKind == PointerDeviceKind.touch) {
                      return;
                    }
                    final horizontal =
                        widget.position == DockPosition.bottom ||
                        widget.position == DockPosition.top;
                    _dragAccum +=
                        horizontal ? details.delta.dx : details.delta.dy;
                    final step = widget.size * 0.55;
                    if (step > 0 && _dragAccum.abs() >= step) {
                      final dir = _dragAccum > 0 ? 1 : -1;
                      _dragAccum -= dir * step;
                      widget.onReorderStep!(dir);
                    }
                  },
            onPanEnd: widget.locked || widget.onReorderStep == null
                ? null
                : (_) {
                    _dragAccum = 0;
                    if (_dragging || _pressed) {
                      setState(() {
                        _dragging = false;
                        _pressed = false;
                      });
                    }
                  },
            onPanCancel: widget.locked || widget.onReorderStep == null
                ? null
                : () {
                    _dragAccum = 0;
                    if (_dragging || _pressed) {
                      setState(() {
                        _dragging = false;
                        _pressed = false;
                      });
                    }
                  },
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0.0, end: 1.0),
              duration: KitMotion.duration(
                context,
                const Duration(milliseconds: 180),
              ),
              curve: Curves.easeOutCubic,
              builder: (context, t, child) {
                if (t >= 0.999) return child!;
                return Opacity(
                  opacity: t.clamp(0.0, 1.0),
                  child: Transform.scale(scale: 0.88 + 0.12 * t, child: child),
                );
              },
              child: Opacity(opacity: _dragging ? 0.82 : 1.0, child: body),
            ),
          ),
        ),
      ),
    );
  }
}

/// Overflow collapse button shown when the dock still exceeds the monitor's
/// width even at minimum icon size; clicking opens a glass popover grid of
/// the overflowed applications.
class _OverflowAppsItem extends StatefulWidget {
  const _OverflowAppsItem({
    required this.entries,
    required this.size,
    required this.lift,
    required this.position,
    required this.services,
    required this.monitorId,
    required this.monitorBounds,
    required this.onOverlayChanged,
    required this.zh,
    this.onActivateWindow,
  });

  final List<_DockEntry> entries;
  final double size;
  final double lift;
  final DockPosition position;
  final ShellServices services;
  final int monitorId;
  final Rect monitorBounds;
  final ValueChanged<bool> onOverlayChanged;
  final bool zh;
  final ValueChanged<int>? onActivateWindow;

  @override
  State<_OverflowAppsItem> createState() => _OverflowAppsItemState();
}

class _OverflowAppsItemState extends State<_OverflowAppsItem> {
  final OverlayPortalController _portal = OverlayPortalController();
  bool _open = false;

  void _toggle() {
    if (_open) {
      _close();
    } else {
      setState(() => _open = true);
      if (!_portal.isShowing) _portal.show();
      widget.onOverlayChanged(true);
    }
  }

  void _close() {
    if (!_open) return;
    setState(() => _open = false);
    _portal.hide();
    widget.onOverlayChanged(false);
  }

  @override
  void dispose() {
    if (_open) widget.onOverlayChanged(false);
    super.dispose();
  }

  void _activate(_DockEntry entry) {
    _close();
    if (entry.windows.isNotEmpty) {
      final id = entry.windows.first.id;
      (widget.onActivateWindow ?? widget.services.activateWindow)(id);
    } else if (entry.launchId != null) {
      unawaited(widget.services.launchApplication(entry.launchId!));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _portal,
      overlayChildBuilder: (context, layout) {
        if (!_open) return const SizedBox.shrink();
        final anchor = MatrixUtils.transformRect(
          layout.childPaintTransform,
          Offset.zero & layout.childSize,
        );
        final scene = Offset.zero & layout.overlaySize;
        final bounds = widget.monitorBounds.intersect(scene);
        final out = bounds.isEmpty ? scene : bounds;
        final width = math.min(264.0, math.max(160.0, out.width - 24));
        final placement = dockMenuAnchor(
          anchor: anchor,
          output: out,
          width: width,
          position: widget.position,
        );
        if (placement == null) return const SizedBox.shrink();
        return ShellInputRegion(
          debugLabel: 'Dock overflow popover',
          pointerPolicy: ShellPointerPolicy.fullScene,
          keyboardPolicy: ShellKeyboardPolicy.capture,
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): _close,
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
                            anchor.contains(event.position)) {
                          return;
                        }
                        DockOverlayDismissTracker.record(event.position);
                        _close();
                      },
                      child: const ColoredBox(color: Color(0x00000000)),
                    ),
                  ),
                  DockMenuLayer(
                    anchor: placement,
                    overlaySize: layout.overlaySize,
                    child: GlassCard(
                      tier: KitTier.popover,
                      radius: 16,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: math.min(
                            320.0,
                            math.max(160.0, layout.overlaySize.width - 32),
                          ),
                          maxHeight: math.max(
                            160.0,
                            layout.overlaySize.height * 0.6,
                          ),
                        ),
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(10),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final entry in widget.entries)
                                GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => _activate(entry),
                                  child: SizedBox(
                                    width: 56,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SizedBox.square(
                                          dimension: 38,
                                          child: widget.services
                                              .buildApplicationIcon(
                                                context,
                                                entry.appId,
                                              ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          entry.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.center,
                                          style: theme
                                              .text
                                              .systemBarCaption
                                              .inLook
                                              .copyWith(
                                                fontSize: 10,
                                                color: theme.colors.textPrimary,
                                              ),
                                        ),
                                      ],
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
      },
      child: Transform.translate(
        offset: switch (widget.position) {
          DockPosition.bottom => Offset(0, -widget.lift),
          DockPosition.top => Offset(0, widget.lift),
          DockPosition.left => Offset(widget.lift, 0),
          DockPosition.right => Offset(-widget.lift, 0),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _toggle,
          child: DockTile(
            size: widget.size,
            accent: theme.kitAccent,
            pressed: _open,
            child: Icon(
              Icons.more_horiz_rounded,
              size: widget.size * 0.5,
              color: theme.colors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _DockLabelBubble extends StatelessWidget {
  const _DockLabelBubble({
    required this.text,
    required this.iconSize,
    required this.background,
    required this.border,
    required this.foreground,
    this.horizontal = false,
    this.tailLeading = true,
    this.shape = DockLabelShape.bubble,
    this.fontSize,
    this.weight = 600,
  });

  /// Whether the label is a pill with a tail, a pill, or a plate with the
  /// look's corners and line.
  final DockLabelShape shape;

  /// The type size; null scales it with the icon.
  final double? fontSize;

  /// The type's weight, as a CSS number.
  final int weight;

  final String text;

  /// The bubble scales with the icon it belongs to: a fixed 11 px caption
  /// reads as a speck next to a magnified 76 px icon.
  final double iconSize;

  final Color background;
  final Color border;
  final Color foreground;

  /// Side docks point their tail sideways so the bubble stays readable.
  final bool horizontal;
  final bool tailLeading;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final fontSize = this.fontSize ?? (iconSize * 0.26).clamp(11.0, 13.0);
    final padV = (iconSize * 0.10).clamp(4.0, 6.0);
    final padH = (iconSize * 0.24).clamp(10.0, 14.0);
    final height = fontSize * 1.25 + padV * 2;
    final tailSize = shape == DockLabelShape.bubble
        ? (iconSize * 0.16).clamp(8.0, 11.0)
        : 0.0;
    // The bubble grows out of its tail when it first appears. Sliding along
    // the row keeps the same bubble, so it does not replay between icons.
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: KitMotion.duration(context, KitMotion.fade),
      curve: KitMotion.outCubic,
      builder: (context, shown, _) => Transform.scale(
        scale: 0.9 + 0.1 * shown,
        alignment: !horizontal
            ? (tailLeading ? Alignment.topCenter : Alignment.bottomCenter)
            : tailLeading
            ? Alignment.centerLeft
            : Alignment.centerRight,
        child: _bubble(theme, fontSize, padV, padH, tailSize, height, shown),
      ),
    );
  }

  Widget _bubble(
    ShellThemeData theme,
    double fontSize,
    double padV,
    double padH,
    double tailSize,
    double height,
    double alpha,
  ) {
    final style = kitStyle.value;
    final tag = shape == DockLabelShape.tag;
    final mac = style.archetype == KitShellArchetype.macos && !tag;
    final palette = DockStackPalette.of(
      dark: theme.brightness == Brightness.dark,
    );
    final rawFill = mac ? palette.pillFill : background;
    final rawEdge = mac
        ? palette.pillEdge
        : (tag ? style.border(theme) : border);
    final rawInk = mac ? palette.pillInk : foreground;
    final fillColor = rawFill.withValues(alpha: rawFill.a * alpha);
    final edgeColor = rawEdge.withValues(alpha: rawEdge.a * alpha);
    final inkColor = rawInk.withValues(alpha: rawInk.a * alpha);
    final r = tag ? style.corner(8) : style.pill(height);
    final blurEnabled =
        mac &&
        alpha > 0.02 &&
        theme.backdropBlurEnabled &&
        theme.transparencyMode != ShellTransparencyMode.off;

    Widget content = CustomPaint(
      painter: _BubblePainter(
        color: fillColor,
        border: edgeColor,
        borderWidth: tag ? style.borderWidth : 1,
        radius: r,
        tail: tailSize,
        horizontal: horizontal,
        tailLeading: tailLeading,
      ),
      child: Padding(
        padding: EdgeInsets.only(
          left: padH + (horizontal && tailLeading ? tailSize : 0),
          right: padH + (horizontal && !tailLeading ? tailSize : 0),
          top: padV + (!horizontal && tailLeading ? tailSize : 0),
          bottom: padV + (!horizontal && !tailLeading ? tailSize : 0),
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.text.systemBarCaption.inLook.copyWith(
            color: inkColor,
            fontSize: fontSize,
            fontWeight: FontWeight.values[(weight ~/ 100 - 1).clamp(0, 8)],
            height: 1.25,
            letterSpacing: 0.0,
          ),
        ),
      ),
    );

    if (blurEnabled) {
      final filter = KitGlass.filterFor(
        theme,
        sigma: 13 * alpha,
        saturation: 1.0 + 0.25 * alpha,
        cornerRadius: r,
      );
      content = ClipPath(
        clipper: _BubbleShapeClipper(
          radius: r,
          tail: tailSize,
          horizontal: horizontal,
          tailLeading: tailLeading,
        ),
        child: BackdropFilter(
          filterConfig: filter,
          blendMode: ui.BlendMode.srcOver,
          child: content,
        ),
      );
    }
    return content;
  }
}

Path _buildBubbleCalloutPath(
  Size size, {
  required double radius,
  required double tail,
  required bool horizontal,
  required bool tailLeading,
}) {
  final span = tail * 2.75;
  final Path body;
  final Path point;
  if (horizontal) {
    final rect = tailLeading
        ? Rect.fromLTWH(tail, 0, size.width - tail, size.height)
        : Rect.fromLTWH(0, 0, size.width - tail, size.height);
    body = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    point = tailLeading
        ? DockCalloutPath.smoothTailLeft(
            Size(tail + 1, span),
          ).shift(Offset(0, rect.center.dy - span / 2))
        : DockCalloutPath.smoothTailRight(
            Size(tail + 1, span),
          ).shift(Offset(rect.right - 1, rect.center.dy - span / 2));
  } else if (tailLeading) {
    final rect = Rect.fromLTWH(0, tail, size.width, size.height - tail);
    body = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    point = DockCalloutPath.smoothTailUp(
      Size(span, tail + 1),
    ).shift(Offset(rect.center.dx - span / 2, 0));
  } else {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height - tail);
    body = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    point = DockCalloutPath.smoothTailDown(
      Size(span, tail + 1),
    ).shift(Offset(rect.center.dx - span / 2, rect.bottom - 1));
  }
  return tail > 0 ? Path.combine(PathOperation.union, body, point) : body;
}

class _BubbleShapeClipper extends CustomClipper<Path> {
  const _BubbleShapeClipper({
    required this.radius,
    required this.tail,
    required this.horizontal,
    required this.tailLeading,
  });

  final double radius;
  final double tail;
  final bool horizontal;
  final bool tailLeading;

  @override
  Path getClip(Size size) => _buildBubbleCalloutPath(
    size,
    radius: radius,
    tail: tail,
    horizontal: horizontal,
    tailLeading: tailLeading,
  );

  @override
  bool shouldReclip(covariant _BubbleShapeClipper old) =>
      old.radius != radius ||
      old.tail != tail ||
      old.horizontal != horizontal ||
      old.tailLeading != tailLeading;
}

/// The bubble and its tail as one shape, so the hairline runs around the tail
/// instead of across its base.
class _BubblePainter extends CustomPainter {
  const _BubblePainter({
    required this.color,
    required this.border,
    required this.radius,
    required this.tail,
    required this.horizontal,
    required this.tailLeading,
    this.borderWidth = 1,
  });

  final double borderWidth;
  final Color color;
  final Color border;
  final double radius;
  final double tail;
  final bool horizontal;
  final bool tailLeading;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = _buildBubbleCalloutPath(
      size,
      radius: radius,
      tail: tail,
      horizontal: horizontal,
      tailLeading: tailLeading,
    );
    canvas.drawPath(shape, Paint()..color = color);
    canvas.drawPath(
      shape,
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = borderWidth
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _BubblePainter old) =>
      old.borderWidth != borderWidth ||
      old.color != color ||
      old.border != border ||
      old.radius != radius ||
      old.tail != tail ||
      old.horizontal != horizontal ||
      old.tailLeading != tailLeading;
}

class _LauncherGlyphPainter extends CustomPainter {
  const _LauncherGlyphPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final cell = size.width / 4.2;
    final radius = Radius.circular(cell * 0.32);
    for (var row = 0; row < 3; row++) {
      for (var column = 0; column < 3; column++) {
        final left = column * cell * 1.55;
        final top = row * cell * 1.55;
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(left, top, cell, cell), radius),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LauncherGlyphPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// The shadow under the capsule, drawn only outside it. The plate is
/// translucent, so a plain box shadow would show through the fill and darken
/// the glass it is meant to lift.
class _CapsuleShadowPainter extends CustomPainter {
  const _CapsuleShadowPainter({
    required this.radius,
    required this.color,
    required this.strength,
  });

  final double radius;
  final Color color;

  /// From zero to one: how dark and how wide the shadow is.
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    final plate = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final spread = 10 + 14 * strength;
    canvas
      ..save()
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect((Offset.zero & size).inflate(spread * 3))
          ..addRRect(plate),
      )
      ..drawRRect(
        plate.shift(Offset(0, 3 + 5 * strength)),
        Paint()
          ..color = color.withValues(alpha: 0.5 * strength)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, spread),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(covariant _CapsuleShadowPainter old) =>
      old.radius != radius || old.color != color || old.strength != strength;
}
