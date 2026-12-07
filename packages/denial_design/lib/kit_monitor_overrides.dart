/// Pure-Dart multi-monitor visibility scope and per-monitor overrides shared
/// across Top Bar, Dock, and Dynamic Island.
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

double? _clampOpt(double? v, double lo, double hi) =>
    v == null || !v.isFinite ? null : v.clamp(lo, hi).toDouble();

bool _near(double? a, double? b) =>
    a == b || (a != null && b != null && (a - b).abs() < 1e-4);

int? _quantize(double? v) => v == null ? null : (v * 100).round();

double? _readDouble(Object? raw) => raw is num ? raw.toDouble() : null;

bool? _readBoolOpt(Object? raw) => raw is bool ? raw : null;

String? _readStringOpt(Object? raw) => raw is String ? raw : null;

List<String>? _readStringListOpt(Object? raw) {
  if (raw is! List) return null;
  return <String>[
    for (final item in raw)
      if (item is String) item,
  ];
}

List<String> _cleanStringList(Iterable<String> raw) =>
    List<String>.unmodifiable(<String>[
      for (final item in raw)
        if (item.trim().isNotEmpty) item.trim(),
    ]);

bool _listEq(List<String>? a, List<String>? b) {
  if (identical(a, b)) return true;
  if (a == null || b == null) return false;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

int? _hashStringList(List<String>? list) =>
    list == null ? null : Object.hashAll(list);

Map<String, List<String>>? _normalizeZoneOverrides(
  Map<String, List<String>>? raw,
) {
  if (raw == null || raw.isEmpty) return null;
  const aliases = <String, String>{
    'left': 'left',
    'start': 'left',
    'center': 'center',
    'right': 'right',
    'end': 'right',
  };
  final out = <String, List<String>>{};
  for (final entry in raw.entries) {
    final canonical = aliases[entry.key.trim()];
    if (canonical == null) continue;
    out[canonical] = _cleanStringList(entry.value);
  }
  return out.isEmpty ? null : Map<String, List<String>>.unmodifiable(out);
}

Map<String, List<String>>? _readZoneOverrides(Object? raw) {
  if (raw is! Map) return null;
  final out = <String, List<String>>{};
  for (final entry in raw.entries) {
    if (entry.key is! String || entry.value is! List) continue;
    out[entry.key as String] = <String>[
      for (final item in entry.value as List)
        if (item is String) item,
    ];
  }
  return out;
}

bool _zoneOverridesEq(
  Map<String, List<String>>? a,
  Map<String, List<String>>? b,
) {
  if (identical(a, b)) return true;
  if (a == null || b == null) return false;
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (!_listEq(entry.value, b[entry.key])) return false;
  }
  return true;
}

