import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_pressable.dart' show touchInput;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/drops.dart';
import 'package:denial_flutter_sdk/state.dart' show denialBridgeProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dock_drop_logic.dart';
import 'dock_file_drop.dart';
import 'dock_file_picker.dart';
import 'dock_layout.dart';
import 'dock_motion.dart';
import 'dock_preferences.dart';

typedef DockFolderTriggers = ({
  ValueNotifier<int> springOpen,
  ValueNotifier<int> springClose,
  ValueNotifier<int> refresh,
});

/// Drag payload for internal right-zone reordering of folders and shortcuts.
class DockAccessoryDragItem {
  const DockAccessoryDragItem(this.key);
  final String key;
}

/// Coordinates right-zone parting gap animations for external Wayland file
/// drops and internal mixed-accessory drag-to-reorder (folders, files, and
/// shortcuts, excluding Trash and left-side Apps).
class DockAccessoryPartingController extends ChangeNotifier {
  DockAccessoryPartingController({required VoidCallback onNeedsTick})
    : _onNeedsTick = onNeedsTick;

  final VoidCallback _onNeedsTick;
  final externalDragActive = ValueNotifier<bool>(false);
  final _folders = <String, DockFolderTriggers>{};
  final _hoveredFolders = <String>{};
  GlobalKey? _hostKey;
  bool _vertical = false, _isBarSpread = false, _extrasLeading = false;
  DockLayoutFrame? _frame;
  List<int> _accSlots = const [];
  List<String> _accKeys = const [];
  List<double> _restCenters = const [];
  Set<int> _folderSlots = const {};
  int _virtualBoundary = 0, _targetInsertSlot = 0, _rearmEpoch = 0;
  double _slotStep = 56.0, _openness = 0.0, _opennessTarget = 0.0, _animatedInsertSlot = 0.0;
  bool _zoneHovered = false, _dropHovered = false, _inFolderCenter = false, _syncPending = false;
  String? _reorderKey;
  int _dragFrom = -1, _dragTarget = -1;
  double _animatedReorderSlot = 0.0;
  Offset? _lastReorderPointer;

  bool get isReordering => _reorderKey != null;
  String? get activeReorderKey => _reorderKey;
  bool get isActive => _reorderKey != null || _openness > 0.001 || _opennessTarget > 0.001;
  double get openness => _openness;
  int get rearmEpoch => _rearmEpoch;
  bool get isFolderSuppressed => _hoveredFolders.isNotEmpty || _inFolderCenter;
  double get partedCapsuleStart => (_frame?.capsuleStart ?? 0.0) + computeFrameOffsets().capsuleStartDelta;
  bool get isExternalPartingVisible =>
      _reorderKey == null && externalDragActive.value && (_zoneHovered || _dropHovered) && !isFolderSuppressed;

  void attachHostKey(GlobalKey key, {required bool vertical}) {
    _hostKey = key;
    _vertical = vertical;
  }

  DockFolderTriggers folderTriggersFor(String path) => _folders.putIfAbsent(
    normalizeFolderPath(path),
    () => (springOpen: ValueNotifier(0), springClose: ValueNotifier(0), refresh: ValueNotifier(0)),
  );
  void triggerFolderSpringOpen(String path) => folderTriggersFor(path).springOpen.value++;
  void triggerFolderSpringClose(String path) => folderTriggersFor(path).springClose.value++;
  void triggerFolderRefresh(String path) => folderTriggersFor(path).refresh.value++;

  /// Syncs un-parted frame geometry during [DockContainer] layout.
  void syncFrame({
    required DockLayoutFrame frame, required List<int> accessorySlotIndices, required List<String> accessoryKeys,
    required Set<int> folderSlotIndices, required int virtualBoundarySlotIndex, required double slotStep,
    required bool isBarSpread, required bool extrasLeading,
  }) {
    _frame = frame;
    _accSlots = accessorySlotIndices;
    _accKeys = accessoryKeys;
    _restCenters = [for (final i in accessorySlotIndices) frame.slots[i].restCenter];
    _folderSlots = folderSlotIndices;
    _virtualBoundary = virtualBoundarySlotIndex;
    _slotStep = slotStep;
    _isBarSpread = isBarSpread;
    _extrasLeading = extrasLeading;
    _targetInsertSlot = _targetInsertSlot.clamp(0, accessorySlotIndices.length);
  }

