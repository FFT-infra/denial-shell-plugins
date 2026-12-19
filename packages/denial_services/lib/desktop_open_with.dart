/// Freedesktop "Open With" resolution and `.desktop` action launching.
///
/// Backs the desktop context menu's `Open With` submenu and the extra actions a
/// `.desktop` shortcut declares in its own `[Desktop Action ...]` sections.
/// Everything here is pure Dart (no Flutter) so it is unit-testable under
/// standalone `dart`, and every subprocess goes through `detached_run.dart`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'detached_run.dart';
import 'wayland_display.dart' show WaylandDisplay;

/// One installed application that can open a MIME type.
class DesktopAppEntry {
  const DesktopAppEntry({
    required this.desktopId,
    required this.path,
    required this.name,
    required this.zhName,
    this.icon = '',
    this.mimeTypes = const <String>[],
    this.noDisplay = false,
    this.hidden = false,
  });

  /// File name such as `org.gnome.Nautilus.desktop`.
  final String desktopId;

  /// Absolute path of the `.desktop` file.
  final String path;

  final String name;
  final String zhName;

  /// Freedesktop `Icon=` value (theme name or absolute path).
  final String icon;

  /// MIME types declared by `MimeType=`, already split and trimmed.
  final List<String> mimeTypes;

  final bool noDisplay;
  final bool hidden;

  String displayName({required bool zh}) =>
      (zh && zhName.isNotEmpty) ? zhName : name;

  @override
  bool operator ==(Object other) =>
      other is DesktopAppEntry && other.desktopId == desktopId;

  @override
  int get hashCode => desktopId.hashCode;
}

/// A `[Desktop Action ...]` declared inside a `.desktop` file.
class DesktopActionEntry {
  const DesktopActionEntry({
    required this.id,
    required this.name,
    required this.zhName,
    required this.exec,
  });

  final String id;
  final String name;
  final String zhName;
  final String exec;

  String displayName({required bool zh}) =>
      (zh && zhName.isNotEmpty) ? zhName : name;
}

/// Splits a freedesktop list value (`a;b;c;`) into trimmed non-empty parts.
List<String> parseDesktopListValue(String raw) => <String>[
  for (final part in raw.split(';'))
    if (part.trim().isNotEmpty) part.trim(),
];

/// Parses one `.desktop` file body into a [DesktopAppEntry], or `null` when the
/// file has no usable `[Desktop Entry]` name or is not an application.
///
/// Localized names use the same precedence as the rest of the desktop layer:
/// `Name[zh_CN]` then `Name[zh]`, falling back to `Name`.
DesktopAppEntry? parseDesktopAppEntry(
  String content, {
  required String desktopId,
  required String path,
}) {
  String? section;
  String? name;
  String? zhCnName;
  String? zhName;
  String icon = '';
  String type = 'Application';
  List<String> mimeTypes = const <String>[];
  bool hidden = false;
  bool noDisplay = false;

  for (final rawLine in const LineSplitter().convert(content)) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    if (line.startsWith('[') && line.endsWith(']')) {
      section = line.substring(1, line.length - 1).trim();
      continue;
    }
    if (section != 'Desktop Entry') continue;
    final eq = line.indexOf('=');
    if (eq <= 0) continue;
    final key = line.substring(0, eq).trim();
    final value = line.substring(eq + 1).trim();
    switch (key) {
      case 'Name':
        name = value;
      case 'Name[zh_CN]':
      case 'Name[zh-CN]':
        zhCnName = value;
      case 'Name[zh]':
        zhName = value;
      case 'Icon':
        icon = value;
      case 'Type':
        type = value;
      case 'MimeType':
        mimeTypes = parseDesktopListValue(value);
      case 'Hidden':
        hidden = value.toLowerCase() == 'true';
      case 'NoDisplay':
        noDisplay = value.toLowerCase() == 'true';
    }
  }
  final resolved = name ?? zhCnName ?? zhName;
  if (resolved == null || resolved.isEmpty) return null;
  if (type != 'Application') return null;
  return DesktopAppEntry(
    desktopId: desktopId,
    path: path,
    name: resolved,
    zhName: zhCnName ?? zhName ?? resolved,
    icon: icon,
    mimeTypes: mimeTypes,
    noDisplay: noDisplay,
    hidden: hidden,
  );
}

