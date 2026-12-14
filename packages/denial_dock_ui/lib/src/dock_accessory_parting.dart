import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_haptics.dart';
import 'package:denial_flutter_sdk/drops.dart';
import 'package:denial_flutter_sdk/state.dart' show denialBridgeProvider;
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kPrimaryButton;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dock_drag.dart';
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

const Duration _folderSpringLoadDelay = Duration(milliseconds: 500);

/// Coordinates right-zone parting gap animations, unified external Wayland
/// file drop routing (parting pin insertion + folder copy/move + 500ms
/// spring-load), and internal mixed-accessory reorder/collapse physics.
class DockAccessoryPartingController extends ChangeNotifier {
  DockAccessoryPartingController({required VoidCallback onNeedsTick})
    : _onNeedsTick = onNeedsTick;

  final VoidCallback _onNeedsTick;
  final externalDragActive = ValueNotifier<bool>(false);
  final _folders = <String, DockFolderTriggers>{};
  bool _isBarSpread = false, _extrasLeading = false;
  DockLayoutFrame? _frame;
  List<int> _accSlots = const [];
  List<String> _accKeys = const [];
  List<double> _restCenters = const [];
  Map<int, ({String path, String label})> _folderSlots = const {};
  int _virtualBoundary = 0, _targetInsertSlot = 0;
  double _slotStep = 56.0;
  double _openness = 0.0, _opennessTarget = 0.0, _animatedInsertSlot = 0.0;
  double _collapse = 0.0, _collapseTarget = 0.0;
  bool _zoneHovered = false, _dropHovered = false, _syncPending = false;
  String? _hoveredFolderPath, _hoveredFolderLabel, _springOpenedFolderPath;
  Timer? _folderSpringTimer;
  String? _reorderKey;
  int _dragFrom = -1, _dragTarget = -1;
  double _animatedReorderSlot = 0.0;
  bool _reorderSettling = false;

  bool get isReordering => _reorderKey != null;
  String? get activeReorderKey => _reorderKey;
  int get reorderFrom => _dragFrom;
  int get reorderTarget => _dragTarget;
  bool get isActive =>
      _reorderKey != null ||
      _openness > 0.001 ||
      _opennessTarget > 0.001 ||
      _collapse > 0.001 ||
      _collapseTarget > 0.001;
  double get openness => _openness;
  double get collapse => _collapse;
  String? get hoveredFolderPath => _hoveredFolderPath;
  bool get isFolderSuppressed => _hoveredFolderPath != null;
  double get partedCapsuleStart =>
      (_frame?.capsuleStart ?? 0.0) + computeFrameOffsets().capsuleStartDelta;
  bool get isExternalPartingVisible =>
      _reorderKey == null &&
      externalDragActive.value &&
      (_zoneHovered || _dropHovered) &&
      !isFolderSuppressed;

  bool isFolderExternalHovered(String path) =>
      _hoveredFolderPath != null &&
      _hoveredFolderPath == normalizeFolderPath(path);

  DockFolderTriggers folderTriggersFor(String path) => _folders.putIfAbsent(
    normalizeFolderPath(path),
    () => (
      springOpen: ValueNotifier(0),
      springClose: ValueNotifier(0),
      refresh: ValueNotifier(0),
    ),
  );
  void triggerFolderSpringOpen(String path) =>
      folderTriggersFor(path).springOpen.value++;
  void triggerFolderSpringClose(String path) =>
      folderTriggersFor(path).springClose.value++;
  void triggerFolderRefresh(String path) =>
      folderTriggersFor(path).refresh.value++;

  /// Syncs un-parted frame geometry during [DockContainer] layout.
  void syncFrame({
    required DockLayoutFrame frame,
    required List<int> accessorySlotIndices,
    required List<String> accessoryKeys,
    required Map<int, ({String path, String label})> folderSlots,
    required int virtualBoundarySlotIndex,
    required double slotStep,
    required bool isBarSpread,
    required bool extrasLeading,
  }) {
    _frame = frame;
    _accSlots = accessorySlotIndices;
    _accKeys = accessoryKeys;
    _restCenters = [
      for (final i in accessorySlotIndices) frame.slots[i].restCenter,
    ];
    _folderSlots = folderSlots;
    _virtualBoundary = virtualBoundarySlotIndex;
    _slotStep = slotStep;
    _isBarSpread = isBarSpread;
    _extrasLeading = extrasLeading;
    _targetInsertSlot = _targetInsertSlot.clamp(0, accessorySlotIndices.length);
  }

