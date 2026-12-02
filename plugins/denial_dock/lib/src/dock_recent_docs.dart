import 'package:denial_shell_kit/kit_recent_docs.dart';

/// One recent local document associated with an application from
/// `~/.local/share/recently-used.xbel`.
class DockRecentDocument {
  const DockRecentDocument({
    required this.path,
    required this.name,
    required this.modified,
    required this.applications,
  });

  final String path;
  final String name;
  final DateTime modified;
  final List<String> applications;
}

/// Async parser and mtime-cached index for `~/.local/share/recently-used.xbel`,
/// backed by shared [KitRecentDocs].
abstract final class DockRecentDocs {
  static DockRecentDocument _wrap(KitRecentDocument doc) => DockRecentDocument(
    path: doc.path,
    name: doc.name,
    modified: doc.modified,
    applications: doc.applications,
  );

  /// Purely in-memory lookup of recent documents for an application.
  static List<DockRecentDocument> forAppCached({
    required String appId,
    required String name,
    int limit = 5,
  }) {
    final docs = KitRecentDocs.cached;
    if (docs.isEmpty) return const <DockRecentDocument>[];
    final wrapped = <DockRecentDocument>[
      for (final doc in docs)
        if (doc.applications.isNotEmpty) _wrap(doc),
    ];
    return filterForApp(wrapped, appId: appId, name: name, limit: limit);
  }

  /// Filters [docs] for entries matching [appId] or [name].
  /// Exposed for unit tests.
  static List<DockRecentDocument> filterForApp(
    List<DockRecentDocument> docs, {
    required String appId,
    required String name,
    int limit = 5,
  }) {
    if (docs.isEmpty || limit <= 0) return const <DockRecentDocument>[];
    final needles = _needles(appId, name);
    if (needles.isEmpty) return const <DockRecentDocument>[];
    final hits = <DockRecentDocument>[];
    for (final doc in docs) {
      if (doc.applications.isNotEmpty && _matches(doc.applications, needles)) {
        hits.add(doc);
        if (hits.length >= limit) break;
      }
    }
    return hits;
  }

  /// Asynchronously reads `~/.local/share/recently-used.xbel` when modified.
  static Future<List<DockRecentDocument>> loadForApp({
    required String appId,
    required String name,
    int limit = 5,
  }) async {
    await KitRecentDocs.load();
    return forAppCached(appId: appId, name: name, limit: limit);
  }

  /// Parses freedesktop XBEL XML into newest-first [DockRecentDocument]s.
  /// Pure Dart, exposed for unit tests.
  static List<DockRecentDocument> parseXbel(String xml) => <DockRecentDocument>[
    for (final doc in KitRecentDocs.parseXbel(xml))
      if (doc.applications.isNotEmpty) _wrap(doc),
  ];

  static const Set<String> _stopTokens = <String>{
    'desktop',
    'app',
    'application',
    'org',
    'com',
    'net',
    'io',
    'dev',
    'gtk',
    'qt',
    'kde',
    'gnome',
    'xdg',
    'portal',
    'bin',
    'linux',
    'electron',
    'wayland',
    'x11',
    'client',
    'window',
    'main',
    'launcher',
    'wrapper',
    'gui',
    'shell',
  };

  static bool _isIgnoredApp(String normalizedName) =>
      normalizedName == 'xdg-desktop-portal' ||
      normalizedName.startsWith('xdg-desktop-portal-') ||
      normalizedName == 'xdg-open' ||
      normalizedName == 'gio' ||
      normalizedName == 'gnome-shell' ||
      normalizedName == 'kioexec' ||
      normalizedName == 'kio-fuse' ||
      normalizedName == 'flatpak-portal';

  static String _stripDesktopId(String raw) {
    var text = raw.trim().toLowerCase();
    final colon = text.indexOf(':');
    if (colon >= 0) text = text.substring(colon + 1);
    return text.replaceFirst(RegExp(r'\.desktop$'), '');
  }

  static Set<String> _needles(String appId, String name) {
    final out = <String>{};
    void add(String raw) {
      final clean = raw
          .trim()
          .toLowerCase()
          .replaceFirst(RegExp(r'\.desktop$'), '')
          .replaceAll(RegExp(r'[\s._-]+'), '');
      if (clean.length >= 3 && !_stopTokens.contains(clean)) out.add(clean);
    }

    final cleanId = _stripDesktopId(appId);
    add(cleanId);
    final last = cleanId.split('.').last;
    add(last);
    add(name);
    return out;
  }

  static bool _matches(List<String> apps, Set<String> needles) {
    for (final app in apps) {
      final trimmed = _stripDesktopId(app);
      if (trimmed.isEmpty || _isIgnoredApp(trimmed)) continue;
      final norm = trimmed.replaceAll(RegExp(r'[\s._-]+'), '');
      if (norm.length >= 3 &&
          !_stopTokens.contains(norm) &&
          needles.contains(norm)) {
        return true;
      }
      final tokens = trimmed
          .split(RegExp(r'[\s._-]+'))
          .where((t) => t.isNotEmpty);
      for (final tok in tokens) {
        if (tok.length >= 3 &&
            !_stopTokens.contains(tok) &&
            needles.contains(tok)) {
          return true;
        }
      }
    }
    return false;
  }
}
