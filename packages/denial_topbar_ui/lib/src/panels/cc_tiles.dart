part of 'control_center.dart';

/// Sleep, restart, shut down and lock, in one row at the foot of the panel.
///
/// Lock and sleep go at once; the three that end the session ask first,
/// because none of them can be undone. An action the session cannot take is
/// dimmed rather than hidden, so the row does not change shape.
class _FloatingEditPill extends StatelessWidget {
  const _FloatingEditPill({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = _CcGlassScope.of(context);
    if (!scope.floating) return child;
    final style = KitStyle.of(context);
    return KitGlass(
      material: scope.floatingMaterial ?? _ccFloatingMaterial(context),
      tier: KitTier.popover,
      radius: style.pill(24),
      convexityOverride:
          scope.floatingConvexity ??
          (style.archetype == KitShellArchetype.macos
              ? kitEffectiveControlCenterConvexity()
              : null),
      grouped: false,
      fade: scope.fade,
      condenseOpen: scope.waveOpen && !scope.morphing,
                fadeFocusBlur: 0.0,
      focusBlurEnabled: !scope.morphing,
      blur: scope.blur,
      child: child,
    );
  }
}

/// 2×2 Stage-Manager style action card (icon top-left, label bottom-left).
class _LargeActionTile extends StatelessWidget {
  const _LargeActionTile({
    required this.icon,
    required this.label,
    required this.on,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final floating = _CcGlassScope.of(context).floating;
    final radius = style.corner(26);
    final inner = Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          MacDisc(icon: icon, on: on, size: 36, onGlassCard: true),
          const Spacer(),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: BarType.title.copyWith(color: theme.colors.textPrimary),
          ),
        ],
      ),
    );
    if (floating) {
      return _FloatingPressTile(
        onTap: onTap,
        radius: radius,
        darken: on,
        shape: BorderRadius.circular(radius),
        child: inner,
      );
    }
    return _Tile(
      radius: radius,
      child: Pressable(
        onTap: onTap,
        scale: Pressable.large,
        wash: true,
        darken: on,
        shape: BorderRadius.circular(radius),
        child: inner,
      ),
    );
  }
}

class _TrayShelf extends ConsumerWidget {
  const _TrayShelf({
    required this.services,
    required this.settings,
    required this.itemIds,
  });

