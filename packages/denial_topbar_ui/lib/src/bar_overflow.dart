import 'dart:math' as math;

/// Result of partitioning bar zone items into inline slots and an overflow tray.
class BarOverflowLayout {
  const BarOverflowLayout({
    required this.visible,
    required this.overflow,
  });

  final List<int> visible;
  final List<int> overflow;

  bool get hasOverflow => overflow.isNotEmpty;
}

/// Computes which items of a horizontal bar half fit inside [availableWidth] and
/// which spill into a `+N` overflow popover.
///
/// When [keepTrailing] is `false` (leading half), leftmost items stay inline
/// and inner-right items overflow. When [keepTrailing] is `true` (trailing
/// half), rightmost items (e.g. Clock / Control Centre) stay pinned inline and
/// inner-left items overflow in their original order. At least one item is
/// always kept inline when [itemWidths] is non-empty.
BarOverflowLayout computeBarOverflow({
  required List<double> itemWidths,
  required double availableWidth,
  double buttonWidth = 30.0,
  bool keepTrailing = false,
}) {
  final n = itemWidths.length;
  if (n == 0) {
    return const BarOverflowLayout(visible: <int>[], overflow: <int>[]);
  }
  if (!availableWidth.isFinite || availableWidth <= 0) {
    return BarOverflowLayout(
      visible: List<int>.generate(n, (i) => i),
      overflow: const <int>[],
    );
  }
  var total = 0.0;
  for (final w in itemWidths) {
    total += math.max(0.0, w);
  }
  if (total <= availableWidth + 0.5) {
    return BarOverflowLayout(
      visible: List<int>.generate(n, (i) => i),
      overflow: const <int>[],
    );
  }

  final budget = math.max(0.0, availableWidth - math.max(0.0, buttonWidth));
  if (!keepTrailing) {
    final visible = <int>[];
    final overflow = <int>[];
    var used = 0.0;
    for (var i = 0; i < n; i++) {
      final w = math.max(0.0, itemWidths[i]);
      if (visible.isEmpty || (overflow.isEmpty && used + w <= budget + 0.5)) {
        visible.add(i);
        used += w;
      } else {
        overflow.add(i);
      }
    }
    return BarOverflowLayout(visible: visible, overflow: overflow);
  }

  final keptReversed = <int>[];
  final overflowReversed = <int>[];
  var used = 0.0;
  for (var i = n - 1; i >= 0; i--) {
    final w = math.max(0.0, itemWidths[i]);
    if (keptReversed.isEmpty ||
        (overflowReversed.isEmpty && used + w <= budget + 0.5)) {
      keptReversed.add(i);
      used += w;
    } else {
      overflowReversed.add(i);
    }
  }
  return BarOverflowLayout(
    visible: keptReversed.reversed.toList(),
    overflow: overflowReversed.reversed.toList(),
  );
}
