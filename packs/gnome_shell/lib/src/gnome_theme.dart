import 'dart:async';

import 'package:denial_design/kit_icons.dart' show BarGlyph;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellActionEnvelope,
        ShellActionTarget,
        shellActions,
        shellManifestRegistry;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter/widgets.dart';

/// Shared geometry and animation constants verified against upstream GNOME
/// Shell 46/47/48 `gnome-shell-sass` (`_panel.scss`, `_quick-settings.scss`,
/// `_calendar.scss`, `_osd.scss`).
abstract final class GnomeMetrics {
  static const double barHeight = 32.0;
  static const double popoverRadius = 24.0;
  static const double cardRadius = 16.0;
  static const double pillRadius = 999.0;
  static const double toggleHeight = 48.0;
  static const double circleButtonSize = 36.0;
  static const double sliderTrackHeight = 4.0;
  static const double sliderThumbSize = 16.0;
  static const double osdLevelHeight = 6.0;
  static const Duration fast = Duration(milliseconds: 140);
  static const Duration medium = Duration(milliseconds: 200);
  static const Curve easeOut = Curves.easeOutCubic;
}

/// Verified Adwaita Dark and Adwaita Light color tokens derived from upstream
/// `gnome-shell-sass/_palette.scss` and `_default-colors.scss`.
class GnomeColors {
  const GnomeColors({
    required this.isDark,
    required this.barBg,
    required this.barFg,
    required this.barHover,
    required this.barActive,
    required this.popoverBg,
    required this.popoverBorder,
    required this.cardBg,
    required this.cardHover,
    required this.submenuBg,
    required this.buttonBg,
    required this.buttonHover,
    required this.accent,
    required this.accentHover,
    required this.onAccent,
    required this.text,
    required this.subtext,
    required this.faint,
    required this.divider,
    required this.sliderTrack,
    required this.danger,
  });

  final bool isDark;
  final Color barBg;
  final Color barFg;
  final Color barHover;
  final Color barActive;
  final Color popoverBg;
  final Color popoverBorder;
  final Color cardBg;
  final Color cardHover;
  final Color submenuBg;
  final Color buttonBg;
  final Color buttonHover;
  final Color accent;
  final Color accentHover;
  final Color onAccent;
  final Color text;
  final Color subtext;
  final Color faint;
  final Color divider;
  final Color sliderTrack;
  final Color danger;

  factory GnomeColors.of(BuildContext context) {
    final dark = context.shellTheme.brightness == Brightness.dark;
    if (dark) {
      return const GnomeColors(
        isDark: true,
        barBg: Color(0xFF000000),
        barFg: Color(0xFFF6F5F4),
        barHover: Color(0x26FFFFFF),
        barActive: Color(0x38FFFFFF),
        popoverBg: Color(0xFF222226),
        popoverBorder: Color(0x24FFFFFF),
        cardBg: Color(0xFF303034),
        cardHover: Color(0xFF3B3B40),
        submenuBg: Color(0xFF1A1A1E),
        buttonBg: Color(0xFF343439),
        buttonHover: Color(0xFF424248),
        accent: Color(0xFF3584E4),
        accentHover: Color(0xFF4A93EA),
        onAccent: Color(0xFFFFFFFF),
        text: Color(0xFFFFFFFF),
        subtext: Color(0xFFC0BFBC),
        faint: Color(0xFF9A9996),
        divider: Color(0x1EFFFFFF),
        sliderTrack: Color(0x30FFFFFF),
        danger: Color(0xFFC01C28),
      );
    }
    return const GnomeColors(
      isDark: false,
      barBg: Color(0xFF000000),
      barFg: Color(0xFFF6F5F4),
      barHover: Color(0x26FFFFFF),
      barActive: Color(0x38FFFFFF),
      popoverBg: Color(0xFFFAFAFB),
      popoverBorder: Color(0x1F000000),
      cardBg: Color(0xFFEBEBED),
      cardHover: Color(0xFFE0E0E4),
      submenuBg: Color(0xFFF0F0F2),
      buttonBg: Color(0xFFE4E4E7),
      buttonHover: Color(0xFFD7D7DC),
      accent: Color(0xFF3584E4),
      accentHover: Color(0xFF2875D6),
      onAccent: Color(0xFFFFFFFF),
      text: Color(0xFF1F1F23),
      subtext: Color(0xFF5E5C64),
      faint: Color(0xFF77767B),
      divider: Color(0x18000000),
      sliderTrack: Color(0x24000000),
      danger: Color(0xFFC01C28),
    );
  }
}

