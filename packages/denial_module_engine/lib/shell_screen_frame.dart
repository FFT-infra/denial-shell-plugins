/// Pure-Dart continuous 4-edge screen frame specification (`screenFrame`)
/// generalizing `screenCorners` into a continuous 4-side bezel with inner
/// rounded cutout (used by framed desktops such as Caelestia / Noctalia).
library;

import 'shell_surface_placement.dart'
    show ShellOutputScope, ShellOutputSelector;

/// Declarative 4-edge screen frame & inner rounded bezel overlay specification.
class ShellScreenFrameSpec {
  const ShellScreenFrameSpec({
    this.enabled = false,
    this.top = 0,
    this.right = 0,
    this.bottom = 0,
    this.left = 0,
    this.innerRadius = 18,
    this.colorArgb = 0xff000000,
    this.opacity = 1.0,
    this.outputs = const ShellOutputSelector(),
  });

  final bool enabled;
  final double top;
  final double right;
  final double bottom;
  final double left;
  final double innerRadius;
  final int colorArgb;
  final double opacity;
  final ShellOutputSelector outputs;

  bool get hasAnyThickness => top > 0 || right > 0 || bottom > 0 || left > 0;

  Map<String, Object?> toJson() => <String, Object?>{
    'enabled': enabled,
    if (top != 0) 'top': top,
    if (right != 0) 'right': right,
    if (bottom != 0) 'bottom': bottom,
    if (left != 0) 'left': left,
    'innerRadius': innerRadius,
    'colorArgb': colorArgb,
    'opacity': opacity,
    if (outputs.scope != ShellOutputScope.all ||
        outputs.names.isNotEmpty ||
        outputs.showOnLastDisplay ||
        outputs.hideOnLastDisplay)
      'outputs': outputs.toJson(),
  };

  static ShellScreenFrameSpec fromJson(Object? raw) {
    if (raw is! Map) return const ShellScreenFrameSpec();
    double edge(String key, double fallback) {
      final v = raw[key];
      if (v is num && v.isFinite) return v.toDouble().clamp(0.0, 96.0);
      return fallback;
    }

    final uniform = raw['thickness'] is num && (raw['thickness'] as num).isFinite
        ? (raw['thickness'] as num).toDouble().clamp(0.0, 96.0)
        : 0.0;
    final rawColor = raw['colorArgb'];
    final rawRadius = raw['innerRadius'] ?? raw['radius'];
    return ShellScreenFrameSpec(
      enabled: raw['enabled'] == true,
      top: edge('top', uniform),
      right: edge('right', uniform),
      bottom: edge('bottom', uniform),
      left: edge('left', uniform),
      innerRadius: rawRadius is num && rawRadius.isFinite
          ? rawRadius.toDouble().clamp(0.0, 64.0)
          : 18.0,
      colorArgb: rawColor is num ? rawColor.toInt() : 0xff000000,
      opacity: ((raw['opacity'] as num?)?.toDouble() ?? 1.0).clamp(0.0, 1.0),
      outputs: ShellOutputSelector.fromJson(raw['outputs']),
    );
  }
}
