import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/mac_kit.dart' show macBlue;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show CcTileVisualSkin, KitModPanelScope, KitModTileGridScope;
import 'package:flutter/widgets.dart';

/// Resolves the active [CcTileVisualSkin] inherited from [KitModTileGridScope],
/// defaulting cleanly to [CcTileVisualSkin.liquidGlass].
CcTileVisualSkin resolveActiveCcTileSkin(BuildContext context) =>
    KitModTileGridScope.maybeOf(context)?.config.tileSkin ??
    CcTileVisualSkin.liquidGlass;

/// Visual decoration tokens derived from [CcTileVisualSkin] + active theme.
class CcTileSkinSpec {
  const CcTileSkinSpec({
    required this.radius,
    required this.activeFill,
    required this.inactiveFill,
    required this.activeInk,
    required this.inactiveInk,
    required this.activeDetailInk,
    required this.inactiveDetailInk,
    required this.activeBorder,
    required this.inactiveBorder,
    required this.discActiveFill,
    required this.discInactiveFill,
    required this.discActiveInk,
    this.useSplitDivider = false,
    this.showCompactLabel = false,
  });

  final double radius;
  final Color activeFill;
  final Color inactiveFill;
  final Color activeInk;
  final Color inactiveInk;
  final Color activeDetailInk;
  final Color inactiveDetailInk;
  final Border? activeBorder;
  final Border? inactiveBorder;
  final Color discActiveFill;
  final Color discInactiveFill;
  final Color discActiveInk;
  final bool useSplitDivider;
  final bool showCompactLabel;

  factory CcTileSkinSpec.of(BuildContext context, CcTileVisualSkin skin, {Color? accentOverride}) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = accentOverride ?? style.accent(theme);
    final onAccent = style.onAccent(theme);
    final ink = theme.colors.textPrimary;
    final sub = theme.colors.textSecondary;

    CcTileSkinSpec solidSpec(double r, Color fillOff, {Border? borderOn, Border? borderOff, bool split = false, bool label = false}) =>
        CcTileSkinSpec(
          radius: r,
          activeFill: accent,
          inactiveFill: fillOff,
          activeInk: onAccent,
          inactiveInk: ink,
          activeDetailInk: onAccent.withValues(alpha: 0.84),
          inactiveDetailInk: sub,
          activeBorder: borderOn,
          inactiveBorder: borderOff,
          discActiveFill: onAccent.withValues(alpha: 0.20),
          discInactiveFill: ink.withValues(alpha: 0.09),
          discActiveInk: onAccent,
          useSplitDivider: split,
          showCompactLabel: label,
        );

    CcTileSkinSpec tintedSpec(double r, Color fillOn, Color fillOff, Border borderOn, Border borderOff, {bool label = false}) =>
        CcTileSkinSpec(
          radius: r,
          activeFill: fillOn,
          inactiveFill: fillOff,
          activeInk: ink,
          inactiveInk: ink,
          activeDetailInk: accent,
          inactiveDetailInk: sub,
          activeBorder: borderOn,
          inactiveBorder: borderOff,
          discActiveFill: accent,
          discInactiveFill: ink.withValues(alpha: 0.10),
          discActiveInk: onAccent,
          showCompactLabel: label,
        );

