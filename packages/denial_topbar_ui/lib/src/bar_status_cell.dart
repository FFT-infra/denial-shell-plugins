import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/platform.dart' show DenialTextInputState;
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/mic_watch.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_button.dart';
import 'bar_settings.dart';
import 'bar_tokens.dart';
import 'surface/display_brightness_helper.dart';

/// One status item.
///
/// Status area item widths: tray 26, Wi-Fi / bell / volume /
/// Bluetooth 28, Control Centre 38, the clock `implicitWidth + 16`. The glyph
/// inside is 15-16 and the plate is the bar's own `width - 2 x height - 6`
/// wash, so a status item reads exactly like a menu title.
class BarStatusCell extends StatelessWidget {
  const BarStatusCell({
    required this.child,
    required this.ink,
    required this.width,
    this.onTap,
    this.onLongPress,
    this.onSecondaryTapAt,
    this.tooltip,
    this.open = false,
    this.secondaryOpen = false,
    super.key,
  });

  final Widget child;

  /// The bar's ink; the plate lightens under white and darkens under black.
  final Color ink;
  final double width;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final ValueChanged<Offset>? onSecondaryTapAt;
  final String? tooltip;
  final bool open;
  final bool secondaryOpen;

  @override
  Widget build(BuildContext context) {
    return BarButton(
      onTap: onTap,
      onLongPress: onLongPress,
      onSecondaryTapAt: onSecondaryTapAt,
      open: open,
      secondaryOpen: secondaryOpen,
      ink: ink,
      width: width,
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      child: child,
    );
  }
}

/// HyprPanel two-tone split status module:
/// solid vibrant pastel icon cap on the left + dark surface body with live
/// pastel-tinted label on the right.
class HyprSplitBadge extends StatelessWidget {
  const HyprSplitBadge({
    required this.tint,
    required this.icon,
    required this.label,
    required this.onTap,
    required this.tooltip,
    this.onSecondaryTapAt,
    this.open = false,
    this.maxLabelWidth = 72,
    super.key,
  });

