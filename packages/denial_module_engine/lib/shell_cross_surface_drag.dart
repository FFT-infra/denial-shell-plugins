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
  file,
  text,
  window,
}

/// Semantic drop operation advertised by a hovered target so the cursor-bound
/// preview renders macOS HIG action badges (green `+`, red `x`, etc.).
enum ShellDropAction {
  none,
  move,
  copy,
  pin,
  merge,
  remove,
  stash,
  openWith,
  trash,
  switchWorkspace,
  setWallpaper,
}

/// Final outcome of a completed or cancelled drag session, driving authentic
/// macOS snap-back (invalid/cancelled drop) or evaporate (drag-off removal).
enum ShellDragEndOutcome { dropped, snapBack, evaporate, absorb }

/// Snapshot captured at drag end so overlays can animate snap-back or
/// evaporate smoothly from [from] back to [origin].
class ShellDragEndSnapshot {
  const ShellDragEndSnapshot({
    required this.payload,
    required this.from,
    required this.origin,
    required this.outcome,
    required this.sequence,
  });

  final ShellDragPayload payload;
  final ShellDragPoint from;
  final ShellDragPoint origin;
  final ShellDragEndOutcome outcome;
  final int sequence;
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

/// Pure-Dart axis-aligned rectangle in logical scene coordinates.
class ShellDragRect {
  const ShellDragRect({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  final double left;
  final double top;
  final double width;
  final double height;

  double get right => left + width;
  double get bottom => top + height;
  ShellDragPoint get center =>
      ShellDragPoint(left + width * 0.5, top + height * 0.5);

  bool contains(ShellDragPoint pt) =>
      pt.dx >= left && pt.dx <= right && pt.dy >= top && pt.dy <= bottom;

  ShellDragRect inflate(double delta) => ShellDragRect(
    left: left - delta,
    top: top - delta,
    width: width + delta * 2,
    height: height + delta * 2,
  );

  @override
  bool operator ==(Object other) =>
      other is ShellDragRect &&
      other.left == left &&
      other.top == top &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(left, top, width, height);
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

  /// Number of items carried in a multi-item drag (1 for single items).
  int get itemCount {
    final raw = extra['count'];
    if (raw is int && raw > 0) return raw;
    final list = extra['paths'];
    if (list is List && list.isNotEmpty) return list.length;
    final winIds = extra['windowIds'];
    if (winIds is List && winIds.isNotEmpty) return winIds.length;
    return 1;
  }

  /// Local file paths carried by a `file` or `dockFile` payload.
  List<String> get filePaths {
    final raw = extra['paths'];
    if (raw is List) {
      final out = <String>[];
      for (final item in raw) {
        if (item is String && item.trim().isNotEmpty) {
          out.add(item.trim());
        }
      }
      if (out.isNotEmpty) return out;
    }
    final single = extra['path'];
    if (single is String && single.trim().isNotEmpty) {
      return <String>[single.trim()];
    }
    if (kind == ShellDragPayloadKind.file && id.startsWith('/')) {
      return <String>[id];
    }
    return const <String>[];
  }

  /// Optional local image path for live thumbnail drag previews.
  String? get thumbnailPath {
    final raw = extra['thumbnailPath'];
    if (raw is String && raw.trim().isNotEmpty) return raw.trim();
    return null;
  }

  /// Optional desktop application ID for live app-icon drag previews.
  String? get appId {
    final raw = extra['appId'];
    if (raw is String && raw.trim().isNotEmpty) return raw.trim();
    if (kind == ShellDragPayloadKind.launcherApp ||
        kind == ShellDragPayloadKind.dockApp) {
      return id.trim().isEmpty ? null : id.trim();
    }
    return null;
  }

  /// Plain text payload carried by a `text` drag.
  String? get textPayload {
    final raw = extra['text'];
    if (raw is String && raw.isNotEmpty) return raw;
    if (kind == ShellDragPayloadKind.text && id.isNotEmpty) return id;
    return null;
  }

  /// Existing clipboard history entry ID for direct zero-copy native handoff.
  int? get clipboardEntryId {
    final raw = extra['clipboardEntryId'];
    return raw is int ? raw : null;
  }

  /// Optional desktop widget footprint span in grid cells `(cols, rows)`.
  ({int cols, int rows})? get widgetGridSpan {
    final c = extra['widgetCols'];
    final r = extra['widgetRows'];
    if (c is int && r is int && c > 0 && r > 0) {
      return (cols: c, rows: r);
    }
    return null;
  }

  /// Window IDs carried by a `window` drag (Stage Manager group or single preview).
  List<int> get windowIds {
    final raw = extra['windowIds'];
    if (raw is List) {
      final out = <int>[];
      for (final item in raw) {
        if (item is int) out.add(item);
      }
      if (out.isNotEmpty) return out;
    }
    final single = extra['windowId'];
    if (single is int) return <int>[single];
    return const <int>[];
  }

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
    this.action = ShellDropAction.none,
    this.actionLabel,
  });

