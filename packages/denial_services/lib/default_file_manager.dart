import 'dart:async';
import 'dart:io';

import 'detached_run.dart';

/// Resolved display names for the desktop session's default file manager
/// (`inode/directory` handler).
class DefaultFileManagerInfo {
  const DefaultFileManagerInfo({
    required this.desktopId,
    required this.enName,
    required this.zhName,
  });

  static const DefaultFileManagerInfo fallback = DefaultFileManagerInfo(
    desktopId: '',
    enName: 'Files',
    zhName: '文件管理器',
  );

  final String desktopId;
  final String enName;
  final String zhName;

  String name({required bool zh}) => zh ? zhName : enName;

  String openLabel({required bool zh}) =>
      zh ? '在 $zhName 中打开' : 'Open in $enName';

  String moreLabel({required bool zh, required int count}) => zh
      ? '还有 $count 项，在 $zhName 中打开'
      : '$count More in $enName';

  String showLabel({required bool zh}) =>
      zh ? '在 $zhName 中显示' : 'Show in $enName';
}

/// Resolves and caches the session's default file manager name from XDG
/// `mimeapps.list` and `.desktop` entries, with `xdg-mime` fallback.
abstract final class DefaultFileManager {
  static DefaultFileManagerInfo _cached = DefaultFileManagerInfo.fallback;
  static DateTime? _lastResolved;
  static Future<DefaultFileManagerInfo>? _inFlight;
  static final List<void Function()> _listeners = <void Function()>[];

  static const Duration _cacheTtl = Duration(seconds: 60);

  /// Synchronous best-effort cached value (immediately returns fallback or
  /// previously resolved value without blocking the UI thread).
  static DefaultFileManagerInfo get current {
    _ensureFresh();
    return _cached;
  }