int? _hashZoneOverrides(Map<String, List<String>>? zones) => zones == null
    ? null
    : Object.hashAllUnordered(<Object>[
        for (final entry in zones.entries)
          Object.hash(entry.key, Object.hashAll(entry.value)),
      ]);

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
    this.partPill,
    this.backgroundOpacity,
    this.radiusTopLeft,
    this.radiusTopRight,
    this.radiusBottomLeft,
    this.radiusBottomRight,
    this.autoHide,
    this.zoneOverrides,
  });

  static const KitBarMonitorOverride empty = KitBarMonitorOverride();

  final bool hidden;
  final double? barHeight;
  final double? textScale;
  final String? barSide;
  final String? shape;
  final bool hideIsland;
  final bool? partPill;
  final double? backgroundOpacity;
  final double? radiusTopLeft;
  final double? radiusTopRight;
  final double? radiusBottomLeft;
  final double? radiusBottomRight;
  final bool? autoHide;
  final Map<String, List<String>>? zoneOverrides;

  bool get isEmpty =>
      !hidden &&
      barHeight == null &&
      textScale == null &&
      (barSide == null || barSide!.isEmpty) &&
      (shape == null || shape!.isEmpty) &&
      !hideIsland &&
      partPill == null &&
      backgroundOpacity == null &&
      radiusTopLeft == null &&
      radiusTopRight == null &&
      radiusBottomLeft == null &&
      radiusBottomRight == null &&
      autoHide == null &&
      (zoneOverrides == null || zoneOverrides!.isEmpty);

  bool get hasOverrides => !isEmpty;

  bool get hasCustomCorners =>
      radiusTopLeft != null ||
      radiusTopRight != null ||
      radiusBottomLeft != null ||
      radiusBottomRight != null;

  KitBarMonitorOverride normalized() {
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
      barHeight: _clampOpt(barHeight, 22.0, 56.0),
      textScale: _clampOpt(textScale, 0.75, 1.50),
      barSide: cleanSide,
      shape: cleanShape,
      hideIsland: hideIsland,
      partPill: partPill,
      backgroundOpacity: _clampOpt(backgroundOpacity, 0.0, 1.0),
      radiusTopLeft: _clampOpt(radiusTopLeft, 0.0, 48.0),
      radiusTopRight: _clampOpt(radiusTopRight, 0.0, 48.0),
      radiusBottomLeft: _clampOpt(radiusBottomLeft, 0.0, 48.0),
      radiusBottomRight: _clampOpt(radiusBottomRight, 0.0, 48.0),
      autoHide: autoHide,
      zoneOverrides: _normalizeZoneOverrides(zoneOverrides),
    );
  }

  KitBarMonitorOverride copyWith({
    bool? hidden,
    double? Function()? barHeight,
    double? Function()? textScale,
    String? Function()? barSide,
    String? Function()? shape,
    bool? hideIsland,
    bool? Function()? partPill,
    double? Function()? backgroundOpacity,
    double? Function()? radiusTopLeft,
    double? Function()? radiusTopRight,
    double? Function()? radiusBottomLeft,
    double? Function()? radiusBottomRight,
    bool? Function()? autoHide,
    Map<String, List<String>>? Function()? zoneOverrides,
  }) => KitBarMonitorOverride(
    hidden: hidden ?? this.hidden,
    barHeight: barHeight != null ? barHeight() : this.barHeight,
    textScale: textScale != null ? textScale() : this.textScale,
    barSide: barSide != null ? barSide() : this.barSide,
    shape: shape != null ? shape() : this.shape,
    hideIsland: hideIsland ?? this.hideIsland,
    partPill: partPill != null ? partPill() : this.partPill,
    backgroundOpacity: backgroundOpacity != null
        ? backgroundOpacity()
        : this.backgroundOpacity,
    radiusTopLeft:
        radiusTopLeft != null ? radiusTopLeft() : this.radiusTopLeft,
    radiusTopRight:
        radiusTopRight != null ? radiusTopRight() : this.radiusTopRight,
    radiusBottomLeft: radiusBottomLeft != null
        ? radiusBottomLeft()
        : this.radiusBottomLeft,
    radiusBottomRight: radiusBottomRight != null
        ? radiusBottomRight()
        : this.radiusBottomRight,
    autoHide: autoHide != null ? autoHide() : this.autoHide,
    zoneOverrides:
        zoneOverrides != null ? zoneOverrides() : this.zoneOverrides,
  ).normalized();

  Map<String, Object?> toJson() => <String, Object?>{
    if (hidden) 'hidden': true,
    if (barHeight != null) 'barHeight': barHeight,
    if (textScale != null) 'textScale': textScale,
    if (barSide != null) 'barSide': barSide,
    if (shape != null) 'shape': shape,
    if (hideIsland) 'hideIsland': true,
    if (partPill != null) 'partPill': partPill,
    if (backgroundOpacity != null) 'backgroundOpacity': backgroundOpacity,
    if (radiusTopLeft != null) 'radiusTopLeft': radiusTopLeft,
    if (radiusTopRight != null) 'radiusTopRight': radiusTopRight,
    if (radiusBottomLeft != null) 'radiusBottomLeft': radiusBottomLeft,
    if (radiusBottomRight != null) 'radiusBottomRight': radiusBottomRight,
    if (autoHide != null) 'autoHide': autoHide,
    if (zoneOverrides != null && zoneOverrides!.isNotEmpty)
      'zoneOverrides': <String, List<String>>{
        for (final e in zoneOverrides!.entries) e.key: List<String>.of(e.value),
      },
  };

  static KitBarMonitorOverride fromJson(Object? raw) {
    if (raw is! Map) return empty;
    return KitBarMonitorOverride(
      hidden: raw['hidden'] is bool ? raw['hidden'] as bool : false,
      barHeight: _readDouble(raw['barHeight']),
      textScale: _readDouble(raw['textScale']),
      barSide: _readStringOpt(raw['barSide']),
      shape: _readStringOpt(raw['shape']),
      hideIsland: raw['hideIsland'] is bool ? raw['hideIsland'] as bool : false,
      partPill: _readBoolOpt(raw['partPill']),
      backgroundOpacity: _readDouble(raw['backgroundOpacity']),
      radiusTopLeft: _readDouble(raw['radiusTopLeft']),
      radiusTopRight: _readDouble(raw['radiusTopRight']),
      radiusBottomLeft: _readDouble(raw['radiusBottomLeft']),
      radiusBottomRight: _readDouble(raw['radiusBottomRight']),
      autoHide: _readBoolOpt(raw['autoHide']),
      zoneOverrides: _readZoneOverrides(raw['zoneOverrides']),
    ).normalized();
  }

  @override
  bool operator ==(Object other) =>
      other is KitBarMonitorOverride &&
      other.hidden == hidden &&
      _near(other.barHeight, barHeight) &&
      _near(other.textScale, textScale) &&
      other.barSide == barSide &&
      other.shape == shape &&
      other.hideIsland == hideIsland &&
      other.partPill == partPill &&
      _near(other.backgroundOpacity, backgroundOpacity) &&
      _near(other.radiusTopLeft, radiusTopLeft) &&
      _near(other.radiusTopRight, radiusTopRight) &&
      _near(other.radiusBottomLeft, radiusBottomLeft) &&
      _near(other.radiusBottomRight, radiusBottomRight) &&
      other.autoHide == autoHide &&
      _zoneOverridesEq(other.zoneOverrides, zoneOverrides);

  @override
  int get hashCode => Object.hash(
    hidden,
    _quantize(barHeight),
    _quantize(textScale),
    barSide,
    shape,
    hideIsland,
    partPill,
    _quantize(backgroundOpacity),
    _quantize(radiusTopLeft),
    _quantize(radiusTopRight),
    _quantize(radiusBottomLeft),
    _quantize(radiusBottomRight),
    autoHide,
    _hashZoneOverrides(zoneOverrides),
  );
}