  void setExternalDragActive(bool active) {
    if (externalDragActive.value == active) return;
    externalDragActive.value = active;
    if (!active) {
      onExternalDragEnded();
    } else {
      notifyListeners();
    }
  }

  void updateExternalPointer(double surfaceMain) {
    final frame = _frame;
    if (frame == null || !externalDragActive.value || _reorderKey != null) {
      return;
    }
    final p = computeFrameOffsets();
    final folderHit = _hitFolderCenter(surfaceMain, frame, p.offsets);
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
    final nextFolderPath = folderHit == null
        ? null
        : normalizeFolderPath(folderHit.path);
    final nextFolderLabel = folderHit?.label;
    final changed =
        _zoneHovered != inZone ||
        _targetInsertSlot != nextSlot ||
        _hoveredFolderPath != nextFolderPath;
    _zoneHovered = inZone;
    _targetInsertSlot = nextSlot;
    _setHoveredFolder(nextFolderPath, nextFolderLabel);
    if (inZone && !isFolderSuppressed && _openness <= 0.001) {
      _animatedInsertSlot = nextSlot.toDouble();
    }
    _syncOpenness();
    if (changed) notifyListeners();
  }

  void _setHoveredFolder(String? normPath, String? label) {
    if (_hoveredFolderPath == normPath) {
      _hoveredFolderLabel = label;
      return;
    }
    _cancelFolderSpringTimer();
    final opened = _springOpenedFolderPath;
    if (opened != null && opened != normPath) {
      _springOpenedFolderPath = null;
      triggerFolderSpringClose(opened);
    }
    _hoveredFolderPath = normPath;
    _hoveredFolderLabel = label;
    if (normPath == null) return;
    _folderSpringTimer = Timer(_folderSpringLoadDelay, () {
      _folderSpringTimer = null;
      if (!externalDragActive.value || _hoveredFolderPath != normPath) return;
      _springOpenedFolderPath = normPath;
      triggerFolderSpringOpen(normPath);
    });
  }

  void _cancelFolderSpringTimer() {
    _folderSpringTimer?.cancel();
    _folderSpringTimer = null;
  }

