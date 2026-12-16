import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart' show kitDockLauncherAction;
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../launcher/launchpad_model.dart';
import '../launcher/launchpad_prefs.dart';

/// Dedicated settings section for the classic macOS 15 full-screen Launchpad
/// (`omni.launchpad`): grid dimensions, icon scale, label typography, matte
/// Gaussian wallpaper blur & scrim, contrast mode, hover magnification,
/// animations, scroll paging direction, layout lock, hidden apps, and reset.
class LaunchpadSettingsSection extends StatefulWidget {
  const LaunchpadSettingsSection({super.key});

  @override
  State<LaunchpadSettingsSection> createState() =>
      _LaunchpadSettingsSectionState();
}

class _LaunchpadSettingsSectionState extends State<LaunchpadSettingsSection> {
  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    shellLaunchpadPrefs.ensureLoaded();
    shellLaunchpadLayout.ensureLoaded();
    shellLaunchpadPrefs.addListener(_onChanged);
    shellLaunchpadLayout.addListener(_onChanged);
  }

  @override
  void dispose() {
    shellLaunchpadPrefs.removeListener(_onChanged);
    shellLaunchpadLayout.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final prefs = shellLaunchpadPrefs;
    final hiddenIds = shellLaunchpadLayout.hiddenAppIds.toList()..sort();

    return KitSettingsSection(
      title: zh ? '经典全屏 Launchpad（启动台）' : 'Classic Full-Screen Launchpad',
      note: zh
          ? '1:1 还原经典 macOS 启动台（非液态玻璃磨砂），支持拖拽重排、贴边跨页、叠放建文件夹、拖出移回、右键菜单与键盘网格导航。'
          : 'Classic macOS Launchpad (matte wallpaper blur, not Liquid Glass) with live drag reorder, edge-flip paging, folders, context menus, and arrow-key navigation.',
      trailing: prefs.hasCustomizations
          ? KitSettingsButton(
              label: zh ? '恢复默认' : 'Reset Defaults',
              icon: Icons.restart_alt_rounded,
              onTap: () {
                KitHaptics.tick();
                prefs.resetAll();
              },
            )
          : null,
      children: <Widget>[
        ValueListenableBuilder<String>(
          valueListenable: kitDockLauncherAction,
          builder: (context, action, _) => KitSettingsSegmentedRow<String>(
            label: zh ? '程序坞「启动台」按钮打开' : 'Dock Launcher Button Opens',
            note: zh
                ? '默认打开经典全屏 Launchpad，也可随时切到 macOS 26 应用网格或系统启动台。'
                : 'Defaults to classic full-screen Launchpad; switch anytime to macOS 26 Apps Grid or host launcher.',
            expanded: true,
            value: action,
            onReset: action != 'launchpad'
                ? () => kitDockLauncherAction.value = 'launchpad'
                : null,
            options: <KitSegmentOption<String>>[
              KitSegmentOption<String>(
                value: 'launchpad',
                label: zh ? '经典启动台' : 'Launchpad',
              ),
              KitSegmentOption<String>(
                value: 'spotlight_apps',
                label: zh ? 'macOS 26 应用' : 'Apps Grid',
              ),
              KitSegmentOption<String>(
                value: 'system_launcher',
                label: zh ? '系统启动台' : 'System',
              ),
              const KitSegmentOption<String>(
                value: 'spotlight',
                label: 'Spotlight',
              ),
            ],
            onChanged: (v) => kitDockLauncherAction.value = v,
          ),
        ),
        KitSettingsSegmentedRow<int>(
          label: zh ? '每页列数' : 'Columns per Page',
          note: zh
              ? '原版 macOS 默认 7 列。'
              : 'Native macOS default is 7 columns.',
          value: prefs.columns,
          onReset: prefs.columns != 7 ? () => prefs.columns = 7 : null,
          options: const <KitSegmentOption<int>>[
            KitSegmentOption<int>(value: 5, label: '5'),
            KitSegmentOption<int>(value: 6, label: '6'),
            KitSegmentOption<int>(value: 7, label: '7'),
            KitSegmentOption<int>(value: 8, label: '8'),
            KitSegmentOption<int>(value: 9, label: '9'),
          ],
          onChanged: (v) => prefs.columns = v,
        ),
        KitSettingsSegmentedRow<int>(
          label: zh ? '每页行数' : 'Rows per Page',
          note: zh
              ? '原版 macOS 默认 5 行（7x5 = 每页 35 个应用）。'
              : 'Native macOS default is 5 rows (7x5 = 35 items per page).',
          value: prefs.rows,
          onReset: prefs.rows != 5 ? () => prefs.rows = 5 : null,
          options: const <KitSegmentOption<int>>[
            KitSegmentOption<int>(value: 3, label: '3'),
            KitSegmentOption<int>(value: 4, label: '4'),
            KitSegmentOption<int>(value: 5, label: '5'),
            KitSegmentOption<int>(value: 6, label: '6'),
            KitSegmentOption<int>(value: 7, label: '7'),
          ],
          onChanged: (v) => prefs.rows = v,
        ),
        KitSettingsSlider(
          label: zh ? '图标缩放比例' : 'Icon Size Scale',
          text: (v) => '${(v * 100).round()}%',
          value: prefs.iconScale,
          min: 0.75,
          max: 1.35,
          step: 0.05,
          onReset: (prefs.iconScale - 1.0).abs() > 0.001
              ? () => prefs.iconScale = 1.0
              : null,
          onChanged: (v) => prefs.iconScale = v,
        ),
        KitSettingsToggle(
          label: zh ? '显示图标下方应用名称' : 'Show App Labels',
          value: prefs.showLabels,
          onReset: !prefs.showLabels ? () => prefs.showLabels = true : null,
          onChanged: (v) => prefs.showLabels = v,
        ),
        if (prefs.showLabels)
          KitSettingsSlider(
            label: zh ? '应用名称字号' : 'Label Font Size',
            text: (v) => '${v.round()} pt',
            value: prefs.labelFontSize,
            min: 11,
            max: 16,
            step: 1,
            onReset: (prefs.labelFontSize - 13.0).abs() > 0.01
                ? () => prefs.labelFontSize = 13.0
                : null,
            onChanged: (v) => prefs.labelFontSize = v,
          ),
        KitSettingsSlider(
          label: zh ? '背景高斯模糊强度' : 'Wallpaper Blur Strength',
          note: zh
              ? '经典 macOS 全屏壁纸模糊（非液态玻璃折射）；调至 0 关闭模糊。'
              : 'Classic full-screen Gaussian blur (not Liquid Glass); set 0 to disable.',
          text: (v) => v.round().toString(),
          value: prefs.blurSigma,
          min: 0,
          max: 50,
          step: 2,
          onReset: (prefs.blurSigma - 34.0).abs() > 0.1
              ? () => prefs.blurSigma = 34.0
              : null,
          onChanged: (v) => prefs.blurSigma = v,
        ),
        KitSettingsSlider(
          label: zh ? '背景遮罩浓度' : 'Backdrop Scrim Opacity',
          text: (v) => '${(v * 100).round()}%',
          value: prefs.scrimOpacity,
          min: 0.08,
          max: 0.65,
          step: 0.03,
          onReset: (prefs.scrimOpacity - 0.34).abs() > 0.005
              ? () => prefs.scrimOpacity = 0.34
              : null,
          onChanged: (v) => prefs.scrimOpacity = v,
        ),
        KitSettingsSegmentedRow<LaunchpadContrastMode>(
          label: zh ? '文字对比度样式' : 'Label Contrast',
          value: prefs.contrastMode,
          onReset: prefs.contrastMode != LaunchpadContrastMode.auto
              ? () => prefs.contrastMode = LaunchpadContrastMode.auto
              : null,
          options: <KitSegmentOption<LaunchpadContrastMode>>[
            KitSegmentOption<LaunchpadContrastMode>(
              value: LaunchpadContrastMode.auto,
              label: zh ? '自动' : 'Auto',
            ),
            KitSegmentOption<LaunchpadContrastMode>(
              value: LaunchpadContrastMode.lightText,
              label: zh ? '浅色文字' : 'Light Text',
            ),
            KitSegmentOption<LaunchpadContrastMode>(
              value: LaunchpadContrastMode.darkText,
              label: zh ? '深色文字' : 'Dark Text',
            ),
          ],
          onChanged: (v) => prefs.contrastMode = v,
        ),
        KitSettingsToggle(
          label: zh ? '悬停微放大反馈' : 'Hover Magnification',
          value: prefs.hoverMagnification,
          onReset: !prefs.hoverMagnification
              ? () => prefs.hoverMagnification = true
              : null,
          onChanged: (v) => prefs.hoverMagnification = v,
        ),
        KitSettingsToggle(
          label: zh ? '启用缩放与落位动画' : 'Enable Motion & Animations',
          value: prefs.animationsEnabled,
          onReset: !prefs.animationsEnabled
              ? () => prefs.animationsEnabled = true
              : null,
          onChanged: (v) => prefs.animationsEnabled = v,
        ),
        KitSettingsToggle(
          label: zh ? '自然滚轮翻页方向' : 'Natural Scroll Paging',
          value: prefs.naturalScrollPaging,
          onReset: !prefs.naturalScrollPaging
              ? () => prefs.naturalScrollPaging = true
              : null,
          onChanged: (v) => prefs.naturalScrollPaging = v,
        ),
        KitSettingsToggle(
          label: zh ? '锁定图标排布（防误拖）' : 'Lock Icon Layout',
          value: prefs.lockLayout,
          onReset: prefs.lockLayout ? () => prefs.lockLayout = false : null,
          onChanged: (v) => prefs.lockLayout = v,
        ),
        if (hiddenIds.isNotEmpty) _buildHiddenAppsBlock(context, p, hiddenIds, zh),
        KitSettingsRow(
          label: zh ? '重置 Launchpad 排布与文件夹' : 'Reset Launchpad Layout',
          note: zh
              ? '可一键恢复默认智能分类文件夹（其他、开发工具、创意与影音等），或恢复无文件夹平铺 A-Z 排布。'
              : 'Restore macOS smart default folders or reset to a flat alphabetical grid.',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              KitSettingsButton(
                label: zh ? '默认文件夹' : 'Default Folders',
                icon: Icons.folder_copy_rounded,
                onTap: () {
                  KitHaptics.tick();
                  shellLaunchpadLayout.resetLayout();
                },
              ),
              const SizedBox(width: 8),
              KitSettingsButton(
                label: zh ? '平铺 A-Z' : 'Flat A-Z',
                icon: Icons.restart_alt_rounded,
                onTap: () {
                  KitHaptics.tick();
                  shellLaunchpadLayout.resetLayout(flatAlphabetical: true);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHiddenAppsBlock(
    BuildContext context,
    KitSettingsThemePalette p,
    List<String> hiddenIds,
    bool zh,
  ) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        14,
        p.rowVerticalPadding,
        14,
        p.rowVerticalPadding,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  zh
                      ? '已隐藏的应用（${hiddenIds.length}）'
                      : 'Hidden Applications (${hiddenIds.length})',
                  style: KitSettingsType.rowLabel(context, color: p.textPrimary),
                ),
              ),
              KitSettingsButton(
                label: zh ? '全部恢复' : 'Unhide All',
                onTap: () {
                  KitHaptics.tick();
                  shellLaunchpadLayout.unhideAll();
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final id in hiddenIds)
                GestureDetector(
                  onTap: () {
                    KitHaptics.tick();
                    shellLaunchpadLayout.unhideApp(id);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: p.cardElevatedBg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: p.hairline, width: 0.8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          id.replaceFirst(RegExp(r'\.desktop$'), ''),
                          style: KitSettingsType.caption(
                            context,
                            color: p.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.close_rounded,
                          size: 13,
                          color: p.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