  void setExternalDragActive(bool active) {
    if (externalDragActive.value == active) return;
    externalDragActive.value = active;
    if (!active) { onExternalDragEnded(); } else { notifyListeners(); }
  }

  void setFolderExternalHovered(String path, bool hovered) {
    final wasSuppressed = isFolderSuppressed;
    final norm = normalizeFolderPath(path);
    hovered ? _hoveredFolders.add(norm) : _hoveredFolders.remove(norm);
    if (wasSuppressed && !isFolderSuppressed && _zoneHovered && externalDragActive.value) _rearmEpoch++;
    _syncOpenness(); notifyListeners();
  }

  void updateExternalPointer(double surfaceMain) {
    final frame = _frame;
    if (frame == null || !externalDragActive.value || _reorderKey != null) return;
    final p = computeFrameOffsets();
    final inFolder = _hitsFolderCenter(surfaceMain, frame, p.offsets);
    final zone = _zoneBoundsSurface(frame, p);
    final inZone = surfaceMain >= zone.start && surfaceMain <= zone.end;
    final visualCenters = <double>[
      for (final i in _accSlots)
        frame.slots[i].center + (i < p.offsets.length ? p.offsets[i] : 0.0),
    ];
    final nextSlot = DockAccessoryPartingMath.computePartedInsertIndex(
      restCenters: _restCenters,
      visualCenters: visualCenters,
      pointerMain: surfaceMain,
      currentSlot: _targetInsertSlot,
      openness: _openness,
    );
    final wasSuppressed = isFolderSuppressed;
    final changed = _zoneHovered != inZone || _targetInsertSlot != nextSlot || _inFolderCenter != inFolder;
    _inFolderCenter = inFolder; _zoneHovered = inZone; _targetInsertSlot = nextSlot;
    if (inZone && !isFolderSuppressed && _openness <= 0.001) _animatedInsertSlot = nextSlot.toDouble();
    if (wasSuppressed && !isFolderSuppressed && inZone) _rearmEpoch++;
    _syncOpenness();
    if (changed) notifyListeners();
  }

  void setZoneTargetHovered(bool hovered) {
    if (_dropHovered == hovered) return;
    _dropHovered = hovered;
    if (hovered && _openness <= 0.001) _animatedInsertSlot = _targetInsertSlot.toDouble();
    if (_syncPending) return;
    _syncPending = true;
    SchedulerBinding.instance.addPostFrameCallback((_) { _syncPending = false; _syncOpenness(); notifyListeners(); });
  }

  void onExternalDragEnded({bool exitOnly = false}) {
    if (exitOnly && !_zoneHovered && !_dropHovered && !_inFolderCenter) return;
    _zoneHovered = _dropHovered = _inFolderCenter = false;
    if (!exitOnly) _hoveredFolders.clear();
    _syncOpenness(); notifyListeners();
  }

  void _syncOpenness() {
    final want = _reorderKey != null || (externalDragActive.value && (_zoneHovered || _dropHovered) && !isFolderSuppressed);
    final next = want ? 1.0 : 0.0;
    final targetSlot = (_reorderKey != null ? _dragTarget : _targetInsertSlot).toDouble();
    final currentSlot = _reorderKey != null ? _animatedReorderSlot : _animatedInsertSlot;
    if ((_opennessTarget - next).abs() > 0.001) {
      _opennessTarget = next;
      _onNeedsTick();
    } else if ((_openness - next).abs() > 0.001 ||
        (next > 0.001 && (currentSlot - targetSlot).abs() > 0.001)) {
      _onNeedsTick();
    }
  }

  void beginInternalReorder({required String key, required Offset globalPos}) {
    final idx = _accKeys.indexOf(key);
    if (idx < 0) return;
    _reorderKey = key; _dragFrom = _dragTarget = idx; _animatedReorderSlot = idx.toDouble();
    _lastReorderPointer = globalPos; _openness = _opennessTarget = 1.0;
    _onNeedsTick(); notifyListeners();
  }

