/// Pure-Dart spatial layout profiles store persisted under `'shell.layout_profiles'`
/// in [KitStore].
///
/// Captures and restores structural layout domains (`barModeKey`, `dockEnabled`,
/// `barLayout`, `dockLayout`, `surfaceInstances`, `monitorOverrides`,
/// `desktopWidgets`, `desktopGeo`, `panelLayoutState`, `dockExtraState`) while
/// explicitly preserving user color palette, theme, and wallpaper untouched.
///
/// Kept free of Flutter imports so unit tests execute directly under `dart`.
library;

import 'package:denial_design/kit_desktop_widgets.dart';
import 'package:denial_design/kit_store.dart';

/// Whitelisted structural layout keys stored inside a [ShellLayoutProfile].
const Set<String> kShellLayoutProfileKeys = <String>{
  'barModeKey',
  'dockEnabled',
  'barLayout',
  'dockLayout',
  'surfaceInstances',
  'monitorOverrides',
  'desktopWidgets',
  'desktopGeo',
  'panelLayoutState',
  'dockExtraState',
};

/// Visual theme/palette/wallpaper keys explicitly stripped from layout profiles
/// so switching profiles never alters user colors or wallpaper.
const Set<String> _forbiddenVisualKeys = <String>{
  'look',
  'palette',
  'theme',
  'wallpaper',
  'wallpaperPath',
  'wallpaperAssignment',
  'accent',
  'accentColor',
  'brightness',
  'darkMode',
  'appearance',
  'hct',
  'glassPreset',
  'surfaceMode',
  'materialOverrides',
};

/// Immutable spatial layout profile combining bar, dock, multi-monitor,
/// desktop widget, and panel layouts independently of visual theming.
class ShellLayoutProfile {
  ShellLayoutProfile({
    required this.id,
    required this.name,
    required this.zhName,
    required this.description,
    required this.zhDescription,
    required this.builtIn,
    required this.createdAtIso,
    required Map<String, Object?> snapshot,
  }) : snapshot = sanitizeSnapshot(snapshot);

  final String id;
  final String name;
  final String zhName;
  final String description;
  final String zhDescription;
  final bool builtIn;
  final String createdAtIso;
  final Map<String, Object?> snapshot;

  String localizedName({required bool chinese}) =>
      chinese && zhName.trim().isNotEmpty ? zhName : name;

  String localizedDescription({required bool chinese}) =>
      chinese && zhDescription.trim().isNotEmpty ? zhDescription : description;

  ShellLayoutProfile copyWith({
    String? id,
    String? name,
    String? zhName,
    String? description,
    String? zhDescription,
    bool? builtIn,
    String? createdAtIso,
    Map<String, Object?>? snapshot,
  }) => ShellLayoutProfile(
    id: id ?? this.id,
    name: name ?? this.name,
    zhName: zhName ?? this.zhName,
    description: description ?? this.description,
    zhDescription: zhDescription ?? this.zhDescription,
    builtIn: builtIn ?? this.builtIn,
    createdAtIso: createdAtIso ?? this.createdAtIso,
    snapshot: snapshot ?? this.snapshot,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    if (zhName.isNotEmpty) 'zhName': zhName,
    if (description.isNotEmpty) 'description': description,
    if (zhDescription.isNotEmpty) 'zhDescription': zhDescription,
    'builtIn': builtIn,
    'createdAtIso': createdAtIso,
    'snapshot': snapshot,
  };

