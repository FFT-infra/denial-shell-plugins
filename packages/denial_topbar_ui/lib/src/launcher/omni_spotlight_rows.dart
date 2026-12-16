import 'dart:ui' show PointerDeviceKind;

import 'package:denial_design/continuous_corners.dart';
import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellDragPayload,
        ShellDragPayloadKind,
        ShellDragPoint,
        shellCrossSurfaceDragBus;
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'omni_launcher_cards.dart';
import 'omni_launcher_models.dart';
import 'omni_spotlight_logic.dart';

/// Shared macOS 26 Spotlight typography helpers matching the original
/// `denial_spotlight` proportions without relying on external package fonts.
abstract final class OmniSpotType {
  static const List<String> _fallback = <String>[
    'Source Han Sans CN',
    'Noto Sans CJK SC',
  ];

  static TextStyle _base(
    BuildContext context,
    double size,
    FontWeight weight,
  ) {
    final style = KitStyle.of(context);
    return TextStyle(
      fontFamily: style.fontFamily,
      package: style.fontFamily == null ? null : style.fontPackage,
      fontFamilyFallback: _fallback,
      fontSize: size,
      fontWeight: weight,
      height: 1.2,
      letterSpacing: 0,
      leadingDistribution: TextLeadingDistribution.even,
      decoration: TextDecoration.none,
    );
  }

  static TextStyle calc(BuildContext context) =>
      _base(context, 22, FontWeight.w500);
  static TextStyle title(BuildContext context) =>
      _base(context, 16.5, FontWeight.w400);
  static TextStyle subtitle(BuildContext context) =>
      _base(context, 13.5, FontWeight.w400);
  static TextStyle action(BuildContext context) =>
      _base(context, 15, FontWeight.w400);
  static TextStyle detail(BuildContext context) =>
      _base(context, 12, FontWeight.w400);
  static TextStyle section(BuildContext context) =>
      _base(context, 12, FontWeight.w600);
}

/// 54px circular Liquid Glass scope button budding beside the 56px Spotlight
/// capsule (Applications, Files, Actions, Clipboard).
class OmniSpotlightScopeButton extends StatefulWidget {
  const OmniSpotlightScopeButton({
    required this.icon,
    required this.label,
    required this.fill,
    required this.fade,
    required this.glyph,
    required this.onPressed,
    this.onHoverChanged,
    this.minOpacity = 0.0,
    this.iconColor,
    this.size = 54.0,
    super.key,
  });

  final IconData icon;
  final String label;
  final Color fill;
  final double minOpacity;
  final Color? iconColor;
  final Animation<double> fade;
  final Animation<double> glyph;
  final VoidCallback onPressed;
  final ValueChanged<bool>? onHoverChanged;
  final double size;

  @override
  State<OmniSpotlightScopeButton> createState() =>
      _OmniSpotlightScopeButtonState();
}