  void updateInternalReorder(Offset globalPos) {
    if (_reorderKey == null || !globalPos.dx.isFinite || !globalPos.dy.isFinite || (globalPos.dx == 0 && globalPos.dy == 0)) return;
    _lastReorderPointer = globalPos;
    if (_restCenters.length <= 1) return;
    final box = _hostKey?.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final local = box.globalToLocal(globalPos);
    final next = DockAccessoryPartingMath.computeReorderTargetIndex(
      restCenters: _restCenters, pointerMain: partedCapsuleStart + (_vertical ? local.dy : local.dx), draggedIndex: _dragFrom,
    );
    if (next != _dragTarget) { _dragTarget = next; _onNeedsTick(); notifyListeners(); }
  }

  void endInternalReorder(WidgetRef ref, {required bool commit, required double corridorMargin}) {
    final key = _reorderKey, from = _dragFrom, to = _dragTarget, pointer = _lastReorderPointer;
    final box = _hostKey?.currentContext?.findRenderObject();
    final inCorridor = pointer == null || box is! RenderBox || !box.hasSize ||
        (Offset.zero & box.size).inflate(corridorMargin).contains(box.globalToLocal(pointer));
    _reorderKey = null; _dragFrom = _dragTarget = -1; _lastReorderPointer = null; _openness = _opennessTarget = 0.0;
    notifyListeners();
    if (commit && inCorridor && key != null && from >= 0 && to >= 0 && to != from) {
      unawaited(ref.read(dockSettingsProvider.notifier).reorderAccessory(key, to));
    }
  }

  bool advance(double dt, {required DockMotion motion}) {
    final nextOpen = motion.advance(_openness, _opennessTarget, dt, responseSeconds: 0.065);
    _openness = (nextOpen - _opennessTarget).abs() < 1e-3 ? _opennessTarget : nextOpen;
    final target = (_reorderKey != null ? _dragTarget : _targetInsertSlot).toDouble();
    if (_reorderKey != null) {
      final next = motion.advance(_animatedReorderSlot, target, dt, responseSeconds: 0.055);
      _animatedReorderSlot = (next - target).abs() < 1e-3 ? target : next;
      return _openness == _opennessTarget && _animatedReorderSlot == target;
    }
    if (_openness > 0.0001) {
      final next = motion.advance(_animatedInsertSlot, target, dt, responseSeconds: 0.055);
      _animatedInsertSlot = (next - target).abs() < 1e-3 ? target : next;
    } else if (_opennessTarget == 0.0) { _animatedInsertSlot = target; }
    return _openness == _opennessTarget && (_openness == 0.0 || _animatedInsertSlot == target);
  }

  ({double capsuleStartDelta, double extentDelta, List<double> offsets}) computeFrameOffsets() {
    final count = _frame?.slots.length ?? 0;
    if (_reorderKey != null && _dragFrom >= 0) {
      return (capsuleStartDelta: 0.0, extentDelta: 0.0, offsets: DockAccessoryPartingMath.computeReorderOffsets(
        slotCount: count, accessorySlotIndices: _accSlots, draggedAccessoryIndex: _dragFrom,
        animatedTargetSlot: _animatedReorderSlot, openness: _openness, slotStep: _slotStep,
      ));
    }
    return DockAccessoryPartingMath.computeExternalParting(
      slotCount: count, accessorySlotIndices: _accSlots, virtualBoundarySlotIndex: _virtualBoundary,
      animatedInsertSlot: _animatedInsertSlot, openness: _openness, slotStep: _slotStep,
      isBarSpread: _isBarSpread, extrasLeading: _extrasLeading,
    );
  }