  static ShellLayoutProfile? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    final name = raw['name']?.toString().trim() ?? '';
    if (id.isEmpty || name.isEmpty) return null;
    final rawSnapshot = raw['snapshot'];
    final snapMap = rawSnapshot is Map
        ? <String, Object?>{
            for (final e in rawSnapshot.entries)
              if (e.key != null) e.key.toString(): e.value,
          }
        : const <String, Object?>{};
    return ShellLayoutProfile(
      id: id,
      name: name,
      zhName: raw['zhName']?.toString().trim() ?? name,
      description: raw['description']?.toString().trim() ?? '',
      zhDescription: raw['zhDescription']?.toString().trim() ?? '',
      builtIn: raw['builtIn'] == true,
      createdAtIso:
          raw['createdAtIso']?.toString().trim() ??
          DateTime.now().toUtc().toIso8601String(),
      snapshot: snapMap,
    );
  }

  /// Strips any theme, color palette, or wallpaper fields and freezes layout
  /// values cleanly.
  static Map<String, Object?> sanitizeSnapshot(Map<String, Object?> raw) {
    final out = <String, Object?>{};
    for (final key in kShellLayoutProfileKeys) {
      if (!raw.containsKey(key)) continue;
      final cleaned = _sanitizeValue(raw[key]);
      if (cleaned != null) {
        out[key] = cleaned;
      }
    }
    return Map<String, Object?>.unmodifiable(out);
  }

  static Object? _sanitizeValue(Object? value) {
    if (value is Map) {
      final map = <String, Object?>{};
      for (final entry in value.entries) {
        final k = entry.key?.toString() ?? '';
        if (k.isEmpty || _forbiddenVisualKeys.contains(k)) continue;
        map[k] = _sanitizeValue(entry.value);
      }
      return Map<String, Object?>.unmodifiable(map);
    }
    if (value is List) {
      return List<Object?>.unmodifiable(<Object?>[
        for (final item in value) _sanitizeValue(item),
      ]);
    }
    return value;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ShellLayoutProfile &&
          other.id == id &&
          other.name == name &&
          other.zhName == zhName &&
          other.description == description &&
          other.zhDescription == zhDescription &&
          other.builtIn == builtIn &&
          other.createdAtIso == createdAtIso &&
          _deepEquals(other.snapshot, snapshot);

  @override
  int get hashCode => Object.hash(
    id,
    name,
    zhName,
    description,
    zhDescription,
    builtIn,
    createdAtIso,
    _deepHash(snapshot),
  );
}

/// Pure-Dart store managing built-in starter and user-saved spatial layout
/// profiles backed by [KitStore] under `'shell.layout_profiles'`.
class ShellLayoutProfilesStore {
  ShellLayoutProfilesStore({KitStore? store, this.persistToStore = true})
    : _store = store ?? kitStore {
    reloadFromStore();
  }

  static const String storeKey = 'shell.layout_profiles';
  static const String activeStoreKey = 'shell.active_layout_profile';

