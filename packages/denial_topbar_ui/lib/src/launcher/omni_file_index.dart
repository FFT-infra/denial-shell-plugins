/// Pure-Dart shallow in-memory file index (for 0ms 1-character file search)
/// plus URL recognition and web-search fallback helpers for Spotlight.
///
/// Kept free of Flutter imports so unit tests run directly under `dart`.
library;

import 'dart:async';
import 'dart:io';

import 'omni_launcher_models.dart';

const Set<String> _kSkippedDirNames = <String>{
  '.git',
  '.svn',
  '.hg',
  'node_modules',
  '.dart_tool',
  '.cache',
  '.local',
  '.config',
  '.cargo',
  '.rustup',
  '.gradle',
  '.npm',
  '.pub-cache',
  '.venv',
  'venv',
  '__pycache__',
  'target',
  'build',
  'dist',
};

const List<String> _kPrioritySubdirs = <String>[
  'Desktop',
  'Documents',
  'Downloads',
  'Pictures',
  'Videos',
  'Music',
  'Projects',
  'WorkSpace',
  '桌面',
  '文档',
  '下载',
  '图片',
];

class _IndexedFile {
  const _IndexedFile({
    required this.path,
    required this.name,
    required this.lowerName,
    required this.initials,
    required this.isDir,
    required this.depth,
    required this.modifiedMs,
  });

  final String path;
  final String name;
  final String lowerName;
  final String initials;
  final bool isDir;
  final int depth;
  final int modifiedMs;
}

/// Extracts compact word-boundary initials (`my_project-plan.pdf` -> `mpp`)
/// for fast acronym matching in the in-memory file index.
String extractFileNameInitials(String name) {
  final buf = StringBuffer();
  var nextIsStart = true;
  for (var i = 0; i < name.length; i++) {
    final c = name[i];
    final code = name.codeUnitAt(i);
    final isSep =
        c == ' ' || c == '_' || c == '-' || c == '.' || c == '/' || c == '(';
    if (isSep) {
      nextIsStart = true;
      continue;
    }
    final isUpper = code >= 65 && code <= 90;
    if (nextIsStart || isUpper) {
      buf.write(c.toLowerCase());
      nextIsStart = false;
    }
  }
  return buf.toString();
}

/// Shallow, bounded in-memory file cache for `$HOME` and common user folders,
/// providing instant 0ms hits (including 1-character queries) while async `fd`
/// fills in deeper paths.
class OmniShallowFileIndex {
  OmniShallowFileIndex({
    this.maxEntries = 1200,
    this.maxDepth = 3,
    this.ttl = const Duration(seconds: 60),
  });

  final int maxEntries;
  final int maxDepth;
  final Duration ttl;

  List<_IndexedFile> _items = const <_IndexedFile>[];
  DateTime? _refreshedAt;
  bool _refreshing = false;
  String? _rootOverride;

