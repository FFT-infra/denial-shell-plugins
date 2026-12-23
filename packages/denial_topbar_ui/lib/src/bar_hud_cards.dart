part of 'bar_hud.dart';

class _FluentBottomOsdCard extends StatelessWidget {
  const _FluentBottomOsdCard({required this.snapshot, required this.fade});

  final BarHudSnapshot snapshot;
  final Animation<double> fade;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    final level = (snapshot.level ?? 0.0).clamp(0.0, 1.0);
    final pct = snapshot.muted ? 0 : (level * 100).round();
    final trackBg = ink.withValues(alpha: dark ? 0.22 : 0.16);
    final thumbOuter = dark ? const Color(0xFF383A40) : const Color(0xFFFFFFFF);
    final material = kitMaterialOf(context, KitTier.popover);

    return Listener(
      onPointerSignal: (event) {
        if (event is! PointerScrollEvent || snapshot.onStepDelta == null) return;
        snapshot.onStepDelta!(event.scrollDelta.dy < 0 ? 0.04 : -0.04);
      },
      child: MouseRegion(
        onEnter: (_) => BarHudHost.setHovered(true),
        onExit: (_) => BarHudHost.setHovered(false),
        child: KitGlass(
          material: material,
          radius: 8,
          fade: fade,
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: <Widget>[
                Icon(
                  snapshot.leadingIcon,
                  size: 16.5,
                  color: snapshot.muted ? theme.colors.textTertiary : ink,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final w = constraints.maxWidth;
                      const r = 7.0;
                      final usable = (w - r * 2).clamp(1.0, double.infinity);
                      final cx = r + usable * (snapshot.muted ? 0.0 : level);
                      void jump(double dx) {
                        final next = ((dx - r) / usable).clamp(0.0, 1.0);
                        snapshot.onChanged?.call(next);
                      }

                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: snapshot.onChanged == null
                            ? null
                            : (d) {
                                snapshot.onChangeStart?.call();
                                final next = ((d.localPosition.dx - r) / usable)
                                    .clamp(0.0, 1.0);
                                snapshot.onChanged!(next);
                                snapshot.onChangeEnd?.call(next);
                              },
                        onHorizontalDragStart: snapshot.onChanged == null
                            ? null
                            : (d) {
                                BarHudHost.setDragging(true);
                                snapshot.onChangeStart?.call();
                                jump(d.localPosition.dx);
                              },
                        onHorizontalDragUpdate: snapshot.onChanged == null
                            ? null
                            : (d) => jump(d.localPosition.dx),
                        onHorizontalDragEnd: snapshot.onChanged == null
                            ? null
                            : (_) {
                                BarHudHost.setDragging(false);
                                snapshot.onChangeEnd?.call(level);
                              },
                        child: SizedBox(
                          height: 28,
                          child: Stack(
                            alignment: Alignment.centerLeft,
                            children: <Widget>[
                              Positioned(
                                left: 0,
                                right: 0,
                                child: Container(
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: trackBg,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 0,
                                width: cx.clamp(4.0, w),
                                child: Container(
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: snapshot.muted
                                        ? theme.colors.textTertiary
                                        : accent,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: (cx - r).clamp(
                                  0.0,
                                  (w - r * 2).clamp(0.0, double.infinity),
                                ),
                                child: Container(
                                  width: r * 2,
                                  height: r * 2,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: thumbOuter,
                                    border: Border.all(
                                      color: ink.withValues(alpha: 0.16),
                                      width: 0.85,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: snapshot.muted
                                          ? theme.colors.textTertiary
                                          : accent,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 24,
                  child: Text(
                    '$pct',
                    textAlign: TextAlign.right,
                    style: KitTypography.caption.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: ink,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OmarchyBottomOsdCard extends StatelessWidget {
  const _OmarchyBottomOsdCard({required this.snapshot});

  final BarHudSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;
    final bg = theme.colors.background.withValues(alpha: 0.97);
    final border = Color.lerp(theme.colors.hairline, accent, 0.55)!;
    final level = (snapshot.level ?? 0.0).clamp(0.0, 1.0);
    final pct = snapshot.muted ? 0 : (level * 100).round();

    return Listener(
      onPointerSignal: (event) {
        if (event is! PointerScrollEvent || snapshot.onStepDelta == null) return;
        snapshot.onStepDelta!(event.scrollDelta.dy < 0 ? 0.04 : -0.04);
      },
      child: MouseRegion(
        onEnter: (_) => BarHudHost.setHovered(true),
        onExit: (_) => BarHudHost.setHovered(false),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: bg,
            border: Border.all(color: border, width: 2),
          ),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 22,
                child: Icon(
                  snapshot.leadingIcon,
                  size: 18,
                  color: snapshot.muted ? theme.colors.textTertiary : ink,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth.clamp(1.0, double.infinity);
                    void jump(double dx) {
                      snapshot.onChanged?.call((dx / w).clamp(0.0, 1.0));
                    }

                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: snapshot.onChanged == null
                          ? null
                          : (d) {
                              snapshot.onChangeStart?.call();
                              final next = (d.localPosition.dx / w).clamp(
                                0.0,
                                1.0,
                              );
                              snapshot.onChanged!(next);
                              snapshot.onChangeEnd?.call(next);
                            },
                      onHorizontalDragStart: snapshot.onChanged == null
                          ? null
                          : (d) {
                              snapshot.onChangeStart?.call();
                              jump(d.localPosition.dx);
                            },
                      onHorizontalDragUpdate: snapshot.onChanged == null
                          ? null
                          : (d) => jump(d.localPosition.dx),
                      onHorizontalDragEnd: snapshot.onChanged == null
                          ? null
                          : (_) => snapshot.onChangeEnd?.call(
                              (snapshot.level ?? 0.0).clamp(0.0, 1.0),
                            ),
                      child: SizedBox(
                        height: 20,
                        child: Center(
                          child: Container(
                            height: 6,
                            width: double.infinity,
                            color: ink.withValues(alpha: 0.45),
                            alignment: Alignment.centerLeft,
                            child: AnimatedFractionallySizedBox(
                              duration: const Duration(milliseconds: 140),
                              curve: Curves.easeOutCubic,
                              widthFactor: snapshot.muted ? 0.0 : level,
                              heightFactor: 1.0,
                              child: ColoredBox(color: accent),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 16),
              SizedBox(
                width: 42,
                child: Text(
                  '$pct%',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: ink,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BarHudCard extends StatefulWidget {
  const _BarHudCard({
    required this.snapshot,
    required this.fade,
    required this.closePad,
    required this.onDismiss,
  });

  final BarHudSnapshot snapshot;
  final Animation<double> fade;
  final double closePad;
  final VoidCallback onDismiss;

  @override
  State<_BarHudCard> createState() => _BarHudCardState();
}

class _BarHudCardState extends State<_BarHudCard> {
  bool _hovered = false;
  bool _closeHover = false;

  bool get _isHovered => _hovered || widget.snapshot.forceHover;

  void _setHover(bool value) {
    if (_hovered == value) return;
    setState(() => _hovered = value);
    BarHudHost.setHovered(value);
  }

  @override
  void dispose() {
    if (_hovered) BarHudHost.setHovered(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = theme.brightness == Brightness.dark;
    final useTahoeGlass =
        !kitGlassTint.value &&
        !style.usesSystemGlass &&
        style.surfaceMode == KitSurfaceMode.liquidGlass &&
        style.chrome.macHudLayout;
    final fg = useTahoeGlass
        ? const Color(0xffffffff)
        : theme.colors.textPrimary;
    final dim = useTahoeGlass
        ? const Color(0xb8ffffff)
        : theme.colors.textSecondary;
    final snap = widget.snapshot;
    final isLevel =
        snap.kind == BarHudKind.volume || snap.kind == BarHudKind.brightness;
    final material = _hudFloatingMaterial(context);

    Widget capsule;
    if (isLevel) {
      final level = (snap.level ?? 0.0).clamp(0.0, 1.0);
      const double pillRadius = 31.5;
      Widget levelBody = Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(left: 2),
              child: Text(
                snap.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BarType.title.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.15,
                  color: fg,
                  decoration: TextDecoration.none,
                  shadows: useTahoeGlass
                      ? const <Shadow>[
                          Shadow(color: Color(0x28000000), blurRadius: 3.0, offset: Offset(0, 0.5)),
                        ]
                      : null,
                ),
              ),
            ),
            const SizedBox(height: 5),
            SizedBox(
              height: 22,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  SizedBox(
                    width: 20,
                    child: Center(
                      child:
                          snap.kind == BarHudKind.volume &&
                              snap.leadingIcon != BarIcons.headphones
                          ? AnimatedVolumeGlyph(
                              volume: level,
                              muted: snap.muted,
                              size: 17.5,
                              showWaves: false,
                              color: fg.withValues(alpha: snap.muted ? 0.72 : 0.96),
                            )
                          : snap.kind == BarHudKind.brightness
                          ? AnimatedBrightnessGlyph(
                              level: 0.15 + level * 0.25,
                              size: 15.0,
                              color: fg.withValues(alpha: 0.92),
                            )
                          : BarGlyph(
                              snap.leadingIcon,
                              size: 16.0,
                              color: fg.withValues(alpha: snap.muted ? 0.72 : 0.96),
                            ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: <Widget>[
                        // Live-measured macOS precision dots:
                        // 17 crisp 1.9pt dots sitting 3.5pt beneath the
                        // centered 4.0pt white track (fading out on hover).
                        Positioned(
                          left: 2,
                          right: 2,
                          top: 15.0,
                          child: AnimatedOpacity(
                            duration: KitMotion.duration(
                              context,
                              const Duration(milliseconds: 150),
                            ),
                            opacity: _isHovered ? 0.0 : 1.0,
                            child: SizedBox(
                              height: 3,
                              child: CustomPaint(
                                painter: _NativeOsdTickDotsPainter(
                                  color: fg.withValues(
                                    alpha: dark ? 0.44 : 0.58,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        KitSlider(
                          value: level,
                          height: 16,
                          enabled: true,
                          showKnob: _isHovered,
                          onChangeStart: snap.onChangeStart,
                          onChanged: snap.onChanged ?? (_) {},
                          onChangeEnd: snap.onChangeEnd,
                        ),
                      ],
                    ),
                  ),
                  if (snap.trailingIcon != null) ...<Widget>[
                    const SizedBox(width: 7),
                    SizedBox(
                      width: 20,
                      child: Center(
                        child: snap.kind == BarHudKind.brightness
                            ? AnimatedBrightnessGlyph(
                                level: 0.55 + level * 0.45,
                                size: 17.5,
                                color: fg.withValues(alpha: 0.96),
                              )
                            : BarGlyph(
                                snap.trailingIcon!,
                                size: 17.5,
                                color: fg.withValues(alpha: 0.96),
                              ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
      if (useTahoeGlass) {
        levelBody = ShellTheme(
          data: theme.copyWith(colors: kitHighContrastDarkGlassColors),
          child: levelBody,
        );
      }
      capsule = SizedBox(
        width: 290,
        height: 63,
        child: KitGlass(
          material: material,
          radius: style.outer(theme, pillRadius),
          fill: material.fill.fixed
              ? null
              : style.panelFill(theme.panelColor(theme.colors.panelBackground)),
          hudPill: useTahoeGlass,
          elevation: 1.0,
          tier: KitTier.popover,
          fade: widget.fade,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerSignal: (event) {
              if (event is! PointerScrollEvent || snap.onStepDelta == null) {
                return;
              }
              final dy = event.scrollDelta.dy;
              if (dy == 0) return;
              snap.onStepDelta!(dy < 0 ? 0.05 : -0.05);
            },
            child: levelBody,
          ),
        ),
      );
    } else {
      capsule = _buildBadgeCapsule(
        context,
        snap: snap,
        theme: theme,
        style: style,
        material: material,
        dark: dark,
        fg: fg,
        dim: dim,
      );
    }

    return MouseRegion(
      onEnter: (_) => _setHover(true),
      onExit: (_) => _setHover(false),
      child: Padding(
        padding: EdgeInsets.only(top: widget.closePad, left: widget.closePad),
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            capsule,
            _buildCloseOverlayButton(context, dark: dark),
          ],
        ),
      ),
    );
  }

  Widget _buildBadgeCapsule(
    BuildContext context, {
    required BarHudSnapshot snap,
    required ShellThemeData theme,
    required KitStyle style,
    required KitMaterial material,
    required bool dark,
    required Color fg,
    required Color dim,
  }) {
    final badgeAccent = snap.accent ?? style.accent(theme);
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 210, maxWidth: 280),
      child: KitGlass(
        material: material,
        radius: style.outer(theme, 28),
        fill: material.fill.fixed
            ? null
            : style.panelFill(theme.panelColor(theme.colors.panelBackground)),
        hudPill:
            !kitGlassTint.value &&
            !style.usesSystemGlass &&
            style.surfaceMode == KitSurfaceMode.liquidGlass &&
            style.chrome.macHudLayout,
        elevation: 1.0,
        tier: KitTier.popover,
        fade: widget.fade,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: badgeAccent.withValues(alpha: dark ? 0.28 : 0.22),
                  borderRadius: style.disc(28),
                ),
                child: BarGlyph(snap.leadingIcon, size: 14, color: badgeAccent),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      snap.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.title.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: fg,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    if (snap.subtitle != null)
                      Text(
                        snap.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BarType.caption.copyWith(
                          fontSize: 11.5,
                          color: dim,
                          decoration: TextDecoration.none,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCloseOverlayButton(BuildContext context, {required bool dark}) {
    final closeBg = _closeHover
        ? (dark ? const Color(0xff4a4a50) : const Color(0xffffffff))
        : (dark ? const Color(0xee38383d) : const Color(0xf0ededf0));
    final closeFg = dark ? const Color(0xddffffff) : const Color(0xaa1c1c1e);
    return Positioned(
      top: -4,
      left: -4,
      child: IgnorePointer(
        ignoring: !_isHovered,
        child: AnimatedOpacity(
          duration: KitMotion.duration(
            context,
            const Duration(milliseconds: 150),
          ),
          opacity: _isHovered ? 1.0 : 0.0,
          child: AnimatedScale(
            duration: KitMotion.duration(
              context,
              const Duration(milliseconds: 170),
            ),
            curve: Curves.easeOutCubic,
            scale: _isHovered ? 1.0 : 0.72,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _closeHover = true),
              onExit: (_) => setState(() => _closeHover = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onDismiss,
                child: Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: closeBg,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: dark
                          ? const Color(0x38ffffff)
                          : const Color(0x24000000),
                      width: 0.65,
                    ),
                    boxShadow: const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x30000000),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Icon(Icons.close_rounded, size: 13, color: closeFg),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NativeOsdTickDotsPainter extends CustomPainter {
  const _NativeOsdTickDotsPainter({required this.color});

  final Color color;
  static const int _count = 17;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0) return;
    final paint = Paint()..color = color;
    final cy = size.height / 2;
    const r = 0.95;
    final span = size.width - r * 2;
    for (var i = 0; i < _count; i++) {
      final x = r + span * (i / (_count - 1));
      canvas.drawCircle(Offset(x, cy), r, paint);
    }
  }

  @override
  bool shouldRepaint(_NativeOsdTickDotsPainter old) => old.color != color;
}
