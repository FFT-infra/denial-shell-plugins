/// The order of the pages and extensible groups in the shell's settings
/// window, kept free of Flutter so it runs as an ordinary Dart test.
///
/// Pages are sorted by [orderOf], lowest first. Pages with the same order
/// stay as they were given, which is the order their plugins registered
/// them in.
library;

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

/// Legacy page id aliases kept for debug remotes, shortcuts, and deep links
/// after consolidating fragmented settings pages.
const Map<String, String> kitSettingsPageAliases = <String, String>{
  'bar.clock': 'bar.items',
  'dock.visibility': 'dock.behavior',
  'dock.clicks': 'dock.behavior',
  'dock.windows': 'dock.behavior',
  'dock.appearance': 'dock.style',
  'dock.backplate': 'dock.style',
  'dock.markers': 'dock.style',
  'dock.layout': 'dock.content',
  'dock.folders': 'dock.content',
};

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
    KitSettingsGroup(id: 'shell', label: 'General', order: 50),
    KitSettingsGroup(id: 'bar', label: 'Menu Bar', order: 100),
    KitSettingsGroup(id: 'dock', label: 'Dock', order: 200),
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
  final exact = ids.indexOf(wanted);
  if (exact >= 0) return exact;
  final mapped = aliases[wanted];
  if (mapped != null) {
    final aliasIndex = ids.indexOf(mapped);
    if (aliasIndex >= 0) return aliasIndex;
  }
  final group = ids.indexWhere(
    (id) =>
        id.startsWith('$wanted.') ||
        (groupOf != null && groupOf(id) == wanted),
  );
  return group >= 0 ? group : 0;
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

/// Keeps only the pages in [pages] matching every word in [query] against
/// their title, group, or search keywords. Empty queries keep everything.
List<T> kitFilterPages<T>(
  Iterable<T> pages,
  String query, {
  required String Function(T page) titleOf,
  String Function(T page)? groupOf,
  Iterable<String> Function(T page)? keywordsOf,
}) {
  final terms = query
      .trim()
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((term) => term.isNotEmpty)
      .toList();
  if (terms.isEmpty) return List<T>.of(pages);
  return <T>[
    for (final page in pages)
      if (_matchesPage(
        terms,
        title: titleOf(page),
        group: groupOf?.call(page) ?? '',
        keywords: keywordsOf?.call(page) ?? const <String>[],
      ))
        page,
  ];
}

bool _matchesPage(
  List<String> terms, {
  required String title,
  required String group,
  required Iterable<String> keywords,
}) {
  final haystack = <String>[title, group, ...keywords].join(' ').toLowerCase();
  for (final term in terms) {
    if (!haystack.contains(term)) return false;
  }
  return true;
}
