part of 'tray_flyout.dart';

class _AlwaysHiddenToggleChip extends StatelessWidget {
  const _AlwaysHiddenToggleChip({
    required this.active,
    required this.count,
    required this.compact,
    required this.onTap,
  });

  final bool active;
  final int count;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;

    return TrayActionChip(
      tooltip: context.tr(
        active ? 'Hide Always Hidden' : 'Reveal Always Hidden',
      ),
      onTap: onTap,
      active: active,
      radius: style.corner(8),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 4 : 5,
      ),
      fillColor: ink.withValues(alpha: 0.06),
      hoverFillColor: ink.withValues(alpha: 0.12),
      pressFillColor: ink.withValues(alpha: 0.17),
      activeFillColor: accent.withValues(alpha: 0.18),
      activeBorderColor: accent.withValues(alpha: 0.45),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            active ? BarIcons.chevronLeft2 : BarIcons.eyeSlash,
            size: 11,
            color: active ? accent : theme.colors.textSecondary,
          ),
          if (!compact) ...<Widget>[
            const SizedBox(width: 4),
            Text(
              context.tr('Always Hidden'),
              style: BarType.caption.copyWith(
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
                color: active ? accent : theme.colors.textSecondary,
              ),
            ),
          ],
          const SizedBox(width: 4),
          Text(
            '$count',
            style: BarType.caption.copyWith(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: active ? accent : theme.colors.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SmallIconAction extends StatelessWidget {
  const _SmallIconAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;

    return TrayActionChip(
      tooltip: tooltip,
      onTap: onTap,
      width: 24,
      height: 24,
      radius: style.corner(7),
      fillColor: ink.withValues(alpha: 0.05),
      hoverFillColor: ink.withValues(alpha: 0.12),
      pressFillColor: ink.withValues(alpha: 0.18),
      pressScale: 0.90,
      hoverScale: 1.04,
      child: Icon(
        icon,
        size: 13,
        color: theme.colors.textSecondary,
      ),
    );
  }
}

class _SmallPillButton extends StatelessWidget {
  const _SmallPillButton({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;

    return TrayActionChip(
      onTap: onTap,
      active: active,
      radius: style.corner(8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      fillColor: ink.withValues(alpha: 0.06),
      hoverFillColor: ink.withValues(alpha: 0.12),
      pressFillColor: ink.withValues(alpha: 0.17),
      activeFillColor: accent.withValues(alpha: 0.18),
      activeBorderColor: accent.withValues(alpha: 0.45),
      child: Text(
        label,
        style: BarType.caption.copyWith(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: active ? accent : theme.colors.textSecondary,
        ),
      ),
    );
  }
}

class _LabeledDrawerCard extends StatelessWidget {
  const _LabeledDrawerCard({
    required this.entry,
    required this.accent,
    required this.highlighted,
    required this.iconWidget,
    required this.onCycleTier,
  });

  final _FlyoutEntry entry;
  final Color accent;
  final bool highlighted;
  final Widget iconWidget;
  final VoidCallback onCycleTier;

  String _tierLabel(BuildContext context, TrayItemTier tier) => switch (tier) {
    TrayItemTier.auto => context.tr('Auto'),
    TrayItemTier.shown => context.tr('Shown'),
    TrayItemTier.hidden => context.tr('Hidden'),
    TrayItemTier.alwaysHidden => context.tr('Always Hidden'),
    TrayItemTier.never => context.tr('Never'),
  };

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final tierText = _tierLabel(context, entry.tier);

    return TrayInteractiveSlot(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      radius: style.corner(10),
      baseColor: ink.withValues(alpha: 0.06),
      hoverColor: ink.withValues(alpha: 0.10),
      pressColor: ink.withValues(alpha: 0.14),
      borderColor: ink.withValues(alpha: 0.06),
      highlightBorderColor: accent,
      highlighted: highlighted,
      hoverScale: 1.0,
      pressScale: 0.985,
      child: Row(
        children: <Widget>[
          SizedBox(width: 24, height: 24, child: Center(child: iconWidget)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  entry.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.caption.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: ink,
                  ),
                ),
                if (entry.subtitle != null &&
                    entry.subtitle!.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 1),
                  Text(
                    entry.subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.caption.copyWith(
                      fontSize: 10,
                      color: theme.colors.textTertiary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          TrayActionChip(
            onTap: onCycleTier,
            active: entry.tier == TrayItemTier.shown,
            radius: style.corner(6),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            fillColor: ink.withValues(alpha: 0.08),
            hoverFillColor: ink.withValues(alpha: 0.14),
            pressFillColor: ink.withValues(alpha: 0.20),
            activeFillColor: accent.withValues(alpha: 0.18),
            pressScale: 0.92,
            hoverScale: 1.03,
            child: Text(
              tierText,
              style: BarType.caption.copyWith(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                color: entry.tier == TrayItemTier.shown
                    ? accent
                    : theme.colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
