import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_controls.dart' show KitSegmentOption;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart'
    show KitPanelKind, kitSceneRect, showKitPanel;
import 'package:denial_design/kit_panel_place.dart' show KitEdge;
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show kitCrossSurfaceDragListenable;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_ground.dart';
import '../bar_menu.dart';
import 'bar_surface_edit_ops.dart';

/// Opens an anchored configuration popover for [BarCapsuleGroupSpec] [spec]
/// allowing live tuning of accordion behavior, visual capsule geometry, or
/// ungrouping back into independent parts.
void showBarCapsuleGroupPopover({
  required WidgetRef ref,
  required GlobalKey anchorKey,
  required String surfaceId,
  required int monitorId,
  required PanelEdge side,
  required double bodyHeight,
  required BarCapsuleGroupSpec spec,
}) {
  final anchor = kitSceneRect(anchorKey);
  if (anchor == null) return;
  final edge = switch (side) {
    PanelEdge.bottom => KitEdge.bottom,
    PanelEdge.left => KitEdge.left,
    PanelEdge.right => KitEdge.right,
    _ => KitEdge.top,
  };
  showKitPanel(
    ref: ref,
    panelId: 'bar.capsule_group:${spec.id}',
    debugLabel: 'Capsule Group ${spec.id}',
    monitorId: monitorId,
    anchor: anchor,
    edge: edge,
    hostExtent: bodyHeight,
    gap: 8,
    radius: 16.0,
    width: 316,
    kind: KitPanelKind.popover,
    builder: (context, close) => ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 420),
      child: SingleChildScrollView(
        child: _BarCapsuleGroupPopoverBody(
          ref: ref,
          surfaceId: surfaceId,
          groupId: spec.id,
          initialSpec: spec,
          onClose: close,
        ),
      ),
    ),
  );
}

class _BarCapsuleGroupPopoverBody extends StatefulWidget {
  const _BarCapsuleGroupPopoverBody({
    required this.ref,
    required this.surfaceId,
    required this.groupId,
    required this.initialSpec,
    required this.onClose,
  });

  final WidgetRef ref;
  final String surfaceId;
  final String groupId;
  final BarCapsuleGroupSpec initialSpec;
  final VoidCallback onClose;

  @override
  State<_BarCapsuleGroupPopoverBody> createState() =>
      _BarCapsuleGroupPopoverBodyState();
}

