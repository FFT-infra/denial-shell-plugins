import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'studio_pack_browser.dart';
import 'studio_tree_drag_editor.dart';

/// Interactive WYSIWYG preview canvas card supporting host switching, shared vs
/// per-host variant toggle, breadcrumb navigation, and bidirectional drag-drop
/// nesting from either the Component Tree or Palette.
class StudioCanvasCard extends StatefulWidget {
  const StudioCanvasCard({
    required this.draft,
    required this.previewHost,
    required this.mockData,
    required this.selectedNodeId,
    required this.breadcrumb,
    required this.dropTargetContainerId,
    required this.onSelectHost,
    required this.onToggleVariant,
    required this.onSelectNode,
    required this.onDropNewNode,
    required this.onDropExistingNode,
    this.onDropNewNodeAt,
    this.onDropExistingNodeAt,
    super.key,
  });

  final KitModSpec draft;
  final KitModHost previewHost;
  final bool mockData;
  final String selectedNodeId;
  final List<KitModNode> breadcrumb;
  final String dropTargetContainerId;
  final ValueChanged<KitModHost> onSelectHost;
  final VoidCallback onToggleVariant;
  final ValueChanged<String> onSelectNode;
  final void Function(KitModNode newNode, String targetId) onDropNewNode;
  final void Function(String draggedId, String targetId) onDropExistingNode;
  final void Function(
    KitModNode newNode,
    String targetId,
    ModTreeDropPosition position,
  )?
  onDropNewNodeAt;
  final void Function(
    String draggedId,
    String targetId,
    ModTreeDropPosition position,
  )?
  onDropExistingNodeAt;

  @override
  State<StudioCanvasCard> createState() => _StudioCanvasCardState();
}

class _StudioCanvasCardState extends State<StudioCanvasCard> {
  bool _hovered = false;
  String? _hoveredNodeId;
  ModTreeDropPosition? _hoveredPosition;

  ModTreeDropPosition _computeDropPosition(
    BuildContext nodeCtx,
    KitModNode node,
    Offset globalOffset, {
    required bool isRoot,
  }) {
    if (isRoot) return ModTreeDropPosition.inside;
    final ro = nodeCtx.findRenderObject();
    var frac = 0.5;
    if (ro is RenderBox && ro.hasSize && ro.size.height > 0) {
      final local = ro.globalToLocal(globalOffset);
      frac = (local.dy / ro.size.height).clamp(0.0, 1.0);
    }
    if (canAcceptChildNode(node.kind)) {
      if (frac < 0.18) return ModTreeDropPosition.before;
      if (frac > 0.82) return ModTreeDropPosition.after;
      return ModTreeDropPosition.inside;
    }
    return frac < 0.5 ? ModTreeDropPosition.before : ModTreeDropPosition.after;
  }

  bool _canAcceptNodeDrop(
    StudioDragPayload payload,
    KitModNode node,
    ModTreeDropPosition pos, {
    required bool isRoot,
  }) {
    if (isRoot && pos != ModTreeDropPosition.inside) return false;
    if (payload is StudioExistingNodeDrag &&
        (payload.node.id == node.id ||
            isModNodeDescendant(payload.node, node.id))) {
      return false;
    }
    return true;
  }

