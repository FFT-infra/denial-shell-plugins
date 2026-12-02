import 'package:denial_shell_kit/kit_controls.dart';
import 'package:denial_shell_kit/kit_settings_ui.dart';
import 'package:flutter/widgets.dart';

import 'dock_preferences.dart';

/// Clean core Dock settings section matching Cutefish's restrained macOS
/// settings surface:
/// 1. Icon size (proportionally scales spacing/padding)
/// 2. Screen edge position (Left / Bottom / Right)
/// 3. Visibility mode (Always show / Smart hide / Auto-hide)
/// 4. Hover magnification toggle & amount
/// 5. Minimized window thumbnails beside the Trash
///
/// Designed to be mounted directly by the standalone pure-macOS edition while
/// the full suite layers advanced options beneath it.
class DockCoreSettingsSection extends StatelessWidget {
  const DockCoreSettingsSection({
    required this.settings,
    required this.controller,
    required this.chinese,
    this.includeTopEdge = false,
    super.key,
  });

  final DockSettings settings;
  final DockSettingsController controller;
  final bool chinese;
  final bool includeTopEdge;

  String _t(String en, String zh) => chinese ? zh : en;

  @override
  Widget build(BuildContext context) {
    return KitSettingsSection(
      title: _t('Dock', '程序坞'),
      children: <Widget>[
        KitSettingsSlider(
          label: _t('Icon size', '图标大小'),
          value: settings.iconSize,
          min: DockSettings.minIconSize,
          max: DockSettings.maxIconSize,
          step: DockSettings.iconSizeStep,
          commitOnRelease: false,
          text: (v) => '${v.round()} px',
          onChanged: controller.setIconSize,
        ),
        KitSettingsSegmentedRow<DockPosition>(
          label: _t('Position on screen', '屏幕位置'),
          value: settings.position,
          options: <KitSegmentOption<DockPosition>>[
            KitSegmentOption<DockPosition>(
              value: DockPosition.left,
              label: _t('Left', '左侧'),
            ),
            KitSegmentOption<DockPosition>(
              value: DockPosition.bottom,
              label: _t('Bottom', '底部'),
            ),
            if (includeTopEdge)
              KitSegmentOption<DockPosition>(
                value: DockPosition.top,
                label: _t('Top', '顶部'),
              ),
            KitSegmentOption<DockPosition>(
              value: DockPosition.right,
              label: _t('Right', '右侧'),
            ),
          ],
          onChanged: controller.setPosition,
        ),
        KitSettingsSegmentedRow<DockVisibilityMode>(
          label: _t('Visibility', '显示方式'),
          value: settings.visibility,
          options: <KitSegmentOption<DockVisibilityMode>>[
            KitSegmentOption<DockVisibilityMode>(
              value: DockVisibilityMode.always,
              label: _t('Always', '常驻'),
            ),
            KitSegmentOption<DockVisibilityMode>(
              value: DockVisibilityMode.smart,
              label: _t('Smart hide', '智能隐藏'),
            ),
            KitSegmentOption<DockVisibilityMode>(
              value: DockVisibilityMode.persistent,
              label: _t('Auto-hide', '自动隐藏'),
            ),
          ],
          onChanged: controller.setVisibility,
        ),
        KitSettingsToggle(
          label: _t('Hover magnification', '悬停放大'),
          value: settings.magnification,
          onChanged: (v) => controller.setMagnification(magnification: v),
        ),
        if (settings.magnification)
          KitSettingsSlider(
            label: _t('Magnification amount', '放大强度'),
            value: settings.magnificationAmount,
            min: DockSettings.minMagnificationAmount,
            max: DockSettings.maxMagnificationAmount,
            step: DockSettings.magnificationAmountStep,
            commitOnRelease: false,
            text: (v) => v == 0 ? _t('Off', '关闭') : '${(v * 100).round()}%',
            onChanged: controller.setMagnificationAmount,
          ),
        KitSettingsToggle(
          label: _t('Show minimized window thumbnails', '显示最小化窗口缩略图'),
          note: _t(
            'Keep live aspect-ratio thumbnails of minimized windows beside the Trash.',
            '在废纸篓左侧保留最小化窗口的实时缩略图。',
          ),
          value: settings.showMinimizedWindows,
          onChanged: (v) => controller.setShowMinimizedWindows(show: v),
        ),
      ],
    );
  }
}
