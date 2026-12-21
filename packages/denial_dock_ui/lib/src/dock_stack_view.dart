import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:denial_design/kit_l10n.dart' show kitTr;
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_springs.dart';
import 'package:denial_design/kit_style.dart' show KitSpringTuning;
import 'package:denial_module_engine/kit_module_runtime.dart'
    show kitCrossSurfaceDragListenable;
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellDragEndOutcome, shellCrossSurfaceDragBus;
import 'package:denial_services/default_file_manager.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'dock_extras.dart';
import 'dock_file_drop.dart' show emitDockDropToast;
import 'dock_menu.dart';
import 'dock_settings.dart'
    show DockPosition, DockSettings, DockStackMode, DockStackSortMode;
import 'dock_stack_callout.dart';
import 'dock_stack_controller.dart';
import 'dock_stack_files.dart';
import 'dock_stack_layout.dart';
import 'dock_stack_quicklook.dart';
import 'dock_stack_thumbs.dart';
import 'dock_stack_views.dart';

export 'dock_stack_callout.dart'
    show
        DockStackCalloutClipper,
        DockStackCalloutPainter,
        DockStackCalloutShadowPainter;
export 'dock_stack_layout.dart'
    show
        DockStackLayout,
        DockStackRow,
        dockStackPlateShadow,
        stackFileColor,
        stackFileIcon;
export 'dock_stack_tiles.dart'
    show
        DockStackAsyncDirectoryMenu,
        DockStackGridCellTile,
        DockStackItemIcon,
        DockStackRowTile;
export 'dock_stack_views.dart' show DockStackFolderFace;

/// A folder stack opened above (or beside) its dock icon.
///
/// One pointer region covers the whole scene and asks the geometry which row is
/// under the pointer, so a row that grows on hover keeps its hit area. A press
/// that lands on no row — the empty desktop, or the folder icon itself — folds
/// the stack back into the icon, which is how it closes.
class DockStackView extends StatefulWidget {
  const DockStackView({
    required this.entries,
    required this.anchor,
    required this.bounds,
    this.folderPath,
    this.sort = DockStackSortMode.added,
    this.order = const <String>[],
    this.anchorNow,
    this.workArea,
    required this.position,
    required this.mode,
    this.title,
    required this.zh,
    required this.onDismiss,
    required this.onOpenFolder,
    this.onOpenPath,
    required this.onOpenEntry,
    this.onReorder,
    this.onTrash,
    this.trashRect,
    this.touchHitSlop = DockSettings.defaultTouchHitSlop,
    this.touchEdgeSwipeThreshold = DockSettings.defaultTouchEdgeSwipeThreshold,
    this.showHiddenFiles = false,
    this.maxFanItems = DockSettings.defaultFolderMaxFanItems,
    this.maxGridColumns = DockSettings.defaultFolderGridColumns,
    this.stacked = true,
    this.onProgress,
    super.key,
  });

  final List<DockStackEntry> entries;
  final String? folderPath;
  final DockStackSortMode sort;
  final List<String> order;

  /// The folder icon's rectangle in scene coordinates.
  final Rect anchor;

  /// The icon's rectangle right now, for the cards' flight. Null falls back to
  /// [anchor].
  final Rect Function()? anchorNow;

  /// The monitor's rectangle in scene coordinates, so the stack stays on it.
  final Rect bounds;

  /// The output minus the system bar strip.
  final Rect? workArea;

  /// Which edge the dock sits on.
  final DockPosition position;

  /// The view the user picked.
  final DockStackMode mode;

  /// The folder's name, drawn as the grid/list panel's header.
  final String? title;

  final bool zh;

  /// Called once the rows have folded back, so the portal can be dropped.
  final VoidCallback onDismiss;
  final VoidCallback onOpenFolder;

  /// Opens a specific folder path (e.g. a drilled-down subfolder in Grid view).
  final ValueChanged<String>? onOpenPath;
  final ValueChanged<DockStackEntry> onOpenEntry;