/// Parses every `[Desktop Action <id>]` block listed in `Actions=`.
///
/// Order follows `Actions=`, so the shortcut's own author controls the menu
/// order. Blocks not listed in `Actions=` are ignored, matching the spec.
List<DesktopActionEntry> parseDesktopActions(String content) {
  final declared = <String>[];
  final blocks = <String, Map<String, String>>{};
  String? section;
  for (final rawLine in const LineSplitter().convert(content)) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    if (line.startsWith('[') && line.endsWith(']')) {
      section = line.substring(1, line.length - 1).trim();
      if (section.startsWith('Desktop Action ')) {
        blocks.putIfAbsent(
          section.substring('Desktop Action '.length).trim(),
          () => <String, String>{},
        );
      }
      continue;
    }
    final eq = line.indexOf('=');
    if (eq <= 0) continue;
    final key = line.substring(0, eq).trim();
    final value = line.substring(eq + 1).trim();
    if (section == 'Desktop Entry' && key == 'Actions') {
      declared.addAll(parseDesktopListValue(value));
    } else if (section != null && section.startsWith('Desktop Action ')) {
      blocks[section.substring('Desktop Action '.length).trim()]?[key] = value;
    }
  }

  final out = <DesktopActionEntry>[];
  for (final id in declared) {
    final block = blocks[id];
    if (block == null) continue;
    final zhName = block['Name[zh_CN]'] ?? block['Name[zh]'];
    // `Name` is required by the spec, but localized-only files exist in the
    // wild, so fall back the same way the main entry parser does.
    final name = block['Name'] ?? zhName;
    final exec = block['Exec'];
    if (name == null || name.isEmpty || exec == null || exec.isEmpty) continue;
    out.add(
      DesktopActionEntry(
        id: id,
        name: name,
        zhName: zhName ?? name,
        exec: exec,
      ),
    );
  }
  return out;
}

/// Expands a freedesktop `Exec=` value into an argv list for [paths].
///
/// Honors freedesktop double-quote (`"..."`), single-quote (`'...'`), and
/// backslash escaping so executable paths and arguments containing spaces work.
/// Field codes follow the spec: `%f`/`%u` expand to one file (dropped when
/// [paths] is empty), `%F`/`%U` expand to every file as separate arguments,
/// `%i` expands to `--icon <icon>` when an icon is known, `%c` expands to
/// [name], and `%k`/`%d`/`%D`/`%n`/`%N`/`%v`/`%m` are dropped. `%%` becomes a
/// literal `%`.
List<String> buildDesktopExecArgv(
  String exec, {
  List<String> paths = const <String>[],
  String icon = '',
  String name = '',
}) {
  final out = <String>[];
  final buffer = StringBuffer();
  var inDouble = false;
  var inSingle = false;
  var hasToken = false;

  void flush() {
    if (hasToken || buffer.isNotEmpty) {
      out.add(buffer.toString());
      buffer.clear();
      hasToken = false;
    }
  }

  for (var i = 0; i < exec.length; i++) {
    final ch = exec[i];
    if (!inDouble && !inSingle && (ch == ' ' || ch == '\t')) {
      flush();
      continue;
    }
    if (!inSingle && ch == '"') {
      inDouble = !inDouble;
      hasToken = true;
      continue;
    }
    if (!inDouble && ch == "'") {
      inSingle = !inSingle;
      hasToken = true;
      continue;
    }
    if (ch == '\\' && !inSingle && i + 1 < exec.length) {
      final next = exec[i + 1];
      if (!inDouble ||
          next == '"' ||
          next == '`' ||
          next == r'$' ||
          next == '\\') {
        buffer.write(next);
        hasToken = true;
        i++;
        continue;
      }
    }
    if (ch != '%' || i == exec.length - 1) {
      buffer.write(ch);
      hasToken = true;
      continue;
    }
    final code = exec[++i];
    switch (code) {
      case '%':
        buffer.write('%');
        hasToken = true;
      case 'f':
      case 'u':
        // Inside a larger token (e.g. `--file=%f`) the path is appended; on
        // its own it becomes a separate argument (dropped if paths is empty).
        if (paths.isNotEmpty) {
          buffer.write(paths.first);
          hasToken = true;
        }
      case 'F':
      case 'U':
        flush();
        out.addAll(paths);
      case 'i':
        if (icon.isNotEmpty) {
          flush();
          out.addAll(<String>['--icon', icon]);
        }
      case 'c':
        if (name.isNotEmpty) {
          buffer.write(name);
          hasToken = true;
        }
      default:
        // %k %d %D %n %N %v %m and unknown codes are dropped.
        break;
    }
  }
  flush();
  return out;
}

