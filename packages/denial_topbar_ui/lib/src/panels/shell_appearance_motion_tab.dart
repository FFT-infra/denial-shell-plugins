import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/state.dart' show displayLayoutProvider;
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellScreenCornersSpec, shellManifestRegistry;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n.dart';

/// Tab 3 (`motion`) of canonical Hub 2 (`shell.appearance`):
/// Global shell scale, motion speed, screen corners, and link to Look springs.
class ShellAppearanceMotionTab extends ConsumerWidget {
  const ShellAppearanceMotionTab({
    required this.onOpenLookEditor,
    super.key,
  });

  final VoidCallback onOpenLookEditor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final zh = kitIsChinese(context);
    final layout = ref.watch(displayLayoutProvider);
    final mainId = layout?.mainOutput?.monitorId;
    final hostScale = mainId == null ? 1.0 : layout!.shellScaleOf(mainId);
    final hostPct = (hostScale * 100).round();
    final override = kitShellScale.value;
    final effective = resolveKitScale(hostScale, override);
    final scaleNote = override == null
        ? context.tr('System {}% (follow system)', hostPct)
        : context.tr(
            'System {}',
            '$hostPct% × ${(override / hostScale * 100).round()}% → ${(effective * 100).round()}%',
          );

    final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
    final corners = manifest?.screenCorners ?? const ShellScreenCornersSpec();

    void updateScreenCorners(ShellScreenCornersSpec nextCorners) {
      if (manifest == null) return;
      shellManifestRegistry.setActiveOverride(
        manifest.copyWith(screenCorners: nextCorners),
        persist: true,
      );
    }

    return KitSettingsScrollView(
      children: <Widget>[
        KitSettingsSection(
          title: zh ? '全局界面缩放与动效节奏' : 'Global Scale & Motion Pace',
          children: <Widget>[
            KitSettingsAnchor(
              anchorId: 'appearance.shell_scale',
              child: KitSettingsSegmentedRow<double?>(
                label: context.tr('Shell scale'),
                note: scaleNote,
                value: override,
                onReset: override != null
                    ? () => kitShellScale.value = null
                    : null,
                options: <KitSegmentOption<double?>>[
                  KitSegmentOption<double?>(
                    value: null,
                    label: context.tr('Follow system'),
                  ),
                  const KitSegmentOption<double?>(value: 0.85, label: '85%'),
                  const KitSegmentOption<double?>(value: 1.0, label: '100%'),
                  const KitSegmentOption<double?>(value: 1.10, label: '110%'),
                  const KitSegmentOption<double?>(value: 1.25, label: '125%'),
                ],
                onChanged: (scale) => kitShellScale.value = scale,
              ),
            ),
            if (kitShellScale.value != null)
              KitSettingsSlider(
                label: context.tr('Custom shell scale'),
                value: kitShellScale.value!,
                min: 0.75,
                max: 1.50,
                step: 0.05,
                text: (v) => '${(v * 100).round()}%',
                resetLabel: context.tr('Reset'),
                onReset: () => kitShellScale.value = null,
                onPreviewChanged: kitShellScale.previewValue,
                onChanged: kitShellScale.commitValue,
              ),
            KitSettingsAnchor(
              anchorId: 'appearance.motion_speed',
              child: KitSettingsSegmentedRow<double>(
                label: context.tr('Motion speed'),
                value: kitSpeed.value,
                onReset: kitSpeed.value != 1 ? () => kitSpeed.value = 1 : null,
                options: const <KitSegmentOption<double>>[
                  KitSegmentOption<double>(value: 0.5, label: '0.5×'),
                  KitSegmentOption<double>(value: 0.75, label: '0.75×'),
                  KitSegmentOption<double>(value: 1, label: '1×'),
                  KitSegmentOption<double>(value: 1.5, label: '1.5×'),
                  KitSegmentOption<double>(value: 2, label: '2×'),
                ],
                onChanged: (speed) => kitSpeed.value = speed,
              ),
            ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '屏幕圆角遮罩' : 'Screen Corner Bezel',
          note: zh
              ? '在显示器四角叠加纯数据绘制的平滑内圆角遮罩（全穿透，不拦截鼠标事件）。'
              : 'Overlays click-through inner-rounded screen corners onto the display.',
          children: <Widget>[
            KitSettingsToggle(
              label: zh ? '启用屏幕内圆角' : 'Enable screen corners',
              value: corners.enabled,
              onChanged: (v) => updateScreenCorners(
                ShellScreenCornersSpec(
                  enabled: v,
                  radius: corners.radius > 0 ? corners.radius : 18,
                  colorArgb: corners.colorArgb,
                  opacity: corners.opacity,
                  outputs: corners.outputs,
                ),
              ),
            ),
            if (corners.enabled)
              KitSettingsSlider(
                label: zh ? '屏幕圆角半径' : 'Screen corner radius',
                value: corners.radius.clamp(6.0, 36.0).toDouble(),
                min: 6,
                max: 36,
                step: 2,
                text: (v) => '${v.round()} px',
                onChanged: (v) => updateScreenCorners(
                  ShellScreenCornersSpec(
                    enabled: true,
                    radius: v,
                    colorArgb: corners.colorArgb,
                    opacity: corners.opacity,
                    outputs: corners.outputs,
                  ),
                ),
              ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '弹簧与外观圆角高级微调' : 'Advanced Springs & Look Corners',
          children: <Widget>[
            KitSettingsActionRow(
              icon: Icons.tune_rounded,
              label: zh
                  ? '打开外观高级编辑器微调弹簧、字重与层级圆角'
                  : 'Open Advanced Look Editor for springs, weights & corner radius',
              trailingText: zh ? '编辑' : 'Edit',
              onTap: onOpenLookEditor,
            ),
          ],
        ),
      ],
    );
  }
}
