import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import '../kit_l10n.dart';
import '../kit_settings_ui.dart';
import '../kit_style.dart';
import '../kit_surface_outline.dart';
import '../kit_surface_outline_clipper.dart';

/// Calico `shape_board`-inspired live interactive outline board for Bars and
/// Islands.
///
/// Renders a live 64px preview strip clipped with [KitSurfaceOutlineClipper],
/// interactive draggable polygon handles derived from
/// [KitSurfaceOutlineSpec.polygonVertices], plus silhouette chips and depth
/// sliders.
class KitBarShapeBoard extends StatefulWidget {
  const KitBarShapeBoard({
    required this.spec,
    required this.onChanged,
    super.key,
  });

  final KitSurfaceOutlineSpec spec;
  final ValueChanged<KitSurfaceOutlineSpec> onChanged;

  @override
  State<KitBarShapeBoard> createState() => _KitBarShapeBoardState();
}

class _KitBarShapeBoardState extends State<KitBarShapeBoard> {
  bool _draggingHandle = false;

  void _updateFromDrag(double dx) {
    final s = widget.spec;
    switch (s.shape) {
      case KitSurfaceOutlineShape.slanted:
        final next = (s.slantPx + dx * 0.45).clamp(4.0, 28.0);
        widget.onChanged(
          KitSurfaceOutlineSpec(
            shape: s.shape,
            slantPx: next,
            chamferPx: s.chamferPx,
            notchInsetPx: s.notchInsetPx,
          ),
        );
      case KitSurfaceOutlineShape.chamfer:
        final next = (s.chamferPx + dx * 0.45).clamp(4.0, 24.0);
        widget.onChanged(
          KitSurfaceOutlineSpec(
            shape: s.shape,
            slantPx: s.slantPx,
            chamferPx: next,
            notchInsetPx: s.notchInsetPx,
          ),
        );
      case KitSurfaceOutlineShape.notch:
        final next = (s.notchInsetPx + dx * 0.45).clamp(6.0, 32.0);
        widget.onChanged(
          KitSurfaceOutlineSpec(
            shape: s.shape,
            slantPx: s.slantPx,
            chamferPx: s.chamferPx,
            notchInsetPx: next,
          ),
        );
      case KitSurfaceOutlineShape.rounded:
      case KitSurfaceOutlineShape.capsule:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final spec = widget.spec;
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;
    final hasNodes =
        spec.shape == KitSurfaceOutlineShape.slanted ||
        spec.shape == KitSurfaceOutlineShape.chamfer ||
        spec.shape == KitSurfaceOutlineShape.notch;

    final preview = Container(
      height: 58,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: <Color>[
            accent.withValues(alpha: 0.28),
            accent.withValues(alpha: 0.14),
          ],
        ),
        borderRadius: BorderRadius.circular(
          spec.shape == KitSurfaceOutlineShape.capsule
              ? 999
              : style.corner(12),
        ),
        border: Border.all(
          color: accent.withValues(alpha: 0.65),
          width: 1.2,
        ),
      ),
      child: Center(
        child: Text(
          spec.shape.label(chinese: zh),
          style: KitSettingsType.caption(
            context,
            color: ink,
          ).copyWith(fontWeight: FontWeight.w600),
        ),
      ),
    );

    final Widget clippedPreview =
        !spec.isStandard && spec.shape != KitSurfaceOutlineShape.capsule
        ? ClipPath(clipper: KitSurfaceOutlineClipper(spec), child: preview)
        : preview;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
          decoration: BoxDecoration(
            color: ink.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(style.corner(12)),
            border: Border.all(color: theme.colors.hairlineSoft, width: 0.8),
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              const h = 58.0;
              final w = box.maxWidth.isFinite ? box.maxWidth : 280.0;
              final vertices = hasNodes
                  ? spec.polygonVertices(width: w, height: h)
                  : const <KitOutlinePoint>[];
              return SizedBox(
                height: h,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    Positioned.fill(child: clippedPreview),
                    for (var i = 0; i < vertices.length; i++)
                      Positioned(
                        left: (vertices[i].x - 7).clamp(-6.0, w - 8.0),
                        top: (vertices[i].y - 7).clamp(-6.0, h - 8.0),
                        child: MouseRegion(
                          cursor: SystemMouseCursors.resizeLeftRight,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onHorizontalDragStart: (_) =>
                                setState(() => _draggingHandle = true),
                            onHorizontalDragUpdate: (d) {
                              final sign = vertices[i].x > w / 2 ? -1.0 : 1.0;
                              _updateFromDrag(d.delta.dx * sign);
                            },
                            onHorizontalDragEnd: (_) =>
                                setState(() => _draggingHandle = false),
                            onHorizontalDragCancel: () =>
                                setState(() => _draggingHandle = false),
                            child: Semantics(
                              label: kitTr(context, 'Shape'),
                              slider: true,
                              child: Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: _draggingHandle
                                      ? accent
                                      : theme.colors.panelBackground,
                                  border: Border.all(
                                    color: accent,
                                    width: 1.8,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: <Widget>[
            for (final shape in KitSurfaceOutlineShape.values)
              KitSettingsChip(
                label: shape.label(chinese: zh),
                selected: spec.shape == shape,
                onTap: () => widget.onChanged(
                  KitSurfaceOutlineSpec(
                    shape: shape,
                    slantPx: spec.slantPx,
                    chamferPx: spec.chamferPx,
                    notchInsetPx: spec.notchInsetPx,
                  ),
                ),
              ),
          ],
        ),
        if (spec.shape == KitSurfaceOutlineShape.slanted)
          KitSettingsSlider(
            label: kitTr(context, 'Slant Width'),
            value: spec.slantPx,
            min: 4,
            max: 28,
            text: (v) => '${v.round()} px',
            onChanged: (v) => widget.onChanged(
              KitSurfaceOutlineSpec(
                shape: spec.shape,
                slantPx: v,
                chamferPx: spec.chamferPx,
                notchInsetPx: spec.notchInsetPx,
              ),
            ),
          )
        else if (spec.shape == KitSurfaceOutlineShape.chamfer)
          KitSettingsSlider(
            label: kitTr(context, 'Chamfer Size'),
            value: spec.chamferPx,
            min: 4,
            max: 24,
            text: (v) => '${v.round()} px',
            onChanged: (v) => widget.onChanged(
              KitSurfaceOutlineSpec(
                shape: spec.shape,
                slantPx: spec.slantPx,
                chamferPx: v,
                notchInsetPx: spec.notchInsetPx,
              ),
            ),
          )
        else if (spec.shape == KitSurfaceOutlineShape.notch)
          KitSettingsSlider(
            label: kitTr(context, 'Notch Inset'),
            value: spec.notchInsetPx,
            min: 6,
            max: 32,
            text: (v) => '${v.round()} px',
            onChanged: (v) => widget.onChanged(
              KitSurfaceOutlineSpec(
                shape: spec.shape,
                slantPx: spec.slantPx,
                chamferPx: spec.chamferPx,
                notchInsetPx: v,
              ),
            ),
          ),
      ],
    );
  }
}