  final String targetSurfaceId;
  final String targetZone;
  final int? insertIndex;
  final String? mergeTargetId;
  final int? monitorId;
  final String? outputName;
  final bool isRemoveZone;
  final ShellDropAction action;
  final String? actionLabel;

  @override
  bool operator ==(Object other) =>
      other is ShellDropHover &&
      other.targetSurfaceId == targetSurfaceId &&
      other.targetZone == targetZone &&
      other.insertIndex == insertIndex &&
      other.mergeTargetId == mergeTargetId &&
      other.monitorId == monitorId &&
      other.outputName == outputName &&
      other.isRemoveZone == isRemoveZone &&
      other.action == action &&
      other.actionLabel == actionLabel;

  @override
  int get hashCode => Object.hash(
    targetSurfaceId,
    targetZone,
    insertIndex,
    mergeTargetId,
    monitorId,
    outputName,
    isRemoveZone,
    action,
    actionLabel,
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
  ShellDragPoint? _origin;
  ShellDragPoint? _pointer;
  ShellDragRect? _sourceBounds;
  double _sourceYieldMargin = 14.0;
  bool _sourceYielded = false;
  bool _copyModifierActive = false;
  ShellDropHover? _hover;
  String? _matchedTargetKey;
  String? _springLoadTargetKey;
  double _springLoadProgress = 0.0;
  bool _nativeHandoffPending = false;
  bool _nativeMirrorActive = false;
  bool _nativeOverExternalWindow = false;
  String? _nativeCursorShape;
  ShellDragEndSnapshot? _lastEnded;
  int _endSequence = 0;

  ShellDragPayload? get activePayload => _activePayload;
  ShellDragPoint? get origin => _origin;
  ShellDragPoint? get pointer => _pointer;
  ShellDragRect? get sourceBounds => _sourceBounds;
  bool get isSourceYieldedAny => _activePayload != null && _sourceYielded;
  bool get isCopyModifierActive => _copyModifierActive;
  ShellDropHover? get hover => _hover;
  String? get springLoadTargetKey => _springLoadTargetKey;
  double get springLoadProgress => _springLoadProgress;
  bool get isNativeHandoffPending => _nativeHandoffPending;
  bool get isNativeMirrorActive => _nativeMirrorActive;
  bool get isNativeOverExternalWindow => _nativeOverExternalWindow;
  bool get isNativeHandoffActive =>
      _nativeHandoffPending || _nativeMirrorActive;
  String? get nativeCursorShape => _nativeCursorShape;
  ShellDragEndSnapshot? get lastEnded => _lastEnded;
  bool get isDragging => _activePayload != null;
  int get targetCount => _targets.length;

  /// Returns whether transient source surface [surfaceId] should yield
  /// (fade out and pass pointer through) so drop targets beneath are visible.
  bool isSourceYielded(String surfaceId) =>
      _activePayload != null &&
      _sourceYielded &&
      _activePayload!.sourceSurfaceId == surfaceId;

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

  void beginDrag(
    ShellDragPayload payload,
    ShellDragPoint pointer, {
    ShellDragPoint? origin,
    ShellDragRect? sourceBounds,
    double yieldMargin = 14.0,
    bool copyModifierActive = false,
  }) {
    _activePayload = payload;
    _origin = origin ?? pointer;
    _pointer = pointer;
    _sourceBounds = sourceBounds;
    _sourceYieldMargin = yieldMargin < 0.0 ? 0.0 : yieldMargin;
    _sourceYielded =
        sourceBounds != null &&
        !sourceBounds.inflate(_sourceYieldMargin).contains(pointer);
    _copyModifierActive = copyModifierActive;
    _springLoadTargetKey = null;
    _springLoadProgress = 0.0;
    _nativeHandoffPending = false;
    _nativeMirrorActive = false;
    _nativeOverExternalWindow = false;
    _nativeCursorShape = null;
    _resolveHover(pointer);
    notifyListeners();
  }

  /// Updates live keyboard copy-modifier intent (Option/Alt or Ctrl) during an
  /// active drag so badges and drop targets reflect Move vs Copy consistently.
  void setCopyModifierActive(bool active) {
    if (_activePayload == null || _copyModifierActive == active) return;
    _copyModifierActive = active;
    final pt = _pointer;
    if (pt != null) _resolveHover(pt);
    notifyListeners();
  }

  /// Marks that a compositor-owned Wayland drag handoff is in flight so
  /// originating Flutter gesture cancellations do not prematurely kill the
  /// shared drag ghost.
  void setNativeHandoffPending(bool pending) {
    if (_nativeHandoffPending == pending) return;
    _nativeHandoffPending = pending;
    notifyListeners();
  }

  /// Promotes the active drag into compositor-mirrored mode where live cursor
  /// coordinates come from the Wayland compositor while the Flutter ghost stays
  /// visible over external application windows until release.
  void setNativeMirrorActive(bool active, {bool overExternalWindow = true}) {
    if (_nativeMirrorActive == active &&
        _nativeOverExternalWindow == (active && overExternalWindow) &&
        !_nativeHandoffPending) {
      return;
    }
    _nativeHandoffPending = false;
    _nativeMirrorActive = active;
    _nativeOverExternalWindow = active && overExternalWindow;
    if (!active) _nativeCursorShape = null;
    notifyListeners();
  }

  /// Updates whether the mirrored native Wayland drag cursor is currently over
  /// an external application window so badges reflect real drop eligibility.
  void setNativeOverExternalWindow(bool overExternalWindow) {
    if (_nativeOverExternalWindow == overExternalWindow) return;
    _nativeOverExternalWindow = overExternalWindow;
    notifyListeners();
  }

  /// Updates the active Wayland DnD cursor shape reported by the compositor
  /// (e.g. `dnd-copy`, `dnd-move`, `no-drop`) during native mirror mode.
  void setNativeCursorShape(String? shape) {
    final normalized = shape?.trim().toLowerCase();
    final next = (normalized == null || normalized.isEmpty) ? null : normalized;
    if (_nativeCursorShape == next) return;
    _nativeCursorShape = next;
    notifyListeners();
  }

  /// Reports spring-loading progress (`0.0..1.0`) for a hovered spring-loaded
  /// target (e.g., workspace pill, Dock folder, Dock app) so the drag preview
  /// and target can render synchronized macOS spring-load feedback.
  void setSpringLoadProgress(String? targetKey, double progress) {
    final clamped = progress.clamp(0.0, 1.0).toDouble();
    final nextKey = clamped <= 0.001 ? null : targetKey;
    if (nextKey == _springLoadTargetKey &&
        (clamped - _springLoadProgress).abs() < 0.01) {
      return;
    }
    _springLoadTargetKey = nextKey;
    _springLoadProgress = nextKey == null ? 0.0 : clamped;
    notifyListeners();
  }

  void updatePointer(ShellDragPoint pointer) {
    if (_activePayload == null) return;
    final pointerChanged = _pointer != pointer;
    _pointer = pointer;
    var yieldChanged = false;
    if (_sourceBounds != null &&
        !_sourceYielded &&
        !_sourceBounds!.inflate(_sourceYieldMargin).contains(pointer)) {
      _sourceYielded = true;
      yieldChanged = true;
    }
    final hoverChanged = _resolveHover(pointer);
    if (hoverChanged &&
        _springLoadTargetKey != null &&
        _springLoadTargetKey != _matchedTargetKey) {
      _springLoadTargetKey = null;
      _springLoadProgress = 0.0;
    }
    if (pointerChanged || hoverChanged || yieldChanged) {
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
      action: ShellDropAction.remove,
    );
    _matchedTargetKey = null;
    _springLoadTargetKey = null;
    _springLoadProgress = 0.0;
    if (_hover != next) {
      _hover = next;
      notifyListeners();
    }
  }

  bool endDrag({bool commit = true, ShellDragEndOutcome? outcomeOverride}) {
    final payload = _activePayload;
    final currentOrigin = _origin ?? _pointer ?? ShellDragPoint.zero;
    final currentPointer = _pointer ?? currentOrigin;
    final currentHover = _hover;
    final targetKey = _matchedTargetKey;
    final target = targetKey != null ? _targets[targetKey] : null;
    final hadState =
        _activePayload != null || _pointer != null || _hover != null;

    final willDrop =
        commit &&
        payload != null &&
        currentHover != null &&
        !currentHover.isRemoveZone &&
        target != null;

    if (payload != null) {
      final outcome =
          outcomeOverride ??
          (willDrop
              ? ShellDragEndOutcome.dropped
              : (currentHover?.isRemoveZone == true
                    ? ShellDragEndOutcome.evaporate
                    : ShellDragEndOutcome.snapBack));
      _lastEnded = ShellDragEndSnapshot(
        payload: payload,
        from: currentPointer,
        origin: currentOrigin,
        outcome: outcome,
        sequence: ++_endSequence,
      );
    }

    _activePayload = null;
    _origin = null;
    _pointer = null;
    _sourceBounds = null;
    _sourceYieldMargin = 14.0;
    _sourceYielded = false;
    _copyModifierActive = false;
    _hover = null;
    _matchedTargetKey = null;
    _springLoadTargetKey = null;
    _springLoadProgress = 0.0;
    _nativeHandoffPending = false;
    _nativeMirrorActive = false;
    _nativeOverExternalWindow = false;
    _nativeCursorShape = null;

    if (hadState) {
      notifyListeners();
    }
    if (willDrop) {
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
