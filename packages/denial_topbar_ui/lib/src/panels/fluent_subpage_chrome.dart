/// Shared WinUI 3 / Fluent 2 primitives for Windows 11 Quick Settings subpages:
/// - [fluentSubpageCardFill] / [fluentSubpageCardBorder]: WinUI 3 card layer
///   fills (CardBackgroundFillColorDefault / Secondary) in both appearances
/// - [fluentSubpageRadius]: the 4px WinUI 3 control/card corner radius
/// - [FluentToggleSwitch]: 40x20 WinUI 3 pill switch (hollow outline when off,
///   accent fill when on)
/// - [FluentSubpageScaffold]: 48px `<- Title [Refresh] [Switch]` top header +
///   scrollable body + full-bleed 48px shaded `"More ... settings"` footer
/// - [FluentActionButton]: 30px Fluent primary/secondary elevation button
/// - [FluentSelectionBar]: 3x18px left vertical accent bar for active selection
library;

import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show KitModPanelScope;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/widgets.dart';

import 'fluent_quick_settings_atoms.dart' show fluentFooterTint;

/// WinUI 3 card corner radius (ControlCornerRadius / OverlayCornerRadius 4).
const double fluentSubpageRadius = 4.0;

/// WinUI 3 `CardBackgroundFillColorDefault` (resting) and
/// `CardBackgroundFillColorSecondary` (hover/selected) over the Acrylic layer.
Color fluentSubpageCardFill(ShellThemeData theme, {bool elevated = false}) {
  final dark = theme.brightness == Brightness.dark;
  if (dark) {
    return const Color(0xFFFFFFFF).withValues(alpha: elevated ? 0.085 : 0.045);
  }
  return const Color(0xFFFFFFFF).withValues(alpha: elevated ? 0.92 : 0.72);
}

/// WinUI 3 `CardStrokeColorDefault` hairline around subpage cards.
Color fluentSubpageCardBorder(ShellThemeData theme) {
  final dark = theme.brightness == Brightness.dark;
  return dark
      ? const Color(0xFFFFFFFF).withValues(alpha: 0.10)
      : const Color(0xFF000000).withValues(alpha: 0.10);
}

/// Pops the active subpage on the enclosing declarative Quick Settings surface.
void popFluentQuickSettingsSubpage(BuildContext context) {
  final cb = KitModPanelScope.of(context);
  final sid = cb.surfaceId ?? '';
  if (sid.isEmpty) return;
  final out = cb.output?.name ?? '';
  shellSurfaceRuntime.popSubpage(sid, outputName: out);
}

/// Closes the Quick Settings flyout and opens Shell Settings at [page].
void openFluentMoreSettings(String page) {
  unawaited(
    shellActions.dispatch(const ShellActionEnvelope(id: 'surface.close')),
  );
  unawaited(
    shellActions.dispatch(
      ShellActionEnvelope(
        id: 'dialog.open',
        params: <String, Object?>{'kind': 'settings', 'page': page},
      ),
    ),
  );
}