  Widget _wrapCanvasNode(
    BuildContext _,
    KitModNode node,
    Widget child,
    String activeRootId,
    Color accent,
    ShellThemeData theme,
  ) {
    final isRoot = node.id == activeRootId;
    final targetWidget = Builder(
      builder: (targetCtx) => DragTarget<StudioDragPayload>(
        onWillAcceptWithDetails: (details) {
          final pos = _computeDropPosition(
            targetCtx,
            node,
            details.offset,
            isRoot: isRoot,
          );
          if (!_canAcceptNodeDrop(details.data, node, pos, isRoot: isRoot)) {
            return false;
          }
          if (_hoveredNodeId != node.id || _hoveredPosition != pos) {
            setState(() {
              _hoveredNodeId = node.id;
              _hoveredPosition = pos;
            });
          }
          return true;
        },
        onMove: (details) {
          final pos = _computeDropPosition(
            targetCtx,
            node,
            details.offset,
            isRoot: isRoot,
          );
          if (!_canAcceptNodeDrop(details.data, node, pos, isRoot: isRoot)) {
            return;
          }
          if (_hoveredNodeId != node.id || _hoveredPosition != pos) {
            setState(() {
              _hoveredNodeId = node.id;
              _hoveredPosition = pos;
            });
          }
        },
        onLeave: (_) {
          if (_hoveredNodeId == node.id) {
            setState(() {
              _hoveredNodeId = null;
              _hoveredPosition = null;
            });
          }
        },
        onAcceptWithDetails: (details) {
          final pos = _computeDropPosition(
            targetCtx,
            node,
            details.offset,
            isRoot: isRoot,
          );
          setState(() {
            _hovered = false;
            _hoveredNodeId = null;
            _hoveredPosition = null;
          });
          if (!_canAcceptNodeDrop(details.data, node, pos, isRoot: isRoot)) {
            return;
          }
          final data = details.data;
          if (data is StudioPaletteNodeDrag) {
            if (widget.onDropNewNodeAt != null) {
              widget.onDropNewNodeAt!(data.createNode(), node.id, pos);
            } else {
              widget.onDropNewNode(data.createNode(), node.id);
            }
          } else if (data is StudioExistingNodeDrag) {
            if (widget.onDropExistingNodeAt != null) {
              widget.onDropExistingNodeAt!(data.node.id, node.id, pos);
            } else {
              widget.onDropExistingNode(data.node.id, node.id);
            }
          }
        },
        builder: (ctx, _, _) {
          final hoveredHere = _hoveredNodeId == node.id;
          final pos = hoveredHere ? _hoveredPosition : null;
          if (pos == null) return child;
          return Container(
            decoration: BoxDecoration(
              color: pos == ModTreeDropPosition.inside
                  ? accent.withValues(alpha: 0.14)
                  : null,
              borderRadius: pos == ModTreeDropPosition.inside
                  ? BorderRadius.circular(8)
                  : null,
              border: switch (pos) {
                ModTreeDropPosition.inside => Border.all(
                  color: accent,
                  width: 1.8,
                ),
                ModTreeDropPosition.before => Border(
                  top: BorderSide(color: accent, width: 2.5),
                ),
                ModTreeDropPosition.after => Border(
                  bottom: BorderSide(color: accent, width: 2.5),
                ),
              },
            ),
            child: child,
          );
        },
      ),
    );

    if (isRoot) return targetWidget;

    return Draggable<StudioDragPayload>(
      data: StudioExistingNodeDrag(node),
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: DefaultTextStyle(
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: theme.colors.textPrimary,
          decoration: TextDecoration.none,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: theme.colors.panelBackground.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: accent, width: 1.2),
          ),
          child: Text('${node.kind.label} (${node.id})'),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: targetWidget),
      child: targetWidget,
    );
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final d = widget.draft;
    final hasCustomVariant = d.variants.containsKey(widget.previewHost);
    final dropContainerId = widget.dropTargetContainerId;

    return DragTarget<StudioDragPayload>(
      onWillAcceptWithDetails: (details) {
        final payload = details.data;
        if (payload is StudioExistingNodeDrag &&
            (payload.node.id == dropContainerId ||
                isModNodeDescendant(payload.node, dropContainerId))) {
          return false;
        }
        if (!_hovered) setState(() => _hovered = true);
        return true;
      },
      onLeave: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      onAcceptWithDetails: (details) {
        setState(() {
          _hovered = false;
          _hoveredNodeId = null;
          _hoveredPosition = null;
        });
        final payload = details.data;
        if (payload is StudioPaletteNodeDrag) {
          widget.onDropNewNode(payload.createNode(), dropContainerId);
        } else if (payload is StudioExistingNodeDrag) {
          widget.onDropExistingNode(payload.node.id, dropContainerId);
        }
      },
      builder: (context, _, _) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _hovered
              ? accent.withValues(alpha: 0.12)
              : theme.colors.textPrimary.withValues(
                  alpha: theme.brightness == Brightness.dark ? 0.06 : 0.04,
                ),
          borderRadius: BorderRadius.circular(style.corner(14)),
          border: Border.all(
            color: _hovered
                ? accent
                : theme.colors.textPrimary.withValues(alpha: 0.10),
            width: _hovered ? 1.6 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(
                  _hovered
                      ? (zh
                            ? '松手将组件放入容器「$dropContainerId」'
                            : 'Drop to nest inside "$dropContainerId"')
                      : (zh
                            ? '所见即所得画布（点击选中，或拖入组件放入选中容器）'
                            : 'WYSIWYG Canvas (click to select or drop components here)'),
                  style: KitSettingsType.caption(
                    context,
                    color: _hovered ? accent : null,
                  ),
                ),
                for (final h in d.hosts)
                  KitSettingsChip(
                    label: zh ? h.zhLabel : h.label,
                    selected: widget.previewHost == h,
                    onTap: () => widget.onSelectHost(h),
                  ),
                KitSettingsChip(
                  label: zh
                      ? (hasCustomVariant ? '独立变体' : '共用主布局')
                      : (hasCustomVariant ? 'Variant' : 'Shared'),
                  selected: hasCustomVariant,
                  icon: hasCustomVariant
                      ? Icons.tune_rounded
                      : Icons.layers_rounded,
                  onTap: widget.onToggleVariant,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Center(
              child: StudioPreviewSurfaceFrame(
                host: widget.previewHost,
                tileSize: d.tileSize,
                widgetSize: d.widgetSize,
                child: KitModRenderer(
                  spec: d,
                  host: widget.previewHost,
                  useMockData: widget.mockData,
                  showDiagnostics: true,
                  selectedNodeId: widget.selectedNodeId,
                  onSelectNode: widget.onSelectNode,
                  editorNodeWrapper: (ctx, node, nodeChild) => _wrapCanvasNode(
                    ctx,
                    node,
                    nodeChild,
                    d.rootFor(widget.previewHost).id,
                    accent,
                    theme,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                for (var i = 0; i < widget.breadcrumb.length; i++) ...<Widget>[
                  if (i > 0)
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 14,
                      color: theme.colors.textTertiary,
                    ),
                  Pressable(
                    onTap: () => widget.onSelectNode(widget.breadcrumb[i].id),
                    scale: 0.96,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: widget.breadcrumb[i].id == widget.selectedNodeId
                            ? accent.withValues(alpha: 0.18)
                            : theme.colors.textPrimary.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${zh ? widget.breadcrumb[i].kind.zhLabel : widget.breadcrumb[i].kind.label} (${widget.breadcrumb[i].id})',
                        style: KitSettingsType.note(
                          context,
                          color: widget.breadcrumb[i].id == widget.selectedNodeId
                              ? accent
                              : theme.colors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
