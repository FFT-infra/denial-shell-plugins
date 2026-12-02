import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_shell_kit/kit_color_math.dart';
import 'package:denial_shell_kit/kit_motion.dart';
import 'package:denial_shell_kit/kit_palette.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:flutter/material.dart';

import 'dock_settings.dart' show DockIconMode;

/// The tinted mode's colour: a stored `#rrggbb`, or the shell accent when the
/// setting is empty.
Color dockTintColor(String? stored, Color accent) {
  final value = stored != null && stored.startsWith('#')
      ? kitParseRgb(stored)
      : null;
  return value == null ? accent : Color(0xFF000000 | value);
}

/// Records the pointer position when a Dock context-menu scrim dismisses, so
/// [DockContainer] can keep magnification active if the pointer is still inside
/// the Dock capsule instead of briefly collapsing to zero.
abstract final class DockOverlayDismissTracker {
  static Offset? _position;
  static DateTime? _recordedAt;

  static void record(Offset globalPosition) {
    _position = globalPosition;
    _recordedAt = DateTime.now();
  }

  static Offset? takeRecent() {
    final pos = _position;
    final at = _recordedAt;
    _position = null;
    _recordedAt = null;
    if (pos == null || at == null) return null;
    if (DateTime.now().difference(at) > const Duration(milliseconds: 120)) {
      return null;
    }
    return pos;
  }
}

/// Propagates the active Dock icon appearance ([DockIconMode], strength, and
/// tint colour) so system items (Launcher, Folders, Files, Trash) stay visually
/// cohesive with application icons without threading parameters through every
/// slot widget.
class DockIconStyleScope extends InheritedWidget {
  const DockIconStyleScope({
    required this.mode,
    required this.opacity,
    required this.accent,
    required super.child,
    super.key,
  });

  final DockIconMode mode;
  final double opacity;
  final Color accent;

  static DockIconStyleScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DockIconStyleScope>();

  @override
  bool updateShouldNotify(DockIconStyleScope oldWidget) =>
      mode != oldWidget.mode ||
      opacity != oldWidget.opacity ||
      accent != oldWidget.accent;
}

/// Paints a host-provided application icon in the configured mode. The host
/// owns the texture; this only filters what it draws.
class DockIcon extends StatelessWidget {
  const DockIcon({
    required this.mode,
    required this.child,
    this.opacity = 1.0,
    this.accent = const Color(0xFF000000),
    super.key,
  });

  /// Wraps [child] in [DockIcon] using the nearest [DockIconStyleScope] when a
  /// non-color icon mode is active; returns [child] untouched in `color` mode.
  static Widget maybeWrap(BuildContext context, Widget child) {
    final scope = DockIconStyleScope.maybeOf(context);
    if (scope == null || scope.mode == DockIconMode.color) return child;
    return DockIcon(
      mode: scope.mode,
      opacity: scope.opacity,
      accent: scope.accent,
      child: child,
    );
  }

  final DockIconMode mode;
  final Widget child;

  /// Strength of the filtered modes; colour icons stay opaque, as in the
  /// reference dock.
  final double opacity;

  /// Colour the tinted mode multiplies through the icon's luminance.
  final Color accent;

  @override
  Widget build(BuildContext context) {
    if (mode == DockIconMode.color) return child;
    if (mode == DockIconMode.glass) {
      final dark = context.shellTheme.brightness == Brightness.dark;
      final glassOpacity = (opacity * (dark ? 0.74 : 0.78))
          .clamp(0.12, 1.0)
          .toDouble();
      // Alpha-masked Liquid Glass transform: keeps each icon's own silhouette
      // (round or squircle, no artificial box-in-a-box frame) while tinting
      // into translucent frosted crystal with a subtle diagonal specular sheen.
      return Opacity(
        opacity: glassOpacity,
        child: ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            stops: const <double>[0.0, 0.38, 0.74, 1.0],
            colors: dark
                ? const <Color>[
                    Color(0x54ffffff),
                    Color(0x0cffffff),
                    Color(0x00000000),
                    Color(0x22ffffff),
                  ]
                : const <Color>[
                    Color(0x66ffffff),
                    Color(0x10ffffff),
                    Color(0x00000000),
                    Color(0x28ffffff),
                  ],
          ).createShader(bounds),
          child: ColorFiltered(
            colorFilter: ColorFilter.matrix(kitGlassIconMatrix(dark: dark)),
            child: child,
          ),
        ),
      );
    }
    return Opacity(
      opacity: opacity,
      child: switch (mode) {
        DockIconMode.color || DockIconMode.glass => child,
        DockIconMode.grayscale => ColorFiltered(
          colorFilter: ColorFilter.matrix(kitDesaturateMatrix(1.0)),
          child: child,
        ),
        DockIconMode.tinted => ColorFiltered(
          colorFilter: ColorFilter.matrix(
            kitTintMatrix(
              tintR: accent.r,
              tintG: accent.g,
              tintB: accent.b,
              amount: 1.0,
            ),
          ),
          child: child,
        ),
      },
    );
  }
}

/// The tile the dock's own items sit on: the launcher, a folder stack and the
/// trash. An application icon fills its slot with artwork, so a system item
/// draws the same rounded square rather than a washed-out circle, which read
/// as an empty slot next to the apps.
class DockTile extends StatelessWidget {
  const DockTile({
    required this.size,
    required this.accent,
    required this.child,
    this.fill,
    this.pressed = false,
    super.key,
  });

  final double size;

  /// The accent the tile's fill and hairline are mixed from.
  final Color accent;
  final Widget child;

  /// Painted behind [child] and clipped to the tile, so a folder stack can
  /// show its newest file the way a macOS stack does without a frame around
  /// a shrunken picture.
  final Widget? fill;

  /// Darkens the tile while the pointer holds it, so the press lands.
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final radius = BorderRadius.circular(
      KitStyle.of(context).radius(theme, size * 0.24),
    );
    final picture = fill;
    return AnimatedContainer(
      duration: KitMotion.duration(context, KitMotion.tap),
      curve: KitMotion.out,
      decoration: BoxDecoration(
        borderRadius: radius,
        color: picture == null
            ? Color.alphaBlend(
                accent.withValues(alpha: pressed ? 0.30 : 0.22),
                theme.cardColor(theme.colors.surfaceContainerHigh),
              )
            : null,
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ?picture,
            Center(child: child),
            if (pressed) const ColoredBox(color: Color(0x29000000)),
          ],
        ),
      ),
    );
  }
}
