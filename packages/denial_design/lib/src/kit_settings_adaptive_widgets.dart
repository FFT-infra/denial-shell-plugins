import 'package:denial_flutter_sdk/theme.dart';
import 'package:material_ui/material_ui.dart' show Icons, Tooltip;
import 'package:flutter/widgets.dart';

import '../kit_controls.dart' show KitSwitch;
import '../kit_l10n.dart';
import '../kit_motion.dart';
import '../kit_pressable.dart';
import '../kit_settings_ui.dart';
import '../kit_style.dart';
import 'kit_settings_blueprint_controller.dart';

/// Natural human-readable status pill replacing raw developer layer codes
/// (`L1/L2/L3`) in settings hub headers.
class KitSettingsStatusPill extends StatelessWidget {
  const KitSettingsStatusPill({
    required this.label,
    this.dotColor,
    this.icon,
    this.highlighted = false,
    this.onTap,
    super.key,
  });

  final String label;
  final Color? dotColor;
  final IconData? icon;
  final bool highlighted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = dotColor ?? style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    final radius = BorderRadius.circular(style.corner(99));

    final body = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
      decoration: BoxDecoration(
        color: highlighted
            ? accent.withValues(alpha: dark ? 0.18 : 0.12)
            : ink.withValues(alpha: dark ? 0.07 : 0.05),
        borderRadius: radius,
        border: Border.all(
          color: highlighted
              ? accent.withValues(alpha: 0.42)
              : ink.withValues(alpha: dark ? 0.11 : 0.10),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 12.5, color: highlighted ? accent : theme.colors.textSecondary),
            const SizedBox(width: 5),
          ] else ...<Widget>[
            Container(
              width: 6.5,
              height: 6.5,
              decoration: BoxDecoration(
                color: accent,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KitSettingsType.note(
                context,
                color: highlighted ? accent : ink.withValues(alpha: 0.88),
              ).copyWith(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return body;
    return Pressable(onTap: onTap, scale: 0.97, shape: radius, child: body);
  }
}

/// Quiet 28px icon-only chrome button for the Settings header. Keeps the
/// header free of competing labelled pills; a tooltip carries the meaning.
class KitSettingsIconButton extends StatelessWidget {
  const KitSettingsIconButton({
    required this.icon,
    required this.tooltip,
    this.highlighted = false,
    this.onTap,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final bool highlighted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;
    final dark = theme.brightness == Brightness.dark;
    final shape = BorderRadius.circular(style.corner(8));
    final body = Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: highlighted
            ? accent.withValues(alpha: dark ? 0.20 : 0.14)
            : const Color(0x00000000),
        borderRadius: shape,
      ),
      child: Icon(
        icon,
        size: 15,
        color: highlighted ? accent : ink.withValues(alpha: 0.62),
      ),
    );
    if (onTap == null) return body;
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 420),
      child: Pressable(
        onTap: onTap,
        scale: 0.94,
        wash: true,
        semanticLabel: tooltip,
        shape: shape,
        child: body,
      ),
    );
  }
}

/// Collapsible progressive-disclosure card used to tuck low-frequency
/// developer, diagnostic, and fine-tuning controls out of primary view.
class KitSettingsAdvancedSection extends StatefulWidget {
  const KitSettingsAdvancedSection({
    required this.children,
    this.title,
    this.subtitle,
    this.icon = Icons.tune_rounded,
    this.initiallyExpanded = false,
    this.bottomGap = 18,
    super.key,
  });

  final String? title;
  final String? subtitle;
  final IconData icon;
  final bool initiallyExpanded;
  final double bottomGap;
  final List<Widget> children;

  @override
  State<KitSettingsAdvancedSection> createState() =>
      _KitSettingsAdvancedSectionState();
}

class _KitSettingsAdvancedSectionState
    extends State<KitSettingsAdvancedSection> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  void didUpdateWidget(KitSettingsAdvancedSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A deep link can flip the parent's reveal flag after this section was
    // already built collapsed, so honour a false-to-true transition.
    if (widget.initiallyExpanded && !oldWidget.initiallyExpanded && !_expanded) {
      _expanded = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final dark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(style.corner(11));
    final heading =
        widget.title ?? (zh ? '高级与开发者' : 'Advanced & Developer');
    final hint = widget.subtitle ??
        (zh
            ? '事件钩子、底层接口与高阶微调选项'
            : 'Event hooks, low-level interfaces, and fine tuning');

    return Padding(
      padding: EdgeInsets.only(bottom: widget.bottomGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Pressable(
            onTap: () => setState(() => _expanded = !_expanded),
            scale: 0.99,
            shape: radius,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: ink.withValues(alpha: dark ? 0.04 : 0.03),
                borderRadius: radius,
                border: Border.all(
                  color: ink.withValues(alpha: dark ? 0.08 : 0.09),
                ),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    widget.icon,
                    size: 16,
                    color: theme.colors.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          heading,
                          style: KitSettingsType.rowLabel(context),
                        ),
                        if (hint.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 1),
                          Text(hint, style: KitSettingsType.note(context)),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0.0,
                    duration: KitMotion.duration(context, KitMotion.fade),
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 18,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...<Widget>[
            const SizedBox(height: 12),
            ...widget.children,
          ],
        ],
      ),
    );
  }
}

/// Bottom footer card allowing power users to reveal any tabs or sections
/// folded by the active preset's `settingsBlueprint`.
class KitSettingsShowAllUnderlyingBar extends StatelessWidget {
  const KitSettingsShowAllUnderlyingBar({this.hubId, super.key});

  /// When set, shows only when [hubId] has hidden tabs or sections (or when
  /// the toggle is currently on so the user can turn it back off).
  final String? hubId;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: kitSettingsBlueprint,
      builder: (context, _) {
        final hasHidden = hubId == null
            ? kitSettingsBlueprint.hasHiddenItems
            : kitSettingsBlueprint.hasHiddenForHub(hubId!);
        final showAll = kitSettingsBlueprint.showAllUnderlying;
        if (!hasHidden && !showAll) return const SizedBox.shrink();

        final zh = kitIsChinese(context);
        final theme = context.shellTheme;
        final style = KitStyle.of(context);
        final ink = theme.colors.textPrimary;
        final dark = theme.brightness == Brightness.dark;

        return Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: ink.withValues(alpha: dark ? 0.04 : 0.03),
              borderRadius: BorderRadius.circular(style.corner(11)),
              border: Border.all(
                color: ink.withValues(alpha: dark ? 0.08 : 0.09),
              ),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  Icons.visibility_outlined,
                  size: 16,
                  color: theme.colors.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        zh ? '显示全部底层选项' : 'Show all underlying options',
                        style: KitSettingsType.rowLabel(context),
                      ),
                      Text(
                        zh
                            ? '当前桌面风格已自动隐藏无关项，开启后可自由混搭全部选项'
                            : 'This style hides unrelated controls by default; turn on to reveal everything.',
                        style: KitSettingsType.note(context),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                KitSwitch(
                  value: showAll,
                  compact: true,
                  onChanged: kitSettingsBlueprint.setShowAllUnderlying,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
