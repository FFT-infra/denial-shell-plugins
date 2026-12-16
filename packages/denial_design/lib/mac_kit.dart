import 'dart:math' as math;

import 'package:denial_flutter_sdk/theme.dart';

import 'kit_controls.dart';
import 'kit_motion.dart';
import 'kit_pressable.dart';
import 'kit_springs.dart';
import 'kit_style.dart';

import 'package:flutter/widgets.dart';

import 'kit_icons.dart';
import 'kit_typography.dart';

export 'kit_controls.dart';
export 'kit_pressable.dart';

const Color macBlue = Color(0xff0a84ff);
const Color macPurple = Color(0xff5e5ce6);
const Color macOrange = Color(0xffff9f0a);
const Color macYellow = Color(0xffffd60a);
const Color macGreen = Color(0xff30d158);
const Color macRed = Color(0xffff453a);

class _MacPresetTokens {
  const _MacPresetTokens({
    required this.squareCorners,
    required this.sharpHeader,
    required this.tintedTitles,
    required this.m3Surface,
    required this.macDarkHover,
    required this.macFloating,
    required this.discCorner,
    required this.rowCorner,
    required this.rowPressScale,
  });

  final bool squareCorners;
  final bool sharpHeader;
  final bool tintedTitles;
  final bool m3Surface;
  final bool macDarkHover;
  final bool macFloating;
  final double? discCorner;
  final double rowCorner;
  final double rowPressScale;

  static _MacPresetTokens resolve(KitStyle style, ShellThemeData theme) {
    final arch = style.archetype;
    final dark = theme.brightness == Brightness.dark;
    return switch (arch) {
      KitShellArchetype.omarchy => const _MacPresetTokens(
        squareCorners: true,
        sharpHeader: true,
        tintedTitles: false,
        m3Surface: false,
        macDarkHover: false,
        macFloating: false,
        discCorner: 0,
        rowCorner: 0,
        rowPressScale: 1.0,
      ),
      KitShellArchetype.hyprpanel => const _MacPresetTokens(
        squareCorners: false,
        sharpHeader: false,
        tintedTitles: true,
        m3Surface: false,
        macDarkHover: false,
        macFloating: false,
        discCorner: 7,
        rowCorner: 6,
        rowPressScale: 0.985,
      ),
      KitShellArchetype.windows ||
      KitShellArchetype.cosmic ||
      KitShellArchetype.plasma => _MacPresetTokens(
        squareCorners: false,
        sharpHeader: false,
        tintedTitles: false,
        m3Surface: false,
        macDarkHover: false,
        macFloating: false,
        discCorner: 6,
        rowCorner: arch == KitShellArchetype.cosmic ? 8 : 6,
        rowPressScale: 0.985,
      ),
      KitShellArchetype.material ||
      KitShellArchetype.caelestia ||
      KitShellArchetype.axshell => _MacPresetTokens(
        squareCorners: false,
        sharpHeader: false,
        tintedTitles: false,
        m3Surface: true,
        macDarkHover: false,
        macFloating: false,
        discCorner: arch == KitShellArchetype.axshell ? null : 11,
        rowCorner: 14,
        rowPressScale: 0.985,
      ),
      KitShellArchetype.gnome => const _MacPresetTokens(
        squareCorners: false,
        sharpHeader: false,
        tintedTitles: false,
        m3Surface: false,
        macDarkHover: false,
        macFloating: false,
        discCorner: null,
        rowCorner: 12,
        rowPressScale: 0.985,
      ),
      KitShellArchetype.macos => _MacPresetTokens(
        squareCorners: false,
        sharpHeader: false,
        tintedTitles: false,
        m3Surface: false,
        macDarkHover: dark,
        macFloating: style.panelStyle == KitPanelStyle.floating,
        discCorner: null,
        rowCorner: 12,
        rowPressScale: 0.985,
      ),
      _ => const _MacPresetTokens(
        squareCorners: false,
        sharpHeader: false,
        tintedTitles: false,
        m3Surface: false,
        macDarkHover: false,
        macFloating: false,
        discCorner: null,
        rowCorner: 9,
        rowPressScale: 0.985,
      ),
    };
  }

  BorderRadius discShape(KitStyle style, double size) {
    if (squareCorners) return BorderRadius.zero;
    if (discCorner != null) {
      return BorderRadius.circular(style.corner(discCorner!));
    }
    return style.disc(size);
  }

  BorderRadius rowShape(KitStyle style) => squareCorners
      ? BorderRadius.zero
      : BorderRadius.circular(style.corner(rowCorner));
}

