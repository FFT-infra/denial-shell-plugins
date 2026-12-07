import 'dart:math' as math;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'kit_l10n.dart';
import 'kit_layer.dart';
import 'kit_motion.dart';
import 'kit_settings_order.dart';
import 'kit_store.dart';
import 'kit_style.dart';
import 'src/kit_settings_chrome.dart';

export 'kit_settings_order.dart'
    show
        KitSettingsSearchItem,
        KitSettingsSearchMatch,
        KitSettingsTarget,
        kitCanonicalSettingsHubIds;

/// One page of the shell's settings window.
///
/// The plugins of the shell may not import one another, yet their settings
/// belong in one window. Each plugin registers its pages here; the window
/// lists whatever is registered, so with one plugin running it holds that
/// plugin's pages and nothing else.
@immutable
class KitSettingsPage {
  const KitSettingsPage({
    required this.id,
    required this.title,
    required this.icon,
    required this.builder,
    this.groupId,
    this.group,
    this.subtitle,
    this.keywords = const <String>[],
    this.searchItems = const <KitSettingsSearchItem>[],
    this.order = 500,
    this.colour = const Color(0xff8e8e93),
    this.readable = true,
  });

  /// `plugin.page`, such as `shell.home` or `shell.dock`.
  final String id;

  /// Optional canonical sidebar group identifier (e.g. `desktop`, `system`,
  /// or a third-party plugin group id). Defaults to the prefix before `.`.
  final String? groupId;

  /// The page's name in the shell's language.
  final String Function(BuildContext context) title;

  /// Optional sidebar section header for grouping related pages.
  final String Function(BuildContext context)? group;

  /// Optional short description shown below the page heading.
  final String Function(BuildContext context)? subtitle;

  /// Additional words matched by the sidebar search box.
  final List<String> keywords;

  /// Pure-Dart declarative search metadata entries for instant, zero-lag
  /// bilingual search and direct sub-tab / focus navigation.
  final List<KitSettingsSearchItem> searchItems;

  /// Retained for source compatibility only; search uses declarative
  /// [searchItems] and [keywords] with zero offstage widget-tree scraping.
  final bool readable;
  final IconData icon;

  /// The plate under the icon in the sidebar and page header.
  final Color colour;

  /// Where the page stands in the sidebar, lowest first.
  final int order;

  /// The page itself, filling the room beside the sidebar. It scrolls on its
  /// own when it is longer than the window.
  final WidgetBuilder builder;
}

/// Every settings page the running plugins offer, in sidebar order.
final KitSettingsPages kitSettingsPages = KitSettingsPages._();

class KitSettingsPages extends ChangeNotifier {
  KitSettingsPages._();

  final List<KitSettingsPage> _pages = <KitSettingsPage>[];

  List<KitSettingsPage> get pages =>
      kitOrderPages(_pages, orderOf: (page) => page.order);

  /// Adds [pages], replacing any registered under the same id. Safe to call
  /// again with the same pages.
  void register(Iterable<KitSettingsPage> pages) {
    if (kitMergePages(_pages, pages, idOf: (page) => page.id)) {
      notifyListeners();
    }
  }

  /// Registers a custom sidebar group label for [groupId] so third-party
  /// plugins can group pages cleanly without modifying `denial_design`.
  void registerGroup(String groupId, {required String label, int order = 500}) {
    kitSettingsGroups.register(groupId, label: label, order: order);
  }
}

/// The popup key of the shell's settings window. A host that must know
/// whether the window is open looks for it among the shell's popups.
const String kitSettingsKey = 'denial_shell.settings';

const double _settingsWidth = 980;
const double _settingsHeight = 700;
const double _settingsMinWidth = 680;
const double _settingsMinHeight = 480;
const double _sidebarWidth = 228;
const double _drawerCollapseWidth = 840;

int _routeNonce = 0;

/// Raw page id last requested (used for exact-id lookup before alias fallback).
final ValueNotifier<String?> _wantedRaw = ValueNotifier<String?>(null);

/// Active deep-link navigation target (`pageId`, optional `tabId` & `focusId`).
/// Hub pages listen to this notifier to switch sub-tabs or focus an item.
final ValueNotifier<KitSettingsTarget?> kitSettingsRoute =
    ValueNotifier<KitSettingsTarget?>(null);

/// Returns the requested sub-tab id for [pageId], if the active route targets it.
String? kitSettingsActiveTab(String pageId) {
  final route = kitSettingsRoute.value;
  return route != null && route.pageId == pageId ? route.tabId : null;
}