class _BarCapsuleGroupPopoverBodyState
    extends State<_BarCapsuleGroupPopoverBody> {
  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    shellSurfaceInstances.addListener(_onChanged);
  }

  @override
  void dispose() {
    shellSurfaceInstances.removeListener(_onChanged);
    super.dispose();
  }

  BarCapsuleGroupSpec? _liveSpec() {
    final inst = shellSurfaceInstances.byId(widget.surfaceId);
    if (inst == null) return widget.initialSpec;
    for (final g in inst.capsuleGroups) {
      if (g.id == widget.groupId) return g;
    }
    return null;
  }

  void _save(BarCapsuleGroupSpec next) {
    upsertBarCapsuleGroupOnSurface(widget.ref, widget.surfaceId, next);
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final spec = _liveSpec();
    if (spec == null) {
      return Padding(
        padding: const EdgeInsets.all(14),
        child: Text(
          zh ? '该胶囊组已拆组' : 'Capsule group was ungrouped',
          style: KitSettingsType.note(context),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.workspaces_outline, size: 15, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  zh
                      ? '胶囊分组 (${spec.members.length} 个部件)'
                      : 'Capsule Group (${spec.members.length} widgets)',
                  style: KitSettingsType.rowLabel(
                    context,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              KitSettingsButton(
                label: zh ? '拆组' : 'Ungroup',
                danger: true,
                onTap: () {
                  ungroupBarCapsuleGroupOnSurface(
                    widget.ref,
                    widget.surfaceId,
                    spec.id,
                  );
                  widget.onClose();
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          KitSettingsSection(
            bottomGap: 0,
            children: <Widget>[
              KitSettingsToggle(
                label: zh ? '悬停手风琴折叠' : 'Hover Accordion Reveal',
                note: zh
                    ? '平时仅显示首项，鼠标悬停延迟后平滑展开其余部件'
                    : 'Shows first member only; expands remaining members on hover',
                value: spec.accordion,
                onChanged: (v) => _save(spec.copyWith(accordion: v)),
              ),
              if (spec.accordion) ...<Widget>[
                KitSettingsSegmentedRow<String>(
                  label: zh ? '展开方向' : 'Direction',
                  expanded: true,
                  value: spec.accordionDirection,
                  options: <KitSegmentOption<String>>[
                    KitSegmentOption(
                      value: 'start',
                      label: zh ? '向前' : 'Start',
                    ),
                    KitSegmentOption(
                      value: 'center',
                      label: zh ? '居中' : 'Center',
                    ),
                    KitSegmentOption(
                      value: 'end',
                      label: zh ? '向后' : 'End',
                    ),
                  ],
                  onChanged: (d) =>
                      _save(spec.copyWith(accordionDirection: d)),
                ),
                KitSettingsSlider(
                  label: zh ? '悬停延迟' : 'Hover Delay',
                  value: spec.accordionDelayMs.toDouble(),
                  min: 0,
                  max: 1000,
                  step: 20,
                  text: (v) => '${v.round()} ms',
                  onChanged: (v) =>
                      _save(spec.copyWith(accordionDelayMs: v.round())),
                ),
                KitSettingsSlider(
                  label: zh ? '动画时长' : 'Animation Duration',
                  value: spec.accordionDurationMs.toDouble(),
                  min: 80,
                  max: 600,
                  step: 20,
                  text: (v) => '${v.round()} ms',
                  onChanged: (v) =>
                      _save(spec.copyWith(accordionDurationMs: v.round())),
                ),
              ],
              KitSettingsSlider(
                label: zh ? '胶囊圆角' : 'Capsule Radius',
                value: spec.radius ?? 14.0,
                min: 0,
                max: 24,
                step: 1,
                text: (v) =>
                    spec.radius == null ? (zh ? '自动' : 'Auto') : '${v.round()} px',
                resetLabel: zh ? '自动' : 'Auto',
                onReset: spec.radius != null
                    ? () => _save(spec.copyWith(radius: () => null))
                    : null,
                onChanged: (v) => _save(spec.copyWith(radius: () => v)),
              ),
              KitSettingsSlider(
                label: zh ? '底板不透明度' : 'Fill Opacity',
                value: spec.opacity ?? 0.14,
                min: 0.0,
                max: 0.65,
                step: 0.05,
                text: (v) => '${(v * 100).round()}%',
                onReset: spec.opacity != null
                    ? () => _save(spec.copyWith(opacity: () => null))
                    : null,
                onChanged: (v) => _save(spec.copyWith(opacity: () => v)),
              ),
              KitSettingsSlider(
                label: zh ? '内边距' : 'Padding',
                value: spec.padding ?? 4.0,
                min: 0,
                max: 14,
                step: 1,
                text: (v) => '${v.round()} px',
                onReset: spec.padding != null
                    ? () => _save(spec.copyWith(padding: () => null))
                    : null,
                onChanged: (v) => _save(spec.copyWith(padding: () => v)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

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
            onSelected: () => showBarCapsuleGroupPopover(
              ref: ref,
              anchorKey: _capsuleKey,
              surfaceId: widget.surfaceId,
              monitorId: widget.monitorId,
              side: widget.side,
              bodyHeight: widget.bodyHeight,
              spec: spec,
            ),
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
            onTap: () => showBarCapsuleGroupPopover(
              ref: ref,
              anchorKey: _capsuleKey,
              surfaceId: widget.surfaceId,
              monitorId: widget.monitorId,
              side: widget.side,
              bodyHeight: widget.bodyHeight,
              spec: spec,
            ),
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