  final ShellServices services;
  final BarSettings settings;
  final List<String> itemIds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    return _Tile(
      radius: style.corner(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: <Widget>[
            Text(
              context.tr('System tray'),
              style: BarType.caption.copyWith(color: theme.colors.textSecondary),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      for (var i = 0; i < itemIds.length; i++) ...<Widget>[
                        if (i > 0) const SizedBox(width: 5),
                        TrayStaggerReveal(
                          axis: Axis.horizontal,
                          index: i,
                          stepMs: 12,
                          maxDelayMs: 72,
                          slideOffset: 4.0,
                          child: GestureDetector(
                            onSecondaryTapUp: (details) => showTrayItemTierMenu(
                              context: context,
                              ref: ref,
                              key: trayNames.of(itemIds[i]).key,
                              title: trayNames.of(itemIds[i]).title,
                              settings: settings,
                              globalPosition: details.globalPosition,
                            ),
                            child: Tooltip(
                              message: trayNames.of(itemIds[i]).title,
                              child: TrayInteractiveSlot(
                                width: 28,
                                height: 28,
                                alignment: Alignment.center,
                                radius: style.corner(8),
                                baseColor: ink.withValues(alpha: 0.08),
                                hoverColor: ink.withValues(alpha: 0.15),
                                pressColor: ink.withValues(alpha: 0.21),
                                hoverScale: 1.05,
                                pressScale: 0.91,
                                child: buildTrayIcons(
                                  context,
                                  services: services,
                                  settings: settings,
                                  ink: ink,
                                  itemIds: <String>[itemIds[i]],
                                  maxExtent: 22,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PowerRow extends ConsumerWidget {
  const _PowerRow({
    required this.onSleep,
    required this.confirm,
    required this.request,
    required this.immediate,
  });

  /// Called before any action so the sheet is out of the way.
  final VoidCallback onSleep;
  final ValueChanged<SessionPowerAction> confirm;
  final ValueChanged<SessionPowerAction> request;
  final ValueChanged<SessionPowerAction> immediate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionPowerProvider);
    final logind = ref.watch(logindServiceProvider);
    final power = ref.read(sessionPowerProvider.notifier);
    bool can(SessionPowerAction action) =>
        session.busyAction == null && session.availabilityFor(action).enabled;
    final canLogOut =
        session.busyAction == null &&
        (session.availabilityFor(SessionPowerAction.logout).enabled ||
            logind.currentSnapshot.serviceAvailable);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final scope = _CcGlassScope.of(context);
    final ink = theme.colors.textPrimary;
    final radius = scope.floating
        ? style.corner(20)
        : style.radius(theme, 14);
    final shape = BorderRadius.circular(radius);

    Widget button(
      String label,
      IconData icon,
      VoidCallback? onTap, {
      VoidCallback? onLongPress,
      String? tip,
    }) {
      final Widget body = SizedBox(
        height: 56,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            BarGlyph(
              icon,
              size: 17,
              color: onTap == null
                  ? ink.withValues(alpha: 0.35)
                  : ink.withValues(alpha: 0.9),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.caption.copyWith(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: onTap == null
                    ? ink.withValues(alpha: 0.35)
                    : ink.withValues(alpha: 0.9),
              ),
            ),
          ],
        ),
      );
      Widget interactive;
      if (scope.floating) {
        interactive = _FloatingPressTile(
          onTap: onTap,
          radius: radius,
          darken: true,
          shape: shape,
          child: SizedBox(height: 56, child: body),
        );
      } else {
        interactive = Pressable(
          onTap: onTap,
          scale: Pressable.large,
          wash: true,
          darken: true,
          shape: shape,
          child: Container(
            height: 56,
            decoration: BoxDecoration(
              borderRadius: shape,
              color: ink.withValues(alpha: 0.07),
              border: style.controlLine(theme),
            ),
            child: body,
          ),
        );
      }
      if (onLongPress != null) {
        interactive = GestureDetector(
          onLongPress: onLongPress,
          child: interactive,
        );
      }
      if (tip != null) {
        interactive = Tooltip(message: tip, child: interactive);
      }
      return Expanded(child: interactive);
    }

    VoidCallback? at(SessionPowerAction action, VoidCallback run) =>
        can(action) ? run : null;
    final skipTip = context.tr('Hold or Alt-click to skip confirmation');
    final showSleep = session.availabilityFor(SessionPowerAction.suspend).enabled;

    final buttons = <Widget>[
      if (showSleep)
        button(
          context.tr('Sleep'),
          BarIcons.moonFill,
          at(SessionPowerAction.suspend, () {
            onSleep();
            power.request(SessionPowerAction.suspend);
          }),
        ),
      button(
        context.tr('Restart'),
        BarIcons.arrowClockwise,
        at(
          SessionPowerAction.reboot,
          () => HardwareKeyboard.instance.isAltPressed
              ? immediate(SessionPowerAction.reboot)
              : confirm(SessionPowerAction.reboot),
        ),
        onLongPress: at(
          SessionPowerAction.reboot,
          () => immediate(SessionPowerAction.reboot),
        ),
        tip: skipTip,
      ),
      button(
        context.tr('Shut Down'),
        BarIcons.power,
        at(
          SessionPowerAction.powerOff,
          () => HardwareKeyboard.instance.isAltPressed
              ? immediate(SessionPowerAction.powerOff)
              : confirm(SessionPowerAction.powerOff),
        ),
        onLongPress: at(
          SessionPowerAction.powerOff,
          () => immediate(SessionPowerAction.powerOff),
        ),
        tip: skipTip,
      ),
      button(
        context.tr('Lock'),
        BarIcons.lockFill,
        at(SessionPowerAction.lock, () => request(SessionPowerAction.lock)),
      ),
      button(
        context.tr('Log Out'),
        BarIcons.arrowUp,
        canLogOut
            ? () => HardwareKeyboard.instance.isAltPressed
                  ? immediate(SessionPowerAction.logout)
                  : confirm(SessionPowerAction.logout)
            : null,
        onLongPress: canLogOut
            ? () => immediate(SessionPowerAction.logout)
            : null,
        tip: skipTip,
      ),
    ];

    final gap = buttons.length > 4 ? 6.0 : 8.0;
    return Row(
      children: <Widget>[
        for (var i = 0; i < buttons.length; i++) ...<Widget>[
          if (i > 0) SizedBox(width: gap),
          buttons[i],
        ],
      ],
    );
  }
}

class _Tile extends StatefulWidget {
  const _Tile({
    required this.radius,
    required this.child,
    this.hovered = false,
    this.pressed = false,
  });

  /// The corner radius as drawn: the caller has taken it through the look.
  final double radius;
  final Widget child;

  /// A tile that can be pressed as a whole lifts a shade under the pointer
  /// and another under a press.
  final bool hovered;
  final bool pressed;

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  Alignment _pressOrigin = Alignment.center;
  Offset? _downLocal;
  Offset _dragPull = Offset.zero;
  double _stretchX = 1.0;
  double _stretchY = 1.0;

  void _recordOrigin(PointerDownEvent event) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || box.size.isEmpty) return;
    final local = box.globalToLocal(event.position);
    _downLocal = local;
    _dragPull = Offset.zero;
    _stretchX = 1.0;
    _stretchY = 1.0;
    final ax = ((local.dx / box.size.width) * 2.0 - 1.0).clamp(-1.0, 1.0);
    final ay = ((local.dy / box.size.height) * 2.0 - 1.0).clamp(-1.0, 1.0);
    final next = Alignment(ax, ay);
    if (next == _pressOrigin) return;
    if (widget.pressed) {
      setState(() => _pressOrigin = next);
    } else {
      _pressOrigin = next;
    }
  }

  void _trackDrag(PointerMoveEvent event) {
    if (!widget.pressed || _downLocal == null) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || box.size.isEmpty) return;
    final local = box.globalToLocal(event.position);
    final w = box.size.width;
    final h = box.size.height;
    final aspect = w / h;
    final dx = (local.dx - _downLocal!.dx) / aspect;
    final dy = local.dy - _downLocal!.dy;
    final len = math.sqrt(dx * dx + dy * dy);
    final ax = ((local.dx / w) * 2.0 - 1.0).clamp(-1.0, 1.0);
    final ay = ((local.dy / h) * 2.0 - 1.0).clamp(-1.0, 1.0);
    if (len < 0.5) {
      if (_dragPull != Offset.zero || _stretchX != 1.0 || _stretchY != 1.0) {
        setState(() {
          _pressOrigin = Alignment(ax, ay);
          _dragPull = Offset.zero;
          _stretchX = 1.0;
          _stretchY = 1.0;
        });
      }
      return;
    }
    final nx = dx / len;
    final ny = dy / len;
    final rubber = 1.0 - 1.0 / (1.0 + len / h / (5.0 * aspect));
    final stretch = 1.0 + (4.2 / h) * rubber * (nx.abs() - ny.abs()).abs();
    final horizontal = nx.abs() > ny.abs();
    setState(() {
      _pressOrigin = Alignment(ax, ay);
      _stretchX = horizontal ? stretch : 1.0 / stretch;
      _stretchY = horizontal ? 1.0 / stretch : stretch;
      _dragPull = Offset(nx * 4.5 * rubber, ny * 4.5 * rubber);
    });
  }

  void _clearDrag() {
    if (_downLocal == null && _dragPull == Offset.zero) return;
    _downLocal = null;
    if (mounted) {
      setState(() {
        _dragPull = Offset.zero;
        _stretchX = 1.0;
        _stretchY = 1.0;
      });
    }
  }

  @override
  void didUpdateWidget(_Tile old) {
    super.didUpdateWidget(old);
    if (old.pressed && !widget.pressed) {
      _downLocal = null;
      _dragPull = Offset.zero;
      _stretchX = 1.0;
      _stretchY = 1.0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final scope = _CcGlassScope.of(context);
    if (scope.floating) {
      final dark = theme.brightness == Brightness.dark;
      final innerHover = AnimatedContainer(
        duration: KitMotion.duration(
          context,
          widget.pressed ? KitMotion.wash : KitMotion.enter,
        ),
        color: const Color(0xffffffff).withValues(
          alpha: widget.hovered ? (dark ? 0.06 : 0.12) : 0.0,
        ),
        child: widget.child,
      );
      return Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _recordOrigin,
        onPointerMove: _trackDrag,
        onPointerUp: (_) => _clearDrag(),
        onPointerCancel: (_) => _clearDrag(),
        child: Sprung(
          target: widget.pressed ? 1.0 : 0.0,
          tuning: Pressable.glassPressTuning,
          builder: (context, p, child) {
            final t = p.clamp(0.0, 1.15).toDouble();
            final scale = 1.0 + (Pressable.glassGrow - 1.0) * p;
            final sx = scale * (1.0 + (_stretchX - 1.0) * t);
            final sy = scale * (1.0 + (_stretchY - 1.0) * t);
            final pull = _dragPull * p.clamp(0.0, 1.0);
            return Transform.translate(
              offset: pull,
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.diagonal3Values(sx, sy, 1),
                child: KitGlass(
                  material:
                      scope.floatingMaterial ?? _ccFloatingMaterial(context),
                  tier: KitTier.popover,
                  radius: widget.radius,
                  convexityOverride:
                      scope.floatingConvexity ??
                      (KitStyle.of(context).archetype ==
                              KitShellArchetype.macos
                          ? kitEffectiveControlCenterConvexity()
                          : null),
                  grouped: false,
                  fade: scope.fade,
                  condenseOpen: scope.waveOpen && !scope.morphing,
                  fadeFocusBlur: 0.0,
                  focusBlurEnabled: !scope.morphing,
                  press: p.clamp(0.0, 1.0).toDouble(),
                  pressOrigin: _pressOrigin,
                  blur: scope.blur,
                  child: child,
                ),
              ),
            );
          },
          child: innerHover,
        ),
      );
    }
    return AnimatedContainer(
      duration: KitMotion.duration(
        context,
        widget.pressed ? KitMotion.wash : KitMotion.enter,
      ),
      decoration: BoxDecoration(
        color: theme.colors.textPrimary.withValues(
          alpha: widget.pressed
              ? 0.17
              : widget.hovered
              ? 0.10
              : 0.07,
        ),
        borderRadius: BorderRadius.circular(widget.radius),
        border:
            KitStyle.of(context).controlLine(theme) ??
            Border.all(color: theme.colors.textPrimary.withValues(alpha: 0.08)),
      ),
      child: widget.child,
    );
  }
}

class _FloatingPressTile extends StatefulWidget {
  const _FloatingPressTile({
    required this.onTap,
    required this.radius,
    required this.darken,
    required this.shape,
    required this.child,
  });

  final VoidCallback? onTap;
  final double radius;
  final bool darken;
  final BorderRadius shape;
  final Widget child;

  @override
  State<_FloatingPressTile> createState() => _FloatingPressTileState();
}

class _FloatingPressTileState extends State<_FloatingPressTile> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: widget.onTap,
      scale: 1.0,
      wash: false,
      darken: widget.darken,
      shape: widget.shape,
      onHighlight: (hovered, pressed) {
        if ((hovered != _hovered || pressed != _pressed) && mounted) {
          setState(() {
            _hovered = hovered;
            _pressed = pressed;
          });
        }
      },
      child: _Tile(
        radius: widget.radius,
        hovered: _hovered,
        pressed: _pressed,
        child: widget.child,
      ),
    );
  }
}

