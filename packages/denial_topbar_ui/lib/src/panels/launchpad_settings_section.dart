import 'dart:async';

import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart' show kitDockLauncherAction;
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';

import '../launcher/launchpad_model.dart';
import '../launcher/launchpad_prefs.dart';
import '../launcher/launchpad_render_cache.dart'
    show LaunchpadFolderBitmapCache, launchpadKnownAppNames;

/// Dedicated settings section for Launchpad (`omni.launchpad`): display mode
/// (fullscreen / 4:3 windowed glass card), grid presets and spacing, icon &
/// label sizing, backdrop style & blur, Liquid Glass folders, folder
/// quick-launch, merge zone sensitivity, hover magnification, animations,
/// last-page memory, layout lock, hidden apps, and reset.
class LaunchpadSettingsSection extends StatefulWidget {
  const LaunchpadSettingsSection({super.key});

  @override
  State<LaunchpadSettingsSection> createState() =>
      _LaunchpadSettingsSectionState();
}

class _LaunchpadSettingsSectionState extends State<LaunchpadSettingsSection> {
  String? _backupNotice;

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _exportLayoutToClipboard(bool zh) async {
    KitHaptics.tick();
    await Clipboard.setData(
      ClipboardData(text: shellLaunchpadLayout.exportLayoutJson()),
    );
    if (!mounted) return;
    setState(() {
      _backupNotice = zh
          ? '已将当前启动台布局 JSON 复制到剪贴板。'
          : 'Copied Launchpad layout JSON to clipboard.';
    });
  }

  Future<void> _importLayoutFromClipboard(bool zh) async {
    KitHaptics.tick();
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final raw = data?.text ?? '';
    final ok = raw.trim().isNotEmpty && shellLaunchpadLayout.importLayoutJson(raw);
    if (ok) LaunchpadFolderBitmapCache.clear();
    if (!mounted) return;
    setState(() {
      _backupNotice = ok
          ? (zh ? '已成功从剪贴板恢复启动台布局。' : 'Restored Launchpad layout from clipboard.')
          : (zh
                ? '剪贴板内容不是有效的启动台布局 JSON。'
                : 'Clipboard does not contain valid Launchpad layout JSON.');
    });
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

    return KitSettingsAnchor(
      anchorId: 'launchpad.section',
      child: KitSettingsSection(
        title: zh ? '启动台 (Launchpad)' : 'Launchpad',
        note: zh
            ? '支持全屏磨砂与 4:3 悬浮玻璃窗口两种模式，内置 120fps 顺滑翻页、150ms 防误触拖拽避让、液态玻璃文件夹、右键快速启动与拼音搜索。'
            : 'Full-screen or 4:3 floating glass Launchpad with 120fps spring paging, debounced drag parting, Liquid Glass folders, quick-launch menus, and search.',
        trailing: prefs.hasCustomizations
            ? KitSettingsButton(
                label: zh ? '恢复默认' : 'Reset Defaults',
                icon: Icons.restart_alt_rounded,
                onTap: () {
                  KitHaptics.tick();
                  LaunchpadFolderBitmapCache.clear();
                  prefs.resetAll();
                },
              )
            : null,
        children: <Widget>[
          ..._buildPresentationControls(prefs, zh),
          ..._buildGridAndVisualControls(prefs, zh),
          ..._buildInteractionControls(prefs, zh),
          if (hiddenIds.isNotEmpty)
            _buildHiddenAppsBlock(context, p, hiddenIds, zh),
          _buildBackupRow(zh),
          _buildResetRow(zh),
        ],
      ),
    );
  }

