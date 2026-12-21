import 'package:denial_flutter_sdk/theme.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../kit_l10n.dart';
import '../kit_layer.dart';
import '../kit_pressable.dart';
import '../kit_settings.dart';
import '../kit_settings_order.dart' show kitBestSearchMatchForPage;
import '../kit_style.dart';
import 'kit_settings_chrome.dart';

/// Left sidebar (or collapsed drawer) of the unified Shell Settings window.
class KitSettingsSidebarPane extends StatelessWidget {
  const KitSettingsSidebarPane({
    required this.width,
    required this.searchController,
    required this.query,
    required this.filtered,
    required this.searchMatches,
    required this.pageById,
    required this.activePage,
    required this.asDrawer,
    required this.zh,
    required this.titleOf,
    required this.groupOf,
    required this.onSelectPage,
    required this.onEnteredEdit,
    this.searchFocusNode,
    this.commandPaletteOverlay,
    this.headerAction,
    this.onOpenCommandPalette,
    super.key,
  });

  final double width;
  final TextEditingController searchController;
  final FocusNode? searchFocusNode;
  final String query;
  final List<KitSettingsPage> filtered;
  final List<KitSettingsSearchMatch> searchMatches;
  final Map<String, KitSettingsPage> pageById;
  final KitSettingsPage activePage;
  final bool asDrawer;
  final bool zh;
  final String Function(BuildContext, KitSettingsPage) titleOf;
  final String Function(BuildContext, KitSettingsPage) groupOf;
  final void Function(
    String pageId, {
    String? tabId,
    String? focusId,
    bool closeDrawer,
  })
  onSelectPage;
  final VoidCallback onEnteredEdit;
  final Widget? commandPaletteOverlay;
  final Widget? headerAction;
  final VoidCallback? onOpenCommandPalette;