class _OmniSpotlightScopeButtonState extends State<OmniSpotlightScopeButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final fg = _hovered
        ? theme.colors.textPrimary
        : (widget.iconColor ?? theme.colors.textSecondary);
    return Semantics(
      button: true,
      label: widget.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) {
          setState(() => _hovered = true);
          widget.onHoverChanged?.call(true);
        },
        onExit: (_) {
          setState(() {
            _hovered = false;
            _pressed = false;
          });
          widget.onHoverChanged?.call(false);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: () {
            KitHaptics.tick();
            widget.onPressed();
          },
          child: AnimatedScale(
            scale: _pressed ? 0.94 : (_hovered ? 1.04 : 1.0),
            duration: KitMotion.duration(context, KitMotion.tap),
            curve: KitMotion.outCubic,
            child: SizedBox.square(
              dimension: widget.size,
              child: GlassCard(
                radius: widget.size / 2,
                preserveRadius: true,
                elevation: 1.25,
                minOpacity: widget.minOpacity,
                fill: _hovered
                    ? Color.alphaBlend(
                        (dark
                                ? const Color(0xFFFFFFFF)
                                : const Color(0xFF000000))
                            .withValues(alpha: dark ? 0.09 : 0.05),
                        widget.fill,
                      )
                    : widget.fill,
                fade: widget.fade,
                grouped: true,
                child: FadeTransition(
                  opacity: widget.glyph,
                  child: Center(
                    child: Icon(widget.icon, size: 22, color: fg),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 20px inset hairline separator matching macOS 26 Spotlight geometry.
class OmniSpotlightHairline extends StatelessWidget {
  const OmniSpotlightHairline({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: SizedBox(
      height: 1,
      child: ColoredBox(color: context.shellTheme.colors.hairline),
    ),
  );
}

/// Quiet 12px section header (`Top Hit`, `Applications`, `Files`, ...).
class OmniSpotlightSectionHeader extends StatelessWidget {
  const OmniSpotlightSectionHeader({required this.title, super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 8, 22, 4),
      child: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: OmniSpotType.section(
          context,
        ).copyWith(color: theme.colors.textTertiary),
      ),
    );
  }
}

/// 64px Calculator / Unit Converter hero row sitting at the top of Spotlight.
class OmniSpotlightCalcHeroRow extends StatelessWidget {
  const OmniSpotlightCalcHeroRow({
    required this.entry,
    required this.focusVisual,
    required this.onSelect,
    required this.onActivate,
    super.key,
  });

  final OmniLauncherEntry entry;
  final SpotlightFocusVisual focusVisual;
  final VoidCallback onSelect;
  final VoidCallback onActivate;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final active = focusVisual == SpotlightFocusVisual.active;
    final implicit = focusVisual == SpotlightFocusVisual.implicit;
    final bg = active
        ? accent.withValues(alpha: dark ? 0.88 : 0.94)
        : implicit
        ? (dark
              ? const Color(0xFFFFFFFF).withValues(alpha: 0.13)
              : const Color(0xFF000000).withValues(alpha: 0.08))
        : const Color(0x00000000);
    final primaryInk = active
        ? const Color(0xFFFFFFFF)
        : theme.colors.textPrimary;
    final secondaryInk = active
        ? const Color(0xFFFFFFFF).withValues(alpha: 0.82)
        : theme.colors.textSecondary;
    final tertiaryInk = active
        ? const Color(0xFFFFFFFF).withValues(alpha: 0.72)
        : theme.colors.textTertiary;
    final primaryText = entry.mathResult ?? entry.title;
    final rawBreak = entry.conversionBreakdown ?? '';
    final subText =
        rawBreak.isEmpty || rawBreak == 'Math evaluation'
        ? entry.subtitle
        : rawBreak;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => onSelect(),
        child: Semantics(
          button: true,
          selected: active || implicit,
          label: '$primaryText, $subText',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onActivate,
          child: Container(
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: ShapeDecoration(
              color: bg,
              shape: ContinuousCorners(radius: style.corner(18)),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: active
                        ? const Color(0xFFFFFFFF).withValues(alpha: 0.22)
                        : accent.withValues(alpha: dark ? 0.22 : 0.14),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.calculate_rounded,
                    size: 20,
                    color: active ? const Color(0xFFFFFFFF) : accent,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        primaryText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: OmniSpotType.calc(
                          context,
                        ).copyWith(color: primaryInk),
                      ),
                      if (subText.isNotEmpty)
                        Text(
                          subText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: OmniSpotType.detail(
                            context,
                          ).copyWith(color: secondaryInk),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '=',
                  style: OmniSpotType.calc(
                    context,
                  ).copyWith(color: tertiaryInk),
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// 56px macOS 26 Spotlight result row with `21.4px` continuous squircle
/// selection, `29px` icon, `16.5px` title, trailing kind label, and
/// single-click select / double-click open (touch single-tap open).
class OmniSpotlightResultRow extends StatelessWidget {
  const OmniSpotlightResultRow({
    required this.entry,
    required this.services,
    required this.focusVisual,
    required this.trailingLabel,
    required this.zh,
    required this.onPress,
    required this.onHover,
    this.instantSelection = false,
    this.showTabBadge = false,
    this.onQuickCopy,
    this.onStartClipboardDrag,
    super.key,
  });

  final OmniLauncherEntry entry;
  final ShellServices services;
  final SpotlightFocusVisual focusVisual;
  final String trailingLabel;
  final bool zh;
  final void Function({required bool touch}) onPress;
  final ValueChanged<Offset> onHover;
  final bool instantSelection;
  final bool showTabBadge;
  final VoidCallback? onQuickCopy;
  final VoidCallback? onStartClipboardDrag;

  static String _visibleSubtitle(OmniLauncherEntry entry, {required bool zh}) {
    if (entry.mode == OmniLauncherMode.files) {
      return formatSpotlightFileSubtitle(entry, zh: zh);
    }
    final sub = entry.subtitle.trim();
    if (sub.isEmpty) return '';
    // Keep Spotlight app rows clean (single-line title like macOS) instead of
    // surfacing raw Linux `.desktop` filenames or reverse-DNS IDs; the full
    // identifier still appears in the footer when holding Cmd/Alt.
    if (entry.mode == OmniLauncherMode.apps &&
        entry.metadata['windowId'] is! int) {
      if (sub.endsWith('.desktop') ||
          sub == entry.desktopId ||
          sub == entry.appId) {
        return '';
      }
    }
    return sub;
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final active = focusVisual == SpotlightFocusVisual.active;
    final implicit = focusVisual == SpotlightFocusVisual.implicit;
    final highlighted = active || implicit;
    final selBg = active
        ? accent.withValues(alpha: dark ? 0.88 : 0.94)
        : implicit
        ? (dark
              ? const Color(0xFFFFFFFF).withValues(alpha: 0.13)
              : const Color(0xFF000000).withValues(alpha: 0.08))
        : const Color(0x00000000);
    final ink = active ? const Color(0xFFFFFFFF) : theme.colors.textPrimary;
    final sub = active
        ? const Color(0xFFFFFFFF).withValues(alpha: 0.82)
        : theme.colors.textSecondary;
    final visibleSub = _visibleSubtitle(entry, zh: zh);

    Widget row = MouseRegion(
      cursor: SystemMouseCursors.click,
      onHover: (e) => onHover(e.position),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) {
          if (event.buttons != 1 && event.kind == PointerDeviceKind.mouse) {
            return;
          }
          onPress(touch: event.kind == PointerDeviceKind.touch);
        },
        child: Semantics(
          button: true,
          selected: highlighted,
          label: visibleSub.isEmpty ? entry.title : '${entry.title}, $visibleSub',
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: AnimatedContainer(
              duration: instantSelection
                  ? Duration.zero
                  : KitMotion.duration(context, KitMotion.tap),
              curve: KitMotion.outCubic,
              height: 54,
              padding: const EdgeInsets.symmetric(horizontal: 11),
              decoration: ShapeDecoration(
                color: selBg,
                shape: ContinuousCorners(radius: style.corner(18)),
              ),
              child: Row(
                children: <Widget>[
                  buildOmniEntryArtwork(
                    context: context,
                    entry: entry,
                    services: services,
                    accent: accent,
                    dark: dark,
                    size: 34,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          entry.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: OmniSpotType.title(context).copyWith(
                            color: ink,
                            fontWeight: active
                                ? FontWeight.w500
                                : FontWeight.w400,
                          ),
                        ),
                        if (visibleSub.isNotEmpty)
                          Text(
                            visibleSub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: OmniSpotType.subtitle(
                              context,
                            ).copyWith(color: sub),
                          ),
                      ],
                    ),
                  ),
                  if (onQuickCopy != null) ...<Widget>[
                    const SizedBox(width: 10),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        KitHaptics.tick();
                        onQuickCopy!();
                      },
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: active
                              ? const Color(0xFFFFFFFF).withValues(alpha: 0.22)
                              : (dark
                                        ? const Color(0xFFFFFFFF)
                                        : const Color(0xFF000000))
                                    .withValues(alpha: dark ? 0.12 : 0.07),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.content_copy_rounded,
                          size: 14,
                          color: active
                              ? const Color(0xFFFFFFFF)
                              : theme.colors.textSecondary,
                        ),
                      ),
                    ),
                  ] else if (highlighted && showTabBadge) ...<Widget>[
                    const SizedBox(width: 10),
                    if (trailingLabel.isNotEmpty) ...<Widget>[
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 160),
                        child: Text(
                          trailingLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: OmniSpotType.detail(context).copyWith(
                            color: active
                                ? const Color(0xFFFFFFFF).withValues(alpha: 0.80)
                                : theme.colors.textTertiary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: active
                            ? const Color(0xFFFFFFFF).withValues(alpha: 0.22)
                            : (dark
                                  ? const Color(0xFFFFFFFF).withValues(alpha: 0.14)
                                  : const Color(0xFFFFFFFF).withValues(alpha: 0.86)),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: active
                              ? const Color(0xFFFFFFFF).withValues(alpha: 0.28)
                              : (dark
                                        ? const Color(0xFFFFFFFF)
                                        : const Color(0xFF000000))
                                    .withValues(alpha: 0.08),
                          width: 0.6,
                        ),
                      ),
                      child: Text(
                        'tab',
                        style: OmniSpotType.detail(context).copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: active
                              ? const Color(0xFFFFFFFF)
                              : theme.colors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (entry.supportsDockPin) {
      row = GestureDetector(
        behavior: HitTestBehavior.translucent,
        onPanStart: (d) => shellCrossSurfaceDragBus.beginDrag(
          ShellDragPayload(
            kind: ShellDragPayloadKind.launcherApp,
            id: entry.desktopId ?? entry.appId!,
            sourceSurfaceId: 'omni_launcher',
            label: entry.title,
            extra: <String, Object?>{'appId': entry.appId!},
          ),
          ShellDragPoint(d.globalPosition.dx, d.globalPosition.dy),
        ),
        onPanUpdate: (d) => shellCrossSurfaceDragBus.updatePointer(
          ShellDragPoint(d.globalPosition.dx, d.globalPosition.dy),
        ),
        onPanEnd: (_) => shellCrossSurfaceDragBus.endDrag(commit: true),
        onPanCancel: () => shellCrossSurfaceDragBus.cancelDrag(),
        child: row,
      );
    } else if (onStartClipboardDrag != null) {
      row = GestureDetector(
        behavior: HitTestBehavior.translucent,
        onPanStart: (_) => onStartClipboardDrag!(),
        child: row,
      );
    }
    return row;
  }
}

/// 40px action row inside Spotlight's in-place contextual Actions drawer.
class OmniSpotlightActionRow extends StatelessWidget {
  const OmniSpotlightActionRow({
    required this.action,
    required this.hot,
    required this.onPick,
    required this.onActivate,
    super.key,
  });

  final OmniItemAction action;
  final bool hot;
  final VoidCallback onPick;
  final VoidCallback onActivate;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = theme.brightness == Brightness.dark;
    final bg = hot
        ? (dark
              ? const Color(0xFFFFFFFF).withValues(alpha: 0.14)
              : const Color(0xFF000000).withValues(alpha: 0.085))
        : const Color(0x00000000);
    final fg = action.destructive
        ? const Color(0xFFFF453A)
        : theme.colors.textPrimary;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onHover: (_) => onPick(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onActivate,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: ShapeDecoration(
              color: bg,
              shape: ContinuousCorners(radius: style.corner(14)),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  kitIconForName(action.iconName),
                  size: 17,
                  color: action.destructive
                      ? fg
                      : (hot ? theme.colors.textPrimary : theme.colors.textSecondary),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    action.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OmniSpotType.action(context).copyWith(color: fg),
                  ),
                ),
                if (action.shortcutHint.isNotEmpty)
                  Text(
                    action.shortcutHint,
                    style: OmniSpotType.detail(context).copyWith(
                      color: theme.colors.textTertiary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 34px Spotlight footer displaying live `Cmd/Alt` path bar, two-Enter
/// destructive confirmation, or context-aware keyboard hints.
class OmniSpotlightFooter extends StatelessWidget {
  const OmniSpotlightFooter({
    required this.zh,
    required this.inActionsMenu,
    required this.previewOpen,
    required this.holdingModifier,
    required this.modifierPath,
    required this.armedActionLabel,
    required this.primaryLabel,
    required this.canReveal,
    required this.hasResults,
    super.key,
  });

  final bool zh;
  final bool inActionsMenu;
  final bool previewOpen;
  final bool holdingModifier;
  final String modifierPath;
  final String? armedActionLabel;
  final String primaryLabel;
  final bool canReveal;
  final bool hasResults;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dim = theme.colors.textSecondary;

    Widget leading = const SizedBox.shrink();
    if (armedActionLabel != null) {
      leading = Text(
        zh ? '再按一次 ↵ 以$armedActionLabel' : 'Press ↵ again to $armedActionLabel',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: OmniSpotType.detail(
          context,
        ).copyWith(color: const Color(0xFFFF453A), fontWeight: FontWeight.w600),
      );
    } else if (holdingModifier && modifierPath.isNotEmpty) {
      leading = Text(
        modifierPath,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: OmniSpotType.detail(
          context,
        ).copyWith(color: theme.colors.textPrimary),
      );
    }

    return SizedBox(
      height: 34,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          children: <Widget>[
            Expanded(child: leading),
            if (armedActionLabel == null && primaryLabel.isNotEmpty)
              _KeyHint(label: primaryLabel, keys: '↵', colour: dim),
            if (armedActionLabel == null && !inActionsMenu && canReveal) ...<Widget>[
              const SizedBox(width: 14),
              _KeyHint(
                label: zh ? '显示位置' : 'Show in Files',
                keys: '⌘↵',
                colour: dim,
              ),
            ],
            if (armedActionLabel == null && !inActionsMenu && hasResults) ...<Widget>[
              const SizedBox(width: 14),
              _KeyHint(
                label: previewOpen
                    ? (zh ? '收起预览' : 'Hide Preview')
                    : (zh ? '快速预览' : 'Quick Look'),
                keys: '⌘Y',
                colour: dim,
              ),
            ],
            if (inActionsMenu || hasResults) ...<Widget>[
              const SizedBox(width: 14),
              _KeyHint(
                label: inActionsMenu
                    ? (zh ? '返回' : 'Back')
                    : (zh ? '操作' : 'Actions'),
                keys: inActionsMenu ? 'esc' : 'tab',
                colour: dim,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _KeyHint extends StatelessWidget {
  const _KeyHint({
    required this.label,
    required this.keys,
    required this.colour,
  });

  final String label;
  final String keys;
  final Color colour;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 120),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: OmniSpotType.detail(context).copyWith(color: colour),
        ),
      ),
      const SizedBox(width: 5),
      Text(
        keys,
        maxLines: 1,
        style: OmniSpotType.detail(
          context,
        ).copyWith(color: colour, fontWeight: FontWeight.w600),
      ),
    ],
  );
}

/// macOS 26 Applications-scope icon grid pane (5/6/7 columns, optional top
/// Suggested Apps row separated by a subtle hairline, and slim scrollbar).
class OmniSpotlightAppGridPane extends StatelessWidget {
  const OmniSpotlightAppGridPane({
    required this.controller,
    required this.entries,
    required this.services,
    required this.selectedIndex,
    required this.focusVisual,
    required this.columns,
    required this.rowKeyFor,
    required this.onHover,
    required this.onPress,
    this.showSuggestedDivider = false,
    super.key,
  });

  final ScrollController controller;
  final List<OmniLauncherEntry> entries;
  final ShellServices services;
  final int selectedIndex;
  final SpotlightFocusVisual focusVisual;
  final int columns;
  final GlobalKey Function(int index) rowKeyFor;
  final void Function(int index, Offset position) onHover;
  final void Function(int index, OmniLauncherEntry entry, {required bool touch})
  onPress;
  final bool showSuggestedDivider;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final rowCount = (entries.length + columns - 1) ~/ columns;
    final iconSize = columns >= 7 ? 52.0 : 56.0;
    final showDividerAfterFirstRow = showSuggestedDivider && rowCount > 1;
    return RawScrollbar(
      controller: controller,
      thickness: 4.5,
      radius: const Radius.circular(3),
      mainAxisMargin: 10,
      crossAxisMargin: 5,
      thumbColor: (dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000))
          .withValues(alpha: dark ? 0.24 : 0.22),
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: SingleChildScrollView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (var r = 0; r < rowCount; r++) ...<Widget>[
                if (r > 0 && !(showDividerAfterFirstRow && r == 1))
                  const SizedBox(height: 8),
                if (showDividerAfterFirstRow && r == 1)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 10,
                    ),
                    child: SizedBox(
                      height: 1,
                      child: ColoredBox(color: theme.colors.hairline),
                    ),
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (var c = 0; c < columns; c++) ...<Widget>[
                      if (c > 0) const SizedBox(width: 6),
                      Expanded(
                        child: () {
                          final idx = r * columns + c;
                          if (idx >= entries.length) {
                            return const SizedBox.shrink();
                          }
                          final item = entries[idx];
                          return KeyedSubtree(
                            key: rowKeyFor(idx),
                            child: OmniSpotlightAppGridCell(
                              entry: item,
                              services: services,
                              iconSize: iconSize,
                              focusVisual: idx == selectedIndex
                                  ? focusVisual
                                  : SpotlightFocusVisual.none,
                              onHover: (pos) => onHover(idx, pos),
                              onPress: ({required touch}) =>
                                  onPress(idx, item, touch: touch),
                            ),
                          );
                        }(),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// macOS 26 Spotlight Applications-scope icon grid cell: clean icon + centered
/// title with an accent-colored continuous-corner focus ring tightly hugging
/// ONLY the icon (never painting a boxy background behind the label).
class OmniSpotlightAppGridCell extends StatelessWidget {
  const OmniSpotlightAppGridCell({
    required this.entry,
    required this.services,
    required this.focusVisual,
    required this.onHover,
    required this.onPress,
    this.iconSize = 54,
    super.key,
  });

  final OmniLauncherEntry entry;
  final ShellServices services;
  final SpotlightFocusVisual focusVisual;
  final ValueChanged<Offset> onHover;
  final void Function({required bool touch}) onPress;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final active = focusVisual == SpotlightFocusVisual.active;
    final implicit = focusVisual == SpotlightFocusVisual.implicit;
    final ringRadius = (iconSize * 0.28).clamp(13.0, 17.0);
    final ringColor = active
        ? accent
        : implicit
        ? (dark
              ? const Color(0xFFFFFFFF).withValues(alpha: 0.34)
              : const Color(0xFF000000).withValues(alpha: 0.26))
        : const Color(0x00000000);

    Widget tile = MouseRegion(
      cursor: SystemMouseCursors.click,
      onHover: (e) => onHover(e.position),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (e.buttons != 1 && e.kind == PointerDeviceKind.mouse) return;
          onPress(touch: e.kind == PointerDeviceKind.touch);
        },
        child: Semantics(
          button: true,
          selected: active || implicit,
          label: entry.title,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                AnimatedContainer(
                  duration: KitMotion.duration(context, KitMotion.tap),
                  curve: KitMotion.outCubic,
                  padding: const EdgeInsets.all(3),
                  decoration: ShapeDecoration(
                    shape: ContinuousCorners(
                      radius: ringRadius + 2,
                      side: BorderSide(color: ringColor, width: 2.6),
                    ),
                    shadows: active
                        ? <BoxShadow>[
                            BoxShadow(
                              color: accent.withValues(alpha: 0.22),
                              blurRadius: 8,
                              spreadRadius: 0.5,
                            ),
                          ]
                        : null,
                  ),
                  child: buildOmniEntryArtwork(
                    context: context,
                    entry: entry,
                    services: services,
                    accent: accent,
                    dark: dark,
                    size: iconSize,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  entry.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: OmniSpotType.detail(context).copyWith(
                    fontSize: 12,
                    color: theme.colors.textPrimary,
                    fontWeight: active ? FontWeight.w500 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (entry.supportsDockPin) {
      tile = GestureDetector(
        behavior: HitTestBehavior.translucent,
        onPanStart: (d) => shellCrossSurfaceDragBus.beginDrag(
          ShellDragPayload(
            kind: ShellDragPayloadKind.launcherApp,
            id: entry.desktopId ?? entry.appId!,
            sourceSurfaceId: 'omni_launcher',
            label: entry.title,
            extra: <String, Object?>{'appId': entry.appId!},
          ),
          ShellDragPoint(d.globalPosition.dx, d.globalPosition.dy),
        ),
        onPanUpdate: (d) => shellCrossSurfaceDragBus.updatePointer(
          ShellDragPoint(d.globalPosition.dx, d.globalPosition.dy),
        ),
        onPanEnd: (_) => shellCrossSurfaceDragBus.endDrag(commit: true),
        onPanCancel: () => shellCrossSurfaceDragBus.cancelDrag(),
        child: tile,
      );
    }
    return tile;
  }
}

/// macOS 26 Spotlight file-type quick filter pill strip shown inside Files scope.
class OmniSpotlightFileFilterBar extends StatelessWidget {
  const OmniSpotlightFileFilterBar({
    required this.activeFilter,
    required this.zh,
    required this.onSelect,
    super.key,
  });

  final String activeFilter;
  final bool zh;
  final ValueChanged<String> onSelect;

  static const List<({String id, String en, String zh})> filters =
      <({String id, String en, String zh})>[
        (id: 'all', en: 'All', zh: '全部'),
        (id: 'image', en: 'Images', zh: '图片'),
        (id: 'pdf', en: 'PDF', zh: 'PDF'),
        (id: 'doc', en: 'Documents', zh: '文档'),
        (id: 'code', en: 'Code', zh: '代码'),
      ];

  static bool matchesFilter(OmniLauncherEntry entry, String filter) {
    if (filter == 'all') return true;
    final p = (entry.filePath ?? entry.title).toLowerCase();
    final dot = p.lastIndexOf('.');
    final ext = dot > 0 ? p.substring(dot + 1) : '';
    return switch (filter) {
      'image' => const <String>{
        'png',
        'jpg',
        'jpeg',
        'webp',
        'gif',
        'svg',
        'bmp',
      }.contains(ext),
      'pdf' => ext == 'pdf',
      'doc' => const <String>{
        'md',
        'txt',
        'doc',
        'docx',
        'rtf',
        'odt',
        'csv',
        'xlsx',
        'pptx',
      }.contains(ext),
      'code' => const <String>{
        'dart',
        'rs',
        'py',
        'js',
        'ts',
        'tsx',
        'json',
        'yaml',
        'yml',
        'toml',
        'sh',
        'c',
        'h',
        'cpp',
        'go',
        'html',
        'css',
      }.contains(ext),
      _ => true,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(
        children: <Widget>[
          for (var i = 0; i < filters.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  KitHaptics.tick();
                  onSelect(filters[i].id);
                },
                child: Container(
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: activeFilter == filters[i].id
                        ? (dark
                              ? const Color(0xFFFFFFFF).withValues(alpha: 0.22)
                              : const Color(0xFFFFFFFF).withValues(alpha: 0.90))
                        : (dark
                              ? const Color(0xFFFFFFFF).withValues(alpha: 0.08)
                              : const Color(0xFFFFFFFF).withValues(alpha: 0.45)),
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(
                      color: (dark
                              ? const Color(0xFFFFFFFF)
                              : const Color(0xFF000000))
                          .withValues(
                            alpha: activeFilter == filters[i].id ? 0.14 : 0.05,
                          ),
                      width: 0.6,
                    ),
                  ),
                  child: Text(
                    zh ? filters[i].zh : filters[i].en,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OmniSpotType.detail(context).copyWith(
                      fontSize: 12.5,
                      fontWeight: activeFilter == filters[i].id
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: theme.colors.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
