import 'package:denial_design/kit_convex_glass.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_springs.dart' show LiquidFill;
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show CcTileVisualSkin, KitModPanelScope;
import 'package:flutter/widgets.dart';

import '../surface/cc_tile_skin.dart';

export 'cc_tile_extras.dart' show CcPowerRow, CcTrayShelf;

/// Shared dimensional metrics matching the 4-column floating tile grid
/// (`4 * 64 + 3 * 12 = 292 pt` live-measured on macOS Control Center).
abstract final class CcTileMetrics {
  static const double row = 64.0;
  static const double sliderRadius = 20.0;
  static const double largeCardRadius = 24.0;
}

/// Generic tile container wrapping [KitConvexGlassShell] (C1) when the host
/// surface is frameless floating glass (`floatingGlass == true`), or a framed
/// control tile surface otherwise. Zero preset-name conditionals.
class CcTileSurface extends StatelessWidget {
  const CcTileSurface({
    required this.radius,
    required this.child,
    this.interactive = false,
    this.hovered = false,
    this.pressed = false,
    this.hoverDarken = false,
    this.opticalSizeHint,
    super.key,
  });

  final double radius;
  final Widget child;
  final bool interactive;
  final bool hovered;
  final bool pressed;
  final bool hoverDarken;
  final double? opticalSizeHint;

  @override
  Widget build(BuildContext context) {
    final skin = resolveActiveCcTileSkin(context);
    if (skin != CcTileVisualSkin.liquidGlass) {
      return buildSkinnedCcSurface(
        context: context,
        skin: skin,
        defaultRadius: radius,
        hovered: hovered,
        pressed: pressed,
        child: child,
      );
    }
    final floating = KitModPanelScope.of(context).floatingGlass;
    if (floating) {
      return KitConvexGlassShell(
        radius: radius,
        tier: KitTier.popover,
        interactive: interactive,
        hovered: hovered,
        pressed: pressed,
        hoverDarken: hoverDarken,
        opticalSizeHint: opticalSizeHint,
        highContrastDarkGlass: true,
        child: child,
      );
    }
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final shape = BorderRadius.circular(radius);
    return Container(
      decoration: BoxDecoration(
        borderRadius: shape,
        color: theme.colors.textPrimary.withValues(alpha: 0.07),
        border:
            style.controlLine(theme) ??
            Border.all(
              color: theme.colors.textPrimary.withValues(alpha: 0.08),
            ),
      ),
      child: child,
    );
  }
}

/// Hover-revealed chevron indicating a tile can drill into a detail subpage.
class CcOpenHint extends StatelessWidget {
  const CcOpenHint({required this.hovered, super.key});

  final bool hovered;

