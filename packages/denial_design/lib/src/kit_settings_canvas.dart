import 'package:denial_flutter_sdk/theme.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../kit_l10n.dart';
import '../kit_motion.dart';
import '../kit_pressable.dart';
import '../kit_settings_ui.dart';
import '../kit_style.dart';

/// One step in a [KitSettingsCanvas] breadcrumb trail.
class KitSettingsBreadcrumbItem {
  const KitSettingsBreadcrumbItem({required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;
}

/// Centered, breathable settings reading canvas (`maxWidth: 680`, `36px` outer
/// margin) with an optional DMS-style drill-down back button and breadcrumb bar.
class KitSettingsCanvas extends StatelessWidget {
  const KitSettingsCanvas({
    required this.child,
    this.maxWidth = 680,
    this.horizontalMargin = 36,
    this.canGoBack = false,
    this.onBack,
    this.breadcrumbs = const <KitSettingsBreadcrumbItem>[],
    this.trailing,
    super.key,
  });

  final Widget child;
  final double maxWidth;
  final double horizontalMargin;
  final bool canGoBack;
  final VoidCallback? onBack;
  final List<KitSettingsBreadcrumbItem> breadcrumbs;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final showHeader = canGoBack || breadcrumbs.isNotEmpty || trailing != null;

    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontalMargin),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (showHeader) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 6),
                  child: Row(
                    children: <Widget>[
                      if (canGoBack && onBack != null) ...<Widget>[
                        Pressable(
                          onTap: onBack,
                          scale: Pressable.small,
                          wash: true,
                          semanticLabel: kitTr(context, 'Back'),
                          shape: BorderRadius.circular(style.corner(8)),
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Icon(
                              Icons.arrow_back_rounded,
                              size: 16,
                              color: theme.colors.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          runSpacing: 4,
                          children: <Widget>[
                            for (var i = 0; i < breadcrumbs.length; i++) ...<Widget>[
                              if (i > 0)
                                Text(
                                  '/',
                                  style: KitSettingsType.caption(context),
                                ),
                              if (breadcrumbs[i].onTap != null &&
                                  i < breadcrumbs.length - 1)
                                Pressable(
                                  onTap: breadcrumbs[i].onTap,
                                  scale: 0.98,
                                  child: Text(
                                    breadcrumbs[i].label,
                                    style: KitSettingsType.caption(
                                      context,
                                      color: style.accent(theme),
                                    ),
                                  ),
                                )
                              else
                                Text(
                                  breadcrumbs[i].label,
                                  style: i == breadcrumbs.length - 1
                                      ? KitSettingsType.rowLabel(context)
                                            .copyWith(
                                              fontWeight: FontWeight.w600,
                                            )
                                      : KitSettingsType.caption(context),
                                ),
                            ],
                          ],
                        ),
                      ),
                      if (trailing != null) trailing!,
                    ],
                  ),
                ),
              ],
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// One drill-down destination row displayed on a DMS-style Settings Hub root.
class KitSettingsHubEntry {
  const KitSettingsHubEntry({
    required this.id,
    required this.icon,
    required this.title,
    required this.summary,
    required this.builder,
  });

  final String id;
  final IconData icon;
  final String title;
  final String summary;
  final WidgetBuilder builder;
}

/// DMS-style Hub overview with summary entry rows that slide cleanly into
/// focused sub-pages with breadcrumb and keyboard (`Alt+Left` / `Backspace`)
/// return.
class KitSettingsHubDrilldown extends StatelessWidget {
  const KitSettingsHubDrilldown({
    required this.hubTitle,
    required this.activeSubId,
    required this.entries,
    required this.onOpenSub,
    required this.onBackToRoot,
    this.hero,
    this.rootTitle,
    this.footer,
    super.key,
  });

  final String hubTitle;
  final String? activeSubId;
  final List<KitSettingsHubEntry> entries;
  final ValueChanged<String> onOpenSub;
  final VoidCallback onBackToRoot;
  final Widget? hero;

  /// Heading above the entry rows on the root page; [hubTitle] by default so
  /// a hero can introduce the same subject without repeating its name.
  final String? rootTitle;

  /// Optional widget placed below the root entry section (e.g. plugin-contributed
  /// settings sections).
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    KitSettingsHubEntry? activeEntry;
    if (activeSubId != null) {
      for (final e in entries) {
        if (e.id == activeSubId) {
          activeEntry = e;
          break;
        }
      }
    }

    final Widget body;
    if (activeEntry == null) {
      body = KitSettingsScrollView(
        key: const ValueKey<String>('hub-root'),
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 28),
        children: <Widget>[
          if (hero != null) hero!,
          KitSettingsSection(
            title: rootTitle ?? hubTitle,
            children: <Widget>[
              for (final entry in entries)
                Semantics(
                  button: true,
                  label: '${entry.title}: ${entry.summary}',
                  child: Pressable(
                    onTap: () => onOpenSub(entry.id),
                    scale: 0.99,
                    wash: true,
                    shape: BorderRadius.circular(style.corner(8)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(
                                style.corner(8),
                              ),
                            ),
                            child: Icon(entry.icon, size: 16, color: accent),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  entry.title,
                                  style: KitSettingsType.rowLabel(context)
                                      .copyWith(fontWeight: FontWeight.w600),
                                ),
                                if (entry.summary.isNotEmpty) ...<Widget>[
                                  const SizedBox(height: 2),
                                  Text(
                                    entry.summary,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: KitSettingsType.caption(context),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: theme.colors.textTertiary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (footer != null) footer!,
        ],
      );
    } else {
      body = Focus(
        key: ValueKey<String>('hub-sub-${activeEntry.id}'),
        onKeyEvent: (_, event) {
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          final key = event.logicalKey;
          final alt = HardwareKeyboard.instance.isAltPressed;
          if (alt && key == LogicalKeyboardKey.arrowLeft) {
            onBackToRoot();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
              child: Row(
                children: <Widget>[
                  Pressable(
                    onTap: onBackToRoot,
                    scale: Pressable.small,
                    wash: true,
                    semanticLabel: kitTr(context, 'Back'),
                    shape: BorderRadius.circular(style.corner(8)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.arrow_back_rounded,
                            size: 15,
                            color: accent,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            hubTitle,
                            style: KitSettingsType.caption(
                              context,
                              color: accent,
                            ).copyWith(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Text(' / ', style: KitSettingsType.caption(context)),
                  Expanded(
                    child: Text(
                      activeEntry.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitSettingsType.rowLabel(
                        context,
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    'Alt+←',
                    style: KitSettingsType.caption(
                      context,
                      color: theme.colors.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: KitSettingsScrollView(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 28),
                children: <Widget>[activeEntry.builder(context)],
              ),
            ),
          ],
        ),
      );
    }

    return AnimatedSwitcher(
      duration: KitMotion.duration(
        context,
        const Duration(milliseconds: 180),
      ),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: Offset(activeEntry == null ? -0.04 : 0.04, 0),
            end: Offset.zero,
          ).animate(anim),
          child: child,
        ),
      ),
      layoutBuilder: (current, previous) => Stack(
        fit: StackFit.expand,
        children: <Widget>[...previous, ?current],
      ),
      child: body,
    );
  }
}
