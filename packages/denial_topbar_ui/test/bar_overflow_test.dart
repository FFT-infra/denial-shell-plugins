import 'package:denial_topbar_ui/src/bar_overflow.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('Assertion failed: $message');
}

bool _listEq(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

void main() {
  // 1. Empty and non-finite inputs.
  final empty = computeBarOverflow(
    itemWidths: const <double>[],
    availableWidth: 200,
  );
  _expect(empty.visible.isEmpty && !empty.hasOverflow, 'empty produces none');

  final infinite = computeBarOverflow(
    itemWidths: const <double>[60, 80],
    availableWidth: double.infinity,
  );
  _expect(
    _listEq(infinite.visible, <int>[0, 1]) && !infinite.hasOverflow,
    'infinite width never overflows',
  );

  // 2. Everything fits cleanly.
  final fits = computeBarOverflow(
    itemWidths: const <double>[40, 50, 60],
    availableWidth: 150,
  );
  _expect(
    _listEq(fits.visible, <int>[0, 1, 2]) && !fits.hasOverflow,
    'exact fit has zero overflow',
  );

  // 3. Leading half keeps leftmost items and overflows inner-right items.
  final leading = computeBarOverflow(
    itemWidths: const <double>[50, 60, 70, 40],
    availableWidth: 150,
    buttonWidth: 30,
    keepTrailing: false,
  );
  // Budget = 120 -> 50 + 60 = 110 fits; +70 = 180 overflows; 40 stays overflowed
  // to preserve inner order.
  _expect(
    _listEq(leading.visible, <int>[0, 1]) &&
        _listEq(leading.overflow, <int>[2, 3]),
    'leading overflow keeps leftmost contiguous prefix',
  );

  // 4. Trailing half keeps rightmost items and preserves overflow order.
  final trailing = computeBarOverflow(
    itemWidths: const <double>[40, 70, 60, 50],
    availableWidth: 150,
    buttonWidth: 30,
    keepTrailing: true,
  );
  // Budget = 120 -> from right: 50 + 60 = 110 fits; 70 overflows -> [0, 1].
  _expect(
    _listEq(trailing.visible, <int>[2, 3]) &&
        _listEq(trailing.overflow, <int>[0, 1]),
    'trailing overflow keeps rightmost suffix and preserves order',
  );

  // 5. Extreme narrow width always retains at least 1 item inline.
  final tinyLead = computeBarOverflow(
    itemWidths: const <double>[120, 40],
    availableWidth: 50,
    keepTrailing: false,
  );
  _expect(
    _listEq(tinyLead.visible, <int>[0]) &&
        _listEq(tinyLead.overflow, <int>[1]),
    'extreme narrow leading keeps index 0',
  );

  final tinyTrail = computeBarOverflow(
    itemWidths: const <double>[40, 120],
    availableWidth: 50,
    keepTrailing: true,
  );
  _expect(
    _listEq(tinyTrail.visible, <int>[1]) &&
        _listEq(tinyTrail.overflow, <int>[0]),
    'extreme narrow trailing keeps last index',
  );
}