  List<Widget> _buildPresentationControls(
    LaunchpadPrefsStore prefs,
    bool zh,
  ) => <Widget>[
    ValueListenableBuilder<String>(
      valueListenable: kitDockLauncherAction,
      builder: (context, action, _) => KitSettingsSegmentedRow<String>(
        label: zh ? '程序坞「启动台」按钮打开' : 'Dock Launcher Button Opens',
        note: zh
            ? '默认打开启动台，也可随时切到 macOS 26 应用网格或系统启动台。'
            : 'Defaults to Launchpad; switch anytime to Apps Grid or host launcher.',
        expanded: true,
        value: action,
        onReset: action != 'launchpad'
            ? () => kitDockLauncherAction.value = 'launchpad'
            : null,
        options: <KitSegmentOption<String>>[
          KitSegmentOption<String>(
            value: 'launchpad',
            label: zh ? '启动台' : 'Launchpad',
          ),
          KitSegmentOption<String>(
            value: 'spotlight_apps',
            label: zh ? '应用网格' : 'Apps Grid',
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
    KitSettingsSegmentedRow<LaunchpadDisplayMode>(
      label: zh ? '显示形态' : 'Presentation Mode',
      note: zh
          ? '全屏模式铺满当前显示器壁纸，窗口模式以 4:3 圆角玻璃卡片居中悬浮；两种模式分别独立保存网格行列、间距与图标缩放。'
          : 'Full-screen fills the display over blurred wallpaper; Windowed floats a 4:3 glass card. Each mode remembers its own grid, spacing, and icon scale.',
      value: prefs.displayMode,
      onReset: prefs.displayMode != LaunchpadDisplayMode.fullscreen
          ? () => prefs.displayMode = LaunchpadDisplayMode.fullscreen
          : null,
      options: <KitSegmentOption<LaunchpadDisplayMode>>[
        KitSegmentOption<LaunchpadDisplayMode>(
          value: LaunchpadDisplayMode.fullscreen,
          label: zh ? '全屏' : 'Full-Screen',
        ),
        KitSegmentOption<LaunchpadDisplayMode>(
          value: LaunchpadDisplayMode.windowed,
          label: zh ? '4:3 窗口' : '4:3 Windowed',
        ),
      ],
      onChanged: (v) => prefs.displayMode = v,
    ),
    if (!prefs.isWindowed) ...<Widget>[
      KitSettingsToggle(
        label: zh ? '全屏时显示程序坞 (Dock)' : 'Show Dock in Full-Screen',
        note: zh
            ? '关闭时全屏启动台更沉浸；拖拽图标靠近屏幕底边时仍会自动浮出程序坞以便固定应用。'
            : 'Hide Dock for an immersive grid; dragging an app near the bottom edge still auto-peeks Dock for pinning.',
        value: prefs.showDockInFullscreen,
        onReset: prefs.showDockInFullscreen
            ? () => prefs.showDockInFullscreen = false
            : null,
        onChanged: (v) => prefs.showDockInFullscreen = v,
      ),
      KitSettingsToggle(
        label: zh ? '全屏时显示顶栏' : 'Show Top Bar in Full-Screen',
        note: zh
            ? '开启后全屏启动台顶部自动预留顶栏高度，方便随时查看时间与状态图标。'
            : 'Keep the top menu bar visible above full-screen Launchpad with automatic top spacing.',
        value: prefs.showTopBarInFullscreen,
        onReset: prefs.showTopBarInFullscreen
            ? () => prefs.showTopBarInFullscreen = false
            : null,
        onChanged: (v) => prefs.showTopBarInFullscreen = v,
      ),
    ],
    KitSettingsRow(
      label: zh ? '网格密度预设' : 'Grid Density Preset',
      note: zh
          ? '一键套用经典 7x5、紧凑 6x4 或高密度 8x5 布局与图标缩放。'
          : 'Quickly apply Classic 7x5, Compact 6x4, or Dense 8x5 proportions.',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          KitSettingsButton(
            label: zh ? '经典 7x5' : 'Classic 7x5',
            onTap: () {
              KitHaptics.tick();
              prefs.applyGridPreset('classic');
            },
          ),
          const SizedBox(width: 6),
          KitSettingsButton(
            label: zh ? '紧凑 6x4' : 'Compact 6x4',
            onTap: () {
              KitHaptics.tick();
              prefs.applyGridPreset('compact');
            },
          ),
          const SizedBox(width: 6),
          KitSettingsButton(
            label: zh ? '高密 8x5' : 'Dense 8x5',
            onTap: () {
              KitHaptics.tick();
              prefs.applyGridPreset('dense');
            },
          ),
        ],
      ),
    ),
  ];

  List<Widget> _buildGridAndVisualControls(
    LaunchpadPrefsStore prefs,
    bool zh,
  ) {
    final defScope = prefs.isWindowed
        ? LaunchpadScopedAppearance.windowedDefault
        : LaunchpadScopedAppearance.fullscreenDefault;
    return <Widget>[
    KitSettingsSegmentedRow<int>(
      label: zh ? '每页列数' : 'Columns per Page',
      value: prefs.columns,
      onReset: prefs.columns != defScope.columns
          ? () => prefs.columns = defScope.columns
          : null,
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
      value: prefs.rows,
      onReset: prefs.rows != defScope.rows
          ? () => prefs.rows = defScope.rows
          : null,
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
      onReset: (prefs.iconScale - defScope.iconScale).abs() > 0.001
          ? () => prefs.iconScale = defScope.iconScale
          : null,
      onChanged: (v) => prefs.iconScale = v,
    ),
    KitSettingsSlider(
      label: zh ? '列间距' : 'Column Spacing',
      text: (v) => '${v.round()} px',
      value: prefs.columnSpacing,
      min: 8,
      max: 44,
      step: 2,
      onReset: (prefs.columnSpacing - defScope.columnSpacing).abs() > 0.1
          ? () => prefs.columnSpacing = defScope.columnSpacing
          : null,
      onChanged: (v) => prefs.columnSpacing = v,
    ),
    KitSettingsSlider(
      label: zh ? '行间距' : 'Row Spacing',
      text: (v) => '${v.round()} px',
      value: prefs.rowSpacing,
      min: 6,
      max: 40,
      step: 2,
      onReset: (prefs.rowSpacing - defScope.rowSpacing).abs() > 0.1
          ? () => prefs.rowSpacing = defScope.rowSpacing
          : null,
      onChanged: (v) => prefs.rowSpacing = v,
    ),
    KitSettingsToggle(
      label: zh ? '显示图标下方应用名称' : 'Show App Labels',
      value: prefs.showLabels,
      onReset: !prefs.showLabels ? () => prefs.showLabels = true : null,
      onChanged: (v) => prefs.showLabels = v,
    ),
    if (prefs.showLabels) ...<Widget>[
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
      KitSettingsSegmentedRow<LaunchpadLabelWeight>(
        label: zh ? '应用名称字重' : 'Label Font Weight',
        value: prefs.labelWeight,
        onReset: prefs.labelWeight != LaunchpadLabelWeight.medium
            ? () => prefs.labelWeight = LaunchpadLabelWeight.medium
            : null,
        options: <KitSegmentOption<LaunchpadLabelWeight>>[
          KitSegmentOption<LaunchpadLabelWeight>(
            value: LaunchpadLabelWeight.light,
            label: zh ? '细' : 'Light',
          ),
          KitSegmentOption<LaunchpadLabelWeight>(
            value: LaunchpadLabelWeight.regular,
            label: zh ? '常规' : 'Regular',
          ),
          KitSegmentOption<LaunchpadLabelWeight>(
            value: LaunchpadLabelWeight.medium,
            label: zh ? '中等' : 'Medium',
          ),
          KitSegmentOption<LaunchpadLabelWeight>(
            value: LaunchpadLabelWeight.semibold,
            label: zh ? '半粗' : 'Semibold',
          ),
          KitSegmentOption<LaunchpadLabelWeight>(
            value: LaunchpadLabelWeight.bold,
            label: zh ? '粗体' : 'Bold',
          ),
        ],
        onChanged: (v) => prefs.labelWeight = v,
      ),
    ],
    KitSettingsSegmentedRow<LaunchpadFolderLayoutMode>(
      label: zh ? '文件夹内部布局' : 'Folder Layout Mode',
      note: zh
          ? '分页模式按 6x3 翻页展示，纵向模式支持连续上下滚动浏览大量应用。'
          : 'Paged displays 6x3 pages with dots; Vertical scrolls continuously.',
      value: prefs.folderLayoutMode,
      onReset: prefs.folderLayoutMode != LaunchpadFolderLayoutMode.paged
          ? () => prefs.folderLayoutMode = LaunchpadFolderLayoutMode.paged
          : null,
      options: <KitSegmentOption<LaunchpadFolderLayoutMode>>[
        KitSegmentOption<LaunchpadFolderLayoutMode>(
          value: LaunchpadFolderLayoutMode.paged,
          label: zh ? '分页 6x3' : 'Paged 6x3',
        ),
        KitSegmentOption<LaunchpadFolderLayoutMode>(
          value: LaunchpadFolderLayoutMode.vertical,
          label: zh ? '纵向滚动' : 'Vertical Scroll',
        ),
      ],
      onChanged: (v) => prefs.folderLayoutMode = v,
    ),
    KitSettingsToggle(
      label: zh ? '文件夹液态玻璃质感' : 'Liquid Glass Folders',
      note: zh
          ? '为 3x3 文件夹底板与合并创建动画启用高光玻璃边框与柔和纵深。'
          : 'Render 3x3 folder plates and folder-creation backplates with translucent glass highlights.',
      value: prefs.folderLiquidGlass,
      onReset: !prefs.folderLiquidGlass
          ? () => prefs.folderLiquidGlass = true
          : null,
      onChanged: (v) => prefs.folderLiquidGlass = v,
    ),
    KitSettingsSegmentedRow<LaunchpadBackgroundStyle>(
      label: zh ? '背景材质样式' : 'Backdrop Style',
      value: prefs.backgroundStyle,
      onReset: prefs.backgroundStyle != LaunchpadBackgroundStyle.gaussian
          ? () => prefs.backgroundStyle = LaunchpadBackgroundStyle.gaussian
          : null,
      options: <KitSegmentOption<LaunchpadBackgroundStyle>>[
        KitSegmentOption<LaunchpadBackgroundStyle>(
          value: LaunchpadBackgroundStyle.gaussian,
          label: zh ? '壁纸高斯模糊' : 'Wallpaper Blur',
        ),
        KitSegmentOption<LaunchpadBackgroundStyle>(
          value: LaunchpadBackgroundStyle.glass,
          label: zh ? '实时磨砂玻璃' : 'Live Glass',
        ),
        KitSegmentOption<LaunchpadBackgroundStyle>(
          value: LaunchpadBackgroundStyle.clear,
          label: zh ? '清晰壁纸' : 'Clear',
        ),
      ],
      onChanged: (v) => prefs.backgroundStyle = v,
    ),
    if (prefs.backgroundStyle != LaunchpadBackgroundStyle.clear)
      KitSettingsSlider(
        label: zh ? '背景模糊强度' : 'Backdrop Blur Strength',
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
  ];
  }

  List<Widget> _buildInteractionControls(
    LaunchpadPrefsStore prefs,
    bool zh,
  ) => <Widget>[
    KitSettingsToggle(
      label: zh ? '文件夹右键快速启动应用' : 'Folder Right-Click Quick Launch',
      note: zh
          ? '右键点击文件夹时在菜单顶部直接列出内含应用，单击即可启动。'
          : 'List contained apps inside folder context menus for single-click launching.',
      value: prefs.folderQuickLaunch,
      onReset: !prefs.folderQuickLaunch
          ? () => prefs.folderQuickLaunch = true
          : null,
      onChanged: (v) => prefs.folderQuickLaunch = v,
    ),
    KitSettingsSlider(
      label: zh ? '拖放叠建文件夹触发区' : 'Folder Merge Zone Size',
      note: zh
          ? '调大更容易叠放创建文件夹，调小更容易在图标缝隙间插入避让。'
          : 'Larger favors folder creation; smaller widens gaps for insertion parting.',
      text: (v) => '${(v * 100).round()}%',
      value: prefs.folderDropZoneScale,
      min: 0.55,
      max: 1.10,
      step: 0.05,
      onReset: (prefs.folderDropZoneScale - 0.78).abs() > 0.005
          ? () => prefs.folderDropZoneScale = 0.78
          : null,
      onChanged: (v) => prefs.folderDropZoneScale = v,
    ),
    KitSettingsToggle(
      label: zh ? '悬停微放大反馈' : 'Hover Magnification',
      value: prefs.hoverMagnification,
      onReset: !prefs.hoverMagnification
          ? () => prefs.hoverMagnification = true
          : null,
      onChanged: (v) => prefs.hoverMagnification = v,
    ),
    if (prefs.hoverMagnification)
      KitSettingsSlider(
        label: zh ? '悬停放大倍率' : 'Hover Magnification Scale',
        text: (v) => '${(v * 100).round()}%',
        value: prefs.hoverMagnificationScale,
        min: 1.0,
        max: 1.30,
        step: 0.02,
        onReset: (prefs.hoverMagnificationScale - 1.10).abs() > 0.005
            ? () => prefs.hoverMagnificationScale = 1.10
            : null,
        onChanged: (v) => prefs.hoverMagnificationScale = v,
      ),
    KitSettingsToggle(
      label: zh ? '点击按压缩放反馈' : 'Active Press Feedback',
      value: prefs.activePressEffect,
      onReset: !prefs.activePressEffect
          ? () => prefs.activePressEffect = true
          : null,
      onChanged: (v) => prefs.activePressEffect = v,
    ),
    KitSettingsToggle(
      label: zh ? '记住上次访问页面' : 'Remember Last Visited Page',
      value: prefs.rememberLastPage,
      onReset: !prefs.rememberLastPage
          ? () => prefs.rememberLastPage = true
          : null,
      onChanged: (v) => prefs.rememberLastPage = v,
    ),
    KitSettingsToggle(
      label: zh ? '启用弹簧与避让动画' : 'Enable Motion & Animations',
      value: prefs.animationsEnabled,
      onReset: !prefs.animationsEnabled
          ? () => prefs.animationsEnabled = true
          : null,
      onChanged: (v) => prefs.animationsEnabled = v,
    ),
    KitSettingsToggle(
      label: zh ? '拼音与模糊搜索' : 'Fuzzy & Pinyin Search',
      note: zh
          ? '开启后支持首字母缩写和模糊子序列匹配；关闭后仅精确包含匹配。'
          : 'Matches acronyms and fuzzy subsequences; turn off for strict substring search.',
      value: prefs.fuzzySearchEnabled,
      onReset: !prefs.fuzzySearchEnabled
          ? () => prefs.fuzzySearchEnabled = true
          : null,
      onChanged: (v) => prefs.fuzzySearchEnabled = v,
    ),
    KitSettingsToggle(
      label: zh ? '搜索结果包含已隐藏应用' : 'Show Hidden Apps in Search',
      value: prefs.showHiddenAppsInSearch,
      onReset: !prefs.showHiddenAppsInSearch
          ? () => prefs.showHiddenAppsInSearch = true
          : null,
      onChanged: (v) => prefs.showHiddenAppsInSearch = v,
    ),
    KitSettingsToggle(
      label: zh ? '顶部显示快捷刷新按钮' : 'Show Quick Refresh Button',
      value: prefs.showQuickRefreshButton,
      onReset: !prefs.showQuickRefreshButton
          ? () => prefs.showQuickRefreshButton = true
          : null,
      onChanged: (v) => prefs.showQuickRefreshButton = v,
    ),
    KitSettingsSlider(
      label: zh ? '滚轮与触控板翻页灵敏度' : 'Scroll Paging Sensitivity',
      text: (v) => '${v.toStringAsFixed(1)}x',
      value: prefs.scrollSensitivity,
      min: 0.5,
      max: 2.0,
      step: 0.1,
      onReset: (prefs.scrollSensitivity - 1.0).abs() > 0.005
          ? () => prefs.scrollSensitivity = 1.0
          : null,
      onChanged: (v) => prefs.scrollSensitivity = v,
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
  ];

  Widget _buildBackupRow(bool zh) => KitSettingsRow(
    label: zh ? '布局备份与恢复 (JSON)' : 'Backup & Restore Layout (JSON)',
    note: _backupNotice ??
        (zh
            ? '一键将所有分页、文件夹、快捷置顶与隐藏应用导出到剪贴板，或从剪贴板恢复。'
            : 'Export pages, folders, quick-launch pins, and hidden apps to clipboard or import back.'),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        KitSettingsButton(
          label: zh ? '导出 JSON' : 'Export JSON',
          icon: Icons.upload_rounded,
          onTap: () => unawaited(_exportLayoutToClipboard(zh)),
        ),
        const SizedBox(width: 8),
        KitSettingsButton(
          label: zh ? '导入 JSON' : 'Import JSON',
          icon: Icons.download_rounded,
          onTap: () => unawaited(_importLayoutFromClipboard(zh)),
        ),
      ],
    ),
  );

  Widget _buildResetRow(bool zh) => KitSettingsRow(
    label: zh ? '重置 Launchpad 排布与文件夹' : 'Reset Launchpad Layout',
    note: zh
        ? '可一键恢复默认智能分类文件夹（其他、开发工具、创意与影音等），或恢复无文件夹平铺 A-Z 排布。'
        : 'Restore smart default folders or reset to a flat alphabetical grid.',
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        KitSettingsButton(
          label: zh ? '默认文件夹' : 'Default Folders',
          icon: Icons.folder_copy_rounded,
          onTap: () {
            KitHaptics.tick();
            LaunchpadFolderBitmapCache.clear();
            shellLaunchpadLayout.resetLayout();
          },
        ),
        const SizedBox(width: 8),
        KitSettingsButton(
          label: zh ? '平铺 A-Z' : 'Flat A-Z',
          icon: Icons.restart_alt_rounded,
          onTap: () {
            KitHaptics.tick();
            LaunchpadFolderBitmapCache.clear();
            shellLaunchpadLayout.resetLayout(flatAlphabetical: true);
          },
        ),
      ],
    ),
  );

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
                          launchpadKnownAppNames[id] ??
                              id
                                  .replaceFirst(RegExp(r'^desktop:'), '')
                                  .replaceFirst(RegExp(r'\.desktop$'), ''),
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
