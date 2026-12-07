part of 'bar_settings_panel.dart';

class _LiquidGlassPreviewCard extends StatelessWidget {
  const _LiquidGlassPreviewCard({
    required this.frost,
    required this.useSystemGlass,
  });

  final double frost;
  final bool useSystemGlass;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final dockMat = kitMaterialOf(context, KitTier.dock);
    final menuMat = kitMaterialOf(context, KitTier.menu);
    final popoverMat = kitMaterialOf(context, KitTier.popover);
    final ink = dark ? const Color(0xffffffff) : const Color(0xff141820);
    final softInk = ink.withValues(alpha: 0.65);

    Widget caption(String text) => Text(
      text,
      style: KitSettingsType.caption(context).copyWith(
        fontSize: 10,
        fontWeight: FontWeight.w600,
        color: const Color(0xffffffff),
        shadows: const <Shadow>[
          Shadow(color: Color(0x88000000), blurRadius: 4),
        ],
      ),
    );

    Widget appDot(Color c) => Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: c,
        borderRadius: BorderRadius.circular(4),
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: 126,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              // Scenic sky + foliage + sunlit architectural backdrop so both
              // clear refraction and frosted legibility are immediately legible.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      Color(0xff5fa8e8),
                      Color(0xff9ad0f5),
                      Color(0xff4f8f54),
                      Color(0xff2d5a34),
                    ],
                    stops: <double>[0.0, 0.42, 0.72, 1.0],
                  ),
                ),
              ),
              Positioned(
                right: -24,
                top: -12,
                child: Container(
                  width: 150,
                  height: 92,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(46),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[Color(0xfff5f3ec), Color(0xffcfd7df)],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                top: 12,
                bottom: 24,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // 1. Popover surface (Control Centre / Wi-Fi pill)
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          caption(context.tr('Popovers & Control Centre')),
                          const SizedBox(height: 5),
                          Expanded(
                            child: KitGlass(
                              material: popoverMat,
                              tier: KitTier.popover,
                              radius: 14,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                child: Row(
                                  children: <Widget>[
                                    Icon(BarIcons.wifi, size: 14, color: ink),
                                    const SizedBox(width: 6),
                                    Icon(
                                      BarIcons.bluetooth,
                                      size: 14,
                                      color: ink,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        context.tr('Search'),
                                        overflow: TextOverflow.ellipsis,
                                        style: KitSettingsType.note(
                                          context,
                                        ).copyWith(color: softInk),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    // 2. Context Menu surface (calmer, higher legibility frost)
                    Expanded(
                      flex: 4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          caption(context.tr('Context Menus')),
                          const SizedBox(height: 5),
                          Expanded(
                            child: KitGlass(
                              material: menuMat,
                              tier: KitTier.menu,
                              radius: 12,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 6,
                                ),
                                child: Column(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceEvenly,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Container(
                                      height: 6,
                                      width: 48,
                                      decoration: BoxDecoration(
                                        color: ink.withValues(alpha: 0.72),
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                    ),
                                    Container(
                                      height: 6,
                                      width: 34,
                                      decoration: BoxDecoration(
                                        color: ink.withValues(alpha: 0.42),
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    // 3. Dock surface (sculpted liquid capsule)
                    Expanded(
                      flex: 4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          caption(context.tr('Dock')),
                          const SizedBox(height: 5),
                          Expanded(
                            child: Center(
                              child: SizedBox(
                                height: 30,
                                child: KitGlass(
                                  material: dockMat,
                                  tier: KitTier.dock,
                                  radius: 15,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        appDot(const Color(0xff007aff)),
                                        const SizedBox(width: 5),
                                        appDot(const Color(0xff30d158)),
                                        const SizedBox(width: 5),
                                        appDot(const Color(0xffff9f0a)),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 6,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    caption(
                      useSystemGlass
                          ? context.tr('Follow system')
                          : frost <= 0.25
                          ? context.tr('Clear glass')
                          : frost >= 0.75
                          ? context.tr('Tinted')
                          : context.tr('Balanced'),
                    ),
                    if (kitGlassSurfaces.hasAnyOverrides)
                      caption(context.tr('Custom')),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared chip-selector row with per-row Reset link for open/popover animations.
Widget _motionChipRow<M>(
  BuildContext context, {
  required String label,
  required M value,
  required M defaultValue,
  required List<M> values,
  required String Function(M) labelFor,
  required ValueChanged<M> onSelected,
}) => Padding(
  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Row(
        children: <Widget>[
          Expanded(
            child: Text(label, style: KitSettingsType.rowLabel(context)),
          ),
          if (value != defaultValue)
            Pressable(
              onTap: () => onSelected(defaultValue),
              scale: 0.96,
              child: Text(
                context.tr('Reset'),
                style: KitSettingsType.caption(
                  context,
                  color: KitStyle.of(context).accent(context.shellTheme),
                ).copyWith(fontWeight: FontWeight.w500),
              ),
            ),
        ],
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: <Widget>[
          for (final motion in values)
            KitSettingsChip(
              label: labelFor(motion),
              selected: value == motion,
              onTap: () => onSelected(motion),
            ),
        ],
      ),
    ],
  ),
);
