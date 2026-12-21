import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show kitCrossSurfaceDragListenable;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_ground.dart';
import '../bar_menu.dart';
import 'bar_surface_edit_ops.dart';

/// Unified capsule container for contiguous grouped bar widgets, supporting
/// Noctalia-style hover accordion collapse/reveal and live Edit Mode controls.
class BarCapsuleGroupWidget extends ConsumerStatefulWidget {
  const BarCapsuleGroupWidget({
    required this.spec,
    required this.surfaceId,
    required this.monitorId,
    required this.side,
    required this.bodyHeight,
    required this.horizontal,
    required this.ink,
    required this.gap,
    required this.memberIds,
    required this.memberWidgets,
    this.isMergeHighlighted = false,
    super.key,
  });

  final BarCapsuleGroupSpec spec;
  final String surfaceId;
  final int monitorId;
  final PanelEdge side;
  final double bodyHeight;
  final bool horizontal;
  final Color ink;
  final double gap;
  final List<String> memberIds;
  final List<Widget> memberWidgets;
  final bool isMergeHighlighted;

  @override
  ConsumerState<BarCapsuleGroupWidget> createState() =>
      _BarCapsuleGroupWidgetState();
}

class _BarCapsuleGroupWidgetState extends ConsumerState<BarCapsuleGroupWidget>
    with SingleTickerProviderStateMixin {
  final GlobalKey _capsuleKey = GlobalKey();
  late final AnimationController _controller;
  late CurvedAnimation _curved;
  Timer? _hoverTimer;
  bool _hovered = false;

  bool get _accordionActive =>
      widget.spec.accordion &&
      !kitDesktopEditMode.value &&
      widget.memberWidgets.length >= 2;

  Duration get _animDuration => Duration(
    milliseconds: widget.spec.accordionDurationMs.clamp(1, 5000),
  );

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _animDuration,
      value: _accordionActive ? 0.0 : 1.0,
    );
    _curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    kitDesktopEditMode.addListener(_onEditModeChanged);
  }

  @override
  void didUpdateWidget(covariant BarCapsuleGroupWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.spec.accordionDurationMs != widget.spec.accordionDurationMs) {
      _controller.duration = _animDuration;
    }
    _syncAccordionState();
  }

  @override
  void dispose() {
    _hoverTimer?.cancel();
    kitDesktopEditMode.removeListener(_onEditModeChanged);
    _curved.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onEditModeChanged() {
    if (!mounted) return;
    _syncAccordionState();
    setState(() {});
  }

  void _syncAccordionState() {
    if (!_accordionActive) {
      _hoverTimer?.cancel();
      _hoverTimer = null;
      _controller.value = 1.0;
    } else if (!_hovered) {
      _hoverTimer?.cancel();
      _hoverTimer = null;
      if (_controller.value > 0 && !_controller.isAnimating) {
        _controller.reverse();
      }
    }
  }

  void _handleHoverEnter() {
    _hovered = true;
    if (!_accordionActive) return;
    _hoverTimer?.cancel();
    final delayMs = widget.spec.accordionDelayMs.clamp(0, 5000);
    if (delayMs == 0) {
      _controller.forward();
      return;
    }
    _hoverTimer = Timer(Duration(milliseconds: delayMs), () {
      _hoverTimer = null;
      if (mounted && _hovered && _accordionActive) {
        _controller.forward();
      }
    });
  }

  void _handleHoverExit() {
    _hovered = false;
    _hoverTimer?.cancel();
    _hoverTimer = null;
    if (_accordionActive) {
      _controller.reverse();
    }
  }

  void _openContextMenu(Offset globalPos) {
    final spec = widget.spec;
    showBarMenu(
      ref: ref,
      panelId: 'bar.capsule_menu:${spec.id}',
      at: globalPos,
      vertical: !widget.horizontal,
      entries: (ctx) {
        final zh = kitIsChinese(ctx);
        return <BarMenuEntry>[
          BarMenuHeader(
            zh ? '胶囊分组 (${widget.memberIds.length})' : 'Capsule Group',
          ),
          BarMenuItem(
            label: zh ? '悬停手风琴展开' : 'Hover Accordion',
            checked: spec.accordion,
            onSelected: () => upsertBarCapsuleGroupOnSurface(
              ref,
              widget.surfaceId,
              spec.copyWith(accordion: !spec.accordion),
            ),
          ),
          BarMenuItem(
            label: zh ? '展开方向' : 'Expand Direction',
            submenu: <BarMenuEntry>[
              for (final entry in <(String, String, String)>[
                ('start', '向前', 'Start'),
                ('center', '居中', 'Center'),
                ('end', '向后', 'End'),
              ])
                BarMenuItem(
                  label: zh ? entry.$2 : entry.$3,
                  checked: spec.accordionDirection == entry.$1,
                  onSelected: () => upsertBarCapsuleGroupOnSurface(
                    ref,
                    widget.surfaceId,
                    spec.copyWith(accordionDirection: entry.$1),
                  ),
                ),
            ],
          ),
          BarMenuItem(
            label: zh ? '悬停延迟' : 'Accordion Delay',
            submenu: <BarMenuEntry>[
              for (final ms in const <int>[0, 100, 180, 300, 500])
                BarMenuItem(
                  label: '$ms ms',
                  checked: spec.accordionDelayMs == ms,
                  onSelected: () => upsertBarCapsuleGroupOnSurface(
                    ref,
                    widget.surfaceId,
                    spec.copyWith(accordionDelayMs: ms),
                  ),
                ),
            ],
          ),
          BarMenuItem(
            label: zh ? '动画时长' : 'Animation Duration',
            submenu: <BarMenuEntry>[
              for (final ms in const <int>[120, 220, 320, 450])
                BarMenuItem(
                  label: '$ms ms',
                  checked: spec.accordionDurationMs == ms,
                  onSelected: () => upsertBarCapsuleGroupOnSurface(
                    ref,
                    widget.surfaceId,
                    spec.copyWith(accordionDurationMs: ms),
                  ),
                ),
            ],
          ),
          BarMenuItem(
            label: zh ? '调整分组外观与参数…' : 'Group Settings…',
            onSelected: () => kitDesktopEditSelected.value = 'bar',
          ),
          const BarMenuSeparator(),
          BarMenuItem(
            label: zh ? '拆组' : 'Ungroup',
            onSelected: () => ungroupBarCapsuleGroupOnSurface(
              ref,
              widget.surfaceId,
              spec.id,
            ),
          ),
        ];
      },
    );
  }

  Widget _buildAnimatedTail({
    required List<Widget> tailWidgets,
    required double itemGap,
    required bool leadingOfPrimary,
  }) {
    final revealRow = Flex(
      direction: widget.horizontal ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (!leadingOfPrimary) SizedBox.square(dimension: itemGap),
        for (var i = 0; i < tailWidgets.length; i++) ...<Widget>[
          if (i > 0) SizedBox.square(dimension: itemGap),
          tailWidgets[i],
        ],
        if (leadingOfPrimary) SizedBox.square(dimension: itemGap),
      ],
    );
    final align = switch (widget.spec.accordionDirection) {
      'start' =>
        widget.horizontal ? Alignment.centerRight : Alignment.bottomCenter,
      'center' => Alignment.center,
      _ => widget.horizontal ? Alignment.centerLeft : Alignment.topCenter,
    };
    return AnimatedBuilder(
      animation: _curved,
      builder: (context, child) {
        final t = _curved.value.clamp(0.0, 1.0);
        if (t <= 0.001) return const SizedBox.shrink();
        return ClipRect(
          child: Align(
            alignment: align,
            widthFactor: widget.horizontal ? t : null,
            heightFactor: widget.horizontal ? null : t,
            child: Opacity(
              opacity: t,
              child: IgnorePointer(ignoring: t < 0.08, child: child),
            ),
          ),
        );
      },
      child: revealRow,
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = KitStyle.of(context);
    final theme = context.shellTheme;
    final accent = style.accent(theme);
    final darkInk = !BarGroundLayer.isDark(widget.ink);
    final editing = kitDesktopEditMode.value;
    final spec = widget.spec;
    final itemGap = math.min(widget.gap, 6.0);
    final radius = spec.radius ?? style.pill(math.min(widget.bodyHeight * 0.45, 13.0));
    final fillAlpha = spec.opacity ?? (darkInk ? 0.09 : 0.14);
    final pad = spec.padding ?? 4.0;

    final children = <Widget>[];
    if (_accordionActive && widget.memberWidgets.length >= 2) {
      final first = widget.memberWidgets.first;
      final rest = widget.memberWidgets.sublist(1);
      if (spec.accordionDirection == 'start') {
        children.add(
          _buildAnimatedTail(
            tailWidgets: rest,
            itemGap: itemGap,
            leadingOfPrimary: true,
          ),
        );
        children.add(first);
      } else {
        children.add(first);
        children.add(
          _buildAnimatedTail(
            tailWidgets: rest,
            itemGap: itemGap,
            leadingOfPrimary: false,
          ),
        );
      }
    } else {
      for (var i = 0; i < widget.memberWidgets.length; i++) {
        if (i > 0) children.add(SizedBox.square(dimension: itemGap));
        children.add(widget.memberWidgets[i]);
      }
    }

    final inner = Flex(
      direction: widget.horizontal ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        if (editing) ...<Widget>[
          Pressable(
            onTap: () => kitDesktopEditSelected.value = 'bar',
            scale: 0.94,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(math.max(4, radius - 3)),
              ),
              child: Icon(
                spec.accordion
                    ? Icons.unfold_more_rounded
                    : Icons.workspaces_outline,
                size: 11,
                color: widget.ink,
              ),
            ),
          ),
          const SizedBox(width: 3),
        ],
        ...children,
      ],
    );

    final borderColor = widget.isMergeHighlighted
        ? accent
        : editing
        ? accent.withValues(alpha: 0.65)
        : widget.ink.withValues(alpha: darkInk ? 0.14 : 0.18);

    return MouseRegion(
      onEnter: (_) => _handleHoverEnter(),
      onExit: (_) => _handleHoverExit(),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onSecondaryTapUp: (details) => _openContextMenu(details.globalPosition),
        child: ListenableBuilder(
          listenable: kitCrossSurfaceDragListenable,
          builder: (context, child) {
            final hover = shellCrossSurfaceDragBus.hover;
            final mergeTargeted =
                widget.isMergeHighlighted ||
                (hover != null &&
                    !hover.isRemoveZone &&
                    hover.targetSurfaceId == widget.surfaceId &&
                    hover.mergeTargetId != null &&
                    (hover.mergeTargetId == spec.id ||
                        widget.memberIds.contains(hover.mergeTargetId)));
            final effectiveBorderColor = mergeTargeted
                ? accent
                : editing
                ? accent.withValues(alpha: 0.65)
                : borderColor;
            return Container(
              key: _capsuleKey,
              padding: widget.horizontal
                  ? EdgeInsets.symmetric(horizontal: pad, vertical: 2)
                  : EdgeInsets.symmetric(horizontal: 2, vertical: pad),
              decoration: BoxDecoration(
                color: mergeTargeted
                    ? accent.withValues(alpha: 0.24)
                    : widget.ink.withValues(alpha: fillAlpha),
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(
                  color: effectiveBorderColor,
                  width: mergeTargeted || editing ? 1.3 : 0.8,
                ),
              ),
              child: child,
            );
          },
          child: inner,
        ),
      ),
    );
  }
}