    return switch (skin) {
      CcTileVisualSkin.fluent => solidSpec(
        style.corner(8),
        ink.withValues(alpha: dark ? 0.085 : 0.055),
        borderOn: Border.all(color: accent.withValues(alpha: 0.55), width: 0.9),
        borderOff: Border.all(color: ink.withValues(alpha: dark ? 0.13 : 0.11), width: 0.9),
        split: true,
        label: true,
      ),
      CcTileVisualSkin.bento => solidSpec(
        style.corner(18),
        ink.withValues(alpha: dark ? 0.08 : 0.06),
        borderOn: Border.all(color: accent.withValues(alpha: 0.35), width: 0.8),
        borderOff: Border.all(color: ink.withValues(alpha: 0.09), width: 0.8),
      ),
      CcTileVisualSkin.noctalia => solidSpec(
        style.corner(18),
        Color.lerp(theme.colors.panelBackground, accent, dark ? 0.24 : 0.16)!.withValues(alpha: dark ? 0.85 : 0.72),
        borderOn: Border.all(color: accent.withValues(alpha: 0.45), width: 0.8),
        borderOff: Border.all(color: ink.withValues(alpha: 0.10), width: 0.8),
      ),
      CcTileVisualSkin.gnome => solidSpec(
        style.corner(24),
        ink.withValues(alpha: dark ? 0.10 : 0.075),
        borderOff: Border.all(color: ink.withValues(alpha: 0.08), width: 0.75),
        split: true,
      ),
      CcTileVisualSkin.plasma => tintedSpec(
        style.corner(10),
        accent.withValues(alpha: dark ? 0.28 : 0.20),
        ink.withValues(alpha: dark ? 0.075 : 0.05),
        Border.all(color: accent.withValues(alpha: 0.75), width: 1.0),
        Border.all(color: ink.withValues(alpha: 0.14), width: 0.9),
        label: true,
      ),
      CcTileVisualSkin.cosmic => tintedSpec(
        style.corner(14),
        accent.withValues(alpha: dark ? 0.24 : 0.18),
        ink.withValues(alpha: dark ? 0.08 : 0.06),
        Border.all(color: accent.withValues(alpha: 0.88), width: 1.2),
        Border.all(color: ink.withValues(alpha: 0.12), width: 0.9),
      ),
      CcTileVisualSkin.terminal => tintedSpec(
        style.square ? 0.0 : style.corner(5),
        accent.withValues(alpha: dark ? 0.22 : 0.15),
        ink.withValues(alpha: dark ? 0.05 : 0.04),
        Border.all(color: accent, width: 1.2),
        Border.all(color: ink.withValues(alpha: 0.26), width: 1.0),
        label: true,
      ),
      CcTileVisualSkin.material => tintedSpec(
        style.corner(22),
        Color.lerp(theme.colors.panelBackground, accent, dark ? 0.34 : 0.22)!,
        ink.withValues(alpha: dark ? 0.07 : 0.05),
        Border.all(color: accent.withValues(alpha: 0.42), width: 0.9),
        Border.all(color: ink.withValues(alpha: 0.09), width: 0.8),
      ),
      CcTileVisualSkin.flat || CcTileVisualSkin.liquidGlass => solidSpec(
        style.corner(skin == CcTileVisualSkin.flat ? 12 : 22),
        ink.withValues(alpha: 0.075),
        borderOn: Border.all(color: accent.withValues(alpha: 0.35), width: 0.8),
        borderOff: Border.all(color: ink.withValues(alpha: 0.10), width: 0.8),
      ),
    };
  }
}

/// Renders container chrome for non-[CcTileVisualSkin.liquidGlass] surfaces
/// (used by sliders, media cards, power strips, and custom tiles).
Widget buildSkinnedCcSurface({
  required BuildContext context,
  required CcTileVisualSkin skin,
  required double defaultRadius,
  required Widget child,
  bool hovered = false,
  bool pressed = false,
}) {
  final spec = CcTileSkinSpec.of(context, skin);
  final radius = skin == CcTileVisualSkin.liquidGlass
      ? defaultRadius
      : spec.radius;
  final theme = context.shellTheme;
  final base = pressed
      ? spec.inactiveFill.withValues(alpha: 0.16)
      : hovered
      ? Color.lerp(spec.inactiveFill, theme.colors.textPrimary, 0.04)!
      : spec.inactiveFill;
  return AnimatedContainer(
    duration: KitMotion.duration(context, KitMotion.fill),
    decoration: BoxDecoration(
      color: base,
      borderRadius: BorderRadius.circular(radius),
      border: spec.inactiveBorder,
    ),
    child: child,
  );
}

/// Skinned interactive tile for all non-[CcTileVisualSkin.liquidGlass] presets,
/// supporting `1x1`, `2x1` / wide pill, and `2x2` footprints cleanly.
class CcSkinnedControlTile extends StatefulWidget {
  const CcSkinnedControlTile({
    required this.skin,
    required this.icon,
    required this.on,
    required this.title,
    required this.detail,
    required this.wide,
    required this.isSquare2x2,
    required this.onToggle,
    this.onOpen,
    this.colour,
    this.stateless = false,
    super.key,
  });

