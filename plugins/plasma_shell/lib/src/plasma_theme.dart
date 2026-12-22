import 'dart:math' as math;

import 'package:denial_design/kit_glass.dart' show KitGlass, kitMaterialOf;
import 'package:denial_design/kit_icons.dart' show BarGlyph;
import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/widgets.dart';

/// Metric tokens translated from KDE Plasma 6 Breeze.
///
/// Sources: `plasma-workspace/shell/panelview.cpp` (`defaultFloating()` true,
/// thickness 30 grid units, floating padding), `plasma-desktop/containments/
/// panel/main.qml`, and `plasma-workspace/shell/qml/Osd.qml` (`gridUnit * 15`
/// minimum OSD width, `timeout: 1800`).
abstract final class PlasmaMetrics {
  /// Panel surface thickness reserved by the manifest (`plasma.panel`).
  static const double panelThickness = 54.0;

  /// Panel plate height while floating, leaving the 6px Breeze gap below.
  static const double panelHeight = 48.0;

  /// Breeze floating panel gap to the screen edge.
  static const double floatMargin = 6.0;

  /// Breeze floating panel corner radius.
  static const double floatRadius = 14.0;

  /// Breeze popup frame radius.
  static const double popupRadius = 8.0;

  /// Breeze control corner radius.
  static const double controlRadius = 6.0;

  /// Breeze applet corner radius.
  static const double appletRadius = 4.0;

  /// Height of one panel applet hit target.
  static const double appletHeight = 40.0;

  /// Icon-only task manager icon plate.
  static const double taskIconSize = 34.0;

  /// Task manager application glyph.
  static const double taskGlyphSize = 24.0;

  /// Thickness of the active task accent line at the top of the plate.
  static const double taskIndicatorHeight = 3.0;

  /// Popup header height.
  static const double headerHeight = 40.0;

  /// System tray icon tab strip height.
  static const double tabStripHeight = 44.0;

  /// Thickness of the active tab indicator.
  static const double tabIndicatorHeight = 2.0;

  /// Thin Breeze slider rail height.
  static const double sliderTrackHeight = 4.0;

  /// Breeze slider knob diameter.
  static const double sliderKnob = 16.0;

  /// Breeze switch track size.
  static const Size switchSize = Size(40, 22);

  /// Breeze push button height.
  static const double buttonHeight = 30.0;

  /// OSD card width, matching the upstream `gridUnit * 15` floor.
  static const double osdWidth = 300.0;

  /// OSD card height.
  static const double osdHeight = 74.0;

  /// OSD card distance from the bottom edge.
  static const double osdBottom = 40.0;

  /// Upstream `OsdItem.qml` `timeout: 1800`.
  static const Duration osdTimeout = Duration(milliseconds: 1800);

  /// Cold-boot guard before transient OSDs may appear.
  static const Duration osdStartupGuard = Duration(seconds: 2);

  /// Breeze short motion.
  static const Duration fast = Duration(milliseconds: 120);

  /// Breeze panel defloat motion.
  static const Duration defloat = Duration(milliseconds: 240);

  /// Breeze spatial curve.
  static const Cubic curve = Cubic(0.2, 0.8, 0.2, 1.0);
}

/// Breeze Dark and Breeze Light tokens with the live `#3daee9` accent.
///
/// Dark: background `#1b1e20`, surface `#2a2e32`, raised `#31363b`, ink
/// `#fcfcfc`. Light: background `#dee0e2`, surface `#eff0f1`, raised
/// `#fcfcfc`, ink `#232629`. Rims stay a crisp 1px: white at 12% in the dark,
/// black at 12% in the light.
class PlasmaColors {
  const PlasmaColors({
    required this.isDark,
    required this.base,
    required this.surface,
    required this.raised,
    required this.text,
    required this.subtext,
    required this.faint,
    required this.outline,
    required this.accent,
    required this.onAccent,
    required this.panelFill,
    required this.cardFill,
    required this.cardBorder,
    required this.hover,
    required this.pressed,
    required this.selected,
    required this.accentSoft,
    required this.danger,
    required this.warning,
    required this.success,
  });