/// Parses Freedesktop `mime/subclasses` (`child parent` per line).
Map<String, List<String>> parseMimeSubclasses(String content) {
  final out = <String, List<String>>{};
  for (final rawLine in const LineSplitter().convert(content)) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final space = line.indexOf(RegExp(r'\s+'));
    if (space <= 0) continue;
    final child = line.substring(0, space).trim();
    final parent = line.substring(space).trim();
    if (child.isEmpty || parent.isEmpty || child == parent) continue;
    final list = out[child] ??= <String>[];
    if (!list.contains(parent)) list.add(parent);
  }
  return out;
}

/// Resolved Freedesktop `mimeapps.list` associations for a single MIME type.
typedef MimeappsAssociations = ({
  String? defaultId,
  List<String> added,
  Set<String> removed,
});

/// Parses `[Default Applications]`, `[Added Associations]`, and
/// `[Removed Associations]` for [mime] from a single `mimeapps.list` body.
MimeappsAssociations parseMimeappsAssociations(String content, String mime) {
  String? section;
  String? defaultId;
  final added = <String>[];
  final removed = <String>{};
  for (final rawLine in const LineSplitter().convert(content)) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    if (line.startsWith('[') && line.endsWith(']')) {
      section = line.substring(1, line.length - 1).trim();
      continue;
    }
    final eq = line.indexOf('=');
    if (eq <= 0) continue;
    if (line.substring(0, eq).trim() != mime) continue;
    final values = parseDesktopListValue(line.substring(eq + 1));
    if (values.isEmpty) continue;
    switch (section) {
      case 'Default Applications':
        defaultId ??= values.first;
      case 'Added Associations':
        for (final v in values) {
          if (!added.contains(v)) added.add(v);
        }
      case 'Removed Associations':
        removed.addAll(values);
    }
  }
  return (defaultId: defaultId, added: added, removed: removed);
}

/// Index of installed applications, built by scanning XDG application dirs.
class DesktopAppIndex {
  DesktopAppIndex();

  List<DesktopAppEntry> _apps = const <DesktopAppEntry>[];
  Map<String, List<DesktopAppEntry>> _byMime =
      const <String, List<DesktopAppEntry>>{};
  Map<String, List<String>> _subclasses = const <String, List<String>>{};
  bool _loaded = false;
  Future<void>? _loading;
  DateTime? _loadedAt;

  bool get isLoaded => _loaded;

  static const Duration _cacheTtl = Duration(minutes: 5);

  /// All scanned applications, including ones with `NoDisplay`.
  List<DesktopAppEntry> get apps => _apps;

  /// All user-visible installed applications (`!hidden && !noDisplay`).
  List<DesktopAppEntry> get visibleApps => <DesktopAppEntry>[
    for (final app in _apps)
      if (!app.hidden && !app.noDisplay) app,
  ];

  /// XDG application directories in precedence order (user first).
  static List<String> applicationDirs({Map<String, String>? env}) {
    final e = env ?? Platform.environment;
    final home = e['HOME']?.trim() ?? '';
    final dataHome = e['XDG_DATA_HOME']?.trim();
    final dataDirsRaw = e['XDG_DATA_DIRS']?.trim();
    final dataDirs = (dataDirsRaw != null && dataDirsRaw.isNotEmpty)
        ? dataDirsRaw
              .split(':')
              .map((d) => d.trim())
              .where((d) => d.startsWith('/'))
              .toList(growable: false)
        : const <String>['/usr/local/share', '/usr/share'];
    return <String>[
      if (dataHome != null && dataHome.startsWith('/'))
        '${dataHome.replaceAll(RegExp(r'/+$'), '')}/applications'
      else if (home.startsWith('/'))
        '${home.replaceAll(RegExp(r'/+$'), '')}/.local/share/applications',
      for (final dir in dataDirs)
        '${dir.replaceAll(RegExp(r'/+$'), '')}/applications',
    ];
  }