  void setZoneTargetHovered(bool hovered) {
    if (_dropHovered == hovered) return;
    _dropHovered = hovered;
    if (hovered && _openness <= 0.001) {
      _animatedInsertSlot = _targetInsertSlot.toDouble();
    }
    if (_syncPending) return;
    _syncPending = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _syncPending = false;
      _syncOpenness();
      notifyListeners();
    });
  }

  void onExternalDragEnded({bool exitOnly = false}) {
    if (exitOnly &&
        !_zoneHovered &&
        !_dropHovered &&
        _hoveredFolderPath == null) {
      return;
    }
    _zoneHovered = _dropHovered = false;
    _setHoveredFolder(null, null);
    _syncOpenness();
    notifyListeners();
  }

  void _syncOpenness() {
    final want =
        _reorderKey != null ||
        (externalDragActive.value &&
            (_zoneHovered || _dropHovered) &&
            !isFolderSuppressed);
    final next = want ? 1.0 : 0.0;
    final targetSlot = (_reorderKey != null ? _dragTarget : _targetInsertSlot)
        .toDouble();
    final currentSlot = _reorderKey != null
        ? _animatedReorderSlot
        : _animatedInsertSlot;
    if ((_opennessTarget - next).abs() > 0.001) {
      _opennessTarget = next;
      _onNeedsTick();
    } else if ((_openness - next).abs() > 0.001 ||
        (_collapse - _collapseTarget).abs() > 0.001 ||
        (next > 0.001 && (currentSlot - targetSlot).abs() > 0.001)) {
      _onNeedsTick();
    }
  }

  /// Begins a native pointer drag-to-reorder for right-zone accessory [key].
  bool beginInternalReorder(String key) {
    final idx = _accKeys.indexOf(key);
    if (idx < 0) return false;
    _reorderKey = key;
    _reorderSettling = false;
    _dragFrom = _dragTarget = idx;
    _animatedReorderSlot = idx.toDouble();
    _openness = _opennessTarget = 1.0;
    _collapse = _collapseTarget = 0.0;
    _onNeedsTick();
    notifyListeners();
    return true;
  }

  /// Updates the live target slot and smooth gap collapse while dragging.
  void updateInternalReorderTarget({
    required double surfaceMain,
    required bool collapsed,
  }) {
    if (_reorderKey == null || _reorderSettling) return;
    final nextCollapse = collapsed ? 1.0 : 0.0;
    var changed = (_collapseTarget - nextCollapse).abs() > 0.001;
    _collapseTarget = nextCollapse;
    if (!collapsed && _restCenters.length > 1) {
      final next = DockAccessoryPartingMath.computeReorderTargetIndex(
        restCenters: _restCenters,
        pointerMain: surfaceMain,
        draggedIndex: _dragFrom,
      );
      if (next != _dragTarget) {
        _dragTarget = next;
        changed = true;
      }
    }
    if (changed) {
      _onNeedsTick();
      notifyListeners();
    }
  }

  /// Holds the parted reorder gap steady while the lifted icon glides into its
  /// destination slot so siblings never flash back to the old order.
  void beginInternalReorderSettle() {
    if (_reorderKey == null) return;
    _reorderSettling = true;
    _collapseTarget = 0.0;
    _onNeedsTick();
    notifyListeners();
  }

  /// Releases internal reorder state once the settle glide or removal finishes.
  void finishInternalReorder() {
    if (_reorderKey == null && _collapse <= 0.001 && _openness <= 0.001) return;
    _reorderKey = null;
    _reorderSettling = false;
    _dragFrom = _dragTarget = -1;
    _openness = _opennessTarget = 0.0;
    _collapse = _collapseTarget = 0.0;
    notifyListeners();
  }

  /// Surface main-axis center of accessory slot [index] in rest geometry.
  double? restCenterForAccessoryIndex(int index) {
    if (index < 0 || index >= _restCenters.length) return null;
    return _restCenters[index];
  }

  bool advance(double dt, {required DockMotion motion}) {
    final nextOpen = motion.advance(
      _openness,
      _opennessTarget,
      dt,
      responseSeconds: 0.065,
    );
    _openness = (nextOpen - _opennessTarget).abs() < 1e-3
        ? _opennessTarget
        : nextOpen;
    final nextCollapse = motion.advance(
      _collapse,
      _collapseTarget,
      dt,
      responseSeconds: 0.065,
    );
    _collapse = (nextCollapse - _collapseTarget).abs() < 1e-3
        ? _collapseTarget
        : nextCollapse;
    final target = (_reorderKey != null ? _dragTarget : _targetInsertSlot)
        .toDouble();
    if (_reorderKey != null) {
      final next = motion.advance(
        _animatedReorderSlot,
        target,
        dt,
        responseSeconds: 0.055,
      );
      _animatedReorderSlot = (next - target).abs() < 1e-3 ? target : next;
      return _openness == _opennessTarget &&
          _collapse == _collapseTarget &&
          _animatedReorderSlot == target;
    }
    if (_openness > 0.0001) {
      final next = motion.advance(
        _animatedInsertSlot,
        target,
        dt,
        responseSeconds: 0.055,
      );
      _animatedInsertSlot = (next - target).abs() < 1e-3 ? target : next;
    } else if (_opennessTarget == 0.0) {
      _animatedInsertSlot = target;
    }
    return _openness == _opennessTarget &&
        _collapse == _collapseTarget &&
        (_openness == 0.0 || _animatedInsertSlot == target);
  }

  ({double capsuleStartDelta, double extentDelta, List<double> offsets})
  computeFrameOffsets() {
    final count = _frame?.slots.length ?? 0;
    if (_reorderKey != null && _dragFrom >= 0) {
      // Once Riverpod commits the reordered list mid-settle, the frame slots
      // already sit in their final positions so we emit zero displacement while
      // keeping the source slot hidden until the lifted icon finishes landing.
      if (_reorderSettling && _accKeys.indexOf(_reorderKey!) == _dragTarget) {
        return (
          capsuleStartDelta: 0.0,
          extentDelta: 0.0,
          offsets: List<double>.filled(count, 0.0),
        );
      }
      return DockAccessoryPartingMath.computeReorderAndCollapse(
        slotCount: count,
        accessorySlotIndices: _accSlots,
        draggedAccessoryIndex: _dragFrom,
        animatedTargetSlot: _animatedReorderSlot,
        openness: _openness,
        collapse: _collapse,
        slotStep: _slotStep,
        isBarSpread: _isBarSpread,
        extrasLeading: _extrasLeading,
      );
    }
    return DockAccessoryPartingMath.computeExternalParting(
      slotCount: count,
      accessorySlotIndices: _accSlots,
      virtualBoundarySlotIndex: _virtualBoundary,
      animatedInsertSlot: _animatedInsertSlot,
      openness: _openness,
      slotStep: _slotStep,
      isBarSpread: _isBarSpread,
      extrasLeading: _extrasLeading,
    );
  }

  ({double start, double end}) overlayBoundsInCapsule() {
    final frame = _frame;
    if (frame == null) return (start: 0.0, end: 0.0);
    final p = computeFrameOffsets();
    final pStart = frame.capsuleStart + p.capsuleStartDelta;
    final pExtent = frame.extent + p.extentDelta;
    final zone = _zoneBoundsSurface(frame, p);
    return (
      start: (zone.start - pStart).clamp(0.0, pExtent),
      end: (zone.end - pStart).clamp(0.0, pExtent),
    );
  }

  /// Unified external Wayland drop handler for the right accessory zone:
  /// copies/moves into the hovered folder center, or pins sequentially at the
  /// live parted insertion slot.
  Future<void> handleExternalDrop(
    WidgetRef ref,
    ApplicationDrop drop, {
    required bool zh,
  }) async {
    final folderPath = _hoveredFolderPath;
    final folderLabel = _hoveredFolderLabel ?? '';
    final insertSlot = _targetInsertSlot.clamp(0, _accSlots.length);
    onExternalDragEnded();
    final paths = DockDropUriParser.extractLocalFilePaths(
      urisFromApplicationDrop(drop),
    );
    if (paths.isEmpty) return;

    if (folderPath != null) {
      final move = HardwareKeyboard.instance.isShiftPressed;
      final count = await DockFolderTransfer.transferIntoFolder(
        sourcePaths: paths,
        targetDir: folderPath,
        move: move,
      );
      if (count <= 0) return;
      triggerFolderRefresh(folderPath);
      emitDockDropToast(
        title: DockDropCopy.copiedToFolder(
          count: count,
          folderName: folderLabel.isEmpty
              ? DockFilePicker.displayLabel(folderPath)
              : folderLabel,
          move: move,
          zh: zh,
        ),
        icon: 'folder',
        tone: 'accent',
      );
      return;
    }

    final settings =
        ref.read(dockSettingsProvider).value ?? DockSettings.defaults;
    final plan = DockPinDropPlanner.planPins(
      paths: paths,
      existingFolders: settings.folders,
      existingFiles: settings.files,
      labelFor: DockFilePicker.displayLabel,
    );
    if (plan.isEmpty) return;
    await ref
        .read(dockSettingsProvider.notifier)
        .insertAccessoriesAt(
          folders: plan.foldersToAdd,
          files: plan.filesToAdd,
          orderedKeys: plan.orderedKeys,
          insertIndex: insertSlot,
        );
    emitDockDropToast(
      title: DockDropCopy.pinnedItems(
        folders: plan.foldersToAdd.length,
        files: plan.filesToAdd.length,
        zh: zh,
      ),
      icon: plan.foldersToAdd.isNotEmpty ? 'folder' : 'file',
      tone: 'accent',
    );
  }

  ({String path, String label})? _hitFolderCenter(
    double surfaceMain,
    DockLayoutFrame frame,
    List<double> offsets,
  ) {
    for (final entry in _folderSlots.entries) {
      final i = entry.key;
      if (i < 0 || i >= frame.slots.length) continue;
      final s = frame.slots[i];
      final shift = i < offsets.length ? offsets[i] : 0.0;
      final a = s.center + shift - s.half;
      final b = s.center + shift + s.half;
      final inset = ((b - a) * 0.25).clamp(0.0, 16.0);
      if (surfaceMain >= a + inset && surfaceMain <= b - inset) {
        return entry.value;
      }
    }
    return null;
  }

  ({double start, double end}) _zoneBoundsSurface(
    DockLayoutFrame frame,
    ({double capsuleStartDelta, double extentDelta, List<double> offsets}) p,
  ) {
    final pStart = frame.capsuleStart + p.capsuleStartDelta;
    final pEnd = pStart + frame.extent + p.extentDelta;
    final n = frame.slots.length;
    double edge(int i, bool right) =>
        frame.slots[i].center +
        p.offsets[i] +
        (right ? frame.slots[i].half : -frame.slots[i].half);
    if (_accSlots.isNotEmpty) {
      final first = _accSlots.first, last = _accSlots.last;
      final start = first > 0 ? edge(first - 1, true) : pStart;
      final end = last + 1 < n ? edge(last + 1, false) : pEnd;
      return (
        start: start.clamp(pStart, pEnd),
        end: math.max(start, end).clamp(pStart, pEnd),
      );
    }
    final split = _virtualBoundary.clamp(0, n);
    if (n == 0) return (start: pStart, end: pEnd);
    if (split == 0) {
      return (start: pStart, end: edge(0, false).clamp(pStart, pEnd));
    }
    if (split >= n) {
      final lead = math.max(pStart, edge(n - 1, true) - _slotStep * 0.35);
      return (start: lead.clamp(pStart, pEnd), end: pEnd);
    }
    // Include the trailing divider itself so dragging anywhere past the divider
    // into an empty right zone reliably opens the 1x insertion slot.
    final dividerStart = edge(split - 1, false);
    final nextEdge = edge(split, false);
    return (
      start: dividerStart.clamp(pStart, pEnd),
      end: math.max(dividerStart, nextEdge).clamp(pStart, pEnd),
    );
  }

  @override
  void dispose() {
    _cancelFolderSpringTimer();
    for (final t in _folders.values) {
      t.springOpen.dispose();
      t.springClose.dispose();
      t.refresh.dispose();
    }
    _folders.clear();
    externalDragActive.dispose();
    super.dispose();
  }
}

  /// Hosts the single permanent right-zone external Wayland drop router over the
  /// capsule [child], plus optional left-zone `.desktop` application drop
  /// parting when the Wayland offer advertises `application/x-desktop`.
