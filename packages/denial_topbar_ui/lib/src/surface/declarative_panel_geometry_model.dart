/// Pure-Dart draggable/resizable panel geometry state, safe-area clamping, and
/// `kitStore` persistence shared by [DeclarativePanelHost] and floating panels
/// such as Spotlight (`omni_launcher`).
///
/// Kept free of Flutter imports so unit tests execute directly under `dart`.
library;

import 'dart:math' as math;

import 'package:denial_design/kit_store.dart';

const String _kPanelGeoStoreKey = 'declarativePanelGeo';

/// Declarative panel drag/resize capabilities parsed from `surface.config`.
class DeclarativePanelGeometryConfig {
  const DeclarativePanelGeometryConfig({
    this.draggable = false,
    this.resizable = false,
    this.rememberGeometry = false,
    this.minWidth = 520.0,
    this.maxWidth = 1240.0,
    this.minHeight = 220.0,
    this.maxHeight = 960.0,
  });

  static const DeclarativePanelGeometryConfig none =
      DeclarativePanelGeometryConfig();

  final bool draggable;
  final bool resizable;
  final bool rememberGeometry;
  final double minWidth;
  final double maxWidth;
  final double minHeight;
  final double maxHeight;

  bool get enabled => draggable || resizable;

  static double _num(Object? raw, double fallback, double min, double max) =>
      raw is num && raw.isFinite
      ? raw.toDouble().clamp(min, max).toDouble()
      : fallback;

  factory DeclarativePanelGeometryConfig.fromConfig(
    Map<String, Object?> config,
  ) {
    final draggable = config['draggable'] == true;
    final resizable = config['resizable'] == true;
    if (!draggable && !resizable) return none;
    final remember = config['rememberGeometry'] != false;
    final minW = _num(config['minWidth'], 520.0, 240.0, 1600.0);
    final maxW = _num(config['maxWidth'], 1240.0, minW, 2400.0);
    final minH = _num(config['minHeight'], 220.0, 120.0, 1400.0);
    final maxH = _num(config['maxHeight'], 960.0, minH, 2000.0);
    return DeclarativePanelGeometryConfig(
      draggable: draggable,
      resizable: resizable,
      rememberGeometry: remember,
      minWidth: minW,
      maxWidth: maxW,
      minHeight: minH,
      maxHeight: maxH,
    );
  }
}

/// Persisted per-output offset, optional user-resized width/body height, and
/// optional Quick Look split ratio for a floating declarative panel.
class DeclarativePanelGeometry {
  const DeclarativePanelGeometry({
    this.dx = 0.0,
    this.dy = 0.0,
    this.width,
    this.height,
    this.splitRatio,
  });

  static const DeclarativePanelGeometry initial = DeclarativePanelGeometry();

  /// Horizontal offset relative to the default anchored X position.
  final double dx;

  /// Vertical offset relative to the default anchored top Y position.
  final double dy;

  /// User-resized width in logical pixels, or `null` to follow content preset.
  final double? width;

  /// User-resized expanded body height in logical pixels, or `null` for auto.
  final double? height;

  /// Optional list/preview split fraction (`0.35..0.68`).
  final double? splitRatio;

  bool get isDefault =>
      dx.abs() < 0.5 &&
      dy.abs() < 0.5 &&
      width == null &&
      height == null &&
      splitRatio == null;

  DeclarativePanelGeometry copyWith({
    double? dx,
    double? dy,
    double? Function()? width,
    double? Function()? height,
    double? Function()? splitRatio,
  }) => DeclarativePanelGeometry(
    dx: dx ?? this.dx,
    dy: dy ?? this.dy,
    width: width != null ? width() : this.width,
    height: height != null ? height() : this.height,
    splitRatio: splitRatio != null ? splitRatio() : this.splitRatio,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'dx': dx,
    'dy': dy,
    'width': ?width,
    'height': ?height,
    'splitRatio': ?splitRatio,
  };

  static double? _optNum(Object? raw, double min, double max) =>
      raw is num && raw.isFinite
      ? raw.toDouble().clamp(min, max).toDouble()
      : null;

