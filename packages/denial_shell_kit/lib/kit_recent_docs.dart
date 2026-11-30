import 'dart:io';

/// Parsed freedesktop `recently-used.xbel` entry shared across Shell plugins.
class KitRecentDocument {
  const KitRecentDocument({
    required this.path,
    required this.name,
    required this.modified,
    required this.directory,
    required this.applications,
  });

  final String path;
  final String name;
  final DateTime modified;
  final bool directory;
  final List<String> applications;
}

/// Process-wide async, mtime-cached index of `~/.local/share/recently-used.xbel`.
///
/// Synchronous readers use [cached] (plus [warmUp] to refresh in the
/// background) so UI event handlers never block on `readAsStringSync` or
/// `statSync`.
abstract final class KitRecentDocs {
  static List<KitRecentDocument> _cached = const <KitRecentDocument>[];
  static DateTime? _cachedMtime;
  static String? _cachedPath;
  static Future<List<KitRecentDocument>>? _inFlight;

  static final RegExp _bookmarkRe = RegExp(
    r'<bookmark\s+([^>]+)>([\s\S]*?)</bookmark>',
  );
  static final RegExp _hrefRe = RegExp(r'href="([^"]+)"');
  static final RegExp _modifiedRe = RegExp(r'modified="([^"]+)"');
  static final RegExp _mimeRe = RegExp(r'<mime:mime-type\s+type="([^"]+)"');
  static final RegExp _appRe = RegExp(
    r'<bookmark:application\s+[^>]*name="([^"]+)"',
  );

  /// Latest parsed & existence-filtered local documents, newest first.
  static List<KitRecentDocument> get cached => _cached;

  /// Triggers an asynchronous background refresh without blocking the caller.
  static void warmUp() {
    if (_inFlight != null) return;
    _inFlight ??= _refresh();
  }

  /// Asynchronously refreshes and returns the latest XBEL documents.
  static Future<List<KitRecentDocument>> load() => (_inFlight ??= _refresh());

  static Future<List<KitRecentDocument>> _refresh() async {
    try {
      final path = xbelPath();
      if (path == null) return _cached;
      final file = File(path);
      if (!await file.exists()) {
        _cached = const <KitRecentDocument>[];
        _cachedMtime = null;
        _cachedPath = path;
        return _cached;
      }
      final stat = await file.stat();
      if (_cachedPath == path &&
          _cachedMtime != null &&
          _cachedMtime == stat.modified) {
        return _cached;
      }
      final xml = await file.readAsString();
      final parsed = parseXbel(xml);
      final existing = <KitRecentDocument>[];
      for (final doc in parsed) {
        if (existing.length >= 200) break;
        try {
          if (await FileSystemEntity.type(doc.path) !=
              FileSystemEntityType.notFound) {
            existing.add(doc);
          }
        } on FileSystemException {
          continue;
        }
      }
      _cached = List<KitRecentDocument>.unmodifiable(existing);
      _cachedMtime = stat.modified;
      _cachedPath = path;
    } on Object {
      // Malformed or unreadable XBEL is non-fatal.
    } finally {
      _inFlight = null;
    }
    return _cached;
  }

  static String? xbelPath() {
    final env = Platform.environment;
    final dataHome = env['XDG_DATA_HOME'];
    if (dataHome != null && dataHome.startsWith('/')) {
      return '$dataHome/recently-used.xbel';
    }
    final home = env['HOME'];
    if (home == null || !home.startsWith('/')) return null;
    return '$home/.local/share/recently-used.xbel';
  }

  /// Parses freedesktop XBEL XML into newest-first [KitRecentDocument] entries.
  static List<KitRecentDocument> parseXbel(String xml) {
    final docs = <KitRecentDocument>[];
    for (final match in _bookmarkRe.allMatches(xml)) {
      final attrs = match.group(1) ?? '';
      final body = match.group(2) ?? '';
      final href = _hrefRe.firstMatch(attrs)?.group(1);
      if (href == null || !href.startsWith('file://')) continue;
      final Uri? uri;
      final String path;
      try {
        uri = Uri.tryParse(unescapeXml(href));
        if (uri == null ||
            uri.scheme != 'file' ||
            uri.hasQuery ||
            uri.hasFragment) {
          continue;
        }
        path = uri.toFilePath();
      } on Object {
        continue;
      }
      if (path.isEmpty) continue;
      final parts = path.split('/').where((part) => part.isNotEmpty);
      final name = parts.isEmpty ? '/' : parts.last;
      final modText = _modifiedRe.firstMatch(attrs)?.group(1);
      final modified = modText == null ? null : DateTime.tryParse(modText);
      if (modified == null) continue;
      final apps = <String>[
        for (final appMatch in _appRe.allMatches(body))
          unescapeXml(appMatch.group(1) ?? '').trim(),
      ]..removeWhere((s) => s.isEmpty);
      final isDir =
          _mimeRe.firstMatch(body)?.group(1) == 'inode/directory';
      docs.add(
        KitRecentDocument(
          path: path,
          name: name,
          modified: modified,
          directory: isDir,
          applications: apps,
        ),
      );
    }
    docs.sort((a, b) => b.modified.compareTo(a.modified));
    return docs;
  }

  static String unescapeXml(String value) => value
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>');
}