class DockAccessoryPartingHost extends ConsumerStatefulWidget {
  const DockAccessoryPartingHost({
    required this.controller,
    required this.vertical,
    required this.capsuleCross,
    required this.zh,
    required this.child,
    this.onExitCapsule,
    this.onExternalDesktopHover,
    this.onExternalDesktopDrop,
    super.key,
  });

  final DockAccessoryPartingController controller;
  final bool vertical;
  final bool zh;
  final double capsuleCross;
  final VoidCallback? onExitCapsule;
  final ValueChanged<double?>? onExternalDesktopHover;
  final void Function(List<String> desktopPaths)? onExternalDesktopDrop;
  final Widget child;

  @override
  ConsumerState<DockAccessoryPartingHost> createState() =>
      _DockAccessoryPartingHostState();
}

class _DockAccessoryPartingHostState
    extends ConsumerState<DockAccessoryPartingHost> {
  late final Listenable _dragListenable;

  @override
  void initState() {
    super.initState();
    _dragListenable = ref.read(denialBridgeProvider).shellDrops.drag;
    _dragListenable.addListener(_onDragChanged);
    if (ref.read(denialBridgeProvider).shellDrops.drag.value != null) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.controller.setExternalDragActive(
            ref.read(denialBridgeProvider).shellDrops.drag.value != null,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _dragListenable.removeListener(_onDragChanged);
    super.dispose();
  }

  bool get _isDesktopDragOffer {
    final mimes = ref.read(denialBridgeProvider).shellDrops.drag.value?.mimeTypes;
    if (mimes == null) return false;
    for (final raw in mimes) {
      if (raw.trim().toLowerCase().startsWith('application/x-desktop')) {
        return true;
      }
    }
    return false;
  }

  void _onDragChanged() {
    if (!mounted) return;
    final active = ref.read(denialBridgeProvider).shellDrops.drag.value != null;
    widget.controller.setExternalDragActive(active);
    if (!active) widget.onExternalDesktopHover?.call(null);
  }

  void _onPointer(PointerEvent e) {
    if (!widget.controller.externalDragActive.value) return;
    final surfaceMain =
        widget.controller.partedCapsuleStart +
        (widget.vertical ? e.localPosition.dy : e.localPosition.dx);
    if (_isDesktopDragOffer) {
      widget.onExternalDesktopHover?.call(surfaceMain);
      return;
    }
    widget.controller.updateExternalPointer(surfaceMain);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return MouseRegion(
      opaque: false,
      onEnter: _onPointer,
      onHover: _onPointer,
      onExit: (_) {
        widget.onExternalDesktopHover?.call(null);
        if (widget.onExitCapsule != null) {
          widget.onExitCapsule!();
        } else {
          c.onExternalDragEnded(exitOnly: true);
        }
      },
      child: Stack(
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          widget.child,
          ListenableBuilder(
            listenable: Listenable.merge([c.externalDragActive, c]),
            builder: (context, _) {
              if (!c.externalDragActive.value || c.isReordering) {
                return const SizedBox.shrink();
              }
              if (_isDesktopDragOffer && widget.onExternalDesktopDrop != null) {
                return Positioned.fill(
                  child: ApplicationDropTarget(
                    key: const ValueKey('dock-left-desktop-drop'),
                    mimeTypes: const <String>[
                      'application/x-desktop',
                      'text/uri-list',
                    ],
                    onDrop: (drop) {
                      final paths = DockDropUriParser.extractLocalFilePaths(
                        urisFromApplicationDrop(drop),
                      );
                      widget.onExternalDesktopDrop!(paths);
                    },
                    builder: (context, _) => const SizedBox.expand(),
                  ),
                );
              }
              final b = c.overlayBoundsInCapsule();
              final extent = math.max(0.0, b.end - b.start);
              if (extent <= 0.5) return const SizedBox.shrink();
              // Single permanent ApplicationDropTarget for the entire right
              // zone (folders + gaps + files, excluding Trash): never rebuilt
              // or suppressed mid-drag so Wayland drop acceptance never drops.
              return Positioned(
                left: widget.vertical ? 0.0 : b.start,
                top: widget.vertical ? b.start : 0.0,
                width: widget.vertical ? widget.capsuleCross : extent,
                height: widget.vertical ? extent : widget.capsuleCross,
                child: ApplicationDropTarget(
                  key: const ValueKey('dock-right-zone-drop'),
                  mimeTypes: dockUriDropMimeTypes,
                  onDrop: (drop) =>
                      unawaited(c.handleExternalDrop(ref, drop, zh: widget.zh)),
                  builder: (context, hovered) {
                    c.setZoneTargetHovered(hovered);
                    return const SizedBox.expand();
                  },
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Native pointer drag handle for right-zone Dock accessories (folders, files,
/// shortcuts), matching [DockItemWidget]'s exact mouse instant-drag and touch
/// long-press lift physics without Flutter [Draggable] overlay distortion.
class DockAccessoryDragHandle extends StatefulWidget {
  const DockAccessoryDragHandle({
    required this.enabled,
    required this.isSource,
    required this.touchLongPressMs,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onDragCancel,
    required this.child,
    super.key,
  });

  final bool enabled;
  final bool isSource;
  final int touchLongPressMs;
  final ValueChanged<Offset> onDragStart;
  final ValueChanged<Offset> onDragUpdate;
  final VoidCallback onDragEnd;
  final VoidCallback onDragCancel;
  final Widget child;

  @override
  State<DockAccessoryDragHandle> createState() =>
      _DockAccessoryDragHandleState();
}

class _DockAccessoryDragHandleState extends State<DockAccessoryDragHandle> {
  DockPress? _press;
  DockPointerKind _pressKind = DockPointerKind.precise;
  int _pressPointer = -1;
  Offset? _downPosition;
  int _downButtons = 0;
  bool _mouseDragging = false;
  Timer? _touchTimer;

  static DockPointerKind _kindOf(PointerDeviceKind kind) =>
      kind == PointerDeviceKind.touch || kind == PointerDeviceKind.stylus
      ? DockPointerKind.touch
      : DockPointerKind.precise;

  @override
  void dispose() {
    _cancelTimer();
    super.dispose();
  }

  void _cancelTimer() {
    _touchTimer?.cancel();
    _touchTimer = null;
  }

  void _onPointerDown(PointerDownEvent e) {
    _cancelTimer();
    _downButtons = e.buttons;
    _downPosition = e.position;
    _press = null;
    if (!widget.enabled || e.buttons != kPrimaryButton) return;
    _pressKind = _kindOf(e.kind);
    _pressPointer = e.pointer;
    if (_pressKind == DockPointerKind.touch) {
      _press = DockPress.down;
      final delay = Duration(
        milliseconds: widget.touchLongPressMs.clamp(220, 600),
      );
      _touchTimer = Timer(delay, () {
        _touchTimer = null;
        if (!mounted || _press != DockPress.down) return;
        _press = DockPress.lifted;
        KitHaptics.heavyClick();
        widget.onDragStart(_downPosition ?? e.position);
      });
    }
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (_pressKind != DockPointerKind.touch ||
        _press == null ||
        e.pointer != _pressPointer) {
      return;
    }
    final down = _downPosition;
    if (_press == DockPress.down &&
        down != null &&
        DockDrag.leftRest((e.position - down).distance)) {
      _cancelTimer();
      _press = DockPress.swipe;
      return;
    }
    if (_press == DockPress.lifted || _press == DockPress.dragging) {
      _press = DockPress.dragging;
      widget.onDragUpdate(e.position);
    }
  }

  void _onPointerUp(PointerUpEvent e) {
    if (_pressKind != DockPointerKind.touch || e.pointer != _pressPointer) return;
    _cancelTimer();
    final press = _press;
    _press = null;
    if (press == null) return;
    if (press == DockPress.dragging) {
      widget.onDragEnd();
    } else if (press == DockPress.lifted) {
      widget.onDragCancel();
    }
  }

  void _onPointerCancel(PointerCancelEvent e) {
    if (_pressKind != DockPointerKind.touch || e.pointer != _pressPointer) return;
    _cancelTimer();
    final press = _press;
    _press = null;
    if (press == DockPress.lifted || press == DockPress.dragging) {
      widget.onDragCancel();
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = Opacity(
      opacity: widget.isSource ? 0.0 : 1.0,
      child: widget.child,
    );
    if (!widget.enabled) return content;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerCancel,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onPanStart: (details) {
          if (_downButtons != kPrimaryButton) return;
          if (_pressKind == DockPointerKind.touch) return;
          _mouseDragging = true;
          widget.onDragStart(_downPosition ?? details.globalPosition);
        },
        onPanUpdate: (details) {
          if (!_mouseDragging) return;
          widget.onDragUpdate(details.globalPosition);
        },
        onPanEnd: (_) {
          if (!_mouseDragging) return;
          _mouseDragging = false;
          widget.onDragEnd();
        },
        onPanCancel: () {
          if (!_mouseDragging) return;
          _mouseDragging = false;
          widget.onDragCancel();
        },
        child: content,
      ),
    );
  }
}