class _Capsule extends StatefulWidget {
  const _Capsule({
    required this.icon,
    required this.on,
    required this.title,
    required this.detail,
    required this.onToggle,
    this.onOpen,
    this.colour = macBlue,
    this.ticking = false,
  });

  final IconData icon;
  final bool on;
  final String title;
  final String detail;
  final VoidCallback? onToggle;
  final VoidCallback? onOpen;
  final Color colour;

  /// The detail is a running clock: it changes every second, and a fade on
  /// each change would never finish.
  final bool ticking;

  @override
  State<_Capsule> createState() => _CapsuleState();
}

class _CapsuleState extends State<_Capsule> {
  bool _hovered = false;
  bool _togglePressed = false;
  bool _bodyPressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final floating = _CcGlassScope.of(context).floating;
    final radius = style.pill(_C.row);
    final action = widget.onOpen ?? widget.onToggle;
    final hasSeparateDiscToggle =
        widget.onOpen != null && widget.onToggle != null;
    final detail = Text(
      widget.detail,
      key: widget.ticking ? null : ValueKey<String>(widget.detail),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: BarType.caption.copyWith(
        fontSize: 12,
        color: theme.colors.textSecondary,
      ),
    );
    final Widget disc = MacDisc(
      icon: widget.icon,
      on: widget.on,
      size: 42,
      colour: widget.colour,
      onGlassCard: true,
    );
    final Widget leadingDisc = Opacity(
      opacity: widget.onToggle == null ? 0.45 : 1,
      child: hasSeparateDiscToggle
          ? Pressable(
              onTap: widget.onToggle,
              focusable: false,
              scale: Pressable.small,
              wash: true,
              darken: widget.on,
              shape: style.disc(42),
              onHighlight: (_, pressed) {
                if (pressed != _togglePressed && mounted) {
                  setState(() => _togglePressed = pressed);
                }
              },
              child: disc,
            )
          : disc,
    );
    return Pressable(
      onTap: action,
      onSpace: hasSeparateDiscToggle ? widget.onToggle : null,
      scale: floating ? 1.0 : Pressable.large,
      wash: false,
      shape: BorderRadius.circular(radius),
      onHighlight: (hovered, pressed) {
        if ((hovered != _hovered || pressed != _bodyPressed) && mounted) {
          setState(() {
            _hovered = hovered;
            _bodyPressed = pressed;
          });
        }
      },
      child: _Tile(
        radius: radius,
        hovered: _hovered && action != null,
        pressed: _togglePressed || _bodyPressed,
        child: Row(
          children: <Widget>[
            const SizedBox(width: 11),
            leadingDisc,
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(9, 0, 12, 0),
                child: SizedBox(
                  height: _C.row,
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BarType.title.copyWith(
                                color: theme.colors.textPrimary,
                              ),
                            ),
                            if (widget.detail.isNotEmpty)
                              AnimatedSwitcher(
                                duration: KitMotion.duration(
                                  context,
                                  KitMotion.swap,
                                ),
                                switchInCurve: KitMotion.outCubic,
                                switchOutCurve: KitMotion.inCubic,
                                layoutBuilder: (current, previous) => Stack(
                                  alignment: Alignment.centerLeft,
                                  children: <Widget>[...previous, ?current],
                                ),
                                child: detail,
                              ),
                          ],
                        ),
                      ),
                      if (widget.onOpen != null) _OpenHint(hovered: _hovered),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The arrow that says a capsule opens a page. A pointer sees it slide in
/// on hover; a finger cannot hover, so for touch it is always there, dimmer.
class _OpenHint extends StatelessWidget {
  const _OpenHint({required this.hovered});

  final bool hovered;

  @override
  Widget build(BuildContext context) {
    final colour = context.shellTheme.colors.textSecondary;
    return ValueListenableBuilder<bool>(
      valueListenable: touchInput,
      builder: (context, touch, child) {
        final duration = KitMotion.duration(context, KitMotion.fill);
        return AnimatedOpacity(
          duration: duration,
          opacity: hovered
              ? 1
              : touch
              ? 0.55
              : 0,
          child: AnimatedSlide(
            duration: duration,
            curve: KitMotion.outCubic,
            offset: hovered || touch ? Offset.zero : const Offset(-0.5, 0),
            child: child,
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.only(left: 4),
        child: BarGlyph(BarIcons.chevronRight, size: 11, color: colour),
      ),
    );
  }
}

class _Round extends StatelessWidget {
  const _Round({
    required this.icon,
    required this.on,
    required this.onTap,
    this.colour = macBlue,
    this.stateless = false,
  });

  final IconData icon;
  final bool on;
  final VoidCallback? onTap;
  final Color colour;

  /// An action rather than a switch: it has no On or Off to report.
  final bool stateless;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final scope = _CcGlassScope.of(context);
    final radius = style.pill(_C.row);
    final shape = style.disc(_C.row);
    final macWhiteDisc =
        on && style.archetype == KitShellArchetype.macos && scope.floating;
    final macInk = colour != macBlue ? colour : style.accent(theme);
    final activeFill = macWhiteDisc
        ? const Color(0xffffffff)
        : style.plate(theme, macInk);
    final activeInk = macWhiteDisc ? macInk : style.onPlate(theme);
    Widget inner = LiquidFill(
      level: on ? 1 : 0,
      color: activeFill,
      base: scope.floating
          ? const Color(0x00000000)
          : theme.colors.textPrimary.withValues(alpha: 0.07),
      radius: shape,
      child: Center(
        child: MacGlyph(
          icon,
          size: 24,
          color: on ? activeInk : theme.colors.textPrimary,
        ),
      ),
    );
    if (onTap == null) {
      inner = Opacity(opacity: 0.45, child: inner);
    }
    if (scope.floating) {
      return _FloatingPressTile(
        onTap: onTap,
        radius: radius,
        darken: true,
        shape: shape,
        child: inner,
      );
    }
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      darken: true,
      shape: shape,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: shape,
          border:
              style.controlLine(theme) ??
              Border.all(
                color: theme.colors.textPrimary.withValues(alpha: 0.08),
              ),
        ),
        child: inner,
      ),
    );
  }
}

