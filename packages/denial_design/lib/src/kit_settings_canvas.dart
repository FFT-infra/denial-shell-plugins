import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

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
                          semanticLabel: 'Back',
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
                                      ? KitSettingsType.rowLabel(context).copyWith(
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