  /// Loads the index once (or again after [_cacheTtl]).
  Future<void> ensureLoaded({bool force = false}) {
    if (_loading != null) return _loading!;
    final fresh = _loadedAt != null &&
        DateTime.now().difference(_loadedAt!) < _cacheTtl;
    if (_loaded && fresh && !force) return Future<void>.value();
    return _loading = _load().whenComplete(() => _loading = null);
  }

  /// Seeds in-memory apps and MIME subclasses directly for unit tests.
  void seedForTest({
    required List<DesktopAppEntry> apps,
    Map<String, List<String>> subclasses = const <String, List<String>>{},
  }) {
    final sorted = List<DesktopAppEntry>.of(apps)
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final byMime = <String, List<DesktopAppEntry>>{};
    for (final app in sorted) {
      if (app.hidden) continue;
      for (final mime in app.mimeTypes) {
        (byMime[mime] ??= <DesktopAppEntry>[]).add(app);
      }
    }
    _apps = List<DesktopAppEntry>.unmodifiable(sorted);
    _byMime = byMime;
    _subclasses = subclasses;
    _loaded = true;
    _loadedAt = DateTime.now();
  }

  Future<void> _load() async {
    final seen = <String>{};
    final apps = <DesktopAppEntry>[];
    for (final dir in applicationDirs()) {
      final directory = Directory(dir);
      List<FileSystemEntity> entries;
      try {
        if (!await directory.exists()) continue;
        entries = await directory.list(followLinks: false).toList();
      } on FileSystemException {
        continue;
      }
      for (final entity in entries) {
        if (entity is! File) continue;
        final path = entity.path;
        if (!path.toLowerCase().endsWith('.desktop')) continue;
        final id = path.split('/').last;
        // User dirs shadow system ones, so the first hit wins.
        if (!seen.add(id)) continue;
        String content;
        try {
          content = await entity.readAsString();
        } on FileSystemException {
          continue;
        }
        final parsed = parseDesktopAppEntry(
          content,
          desktopId: id,
          path: path,
        );
        if (parsed != null) apps.add(parsed);
      }
    }
    apps.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    final byMime = <String, List<DesktopAppEntry>>{};
    for (final app in apps) {
      if (app.hidden) continue;
      for (final mime in app.mimeTypes) {
        (byMime[mime] ??= <DesktopAppEntry>[]).add(app);
      }
    }
    final subclasses = await _loadMimeSubclasses();
    _apps = List<DesktopAppEntry>.unmodifiable(apps);
    _byMime = byMime;
    _subclasses = subclasses;
    _loaded = true;
    _loadedAt = DateTime.now();
  }

  static Future<Map<String, List<String>>> _loadMimeSubclasses() async {
    final out = <String, List<String>>{};
    final home = Platform.environment['HOME']?.trim() ?? '';
    final candidates = <String>[
      '/usr/share/mime/subclasses',
      '/usr/local/share/mime/subclasses',
      if (home.startsWith('/')) '$home/.local/share/mime/subclasses',
    ];
    for (final path in candidates) {
      final file = File(path);
      try {
        if (!await file.exists()) continue;
        final parsed = parseMimeSubclasses(await file.readAsString());
        for (final entry in parsed.entries) {
          final target = out[entry.key] ??= <String>[];
          for (final parent in entry.value) {
            if (!target.contains(parent)) target.add(parent);
          }
        }
      } on FileSystemException {
        continue;
      }
    }
    return out;
  }

  /// Resolves [mime] plus its Freedesktop parent subclasses (BFS order),
  /// stopping before catch-all `application/octet-stream`.
  List<String> _mimeHierarchy(String mime) {
    final visited = <String>{mime};
    final queue = <String>[mime];
    final out = <String>[];
    while (queue.isNotEmpty) {
      final cur = queue.removeAt(0);
      out.add(cur);
      final parents = _subclasses[cur];
      if (parents == null) continue;
      for (final parent in parents) {
        if (parent == 'application/octet-stream') continue;
        if (visited.add(parent)) queue.add(parent);
      }
    }
    return out;
  }

