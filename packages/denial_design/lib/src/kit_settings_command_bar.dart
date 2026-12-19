import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../kit_controls.dart' show KitSwitch;
import '../kit_icons.dart';
import '../kit_l10n.dart';
import '../kit_motion.dart';
import '../kit_pressable.dart';
import '../kit_settings_commands.dart';
import '../kit_settings_order.dart' show kitSettingsToggles;
import '../kit_style.dart';
import 'kit_settings_chrome.dart';

/// Renders matching executable `Ctrl+K` quick actions right inside the
/// Settings sidebar search results so users can toggle Dark Mode, Night Light,
/// presets, or Desktop Edit Mode without leaving the keyboard.
class KitSettingsCommandResults extends StatelessWidget {
  const KitSettingsCommandResults({
    required this.query,
    required this.commandPaletteActive,
    required this.onExecuted,
    super.key,
  });

  final String query;
  final bool commandPaletteActive;
  final VoidCallback onExecuted;

  @override
  Widget build(BuildContext context) {
    final matches = kitMatchSettingsCommands(
      kitSettingsCommands.all,
      query,
      limit: 5,
      includeFeaturedWhenEmpty: commandPaletteActive,
    );
    final toggleMatches = kitSettingsToggles.search(query, limit: 4);
    if (matches.isEmpty && toggleMatches.isEmpty) {
      return const SizedBox.shrink();
    }

    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final colors = theme.colors;
    final dark = theme.brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 12, 5),
          child: Row(
            children: <Widget>[
              Icon(Icons.bolt_rounded, size: 12, color: accent),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  zh ? '快捷指令' : 'Quick Actions',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: kitSettingsChromeType(
                    context,
                    11,
                    FontWeight.w700,
                    accent,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: colors.textPrimary.withValues(
                    alpha: dark ? 0.10 : 0.08,
                  ),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'Ctrl+K',
                  style: kitSettingsChromeType(
                    context,
                    9.5,
                    FontWeight.w600,
                    colors.textTertiary,
                  ),
                ),
              ),
            ],
          ),
        ),
        for (final hit in matches)
          _CommandActionTile(
            command: hit.command,
            zh: zh,
            accent: accent,
            onTap: () {
              hit.command.onExecute?.call();
              onExecuted();
            },
          ),
        for (final toggle in toggleMatches)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: colors.textPrimary.withValues(
                  alpha: dark ? 0.06 : 0.04,
                ),
                borderRadius: BorderRadius.circular(style.corner(8)),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      zh ? toggle.zhLabel : toggle.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: kitSettingsChromeType(
                        context,
                        12,
                        FontWeight.w500,
                        colors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  KitSwitch(
                    value: toggle.read(),
                    compact: true,
                    semanticLabel: zh ? toggle.zhLabel : toggle.label,
                    onChanged: toggle.write,
                  ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
          child: SizedBox(
            height: 1,
            child: ColoredBox(
              color: colors.hairline.withValues(alpha: dark ? 0.65 : 0.75),
            ),
          ),
        ),
      ],
    );
  }
}

class _CommandActionTile extends StatelessWidget {
  const _CommandActionTile({
    required this.command,
    required this.zh,
    required this.accent,
    required this.onTap,
  });

  final KitSettingsQuickCommand command;
  final bool zh;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final colors = theme.colors;
    final shape = BorderRadius.circular(style.corner(8));
    final subtitle = command.displaySubtitle(chinese: zh);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1.5),
      child: Pressable(
        onTap: onTap,
        scale: 0.98,
        shape: shape,
        builder: (context, hovered, _) => AnimatedContainer(
          duration: KitMotion.duration(context, KitMotion.fade),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: hovered
                ? accent.withValues(alpha: 0.16)
                : accent.withValues(alpha: 0.06),
            borderRadius: shape,
            border: Border.all(
              color: hovered
                  ? accent.withValues(alpha: 0.45)
                  : accent.withValues(alpha: 0.14),
              width: 0.7,
            ),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.20),
                  borderRadius: BorderRadius.circular(style.corner(5)),
                ),
                child: Icon(
                  kitIconForName(command.iconName),
                  size: 12,
                  color: accent,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      command.displayLabel(chinese: zh),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: kitSettingsChromeType(
                        context,
                        12,
                        FontWeight.w600,
                        colors.textPrimary,
                      ),
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: kitSettingsChromeType(
                          context,
                          10,
                          FontWeight.w400,
                          colors.textTertiary,
                        ),
                      ),
                  ],
                ),
              ),
              Icon(
                Icons.play_arrow_rounded,
                size: 14,
                color: accent,
              ),
            ],
          ),
        ),
        child: const SizedBox.shrink(),
      ),
    );
  }
}
