/// Per-instance pure-Dart runtime buckets stored inside [ShellSurfaceRuntimeStore]
/// to isolate tray collapse state, dock runtime links, bar mode, and edge
/// reservations per `surfaceId` with zero global UI singletons.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_panel_place.dart' show KitEdge;
import 'package:denial_design/kit_store.dart' show kitStore;

import 'kit_reserve.dart'
    show KitBarMode, KitHostState, KitReservationOwner, barModeInForce;

/// Instance-isolated tray fold state replacing global `TrayFoldBus`.
class ShellTrayFoldState {
  ShellTrayFoldState(this.surfaceId);

  final String surfaceId;
  final List<void Function()> _listeners = <void Function()>[];

  int _toggleRev = 0;
  int _alwaysHiddenRev = 0;
  int _searchRev = 0;
  int _focusRev = 0;
  bool _arrangeMode = false;
  bool _inlineExpanded = false;
  bool _draggingActive = false;
  bool _popupAlwaysHidden = false;
  ({double dx, double dy})? _lastPointerGlobal;
  Map<String, DateTime> _tempShown = const <String, DateTime>{};
  Timer? _pruneTimer;

  int get toggleRev => _toggleRev;
  int get alwaysHiddenRev => _alwaysHiddenRev;
  int get searchRev => _searchRev;
  int get focusRev => _focusRev;
  bool get arrangeMode => _arrangeMode;
  bool get inlineExpanded => _inlineExpanded;
  bool get draggingActive => _draggingActive;
  bool get popupAlwaysHidden => _popupAlwaysHidden;
  ({double dx, double dy})? get lastPointerGlobal => _lastPointerGlobal;
  Map<String, DateTime> get tempShown => _tempShown;

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  void toggle() {
    _toggleRev++;
    _notify();
  }

  void toggleAlwaysHidden() {
    _alwaysHiddenRev++;
    _notify();
  }

  void openSearch() {
    _searchRev++;
    _notify();
  }

  void notifyFocusChanged() {
    _focusRev++;
    _notify();
  }

  void toggleArrangeMode() {
    _arrangeMode = !_arrangeMode;
    _notify();
  }

  void setArrangeMode(bool next) {
    if (_arrangeMode == next) return;
    _arrangeMode = next;
    _notify();
  }

  void setInlineExpanded(bool next) {
    if (_inlineExpanded == next) return;
    _inlineExpanded = next;
    _notify();
  }

  void setDraggingActive(bool next) {
    if (_draggingActive == next) return;
    _draggingActive = next;
    _notify();
  }

  void setPopupAlwaysHidden(bool next) {
    if (_popupAlwaysHidden == next) return;
    _popupAlwaysHidden = next;
    _notify();
  }

  void setLastPointerGlobal(double? dx, double? dy) {
    _lastPointerGlobal = dx != null && dy != null ? (dx: dx, dy: dy) : null;
  }

  /// Temporarily promotes [canonicalKey] to the visible bar strip for [seconds].
  void tempShow(String canonicalKey, int seconds) {
    if (canonicalKey.isEmpty || seconds <= 0) return;
    final now = DateTime.now();
    final next = <String, DateTime>{
      for (final e in _tempShown.entries)
        if (e.value.isAfter(now)) e.key: e.value,
    };
    next[canonicalKey] = now.add(Duration(seconds: seconds));
    _tempShown = Map<String, DateTime>.unmodifiable(next);
    _schedulePrune();
    _notify();
  }

  bool isTempShown(String canonicalKey) {
    final until = _tempShown[canonicalKey];
    return until != null && until.isAfter(DateTime.now());
  }

  void _schedulePrune() {
    _pruneTimer?.cancel();
    if (_tempShown.isEmpty) return;
    final now = DateTime.now();
    DateTime? soonest;
    for (final until in _tempShown.values) {
      if (until.isAfter(now) && (soonest == null || until.isBefore(soonest))) {
        soonest = until;
      }
    }
    if (soonest == null) {
      _tempShown = const <String, DateTime>{};
      return;
    }
    final wait = soonest.difference(now) + const Duration(milliseconds: 50);
    _pruneTimer = Timer(wait, () {
      final t = DateTime.now();
      final kept = <String, DateTime>{
        for (final e in _tempShown.entries)
          if (e.value.isAfter(t)) e.key: e.value,
      };
      _tempShown = Map<String, DateTime>.unmodifiable(kept);
      _schedulePrune();
      _notify();
    });
  }

  void dispose() {
    _pruneTimer?.cancel();
    _listeners.clear();
  }
}

