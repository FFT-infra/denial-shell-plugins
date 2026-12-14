import 'dart:async';

import 'package:denial_design/kit_controls.dart' show KitSegmentOption;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_stage_manager_prefs.dart';
import 'package:flutter/widgets.dart';

import '../surface/stage_manager_overlay.dart'
    show setStageManagerMasterEnabled;

/// Settings tab for built-in macOS Stage Manager (`台前调度`), exposing full
/// switches (source, auto-hide, side, 3D tilt, card size, wallpaper link, and
/// multi-app group reset).
class ShellStageManagerTab extends StatefulWidget {
  const ShellStageManagerTab({super.key});

  @override
  State<ShellStageManagerTab> createState() => _ShellStageManagerTabState();
}

class _ShellStageManagerTabState extends State<ShellStageManagerTab> {
  @override
  void initState() {
    super.initState();
    kitStageManagerEnabled.addListener(_changed);
    kitStageManagerSource.addListener(_changed);
    kitStageManagerAutoHide.addListener(_changed);
    kitStageManagerAutoSwap.addListener(_changed);
    kitStageManagerSide.addListener(_changed);
    kitStageManagerPerspective3d.addListener(_changed);
    kitStageManagerCardSize.addListener(_changed);
    kitStageManagerWallpaperRevealLink.addListener(_changed);
    kitStageManagerCustomGroups.addListener(_changed);
  }

