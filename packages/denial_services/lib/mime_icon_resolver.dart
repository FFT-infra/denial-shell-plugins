import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Lightweight pure-Dart change signal usable without Flutter's `ChangeNotifier`.
class KitChangeSignal {
  final Set<void Function()> _listeners = <void Function()>{};

  void Function() listen(void Function() listener) {
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }

  void notify() {
    for (final cb in List<void Function()>.of(_listeners)) {
      cb();
    }
  }
}

/// Broadcast signal incremented whenever [MimeIconResolver] finishes indexing
/// freedesktop MIME tables and icon themes.
final KitChangeSignal mimeIconResolverRevision = KitChangeSignal();

/// Resolves system freedesktop icon theme raster PNG icons for MIME types,
/// generic categories, `.desktop` `Icon=` names, and virtual desktop items.
///
/// Lookup during widget `build()` ([iconPathCached], [iconByNameCached]) is
/// strictly in-memory with zero filesystem IO. All `/usr/share/mime/globs2`
/// parsing and icon directory scanning run asynchronously via [request].
abstract final class MimeIconResolver {
  static bool _loaded = false;
  static Future<void>? _loading;
  static bool _fallbackLoaded = false;
  static Future<void>? _fallbackLoading;
  static List<String> _cachedRoots = const <String>[];
  static List<String> _fallbackThemes = const <String>[];

  /// Lower-case extension -> MIME type (e.g. `pdf` -> `application/pdf`).
  static final Map<String, String> _extToMime = <String, String>{};

  /// MIME type -> resolved PNG path (or null if absent).
  static final Map<String, String?> _mimeToPng = <String, String?>{};

  /// MIME type -> resolved PNG or SVG asset path (or null if absent).
  static final Map<String, String?> _mimeToAsset = <String, String?>{};

  /// Icon name (without `.png`) -> resolved raster PNG path from active themes.
  static final Map<String, String> _iconIndex = <String, String>{};

  /// Icon name -> resolved PNG or SVG asset path in theme-priority order.
  static final Map<String, String> _assetIconIndex = <String, String>{};

  /// Whether initial async indexing has completed.
  static bool get isLoaded => _loaded;

  /// Purely in-memory raster-only lookup by file extension, safe inside `build()`.
  static String? iconPathCached(String filePath) {
    if (!_loaded) return null;
    final ext = _extOf(filePath);
    if (ext.isEmpty) return null;
    final mime = _extToMime[ext];
    if (mime == null) return null;
    if (_mimeToPng.containsKey(mime)) return _mimeToPng[mime];
    final resolved = _lookupMime(mime, _iconIndex);
    _mimeToPng[mime] = resolved;
    return resolved;
  }

  /// Purely in-memory lookup by file extension supporting both PNG and SVG
  /// icon-theme assets (for callers backed by `AppIconImage`).
  static String? iconAssetPathCached(String filePath) {
    if (!_loaded) return null;
    final ext = _extOf(filePath);
    if (ext.isEmpty) return null;
    final mime = _extToMime[ext];
    if (mime == null) return null;
    if (_mimeToAsset.containsKey(mime)) return _mimeToAsset[mime];
    final resolved = _lookupMime(mime, _assetIconIndex);
    _mimeToAsset[mime] = resolved;
    return resolved;
  }

  /// Purely in-memory MIME type for a file path from freedesktop `globs2`.
  /// Returns `null` when indexing has not finished or the extension is unknown.
  static String? mimeTypeForPathCached(String filePath) {
    if (!_loaded) return null;
    final ext = _extOf(filePath);
    if (ext.isEmpty) return null;
    return _extToMime[ext];
  }

  static String _normalizeIconKey(String name) {
    final lower = name.toLowerCase();
    for (final ext in const <String>['.png', '.svg', '.xpm', '.jpg', '.jpeg', '.webp']) {
      if (lower.endsWith(ext) && name.length > ext.length) {
        return name.substring(0, name.length - ext.length);
      }
    }
    return name;
  }