/// Instance-scoped Dock runtime state & cross-plugin mutation channel
/// replacing global `kitDock` / `kitHosts` singletons.
class ShellDockSurfaceRuntime {
  ShellDockSurfaceRuntime(this.surfaceId, {void Function()? onHostStateChanged})
    : _onHostStateChanged = onHostStateChanged;

  final String surfaceId;
  final void Function()? _onHostStateChanged;
  final List<void Function()> _listeners = <void Function()>[];

  Map<String, Object?>? _layout;
  Map<String, Object?> _extras = const <String, Object?>{};
  final List<void Function(Map<String, Object?> changes)> _attachments =
      <void Function(Map<String, Object?> changes)>[];
  final List<void Function(Map<String, Object?> changes)> _passiveAttachments =
      <void Function(Map<String, Object?> changes)>[];
  Map<String, Object?>? _pending;
  KitHostState? _hostState;
  final Map<String, KitHostState> _hostStatesByOutput =
      <String, KitHostState>{};

  Map<String, Object?>? get layout => _layout;
  Map<String, Object?> get extras => _extras;
  KitHostState? get hostState => _hostState;
  Map<String, KitHostState> get hostStatesByOutput =>
      Map<String, KitHostState>.unmodifiable(_hostStatesByOutput);

  /// Returns per-output dock host state when recorded, falling back to the
  /// default [hostState].
  KitHostState? hostStateForOutput(String outputName) =>
      _hostStatesByOutput[outputName] ?? _hostState;

  bool get attached =>
      _attachments.isNotEmpty || _passiveAttachments.isNotEmpty;

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  void publish(Map<String, Object?> layout, {Map<String, Object?>? extras}) {
    final nextExtras = extras == null
        ? _extras
        : Map<String, Object?>.unmodifiable(extras);
    if (_same(_layout, layout) && _same(_extras, nextExtras)) return;
    _layout = Map<String, Object?>.unmodifiable(layout);
    _extras = nextExtras;
    _notify();
  }

  void reportHostState(
    KitHostState? state, {
    String? outputName,
    bool updateDefault = false,
  }) {
    final cleanOutput = outputName?.trim();
    var changed = false;
    if (cleanOutput != null && cleanOutput.isNotEmpty) {
      if (state == null) {
        changed = _hostStatesByOutput.remove(cleanOutput) != null;
      } else if (_hostStatesByOutput[cleanOutput] != state) {
        _hostStatesByOutput[cleanOutput] = state;
        changed = true;
      }
      if (updateDefault && _hostState != state) {
        _hostState = state;
        changed = true;
      }
    } else if (_hostState != state) {
      _hostState = state;
      changed = true;
    }
    if (changed) {
      _notify();
      _onHostStateChanged?.call();
    }
  }

  /// Attaches a dock host to this runtime bucket.
  ///
  /// Hosts that actually apply dock layout maps (e.g. `DockContainer`) pass
  /// [consumesLayout] = `true` (default). Presence-only hosts (e.g. standalone
  /// Windows 11 `FluentTaskbarSurface`) pass [consumesLayout] = `false` so
  /// [attached] stays `true` for the anti-brick guard while [apply] still
  /// queues pending layout updates for the next layout-consuming dock host.
  void attach(
    void Function(Map<String, Object?> changes) apply, {
    bool consumesLayout = true,
  }) {
    if (!consumesLayout) {
      if (!_passiveAttachments.contains(apply)) {
        _passiveAttachments.add(apply);
      }
      return;
    }
    if (!_attachments.contains(apply)) {
      _attachments.add(apply);
    }
    final pending = _pending;
    _pending = null;
    if (pending != null) apply(pending);
  }

  void detach(void Function(Map<String, Object?> changes) apply) {
    final removedActive = _attachments.remove(apply);
    final removedPassive = _passiveAttachments.remove(apply);
    if (!removedActive && !removedPassive) return;
    if (_attachments.isEmpty && _passiveAttachments.isEmpty && _pending == null) {
      _layout = null;
      _notify();
    }
  }

  void apply(Map<String, Object?> changes) {
    _layout = Map<String, Object?>.unmodifiable(<String, Object?>{
      ...?_layout,
      ...changes,
    });
    if (_attachments.isEmpty) {
      _pending = <String, Object?>{...?_pending, ...changes};
      return;
    }
    _attachments.first(changes);
  }

  static bool _same(Object? a, Object? b) {
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final key in a.keys) {
        if (!b.containsKey(key) || !_same(a[key], b[key])) return false;
      }
      return true;
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var index = 0; index < a.length; index++) {
        if (!_same(a[index], b[index])) return false;
      }
      return true;
    }
    return a == b;
  }
}

