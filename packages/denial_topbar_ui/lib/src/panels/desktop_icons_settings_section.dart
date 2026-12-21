/// Settings tab for configuring multi-preset Desktop File Icons inside
/// Hub 5 (`shell.displays_windows`).
library;

import 'package:denial_design/kit_controls.dart' show KitSegmentOption;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_module_engine/desktop_icons_spec.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_services/desktop_files_service.dart'
    show shellDesktopFilesService;
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../desktop/desktop_icons_prefs.dart';

/// Settings pane for Desktop File Icons (preset defaults + overrides).
class ShellDesktopIconsTab extends StatefulWidget {
  const ShellDesktopIconsTab({super.key});

  @override
  State<ShellDesktopIconsTab> createState() => _ShellDesktopIconsTabState();
}

class _ShellDesktopIconsTabState extends State<ShellDesktopIconsTab> {
  @override
  void initState() {
    super.initState();
    kitDesktopIconsRevision.addListener(_refresh);
    kitPreset.addListener(_refresh);
  }

  @override
  void dispose() {
    kitDesktopIconsRevision.removeListener(_refresh);
    kitPreset.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final presetId = kitPreset.value;
    final enabled = effectiveDesktopIconsEnabled(presetId);
    final flow = effectiveDesktopIconsFlow(presetId);
    final size = effectiveDesktopIconsSize(presetId);
    final dimensions = effectiveDesktopIconDimensions(presetId);
    final gap = effectiveDesktopGridGap(presetId);
    final autoArrange = effectiveDesktopIconsAutoArrange(presetId);
    final snapToGrid = effectiveDesktopIconsSnapToGrid(presetId);
    final useStacks = effectiveDesktopIconsUseStacks(presetId);
    final stackGroupBy = kitDesktopIconsStackGroupBy.value;
    final showHome = effectiveDesktopIconsShowHome(presetId);
    final showTrash = effectiveDesktopIconsShowTrash(presetId);
    final showVolumes = effectiveDesktopIconsShowVolumes(presetId);

    return KitSettingsAnchor(
      anchorId: 'desktop_icons.section',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
        KitSettingsSection(
          title: zh ? '桌面文件图标' : 'Desktop File Icons',
          note: zh
              ? '目录: ${shellDesktopFilesService.desktopDir} (窗口遮挡时自动让位，绝不抢夺应用点击或键盘焦点)'
              : 'Directory: ${shellDesktopFilesService.desktopDir} (automatically yields to visible windows with zero click or keyboard stealing)',
          children: <Widget>[
            KitSettingsToggle(
              label: zh ? '显示桌面图标' : 'Show Desktop Icons',
              value: enabled,
              onChanged: (v) => setKitDesktopIconsEnabled(v),
            ),
            KitSettingsSegmentedRow<DesktopIconsFlow>(
              label: zh ? '排列起始方向' : 'Alignment Origin',
              value: flow,
              options: <KitSegmentOption<DesktopIconsFlow>>[
                KitSegmentOption<DesktopIconsFlow>(
                  value: DesktopIconsFlow.topRightVertical,
                  label: zh ? '右上竖排 (macOS)' : 'Top-Right (macOS)',
                ),
                KitSegmentOption<DesktopIconsFlow>(
                  value: DesktopIconsFlow.topLeftVertical,
                  label: zh ? '左上竖排 (Win / Linux)' : 'Top-Left (Win / Linux)',
                ),
              ],
              onChanged: (v) => setKitDesktopIconsFlow(v),
            ),
            KitSettingsSegmentedRow<DesktopIconsSizePreset>(
              label: zh ? '图标尺寸预设' : 'Icon Size Preset',
              value: size,
              options: <KitSegmentOption<DesktopIconsSizePreset>>[
                KitSegmentOption<DesktopIconsSizePreset>(
                  value: DesktopIconsSizePreset.small,
                  label: zh ? '小' : 'Small',
                ),
                KitSegmentOption<DesktopIconsSizePreset>(
                  value: DesktopIconsSizePreset.medium,
                  label: zh ? '中' : 'Medium',
                ),
                KitSegmentOption<DesktopIconsSizePreset>(
                  value: DesktopIconsSizePreset.large,
                  label: zh ? '大' : 'Large',
                ),
                KitSegmentOption<DesktopIconsSizePreset>(
                  value: DesktopIconsSizePreset.extraLarge,
                  label: zh ? '超大' : 'XL',
                ),
              ],
              onChanged: (v) => setKitDesktopIconsSize(v),
            ),
            KitSettingsSlider(
              label: zh ? '图标大小 (无级缩放)' : 'Icon Size (Continuous)',
              value: dimensions.iconSize,
              min: 32,
              max: 96,
              step: 2,
              commitOnRelease: false,
              text: (v) => '${v.round()} pt',
              onChanged: (v) => setKitDesktopIconsCustomSize(v),
              onReset: kitDesktopIconsCustomSize.value != null
                  ? () => setKitDesktopIconsCustomSize(null)
                  : null,
            ),
            KitSettingsSlider(
              label: zh ? '网格间距' : 'Grid Spacing',
              value: gap.gapX,
              min: 4,
              max: 36,
              step: 2,
              commitOnRelease: false,
              text: (v) => '${v.round()} px',
              onChanged: (v) => setKitDesktopIconsCustomGridGap(v),
              onReset: kitDesktopIconsCustomGridGap.value != null
                  ? () => setKitDesktopIconsCustomGridGap(null)
                  : null,
            ),
            KitSettingsSlider(
              label: zh ? '文字大小' : 'Text Size',
              value: dimensions.fontSize,
              min: 10,
              max: 16,
              step: 0.5,
              commitOnRelease: false,
              text: (v) => '${v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1)} pt',
              onChanged: (v) => setKitDesktopIconsCustomFontSize(v),
              onReset: kitDesktopIconsCustomFontSize.value != null
                  ? () => setKitDesktopIconsCustomFontSize(null)
                  : null,
            ),
            KitSettingsSegmentedRow<DesktopLabelPosition>(
              label: zh ? '标签位置' : 'Label Position',
              value: kitDesktopIconsLabelPosition.value,
              options: <KitSegmentOption<DesktopLabelPosition>>[
                KitSegmentOption<DesktopLabelPosition>(
                  value: DesktopLabelPosition.bottom,
                  label: zh ? '底部' : 'Bottom',
                ),
                KitSegmentOption<DesktopLabelPosition>(
                  value: DesktopLabelPosition.right,
                  label: zh ? '右侧' : 'Right',
                ),
              ],
              onChanged: setKitDesktopIconsLabelPosition,
            ),
            KitSettingsToggle(
              label: zh ? '显示项目简介 (大小 / 项数)' : 'Show Item Info (Size / Count)',
              value: kitDesktopIconsShowItemInfo.value,
              onChanged: setKitDesktopIconsShowItemInfo,
            ),
            KitSettingsSegmentedRow<DesktopIconsSortBy>(
              label: zh ? '排序方式' : 'Sort By',
              value: kitDesktopIconsSortBy.value,
              options: <KitSegmentOption<DesktopIconsSortBy>>[
                KitSegmentOption<DesktopIconsSortBy>(
                  value: DesktopIconsSortBy.name,
                  label: zh ? '名称' : 'Name',
                ),
                KitSegmentOption<DesktopIconsSortBy>(
                  value: DesktopIconsSortBy.kind,
                  label: zh ? '类型' : 'Kind',
                ),
                KitSegmentOption<DesktopIconsSortBy>(
                  value: DesktopIconsSortBy.modified,
                  label: zh ? '修改日期' : 'Modified',
                ),
                KitSegmentOption<DesktopIconsSortBy>(
                  value: DesktopIconsSortBy.size,
                  label: zh ? '大小' : 'Size',
                ),
              ],
              onChanged: (v) => setKitDesktopIconsSort(v),
            ),
          ],
        ),
        _buildArrangementSection(
          zh: zh,
          useStacks: useStacks,
          stackGroupBy: stackGroupBy,
          snapToGrid: snapToGrid,
          autoArrange: autoArrange,
        ),
        KitSettingsSection(
          title: zh ? '系统图标' : 'System Icons',
          children: <Widget>[
            KitSettingsToggle(
              label: zh ? '显示主目录 (Home)' : 'Show Home Folder',
              value: showHome,
              onChanged: (v) => setKitDesktopIconsShowHome(v),
            ),
            KitSettingsToggle(
              label: zh ? '显示废纸篓 / 回收站' : 'Show Trash / Recycle Bin',
              value: showTrash,
              onChanged: (v) => setKitDesktopIconsShowTrash(v),
            ),
            KitSettingsToggle(
              label: zh ? '显示外部存储卷 (U 盘 / 移动硬盘)' : 'Show External Volumes',
              value: showVolumes,
              onChanged: (v) => setKitDesktopIconsShowVolumes(v),
            ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '右键菜单内容' : 'Context Menu Items',
          note: zh
              ? '自定义桌面与文件右键菜单的可选项目（打开、移到废纸篓、重新命名与复制始终保留）'
              : 'Customize optional desktop and file context-menu entries (Open, Trash, Rename, and Copy are always kept)',
          children: <Widget>[
            KitSettingsSegmentedRow<DesktopMenuProfile>(
              label: zh ? '菜单风格预设' : 'Menu Preset',
              value: currentDesktopMenuProfile(),
              options: <KitSegmentOption<DesktopMenuProfile>>[
                KitSegmentOption<DesktopMenuProfile>(
                  value: DesktopMenuProfile.full,
                  label: zh ? '丰富模式' : 'Full',
                ),
                KitSegmentOption<DesktopMenuProfile>(
                  value: DesktopMenuProfile.macMinimal,
                  label: zh ? 'macOS 精简' : 'macOS Minimal',
                ),
                if (currentDesktopMenuProfile() == DesktopMenuProfile.custom)
                  KitSegmentOption<DesktopMenuProfile>(
                    value: DesktopMenuProfile.custom,
                    label: zh ? '自定义' : 'Custom',
                  ),
              ],
              onChanged: (v) => applyDesktopMenuProfile(v),
            ),
            for (final option in DesktopMenuOption.values)
              KitSettingsToggle(
                label: option.label(zh: zh),
                value: isDesktopMenuItemEnabled(option),
                onChanged: (v) => setDesktopMenuItemEnabled(option, v),
              ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '重置' : 'Reset',
          children: <Widget>[
            KitSettingsActionRow(
              label: zh ? '恢复当前预设默认样式与布局' : 'Restore Preset Defaults & Layout',
              trailingText: zh ? '恢复默认' : 'Reset',
              icon: Icons.restore_rounded,
              onTap: () =>
                  resetKitDesktopIconsToPresetDefaults(clearPositions: true),
            ),
          ],
        ),
      ],
      ),
    );
  }

  Widget _buildArrangementSection({
    required bool zh,
    required bool useStacks,
    required DesktopStackGroupBy stackGroupBy,
    required bool snapToGrid,
    required bool autoArrange,
  }) {
    return KitSettingsSection(
      title: zh ? '分组与排列行为' : 'Arrangement & Grouping',
      children: <Widget>[
        KitSettingsToggle(
          label: zh ? '使用叠放' : 'Use Stacks',
          value: useStacks,
          onChanged: (v) => setKitDesktopIconsUseStacks(v),
        ),
        if (useStacks)
          KitSettingsSegmentedRow<DesktopStackGroupBy>(
            label: zh ? '叠放分组方式' : 'Group Stacks By',
            value: stackGroupBy,
            options: <KitSegmentOption<DesktopStackGroupBy>>[
              KitSegmentOption<DesktopStackGroupBy>(
                value: DesktopStackGroupBy.kind,
                label: zh ? '种类' : 'Kind',
              ),
              KitSegmentOption<DesktopStackGroupBy>(
                value: DesktopStackGroupBy.modified,
                label: zh ? '修改日期' : 'Date',
              ),
              KitSegmentOption<DesktopStackGroupBy>(
                value: DesktopStackGroupBy.tag,
                label: zh ? '标签' : 'Tags',
              ),
            ],
            onChanged: setKitDesktopIconsStackGroupBy,
          ),
        KitSettingsToggle(
          label: zh
              ? '对齐网格 (关闭可桌面任意位置自由摆放)'
              : 'Snap to Grid (Off = Freeform Placement)',
          value: snapToGrid,
          onChanged: (v) => setKitDesktopIconsSnapToGrid(v),
        ),
        KitSettingsToggle(
          label: zh ? '自动排列图标' : 'Auto Arrange Icons',
          value: autoArrange,
          onChanged: (v) => setKitDesktopIconsAutoArrange(v),
        ),
        KitSettingsToggle(
          label: zh ? '仅在主显示器显示' : 'Primary Display Only',
          value: kitDesktopIconsPrimaryOutputOnly.value,
          onChanged: (v) => setKitDesktopIconsPrimaryOutputOnly(v),
        ),
        KitSettingsToggle(
          label: zh ? '显示隐藏文件 (.开头)' : 'Show Hidden Files',
          value: kitDesktopIconsShowHidden.value,
          onChanged: (v) => setKitDesktopIconsShowHidden(v),
        ),
        KitSettingsToggle(
          label: zh ? '悬停文件夹自动打开' : 'Spring-Loaded Folders',
          note: zh
              ? '拖拽文件悬停在桌面文件夹上时闪烁并打开文件管理器，松手可继续投入子目录；悬停时按空格可立即打开'
              : 'Blinks and opens a desktop folder when hovering a dragged item so you can drop inside it; press Space to open immediately',
          value: kitDesktopIconsSpringLoadFolders.value,
          onChanged: setKitDesktopIconsSpringLoadFolders,
        ),
        if (kitDesktopIconsSpringLoadFolders.value)
          KitSettingsSlider(
            label: zh ? '自动打开延迟' : 'Spring-Loading Delay',
            value: kitDesktopIconsSpringLoadDelayMs.value.toDouble(),
            min: DesktopSpringLoadSchedule.minDelayMs.toDouble(),
            max: DesktopSpringLoadSchedule.maxDelayMs.toDouble(),
            step: 100,
            commitOnRelease: false,
            text: (v) => zh
                ? '${(v / 1000.0).toStringAsFixed(1)} 秒'
                : '${(v / 1000.0).toStringAsFixed(1)} s',
            onChanged: (v) => setKitDesktopIconsSpringLoadDelayMs(v.round()),
            onReset:
                kitDesktopIconsSpringLoadDelayMs.value !=
                    DesktopSpringLoadSchedule.defaultDelayMs
                ? () => setKitDesktopIconsSpringLoadDelayMs(
                    DesktopSpringLoadSchedule.defaultDelayMs,
                  )
                : null,
          ),
      ],
    );
  }
}
