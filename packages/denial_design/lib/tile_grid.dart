import 'dart:math' as math;

import 'package:denial_flutter_sdk/theme.dart';
import 'kit_entrance.dart';
import 'kit_motion.dart';
import 'kit_style.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import 'kit_icons.dart';
import 'kit_typography.dart';
import 'mac_kit.dart';
import 'tile_pack.dart';

export 'tile_pack.dart';

/// How a non-editing tile may be dragged straight out of a [TileGrid] (e.g.,
/// macOS Control Center tiles dragged directly onto the Menu Bar).
enum TileDirectDragMode {
  /// Only draggable while the grid is in edit mode.
  none,

  /// Lifts once the pointer travels past drag slop in any direction.
  anyDirection,

  /// Lifts only on a deliberate upward pull so horizontal sliders keep working.
  verticalPullOut,
}

/// Pure hysteresis check deciding whether [delta] from pointer-down should lift
/// a non-editing tile for direct cross-surface dragging.
bool shouldActivateDirectTileDrag({
  required TileDirectDragMode mode,
  required Offset delta,
}) => switch (mode) {
  TileDirectDragMode.none => false,
  TileDirectDragMode.anyDirection => delta.distance >= 20.0,
  TileDirectDragMode.verticalPullOut =>
    delta.dy <= -24.0 && (-delta.dy) >= delta.dx.abs() * 1.45,
};

class Tile {
  const Tile({
    required this.id,
    required this.size,
    required this.child,
    this.onResize,
    this.supportedSizes,
    this.onResizeTo,
    this.onSecondaryTap,
  });

  final String id;
  final TileSize size;
  final Widget child;

  /// Switches the tile to its next size on tap, when it has one.
  final VoidCallback? onResize;

  /// Supported footprint sizes for magnetic corner drag resizing in edit mode.
  final List<TileSize>? supportedSizes;

  /// Commits a specific snapped [TileSize] after magnetic corner dragging.
  final ValueChanged<TileSize>? onResizeTo;

  /// Optional right-click handler (outside edit mode) receiving global anchor rect.
  final ValueChanged<Rect>? onSecondaryTap;
}

/// A grid of tiles. While [editing] the tiles jiggle, carry a remove badge,
/// and can be dragged into a new order.
class TileGrid extends StatefulWidget {
  const TileGrid({
    required this.tiles,
    required this.columns,
    required this.cell,
    required this.gap,
    required this.editing,
    required this.onReorder,
    required this.onRemove,
    this.onRequestEdit,
    this.onTileDragUpdate,
    this.onTileDragDrop,
    this.onTileDragCancel,
    this.directDragModeFor,
    this.showEntrance = true,
    this.itemWrapper,
    super.key,
  });

  final List<Tile> tiles;
  final int columns;
  final Size cell;
  final double gap;
  final bool editing;
  final ValueChanged<List<String>> onReorder;
  final ValueChanged<String> onRemove;
  final VoidCallback? onRequestEdit;
  final void Function(String id, Offset globalPosition)? onTileDragUpdate;
  final bool Function(String id, Offset globalPosition)? onTileDragDrop;
  final VoidCallback? onTileDragCancel;
  final TileDirectDragMode Function(String id)? directDragModeFor;
  final bool showEntrance;
  final Widget Function(BuildContext context, int row, int col, Widget child)?
  itemWrapper;

  @override
  State<TileGrid> createState() => _TileGridState();
}

