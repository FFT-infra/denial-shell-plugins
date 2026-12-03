import 'dart:ui' show Color, Rect;

import 'kit_bar_backdrop.dart';

/// WCAG-based contrast, tint-shading, and subpixel-parity layout helpers for
/// Control Centre tiles and glass popovers.
abstract final class KitPanelContrast {
  /// Whether [background] is dark enough that white ink achieves at least 3:1
  /// WCAG contrast.
  static bool isDark(Color background) => KitBarBackdrop.prefersWhite(
    KitBarBackdrop.relativeLuminance(
      background.r * 255,
      background.g * 255,
      background.b * 255,
    ),
  );

  /// Pure white or black ink at [alpha] chosen for legibility on [background].
  static Color on(Color background, [double alpha = 1.0]) =>
      (isDark(background) ? const Color(0xffffffff) : const Color(0xff000000))
          .withValues(alpha: alpha.clamp(0.0, 1.0));

  /// Shifts [base] toward white (on dark colours) or black (on light colours)
  /// by [amount] in `0..1`, preserving [base]'s alpha.
  static Color shade(Color base, double amount) {
    final t = amount.clamp(0.0, 1.0);
    final target = isDark(base) ? 1.0 : 0.0;
    double mix(double c) => (c + (target - c) * t).clamp(0.0, 1.0);
    return Color.from(
      alpha: base.a,
      red: mix(base.r),
      green: mix(base.g),
      blue: mix(base.b),
    );
  }

  /// Snaps a square icon plate inside [slot] so the pixel parity between the
  /// plate and [glyph] is even at device [scale], preventing half-pixel icon
  /// blur on fractional/HiDPI displays.
  static Rect parityPlate(Rect slot, double glyph, double scale) {
    if (scale <= 0) return slot;
    final slotPixels = (slot.width * scale).round();
    final glyphPixels = (glyph * scale).round();
    final pixels = slotPixels - ((slotPixels - glyphPixels).abs() % 2);
    final size = pixels / scale;
    return Rect.fromLTWH(
      slot.left + (slot.width - size) / 2,
      slot.top + (slot.height - size) / 2,
      size,
      size,
    );
  }
}
