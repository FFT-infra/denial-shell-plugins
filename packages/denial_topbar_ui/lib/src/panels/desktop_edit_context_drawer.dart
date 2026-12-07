import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/widgets.dart';

import '../bar_settings.dart';
import '../surface/shell_desktop_widgets_store.dart';
import 'desktop_widget_picker_bar.dart';

/// Right-hand contextual drawer inside [DesktopEditOverlay].
class DesktopEditContextDrawer extends StatelessWidget {
  const DesktopEditContextDrawer({
    required this.activeDimensionText,
    required this.isWidgets,
    required this.isDock,
    required this.liveSettings,
    required this.liveBarHeight,
    required this.availableOutputs,
    required this.dockPosName,
    required this.dockVis,
    required this.dockShape,
    required this.dockIconSize,
    required this.dockMag,
    required this.dockMagAmt,
    required this.dockShowMin,
    required this.onOpenAllSettings,
    required this.onSaveBar,
    required this.onSaveBarMode,
    required this.onToggleDock,
    required this.onApplyDock,
    super.key,
  });

  final String activeDimensionText;
  final bool isWidgets;
  final bool isDock;
  final BarSettings liveSettings;
  final double liveBarHeight;
  final List<String> availableOutputs;
  final String dockPosName;
  final String dockVis;
  final String dockShape;
  final double dockIconSize;
  final bool dockMag;
  final double dockMagAmt;
  final bool dockShowMin;
  final VoidCallback onOpenAllSettings;
  final void Function(BarSettings Function(BarSettings) change) onSaveBar;
  final ValueChanged<KitBarMode> onSaveBarMode;
  final ValueChanged<bool> onToggleDock;
  final ValueChanged<Map<String, Object?>> onApplyDock;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);

    return GlassCard(
      radius: 18,
      tier: KitTier.popover,
      minOpacity: theme.brightness == Brightness.dark ? 0.66 : 0.76,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    activeDimensionText,
                    style: KitSettingsType.rowLabel(
                      context,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                Pressable(
                  onTap: onOpenAllSettings,
                  scale: 0.96,
                  child: Text(
                    zh ? '全部设置...' : 'All Settings...',
                    style: KitSettingsType.caption(
                      context,
                      color: accent,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (isWidgets)
              DesktopWidgetPickerSection(
                availableOutputs: availableOutputs,
                onAdded: (kind) => addUserDesktopWidget(kind),
                onRemoved: (id) => removeUserDesktopWidget(id),
              )
            else if (!isDock) ...<Widget>[
              KitSettingsSegmentedRow<BarSide>(
                label: zh ? '停靠边' : 'Edge',
                expanded: true,
                value: liveSettings.barSide,
                options: <KitSegmentOption<BarSide>>[
                  KitSegmentOption(value: BarSide.top, label: zh ? '顶' : 'Top'),
                  KitSegmentOption(
                    value: BarSide.bottom,
                    label: zh ? '底' : 'Bot',
                  ),
                  KitSegmentOption(
                    value: BarSide.left,
                    label: zh ? '左' : 'Left',
                  ),
                  KitSegmentOption(
                    value: BarSide.right,
                    label: zh ? '右' : 'Right',
                  ),
                ],
                onChanged: (side) => onSaveBar((s) => s.copyWith(barSide: side)),
              ),
              KitSettingsSegmentedRow<KitBarMode>(
                label: zh ? '顶栏模式' : 'Mode',
                expanded: true,
                value: shellSurfaceRuntime.barMode,
                options: <KitSegmentOption<KitBarMode>>[
                  KitSegmentOption(
                    value: KitBarMode.shown,
                    label: zh ? '显示' : 'Shown',
                  ),
                  KitSegmentOption(
                    value: KitBarMode.islandOnly,
                    label: zh ? '仅灵动岛' : 'Island',
                  ),
                  KitSegmentOption(
                    value: KitBarMode.hidden,
                    label: zh ? '隐藏' : 'Hidden',
                  ),
                ],
                onChanged: onSaveBarMode,
              ),
              KitSettingsSegmentedRow<BarShape>(
                label: zh ? '外观形状' : 'Shape',
                expanded: true,
                value: liveSettings.shape,
                options: <KitSegmentOption<BarShape>>[
                  KitSegmentOption(
                    value: BarShape.strip,
                    label: zh ? '通栏' : 'Strip',
                  ),
                  KitSegmentOption(
                    value: BarShape.floating,
                    label: zh ? '悬浮' : 'Floating',
                  ),
                  KitSegmentOption(
                    value: BarShape.islands,
                    label: zh ? '多岛' : 'Islands',
                  ),
                ],
                onChanged: (shape) => onSaveBar((s) => s.copyWith(shape: shape)),
              ),
              KitSettingsSlider(
                label: zh ? '顶栏高度' : 'Bar thickness',
                value: liveBarHeight.clamp(22.0, 44.0).toDouble(),
                min: 22.0,
                max: 44.0,
                step: 1.0,
                text: (v) => '${v.round()} px',
                onChanged: (v) => onSaveBar((s) => s.copyWith(barHeight: v)),
              ),
              KitSettingsSlider(
                label: zh ? '底板透明度' : 'Ground opacity',
                value: liveSettings.groundOpacity,
                min: 0.0,
                max: 1.0,
                step: 0.05,
                text: (v) => '${(v * 100).round()}%',
                onChanged: (v) => onSaveBar((s) => s.copyWith(groundOpacity: v)),
              ),
              KitSettingsToggle(
                label: zh ? '开启灵动岛' : 'Dynamic Island',
                value: liveSettings.islandEnabled,
                onChanged: (v) => onSaveBar((s) => s.copyWith(islandEnabled: v)),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  zh
                      ? '提示：编辑模式下无需按修饰键，可直接拖动顶栏右侧状态图标调整顺序。'
                      : 'Tip: Drag right-side status icons directly on the bar to reorder without holding a modifier key.',
                  style: KitSettingsType.note(context),
                ),
              ),
            ] else
              DesktopEditDockControls(
                dockPosName: dockPosName,
                dockVis: dockVis,
                dockShape: dockShape,
                dockIconSize: dockIconSize,
                dockMag: dockMag,
                dockMagAmt: dockMagAmt,
                dockShowMin: dockShowMin,
                onToggleDock: onToggleDock,
                onApplyDock: onApplyDock,
              ),
          ],
        ),
      ),
    );
  }
}
