/// Pure-Dart pointer-travel gate for the Alt-Tab window switcher.
///
/// Absorbed from the `switcher` branch (`268352e`): when the switcher opens
/// directly under a resting cursor, hover events must not snatch keyboard
/// selection until the pointer has actually moved past [threshold] logical
/// pixels from where it was first observed.
library;

class SwitcherHoverGate {
  SwitcherHoverGate({this.threshold = 3.0});

  final double threshold;
  double? _originX;
  double? _originY;
  bool _armed = false;

  bool get isArmed => _armed;

  /// Resets the gate when the switcher opens, closes, or receives keyboard
  /// navigation.
  void reset() {
    _originX = null;
    _originY = null;
    _armed = false;
  }

  /// Records a pointer observation at ([x], [y]) and returns `true` once the
  /// pointer has moved further than [threshold] along either axis.
  bool allowSelect(double x, double y) {
    if (_armed) return true;
    final ox = _originX;
    final oy = _originY;
    if (ox == null || oy == null) {
      _originX = x;
      _originY = y;
      return false;
    }
    if ((x - ox).abs() > threshold || (y - oy).abs() > threshold) {
      _armed = true;
      return true;
    }
    return false;
  }
}