  @override
  Widget build(BuildContext context) {
    final colour = context.shellTheme.colors.textSecondary;
    return ValueListenableBuilder<bool>(
      valueListenable: touchInput,
      builder: (context, touch, child) {
        final duration = KitMotion.duration(context, KitMotion.fill);
        return AnimatedOpacity(
          duration: duration,
          opacity: hovered ? 1 : (touch ? 0.55 : 0),
          child: AnimatedSlide(
            duration: duration,
            curve: KitMotion.outCubic,
            offset: hovered || touch ? Offset.zero : const Offset(-0.5, 0),
            child: child,
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.only(left: 4),
        child: BarGlyph(BarIcons.chevronRight, size: 11, color: colour),
      ),
    );
  }
}

/// 2x1 capsule tile with leading active disc toggle, title/subtitle, and
/// optional drill-in subpage trigger. Keeps keyboard focus unified on the full
/// pill while marking the inner leading disc `focusable: false`.
class CcCapsuleTile extends StatefulWidget {
  const CcCapsuleTile({
    required this.icon,
    required this.on,
    required this.title,
    required this.detail,
    required this.onToggle,
    this.onOpen,
    this.colour = macBlue,
    this.ticking = false,
    super.key,
  });

  final IconData icon;
  final bool on;
  final String title;
  final String detail;
  final VoidCallback? onToggle;
  final VoidCallback? onOpen;
  final Color colour;
  final bool ticking;

  @override
  State<CcCapsuleTile> createState() => _CcCapsuleTileState();
}

class _CcCapsuleTileState extends State<CcCapsuleTile> {
  bool _hovered = false;
  bool _togglePressed = false;
  bool _bodyPressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final floating = KitModPanelScope.of(context).floatingGlass;
    final radius = style.pill(CcTileMetrics.row);
    final action = widget.onOpen ?? widget.onToggle;
    final hasSeparateDiscToggle =
        widget.onOpen != null && widget.onToggle != null;
    final detail = Text(
      widget.detail,
      key: widget.ticking ? null : ValueKey<String>(widget.detail),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: BarType.caption.copyWith(
        fontSize: 12,
        color: theme.colors.textSecondary,
      ),
    );
    final Widget disc = MacDisc(
      icon: widget.icon,
      on: widget.on,
      size: 36,
      colour: widget.colour,
      onGlassCard: true,
    );
    final Widget leadingDisc = Opacity(
      opacity: widget.onToggle == null ? 0.45 : 1,
      child: hasSeparateDiscToggle
          ? Pressable(
              onTap: widget.onToggle,
              focusable: false,
              scale: Pressable.small,
              wash: true,
              darken: widget.on,
              shape: style.disc(36),
              onHighlight: (_, pressed) {
                if (pressed != _togglePressed && mounted) {
                  setState(() => _togglePressed = pressed);
                }
              },
              child: disc,
            )
          : disc,
    );
    return Pressable(
      onTap: action,
      onSpace: hasSeparateDiscToggle ? widget.onToggle : null,
      scale: floating ? 1.0 : Pressable.large,
      wash: false,
      shape: BorderRadius.circular(radius),
      onHighlight: (hovered, pressed) {
        if ((hovered != _hovered || pressed != _bodyPressed) && mounted) {
          setState(() {
            _hovered = hovered;
            _bodyPressed = pressed;
          });
        }
      },
      child: CcTileSurface(
        radius: radius,
        interactive: action != null,
        hovered: _hovered && action != null,
        pressed: _togglePressed || _bodyPressed,
        opticalSizeHint: CcTileMetrics.row,
        child: Row(
          children: <Widget>[
            const SizedBox(width: 14),
            leadingDisc,
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(9, 0, 10, 0),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BarType.title.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: theme.colors.textPrimary,
                            ),
                          ),
                          if (widget.detail.isNotEmpty)
                            AnimatedSwitcher(
                              duration: KitMotion.duration(
                                context,
                                KitMotion.swap,
                              ),
                              switchInCurve: KitMotion.outCubic,
                              switchOutCurve: KitMotion.inCubic,
                              layoutBuilder: (current, previous) => Stack(
                                alignment: Alignment.centerLeft,
                                children: <Widget>[...previous, ?current],
                              ),
                              child: detail,
                            ),
                        ],
                      ),
                    ),
                    if (widget.onOpen != null) CcOpenHint(hovered: _hovered),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 1x1 circular icon toggle or stateless quick-action button.
class CcRoundTile extends StatefulWidget {
  const CcRoundTile({
    required this.icon,
    required this.on,
    required this.onTap,
    this.colour = macBlue,
    this.stateless = false,
    super.key,
  });

  final IconData icon;
  final bool on;
  final VoidCallback? onTap;
  final Color colour;
  final bool stateless;

  @override
  State<CcRoundTile> createState() => _CcRoundTileState();
}

class _CcRoundTileState extends State<CcRoundTile> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final floating = KitModPanelScope.of(context).floatingGlass;
    final radius = style.pill(CcTileMetrics.row);
    final shape = style.disc(CcTileMetrics.row);
    final whiteDisc = widget.on && floating;
    final accentInk = widget.colour != macBlue
        ? widget.colour
        : style.accent(theme);
    final activeFill = whiteDisc
        ? const Color(0xffffffff)
        : style.plate(theme, accentInk);
    final activeInk = whiteDisc ? accentInk : style.onPlate(theme);

    Widget inner = LiquidFill(
      level: widget.on ? 1 : 0,
      color: activeFill,
      base: floating
          ? const Color(0x00000000)
          : theme.colors.textPrimary.withValues(alpha: 0.07),
      radius: shape,
      child: Center(
        child: MacGlyph(
          widget.icon,
          size: 22,
          color: widget.on ? activeInk : theme.colors.textPrimary,
        ),
      ),
    );
    if (widget.onTap == null) {
      inner = Opacity(opacity: 0.45, child: inner);
    }

    return Center(
      child: AspectRatio(
        aspectRatio: 1.0,
        child: Pressable(
          onTap: widget.onTap,
          scale: floating ? 1.0 : Pressable.small,
          wash: !floating,
          darken: true,
          shape: shape,
          onHighlight: (hovered, pressed) {
            if ((hovered != _hovered || pressed != _pressed) && mounted) {
              setState(() {
                _hovered = hovered;
                _pressed = pressed;
              });
            }
          },
          child: CcTileSurface(
            radius: radius,
            interactive: widget.onTap != null,
            hovered: _hovered && widget.onTap != null,
            pressed: _pressed,
            hoverDarken: whiteDisc,
            opticalSizeHint: CcTileMetrics.row,
            child: inner,
          ),
        ),
      ),
    );
  }
}