  factory DeclarativePanelGeometry.fromJson(Object? raw) {
    if (raw is! Map) return initial;
    return DeclarativePanelGeometry(
      dx: _optNum(raw['dx'], -4000.0, 4000.0) ?? 0.0,
      dy: _optNum(raw['dy'], -4000.0, 4000.0) ?? 0.0,
      width: _optNum(raw['width'], 240.0, 2400.0),
      height: _optNum(raw['height'], 120.0, 2000.0),
      splitRatio: _optNum(raw['splitRatio'], 0.35, 0.68),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DeclarativePanelGeometry &&
      (other.dx - dx).abs() < 0.01 &&
      (other.dy - dy).abs() < 0.01 &&
      ((other.width == null && width == null) ||
          (other.width != null &&
              width != null &&
              (other.width! - width!).abs() < 0.01)) &&
      ((other.height == null && height == null) ||
          (other.height != null &&
              height != null &&
              (other.height! - height!).abs() < 0.01)) &&
      ((other.splitRatio == null && splitRatio == null) ||
          (other.splitRatio != null &&
              splitRatio != null &&
              (other.splitRatio! - splitRatio!).abs() < 0.001));

  @override
  int get hashCode => Object.hash(
    dx.round(),
    dy.round(),
    width?.round(),
    height?.round(),
    splitRatio == null ? null : (splitRatio! * 1000).round(),
  );
}

/// Resolved safe-area coordinates for a draggable/resizable panel on one output.
class ResolvedDeclarativePanelBounds {
  const ResolvedDeclarativePanelBounds({
    required this.dx,
    required this.dy,
    required this.topY,
    required this.availWidth,
    required this.availHeight,
  });

  final double dx;
  final double dy;
  final double topY;
  final double availWidth;
  final double availHeight;
}

/// Clamps horizontal offset [dx] so a centered card of width [cardWidth] inside
/// an available stage of [availWidth] stays completely inside the work-area.
double clampCenteredHorizontalOffset({
  required double dx,
  required double availWidth,
  required double cardWidth,
}) {
  final maxShift = math.max(0.0, (availWidth - cardWidth) * 0.5);
  return dx.clamp(-maxShift, maxShift).toDouble();
}

/// Clamps [geometry] safely inside the output's work-area bounds so dragging or
/// resolution/rotation changes never strand a panel off-screen.
ResolvedDeclarativePanelBounds clampDeclarativePanelGeometry({
  required DeclarativePanelGeometry geometry,
  required double sceneWidth,
  required double sceneHeight,
  required double leftPad,
  required double rightPad,
  required double minTop,
  required double defaultTop,
  required double bottomPad,
  double visibleCardWidth = 640.0,
  double minVisibleHeight = 64.0,
}) {
  final availW = math.max(240.0, sceneWidth - leftPad - rightPad);
  final effectiveCardW = math.min(availW, geometry.width ?? visibleCardWidth);
  final clampedDx = clampCenteredHorizontalOffset(
    dx: geometry.dx,
    availWidth: availW,
    cardWidth: effectiveCardW,
  );
  final maxTop = math.max(minTop, sceneHeight - bottomPad - minVisibleHeight);
  final topY = (defaultTop + geometry.dy).clamp(minTop, maxTop).toDouble();
  final clampedDy = topY - defaultTop;
  final availH = math.max(120.0, sceneHeight - topY - bottomPad);
  return ResolvedDeclarativePanelBounds(
    dx: clampedDx,
    dy: clampedDy,
    topY: topY,
    availWidth: availW,
    availHeight: availH,
  );
}

/// Snapshot captured on pointer-down for mathematically exact anchored edge
/// and corner resizing (opposite edge stays pinned to 0.0px drift regardless
/// of pointer speed or stage centering).
class AnchoredResizeSnapshot {
  const AnchoredResizeSnapshot({
    required this.startLeft,
    required this.startRight,
    required this.startTop,
    required this.startBodyHeight,
    required this.stageCenterX,
    required this.leftPad,
    required this.rightPad,
    required this.sceneWidth,
    required this.sceneHeight,
    required this.bottomPad,
    required this.headerHeight,
  });

  final double startLeft;
  final double startRight;
  final double startTop;
  final double startBodyHeight;
  final double stageCenterX;
  final double leftPad;
  final double rightPad;
  final double sceneWidth;
  final double sceneHeight;
  final double bottomPad;
  final double headerHeight;
}

/// Computes exact new centered offset [dx], [width], and [height] from an
/// anchored [snapshot] and cumulative screen-space drag deltas
/// ([totalDeltaDx], [totalDeltaDy]).
///
/// - `edgeX == 1`: right edge dragged, `snapshot.startLeft` remains fixed.
/// - `edgeX == -1`: left edge dragged, `snapshot.startRight` remains fixed.
/// - `edgeY == 1`: bottom edge dragged, `snapshot.startTop` remains fixed.
({double dx, double? width, double? height}) computeAnchoredPanelResize({
  required AnchoredResizeSnapshot snapshot,
  required double totalDeltaDx,
  required double totalDeltaDy,
  required int edgeX,
  required int edgeY,
  required double minWidth,
  required double maxWidth,
  required double minBodyHeight,
  required double maxBodyHeight,
}) {
  final startCenter = (snapshot.startLeft + snapshot.startRight) * 0.5;
  var nextDx = startCenter - snapshot.stageCenterX;
  double? nextWidth;
  if (edgeX == 1) {
    final fixedLeft = snapshot.startLeft;
    final maxRight = math.min(
      fixedLeft + maxWidth,
      snapshot.sceneWidth - snapshot.rightPad,
    );
    final upper = math.max(fixedLeft + minWidth, maxRight);
    final newRight = (snapshot.startRight + totalDeltaDx)
        .clamp(fixedLeft + minWidth, upper)
        .toDouble();
    nextWidth = newRight - fixedLeft;
    nextDx = (fixedLeft + newRight) * 0.5 - snapshot.stageCenterX;
  } else if (edgeX == -1) {
    final fixedRight = snapshot.startRight;
    final minLeft = math.max(fixedRight - maxWidth, snapshot.leftPad);
    final lower = math.min(minLeft, fixedRight - minWidth);
    final newLeft = (snapshot.startLeft + totalDeltaDx)
        .clamp(lower, fixedRight - minWidth)
        .toDouble();
    nextWidth = fixedRight - newLeft;
    nextDx = (newLeft + fixedRight) * 0.5 - snapshot.stageCenterX;
  }

  double? nextHeight;
  if (edgeY == 1) {
    final availBody = math.max(
      minBodyHeight,
      snapshot.sceneHeight -
          snapshot.bottomPad -
          snapshot.startTop -
          snapshot.headerHeight -
          12.0,
    );
    final upperH = math.max(minBodyHeight, math.min(maxBodyHeight, availBody));
    nextHeight = (snapshot.startBodyHeight + totalDeltaDy)
        .clamp(minBodyHeight, upperH)
        .toDouble();
  }

  return (dx: nextDx, width: nextWidth, height: nextHeight);
}

/// Persistent per-output geometry store backed by [KitStore].
class DeclarativePanelGeometryStore {
  DeclarativePanelGeometryStore({KitStore? store}) : _store = store ?? kitStore;

  final KitStore _store;
  final List<void Function()> _listeners = <void Function()>[];
  Map<String, DeclarativePanelGeometry>? _cache;

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final cb in List<void Function()>.of(_listeners)) {
      cb();
    }
  }