  ({double start, double end, double? gapCenter}) overlayMetricsInCapsule() {
    final frame = _frame;
    if (frame == null) return (start: 0.0, end: 0.0, gapCenter: null);
    final p = computeFrameOffsets();
    final pStart = frame.capsuleStart + p.capsuleStartDelta, pExtent = frame.extent + p.extentDelta;
    final zone = _zoneBoundsSurface(frame, p);
    final start = (zone.start - pStart).clamp(0.0, pExtent), end = (zone.end - pStart).clamp(0.0, pExtent);
    double? gap;
    if (isExternalPartingVisible && _openness > 0.02) {
      double edge(int i, bool right) => frame.slots[i].center + p.offsets[i] + (right ? frame.slots[i].half : -frame.slots[i].half) - pStart;
      final k = _accSlots.length;
      if (k == 0) {
        final s = _virtualBoundary.clamp(0, frame.slots.length);
        gap = frame.slots.isEmpty ? pExtent * 0.5 : (s == 0 ? edge(0, false) - 0.5 * _slotStep * _openness
            : (s >= frame.slots.length ? edge(frame.slots.length - 1, true) + 0.5 * _slotStep * _openness
            : 0.5 * (edge(s - 1, true) + edge(s, false))));
      } else {
        final sp = _animatedInsertSlot.clamp(0.0, k.toDouble());
        gap = sp <= 0.001 ? edge(_accSlots.first, false) - 0.5 * _slotStep * _openness
            : (sp >= k - 0.001 ? edge(_accSlots.last, true) + 0.5 * _slotStep * _openness
            : 0.5 * (edge(_accSlots[sp.floor().clamp(0, k - 2)], true) + edge(_accSlots[sp.floor().clamp(0, k - 2) + 1], false)));
      }
    }
    return (start: start, end: end, gapCenter: gap);
  }

  Future<void> handleExternalDrop(WidgetRef ref, ApplicationDrop drop, {required bool zh}) async {
    final insertSlot = _targetInsertSlot.clamp(0, _accSlots.length);
    onExternalDragEnded();
    final paths = DockDropUriParser.extractLocalFilePaths(urisFromApplicationDrop(drop));
    if (paths.isEmpty) return;
    final settings = ref.read(dockSettingsProvider).value ?? DockSettings.defaults;
    final plan = DockPinDropPlanner.planPins(
      paths: paths, existingFolders: settings.folders, existingFiles: settings.files, labelFor: DockFilePicker.displayLabel,
    );
    if (plan.isEmpty) return;
    await ref.read(dockSettingsProvider.notifier).insertAccessoriesAt(
      folders: plan.foldersToAdd, files: plan.filesToAdd, orderedKeys: plan.orderedKeys, insertIndex: insertSlot,
    );
    emitDockDropToast(
      title: DockDropCopy.pinnedItems(folders: plan.foldersToAdd.length, files: plan.filesToAdd.length, zh: zh),
      icon: plan.foldersToAdd.isNotEmpty ? 'folder' : 'file', tone: 'accent',
    );
  }

  bool _hitsFolderCenter(double surfaceMain, DockLayoutFrame frame, List<double> offsets) {
    for (final i in _folderSlots) {
      if (i < 0 || i >= frame.slots.length) continue;
      final s = frame.slots[i], shift = i < offsets.length ? offsets[i] : 0.0;
      final a = s.center + shift - s.half, b = s.center + shift + s.half, inset = ((b - a) * 0.28).clamp(0.0, 18.0);
      if (surfaceMain >= a + inset && surfaceMain <= b - inset) return true;
    }
    return false;
  }

  ({double start, double end}) _zoneBoundsSurface(
    DockLayoutFrame frame,
    ({double capsuleStartDelta, double extentDelta, List<double> offsets}) p,
  ) {
    final pStart = frame.capsuleStart + p.capsuleStartDelta, pEnd = pStart + frame.extent + p.extentDelta;
    final n = frame.slots.length;
    double edge(int i, bool right) => frame.slots[i].center + p.offsets[i] + (right ? frame.slots[i].half : -frame.slots[i].half);
    if (_accSlots.isNotEmpty) {
      final first = _accSlots.first, last = _accSlots.last;
      final start = first > 0 ? edge(first - 1, true) : pStart;
      final end = last + 1 < n ? edge(last + 1, false) : pEnd;
      return (start: start.clamp(pStart, pEnd), end: math.max(start, end).clamp(pStart, pEnd));
    }
    final split = _virtualBoundary.clamp(0, n);
    if (n == 0) return (start: pStart, end: pEnd);
    if (split == 0) return (start: pStart, end: edge(0, false).clamp(pStart, pEnd));
    if (split >= n) return (start: edge(n - 1, true).clamp(pStart, pEnd), end: pEnd);
    final prevCenter = frame.slots[split - 1].center + p.offsets[split - 1];
    return (start: prevCenter.clamp(pStart, pEnd), end: math.max(prevCenter, edge(split, false)).clamp(pStart, pEnd));
  }

