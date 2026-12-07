/// Pure-Dart state, undo/redo history, and screen-edge snapping math for
/// KDE Plasma 6-style Live Desktop Edit Mode across Top Bar, Dock, Multi-Monitor
/// Overrides, Surface Instances, Panels, Materials, and Desktop Widgets.
///
/// Kept free of Flutter imports so unit tests run directly under `dart`.
library;

import 'dart:convert';

/// Screen edge targeted during interactive canvas edge-snap dragging.
enum KitEditSnapEdge { top, bottom, left, right }

/// Computes which screen edge a pointer at ([x], [y]) inside a screen of
/// ([width] x [height]) is closest to, using normalized distance so wide
/// ultrawide and portrait tablet displays snap symmetrically.
KitEditSnapEdge kitSnapEdgeFromPoint({
  required double x,
  required double y,
  required double width,
  required double height,
}) {
  final w = width <= 1 ? 1.0 : width;
  final h = height <= 1 ? 1.0 : height;
  final nx = (x / w).clamp(0.0, 1.0).toDouble();
  final ny = (y / h).clamp(0.0, 1.0).toDouble();
  final dTop = ny;
  final dBottom = 1.0 - ny;
  final dLeft = nx;
  final dRight = 1.0 - nx;
  var best = KitEditSnapEdge.top;
  var bestDist = dTop;
  if (dBottom < bestDist) {
    best = KitEditSnapEdge.bottom;
    bestDist = dBottom;
  }
  if (dLeft < bestDist) {
    best = KitEditSnapEdge.left;
    bestDist = dLeft;
  }
  if (dRight < bestDist) {
    best = KitEditSnapEdge.right;
  }
  return best;
}

/// Immutable shell layout snapshot captured during Live Desktop Edit Mode so
/// Undo, Redo, and Revert restore every shell layout domain atomically.
class KitDesktopEditSnapshot {
  KitDesktopEditSnapshot({
    required this.barModeKey,
    required this.dockEnabled,
    required Map<String, Object?> barLayout,
    required Map<String, Object?> dockLayout,
    List<Map<String, Object?>> desktopWidgets = const <Map<String, Object?>>[],
    Map<String, Object?> desktopGeo = const <String, Object?>{},
    List<Map<String, Object?>> surfaceInstances =
        const <Map<String, Object?>>[],
    Map<String, Object?> monitorOverrides = const <String, Object?>{},
    Map<String, Object?> dockExtraState = const <String, Object?>{},
    Map<String, Object?> panelLayoutState = const <String, Object?>{},
    Map<String, Object?> materialOverrides = const <String, Object?>{},
  }) : barLayout = _freezeMap(barLayout),
       dockLayout = _freezeMap(dockLayout),
       desktopWidgets = _freezeMapList(desktopWidgets),
       desktopGeo = _freezeMap(desktopGeo),
       surfaceInstances = _freezeMapList(surfaceInstances),
       monitorOverrides = _freezeMap(monitorOverrides),
       dockExtraState = _freezeMap(dockExtraState),
       panelLayoutState = _freezeMap(panelLayoutState),
       materialOverrides = _freezeMap(materialOverrides);

  final String barModeKey;
  final bool dockEnabled;
  final Map<String, Object?> barLayout;
  final Map<String, Object?> dockLayout;
  final List<Map<String, Object?>> desktopWidgets;
  final Map<String, Object?> desktopGeo;
  final List<Map<String, Object?>> surfaceInstances;
  final Map<String, Object?> monitorOverrides;
  final Map<String, Object?> dockExtraState;
  final Map<String, Object?> panelLayoutState;
  final Map<String, Object?> materialOverrides;

  late final String _fingerprint = jsonEncode(_canonicalize(<String, Object?>{
    'barModeKey': barModeKey,
    'dockEnabled': dockEnabled,
    'barLayout': barLayout,
    'dockLayout': dockLayout,
    'desktopWidgets': desktopWidgets,
    'desktopGeo': desktopGeo,
    'surfaceInstances': surfaceInstances,
    'monitorOverrides': monitorOverrides,
    'dockExtraState': dockExtraState,
    'panelLayoutState': panelLayoutState,
    'materialOverrides': materialOverrides,
  }));