/// Authentic Windows 11 WinUI 3 40x20 pill toggle switch.
class FluentToggleSwitch extends StatefulWidget {
  const FluentToggleSwitch({
    required this.value,
    required this.onChanged,
    this.enabled = true,
    super.key,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool enabled;

  @override
  State<FluentToggleSwitch> createState() => _FluentToggleSwitchState();
}

class _FluentToggleSwitchState extends State<FluentToggleSwitch> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final onAccent = style.onAccent(theme);
    final dark = theme.brightness == Brightness.dark;
    final on = widget.value;
    final enabled = widget.enabled && widget.onChanged != null;

    final trackBg = on
        ? accent
        : (dark
              ? const Color(0xFFFFFFFF).withValues(alpha: _hovered ? 0.09 : 0.04)
              : const Color(0xFF000000).withValues(
                  alpha: _hovered ? 0.06 : 0.02,
                ));
    final trackBorder = on
        ? accent
        : theme.colors.textPrimary.withValues(alpha: dark ? 0.56 : 0.46);
    final thumbColor = on
        ? onAccent
        : theme.colors.textPrimary.withValues(alpha: dark ? 0.78 : 0.62);
    final thumbSize = _hovered ? 13.5 : 12.0;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => widget.onChanged!(!on) : null,
        child: Opacity(
          opacity: enabled ? 1.0 : 0.45,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: const Cubic(0.1, 0.9, 0.2, 1.0),
            width: 40,
            height: 20,
            padding: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              color: trackBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: trackBorder, width: 1.0),
            ),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 140),
              curve: const Cubic(0.1, 0.9, 0.2, 1.0),
              alignment: on ? Alignment.centerRight : Alignment.centerLeft,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: thumbSize,
                height: thumbSize,
                decoration: BoxDecoration(
                  color: thumbColor,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-bleed Windows 11 Quick Settings subpage chrome matching the root panel.
class FluentSubpageScaffold extends StatelessWidget {
  const FluentSubpageScaffold({
    required this.title,
    required this.body,
    required this.footerLabel,
    required this.onFooterTap,
    this.toggleValue,
    this.toggleEnabled = true,
    this.onToggle,
    this.onRefresh,
    this.refreshing = false,
    this.maxBodyHeight = 368,
    super.key,
  });

  final String title;
  final Widget body;
  final String footerLabel;
  final VoidCallback onFooterTap;
  final bool? toggleValue;
  final bool toggleEnabled;
  final ValueChanged<bool>? onToggle;
  final VoidCallback? onRefresh;
  final bool refreshing;
  final double maxBodyHeight;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    final hairline = ink.withValues(alpha: dark ? 0.10 : 0.085);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Top Header Bar: `<- Title  [Refresh] [Toggle]`
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: hairline, width: 0.8)),
          ),
          child: Row(
            children: <Widget>[
              Pressable(
                onTap: () => popFluentQuickSettingsSubpage(context),
                scale: 0.94,
                wash: true,
                shape: BorderRadius.circular(fluentSubpageRadius),
                semanticLabel: 'Back',
                child: SizedBox(
                  width: 32,
                  height: 32,
                  child: Center(
                    child: Icon(KitIcons.chevronLeft, size: 13.5, color: ink),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KitTypography.title.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: ink,
                  ),
                ),
              ),
              if (onRefresh != null) ...<Widget>[
                Pressable(
                  onTap: refreshing ? null : onRefresh,
                  scale: 0.94,
                  wash: true,
                  shape: BorderRadius.circular(fluentSubpageRadius),
                  semanticLabel: 'Refresh',
                  child: SizedBox(
                    width: 32,
                    height: 32,
                    child: Center(
                      child: Opacity(
                        opacity: refreshing ? 0.45 : 0.85,
                        child: Icon(
                          KitIcons.arrowClockwise,
                          size: 13.5,
                          color: ink,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              if (toggleValue != null && onToggle != null)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FluentToggleSwitch(
                    value: toggleValue!,
                    enabled: toggleEnabled,
                    onChanged: onToggle,
                  ),
                ),
            ],
          ),
        ),
        // Scrollable subpage body
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxBodyHeight),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: body,
          ),
        ),
        // Full-bleed 48px shaded footer bar ("More ... settings")
        Container(
          height: 48,
          decoration: BoxDecoration(
            color: fluentFooterTint(dark),
            border: Border(top: BorderSide(color: hairline, width: 1.0)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.centerLeft,
          child: Pressable(
            onTap: onFooterTap,
            scale: 0.98,
            wash: true,
            shape: BorderRadius.circular(fluentSubpageRadius),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Text(
                footerLabel,
                style: KitTypography.caption.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  color: ink,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Crisp Windows 11 30px Fluent button (`primary` = Accent fill, `secondary` =
/// elevated neutral fill with 1px hairline).
class FluentActionButton extends StatelessWidget {
  const FluentActionButton({
    required this.label,
    required this.onTap,
    this.primary = false,
    this.enabled = true,
    super.key,
  });

  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final onAccent = style.onAccent(theme);
    final dark = theme.brightness == Brightness.dark;
    final active = enabled && onTap != null;

    final bg = primary
        ? accent
        : (dark
              ? const Color(0xFFFFFFFF).withValues(alpha: 0.085)
              : const Color(0xFFFFFFFF).withValues(alpha: 0.85));
    final fg = primary ? onAccent : theme.colors.textPrimary;
    final border = primary
        ? accent.withValues(alpha: 0.65)
        : (dark
              ? const Color(0xFFFFFFFF).withValues(alpha: 0.13)
              : const Color(0xFF000000).withValues(alpha: 0.12));

    return Opacity(
      opacity: active ? 1.0 : 0.48,
      child: Pressable(
        onTap: active ? onTap : null,
        scale: 0.97,
        wash: true,
        shape: BorderRadius.circular(fluentSubpageRadius),
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(fluentSubpageRadius),
            border: Border.all(color: border, width: 0.85),
          ),
          child: Text(
            label,
            maxLines: 1,
            style: KitTypography.caption.copyWith(
              fontSize: 12,
              fontWeight: primary ? FontWeight.w600 : FontWeight.w500,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}

/// Windows 11 3x18px left vertical accent pill marking the active item in a
/// selectable card list (Sound outputs, Power modes).
class FluentSelectionBar extends StatelessWidget {
  const FluentSelectionBar({required this.active, super.key});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final accent = KitStyle.of(context).accent(context.shellTheme);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: 3,
      height: active ? 18 : 0,
      decoration: BoxDecoration(
        color: accent,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}