  /// Applications capable of opening [mime], ordered by relevance:
  /// default app first, then exact MIME & `[Added Associations]` handlers,
  /// then Freedesktop parent-subclass handlers (e.g. `text/x-python` ->
  /// `text/plain`), then `<major>/*` wildcard handlers.
  List<DesktopAppEntry> appsForMime(
    String mime, {
    String? defaultDesktopId,
    List<String> addedDesktopIds = const <String>[],
    Set<String> removedDesktopIds = const <String>{},
  }) {
    String normalizeId(String id) {
      final trimmed = id.trim();
      if (trimmed.isEmpty) return '';
      return trimmed.endsWith('.desktop') ? trimmed : '$trimmed.desktop';
    }

    final normalizedDefault = normalizeId(defaultDesktopId ?? '');
    final removed = <String>{
      for (final id in removedDesktopIds)
        if (normalizeId(id).isNotEmpty) normalizeId(id),
    };
    final seen = <String>{};
    final visible = <DesktopAppEntry>[];

    void addApp(DesktopAppEntry? app, {bool allowNoDisplay = false}) {
      if (app == null || app.hidden) return;
      if (!allowNoDisplay && app.noDisplay) return;
      if (removed.contains(app.desktopId) &&
          app.desktopId != normalizedDefault) {
        return;
      }
      if (seen.add(app.desktopId)) visible.add(app);
    }

    void addAll(List<DesktopAppEntry>? candidates) {
      if (candidates == null) return;
      for (final app in candidates) {
        addApp(app);
      }
    }

    // 1. Default application leads unconditionally if present on disk.
    if (normalizedDefault.isNotEmpty) {
      addApp(byDesktopId(normalizedDefault), allowNoDisplay: true);
    }
    // 2. User-added associations from mimeapps.list.
    for (final raw in addedDesktopIds) {
      final id = normalizeId(raw);
      if (id.isNotEmpty) addApp(byDesktopId(id));
    }
    // 3. Exact MIME and Freedesktop parent subclasses (e.g. text/plain).
    final hierarchy = _mimeHierarchy(mime);
    for (final m in hierarchy) {
      addAll(_byMime[m]);
    }
    // 4. `<major>/*` wildcard handlers for each MIME in the hierarchy.
    for (final m in hierarchy) {
      final slash = m.indexOf('/');
      if (slash > 0) {
        final major = m.substring(0, slash);
        addAll(_byMime['$major/*']);
      }
    }
    return visible;
  }

  /// Looks up a scanned application by desktop id.
  DesktopAppEntry? byDesktopId(String desktopId) {
    final normalized = desktopId.endsWith('.desktop')
        ? desktopId
        : '$desktopId.desktop';
    return _apps.where((a) => a.desktopId == normalized).firstOrNull;
  }
}

/// Shared index used by the desktop icons menu and Open With dialog.
final DesktopAppIndex shellDesktopAppIndex = DesktopAppIndex();

/// Reads merged `[Default Applications]`, `[Added Associations]`, and
/// `[Removed Associations]` for [mime] across XDG `mimeapps.list` files.
MimeappsAssociations mimeappsAssociationsForMime(
  String mime, {
  Map<String, String>? env,
}) {
  final e = env ?? Platform.environment;
  final home = e['HOME']?.trim() ?? '';
  final configHome = _dirOr(e['XDG_CONFIG_HOME'], home, '.config');
  final dataHome = _dirOr(e['XDG_DATA_HOME'], home, '.local/share');
  final dataDirsRaw = e['XDG_DATA_DIRS']?.trim();
  final dataDirs = (dataDirsRaw != null && dataDirsRaw.isNotEmpty)
      ? dataDirsRaw
            .split(':')
            .map((d) => d.trim())
            .where((d) => d.startsWith('/'))
            .toList(growable: false)
      : const <String>['/usr/local/share', '/usr/share'];

  final candidates = <String>[
    if (configHome.isNotEmpty) '$configHome/mimeapps.list',
    if (dataHome.isNotEmpty) '$dataHome/applications/mimeapps.list',
    if (dataHome.isNotEmpty) '$dataHome/mimeapps.list',
    for (final dir in dataDirs) '$dir/applications/mimeapps.list',
    for (final dir in dataDirs) '$dir/mimeapps.list',
  ];
  String? defaultId;
  final added = <String>[];
  final removed = <String>{};
  for (final path in candidates) {
    final file = File(path);
    try {
      if (!file.existsSync()) continue;
      final assoc = parseMimeappsAssociations(file.readAsStringSync(), mime);
      defaultId ??= assoc.defaultId;
      for (final id in assoc.added) {
        if (!removed.contains(id) && !added.contains(id)) added.add(id);
      }
      for (final id in assoc.removed) {
        if (!added.contains(id)) removed.add(id);
      }
    } on FileSystemException {
      continue;
    }
  }
  return (defaultId: defaultId, added: added, removed: removed);
}

