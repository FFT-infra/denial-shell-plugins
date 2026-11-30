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
    final needles = _needles(appId, name);
    if (needles.isEmpty) return const <DockRecentDocument>[];
    final hits = <DockRecentDocument>[];
    for (final doc in docs) {
      if (doc.applications.isNotEmpty && _matches(doc.applications, needles)) {
        hits.add(_wrap(doc));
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

  static Set<String> _needles(String appId, String name) {
    final out = <String>{};
    void add(String raw) {
      final clean = raw
          .trim()
          .toLowerCase()
          .replaceFirst(RegExp(r'\.desktop$'), '')
          .replaceAll(RegExp(r'[\s._-]+'), '');
      if (clean.length >= 3) out.add(clean);
    }

    add(appId);
    final last = appId.split('.').last;
    add(last);
    add(name);
    return out;
  }

  static bool _matches(List<String> apps, Set<String> needles) {
    for (final app in apps) {
      final trimmed = app
          .trim()
          .toLowerCase()
          .replaceFirst(RegExp(r'\.desktop$'), '');
      if (trimmed.isEmpty) continue;
      final norm = trimmed.replaceAll(RegExp(r'[\s._-]+'), '');
      if (needles.contains(norm)) return true;
      final tokens = trimmed
          .split(RegExp(r'[\s._-]+'))
          .where((t) => t.isNotEmpty);
      for (final tok in tokens) {
        if (needles.contains(tok)) return true;
      }
    }
    return false;
  }
}