  final CcTileVisualSkin skin;
  final IconData icon;
  final bool on;
  final String title;
  final String detail;
  final bool wide;
  final bool isSquare2x2;
  final VoidCallback? onToggle;
  final VoidCallback? onOpen;
  final Color? colour;
  final bool stateless;

  @override
  State<CcSkinnedControlTile> createState() => _CcSkinnedControlTileState();
}

class _CcSkinnedControlTileState extends State<CcSkinnedControlTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final spec = CcTileSkinSpec.of(
      context,
      widget.skin,
      accentOverride: widget.colour == macBlue ? null : widget.colour,
    );
    final active = widget.on && !widget.stateless;
    final fill = active ? spec.activeFill : spec.inactiveFill;
    final fg = active ? spec.activeInk : spec.inactiveInk;
    final subFg = active ? spec.activeDetailInk : spec.inactiveDetailInk;
    final border = active ? spec.activeBorder : spec.inactiveBorder;
    final primaryTap = widget.onToggle ?? widget.onOpen;
    final hasSeparateOpen = widget.onOpen != null && widget.onToggle != null;

    Widget badge(double dim, double iconSz) => Container(
      width: dim,
      height: dim,
      decoration: BoxDecoration(
        color: active ? spec.discActiveFill : spec.discInactiveFill,
        borderRadius: BorderRadius.circular(
          widget.skin == CcTileVisualSkin.terminal ||
                  widget.skin == CcTileVisualSkin.fluent
              ? spec.radius
              : dim / 2,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(widget.icon, size: iconSz, color: active ? spec.discActiveInk : fg),
    );

    final Widget content;
    if (!widget.wide) {
      content = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(
            widget.icon,
            size: widget.skin == CcTileVisualSkin.fluent ? 18 : 20,
            color: fg,
          ),
          if (spec.showCompactLabel) ...<Widget>[
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: BarType.caption.copyWith(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                  color: fg,
                ),
              ),
            ),
          ],
        ],
      );
    } else if (widget.isSquare2x2) {
      content = Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            badge(34, 17),
            const Spacer(),
            Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.title.copyWith(fontSize: 13, color: fg),
            ),
            if (widget.detail.isNotEmpty)
              Text(
                widget.detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BarType.caption.copyWith(fontSize: 11, color: subFg),
              ),
          ],
        ),
      );
    } else {
      content = Row(
        children: <Widget>[
          const SizedBox(width: 10),
          badge(32, 15.5),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.title.copyWith(fontSize: 12.5, color: fg),
                ),
                if (widget.detail.isNotEmpty)
                  Text(
                    widget.detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.caption.copyWith(fontSize: 11, color: subFg),
                  ),
              ],
            ),
          ),
          if (hasSeparateOpen) ...<Widget>[
            if (spec.useSplitDivider)
              Container(width: 0.8, height: 22, color: fg.withValues(alpha: 0.22)),
            Pressable(
              onTap: widget.onOpen,
              focusable: false,
              scale: Pressable.small,
              wash: true,
              shape: BorderRadius.circular(spec.radius),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 14),
                child: Icon(KitIcons.chevronRight, size: 11.5, color: active ? fg : subFg),
              ),
            ),
          ] else
            const SizedBox(width: 10),
        ],
      );
    }

    return Pressable(
      onTap: primaryTap,
      onSpace: hasSeparateOpen ? widget.onToggle : null,
      scale: Pressable.large,
      wash: !KitModPanelScope.of(context).floatingGlass,
      shape: BorderRadius.circular(spec.radius),
      onHighlight: (hovered, _) {
        if (hovered != _hovered && mounted) setState(() => _hovered = hovered);
      },
      child: AnimatedContainer(
        duration: KitMotion.duration(context, KitMotion.fill),
        decoration: BoxDecoration(
          color: _hovered ? Color.lerp(fill, fg, 0.06) : fill,
          borderRadius: BorderRadius.circular(spec.radius),
          border: border,
        ),
        child: content,
      ),
    );
  }
}