/// Reads `[Default Applications]` for [mime] from the XDG `mimeapps.list`
/// files, in precedence order. Pure parsing, no subprocess.
String? defaultDesktopIdForMime(
  String mime, {
  Map<String, String>? env,
}) => mimeappsAssociationsForMime(mime, env: env).defaultId;

/// Sets [desktopId] as the default application for [mime] via `gio mime`,
/// falling back to updating `$XDG_CONFIG_HOME/mimeapps.list`.
Future<bool> setDefaultDesktopAppForMime(
  String mime,
  String desktopId, {
  Map<String, String>? env,
}) async {
  final cleanMime = mime.trim();
  final cleanId = desktopId.trim();
  if (cleanMime.isEmpty || cleanId.isEmpty) return false;
  final normalizedId = cleanId.endsWith('.desktop')
      ? cleanId
      : '$cleanId.desktop';
  if (env == null && resolveCommandPath('gio') != null) {
    final res = await runDetached(
      'gio',
      <String>['mime', cleanMime, normalizedId],
      timeout: const Duration(seconds: 5),
    );
    if (res.exitCode == 0) return true;
  }
  final e = env ?? Platform.environment;
  final home = e['HOME']?.trim() ?? '';
  final configHome = _dirOr(e['XDG_CONFIG_HOME'], home, '.config');
  if (configHome.isEmpty) return false;
  final file = File('$configHome/mimeapps.list');
  try {
    await Directory(configHome).create(recursive: true);
    final existing = await file.exists() ? await file.readAsString() : '';
    final updated = upsertMimeappsDefault(existing, cleanMime, normalizedId);
    await file.writeAsString(updated);
    return true;
  } on FileSystemException {
    return false;
  }
}

/// Pure helper that inserts or replaces `mime=desktopId;` under
/// `[Default Applications]` in a `mimeapps.list` file body.
String upsertMimeappsDefault(String content, String mime, String desktopId) {
  final lines = content.isEmpty
      ? <String>[]
      : const LineSplitter().convert(content).toList();
  var inDefault = false;
  var foundSection = false;
  var replaced = false;
  var insertIdx = lines.length;
  for (var i = 0; i < lines.length; i++) {
    final trimmed = lines[i].trim();
    if (trimmed.startsWith('[') && trimmed.endsWith(']')) {
      if (inDefault && !replaced) {
        insertIdx = i;
        break;
      }
      inDefault = trimmed.substring(1, trimmed.length - 1).trim() ==
          'Default Applications';
      if (inDefault) foundSection = true;
      continue;
    }
    if (inDefault) {
      final eq = trimmed.indexOf('=');
      if (eq > 0 && trimmed.substring(0, eq).trim() == mime) {
        lines[i] = '$mime=$desktopId;';
        replaced = true;
        break;
      }
    }
  }
  if (!replaced) {
    if (foundSection) {
      lines.insert(insertIdx, '$mime=$desktopId;');
    } else {
      if (lines.isNotEmpty && lines.last.trim().isNotEmpty) lines.add('');
      lines.add('[Default Applications]');
      lines.add('$mime=$desktopId;');
    }
  }
  return '${lines.join('\n')}\n';
}

/// Detects the MIME type of [path], preferring [cachedMime] and falling back
/// to `gio info -a standard::content-type` for extensionless/unknown files.
Future<String?> detectMimeTypeForPath(
  String path, {
  String? cachedMime,
}) async {
  if (cachedMime != null && cachedMime.trim().isNotEmpty) {
    return cachedMime.trim();
  }
  if (!path.startsWith('/') || resolveCommandPath('gio') == null) return null;
  final res = await runDetached(
    'gio',
    <String>['info', '-a', 'standard::content-type', '--', path],
    timeout: const Duration(seconds: 3),
  );
  if (res.exitCode != 0) return null;
  for (final raw in const LineSplitter().convert(res.stdout)) {
    final line = raw.trim();
    if (line.startsWith('standard::content-type:')) {
      final val = line.substring('standard::content-type:'.length).trim();
      if (val.contains('/')) return val;
    }
  }
  return null;
}

