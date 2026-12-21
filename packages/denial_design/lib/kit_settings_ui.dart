import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart' show Icons, RawScrollbar;
import 'package:flutter/widgets.dart';

import 'kit_l10n.dart';
import 'kit_motion.dart';
import 'kit_pressable.dart';
import 'kit_style.dart';
import 'src/kit_settings_blueprint_controller.dart';
import 'src/kit_settings_inputs.dart';

export 'src/kit_app_class_picker.dart';
export 'src/kit_bar_shape_board.dart';
export 'src/kit_caps_gate.dart';
export 'src/kit_empty_state.dart';
import 'kit_settings_theme.dart';
export 'kit_settings_theme.dart';
export 'kit_settings_undo.dart';
export 'src/kit_settings_adaptive_widgets.dart';
export 'src/kit_settings_ux_widgets.dart';
export 'src/kit_settings_canvas.dart';
export 'src/kit_settings_chrome.dart'
    show KitSettingsPageTab, KitSettingsPageTabs;
export 'src/kit_settings_focus_anchor.dart';
export 'src/kit_settings_inputs.dart';
export 'src/kit_settings_rows.dart';
export 'src/kit_settings_toggle_registry.dart';

/// Shared typography and spacing grammar for every page inside Shell Settings
/// (Desktop, Bar, Dock, Extensions, and System).
abstract final class KitSettingsType {
  static const List<String> _cjkFallback = <String>[
    'Source Han Sans CN',
    'Noto Sans CJK SC',
  ];

  static TextStyle _base(
    BuildContext context, {
    required double size,
    required FontWeight weight,
    required Color color,
    double height = 1.25,
    double letterSpacing = 0,
    bool tabular = false,
  }) {
    final style = KitStyle.of(context);
    return TextStyle(
      fontFamily: style.fontFamily,
      package: style.fontFamily == null ? null : style.fontPackage,
      fontFamilyFallback: _cjkFallback,
      fontSize: size * style.fontScale,
      fontWeight: style.weight(weight),
      height: height,
      letterSpacing: letterSpacing,
      color: color,
      decoration: TextDecoration.none,
      fontFeatures: tabular
          ? const <FontFeature>[FontFeature.tabularFigures()]
          : null,
    );
  }

  static TextStyle pageTitle(BuildContext context) => _base(
    context,
    size: 17,
    weight: FontWeight.w700,
    color: context.shellTheme.colors.textPrimary,
    height: 1.2,
  );

  static TextStyle pageSubtitle(BuildContext context) => _base(
    context,
    size: 12.5,
    weight: FontWeight.w400,
    color: context.shellTheme.colors.textSecondary,
    height: 1.35,
  );

  static TextStyle sectionTitle(BuildContext context) => _base(
    context,
    size: 12.5,
    weight: FontWeight.w600,
    color: context.shellTheme.colors.textSecondary,
    letterSpacing: 0.15,
  );

  static TextStyle rowLabel(BuildContext context, {Color? color}) => _base(
    context,
    size: 13.5,
    weight: FontWeight.w500,
    color: color ?? context.shellTheme.colors.textPrimary,
  );

  static TextStyle caption(BuildContext context, {Color? color}) => _base(
    context,
    size: 12,
    weight: FontWeight.w400,
    color: color ?? context.shellTheme.colors.textSecondary,
    height: 1.38,
  );

  static TextStyle note(BuildContext context, {Color? color}) => _base(
    context,
    size: 11.5,
    weight: FontWeight.w400,
    color: color ?? context.shellTheme.colors.textTertiary,
    height: 1.4,
  );

  static TextStyle value(BuildContext context, {Color? color}) => _base(
    context,
    size: 12.5,
    weight: FontWeight.w500,
    color: color ?? context.shellTheme.colors.textSecondary,
    tabular: true,
  );

