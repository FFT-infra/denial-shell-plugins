import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import '../kit_settings_ui.dart';
import '../kit_style.dart';

/// Unified polished empty-state card with an icon, clear title, concise
/// explanation, and an optional primary call-to-action button.
class KitEmptyState extends StatelessWidget {
  const KitEmptyState({
    required this.icon,
    required this.title,
    this.description,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
    this.compact = false,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? description;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;

    return Semantics(
      container: true,
      label: description == null || description!.isEmpty
          ? title
          : '$title, $description',
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 16 : 22,
          vertical: compact ? 16 : 24,
        ),
        decoration: BoxDecoration(
          color: ink.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(style.corner(12)),
          border: Border.all(
            color: theme.colors.hairlineSoft.withValues(alpha: 0.7),
            width: 0.8,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: compact ? 34 : 42,
              height: compact ? 34 : 42,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(style.corner(11)),
              ),
              child: Icon(
                icon,
                size: compact ? 18 : 21,
                color: accent,
              ),
            ),
            SizedBox(height: compact ? 8 : 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: KitSettingsType.rowLabel(context).copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (description != null && description!.trim().isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Text(
                  description!,
                  textAlign: TextAlign.center,
                  style: KitSettingsType.note(context),
                ),
              ),
            ],
            if (actionLabel != null && onAction != null) ...<Widget>[
              SizedBox(height: compact ? 10 : 14),
              KitSettingsButton(
                label: actionLabel!,
                icon: actionIcon,
                primary: true,
                onTap: onAction,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