  final Color tint;
  final Widget icon;
  final String label;
  final VoidCallback onTap;
  final ValueChanged<Offset>? onSecondaryTapAt;
  final String tooltip;
  final bool open;
  final double maxLabelWidth;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final radius = style.corner(6);
    final bodyBg = open
        ? tint.withValues(alpha: 0.24)
        : theme.colors.surfaceContainerHigh;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Semantics(
        button: true,
        selected: open,
        label: tooltip,
        child: Tooltip(
        message: tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          onSecondaryTapUp: onSecondaryTapAt == null
              ? null
              : (details) => onSecondaryTapAt!(details.globalPosition),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: Container(
              height:
                  (BarCrossExtentScope.maybeOf(context) ?? BarTokens.height) -
                  4,
              decoration: BoxDecoration(
                color: bodyBg,
                borderRadius: BorderRadius.circular(radius),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 24,
                    height: double.infinity,
                    color: tint,
                    alignment: Alignment.center,
                    child: icon,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxLabelWidth),
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BarType.caption.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: tint,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// Draws a per-part pill around a bar module or individual status item.
///
/// - `uniform`: neutral surface pill.
/// - `tinted`: derives distinct module hues rotated around the active look's
///   accent color, adapted to dark/light luminance.
/// - `split`: true two-tone badge with an accent-tinted leading stripe/cap and
///   neutral surface body.
Widget barPartPillBox({
  required BarPartPill pill,
  required ShellThemeData theme,
  required KitStyle style,
  required String id,
  required double bodyHeight,
  required bool horizontal,
  required Widget child,
  bool compact = false,
}) {
  if (pill == BarPartPill.none) return child;
  final dark = theme.brightness == Brightness.dark;
  final base = theme.colors.surfaceContainerHigh;
  final radius = switch (pill) {
    BarPartPill.uniform => style.pill(bodyHeight - 4),
    BarPartPill.tinted => style.corner(9),
    BarPartPill.split => style.corner(8),
    BarPartPill.none => 0.0,
  };
  final tint = switch (pill) {
    BarPartPill.tinted => _paletteModuleTint(
      id,
      style.accent(theme),
      dark,
      hyprpanelPalette: style.chrome.hyprpanelStatusCell,
    ),
    BarPartPill.split => _paletteModuleTint(
      id,
      style.accent(theme),
      dark,
      hyprpanelPalette: style.chrome.hyprpanelStatusCell,
    ),
    _ => null,
  };
  final hPad = compact ? (horizontal ? 3.0 : 1.0) : (horizontal ? 6.0 : 2.0);
  final vPad = compact ? (horizontal ? 0.0 : 2.0) : (horizontal ? 0.0 : 4.0);
  final wideSplit =
      id == 'clock' || id == 'app' || id == 'workspaces' || !compact;
  if (pill == BarPartPill.split && tint != null && wideSplit) {
    final bodyColor = base.withValues(alpha: dark ? 0.94 : 0.96);
    return Padding(
      padding: horizontal
          ? const EdgeInsets.symmetric(vertical: 2)
          : const EdgeInsets.symmetric(horizontal: 2),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: bodyColor,
            borderRadius: BorderRadius.circular(radius),
            border: Border(
              left: BorderSide(width: 3.5, color: tint),
              top: BorderSide(
                width: 0.7,
                color: tint.withValues(alpha: dark ? 0.35 : 0.28),
              ),
              right: BorderSide(
                width: 0.7,
                color: tint.withValues(alpha: dark ? 0.35 : 0.28),
              ),
              bottom: BorderSide(
                width: 0.7,
                color: tint.withValues(alpha: dark ? 0.35 : 0.28),
              ),
            ),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
            child: child,
          ),
        ),
      ),
    );
  }
  final fill = tint == null
      ? base.withValues(alpha: dark ? 0.78 : 0.82)
      : Color.alphaBlend(
          tint.withValues(alpha: dark ? 0.24 : 0.16),
          base,
        ).withValues(alpha: dark ? 0.88 : 0.92);
  return Padding(
    padding: horizontal
        ? const EdgeInsets.symmetric(vertical: 2)
        : const EdgeInsets.symmetric(horizontal: 2),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          width: 0.7,
          color: tint == null
              ? theme.colors.hairline.withValues(alpha: dark ? 0.55 : 0.42)
              : tint.withValues(alpha: dark ? 0.42 : 0.34),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
        child: child,
      ),
    ),
  );
}

Color _paletteModuleTint(
  String id,
  Color accent,
  bool dark, {
  bool hyprpanelPalette = false,
}) {
  if (hyprpanelPalette) {
    // Exact Catppuccin Mocha / Latte module hues from
    // Catppuccin Mocha / Latte pastel module tokens.
    return switch (id) {
      'system' => dark ? const Color(0xfff9e2af) : const Color(0xffdf8e1d),
      'workspaces' => dark ? const Color(0xffcba6f7) : const Color(0xff8839ef),
      'app' || 'clock' => dark ? const Color(0xfff5c2e7) : const Color(0xffea76cb),
      'wifi' => dark ? const Color(0xffcba6f7) : const Color(0xff8839ef),
      'bluetooth' => dark ? const Color(0xff89dceb) : const Color(0xff04a5e5),
      'volume' => dark ? const Color(0xfff38ba8) : const Color(0xffd20f39),
      'battery' => dark ? const Color(0xfff9e2af) : const Color(0xffdf8e1d),
      'notifications' => dark ? const Color(0xffb4befe) : const Color(0xff7287fd),
      'controlcenter' => dark ? const Color(0xfffab387) : const Color(0xfffe640b),
      'search' => dark ? const Color(0xff94e2d5) : const Color(0xff179299),
      'tray' => dark ? const Color(0xff89b4fa) : const Color(0xff1e66f5),
      _ => dark ? const Color(0xffcba6f7) : const Color(0xff8839ef),
    };
  }
  const offsets = <String, double>{
    'system': 0,
    'workspaces': 28,
    'app': 64,
    'clock': 110,
    'wifi': 168,
    'bluetooth': 205,
    'volume': 248,
    'battery': 132,
    'notifications': 315,
    'controlcenter': 280,
    'tray': 45,
    'keyboard': 190,
    'clipboard': 85,
  };
  final shift = offsets[id] ?? ((id.hashCode.abs() % 6) * 58.0);
  final hsl = HSLColor.fromColor(accent);
  final hue = (hsl.hue + shift) % 360.0;
  final sat = hsl.saturation.clamp(0.45, 0.78).toDouble();
  final light = dark ? 0.68 : 0.44;
  return HSLColor.fromAHSL(1.0, hue, sat, light).toColor();
}

