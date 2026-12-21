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
        KitSettingsSection(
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
            KitSettingsSegmentedRow<String>(
              label: zh ? '应用程序（Ctrl+1）默认视图' : 'Applications (Ctrl+1) View',
              note: zh
                  ? '图标网格更接近 macOS 26 原生体验，也可在搜索栏右上角更多按钮 (...) 随时切换。'
                  : 'Icon grid matches native macOS 26. You can also toggle anytime from the header menu.',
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
                  ? 'macOS 26 原生为 7 列，较窄屏幕可调成 6 列或 5 列。'
                  : 'Native macOS 26 uses 7 columns; narrow screens can use 6 or 5.',
              enabled: prefs.appViewMode == 'grid',
              value: prefs.appGridColumns,
              onReset: prefs.appGridColumns != 7
                  ? () => prefs.appGridColumns = 7
                  : null,
              options: const <KitSegmentOption<int>>[
                KitSegmentOption<int>(value: 5, label: '5'),
                KitSegmentOption<int>(value: 6, label: '6'),
                KitSegmentOption<int>(value: 7, label: '7'),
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
            KitSettingsSegmentedRow<SpotlightFooterMode>(
              label: zh ? '底部快捷键提示栏' : 'Bottom Shortcut Bar',
              note: zh
                  ? '自动模式与 macOS 26 一致，平时保持底部纯净，按住 Cmd/Alt 查看路径或打开操作菜单时出现。'
                  : 'Auto matches macOS 26: clean rounded bottom normally, appearing on Cmd/Alt or in Actions.',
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
        ),
        KitSettingsSection(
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
        ),
      ],
    );
  }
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