class _TileGridState extends State<TileGrid>
    with SingleTickerProviderStateMixin {
  late final AnimationController _jiggle = AnimationController(
    vsync: this,
    duration: KitMotion.now.scaled(KitMotion.wobble),
  );

  String? _dragId;
  Offset _dragAt = Offset.zero;
  Offset _dragGlobal = Offset.zero;
  List<String>? _order;
  DateTime _swapped = DateTime(0);

  // Magnetic corner resize state with snap-on-drag preview.
  String? _resizeId;
  Offset _resizeDelta = Offset.zero;
  TileSize? _resizePreview;

  // Direct drag-out state when not in edit mode (macOS CC -> Menu Bar).
  String? _directDownId;
  int? _directDownPointer;
  Offset _directDownPos = Offset.zero;
  bool _directDragging = false;

  /// A repeat keeps the period it started with, so a speed change re-arms the
  /// running wobble from its current value instead of restarting it.
  void _repace() {
    _jiggle.duration = KitMotion.now.scaled(KitMotion.wobble);
    if (_jiggle.isAnimating) _jiggle.repeat(reverse: true);
  }

  @override
  void initState() {
    super.initState();
    kitSpeed.addListener(_repace);
    _syncJiggle();
  }

  @override
  void didUpdateWidget(TileGrid old) {
    super.didUpdateWidget(old);
    if (old.editing != widget.editing) _syncJiggle();
  }

  void _syncJiggle() {
    if (widget.editing) {
      _jiggle.repeat(reverse: true);
      _directDownId = null;
      _directDownPointer = null;
      _directDragging = false;
    } else {
      _jiggle.stop();
      _jiggle.value = 0.5;
      _dragId = null;
      _order = null;
      _resizeId = null;
      _resizePreview = null;
      _resizeDelta = Offset.zero;
    }
  }

  @override
  void dispose() {
    kitSpeed.removeListener(_repace);
    _jiggle.dispose();
    super.dispose();
  }

  double _span(int cells, double unit) =>
      cells * unit + (cells - 1) * widget.gap;

  List<Tile> get _tiles {
    final order = _order;
    if (order == null) return widget.tiles;
    final byId = <String, Tile>{for (final t in widget.tiles) t.id: t};
    return <Tile>[
      for (final id in order)
        if (byId[id] != null) byId[id]!,
    ];
  }

  Rect _rect(Tile tile, ({int col, int row}) at) => Rect.fromLTWH(
    at.col * (widget.cell.width + widget.gap),
    at.row * (widget.cell.height + widget.gap),
    _span(math.min(tile.size.w, widget.columns), widget.cell.width),
    _span(tile.size.h, widget.cell.height),
  );

  void _dragMove(Offset delta, Map<String, Rect> rects) {
    final id = _dragId;
    if (id == null) return;
    final dragRect = rects[id];
    if (dragRect == null) return;
    _dragAt += delta;
    final centre = _dragAt + dragRect.size.center(Offset.zero);
    final order = List<String>.of(_order ?? rects.keys);
    final now = DateTime.now();
    if (now.difference(_swapped).inMilliseconds < 220) {
      setState(() {});
      return;
    }
    for (final entry in rects.entries) {
      if (entry.key == id || !entry.value.contains(centre)) continue;
      final from = order.indexOf(id);
      final to = order.indexOf(entry.key);
      if (from < 0 || to < 0) continue;
      order
        ..removeAt(from)
        ..insert(to, id);
      _swapped = now;
      break;
    }
    setState(() => _order = order);
  }

  void _dragEnd({bool cancelled = false}) {
    final draggedId = _dragId;
    final globalPos = _dragGlobal;
    final order = _order;
    setState(() {
      _dragId = null;
      _order = null;
    });
    if (cancelled) {
      widget.onTileDragCancel?.call();
      return;
    }
    if (draggedId != null &&
        (widget.onTileDragDrop?.call(draggedId, globalPos) ?? false)) {
      return;
    }
    widget.onTileDragCancel?.call();
    if (order != null) widget.onReorder(order);
  }

  TileSize _snapSize(Tile tile, Offset delta) {
    final supported = tile.supportedSizes;
    if (supported == null || supported.length <= 1) return tile.size;
    return snapTileResize(
      current: tile.size,
      supported: supported,
      dx: delta.dx,
      dy: delta.dy,
      cellWidth: widget.cell.width,
      cellHeight: widget.cell.height,
      gap: widget.gap,
      columns: widget.columns,
    );
  }

  void _resizeStart(Tile tile) {
    setState(() {
      _resizeId = tile.id;
      _resizeDelta = Offset.zero;
      _resizePreview = tile.size;
    });
  }

  void _resizeUpdate(Tile tile, Offset delta) {
    if (_resizeId != tile.id) return;
    _resizeDelta += delta;
    final snapped = _snapSize(tile, _resizeDelta);
    if (snapped.w != _resizePreview?.w || snapped.h != _resizePreview?.h) {
      setState(() => _resizePreview = snapped);
    } else {
      setState(() {});
    }
  }

  void _resizeEnd(Tile tile) {
    if (_resizeId != tile.id) return;
    final target = _resizePreview;
    setState(() {
      _resizeId = null;
      _resizePreview = null;
      _resizeDelta = Offset.zero;
    });
    if (target != null &&
        (target.w != tile.size.w || target.h != tile.size.h)) {
      tile.onResizeTo?.call(target);
    }
  }

  Widget _wrapDirectDrag(
    BuildContext context,
    String tileId,
    TileDirectDragMode directMode,
    Widget child,
  ) {
    final isDirectLifted = _directDragging && _directDownId == tileId;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        if (e.buttons != kPrimaryButton) return;
        _directDownId = tileId;
        _directDownPointer = e.pointer;
        _directDownPos = e.position;
        _directDragging = false;
      },
      onPointerMove: (e) {
        if (_directDownPointer != e.pointer || _directDownId != tileId) return;
        if (!_directDragging) {
          if (!shouldActivateDirectTileDrag(
            mode: directMode,
            delta: e.position - _directDownPos,
          )) {
            return;
          }
          setState(() => _directDragging = true);
        }
        widget.onTileDragUpdate?.call(tileId, e.position);
      },
      onPointerUp: (e) {
        if (_directDownPointer != e.pointer || _directDownId != tileId) return;
        final wasDragging = _directDragging;
        _directDownId = null;
        _directDownPointer = null;
        if (wasDragging) {
          setState(() => _directDragging = false);
          if (!(widget.onTileDragDrop?.call(tileId, e.position) ?? false)) {
            widget.onTileDragCancel?.call();
          }
        }
      },
      onPointerCancel: (e) {
        if (_directDownPointer != e.pointer || _directDownId != tileId) return;
        final wasDragging = _directDragging;
        _directDownId = null;
        _directDownPointer = null;
        if (wasDragging) {
          setState(() => _directDragging = false);
          widget.onTileDragCancel?.call();
        }
      },
      child: AnimatedOpacity(
        duration: KitMotion.duration(context, KitMotion.tap),
        opacity: isDirectLifted ? 0.52 : 1.0,
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tiles = _tiles;
    final packed = packTiles(<TileSize>[
      for (final t in tiles) t.size,
    ], widget.columns);
    final rects = <String, Rect>{
      for (var i = 0; i < tiles.length; i++)
        tiles[i].id: _rect(tiles[i], packed.cells[i]),
    };
    final height = packed.rows == 0
        ? 0.0
        : _span(packed.rows, widget.cell.height);

    Widget tileOf(int index) {
      final tile = tiles[index];
      final rect = rects[tile.id]!;
      final dragging = _dragId == tile.id;
      final resizing = _resizeId == tile.id;
      // Lay out child at its target footprint; only clip while actively
      // editing/resizing so S<->M<->L transitions never trigger intermediate
      // RenderFlex overflows, while leaving normal steady-state tiles unclipped
      // so soft circular and pill drop shadows feather naturally outside bounds.
      Widget body = OverflowBox(
        alignment: Alignment.topLeft,
        minWidth: rect.width,
        maxWidth: rect.width,
        minHeight: rect.height,
        maxHeight: rect.height,
        child: IgnorePointer(ignoring: widget.editing, child: tile.child),
      );
      if (widget.editing || resizing) {
        body = ClipRect(child: body);
      }
      if (widget.editing) {
        final canResize =
            tile.onResize != null ||
            (tile.onResizeTo != null &&
                (tile.supportedSizes?.length ?? 0) > 1);
        body = RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: <Type, GestureRecognizerFactory>{
            _EagerPan: GestureRecognizerFactoryWithHandlers<_EagerPan>(
              _EagerPan.new,
              (recognizer) {
                recognizer.onStart = (d) => setState(() {
                  _dragId = tile.id;
                  _dragAt = rect.topLeft;
                  _dragGlobal = d.globalPosition;
                  _order = <String>[for (final t in tiles) t.id];
                });
                recognizer.onUpdate = (d) {
                  _dragGlobal = d.globalPosition;
                  widget.onTileDragUpdate?.call(tile.id, d.globalPosition);
                  _dragMove(d.delta, rects);
                };
                recognizer.onEnd = (_) => _dragEnd();
                recognizer.onCancel = () => _dragEnd(cancelled: true);
              },
            ),
          },
          child: AnimatedBuilder(
            animation: _jiggle,
            // With reduced motion the tiles hold still; the badges on them
            // already say the grid is being edited.
            builder: (context, child) => Transform.rotate(
              angle: dragging || resizing || KitMotion.reduced(context)
                  ? 0
                  : (_jiggle.value - 0.5) *
                        (index.isEven ? 1 : -1) *
                        0.9 /
                        math.max(rect.width, rect.height) *
                        4,
              child: child,
            ),
            child: AnimatedScale(
              duration: KitMotion.duration(context, KitMotion.fill),
              scale: dragging ? 1.05 : 1,
              child: body,
            ),
          ),
        );
        body = Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            Positioned.fill(child: body),
            if (!dragging && !resizing)
              Positioned(
                left: -6,
                top: -6,
                child: _Badge(
                  icon: BarIcons.minus,
                  onTap: () => widget.onRemove(tile.id),
                ),
              ),
            if (!dragging && canResize)
              Positioned(
                right: -10,
                bottom: -10,
                child: tile.onResizeTo != null &&
                        (tile.supportedSizes?.length ?? 0) > 1
                    ? _MagneticResizeHandle(
                        onTap: () {
                          if (tile.onResize != null) {
                            tile.onResize!();
                          } else {
                            final sup = tile.supportedSizes!;
                            final idx = sup.indexWhere(
                              (s) =>
                                  s.w == tile.size.w && s.h == tile.size.h,
                            );
                            tile.onResizeTo!(sup[(idx + 1) % sup.length]);
                          }
                        },
                        onDragStart: () => _resizeStart(tile),
                        onDragUpdate: (d) => _resizeUpdate(tile, d),
                        onDragEnd: () => _resizeEnd(tile),
                      )
                    : _Badge(icon: BarIcons.resize, onTap: tile.onResize!),
              ),
          ],
        );
      }
      // Support right-click / context menu and long-press to enter edit mode.
      if (tile.onSecondaryTap != null ||
          (!widget.editing && widget.onRequestEdit != null)) {
        body = GestureDetector(
          behavior: HitTestBehavior.translucent,
          onLongPress: !widget.editing ? widget.onRequestEdit : null,
          onSecondaryTapUp: tile.onSecondaryTap == null
              ? null
              : (details) {
                  final pos = details.globalPosition;
                  tile.onSecondaryTap!(Rect.fromLTWH(pos.dx, pos.dy, 1, 1));
                },
          child: body,
        );
      }
      if (!widget.editing &&
          widget.onTileDragUpdate != null &&
          widget.directDragModeFor != null) {
        final directMode = widget.directDragModeFor!(tile.id);
        if (directMode != TileDirectDragMode.none) {
          body = _wrapDirectDrag(context, tile.id, directMode, body);
        }
      }
      // Inside a surface that stages its entrance the tiles arrive row by
      // row; anywhere else this is the tile itself.
      final cell = packed.cells[index];
      if (widget.itemWrapper != null) {
        body = widget.itemWrapper!(context, cell.row, cell.col, body);
      } else if (widget.showEntrance) {
        body = KitEntranceItem(row: cell.row, col: cell.col, child: body);
      }
      final at = dragging ? _dragAt : rect.topLeft;
      return AnimatedPositioned(
        key: ValueKey<String>(tile.id),
        duration: dragging
            ? Duration.zero
            : KitMotion.duration(context, KitMotion.travel),
        curve: KitMotion.outCubic,
        left: at.dx,
        top: at.dy,
        width: rect.width,
        height: rect.height,
        child: body,
      );
    }

    final dragIndex = tiles.indexWhere((t) => t.id == _dragId);
    final resizeIndex = tiles.indexWhere((t) => t.id == _resizeId);
    final totalW = _span(widget.columns, widget.cell.width);
    final previewRect = resizeIndex >= 0 && _resizePreview != null
        ? (() {
            final pw = _span(
              math.min(_resizePreview!.w, widget.columns),
              widget.cell.width,
            );
            final rawLeft = rects[tiles[resizeIndex].id]!.left;
            final clampedLeft = math.min(rawLeft, math.max(0.0, totalW - pw));
            return Rect.fromLTWH(
              clampedLeft,
              rects[tiles[resizeIndex].id]!.top,
              pw,
              _span(_resizePreview!.h, widget.cell.height),
            );
          })()
        : null;
    final accent = KitStyle.of(context).accent(context.shellTheme);
    final dragRect =
        dragIndex >= 0 ? rects[tiles[dragIndex].id] : null;
    return AnimatedSize(
      duration: KitMotion.loop(context, KitMotion.travel),
      curve: KitMotion.outCubic,
      alignment: Alignment.topCenter,
      clipBehavior: Clip.none,
      child: SizedBox(
        width: totalW,
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            if (dragRect != null)
              AnimatedPositioned(
                duration: KitMotion.duration(context, KitMotion.tap),
                curve: KitMotion.outCubic,
                left: dragRect.left,
                top: dragRect.top,
                width: dragRect.width,
                height: dragRect.height,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(
                        KitStyle.of(context).corner(22),
                      ),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.50),
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
            for (var i = 0; i < tiles.length; i++)
              if (i != dragIndex) tileOf(i),
            if (dragIndex >= 0) tileOf(dragIndex),
            if (previewRect != null)
              AnimatedPositioned(
                duration: KitMotion.duration(context, KitMotion.tap),
                curve: KitMotion.outCubic,
                left: previewRect.left,
                top: previewRect.top,
                width: previewRect.width,
                height: previewRect.height,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(
                        KitStyle.of(context).corner(20),
                      ),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.85),
                        width: 2,
                      ),
                    ),
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${_resizePreview!.w}×${_resizePreview!.h}',
                          style: BarType.caption.copyWith(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: KitStyle.of(
                              context,
                            ).onAccent(context.shellTheme),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Claims the pointer at once, so a drag on a tile never scrolls the list
/// the grid sits in.
class _EagerPan extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.onTap, this.colour});

  final IconData icon;
  final VoidCallback onTap;
  final Color? colour;

  @override
  Widget build(BuildContext context) {
    final style = KitStyle.of(context);
    final dark = context.shellTheme.brightness == Brightness.dark;
    final fill = colour ??
        (dark ? const Color(0xe63a3a3c) : const Color(0xebf2f2f7));
    final ink = colour != null
        ? const Color(0xffffffff)
        : (dark ? const Color(0xffffffff) : const Color(0xff1c1c1e));
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      shape: style.disc(26),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            borderRadius: style.disc(22),
            color: fill,
            border: colour != null
                ? null
                : Border.all(
                    color: (dark
                            ? const Color(0xffffffff)
                            : const Color(0xff000000))
                        .withValues(alpha: dark ? 0.18 : 0.10),
                    width: 0.7,
                  ),
            boxShadow: style.cast(const <BoxShadow>[
              BoxShadow(
                color: Color(0x36000000),
                blurRadius: 5,
                offset: Offset(0, 1.5),
              ),
            ]),
          ),
          child: BarGlyph(icon, size: 11, color: ink),
        ),
      ),
    );
  }
}

