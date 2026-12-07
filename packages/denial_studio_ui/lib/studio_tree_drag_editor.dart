import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'studio_tree_ops.dart';

export 'studio_tree_ops.dart';

/// Drag payload carried by [Draggable] items from either the Component Tree
/// or the Component Palette in Studio 2.0.
sealed class StudioDragPayload {
  const StudioDragPayload();
}

/// Payload representing an existing [KitModNode] moved within the tree.
class StudioExistingNodeDrag extends StudioDragPayload {
  const StudioExistingNodeDrag(this.node);
  final KitModNode node;
}

/// Payload representing a new component dragged from the Palette onto the tree
/// or the Preview Canvas.
class StudioPaletteNodeDrag extends StudioDragPayload {
  const StudioPaletteNodeDrag({
    required this.label,
    required this.createNode,
  });

  final String label;
  final KitModNode Function() createNode;
}

/// Interactive bidirectional hierarchical tree editor supporting `Draggable` +
/// `DragTarget` reordering (`before`/`after`), container nesting (`inside`),
/// palette drops, and automatic scroll-to-selection sync with the Preview Canvas.
class StudioBidirectionalTreeEditor extends StatefulWidget {
  const StudioBidirectionalTreeEditor({
    required this.root,
    required this.selectedNodeId,
    required this.onSelectNode,
    required this.onMoveNode,
    required this.onInsertNode,
    required this.onReorderSibling,
    required this.onDeleteNode,
    super.key,
  });

  final KitModNode root;
  final String selectedNodeId;
  final ValueChanged<String> onSelectNode;
  final void Function(
    String draggedId,
    String targetId,
    ModTreeDropPosition position,
  )
  onMoveNode;
  final void Function(
    KitModNode newNode,
    String targetId,
    ModTreeDropPosition position,
  )
  onInsertNode;
  final void Function(String parentId, int fromIndex, int toIndex)
  onReorderSibling;
  final ValueChanged<String> onDeleteNode;

  @override
  State<StudioBidirectionalTreeEditor> createState() =>
      _StudioBidirectionalTreeEditorState();
}