  @override
  void dispose() {
    for (final t in _folders.values) { t.springOpen.dispose(); t.springClose.dispose(); t.refresh.dispose(); }
    _folders.clear(); externalDragActive.dispose(); super.dispose();
  }
}

/// Hosts right-zone external Wayland drop parting & pointer tracking over the
/// capsule [child] without intercepting apps, Trash, or Live Edit Mode.
class DockAccessoryPartingHost extends ConsumerStatefulWidget {
  const DockAccessoryPartingHost({
    required this.controller, required this.vertical, required this.capsuleCross,
    required this.iconSize, required this.padding, required this.zh, required this.child, super.key,
  });
  final DockAccessoryPartingController controller;
  final bool vertical, zh;
  final double capsuleCross, iconSize, padding;
  final Widget child;
  @override
  ConsumerState<DockAccessoryPartingHost> createState() => _DockAccessoryPartingHostState();
}

class _DockAccessoryPartingHostState extends ConsumerState<DockAccessoryPartingHost> {
  final _hostKey = GlobalKey();
  late final Listenable _dragListenable;

  @override
  void initState() {
    super.initState();
    _dragListenable = ref.read(denialBridgeProvider).shellDrops.drag;
    _dragListenable.addListener(_onDragChanged);
    widget.controller.attachHostKey(_hostKey, vertical: widget.vertical);
    if (ref.read(denialBridgeProvider).shellDrops.drag.value != null) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.controller.setExternalDragActive(ref.read(denialBridgeProvider).shellDrops.drag.value != null);
      });
    }
  }

  @override
  void didUpdateWidget(covariant DockAccessoryPartingHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    widget.controller.attachHostKey(_hostKey, vertical: widget.vertical);
  }
  @override
  void dispose() { _dragListenable.removeListener(_onDragChanged); super.dispose(); }
  void _onDragChanged() { if (mounted) widget.controller.setExternalDragActive(ref.read(denialBridgeProvider).shellDrops.drag.value != null); }
  void _onPointer(PointerEvent e) {
    if (!widget.controller.externalDragActive.value) return;
    widget.controller.updateExternalPointer(widget.controller.partedCapsuleStart + (widget.vertical ? e.localPosition.dy : e.localPosition.dx));
  }
  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return KeyedSubtree(
      key: _hostKey,
      child: MouseRegion(
        opaque: false, onEnter: _onPointer, onHover: _onPointer, onExit: (_) => c.onExternalDragEnded(exitOnly: true),
        child: Stack(fit: StackFit.passthrough, clipBehavior: Clip.none, children: [
          widget.child,
          ListenableBuilder(
            listenable: Listenable.merge([c.externalDragActive, c]),
            builder: (context, _) {
              if (!c.externalDragActive.value || c.isReordering) return const SizedBox.shrink();
              final m = c.overlayMetricsInCapsule(), extent = math.max(0.0, m.end - m.start);
              if (extent <= 0.5) return const SizedBox.shrink();
              // Authentic macOS Dock right-zone parting: pure empty Dock glass
              // with zero blue placeholder box — the parted neighbouring icons
              // and smoothly stretched Dock capsule are the exact native cue.
              const indicator = SizedBox.expand();
              return Positioned(
                left: widget.vertical ? 0.0 : m.start, top: widget.vertical ? m.start : 0.0,
                width: widget.vertical ? widget.capsuleCross : extent, height: widget.vertical ? extent : widget.capsuleCross,
                child: c.isFolderSuppressed ? const IgnorePointer(child: indicator) : ApplicationDropTarget(
                  key: ValueKey('dock-acc-drop-${c.rearmEpoch}'), mimeTypes: dockUriDropMimeTypes,
                  onDrop: (drop) => unawaited(c.handleExternalDrop(ref, drop, zh: widget.zh)),
                  builder: (context, hovered) { c.setZoneTargetHovered(hovered); return indicator; },
                ),
              );
            },
          ),
        ]),
      ),
    );
  }
}

