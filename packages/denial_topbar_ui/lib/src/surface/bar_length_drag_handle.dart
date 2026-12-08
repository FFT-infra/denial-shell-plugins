import 'dart:math' as math;

import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_surface_edit_ops.dart';

/// Interactive leading/trailing length drag handle shown on floating bars and
/// islands during `kitDesktopEditMode` to adjust `lengthPercent` (`20..100%`).
class BarLengthDragHandle extends ConsumerStatefulWidget {
  const BarLengthDragHandle({
    required this.surfaceId,
    required this.isLeading,
    required this.horizontal,
    required this.maxMainExtent,
    required this.currentLengthPercent,
    required this.align,
    this.onLengthChanged,
    super.key,
  });

  final String surfaceId;
  final bool isLeading;
  final bool horizontal;
  final double maxMainExtent;
  final double currentLengthPercent;
  final String? align;
  final ValueChanged<double>? onLengthChanged;

  @override
  ConsumerState<BarLengthDragHandle> createState() =>
      _BarLengthDragHandleState();
}

class _BarLengthDragHandleState extends ConsumerState<BarLengthDragHandle> {
  bool _dragging = false;
  bool _hovered = false;
  double _startPct = 100.0;
  Offset _startGlobal = Offset.zero;
  double? _previewPct;

  double _computeNextPct(Offset globalPosition) {
    final maxExtent = math.max(120.0, widget.maxMainExtent);
    final rawDelta = widget.horizontal
        ? (globalPosition.dx - _startGlobal.dx)
        : (globalPosition.dy - _startGlobal.dy);
    final deltaPctRaw = (rawDelta / maxExtent) * 100.0;
    final align = widget.align ?? 'center';
    final double factor;
    if (align == 'start') {
      factor = widget.isLeading ? 0.0 : 1.0;
    } else if (align == 'end') {
      factor = widget.isLeading ? -1.0 : 0.0;
    } else {
      factor = widget.isLeading ? -2.0 : 2.0;
    }
    return (_startPct +
            deltaPctRaw *
                (factor == 0.0 ? (widget.isLeading ? -1.0 : 1.0) : factor))
        .clamp(20.0, 100.0)
        .toDouble();
  }

  void _commitLength(double pct) {
    if (widget.onLengthChanged != null) {
      widget.onLengthChanged!(pct);
    } else {
      updateBarLengthPercent(ref, widget.surfaceId, pct);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final accent = KitStyle.of(context).accent(theme);
    final pct = (_previewPct ?? widget.currentLengthPercent).round();

    return MouseRegion(
      cursor: widget.horizontal
          ? SystemMouseCursors.resizeLeftRight
          : SystemMouseCursors.resizeUpDown,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (details) {
          setState(() {
            _dragging = true;
            _startPct = widget.currentLengthPercent.clamp(20.0, 100.0);
            _startGlobal = details.globalPosition;
            _previewPct = _startPct;
          });
        },
        onPanUpdate: (details) {
          final nextPct = _computeNextPct(details.globalPosition);
          if (_previewPct == null || (nextPct - _previewPct!).abs() >= 0.25) {
            setState(() => _previewPct = nextPct);
          }
        },
        onPanEnd: (details) {
          final finalPct = _computeNextPct(details.globalPosition);
          setState(() {
            _dragging = false;
            _previewPct = null;
          });
          _commitLength(finalPct);
        },
        onPanCancel: () => setState(() {
          _dragging = false;
          _previewPct = null;
        }),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: <Widget>[
            Container(
              width: widget.horizontal ? 10 : 22,
              height: widget.horizontal ? 22 : 10,
              decoration: BoxDecoration(
                color: _dragging || _hovered
                    ? accent
                    : accent.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(5),
                border: Border.all(
                  color: const Color(0xffffffff).withValues(alpha: 0.7),
                  width: 0.8,
                ),
              ),
              child: Center(
                child: Container(
                  width: widget.horizontal ? 2 : 10,
                  height: widget.horizontal ? 10 : 2,
                  decoration: BoxDecoration(
                    color: const Color(0xffffffff),
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
              ),
            ),
            if (_dragging)
              Positioned(
                top: widget.horizontal ? -24 : 0,
                left: widget.horizontal
                    ? null
                    : (widget.isLeading ? -42 : 16),
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colors.panelBackground.withValues(
                        alpha: 0.94,
                      ),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: accent, width: 0.9),
                    ),
                    child: Text(
                      '$pct%',
                      style: KitTypography.caption.copyWith(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: theme.colors.textPrimary,
                        decoration: TextDecoration.none,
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
