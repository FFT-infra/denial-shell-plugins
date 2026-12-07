import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_layer.dart' show showKitPanel;
import 'package:denial_design/kit_panel_place.dart' show KitEdge;
import 'package:denial_design/kit_style.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_button.dart';
import '../bar_overflow.dart';

/// Generic 3-zone (`start`, `center`, `end`) bar layout container (`A1` primitive)
/// powered by [computeBarOverflow]. Keeps leftmost items visible on the leading
/// half, pins rightmost items (Clock / Control Centre) on the trailing half, and
/// collapses overflow items into a `+N` popover on click.
class BarZoneLayout extends ConsumerStatefulWidget {
  const BarZoneLayout({
    required this.leading,
    required this.trailing,
    this.center,
    this.horizontal = true,
    this.crossExtent = 28.0,
    this.ink = const Color(0xffffffff),
    this.gap = 6.0,
    this.centerReserved = 0.0,
    this.surfaceId = 'bar',
    this.crossAxisAlignment = CrossAxisAlignment.center,
    super.key,
  });

  final List<Widget> leading;
  final Widget? center;
  final List<Widget> trailing;
  final bool horizontal;
  final double crossExtent;
  final Color ink;
  final double gap;
  final double centerReserved;
  final String surfaceId;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  ConsumerState<BarZoneLayout> createState() => _BarZoneLayoutState();
}

class _BarZoneLayoutState extends ConsumerState<BarZoneLayout> {
  final List<GlobalKey> _leadKeys = <GlobalKey>[];
  final List<GlobalKey> _trailKeys = <GlobalKey>[];
  final GlobalKey _overflowBtnKey = GlobalKey();
  List<double> _leadWidths = const <double>[];
  List<double> _trailWidths = const <double>[];
  bool _scheduled = false;

  @override
  void didUpdateWidget(BarZoneLayout old) {
    super.didUpdateWidget(old);
    if (old.leading.length != widget.leading.length ||
        old.trailing.length != widget.trailing.length) {
      _scheduleMeasure();
    }
  }

  void _ensureKeys(List<GlobalKey> pool, int count) {
    while (pool.length < count) {
      pool.add(GlobalKey());
    }
  }

  void _scheduleMeasure() {
    if (_scheduled || !mounted) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      List<double> readExtents(List<GlobalKey> keys, int count) => <double>[
        for (var i = 0; i < count; i++)
          () {
            final box = keys[i].currentContext?.findRenderObject() as RenderBox?;
            if (box == null || !box.hasSize) return 0.0;
            return widget.horizontal ? box.size.width : box.size.height;
          }(),
      ];
      final nextLead = readExtents(_leadKeys, widget.leading.length);
      final nextTrail = readExtents(_trailKeys, widget.trailing.length);
      if (!_listAlmostEqual(_leadWidths, nextLead) ||
          !_listAlmostEqual(_trailWidths, nextTrail)) {
        setState(() {
          _leadWidths = nextLead;
          _trailWidths = nextTrail;
        });
      }
    });
  }

  static bool _listAlmostEqual(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if ((a[i] - b[i]).abs() > 0.5) return false;
    }
    return true;
  }

  void _openOverflowPopover(List<Widget> items) {
    final render =
        _overflowBtnKey.currentContext?.findRenderObject() as RenderBox?;
    final anchor = render != null && render.hasSize
        ? (render.localToGlobal(Offset.zero) & render.size)
        : null;
    showKitPanel(
      ref: ref,
      panelId: '${widget.surfaceId}.overflow',
      anchor: anchor,
      edge: widget.horizontal ? KitEdge.top : KitEdge.left,
      hostExtent: widget.crossExtent,
      gap: 6,
      radius: KitStyle.of(context).corner(14),
      width: 240,
      builder: (_, _) => Padding(
        padding: const EdgeInsets.all(10),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: items,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _ensureKeys(_leadKeys, widget.leading.length);
    _ensureKeys(_trailKeys, widget.trailing.length);
    _scheduleMeasure();

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalMain = widget.horizontal
            ? constraints.maxWidth
            : constraints.maxHeight;
        final centerReserve = widget.center == null
            ? 0.0
            : math.max(widget.centerReserved, widget.horizontal ? 96.0 : 48.0);
        final sideBudget = totalMain.isFinite
            ? math.max(36.0, (totalMain - centerReserve) / 2 - widget.gap)
            : double.infinity;

        final leadPlan =
            widget.horizontal && _leadWidths.length == widget.leading.length
            ? computeBarOverflow(
                itemWidths: _leadWidths,
                availableWidth: sideBudget,
                keepTrailing: false,
              )
            : BarOverflowLayout(
                visible: List<int>.generate(widget.leading.length, (i) => i),
                overflow: const <int>[],
              );

        final trailPlan =
            widget.horizontal && _trailWidths.length == widget.trailing.length
            ? computeBarOverflow(
                itemWidths: _trailWidths,
                availableWidth: sideBudget,
                keepTrailing: true,
              )
            : BarOverflowLayout(
                visible: List<int>.generate(widget.trailing.length, (i) => i),
                overflow: const <int>[],
              );

        final overflowItems = <Widget>[
          for (final i in leadPlan.overflow) widget.leading[i],
          for (final i in trailPlan.overflow) widget.trailing[i],
        ];

        Widget buildZone(List<Widget> src, List<GlobalKey> keys, List<int> indices) {
          final children = <Widget>[];
          for (var i = 0; i < indices.length; i++) {
            if (i > 0 && widget.gap > 0) {
              children.add(SizedBox.square(dimension: widget.gap));
            }
            final idx = indices[i];
            children.add(KeyedSubtree(key: keys[idx], child: src[idx]));
          }
          return Flex(
            direction: widget.horizontal ? Axis.horizontal : Axis.vertical,
            mainAxisSize: MainAxisSize.min,
            children: children,
          );
        }

        final overflowBtn = overflowItems.isEmpty
            ? null
            : BarButton(
                key: _overflowBtnKey,
                onTap: () => _openOverflowPopover(overflowItems),
                ink: widget.ink,
                width: 28,
                padding: EdgeInsets.zero,
                child: Icon(KitIcons.ellipsis, size: 14, color: widget.ink),
              );

        return Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Flex(
              direction: widget.horizontal ? Axis.horizontal : Axis.vertical,
              crossAxisAlignment: widget.crossAxisAlignment,
              children: <Widget>[
                buildZone(widget.leading, _leadKeys, leadPlan.visible),
                const Spacer(),
                if (overflowBtn != null) ...<Widget>[
                  overflowBtn,
                  SizedBox.square(dimension: widget.gap),
                ],
                buildZone(widget.trailing, _trailKeys, trailPlan.visible),
              ],
            ),
            if (widget.center != null) Align(child: widget.center!),
          ],
        );
      },
    );
  }
}