/// Dispatches a Denial shell action envelope from any GNOME surface.
void gnomeDispatch(
  String id, {
  Map<String, Object?> params = const <String, Object?>{},
  int? monitorId,
}) {
  unawaited(
    shellActions.dispatch(
      ShellActionEnvelope(
        id: id,
        params: params,
        target: monitorId == null
            ? null
            : ShellActionTarget(monitorId: monitorId),
      ),
    ),
  );
}

/// Resolves the surface id registered for [slot] in the active manifest.
String? gnomeSurfaceIdForSlot(String slot) {
  final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
  return manifest?.surfaceBySlot(slot)?.id;
}

/// Toggles the declarative surface registered for [slot].
void gnomeToggleSlot(String slot, {int? monitorId}) {
  final sid = gnomeSurfaceIdForSlot(slot);
  if (sid == null || sid.isEmpty) return;
  gnomeDispatch(
    'surface.toggle',
    params: <String, Object?>{'surfaceId': sid},
    monitorId: monitorId,
  );
}

/// Closes the declarative surface registered for [slot].
void gnomeCloseSlot(String slot, {int? monitorId}) {
  final sid = gnomeSurfaceIdForSlot(slot);
  if (sid == null || sid.isEmpty) return;
  gnomeDispatch(
    'surface.close',
    params: <String, Object?>{'surfaceId': sid},
    monitorId: monitorId,
  );
}

/// Formats `HH:mm` clock text.
String gnomeClockText(DateTime now) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(now.hour)}:${two(now.minute)}';
}

const List<String> _kMonthsShort = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Formats the centered GNOME top bar date/clock label (`Dec 22  14:30`).
String gnomeBarDateTime(DateTime now, {required bool zh}) {
  final clock = gnomeClockText(now);
  if (zh) return '${now.month}月${now.day}日  $clock';
  return '${_kMonthsShort[now.month - 1]} ${now.day}  $clock';
}

/// Formats relative notification timestamps (`Now`, `5m`, `3h`, `2d`).
String gnomeRelativeTime(int timeMs, {required bool zh, DateTime? now}) {
  if (timeMs <= 0) return '';
  final stamp = DateTime.fromMillisecondsSinceEpoch(timeMs);
  final diff = (now ?? DateTime.now()).difference(stamp);
  if (diff.inSeconds < 45) return zh ? '刚刚' : 'Now';
  if (diff.inMinutes < 60) return zh ? '${diff.inMinutes} 分钟前' : '${diff.inMinutes}m';
  if (diff.inHours < 24) return zh ? '${diff.inHours} 小时前' : '${diff.inHours}h';
  return zh ? '${diff.inDays} 天前' : '${diff.inDays}d';
}

/// Authentic Adwaita opaque rounded popover card (`radius: 24`, crisp 1px edge).
class GnomePopoverSurface extends StatelessWidget {
  const GnomePopoverSurface({
    required this.colors,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.radius = GnomeMetrics.popoverRadius,
    super.key,
  });

  final GnomeColors colors;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.popoverBg,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: colors.popoverBorder, width: 1.0),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Color(colors.isDark ? 0x7A000000 : 0x26000000),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Circular 36x36 Adwaita icon button (used in Quick Settings header & calendar).
class GnomeCircleIconButton extends StatefulWidget {
  const GnomeCircleIconButton({
    required this.colors,
    required this.icon,
    required this.onTap,
    this.size = GnomeMetrics.circleButtonSize,
    this.iconSize = 16.0,
    this.active = false,
    this.semanticLabel,
    super.key,
  });

  final GnomeColors colors;
  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;
  final bool active;
  final String? semanticLabel;

  @override
  State<GnomeCircleIconButton> createState() => _GnomeCircleIconButtonState();
}

class _GnomeCircleIconButtonState extends State<GnomeCircleIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final bg = widget.active
        ? (_hovered ? c.accentHover : c.accent)
        : (_hovered ? c.buttonHover : c.buttonBg);
    final fg = widget.active ? c.onAccent : c.text;

    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: MouseRegion(
        cursor: widget.onTap == null
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: GnomeMetrics.fast,
            curve: GnomeMetrics.easeOut,
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: BarGlyph(widget.icon, size: widget.iconSize, color: fg),
          ),
        ),
      ),
    );
  }
}