  /// Called with the file names in their new order after a drag.
  final ValueChanged<List<String>>? onReorder;

  /// Called when a row is dropped on the trash target.
  final ValueChanged<DockStackEntry>? onTrash;

  /// The trash icon's rectangle in scene coordinates.
  final Rect? trashRect;
  final double touchHitSlop;
  final double touchEdgeSwipeThreshold;
  final bool showHiddenFiles;
  final int maxFanItems;
  final int maxGridColumns;
  final bool stacked;
  final ValueChanged<double>? onProgress;

  @override
  State<DockStackView> createState() => DockStackViewState();
}

class DockStackViewState extends State<DockStackView>
    with SingleTickerProviderStateMixin {
  static const KitSpringTuning _openTuning = KitSpringTuning(380, 0.88);
  static const KitSpringTuning _closeTuning = KitSpringTuning(460, 0.98);

  late final KitSpring _spring = KitSpring(0, _openTuning);
  late final KitSprings _springs = KitSprings(
    this,
    <KitSpring>[_spring],
    tolerance: 0.004,
  );
  late final DockStackController _controller = DockStackController(
    isMounted: () => mounted,
    isClosing: () => _closing,
    getConfig: _config,
    onRequestState: () {
      if (mounted) setState(() {});
    },
    onDismiss: _dismiss,
  );

  /// Triggers the smooth macOS spring collapse back into the Dock icon.
  void dismiss() => _dismiss();

  bool _launched = false;
  bool _closing = false;
  bool _awaitingThumbs = false;
  bool _thumbsDirty = false;
  bool _dragYielded = false;
  int _lastSeenDragEndSeq = 0;
  ({DockStackEntry entry, Offset anchor})? _entryMenu;
  DockStackEntry? _quickLookEntry;

  double get _easedProgress => _spring.value.clamp(0.0, 1.0);

  DockStackConfig _config() => DockStackConfig(
    entries: widget.entries,
    sort: widget.sort,
    anchor: widget.anchor,
    bounds: widget.bounds,
    workArea: widget.workArea,
    position: widget.position,
    mode: widget.mode,
    title: widget.title,
    zh: widget.zh,
    showHiddenFiles: widget.showHiddenFiles,
    maxFanItems: widget.maxFanItems,
    maxGridColumns: widget.maxGridColumns,
    touchEdgeSwipeThreshold: widget.touchEdgeSwipeThreshold,
    trashRect: widget.trashRect,
    onOpenFolder: widget.onOpenFolder,
    onOpenPath: widget.onOpenPath,
    onOpenEntry: widget.onOpenEntry,
    onReorder: widget.onReorder,
    onTrash: widget.onTrash,
    toGlobal: (local) {
      final box = context.findRenderObject() as RenderBox?;
      return box != null && box.hasSize ? box.localToGlobal(local) : local;
    },
  );

  void _emitProgress() {
    widget.onProgress?.call(_easedProgress);
  }

  void _onSpringRest() {
    if (!mounted) return;
    if (_closing) {
      widget.onProgress?.call(0.0);
      widget.onDismiss();
      return;
    }
    if (_thumbsDirty) {
      _thumbsDirty = false;
      setState(() => _controller.invalidateLayout());
    }
    _controller.requestVisibleSliceThumbs();
  }

  @override
  void initState() {
    super.initState();
    _springs.onRest = _onSpringRest;
    _springs.addListener(_emitProgress);
    _lastSeenDragEndSeq = shellCrossSurfaceDragBus.lastEnded?.sequence ?? 0;
    kitCrossSurfaceDragListenable.addListener(_onCrossSurfaceDragChanged);
    dockThumbsRevision.addListener(_onThumbsReady);
    DefaultFileManager.addListener(_onFileManagerChanged);
    unawaited(DefaultFileManager.resolve());
    _controller.requestStackThumbs(widget.entries);
  }

  @override
  void didUpdateWidget(covariant DockStackView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entries != widget.entries) {
      _controller.requestStackThumbs(widget.entries);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_launched) return;
    _launched = true;
    if (KitMotion.reduced(context)) {
      _spring
        ..target = 1
        ..settle();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _emitProgress();
      });
      return;
    }
    _spring
      ..tune(_openTuning)
      ..target = 1;
    _springs.kick();
  }

  @override
  void dispose() {
    DockStackThumbs.cancelPending();
    kitCrossSurfaceDragListenable.removeListener(_onCrossSurfaceDragChanged);
    dockThumbsRevision.removeListener(_onThumbsReady);
    DefaultFileManager.removeListener(_onFileManagerChanged);
    _springs.removeListener(_emitProgress);
    _controller.dispose();
    _springs.dispose();
    super.dispose();
  }

  void _onCrossSurfaceDragChanged() {
    if (!mounted || _closing) return;
    final nextYielded = shellCrossSurfaceDragBus.isSourceYielded('dock.stack');
    if (nextYielded != _dragYielded) {
      setState(() => _dragYielded = nextYielded);
    }
    final ended = shellCrossSurfaceDragBus.lastEnded;
    if (ended != null && ended.sequence != _lastSeenDragEndSeq) {
      _lastSeenDragEndSeq = ended.sequence;
      if (ended.payload.sourceSurfaceId == 'dock.stack' &&
          (ended.outcome == ShellDragEndOutcome.dropped ||
              ended.outcome == ShellDragEndOutcome.absorb)) {
        _dismiss();
      }
    }
  }

  void _onFileManagerChanged() {
    if (!mounted || _closing) return;
    setState(() => _controller.invalidateLayout());
  }

  void _onThumbsReady() {
    if (!mounted || _closing) return;
    if (_springs.moving) {
      _thumbsDirty = true;
      return;
    }
    setState(() => _controller.invalidateLayout());
  }

  void _warmThumbsIfStale() {
    if (_awaitingThumbs || !DockStackThumbs.stale) return;
    _awaitingThumbs = true;
    DockStackThumbs.warm().then(
      (_) {
        if (!mounted || _closing) return;
        _awaitingThumbs = false;
        if (_springs.moving) {
          _thumbsDirty = true;
          return;
        }
        setState(() => _controller.invalidateLayout());
      },
      onError: (_) {
        if (mounted) _awaitingThumbs = false;
      },
    );
  }

  void _syncQuickLookSelection(DockStackLayout layout) {
    if (_quickLookEntry == null) return;
    final idx = _controller.selected;
    if (idx < 0 || idx >= layout.rows.length) return;
    final next = layout.rows[idx].entry;
    if (next != null && next.path != _quickLookEntry!.path) {
      setState(() => _quickLookEntry = next);
    }
  }

  void _toggleQuickLook(DockStackLayout layout) {
    if (_closing || _controller.queryFocus.hasFocus) return;
    if (_quickLookEntry != null) {
      setState(() => _quickLookEntry = null);
      return;
    }
    final idx = _controller.selected >= 0
        ? _controller.selected
        : (_controller.hovered ?? -1);
    if (idx < 0 || idx >= layout.rows.length) return;
    final entry = layout.rows[idx].entry;
    if (entry == null) return;
    setState(() {
      _entryMenu = null;
      _quickLookEntry = entry;
    });
  }

  Rect _stackBoundsForQuickLook(DockStackLayout layout) {
    if (!layout.isFan && layout.width > 0 && layout.height > 0) {
      return Rect.fromLTWH(
        layout.origin.dx,
        layout.origin.dy,
        layout.width,
        layout.height,
      );
    }
    if (layout.fan.isNotEmpty) {
      var minX = double.infinity;
      var minY = double.infinity;
      var maxX = double.negativeInfinity;
      var maxY = double.negativeInfinity;
      for (final f in layout.fan) {
        minX = math.min(minX, f.centerX - f.width / 2);
        maxX = math.max(maxX, f.centerX + f.width / 2);
        minY = math.min(minY, f.centerY - f.height / 2);
        maxY = math.max(maxY, f.centerY + f.height / 2);
      }
      if (minX.isFinite && minY.isFinite) {
        return Rect.fromLTRB(minX, minY, maxX, maxY);
      }
    }
    return widget.anchor;
  }

  Widget _buildQuickLookOverlay(DockStackLayout layout) {
    final entry = _quickLookEntry!;
    const cardW = 280.0;
    const cardH = 310.0;
    const gap = 12.0;
    final panel = _stackBoundsForQuickLook(layout);
    // Prefer sitting beside the stack panel (left or right) so Quick Look never
    // covers the stack rows on any Dock edge (bottom, top, left, or right).
    final rightSpace = widget.bounds.right - (panel.right + gap);
    final leftSpace = (panel.left - gap) - widget.bounds.left;
    final double rawLeft;
    if (rightSpace >= cardW) {
      rawLeft = panel.right + gap;
    } else if (leftSpace >= cardW) {
      rawLeft = panel.left - gap - cardW;
    } else {
      rawLeft = panel.center.dx - cardW / 2;
    }
    final left = rawLeft
        .clamp(
          widget.bounds.left + gap,
          math.max(widget.bounds.left + gap, widget.bounds.right - cardW - gap),
        )
        .toDouble();
    final top = (panel.center.dy - cardH / 2)
        .clamp(
          widget.bounds.top + gap,
          math.max(widget.bounds.top + gap, widget.bounds.bottom - cardH - gap),
        )
        .toDouble();
    return Positioned(
      left: left,
      top: top,
      width: cardW,
      child: DockStackQuickLookCard(
        entry: entry,
        zh: widget.zh,
        onOpen: () {
          setState(() => _quickLookEntry = null);
          widget.onOpenEntry(entry);
          _dismiss();
        },
        onDismiss: () => setState(() => _quickLookEntry = null),
      ),
    );
  }

  void _openEntryContextMenu(Offset point, DockStackLayout layout) {
    if (_closing) return;
    final index = layout.hitTest(point, _controller.scroll);
    if (index == null || index >= layout.rows.length) {
      if (_entryMenu != null) setState(() => _entryMenu = null);
      return;
    }
    final entry = layout.rows[index].entry;
    if (entry == null) {
      if (_entryMenu != null) setState(() => _entryMenu = null);
      return;
    }
    setState(() => _entryMenu = (entry: entry, anchor: point));
  }

  Widget _buildEntryContextMenu() {
    final active = _entryMenu!;
    final entry = active.entry;
    final zh = widget.zh;
    const menuWidth = 196.0;
    const menuHeight = 168.0;
    final left = active.anchor.dx
        .clamp(
          widget.bounds.left + 8.0,
          math.max(
            widget.bounds.left + 8.0,
            widget.bounds.right - menuWidth - 8.0,
          ),
        )
        .toDouble();
    final top = active.anchor.dy
        .clamp(
          widget.bounds.top + 8.0,
          math.max(
            widget.bounds.top + 8.0,
            widget.bounds.bottom - menuHeight - 8.0,
          ),
        )
        .toDouble();
    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => setState(() => _entryMenu = null),
            onSecondaryTap: () => setState(() => _entryMenu = null),
          ),
        ),
        Positioned(
          left: left,
          top: top,
          width: menuWidth,
          child: DockMenuPanel(
            radius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  DockMenuRow(
                    icon: Icons.open_in_new_rounded,
                    label: zh ? '打开' : 'Open',
                    onTap: () {
                      setState(() => _entryMenu = null);
                      widget.onOpenEntry(entry);
                    },
                  ),
                  DockMenuRow(
                    icon: Icons.visibility_outlined,
                    label: zh ? '快速预览' : 'Quick Look',
                    onTap: () {
                      setState(() {
                        _entryMenu = null;
                        _quickLookEntry = entry;
                      });
                    },
                  ),
                  DockMenuRow(
                    icon: Icons.folder_open_outlined,
                    label: DockStackLayoutSolver.showLabel(zh),
                    onTap: () {
                      setState(() => _entryMenu = null);
                      _dismiss();
                      unawaited(DockExtras.revealPath(entry.path));
                    },
                  ),
                  DockMenuRow(
                    icon: Icons.content_copy_rounded,
                    label: zh ? '复制路径' : 'Copy Path',
                    onTap: () {
                      setState(() => _entryMenu = null);
                      unawaited(
                        Clipboard.setData(ClipboardData(text: entry.path)),
                      );
                      emitDockDropToast(
                        title: kitTr(context, 'Path copied'),
                        icon: 'copy',
                        tone: 'neutral',
                        alwaysShow: true,
                      );
                    },
                  ),
                  if (widget.onTrash != null) ...<Widget>[
                    const DockMenuSeparator(),
                    DockMenuRow(
                      icon: Icons.delete_outline_rounded,
                      label: zh ? '移到废纸篓' : 'Move to Trash',
                      onTap: () {
                        setState(() => _entryMenu = null);
                        widget.onTrash!(entry);
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _dismiss() {
    if (_entryMenu != null || _quickLookEntry != null) {
      setState(() {
        _entryMenu = null;
        _quickLookEntry = null;
      });
    }
    if (_closing) return;
    _closing = true;
    if (_controller.hovered != null) {
      setState(() => _controller.hovered = null);
    }
    if (KitMotion.reduced(context)) {
      widget.onProgress?.call(0.0);
      widget.onDismiss();
      return;
    }
    _spring
      ..tune(_closeTuning)
      ..target = 0;
    _springs.kick();
  }

  @override
  Widget build(BuildContext context) {
    final layout = _controller.layoutFor(context);
    _warmThumbsIfStale();
    final Widget? hoistedPanelContent = layout.isFan
        ? null
        : RepaintBoundary(child: _buildPanelBody(layout));
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_quickLookEntry != null) {
            setState(() => _quickLookEntry = null);
            return;
          }
          if (_entryMenu != null) {
            setState(() => _entryMenu = null);
            return;
          }
          _controller.escape();
        },
        const SingleActivator(LogicalKeyboardKey.slash): _controller.openSearch,
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _controller.openSearch,
        const SingleActivator(LogicalKeyboardKey.arrowUp): () {
          _controller.arrow(up: true);
          _syncQuickLookSelection(layout);
        },
        const SingleActivator(LogicalKeyboardKey.arrowDown): () {
          _controller.arrow(up: false);
          _syncQuickLookSelection(layout);
        },
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
          _controller.moveSelection(-layout.columns);
          _syncQuickLookSelection(layout);
        },
        const SingleActivator(LogicalKeyboardKey.arrowRight): () {
          _controller.moveSelection(layout.columns);
          _syncQuickLookSelection(layout);
        },
        const SingleActivator(LogicalKeyboardKey.enter):
            _controller.activateSelection,
        const SingleActivator(LogicalKeyboardKey.numpadEnter):
            _controller.activateSelection,
      },
      child: Focus(
        autofocus: true,
        onKeyEvent: (_, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.space &&
              !_controller.queryFocus.hasFocus) {
            _toggleQuickLook(layout);
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: MouseRegion(
          onHover: (event) => _controller.hoverAt(event.localPosition, layout),
          onExit: (_) => _controller.hoverAt(null, layout),
          child: Listener(
            onPointerSignal: (event) => _controller.wheel(event, layout),
            onPointerDown: _controller.onPointerDown,
            onPointerMove: _controller.onPointerMove,
            onPointerUp: _controller.onPointerClear,
            onPointerCancel: _controller.onPointerClear,
            child: AnimatedBuilder(
              animation: _springs,
              child: hoistedPanelContent,
              builder: (context, panelChild) =>
                  _buildSceneStack(layout, panelChild),
            ),
          ),
        ),
      ),
    );
  }

  void _openFolderPath(String path) {
    _dismiss();
    if (widget.onOpenPath != null) {
      widget.onOpenPath!(path);
    } else {
      unawaited(DockExtras.openPath(path));
    }
  }

  Widget _buildPanelBody(DockStackLayout layout) {
    final max = math.max(0.0, layout.contentHeight - layout.height);
    final scroll = _controller.scroll.clamp(0.0, max);
    final activeTitle = _controller.activeTitle(widget.title);
    final openLabel = DockStackLayoutSolver.openLabel(widget.zh);
    if (layout.isList) {
      return DockStackListContent(
        layout: layout,
        activeTitle: activeTitle,
        openLabel: openLabel,
        scrollController: _controller.gridController(scroll),
        showHiddenFiles: widget.showHiddenFiles,
        zh: widget.zh,
        selectedIndex: _controller.selected,
        onDismiss: _dismiss,
        onOpenFolder: _controller.openActiveFolder,
        onOpenPath: _openFolderPath,
        onActivateRow: _controller.activate,
        onOpenEntry: widget.onOpenEntry,
        onSecondaryTapEntry: (entry, globalPos) {
          final box = context.findRenderObject() as RenderBox?;
          final local = box == null ? globalPos : box.globalToLocal(globalPos);
          setState(() => _entryMenu = (entry: entry, anchor: local));
        },
      );
    }
    final breadcrumb = _controller.drillStack.isEmpty
        ? ''
        : <String>[
            if (widget.title != null && widget.title!.isNotEmpty) widget.title!,
            for (final frame in _controller.drillStack) frame.label,
          ].join(' / ');
    return DockStackGridContent(
      layout: layout,
      scrollOffset: _controller.scroll,
      scrollController: _controller.gridController(scroll),
      drilled: _controller.drillStack.isNotEmpty,
      activeTitle: activeTitle,
      breadcrumb: breadcrumb,
      openLabel: openLabel,
      zh: widget.zh,
      hovered: _controller.hovered,
      selected: _controller.selected,
      dragging: _controller.dragging,
      dragFrom: _controller.dragFrom,
      dragTo: _controller.dragTo,
      onDrillBack: _controller.drillBack,
      onOpenFolder: _controller.openActiveFolder,
    );
  }

  Widget _buildSceneStack(DockStackLayout layout, Widget? panelChild) {
    final cfg = _config();
    final icon = layout.isFan
        ? (widget.anchorNow?.call() ?? widget.anchor)
        : widget.anchor;
    final hasGridHeader =
        _controller.activeTitle(widget.title) != null ||
        _controller.drillStack.isNotEmpty;
    final searchShown = _controller.searchShown(cfg);
    final roomBounds = DockStackLayoutSolver.room(
      position: widget.position,
      anchor: widget.anchor,
      bounds: widget.bounds,
      workArea: widget.workArea,
      searchShown: searchShown,
    );
    final searchRect = searchShown
        ? computeDockStackSearchRect(
            layout: layout,
            bounds: widget.bounds,
            anchor: widget.anchor,
            position: widget.position,
            roomTop: roomBounds.top,
            hasGridHeader: hasGridHeader,
          )
        : null;
    _controller.searchRect = searchRect;
    final hasSideEdge =
        DockStackLayoutSolver.sideEdge(widget.position, widget.anchor) != null;
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        DockStackGestureCatcher(
          onTapUp: (pos) {
            if (_entryMenu != null) {
              setState(() => _entryMenu = null);
              return;
            }
            _controller.press(pos, layout);
          },
          onSecondaryTapUp: (pos) => _openEntryContextMenu(pos, layout),
          onDragStart: (pos) => _controller.dragStart(pos, layout),
          onDragUpdate: (pos) => _controller.dragUpdate(pos, layout),
          onDragEnd: () => _controller.dragEnd(layout),
          onDragCancel: _controller.dragCancel,
        ),
        Positioned.fill(
          child: IgnorePointer(
            ignoring: _dragYielded,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 130),
              curve: Curves.easeOutCubic,
              opacity: _dragYielded ? 0.0 : 1.0,
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  if (layout.isFan)
                    for (var i = layout.rows.length - 1; i >= 0; i--)
                      DockStackFanRow(
                        key: ValueKey<String>('stack-row-$i'),
                        layout: layout,
                        index: i,
                        icon: icon,
                        rowProgress: _rowProgress(i, layout.rows.length),
                        closing: _closing,
                        stacked: widget.stacked,
                        lit:
                            _controller.hovered == i ||
                            _controller.selected == i,
                        lifting: _controller.dragFrom == i,
                        dropTarget:
                            _controller.dragging &&
                            _controller.dragTo == i &&
                            _controller.dragFrom != i,
                      )
                  else if (layout.isList)
                    DockStackCalloutPanel(
                      layout: layout,
                      anchor: widget.anchor,
                      position: widget.position,
                      hasSideEdge: hasSideEdge,
                      headerOffset: 0,
                      tailSpan: 10.0,
                      baseRadius: 14,
                      panelProgress: _easedProgress,
                      content: panelChild!,
                    )
                  else
                    DockStackCalloutPanel(
                      layout: layout,
                      anchor: widget.anchor,
                      position: widget.position,
                      hasSideEdge: hasSideEdge,
                      headerOffset: hasGridHeader
                          ? DockStackLayoutSolver.gridHeaderHeight
                          : 0.0,
                      footerOffset: DockStackLayoutSolver.gridFooterHeight,
                      tailSpan: 11.0,
                      baseRadius: 22,
                      panelProgress: _easedProgress,
                      content: panelChild!,
                    ),
                  if (searchRect != null)
                    DockStackSearchOverlay(
                      rect: searchRect,
                      panelProgress: _easedProgress,
                      controller: _controller.query,
                      focusNode: _controller.queryFocus,
                      zh: widget.zh,
                      onQueryChanged: (_) => setState(() {
                        _controller.invalidateLayout();
                        _controller.selected = -1;
                      }),
                    ),
                  if (_controller.dragging && widget.trashRect != null)
                    DockStackTrashTarget(
                      trashRect: widget.trashRect!,
                      overTrash: _controller.overTrash,
                    ),
                ],
              ),
            ),
          ),
        ),
        if (_controller.dragging &&
            !_controller.crossBusDragging &&
            _controller.dragPoint != null &&
            _controller.dragFrom != null &&
            _controller.dragFrom! < layout.rows.length)
          DockStackDragGhost(
            row: layout.rows[_controller.dragFrom!],
            point: _controller.dragPoint!,
            overTrash: _controller.overTrash,
          ),
        if (_quickLookEntry != null) _buildQuickLookOverlay(layout),
        if (_entryMenu != null) _buildEntryContextMenu(),
      ],
    );
  }

  double _rowProgress(int index, int count) {
    final raw = _spring.value;
    if (!_closing) {
      const span = 0.055;
      final frac = count <= 1 ? 0.0 : index / (count - 1);
      final delay = frac * span;
      return (raw - delay) / (1.0 - span);
    }
    const span = 0.065;
    final fracFromTop = count <= 1 ? 0.0 : (count - 1 - index) / (count - 1);
    final inv = (1.0 - raw).clamp(0.0, 1.0);
    final closeP = ((inv - fracFromTop * span) / (1.0 - span)).clamp(0.0, 1.0);
    return 1.0 - closeP;
  }
}