/// 2x2 square action card (icon top-left, label bottom-left).
class CcLargeActionTile extends StatefulWidget {
  const CcLargeActionTile({
    required this.icon,
    required this.label,
    required this.on,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  State<CcLargeActionTile> createState() => _CcLargeActionTileState();
}

class _CcLargeActionTileState extends State<CcLargeActionTile> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final floating = KitModPanelScope.of(context).floatingGlass;
    final radius = style.corner(CcTileMetrics.largeCardRadius);
    return Pressable(
      onTap: widget.onTap,
      scale: floating ? 1.0 : Pressable.large,
      wash: !floating,
      darken: widget.on,
      shape: BorderRadius.circular(radius),
      onHighlight: (hovered, pressed) {
        if ((hovered != _hovered || pressed != _pressed) && mounted) {
          setState(() {
            _hovered = hovered;
            _pressed = pressed;
          });
        }
      },
      child: CcTileSurface(
        radius: radius,
        interactive: true,
        hovered: _hovered,
        pressed: _pressed,
        opticalSizeHint: CcTileMetrics.row * 2 + 12,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              MacDisc(
                icon: widget.icon,
                on: widget.on,
                size: 36,
                onGlassCard: true,
              ),
              const Spacer(),
              Text(
                widget.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: BarType.title.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: theme.colors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 4x1 full-width convex glass slider card (Display / Sound).
class CcSliderTile extends StatefulWidget {
  const CcSliderTile({
    required this.label,
    required this.value,
    required this.leading,
    required this.onChanged,
    required this.onChangeEnd,
    this.trailing,
    this.trailingWidget,
    this.reading,
    this.alwaysShowReading,
    this.onlyWhileDragging = false,
    this.onChangeStart,
    this.onOpen,
    this.enabled = true,
    super.key,
  });

  final String label;
  final String? reading;
  final bool? alwaysShowReading;
  final bool onlyWhileDragging;
  final double value;
  final bool enabled;
  final IconData leading;
  final IconData? trailing;
  final Widget? trailingWidget;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;
  final VoidCallback? onChangeStart;
  final VoidCallback? onOpen;

  @override
  State<CcSliderTile> createState() => _CcSliderTileState();
}

class _CcSliderTileState extends State<CcSliderTile> {
  bool _hovered = false;
  bool _headerPressed = false;
  bool _dragging = false;

  void _onTouchChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    watchKitInput();
    touchInput.addListener(_onTouchChanged);
  }

  @override
  void dispose() {
    touchInput.removeListener(_onTouchChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final floating = KitModPanelScope.of(context).floatingGlass;
    final showReading = widget.alwaysShowReading != null
        ? widget.alwaysShowReading!
        : (widget.onlyWhileDragging ? _dragging : (!floating || _dragging));
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: CcTileSurface(
        radius: style.corner(CcTileMetrics.sliderRadius),
        interactive: floating,
        hovered: _hovered && floating,
        pressed: _headerPressed,
        opticalSizeHint: CcTileMetrics.row,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 14, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Pressable(
                onTap: widget.onOpen,
                focusable: false,
                scale: floating ? 1.0 : Pressable.large,
                wash: !floating,
                onHighlight: (_, pressed) {
                  if (pressed != _headerPressed && mounted) {
                    setState(() => _headerPressed = pressed);
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          widget.label,
                          style: BarType.section.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: theme.colors.textPrimary,
                          ),
                        ),
                      ),
                      if (widget.reading != null)
                        Padding(
                          padding: EdgeInsets.only(
                            right: widget.onOpen != null ? 5 : 0,
                          ),
                          child: AnimatedOpacity(
                            opacity: showReading ? 1.0 : 0.0,
                            duration: KitMotion.duration(
                              context,
                              KitMotion.fade,
                            ),
                            child: Text(
                              widget.reading!,
                              style: BarType.caption.copyWith(
                                fontSize: 11,
                                color: theme.colors.textSecondary,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (widget.onOpen != null)
                        CcOpenHint(hovered: _hovered || _dragging),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              MacSlider(
                value: widget.value,
                enabled: widget.enabled,
                showKnob: true,
                leading: widget.leading,
                trailing: widget.trailing,
                trailingWidget: widget.trailingWidget,
                height: 16,
                onActivate: widget.onOpen,
                onChangeStart: () {
                  setState(() => _dragging = true);
                  widget.onChangeStart?.call();
                },
                onChanged: (value) {
                  if (!_dragging) setState(() => _dragging = true);
                  widget.onChanged(value);
                },
                onChangeEnd: (value) {
                  setState(() => _dragging = false);
                  widget.onChangeEnd(value);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
