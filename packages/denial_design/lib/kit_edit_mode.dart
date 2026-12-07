/// Pure-Dart state, undo/redo history, and screen-edge snapping math for
/// KDE Plasma 6-style Live Desktop Edit Mode across Top Bar and Dock.
///
/// Kept free of Flutter imports so unit tests run directly under `dart`.
library;

import 'dart:convert';

/// Screen edge targeted during interactive canvas edge-snap dragging.
enum KitEditSnapEdge { top, bottom, left, right }

/// Computes which screen edge a pointer at ([x], [y]) inside a screen of
/// ([width] × [height]) is closest to, using normalized distance so wide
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
/// Undo, Redo, and Revert restore Top Bar, Dock, and Desktop Widgets atomically.
class KitDesktopEditSnapshot {
  KitDesktopEditSnapshot({
    required this.barModeKey,
    required this.dockEnabled,
    required Map<String, Object?> barLayout,
    required Map<String, Object?> dockLayout,
    List<Map<String, Object?>> desktopWidgets = const <Map<String, Object?>>[],
    Map<String, Object?> desktopGeo = const <String, Object?>{},
  }) : barLayout = Map<String, Object?>.unmodifiable(barLayout),
       dockLayout = Map<String, Object?>.unmodifiable(dockLayout),
       desktopWidgets = List<Map<String, Object?>>.unmodifiable(<Map<String, Object?>>[
         for (final item in desktopWidgets)
           Map<String, Object?>.unmodifiable(item),
       ]),
       desktopGeo = Map<String, Object?>.unmodifiable(desktopGeo);

  final String barModeKey;
  final bool dockEnabled;
  final Map<String, Object?> barLayout;
  final Map<String, Object?> dockLayout;
  final List<Map<String, Object?>> desktopWidgets;
  final Map<String, Object?> desktopGeo;

  late final String _fingerprint = jsonEncode(<String, Object?>{
    'barModeKey': barModeKey,
    'dockEnabled': dockEnabled,
    'barLayout': barLayout,
    'dockLayout': dockLayout,
    'desktopWidgets': desktopWidgets,
    'desktopGeo': desktopGeo,
  });

  @override
  bool operator ==(Object other) =>
      other is KitDesktopEditSnapshot && other._fingerprint == _fingerprint;

  @override
  int get hashCode => _fingerprint.hashCode;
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
