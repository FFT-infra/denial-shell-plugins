/// Pure-Dart cross-surface drag-and-drop coordinator across Top Bar zones,
/// Dock, Control Centre tiles, Launcher apps, and Desktop widgets.
///
/// Kept free of Flutter and `dart:ui` imports so unit tests and
/// `kit_module_schema.dart` consumers run directly under standalone `dart`.
library;

/// Kind of shell item carried across surfaces during drag-and-drop.
enum ShellDragPayloadKind {
  barPart,
  ccTile,
  dockApp,
  dockFolder,
  dockFile,
  dockAppGroup,
  dockWidget,
  islandHost,
  desktopWidget,
  launcherApp,
}

/// Pure-Dart 2D point in logical scene coordinates.
class ShellDragPoint {
  const ShellDragPoint(this.dx, this.dy);

  static const ShellDragPoint zero = ShellDragPoint(0.0, 0.0);

  final double dx;
  final double dy;

  @override
  bool operator ==(Object other) =>
      other is ShellDragPoint && other.dx == dx && other.dy == dy;

  @override
  int get hashCode => Object.hash(dx, dy);

  @override
  String toString() => 'ShellDragPoint($dx, $dy)';
}

/// Immutable payload describing the item currently being dragged across shell
/// surfaces.
class ShellDragPayload {
  const ShellDragPayload({
    required this.kind,
    required this.id,
    this.sourceSurfaceId = '',
    this.sourceZone,
    this.sourceIndex,
    this.label = '',
    this.iconName,
    this.extra = const <String, Object?>{},
  });

  final ShellDragPayloadKind kind;
  final String id;
  final String sourceSurfaceId;
  final String? sourceZone;
  final int? sourceIndex;
  final String label;
  final String? iconName;
  final Map<String, Object?> extra;

  ShellDragPayload copyWith({
    ShellDragPayloadKind? kind,
    String? id,
    String? sourceSurfaceId,
    String? Function()? sourceZone,
    int? Function()? sourceIndex,
    String? label,
    String? Function()? iconName,
    Map<String, Object?>? extra,
  }) => ShellDragPayload(
    kind: kind ?? this.kind,
    id: id ?? this.id,
    sourceSurfaceId: sourceSurfaceId ?? this.sourceSurfaceId,
    sourceZone: sourceZone != null ? sourceZone() : this.sourceZone,
    sourceIndex: sourceIndex != null ? sourceIndex() : this.sourceIndex,
    label: label ?? this.label,
    iconName: iconName != null ? iconName() : this.iconName,
    extra: extra ?? this.extra,
  );

  @override
  bool operator ==(Object other) =>
      other is ShellDragPayload &&
      other.kind == kind &&
      other.id == id &&
      other.sourceSurfaceId == sourceSurfaceId &&
      other.sourceZone == sourceZone &&
      other.sourceIndex == sourceIndex &&
      other.label == label &&
      other.iconName == iconName;

  @override
  int get hashCode => Object.hash(
    kind,
    id,
    sourceSurfaceId,
    sourceZone,
    sourceIndex,
    label,
    iconName,
  );
}

/// Active drop hover target resolved by [ShellCrossSurfaceDragBus].
class ShellDropHover {
  const ShellDropHover({
    required this.targetSurfaceId,
    required this.targetZone,
    this.insertIndex,
    this.mergeTargetId,
    this.monitorId,
    this.outputName,
    this.isRemoveZone = false,
  });

  final String targetSurfaceId;
  final String targetZone;
  final int? insertIndex;
  final String? mergeTargetId;
  final int? monitorId;
  final String? outputName;
  final bool isRemoveZone;

  @override
  bool operator ==(Object other) =>
      other is ShellDropHover &&
      other.targetSurfaceId == targetSurfaceId &&
      other.targetZone == targetZone &&
      other.insertIndex == insertIndex &&
      other.mergeTargetId == mergeTargetId &&
      other.monitorId == monitorId &&
      other.outputName == outputName &&
      other.isRemoveZone == isRemoveZone;

  @override
  int get hashCode => Object.hash(
    targetSurfaceId,
    targetZone,
    insertIndex,
    mergeTargetId,
    monitorId,
    outputName,
    isRemoveZone,
  );
}

/// Registered drop zone on a Bar, Dock, Island, or Desktop surface.
class ShellCrossSurfaceDropTarget {
  const ShellCrossSurfaceDropTarget({
    required this.surfaceId,
    required this.zone,
    required this.accepts,
    required this.hitTest,
    required this.onDrop,
    this.monitorId,
    this.outputName,
    this.priority = 0,
  });

  final String surfaceId;
  final String zone;
  final int? monitorId;
  final String? outputName;
  final int priority;
  final bool Function(ShellDragPayload payload) accepts;
  final ShellDropHover? Function(
    ShellDragPoint globalPos,
    ShellDragPayload payload,
  ) hitTest;
  final void Function(ShellDragPayload payload, ShellDropHover hover) onDrop;
}