/// Optional per-monitor overrides for `denial_dock`, keyed by output name.
class KitDockMonitorOverride {
  const KitDockMonitorOverride({
    this.hidden = false,
    this.iconSize,
    this.position,
    this.pinned,
    this.autoHide,
    this.backgroundOpacity,
    this.radiusTopLeft,
    this.radiusTopRight,
    this.radiusBottomLeft,
    this.radiusBottomRight,
  });

  static const KitDockMonitorOverride empty = KitDockMonitorOverride();

  final bool hidden;
  final double? iconSize;
  final String? position;
  final List<String>? pinned;
  final bool? autoHide;
  final double? backgroundOpacity;
  final double? radiusTopLeft;
  final double? radiusTopRight;
  final double? radiusBottomLeft;
  final double? radiusBottomRight;

  bool get isEmpty =>
      !hidden &&
      iconSize == null &&
      (position == null || position!.isEmpty) &&
      pinned == null &&
      autoHide == null &&
      backgroundOpacity == null &&
      radiusTopLeft == null &&
      radiusTopRight == null &&
      radiusBottomLeft == null &&
      radiusBottomRight == null;

  bool get hasOverrides => !isEmpty;

  bool get hasCustomCorners =>
      radiusTopLeft != null ||
      radiusTopRight != null ||
      radiusBottomLeft != null ||
      radiusBottomRight != null;

