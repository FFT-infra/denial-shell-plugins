part of 'control_center.dart';

class _Tile extends StatefulWidget {
  const _Tile({
    required this.radius,
    required this.child,
    this.interactive = false,
    this.hoverDarken = false,
    this.hovered = false,
    this.pressed = false,
  });

  /// The corner radius as drawn: the caller has taken it through the look.
  final double radius;
  final Widget child;
  final bool interactive;
  final bool hoverDarken;

  /// A tile that can be pressed as a whole lifts a shade under the pointer
  /// and another under a press.
  final bool hovered;
  final bool pressed;

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> with SingleTickerProviderStateMixin {
  static const KitSpringTuning _hoverTuning = KitSpringTuning(420, 0.94);

  late final KitSpring _hoverSpring = KitSpring(0.0, _hoverTuning);
  late final KitSpring _pressSpring = KitSpring(
    0.0,
    Pressable.glassPressTuning,
  );
  late final KitSprings _springs = KitSprings(this, <KitSpring>[
    _hoverSpring,
    _pressSpring,
  ]);

  bool _pointerHovered = false;
  Alignment _hoverOrigin = Alignment.center;
  Alignment _pressOrigin = Alignment.center;
  Offset? _downLocal;
  Offset _dragPull = Offset.zero;
  double _stretchX = 1.0;
  double _stretchY = 1.0;

  @override
  void initState() {
    super.initState();
    watchKitInput();
    touchInput.addListener(_onTouchInput);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTargets();
  }

  @override
  void dispose() {
    touchInput.removeListener(_onTouchInput);
    _springs.dispose();
    super.dispose();
  }

  void _onTouchInput() {
    if (touchInput.value && _pointerHovered && mounted) {
      setState(() => _pointerHovered = false);
      _syncTargets();
    }
  }

  void _syncTargets() {
    final effectiveHovered =
        widget.interactive &&
        !touchInput.value &&
        (_pointerHovered || widget.hovered);
    final nextHover = effectiveHovered ? 1.0 : 0.0;
    final nextPress = widget.pressed ? 1.0 : 0.0;
    if (nextHover == _hoverSpring.target && nextPress == _pressSpring.target) {
      return;
    }
    _hoverSpring.target = nextHover;
    _pressSpring.target = nextPress;
    _springs.kick(reduceMotion: KitMotion.reduced(context));
  }

  Alignment? _alignmentAt(Offset globalPosition) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || box.size.isEmpty) return null;
    final local = box.globalToLocal(globalPosition);
    final ax = ((local.dx / box.size.width) * 2.0 - 1.0).clamp(-1.0, 1.0);
    final ay = ((local.dy / box.size.height) * 2.0 - 1.0).clamp(-1.0, 1.0);
    return Alignment(ax, ay);
  }

  static bool _isTouchKind(PointerDeviceKind kind) =>
      kind == PointerDeviceKind.touch || kind == PointerDeviceKind.stylus;

  void _onHoverEnter(PointerEnterEvent event) {
    if (!widget.interactive || touchInput.value || _isTouchKind(event.kind)) {
      return;
    }
    final next = _alignmentAt(event.position);
    setState(() {
      _pointerHovered = true;
      if (next != null) _hoverOrigin = next;
    });
    _syncTargets();
  }

  void _onHoverMove(PointerHoverEvent event) {
    if (!widget.interactive || touchInput.value || _isTouchKind(event.kind)) {
      return;
    }
    final next = _alignmentAt(event.position);
    if (next == null) return;
    final dx = next.x - _hoverOrigin.x;
    final dy = next.y - _hoverOrigin.y;
    if (!_pointerHovered || dx * dx + dy * dy > 0.0002) {
      setState(() {
        _pointerHovered = true;
        _hoverOrigin = next;
      });
      _syncTargets();
    }
  }

  void _onHoverExit(PointerExitEvent _) {
    if (!_pointerHovered) return;
    setState(() => _pointerHovered = false);
    _syncTargets();
  }

  void _recordOrigin(PointerDownEvent event) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || box.size.isEmpty) return;
    final local = box.globalToLocal(event.position);
    _downLocal = local;
    _dragPull = Offset.zero;
    _stretchX = 1.0;
    _stretchY = 1.0;
    final next = _alignmentAt(event.position);
    if (next == null || next == _pressOrigin) return;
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
    final nextOrigin = _alignmentAt(event.position) ?? _pressOrigin;
    if (len < 0.5) {
      if (_dragPull != Offset.zero || _stretchX != 1.0 || _stretchY != 1.0) {
        setState(() {
          _pressOrigin = nextOrigin;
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
      _pressOrigin = nextOrigin;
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
    if (!widget.interactive && _pointerHovered) {
      _pointerHovered = false;
    }
    if (old.pressed && !widget.pressed) {
      _downLocal = null;
      _dragPull = Offset.zero;
      _stretchX = 1.0;
      _stretchY = 1.0;
    }
    if (old.hovered != widget.hovered ||
        old.pressed != widget.pressed ||
        old.interactive != widget.interactive) {
      _syncTargets();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final scope = _CcGlassScope.of(context);
    if (scope.floating) {
      Widget plate = AnimatedBuilder(
        animation: _springs,
        child: widget.child,
        builder: (context, child) {
          final h = _hoverSpring.value.clamp(0.0, 1.0).toDouble();
          final p = _pressSpring.value.clamp(0.0, 1.0).toDouble();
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
                    (KitStyle.of(context).archetype == KitShellArchetype.macos
                        ? kitEffectiveControlCenterConvexity()
                        : null),
                grouped: false,
                fade: scope.fade,
                condenseOpen: scope.waveOpen && !scope.morphing,
                fadeFocusBlur: 0.0,
                focusBlurEnabled: !scope.morphing,
                hover: h,
                hoverOrigin: _hoverOrigin,
                hoverDarken: widget.hoverDarken,
                press: p,
                pressOrigin: _pressOrigin,
                blur: scope.blur,
                child: child,
              ),
            ),
          );
        },
      );
      plate = Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _recordOrigin,
        onPointerMove: _trackDrag,
        onPointerUp: (_) => _clearDrag(),
        onPointerCancel: (_) => _clearDrag(),
        child: plate,
      );
      if (widget.interactive) {
        plate = MouseRegion(
          hitTestBehavior: HitTestBehavior.translucent,
          opaque: false,
          onEnter: _onHoverEnter,
          onHover: _onHoverMove,
          onExit: _onHoverExit,
          child: plate,
        );
      }
      return plate;
    }
    final effectiveHovered =
        widget.hovered ||
        (widget.interactive && !touchInput.value && _pointerHovered);
    final flat = AnimatedContainer(
      duration: KitMotion.duration(
        context,
        widget.pressed ? KitMotion.wash : KitMotion.enter,
      ),
      decoration: BoxDecoration(
        color: theme.colors.textPrimary.withValues(
          alpha: widget.pressed
              ? 0.17
              : effectiveHovered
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
    if (!widget.interactive) return flat;
    return MouseRegion(
      hitTestBehavior: HitTestBehavior.translucent,
      opaque: false,
      onEnter: _onHoverEnter,
      onExit: _onHoverExit,
      child: flat,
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
    this.glassHoverDarken = false,
  });

  final VoidCallback? onTap;
  final double radius;
  final bool darken;
  final bool glassHoverDarken;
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
    final interactive = widget.onTap != null;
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
        interactive: interactive,
        hoverDarken: widget.glassHoverDarken,
        hovered: _hovered && interactive,
        pressed: _pressed,
        child: widget.child,
      ),
    );
  }
}