/// Wraps an optional numeric/text readout beside a bar widget's icon: when
/// [peek] is `false`, renders [readout] directly; when [peek] is `true`,
/// collapses [readout] at rest and glides it open smoothly on pointer hover.
class BarPeekPill extends StatefulWidget {
  const BarPeekPill({
    required this.peek,
    required this.icon,
    required this.readout,
    this.open = false,
    this.gap = 4,
    super.key,
  });

  final bool peek;
  final bool open;
  final double gap;
  final Widget icon;
  final Widget? readout;

  @override
  State<BarPeekPill> createState() => _BarPeekPillState();
}

class _BarPeekPillState extends State<BarPeekPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final readout = widget.readout;
    if (readout == null) return widget.icon;
    if (!widget.peek) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          widget.icon,
          SizedBox(width: widget.gap),
          readout,
        ],
      );
    }
    final show = _hovered || widget.open;
    final dur = KitMotion.duration(context, KitMotion.enter);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          widget.icon,
          ClipRect(
            child: AnimatedSize(
              duration: dur,
              curve: KitMotion.outCubic,
              alignment: Alignment.centerLeft,
              child: AnimatedOpacity(
                duration: dur,
                curve: KitMotion.outCubic,
                opacity: show ? 1.0 : 0.0,
                child: show
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          SizedBox(width: widget.gap),
                          readout,
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Active microphone consumer labels observed across bar status cells.
final barMicUsersProvider = Provider.autoDispose<List<String>>((ref) {
  void changed() => ref.invalidateSelf();
  micWatch.addListener(changed);
  ref.onDispose(() => micWatch.removeListener(changed));
  return micWatch.value;
});

/// Live text input / IME status stream watched by the keyboard layout badge.
final barTextInputActiveProvider =
    StreamProvider.autoDispose<DenialTextInputState>(
      (ref) => ref.watch(denialBridgeProvider).textInputStates,
    );

/// Formats a compact uppercase keyboard / IME badge code for the menu bar.
String barKeyboardLayoutBadge(
  String layout,
  DenialTextInputState? textInput,
) {
  final clean = layout.trim();
  if (clean.isEmpty) return textInput?.inputMethod == true ? 'IME' : 'KB';
  final short = clean.length <= 3 ? clean : clean.substring(0, 2);
  return short.toUpperCase();
}

/// Steps display brightness by [delta] on [monitorId] (or main output).
void stepPrimaryDisplayBrightness(
  WidgetRef ref,
  double delta, {
  int? monitorId,
}) {
  final layout = ref.read(displayLayoutProvider);
  if (layout == null) return;
  var output = layout.mainOutput;
  if (monitorId != null) {
    for (final candidate in layout.outputs) {
      if (candidate.monitorId == monitorId) {
        output = candidate;
        break;
      }
    }
  }
  if (output == null) return;
  final eff = readEffectiveDisplayBrightness(ref, output);
  final current = eff.level;
  if (current == null) return;
  final next = (current + delta).clamp(0.05, 1.0).toDouble();
  eff.setLevel(next);
  eff.commitLevel(next);
}

/// Wraps one status cell in [barPartPillBox] when per-part pills are active.
Widget wrapBarStatusCell({
  required String id,
  required BarPartPill pill,
  required ShellThemeData theme,
  required KitStyle style,
  required bool horizontal,
  required Widget child,
  double bodyHeight = BarTokens.height,
}) {
  if (pill == BarPartPill.none) return child;
  // HyprPanel split status modules already render their own two-tone pastel
  // icon cap + live text badge (`HyprSplitBadge`).
  if (pill == BarPartPill.split &&
      horizontal &&
      (id == 'wifi' || id == 'bluetooth' || id == 'volume' || id == 'battery')) {
    return child;
  }
  return barPartPillBox(
    pill: pill,
    theme: theme,
    style: style,
    id: id,
    bodyHeight: bodyHeight,
    horizontal: horizontal,
    compact: true,
    child: child,
  );
}
