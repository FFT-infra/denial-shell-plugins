/// Pure-Dart Bar and Island outline shape data model and polygon path math
/// supporting rounded, capsule, slanted, chamfered, and notched profiles.
///
/// Defaults strictly to [KitSurfaceOutlineShape.rounded] so existing `mac` and
/// `windows` surfaces keep pixel-identical geometry.
library;

import 'dart:math' as math;

/// Outline silhouette for Bars, Docks, and Standalone Islands.
enum KitSurfaceOutlineShape {
  /// Standard rounded rectangle (default; zero change for mac/windows).
  rounded,

  /// Full half-height pill capsule.
  capsule,

  /// Parallelogram slant inspired by `calico` / angled Wayland bars.
  slanted,

  /// Octagonal beveled corners.
  chamfer,

  /// Top-attached trapezoid notch silhouette.
  notch;

  static KitSurfaceOutlineShape parse(Object? raw) {
    final s = raw?.toString().trim().toLowerCase() ?? '';
    for (final v in values) {
      if (v.name == s) return v;
    }
    return KitSurfaceOutlineShape.rounded;
  }

  String label({required bool chinese}) => switch (this) {
    KitSurfaceOutlineShape.rounded => chinese ? '圆角矩形' : 'Rounded',
    KitSurfaceOutlineShape.capsule => chinese ? '胶囊' : 'Capsule',
    KitSurfaceOutlineShape.slanted => chinese ? '斜切平行四边形' : 'Slanted',
    KitSurfaceOutlineShape.chamfer => chinese ? '切角多边形' : 'Chamfered',
    KitSurfaceOutlineShape.notch => chinese ? '顶部缺口' : 'Notch',
  };
}

/// Pure-Dart 2D point for outline geometry computation and unit testing.
class KitOutlinePoint {
  const KitOutlinePoint(this.x, this.y);

  final double x;
  final double y;
}

/// Serializable outline geometry specification stored on surface configs.
class KitSurfaceOutlineSpec {
  const KitSurfaceOutlineSpec({
    this.shape = KitSurfaceOutlineShape.rounded,
    this.slantPx = 12.0,
    this.chamferPx = 8.0,
    this.notchInsetPx = 14.0,
  });

  final KitSurfaceOutlineShape shape;
  final double slantPx;
  final double chamferPx;
  final double notchInsetPx;

  static const KitSurfaceOutlineSpec standard = KitSurfaceOutlineSpec();

  bool get isStandard => shape == KitSurfaceOutlineShape.rounded;

  Map<String, Object?> toJson() => <String, Object?>{
    'shape': shape.name,
    if (slantPx != 12.0) 'slantPx': slantPx,
    if (chamferPx != 8.0) 'chamferPx': chamferPx,
    if (notchInsetPx != 14.0) 'notchInsetPx': notchInsetPx,
  };

  static KitSurfaceOutlineSpec fromJson(Object? raw) {
    if (raw is String) {
      return KitSurfaceOutlineSpec(shape: KitSurfaceOutlineShape.parse(raw));
    }
    if (raw is! Map) return standard;
    return KitSurfaceOutlineSpec(
      shape: KitSurfaceOutlineShape.parse(raw['shape']),
      slantPx: ((raw['slantPx'] as num?)?.toDouble() ?? 12.0).clamp(0.0, 48.0),
      chamferPx: ((raw['chamferPx'] as num?)?.toDouble() ?? 8.0).clamp(0.0, 32.0),
      notchInsetPx:
          ((raw['notchInsetPx'] as num?)?.toDouble() ?? 14.0).clamp(0.0, 48.0),
    );
  }

  /// Computes polygon vertices for non-standard polygon silhouettes inside a
  /// `[0..width] x [0..height]` box. Returns an empty list for [rounded] and
  /// [capsule] (which continue using native `RRect` / SDF rendering).
  List<KitOutlinePoint> polygonVertices({
    required double width,
    required double height,
  }) {
    final w = math.max(1.0, width);
    final h = math.max(1.0, height);
    switch (shape) {
      case KitSurfaceOutlineShape.rounded:
      case KitSurfaceOutlineShape.capsule:
        return const <KitOutlinePoint>[];
      case KitSurfaceOutlineShape.slanted:
        final s = slantPx.clamp(0.0, w * 0.25);
        return <KitOutlinePoint>[
          KitOutlinePoint(s, 0),
          KitOutlinePoint(w, 0),
          KitOutlinePoint(w - s, h),
          KitOutlinePoint(0, h),
        ];
      case KitSurfaceOutlineShape.chamfer:
        final c = chamferPx.clamp(0.0, math.min(w, h) * 0.45);
        return <KitOutlinePoint>[
          KitOutlinePoint(c, 0),
          KitOutlinePoint(w - c, 0),
          KitOutlinePoint(w, c),
          KitOutlinePoint(w, h - c),
          KitOutlinePoint(w - c, h),
          KitOutlinePoint(c, h),
          KitOutlinePoint(0, h - c),
          KitOutlinePoint(0, c),
        ];
      case KitSurfaceOutlineShape.notch:
        final inset = notchInsetPx.clamp(0.0, w * 0.25);
        return <KitOutlinePoint>[
          const KitOutlinePoint(0, 0),
          KitOutlinePoint(w, 0),
          KitOutlinePoint(w - inset, h),
          KitOutlinePoint(inset, h),
        ];
    }
  }
}
