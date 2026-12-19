import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellDragPayload,
        ShellDragPayloadKind,
        ShellDragPoint,
        ShellDragRect,
        shellCrossSurfaceDragBus;
import 'package:denial_services/outbound_drag.dart' show ShellOutboundDrag;
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, PointerScrollEvent, PointerSignalEvent;
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter/widgets.dart';

import 'dock_drag.dart';
import 'dock_mime_icons.dart';
import 'dock_settings.dart' show DockPosition, DockStackMode, DockStackSortMode;
import 'dock_stack_fan.dart';
import 'dock_stack_files.dart';
import 'dock_stack_grid.dart';
import 'dock_stack_layout.dart';
import 'dock_stack_thumbs.dart';
import 'dock_touch_math.dart';

/// Read-only snapshot of `DockStackView` parameters needed by
/// [DockStackController].
class DockStackConfig {
  const DockStackConfig({
    required this.entries,
    required this.sort,
    required this.anchor,
    required this.bounds,
    required this.workArea,
    required this.position,
    required this.mode,
    required this.title,
    required this.zh,
    required this.showHiddenFiles,
    required this.maxFanItems,
    required this.maxGridColumns,
    required this.touchEdgeSwipeThreshold,
    required this.trashRect,
    required this.onOpenFolder,
    required this.onOpenPath,
    required this.onOpenEntry,
    required this.onReorder,
    required this.onTrash,
    this.toGlobal,
  });

  final List<DockStackEntry> entries;
  final DockStackSortMode sort;
  final Rect anchor;
  final Rect bounds;
  final Rect? workArea;
  final DockPosition position;
  final DockStackMode mode;
  final String? title;
  final bool zh;
  final bool showHiddenFiles;
  final int maxFanItems;
  final int maxGridColumns;
  final double touchEdgeSwipeThreshold;
  final Rect? trashRect;
  final VoidCallback onOpenFolder;
  final ValueChanged<String>? onOpenPath;
  final ValueChanged<DockStackEntry> onOpenEntry;
  final ValueChanged<List<String>>? onReorder;
  final ValueChanged<DockStackEntry>? onTrash;
  final Offset Function(Offset local)? toGlobal;
}

/// Manages drill-down navigation, search filtering, thumbnail slicing, scroll,
/// pointer/touch swipe, drag-reorder/trash, and keyboard selection for a stack.
class DockStackController {
  DockStackController({
    required this.isMounted,
    required this.isClosing,
    required this.getConfig,
    required this.onRequestState,
    required this.onDismiss,
  });

  final bool Function() isMounted;
  final bool Function() isClosing;
  final DockStackConfig Function() getConfig;
  final VoidCallback onRequestState;
  final VoidCallback onDismiss;

  final List<({String path, String label, List<DockStackEntry> entries})>
      drillStack =
      <({String path, String label, List<DockStackEntry> entries})>[];
  final Map<String, List<DockStackEntry>> _subfolderCache =
      <String, List<DockStackEntry>>{};
  int _drillGen = 0;

  DockStackLayout? layout;
  Object? _layoutKey;

  int? hovered;
  bool searchVisible = false;
  final TextEditingController query = TextEditingController();
  final FocusNode queryFocus = FocusNode(debugLabel: 'Stack search');

  int selected = -1;
  double scroll = 0;

  int? dragFrom;
  int? dragTo;
  Offset? _dragStartPoint;
  Offset? dragPoint;
  bool overTrash = false;
  bool _crossBusDragging = false;
  Rect? searchRect;
  Offset? _touchSwipeStart;
  int? _touchSwipePointer;
  ScrollController? _gridControllerInstance;

  bool get dragging => dragFrom != null;
  bool get crossBusDragging => _crossBusDragging;

  List<DockStackEntry> activeEntries(List<DockStackEntry> rootEntries) =>
      drillStack.isEmpty ? rootEntries : drillStack.last.entries;

  String? activeTitle(String? rootTitle) =>
      drillStack.isEmpty ? rootTitle : drillStack.last.label;

  List<DockStackEntry> visibleEntries(DockStackConfig cfg) =>
      DockStackFiles.filter(activeEntries(cfg.entries), query.text);

