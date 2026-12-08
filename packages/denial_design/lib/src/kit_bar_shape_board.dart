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
/// Renders a live 64px preview strip clipped with [KitSurfaceOutlineClipper]
/// plus quick silhouette chips and slant/chamfer/notch depth adjustment.
class KitBarShapeBoard extends StatelessWidget {
  const KitBarShapeBoard({
    required this.spec,
    required this.onChanged,
    super.key,
  });

  final KitSurfaceOutlineSpec spec;
  final ValueChanged<KitSurfaceOutlineSpec> onChanged;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;

    final preview = Container(
      height: 54,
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
          child: clippedPreview,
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
                onTap: () => onChanged(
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
            label: zh ? '斜切倾角宽度' : 'Slant Width',
            value: spec.slantPx,
            min: 4,
            max: 28,
            text: (v) => '${v.round()} px',
            onChanged: (v) => onChanged(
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
            label: zh ? '切角深度' : 'Chamfer Size',
            value: spec.chamferPx,
            min: 4,
            max: 24,
            text: (v) => '${v.round()} px',
            onChanged: (v) => onChanged(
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
            label: zh ? '缺口内缩' : 'Notch Inset',
            value: spec.notchInsetPx,
            min: 6,
            max: 32,
            text: (v) => '${v.round()} px',
            onChanged: (v) => onChanged(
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
