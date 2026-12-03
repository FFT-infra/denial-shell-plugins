/// Pure-Dart multi-monitor visibility scope and per-monitor overrides shared
/// between Top Bar and Dock.
library;

/// Which monitor(s) a shell bar surface renders on.
enum KitMonitorScope {
  all,
  primaryOnly,
  activeMonitorOnly;

  static KitMonitorScope parse(
    Object? raw, {
    KitMonitorScope fallback = KitMonitorScope.all,
  }) => switch (raw) {
    'primaryOnly' || 'primary' => KitMonitorScope.primaryOnly,
    'activeMonitorOnly' || 'active' => KitMonitorScope.activeMonitorOnly,
    'all' => KitMonitorScope.all,
    _ => fallback,
  };

  String label({required bool chinese}) => switch (this) {
    KitMonitorScope.all => chinese ? '全部显示器' : 'All Displays',
    KitMonitorScope.primaryOnly => chinese ? '仅主显示器' : 'Primary Display Only',
    KitMonitorScope.activeMonitorOnly =>
      chinese ? '仅活跃显示器' : 'Active Display Only',
  };
}

/// Optional per-monitor layout overrides for `denial_topbar`, keyed by output
/// name (e.g. `DP-1`, `HDMI-A-1`, `eDP-1`).
class KitBarMonitorOverride {
  const KitBarMonitorOverride({
    this.hidden = false,
    this.barHeight,
    this.textScale,
    this.barSide,
    this.shape,
    this.hideIsland = false,
  });

  static const KitBarMonitorOverride empty = KitBarMonitorOverride();

  final bool hidden;
  final double? barHeight;
  final double? textScale;
  final String? barSide;
  final String? shape;
  final bool hideIsland;

  bool get isEmpty =>
      !hidden &&
      barHeight == null &&
      textScale == null &&
      (barSide == null || barSide!.isEmpty) &&
      (shape == null || shape!.isEmpty) &&
      !hideIsland;

  bool get hasOverrides => !isEmpty;

  KitBarMonitorOverride normalized() {
    double? clampOpt(double? v, double lo, double hi) =>
        v == null || !v.isFinite ? null : v.clamp(lo, hi).toDouble();
    final side = barSide?.trim();
    final cleanSide = const <String>{'auto', 'top', 'bottom', 'left', 'right'}
            .contains(side)
        ? side
        : null;
    final sh = shape?.trim();
    final cleanShape = const <String>{'strip', 'floating', 'islands'}
            .contains(sh)
        ? sh
        : null;
    return KitBarMonitorOverride(
      hidden: hidden,
      barHeight: clampOpt(barHeight, 22.0, 56.0),
      textScale: clampOpt(textScale, 0.75, 1.50),
      barSide: cleanSide,
      shape: cleanShape,
      hideIsland: hideIsland,
    );
  }

  KitBarMonitorOverride copyWith({
    bool? hidden,
    double? Function()? barHeight,
    double? Function()? textScale,
    String? Function()? barSide,
    String? Function()? shape,
    bool? hideIsland,
  }) => KitBarMonitorOverride(
    hidden: hidden ?? this.hidden,
    barHeight: barHeight != null ? barHeight() : this.barHeight,
    textScale: textScale != null ? textScale() : this.textScale,
    barSide: barSide != null ? barSide() : this.barSide,
    shape: shape != null ? shape() : this.shape,
    hideIsland: hideIsland ?? this.hideIsland,
  ).normalized();

  Map<String, Object?> toJson() => <String, Object?>{
    if (hidden) 'hidden': true,
    if (barHeight != null) 'barHeight': barHeight,
    if (textScale != null) 'textScale': textScale,
    if (barSide != null) 'barSide': barSide,
    if (shape != null) 'shape': shape,
    if (hideIsland) 'hideIsland': true,
  };

  static KitBarMonitorOverride fromJson(Object? raw) {
    if (raw is! Map) return empty;
    return KitBarMonitorOverride(
      hidden: raw['hidden'] is bool ? raw['hidden'] as bool : false,
      barHeight: raw['barHeight'] is num
          ? (raw['barHeight'] as num).toDouble()
          : null,
      textScale: raw['textScale'] is num
          ? (raw['textScale'] as num).toDouble()
          : null,
      barSide: raw['barSide'] is String ? raw['barSide'] as String : null,
      shape: raw['shape'] is String ? raw['shape'] as String : null,
      hideIsland: raw['hideIsland'] is bool ? raw['hideIsland'] as bool : false,
    ).normalized();
  }

  static bool _near(double? a, double? b) =>
      a == b || (a != null && b != null && (a - b).abs() < 1e-4);

  @override
  bool operator ==(Object other) =>
      other is KitBarMonitorOverride &&
      other.hidden == hidden &&
      _near(other.barHeight, barHeight) &&
      _near(other.textScale, textScale) &&
      other.barSide == barSide &&
      other.shape == shape &&
      other.hideIsland == hideIsland;

  @override
  int get hashCode => Object.hash(
    hidden,
    barHeight == null ? null : (barHeight! * 100).round(),
    textScale == null ? null : (textScale! * 100).round(),
    barSide,
    shape,
    hideIsland,
  );
}

/// Optional per-monitor overrides for `denial_dock`, keyed by output name.
class KitDockMonitorOverride {
  const KitDockMonitorOverride({
    this.hidden = false,
    this.iconSize,
    this.position,
  });

  static const KitDockMonitorOverride empty = KitDockMonitorOverride();

  final bool hidden;
  final double? iconSize;
  final String? position;

  bool get isEmpty =>
      !hidden && iconSize == null && (position == null || position!.isEmpty);

  bool get hasOverrides => !isEmpty;

  KitDockMonitorOverride normalized() {
    final cleanSize = iconSize == null || !iconSize!.isFinite
        ? null
        : iconSize!.clamp(24.0, 88.0).toDouble();
    final pos = position?.trim();
    final cleanPos = const <String>{'bottom', 'left', 'right', 'top'}
            .contains(pos)
        ? pos
        : null;
    return KitDockMonitorOverride(
      hidden: hidden,
      iconSize: cleanSize,
      position: cleanPos,
    );
  }

  KitDockMonitorOverride copyWith({
    bool? hidden,
    double? Function()? iconSize,
    String? Function()? position,
  }) => KitDockMonitorOverride(
    hidden: hidden ?? this.hidden,
    iconSize: iconSize != null ? iconSize() : this.iconSize,
    position: position != null ? position() : this.position,
  ).normalized();

  Map<String, Object?> toJson() => <String, Object?>{
    if (hidden) 'hidden': true,
    if (iconSize != null) 'iconSize': iconSize,
    if (position != null) 'position': position,
  };

  static KitDockMonitorOverride fromJson(Object? raw) {
    if (raw is! Map) return empty;
    return KitDockMonitorOverride(
      hidden: raw['hidden'] is bool ? raw['hidden'] as bool : false,
      iconSize: raw['iconSize'] is num
          ? (raw['iconSize'] as num).toDouble()
          : null,
      position: raw['position'] is String ? raw['position'] as String : null,
    ).normalized();
  }

  static bool _near(double? a, double? b) =>
      a == b || (a != null && b != null && (a - b).abs() < 1e-4);

  @override
  bool operator ==(Object other) =>
      other is KitDockMonitorOverride &&
      other.hidden == hidden &&
      _near(other.iconSize, iconSize) &&
      other.position == position;

  @override
  int get hashCode => Object.hash(
    hidden,
    iconSize == null ? null : (iconSize! * 100).round(),
    position,
  );
}