  static final List<ShellLayoutProfile> defaultBuiltIns =
      List<ShellLayoutProfile>.unmodifiable(<ShellLayoutProfile>[
        ShellLayoutProfile(
          id: 'builtin.dual_workstation',
          name: 'Dual-Display Workstation',
          zhName: '办公双屏',
          description:
              'Top status bar across monitors, smart Dock, and productivity desktop widgets.',
          zhDescription:
              '多屏顶栏搭配智能程序坞，桌面放置时钟、系统监控与便签小组件。',
          builtIn: true,
          createdAtIso: '2026-01-01T00:00:00.000Z',
          snapshot: <String, Object?>{
            'barModeKey': 'shown',
            'dockEnabled': true,
            'barLayout': <String, Object?>{
              'shape': 'strip',
              'barSide': 'top',
              'barHeight': 28.0,
            },
            'dockLayout': <String, Object?>{
              'position': 'bottom',
              'visibility': 'smart',
              'shape': 'floating',
              'iconSize': 44.0,
            },
            'surfaceInstances': const <Map<String, Object?>>[],
            'monitorOverrides': <String, Object?>{
              'monitorSyncEnabled': false,
              'barMonitorOverrides': const <String, Object?>{},
              'dockMonitorOverrides': const <String, Object?>{},
              'islandMonitorOverrides': const <String, Object?>{},
            },
            'desktopWidgets': <Map<String, Object?>>[
              const KitDesktopWidgetItem(
                id: 'profile_clock',
                kind: KitDesktopWidgetKind.clock,
                title: 'Clock',
                zOrder: 0,
              ).toJson(),
              const KitDesktopWidgetItem(
                id: 'profile_system',
                kind: KitDesktopWidgetKind.system,
                title: 'System Monitor',
                zOrder: 1,
              ).toJson(),
              const KitDesktopWidgetItem(
                id: 'profile_note',
                kind: KitDesktopWidgetKind.note,
                title: 'Quick Note',
                noteText: 'Dual-display workspace ready.',
                zOrder: 2,
              ).toJson(),
            ],
            'desktopGeo': <String, Object?>{
              '*': <String, Object?>{
                'user.desktop.profile_clock': const KitDesktopSurfaceGeo(
                  xNorm: 0.06,
                  yNorm: 0.12,
                  width: 260,
                ).toJson(),
                'user.desktop.profile_system': const KitDesktopSurfaceGeo(
                  xNorm: 0.06,
                  yNorm: 0.36,
                  width: 290,
                ).toJson(),
                'user.desktop.profile_note': const KitDesktopSurfaceGeo(
                  xNorm: 0.72,
                  yNorm: 0.12,
                  width: 260,
                ).toJson(),
              },
            },
            'panelLayoutState': const <String, Object?>{},
          },
        ),
        ShellLayoutProfile(
          id: 'builtin.focused_single',
          name: 'Focused Single Screen',
          zhName: '轻办公单屏',
          description:
              'Floating compact bar with auto-hide Dock and clean desktop clock.',
          zhDescription:
              '悬浮轻量化顶栏配合自动隐藏程序坞与极简桌面时钟，最大化专注视野。',
          builtIn: true,
          createdAtIso: '2026-01-01T00:00:00.000Z',
          snapshot: <String, Object?>{
            'barModeKey': 'shown',
            'dockEnabled': true,
            'barLayout': <String, Object?>{
              'shape': 'floating',
              'barSide': 'top',
              'barHeight': 30.0,
            },
            'dockLayout': <String, Object?>{
              'position': 'bottom',
              'visibility': 'persistent',
              'shape': 'floating',
              'iconSize': 40.0,
            },
            'surfaceInstances': const <Map<String, Object?>>[],
            'monitorOverrides': <String, Object?>{
              'monitorSyncEnabled': true,
              'barMonitorOverrides': const <String, Object?>{},
              'dockMonitorOverrides': const <String, Object?>{},
              'islandMonitorOverrides': const <String, Object?>{},
            },
            'desktopWidgets': <Map<String, Object?>>[
              const KitDesktopWidgetItem(
                id: 'profile_focus_clock',
                kind: KitDesktopWidgetKind.clock,
                title: 'Clock',
                zOrder: 0,
              ).toJson(),
            ],
            'desktopGeo': <String, Object?>{
              '*': <String, Object?>{
                'user.desktop.profile_focus_clock': const KitDesktopSurfaceGeo(
                  xNorm: 0.74,
                  yNorm: 0.12,
                  width: 260,
                ).toJson(),
              },
            },
            'panelLayoutState': const <String, Object?>{},
          },
        ),
        ShellLayoutProfile(
          id: 'builtin.touch_minimal',
          name: 'Touch Minimal',
          zhName: '触屏极简',
          description:
              'Island-only top bar, large bottom Dock icons, and distraction-free canvas.',
          zhDescription:
              '仅保留灵动岛顶栏模式、大图标底部程序坞与无干扰留白桌面画布。',
          builtIn: true,
          createdAtIso: '2026-01-01T00:00:00.000Z',
          snapshot: <String, Object?>{
            'barModeKey': 'islandOnly',
            'dockEnabled': true,
            'barLayout': <String, Object?>{
              'shape': 'islands',
              'barSide': 'top',
              'barHeight': 34.0,
            },
            'dockLayout': <String, Object?>{
              'position': 'bottom',
              'visibility': 'always',
              'shape': 'floating',
              'iconSize': 54.0,
              'magnification': false,
            },
            'surfaceInstances': const <Map<String, Object?>>[],
            'monitorOverrides': <String, Object?>{
              'monitorSyncEnabled': true,
              'barMonitorOverrides': const <String, Object?>{},
              'dockMonitorOverrides': const <String, Object?>{},
              'islandMonitorOverrides': const <String, Object?>{},
            },
            'desktopWidgets': const <Map<String, Object?>>[],
            'desktopGeo': const <String, Object?>{},
            'panelLayoutState': const <String, Object?>{},
          },
        ),
      ]);

  final KitStore _store;
  bool persistToStore;

  final List<ShellLayoutProfile> _userProfiles = <ShellLayoutProfile>[];
  final List<void Function()> _listeners = <void Function()>[];
  String? _activeProfileId;

  List<ShellLayoutProfile> get builtInProfiles => defaultBuiltIns;

  List<ShellLayoutProfile> get userProfiles =>
      List<ShellLayoutProfile>.unmodifiable(_userProfiles);

  List<ShellLayoutProfile> get profiles => List<ShellLayoutProfile>.unmodifiable(
    <ShellLayoutProfile>[...defaultBuiltIns, ..._userProfiles],
  );

  String? get activeProfileId => _activeProfileId;

  ShellLayoutProfile? byId(String id) {
    for (final p in defaultBuiltIns) {
      if (p.id == id) return p;
    }
    for (final p in _userProfiles) {
      if (p.id == id) return p;
    }
    return null;
  }

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void notifyListeners() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  void markActive(String? id) {
    final clean = id?.trim();
    final next = (clean == null || clean.isEmpty || byId(clean) == null)
        ? null
        : clean;
    if (_activeProfileId == next) return;
    _activeProfileId = next;
    if (persistToStore) {
      _store.put(activeStoreKey, _activeProfileId);
    }
    notifyListeners();
  }

