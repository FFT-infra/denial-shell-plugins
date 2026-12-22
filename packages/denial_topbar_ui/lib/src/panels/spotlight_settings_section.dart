import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../launcher/omni_launcher_models.dart';
import '../launcher/omni_spotlight_logic.dart';
import '../launcher/omni_spotlight_prefs.dart';

/// Customizable macOS 26 Spotlight settings section inside Settings -> Launcher:
/// search result categories, Ctrl+1..4 scope buttons, Ctrl+1 app category pills,
/// grid density, view mode, suggested apps row, and footer hints policy.
class SpotlightSettingsSection extends StatefulWidget {
  const SpotlightSettingsSection({super.key});

  @override
  State<SpotlightSettingsSection> createState() =>
      _SpotlightSettingsSectionState();
}

class _SpotlightSettingsSectionState extends State<SpotlightSettingsSection> {
  void _onPrefsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    shellSpotlightPrefs.ensureLoaded();
    shellSpotlightPrefs.addListener(_onPrefsChanged);
  }

  @override
  void dispose() {
    shellSpotlightPrefs.removeListener(_onPrefsChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final prefs = shellSpotlightPrefs;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _buildAppearanceAndAppsSection(zh: zh, prefs: prefs),
        _buildFilesSection(zh: zh, prefs: prefs),
        _buildSourcesAndScopesSection(zh: zh, p: p, prefs: prefs),
      ],
    );
  }

  Widget _buildAppearanceAndAppsSection({
    required bool zh,
    required OmniSpotlightPrefs prefs,
  }) => KitSettingsSection(
          title: zh ? 'Spotlight 聚焦搜索定制' : 'Spotlight Customization',
          note: zh
              ? '自定义应用视图布局、分类筛选与底栏显示策略；变更立即生效。'
              : 'Customize Applications layout, category filters, and footer behavior. Changes apply immediately.',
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
            KitSettingsSegmentedRow<SpotlightPanelWidthPreset>(
              label: zh ? '面板宽度与版面密度' : 'Panel Width & Density',
              note: zh
                  ? '调节搜索栏与展开网格的逻辑宽度；标准档对齐原生 macOS 27。'
                  : 'Adjust capsule and grid width; Standard matches native macOS 27.',
              value: prefs.panelWidth,
              onReset: prefs.panelWidth != SpotlightPanelWidthPreset.standard
                  ? () => prefs.panelWidth = SpotlightPanelWidthPreset.standard
                  : null,
              options: <KitSegmentOption<SpotlightPanelWidthPreset>>[
                KitSegmentOption<SpotlightPanelWidthPreset>(
                  value: SpotlightPanelWidthPreset.compact,
                  label: zh ? '紧凑' : 'Compact',
                ),
                KitSegmentOption<SpotlightPanelWidthPreset>(
                  value: SpotlightPanelWidthPreset.standard,
                  label: zh ? '标准' : 'Standard',
                ),
                KitSegmentOption<SpotlightPanelWidthPreset>(
                  value: SpotlightPanelWidthPreset.wide,
                  label: zh ? '宽屏' : 'Wide',
                ),
              ],
              onChanged: (v) => prefs.panelWidth = v,
            ),
            KitSettingsSegmentedRow<SpotlightGlassTone>(
              label: zh ? '浅色玻璃亮度与通透度' : 'Light Glass Brightness',
              note: zh
                  ? '亮白对齐原生 macOS 27 洁白玻璃，高雾适合花哨深色壁纸，系统档跟随全局设置。'
                  : 'Luminous matches native macOS 27 white glass; Frosted improves legibility over dark wallpapers.',
              value: prefs.glassTone,
              onReset: prefs.glassTone != SpotlightGlassTone.luminous
                  ? () => prefs.glassTone = SpotlightGlassTone.luminous
                  : null,
              options: <KitSegmentOption<SpotlightGlassTone>>[
                KitSegmentOption<SpotlightGlassTone>(
                  value: SpotlightGlassTone.luminous,
                  label: zh ? '亮白' : 'Luminous',
                ),
                KitSegmentOption<SpotlightGlassTone>(
                  value: SpotlightGlassTone.frosted,
                  label: zh ? '高雾' : 'Frosted',
                ),
                KitSegmentOption<SpotlightGlassTone>(
                  value: SpotlightGlassTone.system,
                  label: zh ? '跟随系统' : 'System',
                ),
              ],
              onChanged: (v) => prefs.glassTone = v,
            ),
            KitSettingsSegmentedRow<String>(
              label: zh ? '应用程序（Ctrl+1）默认视图' : 'Applications (Ctrl+1) View',
              note: zh
                  ? '图标网格更接近 macOS 原生体验，也可在搜索栏右上角更多按钮 (...) 随时切换。'
                  : 'Icon grid matches native macOS. You can also toggle anytime from the header menu.',
              value: prefs.appViewMode,
              onReset: prefs.appViewMode != 'grid'
                  ? () => prefs.appViewMode = 'grid'
                  : null,
              options: <KitSegmentOption<String>>[
                KitSegmentOption<String>(
                  value: 'grid',
                  label: zh ? '图标网格' : 'Icon Grid',
                ),
                KitSegmentOption<String>(
                  value: 'list',
                  label: zh ? '列表视图' : 'List View',
                ),
              ],
              onChanged: (v) => prefs.appViewMode = v,
            ),
            KitSettingsSegmentedRow<int>(
              label: zh ? '应用网格每行列数' : 'App Grid Columns',
              note: zh
                  ? 'macOS 原生为 7 列，可按屏幕宽度调节为 5 至 8 列。'
                  : 'Native macOS uses 7 columns; adjust between 5 and 8 for your display.',
              enabled: prefs.appViewMode == 'grid',
              value: prefs.appGridColumns,
              onReset: prefs.appGridColumns != 7
                  ? () => prefs.appGridColumns = 7
                  : null,
              options: const <KitSegmentOption<int>>[
                KitSegmentOption<int>(value: 5, label: '5'),
                KitSegmentOption<int>(value: 6, label: '6'),
                KitSegmentOption<int>(value: 7, label: '7'),
                KitSegmentOption<int>(value: 8, label: '8'),
              ],
              onChanged: (v) => prefs.appGridColumns = v,
            ),
            KitSettingsToggle(
              label: zh ? '显示「常用应用」推荐行' : 'Show Suggested Apps Row',
              note: zh
                  ? '空搜索进入 Ctrl+1 时，在顶部单独展示一行常用应用并用细线分隔。'
                  : 'Show a top row of frequent apps above a subtle divider in empty Ctrl+1 view.',
              value: prefs.showSuggestedAppsRow,
              onReset: !prefs.showSuggestedAppsRow
                  ? () => prefs.showSuggestedAppsRow = true
                  : null,
              onChanged: (v) => prefs.showSuggestedAppsRow = v,
            ),
            KitSettingsToggle(
              label: zh ? '应用页显示分类筛选药丸' : 'Show App Category Filter Pills',
              note: zh
                  ? '在 Ctrl+1 顶部显示开发者工具、工具、效率办公等分类药丸。'
                  : 'Show Developer, Utilities, Productivity, and other category pills in Ctrl+1.',
              value: prefs.showAppCategories,
              onReset: !prefs.showAppCategories
                  ? () => prefs.showAppCategories = true
                  : null,
              onChanged: (v) => prefs.showAppCategories = v,
            ),
            KitSettingsToggle(
              label: zh ? '显示空胶囊右侧快捷范围圆钮' : 'Show Bare-Pill Scope Buttons',
              note: zh
                  ? '关闭后裸态仅显示单一居中搜索胶囊（仍可用 Ctrl+1..4 切换）。'
                  : 'Hide the circular scope buttons beside the idle capsule while keeping Ctrl+1..4 shortcuts.',
              value: prefs.showScopeButtons,
              onReset: !prefs.showScopeButtons
                  ? () => prefs.showScopeButtons = true
                  : null,
              onChanged: (v) => prefs.showScopeButtons = v,
            ),
            KitSettingsToggle(
              label: zh ? '行内自动补全与操作提示' : 'Inline Completion & Action Hint',
              note: zh
                  ? '输入关键词时在输入框右侧灰色补全首条匹配并显示「— 打开」。'
                  : 'Show inline top-hit completion and action verb inside the search field.',
              value: prefs.showInlineCompletion,
              onReset: !prefs.showInlineCompletion
                  ? () => prefs.showInlineCompletion = true
                  : null,
              onChanged: (v) => prefs.showInlineCompletion = v,
            ),
            KitSettingsToggle(
              label: zh ? '全局搜索显示结果筛选药丸' : 'Show Global Search Filter Pills',
              note: zh
                  ? '在全局搜索栏下方显示当前结果包含的分类药丸，一键过滤。'
                  : 'Show quick category filter pills below the search field during global search.',
              value: prefs.showGlobalFilterPills,
              onReset: !prefs.showGlobalFilterPills
                  ? () => prefs.showGlobalFilterPills = true
                  : null,
              onChanged: (v) => prefs.showGlobalFilterPills = v,
            ),
            KitSettingsToggle(
              label: zh ? '空格键快速预览 (Quick Look)' : 'Spacebar Quick Look Preview',
              note: zh
                  ? '浏览结果时按空格键切换右侧预览分栏（也可随时使用 Cmd/Ctrl+Y）。'
                  : 'Press Space while browsing results to toggle the Quick Look split pane (Cmd/Ctrl+Y always works).',
              value: prefs.spaceQuickLook,
              onReset: !prefs.spaceQuickLook
                  ? () => prefs.spaceQuickLook = true
                  : null,
              onChanged: (v) => prefs.spaceQuickLook = v,
            ),
            KitSettingsToggle(
              label: zh ? '展开时默认开启右侧预览分栏' : 'Auto-Open Quick Look Split Pane',
              note: zh
                  ? '打开 Spotlight 搜索或文件列表时自动展开右侧大尺寸预览窗。'
                  : 'Automatically open the right-hand Quick Look preview panel when Spotlight opens.',
              value: prefs.autoOpenPreview,
              onReset: prefs.autoOpenPreview
                  ? () => prefs.autoOpenPreview = false
                  : null,
              onChanged: (v) => prefs.autoOpenPreview = v,
            ),
            KitSettingsSegmentedRow<SpotlightFooterMode>(
              label: zh ? '底部快捷键提示栏' : 'Bottom Shortcut Bar',
              note: zh
                  ? '自动模式与 macOS 一致，平时保持底部纯净，按住 Cmd/Alt 查看路径或打开操作菜单时出现。'
                  : 'Auto matches macOS: clean rounded bottom normally, appearing on Cmd/Alt or in Actions.',
              value: prefs.footerMode,
              onReset: prefs.footerMode != SpotlightFooterMode.auto
                  ? () => prefs.footerMode = SpotlightFooterMode.auto
                  : null,
              options: <KitSegmentOption<SpotlightFooterMode>>[
                KitSegmentOption<SpotlightFooterMode>(
                  value: SpotlightFooterMode.auto,
                  label: zh ? '自动' : 'Auto',
                ),
                KitSegmentOption<SpotlightFooterMode>(
                  value: SpotlightFooterMode.always,
                  label: zh ? '始终显示' : 'Always',
                ),
                KitSegmentOption<SpotlightFooterMode>(
                  value: SpotlightFooterMode.never,
                  label: zh ? '隐藏' : 'Hidden',
                ),
              ],
              onChanged: (v) => prefs.footerMode = v,
            ),
          ],
        );

  Widget _buildFilesSection({
    required bool zh,
    required OmniSpotlightPrefs prefs,
  }) => KitSettingsSection(
          title: zh ? '文件搜索与缩略图预览（Ctrl+2）' : 'Files Scope & Live Thumbnails (Ctrl+2)',
          note: zh
              ? '与程序坞共享真实文件缩略图引擎（图片、PDF 首页、视频首帧、文本微缩正文）并支持自定义排布。'
              : 'Shares the Dock real thumbnail engine (images, PDF pages, video frames, text sheets) with full layout controls.',
          children: <Widget>[
            KitSettingsSegmentedRow<String>(
              label: zh ? '文件视图默认样式' : 'Files Default View',
              note: zh
                  ? '大缩略图网格展示真实内容预览，也可在头部更多菜单 (...) 切换列表。'
                  : 'Thumbnail grid shows real content previews; toggle list mode anytime in the header menu.',
              value: prefs.fileViewMode,
              onReset: prefs.fileViewMode != 'grid'
                  ? () => prefs.fileViewMode = 'grid'
                  : null,
              options: <KitSegmentOption<String>>[
                KitSegmentOption<String>(
                  value: 'grid',
                  label: zh ? '缩略图网格' : 'Thumbnail Grid',
                ),
                KitSegmentOption<String>(
                  value: 'list',
                  label: zh ? '列表视图' : 'List View',
                ),
              ],
              onChanged: (v) => prefs.fileViewMode = v,
            ),
            KitSettingsSegmentedRow<int>(
              label: zh ? '文件网格每行列数' : 'Files Grid Columns',
              note: zh
                  ? 'macOS 27 原生为 5 列，大缩略图偏好可选 4 列，高密度可选 6 列。'
                  : 'Native macOS 27 uses 5 columns; choose 4 for larger previews or 6 for density.',
              enabled: prefs.fileViewMode == 'grid',
              value: prefs.fileGridColumns,
              onReset: prefs.fileGridColumns != 5
                  ? () => prefs.fileGridColumns = 5
                  : null,
              options: const <KitSegmentOption<int>>[
                KitSegmentOption<int>(value: 4, label: '4'),
                KitSegmentOption<int>(value: 5, label: '5'),
                KitSegmentOption<int>(value: 6, label: '6'),
              ],
              onChanged: (v) => prefs.fileGridColumns = v,
            ),
            KitSettingsSegmentedRow<SpotlightFileGrouping>(
              label: zh ? '空搜索文件分组方式' : 'Empty-Query File Grouping',
              note: zh
                  ? '默认「建议 + 最近使用」对齐原生 macOS 27；输入搜索词时自动切换连续扁平网格。'
                  : 'Default Suggested + Recents matches native macOS 27; typing a query always shows a flat grid.',
              enabled: prefs.fileViewMode == 'grid',
              value: prefs.fileGrouping,
              onReset:
                  prefs.fileGrouping != SpotlightFileGrouping.suggestedAndRecents
                  ? () => prefs.fileGrouping =
                        SpotlightFileGrouping.suggestedAndRecents
                  : null,
              options: <KitSegmentOption<SpotlightFileGrouping>>[
                KitSegmentOption<SpotlightFileGrouping>(
                  value: SpotlightFileGrouping.suggestedAndRecents,
                  label: zh ? '建议 + 最近' : 'Suggested',
                ),
                KitSegmentOption<SpotlightFileGrouping>(
                  value: SpotlightFileGrouping.byDate,
                  label: zh ? '按日期' : 'By Date',
                ),
                KitSegmentOption<SpotlightFileGrouping>(
                  value: SpotlightFileGrouping.flat,
                  label: zh ? '扁平连续' : 'Flat',
                ),
              ],
              onChanged: (v) => prefs.fileGrouping = v,
            ),
            KitSettingsToggle(
              label: zh ? '真实内容缩略图预览' : 'Live File Content Thumbnails',
              note: zh
                  ? '渲染图片真比例缩略图、文本/代码真实正文纸页、PDF 首页与视频首帧。'
                  : 'Render real aspect-ratio images, live text/code sheets, PDF pages, and video keyframes.',
              value: prefs.fileLiveThumbnails,
              onReset: !prefs.fileLiveThumbnails
                  ? () => prefs.fileLiveThumbnails = true
                  : null,
              onChanged: (v) => prefs.fileLiveThumbnails = v,
            ),
            KitSettingsToggle(
              label: zh ? '缩略图右下角类型角标' : 'Thumbnail Corner Type Badges',
              note: zh
                  ? '在每张文件缩略图右下角叠加紧凑圆角类型/应用角标（对齐原生 macOS 27）。'
                  : 'Overlay a compact rounded type/app badge on the lower-right corner of each preview.',
              value: prefs.fileTypeBadges,
              onReset: !prefs.fileTypeBadges
                  ? () => prefs.fileTypeBadges = true
                  : null,
              onChanged: (v) => prefs.fileTypeBadges = v,
            ),
            KitSettingsToggle(
              label: zh ? '顶部动态类型筛选标签' : 'Show Dynamic File Filter Chips',
              note: zh
                  ? '按当前结果包含的文件类型动态生成顶部筛选标签，一键过滤。'
                  : 'Dynamically show compact type filter chips for the current file results.',
              value: prefs.showFileFilterChips,
              onReset: !prefs.showFileFilterChips
                  ? () => prefs.showFileFilterChips = true
                  : null,
              onChanged: (v) => prefs.showFileFilterChips = v,
            ),
          ],
        );

  Widget _buildSourcesAndScopesSection({
    required bool zh,
    required KitSettingsThemePalette p,
    required OmniSpotlightPrefs prefs,
  }) => KitSettingsSection(
          title: zh ? '搜索结果类别与快捷范围' : 'Search Categories & Scopes',
          note: zh
              ? '勾选参与全局搜索的结果来源，以及空胶囊右侧显示的圆形范围按钮与 Ctrl+1 应用分类。'
              : 'Choose which sources appear in global search, which scope circles show beside the bare pill, and visible Ctrl+1 app categories.',
          children: <Widget>[
            _SpotlightChipGroup(
              title: zh ? '全局搜索结果来源' : 'Global Search Sources',
              subtitle: zh
                  ? '点击开启或关闭对应类别（仍可通过显式快捷键 Ctrl+1/2/3/4 单独进入）。'
                  : 'Toggle sources in global search (explicit Ctrl+1..4 scopes remain accessible).',
              palette: p,
              items: <({String id, String label, bool selected})>[
                for (final src in kSpotlightSearchSources)
                  (
                    id: src.id,
                    label: zh ? src.zh : src.en,
                    selected: prefs.isSearchSourceEnabled(src.id),
                  ),
              ],
              onToggle: (id, selected) =>
                  prefs.setSearchSourceEnabled(id, !selected),
            ),
            _SpotlightChipGroup(
              title: zh ? '空胶囊圆形快捷按钮（Ctrl+1..4）' : 'Scope Buttons (Ctrl+1..4)',
              subtitle: zh
                  ? '至少保留 1 个快捷范围按钮。'
                  : 'Keep at least 1 scope button enabled.',
              palette: p,
              items: <({String id, String label, bool selected})>[
                for (final scope in kSpotlightAllScopes)
                  (
                    id: scope.name,
                    label: scope.label(zh: zh),
                    selected: prefs.isScopeEnabled(scope),
                  ),
              ],
              onToggle: (id, selected) {
                final m = OmniLauncherMode.tryParse(id);
                if (m != null) prefs.setScopeEnabled(m, !selected);
              },
            ),
            if (prefs.showAppCategories)
              _SpotlightChipGroup(
                title: zh ? '应用程序分类药丸（Ctrl+1）' : 'Applications Categories (Ctrl+1)',
                subtitle: zh
                    ? '自定义 Ctrl+1 顶部展示的应用分类标签。'
                    : 'Choose which app category pills appear at the top of Ctrl+1.',
                palette: p,
                items: <({String id, String label, bool selected})>[
                  for (final cat in kSpotlightAppCategories.skip(1))
                    (
                      id: cat.id,
                      label: zh ? cat.zh : cat.en,
                      selected: prefs.isAppCategoryEnabled(cat.id),
                    ),
                ],
                onToggle: (id, selected) =>
                    prefs.setAppCategoryEnabled(id, !selected),
              ),
          ],
        );
}

class _SpotlightChipGroup extends StatelessWidget {
  const _SpotlightChipGroup({
    required this.title,
    required this.subtitle,
    required this.palette,
    required this.items,
    required this.onToggle,
  });

  final String title;
  final String subtitle;
  final KitSettingsThemePalette palette;
  final List<({String id, String label, bool selected})> items;
  final void Function(String id, bool selected) onToggle;

  @override
  Widget build(BuildContext context) {
    final p = palette;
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
          Text(
            title,
            style: KitSettingsType.rowLabel(context, color: p.textPrimary),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: KitSettingsType.caption(context, color: p.textSecondary),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: <Widget>[
              for (final item in items)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    KitHaptics.tick();
                    onToggle(item.id, item.selected);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: item.selected
                          ? p.accent.withValues(alpha: 0.16)
                          : p.cardElevatedBg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: item.selected
                            ? p.accent.withValues(alpha: 0.55)
                            : p.hairline,
                        width: 0.9,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          item.selected
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 14,
                          color: item.selected ? p.accent : p.textTertiary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          item.label,
                          style: KitSettingsType.caption(
                            context,
                            color: item.selected
                                ? p.textPrimary
                                : p.textSecondary,
                          ),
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