/// A glyph whose colour eases to a new one instead of switching.
class MacGlyph extends StatelessWidget {
  const MacGlyph(
    this.icon, {
    required this.size,
    required this.color,
    super.key,
  });

  final IconData icon;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: color),
      duration: KitMotion.duration(context, KitMotion.enter),
      curve: KitMotion.outCubic,
      builder: (context, value, _) =>
          BarGlyph(icon, size: size, color: value ?? color),
    );
  }
}

/// Delegates to canonical [KitSwitch] in `denial_shell_kit`.
class MacSwitch extends StatelessWidget {
  const MacSwitch({
    required this.value,
    required this.onChanged,
    this.busy = false,
    super.key,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool busy;

  @override
  Widget build(BuildContext context) =>
      KitSwitch(value: value, onChanged: onChanged, busy: busy);
}

/// The round icon plate: a solid colour while on, a quiet grey while off.
class MacDisc extends StatelessWidget {
  const MacDisc({
    required this.icon,
    required this.on,
    this.size = 28,
    this.colour = macBlue,
    this.meaning = false,
    this.onGlassCard = false,
    this.child,
    this.glyphBuilder,
    super.key,
  });

  final IconData icon;
  final bool on;
  final double size;
  final Color colour;

  /// Whether [colour] says something (a warning, a recording) and so stays
  /// where the look would otherwise pour its one accent.
  final bool meaning;

  /// Whether this disc sits inside a Control Centre floating glass card
  /// (white disc + accent glyph on macOS 26/27) rather than a popover row
  /// (solid accent disc + white glyph).
  final bool onGlassCard;
  final Widget? child;
  final Widget Function(Color color)? glyphBuilder;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = theme.brightness == Brightness.dark;
    final tokens = _MacPresetTokens.resolve(style, theme);
    // macOS 26/27 uses a crisp white disc + accent glyph on Control Centre
    // floating glass cards and Control Centre smoked subpages, while standalone
    // menu-bar popovers keep a solid accent disc + white glyph.
    final isMacGlass = onGlassCard && tokens.macFloating;
    final effectiveColour = !meaning && colour == macBlue
        ? style.accent(theme)
        : colour;
    final fillColor = tokens.squareCorners
        ? theme.colors.textPrimary.withValues(alpha: 0.16)
        : tokens.tintedTitles
        ? (meaning ? colour : style.accent(theme))
        : isMacGlass
        ? const Color(0xffffffff)
        : tokens.m3Surface && on
        ? style.accent(theme)
        : style.plate(theme, effectiveColour, meaning: meaning);
    final glyphColor = !on
        ? theme.colors.textPrimary
        : tokens.squareCorners
        ? theme.colors.textPrimary
        : tokens.tintedTitles
        ? (dark ? const Color(0xff1e1e2e) : const Color(0xffffffff))
        : isMacGlass
        ? effectiveColour
        : style.onPlate(theme, meaning: meaning);
    final BorderRadius shape = tokens.discShape(style, size);
    return Container(
      width: size,
      height: size,
      foregroundDecoration: BoxDecoration(
        borderRadius: shape,
        gradient: on && isMacGlass
            ? const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[Color(0x33ffffff), Color(0x00ffffff)],
              )
            : null,
        border: on && isMacGlass
            ? Border.all(
                color: const Color(0xffffffff).withValues(alpha: 0.28),
                width: 0.6,
              )
            : tokens.squareCorners
            ? Border.all(
                color: theme.colors.textPrimary.withValues(
                  alpha: on ? 0.55 : 0.28,
                ),
                width: 1,
              )
            : style.controlLine(theme),
      ),
      child: LiquidFill(
        level: on ? 1 : 0,
        color: fillColor,
        base: theme.colors.textPrimary.withValues(alpha: dark ? 0.14 : 0.10),
        radius: shape,
        child: Center(
          child:
              glyphBuilder?.call(glyphColor) ??
              child ??
              MacGlyph(icon, size: size * 0.5, color: glyphColor),
        ),
      ),
    );
  }
}

class MacDivider extends StatelessWidget {
  const MacDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: SizedBox(
        height: 1,
        child: ColoredBox(color: context.shellTheme.colors.hairline),
      ),
    );
  }
}