  bool searchable(DockStackConfig cfg) =>
      activeEntries(cfg.entries).length > 8;

  bool searchShown(DockStackConfig cfg) =>
      searchable(cfg) &&
      (searchVisible || query.text.isNotEmpty || queryFocus.hasFocus);

  void invalidateLayout() => layout = null;

  void dispose() {
    if (_crossBusDragging) {
      _crossBusDragging = false;
      if (!shellCrossSurfaceDragBus.isNativeHandoffActive) {
        shellCrossSurfaceDragBus.cancelDrag();
      }
    }
    _gridControllerInstance?.dispose();
    query.dispose();
    queryFocus.dispose();
  }

  void requestStackThumbs(List<DockStackEntry> entries) {
    final paths = <String>[
      for (final e in entries.take(24))
        if (!e.isDirectory) e.path,
    ];
    if (paths.isNotEmpty) {
      DockStackThumbs.request(paths);
      DockMimeIcons.request(paths);
    }
  }

  void requestVisibleSliceThumbs() {
    final cur = layout;
    if (cur == null || cur.isFan) return;
    final paths = <String>[];
    if (cur.isList) {
      final start = math.max(0, (scroll / 30.0).floor() - 2);
      final visibleCount = (cur.height / 30.0).ceil() + 6;
      for (final row in cur.rows.skip(start).take(visibleCount)) {
        final entry = row.entry;
        if (entry != null && !entry.isDirectory) paths.add(entry.path);
      }
    } else {
      final minTop = scroll - DockStackGrid.cell;
      final maxTop = scroll + cur.height + DockStackGrid.cell;
      for (final cell in cur.grid) {
        if (cell.top + cell.size < minTop || cell.top > maxTop) continue;
        final entry = cur.rows[cell.index].entry;
        if (entry != null && !entry.isDirectory) paths.add(entry.path);
      }
    }
    if (paths.isNotEmpty) {
      unawaited(DockStackThumbs.request(paths));
      unawaited(DockMimeIcons.request(paths));
    }
  }

  void drillInto(DockStackEntry folder) {
    final cfg = getConfig();
    final cached = _subfolderCache[folder.path];
    final initial = cached ?? const <DockStackEntry>[];
    if (initial.isNotEmpty) {
      requestStackThumbs(initial);
    }
    final gen = ++_drillGen;
    query.clear();
    drillStack.add((path: folder.path, label: folder.name, entries: initial));
    layout = null;
    scroll = 0;
    hovered = null;
    selected = -1;
    onRequestState();
    final targetDepth = drillStack.length - 1;
    unawaited(
      DockStackFiles.listAsync(
        folder.path,
        sort: cfg.sort,
        includeHidden: cfg.showHiddenFiles,
      ).then((entries) {
        if (!isMounted() || gen != _drillGen) return;
        if (_subfolderCache.length >= 16) {
          _subfolderCache.remove(_subfolderCache.keys.first);
        }
        _subfolderCache[folder.path] = entries;
        requestStackThumbs(entries);
        if (targetDepth < drillStack.length &&
            drillStack[targetDepth].path == folder.path) {
          drillStack[targetDepth] = (
            path: folder.path,
            label: folder.name,
            entries: entries,
          );
          layout = null;
          onRequestState();
        }
      }),
    );
  }

  void drillBack() {
    if (drillStack.isEmpty) return;
    _drillGen++;
    query.clear();
    drillStack.removeLast();
    layout = null;
    scroll = 0;
    hovered = null;
    selected = -1;
    onRequestState();
  }

  void openActiveFolder() {
    final cfg = getConfig();
    if (drillStack.isNotEmpty && cfg.onOpenPath != null) {
      cfg.onOpenPath!(drillStack.last.path);
    } else {
      cfg.onOpenFolder();
    }
  }