  static String keyFor(String surfaceId, String outputName) =>
      '$surfaceId::$outputName';

  Map<String, DeclarativePanelGeometry> _load() {
    if (_cache != null) return _cache!;
    final out = <String, DeclarativePanelGeometry>{};
    final raw = _store.read()[_kPanelGeoStoreKey];
    if (raw is Map) {
      for (final entry in raw.entries) {
        final key = entry.key?.toString() ?? '';
        if (key.isEmpty) continue;
        final geo = DeclarativePanelGeometry.fromJson(entry.value);
        if (!geo.isDefault) out[key] = geo;
      }
    }
    _cache = out;
    return out;
  }

  void _flush() {
    final map = _load();
    final encoded = <String, Object?>{
      for (final entry in map.entries)
        if (!entry.value.isDefault) entry.key: entry.value.toJson(),
    };
    _store.put(_kPanelGeoStoreKey, encoded);
  }

  DeclarativePanelGeometry read(String surfaceId, String outputName) =>
      _load()[keyFor(surfaceId, outputName)] ??
      DeclarativePanelGeometry.initial;

  void save(
    String surfaceId,
    String outputName,
    DeclarativePanelGeometry geo,
  ) {
    final map = _load();
    final key = keyFor(surfaceId, outputName);
    if (geo.isDefault) {
      if (map.remove(key) == null) return;
    } else {
      if (map[key] == geo) return;
      map[key] = geo;
    }
    _flush();
    _notify();
  }

  void reset(String surfaceId, String outputName) =>
      save(surfaceId, outputName, DeclarativePanelGeometry.initial);

  /// Resets every saved panel geometry whose surfaceId ends with [suffix]
  /// (e.g. `.omni_launcher`), optionally scoped to [outputName].
  bool resetBySuffix(String suffix, {String? outputName}) {
    final map = _load();
    final toRemove = <String>[];
    for (final key in map.keys) {
      final sep = key.indexOf('::');
      if (sep <= 0) continue;
      final sid = key.substring(0, sep);
      final out = key.substring(sep + 2);
      if ((sid == suffix || sid.endsWith(suffix)) &&
          (outputName == null || out == outputName)) {
        toRemove.add(key);
      }
    }
    if (toRemove.isEmpty) return false;
    for (final key in toRemove) {
      map.remove(key);
    }
    _flush();
    _notify();
    return true;
  }
}

final DeclarativePanelGeometryStore declarativePanelGeometryStore =
    DeclarativePanelGeometryStore();