class _StudioBidirectionalTreeEditorState
    extends State<StudioBidirectionalTreeEditor> {
  final ScrollController _scrollCtrl = ScrollController();
  final Map<String, GlobalKey> _rowKeys = <String, GlobalKey>{};

  @override
  void didUpdateWidget(covariant StudioBidirectionalTreeEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedNodeId != widget.selectedNodeId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToSelected();
      });
    }
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToSelected() {
    if (!mounted) return;
    final key = _rowKeys[widget.selectedNodeId];
    final ctx = key?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 180),
        alignment: 0.4,
      );
    }
  }

  GlobalKey _keyFor(String id) =>
      _rowKeys.putIfAbsent(id, () => GlobalKey(debugLabel: 'tree_$id'));

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final entries = flattenModTree(widget.root);
    final visibleIds = <String>{for (final e in entries) e.node.id};
    _rowKeys.removeWhere((id, _) => !visibleIds.contains(id));

    return KitSettingsSection(
      title: zh
          ? '双向组件树（拖拽重排或放入容器，与画布同步选中）'
          : 'BIDIRECTIONAL COMPONENT TREE (DRAG TO NEST / REORDER)',
      note: zh
          ? '拖动任意组件到目标顶部/中部/底部可实现前插、放入容器嵌套或后插；点击预览画布组件也会自动定位到此树。'
          : 'Drag any row or palette chip over a row top (before), middle (nest inside container), or bottom (after).',
      children: <Widget>[
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 340),
          child: SingleChildScrollView(
            controller: _scrollCtrl,
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (final entry in entries)
                  _DraggableTreeRow(
                    key: _keyFor(entry.node.id),
                    entry: entry,
                    root: widget.root,
                    selected: entry.node.id == widget.selectedNodeId,
                    zh: zh,
                    accent: style.accent(theme),
                    onSelect: () => widget.onSelectNode(entry.node.id),
                    onMoveNode: widget.onMoveNode,
                    onInsertNode: widget.onInsertNode,
                    onMoveUp: entry.parentId != null && entry.indexInParent > 0
                        ? () => widget.onReorderSibling(
                            entry.parentId!,
                            entry.indexInParent,
                            entry.indexInParent - 1,
                          )
                        : null,
                    onMoveDown: () {
                      if (entry.parentId == null || entry.indexInParent < 0) {
                        return null;
                      }
                      final parent = widget.root.findById(entry.parentId!);
                      if (parent == null ||
                          entry.indexInParent >= parent.children.length - 1) {
                        return null;
                      }
                      return () => widget.onReorderSibling(
                        entry.parentId!,
                        entry.indexInParent,
                        entry.indexInParent + 1,
                      );
                    }(),
                    onDelete: entry.node.id != widget.root.id
                        ? () => widget.onDeleteNode(entry.node.id)
                        : null,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DraggableTreeRow extends StatefulWidget {
  const _DraggableTreeRow({
    required this.entry,
    required this.root,
    required this.selected,
    required this.zh,
    required this.accent,
    required this.onSelect,
    required this.onMoveNode,
    required this.onInsertNode,
    this.onMoveUp,
    this.onMoveDown,
    this.onDelete,
    super.key,
  });

  final ModTreeFlatEntry entry;
  final KitModNode root;
  final bool selected;
  final bool zh;
  final Color accent;
  final VoidCallback onSelect;
  final void Function(String, String, ModTreeDropPosition) onMoveNode;
  final void Function(KitModNode, String, ModTreeDropPosition) onInsertNode;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final VoidCallback? onDelete;

  @override
  State<_DraggableTreeRow> createState() => _DraggableTreeRowState();
}

class _DraggableTreeRowState extends State<_DraggableTreeRow> {
  ModTreeDropPosition? _hoverPos;
  bool _hoverValid = false;

  ModTreeDropPosition _positionForGlobalOffset(Offset globalOffset) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return ModTreeDropPosition.inside;
    final local = box.globalToLocal(globalOffset);
    final h = box.size.height;
    final isRoot = widget.entry.node.id == widget.root.id;
    final acceptsInside = canAcceptChildNode(widget.entry.node.kind);
    if (isRoot) return ModTreeDropPosition.inside;
    if (acceptsInside) {
      if (local.dy < h * 0.28) return ModTreeDropPosition.before;
      if (local.dy > h * 0.72) return ModTreeDropPosition.after;
      return ModTreeDropPosition.inside;
    }
    return local.dy < h * 0.5
        ? ModTreeDropPosition.before
        : ModTreeDropPosition.after;
  }

  bool _canDrop(StudioDragPayload payload, ModTreeDropPosition pos) {
    final target = widget.entry.node;
    if (pos == ModTreeDropPosition.inside && !canAcceptChildNode(target.kind)) {
      return false;
    }
    if (pos != ModTreeDropPosition.inside && target.id == widget.root.id) {
      return false;
    }
    if (payload is StudioExistingNodeDrag) {
      if (payload.node.id == target.id || payload.node.id == widget.root.id) {
        return false;
      }
      if (isModNodeDescendant(payload.node, target.id)) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final node = widget.entry.node;
    final isContainer = canAcceptChildNode(node.kind);
    final indent = widget.entry.depth * 14.0;
    final kindLabel = widget.zh ? node.kind.zhLabel : node.kind.label;
    final subtitle = node.atomId.isNotEmpty
        ? node.atomId
        : (node.text.isNotEmpty ? node.text : node.valueExpr);

    final rowCard = Pressable(
      onTap: widget.onSelect,
      scale: 0.99,
      child: Container(
        margin: EdgeInsets.fromLTRB(10 + indent, 2, 10, 2),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: _hoverPos == ModTreeDropPosition.inside && _hoverValid
              ? widget.accent.withValues(alpha: 0.20)
              : widget.selected
              ? widget.accent.withValues(alpha: 0.13)
              : theme.colors.textPrimary.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(style.corner(8)),
          border: Border.all(
            color: _hoverPos == ModTreeDropPosition.inside
                ? (_hoverValid ? widget.accent : const Color(0xffff453a))
                : widget.selected
                ? widget.accent.withValues(alpha: 0.70)
                : theme.colors.textPrimary.withValues(alpha: 0.08),
            width: widget.selected || _hoverPos == ModTreeDropPosition.inside
                ? 1.4
                : 0.8,
          ),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              node.id == widget.root.id
                  ? Icons.account_tree_rounded
                  : Icons.drag_indicator_rounded,
              size: 15,
              color: theme.colors.textTertiary,
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: (isContainer ? widget.accent : theme.colors.textSecondary)
                    .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                kindLabel,
                style: KitSettingsType.note(
                  context,
                  color: isContainer
                      ? widget.accent
                      : theme.colors.textSecondary,
                ).copyWith(fontSize: 10.5, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    widget.entry.slotLabel != null
                        ? '${node.id} [${widget.entry.slotLabel}]'
                        : node.id,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KitSettingsType.caption(
                      context,
                      color: theme.colors.textPrimary,
                    ).copyWith(fontWeight: FontWeight.w500),
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitSettingsType.note(context),
                    ),
                ],
              ),
            ),
            if (_hoverPos == ModTreeDropPosition.inside && _hoverValid)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text(
                  widget.zh ? '放入容器' : 'Nest',
                  style: KitSettingsType.note(
                    context,
                    color: widget.accent,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            if (widget.onMoveUp != null)
              KitSettingsButton(label: '↑', onTap: widget.onMoveUp),
            if (widget.onMoveDown != null) ...<Widget>[
              const SizedBox(width: 4),
              KitSettingsButton(label: '↓', onTap: widget.onMoveDown),
            ],
            if (widget.onDelete != null) ...<Widget>[
              const SizedBox(width: 4),
              KitSettingsButton(
                label: widget.zh ? '删' : 'Del',
                onTap: widget.onDelete,
              ),
            ],
          ],
        ),
      ),
    );

    final draggable = node.id == widget.root.id
        ? rowCard
        : Draggable<StudioDragPayload>(
            data: StudioExistingNodeDrag(node),
            dragAnchorStrategy: pointerDragAnchorStrategy,
            feedback: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: theme.colors.panelBackground.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(style.corner(8)),
                border: Border.all(color: widget.accent, width: 1.2),
              ),
              child: Text(
                '$kindLabel (${node.id})',
                style: KitSettingsType.caption(
                  context,
                  color: theme.colors.textPrimary,
                ),
              ),
            ),
            childWhenDragging: Opacity(opacity: 0.35, child: rowCard),
            child: rowCard,
          );

    return DragTarget<StudioDragPayload>(
      onWillAcceptWithDetails: (details) {
        final pos = _positionForGlobalOffset(details.offset);
        final ok = _canDrop(details.data, pos);
        if (_hoverPos != pos || _hoverValid != ok) {
          setState(() {
            _hoverPos = pos;
            _hoverValid = ok;
          });
        }
        return true;
      },
      onMove: (details) {
        final pos = _positionForGlobalOffset(details.offset);
        final ok = _canDrop(details.data, pos);
        if (_hoverPos != pos || _hoverValid != ok) {
          setState(() {
            _hoverPos = pos;
            _hoverValid = ok;
          });
        }
      },
      onLeave: (_) {
        if (_hoverPos != null) {
          setState(() {
            _hoverPos = null;
            _hoverValid = false;
          });
        }
      },
      onAcceptWithDetails: (details) {
        final pos = _hoverPos ?? _positionForGlobalOffset(details.offset);
        final valid = _canDrop(details.data, pos);
        setState(() {
          _hoverPos = null;
          _hoverValid = false;
        });
        if (!valid) return;
        final payload = details.data;
        if (payload is StudioExistingNodeDrag) {
          widget.onMoveNode(payload.node.id, node.id, pos);
        } else if (payload is StudioPaletteNodeDrag) {
          widget.onInsertNode(payload.createNode(), node.id, pos);
        }
      },
      builder: (context, _, _) {
        final lineColor = _hoverValid
            ? widget.accent
            : const Color(0xffff453a);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (_hoverPos == ModTreeDropPosition.before)
              Container(
                height: 2.5,
                margin: EdgeInsets.fromLTRB(12 + indent, 0, 12, 0),
                color: lineColor,
              ),
            draggable,
            if (_hoverPos == ModTreeDropPosition.after)
              Container(
                height: 2.5,
                margin: EdgeInsets.fromLTRB(12 + indent, 0, 12, 0),
                color: lineColor,
              ),
          ],
        );
      },
    );
  }
}