  @override
  Widget build(BuildContext context) {
    final p = KitSettingsThemePalette.of(context);
    final look = KitStyle.of(context);
    final hasQuery = query.trim().isNotEmpty;

    return Container(
      width: width,
      decoration: BoxDecoration(
        color: asDrawer ? p.overlayBg : p.sidebarBg,
        border: Border(
          right: BorderSide(color: p.hairline, width: 0.9),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          KitWindowHandle(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 12, 10),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      kitTr(context, 'Desktop Settings'),
                      style: kitSettingsChromeType(
                        context,
                        16,
                        FontWeight.w700,
                        p.textPrimary,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  ?headerAction,
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: KitSettingsSearchBar(
              controller: searchController,
              focusNode: searchFocusNode,
              hint: zh ? '搜索设置...' : 'Search settings...',
              textStyle: kitSettingsChromeType(
                context,
                12.5,
                FontWeight.w400,
                p.textPrimary,
              ),
              hintStyle: kitSettingsChromeType(
                context,
                12.5,
                FontWeight.w400,
                p.textTertiary,
              ),
              onClear: searchController.clear,
              onSubmitted: (_) {
                if (searchMatches.isNotEmpty) {
                  final first = searchMatches.first;
                  onSelectPage(
                    first.pageId,
                    tabId: first.item.tabId,
                    focusId: first.item.focusId,
                    closeDrawer: asDrawer,
                  );
                } else if (filtered.isNotEmpty) {
                  onSelectPage(filtered.first.id, closeDrawer: asDrawer);
                }
              },
            ),
          ),
          Expanded(
            child: filtered.isEmpty && searchMatches.isEmpty
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
                    child: KitSettingsEmptyState(
                      icon: Icons.search_off_rounded,
                      title: zh ? '未找到相关设置' : 'No matching settings',
                      subtitle: zh
                          ? '换个关键词试试'
                          : 'Try a different search term',
                      primaryLabel: zh ? '清除搜索' : 'Clear Search',
                      onPrimaryTap: searchController.clear,
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (hasQuery && searchMatches.isNotEmpty) ...<Widget>[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 2, 12, 5),
                            child: Text(
                              zh ? '匹配设置项' : 'Settings',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: kitSettingsChromeType(
                                context,
                                11,
                                FontWeight.w600,
                                p.textTertiary,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                          for (final hit in searchMatches)
                            if (pageById[hit.pageId] case final target?)
                              KitSettingsSearchHitTile(
                                label: hit.item.displayLabel(chinese: zh),
                                breadcrumb:
                                    hit.item
                                        .displaySection(chinese: zh)
                                        .isNotEmpty
                                    ? '${titleOf(context, target)} / ${hit.item.displaySection(chinese: zh)}'
                                    : titleOf(context, target),
                                icon: target.icon,
                                colour: target.colour,
                                onTap: () => onSelectPage(
                                  hit.pageId,
                                  tabId: hit.item.tabId,
                                  focusId: hit.item.focusId,
                                  closeDrawer: asDrawer,
                                ),
                              ),
                          if (filtered.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                              child: Container(height: 0.85, color: p.hairline),
                            ),
                        ],
                        for (final (at, entry) in filtered.indexed) ...<Widget>[
                          if (at > 0 &&
                              groupOf(context, entry) !=
                                  groupOf(context, filtered[at - 1]))
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                              child: Container(
                                height: 0.85,
                                color: p.hairline,
                              ),
                            ),
                          if (groupOf(context, entry).trim().isNotEmpty &&
                              (at == 0 ||
                                  groupOf(context, entry) !=
                                      groupOf(context, filtered[at - 1])))
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 4, 12, 5),
                              child: Text(
                                groupOf(context, entry),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: kitSettingsChromeType(
                                  context,
                                  11,
                                  FontWeight.w700,
                                  p.textSecondary,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                          Builder(
                            builder: (context) {
                              final label = titleOf(context, entry);
                              final combinedSearchItems = <KitSettingsSearchItem>[
                                ...entry.searchItems,
                                for (final se
                                    in kitSettingSchema.forSection(entry.id))
                                  se.toSearchItem(),
                              ];
                              final bestHit = hasQuery
                                  ? kitBestSearchMatchForPage(
                                      combinedSearchItems,
                                      query,
                                      pageTitle: label,
                                      pageGroup: groupOf(context, entry),
                                    )
                                  : null;
                              final foundLabel = bestHit?.displayLabel(
                                chinese: zh,
                              );
                              final children = hasQuery
                                  ? const <KitSettingsSidebarChild>[]
                                  : (entry.sidebarChildrenBuilder?.call(
                                          context,
                                        ) ??
                                        const <KitSettingsSidebarChild>[]);
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  Row(
                                    children: <Widget>[
                                      Expanded(
                                        child: KitSettingsSidebarItem(
                                          label: label,
                                          icon: entry.icon,
                                          colour: entry.colour,
                                          selected: entry.id == activePage.id,
                                          found: foundLabel,
                                          foundStyle: kitSettingsChromeType(
                                            context,
                                            11,
                                            FontWeight.w400,
                                            p.textTertiary,
                                          ),
                                          style: kitSettingsChromeType(
                                            context,
                                            13,
                                            entry.id == activePage.id
                                                ? FontWeight.w600
                                                : FontWeight.w400,
                                            entry.id == activePage.id
                                                ? p.accent
                                                : p.textPrimary,
                                          ),
                                          onTap: () => onSelectPage(
                                            entry.id,
                                            tabId: bestHit?.tabId,
                                            focusId: bestHit?.focusId,
                                            closeDrawer: asDrawer,
                                          ),
                                        ),
                                      ),
                                      if (!hasQuery &&
                                          entry.onAddSidebarChild != null)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            right: 8,
                                          ),
                                          child: Pressable(
                                            onTap: entry.onAddSidebarChild,
                                            scale: Pressable.small,
                                            wash: true,
                                            semanticLabel:
                                                zh ? '新建实例' : 'Add instance',
                                            shape: BorderRadius.circular(
                                              look.corner(6),
                                            ),
                                            child: Padding(
                                              padding: const EdgeInsets.all(4),
                                              child: Icon(
                                                Icons.add_rounded,
                                                size: 14,
                                                color: p.textSecondary,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  for (final child in children)
                                    _SidebarChildRow(child: child),
                                ],
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
          Container(height: 1, color: p.hairline),
          if (kitSettingsHostSystemSettingsOpener != null)
            _HostSystemSettingsShortcut(
              zh: zh,
              onTap: kitSettingsHostSystemSettingsOpener!,
            ),
          KitSettingsEditFooter(onEnteredEdit: onEnteredEdit),
        ],
      ),
    );
  }
}

class _HostSystemSettingsShortcut extends StatelessWidget {
  const _HostSystemSettingsShortcut({required this.zh, required this.onTap});

  final bool zh;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = KitSettingsThemePalette.of(context);
    final look = KitStyle.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      child: Pressable(
        onTap: onTap,
        scale: 0.985,
        wash: true,
        semanticLabel: zh ? '系统设置' : 'System Settings',
        shape: BorderRadius.circular(look.corner(8)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            children: <Widget>[
              Icon(Icons.tune_rounded, size: 14, color: p.textSecondary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  zh ? '系统设置' : 'System Settings',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: kitSettingsChromeType(
                    context,
                    12.5,
                    FontWeight.w500,
                    p.textSecondary,
                  ),
                ),
              ),
              Icon(Icons.north_east_rounded, size: 13, color: p.textTertiary),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarChildRow extends StatelessWidget {
  const _SidebarChildRow({required this.child});

  final KitSettingsSidebarChild child;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final look = KitStyle.of(context);
    final colors = theme.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(26, 1, 10, 1),
      child: Pressable(
        onTap: child.onTap,
        scale: 0.98,
        wash: true,
        semanticLabel: child.label,
        semanticSelected: child.selected,
        shape: BorderRadius.circular(look.corner(7)),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: child.selected
                ? look.accent(theme).withValues(alpha: 0.14)
                : null,
            borderRadius: BorderRadius.circular(look.corner(7)),
          ),
          child: Row(
            children: <Widget>[
              Icon(
                child.icon,
                size: 12.5,
                color: child.selected ? look.accent(theme) : colors.textTertiary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  child.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: kitSettingsChromeType(
                    context,
                    11.5,
                    child.selected ? FontWeight.w600 : FontWeight.w400,
                    child.selected ? look.accent(theme) : colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
