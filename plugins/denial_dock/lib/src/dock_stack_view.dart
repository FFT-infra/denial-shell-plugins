import 'dart:async' show unawaited;
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:denial_shell_kit/glass_card.dart';
import 'package:denial_shell_kit/kit_glass.dart';
import 'package:denial_shell_kit/kit_material.dart' show KitTier;
import 'package:denial_shell_kit/kit_motion.dart';
import 'package:denial_shell_kit/kit_springs.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/gestures.dart'
    show
        LongPressGestureRecognizer,
        PanGestureRecognizer,
        PointerDeviceKind,
        PointerScrollEvent,
        PointerSignalEvent,
        TapGestureRecognizer;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'dock_look_style.dart';
import 'dock_drag.dart';
import 'dock_mac_icons.dart';
import 'dock_menu.dart';
import 'dock_mime_icons.dart';
import 'dock_settings.dart'
    show DockPosition, DockSettings, DockStackMode, DockStackSortMode;
import 'dock_pile.dart';
import 'dock_stack_fan.dart';
import 'dock_stack_files.dart';
import 'dock_stack_grid.dart';
import 'dock_stack_style.dart';
import 'dock_stack_thumbs.dart';
import 'dock_text_thumb.dart';
import 'dock_text_thumb_card.dart';
import 'dock_touch_math.dart';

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
    this.onProgress,
    super.key,
  });

  final List<DockStackEntry> entries;
  final String? folderPath;
  final DockStackSortMode sort;
  final List<String> order;

  /// The folder icon's rectangle in scene coordinates.
  final Rect anchor;

  /// The icon's rectangle right now, for the cards' flight. The dock lifts and
  /// slides its icons as the pointer moves, so the rect measured when the fan
  /// opened is stale by the time the rows fold back: they would land beside
  /// the icon instead of on it. Null falls back to [anchor].
  final Rect Function()? anchorNow;

  /// The monitor's rectangle in scene coordinates, so the stack stays on it.
  final Rect bounds;

  /// The output minus the system bar strip. A fan that grew into the full
  /// output would climb under the top bar, so the rows stop at this edge.
  final Rect? workArea;

  /// Which edge the dock sits on, so a side dock opens beside the icon rather
  /// than above it.
  final DockPosition position;

  /// The view the user picked. `auto` falls back to a grid once the fan would
  /// not fit, the way Finder does.
  final DockStackMode mode;

  /// The folder's name, drawn as the grid panel's header the way macOS titles
  /// it.
  final String? title;

  final bool zh;

  /// Called once the rows have folded back, so the portal can be dropped.
  final VoidCallback onDismiss;
  final VoidCallback onOpenFolder;

  /// Opens a specific folder path (e.g. a drilled-down subfolder in Grid view).
  final ValueChanged<String>? onOpenPath;
  final ValueChanged<DockStackEntry> onOpenEntry;

  /// Called with the file names in their new order after a drag, in either
  /// view. Null leaves the stack read-only.
  final ValueChanged<List<String>>? onReorder;

  /// Called when a row is dropped on the trash target.
  final ValueChanged<DockStackEntry>? onTrash;

  /// The trash icon's rectangle in scene coordinates. Drawn as a drop target
  /// only while a row is being dragged.
  final Rect? trashRect;
  final double touchHitSlop;
  final double touchEdgeSwipeThreshold;
  final bool showHiddenFiles;
  final int maxFanItems;
  final int maxGridColumns;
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
    tolerance: 0.0008,
  );

  /// Triggers the smooth macOS spring collapse back into the Dock icon.
  void dismiss() => _dismiss();

  bool _launched = false;
  bool _searchVisible = false;
  Offset? _touchSwipeStart;
  int? _touchSwipePointer;

  /// Grid subfolder drill-down stack: each frame holds the folder path, label,
  /// and cached directory listing.
  final List<({String path, String label, List<DockStackEntry> entries})>
      _drillStack =
      <({String path, String label, List<DockStackEntry> entries})>[];
  final Map<String, List<DockStackEntry>> _subfolderCache =
      <String, List<DockStackEntry>>{};
  int _drillGen = 0;

  List<DockStackEntry> get _activeEntries =>
      _drillStack.isEmpty ? widget.entries : _drillStack.last.entries;

  String? get _activeTitle =>
      _drillStack.isEmpty ? widget.title : _drillStack.last.label;

  void _drillInto(DockStackEntry folder) {
    final cached = _subfolderCache[folder.path];
    final initial = cached ?? const <DockStackEntry>[];
    if (initial.isNotEmpty) {
      final files = <String>[
        for (final e in initial.take(24))
          if (!e.isDirectory) e.path,
      ];
      if (files.isNotEmpty) {
        unawaited(DockStackThumbs.request(files));
        unawaited(DockMimeIcons.request(files));
      }
    }
    final gen = ++_drillGen;
    _query.clear();
    setState(() {
      _drillStack.add((path: folder.path, label: folder.name, entries: initial));
      _layout = null;
      _scroll = 0;
      _hovered = null;
      _selected = -1;
    });
    final targetDepth = _drillStack.length - 1;
    unawaited(
      DockStackFiles.listAsync(
        folder.path,
        sort: widget.sort,
        includeHidden: widget.showHiddenFiles,
      ).then((entries) {
        if (!mounted || gen != _drillGen) return;
        if (_subfolderCache.length >= 16) {
          _subfolderCache.remove(_subfolderCache.keys.first);
        }
        _subfolderCache[folder.path] = entries;
        final files = <String>[
          for (final e in entries.take(24))
            if (!e.isDirectory) e.path,
        ];
        if (files.isNotEmpty) {
          unawaited(DockStackThumbs.request(files));
          unawaited(DockMimeIcons.request(files));
        }
        if (targetDepth < _drillStack.length &&
            _drillStack[targetDepth].path == folder.path) {
          setState(() {
            _drillStack[targetDepth] = (
              path: folder.path,
              label: folder.name,
              entries: entries,
            );
            _layout = null;
          });
        }
      }),
    );
  }

  void _drillBack() {
    if (_drillStack.isEmpty) return;
    _drillGen++;
    _query.clear();
    setState(() {
      _drillStack.removeLast();
      _layout = null;
      _scroll = 0;
      _hovered = null;
      _selected = -1;
    });
  }

  void _openActiveFolder() {
    if (_drillStack.isNotEmpty && widget.onOpenPath != null) {
      widget.onOpenPath!(_drillStack.last.path);
    } else {
      widget.onOpenFolder();
    }
  }

  _StackLayout? _layout;
  Object? _layoutKey;

  int? _hovered;
  bool _closing = false;
  bool _awaitingThumbs = false;
  bool _thumbsDirty = false;

  /// The search field's text. Typing narrows the stack to the names that
  /// contain it; an empty query shows everything.
  final TextEditingController _query = TextEditingController();
  final FocusNode _queryFocus = FocusNode(debugLabel: 'Stack search');

  /// Keyboard selection; -1 until an arrow key moves it, so Enter does nothing
  /// on a stack the user has only clicked open.
  int _selected = -1;

  /// Scroll offset of the grid, in pixels.
  double _scroll = 0;

  /// Drag: the row picked up, the row under the pointer, where the pointer
  /// began, and where it is now.
  int? _dragFrom;
  int? _dragTo;
  Offset? _dragStartPoint;
  Offset? _dragPoint;

  /// True while the pointer is over the trash target.
  bool _overTrash = false;

  /// The search field's rectangle, remembered so a pan starting in it is left
  /// to the field.
  Rect? _searchRect;

  bool get _dragging => _dragFrom != null;

  double get _easedProgress => _spring.value.clamp(0.0, 1.0);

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
      setState(() => _layout = null);
    }
    _requestVisibleSliceThumbs();
  }

  @override
  void initState() {
    super.initState();
    _springs.onRest = _onSpringRest;
    _springs.addListener(_emitProgress);
    dockThumbsRevision.addListener(_onThumbsReady);
    _requestStackThumbs();
  }

  @override
  void didUpdateWidget(covariant DockStackView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entries != widget.entries) {
      _requestStackThumbs();
    }
  }

  void _requestStackThumbs() {
    final paths = <String>[
      for (final e in widget.entries.take(24))
        if (!e.isDirectory) e.path,
    ];
    if (paths.isNotEmpty) {
      DockStackThumbs.request(paths);
      DockMimeIcons.request(paths);
    }
  }

  void _requestVisibleSliceThumbs() {
    final layout = _layout;
    if (layout == null || layout.isFan) return;
    final paths = <String>[];
    if (layout.isList) {
      final start = math.max(0, (_scroll / 30.0).floor() - 2);
      final visibleCount = (layout.height / 30.0).ceil() + 6;
      for (final row in layout.rows.skip(start).take(visibleCount)) {
        final entry = row.entry;
        if (entry != null && !entry.isDirectory) paths.add(entry.path);
      }
    } else {
      final minTop = _scroll - DockStackGrid.cell;
      final maxTop = _scroll + layout.height + DockStackGrid.cell;
      for (final cell in layout.grid) {
        if (cell.top + cell.size < minTop || cell.top > maxTop) continue;
        final entry = layout.rows[cell.index].entry;
        if (entry != null && !entry.isDirectory) paths.add(entry.path);
      }
    }
    if (paths.isNotEmpty) {
      unawaited(DockStackThumbs.request(paths));
      unawaited(DockMimeIcons.request(paths));
    }
  }

  void _onThumbsReady() {
    if (!mounted || _closing) return;
    if (_springs.moving) {
      _thumbsDirty = true;
      return;
    }
    setState(() => _layout = null);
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
    dockThumbsRevision.removeListener(_onThumbsReady);
    _springs.removeListener(_emitProgress);
    _gridControllerInstance?.dispose();
    _query.dispose();
    _queryFocus.dispose();
    _springs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layout = _layoutFor(context);
    // A thumbnail index that was not ready when the stack opened resolves a
    // moment later; redrawing then is what puts the previews in.
    if (!_awaitingThumbs && DockStackThumbs.stale) {
      _awaitingThumbs = true;
      DockStackThumbs.warm().then(
        (_) {
          if (!mounted || _closing) return;
          _awaitingThumbs = false;
          if (_springs.moving) {
            _thumbsDirty = true;
            return;
          }
          setState(() => _layout = null);
        },
        onError: (_) {
          if (!mounted) return;
          _awaitingThumbs = false;
        },
      );
    }
    final Widget? hoistedPanelContent = layout.isFan
        ? null
        : RepaintBoundary(
            child: layout.isList
                ? _buildListContent(context, layout)
                : _buildGridContent(context, layout),
          );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): _escape,
        const SingleActivator(LogicalKeyboardKey.slash): _openSearch,
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _openSearch,
        const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
            _arrow(up: true),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
            _arrow(up: false),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _moveSelection(-layout.columns),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _moveSelection(layout.columns),
        const SingleActivator(LogicalKeyboardKey.enter): _activateSelection,
        const SingleActivator(LogicalKeyboardKey.numpadEnter):
            _activateSelection,
      },
      child: Focus(
        autofocus: true,
        child: MouseRegion(
          onHover: (event) => _hoverAt(event.localPosition, layout),
          onExit: (_) => _hoverAt(null, layout),
          child: Listener(
            onPointerSignal: (event) => _wheel(event, layout),
            onPointerDown: (event) {
              if (event.kind != PointerDeviceKind.mouse &&
                  !(_searchRect?.contains(event.localPosition) ?? false)) {
                _touchSwipeStart = event.position;
                _touchSwipePointer = event.pointer;
              }
            },
            onPointerMove: (event) {
              if (_closing ||
                  _dragging ||
                  event.pointer != _touchSwipePointer ||
                  _touchSwipeStart == null) {
                return;
              }
              final d = event.position - _touchSwipeStart!;
              if (DockTouchMath.classifyEdgeSwipe(
                    widget.position,
                    dx: d.dx,
                    dy: d.dy,
                    threshold: widget.touchEdgeSwipeThreshold,
                  ) ==
                  DockSwipeDirection.outward) {
                _touchSwipeStart = null;
                _touchSwipePointer = null;
                _dismiss();
              }
            },
            onPointerUp: (event) {
              if (event.pointer == _touchSwipePointer) {
                _touchSwipeStart = null;
                _touchSwipePointer = null;
              }
            },
            onPointerCancel: (event) {
              if (event.pointer == _touchSwipePointer) {
                _touchSwipeStart = null;
                _touchSwipePointer = null;
              }
            },
            child: AnimatedBuilder(
              animation: _springs,
              child: hoistedPanelContent,
              builder: (context, panelChild) {
                // Measured once per frame rather than per row: the rows all
                // fold into the same icon.
                final icon = layout.isFan
                    ? (widget.anchorNow?.call() ?? widget.anchor)
                    : widget.anchor;
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // One catcher under everything answers presses and pans in
                    // scene coordinates. It sits below the rows rather than
                    // around them, so the search field above it keeps its own
                    // text selection.
                    Positioned.fill(
                      child: RawGestureDetector(
                        behavior: HitTestBehavior.opaque,
                        gestures: <Type, GestureRecognizerFactory>{
                          TapGestureRecognizer:
                              GestureRecognizerFactoryWithHandlers<
                                TapGestureRecognizer
                              >(TapGestureRecognizer.new, (instance) {
                                instance.onTapUp = (details) =>
                                    _press(details.localPosition, layout);
                              }),
                          PanGestureRecognizer:
                              GestureRecognizerFactoryWithHandlers<
                                PanGestureRecognizer
                              >(
                                () => PanGestureRecognizer(
                                  supportedDevices: const <PointerDeviceKind>{
                                    PointerDeviceKind.mouse,
                                    PointerDeviceKind.trackpad,
                                    PointerDeviceKind.stylus,
                                  },
                                ),
                                (instance) {
                                  instance
                                    ..onStart = ((details) => _dragStart(
                                      details.localPosition,
                                      layout,
                                    ))
                                    ..onUpdate = ((details) => _dragUpdate(
                                      details.localPosition,
                                      layout,
                                    ))
                                    ..onEnd = ((_) => _dragEnd(layout))
                                    ..onCancel = _dragCancel;
                                },
                              ),
                          LongPressGestureRecognizer:
                              GestureRecognizerFactoryWithHandlers<
                                LongPressGestureRecognizer
                              >(LongPressGestureRecognizer.new, (instance) {
                                instance
                                  ..onLongPressStart = ((details) => _dragStart(
                                    details.localPosition,
                                    layout,
                                  ))
                                  ..onLongPressMoveUpdate = ((details) =>
                                      _dragUpdate(
                                        details.localPosition,
                                        layout,
                                      ))
                                  ..onLongPressEnd = ((_) => _dragEnd(layout))
                                  ..onLongPressCancel = _dragCancel;
                              }),
                        },
                      ),
                    ),
                    if (layout.isFan) ...[
                      // Paint from back (`last`, Open-in-Files disc) to front
                      // (`0`, newest cover card) so during expand & collapse all
                      // cards telescope cleanly behind Cards 0, 1, 2 (`f_048`,
                      // `f_080` macOS Tahoe parity).
                      for (var i = layout.rows.length - 1; i >= 0; i--)
                        _buildFanRow(context, layout, i, icon),
                    ] else if (layout.isList)
                      _buildList(context, layout, panelChild!)
                    else
                      _buildGrid(context, layout, panelChild!),
                    if (_searchable &&
                        (_searchVisible ||
                            _query.text.isNotEmpty ||
                            _queryFocus.hasFocus))
                      _buildSearch(context, layout),
                    if (_dragging && widget.trashRect != null)
                      _buildTrashTarget(context),
                    if (_dragging) _buildGhost(context, layout),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  void _openSearch() {
    if (!_searchable) return;
    if (!_searchVisible) {
      setState(() => _searchVisible = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _queryFocus.requestFocus();
      });
    } else {
      _queryFocus.requestFocus();
    }
  }

  /// Escape clears a search, then steps up from a drilled subfolder, before
  /// closing the stack.
  void _escape() {
    if (_query.text.isNotEmpty || _searchVisible) {
      _query.clear();
      _queryFocus.unfocus();
      setState(() {
        _searchVisible = false;
        _layout = null;
      });
      return;
    }
    if (_drillStack.isNotEmpty) {
      _drillBack();
      return;
    }
    _dismiss();
  }

  // -- input ---------------------------------------------------------------

  void _hoverAt(Offset? point, _StackLayout layout) {
    if (_closing) return;
    final index = point == null ? null : layout.hitTest(point, _scroll);
    if (index == _hovered) return;
    setState(() => _hovered = index);
  }

  bool _insidePanel(Offset point, _StackLayout layout) {
    if (layout.isFan) return false;
    if (layout.isList) {
      return Rect.fromLTWH(
        layout.origin.dx,
        layout.origin.dy,
        layout.width,
        layout.height,
      ).contains(point);
    }
    final header = _drillStack.isNotEmpty ? 32.0 : 0.0;
    return Rect.fromLTWH(
      layout.origin.dx,
      layout.origin.dy - header,
      layout.width,
      layout.height + header,
    ).contains(point);
  }

  /// A press opens the row under it; anything outside the panel closes the stack.
  void _press(Offset point, _StackLayout layout) {
    if (_closing) return;
    final index = layout.hitTest(point, _scroll);
    if (index == null) {
      if (_insidePanel(point, layout)) return;
      _dismiss();
      return;
    }
    _activate(layout.rows[index]);
  }

  /// A pan begins on a file row, in either view. The search field and the
  /// panel's own empty space keep their presses, so text selection is not
  /// taken over by the drag.
  ///
  /// Reordering is off while a query narrows the list or when drilled into a
  /// subfolder: saving that order would overwrite the root folder's order.
  void _dragStart(Offset point, _StackLayout layout) {
    final reorderable =
        widget.onReorder != null &&
        _query.text.trim().isEmpty &&
        _drillStack.isEmpty;
    if (_closing || !reorderable && widget.onTrash == null) return;
    if (_searchRect?.contains(point) ?? false) return;
    final index = layout.hitTest(point, _scroll);
    if (index == null) return;
    final row = layout.rows[index];
    if (row.entry == null) return;
    setState(() {
      _dragFrom = index;
      _dragTo = index;
      _dragStartPoint = point;
      _dragPoint = point;
      _overTrash = false;
    });
  }

  /// While the pointer moves, the row under it becomes the drop target and the
  /// trash icon lights up when the pointer is over it. A pointer dragged past
  /// the last row keeps the last one rather than dropping the file on nothing.
  void _dragUpdate(Offset point, _StackLayout layout) {
    if (_dragFrom == null) return;
    final index = layout.hitTest(point, _scroll) ?? _dragTo;
    final overTrash = widget.trashRect?.contains(point) ?? false;
    setState(() {
      _dragPoint = point;
      _dragTo = index;
      _overTrash = overTrash;
    });
  }

  /// Releasing over the trash removes the file; releasing on another row
  /// reorders; a jittered mini-drag under 10px on the same row activates it.
  void _dragEnd(_StackLayout layout) {
    final from = _dragFrom;
    if (from == null) return;
    final to = _dragTo;
    final startPoint = _dragStartPoint;
    final endPoint = _dragPoint;
    final entry = from < layout.rows.length ? layout.rows[from].entry : null;
    final trash = _overTrash;
    final names = DockStackFiles.names(_visible);
    setState(() {
      _dragFrom = null;
      _dragTo = null;
      _dragStartPoint = null;
      _dragPoint = null;
      _overTrash = false;
    });
    if (entry == null) return;
    if (trash) {
      widget.onTrash?.call(entry);
      return;
    }
    if (!trash &&
        to == from &&
        startPoint != null &&
        endPoint != null &&
        (endPoint - startPoint).distance < 10.0) {
      _press(endPoint, layout);
      return;
    }
    if (_query.text.trim().isNotEmpty || _drillStack.isNotEmpty) return;
    if (to == null || to == from || layout.rows[to].entry == null) return;
    // A side stack leads with the row that opens the folder, so a row's place
    // among the files is its index less the rows ahead of it that are not
    // files.
    final lead = layout.rows.first.entry == null ? 1 : 0;
    final fromFile = from - lead;
    final toFile = to - lead;
    if (fromFile < 0 ||
        toFile < 0 ||
        fromFile >= names.length ||
        toFile >= names.length) {
      return;
    }
    widget.onReorder?.call(DockDrag.moved(names, fromFile, toFile));
  }

  /// A cancelled pan changes nothing, so the file is not trashed or moved by a
  /// gesture the system took back.
  void _dragCancel() {
    if (_dragFrom == null) return;
    setState(() {
      _dragFrom = null;
      _dragTo = null;
      _dragStartPoint = null;
      _dragPoint = null;
      _overTrash = false;
    });
  }

  void _wheel(PointerSignalEvent event, _StackLayout layout) {
    if (_closing || layout.isFan || !layout.scrolls) return;
    if (event is! PointerScrollEvent) return;
    final max = math.max(0.0, layout.contentHeight - layout.height);
    final next = (_scroll + event.scrollDelta.dy).clamp(0.0, max);
    if (next == _scroll) return;
    setState(() => _scroll = next);
    _requestVisibleSliceThumbs();
  }

  /// Up and Down. In a fan that rises from the dock the first row is the
  /// lowest, so Up walks away from the dock; everywhere else the rows read
  /// downward and Up is the row before.
  void _arrow({required bool up}) {
    final layout = _layout;
    if (layout == null || _closing || layout.rows.isEmpty) return;
    if (!layout.isFan) {
      _moveSelection(up ? -1 : 1);
      return;
    }
    final next = DockStackFan.step(
      current: _selected,
      count: layout.rows.length,
      towardDock: layout.rises ? !up : up,
    );
    setState(() {
      _selected = next;
      _hovered = next;
    });
  }

  void _moveSelection(int delta) {
    final layout = _layout;
    if (layout == null || _closing || layout.rows.isEmpty) return;
    final next = _selected < 0
        ? (delta > 0 ? 0 : layout.rows.length - 1)
        : (_selected + delta).clamp(0, layout.rows.length - 1);
    setState(() {
      _selected = next;
      _hovered = next;
    });
  }

  void _activateSelection() {
    final layout = _layout;
    if (layout == null || _closing) return;
    if (_selected < 0 || _selected >= layout.rows.length) return;
    _activate(layout.rows[_selected]);
  }

  void _activate(_StackRow row) {
    final entry = row.entry;
    if (entry == null) {
      _openActiveFolder();
      return;
    }
    final layout = _layout;
    if (entry.isDirectory && layout != null && !layout.isList) {
      _drillInto(entry);
      return;
    }
    widget.onOpenEntry(entry);
  }

  /// Folds the rows back into the icon, then drops the portal.
  ///
  /// The way back runs on its own spring from wherever each row is, so a
  /// stack closed while it is still opening turns round instead of jumping,
  /// and the last row out is the first one home.
  void _dismiss() {
    if (_closing) return;
    _closing = true;
    if (_hovered != null) setState(() => _hovered = null);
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

  // -- layout --------------------------------------------------------------

  /// Memoised: hovering a row rebuilds the view, and re-measuring every label
  /// and re-resolving every thumbnail on those frames is wasted work.
  _StackLayout _layoutFor(BuildContext context) {
    final key = (
      widget.anchor,
      widget.bounds,
      widget.position,
      widget.mode,
      identityHashCode(_activeEntries),
      _drillStack.length,
    );
    final cached = _layout;
    if (cached != null && _layoutKey == key) return cached;
    final layout = _computeLayout(context);
    _layout = layout;
    _layoutKey = key;
    return layout;
  }

  _StackLayout _computeLayout(BuildContext context) {
    final theme = context.shellTheme;
    final style = _plateStyle(theme);
    final entries = _visible;
    if (entries.isEmpty) {
      if (_drillStack.isNotEmpty) {
        return _gridLayout(theme, const <DockStackEntry>[]);
      }
      return _messageLayout(
        style,
        _activeEntries.isEmpty
            ? (widget.zh ? '文件夹是空的' : 'Empty folder')
            : (widget.zh ? '没有匹配的项目' : 'No matches'),
      );
    }
    // An explicit list is a menu of names, the way Finder's List view opens a
    // stack; it never falls back to another shape.
    if (widget.mode == DockStackMode.list) return _listLayout(entries, style);
    // The fan is what a folder of a few files opens into. `auto` falls back to
    // a grid when it cannot fit; `fan` truncates instead, because a grid is not
    // what the user asked for. A drilled subfolder always stays in Grid view.
    if (_drillStack.isEmpty && widget.mode != DockStackMode.grid) {
      final fan = _fanLayout(
        style,
        entries,
        truncate: widget.mode == DockStackMode.fan,
      );
      if (fan != null) return fan;
    }
    return _gridLayout(theme, entries);
  }

  /// The entries the query leaves, which is what the stack draws.
  List<DockStackEntry> get _visible =>
      DockStackFiles.filter(_activeEntries, _query.text);

  /// A search field is worth drawing only when there are enough files that
  /// finding one by eye is work.
  bool get _searchable => _activeEntries.length > 8;

  /// The scene y the rows grow from, and the scene y they must stay under.
  ///
  /// A search field takes the top of the room, so the rows start below it
  /// rather than under it.
  ({double top, double bottom}) get _room {
    const searchHeight = 38.0;
    final searchShown =
        _searchable &&
        (_searchVisible || _query.text.isNotEmpty || _queryFocus.hasFocus);
    final top = widget.position == DockPosition.top
        ? widget.anchor.bottom + DockStackFan.gap
        : (widget.workArea?.top ?? widget.bounds.top);
    return (
      top: top + 8 + (searchShown ? searchHeight : 0),
      bottom: widget.position == DockPosition.bottom
          ? widget.anchor.top - DockStackFan.gap
          : widget.bounds.bottom - 8,
    );
  }

  /// The x the rows start from, for a side dock.
  double? get _sideEdge => switch (widget.position) {
    DockPosition.bottom || DockPosition.top => null,
    DockPosition.left => widget.anchor.right + DockStackFan.gap,
    DockPosition.right => widget.anchor.left - DockStackFan.gap,
  };

  _StackLayout? _fanLayout(
    TextStyle style,
    List<DockStackEntry> entries, {
    required bool truncate,
  }) {
    final side = _sideEdge;
    if (side != null) {
      // Real macOS Finder/Dock automatically switches from Fan to Grid when the
      // Dock sits vertically on the Left or Right screen edge; explicit `fan`
      // keeps the side column when forced by the user.
      if (!truncate) return null;
      return _sideLayout(style, entries, side, truncate: truncate);
    }
    final maxLabel = _maxLabelWidthFor(widget.anchor.center.dx, null);
    // The top row is the way into the folder itself, so it takes a slot of
    // its own above the files.
    final widths = <double>[
      for (final entry in entries)
        _rowWidth(entry.name, style, maxWidth: maxLabel),
      _rowWidth(_openLabel, style, maxWidth: maxLabel),
    ];
    // Automatic view follows macOS: a fan that would have to leave files out
    // is replaced by the grid panel, which shows all of them. Only an explicit
    // fan truncates, and then its top row says how many it left out.
    if (!truncate &&
        !DockStackFan.fits(
          files: entries.length,
          bottom: _room.bottom,
          top: _room.top,
          widths: widths,
          maxRows: widget.maxFanItems,
        )) {
      return null;
    }
    final slots = DockStackFan.fitRows(
      bottom: _room.bottom,
      top: _room.top,
      widths: widths,
      maxRows: widget.maxFanItems,
    );
    final overflows = slots < entries.length + 1;
    final shown = overflows ? math.max(0, slots - 1) : entries.length;
    final rows = <_StackRow>[
      for (var i = 0; i < shown; i++) _StackRow.entry(entries[i]),
      _StackRow.open(
        overflows ? _moreLabel(entries.length - shown) : _openLabel,
      ),
    ];
    final reach = math.min(
      DockStackFan.shiftMax,
      DockStackFan.shift * math.pow(rows.length - 1, DockStackFan.shiftPower),
    );
    final lean = DockStackFan.leanFor(
      anchorX: widget.anchor.center.dx,
      left: widget.bounds.left + 8,
      right: widget.bounds.right - 8,
      reach: reach,
    );
    final leanMaxLabel = _maxLabelWidthFor(widget.anchor.center.dx, lean);
    final fittedRows = <_StackRow>[];
    final rowWidths = <double>[];
    for (final row in rows) {
      final fitted = _StackRowTile.fitLabelAndWidth(
        row.label,
        style,
        leanMaxLabel,
      );
      fittedRows.add(
        row.withFitted(fittedLabel: fitted.text, pillWidth: fitted.pillWidth),
      );
      rowWidths.add(
        fitted.pillWidth + DockStackFan.thumbGap + DockStackFan.thumbSize,
      );
    }
    final downward = widget.position == DockPosition.top;
    final geometry = _clampFan(
      DockStackFan.layout(
        widths: rowWidths,
        anchorX: widget.anchor.center.dx,
        bottom: _room.bottom,
        top: _room.top,
        downward: downward,
        lean: lean,
      ),
    );
    return _StackLayout.fan(
      fittedRows,
      geometry,
      iconLeading: lean == DockFanLean.left,
      rises: !downward,
    );
  }

  /// A side dock's stack: rows in a column beside the icon, centred on it, so
  /// the labels never trail back across the dock they came from.
  _StackLayout? _sideLayout(
    TextStyle style,
    List<DockStackEntry> entries,
    double edge, {
    required bool truncate,
  }) {
    final room = _room.bottom - _room.top;
    final slots = math.min(
      math.max(1, widget.maxFanItems),
      math.max(1, (room / DockStackFan.rowStep).floor()),
    );
    if (!truncate && slots < entries.length + 1) return null;
    final overflows = slots < entries.length + 1;
    final shown = overflows ? math.max(0, slots - 1) : entries.length;
    // The column reads downward, so the row that opens the folder leads it:
    // that keeps it the top item here as it is in a fan.
    final rows = <_StackRow>[
      _StackRow.open(
        overflows ? _moreLabel(entries.length - shown) : _openLabel,
      ),
      for (var i = 0; i < shown; i++) _StackRow.entry(entries[i]),
    ];
    final maxSideLabel = math.max(
      140.0,
      math.min(
        DockStackFan.labelMaxWidth * 1.6,
        widget.bounds.width -
            DockStackFan.thumbSize -
            DockStackFan.thumbGap -
            DockStackFan.padX * 2 -
            80,
      ),
    );
    final fittedRows = <_StackRow>[];
    final rowWidths = <double>[];
    for (final row in rows) {
      final fitted = _StackRowTile.fitLabelAndWidth(
        row.label,
        style,
        maxSideLabel,
      );
      fittedRows.add(
        row.withFitted(fittedLabel: fitted.text, pillWidth: fitted.pillWidth),
      );
      rowWidths.add(
        fitted.pillWidth + DockStackFan.thumbGap + DockStackFan.thumbSize,
      );
    }
    final widest = rowWidths.reduce(math.max);
    final toRight = widget.position == DockPosition.left;
    // A right-edge dock opens leftward; if the rows would run off the screen
    // they move inward, keeping their right edge on the icon's column.
    final anchorEdge = toRight
        ? edge
        : math.max(widget.bounds.left + 8, edge - widest);
    final geometry = DockStackFan.layoutSide(
      widths: rowWidths,
      anchorY: widget.anchor.center.dy,
      edgeX: anchorEdge,
      toRight: toRight,
    );
    return _StackLayout.fan(fittedRows, geometry, iconLeading: !toRight);
  }

  /// Rows of names in one panel, the height of the screen's room or the
  /// folder, whichever is shorter.
  _StackLayout _listLayout(List<DockStackEntry> entries, TextStyle style) {
    const rowHeight = 30.0;
    const pad = 6.0;
    final width = math.min(280.0, math.max(180.0, widget.bounds.width - 32));
    final room = _room.bottom - _room.top;
    final header = _activeTitle == null ? 0.0 : 28.0;
    const footer = 32.0;
    final content = entries.length * rowHeight + pad * 2 + header + footer;
    final height = math.min(content, room);
    final left = (widget.anchor.center.dx - width / 2)
        .clamp(
          widget.bounds.left + 16,
          math.max(widget.bounds.left + 16, widget.bounds.right - width - 16),
        )
        .toDouble();
    final top = widget.position == DockPosition.top
        ? _room.top
        : _room.bottom - height;
    return _StackLayout.list(
      [for (final entry in entries) _StackRow.entry(entry)],
      width: width,
      height: height,
      contentHeight: content,
      scrolls: content > height,
      origin: Offset(left, top),
    );
  }

  static TextStyle _gridCaptionStyle(ShellThemeData theme) =>
      theme.text.systemBarCaption.inLook.copyWith(
        color: theme.colors.textPrimary,
        fontSize: 11.2,
        fontWeight: FontWeight.w500,
        height: 1.15,
      );

  _StackLayout _gridLayout(ShellThemeData theme, List<DockStackEntry> entries) {
    final header = _drillStack.isNotEmpty ? 32.0 : 0.0;
    final captionStyle = _gridCaptionStyle(theme);
    final rows = <_StackRow>[
      for (final entry in entries)
        _StackRow.entry(entry).withFitted(
          fittedLabel:
              _StackRowTile.fitLabelAndWidth(entry.name, captionStyle, 84).text,
          pillWidth: 84,
        ),
      if (entries.isNotEmpty)
        _StackRow.open(_openLabel).withFitted(
          fittedLabel:
              _StackRowTile.fitLabelAndWidth(_openLabel, captionStyle, 84).text,
          pillWidth: 84,
        ),
    ];
    final grid = DockStackGrid.layout(
      count: math.max(1, rows.length),
      width: widget.bounds.width - 32,
      maxHeight: math.max(110.0, _room.bottom - _room.top - header),
      maxColumns: widget.maxGridColumns,
    );
    final left = (_sideEdge != null
            ? (_sideEdge! +
                  (widget.position == DockPosition.left ? 0.0 : -grid.width))
            : widget.anchor.center.dx - grid.width / 2)
        .clamp(
          widget.bounds.left + 16,
          math.max(
            widget.bounds.left + 16,
            widget.bounds.right - grid.width - 16,
          ),
        )
        .toDouble();
    final gridTop = _sideEdge != null
        ? (widget.anchor.center.dy - grid.height / 2)
              .clamp(
                _room.top + header,
                math.max(_room.top + header, _room.bottom - grid.height),
              )
              .toDouble()
        : widget.position == DockPosition.top
        ? _room.top + header
        : _room.bottom - grid.height;
    return _StackLayout.grid(
      rows,
      grid: rows.isEmpty ? const <DockGridCell>[] : grid.cells,
      columns: grid.columns,
      width: grid.width,
      height: grid.height,
      contentHeight: grid.contentHeight,
      scrolls: grid.scrolls,
      origin: Offset(left, gridTop),
    );
  }

  _StackLayout _messageLayout(TextStyle style, String label) {
    final topDock = widget.position == DockPosition.top;
    final fitted = _StackRowTile.fitLabelAndWidth(
      label,
      style,
      DockStackFan.labelMaxWidth,
    );
    final geometry = _clampFan(
      DockStackFan.layout(
        widths: [
          fitted.pillWidth + DockStackFan.thumbGap + DockStackFan.thumbSize,
        ],
        anchorX: widget.anchor.center.dx,
        bottom: _room.bottom,
        top: topDock ? _room.top : null,
        downward: topDock,
      ),
    );
    return _StackLayout.fan(
      [
        _StackRow.open(
          label,
          fittedLabel: fitted.text,
          pillWidth: fitted.pillWidth,
        ),
      ],
      geometry,
      rises: !topDock,
    );
  }

  String get _openLabel => widget.zh ? '在文件管理器中打开' : 'Open in Files';

  String _moreLabel(int count) =>
      widget.zh ? '还有 $count 项，在文件管理器中打开' : '$count More in Files';

  /// Moves a fan that would leave the screen back onto it, arc intact.
  List<DockFanRow> _clampFan(List<DockFanRow> rows) {
    final box = DockStackFan.bounds(rows);
    final shift = box.left < widget.bounds.left + 8
        ? widget.bounds.left + 8 - box.left
        : box.right > widget.bounds.right - 8
        ? widget.bounds.right - 8 - box.right
        : 0.0;
    if (shift == 0) return rows;
    return [
      for (final row in rows)
        DockFanRow(
          index: row.index,
          left: row.left + shift,
          top: row.top,
          width: row.width,
          height: row.height,
          angle: row.angle,
          iconX: row.iconX + shift,
          iconY: row.iconY,
        ),
    ];
  }

  double _maxLabelWidthFor(double anchorX, DockFanLean? lean) {
    final available = switch (lean) {
      DockFanLean.right => anchorX - widget.bounds.left,
      DockFanLean.left => widget.bounds.right - anchorX,
      null => math.max(
        anchorX - widget.bounds.left,
        widget.bounds.right - anchorX,
      ),
    };
    final free =
        available -
        DockStackFan.thumbSize -
        DockStackFan.padX * 2 -
        DockStackFan.thumbGap -
        28;
    // Let long filenames expand cleanly into the free space beside the dock
    // (macOS Fan stack parity), truncating only at the actual screen edge.
    return DockStackFan.maxLabelFor(availableWidth: free);
  }

  double _rowWidth(
    String label,
    TextStyle style, {
    double maxWidth = DockStackFan.labelMaxWidth,
  }) => DockStackFan.rowWidth(_measure(label, style, maxWidth: maxWidth));

  double _measure(
    String text,
    TextStyle style, {
    double maxWidth = DockStackFan.labelMaxWidth,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    final width = painter.width;
    painter.dispose();
    return width;
  }

  // -- painting ------------------------------------------------------------

  /// The filter field, drawn above the stack and pinned to the dock's edge so
  /// it sits where the eye already is.
  Widget _buildSearch(BuildContext context, _StackLayout layout) {
    final theme = context.shellTheme;
    final width = math.min(
      240.0,
      layout.isFan ? widget.bounds.width - 32 : layout.width - 16,
    );
    final anchorCenterX = layout.isFan
        ? widget.anchor.center.dx
        : layout.origin.dx + layout.width / 2;
    final left = (anchorCenterX - width / 2)
        .clamp(
          widget.bounds.left + 16,
          math.max(widget.bounds.left + 16, widget.bounds.right - width - 16),
        )
        .toDouble();
    final double top;
    final gridHeader =
        !layout.isFan &&
            !layout.isList &&
            (_activeTitle != null || _drillStack.isNotEmpty)
        ? 30.0
        : 0.0;
    final gridFooter = !layout.isFan && !layout.isList ? 32.0 : 0.0;
    if (layout.isFan) {
      top = _room.top;
    } else if (widget.position == DockPosition.top) {
      top = math.min(
        widget.bounds.bottom - 38,
        layout.origin.dy + layout.height + gridFooter + 8,
      );
    } else {
      top = math.max(_room.top, layout.origin.dy - gridHeader - 38);
    }
    _searchRect = Rect.fromLTWH(left, top, width, 30);
    return Positioned(
      left: left,
      top: top,
      width: width,
      child: SizedBox(
        height: 30,
        child: GlassCard(
          tier: KitTier.popover,
          minOpacity: 0.78,
          radius: 15,
          fade: AlwaysStoppedAnimation<double>(_panelProgress.clamp(0.0, 1.0)),
          child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  Icon(
                    Icons.search,
                    size: 14,
                    color: theme.colors.textTertiary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: TextField(
                      controller: _query,
                      focusNode: _queryFocus,
                      onChanged: (_) => setState(() {
                        _layout = null;
                        _selected = -1;
                      }),
                      cursorColor: theme.kitAccent,
                      style: theme.text.systemBarCaption.inLook.copyWith(
                        color: theme.colors.textPrimary,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: widget.zh ? '搜索' : 'Search',
                        hintStyle: theme.text.systemBarCaption.inLook.copyWith(
                          color: theme.colors.textTertiary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
    );
  }

  Widget _buildFanRow(
    BuildContext context,
    _StackLayout layout,
    int index,
    Rect icon,
  ) {
    final theme = context.shellTheme;
    final row = layout.rows[index];
    final box = layout.fan[index];
    final rowT = _rowProgress(index, layout.rows.length);
    final t = rowT.clamp(0.0, 1.0);
    final dyT = _closing ? t : rowT.clamp(0.0, 1.02);
    final arcT = math.pow(t, 1.35).toDouble();
    final lit = _hovered == index || _selected == index;
    final lifting = _dragFrom == index;
    final dropTarget = _dragging && _dragTo == index && !lifting;
    final centre = Offset(box.centerX, box.centerY);
    final thumb = DockStackFan.thumbSize;
    final sign = layout.iconLeading ? -1.0 : 1.0;
    final cardFrom = Offset(sign * (box.width - thumb) / 2, 0);
    final pivot = Offset(sign * box.width / 2, 0);
    Offset cardRel(double scale, double angle) {
      final v = cardFrom - pivot;
      final cos = math.cos(angle);
      final sin = math.sin(angle);
      final turned =
          pivot + Offset(v.dx * cos - v.dy * sin, v.dx * sin + v.dy * cos);
      return turned * scale;
    }

    // Cover cards (`0, 1, 2`) match `DockStackIcon`'s exact 3-card closed pile
    // positions & scales (`0.02 + DockPile.offset(i).dy`), staying 100% opaque
    // all the way to `t = 0`. Deeper cards (`3..N`) tuck slightly smaller right
    // behind Card 2 and fade cleanly once covered.
    final isCover = index < DockPile.count;
    final pile = isCover ? index : DockPile.count - 1;
    final pileCentre = Offset(
      icon.center.dx + icon.width * DockPile.offset(pile).dx,
      icon.center.dy + icon.width * (0.02 + DockPile.offset(pile).dy),
    );
    final angle = box.angle * arcT;
    final from =
        icon.width * DockPile.edge(pile) * (isCover ? 1.0 : 0.90) / thumb;
    final scale = from + (1 - from) * t;
    final settledCard = centre + cardRel(1, box.angle);
    final cardNow = Offset(
      pileCentre.dx + (settledCard.dx - pileCentre.dx) * arcT,
      pileCentre.dy + (settledCard.dy - pileCentre.dy) * dyT,
    );
    final travel = cardNow - cardRel(scale, angle);
    final label = ((t - 0.14) / 0.72).clamp(0.0, 1.0);
    final cardAlpha = isCover ? 1.0 : (t / 0.30).clamp(0.0, 1.0);
    final rowAlpha = lifting ? 0.35 : cardAlpha;
    return Positioned(
      key: ValueKey('stack-row-$index'),
      left: 0,
      top: 0,
      child: RepaintBoundary(
        child: Transform.translate(
          offset: travel - Offset(box.width / 2, box.height / 2),
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: lit ? 1 : 0),
            duration: KitMotion.duration(context, KitMotion.fade),
            curve: KitMotion.out,
            builder: (context, hover, _) => Transform.scale(
              scale: scale * (1 + (DockStackFan.hoverScale - 1) * hover),
              child: IgnorePointer(
                child: SizedBox(
                  width: box.width,
                  height: box.height,
                  child: _StackRowTile(
                    row: row,
                    theme: theme,
                    hover: hover,
                    tilt: angle,
                    label: label,
                    cardOpacity: rowAlpha,
                    labelOpacity: rowAlpha * label,
                    dropTarget: dropTarget,
                    iconLeading: layout.iconLeading,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Seamless Liquid Glass popover body united with an optional smooth bottom
  /// callout tail so the backdrop blur and 1px specular border flow continuously
  /// around the pointer tip with zero horizontal seam line.
  Widget _calloutGlassSurface({
    required ShellThemeData theme,
    required double radius,
    required double tailHeight,
    required double tailCenterX,
    double opacity = 1.0,
    required Widget child,
  }) {
    final alpha = opacity.clamp(0.0, 1.0).toDouble();
    if (alpha <= 0.005) return const SizedBox.shrink();
    final dark = theme.brightness == Brightness.dark;
    final palette = DockStackPalette.of(dark: dark);
    final mac = KitStyle.of(context).archetype == KitShellArchetype.macos;
    final fillBase = mac
        ? (dark ? const Color(0xBD26262B) : const Color(0xC7ECEEF4))
        : GlassCard.fillOf(theme).withValues(alpha: 0.84);
    final fill = fillBase.withValues(alpha: fillBase.a * alpha);
    final edgeBase = mac ? palette.pillEdge : theme.colors.hairline;
    final edge = edgeBase.withValues(alpha: edgeBase.a * alpha);
    final sheenBase = mac ? palette.pillSheenTop : const Color(0x00000000);
    final sheen = sheenBase.withValues(alpha: sheenBase.a * alpha);
    final blurEnabled =
        theme.backdropBlurEnabled &&
        theme.transparencyMode != ShellTransparencyMode.off;

    Widget content = Padding(
      padding: EdgeInsets.only(bottom: tailHeight),
      child: child,
    );
    if (alpha < 0.999) {
      content = Opacity(opacity: alpha, child: content);
    }

    final Widget surface = CustomPaint(
      painter: _CalloutSurfacePainter(
        fill: fill,
        sheen: sheen,
        edge: edge,
        radius: radius,
        tailHeight: tailHeight,
        tailCenterX: tailCenterX,
      ),
      child: content,
    );

    final Widget body;
    if (blurEnabled && alpha > 0.02) {
      final filter = KitGlass.filterFor(
        theme,
        sigma: 18 * alpha,
        saturation: 1.0 + 0.25 * alpha,
        cornerRadius: radius,
      );
      final Widget backdrop = BackdropFilter(
        filterConfig: filter,
        blendMode: ui.BlendMode.srcOver,
        child: const SizedBox.expand(),
      );
      body = ClipPath(
        clipper: _CalloutSurfaceClipper(
          radius: radius,
          tailHeight: tailHeight,
          tailCenterX: tailCenterX,
        ),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            Positioned.fill(child: backdrop),
            surface,
          ],
        ),
      );
    } else {
      body = surface;
    }

    return CustomPaint(
      painter: _CalloutShadowPainter(
        radius: radius,
        tailHeight: tailHeight,
        tailCenterX: tailCenterX,
        dark: dark,
        opacity: alpha,
      ),
      child: body,
    );
  }

  /// The list panel's static inner body, built once outside the open/close
  /// spring so animation frames only transform and composite the panel.
  Widget _buildListContent(BuildContext context, _StackLayout layout) {
    final theme = context.shellTheme;
    final max = math.max(0.0, layout.contentHeight - layout.height);
    final scroll = _scroll.clamp(0.0, max);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_activeTitle case final title?)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.text.systemBarCaption.inLook.copyWith(
                color: theme.colors.textTertiary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            controller: _gridController(scroll),
            physics: layout.scrolls
                ? const ClampingScrollPhysics()
                : const NeverScrollableScrollPhysics(),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final row in layout.rows) _buildListRow(context, row),
                ],
              ),
            ),
          ),
        ),
        const DockMenuSeparator(),
        DockMenuRow(
          icon: Icons.open_in_new_rounded,
          label: _openLabel,
          onTap: _openActiveFolder,
        ),
        const SizedBox(height: 2),
      ],
    );
  }

  /// The list panel: one row per name with real miniature previews and a
  /// seamless callout tail pointing to the Dock stack icon.
  Widget _buildList(
    BuildContext context,
    _StackLayout layout,
    Widget content,
  ) {
    final theme = context.shellTheme;
    final progress = _panelProgress;
    final showBottomTail =
        widget.position == DockPosition.bottom && _sideEdge == null;
    final tailHeight = showBottomTail ? 10.0 : 0.0;
    final tailCenterX = widget.anchor.center.dx - layout.origin.dx;
    final tailAlign = (tailCenterX / math.max(1.0, layout.width)).clamp(
      0.08,
      0.92,
    );
    final panelRadius = kitStyle.value.outer(theme, 14);
    final panelAlpha = (progress / 0.42).clamp(0.0, 1.0);
    return Positioned(
      left: layout.origin.dx,
      top: layout.origin.dy,
      width: layout.width,
      height: layout.height + tailHeight,
      child: Transform.scale(
        scale: 0.08 + 0.92 * progress,
        alignment: widget.position == DockPosition.top
            ? Alignment(tailAlign * 2 - 1, -1)
            : Alignment(tailAlign * 2 - 1, 1),
        child: _calloutGlassSurface(
          theme: theme,
          radius: panelRadius,
          tailHeight: tailHeight,
          tailCenterX: tailCenterX,
          opacity: panelAlpha,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(panelRadius),
            child: content,
          ),
        ),
      ),
    );
  }

  Widget _buildListRow(BuildContext context, _StackRow row) {
    final entry = row.entry;
    if (entry == null) {
      return DockMenuRow(label: row.label, onTap: _dismiss);
    }
    if (entry.isDirectory) {
      return DockMenuSubmenuRow(
        icon: Icons.folder_rounded,
        label: entry.name,
        submenu: (_) => _directoryMenu(entry.path, 0),
      );
    }
    return DockMenuRow(
      leading: SizedBox.square(
        dimension: 20,
        child: Center(
          child: _StackIcon(
            entry: entry,
            thumbnail: row.thumbnail,
            size: 19,
            preserveAspect: true,
          ),
        ),
      ),
      label: entry.name,
      onTap: () => _activate(row),
    );
  }

  /// A folder's contents as menu rows. Nested folders recurse a couple of
  /// levels asynchronously so hovering never blocks the UI thread.
  Widget _directoryMenu(String path, int depth) => _AsyncDirectoryMenu(
    path: path,
    depth: depth,
    showHiddenFiles: widget.showHiddenFiles,
    zh: widget.zh,
    onOpenEntry: (entry) {
      widget.onOpenEntry(entry);
      _dismiss();
    },
  );

  /// The grid panel's static inner body, virtualized to visible rows + 1 row
  /// overscan and built outside the open/close spring.
  Widget _buildGridContent(BuildContext context, _StackLayout layout) {
    final theme = context.shellTheme;
    final width = layout.width;
    final max = math.max(0.0, layout.contentHeight - layout.height);
    final scroll = _scroll.clamp(0.0, max);
    final hasHeader = _drillStack.isNotEmpty;
    final header = hasHeader ? 32.0 : 0.0;
    final breadcrumb = _drillStack.isEmpty
        ? ''
        : <String>[
            if (widget.title != null && widget.title!.isNotEmpty) widget.title!,
            for (final frame in _drillStack) frame.label,
          ].join(' / ');
    final minTop = scroll - DockStackGrid.cell;
    final maxTop = scroll + layout.height + DockStackGrid.cell;
    return Column(
      children: [
        if (hasHeader)
          SizedBox(
            height: header,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _drillBack,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      child: Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 13,
                        color: theme.kitAccent,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: Text(
                        breadcrumb,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.text.systemBarCaption.inLook.copyWith(
                          color: theme.colors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 21),
                ],
              ),
            ),
          ),
        Expanded(
          child: layout.rows.isEmpty
              ? Center(
                  child: Text(
                    widget.zh ? '文件夹是空的' : 'Empty folder',
                    style: theme.text.systemBarCaption.inLook.copyWith(
                      color: theme.colors.textTertiary,
                    ),
                  ),
                )
              : SingleChildScrollView(
                  controller: _gridController(scroll),
                  physics: layout.scrolls
                      ? const ClampingScrollPhysics()
                      : const NeverScrollableScrollPhysics(),
                  child: SizedBox(
                    width: width,
                    height: layout.contentHeight,
                    child: Stack(
                      children: [
                        for (final cell in layout.grid)
                          if (cell.top + cell.size >= minTop &&
                              cell.top <= maxTop)
                            Positioned(
                              left: cell.left,
                              top: cell.top,
                              width: cell.size,
                              height: cell.size,
                              child: IgnorePointer(
                                child: _GridCellTile(
                                  row: layout.rows[cell.index],
                                  theme: theme,
                                  lit:
                                      _hovered == cell.index ||
                                      _selected == cell.index,
                                  lifting: _dragFrom == cell.index,
                                  dropTarget:
                                      _dragging &&
                                      _dragTo == cell.index &&
                                      _dragFrom != cell.index,
                                ),
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildGrid(
    BuildContext context,
    _StackLayout layout,
    Widget content,
  ) {
    final theme = context.shellTheme;
    final width = layout.width;
    final left = layout.origin.dx;
    final progress = _panelProgress;
    // The header sits above layout.origin.dy and the footer sits below
    // layout.origin.dy + layout.height so cell hit testing stays aligned with
    // layout.origin.
    final hasHeader = _drillStack.isNotEmpty;
    final header = hasHeader ? 32.0 : 0.0;
    final showBottomTail =
        widget.position == DockPosition.bottom && _sideEdge == null;
    final tailHeight = showBottomTail ? 11.0 : 0.0;
    final tailCenterX = widget.anchor.center.dx - left;
    final tailAlign = (tailCenterX / math.max(1.0, width)).clamp(0.08, 0.92);
    final panelRadius = kitStyle.value.outer(theme, 22);
    final panelAlpha = (progress / 0.42).clamp(0.0, 1.0);
    return Positioned(
      left: left,
      top: layout.origin.dy - header,
      width: width,
      height: layout.height + header + tailHeight,
      child: Transform.scale(
        scale: 0.08 + 0.92 * progress,
        alignment: widget.position == DockPosition.top
            ? Alignment(tailAlign * 2 - 1, -1)
            : Alignment(tailAlign * 2 - 1, 1),
        child: _calloutGlassSurface(
          theme: theme,
          radius: panelRadius,
          tailHeight: tailHeight,
          tailCenterX: tailCenterX,
          opacity: panelAlpha,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(panelRadius),
            child: content,
          ),
        ),
      ),
    );
  }

  /// A halo around the dock's own trash icon while a row is held. The icon is
  /// already drawn by the dock underneath, so this lights it rather than
  /// drawing a second one, and it fades in only during a drag.
  Widget _buildTrashTarget(BuildContext context) {
    final rect = widget.trashRect!.inflate(6);
    final accent = context.shellTheme.kitAccent;
    return Positioned.fromRect(
      rect: rect,
      child: IgnorePointer(
        child: AnimatedContainer(
          duration: KitMotion.duration(context, KitMotion.fade),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: _overTrash ? 0.26 : 0.10),
            borderRadius: BorderRadius.circular(kitStyle.value.corner(14)),
            border: Border.all(
              color: accent.withValues(alpha: _overTrash ? 1 : 0.45),
              width: _overTrash ? 2 : 1,
            ),
          ),
        ),
      ),
    );
  }

  /// The file under the pointer while it is being dragged: a small preview
  /// that follows the pointer, the way a Finder stack drags one item.
  Widget _buildGhost(BuildContext context, _StackLayout layout) {
    final point = _dragPoint;
    final from = _dragFrom;
    if (point == null || from == null || from >= layout.rows.length) {
      return const SizedBox.shrink();
    }
    final row = layout.rows[from];
    const size = 52.0;
    return Positioned(
      left: point.dx - size / 2,
      top: point.dy - size / 2,
      width: size,
      height: size,
      child: IgnorePointer(
        child: Opacity(
          opacity: 0.9,
          child: Transform.scale(
            scale: _overTrash ? 0.86 : 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: context.shellTheme.panelColor(
                  context.shellTheme.colors.surfaceContainerHigh,
                ),
                borderRadius: BorderRadius.circular(
                  kitStyle.value.corner(10),
                ),
                boxShadow: kitStyle.value.cast(const [
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ]),
              ),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: _StackIcon(
                  entry: row.entry,
                  thumbnail: row.thumbnail,
                  size: size - 12,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// One controller for the grid, kept across frames so a wheel-driven offset
  /// and the scroll view agree.
  ScrollController? _gridControllerInstance;

  ScrollController _gridController(double offset) {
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

  double get _panelProgress => _easedProgress;
}

class _StackLayout {
  const _StackLayout.fan(
    this.rows,
    this.fan, {
    this.iconLeading = false,
    this.rises = false,
  }) : grid = const [],
      columns = 1,
      width = 0,
      height = 0,
      contentHeight = 0,
      scrolls = false,
      isFan = true,
      isList = false,
      origin = Offset.zero;

  const _StackLayout.list(
    this.rows, {
    required this.width,
    required this.height,
    required this.contentHeight,
    required this.scrolls,
    required this.origin,
  }) : fan = const [],
       grid = const [],
       columns = 1,
       isFan = false,
       isList = true,
       iconLeading = false,
       rises = false;

  const _StackLayout.grid(
    this.rows, {
    required this.grid,
    required this.columns,
    required this.width,
    required this.height,
    required this.contentHeight,
    required this.scrolls,
    required this.origin,
  }) : fan = const [],
       isFan = false,
       isList = false,
       iconLeading = false,
       rises = false;

  final List<_StackRow> rows;
  final List<DockFanRow> fan;
  final List<DockGridCell> grid;
  final int columns;
  final double width;
  final double height;
  final double contentHeight;
  final bool scrolls;
  final bool isFan;

  /// The file list: rows stacked vertically in one panel, the way Finder's
  /// List view opens a stack.
  final bool isList;

  /// The grid panel's top-left corner in scene coordinates.
  final Offset origin;

  /// True when a fan leans left, so each row draws its preview before its
  /// label: the picture stays on the outside of the arc.
  final bool iconLeading;

  /// True for a fan that climbs away from a bottom dock, whose first row is
  /// its lowest. A side dock's column reads downward instead.
  final bool rises;

  int? hitTest(Offset point, double scroll) => isFan
      ? DockStackFan.hitTest(fan, point.dx, point.dy, hitSlop: 3.0)
      : isList
      ? null
      : DockStackGrid.hitTest(
          grid,
          point.dx - origin.dx,
          point.dy - origin.dy,
          scroll: scroll,
          width: width,
          height: height,
        );
}

/// The name plates of a fan: dark and translucent with white ink in every
/// theme. A fan floats over whatever window is behind it with no blur of its
/// own, so a plate that followed a light theme would wash out over a bright
/// wallpaper.
const Color _plateFill = Color(0xB81C1C1E);
const Color _plateInk = Color(0xFFFFFFFF);

TextStyle _plateStyle(ShellThemeData theme) => theme.text.systemBarCaption.inLook
    .copyWith(
      color: _plateInk,
      fontSize: 13,
      letterSpacing: -0.1,
      fontWeight: FontWeight.w500,
    );

/// A plate under the pointer or the keyboard, [hover] of the way there.
/// macOS Tahoe uses true Liquid Glass pills following system Light/Dark
/// appearance; non-mac looks follow the active theme's surface and ink tokens.
({Color fill, Color ink, Color edge, Color sheen}) _plateColours(
  BuildContext context,
  ShellThemeData theme,
  double hover,
) {
  final style = KitStyle.of(context);
  final mac = style.archetype == KitShellArchetype.macos;
  final palette = DockStackPalette.of(
    dark: theme.brightness == Brightness.dark,
  );
  final baseFill = mac
      ? palette.pillFill
      : theme.panelColor(theme.colors.surfaceContainerHigh).withValues(alpha: 0.88);
  final baseInk = mac ? palette.pillInk : theme.colors.textPrimary;
  final accent = style.accent(theme);
  final hot = style.accentMenuRows
      ? accent
      : Color.alphaBlend(
          baseInk.withValues(alpha: 0.10),
          baseFill.withValues(alpha: math.min(0.92, baseFill.a + 0.14)),
        );
  return (
    fill: Color.lerp(baseFill, hot, hover)!,
    ink: style.accentMenuRows
        ? Color.lerp(baseInk, style.onAccent(theme), hover)!
        : baseInk,
    edge: Color.lerp(
      mac ? palette.pillEdge : theme.colors.hairline,
      accent.withValues(alpha: style.accentMenuRows ? 0 : 0.75),
      hover,
    )!,
    sheen: mac ? palette.pillSheenTop : const Color(0x00000000),
  );
}

List<BoxShadow> _plateShadow(ShellThemeData theme, {double opacity = 1.0}) =>
    kitStyle.value.cast([
      BoxShadow(
        color: theme.colors.shadow.withValues(alpha: 0.22 * opacity),
        blurRadius: 10,
        offset: const Offset(0, 3),
      ),
    ]);

/// One fan row: the file's name on a pill and its preview beside it, which is
/// the shape a macOS stack draws.
class _StackRowTile extends StatelessWidget {
  const _StackRowTile({
    required this.row,
    required this.theme,
    required this.hover,
    required this.tilt,
    this.label = 1,
    this.cardOpacity = 1,
    this.labelOpacity = 1,
    this.dropTarget = false,
    this.iconLeading = false,
  });

  final _StackRow row;
  final ShellThemeData theme;

  /// How far the row is lit, from zero to one: the pointer or the keyboard
  /// selection is on it.
  final double hover;
  final bool dropTarget;

  /// How much of the name plate is shown (drives pill scale-out).
  final double label;

  /// Card & label opacities kept separate from ancestor `Opacity` layers so
  /// Liquid Glass pill blur never flashes or cuts off mid-flight.
  final double cardOpacity;
  final double labelOpacity;

  /// A left-leaning fan keeps its previews on the left, so the card leads.
  final bool iconLeading;

  /// The row's turn, in radians. The whole row turns — preview and name
  /// together — pivoting on the end nearest the dock icon, which is what a
  /// macOS stack draws: the arc is in the items, not only in their names.
  final double tilt;

  @override
  Widget build(BuildContext context) {
    final colours = _plateColours(context, theme, hover);
    final rawCard = row.entry == null
        ? _openMark(colours)
        : cardOpacity < 0.999
        ? Opacity(opacity: cardOpacity.clamp(0.0, 1.0), child: _previewCard())
        : _previewCard();
    final name = _labelPill(colours);
    // The row is exactly as wide as its parts. The box the layout hands it is
    // the widest name in the fan, so letting the row fill that box stretched
    // the short names' pills out into long empty capsules.
    final body = Align(
      alignment: iconLeading ? Alignment.centerLeft : Alignment.centerRight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: iconLeading
            ? [rawCard, const SizedBox(width: DockStackFan.thumbGap), name]
            : [name, const SizedBox(width: DockStackFan.thumbGap), rawCard],
      ),
    );
    // Turning the row about the end nearest the dock icon keeps that end
    // level with the icon column while the far end lifts, so the items trace
    // the same arc their names do.
    return Transform.rotate(
      angle: tilt,
      alignment: iconLeading ? Alignment.centerLeft : Alignment.centerRight,
      child: body,
    );
  }

  /// Wraps a pill or circular button in true Liquid Glass backdrop blur without
  /// an outer `OpacityLayer` that would cut off screen backdrop sampling.
  Widget _glassCapsule({
    required BorderRadius borderRadius,
    required double radiusScalar,
    required Color fill,
    required Color sheen,
    required Color edge,
    required double opacity,
    required Widget child,
  }) {
    final alpha = opacity.clamp(0.0, 1.0).toDouble();
    if (alpha <= 0.005) return const SizedBox.shrink();
    final blurEnabled =
        theme.backdropBlurEnabled &&
        theme.transparencyMode != ShellTransparencyMode.off;
    final scaledFill = fill.withValues(alpha: fill.a * alpha);
    final scaledSheen = sheen.withValues(alpha: sheen.a * alpha);
    final scaledEdge = edge.withValues(alpha: edge.a * alpha);
    Widget foreground = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Color.alphaBlend(scaledSheen, scaledFill),
            scaledFill,
          ],
        ),
        borderRadius: borderRadius,
        border: Border.all(color: scaledEdge, width: 1.0),
      ),
      child: child,
    );
    if (alpha < 0.999) {
      foreground = Opacity(opacity: alpha, child: foreground);
    }
    final Widget surface;
    if (blurEnabled && alpha > 0.02) {
      final filter = KitGlass.filterFor(
        theme,
        sigma: 13 * alpha,
        saturation: 1.0 + 0.25 * alpha,
        cornerRadius: radiusScalar,
      );
      final Widget backdrop = BackdropFilter(
        filterConfig: filter,
        blendMode: ui.BlendMode.srcOver,
        child: const SizedBox.expand(),
      );
      surface = ClipRRect(
        borderRadius: borderRadius,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            Positioned.fill(child: backdrop),
            foreground,
          ],
        ),
      );
    } else {
      surface = foreground;
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: _plateShadow(theme, opacity: alpha),
      ),
      child: surface,
    );
  }

  /// The name on its own pre-measured Liquid Glass capsule beside the card.
  Widget _labelPill(({Color fill, Color ink, Color edge, Color sheen}) colours) {
    final pillW =
        row.pillWidth ??
        DockStackFan.pillWidth(DockStackFan.labelMaxWidth);
    if (labelOpacity <= 0.005) {
      return SizedBox(width: pillW, height: DockStackFan.pillHeight);
    }
    final fill = dropTarget
        ? Color.alphaBlend(theme.kitAccent.withValues(alpha: 0.45), _plateFill)
        : colours.fill;
    final r = DockStackFan.pillHeight / 2;
    return Transform.scale(
      scale: 0.36 + 0.64 * label,
      alignment: iconLeading ? Alignment.centerLeft : Alignment.centerRight,
      child: SizedBox(
        width: pillW,
        height: DockStackFan.pillHeight,
        child: _glassCapsule(
          borderRadius: BorderRadius.circular(r),
          radiusScalar: r,
          fill: fill,
          sheen: colours.sheen,
          edge: dropTarget ? theme.kitAccent : colours.edge,
          opacity: labelOpacity,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: DockStackFan.padX,
            ),
            child: Align(
              alignment: iconLeading
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: Text(
                row.fittedLabel,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.clip,
                style: _plateStyle(theme).copyWith(color: colours.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The round Liquid Glass Open-in-Files button on the fan's top row, with a
  /// bold solid curved arrow kept upright (`-tilt`) as on macOS Tahoe (`img30`).
  Widget _openMark(({Color fill, Color ink, Color edge, Color sheen}) colours) {
    final discRadius = kitStyle.value.disc(DockStackFan.openSize);
    return SizedBox.square(
      dimension: DockStackFan.thumbSize,
      child: Center(
        child: SizedBox.square(
          dimension: DockStackFan.openSize,
          child: _glassCapsule(
            borderRadius: discRadius,
            radiusScalar: DockStackFan.openSize / 2,
            fill: colours.fill,
            sheen: colours.sheen,
            edge: colours.edge,
            opacity: cardOpacity,
            child: Transform.rotate(
              angle: -tilt,
              child: Transform.flip(
                flipX: iconLeading,
                child: Padding(
                  padding: const EdgeInsets.all(12.5),
                  child: CustomPaint(
                    painter: DockCurvedOpenArrowPainter(colours.ink),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static ({String text, double pillWidth}) fitLabelAndWidth(
    String label,
    TextStyle style,
    double maxWidth,
  ) {
    double measure(String s) {
      final p = TextPainter(
        text: TextSpan(text: s, style: style),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final w = p.width;
      p.dispose();
      return w;
    }

    final fullW = measure(label);
    if (fullW <= maxWidth) {
      return (
        text: label,
        pillWidth: DockStackFan.pillWidth(fullW.ceilToDouble() + 0.5),
      );
    }
    final runes = label.runes.length;
    var lo = 5;
    var hi = runes;
    var best = DockStackFan.middleEllipsize(label, 5);
    var bestW = measure(best);
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final candidate = DockStackFan.middleEllipsize(label, mid);
      final w = measure(candidate);
      if (w <= maxWidth) {
        best = candidate;
        bestW = w;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return (
      text: best,
      pillWidth: DockStackFan.pillWidth(
        math.min(maxWidth, bestW).ceilToDouble() + 0.5,
      ),
    );
  }

  /// The preview card: natural-aspect thumbnail directly without a heavy box
  /// when an image/video/PDF preview exists, else a clean type icon card.
  Widget _previewCard() {
    final thumbPath = row.thumbnail;
    if (thumbPath != null && !(row.entry?.isDirectory ?? false)) {
      final ratio = (DockStackThumbs.aspectRatioCached(thumbPath) ?? 1.0)
          .clamp(0.42, 3.0);
      final w = ratio >= 1.0
          ? DockStackFan.thumbSize
          : math.max(22.0, DockStackFan.thumbSize * ratio);
      final h = ratio >= 1.0
          ? math.max(20.0, DockStackFan.thumbSize / ratio)
          : DockStackFan.thumbSize;
      final radius = BorderRadius.circular(kitStyle.value.radius(theme, 6));
      final subtleRim = theme.brightness == Brightness.dark
          ? Colors.white.withValues(alpha: 0.22)
          : Colors.black.withValues(alpha: 0.10);
      return SizedBox(
        width: DockStackFan.thumbSize,
        height: DockStackFan.thumbSize,
        child: Center(
          child: Container(
            width: w,
            height: h,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: hover > 0.01
                    ? theme.kitAccent.withValues(alpha: 0.80 * hover)
                    : subtleRim,
                width: hover > 0.01 ? 1.5 : 0.65,
              ),
              boxShadow: _plateShadow(theme),
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: Image.file(
                File(thumbPath),
                key: ValueKey<String>(
                  '$thumbPath:${DockStackThumbs.revisionFor(thumbPath)}',
                ),
                width: w,
                height: h,
                fit: BoxFit.cover,
                cacheWidth: (DockStackFan.thumbSize * 3).round(),
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => _fallbackCard(),
              ),
            ),
          ),
        ),
      );
    }
    final entry = row.entry;
    final textSnippet = entry != null && !entry.isDirectory
        ? DockTextThumb.snippet(entry.path)
        : null;
    if (textSnippet != null && entry != null) {
      final radius = BorderRadius.circular(kitStyle.value.radius(theme, 6));
      return SizedBox(
        width: DockStackFan.thumbSize,
        height: DockStackFan.thumbSize,
        child: Center(
          child: Container(
            width: DockStackFan.thumbSize * 0.82,
            height: DockStackFan.thumbSize,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: hover > 0.01
                    ? theme.kitAccent.withValues(alpha: 0.75 * hover)
                    : Colors.black.withValues(alpha: 0.12),
                width: hover > 0.01 ? 1.5 : 0.75,
              ),
              boxShadow: _plateShadow(theme),
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: DockTextPreviewCard(
                snippet: textSnippet,
                extension: entry.extension,
                size: DockStackFan.thumbSize,
              ),
            ),
          ),
        ),
      );
    }
    return _fallbackCard();
  }

  Widget _fallbackCard() {
    final entry = row.entry;
    // In macOS Fan stacks, folders and native MIME icons float cleanly without
    // a white square box trapping them.
    if (entry != null && entry.isDirectory) {
      return SizedBox(
        width: DockStackFan.thumbSize,
        height: DockStackFan.thumbSize,
        child: Center(
          child: DockFolderIcon(size: DockStackFan.thumbSize),
        ),
      );
    }
    if (entry != null && DockMimeIcons.iconPathCached(entry.path) != null) {
      return SizedBox(
        width: DockStackFan.thumbSize,
        height: DockStackFan.thumbSize,
        child: Center(
          child: _StackIcon(
            entry: entry,
            thumbnail: null,
            size: DockStackFan.thumbSize,
          ),
        ),
      );
    }
    final docW = DockStackFan.thumbSize * DockDocumentCard.aspectRatio;
    return SizedBox(
      width: DockStackFan.thumbSize,
      height: DockStackFan.thumbSize,
      child: Center(
        child: Container(
          width: docW,
          height: DockStackFan.thumbSize,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            boxShadow: _plateShadow(theme),
          ),
          child: DockDocumentCard(
            icon: stackFileIcon(entry?.extension ?? ''),
            accent: stackFileColor(entry?.extension ?? ''),
            extension: entry?.extension ?? '',
            size: docW,
          ),
        ),
      ),
    );
  }
}

/// One grid cell: large natural-aspect preview (`56pt`) over a 1-line
/// middle-ellipsized caption (`f_146.png` macOS Tahoe Grid parity).
class _GridCellTile extends StatelessWidget {
  const _GridCellTile({
    required this.row,
    required this.theme,
    required this.lit,
    this.lifting = false,
    this.dropTarget = false,
  });

  final _StackRow row;
  final ShellThemeData theme;
  final bool lit;
  final bool lifting;
  final bool dropTarget;

  @override
  Widget build(BuildContext context) {
    final dark = theme.brightness == Brightness.dark;
    final palette = DockStackPalette.of(dark: dark);
    final highlight = dark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.black.withValues(alpha: 0.08);
    final isOpen = row.entry == null;
    final captionStyle = theme.text.systemBarCaption.inLook.copyWith(
      color: theme.colors.textPrimary,
      fontSize: 11.2,
      fontWeight: FontWeight.w500,
      height: 1.15,
    );
    final shortLabel = row.fittedLabel;
    return Opacity(
      opacity: lifting ? 0.35 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: dropTarget
              ? theme.kitAccent.withValues(alpha: 0.28)
              : lit
              ? highlight
              : null,
          borderRadius: BorderRadius.circular(kitStyle.value.radius(theme, 12)),
          border: dropTarget ? Border.all(color: theme.kitAccent) : null,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 58,
                height: 58,
                child: Center(
                  child: isOpen
                      ? Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: palette.openFill,
                            border: Border.all(color: palette.openEdge),
                          ),
                          padding: const EdgeInsets.all(11.5),
                          child: CustomPaint(
                            painter: DockCurvedOpenArrowPainter(
                              palette.openInk,
                            ),
                          ),
                        )
                      : _StackIcon(
                          entry: row.entry,
                          thumbnail: row.thumbnail,
                          size: 56,
                          preserveAspect: true,
                        ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                shortLabel,
                maxLines: 1,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: captionStyle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A file's preview: a thumbnail, the image itself, or a document/type icon.
class _StackIcon extends StatelessWidget {
  const _StackIcon({
    required this.entry,
    required this.thumbnail,
    required this.size,
    this.preserveAspect = false,
  });

  final DockStackEntry? entry;
  final String? thumbnail;
  final double size;
  final bool preserveAspect;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final entry = this.entry;
    if (entry == null) {
      return Icon(
        Icons.folder_rounded,
        size: size * 0.8,
        color: theme.kitAccent,
      );
    }
    if (entry.isDirectory) return DockFolderIcon(size: size);
    final path = thumbnail;
    if (path == null) {
      final snippet = DockTextThumb.snippet(entry.path);
      if (snippet != null) {
        final w = preserveAspect ? size * 0.78 : size;
        return ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.14),
          child: SizedBox(
            width: w,
            height: size,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(
                  color: Colors.black.withValues(alpha: 0.12),
                  width: 0.75,
                ),
              ),
              child: DockTextPreviewCard(
                snippet: snippet,
                extension: entry.extension,
                size: w,
              ),
            ),
          ),
        );
      }
      return _glyph(entry, theme);
    }
    if (preserveAspect) {
      final ratio =
          (DockStackThumbs.aspectRatioCached(path) ?? 1.0).clamp(0.42, 3.0);
      final w = ratio >= 1.0 ? size : math.max(18.0, size * ratio);
      final h = ratio >= 1.0 ? math.max(16.0, size / ratio) : size;
      return ClipRRect(
        borderRadius: BorderRadius.circular(math.max(4.0, math.min(w, h) * 0.14)),
        child: Image.file(
          File(path),
          key: ValueKey<String>(
            '$path:${DockStackThumbs.revisionFor(path)}',
          ),
          width: w,
          height: h,
          fit: BoxFit.cover,
          cacheWidth: (size * 3).round(),
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => _glyph(entry, theme),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.18),
      child: Image.file(
        File(path),
        key: ValueKey<String>(
          '$path:${DockStackThumbs.revisionFor(path)}',
        ),
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheWidth: (size * 3).round(),
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _glyph(entry, theme),
      ),
    );
  }

  Widget _glyph(DockStackEntry entry, ShellThemeData theme) {
    if (entry.isDirectory) return DockFolderIcon(size: size);
    final mimeIcon = DockMimeIcons.iconPathCached(entry.path);
    if (mimeIcon != null) {
      return Image.file(
        File(mimeIcon),
        key: ValueKey<String>(mimeIcon),
        width: size * 0.88,
        height: size * 0.88,
        fit: BoxFit.contain,
        cacheWidth: (size * 2).round(),
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => DockDocumentCard(
          icon: stackFileIcon(entry.extension),
          accent: stackFileColor(entry.extension),
          extension: entry.extension,
          size: size * DockDocumentCard.aspectRatio,
        ),
      );
    }
    return SizedBox(
      width: size * DockDocumentCard.aspectRatio,
      height: size,
      child: DockDocumentCard(
        icon: stackFileIcon(entry.extension),
        accent: stackFileColor(entry.extension),
        extension: entry.extension,
        size: size * DockDocumentCard.aspectRatio,
      ),
    );
  }
}

/// A muted colour per file family, so a fan of mixed files reads at a glance
/// instead of as a column of identical grey glyphs.
Color stackFileColor(String extension) {
  switch (extension) {
    case 'png' || 'jpg' || 'jpeg' || 'gif' || 'webp' || 'bmp' || 'svg':
      return const Color(0xFF4E9A6B);
    case 'mp4' || 'mov' || 'm4v' || 'webm' || 'mkv' || 'avi':
      return const Color(0xFF7C6BC4);
    case 'mp3' || 'flac' || 'wav' || 'ogg' || 'm4a' || 'opus':
      return const Color(0xFFC2668A);
    case 'pdf':
      return const Color(0xFFC4553F);
    case 'zip' || 'tar' || 'gz' || 'xz' || 'zst' || '7z' || 'rar':
      return const Color(0xFFC08A3E);
    case 'dart' || 'rs' || 'c' || 'h' || 'cpp' || 'py' || 'js' || 'ts':
      return const Color(0xFF4A82C0);
    default:
      return const Color(0xFF8A8F98);
  }
}

/// A type icon for a file, chosen from its extension. The shell exposes no
/// MIME lookup, so the common families are mapped here and everything else
/// falls back to a generic document.
IconData stackFileIcon(String extension) {
  switch (extension) {
    case 'png' || 'jpg' || 'jpeg' || 'gif' || 'webp' || 'bmp' || 'svg':
      return Icons.image_outlined;
    case 'mp4' || 'mov' || 'm4v' || 'webm' || 'mkv' || 'avi':
      return Icons.movie_outlined;
    case 'mp3' || 'flac' || 'wav' || 'ogg' || 'm4a' || 'opus':
      return Icons.audiotrack_outlined;
    case 'pdf':
      return Icons.picture_as_pdf_outlined;
    case 'zip' || 'tar' || 'gz' || 'xz' || 'zst' || '7z' || 'rar':
      return Icons.folder_zip_outlined;
    case 'dart' || 'rs' || 'c' || 'h' || 'cpp' || 'py' || 'js' || 'ts':
      return Icons.code;
    case 'txt' || 'md' || 'org':
      return Icons.description_outlined;
    case 'desktop' || 'appimage' || 'exe':
      return Icons.terminal;
    default:
      return Icons.insert_drive_file_outlined;
  }
}

class _StackRow {
  _StackRow._({
    required this.entry,
    required this.moreLabel,
    required this.thumbnail,
    required this.fittedLabel,
    required this.pillWidth,
  });

  _StackRow.entry(DockStackEntry this.entry)
    : moreLabel = '',
      thumbnail = _previewOf(entry),
      fittedLabel = entry.name,
      pillWidth = null;

  /// The row that opens the folder in the file manager; it has no file of
  /// its own and draws a round arrow where a preview would be.
  const _StackRow.open(
    this.moreLabel, {
    String? fittedLabel,
    this.pillWidth,
  }) : entry = null,
       thumbnail = null,
       fittedLabel = fittedLabel ?? moreLabel;

  final DockStackEntry? entry;

  /// The picture to draw, resolved once when the row is built: the layout is
  /// rebuilt on every hover, and a lookup stats the file.
  final String? thumbnail;

  final String moreLabel;

  /// Pre-measured single-line text and pill width so animation frames never
  /// invoke `TextPainter` or `IntrinsicWidth`.
  final String fittedLabel;
  final double? pillWidth;

  String get label => entry?.name ?? moreLabel;

  _StackRow withFitted({
    required String fittedLabel,
    required double pillWidth,
  }) => _StackRow._(
    entry: entry,
    moreLabel: moreLabel,
    thumbnail: thumbnail,
    fittedLabel: fittedLabel,
    pillWidth: pillWidth,
  );

  static String? _previewOf(DockStackEntry? entry) =>
      entry == null ? null : DockStackThumbs.preview(entry.path);
}

Path _buildCalloutPanelPath(
  Size size, {
  required double radius,
  required double tailHeight,
  required double tailCenterX,
}) {
  final bodyH = math.max(0.0, size.height - tailHeight);
  final r = math.min(radius, math.min(size.width, bodyH) / 2);
  final rect = Rect.fromLTWH(0, 0, size.width, bodyH);
  final body = Path()
    ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)));
  if (tailHeight <= 0) return body;
  final span = tailHeight * 2.8;
  final minX = rect.left + r + span / 2 + 2;
  final maxX = math.max(minX, rect.right - r - span / 2 - 2);
  final centre = tailCenterX.clamp(minX, maxX).toDouble();
  final tail = DockCalloutPath.smoothTailDown(
    Size(span, tailHeight + 1.2),
  ).shift(Offset(centre - span / 2, bodyH - 1.2));
  return Path.combine(PathOperation.union, body, tail);
}

class _CalloutSurfaceClipper extends CustomClipper<Path> {
  const _CalloutSurfaceClipper({
    required this.radius,
    required this.tailHeight,
    required this.tailCenterX,
  });

  final double radius;
  final double tailHeight;
  final double tailCenterX;

  @override
  Path getClip(Size size) => _buildCalloutPanelPath(
    size,
    radius: radius,
    tailHeight: tailHeight,
    tailCenterX: tailCenterX,
  );

  @override
  bool shouldReclip(covariant _CalloutSurfaceClipper old) =>
      old.radius != radius ||
      old.tailHeight != tailHeight ||
      old.tailCenterX != tailCenterX;
}

class _CalloutSurfacePainter extends CustomPainter {
  const _CalloutSurfacePainter({
    required this.fill,
    required this.sheen,
    required this.edge,
    required this.radius,
    required this.tailHeight,
    required this.tailCenterX,
  });

  final Color fill;
  final Color sheen;
  final Color edge;
  final double radius;
  final double tailHeight;
  final double tailCenterX;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = _buildCalloutPanelPath(
      size,
      radius: radius,
      tailHeight: tailHeight,
      tailCenterX: tailCenterX,
    );
    canvas.drawPath(
      shape,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color.alphaBlend(sheen, fill), fill],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      shape,
      Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _CalloutSurfacePainter old) =>
      old.fill != fill ||
      old.sheen != sheen ||
      old.edge != edge ||
      old.radius != radius ||
      old.tailHeight != tailHeight ||
      old.tailCenterX != tailCenterX;
}

class _CalloutShadowPainter extends CustomPainter {
  const _CalloutShadowPainter({
    required this.radius,
    required this.tailHeight,
    required this.tailCenterX,
    required this.dark,
    this.opacity = 1.0,
  });

  final double radius;
  final double tailHeight;
  final double tailCenterX;
  final bool dark;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = _buildCalloutPanelPath(
      size,
      radius: radius,
      tailHeight: tailHeight,
      tailCenterX: tailCenterX,
    );
    canvas.drawPath(
      shape.shift(const Offset(0, 6)),
      Paint()
        ..color = Colors.black.withValues(alpha: (dark ? 0.34 : 0.16) * opacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
    );
  }

  @override
  bool shouldRepaint(covariant _CalloutShadowPainter old) =>
      old.radius != radius ||
      old.tailHeight != tailHeight ||
      old.tailCenterX != tailCenterX ||
      old.dark != dark ||
      old.opacity != opacity;
}

class _AsyncDirectoryMenu extends StatefulWidget {
  const _AsyncDirectoryMenu({
    required this.path,
    required this.depth,
    required this.showHiddenFiles,
    required this.zh,
    required this.onOpenEntry,
  });

  final String path;
  final int depth;
  final bool showHiddenFiles;
  final bool zh;
  final ValueChanged<DockStackEntry> onOpenEntry;

  @override
  State<_AsyncDirectoryMenu> createState() => _AsyncDirectoryMenuState();
}

class _AsyncDirectoryMenuState extends State<_AsyncDirectoryMenu> {
  static final Map<String, List<DockStackEntry>> _cache =
      <String, List<DockStackEntry>>{};

  List<DockStackEntry>? _entries;
  int _rev = 0;

  @override
  void initState() {
    super.initState();
    _entries = _cache[_cacheKey];
    dockThumbsRevision.addListener(_onThumbs);
    _load();
  }

  @override
  void didUpdateWidget(covariant _AsyncDirectoryMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path ||
        oldWidget.showHiddenFiles != widget.showHiddenFiles) {
      _entries = _cache[_cacheKey];
      _load();
    }
  }

  @override
  void dispose() {
    dockThumbsRevision.removeListener(_onThumbs);
    super.dispose();
  }

  String get _cacheKey => '${widget.path}|${widget.showHiddenFiles}';

  void _onThumbs() {
    if (mounted) setState(() {});
  }

  void _load() {
    final rev = ++_rev;
    unawaited(
      DockStackFiles.listAsync(
        widget.path,
        sort: DockStackSortMode.name,
        includeHidden: widget.showHiddenFiles,
      ).then((entries) {
        if (!mounted || rev != _rev) return;
        if (_cache.length >= 24) {
          _cache.remove(_cache.keys.first);
        }
        _cache[_cacheKey] = entries;
        final files = <String>[
          for (final entry in entries.take(40))
            if (!entry.isDirectory) entry.path,
        ];
        if (files.isNotEmpty) {
          unawaited(DockStackThumbs.request(files));
          unawaited(DockMimeIcons.request(files));
        }
        setState(() => _entries = entries);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    if (entries == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Text(
          widget.zh ? '正在加载…' : 'Loading…',
          style: context.shellTheme.text.systemBarCaption.inLook.copyWith(
            color: context.shellTheme.colors.textTertiary,
          ),
        ),
      );
    }
    final shown = entries.take(40);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in shown)
          if (entry.isDirectory && widget.depth < 2)
            DockMenuSubmenuRow(
              icon: Icons.folder_rounded,
              label: entry.name,
              submenu: (_) => _AsyncDirectoryMenu(
                path: entry.path,
                depth: widget.depth + 1,
                showHiddenFiles: widget.showHiddenFiles,
                zh: widget.zh,
                onOpenEntry: widget.onOpenEntry,
              ),
            )
          else
            DockMenuRow(
              leading: SizedBox.square(
                dimension: 20,
                child: Center(
                  child: _StackIcon(
                    entry: entry,
                    thumbnail: DockStackThumbs.preview(entry.path),
                    size: 19,
                    preserveAspect: true,
                  ),
                ),
              ),
              label: entry.name,
              onTap: () => widget.onOpenEntry(entry),
            ),
      ],
    );
  }
}
