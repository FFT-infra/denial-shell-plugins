import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_services/kit_action_registry.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent, kMiddleMouseButton;
import 'package:flutter/widgets.dart';

import '../bar_button.dart';
import '../bar_ground.dart';
import '../bar_overflow.dart';
import '../bar_tokens.dart';

class BarSeparator extends StatelessWidget {
  const BarSeparator({required this.ink, required this.horizontal, super.key});

  final Color ink;
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final dark = BarGroundLayer.isDark(ink);
    final line = ColoredBox(
      color: ink.withValues(
        alpha: dark ? BarTokens.separatorLight : BarTokens.separatorDark,
      ),
    );
    return Padding(
      padding: horizontal
          ? const EdgeInsets.symmetric(horizontal: 6)
          : const EdgeInsets.symmetric(vertical: 6),
      child: SizedBox(
        width: horizontal ? 1 : 14,
        height: horizontal ? 14 : 1,
        child: line,
      ),
    );
  }
}

class BarRow extends StatelessWidget {
  const BarRow({
    required this.horizontal,
    required this.leading,
    required this.centre,
    required this.trailing,
    required this.bodyHeight,
    this.ink = const Color(0xffffffff),
    this.onOpenOverflow,
    this.wrapZone,
    super.key,
  });

  final bool horizontal;
  final List<Widget> leading;
  final Widget? centre;
  final List<Widget> trailing;
  final double bodyHeight;
  final Color ink;
  final void Function(String id, GlobalKey anchor, List<Widget> items)?
  onOpenOverflow;
  final Widget Function(int zoneIndex, Widget zoneWidget)? wrapZone;

  Widget _wrappedZone(int zoneIndex, Widget child) =>
      wrapZone != null ? wrapZone!(zoneIndex, child) : child;