  static TextStyle button(
    BuildContext context, {
    required Color color,
    FontWeight weight = FontWeight.w500,
  }) => _base(
    context,
    size: 12.5,
    weight: weight,
    color: color,
    height: 1.15,
  );
}

/// Consistent scrollable container for every settings page: uniform padding,
/// crisp wheel response, and unobtrusive scrollbar.
/// Marks a subtree as embedded inside a [KitProgressiveDrawer] so nested
/// [KitSettingsScrollView] widgets automatically flatten into a non-scrolling
/// `Column` without nested scrollbars or unbounded height errors.
class KitSettingsEmbeddedScope extends InheritedWidget {
  const KitSettingsEmbeddedScope({required super.child, super.key});

  static bool isEmbedded(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KitSettingsEmbeddedScope>() !=
      null;

  @override
  bool updateShouldNotify(covariant KitSettingsEmbeddedScope oldWidget) => false;
}

class KitSettingsScrollView extends StatefulWidget {
  const KitSettingsScrollView({
    required this.children,
    this.padding = const EdgeInsets.fromLTRB(22, 16, 22, 28),
    this.controller,
    super.key,
  });

  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  final ScrollController? controller;

  @override
  State<KitSettingsScrollView> createState() => _KitSettingsScrollViewState();
}

class _KitSettingsScrollViewState extends State<KitSettingsScrollView> {
  ScrollController? _owned;

  ScrollController get _controller =>
      widget.controller ?? (_owned ??= ScrollController());

  @override
  void dispose() {
    _owned?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (KitSettingsEmbeddedScope.isEmbedded(context)) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: widget.children,
      );
    }
    final colors = context.shellTheme.colors;
    return RawScrollbar(
      controller: _controller,
      thickness: 5,
      radius: const Radius.circular(3),
      thumbColor: colors.textPrimary.withValues(alpha: 0.20),
      crossAxisMargin: 3,
      mainAxisMargin: 6,
      child: Listener(
        onPointerSignal: (event) {
          if (event is! PointerScrollEvent || !_controller.hasClients) return;
          final pos = _controller.position;
          if (pos.maxScrollExtent <= 0) return;
          final next = (pos.pixels + event.scrollDelta.dy).clamp(
            pos.minScrollExtent,
            pos.maxScrollExtent,
          );
          if (next != pos.pixels) {
            _controller.jumpTo(next.toDouble());
          }
        },
        child: SingleChildScrollView(
          controller: _controller,
          padding: widget.padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: widget.children,
          ),
        ),
      ),
    );
  }
}

/// One tab descriptor for [KitSettingsSubTabs].
@immutable
class KitSettingsSubTab<T> {
  const KitSettingsSubTab({
    required this.id,
    required this.label,
    this.icon,
    this.badge,
  });

  final T id;
  final String label;
  final IconData? icon;
  final String? badge;
}

/// Clean segmented/pill sub-tab strip pinned at the top of each canonical
/// Settings hub so 6 sidebar hubs organize rich sub-views without vertical walls.
class KitSettingsSubTabs<T> extends StatelessWidget {
  const KitSettingsSubTabs({
    required this.tabs,
    required this.active,
    required this.onChanged,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(22, 12, 22, 6),
    super.key,
  });

  final List<KitSettingsSubTab<T>> tabs;
  final T active;
  final ValueChanged<T> onChanged;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final trackRadius = BorderRadius.circular(style.corner(10));
    final pillRadius = BorderRadius.circular(style.corner(8));

