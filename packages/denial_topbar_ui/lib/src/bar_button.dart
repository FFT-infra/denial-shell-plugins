import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_design/kit_layer.dart'
    show
        kitConsumeRecentOutsideDismiss,
        kitOpenPanel,
        kitOverlayRect,
        kitPressTargets,
        kitScreenRect,
        kitSecondaryPressTargets;
import 'package:denial_design/kit_feedback.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:material_ui/material_ui.dart';

import 'bar_ground.dart';
import 'bar_tokens.dart';
import 'package:denial_design/kit_typography.dart';

/// Supplies the active menu bar cross-axis thickness (`bodyHeight`, e.g. 30 pt
/// on macOS) so [BarButton] and status cells keep symmetric inset pills at
/// any bar height.
class BarCrossExtentScope extends InheritedWidget {
  const BarCrossExtentScope({
    required this.crossExtent,
    required super.child,
    super.key,
  });

  final double crossExtent;

  static double? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<BarCrossExtentScope>()
      ?.crossExtent;

  @override
  bool updateShouldNotify(BarCrossExtentScope oldWidget) =>
      oldWidget.crossExtent != crossExtent;
}

/// One clickable slot in the menu bar.
///
/// Menu-title pill delegate: the box matches the bar's cross-axis height
/// (defaulting to 28 logical px), and the active plate is `width - 2` ×
/// `height - 6` with radius 12, filled `bpal.hover` (black 0.09 on a light
/// bar, white 0.14 on a dark one). The plate stays lit while the item's
/// popover is open, which is how macOS shows which title owns the open menu.
class BarButton extends StatefulWidget {
  const BarButton({
    required this.child,
    this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
    this.onSecondaryTapAt,
    this.open = false,
    this.secondaryOpen = false,
    this.width,
    this.height,
    this.padding = const EdgeInsets.symmetric(
      horizontal: BarTokens.itemPadding,
    ),
    this.radius = BarTokens.itemRadius,
    this.ink,
    this.tooltip,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;
  final ValueChanged<Offset>? onSecondaryTapAt;

  /// Keeps the plate visible while this button's popover is open.
  final bool open;

  /// Whether this button's secondary context menu is currently open.
  final bool secondaryOpen;

  /// Fixed box width, or null to size to the child.
  final double? width;
  final double? height;
  final EdgeInsets padding;
  final double radius;

  /// The bar's ink, which decides whether the hover plate lightens or
  /// darkens. Defaults to the theme's text colour.
  final Color? ink;
  final String? tooltip;

  static final Set<_BarButtonState> _mounted = <_BarButtonState>{};

  /// Whether a resting pointer brings up an item's name.
  static bool tips = true;

  /// Hover delay in milliseconds before showing a bar button tooltip.
  static int tipDelayMs = 600;

  /// The tap action of the bar item under [position], if any.
  static VoidCallback? targetAt(Offset position) {
    for (final state in _mounted) {
      final render = state.context.findRenderObject();
      if (render is! RenderBox || !render.attached || !render.hasSize) continue;
      if (kitScreenRect(render).contains(position)) {
        return state.widget.open ? null : state.widget.onTap;
      }
    }
    return null;
  }

  /// The secondary (right-click) action of the bar item under [position], if
  /// any. Returns null when that item's context menu is already open so a
  /// repeat right-click cleanly dismisses it.
  static VoidCallback? secondaryTargetAt(Offset position) {
    for (final state in _mounted) {
      final render = state.context.findRenderObject();
      if (render is! RenderBox || !render.attached || !render.hasSize) continue;
      if (kitScreenRect(render).contains(position)) {
        if (state.widget.secondaryOpen) return null;
        final at = state.widget.onSecondaryTapAt;
        if (at != null) return () => at(position);
        return state.widget.onSecondaryTap;
      }
    }
    return null;
  }

  @override
  State<BarButton> createState() => _BarButtonState();
}

class _BarButtonState extends State<BarButton> {
  bool _hovered = false;
  bool _pressed = false;
  String? _panelOnTapDown;
  String? _secondaryPanelOnTapDown;
  static const double _tipSlot = 280;

  Timer? _tipDelay;
  Timer? _releaseHold;
  OverlayEntry? _tip;

  @override
  void initState() {
    super.initState();
    BarButton._mounted.add(this);
    // A press outside an open panel that lands on a bar item opens that item.
    kitPressTargets.add(BarButton.targetAt);
    kitSecondaryPressTargets.add(BarButton.secondaryTargetAt);
  }

  @override
  void didUpdateWidget(BarButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open && _pressed) {
      _releaseHold?.cancel();
      _releaseHold = null;
      _pressed = false;
    }
  }

  @override
  void dispose() {
    BarButton._mounted.remove(this);
    _releaseHold?.cancel();
    _hideTip();
    super.dispose();
  }

  void _armTip() {
    final label = widget.tooltip;
    _tipDelay?.cancel();
    if (label == null || label.isEmpty || !BarButton.tips || widget.open) {
      return;
    }
    final delayMs = BarButton.tipDelayMs;
    if (delayMs <= 0) {
      if (mounted && _hovered && !_pressed) _showTip(label);
      return;
    }
    _tipDelay = Timer(Duration(milliseconds: delayMs), () {
      if (mounted && _hovered && !_pressed) _showTip(label);
    });
  }

  void _showTip(String label) {
    final overlay = Overlay.maybeOf(context);
    final box = context.findRenderObject();
    if (overlay == null || box is! RenderBox || !box.hasSize) return;
    final placed = kitOverlayRect(context, box);
    if (placed == null) return;
    final frame = placed.rect;
    final screen = placed.size;
    // The bar's surface only has room on the side the screen is on.
    final below = frame.center.dy < screen.height / 2;
    final double left = (frame.center.dx - _tipSlot / 2).clamp(
      4.0,
      math.max(4.0, screen.width - _tipSlot - 4),
    );
    _tip?.remove();
    _tip = OverlayEntry(
      builder: (context) => Positioned(
        left: left,
        width: _tipSlot,
        top: below ? frame.bottom + 4 : null,
        bottom: below ? null : screen.height - frame.top + 4,
        child: IgnorePointer(
          child: Align(
            alignment: Alignment(
              ((frame.center.dx - left) / _tipSlot * 2 - 1).clamp(-1.0, 1.0),
              0,
            ),
            child: _Tip(label),
          ),
        ),
      ),
    );
    overlay.insert(_tip!);
  }

  void _hideTip() {
    _tipDelay?.cancel();
    _tip?.remove();
    _tip = null;
  }

  @override
  Widget build(BuildContext context) {
    final ink = widget.ink ?? context.shellTheme.colors.textPrimary;
    // Light ink (white) sits on a dark bar and needs a white translucent pill;
    // dark ink (black) sits on a light bar and needs a black translucent pill.
    final lightInk = !BarGroundLayer.isDark(ink);
    final openOrPressed = widget.open || _pressed;
    final active = _hovered || openOrPressed;
    final double baseAlpha = lightInk
        ? BarTokens.itemOpenAlphaDark
        : BarTokens.itemOpenAlphaLight;
    final fillAlpha = (_pressed ? baseAlpha * BarTokens.itemPressGain : baseAlpha)
        .clamp(0.0, 0.36);
    final style = KitStyle.of(context);
    final borderAlpha = style.flat
        ? KitFeedback.line(hovered: active, pressed: _pressed, flat: true)
        : 0.0;
    // Pill plate is inset inside the 28-high box: `width - 2`,
    // `height - 6`, so the wash never touches the strip's edges.
    // Snap on immediately when pressed/opened (matching macOS AppKit menu bar)
    // and dissolve crisply when released or dismissed.
    final pillDuration = openOrPressed
        ? Duration.zero
        : KitMotion.duration(context, const Duration(milliseconds: 90));
    final effectiveHeight =
        widget.height ??
        (BarCrossExtentScope.maybeOf(context)?.clamp(24.0, 36.0).toDouble() ??
            BarTokens.itemHeight);
    final pillH = effectiveHeight - BarTokens.itemInsetY * 2;
    final bool macWideStatusPill =
        widget.width != null &&
        style.chrome.macHudLayout &&
        !style.flat &&
        widget.width! < 38.0;
    final pillColor = openOrPressed
        ? (lightInk ? const Color(0xffffffff) : const Color(0xff000000))
              .withValues(alpha: fillAlpha)
        : const Color(0x00000000);
    final pillBorder = borderAlpha > 0
        ? BoxDecoration(
            borderRadius: BorderRadius.circular(style.corner(widget.radius)),
            border: Border.all(
              color: ink.withValues(alpha: borderAlpha),
              width: 1.0,
            ),
          )
        : null;
    Widget content = SizedBox(
      width: widget.width,
      height: effectiveHeight,
      child: macWideStatusPill
          ? Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: <Widget>[
                OverflowBox(
                  minWidth: 0,
                  maxWidth: double.infinity,
                  child: AnimatedContainer(
                    duration: pillDuration,
                    curve: KitMotion.out,
                    width: math.max(widget.width! - BarTokens.itemInsetX * 2, pillH + 14.0),
                    height: pillH,
                    decoration: BoxDecoration(
                      color: pillColor,
                      borderRadius: BorderRadius.circular(style.corner(pillH / 2)),
                    ),
                  ),
                ),
                widget.child,
              ],
            )
          : Center(
              widthFactor: widget.width == null ? 1.0 : null,
              child: AnimatedContainer(
                duration: pillDuration,
                curve: KitMotion.out,
                width: widget.width == null
                    ? null
                    : widget.width! - BarTokens.itemInsetX * 2,
                height: pillH,
                padding: widget.width == null ? widget.padding : EdgeInsets.zero,
                alignment: widget.width == null ? null : Alignment.center,
                decoration: BoxDecoration(
                  // Only show the translucent rounded capsule pill on press or
                  // while the item's menu/popover is open — never on plain hover.
                  color: pillColor,
                  borderRadius: BorderRadius.circular(
                    style.corner(widget.radius),
                  ),
                ),
                // Flat looks keep their hairline border; macOS liquid/frost looks
                // draw a clean translucent capsule with no hard outline stroke.
                foregroundDecoration: pillBorder,
                child: widget.width == null
                    ? Center(widthFactor: 1.0, child: widget.child)
                    : widget.child,
              ),
            ),
    );

    content = MouseRegion(
      cursor: widget.onTap == null
          ? MouseCursor.defer
          : SystemMouseCursors.click,
      onEnter: (_) {
        setState(() => _hovered = true);
        _armTip();
      },
      onExit: (_) {
        setState(() => _hovered = false);
        _hideTip();
      },
      child: content,
    );

    if (widget.onTap != null ||
        widget.onLongPress != null ||
        widget.onSecondaryTap != null ||
        widget.onSecondaryTapAt != null) {
      content = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: widget.onLongPress == null
            ? null
            : () {
                _hideTip();
                _panelOnTapDown = null;
                setState(() => _pressed = false);
                widget.onLongPress!();
              },
        onTapDown: widget.onTap == null
            ? null
            : (_) {
                _hideTip();
                _panelOnTapDown = widget.open ? kitOpenPanel.value : null;
                _releaseHold?.cancel();
                _releaseHold = null;
                setState(() => _pressed = true);
              },
        onTapUp: widget.onTap == null
            ? null
            : (_) {
                // Hold the press pill across the microtask hand-off into
                // `widget.open = true` so opening a panel never flickers off.
                _releaseHold?.cancel();
                _releaseHold = Timer(const Duration(milliseconds: 60), () {
                  _releaseHold = null;
                  if (mounted && _pressed && !widget.open) {
                    setState(() => _pressed = false);
                  }
                });
              },
        onTapCancel: widget.onTap == null
            ? null
            : () {
                _panelOnTapDown = null;
                _releaseHold?.cancel();
                _releaseHold = null;
                setState(() => _pressed = false);
              },
        onTap: widget.onTap == null
            ? null
            : () {
                final hadPanel = _panelOnTapDown;
                _panelOnTapDown = null;
                if (hadPanel != null &&
                    (kitOpenPanel.value != hadPanel ||
                        kitConsumeRecentOutsideDismiss(hadPanel))) {
                  return;
                }
                widget.onTap!();
              },
        onSecondaryTapDown:
            (widget.onSecondaryTap != null || widget.onSecondaryTapAt != null)
            ? (_) {
                _hideTip();
                _secondaryPanelOnTapDown = widget.secondaryOpen
                    ? kitOpenPanel.value
                    : null;
              }
            : null,
        onSecondaryTapCancel:
            (widget.onSecondaryTap != null || widget.onSecondaryTapAt != null)
            ? () => _secondaryPanelOnTapDown = null
            : null,
        onSecondaryTap: widget.onSecondaryTap == null
            ? null
            : () {
                final hadPanel = _secondaryPanelOnTapDown;
                _secondaryPanelOnTapDown = null;
                if (hadPanel != null &&
                    (kitOpenPanel.value != hadPanel ||
                        kitConsumeRecentOutsideDismiss(hadPanel))) {
                  return;
                }
                widget.onSecondaryTap!();
              },
        onSecondaryTapUp: widget.onSecondaryTapAt == null
            ? null
            : (details) {
                final hadPanel = _secondaryPanelOnTapDown;
                _secondaryPanelOnTapDown = null;
                if (hadPanel != null &&
                    (kitOpenPanel.value != hadPanel ||
                        kitConsumeRecentOutsideDismiss(hadPanel))) {
                  return;
                }
                widget.onSecondaryTapAt!(details.globalPosition);
              },
        child: content,
      );
    }
    if (widget.onTap != null ||
        widget.onSecondaryTap != null ||
        widget.onSecondaryTapAt != null) {
      content = Semantics(
        button: true,
        selected: widget.open,
        label: widget.tooltip,
        child: content,
      );
    }
    return content;
  }
}

class _Tip extends StatelessWidget {
  const _Tip(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: KitMotion.duration(context, KitMotion.ease),
      builder: (context, shown, child) => Opacity(opacity: shown, child: child),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xf02c2c2e),
          borderRadius: BorderRadius.circular(KitStyle.of(context).corner(7)),
          border: Border.all(color: const Color(0x29ffffff), width: 0.6),
          boxShadow: KitStyle.of(context).cast(const <BoxShadow>[
            BoxShadow(
              color: Color(0x40000000),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ]),
        ),
        child: Text(
          label,
          maxLines: 1,
          style: BarType.caption.copyWith(
            fontSize: 12,
            color: const Color(0xffffffff),
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }
}