  final bool isDark;
  final Color base;
  final Color surface;
  final Color raised;
  final Color text;
  final Color subtext;
  final Color faint;
  final Color outline;
  final Color accent;
  final Color onAccent;

  /// Translucent Breeze panel plate fill.
  final Color panelFill;

  /// Popup card fill.
  final Color cardFill;

  /// Crisp 1px rim.
  final Color cardBorder;

  /// Applet hover wash.
  final Color hover;

  /// Applet pressed wash.
  final Color pressed;

  /// Selected row fill.
  final Color selected;

  /// Accent at low alpha for toggles and badges.
  final Color accentSoft;

  final Color danger;
  final Color warning;
  final Color success;

  /// Resolves the Breeze tokens for the active appearance.
  ///
  /// [panelOpacity] is the upstream `0.80` adaptive panel opacity; the light
  /// mode plate is a touch denser (`0.84`) so Breeze Light keeps its contrast.
  static PlasmaColors of(BuildContext context, {double panelOpacity = 0.80}) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = style.accent(theme);
    final alpha = panelOpacity.clamp(0.55, 0.98);

    if (isDark) {
      const base = Color(0xFF1B1E20);
      const surface = Color(0xFF2A2E32);
      const raised = Color(0xFF31363B);
      return PlasmaColors(
        isDark: true,
        base: base,
        surface: surface,
        raised: raised,
        text: const Color(0xFFFCFCFC),
        subtext: const Color(0xFFBDC3C7),
        faint: const Color(0xFF8B9398),
        outline: const Color(0xFF4D5257),
        accent: accent,
        onAccent: const Color(0xFF0B1D2B),
        panelFill: surface.withValues(alpha: alpha),
        cardFill: raised.withValues(alpha: 0.97),
        cardBorder: const Color(0x1FFFFFFF),
        hover: const Color(0x14FFFFFF),
        pressed: const Color(0x24FFFFFF),
        selected: Color.lerp(raised, accent, 0.28)!.withValues(alpha: 0.9),
        accentSoft: accent.withValues(alpha: 0.18),
        danger: const Color(0xFFDA4453),
        warning: const Color(0xFFF67400),
        success: const Color(0xFF27AE60),
      );
    }

    const base = Color(0xFFDEE0E2);
    const surface = Color(0xFFEFF0F1);
    return PlasmaColors(
      isDark: false,
      base: base,
      surface: surface,
      raised: const Color(0xFFFCFCFC),
      text: const Color(0xFF232629),
      subtext: const Color(0xFF4F5458),
      faint: const Color(0xFF7F8C8D),
      outline: const Color(0xFFC4C7CA),
      accent: accent,
      onAccent: const Color(0xFF0B1D2B),
      panelFill: surface.withValues(alpha: (alpha + 0.06).clamp(0.55, 0.98)),
      cardFill: const Color(0xFFFCFCFC).withValues(alpha: 0.97),
      cardBorder: const Color(0x1F000000),
      hover: const Color(0x0D000000),
      pressed: const Color(0x1A000000),
      selected: Color.lerp(surface, accent, 0.22)!.withValues(alpha: 0.95),
      accentSoft: accent.withValues(alpha: 0.16),
      danger: const Color(0xFFDA4453),
      warning: const Color(0xFFF67400),
      success: const Color(0xFF27AE60),
    );
  }

  /// Breeze text style helper.
  TextStyle textStyle({
    double size = 13,
    FontWeight weight = FontWeight.w400,
    Color? color,
    double height = 1.25,
  }) => TextStyle(
    fontSize: size,
    fontWeight: weight,
    color: color ?? text,
    height: height,
    decoration: TextDecoration.none,
  );
}