String _dirOr(String? explicit, String home, String fallback) {
  if (explicit != null && explicit.startsWith('/')) {
    return explicit.replaceAll(RegExp(r'/+$'), '');
  }
  if (!home.startsWith('/')) return '';
  return '${home.replaceAll(RegExp(r'/+$'), '')}/$fallback';
}

/// Parses `[Default Applications]` for one MIME type out of `mimeapps.list`.
String? parseMimeappsDefault(String content, String mime) {
  String? section;
  for (final rawLine in const LineSplitter().convert(content)) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    if (line.startsWith('[') && line.endsWith(']')) {
      section = line.substring(1, line.length - 1).trim();
      continue;
    }
    if (section != 'Default Applications') continue;
    final eq = line.indexOf('=');
    if (eq <= 0) continue;
    if (line.substring(0, eq).trim() != mime) continue;
    final values = parseDesktopListValue(line.substring(eq + 1));
    if (values.isNotEmpty) return values.first;
  }
  return null;
}

/// Launches [paths] with the application described by [desktopFilePath]
/// using `gio launch` when available, falling back to direct `Exec=` expansion.
Future<bool> openPathsWithDesktopFile(
  String desktopFilePath,
  List<String> paths,
) async {
  if (!desktopFilePath.startsWith('/')) return false;
  final file = File(desktopFilePath);
  if (!file.existsSync()) return false;
  final clean = <String>[
    for (final p in paths)
      if (p.trim().startsWith('/')) p.trim(),
  ];
  final env = WaylandDisplay.openerEnvironment();
  if (resolveCommandPath('gio') != null) {
    return spawnDetachedFireAndForget(
      'gio',
      <String>['launch', desktopFilePath, ...clean],
      environment: env,
    );
  }
  String content;
  try {
    content = await file.readAsString();
  } on FileSystemException {
    return false;
  }
  String? exec;
  String icon = '';
  String name = '';
  String? section;
  for (final rawLine in const LineSplitter().convert(content)) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    if (line.startsWith('[') && line.endsWith(']')) {
      section = line.substring(1, line.length - 1).trim();
      continue;
    }
    if (section != 'Desktop Entry') continue;
    final eq = line.indexOf('=');
    if (eq <= 0) continue;
    final key = line.substring(0, eq).trim();
    final value = line.substring(eq + 1).trim();
    if (key == 'Exec') exec = value;
    if (key == 'Icon') icon = value;
    if (key == 'Name') name = value;
  }
  if (exec == null || exec.isEmpty) return false;
  final argv = buildDesktopExecArgv(
    exec,
    paths: clean,
    icon: icon,
    name: name,
  );
  if (argv.isEmpty) return false;
  final resolved = resolveCommandPath(argv.first) ?? argv.first;
  return spawnDetachedFireAndForget(
    resolved,
    argv.sublist(1),
    environment: env,
  );
}

/// Runs one `[Desktop Action ...]` of a `.desktop` file.
Future<bool> launchDesktopAction({
  required String desktopFilePath,
  required String exec,
  String icon = '',
  String name = '',
}) async {
  // A `[Desktop Action]` operates on the application itself, not on a file:
  // per the spec `%f`/`%u` stay unexpanded here, so no path is passed.
  final argv = buildDesktopExecArgv(exec, icon: icon, name: name);
  if (argv.isEmpty) return false;
  final program = argv.first;
  final resolved = resolveCommandPath(program) ?? program;
  return spawnDetachedFireAndForget(
    resolved,
    argv.sublist(1),
    environment: WaylandDisplay.openerEnvironment(),
  );
}

/// Reads a `.desktop` file and returns its declared actions.
Future<List<DesktopActionEntry>> readDesktopActions(String path) async {
  try {
    final content = await File(path).readAsString();
    return parseDesktopActions(content);
  } on FileSystemException {
    return const <DesktopActionEntry>[];
  }
}
