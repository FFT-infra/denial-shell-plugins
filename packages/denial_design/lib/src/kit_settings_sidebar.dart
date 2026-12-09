import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/material.dart' show Icons;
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
              hint: '${kitTr(context, 'Search settings')} (Ctrl+K)',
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
                          if (at > 0 &&
                              groupOf(context, entry) !=
                                  groupOf(context, filtered[at - 1]))
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                              child: Container(
                                height: 0.75,
                                color: colors.hairline.withValues(alpha: 0.7),
                              ),
                            ),
                          if (groupOf(context, entry).trim().isNotEmpty &&
                              (at == 0 ||
                                  groupOf(context, entry) !=
                                      groupOf(context, filtered[at - 1])))
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                16,
                                at == 0 ? 4 : 4,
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
                              final modCount = kitSettingSchema
                                  .modifiedCountForSection(entry.id);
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
                                        ),
                                      ),
                                      if (!hasQuery && modCount > 0)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            right: 8,
                                          ),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 1.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: look
                                                  .accent(theme)
                                                  .withValues(alpha: 0.16),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              '$modCount',
                                              style: kitSettingsChromeType(
                                                context,
                                                10.5,
                                                FontWeight.w600,
                                                look.accent(theme),
                                              ),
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
                                                color: colors.textSecondary,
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
          _StudioFooterButton(
            zh: zh,
            onTap: () => onSelectPage(
              'shell.extensions',
              tabId: 'studio',
              closeDrawer: asDrawer,
            ),
          ),
          KitSettingsEditFooter(onEnteredEdit: onEnteredEdit),
        ],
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

class _StudioFooterButton extends StatelessWidget {
  const _StudioFooterButton({required this.zh, required this.onTap});

  final bool zh;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final look = KitStyle.of(context);
    final accent = look.accent(theme);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
      child: Pressable(
        onTap: onTap,
        scale: 0.98,
        wash: true,
        semanticLabel: kitTr(context, 'Open Studio'),
        shape: BorderRadius.circular(look.corner(8)),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(look.corner(8)),
            border: Border.all(
              color: accent.withValues(alpha: 0.24),
              width: 0.8,
            ),
          ),
          child: Row(
            children: <Widget>[
              Icon(Icons.auto_awesome_rounded, size: 14, color: accent),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  kitTr(context, 'Open Studio'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: kitSettingsChromeType(
                    context,
                    12,
                    FontWeight.w600,
                    accent,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 14,
                color: accent.withValues(alpha: 0.8),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