  Map<String, Object?> toJson() => <String, Object?>{
    'barModeKey': barModeKey,
    'dockEnabled': dockEnabled,
    'barLayout': barLayout,
    'dockLayout': dockLayout,
    'desktopWidgets': desktopWidgets,
    'desktopGeo': desktopGeo,
    if (surfaceInstances.isNotEmpty) 'surfaceInstances': surfaceInstances,
    if (monitorOverrides.isNotEmpty) 'monitorOverrides': monitorOverrides,
    if (dockExtraState.isNotEmpty) 'dockExtraState': dockExtraState,
    if (panelLayoutState.isNotEmpty) 'panelLayoutState': panelLayoutState,
    if (materialOverrides.isNotEmpty) 'materialOverrides': materialOverrides,
  };

  @override
  bool operator ==(Object other) =>
      other is KitDesktopEditSnapshot && other._fingerprint == _fingerprint;

  @override
  int get hashCode => _fingerprint.hashCode;
}

Map<String, Object?> _freezeMap(Map<String, Object?> source) =>
    Map<String, Object?>.unmodifiable(<String, Object?>{
      for (final entry in source.entries)
        entry.key: _freezeValue(entry.value),
    });

List<Map<String, Object?>> _freezeMapList(List<Map<String, Object?>> items) =>
    List<Map<String, Object?>>.unmodifiable(<Map<String, Object?>>[
      for (final item in items) _freezeMap(item),
    ]);

Object? _freezeValue(Object? value) {
  if (value is Map) {
    return Map<String, Object?>.unmodifiable(<String, Object?>{
      for (final entry in value.entries)
        if (entry.key != null) entry.key.toString(): _freezeValue(entry.value),
    });
  }
  if (value is List) {
    return List<Object?>.unmodifiable(<Object?>[
      for (final item in value) _freezeValue(item),
    ]);
  }
  return value;
}

Object? _canonicalize(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((k) => k.toString()).toList()..sort();
    return <String, Object?>{
      for (final key in keys) key: _canonicalize(value[key]),
    };
  }
  if (value is List) {
    return <Object?>[for (final item in value) _canonicalize(item)];
  }
  return value;
}

/// Bounded Undo/Redo stack anchored to the baseline captured upon entering
/// Live Desktop Edit Mode.
class KitDesktopEditHistory {
  KitDesktopEditHistory(this.baseline, {this.maxDepth = 32})
    : _current = baseline;

  final KitDesktopEditSnapshot baseline;
  final int maxDepth;

  KitDesktopEditSnapshot _current;
  final List<KitDesktopEditSnapshot> _undo = <KitDesktopEditSnapshot>[];
  final List<KitDesktopEditSnapshot> _redo = <KitDesktopEditSnapshot>[];

  KitDesktopEditSnapshot get current => _current;
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  bool get isDirty => _current != baseline;
  int get undoDepth => _undo.length;
  int get redoDepth => _redo.length;

  /// Records a new state [next], skipping no-op duplicates and clearing redo.
  void record(KitDesktopEditSnapshot next) {
    if (next == _current) return;
    _undo.add(_current);
    if (_undo.length > maxDepth) {
      _undo.removeAt(0);
    }
    _current = next;
    _redo.clear();
  }

  /// Steps back one snapshot, returning it or null when at the beginning.
  KitDesktopEditSnapshot? undo() {
    if (_undo.isEmpty) return null;
    _redo.add(_current);
    _current = _undo.removeLast();
    return _current;
  }

  /// Steps forward one snapshot, returning it or null when nothing to redo.
  KitDesktopEditSnapshot? redo() {
    if (_redo.isEmpty) return null;
    _undo.add(_current);
    _current = _redo.removeLast();
    return _current;
  }

  /// Reverts directly to [baseline] (recording current state onto undo stack).
  KitDesktopEditSnapshot? revertToBaseline() {
    if (_current == baseline) return null;
    record(baseline);
    return _current;
  }
}
