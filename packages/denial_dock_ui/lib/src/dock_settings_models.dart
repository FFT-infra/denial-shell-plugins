part of 'dock_settings.dart';


class DockPin {
  const DockPin({required this.id, required this.appId, required this.name});

  /// Opaque launch identity. [appId] is only the icon identity.
  final String id;
  final String appId;
  final String name;

  Map<String, String> toJson() => {'id': id, 'appId': appId, 'name': name};
}

/// How a folder stack opens. `auto` follows Finder: a fan while the folder fits
/// one column, a grid once it would run off the screen.
enum DockStackMode { auto, fan, grid, list }

extension DockStackModeKey on DockStackMode {
  String get key => switch (this) {
    DockStackMode.auto => 'auto',
    DockStackMode.fan => 'fan',
    DockStackMode.grid => 'grid',
    DockStackMode.list => 'list',
  };

  static DockStackMode parse(Object? value) => switch (value) {
    'fan' => DockStackMode.fan,
    'grid' => DockStackMode.grid,
    'list' => DockStackMode.list,
    _ => DockStackMode.auto,
  };
}

/// The order a folder stack lists its files in, matching Finder's Stack menu.
/// `manual` is the order the user dragged into place.
enum DockStackSortMode { added, modified, name, kind, manual }

extension DockStackSortModeKey on DockStackSortMode {
  String get key => switch (this) {
    DockStackSortMode.added => 'added',
    DockStackSortMode.modified => 'modified',
    DockStackSortMode.name => 'name',
    DockStackSortMode.kind => 'kind',
    DockStackSortMode.manual => 'manual',
  };

  static DockStackSortMode parse(Object? value) => switch (value) {
    'modified' => DockStackSortMode.modified,
    'name' => DockStackSortMode.name,
    'kind' => DockStackSortMode.kind,
    'manual' => DockStackSortMode.manual,
    _ => DockStackSortMode.added,
  };
}

/// A user-created folder on the Dock grouping multiple application IDs into a
/// single 2x2 mini-grid tile that expands into a popover app grid on tap.
class DockAppGroup {
  const DockAppGroup({
    required this.id,
    required this.name,
    required this.appIds,
  });

  final String id;
  final String name;
  final List<String> appIds;

  DockAppGroup copyWith({
    String? id,
    String? name,
    List<String>? appIds,
  }) => DockAppGroup(
    id: id ?? this.id,
    name: name ?? this.name,
    appIds: appIds ?? this.appIds,
  );

  Map<String, Object> toJson() => <String, Object>{
    'id': id,
    'name': name,
    'appIds': appIds,
  };