  /// Registers a listener notified when asynchronous resolution updates [current].
  static void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) {
      _listeners.add(listener);
    }
  }

  static void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  /// Refreshes the cached default file manager asynchronously.
  static Future<DefaultFileManagerInfo> resolve({bool force = false}) {
    final now = DateTime.now();
    if (!force &&
        _lastResolved != null &&
        now.difference(_lastResolved!) < _cacheTtl) {
      return Future<DefaultFileManagerInfo>.value(_cached);
    }
    return _inFlight ??= _resolveImpl().whenComplete(() {
      _inFlight = null;
    });
  }

  static void _ensureFresh() {
    final now = DateTime.now();
    if (_inFlight != null) return;
    if (_lastResolved != null && now.difference(_lastResolved!) < _cacheTtl) {
      return;
    }
    unawaited(resolve());
  }

  static Future<DefaultFileManagerInfo> _resolveImpl() async {
    String? desktopId = _findDefaultDesktopIdFromMimeapps();
    if (desktopId == null || desktopId.isEmpty) {
      try {
        final result = await runDetached(
          'xdg-mime',
          const <String>['query', 'default', 'inode/directory'],
          timeout: const Duration(seconds: 2),
        );
        if (result.exitCode == 0) {
          final raw = result.stdout.trim();
          if (raw.isNotEmpty) desktopId = raw;
        }
      } catch (_) {
        // Fall through to fallback.
      }
    }

    final resolved = desktopId == null || desktopId.isEmpty
        ? DefaultFileManagerInfo.fallback
        : _resolveDesktopFile(desktopId) ??
              _fallbackInfoFromDesktopId(desktopId);

    _lastResolved = DateTime.now();
    final changed =
        resolved.desktopId != _cached.desktopId ||
        resolved.enName != _cached.enName ||
        resolved.zhName != _cached.zhName;
    _cached = resolved;
    if (changed) {
      for (final fn in List<void Function()>.of(_listeners)) {
        fn();
      }
    }
    return resolved;
  }

  static String? _findDefaultDesktopIdFromMimeapps() {
    final env = Platform.environment;
    final home = env['HOME']?.trim() ?? '';
    final xdgConfig = env['XDG_CONFIG_HOME']?.trim();
    final xdgData = env['XDG_DATA_HOME']?.trim();
    final configHome = (xdgConfig != null && xdgConfig.isNotEmpty)
        ? xdgConfig
        : (home.isNotEmpty ? '$home/.config' : '');
    final dataHome = (xdgData != null && xdgData.isNotEmpty)
        ? xdgData
        : (home.isNotEmpty ? '$home/.local/share' : '');

    final candidates = <String>[
      if (configHome.isNotEmpty) '$configHome/mimeapps.list',
      if (dataHome.isNotEmpty) '$dataHome/applications/mimeapps.list',
      '/etc/xdg/mimeapps.list',
      '/usr/local/share/applications/mimeapps.list',
      '/usr/share/applications/mimeapps.list',
    ];
    for (final path in candidates) {
      final file = File(path);
      if (!file.existsSync()) continue;
      try {
        final found = parseMimeappsDirectoryHandler(file.readAsStringSync());
        if (found != null && found.isNotEmpty) return found;
      } catch (_) {
        // Ignore unreadable files.
      }
    }
    return null;
  }

  static DefaultFileManagerInfo? _resolveDesktopFile(String desktopId) {
    final normalized = desktopId.endsWith('.desktop')
        ? desktopId
        : '$desktopId.desktop';
    final env = Platform.environment;
    final home = env['HOME']?.trim() ?? '';
    final xdgData = env['XDG_DATA_HOME']?.trim();
    final dataHome = (xdgData != null && xdgData.isNotEmpty)
        ? xdgData
        : (home.isNotEmpty ? '$home/.local/share' : '');
    final dataDirsRaw = env['XDG_DATA_DIRS']?.trim();
    final dataDirs = (dataDirsRaw != null && dataDirsRaw.isNotEmpty)
        ? dataDirsRaw
              .split(':')
              .where((d) => d.trim().isNotEmpty)
              .map((d) => d.trim())
              .toList()
        : const <String>['/usr/local/share', '/usr/share'];

    final dirs = <String>[
      if (dataHome.isNotEmpty) '$dataHome/applications',
      for (final d in dataDirs) '$d/applications',
    ];
    for (final dir in dirs) {
      final file = File('$dir/$normalized');
      if (!file.existsSync()) continue;
      try {
        final parsed = parseDesktopEntryNames(
          file.readAsStringSync(),
          desktopId: normalized,
        );
        if (parsed != null) return parsed;
      } catch (_) {
        // Ignore unreadable desktop file.
      }
    }
    return null;
  }

  /// Parses an XDG `mimeapps.list` body and returns the first configured
  /// `inode/directory` desktop ID from `[Default Applications]` (falling back
  /// to `[Added Associations]`).
  static String? parseMimeappsDirectoryHandler(String content) {
    String? section;
    String? addedFallback;
    for (final rawLine in content.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      if (line.startsWith('[') && line.endsWith(']')) {
        section = line.substring(1, line.length - 1).trim();
        continue;
      }
      final eq = line.indexOf('=');
      if (eq <= 0) continue;
      final key = line.substring(0, eq).trim();
      if (key != 'inode/directory') continue;
      final values = line
          .substring(eq + 1)
          .split(';')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty);
      if (values.isEmpty) continue;
      if (section == 'Default Applications') {
        return values.first;
      }
      if (section == 'Added Associations' && addedFallback == null) {
        addedFallback = values.first;
      }
    }
    return addedFallback;
  }

  /// Parses `[Desktop Entry]` `Name`, `Name[zh_CN]`, and `Name[zh]` fields.
  static DefaultFileManagerInfo? parseDesktopEntryNames(
    String content, {
    required String desktopId,
  }) {
    var inEntry = false;
    String? enName;
    String? zhCnName;
    String? zhName;
    for (final rawLine in content.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      if (line.startsWith('[') && line.endsWith(']')) {
        final section = line.substring(1, line.length - 1).trim();
        if (inEntry && section != 'Desktop Entry') break;
        inEntry = section == 'Desktop Entry';
        continue;
      }
      if (!inEntry) continue;
      final eq = line.indexOf('=');
      if (eq <= 0) continue;
      final key = line.substring(0, eq).trim();
      final value = line.substring(eq + 1).trim();
      if (value.isEmpty) continue;
      if (key == 'Name') {
        enName = value;
      } else if (key == 'Name[zh_CN]') {
        zhCnName = value;
      } else if (key == 'Name[zh]' || key == 'Name[zh_SG]') {
        zhName ??= value;
      }
    }
    final resolvedEn = enName ?? zhCnName ?? zhName;
    if (resolvedEn == null || resolvedEn.isEmpty) return null;
    final resolvedZh = zhCnName ?? zhName ?? resolvedEn;
    return DefaultFileManagerInfo(
      desktopId: desktopId,
      enName: resolvedEn,
      zhName: resolvedZh,
    );
  }

  static DefaultFileManagerInfo _fallbackInfoFromDesktopId(String desktopId) {
    final lower = desktopId.toLowerCase();
    if (lower.contains('dolphin')) {
      return DefaultFileManagerInfo(
        desktopId: desktopId,
        enName: 'Dolphin',
        zhName: 'Dolphin',
      );
    }
    if (lower.contains('nautilus')) {
      return DefaultFileManagerInfo(
        desktopId: desktopId,
        enName: 'Files',
        zhName: '文件',
      );
    }
    if (lower.contains('thunar')) {
      return DefaultFileManagerInfo(
        desktopId: desktopId,
        enName: 'Thunar',
        zhName: 'Thunar',
      );
    }
    if (lower.contains('nemo')) {
      return DefaultFileManagerInfo(
        desktopId: desktopId,
        enName: 'Nemo',
        zhName: 'Nemo',
      );
    }
    if (lower.contains('pcmanfm')) {
      return DefaultFileManagerInfo(
        desktopId: desktopId,
        enName: 'PCManFM',
        zhName: 'PCManFM',
      );
    }
    return DefaultFileManagerInfo.fallback;
  }
}
