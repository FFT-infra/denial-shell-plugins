import 'package:flutter/widgets.dart';

import 'bar_button.dart';
import 'bar_tokens.dart';
import 'package:denial_design/kit_typography.dart';

/// A menu bar title.
///
/// Menu bar title box metrics: every title box is `tl.implicitWidth + 20` wide and
/// 28 high, with the text centred; the active app's title is DemiBold at 14
/// and the rest are regular at 14. `BarButton` draws the `width - 2` ×
/// `height - 6` hover plate inside that box.
class BarTitle extends StatelessWidget {
  const BarTitle({
    required this.label,
    required this.ink,
    this.bold = false,
    this.icon,
    this.maxWidth,
    this.onTap,
    this.open = false,
    super.key,
  });

  /// Stands in for the label on a vertical bar, which has no room for text.
  final Widget? icon;
  final String label;
  final Color ink;
  final bool bold;
  final double? maxWidth;
  final VoidCallback? onTap;
  final bool open;

  @override
  Widget build(BuildContext context) {
    final icon = this.icon;
    if (icon != null) {
      return BarButton(
        onTap: onTap,
        open: open,
        ink: ink,
        width: 30,
        height: 30,
        padding: EdgeInsets.zero,
        child: SizedBox.square(dimension: 18, child: icon),
      );
    }
    final text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: (bold ? BarType.appName : BarType.item).copyWith(color: ink),
    );
    return BarButton(
      onTap: onTap,
      open: open,
      ink: ink,
      child: maxWidth != null
          ? ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth!),
              child: text,
            )
          : text,
    );
  }
}

/// The clock at the trailing edge.
///
/// Clock text format: `ddd d MMM` then two spaces then the time, in 14 pt
/// DemiBold with `letterSpacing: 0.1`. The box is `implicitWidth + 16`.
class BarClock extends StatelessWidget {
  const BarClock({
    required this.time,
    required this.date,
    required this.showDate,
    required this.ink,
    this.vertical = false,
    this.crossExtent = BarTokens.height,
    this.onTap,
    this.onSecondaryTapAt,
    this.open = false,
    this.secondaryOpen = false,
    super.key,
  });

  final bool vertical;
  final double crossExtent;
  final String time;
  final String date;
  final bool showDate;
  final Color ink;
  final VoidCallback? onTap;
  final ValueChanged<Offset>? onSecondaryTapAt;
  final bool open;
  final bool secondaryOpen;

  @override
  Widget build(BuildContext context) {
    final style = BarType.clock.copyWith(color: ink);
    if (vertical) {
      final parts = RegExp(r'(\d{1,2})\D(\d{2})').firstMatch(time);
      final compactRail = crossExtent <= 30;
      return BarButton(
        onTap: onTap,
        onSecondaryTapAt: onSecondaryTapAt,
        open: open,
        secondaryOpen: secondaryOpen,
        ink: ink,
        width: crossExtent,
        height: compactRail ? 52 : 42,
        padding: EdgeInsets.zero,
        child: Text(
          parts == null
              ? time
              : compactRail
              ? '${parts[1]}\n—\n${parts[2]}'
              : '${parts[1]}\n${parts[2]}',
          textAlign: TextAlign.center,
          maxLines: compactRail ? 3 : 2,
          style: style.copyWith(
            fontSize: compactRail ? 11.5 : 12.5,
            height: compactRail ? 1.05 : 1.15,
          ),
        ),
      );
    }
    return BarButton(
      onTap: onTap,
      onSecondaryTapAt: onSecondaryTapAt,
      open: open,
      secondaryOpen: secondaryOpen,
      ink: ink,
      padding: const EdgeInsets.symmetric(horizontal: BarTokens.clockPadding),
      child: Text(
        showDate && date.isNotEmpty ? '$date  $time' : time,
        maxLines: 1,
        style: style,
      ),
    );
  }
}
