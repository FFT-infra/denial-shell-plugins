import 'dart:math' as math;

import 'dock_settings.dart' show DockPosition;

/// Classified swipe direction relative to the Dock's attached screen edge.
enum DockSwipeDirection { none, inward, outward }

/// Pure-Dart geometry and threshold rules for tablet/touchscreen interactions.
/// Kept free of `dart:ui` and Flutter so it runs under plain `dart`.
abstract final class DockTouchMath {
  /// Distance moved away from the Dock's attached screen edge (positive =
  /// into the desktop/screen interior, negative = back toward the edge).
  static double inwardDelta(
    DockPosition position, {
    required double dx,
    required double dy,
  }) => switch (position) {
    DockPosition.bottom => -dy,
    DockPosition.top => dy,
    DockPosition.left => dx,
    DockPosition.right => -dx,
  };

  /// Classifies a pointer drag starting on the Dock edge or Dock capsule as an
  /// [DockSwipeDirection.inward] reveal, [DockSwipeDirection.outward] dismiss,
  /// or [DockSwipeDirection.none] (e.g. too short or primarily horizontal scrub).
  static DockSwipeDirection classifyEdgeSwipe(
    DockPosition position, {
    required double dx,
    required double dy,
    double threshold = 28.0,
  }) {
    if (!dx.isFinite || !dy.isFinite || !threshold.isFinite || threshold <= 0) {
      return DockSwipeDirection.none;
    }
    final inward = inwardDelta(position, dx: dx, dy: dy);
    final along = position.isVertical ? dy.abs() : dx.abs();
    if (inward.abs() < threshold) return DockSwipeDirection.none;
    // Require the cross-axis component to clearly dominate along-axis scrubbing.
    if (inward.abs() <= along * 1.15) return DockSwipeDirection.none;
    return inward > 0 ? DockSwipeDirection.inward : DockSwipeDirection.outward;
  }

  /// Whether a touch gesture starting on an app icon is an intentional inward
  /// swipe (e.g. swipe up from a bottom Dock).
  static bool isInwardIconSwipe(
    DockPosition position, {
    required double dx,
    required double dy,
    double threshold = 28.0,
  }) =>
      classifyEdgeSwipe(position, dx: dx, dy: dy, threshold: threshold) ==
      DockSwipeDirection.inward;

  /// Extra offset clearing the floating name bubble away from a fingertip while
  /// scrubbing along the Dock with a touch pointer.
  static double labelClearOffset({
    required bool touchActive,
    required double iconSize,
  }) => touchActive ? math.max(28.0, iconSize * 0.55) : 0.0;
}
