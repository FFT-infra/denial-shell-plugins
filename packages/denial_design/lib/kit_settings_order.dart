/// The order, aliases, declarative search index, and extensible groups of the
/// shell's settings window, kept free of Flutter so it runs as an ordinary
/// pure-Dart test.
///
/// Pages are sorted by [orderOf], lowest first. Pages with the same order
/// stay as they were given, which is the order their plugins registered
/// them in.
library;

export 'src/kit_settings_toggle_registry.dart';

List<T> kitOrderPages<T>(
  Iterable<T> pages, {
  required int Function(T page) orderOf,
}) {
  final indexed = <(int, T)>[
    for (final (index, page) in pages.indexed) (index, page),
  ];
  indexed.sort((a, b) {
    final byOrder = orderOf(a.$2).compareTo(orderOf(b.$2));
    return byOrder != 0 ? byOrder : a.$1.compareTo(b.$1);
  });
  return <T>[for (final (_, page) in indexed) page];
}

/// The 8 canonical top-level hubs in Shell Settings under 3 groups
/// (`appearance`, `interaction`, and `tools`), designed so the entire 210px
/// sidebar remains scannable at the 480px minimum height while separating
/// daily desktop configuration from the Studio workbench.
const List<String> kitCanonicalSettingsHubIds = <String>[
  'shell.home',
  'shell.appearance',
  'shell.bar',
  'shell.dock',
  'shell.displays_windows',
  'shell.notifications',
  'shell.system',
  'shell.extensions',
];

/// Legacy page id aliases kept for IPC commands, shortcuts, and deep links
/// across all previous and current settings hub layouts.
const Map<String, String> kitSettingsPageAliases = <String, String>{
  'shell.presets': 'shell.home',
  'shell.snapshots': 'shell.home',
  'bar.appearance': 'shell.appearance',
  'bar.look': 'shell.appearance',
  'shell.wallpaper': 'shell.appearance',
  'shell.motion': 'shell.appearance',
  'shell.templates': 'shell.appearance',
  'bar.surfaces': 'shell.bar',
  'bar.layout': 'shell.bar',
  'bar.items': 'shell.bar',
  'bar.clock': 'shell.bar',
  'bar.island': 'shell.bar',
  'bar.workspaces': 'shell.bar',
  'dock.behavior': 'shell.dock',
  'dock.visibility': 'shell.dock',
  'dock.clicks': 'shell.dock',
  'dock.windows': 'shell.dock',
  'dock.style': 'shell.dock',
  'dock.appearance': 'shell.dock',
  'dock.backplate': 'shell.dock',
  'dock.markers': 'shell.dock',
  'dock.content': 'shell.dock',
  'dock.items': 'shell.dock',
  'dock.layout': 'shell.dock',
  'dock.folders': 'shell.dock',
  'shell.displays': 'shell.displays_windows',
  'shell.windows': 'shell.displays_windows',
  'shell.window_rules': 'shell.displays_windows',
  'shell.hot_corners': 'shell.displays_windows',
  'shell.color': 'shell.displays_windows',
  'shell.control_center': 'shell.notifications',
  'shell.cc': 'shell.notifications',
  'shell.dnd': 'shell.notifications',
  'shell.calendar_subscriptions': 'shell.notifications',
  'panel.notifications': 'shell.notifications',
  'shell.notification_center': 'shell.notifications',
  'shell.launcher': 'shell.system',
  'shell.omni': 'shell.system',
  'shell.screenshot': 'shell.system',
  'shell.language': 'shell.system',
  'shell.reset': 'shell.system',
  'shell.scripts': 'shell.extensions',
  'shell.modules': 'shell.extensions',
  'shell.panels': 'shell.extensions',
  'shell.automation': 'shell.system',
  'shell.display': 'shell.system',
  'shell.network': 'shell.system',
};