/// Computes the drop slot inside a bar zone along its main axis.
///
/// When [allowCenterMerge] is true and [pointerMain] lands within the center
/// 40% (`[start + 0.30 * len, end - 0.30 * len]`) of an item span, returns
/// `mergeTargetId: item.id`. Otherwise returns the nearest edge gap
/// `insertIndex` in `0..itemSpans.length`.
({int insertIndex, String? mergeTargetId}) computeCrossSurfaceBarDropSlot({
  required double pointerMain,
  required List<({String id, double start, double end})> itemSpans,
  required bool allowCenterMerge,
}) {
  if (itemSpans.isEmpty) {
    return (insertIndex: 0, mergeTargetId: null);
  }
  if (allowCenterMerge) {
    for (var i = 0; i < itemSpans.length; i++) {
      final span = itemSpans[i];
      final len = span.end - span.start;
      if (len <= 0) continue;
      final centerStart = span.start + 0.30 * len;
      final centerEnd = span.end - 0.30 * len;
      if (pointerMain >= centerStart && pointerMain <= centerEnd) {
        return (insertIndex: i, mergeTargetId: span.id);
      }
    }
  }
  final gapCount = itemSpans.length + 1;
  var bestIndex = 0;
  var bestDist = double.infinity;
  for (var i = 0; i < gapCount; i++) {
    final double gapPos;
    if (i == 0) {
      gapPos = itemSpans.first.start;
    } else if (i == itemSpans.length) {
      gapPos = itemSpans.last.end;
    } else {
      gapPos = (itemSpans[i - 1].end + itemSpans[i].start) * 0.5;
    }
    final dist = (pointerMain - gapPos).abs();
    if (dist < bestDist) {
      bestDist = dist;
      bestIndex = i;
    }
  }
  return (insertIndex: bestIndex, mergeTargetId: null);
}

/// Unified live cross-surface drag-and-drop coordinator.
class ShellCrossSurfaceDragBus {
  final Map<String, ShellCrossSurfaceDropTarget> _targets =
      <String, ShellCrossSurfaceDropTarget>{};
  final List<void Function()> _listeners = <void Function()>[];

  ShellDragPayload? _activePayload;
  ShellDragPoint? _pointer;
  ShellDropHover? _hover;
  String? _matchedTargetKey;

  ShellDragPayload? get activePayload => _activePayload;
  ShellDragPoint? get pointer => _pointer;
  ShellDropHover? get hover => _hover;
  bool get isDragging => _activePayload != null;
  int get targetCount => _targets.length;

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void notifyListeners() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  void registerTarget(String key, ShellCrossSurfaceDropTarget target) {
    _targets[key] = target;
  }

  void unregisterTarget(String key) {
    if (_targets.remove(key) != null && _matchedTargetKey == key) {
      _matchedTargetKey = null;
      if (_hover != null) {
        _hover = null;
        notifyListeners();
      }
    }
  }

  void beginDrag(ShellDragPayload payload, ShellDragPoint pointer) {
    _activePayload = payload;
    _pointer = pointer;
    _resolveHover(pointer);
    notifyListeners();
  }

  void updatePointer(ShellDragPoint pointer) {
    if (_activePayload == null) return;
    final pointerChanged = _pointer != pointer;
    _pointer = pointer;
    final hoverChanged = _resolveHover(pointer);
    if (pointerChanged || hoverChanged) {
      notifyListeners();
    }
  }

  /// Marks the active drag as hovering a drag-off remove zone when no drop
  /// target claimed [pointer].
  void markRemoveZone({
    required String sourceSurfaceId,
    String sourceZone = '',
    int? monitorId,
    String? outputName,
  }) {
    if (_activePayload == null) return;
    final next = ShellDropHover(
      targetSurfaceId: sourceSurfaceId,
      targetZone: sourceZone,
      monitorId: monitorId,
      outputName: outputName,
      isRemoveZone: true,
    );
    _matchedTargetKey = null;
    if (_hover != next) {
      _hover = next;
      notifyListeners();
    }
  }

  bool endDrag({bool commit = true}) {
    final payload = _activePayload;
    final currentHover = _hover;
    final targetKey = _matchedTargetKey;
    final target = targetKey != null ? _targets[targetKey] : null;
    final hadState =
        _activePayload != null || _pointer != null || _hover != null;

    _activePayload = null;
    _pointer = null;
    _hover = null;
    _matchedTargetKey = null;

    if (hadState) {
      notifyListeners();
    }
    if (commit &&
        payload != null &&
        currentHover != null &&
        !currentHover.isRemoveZone &&
        target != null) {
      target.onDrop(payload, currentHover);
      return true;
    }
    return false;
  }

  void cancelDrag() => endDrag(commit: false);

  bool _resolveHover(ShellDragPoint pointer) {
    final payload = _activePayload;
    if (payload == null) {
      final changed = _hover != null || _matchedTargetKey != null;
      _hover = null;
      _matchedTargetKey = null;
      return changed;
    }

    final sortedEntries = _targets.entries.toList(growable: false)
      ..sort((a, b) => b.value.priority.compareTo(a.value.priority));

    ShellDropHover? nextHover;
    String? nextKey;
    for (final entry in sortedEntries) {
      final target = entry.value;
      if (!target.accepts(payload)) continue;
      final hit = target.hitTest(pointer, payload);
      if (hit != null) {
        nextHover = hit;
        nextKey = entry.key;
        break;
      }
    }

    final changed = nextHover != _hover || nextKey != _matchedTargetKey;
    _hover = nextHover;
    _matchedTargetKey = nextKey;
    return changed;
  }
}

/// Global pure-Dart cross-surface drag-and-drop coordinator.
final ShellCrossSurfaceDragBus shellCrossSurfaceDragBus =
    ShellCrossSurfaceDragBus();