  void onPointerDown(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.mouse &&
        !(searchRect?.contains(event.localPosition) ?? false)) {
      _touchSwipeStart = event.position;
      _touchSwipePointer = event.pointer;
    }
  }

  void onPointerMove(PointerMoveEvent event) {
    if (isClosing() ||
        dragging ||
        event.pointer != _touchSwipePointer ||
        _touchSwipeStart == null) {
      return;
    }
    final d = event.position - _touchSwipeStart!;
    final cfg = getConfig();
    if (DockTouchMath.classifyEdgeSwipe(
          cfg.position,
          dx: d.dx,
          dy: d.dy,
          threshold: cfg.touchEdgeSwipeThreshold,
        ) ==
        DockSwipeDirection.outward) {
      _touchSwipeStart = null;
      _touchSwipePointer = null;
      onDismiss();
    }
  }

  void onPointerClear(PointerEvent event) {
    if (event.pointer == _touchSwipePointer) {
      _touchSwipeStart = null;
      _touchSwipePointer = null;
    }
  }

  void openSearch() {
    final cfg = getConfig();
    if (!searchable(cfg)) return;
    if (!searchVisible) {
      searchVisible = true;
      onRequestState();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (isMounted()) queryFocus.requestFocus();
      });
    } else {
      queryFocus.requestFocus();
    }
  }

  void escape() {
    if (query.text.isNotEmpty || searchVisible) {
      query.clear();
      queryFocus.unfocus();
      searchVisible = false;
      layout = null;
      onRequestState();
      return;
    }
    if (drillStack.isNotEmpty) {
      drillBack();
      return;
    }
    onDismiss();
  }

  void hoverAt(Offset? point, DockStackLayout curLayout) {
    if (isClosing()) return;
    final index = point == null ? null : curLayout.hitTest(point, scroll);
    if (index == hovered) return;
    hovered = index;
    onRequestState();
  }

  bool _insidePanel(Offset point, DockStackLayout curLayout) {
    if (curLayout.isFan) return false;
    if (curLayout.isList) {
      return Rect.fromLTWH(
        curLayout.origin.dx,
        curLayout.origin.dy,
        curLayout.width,
        curLayout.height,
      ).contains(point);
    }
    final cfg = getConfig();
    final hasTitle = activeTitle(cfg.title)?.isNotEmpty ?? false;
    final header = (drillStack.isNotEmpty || hasTitle)
        ? DockStackLayoutSolver.gridHeaderHeight
        : 0.0;
    const footer = DockStackLayoutSolver.gridFooterHeight;
    return Rect.fromLTWH(
      curLayout.origin.dx,
      curLayout.origin.dy - header,
      curLayout.width,
      curLayout.height + header + footer,
    ).contains(point);
  }

  void press(Offset point, DockStackLayout curLayout) {
    if (isClosing()) return;
    final index = curLayout.hitTest(point, scroll);
    if (index == null) {
      if (_insidePanel(point, curLayout)) return;
      onDismiss();
      return;
    }
    activate(curLayout.rows[index]);
  }

  void dragStart(Offset point, DockStackLayout curLayout) {
    if (isClosing()) return;
    if (searchRect?.contains(point) ?? false) return;
    final index = curLayout.hitTest(point, scroll);
    if (index == null) return;
    final row = curLayout.rows[index];
    if (row.entry == null) return;
    dragFrom = index;
    dragTo = index;
    _dragStartPoint = point;
    dragPoint = point;
    overTrash = false;
    _crossBusDragging = false;
    onRequestState();
  }

  ShellDragRect _globalPanelBounds(
    DockStackLayout curLayout,
    DockStackConfig cfg,
  ) {
    final Rect localRect;
    if (curLayout.isFan && curLayout.fan.isNotEmpty) {
      var minX = double.infinity;
      var minY = double.infinity;
      var maxX = double.negativeInfinity;
      var maxY = double.negativeInfinity;
      for (final f in curLayout.fan) {
        minX = math.min(minX, f.centerX - f.width * 0.5);
        maxX = math.max(maxX, f.centerX + f.width * 0.5);
        minY = math.min(minY, f.centerY - f.height * 0.5);
        maxY = math.max(maxY, f.centerY + f.height * 0.5);
      }
      localRect = Rect.fromLTRB(minX, minY, maxX, maxY);
    } else {
      final header = curLayout.isList
          ? 0.0
          : DockStackLayoutSolver.gridHeaderHeight;
      final footer = curLayout.isList
          ? 0.0
          : DockStackLayoutSolver.gridFooterHeight;
      localRect = Rect.fromLTWH(
        curLayout.origin.dx,
        curLayout.origin.dy - header,
        curLayout.width,
        curLayout.height + header + footer,
      );
    }
    final tl = cfg.toGlobal?.call(localRect.topLeft) ?? localRect.topLeft;
    final br =
        cfg.toGlobal?.call(localRect.bottomRight) ?? localRect.bottomRight;
    return ShellDragRect(
      left: tl.dx,
      top: tl.dy,
      width: (br.dx - tl.dx).abs(),
      height: (br.dy - tl.dy).abs(),
    );
  }

  void dragUpdate(Offset point, DockStackLayout curLayout) {
    final from = dragFrom;
    if (from == null) return;
    final cfg = getConfig();
    dragPoint = point;
    final hitIdx = curLayout.hitTest(point, scroll);
    dragTo = hitIdx ?? dragTo;
    overTrash = cfg.trashRect?.contains(point) ?? false;
    final entry = from < curLayout.rows.length
        ? curLayout.rows[from].entry
        : null;
    final reorderable =
        cfg.onReorder != null &&
        query.text.trim().isEmpty &&
        drillStack.isEmpty;
    final start = _dragStartPoint;
    final kb = HardwareKeyboard.instance;
    final copyMod = kb.isAltPressed || kb.isControlPressed;
    final outsidePanel = !_insidePanel(point, curLayout);
    if (entry != null &&
        start != null &&
        (point - start).distance >= 6.0 &&
        (_crossBusDragging ||
            outsidePanel ||
            hitIdx == null ||
            overTrash ||
            !reorderable)) {
      final global = cfg.toGlobal?.call(point) ?? point;
      final dragPt = ShellDragPoint(global.dx, global.dy);
      if (!_crossBusDragging) {
        _crossBusDragging = true;
        final startGlobal = cfg.toGlobal?.call(start) ?? start;
        final isImg = ShellOutboundDrag.isImagePath(entry.path);
        shellCrossSurfaceDragBus.beginDrag(
          ShellDragPayload(
            kind: ShellDragPayloadKind.file,
            id: entry.path,
            sourceSurfaceId: 'dock.stack',
            label: entry.name,
            iconName: entry.isDirectory ? 'folder' : (isImg ? 'photo' : 'doc'),
            extra: <String, Object?>{
              'paths': <String>[entry.path],
              'isDirectory': entry.isDirectory,
              if (isImg) 'thumbnailPath': entry.path,
              'count': 1,
            },
          ),
          dragPt,
          origin: ShellDragPoint(startGlobal.dx, startGlobal.dy),
          sourceBounds: _globalPanelBounds(curLayout, cfg),
          yieldMargin: 10.0,
          copyModifierActive: copyMod,
        );
      } else {
        shellCrossSurfaceDragBus.setCopyModifierActive(copyMod);
        shellCrossSurfaceDragBus.updatePointer(dragPt);
      }
    }
    onRequestState();
  }

  void dragEnd(DockStackLayout curLayout) {
    final from = dragFrom;
    if (from == null) return;
    final cfg = getConfig();
    final to = dragTo;
    final startPoint = _dragStartPoint;
    final endPoint = dragPoint;
    final entry = from < curLayout.rows.length
        ? curLayout.rows[from].entry
        : null;
    final trash = overTrash;
    final wasCrossBus = _crossBusDragging;
    final names = DockStackFiles.names(visibleEntries(cfg));
    dragFrom = null;
    dragTo = null;
    _dragStartPoint = null;
    dragPoint = null;
    overTrash = false;
    _crossBusDragging = false;
    onRequestState();
    if (entry == null) {
      if (wasCrossBus) shellCrossSurfaceDragBus.cancelDrag();
      return;
    }
    if (wasCrossBus) {
      final dropped = shellCrossSurfaceDragBus.endDrag(commit: true);
      if (dropped) {
        onDismiss();
        return;
      }
      if (trash) {
        cfg.onTrash?.call(entry);
        return;
      }
      return;
    }
    if (trash) {
      cfg.onTrash?.call(entry);
      return;
    }
    if (!trash &&
        to == from &&
        startPoint != null &&
        endPoint != null &&
        (endPoint - startPoint).distance < 10.0) {
      press(endPoint, curLayout);
      return;
    }
    if (query.text.trim().isNotEmpty || drillStack.isNotEmpty) return;
    if (to == null || to == from || curLayout.rows[to].entry == null) return;
    final lead = curLayout.rows.first.entry == null ? 1 : 0;
    final fromFile = from - lead;
    final toFile = to - lead;
    if (fromFile < 0 ||
        toFile < 0 ||
        fromFile >= names.length ||
        toFile >= names.length) {
      return;
    }
    cfg.onReorder?.call(DockDrag.moved(names, fromFile, toFile));
  }

  void dragCancel() {
    if (dragFrom == null && !_crossBusDragging) return;
    if (_crossBusDragging) {
      _crossBusDragging = false;
      if (!shellCrossSurfaceDragBus.isNativeHandoffActive) {
        shellCrossSurfaceDragBus.cancelDrag();
      }
    }
    dragFrom = null;
    dragTo = null;
    _dragStartPoint = null;
    dragPoint = null;
    overTrash = false;
    onRequestState();
  }

  void wheel(PointerSignalEvent event, DockStackLayout curLayout) {
    if (isClosing() || curLayout.isFan || !curLayout.scrolls) return;
    if (event is! PointerScrollEvent) return;
    final max = math.max(0.0, curLayout.contentHeight - curLayout.height);
    final next = (scroll + event.scrollDelta.dy).clamp(0.0, max);
    if (next == scroll) return;
    scroll = next;
    onRequestState();
    requestVisibleSliceThumbs();
  }

  void arrow({required bool up}) {
    final cur = layout;
    if (cur == null || isClosing() || cur.rows.isEmpty) return;
    if (!cur.isFan) {
      moveSelection(up ? -1 : 1);
      return;
    }
    final next = DockStackFan.step(
      current: selected,
      count: cur.rows.length,
      towardDock: cur.rises ? !up : up,
    );
    selected = next;
    hovered = next;
    onRequestState();
  }

  void moveSelection(int delta) {
    final cur = layout;
    if (cur == null || isClosing() || cur.rows.isEmpty) return;
    final next = selected < 0
        ? (delta > 0 ? 0 : cur.rows.length - 1)
        : (selected + delta).clamp(0, cur.rows.length - 1);
    selected = next;
    hovered = next;
    onRequestState();
  }

  void activateSelection() {
    final cur = layout;
    if (cur == null || isClosing()) return;
    if (selected < 0 || selected >= cur.rows.length) return;
    activate(cur.rows[selected]);
  }

  void activate(DockStackRow row) {
    final entry = row.entry;
    if (entry == null) {
      openActiveFolder();
      return;
    }
    final cur = layout;
    if (entry.isDirectory && cur != null && !cur.isList) {
      drillInto(entry);
      return;
    }
    getConfig().onOpenEntry(entry);
  }

  DockStackLayout layoutFor(BuildContext context) {
    final cfg = getConfig();
    final entries = activeEntries(cfg.entries);
    final key = (
      cfg.anchor,
      cfg.bounds,
      cfg.position,
      cfg.mode,
      identityHashCode(entries),
      drillStack.length,
    );
    final cached = layout;
    if (cached != null && _layoutKey == key) return cached;
    final next = DockStackLayoutSolver.compute(
      context,
      activeEntries: entries,
      visibleEntries: visibleEntries(cfg),
      activeTitle: activeTitle(cfg.title),
      drilled: drillStack.isNotEmpty,
      anchor: cfg.anchor,
      bounds: cfg.bounds,
      workArea: cfg.workArea,
      position: cfg.position,
      mode: cfg.mode,
      zh: cfg.zh,
      maxFanItems: cfg.maxFanItems,
      maxGridColumns: cfg.maxGridColumns,
      searchShown: searchShown(cfg),
    );
    layout = next;
    _layoutKey = key;
    return next;
  }

  ScrollController gridController(double offset) {
    final existing = _gridControllerInstance;
    if (existing != null) {
      if (existing.hasClients && (existing.offset - offset).abs() > 0.5) {
        existing.jumpTo(offset);
      }
      return existing;
    }
    return _gridControllerInstance = ScrollController(
      initialScrollOffset: offset,
    );
  }
}