  /// Populates the index directly for tests or custom roots.
  Future<void> refresh({String? rootDir}) async {
    if (_refreshing) return;
    final home = (rootDir ?? _rootOverride ?? Platform.environment['HOME'] ?? '')
        .trim();
    if (home.isEmpty || !home.startsWith('/')) return;
    _rootOverride = rootDir ?? _rootOverride;
    _refreshing = true;
    try {
      final collected = <_IndexedFile>[];
      final seen = <String>{};

      Future<void> scanDir(String dirPath, int depth) async {
        if (collected.length >= maxEntries || depth > maxDepth) return;
        final dir = Directory(dirPath);
        if (!await dir.exists()) return;
        try {
          await for (final entity in dir.list(followLinks: false)) {
            if (collected.length >= maxEntries) break;
            final path = entity.path;
            final name = path.split('/').last;
            if (name.isEmpty || name.startsWith('.')) continue;
            final isDir = entity is Directory;
            if (isDir && _kSkippedDirNames.contains(name)) continue;
            if (!seen.add(path)) continue;
            var modMs = 0;
            try {
              final st = await entity.stat();
              modMs = st.modified.millisecondsSinceEpoch;
            } on Object {
              // Keep 0 on unreadable stat.
            }
            collected.add(
              _IndexedFile(
                path: path,
                name: name,
                lowerName: name.toLowerCase(),
                initials: extractFileNameInitials(name),
                isDir: isDir,
                depth: depth,
                modifiedMs: modMs,
              ),
            );
            if (isDir && depth < maxDepth && collected.length < maxEntries) {
              await scanDir(path, depth + 1);
            }
          }
        } on Object {
          // Ignore permission errors on individual folders.
        }
      }

      // First scan direct children of Home (depth 0) + priority folders.
      final homeDir = Directory(home);
      if (await homeDir.exists()) {
        try {
          await for (final entity in homeDir.list(followLinks: false)) {
            if (collected.length >= maxEntries) break;
            final path = entity.path;
            final name = path.split('/').last;
            if (name.isEmpty || name.startsWith('.')) continue;
            final isDir = entity is Directory;
            if (isDir && _kSkippedDirNames.contains(name)) continue;
            if (!seen.add(path)) continue;
            var modMs = 0;
            try {
              final st = await entity.stat();
              modMs = st.modified.millisecondsSinceEpoch;
            } on Object {
              // Best-effort mtime.
            }
            collected.add(
              _IndexedFile(
                path: path,
                name: name,
                lowerName: name.toLowerCase(),
                initials: extractFileNameInitials(name),
                isDir: isDir,
                depth: 0,
                modifiedMs: modMs,
              ),
            );
          }
        } on Object {
          // Ignore unreadable Home.
        }
        for (final sub in _kPrioritySubdirs) {
          if (collected.length >= maxEntries) break;
          await scanDir('$home/$sub', 1);
        }
      }

      collected.sort((a, b) => b.modifiedMs.compareTo(a.modifiedMs));
      _items = collected;
      _refreshedAt = DateTime.now();
    } finally {
      _refreshing = false;
    }
  }

  /// Lazily warms or refreshes the shallow index in the background.
  void ensureWarm() {
    final last = _refreshedAt;
    if (_refreshing) return;
    if (last != null && DateTime.now().difference(last) < ttl) return;
    unawaited(refresh());
  }

  /// Synchronously queries the cached shallow index in 0ms (supports 1-char
  /// queries as well as multi-term and acronym queries).
  List<OmniLauncherEntry> querySync(String needle, {int maxResults = 16}) {
    final q = needle.trim().toLowerCase();
    if (_items.isEmpty) return const <OmniLauncherEntry>[];
    final terms = q.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    final scored = <({int score, _IndexedFile item})>[];

    for (final item in _items) {
      if (terms.isEmpty) {
        scored.add((score: 200 - item.depth * 20, item: item));
        if (scored.length >= maxResults * 2) break;
        continue;
      }
      var total = 0;
      var matchedAll = true;
      for (final term in terms) {
        if (item.lowerName == term) {
          total += 520;
        } else if (item.lowerName.startsWith(term)) {
          total += 380;
        } else if (item.initials.startsWith(term) && term.length >= 2) {
          total += 300;
        } else if (item.lowerName.contains(term)) {
          total += 240;
        } else if (item.path.toLowerCase().contains(term)) {
          total += 120;
        } else {
          matchedAll = false;
          break;
        }
      }
      if (!matchedAll) continue;
      total -= item.depth * 14;
      if (item.isDir) total += 10;
      scored.add((score: total, item: item));
    }

    scored.sort((a, b) {
      final cmp = b.score.compareTo(a.score);
      if (cmp != 0) return cmp;
      return b.item.modifiedMs.compareTo(a.item.modifiedMs);
    });

    final capped = scored.take(maxResults).toList(growable: false);
    final entries = <OmniLauncherEntry>[
      for (final hit in capped)
        OmniLauncherEntry(
          id: 'file:${hit.item.path}',
          mode: OmniLauncherMode.files,
          title: hit.item.name,
          subtitle: _compactHomePath(hit.item.path),
          badge: hit.item.isDir ? 'Folder' : _extBadge(hit.item.name),
          iconName: hit.item.isDir ? 'folder' : _extIcon(hit.item.name),
          searchableText: '${hit.item.name} ${hit.item.path} ${hit.item.initials}',
          filePath: hit.item.path,
          score: hit.score,
        ),
    ];
    return entries;
  }

  static String _compactHomePath(String path) {
    final home = Platform.environment['HOME']?.trim() ?? '';
    if (home.isNotEmpty && path.startsWith('$home/')) {
      return '~/${path.substring(home.length + 1)}';
    }
    return path;
  }