  static DockAppGroup? fromJson(Object? value) {
    if (value is! Map) return null;
    final rawName = value['name'];
    if (rawName is! String || rawName.trim().isEmpty) return null;
    final name = rawName.trim();
    final rawId = value['id'];
    final id = rawId is String && rawId.trim().isNotEmpty
        ? rawId.trim()
        : 'group_${name.hashCode.toUnsigned(32)}';
    final rawApps = value['appIds'];
    final appIds = <String>[];
    final seen = <String>{};
    if (rawApps is List) {
      for (final item in rawApps) {
        if (item is String && item.trim().isNotEmpty) {
          final cleaned = item.trim();
          if (seen.add(cleaned)) appIds.add(cleaned);
        }
      }
    }
    return DockAppGroup(
      id: id,
      name: name,
      appIds: List<String>.unmodifiable(appIds),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DockAppGroup &&
      other.id == id &&
      other.name == name &&
      other.appIds.length == appIds.length &&
      Iterable<int>.generate(
        appIds.length,
      ).every((i) => other.appIds[i] == appIds[i]);

  @override
  int get hashCode => Object.hash(id, name, Object.hashAll(appIds));
}

/// A user-defined command, script, or URL shortcut pinned on the Dock.
class DockCustomShortcut {
  const DockCustomShortcut({
    required this.id,
    required this.label,
    required this.command,
    this.iconName = 'terminal',
    this.isUrl = false,
  });

  final String id;
  final String label;
  final String command;
  final String iconName;
  final bool isUrl;

  DockCustomShortcut copyWith({
    String? id,
    String? label,
    String? command,
    String? iconName,
    bool? isUrl,
  }) => DockCustomShortcut(
    id: id ?? this.id,
    label: label ?? this.label,
    command: command ?? this.command,
    iconName: iconName ?? this.iconName,
    isUrl: isUrl ?? this.isUrl,
  );

  Map<String, Object> toJson() => <String, Object>{
    'id': id,
    'label': label,
    'command': command,
    'iconName': iconName,
    if (isUrl) 'isUrl': true,
  };

  static DockCustomShortcut? fromJson(Object? value) {
    if (value is! Map) return null;
    final rawCommand = value['command'];
    if (rawCommand is! String || rawCommand.trim().isEmpty) return null;
    final command = rawCommand.trim();
    final rawLabel = value['label'];
    final label = rawLabel is String && rawLabel.trim().isNotEmpty
        ? rawLabel.trim()
        : command;
    final rawId = value['id'];
    final id = rawId is String && rawId.trim().isNotEmpty
        ? rawId.trim()
        : 'shortcut_${command.hashCode.toUnsigned(32)}';
    final rawIcon = value['iconName'];
    final iconName = rawIcon is String && rawIcon.trim().isNotEmpty
        ? rawIcon.trim()
        : 'terminal';
    return DockCustomShortcut(
      id: id,
      label: label,
      command: command,
      iconName: iconName,
      isUrl: value['isUrl'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DockCustomShortcut &&
      other.id == id &&
      other.label == label &&
      other.command == command &&
      other.iconName == iconName &&
      other.isUrl == isUrl;

  @override
  int get hashCode => Object.hash(id, label, command, iconName, isUrl);
}

/// A single file pinned to the accessory end of the dock, the way macOS lets
/// you drag one file out of a stack and keep it there.
class DockFile {
  const DockFile({required this.path, required this.label});

  final String path;
  final String label;

  Map<String, Object> toJson() => {'path': path, 'label': label};

  static DockFile? fromJson(Object? value) {
    if (value is! Map) return null;
    final path = value['path'];
    if (path is! String || !path.startsWith('/')) return null;
    final label = value['label'];
    return DockFile(
      path: path,
      label: label is String && label.trim().isNotEmpty
          ? label.trim()
          : folderLabel(path),
    );
  }
}

/// A folder shortcut pinned to the accessory end of the dock.
class DockFolder {
  const DockFolder({
    required this.path,
    required this.label,
    this.view = DockStackMode.auto,
    this.sort = DockStackSortMode.added,
    this.order = const [],
    this.stacked = true,
  });

  final String path;
  final String label;
  final DockStackMode view;
  final DockStackSortMode sort;

  /// File names in the order the user dragged them, used by [sort] `manual`.
  /// Names rather than paths so a folder that moves on disk keeps its order.
  final List<String> order;

  /// Whether the icon shows a pile of the newest files or a plain folder.
  final bool stacked;

  Map<String, Object> toJson() => {
    'path': path,
    'label': label,
    'view': view.key,
    'sort': sort.key,
    if (order.isNotEmpty) 'order': order,
    if (!stacked) 'stacked': false,
  };

  static DockFolder? fromJson(Object? value) {
    if (value is! Map) return null;
    final path = value['path'];
    if (path is! String || !path.startsWith('/')) return null;
    final label = value['label'];
    final order = value['order'];
    return DockFolder(
      path: normalizeFolderPath(path),
      label: label is String && label.trim().isNotEmpty
          ? label.trim()
          : folderLabel(path),
      view: DockStackModeKey.parse(value['view']),
      sort: DockStackSortModeKey.parse(value['sort']),
      order: order is List
          ? List.unmodifiable(order.whereType<String>())
          : const [],
      stacked: value['stacked'] != false,
    );
  }
}

/// Shortens `/home/me/Documents` style paths the way a file manager labels a
/// shortcut: the last segment, or the home directory itself.
String folderLabel(String path, {String homeLabel = 'Home', String? home}) {
  final normalized = normalizeFolderPath(path);
  final resolvedHome = home ?? Platform.environment['HOME'];
  if (resolvedHome != null && normalized == normalizeFolderPath(resolvedHome)) {
    return homeLabel;
  }
  final segments = normalized.split('/').where((part) => part.isNotEmpty);
  return segments.isEmpty ? normalized : segments.last;
}

/// Drops duplicate separators and a trailing slash so two spellings of the
/// same directory compare equal.
String normalizeFolderPath(String path) {
  final trimmed = path.trim();
  if (trimmed.isEmpty) return trimmed;
  final collapsed = trimmed.replaceAll(RegExp('/+'), '/');
  final withoutTrailing = collapsed.length > 1 && collapsed.endsWith('/')
      ? collapsed.substring(0, collapsed.length - 1)
      : collapsed;
  return withoutTrailing;
}

/// Canonical keys and normalization helpers for the mixed right-zone accessory
/// order (`folder:/path`, `file:/path`, `shortcut:id`).
abstract final class DockAccessoryKey {
  static const String folderPrefix = 'folder:';
  static const String filePrefix = 'file:';
  static const String shortcutPrefix = 'shortcut:';

  static String folderKey(String path) =>
      '$folderPrefix${normalizeFolderPath(path)}';

  static String fileKey(String path) =>
      '$filePrefix${normalizeFolderPath(path)}';

  static String shortcutKey(String id) => '$shortcutPrefix${id.trim()}';

  static String? normalizeKey(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith(folderPrefix)) {
      final path = normalizeFolderPath(trimmed.substring(folderPrefix.length));
      return path.isEmpty ? null : '$folderPrefix$path';
    }
    if (trimmed.startsWith(filePrefix)) {
      final path = normalizeFolderPath(trimmed.substring(filePrefix.length));
      return path.isEmpty ? null : '$filePrefix$path';
    }
    if (trimmed.startsWith(shortcutPrefix)) {
      final id = trimmed.substring(shortcutPrefix.length).trim();
      return id.isEmpty ? null : '$shortcutPrefix$id';
    }
    return null;
  }

  /// Normalizes [accessoryOrder] against [folders], [files], and
  /// [customShortcuts]: keeps valid existing entries in their stored order,
  /// deduplicates, and appends any unlisted items in `folders -> files ->
  /// customShortcuts` order (preserving legacy layout when [accessoryOrder] is
  /// empty).
  static List<String> normalizeOrder({
    required Iterable<DockFolder> folders,
    required Iterable<DockFile> files,
    required Iterable<DockCustomShortcut> customShortcuts,
    required Iterable<String> accessoryOrder,
  }) {
    final valid = <String>{
      for (final f in folders) folderKey(f.path),
      for (final f in files) fileKey(f.path),
      for (final s in customShortcuts) shortcutKey(s.id),
    };
    if (valid.isEmpty) return const <String>[];
    final out = <String>[];
    final seen = <String>{};
    for (final raw in accessoryOrder) {
      final key = normalizeKey(raw);
      if (key == null || !valid.contains(key)) continue;
      if (seen.add(key)) out.add(key);
    }
    for (final f in folders) {
      final key = folderKey(f.path);
      if (seen.add(key)) out.add(key);
    }
    for (final f in files) {
      final key = fileKey(f.path);
      if (seen.add(key)) out.add(key);
    }
    for (final s in customShortcuts) {
      final key = shortcutKey(s.id);
      if (seen.add(key)) out.add(key);
    }
    return List<String>.unmodifiable(out);
  }
}