/// Returns the requested focus id for [pageId], if the active route targets it.
String? kitSettingsActiveFocus(String pageId) {
  final route = kitSettingsRoute.value;
  return route != null && route.pageId == pageId ? route.focusId : null;
}

void _publishNavigation(String? pageId, {String? tab, String? focusId}) {
  _routeNonce++;
  _wantedRaw.value = pageId;
  kitSettingsRoute.value = kitResolveSettingsTarget(
    pageId,
    tab: tab,
    focusId: focusId,
    nonce: _routeNonce,
  );
}

/// Switches an already-open shell settings window to [pageId] and optional
/// [tab] / [focusId] (supporting `page#tab` syntax and all legacy aliases).
void openKitSettingsPage(String pageId, {String? tab, String? focusId}) {
  _publishNavigation(pageId, tab: tab, focusId: focusId);
}

/// Closes the active shell settings window if one is mounted and not already
/// dismissing. Returns whether a window was closed.
bool closeKitSettings() {
  final active = _activeSettingsWindow;
  if (active == null || active._closing) return false;
  active._closeWindow();
  return true;
}

/// Opens the shell's settings window at [page] (and optional [tab] / [focusId]).
/// An already-open window switches directly to the target page and sub-tab.
void showKitSettings({
  required WidgetRef ref,
  String? page,
  String? tab,
  String? focusId,
}) {
  if (page != null || tab != null || focusId != null) {
    _publishNavigation(page, tab: tab, focusId: focusId);
  }
  if (_activeSettingsWindow != null && !_activeSettingsWindow!._closing) {
    return;
  }
  final sceneWidth = MediaQuery.maybeSizeOf(ref.context)?.width ?? 1440.0;
  showKitDialog(
    ref: ref,
    width: math.max(_settingsWidth, sceneWidth - 32),
    radius: 24,
    keyName: kitSettingsKey,
    debugLabel: 'Desktop settings',
    builder: (context, close) => _KitSettingsWindow(
      onClose: close,
      maxWidth: MediaQuery.sizeOf(context).width - 48,
      maxHeight: MediaQuery.sizeOf(context).height - 80,
    ),
  );
}

_KitSettingsWindowState? _activeSettingsWindow;

class _KitSettingsWindow extends StatefulWidget {
  const _KitSettingsWindow({
    required this.onClose,
    required this.maxWidth,
    required this.maxHeight,
  });

  final VoidCallback onClose;
  final double maxWidth;
  final double maxHeight;

  @override
  State<_KitSettingsWindow> createState() => _KitSettingsWindowState();
}

class _KitSettingsWindowState extends State<_KitSettingsWindow> {
  String? _page = _wantedRaw.value ?? kitSettingsRoute.value?.pageId;
  final TextEditingController _search = TextEditingController();
  String _query = '';
  bool _closing = false;
  bool _drawerOpen = false;

  late double _winWidth = _readDim(
    'settingsWidth',
    _settingsWidth,
    min: _settingsMinWidth,
    max: math.max(_settingsMinWidth, widget.maxWidth),
  );
  late double _winHeight = _readDim(
    'settingsHeight',
    _settingsHeight,
    min: _settingsMinHeight,
    max: math.max(_settingsMinHeight, widget.maxHeight),
  );

  static double _readDim(
    String key,
    double fallback, {
    required double min,
    required double max,
  }) {
    final v = kitStore.read()[key];
    final raw = v is num && v.isFinite ? v.toDouble() : fallback;
    return raw.clamp(min, max).toDouble();
  }

  void _closeWindow() {
    _closing = true;
    widget.onClose();
  }

  void _resizeBy(double dx, double dy) {
    final maxW = math.max(_settingsMinWidth, widget.maxWidth);
    final maxH = math.max(_settingsMinHeight, widget.maxHeight);
    setState(() {
      _winWidth = (_winWidth + dx).clamp(_settingsMinWidth, maxW).toDouble();
      _winHeight = (_winHeight + dy).clamp(_settingsMinHeight, maxH).toDouble();
      if (_winWidth >= _drawerCollapseWidth && _drawerOpen) {
        _drawerOpen = false;
      }
    });
  }

  void _persistSize() {
    kitStore.put('settingsWidth', _winWidth.roundToDouble());
    kitStore.put('settingsHeight', _winHeight.roundToDouble());
  }

  @override
  void initState() {
    super.initState();
    _activeSettingsWindow = this;
    kitSettingsRoute.addListener(_turn);
    kitSettingsPages.addListener(_changed);
    kitSettingsGroups.addListener(_changed);
    _search.addListener(_searched);
  }