  Widget _side(
    List<Widget> children,
    Alignment alignment, {
    required int zoneIndex,
    required String overflowId,
    required bool keepTrailing,
  }) {
    if (children.any((child) => child is Spacer || child is Expanded)) {
      return Expanded(
        child: _wrappedZone(
          zoneIndex,
          ClipRect(child: Row(children: children)),
        ),
      );
    }
    if (children.length > 1 && onOpenOverflow != null) {
      return Expanded(
        child: _wrappedZone(
          zoneIndex,
          BarOverflowSide(
            panelId: overflowId,
            alignment: alignment,
            keepTrailing: keepTrailing,
            bodyHeight: bodyHeight,
            ink: ink,
            onOpenOverflow: onOpenOverflow!,
            children: children,
          ),
        ),
      );
    }
    return Expanded(
      child: _wrappedZone(
        zoneIndex,
        ClipRect(
          child: OverflowBox(
            alignment: alignment,
            minWidth: 0,
            maxWidth: double.infinity,
            child: Row(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wrappedCentre = centre != null
        ? _wrappedZone(1, centre!)
        : (wrapZone != null ? _wrappedZone(1, const SizedBox.shrink()) : null);
    if (!horizontal) {
      return Column(
        children: <Widget>[
          Expanded(
            child: _wrappedZone(
              0,
              ClipRect(
                child: OverflowBox(
                  alignment: Alignment.topCenter,
                  minHeight: 0,
                  maxHeight: double.infinity,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: leading,
                  ),
                ),
              ),
            ),
          ),
          ?wrappedCentre,
          Expanded(
            child: _wrappedZone(
              2,
              ClipRect(
                child: OverflowBox(
                  alignment: Alignment.bottomCenter,
                  minHeight: 0,
                  maxHeight: double.infinity,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: trailing,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }
    return SizedBox(
      height: bodyHeight,
      child: Row(
        children: <Widget>[
          _side(
            leading,
            Alignment.centerLeft,
            zoneIndex: 0,
            overflowId: 'bar-overflow-leading',
            keepTrailing: false,
          ),
          ?wrappedCentre,
          _side(
            trailing,
            Alignment.centerRight,
            zoneIndex: 2,
            overflowId: 'bar-overflow-trailing',
            keepTrailing: true,
          ),
        ],
      ),
    );
  }
}

class BarOverflowSide extends StatefulWidget {
  const BarOverflowSide({
    required this.panelId,
    required this.alignment,
    required this.keepTrailing,
    required this.bodyHeight,
    required this.ink,
    required this.children,
    required this.onOpenOverflow,
    super.key,
  });

  final String panelId;
  final Alignment alignment;
  final bool keepTrailing;
  final double bodyHeight;
  final Color ink;
  final List<Widget> children;
  final void Function(String id, GlobalKey anchor, List<Widget> items)
  onOpenOverflow;

  @override
  State<BarOverflowSide> createState() => _BarOverflowSideState();
}

class _BarOverflowSideState extends State<BarOverflowSide> {
  final GlobalKey _moreKey = GlobalKey();
  List<GlobalKey> _slotKeys = <GlobalKey>[];
  List<double> _widths = <double>[];
  bool _scheduled = false;

  static bool _isRealItem(Widget child) =>
      child is! SizedBox && child is! BarSeparator && child is! Spacer;

  void _ensureKeys(int count) {
    if (_slotKeys.length == count) return;
    _slotKeys = List<GlobalKey>.generate(count, (_) => GlobalKey());
    _widths = List<double>.filled(count, 0.0);
  }

  void _scheduleMeasure(List<int> mountedIndices) {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted || _slotKeys.length != widget.children.length) return;
      var changed = false;
      final next = List<double>.from(_widths);
      for (final index in mountedIndices) {
        if (index < 0 || index >= _slotKeys.length) continue;
        final ro = _slotKeys[index].currentContext?.findRenderObject();
        if (ro is RenderBox && ro.hasSize) {
          final w = ro.size.width;
          if ((next[index] - w).abs() > 1.0) {
            next[index] = w;
            changed = true;
          }
        }
      }
      if (changed) setState(() => _widths = next);
    });
  }

  @override
  void didUpdateWidget(covariant BarOverflowSide oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.children.length != widget.children.length) {
      _ensureKeys(widget.children.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    _ensureKeys(widget.children.length);
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        var hasAllMeasurements = _widths.length == widget.children.length;
        if (hasAllMeasurements) {
          for (var i = 0; i < _widths.length; i++) {
            if (_widths[i] <= 0.0 && _isRealItem(widget.children[i])) {
              hasAllMeasurements = false;
              break;
            }
          }
        }
        final layout = hasAllMeasurements
            ? computeBarOverflow(
                itemWidths: _widths,
                availableWidth: maxW,
                keepTrailing: widget.keepTrailing,
              )
            : BarOverflowLayout(
                visible: List<int>.generate(widget.children.length, (i) => i),
                overflow: const <int>[],
              );

        _scheduleMeasure(layout.visible);

        final overflowItems = <Widget>[
          for (final index in layout.overflow)
            if (_isRealItem(widget.children[index])) widget.children[index],
        ];
        final rowChildren = <Widget>[
          for (final index in layout.visible)
            KeyedSubtree(
              key: _slotKeys[index],
              child: widget.children[index],
            ),
        ];

        if (overflowItems.isNotEmpty) {
          final btn = KeyedSubtree(
            key: _moreKey,
            child: BarButton(
              onTap: () => widget.onOpenOverflow(
                widget.panelId,
                _moreKey,
                overflowItems,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              height: math.max(18.0, widget.bodyHeight - 6),
              radius: KitStyle.of(context).pill(8),
              child: Text(
                '+${overflowItems.length}',
                style: BarType.caption.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: widget.ink,
                ),
              ),
            ),
          );
          if (widget.keepTrailing) {
            rowChildren.insert(0, btn);
          } else {
            rowChildren.add(btn);
          }
        }

        return ClipRect(
          child: OverflowBox(
            alignment: widget.alignment,
            minWidth: 0,
            maxWidth: double.infinity,
            child: Row(mainAxisSize: MainAxisSize.min, children: rowChildren),
          ),
        );
      },
    );
  }
}

/// Optional per-widget mouse & scroll gesture dispatcher bound to
/// [KitActionRegistry].
class BarPartGestureWrapper extends StatefulWidget {
  const BarPartGestureWrapper({
    required this.gestures,
    required this.monitorId,
    required this.child,
    super.key,
  });

  final KitPartGestures gestures;
  final int monitorId;
  final Widget child;

  @override
  State<BarPartGestureWrapper> createState() => _BarPartGestureWrapperState();
}

class _BarPartGestureWrapperState extends State<BarPartGestureWrapper> {
  DateTime? _lastScroll;

  void _fire(KitActionBinding binding) {
    if (binding.isNone) return;
    unawaited(kitActions.invokeBinding(binding, monitorId: widget.monitorId));
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.gestures;
    Widget out = widget.child;
    if (!g.onMiddleClick.isNone ||
        !g.onScrollUp.isNone ||
        !g.onScrollDown.isNone) {
      out = Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: g.onMiddleClick.isNone
            ? null
            : (event) {
                if (event.buttons & kMiddleMouseButton != 0) {
                  _fire(g.onMiddleClick);
                }
              },
        onPointerSignal: g.onScrollUp.isNone && g.onScrollDown.isNone
            ? null
            : (event) {
                if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) {
                  return;
                }
                final now = DateTime.now();
                if (_lastScroll != null &&
                    now.difference(_lastScroll!) <
                        const Duration(milliseconds: 120)) {
                  return;
                }
                _lastScroll = now;
                _fire(event.scrollDelta.dy < 0 ? g.onScrollUp : g.onScrollDown);
              },
        child: out,
      );
    }
    if (!g.onTap.isNone || !g.onRightClick.isNone) {
      out = GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: g.onTap.isNone ? null : () => _fire(g.onTap),
        onSecondaryTap:
            g.onRightClick.isNone ? null : () => _fire(g.onRightClick),
        child: out,
      );
    }
    return out;
  }
}