/// Curved bottom-right magnetic corner resize handle
/// corner arc that highlights on hover/drag; tap cycles sizes, drag snaps live.
class _MagneticResizeHandle extends StatefulWidget {
  const _MagneticResizeHandle({
    required this.onTap,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
  });

  final VoidCallback onTap;
  final VoidCallback onDragStart;
  final ValueChanged<Offset> onDragUpdate;
  final VoidCallback onDragEnd;

  @override
  State<_MagneticResizeHandle> createState() => _MagneticResizeHandleState();
}

class _MagneticResizeHandleState extends State<_MagneticResizeHandle> {
  bool _hovered = false;
  bool _dragging = false;
  Offset _moved = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final arcColor = _dragging
        ? accent
        : _hovered
        ? accent.withValues(alpha: 0.90)
        : (dark
              ? const Color(0xffffffff).withValues(alpha: 0.62)
              : const Color(0xff1c1c1e).withValues(alpha: 0.45));
    return MouseRegion(
      cursor: SystemMouseCursors.resizeUpLeftDownRight,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: <Type, GestureRecognizerFactory>{
          _EagerPan: GestureRecognizerFactoryWithHandlers<_EagerPan>(
            _EagerPan.new,
            (recognizer) {
              recognizer.onStart = (_) {
                _moved = Offset.zero;
                setState(() => _dragging = true);
                widget.onDragStart();
              };
              recognizer.onUpdate = (d) {
                _moved += d.delta;
                widget.onDragUpdate(d.delta);
              };
              recognizer.onEnd = (_) {
                final tap = _moved.distance < 6;
                setState(() => _dragging = false);
                widget.onDragEnd();
                if (tap) widget.onTap();
              };
              recognizer.onCancel = () {
                setState(() => _dragging = false);
                widget.onDragEnd();
              };
            },
          ),
        },
        child: SizedBox(
          width: 26,
          height: 26,
          child: CustomPaint(
            painter: _CornerArcPainter(color: arcColor),
          ),
        ),
      ),
    );
  }
}