  ShellLayoutProfile saveProfile({
    String? id,
    required String name,
    String? zhName,
    String description = '',
    String zhDescription = '',
    required Map<String, Object?> snapshot,
    bool setActive = true,
  }) {
    final cleanName = name.trim().isEmpty ? 'Custom Layout' : name.trim();
    final cleanZh = (zhName?.trim().isNotEmpty ?? false)
        ? zhName!.trim()
        : cleanName;
    final builtInIds = <String>{for (final b in defaultBuiltIns) b.id};
    var targetId = (id ?? '').trim();
    if (targetId.isEmpty || builtInIds.contains(targetId)) {
      targetId = _freshUserId(cleanName);
    }
    final profile = ShellLayoutProfile(
      id: targetId,
      name: cleanName,
      zhName: cleanZh,
      description: description.trim(),
      zhDescription: zhDescription.trim(),
      builtIn: false,
      createdAtIso: DateTime.now().toUtc().toIso8601String(),
      snapshot: snapshot,
    );
    final idx = _userProfiles.indexWhere((p) => p.id == targetId);
    if (idx >= 0) {
      _userProfiles[idx] = profile;
    } else {
      _userProfiles.add(profile);
    }
    if (setActive) {
      _activeProfileId = profile.id;
    }
    _persist();
    notifyListeners();
    return profile;
  }

  bool renameProfile(String id, String nextName, {String? nextZhName}) {
    final clean = nextName.trim();
    if (clean.isEmpty) return false;
    final idx = _userProfiles.indexWhere((p) => p.id == id);
    if (idx < 0) return false;
    final current = _userProfiles[idx];
    _userProfiles[idx] = current.copyWith(
      name: clean,
      zhName: nextZhName?.trim().isNotEmpty == true
          ? nextZhName!.trim()
          : clean,
    );
    _persist();
    notifyListeners();
    return true;
  }

  bool deleteProfile(String id) {
    final before = _userProfiles.length;
    _userProfiles.removeWhere((p) => p.id == id);
    if (_userProfiles.length == before) return false;
    if (_activeProfileId == id) {
      _activeProfileId = null;
    }
    _persist();
    notifyListeners();
    return true;
  }

  void clearUserProfiles() {
    if (_userProfiles.isEmpty && _activeProfileId == null) return;
    _userProfiles.clear();
    if (_activeProfileId != null && byId(_activeProfileId!) == null) {
      _activeProfileId = null;
    }
    _persist();
    notifyListeners();
  }

  void reloadFromStore() {
    _userProfiles.clear();
    final root = _store.read();
    final rawList = root[storeKey];
    final builtInIds = <String>{for (final b in defaultBuiltIns) b.id};
    final seen = <String>{...builtInIds};
    if (rawList is List) {
      for (final item in rawList) {
        final parsed = ShellLayoutProfile.fromJson(item);
        if (parsed != null && !parsed.builtIn && seen.add(parsed.id)) {
          _userProfiles.add(parsed.copyWith(builtIn: false));
        }
      }
    }
    final activeRaw = root[activeStoreKey]?.toString().trim();
    _activeProfileId =
        activeRaw != null && activeRaw.isNotEmpty && byId(activeRaw) != null
        ? activeRaw
        : null;
  }

  String _freshUserId(String seed) {
    final slug = seed
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final base = slug.isEmpty ? 'user.layout' : 'user.layout.$slug';
    final taken = <String>{
      for (final b in defaultBuiltIns) b.id,
      for (final u in _userProfiles) u.id,
    };
    if (!taken.contains(base)) return base;
    var index = 2;
    while (taken.contains('${base}_$index')) {
      index++;
    }
    return '${base}_$index';
  }

  void _persist() {
    if (!persistToStore) return;
    _store.put(
      storeKey,
      <Map<String, Object?>>[for (final p in _userProfiles) p.toJson()],
    );
    _store.put(activeStoreKey, _activeProfileId);
  }
}

bool _deepEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !_deepEquals(a[key], b[key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_deepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

int _deepHash(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((k) => k.toString()).toList()..sort();
    return Object.hashAll(<Object?>[
      for (final k in keys) Object.hash(k, _deepHash(value[k])),
    ]);
  }
  if (value is List) {
    return Object.hashAll(<Object?>[for (final v in value) _deepHash(v)]);
  }
  return value.hashCode;
}

/// Global pure-Dart store for spatial layout profiles.
final ShellLayoutProfilesStore shellLayoutProfiles = ShellLayoutProfilesStore();
