import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import '../kit_l10n.dart';
import '../kit_layer.dart';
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

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final look = KitStyle.of(context);
    final colors = theme.colors;
    final dark = theme.brightness == Brightness.dark;
    final hasQuery = query.trim().isNotEmpty;

    return Container(
      width: width,
      decoration: BoxDecoration(
        color: asDrawer
            ? colors.surfaceContainer.withValues(alpha: dark ? 0.96 : 0.97)
            : colors.textPrimary.withValues(alpha: dark ? 0.068 : 0.048),
        border: Border(
          right: BorderSide(
            color: colors.hairline.withValues(alpha: dark ? 0.72 : 0.85),
            width: 0.75,
          ),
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
                        16.5,
                        FontWeight.w700,
                        colors.textPrimary,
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
              hint: zh ? '搜索或按 Ctrl+K' : 'Search (Ctrl+K)',
              textStyle: kitSettingsChromeType(
                context,
                12.5,
                FontWeight.w400,
                colors.textPrimary,
              ),
              hintStyle: kitSettingsChromeType(
                context,
                12.5,
                FontWeight.w400,
                colors.textTertiary,
              ),
              onClear: searchController.clear,
            ),
          ),
          Expanded(
            child: filtered.isEmpty &&
                    searchMatches.isEmpty &&
                    commandPaletteOverlay == null
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
                    child: Text(
                      kitTr(context, 'No matching settings'),
                      style: kitSettingsChromeType(
                        context,
                        12.5,
                        FontWeight.w400,
                        colors.textTertiary,
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        ?commandPaletteOverlay,
                        for (final (at, entry) in filtered.indexed) ...<Widget>[
                          if (at == 0 ||
                              groupOf(context, entry) !=
                                  groupOf(context, filtered[at - 1]))
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                16,
                                at == 0 ? 4 : 14,
                                12,
                                5,
                              ),
                              child: Text(
                                groupOf(context, entry),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: kitSettingsChromeType(
                                  context,
                                  11,
                                  FontWeight.w700,
                                  colors.textSecondary.withValues(alpha: 0.85),
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                          Builder(
                            builder: (context) {
                              final label = titleOf(context, entry);
                              final bestHit = hasQuery
                                  ? kitBestSearchMatchForPage(
                                      entry.searchItems,
                                      query,
                                      pageTitle: label,
                                      pageGroup: groupOf(context, entry),
                                    )
                                  : null;
                              final foundLabel = bestHit?.displayLabel(
                                chinese: zh,
                              );
                              return KitSettingsSidebarItem(
                                label: label,
                                icon: entry.icon,
                                colour: entry.colour,
                                selected: entry.id == activePage.id,
                                found: foundLabel,
                                foundStyle: kitSettingsChromeType(
                                  context,
                                  11,
                                  FontWeight.w400,
                                  entry.id == activePage.id
                                      ? look
                                            .onAccent(theme)
                                            .withValues(alpha: 0.82)
                                      : colors.textTertiary,
                                ),
                                style: kitSettingsChromeType(
                                  context,
                                  13,
                                  entry.id == activePage.id
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  entry.id == activePage.id
                                      ? look.onAccent(theme)
                                      : colors.textPrimary,
                                ),
                                onTap: () => onSelectPage(
                                  entry.id,
                                  tabId: bestHit?.tabId,
                                  focusId: bestHit?.focusId,
                                  closeDrawer: asDrawer,
                                ),
                              );
                            },
                          ),
                        ],
                        if (hasQuery && searchMatches.isNotEmpty) ...<Widget>[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 12, 5),
                            child: Text(
                              kitTr(context, 'Matching Items'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: kitSettingsChromeType(
                                context,
                                11,
                                FontWeight.w700,
                                colors.textSecondary.withValues(alpha: 0.85),
                                letterSpacing: 0.3,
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
                        ],
                      ],
                    ),
                  ),
          ),
          Container(height: 1, color: colors.hairline),
          KitSettingsEditFooter(onEnteredEdit: onEnteredEdit),
        ],
      ),
    );
  }
}