  @override
  void dispose() {
    kitStageManagerEnabled.removeListener(_changed);
    kitStageManagerSource.removeListener(_changed);
    kitStageManagerAutoHide.removeListener(_changed);
    kitStageManagerAutoSwap.removeListener(_changed);
    kitStageManagerSide.removeListener(_changed);
    kitStageManagerPerspective3d.removeListener(_changed);
    kitStageManagerCardSize.removeListener(_changed);
    kitStageManagerWallpaperRevealLink.removeListener(_changed);
    kitStageManagerCustomGroups.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final enabled = kitStageManagerEnabled.value;
    final source = kitStageManagerSource.value;
    final customCount = kitStageManagerCustomGroups.value.values.toSet().length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitSettingsSection(
          title: zh ? '台前调度' : 'Stage Manager',
          note: zh
              ? '默认关闭（零空闲开销）。开启内置 macOS 台前调度时会自动关闭旧的外部 denial_stage，避免屏幕出现双侧栏。'
              : 'Off by default with zero idle overhead. Enabling built-in Stage Manager automatically disables external denial_stage.',
          children: <Widget>[
            KitSettingsToggle(
              label: zh ? '启用台前调度' : 'Enable Stage Manager',
              note: zh
                  ? '也可在控制中心磁贴或快捷键 denial_shell.stage_manager.toggle 中随时切换。'
                  : 'Also toggleable via Control Center or shortcut denial_shell.stage_manager.toggle.',
              value: enabled && source != StageManagerSourceMode.off,
              onChanged: (v) => unawaited(setStageManagerMasterEnabled(v)),
            ),
            KitSettingsSegmentedRow<String>(
              label: zh ? '启用来源' : 'Implementation',
              expanded: true,
              value: source,
              options: <KitSegmentOption<String>>[
                KitSegmentOption<String>(
                  value: StageManagerSourceMode.builtin,
                  label: zh ? '内置 macOS' : 'Built-in',
                ),
                KitSegmentOption<String>(
                  value: StageManagerSourceMode.external,
                  label: zh ? '外部 denial_stage' : 'External',
                ),
                KitSegmentOption<String>(
                  value: StageManagerSourceMode.off,
                  label: zh ? '关闭' : 'Off',
                ),
              ],
              onChanged: (val) {
                setKitStageManagerSource(val);
                if (val == StageManagerSourceMode.builtin && enabled) {
                  unawaited(setStageManagerMasterEnabled(true));
                }
              },
            ),
          ],
        ),
        if (source == StageManagerSourceMode.builtin) ...<Widget>[
          KitSettingsSection(
            title: zh ? '外观与布局' : 'Appearance & Layout',
            note: zh
                ? '按住 Shift 点击侧栏卡片或拖到屏幕中央可合并多应用工作组。注意：「始终显示」模式下侧栏浮在窗口层之上，不会挤压最大化窗口工作区。'
                : 'Hold Shift and click a pile, or drag it toward screen center, to merge multiple apps. Note: Always-show floats above maximized windows without reserving compositor struts.',
            children: <Widget>[
              KitSettingsToggle(
                label: zh ? '自动单舞台聚焦' : 'Auto-Swap Single Stage on Focus',
                note: zh
                    ? '通过程序坞、Spotlight 或 Alt+Tab 切换到新应用时，自动将上一个工作舞台收进侧栏。'
                    : 'Automatically parks the previous stage into the sidebar when focusing another app via Dock, Spotlight, or Alt+Tab.',
                value: kitStageManagerAutoSwap.value,
                onChanged: setKitStageManagerAutoSwap,
              ),
              KitSettingsSegmentedRow<bool>(
                label: zh ? '最近使用的应用程序' : 'Recent Applications',
                expanded: true,
                value: kitStageManagerAutoHide.value,
                options: <KitSegmentOption<bool>>[
                  KitSegmentOption<bool>(
                    value: true,
                    label: zh ? '窗口遮挡时自动隐藏' : 'Auto-hide when covered',
                  ),
                  KitSegmentOption<bool>(
                    value: false,
                    label: zh ? '始终显示' : 'Always show',
                  ),
                ],
                onChanged: setKitStageManagerAutoHide,
              ),
              KitSettingsSegmentedRow<String>(
                label: zh ? '显示位置' : 'Sidebar Position',
                expanded: true,
                value: kitStageManagerSide.value,
                options: <KitSegmentOption<String>>[
                  KitSegmentOption<String>(
                    value: StageManagerSide.left,
                    label: zh ? '屏幕左侧' : 'Left Edge',
                  ),
                  KitSegmentOption<String>(
                    value: StageManagerSide.right,
                    label: zh ? '屏幕右侧' : 'Right Edge',
                  ),
                ],
                onChanged: setKitStageManagerSide,
              ),
              KitSettingsToggle(
                label: zh ? '3D 透视倾斜叠牌' : '3D Perspective Tilt',
                note: zh
                    ? '开启后侧栏卡片向屏幕中心微倾 22°，悬停时平滑回正并按钟形曲线放大。'
                    : 'Tilts sidebar piles 22 degrees toward center and flattens smoothly on hover.',
                value: kitStageManagerPerspective3d.value,
                onChanged: setKitStageManagerPerspective3d,
              ),
              KitSettingsSegmentedRow<String>(
                label: zh ? '缩略图卡片尺寸' : 'Pile Card Size',
                expanded: true,
                value: kitStageManagerCardSize.value,
                options: <KitSegmentOption<String>>[
                  KitSegmentOption<String>(
                    value: StageManagerCardSizeMode.compact,
                    label: zh ? '紧凑' : 'Compact',
                  ),
                  KitSegmentOption<String>(
                    value: StageManagerCardSizeMode.standard,
                    label: zh ? '标准' : 'Standard',
                  ),
                  KitSegmentOption<String>(
                    value: StageManagerCardSizeMode.large,
                    label: zh ? '宽大' : 'Large',
                  ),
                ],
                onChanged: setKitStageManagerCardSize,
              ),
              KitSettingsToggle(
                label: zh ? '点按壁纸显示桌面联动' : 'Click Wallpaper to Park Stage',
                note: zh
                    ? '开启台前调度时点击空白壁纸只收起当前主舞台窗口，左侧叠牌仍保持可点选切回。'
                    : 'Clicking empty wallpaper parks the active stage while keeping sidebar piles accessible.',
                value: kitStageManagerWallpaperRevealLink.value,
                onChanged: setKitStageManagerWallpaperRevealLink,
              ),
              if (customCount > 0)
                KitSettingsActionRow(
                  label: zh
                      ? '已合并的多应用工作组 ($customCount)'
                      : 'Merged Workspace Groups ($customCount)',
                  trailingText: zh ? '全部拆分重置' : 'Reset Groups',
                  danger: true,
                  onTap: () =>
                      setKitStageManagerCustomGroups(const <String, String>{}),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