/// Authentic Adwaita pill toggle switch (used for Do Not Disturb in DateMenu).
class GnomeSwitch extends StatelessWidget {
  const GnomeSwitch({
    required this.colors,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final GnomeColors colors;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: AnimatedContainer(
          duration: GnomeMetrics.fast,
          curve: GnomeMetrics.easeOut,
          width: 44,
          height: 24,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: value ? colors.accent : colors.buttonBg,
            borderRadius: BorderRadius.circular(GnomeMetrics.pillRadius),
          ),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 20,
            height: 20,
            decoration: const BoxDecoration(
              color: Color(0xFFFFFFFF),
              shape: BoxShape.circle,
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 3,
                  offset: Offset(0, 1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Authentic Adwaita horizontal slider (`4px` pill track, `16px` crisp white
/// knob with subtle elevation, full drag + click support).
class GnomeSlider extends StatefulWidget {
  const GnomeSlider({
    required this.colors,
    required this.value,
    required this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
    this.enabled = true,
    super.key,
  });

  final GnomeColors colors;
  final double value;
  final ValueChanged<double> onChanged;
  final VoidCallback? onChangeStart;
  final ValueChanged<double>? onChangeEnd;
  final bool enabled;

  @override
  State<GnomeSlider> createState() => _GnomeSliderState();
}

class _GnomeSliderState extends State<GnomeSlider> {
  bool _hovered = false;
  bool _dragging = false;
  double? _localValue;

  double _fractionFor(double dx, double width) {
    if (width <= 0) return 0;
    return (dx / width).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final val = (_localValue ?? widget.value).clamp(0.0, 1.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final knob = GnomeMetrics.sliderThumbSize;
        final usable = (width - knob).clamp(0.0, double.infinity);
        final knobLeft = usable * val;

        return MouseRegion(
          cursor: widget.enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: !widget.enabled
                ? null
                : (d) {
                    final next = _fractionFor(d.localPosition.dx, width);
                    widget.onChangeStart?.call();
                    widget.onChanged(next);
                    widget.onChangeEnd?.call(next);
                  },
            onHorizontalDragStart: !widget.enabled
                ? null
                : (d) {
                    setState(() => _dragging = true);
                    widget.onChangeStart?.call();
                    final next = _fractionFor(d.localPosition.dx, width);
                    setState(() => _localValue = next);
                    widget.onChanged(next);
                  },
            onHorizontalDragUpdate: !widget.enabled
                ? null
                : (d) {
                    final next = _fractionFor(d.localPosition.dx, width);
                    setState(() => _localValue = next);
                    widget.onChanged(next);
                  },
            onHorizontalDragEnd: !widget.enabled
                ? null
                : (_) {
                    final end = _localValue ?? widget.value;
                    setState(() {
                      _dragging = false;
                      _localValue = null;
                    });
                    widget.onChangeEnd?.call(end);
                  },
            child: SizedBox(
              height: 28,
              child: Stack(
                alignment: Alignment.centerLeft,
                children: <Widget>[
                  Container(
                    height: GnomeMetrics.sliderTrackHeight,
                    decoration: BoxDecoration(
                      color: c.sliderTrack,
                      borderRadius: BorderRadius.circular(
                        GnomeMetrics.pillRadius,
                      ),
                    ),
                  ),
                  FractionallySizedBox(
                    widthFactor: val,
                    child: Container(
                      height: GnomeMetrics.sliderTrackHeight,
                      decoration: BoxDecoration(
                        color: widget.enabled ? c.accent : c.faint,
                        borderRadius: BorderRadius.circular(
                          GnomeMetrics.pillRadius,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: knobLeft,
                    child: AnimatedContainer(
                      duration: GnomeMetrics.fast,
                      width: knob,
                      height: knob,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFFFF),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _dragging || _hovered
                              ? c.accent.withValues(alpha: 0.75)
                              : const Color(0x28000000),
                          width: _dragging ? 2.0 : 1.0,
                        ),
                        boxShadow: const <BoxShadow>[
                          BoxShadow(
                            color: Color(0x40000000),
                            blurRadius: 4,
                            offset: Offset(0, 1),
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