/// Default sub-tab ids resolved automatically when opening a legacy page alias
/// (e.g. `bar.look` opens `shell.appearance` directly on the `material` tab).
const Map<String, String> kitSettingsPageTabAliases = <String, String>{
  'shell.presets': 'gallery',
  'shell.snapshots': 'snapshots',
  'bar.appearance': 'material',
  'bar.look': 'material',
  'shell.wallpaper': 'wallpaper',
  'shell.motion': 'motion',
  'shell.templates': 'templates',
  'bar.surfaces': 'surfaces',
  'bar.layout': 'layout',
  'bar.items': 'items',
  'bar.clock': 'items',
  'bar.island': 'island',
  'bar.workspaces': 'island',
  'dock.behavior': 'behavior',
  'dock.visibility': 'behavior',
  'dock.clicks': 'behavior',
  'dock.windows': 'behavior',
  'dock.style': 'style',
  'dock.appearance': 'style',
  'dock.backplate': 'style',
  'dock.markers': 'style',
  'dock.content': 'content',
  'dock.items': 'content',
  'dock.layout': 'content',
  'dock.folders': 'content',
  'shell.displays': 'layout',
  'shell.windows': 'windows',
  'shell.window_rules': 'windows',
  'shell.hot_corners': 'corners',
  'shell.color': 'color',
  'shell.control_center': 'tiles',
  'shell.cc': 'tiles',
  'shell.dnd': 'rules',
  'shell.calendar_subscriptions': 'calendar',
  'panel.notifications': 'rules',
  'shell.notification_center': 'rules',
  'shell.launcher': 'automation',
  'shell.omni': 'automation',
  'shell.screenshot': 'display',
  'shell.language': 'automation',
  'shell.reset': 'display',
  'shell.scripts': 'packs',
  'shell.modules': 'studio',
  'shell.panels': 'panels',
  'shell.automation': 'automation',
  'shell.display': 'display',
  'shell.network': 'network',
};

/// Pure-Dart declarative search metadata item registered on a settings page.
///
/// Replaces offstage widget-tree scraping so every hub (including Look/Material
/// and Module Studio) is 100% searchable with zero first-keystroke lag and can
/// jump directly to a specific sub-tab and optional focus target.
class KitSettingsSearchItem {
  const KitSettingsSearchItem({
    required this.label,
    required this.zhLabel,
    this.section = '',
    this.zhSection = '',
    this.tabId,
    this.focusId,
    this.keywords = const <String>[],
  });

  final String label;
  final String zhLabel;
  final String section;
  final String zhSection;
  final String? tabId;
  final String? focusId;
  final List<String> keywords;

  String displayLabel({required bool chinese}) =>
      chinese && zhLabel.isNotEmpty ? zhLabel : label;

  String displaySection({required bool chinese}) =>
      chinese && zhSection.isNotEmpty ? zhSection : section;
}

/// Ranked declarative search match pointing to a target hub, sub-tab, and item.
class KitSettingsSearchMatch {
  const KitSettingsSearchMatch({
    required this.pageId,
    required this.item,
    required this.score,
  });

  final String pageId;
  final KitSettingsSearchItem item;
  final int score;
}

/// Resolved settings deep-link navigation request (canonical page, tab, focus).
class KitSettingsTarget {
  const KitSettingsTarget({
    required this.pageId,
    this.tabId,
    this.focusId,
    this.nonce = 0,
  });

  final String pageId;
  final String? tabId;
  final String? focusId;
  final int nonce;
}

/// Resolves a raw page request (supporting `page#tab` syntax, legacy aliases,
/// and explicit [tab] / [focusId] overrides) into a canonical target.
KitSettingsTarget? kitResolveSettingsTarget(
  String? rawPage, {
  String? tab,
  String? focusId,
  int nonce = 0,
  Map<String, String> aliases = kitSettingsPageAliases,
  Map<String, String> tabAliases = kitSettingsPageTabAliases,
}) {
  if (rawPage == null) return null;
  final trimmed = rawPage.trim();
  if (trimmed.isEmpty) return null;

  String baseId = trimmed;
  String? hashTab;
  final hashIdx = trimmed.indexOf('#');
  if (hashIdx > 0) {
    baseId = trimmed.substring(0, hashIdx).trim();
    final after = trimmed.substring(hashIdx + 1).trim();
    if (after.isNotEmpty) hashTab = after;
  }

  final mappedPage = aliases[baseId] ?? baseId;
  final resolvedTab = (tab != null && tab.trim().isNotEmpty)
      ? tab.trim()
      : (hashTab ?? tabAliases[baseId]);
  final resolvedFocus = (focusId != null && focusId.trim().isNotEmpty)
      ? focusId.trim()
      : null;

  return KitSettingsTarget(
    pageId: mappedPage,
    tabId: resolvedTab,
    focusId: resolvedFocus,
    nonce: nonce,
  );
}

/// Metadata for an extensible settings sidebar group.
class KitSettingsGroup {
  const KitSettingsGroup({
    required this.id,
    required this.label,
    this.order = 500,
  });

  final String id;
  final String label;
  final int order;
}

/// Pure-Dart registry of settings sidebar groups so any plugin can declare
/// custom groups without editing a closed switch statement in `kit_settings.dart`.
class KitSettingsGroupRegistry {
  KitSettingsGroupRegistry() {
    for (final group in defaults) {
      _groups[group.id] = group;
    }
  }