class _MediaTile extends ConsumerStatefulWidget {
  const _MediaTile({required this.services});

  final ShellServices services;

  @override
  ConsumerState<_MediaTile> createState() => _MediaTileState();
}

class _MediaTileState extends ConsumerState<_MediaTile> {
  static List<KitMprisPlayer> _cachedPlayers = const <KitMprisPlayer>[];

  List<KitMprisPlayer> _players = _cachedPlayers;
  String? _selectedService;
  Timer? _initTimer;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _initTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      unawaited(_refreshPlayers());
    });
    _poll = Timer.periodic(
      const Duration(seconds: 4),
      (_) => unawaited(_refreshPlayers()),
    );
  }

  @override
  void dispose() {
    _initTimer?.cancel();
    _poll?.cancel();
    super.dispose();
  }

  static bool _samePlayers(List<KitMprisPlayer> a, List<KitMprisPlayer> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].serviceName != b[i].serviceName ||
          a[i].title != b[i].title ||
          a[i].artist != b[i].artist ||
          a[i].playing != b[i].playing ||
          a[i].length != b[i].length ||
          a[i].position.inSeconds != b[i].position.inSeconds) {
        return false;
      }
    }
    return true;
  }

  Future<void> _refreshPlayers() async {
    final list = await KitMprisControl.listPlayers();
    _cachedPlayers = list;
    if (!mounted) return;
    final clearSel = _selectedService != null &&
        !list.any((p) => p.serviceName == _selectedService);
    if (!clearSel && _samePlayers(_players, list)) return;
    setState(() {
      _players = list;
      if (clearSel) _selectedService = null;
    });
  }

  KitMprisPlayer? get _overridePlayer {
    final sel = _selectedService;
    if (sel == null) return null;
    for (final p in _players) {
      if (p.serviceName == sel) return p;
    }
    return null;
  }

  void _cyclePlayer() {
    if (_players.length < 2) return;
    final currentIdx = _selectedService == null
        ? 0
        : _players.indexWhere((p) => p.serviceName == _selectedService);
    final nextIdx = (currentIdx + 1) % _players.length;
    setState(() => _selectedService = _players[nextIdx].serviceName);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final playback = ref.watch(widget.services.media).value;
    final commands = ref.watch(widget.services.mediaCommands);
    final override = _overridePlayer;
    final title = override != null
        ? (override.title.isNotEmpty ? override.title : override.shortLabel)
        : (playback?.title ?? '');
    final artist = override != null
        ? override.artist
        : (playback?.artistLabel ?? '');
    final playing = override?.playing ?? (playback?.playing ?? false);
    final length = override?.length ?? (playback?.length ?? Duration.zero);
    final has = title.isNotEmpty;
    final canPrev = override?.canGoPrevious ?? (playback?.canGoPrevious ?? false);
    final canNext = override?.canGoNext ?? (playback?.canGoNext ?? false);
    final available = override != null || (playback?.available ?? false);
    final activeLabel = override?.shortLabel ??
        (_players.isNotEmpty ? _players.first.shortLabel : '');
    final ink = theme.colors.textPrimary;
    final style = KitStyle.of(context);

    Widget control(IconData icon, bool enabled, VoidCallback onTap, double s) =>
        Pressable(
          onTap: enabled ? onTap : null,
          scale: Pressable.small,
          wash: true,
          darken: true,
          shape: BorderRadius.circular(style.pill(32)),
          child: SizedBox(
            width: 36,
            height: 32,
            child: BarGlyph(
              icon,
              size: s,
              color: ink.withValues(alpha: enabled ? 1 : 0.3),
            ),
          ),
        );

    return _Tile(
      radius: style.corner(26),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(13, 13, 13, 7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                MediaArtwork(
                  url: override == null ? (playback?.artUrl ?? '') : '',
                  size: 42,
                  radius: style.corner(10),
                  fallback: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: ink.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(style.corner(10)),
                    ),
                    child: BarGlyph(
                      BarIcons.playFill,
                      size: 18,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
                const Spacer(),
                if (_players.length > 1)
                  Pressable(
                    onTap: _cyclePlayer,
                    scale: Pressable.small,
                    wash: true,
                    shape: BorderRadius.circular(style.pill(20)),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: ink.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(style.pill(20)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 66),
                            child: Text(
                              activeLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BarType.caption.copyWith(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: theme.colors.textSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          BarGlyph(
                            BarIcons.chevronRight,
                            size: 9,
                            color: theme.colors.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 7),
            Text(
              has ? title : context.tr('Not Playing'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.title.copyWith(
                color: has ? ink : theme.colors.textSecondary,
              ),
            ),
            if (has && artist.isNotEmpty)
              Text(
                artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BarType.caption.copyWith(
                  color: theme.colors.textSecondary,
                ),
              ),
            const Spacer(),
            if (has && length > Duration.zero)
              _MediaProgress(
                playing: playing,
                length: length,
                positionAt: override != null
                    ? (_) => override.position
                    : playback!.positionAt,
                onSeek: (target) {
                  final curPos = override != null
                      ? override.position
                      : playback?.positionAt(DateTime.now());
                  unawaited(
                    KitMprisControl.seekTo(
                      serviceName: override?.serviceName,
                      target: target,
                      currentPosition: curPos,
                      trackId: override?.trackId,
                    ).then((_) => _refreshPlayers()),
                  );
                },
              ),
            const SizedBox(height: 3),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                control(
                  BarIcons.backward,
                  canPrev,
                  override != null
                      ? () => unawaited(
                          KitMprisControl.sendCommand(
                            override.serviceName,
                            'Previous',
                          ).then((_) => _refreshPlayers()),
                        )
                      : commands.previous,
                  18,
                ),
                control(
                  playing ? BarIcons.pauseFill : BarIcons.playFill,
                  available,
                  override != null
                      ? () => unawaited(
                          KitMprisControl.sendCommand(
                            override.serviceName,
                            'PlayPause',
                          ).then((_) => _refreshPlayers()),
                        )
                      : commands.playPause,
                  24,
                ),
                control(
                  BarIcons.forward,
                  canNext,
                  override != null
                      ? () => unawaited(
                          KitMprisControl.sendCommand(
                            override.serviceName,
                            'Next',
                          ).then((_) => _refreshPlayers()),
                        )
                      : commands.next,
                  18,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Interactive progress scrubber for the active MPRIS track.
class _MediaProgress extends StatefulWidget {
  const _MediaProgress({
    required this.playing,
    required this.length,
    required this.positionAt,
    this.onSeek,
  });

  final bool playing;
  final Duration length;
  final Duration Function(DateTime now) positionAt;
  final ValueChanged<Duration>? onSeek;

  @override
  State<_MediaProgress> createState() => _MediaProgressState();
}

class _MediaProgressState extends State<_MediaProgress> {
  Timer? _tick;
  double? _scrubFraction;

  void _syncTick() {
    if (widget.playing && _tick == null) {
      _tick = Timer.periodic(const Duration(milliseconds: 500), (_) {
        if (mounted && _scrubFraction == null) setState(() {});
      });
    } else if (!widget.playing && _tick != null) {
      _tick?.cancel();
      _tick = null;
    }
  }

  @override
  void initState() {
    super.initState();
    _syncTick();
  }

  @override
  void didUpdateWidget(covariant _MediaProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing != widget.playing) _syncTick();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  double _fractionFor(double dx, double width) =>
      width <= 0 ? 0.0 : (dx / width).clamp(0.0, 1.0);

  void _commitSeek(double fraction) {
    final us = (widget.length.inMicroseconds * fraction).round();
    widget.onSeek?.call(Duration(microseconds: us));
  }

  @override
  Widget build(BuildContext context) {
    final ink = context.shellTheme.colors.textPrimary;
    final ends = BorderRadius.circular(KitStyle.of(context).pill(4));
    final played =
        _scrubFraction ??
        mediaProgress(
          widget.positionAt(DateTime.now()).inMicroseconds,
          widget.length.inMicroseconds,
        );
    final bar = SizedBox(
      height: _scrubFraction != null ? 5 : 3,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: ink.withValues(alpha: 0.14),
          borderRadius: ends,
        ),
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: played,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: ink.withValues(alpha: _scrubFraction != null ? 0.9 : 0.6),
              borderRadius: ends,
            ),
          ),
        ),
      ),
    );
    if (widget.onSeek == null) return bar;
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final f = _fractionFor(d.localPosition.dx, w);
            setState(() => _scrubFraction = null);
            _commitSeek(f);
          },
          onHorizontalDragUpdate: (d) =>
              setState(() => _scrubFraction = _fractionFor(d.localPosition.dx, w)),
          onHorizontalDragEnd: (_) {
            final f = _scrubFraction;
            setState(() => _scrubFraction = null);
            if (f != null) _commitSeek(f);
          },
          onHorizontalDragCancel: () => setState(() => _scrubFraction = null),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: bar,
          ),
        );
      },
    );
  }
}

