/// Pure-Dart registry of live boolean settings toggles that can be switched
/// directly inside Settings search results or Omni Launcher commands without
/// navigating into deep sub-pages.
library;

class KitSettingsToggleEntry {
  const KitSettingsToggleEntry({
    required this.id,
    required this.pageId,
    required this.label,
    required this.zhLabel,
    required this.read,
    required this.write,
    this.tabId,
    this.focusId,
    this.keywords = const <String>[],
  });

  final String id;
  final String pageId;
  final String? tabId;
  final String? focusId;
  final String label;
  final String zhLabel;
  final List<String> keywords;
  final bool Function() read;
  final void Function(bool value) write;

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return false;
    final en = label.toLowerCase();
    final zh = zhLabel.toLowerCase();
    if (en.contains(q) || zh.contains(q)) return true;
    if (zh.length >= 2 && q.contains(zh)) return true;
    for (final k in keywords) {
      final kw = k.toLowerCase();
      if (kw.contains(q) || (kw.length >= 2 && q.contains(kw))) return true;
    }
    return false;
  }
}

class KitSettingsToggleRegistry {
  final Map<String, KitSettingsToggleEntry> _entries =
      <String, KitSettingsToggleEntry>{};
  final List<void Function()> _listeners = <void Function()>[];

  List<KitSettingsToggleEntry> get all =>
      List<KitSettingsToggleEntry>.unmodifiable(_entries.values);

  KitSettingsToggleEntry? byId(String id) => _entries[id];

  void register(KitSettingsToggleEntry entry) {
    _entries[entry.id] = entry;
    _notify();
  }

  void registerAll(Iterable<KitSettingsToggleEntry> entries) {
    for (final entry in entries) {
      _entries[entry.id] = entry;
    }
    _notify();
  }

  void unregister(String id) {
    if (_entries.remove(id) != null) _notify();
  }

  List<KitSettingsToggleEntry> search(String query, {int limit = 8}) {
    final q = query.trim();
    if (q.isEmpty) return const <KitSettingsToggleEntry>[];
    final out = <KitSettingsToggleEntry>[];
    for (final entry in _entries.values) {
      if (entry.matches(q)) {
        out.add(entry);
        if (out.length >= limit) break;
      }
    }
    return out;
  }

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void _notify() {
    for (final fn in List<void Function()>.of(_listeners)) {
      fn();
    }
  }
}

/// Process-wide boolean quick-toggle registry shared by Settings Search and
/// Omni Launcher.
final KitSettingsToggleRegistry kitSettingsToggles =
    KitSettingsToggleRegistry();