/// Breeze frosted plate: a real backdrop blur, the crisp 1px rim, and a
/// translucent fill, shared by the floating panel, the tray, Kickoff, the
/// notification panel, and the OSD.
class PlasmaPlate extends StatelessWidget {
  const PlasmaPlate({
    required this.child,
    this.radius = PlasmaMetrics.popupRadius,
    this.padding = EdgeInsets.zero,
    this.fill,
    this.border,
    this.blur = true,
    this.grouped = false,
    this.tier = KitTier.popover,
    this.elevation = 1,
    super.key,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final Color? fill;
  final Color? border;
  final bool blur;
  final bool grouped;
  final KitTier tier;
  final double elevation;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    final resolved = radius;
    return KitGlass(
      material: kitMaterialOf(context, tier),
      radius: resolved,
      fill: fill ?? c.cardFill,
      blur: blur,
      elevation: elevation,
      grouped: grouped,
      tier: tier,
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(resolved),
          border: Border.all(color: border ?? c.cardBorder, width: 1),
        ),
        child: child,
      ),
    );
  }
}

/// Breeze hover and press wash with a click cursor, used by every applet and
/// row so the whole pack shares one interaction rhythm.
class PlasmaTappable extends StatefulWidget {
  const PlasmaTappable({
    required this.builder,
    this.onTap,
    this.onSecondaryTap,
    this.onWheel,
    this.radius = PlasmaMetrics.appletRadius,
    this.selected = false,
    this.cursor = SystemMouseCursors.click,
    this.semanticLabel,
    super.key,
  });

  final Widget Function(BuildContext context, bool hovered, bool pressed)
  builder;
  final VoidCallback? onTap;
  final VoidCallback? onSecondaryTap;
  final ValueChanged<double>? onWheel;
  final double radius;
  final bool selected;
  final MouseCursor cursor;
  final String? semanticLabel;

  @override
  State<PlasmaTappable> createState() => _PlasmaTappableState();
}

class _PlasmaTappableState extends State<PlasmaTappable> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    Widget child = widget.builder(context, _hovered, _pressed);
    if (widget.onTap != null || widget.onSecondaryTap != null) {
      child = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onSecondaryTap: widget.onSecondaryTap,
        onTapDown: widget.onTap == null
            ? null
            : (_) => setState(() => _pressed = true),
        onTapUp: widget.onTap == null
            ? null
            : (_) => setState(() => _pressed = false),
        onTapCancel: widget.onTap == null
            ? null
            : () => setState(() => _pressed = false),
        child: child,
      );
    }
    if (widget.onWheel != null) {
      child = Listener(
        onPointerSignal: (signal) {
          if (signal is PointerScrollEvent && signal.scrollDelta.dy != 0) {
            widget.onWheel!(signal.scrollDelta.dy);
          }
        },
        child: child,
      );
    }
    return Semantics(
      button: widget.onTap != null,
      selected: widget.selected,
      label: widget.semanticLabel,
      child: MouseRegion(
        cursor: widget.onTap != null || widget.onWheel != null
            ? widget.cursor
            : MouseCursor.defer,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: child,
      ),
    );
  }
}