  @override
  void dispose() {
    if (identical(_activeSettingsWindow, this)) {
      _activeSettingsWindow = null;
    }
    kitSettingsRoute.removeListener(_turn);
    kitSettingsPages.removeListener(_changed);
    kitSettingsGroups.removeListener(_changed);
    _search
      ..removeListener(_searched)
      ..dispose();
    super.dispose();
  }

  void _searched() {
    final next = _search.text;
    if (next == _query || !mounted) return;
    setState(() => _query = next);
  }

  void _turn() {
    if (!mounted) return;
    setState(() {
      _page = _wantedRaw.value ?? kitSettingsRoute.value?.pageId;
    });
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _selectPage(
    String pageId, {
    String? tabId,
    String? focusId,
    bool closeDrawer = false,
  }) {
    _publishNavigation(pageId, tab: tabId, focusId: focusId);
    setState(() {
      _page = pageId;
      if (closeDrawer) _drawerOpen = false;
    });
  }

  String _groupOf(BuildContext context, KitSettingsPage entry) {
    final explicit = entry.group?.call(context);
    if (explicit != null) return explicit;
    final gid = kitSettingsGroupId(entry.id, groupId: entry.groupId);
    return kitTr(context, kitSettingsGroups.labelFor(gid));
  }

  @override
  Widget build(BuildContext context) {
    final allPages = kitSettingsPages.pages;
    final width = _winWidth
        .clamp(_settingsMinWidth, math.max(_settingsMinWidth, widget.maxWidth))
        .toDouble();
    final height = _winHeight
        .clamp(
          _settingsMinHeight,
          math.max(_settingsMinHeight, widget.maxHeight),
        )
        .toDouble();
    if (allPages.isEmpty) {
      return SizedBox(width: width, height: math.min(160, height));
    }

    final zh = kitIsChinese(context);
    final collapsed = width < _drawerCollapseWidth;
    final hasQuery = _query.trim().isNotEmpty;

    final filtered = kitFilterPages<KitSettingsPage>(
      allPages,
      _query,
      titleOf: (entry) => entry.title(context),
      groupOf: (entry) => _groupOf(context, entry),
      keywordsOf: (entry) => <String>[
        ...entry.keywords,
        if (entry.subtitle != null) entry.subtitle!(context),
      ],
      searchItemsOf: (entry) => entry.searchItems,
    );

    final searchMatches = hasQuery
        ? kitSearchSettingsItems<KitSettingsPage>(
            allPages,
            _query,
            idOf: (p) => p.id,
            titleOf: (p) => p.title(context),
            groupOf: (p) => _groupOf(context, p),
            searchItemsOf: (p) => p.searchItems,
            limit: 12,
          )
        : const <KitSettingsSearchMatch>[];

    final pageById = <String, KitSettingsPage>{
      for (final p in allPages) p.id: p,
    };
    final ids = <String>[for (final p in allPages) p.id];
    final groupById = <String, String>{
      for (final p in allPages)
        p.id: kitSettingsGroupId(p.id, groupId: p.groupId),
    };
    final chosen =
        allPages[kitPageIndex(ids, _page, groupOf: (id) => groupById[id])];
    final index = filtered.indexOf(chosen);
    final page = index >= 0 || filtered.isEmpty ? chosen : filtered.first;
    final subtitle = page.subtitle?.call(context);

    final layerScale = KitLayerSpace.maybeOf(context)?.scale ?? 1.0;
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          _window(
            context,
            filtered: filtered,
            searchMatches: searchMatches,
            pageById: pageById,
            page: page,
            subtitle: subtitle,
            collapsed: collapsed,
            zh: zh,
          ),
          KitSettingsResizeHandles(
            layerScale: layerScale,
            onResizeBy: _resizeBy,
            onPersistSize: _persistSize,
          ),
        ],
      ),
    );
  }

  Widget _buildSidebar(
    BuildContext context, {
    required List<KitSettingsPage> filtered,
    required List<KitSettingsSearchMatch> searchMatches,
    required Map<String, KitSettingsPage> pageById,
    required KitSettingsPage page,
    required bool asDrawer,
    required bool zh,
  }) {
    final theme = context.shellTheme;
    final look = KitStyle.of(context);
    final colors = theme.colors;
    final dark = theme.brightness == Brightness.dark;
    final hasQuery = _query.trim().isNotEmpty;

    return Container(
      width: _sidebarWidth,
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
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: KitSettingsSearchBar(
              controller: _search,
              hint: kitTr(context, 'Search settings'),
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
              onClear: () => _search.clear(),
            ),
          ),
          Expanded(
            child: filtered.isEmpty && searchMatches.isEmpty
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
                        for (final (at, entry) in filtered.indexed) ...<Widget>[
                          if (at == 0 ||
                              _groupOf(context, entry) !=
                                  _groupOf(context, filtered[at - 1]))
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                16,
                                at == 0 ? 4 : 14,
                                12,
                                5,
                              ),
                              child: Text(
                                _groupOf(context, entry),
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
                              final bestHit = hasQuery
                                  ? kitBestSearchMatchForPage(
                                      entry.searchItems,
                                      _query,
                                      pageTitle: entry.title(context),
                                      pageGroup: _groupOf(context, entry),
                                    )
                                  : null;
                              final foundLabel = bestHit?.displayLabel(
                                chinese: zh,
                              );
                              return KitSettingsSidebarItem(
                                label: entry.title(context),
                                icon: entry.icon,
                                colour: entry.colour,
                                selected: entry.id == page.id,
                                found: foundLabel,
                                foundStyle: kitSettingsChromeType(
                                  context,
                                  11,
                                  FontWeight.w400,
                                  entry.id == page.id
                                      ? look
                                            .onAccent(theme)
                                            .withValues(alpha: 0.82)
                                      : colors.textTertiary,
                                ),
                                style: kitSettingsChromeType(
                                  context,
                                  13,
                                  entry.id == page.id
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  entry.id == page.id
                                      ? look.onAccent(theme)
                                      : colors.textPrimary,
                                ),
                                onTap: () => _selectPage(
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
                                    ? '${target.title(context)} / ${hit.item.displaySection(chinese: zh)}'
                                    : target.title(context),
                                icon: target.icon,
                                colour: target.colour,
                                onTap: () => _selectPage(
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
          KitSettingsEditFooter(onEnteredEdit: _closeWindow),
        ],
      ),
    );
  }

  Widget _window(
    BuildContext context, {
    required List<KitSettingsPage> filtered,
    required List<KitSettingsSearchMatch> searchMatches,
    required Map<String, KitSettingsPage> pageById,
    required KitSettingsPage page,
    required String? subtitle,
    required bool collapsed,
    required bool zh,
  }) {
    final theme = context.shellTheme;
    final look = KitStyle.of(context);
    final colors = theme.colors;
    final dark = theme.brightness == Brightness.dark;
    final outerRadius = look.outer(theme, 20);

    final mainContent = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitWindowHandle(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 14, 16, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                if (collapsed) ...<Widget>[
                  KitSettingsDrawerToggle(
                    open: _drawerOpen,
                    onTap: () => setState(() => _drawerOpen = !_drawerOpen),
                  ),
                  const SizedBox(width: 10),
                ],
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: page.colour.withValues(alpha: dark ? 0.22 : 0.14),
                    borderRadius: BorderRadius.circular(look.corner(7)),
                    border: Border.all(
                      color: page.colour.withValues(alpha: 0.35),
                      width: 0.8,
                    ),
                  ),
                  child: Icon(page.icon, size: 15, color: page.colour),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        page.title(context),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: kitSettingsChromeType(
                          context,
                          16,
                          FontWeight.w700,
                          colors.textPrimary,
                        ),
                      ),
                      if (subtitle != null) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: kitSettingsChromeType(
                            context,
                            12,
                            FontWeight.w400,
                            colors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                KitSettingsCloseButton(onTap: _closeWindow),
              ],
            ),
          ),
        ),
        SizedBox(
          height: 1,
          child: ColoredBox(
            color: colors.textPrimary.withValues(alpha: dark ? 0.08 : 0.09),
          ),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: KitMotion.duration(context, KitMotion.turn),
            layoutBuilder: (current, previous) => Stack(
              fit: StackFit.expand,
              children: <Widget>[...previous, ?current],
            ),
            child: KeyedSubtree(
              key: ValueKey<String>(page.id),
              child: page.builder(context),
            ),
          ),
        ),
      ],
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(outerRadius),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (!collapsed)
                _buildSidebar(
                  context,
                  filtered: filtered,
                  searchMatches: searchMatches,
                  pageById: pageById,
                  page: page,
                  asDrawer: false,
                  zh: zh,
                ),
              Expanded(child: mainContent),
            ],
          ),
          if (collapsed && _drawerOpen) ...<Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _drawerOpen = false),
                child: ColoredBox(
                  color: const Color(0xff000000).withValues(
                    alpha: dark ? 0.42 : 0.22,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: _sidebarWidth,
              child: _buildSidebar(
                context,
                filtered: filtered,
                searchMatches: searchMatches,
                pageById: pageById,
                page: page,
                asDrawer: true,
                zh: zh,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