  static const List<KitSettingsGroup> defaults = <KitSettingsGroup>[
    KitSettingsGroup(
      id: 'appearance',
      label: 'Appearance & Desktop',
      order: 10,
    ),
    KitSettingsGroup(id: 'desktop', label: 'Desktop', order: 40),
    KitSettingsGroup(id: 'shell', label: 'General', order: 50),
    KitSettingsGroup(id: 'bar', label: 'Menu Bar', order: 100),
    KitSettingsGroup(
      id: 'interaction',
      label: 'Displays & Interaction',
      order: 120,
    ),
    KitSettingsGroup(id: 'system', label: 'Extensions & System', order: 160),
    KitSettingsGroup(id: 'dock', label: 'Dock', order: 200),
    KitSettingsGroup(id: 'tools', label: 'Tools & Extensions', order: 220),
  ];

  final Map<String, KitSettingsGroup> _groups = <String, KitSettingsGroup>{};
  final List<void Function()> _listeners = <void Function()>[];

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  List<KitSettingsGroup> get all =>
      kitOrderPages(_groups.values, orderOf: (g) => g.order);

  KitSettingsGroup? byId(String id) => _groups[id];

  /// Registers or updates a sidebar group [id] with display [label].
  void register(String id, {required String label, int order = 500}) {
    if (id.isEmpty) return;
    final next = KitSettingsGroup(id: id, label: label, order: order);
    final prev = _groups[id];
    if (prev != null && prev.label == next.label && prev.order == next.order) {
      return;
    }
    _groups[id] = next;
    _notify();
  }

  /// Resolves the display label for [groupId], preserving unknown group IDs
  /// verbatim instead of mapping them to a closed default.
  String labelFor(String groupId) => _groups[groupId]?.label ?? groupId;

  /// Returns the registered sort order for [groupId], or [fallback].
  int orderFor(String groupId, {int fallback = 500}) =>
      _groups[groupId]?.order ?? fallback;
}

/// Shared settings group registry across Denial shell plugins.
final KitSettingsGroupRegistry kitSettingsGroups = KitSettingsGroupRegistry();

/// Extracts the canonical group id for [pageId], preferring an explicit
/// non-empty [groupId] and otherwise using the plugin prefix before `.`.
/// Unknown ids are preserved verbatim.
String kitSettingsGroupId(String pageId, {String? groupId}) {
  if (groupId != null && groupId.trim().isNotEmpty) {
    return groupId.trim();
  }
  final dot = pageId.indexOf('.');
  return dot <= 0 ? pageId : pageId.substring(0, dot);
}

/// Where the page called [wanted] is among [ids]. A page that is not there,
/// because its plugin is not running, opens the first one instead; an id
/// that names only a plugin or group, such as `dock`, opens that group's
/// first page. Legacy ids listed in [aliases] resolve transparently to their
/// canonical id.
int kitPageIndex(
  List<String> ids,
  String? wanted, {
  Map<String, String> aliases = kitSettingsPageAliases,
  String? Function(String id)? groupOf,
}) {
  if (wanted == null || ids.isEmpty) return 0;
  final hashIdx = wanted.indexOf('#');
  final clean = (hashIdx > 0 ? wanted.substring(0, hashIdx) : wanted).trim();
  if (clean.isEmpty) return 0;

  final exact = ids.indexOf(clean);
  if (exact >= 0) return exact;
  final mapped = aliases[clean];
  if (mapped != null) {
    final aliasIndex = ids.indexOf(mapped);
    if (aliasIndex >= 0) return aliasIndex;
  }
  final group = ids.indexWhere(
    (id) =>
        id.startsWith('$clean.') ||
        (groupOf != null && groupOf(id) == clean),
  );
  if (group >= 0) return group;
  // Plugin-level fallback when canonical hubs are active (e.g. 'dock' -> 'shell.dock').
  final hubShort = ids.indexOf('shell.$clean');
  return hubShort >= 0 ? hubShort : 0;
}

/// Adds [added] to [pages], each replacing the page that has its id and
/// keeping that page's place. Returns whether anything changed.
bool kitMergePages<T>(
  List<T> pages,
  Iterable<T> added, {
  required String Function(T page) idOf,
}) {
  var changed = false;
  for (final page in added) {
    final at = pages.indexWhere((existing) => idOf(existing) == idOf(page));
    if (at < 0) {
      pages.add(page);
      changed = true;
    } else if (!identical(pages[at], page)) {
      pages[at] = page;
      changed = true;
    }
  }
  return changed;
}

List<String> _queryTerms(String query) => query
    .trim()
    .toLowerCase()
    .split(RegExp(r'\s+'))
    .where((term) => term.isNotEmpty)
    .toList(growable: false);