/// Breeze circular applet plate: a translucent disc that lights up on hover.
class PlasmaIconButton extends StatelessWidget {
  const PlasmaIconButton({
    required this.icon,
    required this.label,
    this.onTap,
    this.onSecondaryTap,
    this.onWheel,
    this.active = false,
    this.size = PlasmaMetrics.appletHeight,
    this.iconSize = 17,
    this.badge,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final VoidCallback? onSecondaryTap;
  final ValueChanged<double>? onWheel;
  final bool active;
  final double size;
  final double iconSize;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    return PlasmaTappable(
      onTap: onTap,
      onSecondaryTap: onSecondaryTap,
      onWheel: onWheel,
      radius: size / 2,
      semanticLabel: label,
      builder: (context, hovered, pressed) {
        final fill = active
            ? c.accentSoft
            : pressed
            ? c.pressed
            : hovered
            ? c.hover
            : const Color(0x00000000);
        return AnimatedContainer(
          duration: PlasmaMetrics.fast,
          curve: PlasmaMetrics.curve,
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: fill,
            shape: BoxShape.circle,
            border: Border.all(
              color: active ? c.accent.withValues(alpha: 0.5) : c.cardBorder,
              width: 1,
            ),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              BarGlyph(
                icon,
                size: iconSize,
                color: active ? c.accent : c.text,
              ),
              if (badge != null && badge!.isNotEmpty)
                Positioned(
                  top: 3,
                  right: 2,
                  child: _PlasmaBadge(text: badge!, color: c),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _PlasmaBadge extends StatelessWidget {
  const _PlasmaBadge({required this.text, required this.color});

  final String text;
  final PlasmaColors color;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 14, minHeight: 14),
      padding: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        color: color.accent,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: color.base, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          height: 1,
          color: color.onAccent,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}

/// Breeze flat push button with a hairline rim.
class PlasmaButton extends StatelessWidget {
  const PlasmaButton({
    required this.label,
    this.onTap,
    this.icon,
    this.accent = false,
    this.height = PlasmaMetrics.buttonHeight,
    this.expand = false,
    super.key,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool accent;
  final double height;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    return PlasmaTappable(
      onTap: onTap,
      radius: PlasmaMetrics.controlRadius,
      semanticLabel: label,
      builder: (context, hovered, pressed) {
        final fill = accent
            ? (pressed
                  ? Color.lerp(c.accent, c.base, 0.18)!
                  : hovered
                  ? Color.lerp(c.accent, c.base, 0.1)!
                  : c.accent)
            : pressed
            ? c.pressed
            : hovered
            ? c.hover
            : const Color(0x00000000);
        final ink = accent ? c.onAccent : c.text;
        return AnimatedContainer(
          duration: PlasmaMetrics.fast,
          curve: PlasmaMetrics.curve,
          height: height,
          width: expand ? double.infinity : null,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(PlasmaMetrics.controlRadius),
            border: Border.all(
              color: accent ? c.accent : c.outline.withValues(alpha: 0.8),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                BarGlyph(icon!, size: 13, color: ink),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: c.textStyle(
                    size: 12,
                    weight: FontWeight.w500,
                    color: ink,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Breeze switch: a 40x22 outlined track that fills with the accent and slides
/// its knob, matching the Plasma 6 `Switch` control.
class PlasmaSwitch extends StatelessWidget {
  const PlasmaSwitch({
    required this.value,
    required this.onChanged,
    this.label,
    super.key,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    final enabled = onChanged != null;
    return Semantics(
      toggled: value,
      enabled: enabled,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => onChanged!(!value) : null,
        child: MouseRegion(
          cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
          child: AnimatedContainer(
            duration: PlasmaMetrics.fast,
            curve: PlasmaMetrics.curve,
            width: PlasmaMetrics.switchSize.width,
            height: PlasmaMetrics.switchSize.height,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: value ? c.accent : const Color(0x00000000),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: value ? c.accent : c.outline,
                width: 1,
              ),
            ),
            child: AnimatedAlign(
              duration: PlasmaMetrics.fast,
              curve: PlasmaMetrics.curve,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: value ? c.raised : c.outline,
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

/// Breeze thin-track slider: a 4px rail, accent fill, and a 16px ringed knob.
class PlasmaSlider extends StatelessWidget {
  const PlasmaSlider({
    required this.value,
    required this.onChanged,
    this.onCommit,
    this.enabled = true,
    this.height = 24,
    super.key,
  });

  final double value;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onCommit;
  final bool enabled;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    final clamped = value.clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        void update(Offset local) {
          if (!enabled || onChanged == null || width <= 0) return;
          onChanged!((local.dx / width).clamp(0.0, 1.0));
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => update(d.localPosition),
          onTapUp: (d) {
            if (!enabled || onCommit == null || width <= 0) return;
            onCommit!((d.localPosition.dx / width).clamp(0.0, 1.0));
          },
          onHorizontalDragStart: (d) => update(d.localPosition),
          onHorizontalDragUpdate: (d) => update(d.localPosition),
          onHorizontalDragEnd: (_) => onCommit?.call(clamped),
          child: MouseRegion(
            cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
            child: SizedBox(
              height: height,
              child: Stack(
                alignment: Alignment.centerLeft,
                children: <Widget>[
                  Container(
                    height: PlasmaMetrics.sliderTrackHeight,
                    decoration: BoxDecoration(
                      color: c.outline.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  FractionallySizedBox(
                    widthFactor: clamped,
                    child: Container(
                      height: PlasmaMetrics.sliderTrackHeight,
                      decoration: BoxDecoration(
                        color: enabled
                            ? c.accent
                            : c.accent.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment(-1 + clamped * 2, 0),
                    child: Container(
                      width: PlasmaMetrics.sliderKnob,
                      height: PlasmaMetrics.sliderKnob,
                      decoration: BoxDecoration(
                        color: c.raised,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: enabled ? c.accent : c.outline,
                          width: 2,
                        ),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: const Color(0xFF000000).withValues(
                              alpha: c.isDark ? 0.35 : 0.16,
                            ),
                            blurRadius: 3,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Small uppercase Breeze section heading.
class PlasmaSectionLabel extends StatelessWidget {
  const PlasmaSectionLabel({required this.text, this.trailing, super.key});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 2, 2, 6),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              text.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: c.textStyle(
                size: 10,
                weight: FontWeight.w700,
                color: c.faint,
                height: 1.1,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// One Breeze list row: optional leading glyph, a title and subtitle, and an
/// optional trailing widget.
class PlasmaListRow extends StatelessWidget {
  const PlasmaListRow({
    required this.title,
    this.subtitle,
    this.icon,
    this.leading,
    this.trailing,
    this.onTap,
    this.selected = false,
    this.iconColor,
    super.key,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;

  /// Custom leading widget (such as a Wi-Fi strength glyph) used in place of
  /// [icon].
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool selected;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    return PlasmaTappable(
      onTap: onTap,
      radius: PlasmaMetrics.controlRadius,
      selected: selected,
      semanticLabel: title,
      builder: (context, hovered, pressed) {
        final fill = selected
            ? c.selected
            : pressed
            ? c.pressed
            : hovered
            ? c.hover
            : const Color(0x00000000);
        return AnimatedContainer(
          duration: PlasmaMetrics.fast,
          curve: PlasmaMetrics.curve,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(PlasmaMetrics.controlRadius),
            border: Border.all(
              color: selected ? c.accent.withValues(alpha: 0.45) : const Color(0x00000000),
              width: 1,
            ),
          ),
          child: Row(
            children: <Widget>[
              if (leading != null) ...<Widget>[
                SizedBox(
                  width: 17,
                  height: 17,
                  child: Center(child: leading!),
                ),
                const SizedBox(width: 9),
              ] else if (icon != null) ...<Widget>[
                BarGlyph(icon!, size: 15, color: iconColor ?? c.subtext),
                const SizedBox(width: 9),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: c.textStyle(size: 12.5, weight: FontWeight.w500),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: c.textStyle(size: 11, color: c.faint),
                      ),
                  ],
                ),
              ),
              if (trailing != null) ...<Widget>[
                const SizedBox(width: 8),
                trailing!,
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Breeze empty-state block used by lists with nothing to show.
class PlasmaEmptyState extends StatelessWidget {
  const PlasmaEmptyState({
    required this.icon,
    required this.message,
    this.height = 96,
    super.key,
  });

  final IconData icon;
  final String message;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    return SizedBox(
      height: height,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          BarGlyph(icon, size: 22, color: c.faint),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: c.textStyle(size: 11.5, color: c.faint),
          ),
        ],
      ),
    );
  }
}

/// Breeze circular avatar with the account initial.
class PlasmaAvatar extends StatelessWidget {
  const PlasmaAvatar({
    required this.initial,
    this.size = 40,
    this.accent = false,
    super.key,
  });

  final String initial;
  final double size;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    final fill = accent ? c.accent : c.raised;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: Border.all(
          color: accent ? c.accent : c.outline,
          width: 1,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        initial.isEmpty ? 'U' : initial,
        style: c.textStyle(
          size: size * 0.42,
          weight: FontWeight.w600,
          color: accent ? c.onAccent : c.text,
          height: 1,
        ),
      ),
    );
  }
}

/// Panel plate corner radius for the current defloat progress `t`
/// (`0` floating, `1` attached).
double plasmaPanelRadius(double t) => math.max(
  0,
  PlasmaMetrics.floatRadius * (1 - t.clamp(0.0, 1.0)),
);

/// Panel gap to the screen edges for the current defloat progress `t`.
double plasmaPanelMargin(double t) =>
    PlasmaMetrics.floatMargin * (1 - t.clamp(0.0, 1.0));