  static String _extBadge(String name) {
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot == name.length - 1) return 'File';
    final ext = name.substring(dot + 1).toUpperCase();
    return ext.length <= 5 ? ext : 'File';
  }

  static String _extIcon(String name) {
    final l = name.toLowerCase();
    if (l.endsWith('.png') ||
        l.endsWith('.jpg') ||
        l.endsWith('.jpeg') ||
        l.endsWith('.webp') ||
        l.endsWith('.gif') ||
        l.endsWith('.svg')) {
      return 'photo';
    }
    if (l.endsWith('.mp4') ||
        l.endsWith('.mkv') ||
        l.endsWith('.mov') ||
        l.endsWith('.webm')) {
      return 'film';
    }
    if (l.endsWith('.mp3') || l.endsWith('.flac') || l.endsWith('.wav')) {
      return 'music.note';
    }
    if (l.endsWith('.pdf')) return 'doc.richtext';
    return 'doc.text';
  }
}

final OmniShallowFileIndex shellOmniFileIndex = OmniShallowFileIndex();

final RegExp _kSchemeUrlRe = RegExp(
  r'^(https?|file)://[^\s]+$',
  caseSensitive: false,
);
final RegExp _kBareDomainRe = RegExp(
  r'^(localhost(:\d+)?|(\d{1,3}\.){3}\d{1,3}(:\d+)?|([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,12}(:\d+)?)(/[^\s]*)?$',
  caseSensitive: false,
);
const Set<String> _kNonWebTlds = <String>{
  'dart',
  'rs',
  'py',
  'js',
  'ts',
  'json',
  'yaml',
  'yml',
  'toml',
  'md',
  'txt',
  'png',
  'jpg',
  'jpeg',
  'webp',
  'pdf',
  'zip',
  'tar',
  'gz',
  'rpm',
  'deb',
  'sh',
  'frag',
  'glsl',
  'c',
  'h',
  'cpp',
  'log',
};

/// Recognizes explicit URLs (`https://...`, `localhost:3000`, `github.com/foo`)
/// while rejecting ordinary source/document filenames (`main.dart`, `a.png`).
String? normalizeSpotlightUrl(String raw) {
  final q = raw.trim();
  if (q.isEmpty || q.contains(' ')) return null;
  if (_kSchemeUrlRe.hasMatch(q)) return q;
  if (!_kBareDomainRe.hasMatch(q)) return null;
  final hostPart = q.split('/').first.split(':').first.toLowerCase();
  if (hostPart == 'localhost' || RegExp(r'^(\d{1,3}\.){3}\d{1,3}$').hasMatch(hostPart)) {
    return 'http://$q';
  }
  final dot = hostPart.lastIndexOf('.');
  if (dot > 0) {
    final tld = hostPart.substring(dot + 1);
    if (_kNonWebTlds.contains(tld)) return null;
  }
  return 'https://$q';
}

/// Builds a top-ranked browser-open entry when [query] looks like a URL.
OmniLauncherEntry? buildSpotlightUrlEntry(String query, {required bool zh}) {
  final url = normalizeSpotlightUrl(query);
  if (url == null) return null;
  return OmniLauncherEntry(
    id: 'web_url:$url',
    mode: OmniLauncherMode.actions,
    title: zh ? '在浏览器中打开 $url' : 'Open $url',
    subtitle: zh ? '默认浏览器' : 'Default Browser',
    badge: 'URL',
    iconName: 'globe',
    searchableText: url,
    score: 1150,
    metadata: <String, Object?>{'openUrl': url},
  );
}

/// Builds a low-priority web-search fallback row for global Spotlight queries
/// so unindexed keywords can always jump straight to web search.
OmniLauncherEntry? buildSpotlightWebSearchEntry(
  String query, {
  required bool zh,
}) {
  final q = query.trim();
  if (q.length < 2 || q.startsWith('=') || normalizeSpotlightUrl(q) != null) {
    return null;
  }
  final url = 'https://www.google.com/search?q=${Uri.encodeQueryComponent(q)}';
  return OmniLauncherEntry(
    id: 'web_search:$q',
    mode: OmniLauncherMode.actions,
    title: zh ? '搜索网页 "$q"' : 'Search the Web for "$q"',
    subtitle: zh ? '使用默认浏览器打开网页搜索' : 'Open web search in default browser',
    badge: zh ? '网页' : 'Web',
    iconName: 'magnifyingglass',
    searchableText: q,
    score: 40,
    metadata: <String, Object?>{'openUrl': url},
  );
}
