part of 'look_page.dart';

class _Scene extends StatefulWidget {
  const _Scene({required this.replay, required this.onReplay});

  final int replay;
  final VoidCallback onReplay;

  @override
  State<_Scene> createState() => _SceneState();
}

class _SceneState extends State<_Scene> with SingleTickerProviderStateMixin {
  late final AnimationController _entry = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );
  bool _on = true;

  @override
  void didUpdateWidget(_Scene old) {
    super.didUpdateWidget(old);
    if (widget.replay != old.replay) _play();
  }

  void _play() {
    final tuning = KitStyle.of(context).panelGrow;
    _entry.animateWith(
      SpringSimulation(
        SpringDescription.withDampingRatio(
          mass: 1,
          stiffness: tuning.stiffness,
          ratio: tuning.dampingRatio,
        ),
        0,
        1,
        0,
      ),
    );
  }

  @override
  void dispose() {
    _entry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final accent = style.accent(theme);
    final popover = kitMaterialOf(context, KitTier.popover);
    final dock = kitMaterialOf(context, KitTier.dock);
    final hot = style.menuRow(theme, hot: true);
    final bead = style.panelBead;

    final Widget panel = KitGlass(
      material: popover,
      radius: style.outer(theme, popover.radius ?? 16),
      child: Padding(
        padding: EdgeInsets.all(10 * style.density),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    context.tr('Wi-Fi'),
                    style: BarType.title.copyWith(color: ink),
                  ),
                ),
                Transform.scale(
                  scale: 0.82,
                  alignment: Alignment.centerRight,
                  child: KitSwitch(
                    value: _on,
                    onChanged: (value) => setState(() => _on = value),
                  ),
                ),
              ],
            ),
            SizedBox(height: 6 * style.density),
            Container(
              height: 24,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(
                color: hot.fill,
                borderRadius: BorderRadius.circular(style.corner(6)),
              ),
              child: Text(
                context.tr('Network Settings…'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BarType.menuRow.copyWith(color: hot.ink),
              ),
            ),
            SizedBox(height: 8 * style.density),
            Row(
              children: <Widget>[
                Expanded(
                  child: DialogButton(
                    label: context.tr('Cancel'),
                    onTap: () {},
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: DialogButton(
                    label: context.tr('Replay'),
                    primary: true,
                    onTap: widget.onReplay,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(style.corner(12)),
      child: SizedBox(
        height: 184,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            const CustomPaint(painter: _Backdrop()),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 26,
              child: ColoredBox(
                color: style
                    .panelFill(theme.panelColor(theme.colors.panelBackground))
                    .withValues(alpha: style.opaque ? 1 : 0.72),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    children: <Widget>[
                      Icon(BarIcons.circleFill, size: 11, color: ink),
                      const SizedBox(width: 8),
                      Text(
                        context.tr('Files'),
                        style: BarType.appName.copyWith(
                          fontSize: 12,
                          color: ink,
                        ),
                      ),
                      const Spacer(),
                      for (var dot = 0; dot < 3; dot++)
                        Container(
                          width: dot == 0 ? 14 : 6,
                          height: 6,
                          margin: const EdgeInsets.only(right: 4),
                          decoration: BoxDecoration(
                            color: dot == 0
                                ? accent
                                : ink.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(style.pill(6)),
                          ),
                        ),
                      const Spacer(),
                      Icon(BarIcons.wifi, size: 12, color: ink),
                      const SizedBox(width: 8),
                      Text(
                        '9:41',
                        style: BarType.clock.copyWith(fontSize: 12, color: ink),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 14,
              top: 36,
              width: 232,
              child: AnimatedBuilder(
                animation: _entry,
                builder: (context, child) {
                  final grown = _entry.value;
                  final shown = Opacity(
                    opacity: grown.clamp(0.0, 1.0),
                    child: child,
                  );
                  return switch (style.entry) {
                    KitPanelEntry.fade => shown,
                    KitPanelEntry.slide => Transform.translate(
                      offset: Offset(0, -18 * (1 - grown)),
                      child: shown,
                    ),
                    KitPanelEntry.zoom => Transform.scale(
                      scale: bead.shortestSide +
                          (1 - bead.shortestSide) * grown,
                      child: shown,
                    ),
                    KitPanelEntry.grow => Transform.scale(
                      alignment: Alignment.topLeft,
                      scaleX: bead.width + (1 - bead.width) * grown,
                      scaleY: bead.height + (1 - bead.height) * grown,
                      child: shown,
                    ),
                  };
                },
                child: panel,
              ),
            ),
            Positioned(
              right: 14,
              bottom: 12,
              child: SizedBox(
                height: 46,
                child: KitGlass(
                  material: dock,
                  radius: style.corner(dock.radius ?? 20) * 0.7,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 7 * style.density,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        for (final (at, colour) in const <Color>[
                          Color(0xff3478f6),
                          Color(0xff34c759),
                          Color(0xffff9f0a),
                          Color(0xffaf52de),
                        ].indexed)
                          Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 3 * style.density,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: <Widget>[
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: switch (style.look.iconTint) {
                                      KitIconTint.original => colour,
                                      KitIconTint.mono => Color.lerp(
                                        const Color(0xff9a9a9f),
                                        const Color(0xff5c5c61),
                                        at / 3,
                                      ),
                                      KitIconTint.accent => Color.lerp(
                                        accent,
                                        const Color(0xff000000),
                                        at * 0.12,
                                      ),
                                    },
                                    borderRadius: BorderRadius.circular(
                                      style.corner(7),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Container(
                                  width: at == 0 ? 10 : 3,
                                  height: 3,
                                  decoration: BoxDecoration(
                                    color: at == 0
                                        ? accent
                                        : ink.withValues(
                                            alpha: at == 3 ? 0 : 0.5,
                                          ),
                                    borderRadius: BorderRadius.circular(
                                      style.pill(3),
                                    ),
                                  ),
                                ),
                              ],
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
    );
  }
}

/// Abstract layered wallpaper backdrop for previewing blur, glass refraction,
/// borders, and light/dark contrast cleanly.
class _Backdrop extends CustomPainter {
  const _Backdrop();

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas.drawRect(
      area,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color(0xff1e3a6e),
            Color(0xff5b3e96),
            Color(0xffc9665b),
            Color(0xffe9be82),
          ],
        ).createShader(area),
    );
    canvas.drawCircle(
      Offset(size.width * 0.20, size.height * 0.68),
      size.height * 0.42,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            const Color(0xfff4f1de).withValues(alpha: 0.72),
            const Color(0xfff4f1de).withValues(alpha: 0.0),
          ],
        ).createShader(
          Rect.fromCircle(
            center: Offset(size.width * 0.20, size.height * 0.68),
            radius: size.height * 0.42,
          ),
        ),
    );
    canvas.drawCircle(
      Offset(size.width * 0.78, size.height * 0.66),
      size.height * 0.38,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            const Color(0xff2a9d8f).withValues(alpha: 0.85),
            const Color(0xff2a9d8f).withValues(alpha: 0.0),
          ],
        ).createShader(
          Rect.fromCircle(
            center: Offset(size.width * 0.78, size.height * 0.66),
            radius: size.height * 0.38,
          ),
        ),
    );
    // Crisp high-contrast diagonal rib so backdrop blur strength is clearly
    // legible behind translucent panels without looking like a stray box.
    final rib = Path()
      ..moveTo(size.width * 0.44, 0)
      ..lineTo(size.width * 0.56, 0)
      ..lineTo(size.width * 0.36, size.height)
      ..lineTo(size.width * 0.24, size.height)
      ..close();
    canvas.drawPath(
      rib,
      Paint()..color = const Color(0x22ffffff),
    );
  }

  @override
  bool shouldRepaint(_Backdrop oldDelegate) => false;
}