  KitDockMonitorOverride normalized() {
    final pos = position?.trim();
    final cleanPos = const <String>{'bottom', 'left', 'right', 'top'}
            .contains(pos)
        ? pos
        : null;
    return KitDockMonitorOverride(
      hidden: hidden,
      iconSize: _clampOpt(iconSize, 24.0, 88.0),
      position: cleanPos,
      pinned: pinned == null ? null : _cleanStringList(pinned!),
      autoHide: autoHide,
      backgroundOpacity: _clampOpt(backgroundOpacity, 0.0, 1.0),
      radiusTopLeft: _clampOpt(radiusTopLeft, 0.0, 48.0),
      radiusTopRight: _clampOpt(radiusTopRight, 0.0, 48.0),
      radiusBottomLeft: _clampOpt(radiusBottomLeft, 0.0, 48.0),
      radiusBottomRight: _clampOpt(radiusBottomRight, 0.0, 48.0),
    );
  }

  KitDockMonitorOverride copyWith({
    bool? hidden,
    double? Function()? iconSize,
    String? Function()? position,
    List<String>? Function()? pinned,
    bool? Function()? autoHide,
    double? Function()? backgroundOpacity,
    double? Function()? radiusTopLeft,
    double? Function()? radiusTopRight,
    double? Function()? radiusBottomLeft,
    double? Function()? radiusBottomRight,
  }) => KitDockMonitorOverride(
    hidden: hidden ?? this.hidden,
    iconSize: iconSize != null ? iconSize() : this.iconSize,
    position: position != null ? position() : this.position,
    pinned: pinned != null ? pinned() : this.pinned,
    autoHide: autoHide != null ? autoHide() : this.autoHide,
    backgroundOpacity: backgroundOpacity != null
        ? backgroundOpacity()
        : this.backgroundOpacity,
    radiusTopLeft:
        radiusTopLeft != null ? radiusTopLeft() : this.radiusTopLeft,
    radiusTopRight:
        radiusTopRight != null ? radiusTopRight() : this.radiusTopRight,
    radiusBottomLeft: radiusBottomLeft != null
        ? radiusBottomLeft()
        : this.radiusBottomLeft,
    radiusBottomRight: radiusBottomRight != null
        ? radiusBottomRight()
        : this.radiusBottomRight,
  ).normalized();

  Map<String, Object?> toJson() => <String, Object?>{
    if (hidden) 'hidden': true,
    if (iconSize != null) 'iconSize': iconSize,
    if (position != null) 'position': position,
    if (pinned != null) 'pinned': List<String>.of(pinned!),
    if (autoHide != null) 'autoHide': autoHide,
    if (backgroundOpacity != null) 'backgroundOpacity': backgroundOpacity,
    if (radiusTopLeft != null) 'radiusTopLeft': radiusTopLeft,
    if (radiusTopRight != null) 'radiusTopRight': radiusTopRight,
    if (radiusBottomLeft != null) 'radiusBottomLeft': radiusBottomLeft,
    if (radiusBottomRight != null) 'radiusBottomRight': radiusBottomRight,
  };

  static KitDockMonitorOverride fromJson(Object? raw) {
    if (raw is! Map) return empty;
    return KitDockMonitorOverride(
      hidden: raw['hidden'] is bool ? raw['hidden'] as bool : false,
      iconSize: _readDouble(raw['iconSize']),
      position: _readStringOpt(raw['position']),
      pinned: _readStringListOpt(raw['pinned']),
      autoHide: _readBoolOpt(raw['autoHide']),
      backgroundOpacity: _readDouble(raw['backgroundOpacity']),
      radiusTopLeft: _readDouble(raw['radiusTopLeft']),
      radiusTopRight: _readDouble(raw['radiusTopRight']),
      radiusBottomLeft: _readDouble(raw['radiusBottomLeft']),
      radiusBottomRight: _readDouble(raw['radiusBottomRight']),
    ).normalized();
  }

