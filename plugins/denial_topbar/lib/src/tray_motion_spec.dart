import 'bar_settings.dart';

/// Pure-Dart entrance/exit motion specification for a tray overflow or search
/// panel, mapped from [BarTrayFold] and accessibility reduce-motion state.
class TrayPanelMotionSpec {
  const TrayPanelMotionSpec({
    required this.fadeOnly,
    required this.beadX,
    required this.beadY,
    required this.openMs,
    required this.closeMs,
    required this.settleDrop,
  });

  final bool fadeOnly;
  final double? beadX;
  final double? beadY;
  final int openMs;
  final int closeMs;
  final double settleDrop;
}

const TrayPanelMotionSpec _kReducedMotionSpec = TrayPanelMotionSpec(
  fadeOnly: true,
  beadX: null,
  beadY: null,
  openMs: 0,
  closeMs: 120,
  settleDrop: 0.0,
);

/// Returns the panel entrance/exit motion configuration for [fold].
TrayPanelMotionSpec trayPanelMotionFor(
  BarTrayFold fold, {
  bool reduced = false,
}) {
  if (reduced) return _kReducedMotionSpec;
  return switch (fold) {
    BarTrayFold.floatingBar => const TrayPanelMotionSpec(
      fadeOnly: false,
      beadX: 0.84,
      beadY: 0.78,
      openMs: 220,
      closeMs: 165,
      settleDrop: 6.0,
    ),
    BarTrayFold.popover => const TrayPanelMotionSpec(
      fadeOnly: false,
      beadX: 0.90,
      beadY: 0.84,
      openMs: 210,
      closeMs: 155,
      settleDrop: 8.0,
    ),
    BarTrayFold.labeledDrawer => const TrayPanelMotionSpec(
      fadeOnly: false,
      beadX: 0.95,
      beadY: 0.90,
      openMs: 225,
      closeMs: 165,
      settleDrop: 10.0,
    ),
    BarTrayFold.inline ||
    BarTrayFold.hover ||
    BarTrayFold.controlCenter => const TrayPanelMotionSpec(
      fadeOnly: false,
      beadX: 0.92,
      beadY: 0.88,
      openMs: 200,
      closeMs: 150,
      settleDrop: 6.0,
    ),
  };
}

/// Returns the Spotlight-like panel entrance/exit motion specification for
/// [TraySearchPanel].
TrayPanelMotionSpec traySearchMotion({bool reduced = false}) {
  if (reduced) return _kReducedMotionSpec;
  return const TrayPanelMotionSpec(
    fadeOnly: false,
    beadX: 0.94,
    beadY: 0.92,
    openMs: 190,
    closeMs: 145,
    settleDrop: 6.0,
  );
}