class _CornerArcPainter extends CustomPainter {
  const _CornerArcPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final shadow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4.6
      ..color = const Color(0x28000000);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3.0
      ..color = color;
    final rect = Rect.fromLTWH(2, 2, size.width - 6, size.height - 6);
    canvas
      ..drawArc(rect, 0.08, math.pi / 2 - 0.16, false, shadow)
      ..drawArc(rect, 0.08, math.pi / 2 - 0.16, false, stroke);
  }

  @override
  bool shouldRepaint(_CornerArcPainter old) => old.color != color;
}

class TileChoice {
  const TileChoice({required this.id, required this.icon, required this.label});

  final String id;
  final IconData icon;
  final String label;
}

/// What can still be added, as a wrap of chips with a green plus.
class TileLibrary extends StatelessWidget {
  const TileLibrary({
    required this.choices,
    required this.onAdd,
    required this.empty,
    super.key,
  });

  final List<TileChoice> choices;
  final ValueChanged<String> onAdd;
  final String empty;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    if (choices.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Center(
          child: Text(
            empty,
            style: BarType.caption.copyWith(color: theme.colors.textSecondary),
          ),
        ),
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (final choice in choices)
          Pressable(
            onTap: () => onAdd(choice.id),
            scale: Pressable.large,
            wash: true,
            shape: BorderRadius.circular(style.pill(34)),
            child: Container(
              height: 34,
              padding: const EdgeInsets.only(left: 10, right: 5),
              decoration: BoxDecoration(
                color: theme.colors.textPrimary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(style.pill(34)),
                border: style.controlLine(theme),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  BarGlyph(
                    choice.icon,
                    size: 14,
                    color: theme.colors.textPrimary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    choice.label,
                    style: BarType.caption.copyWith(
                      fontSize: 12,
                      color: theme.colors.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 4),
                  IgnorePointer(
                    child: _Badge(
                      icon: BarIcons.plus,
                      colour: macGreen,
                      onTap: () {},
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// The pill under a grid: "Edit …" at rest, "Done" while editing.
class TileEditButton extends StatelessWidget {
  const TileEditButton({
    required this.label,
    required this.onTap,
    this.strong = false,
    this.glassPill = false,
    super.key,
  });

  final String label;
  final VoidCallback onTap;
  final bool strong;
  final bool glassPill;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final h = glassPill ? 24.0 : 28.0;
    return Pressable(
      onTap: onTap,
      scale: Pressable.large,
      wash: true,
      ringInside: glassPill,
      shape: BorderRadius.circular(style.pill(h)),
      child: Container(
        height: h,
        padding: EdgeInsets.symmetric(horizontal: glassPill ? 12 : 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: strong
              ? style.accent(theme)
              : glassPill
              ? const Color(0x00000000)
              : theme.colors.textPrimary.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(style.pill(h)),
          border: (strong || glassPill) ? null : style.controlLine(theme),
        ),
        child: Text(
          label,
          style: BarType.caption.copyWith(
            fontSize: glassPill ? 11.5 : 12,
            fontWeight: FontWeight.w600,
            color: strong ? style.onAccent(theme) : theme.colors.textPrimary,
          ),
        ),
      ),
    );
  }
}