  /// Purely in-memory raster-only lookup by freedesktop icon name or absolute path.
  static String? iconByNameCached(String iconName) {
    final trimmed = iconName.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('/')) {
      final lower = trimmed.toLowerCase();
      if (lower.endsWith('.png') ||
          lower.endsWith('.jpg') ||
          lower.endsWith('.jpeg') ||
          lower.endsWith('.webp')) {
        return trimmed;
      }
      return null;
    }
    if (!_loaded) return null;
    final key = _normalizeIconKey(trimmed);
    return _iconIndex[key] ?? _iconIndex[key.toLowerCase()];
  }

  /// Purely in-memory lookup by freedesktop icon name or absolute path
  /// supporting both raster (PNG/JPG/WebP) and scalable SVG theme assets.
  static String? iconAssetByNameCached(String iconName) {
    final trimmed = iconName.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('/')) {
      final lower = trimmed.toLowerCase();
      if (lower.endsWith('.svg') ||
          lower.endsWith('.png') ||
          lower.endsWith('.jpg') ||
          lower.endsWith('.jpeg') ||
          lower.endsWith('.webp')) {
        return trimmed;
      }
      return null;
    }
    if (!_loaded) return null;
    final key = _normalizeIconKey(trimmed);
    return _assetIconIndex[key] ?? _assetIconIndex[key.toLowerCase()];
  }

  /// Ensures MIME tables and primary icon theme directories are indexed
  /// asynchronously, then lazily scans secondary fallback themes only if any
  /// requested icon name still missed.
  static Future<void> request(
    Iterable<String> paths, {
    Iterable<String> iconNames = const <String>[],
    void Function()? onResolved,
  }) async {
    final pathList = paths.toList(growable: false);
    final nameList = iconNames.toList(growable: false);
    final firstLoad = !_loaded;
    if (!_loaded) {
      await (_loading ??= _load());
    }
    var resolvedAny = firstLoad &&
        (pathList.any((p) => iconAssetPathCached(p) != null) ||
            nameList.any((n) => iconAssetByNameCached(n) != null));

    final hasMiss =
        nameList.any((n) => n.trim().isNotEmpty && iconAssetByNameCached(n) == null);
    if (hasMiss && !_fallbackLoaded && _fallbackThemes.isNotEmpty) {
      await (_fallbackLoading ??= _loadFallbackThemes());
      resolvedAny =
          resolvedAny ||
          nameList.any((n) => iconAssetByNameCached(n) != null) ||
          pathList.any((p) => iconAssetPathCached(p) != null);
    }
    if (resolvedAny) {
      mimeIconResolverRevision.notify();
      onResolved?.call();
    }
  }

  /// Parses `/usr/share/mime/globs2` lines (`weight:mime:*.ext`).
  /// Exposed for unit tests.
  static Map<String, String> parseGlobs2(String content) {
    final weights = <String, int>{};
    final result = <String, String>{};
    for (final raw in const LineSplitter().convert(content)) {
      if (raw.isEmpty || raw.startsWith('#')) continue;
      final parts = raw.split(':');
      if (parts.length < 3) continue;
      final weight = int.tryParse(parts[0]) ?? 50;
      final mime = parts[1].trim();
      final glob = parts[2].trim();
      if (!glob.startsWith('*.') || glob.contains('/', 2)) continue;
      final ext = glob.substring(2).toLowerCase();
      if (ext.isEmpty || ext.contains('*') || ext.contains('?')) continue;
      final prev = weights[ext];
      if (prev == null || weight > prev) {
        weights[ext] = weight;
        result[ext] = mime;
      }
    }
    return result;
  }

  /// Candidate freedesktop icon names for [mime], ordered most-specific first.
  static List<String> iconCandidates(String mime) {
    final slash = mime.indexOf('/');
    if (slash <= 0 || slash == mime.length - 1) return const <String>[];
    final major = mime.substring(0, slash);
    final minor = mime.substring(slash + 1);
    final dashed = '$major-$minor';
    final cleanMinor = minor.startsWith('x-') ? minor.substring(2) : minor;
    return <String>[
      dashed,
      'gnome-mime-$dashed',
      if (cleanMinor != minor) '$major-$cleanMinor',
      if (minor == 'pdf') 'application-pdf',
      if (minor.contains('zip') ||
          minor.contains('tar') ||
          minor.contains('gzip') ||
          minor.contains('7z') ||
          minor.contains('rar'))
        'package-x-generic',
      if (major != 'application') '$major-x-generic',
      if (major == 'text') 'text-x-generic',
    ];
  }

  static String? _lookupMime(String mime, Map<String, String> index) {
    for (final name in iconCandidates(mime)) {
      final hit = index[name];
      if (hit != null) return hit;
    }
    return null;
  }

  static Future<void> _load() async {
    try {
      await _loadGlobs();
      await _loadIconThemes();
    } finally {
      _loaded = true;
    }
  }

  static Future<void> _loadGlobs() async {
    final env = Platform.environment;
    final home = env['HOME'];
    final candidates = <String>[
      '/usr/share/mime/globs2',
      '/usr/local/share/mime/globs2',
      if (home != null && home.startsWith('/'))
        '$home/.local/share/mime/globs2',
    ];
    for (final path in candidates) {
      final file = File(path);
      try {
        if (!await file.exists()) continue;
        final text = await file.readAsString();
        _extToMime.addAll(parseGlobs2(text));
      } on FileSystemException {
        continue;
      }
    }
  }

  static Future<void> _loadIconThemes() async {
    final home = Platform.environment['HOME'];
    final roots = <String>[
      if (home != null && home.startsWith('/')) '$home/.local/share/icons',
      if (home != null && home.startsWith('/')) '$home/.icons',
      '/usr/local/share/icons',
      '/usr/share/icons',
    ];
    _cachedRoots = roots;
    final discovered = await _discoverThemes(roots);
    _fallbackThemes = discovered.fallback;
    await _scanThemeBatch(roots, discovered.primary);
    await _scanIconDir('/usr/share/pixmaps');
  }

  static Future<void> _loadFallbackThemes() async {
    try {
      await _scanThemeBatch(_cachedRoots, _fallbackThemes);
      _mimeToPng.clear();
      _mimeToAsset.clear();
    } finally {
      _fallbackLoaded = true;
    }
  }

  static Future<void> _scanThemeBatch(
    List<String> roots,
    List<String> themes,
  ) async {
    const categories = <String>[
      'mimetypes',
      'mimes',
      'places',
      'status',
      'apps',
      'devices',
    ];
    const sizePatterns = <String>[
      '512x512',
      '256x256@2x',
      '256x256',
      '128x128@2x',
      '128x128',
      '96x96',
      '64x64@2x',
      '64x64',
    ];
    const reversedSizes = <String>['scalable', '256', '128', '64', '48'];
    for (final theme in themes) {
      for (final root in roots) {
        final themeRoot = Directory('$root/$theme');
        try {
          if (!await themeRoot.exists()) continue;
        } on FileSystemException {
          continue;
        }
        for (final cat in categories) {
          await _scanIconDir('$root/$theme/scalable/$cat');
          for (final sz in reversedSizes) {
            await _scanIconDir('$root/$theme/$cat/$sz');
          }
          for (final sz in sizePatterns) {
            await _scanIconDir('$root/$theme/$sz/$cat');
          }
        }
      }
    }
  }

  static Future<void> _scanIconDir(String dirPath) async {
    final dir = Directory(dirPath);
    try {
      if (!await dir.exists()) return;
      await for (final entity in dir.list(followLinks: true)) {
        final path = entity.path;
        final isPng = path.endsWith('.png');
        final isSvg = !isPng && path.endsWith('.svg');
        if (!isPng && !isSvg) continue;
        final base = path.split('/').last;
        final name = base.substring(0, base.length - 4);
        final lower = name.toLowerCase();
        _assetIconIndex.putIfAbsent(name, () => path);
        if (lower != name) {
          _assetIconIndex.putIfAbsent(lower, () => path);
        }
        if (isPng) {
          _iconIndex.putIfAbsent(name, () => path);
          if (lower != name) {
            _iconIndex.putIfAbsent(lower, () => path);
          }
        }
      }
    } on FileSystemException {
      return;
    }
  }

  static Future<({List<String> primary, List<String> fallback})> _discoverThemes(
    List<String> roots,
  ) async {
    final userSeeds = <String>[];
    void addUnique(List<String> target, String? name) {
      final clean = name?.trim();
      if (clean != null && clean.isNotEmpty && !target.contains(clean)) {
        target.add(clean);
      }
    }

    final home = Platform.environment['HOME'];
    if (home != null && home.startsWith('/')) {
      addUnique(
        userSeeds,
        await _readIniValue(
          '$home/.config/gtk-3.0/settings.ini',
          'gtk-icon-theme-name',
          section: 'Settings',
        ),
      );
      addUnique(
        userSeeds,
        await _readIniValue(
          '$home/.config/gtk-4.0/settings.ini',
          'gtk-icon-theme-name',
          section: 'Settings',
        ),
      );
      addUnique(
        userSeeds,
        await _readIniValue(
          '$home/.config/kdeglobals',
          'Theme',
          section: 'Icons',
        ),
      );
    }
    const fallbacks = <String>[
      'Papirus',
      'Papirus-Dark',
      'breeze',
      'breeze-dark',
      'Adwaita',
      'WhiteSur',
      'Tela',
      'hicolor',
    ];
    final primary = <String>[];
    final fallback = <String>[];
    final visited = <String>{};
    Future<void> walkChain(String start, List<String> out) async {
      final queue = <String>[start];
      while (queue.isNotEmpty) {
        final theme = queue.removeAt(0);
        if (!visited.add(theme)) continue;
        out.add(theme);
        for (final root in roots) {
          final parents = await _readIniValue(
            '$root/$theme/index.theme',
            'Inherits',
            section: 'Icon Theme',
          );
          if (parents == null || parents.isEmpty) continue;
          for (final parent in parents.split(',')) {
            final p = parent.trim();
            if (p.isNotEmpty && !visited.contains(p)) queue.add(p);
          }
          break;
        }
      }
    }

    for (final seed in userSeeds) {
      await walkChain(seed, primary);
    }
    await walkChain('hicolor', primary);

    // Secondary themes (other installed user themes + distro fallbacks) are
    // scanned lazily only when an icon name misses in the primary theme chain.
    if (home != null && home.startsWith('/')) {
      for (final userRoot in <String>['$home/.local/share/icons', '$home/.icons']) {
        final dir = Directory(userRoot);
        try {
          if (!await dir.exists()) continue;
          await for (final entity in dir.list(followLinks: false)) {
            if (entity is Directory) {
              final name = entity.path.split('/').last;
              if (name.isNotEmpty && name != 'hicolor' && name != 'default') {
                await walkChain(name, userSeeds.isEmpty ? primary : fallback);
              }
            }
          }
        } on FileSystemException {
          continue;
        }
      }
    }
    for (final fb in fallbacks) {
      await walkChain(fb, userSeeds.isEmpty ? primary : fallback);
    }
    return (primary: primary, fallback: fallback);
  }

  static Future<String?> _readIniValue(
    String path,
    String key, {
    String? section,
  }) async {
    try {
      final file = File(path);
      if (!await file.exists()) return null;
      final prefix = '$key=';
      String? currentSection;
      for (final line in const LineSplitter().convert(
        await file.readAsString(),
      )) {
        final trimmed = line.trim();
        if (trimmed.isEmpty ||
            trimmed.startsWith('#') ||
            trimmed.startsWith(';')) {
          continue;
        }
        if (trimmed.startsWith('[') && trimmed.endsWith(']')) {
          currentSection = trimmed.substring(1, trimmed.length - 1).trim();
          continue;
        }
        if (section != null && currentSection != section) continue;
        if (trimmed.startsWith(prefix)) {
          return trimmed.substring(prefix.length).trim();
        }
      }
    } on FileSystemException {
      return null;
    }
    return null;
  }

  static String _extOf(String path) {
    final name = path.split('/').last;
    final dot = name.lastIndexOf('.');
    return dot <= 0 || dot == name.length - 1
        ? ''
        : name.substring(dot + 1).toLowerCase();
  }
}