    return Padding(
      padding: padding,
      child: Row(
        children: <Widget>[
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: ink.withValues(alpha: dark ? 0.06 : 0.045),
                  borderRadius: trackRadius,
                  border: Border.all(
                    color: ink.withValues(alpha: dark ? 0.08 : 0.09),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (final tab in tabs)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1.5),
                        child: Pressable(
                          onTap: () => onChanged(tab.id),
                          scale: 0.97,
                          shape: pillRadius,
                          builder: (context, hovered, _) {
                            final selected = tab.id == active;
                            final fg = selected
                                ? style.onAccent(theme)
                                : ink.withValues(alpha: hovered ? 0.95 : 0.78);
                            return AnimatedContainer(
                              duration: KitMotion.duration(
                                context,
                                KitMotion.fade,
                              ),
                              height: 30,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? accent
                                    : hovered
                                    ? ink.withValues(alpha: 0.07)
                                    : const Color(0x00000000),
                                borderRadius: pillRadius,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  if (tab.icon != null) ...<Widget>[
                                    Icon(tab.icon, size: 14, color: fg),
                                    const SizedBox(width: 6),
                                  ],
                                  Text(
                                    tab.label,
                                    maxLines: 1,
                                    softWrap: false,
                                    style: KitSettingsType.button(
                                      context,
                                      color: fg,
                                      weight: selected
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                    ),
                                  ),
                                  if (tab.badge != null &&
                                      tab.badge!.isNotEmpty) ...<Widget>[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: selected
                                            ? style
                                                  .onAccent(theme)
                                                  .withValues(alpha: 0.22)
                                            : accent.withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                      child: Text(
                                        tab.badge!,
                                        style: KitSettingsType.note(
                                          context,
                                          color: selected
                                              ? style.onAccent(theme)
                                              : accent,
                                        ).copyWith(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                          child: const SizedBox.shrink(),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: 10),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Precedence layer tag for [KitSettingsLayerBadge] illustrating the 4-layer
/// unidirectional configuration chain (L1 Preset/Shell -> L2 Appearance ->
/// L3 Surface -> L4 Monitor).
enum KitSettingsLayer {
  preset(1, 'L1', Color(0xff0a84ff)),
  appearance(2, 'L2', Color(0xffbf5af2)),
  surface(3, 'L3', Color(0xff30a46c)),
  monitor(4, 'L4', Color(0xffff9f0a));

  const KitSettingsLayer(this.rank, this.code, this.color);

  final int rank;
  final String code;
  final Color color;
}

/// Concise provenance pill showing which configuration layer currently governs
/// a hub or section (e.g. `L1 预设: macOS`, `L2 外观覆写: JS 壳包`).
class KitSettingsLayerBadge extends StatelessWidget {
  const KitSettingsLayerBadge({
    required this.layer,
    required this.label,
    this.detail,
    this.onTap,
    super.key,
  });

  final KitSettingsLayer layer;
  final String label;
  final String? detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = KitStyle.of(context);
    final color = layer.color;
    final radius = BorderRadius.circular(style.corner(8));
    final body = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: radius,
        border: Border.all(color: color.withValues(alpha: 0.34), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              detail == null || detail!.isEmpty ? label : '$label: $detail',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KitSettingsType.note(
                context,
                color: context.shellTheme.colors.textPrimary.withValues(
                  alpha: 0.9,
                ),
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

/// Unified titled card group for settings rows with crisp inset dividers,
/// optional header action/reset link, and optional explanatory footer note.
class KitSettingsSection extends StatelessWidget {
  const KitSettingsSection({
    required this.children,
    this.title,
    this.note,
    this.onReset,
    this.resetLabel,
    this.headerActionLabel,
    this.onHeaderAction,
    this.trailing,
    this.modified = false,
    this.bottomGap = 18,
    super.key,
  });

  final String? title;
  final String? note;
  final VoidCallback? onReset;
  final String? resetLabel;

  /// A header link that navigates somewhere rather than restoring defaults.
  /// [onReset] marks a section as "modified" (it gets the dot and survives the
  /// Modified-only filter), which is wrong for a plain link, so this is a
  /// separate slot.
  final String? headerActionLabel;
  final VoidCallback? onHeaderAction;
  final Widget? trailing;
  final bool modified;
  final double bottomGap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final isModified = modified || onReset != null;
    if (kitSettingsBlueprint.modifiedOnly && !isModified) {
      return const SizedBox.shrink();
    }
    final p = KitSettingsThemePalette.of(context);
    final radius = BorderRadius.circular(p.cardRadius);
    final effectiveBottomGap = bottomGap == 18 ? p.sectionGap : bottomGap;

    return Padding(
      padding: EdgeInsets.only(bottom: effectiveBottomGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (title != null ||
              onReset != null ||
              onHeaderAction != null ||
              trailing != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Row(
                children: <Widget>[
                  if (isModified) ...<Widget>[
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.only(right: 7),
                      decoration: BoxDecoration(
                        color: p.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                  Expanded(
                    child: title != null
                        ? Text(
                            title!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: KitSettingsType.sectionTitle(
                              context,
                            ).copyWith(color: p.textSecondary),
                          )
                        : const SizedBox.shrink(),
                  ),
                  ?trailing,
                  if (onReset != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: Pressable(
                        onTap: onReset,
                        scale: 0.96,
                        child: Text(
                          resetLabel ??
                              (kitIsChinese(context) ? '还原此组' : 'Reset'),
                          style: KitSettingsType.caption(
                            context,
                            color: p.accent,
                          ).copyWith(fontWeight: FontWeight.w500),
                        ),
                      ),
                    ),
                  if (onHeaderAction != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: Pressable(
                        onTap: onHeaderAction,
                        scale: 0.96,
                        child: Text(
                          headerActionLabel ?? '',
                          style: KitSettingsType.caption(
                            context,
                            color: p.accent,
                          ).copyWith(fontWeight: FontWeight.w500),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: p.cardBg,
              borderRadius: radius,
              border: Border.all(color: p.hairline, width: 0.75),
              boxShadow: !p.isDark && p.visualStyle != KitSettingsVisualStyle.omarchy
                  ? const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x07000000),
                        blurRadius: 10,
                        offset: Offset(0, 1),
                      ),
                    ]
                  : null,
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (var i = 0; i < children.length; i++) ...<Widget>[
                    if (i > 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: SizedBox(
                          height: 0.75,
                          child: ColoredBox(color: p.hairline),
                        ),
                      ),
                    children[i],
                  ],
                ],
              ),
            ),
          ),
          if (note != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 7, 4, 0),
              child: Text(
                note!,
                style: KitSettingsType.note(context, color: p.textTertiary),
              ),
            ),
        ],
      ),
    );
  }
}

/// Contextual callout banner inside a settings page (e.g., when a feature is
/// disabled or overridden globally), with optional one-tap action button.
class KitSettingsBanner extends StatelessWidget {
  const KitSettingsBanner({
    required this.message,
    this.icon = Icons.info_outline_rounded,
    this.actionLabel,
    this.onAction,
    this.accentTone = false,
    this.bottomGap = 16,
    super.key,
  });

  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool accentTone;
  final double bottomGap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;
    final dark = theme.brightness == Brightness.dark;
    final bg = accentTone
        ? accent.withValues(alpha: dark ? 0.14 : 0.10)
        : ink.withValues(alpha: dark ? 0.06 : 0.045);
    final border = accentTone
        ? accent.withValues(alpha: 0.35)
        : ink.withValues(alpha: dark ? 0.10 : 0.11);

    return Padding(
      padding: EdgeInsets.only(bottom: bottomGap),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(style.corner(10)),
          border: Border.all(color: border),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              icon,
              size: 16,
              color: accentTone ? accent : theme.colors.textSecondary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: KitSettingsType.caption(
                  context,
                  color: theme.colors.textPrimary.withValues(alpha: 0.9),
                ),
              ),
            ),
            if (actionLabel != null && onAction != null) ...<Widget>[
              const SizedBox(width: 12),
              KitSettingsButton(
                label: actionLabel!,
                onTap: onAction,
                primary: true,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
