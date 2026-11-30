/// Where the cards of a stacked folder icon sit, in fractions of the tile.
///
/// Measured 1:1 from macOS Tahoe 2× Retina Dock stack icons (`54pt` slot):
/// - Cards stay crisp and upright (`angle = 0`, `dx = 0`), centred horizontally.
/// - Each card is centred on a rising spine (`stepY = 0.125`, ~6.8pt per layer)
///   rather than bottom-aligned, so landscape cards behind a portrait front card
///   peek out symmetrically on left and right in the upper-middle band, while
///   portrait cards step ~4pt higher at the top edge per layer.
/// - Full-presence front card (`frontEdge = 1.04`) slightly crests the Dock's
///   top rim on tall portrait items, receding cleanly (`1.04 -> 0.94 -> 0.84`).
abstract final class DockPile {
  /// Cards in the icon, the newest in front.
  static const int count = 3;

  /// Horizontal drift per layer (zero for macOS's centred upright stack).
  static const double stepX = 0.0;

  /// Vertical rise of card centres per deeper layer (~6.8pt on a 54pt slot).
  static const double stepY = 0.125;

  /// Rotation per layer (zero so every thumbnail stays crisp and upright).
  static const double stepAngle = 0.0;

  /// Scale reduction per deeper card (`1.00 -> 0.905 -> 0.81`).
  static const double stepScale = 0.095;

  /// Longest-edge multiplier of the front card relative to the Dock icon size.
  static const double frontEdge = 1.04;

  /// Offset of card [index] (0 = front) from the stack spine origin.
  static ({double dx, double dy}) offset(int index) =>
      (dx: -stepX * index, dy: -stepY * index);

  /// Turn of card [index], in radians.
  static double angle(int index) => -stepAngle * index;

  /// Edge length of card [index] relative to the front card.
  static double scale(int index) => 1 - stepScale * index;

  /// Longest edge of card [index] as a fraction of the tile, which is also the
  /// size the fan row of that file starts from.
  static double edge(int index) => frontEdge * scale(index);
}