Color _hyprAccentForTitle(String title, bool dark, Color fallback) {
  final key = title.toLowerCase();
  if (key.contains('wi-fi') ||
      key.contains('wifi') ||
      key.contains('network') ||
      key.contains('网络')) {
    return dark ? const Color(0xffcba6f7) : const Color(0xff8839ef);
  }
  if (key.contains('bluetooth') || key.contains('蓝牙')) {
    return dark ? const Color(0xff89dceb) : const Color(0xff04a5e5);
  }
  if (key.contains('sound') ||
      key.contains('audio') ||
      key.contains('声音') ||
      key.contains('音量')) {
    return dark ? const Color(0xfff38ba8) : const Color(0xffd20f39);
  }
  if (key.contains('display') ||
      key.contains('brightness') ||
      key.contains('显示') ||
      key.contains('亮度')) {
    return dark ? const Color(0xfff9e2af) : const Color(0xffdf8e1d);
  }
  return fallback;
}

class MacSection extends StatelessWidget {
  const MacSection(this.title, {this.trailing, super.key});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final tokens = _MacPresetTokens.resolve(style, theme);
    final color = tokens.tintedTitles
        ? _hyprAccentForTitle(
            title,
            theme.brightness == Brightness.dark,
            style.accent(theme),
          )
        : theme.colors.textSecondary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 4),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              tokens.sharpHeader ? title.toUpperCase() : title,
              style: BarType.section.copyWith(
                color: color,
                fontSize: tokens.sharpHeader ? 10.5 : null,
                letterSpacing: tokens.sharpHeader ? 1.0 : null,
                fontWeight: tokens.sharpHeader || tokens.tintedTitles
                    ? FontWeight.w700
                    : null,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// The popover's title line with an optional switch at its end.
class MacHeader extends StatelessWidget {
  const MacHeader({required this.title, this.trailing, this.onBack, super.key});

  final String title;
  final Widget? trailing;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final tokens = _MacPresetTokens.resolve(style, theme);
    final showBack = onBack != null;
    final titleColor = tokens.tintedTitles
        ? _hyprAccentForTitle(
            title,
            theme.brightness == Brightness.dark,
            style.accent(theme),
          )
        : theme.colors.textPrimary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 6, 2),
      child: SizedBox(
        height: 30,
        child: Row(
          children: <Widget>[
            if (showBack)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Pressable(
                  onTap: onBack,
                  scale: Pressable.small,
                  wash: true,
                  shape: BorderRadius.circular(12),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: theme.colors.textPrimary.withValues(alpha: 0.08),
                    ),
                    child: Center(
                      child: BarGlyph(
                        BarIcons.chevronLeft,
                        size: 12,
                        color: theme.colors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            Expanded(
              child: Text(
                tokens.sharpHeader ? title.toUpperCase() : title,
                style: BarType.title.copyWith(
                  fontSize: tokens.sharpHeader ? 13 : 14,
                  fontWeight: FontWeight.w700,
                  letterSpacing: tokens.sharpHeader ? 0.8 : null,
                  color: titleColor,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// One list row: an optional disc, a title, optional detail and trailing.
class MacRow extends StatelessWidget {
  const MacRow({
    required this.title,
    this.leading,
    this.detail,
    this.trailing,
    this.onTap,
    this.height = 38,
    super.key,
  });

  final Widget? leading;
  final String title;
  final String? detail;
  final Widget? trailing;
  final VoidCallback? onTap;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final tokens = _MacPresetTokens.resolve(style, theme);
    final effectiveHeight = tokens.squareCorners
        ? (detail == null ? math.min(height, 28.0) : math.max(height, 36.0))
        : height;
    final rowRadius = tokens.rowShape(style);
    final Color hoverTint = tokens.macDarkHover
        ? const Color(0xffffffff)
        : theme.colors.textPrimary;
    return Pressable(
      onTap: onTap,
      scale: tokens.rowPressScale,
      shape: rowRadius,
      ringInside: true,
      child: const SizedBox.shrink(),
      builder: (context, hovered, pressed) => AnimatedContainer(
        duration: KitMotion.duration(context, KitMotion.wash),
        height: effectiveHeight,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: hoverTint.withValues(
            alpha: onTap == null
                ? 0
                : pressed
                ? (tokens.macDarkHover ? 0.16 : 0.12)
                : hovered
                ? (tokens.macDarkHover ? 0.10 : 0.07)
                : 0,
          ),
          borderRadius: rowRadius,
        ),
        child: Row(
          children: <Widget>[
            if (leading != null) ...<Widget>[
              leading!,
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.menuRow.copyWith(
                      color: theme.colors.textPrimary,
                    ),
                  ),
                  if (detail != null && detail!.isNotEmpty)
                    Text(
                      detail!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.caption.copyWith(
                        color: theme.colors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// Delegates to canonical [KitSlider] in `denial_shell_kit`, adapting
/// `BarGlyph` icon endpoints for Topbar Control Centre and popovers.
class MacSlider extends StatelessWidget {
  const MacSlider({
    required this.value,
    required this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
    this.onActivate,
    this.leading,
    this.trailing,
    this.trailingWidget,
    this.height = 18,
    this.inList = false,
    this.enabled = true,
    this.showKnob = true,
    super.key,
  });

  final double value;
  final bool enabled;
  final ValueChanged<double> onChanged;
  final VoidCallback? onChangeStart;
  final ValueChanged<double>? onChangeEnd;
  final VoidCallback? onActivate;
  final IconData? leading;
  final IconData? trailing;
  final Widget? trailingWidget;
  final double height;
  final bool inList;
  final bool showKnob;

  @override
  Widget build(BuildContext context) {
    final secondary = context.shellTheme.colors.textSecondary;
    Widget glyph(IconData icon) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: BarGlyph(icon, size: 15, color: secondary),
    );
    return KitSlider(
      value: value,
      onChanged: onChanged,
      onChangeStart: onChangeStart,
      onChangeEnd: onChangeEnd,
      onActivate: onActivate,
      leadingWidget: leading == null ? null : glyph(leading!),
      trailingWidget: trailingWidget != null
          ? Padding(
              padding: const EdgeInsets.only(left: 8),
              child: trailingWidget!,
            )
          : (trailing == null ? null : glyph(trailing!)),
      height: height,
      inList: inList,
      enabled: enabled,
      showKnob: showKnob,
    );
  }
}

/// Fades and sizes between a collapsed and an expanded child, unmounting the
/// hidden subtree once collapsed so Frame-0 panel opens skip hidden work.
class Reveal extends StatefulWidget {
  const Reveal({
    required this.open,
    required this.child,
    this.mountWhenClosed = false,
    this.fade = true,
    this.clipSides = true,
    super.key,
  });

  final bool open;
  final bool mountWhenClosed;

  /// Set false when [child] renders floating Liquid Glass whose backdrop filter
  /// must not sit inside an intermediate [AnimatedOpacity] saveLayer.
  final bool fade;

  /// Set false so outer drop shadows beside [child] are never chopped off by
  /// [ClipRect] while expanding or once settled.
  final bool clipSides;
  final Widget child;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealBandClip extends CustomClipper<Rect> {
  const _RevealBandClip();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-1e4, 0, size.width + 1e4, size.height);

  @override
  bool shouldReclip(covariant CustomClipper<Rect> oldClipper) => false;
}

class _RevealState extends State<Reveal> {
  late bool _mounted = widget.open || widget.mountWhenClosed;
  late bool _shown = widget.open;
  late bool _settledOpen = widget.open;

  @override
  void didUpdateWidget(Reveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open == oldWidget.open &&
        widget.mountWhenClosed == oldWidget.mountWhenClosed) {
      return;
    }
    _settledOpen = false;
    if (widget.open) {
      if (!_mounted) {
        _mounted = true;
        _shown = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && widget.open && !_shown) {
            setState(() => _shown = true);
          }
        });
      } else {
        _shown = true;
      }
    } else {
      _shown = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_mounted) return const SizedBox.shrink();
    final inner = widget.fade
        ? AnimatedOpacity(
            duration: KitMotion.duration(context, KitMotion.enter),
            opacity: _shown ? 1 : 0,
            child: widget.child,
          )
        : widget.child;
    final align = AnimatedAlign(
      duration: KitMotion.duration(context, KitMotion.reveal),
      curve: KitMotion.outCubic,
      alignment: Alignment.topCenter,
      heightFactor: _shown ? 1 : 0,
      onEnd: () {
        if (!mounted) return;
        if (!widget.open && !widget.mountWhenClosed && _mounted) {
          setState(() => _mounted = false);
        } else if (widget.open && !_settledOpen) {
          setState(() => _settledOpen = true);
        }
      },
      child: inner,
    );
    return IgnorePointer(
      ignoring: !widget.open,
      child: ExcludeFocus(
        excluding: !widget.open,
        child: widget.clipSides
            ? ClipRect(
                clipBehavior: _settledOpen ? Clip.none : Clip.hardEdge,
                child: align,
              )
            : ClipRect(
                clipper: const _RevealBandClip(),
                clipBehavior: _settledOpen ? Clip.none : Clip.hardEdge,
                child: align,
              ),
      ),
    );
  }
}