/// Persisted primary bar display mode (`shown | islandOnly | hidden`) + startup
/// dock-await grace state, replacing global `kitBarMode` / `kitDockAwaited`.
class ShellBarModeState {
  ShellBarModeState() : _mode = KitBarMode.parse(kitStore.read()['bar']);

  KitBarMode _mode;
  bool _dockAwaited = true;
  final List<void Function()> _listeners = <void Function()>[];

  KitBarMode get mode => _mode;
  bool get dockAwaited => _dockAwaited;

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  bool setMode(KitBarMode next) {
    if (next == _mode) return false;
    _mode = next;
    kitStore.put('bar', next.key);
    _notify();
    return true;
  }

  bool setDockAwaited(bool next) {
    if (next == _dockAwaited) return false;
    _dockAwaited = next;
    _notify();
    return true;
  }

  KitBarMode effective({required bool dockEnabled, required bool dockAttached}) =>
      barModeInForce(_mode, dock: dockEnabled && (dockAttached || _dockAwaited));
}

/// Immutable per-surface edge reservation snapshot identified by generic
/// [ownerId] (`'bar'`, `'dock'`, or any declarative `surfaceId`) and optional
/// [surfaceId], keeping internal surface avoidance decoupled from aggregated
/// compositor edge totals.
class ShellSurfaceReservationSnapshot {
  const ShellSurfaceReservationSnapshot({
    required this.ownerId,
    required this.edge,
    required this.thickness,
    this.surfaceId = '',
    this.edgeOffset = 0.0,
    this.stacks = true,
    this.outputNames = const <String>[],
  });

  final String ownerId;
  final KitEdge edge;
  final double thickness;
  final String surfaceId;
  final double edgeOffset;
  final bool stacks;
  final List<String> outputNames;

  bool appliesToOutput(String outputName) =>
      outputName.isEmpty ||
      outputNames.isEmpty ||
      outputNames.contains(outputName);

  static bool listEquals(
    List<ShellSurfaceReservationSnapshot> a,
    List<ShellSurfaceReservationSnapshot> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final x = a[i];
      final y = b[i];
      if (x.ownerId != y.ownerId ||
          x.surfaceId != y.surfaceId ||
          x.edge != y.edge ||
          x.stacks != y.stacks ||
          (x.thickness - y.thickness).abs() > 1e-4 ||
          (x.edgeOffset - y.edgeOffset).abs() > 1e-4 ||
          x.outputNames.length != y.outputNames.length) {
        return false;
      }
      for (var j = 0; j < x.outputNames.length; j++) {
        if (x.outputNames[j] != y.outputNames[j]) return false;
      }
    }
    return true;
  }

  /// Accumulates non-dock reservations along [edge] for [outputName].
  static double barThicknessForEdge(
    List<ShellSurfaceReservationSnapshot> snapshots,
    KitEdge edge, {
    String? outputName,
  }) {
    final out = outputName?.trim() ?? '';
    var running = 0.0;
    for (final r in snapshots) {
      if (r.ownerId == KitReservationOwner.dock || r.edge != edge) continue;
      if (!r.appliesToOutput(out) || r.thickness <= 0) continue;
      running = r.stacks
          ? running + r.thickness
          : math.max(running, r.thickness);
    }
    return running;
  }

  /// Effective inward inset on [edge] that [surfaceId] should stay clear of
  /// without ever counting itself.
  static double reservedEdgeInsetFor(
    List<ShellSurfaceReservationSnapshot> snapshots,
    KitEdge edge, {
    String? outputName,
    String? surfaceId,
  }) {
    final out = outputName?.trim() ?? '';
    final sid = surfaceId?.trim() ?? '';
    final nonDock = barThicknessForEdge(snapshots, edge, outputName: out);
    ShellSurfaceReservationSnapshot? own;
    var otherRunning = 0.0;
    for (final r in snapshots) {
      if (r.edge != edge || !r.appliesToOutput(out)) continue;
      final isSelf =
          sid.isNotEmpty &&
          (r.surfaceId == sid ||
              (sid == 'primary' &&
                  r.ownerId == KitReservationOwner.dock &&
                  own == null));
      if (isSelf) {
        own = r;
        continue;
      }
      if (r.thickness > 0) {
        otherRunning = r.stacks
            ? otherRunning + r.thickness
            : math.max(otherRunning, r.thickness);
      }
    }
    if (own != null) return math.max(nonDock, own.edgeOffset);
    return sid.isNotEmpty ? math.max(nonDock, otherRunning) : nonDock;
  }
}
