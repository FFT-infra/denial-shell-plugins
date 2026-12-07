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

  @override
  State<StudioCanvasCard> createState() => _StudioCanvasCardState();
}

class _StudioCanvasCardState extends State<StudioCanvasCard> {
  bool _hovered = false;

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
        setState(() => _hovered = false);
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