/// Keeps only the pages in [pages] matching every word in [query] against
/// their title, group, keywords, or declarative [searchItemsOf]. Empty queries
/// keep everything.
List<T> kitFilterPages<T>(
  Iterable<T> pages,
  String query, {
  required String Function(T page) titleOf,
  String Function(T page)? groupOf,
  Iterable<String> Function(T page)? keywordsOf,
  Iterable<KitSettingsSearchItem> Function(T page)? searchItemsOf,
}) {
  final terms = _queryTerms(query);
  if (terms.isEmpty) return List<T>.of(pages);
  return <T>[
    for (final page in pages)
      if (_matchesPage(
        terms,
        title: titleOf(page),
        group: groupOf?.call(page) ?? '',
        keywords: keywordsOf?.call(page) ?? const <String>[],
        items: searchItemsOf?.call(page) ?? const <KitSettingsSearchItem>[],
      ))
        page,
  ];
}

/// Scores and returns matching declarative [KitSettingsSearchItem]s across
/// [pages] for instant search jump-to-tab navigation.
List<KitSettingsSearchMatch> kitSearchSettingsItems<T>(
  Iterable<T> pages,
  String query, {
  required String Function(T page) idOf,
  required String Function(T page) titleOf,
  String Function(T page)? groupOf,
  required Iterable<KitSettingsSearchItem> Function(T page) searchItemsOf,
  int limit = 24,
}) {
  final terms = _queryTerms(query);
  if (terms.isEmpty) return const <KitSettingsSearchMatch>[];
  final matches = <KitSettingsSearchMatch>[];
  for (final page in pages) {
    final pageId = idOf(page);
    final pageTitle = titleOf(page).toLowerCase();
    final pageGroup = (groupOf?.call(page) ?? '').toLowerCase();
    for (final item in searchItemsOf(page)) {
      final score = _scoreSearchItem(
        terms,
        item: item,
        pageTitle: pageTitle,
        pageGroup: pageGroup,
      );
      if (score > 0) {
        matches.add(
          KitSettingsSearchMatch(pageId: pageId, item: item, score: score),
        );
      }
    }
  }
  matches.sort((a, b) => b.score.compareTo(a.score));
  if (limit > 0 && matches.length > limit) {
    return matches.sublist(0, limit);
  }
  return matches;
}

/// Finds the highest-scoring declarative search item within a single page for
/// sidebar subtitle preview and direct sub-tab jump on click.
KitSettingsSearchItem? kitBestSearchMatchForPage(
  Iterable<KitSettingsSearchItem> items,
  String query, {
  String pageTitle = '',
  String pageGroup = '',
}) {
  final terms = _queryTerms(query);
  if (terms.isEmpty) return null;
  final titleLower = pageTitle.toLowerCase();
  final groupLower = pageGroup.toLowerCase();
  KitSettingsSearchItem? best;
  var bestScore = 0;
  for (final item in items) {
    final score = _scoreSearchItem(
      terms,
      item: item,
      pageTitle: titleLower,
      pageGroup: groupLower,
    );
    if (score > bestScore) {
      bestScore = score;
      best = item;
    }
  }
  return best;
}

int _scoreSearchItem(
  List<String> terms, {
  required KitSettingsSearchItem item,
  required String pageTitle,
  required String pageGroup,
}) {
  final labelEn = item.label.toLowerCase();
  final labelZh = item.zhLabel.toLowerCase();
  final secEn = item.section.toLowerCase();
  final secZh = item.zhSection.toLowerCase();
  final kw = item.keywords.join(' ').toLowerCase();
  final combined = '$labelEn $labelZh $secEn $secZh $kw $pageTitle $pageGroup';
  var score = 0;
  for (final term in terms) {
    if (!combined.contains(term)) return 0;
    if (labelEn == term || labelZh == term) {
      score += 40;
    } else if (labelEn.startsWith(term) || labelZh.startsWith(term)) {
      score += 24;
    } else if (labelEn.contains(term) || labelZh.contains(term)) {
      score += 16;
    } else if (secEn.contains(term) || secZh.contains(term)) {
      score += 10;
    } else if (kw.contains(term)) {
      score += 8;
    } else {
      score += 3;
    }
  }
  return score;
}

bool _matchesPage(
  List<String> terms, {
  required String title,
  required String group,
  required Iterable<String> keywords,
  required Iterable<KitSettingsSearchItem> items,
}) {
  final itemTokens = <String>[
    for (final item in items) ...<String>[
      item.label,
      item.zhLabel,
      item.section,
      item.zhSection,
      ...item.keywords,
    ],
  ];
  final haystack = <String>[
    title,
    group,
    ...keywords,
    ...itemTokens,
  ].join(' ').toLowerCase();
  for (final term in terms) {
    if (!haystack.contains(term)) return false;
  }
  return true;
}
