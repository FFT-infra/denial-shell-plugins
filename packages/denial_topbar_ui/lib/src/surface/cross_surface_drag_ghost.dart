import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show kitCrossSurfaceDragListenable;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/widgets.dart';

/// Floating cursor-following drag preview pill rendered cleanly inside a
/// full-output `Positioned.fill` in `ShellLayerHost` while
/// [shellCrossSurfaceDragBus.isDragging] is true.
class ShellCrossSurfaceDragGhostOverlay extends StatelessWidget {
  const ShellCrossSurfaceDragGhostOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (overlayCtx, constraints) => ListenableBuilder(
          listenable: kitCrossSurfaceDragListenable,
          builder: (context, _) {
            final payload = shellCrossSurfaceDragBus.activePayload;
            final pt = shellCrossSurfaceDragBus.pointer;
            final hover = shellCrossSurfaceDragBus.hover;
            if (payload == null ||
                pt == null ||
                (payload.kind == ShellDragPayloadKind.ccTile &&
                    hover == null)) {
              return const SizedBox.shrink();
            }
            final ro = overlayCtx.findRenderObject();
            if (ro is! RenderBox || !ro.hasSize) {
              return const SizedBox.shrink();
            }
            final local = ro.globalToLocal(Offset(pt.dx, pt.dy));
            final bounds = Offset.zero & ro.size;
            if (!bounds.inflate(32).contains(local)) {
              return const SizedBox.shrink();
            }

            final zh = kitIsChinese(context);
            final theme = context.shellTheme;
            final accent = KitStyle.of(context).accent(theme);
            final isRemove = hover?.isRemoveZone == true;
            final isMerge = hover?.mergeTargetId != null;
            final islandHint = payload.kind == ShellDragPayloadKind.islandHost
                ? payload.extra['snapHint']?.toString()
                : null;

            final String? hint;
            final Color tint;
            if (isRemove) {
              hint = zh ? '松手移除' : 'Release to remove';
              tint = const Color(0xffff453a);
            } else if (isMerge) {
              hint = zh ? '松手合并分组' : 'Merge into group';
              tint = const Color(0xff30d158);
            } else if (islandHint != null && islandHint.isNotEmpty) {
              hint = islandHint;
              tint = accent;
            } else if (hover != null &&
                (hover.targetSurfaceId == 'dock' ||
                    hover.targetSurfaceId.startsWith('dock.'))) {
              hint = payload.kind == ShellDragPayloadKind.launcherApp
                  ? (zh ? '固定到程序坞' : 'Pin to Dock')
                  : (zh ? '嵌入程序坞' : 'Embed in Dock');
              tint = accent;
            } else if (hover != null) {
              hint = zh ? '放置到此处' : 'Drop here';
              tint = accent;
            } else {
              hint = null;
              tint = accent;
            }

            final title = payload.label.isNotEmpty ? payload.label : payload.id;
            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                Positioned(
                  left: (local.dx + 14).clamp(
                    4.0,
                    (ro.size.width - 140).clamp(4.0, ro.size.width),
                  ),
                  top: (local.dy + 14).clamp(
                    4.0,
                    (ro.size.height - 44).clamp(4.0, ro.size.height),
                  ),
                  child: GlassCard(
                    radius: 10,
                    tier: KitTier.popover,
                    minOpacity: 0.85,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: tint, width: 1.2),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            title,
                            style: KitTypography.caption.copyWith(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: theme.colors.textPrimary,
                              decoration: TextDecoration.none,
                            ),
                          ),
                          if (hint != null) ...<Widget>[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: tint.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                hint,
                                style: KitTypography.caption.copyWith(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: tint,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