/// Instant-drag (mouse) / long-press (touch) handle enabling mixed
/// folder/file/shortcut drag-to-reorder inside the right accessory zone while
/// preserving file-to-app dragging and live Wave magnification.
class DockAccessoryReorderHandle extends ConsumerWidget {
  const DockAccessoryReorderHandle({
    required this.controller, required this.accessoryKey, required this.label, required this.icon,
    required this.iconSize, required this.delayMs, required this.reorderEnabled, required this.child,
    this.dragStringData, this.onReorderPointer, super.key,
  });
  final DockAccessoryPartingController controller;
  final String accessoryKey, label;
  final IconData icon;
  final double iconSize;
  final int delayMs;
  final bool reorderEnabled;
  final String? dragStringData;
  final ValueChanged<Offset>? onReorderPointer;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isTouch = touchInput.value;
    final delay = Duration(milliseconds: delayMs.clamp(220, 600));
    final body = ListenableBuilder(
      listenable: controller,
      builder: (context, inner) => Opacity(opacity: controller.activeReorderKey == accessoryKey ? 0.0 : 1.0, child: inner),
      child: child,
    );
    final feedback = _iconFeedback(context);
    return dragStringData != null
        ? _draggable<String>(context, ref, data: dragStringData!, isTouch: isTouch, delay: delay, enabled: true, feedback: feedback, child: body)
        : _draggable<DockAccessoryDragItem>(context, ref, data: DockAccessoryDragItem(accessoryKey), isTouch: isTouch, delay: delay, enabled: reorderEnabled, feedback: feedback, child: body);
  }

  Widget _draggable<T extends Object>(BuildContext context, WidgetRef ref, {
    required T data, required bool isTouch, required Duration delay, required bool enabled, required Widget feedback, required Widget child,
  }) {
    void onStarted() {
      if (!reorderEnabled) return;
      final box = context.findRenderObject();
      final c = box is RenderBox && box.hasSize ? box.localToGlobal(box.size.center(Offset.zero)) : Offset.zero;
      controller.beginInternalReorder(key: accessoryKey, globalPos: c);
      onReorderPointer?.call(c);
    }
    void onUpdate(DragUpdateDetails d) {
      if (!reorderEnabled) return;
      controller.updateInternalReorder(d.globalPosition);
      onReorderPointer?.call(d.globalPosition);
    }
    void onEnd(DraggableDetails d) {
      if (reorderEnabled) controller.endInternalReorder(ref, commit: !d.wasAccepted, corridorMargin: iconSize * 1.8);
    }
    if (isTouch) {
      return LongPressDraggable<T>(
        data: data, delay: delay, maxSimultaneousDrags: enabled ? 1 : 0, feedback: feedback,
        onDragStarted: onStarted, onDragUpdate: onUpdate, onDragEnd: onEnd, child: child,
      );
    }
    return Draggable<T>(
      data: data, maxSimultaneousDrags: enabled ? 1 : 0, feedback: feedback,
      onDragStarted: onStarted, onDragUpdate: onUpdate, onDragEnd: onEnd, child: child,
    );
  }

  /// Pure stateless lifted squircle ghost so dragging never remounts
  /// stateful folder/drop-target subtrees or duplicates `GlobalKey`s.
  Widget _iconFeedback(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final liftedSize = (iconSize * 1.08).clamp(40.0, 96.0);
    final radius = (liftedSize * 0.24).clamp(10.0, 20.0);
    return IgnorePointer(
      child: Material(
        color: Colors.transparent,
        child: Opacity(
          opacity: 0.90,
          child: Container(
            width: liftedSize,
            height: liftedSize,
            decoration: BoxDecoration(
              color: theme.colors.surfaceContainerHigh.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(
                color: theme.colors.textPrimary.withValues(alpha: 0.16),
                width: 1,
              ),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x44000000),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: liftedSize * 0.52, color: accent),
          ),
        ),
      ),
    );
  }
}
