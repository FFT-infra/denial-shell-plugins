/// Pure-Dart visual and interaction specification for Persona-adaptive
/// `ShellWindowFrame` window chrome (`macOS` traffic lights, `Windows 11`
/// Fluent caption bar, and `Omarchy` sharp monochrome tiling frame).
///
/// Kept strictly free of Flutter imports so unit tests execute under `dart`.
library;

import 'kit_panel_style.dart' show KitShellArchetype;

/// Structural chrome style rendered by `ShellPersonaWindowFrame`.
enum KitWindowFrameStyle {
  /// macOS traffic-light buttons on the left with centered window title.
  macos,

  /// Windows 11 Fluent bar with left icon/title and right minimize/max/close.
  windows,

  /// Omarchy sharp high-contrast monochrome bar with active accent border.
  omarchy,
}

/// Maps [KitShellArchetype] to its canonical window frame style without
/// string-branching on preset IDs.
KitWindowFrameStyle resolveKitWindowFrameStyle(KitShellArchetype archetype) =>
    switch (archetype) {
      KitShellArchetype.macos ||
      KitShellArchetype.denial ||
      KitShellArchetype.cutefish => KitWindowFrameStyle.macos,
      KitShellArchetype.windows ||
      KitShellArchetype.plasma => KitWindowFrameStyle.windows,
      KitShellArchetype.omarchy ||
      KitShellArchetype.hyprpanel ||
      KitShellArchetype.caelestia ||
      KitShellArchetype.noctalia ||
      KitShellArchetype.axshell ||
      KitShellArchetype.clavis ||
      KitShellArchetype.dms ||
      KitShellArchetype.material ||
      KitShellArchetype.gnome ||
      KitShellArchetype.cosmic => KitWindowFrameStyle.omarchy,
    };

/// Pure-Dart ARGB color palette for one window frame state.
class KitWindowFramePalette {
  const KitWindowFramePalette({
    required this.barArgb,
    required this.borderArgb,
    required this.textArgb,
    required this.buttonHoverArgb,
    required this.closeHoverBgArgb,
    required this.closeHoverFgArgb,
    required this.trafficCloseArgb,
    required this.trafficMinimizeArgb,
    required this.trafficZoomArgb,
    required this.trafficGlyphArgb,
  });

  final int barArgb;
  final int borderArgb;
  final int textArgb;
  final int buttonHoverArgb;
  final int closeHoverBgArgb;
  final int closeHoverFgArgb;
  final int trafficCloseArgb;
  final int trafficMinimizeArgb;
  final int trafficZoomArgb;
  final int trafficGlyphArgb;

  static KitWindowFramePalette resolve({
    required KitWindowFrameStyle style,
    required bool dark,
    required bool active,
    required int accentArgb,
  }) {
    final inactiveDisc = dark ? 0xFF4A4D55 : 0xFFC7C7CC;
    final trafficClose = active ? 0xFFFF5F57 : inactiveDisc;
    final trafficMin = active ? 0xFFFEBC2E : inactiveDisc;
    final trafficZoom = active ? 0xFF28C840 : inactiveDisc;

    return switch (style) {
      KitWindowFrameStyle.macos => KitWindowFramePalette(
        barArgb: dark
            ? (active ? 0xF226282E : 0xEB1D1F24)
            : (active ? 0xF5ECEEF2 : 0xF0E2E4E9),
        borderArgb: dark
            ? (active ? 0x38FFFFFF : 0x1EFFFFFF)
            : (active ? 0x26000000 : 0x16000000),
        textArgb: dark
            ? (active ? 0xEBFFFFFF : 0x7AFFFFFF)
            : (active ? 0xE6141518 : 0x70141518),
        buttonHoverArgb: dark ? 0x1AFFFFFF : 0x12000000,
        closeHoverBgArgb: 0xFFFF5F57,
        closeHoverFgArgb: 0xFF4D0000,
        trafficCloseArgb: trafficClose,
        trafficMinimizeArgb: trafficMin,
        trafficZoomArgb: trafficZoom,
        trafficGlyphArgb: active ? 0xB8000000 : 0x66000000,
      ),
      KitWindowFrameStyle.windows => KitWindowFramePalette(
        barArgb: dark
            ? (active ? 0xFF202226 : 0xFF1A1B1E)
            : (active ? 0xFFF3F4F6 : 0xFFE9EBEF),
        borderArgb: dark
            ? (active ? 0x42FFFFFF : 0x22FFFFFF)
            : (active ? 0x2E000000 : 0x18000000),
        textArgb: dark
            ? (active ? 0xF2FFFFFF : 0x85FFFFFF)
            : (active ? 0xE6111214 : 0x7A111214),
        buttonHoverArgb: dark ? 0x1CFFFFFF : 0x14000000,
        closeHoverBgArgb: 0xFFC42B1C,
        closeHoverFgArgb: 0xFFFFFFFF,
        trafficCloseArgb: trafficClose,
        trafficMinimizeArgb: trafficMin,
        trafficZoomArgb: trafficZoom,
        trafficGlyphArgb: 0xB8000000,
      ),
      KitWindowFrameStyle.omarchy => KitWindowFramePalette(
        barArgb: dark
            ? (active ? 0xFF14161B : 0xFF0E1014)
            : (active ? 0xFFF5F6F8 : 0xFFE7E9EE),
        borderArgb: active
            ? (0xFF000000 | (accentArgb & 0x00FFFFFF))
            : (dark ? 0x33FFFFFF : 0x24000000),
        textArgb: dark
            ? (active ? 0xF5FFFFFF : 0x6EFFFFFF)
            : (active ? 0xEB101216 : 0x6E101216),
        buttonHoverArgb: dark ? 0x22FFFFFF : 0x18000000,
        closeHoverBgArgb: 0xFFD9383A,
        closeHoverFgArgb: 0xFFFFFFFF,
        trafficCloseArgb: trafficClose,
        trafficMinimizeArgb: trafficMin,
        trafficZoomArgb: trafficZoom,
        trafficGlyphArgb: 0xB8000000,
      ),
    };
  }
}

/// Pure-Dart double-click detector for compositor-driven titlebar drag starts.
///
/// Because `beginWindowMove` must start on pointer-down, double-click detection
/// matches two presses close in time ([interval]) and distance ([slop]).
final class KitDoubleClickTracker {
  KitDoubleClickTracker({
    this.interval = const Duration(milliseconds: 400),
    this.slop = 6.0,
  });

  final Duration interval;
  final double slop;

  Duration? _lastTime;
  double _lastX = 0.0;
  double _lastY = 0.0;

  bool press(Duration time, double x, double y) {
    final lastTime = _lastTime;
    if (lastTime != null &&
        time >= lastTime &&
        time - lastTime <= interval &&
        (x - _lastX).abs() <= slop &&
        (y - _lastY).abs() <= slop) {
      _lastTime = null;
      return true;
    }
    _lastTime = time;
    _lastX = x;
    _lastY = y;
    return false;
  }

  void reset() {
    _lastTime = null;
  }
}