  @override
  bool operator ==(Object other) =>
      other is KitDockMonitorOverride &&
      other.hidden == hidden &&
      _near(other.iconSize, iconSize) &&
      other.position == position &&
      _listEq(other.pinned, pinned) &&
      other.autoHide == autoHide &&
      _near(other.backgroundOpacity, backgroundOpacity) &&
      _near(other.radiusTopLeft, radiusTopLeft) &&
      _near(other.radiusTopRight, radiusTopRight) &&
      _near(other.radiusBottomLeft, radiusBottomLeft) &&
      _near(other.radiusBottomRight, radiusBottomRight);

  @override
  int get hashCode => Object.hash(
    hidden,
    _quantize(iconSize),
    position,
    _hashStringList(pinned),
    autoHide,
    _quantize(backgroundOpacity),
    _quantize(radiusTopLeft),
    _quantize(radiusTopRight),
    _quantize(radiusBottomLeft),
    _quantize(radiusBottomRight),
  );
}

/// Optional per-monitor overrides for Dynamic Island (`island.host`), keyed
/// by Wayland output name.
class KitIslandMonitorOverride {
  const KitIslandMonitorOverride({
    this.hidden = false,
    this.placement,
    this.style,
    this.height,
    this.backgroundOpacity,
    this.radiusTopLeft,
    this.radiusTopRight,
    this.radiusBottomLeft,
    this.radiusBottomRight,
    this.autoHide,
    this.cardModules,
  });

  static const KitIslandMonitorOverride empty = KitIslandMonitorOverride();

  final bool hidden;
  final String? placement;
  final String? style;
  final double? height;
  final double? backgroundOpacity;
  final double? radiusTopLeft;
  final double? radiusTopRight;
  final double? radiusBottomLeft;
  final double? radiusBottomRight;
  final bool? autoHide;
  final List<String>? cardModules;

  bool get isEmpty =>
      !hidden &&
      (placement == null || placement!.isEmpty) &&
      (style == null || style!.isEmpty) &&
      height == null &&
      backgroundOpacity == null &&
      radiusTopLeft == null &&
      radiusTopRight == null &&
      radiusBottomLeft == null &&
      radiusBottomRight == null &&
      autoHide == null &&
      cardModules == null;

  bool get hasOverrides => !isEmpty;

  bool get hasCustomCorners =>
      radiusTopLeft != null ||
      radiusTopRight != null ||
      radiusBottomLeft != null ||
      radiusBottomRight != null;

  KitIslandMonitorOverride normalized() {
    final p = placement?.trim();
    final cleanPlacement = const <String>{
      'bar',
      'edgeNotch',
      'topFloating',
      'bottomFloating',
      'cornerHud',
    }.contains(p)
        ? p
        : null;
    final st = style?.trim();
    final cleanStyle = const <String>{
      'pill',
      'notch',
      'capsule',
      'minimal',
    }.contains(st)
        ? st
        : null;
    return KitIslandMonitorOverride(
      hidden: hidden,
      placement: cleanPlacement,
      style: cleanStyle,
      height: _clampOpt(height, 24.0, 56.0),
      backgroundOpacity: _clampOpt(backgroundOpacity, 0.0, 1.0),
      radiusTopLeft: _clampOpt(radiusTopLeft, 0.0, 48.0),
      radiusTopRight: _clampOpt(radiusTopRight, 0.0, 48.0),
      radiusBottomLeft: _clampOpt(radiusBottomLeft, 0.0, 48.0),
      radiusBottomRight: _clampOpt(radiusBottomRight, 0.0, 48.0),
      autoHide: autoHide,
      cardModules: cardModules == null ? null : _cleanStringList(cardModules!),
    );
  }