class _SliderTile extends StatefulWidget {
  const _SliderTile({
    required this.label,
    required this.value,
    required this.leading,
    required this.onChanged,
    required this.onChangeEnd,
    this.trailing,
    this.trailingWidget,
    this.reading,
    this.onChangeStart,
    this.onOpen,
    this.enabled = true,
  });

  final String label;
  final String? reading;
  final double value;
  final bool enabled;
  final IconData leading;
  final IconData? trailing;
  final Widget? trailingWidget;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;
  final VoidCallback? onChangeStart;
  final VoidCallback? onOpen;

  @override
  State<_SliderTile> createState() => _SliderTileState();
}

class _SliderTileState extends State<_SliderTile> {
  bool _hovered = false;
  bool _headerPressed = false;
  bool _dragging = false;

  void _onTouchChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    watchKitInput();
    touchInput.addListener(_onTouchChanged);
  }

  @override
  void dispose() {
    touchInput.removeListener(_onTouchChanged);
    super.dispose();
  }

  void _setHovered(bool next) {
    if (_hovered == next || !mounted) return;
    setState(() => _hovered = next);
  }

  void _setDragging(bool next) {
    if (_dragging == next || !mounted) return;
    setState(() => _dragging = next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final scope = _CcGlassScope.of(context);
    final macFloating =
        style.archetype == KitShellArchetype.macos && scope.floating;
    final bool showReading = switch (scope.sliderReading) {
      BarCcSliderReading.always => true,
      BarCcSliderReading.hidden => false,
      BarCcSliderReading.whileDragging => _dragging,
      BarCcSliderReading.followLook => !macFloating || _dragging,
    };
    final tile = MouseRegion(
      onEnter: (_) => _setHovered(true),
      onExit: (_) => _setHovered(false),
      child: _Tile(
        radius: style.corner(_C.sliderRadius),
        hovered: _hovered && macFloating,
        pressed: _headerPressed,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Pressable(
                onTap: widget.onOpen,
                focusable: false,
                scale: scope.floating ? 1.0 : Pressable.large,
                wash: !macFloating,
                onHighlight: (_, pressed) {
                  if (pressed != _headerPressed && mounted) {
                    setState(() => _headerPressed = pressed);
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          widget.label,
                          style: BarType.section.copyWith(
                            color: theme.colors.textPrimary,
                          ),
                        ),
                      ),
                      if (widget.reading != null)
                        Padding(
                          padding: EdgeInsets.only(
                            right: widget.onOpen != null ? 5 : 0,
                          ),
                          child: AnimatedOpacity(
                            opacity: showReading ? 1.0 : 0.0,
                            duration: KitMotion.duration(
                              context,
                              KitMotion.fade,
                            ),
                            child: Text(
                              widget.reading!,
                              style: BarType.caption.copyWith(
                                fontSize: 11,
                                color: theme.colors.textSecondary,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (widget.onOpen != null)
                        _OpenHint(hovered: _hovered || _dragging),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              MacSlider(
                value: widget.value,
                enabled: widget.enabled,
                showKnob: !macFloating || _hovered || _dragging || touchInput.value,
                leading: widget.leading,
                trailing: widget.trailing,
                trailingWidget: widget.trailingWidget,
                height: 17,
                onActivate: widget.onOpen,
                onChangeStart: () {
                  _setDragging(true);
                  widget.onChangeStart?.call();
                },
                onChanged: (value) {
                  if (!_dragging) _setDragging(true);
                  widget.onChanged(value);
                },
                onChangeEnd: (value) {
                  _setDragging(false);
                  widget.onChangeEnd(value);
                },
              ),
            ],
          ),
        ),
      ),
    );
    return tile;
  }
}