  KitIslandMonitorOverride copyWith({
    bool? hidden,
    String? Function()? placement,
    String? Function()? style,
    double? Function()? height,
    double? Function()? backgroundOpacity,
    double? Function()? radiusTopLeft,
    double? Function()? radiusTopRight,
    double? Function()? radiusBottomLeft,
    double? Function()? radiusBottomRight,
    bool? Function()? autoHide,
    List<String>? Function()? cardModules,
  }) => KitIslandMonitorOverride(
    hidden: hidden ?? this.hidden,
    placement: placement != null ? placement() : this.placement,
    style: style != null ? style() : this.style,
    height: height != null ? height() : this.height,
    backgroundOpacity: backgroundOpacity != null
        ? backgroundOpacity()
        : this.backgroundOpacity,
    radiusTopLeft:
        radiusTopLeft != null ? radiusTopLeft() : this.radiusTopLeft,
    radiusTopRight:
        radiusTopRight != null ? radiusTopRight() : this.radiusTopRight,
    radiusBottomLeft: radiusBottomLeft != null
        ? radiusBottomLeft()
        : this.radiusBottomLeft,
    radiusBottomRight: radiusBottomRight != null
        ? radiusBottomRight()
        : this.radiusBottomRight,
    autoHide: autoHide != null ? autoHide() : this.autoHide,
    cardModules: cardModules != null ? cardModules() : this.cardModules,
  ).normalized();

  Map<String, Object?> toJson() => <String, Object?>{
    if (hidden) 'hidden': true,
    if (placement != null) 'placement': placement,
    if (style != null) 'style': style,
    if (height != null) 'height': height,
    if (backgroundOpacity != null) 'backgroundOpacity': backgroundOpacity,
    if (radiusTopLeft != null) 'radiusTopLeft': radiusTopLeft,
    if (radiusTopRight != null) 'radiusTopRight': radiusTopRight,
    if (radiusBottomLeft != null) 'radiusBottomLeft': radiusBottomLeft,
    if (radiusBottomRight != null) 'radiusBottomRight': radiusBottomRight,
    if (autoHide != null) 'autoHide': autoHide,
    if (cardModules != null) 'cardModules': List<String>.of(cardModules!),
  };

  static KitIslandMonitorOverride fromJson(Object? raw) {
    if (raw is! Map) return empty;
    return KitIslandMonitorOverride(
      hidden: raw['hidden'] is bool ? raw['hidden'] as bool : false,
      placement: _readStringOpt(raw['placement']),
      style: _readStringOpt(raw['style']),
      height: _readDouble(raw['height']),
      backgroundOpacity: _readDouble(raw['backgroundOpacity']),
      radiusTopLeft: _readDouble(raw['radiusTopLeft']),
      radiusTopRight: _readDouble(raw['radiusTopRight']),
      radiusBottomLeft: _readDouble(raw['radiusBottomLeft']),
      radiusBottomRight: _readDouble(raw['radiusBottomRight']),
      autoHide: _readBoolOpt(raw['autoHide']),
      cardModules: _readStringListOpt(raw['cardModules']),
    ).normalized();
  }

  @override
  bool operator ==(Object other) =>
      other is KitIslandMonitorOverride &&
      other.hidden == hidden &&
      other.placement == placement &&
      other.style == style &&
      _near(other.height, height) &&
      _near(other.backgroundOpacity, backgroundOpacity) &&
      _near(other.radiusTopLeft, radiusTopLeft) &&
      _near(other.radiusTopRight, radiusTopRight) &&
      _near(other.radiusBottomLeft, radiusBottomLeft) &&
      _near(other.radiusBottomRight, radiusBottomRight) &&
      other.autoHide == autoHide &&
      _listEq(other.cardModules, cardModules);

  @override
  int get hashCode => Object.hash(
    hidden,
    placement,
    style,
    _quantize(height),
    _quantize(backgroundOpacity),
    _quantize(radiusTopLeft),
    _quantize(radiusTopRight),
    _quantize(radiusBottomLeft),
    _quantize(radiusBottomRight),
    autoHide,
    _hashStringList(cardModules),
  );
}
