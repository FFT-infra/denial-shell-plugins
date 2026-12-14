/// Persistent user preferences for the macOS 26 Spotlight launcher skin:
/// customizable search result categories, scope buttons, Ctrl+1 app category
/// pills, grid density, view mode, suggested apps row, and footer behavior.
///
/// Kept free of Flutter imports beyond `ChangeNotifier`? Even cleaner: pure
/// Dart listener list so unit tests run directly under standalone `dart`.
library;

import 'package:denial_design/kit_store.dart';

import 'omni_launcher_models.dart';
import 'omni_spotlight_logic.dart';

const String _prefsStoreKey = 'omniSpotlightPrefs';

/// All toggleable global search result sources.
const List<({String id, String en, String zh})> kSpotlightSearchSources =
    <({String id, String en, String zh})>[
      (id: 'apps', en: 'Applications', zh: '应用程序'),
      (id: 'windows', en: 'Open Windows', zh: '打开的窗口'),
      (id: 'files', en: 'Files & Folders', zh: '文件与文件夹'),
      (id: 'calc', en: 'Calculator & Conversions', zh: '计算器与单位换算'),
      (id: 'actions', en: 'Quick Actions', zh: '快捷操作'),
      (id: 'clipboard', en: 'Clipboard History', zh: '剪贴板历史'),
      (id: 'settings', en: 'System Settings', zh: '系统设置'),
      (id: 'wallpaper', en: 'Wallpapers', zh: '壁纸'),
      (id: 'scripts', en: 'Extension Scripts', zh: '扩展脚本'),
    ];

/// All toggleable bare-capsule circular scope buttons (`Ctrl+1..4`).
const List<OmniLauncherMode> kSpotlightAllScopes = <OmniLauncherMode>[
  OmniLauncherMode.apps,
  OmniLauncherMode.files,
  OmniLauncherMode.actions,
  OmniLauncherMode.clipboard,
];

/// Footer bar display policy for Spotlight.
enum SpotlightFooterMode {
  /// Show only when holding Cmd/Alt (live file path), in Actions menu, or
  /// when a destructive action is armed — matches native macOS 26 cleanliness.
  auto,

  /// Always show the keyboard hint bar at the bottom of expanded panels.
  always,

  /// Never show the bottom hint bar.
  never;

  static SpotlightFooterMode parse(Object? raw) => switch (raw?.toString()) {
    'always' => SpotlightFooterMode.always,
    'never' => SpotlightFooterMode.never,
    _ => SpotlightFooterMode.auto,
  };
}

/// Persistent Spotlight customization model backed by [kitStore].
class OmniSpotlightPrefs {
  OmniSpotlightPrefs({this.persist = true});

  final bool persist;
  final List<void Function()> _listeners = <void Function()>[];
  bool _loaded = false;

  Set<String> _disabledSearchSources = <String>{};
  Set<String> _disabledScopes = <String>{};
  Set<String> _disabledAppCategories = <String>{};
  String _appViewMode = 'grid'; // 'grid' | 'list'
  int _appGridColumns = 7; // 5 | 6 | 7
  bool _showAppCategories = true;
  bool _showSuggestedAppsRow = true;
  bool _showGlobalFilterPills = true;
  SpotlightFooterMode _footerMode = SpotlightFooterMode.auto;

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final cb in List<void Function()>.of(_listeners)) {
      cb();
    }
  }

  void ensureLoaded() {
    if (_loaded) return;
    _loaded = true;
    if (!persist) return;
    final raw = kitStore.read()[_prefsStoreKey];
    if (raw is! Map) return;
    _disabledSearchSources = _stringSet(raw['disabledSearchSources']);
    _disabledScopes = _stringSet(raw['disabledScopes']);
    _disabledAppCategories = _stringSet(raw['disabledAppCategories']);
    final vm = raw['appViewMode']?.toString();
    if (vm == 'grid' || vm == 'list') _appViewMode = vm!;
    final cols = raw['appGridColumns'];
    if (cols is num && cols >= 5 && cols <= 7) {
      _appGridColumns = cols.round();
    }
    if (raw['showAppCategories'] is bool) {
      _showAppCategories = raw['showAppCategories'] as bool;
    }
    if (raw['showSuggestedAppsRow'] is bool) {
      _showSuggestedAppsRow = raw['showSuggestedAppsRow'] as bool;
    }
    if (raw['showGlobalFilterPills'] is bool) {
      _showGlobalFilterPills = raw['showGlobalFilterPills'] as bool;
    }
    if (raw['footerMode'] != null) {
      _footerMode = SpotlightFooterMode.parse(raw['footerMode']);
    }
  }

  static Set<String> _stringSet(Object? raw) {
    if (raw is! List) return <String>{};
    return <String>{
      for (final v in raw)
        if (v != null && v.toString().isNotEmpty) v.toString(),
    };
  }

  void _save() {
    if (persist) {
      kitStore.put(_prefsStoreKey, <String, Object?>{
        'disabledSearchSources': _disabledSearchSources.toList()..sort(),
        'disabledScopes': _disabledScopes.toList()..sort(),
        'disabledAppCategories': _disabledAppCategories.toList()..sort(),
        'appViewMode': _appViewMode,
        'appGridColumns': _appGridColumns,
        'showAppCategories': _showAppCategories,
        'showSuggestedAppsRow': _showSuggestedAppsRow,
        'showGlobalFilterPills': _showGlobalFilterPills,
        'footerMode': _footerMode.name,
      });
    }
    _notify();
  }

  String get appViewMode {
    ensureLoaded();
    return _appViewMode;
  }

  set appViewMode(String value) {
    ensureLoaded();
    final next = value == 'list' ? 'list' : 'grid';
    if (_appViewMode == next) return;
    _appViewMode = next;
    _save();
  }

  int get appGridColumns {
    ensureLoaded();
    return _appGridColumns;
  }

  set appGridColumns(int value) {
    ensureLoaded();
    final next = value.clamp(5, 7);
    if (_appGridColumns == next) return;
    _appGridColumns = next;
    _save();
  }

  bool get showAppCategories {
    ensureLoaded();
    return _showAppCategories;
  }

  set showAppCategories(bool value) {
    ensureLoaded();
    if (_showAppCategories == value) return;
    _showAppCategories = value;
    _save();
  }

  bool get showSuggestedAppsRow {
    ensureLoaded();
    return _showSuggestedAppsRow;
  }

  set showSuggestedAppsRow(bool value) {
    ensureLoaded();
    if (_showSuggestedAppsRow == value) return;
    _showSuggestedAppsRow = value;
    _save();
  }

  bool get showGlobalFilterPills {
    ensureLoaded();
    return _showGlobalFilterPills;
  }

  set showGlobalFilterPills(bool value) {
    ensureLoaded();
    if (_showGlobalFilterPills == value) return;
    _showGlobalFilterPills = value;
    _save();
  }

  SpotlightFooterMode get footerMode {
    ensureLoaded();
    return _footerMode;
  }

  set footerMode(SpotlightFooterMode value) {
    ensureLoaded();
    if (_footerMode == value) return;
    _footerMode = value;
    _save();
  }

  bool isSearchSourceEnabled(String id) {
    ensureLoaded();
    return !_disabledSearchSources.contains(id);
  }

  void setSearchSourceEnabled(String id, bool enabled) {
    ensureLoaded();
    final changed = enabled
        ? _disabledSearchSources.remove(id)
        : _disabledSearchSources.add(id);
    if (changed) _save();
  }

  bool isScopeEnabled(OmniLauncherMode mode) {
    ensureLoaded();
    return !_disabledScopes.contains(mode.name);
  }

  void setScopeEnabled(OmniLauncherMode mode, bool enabled) {
    ensureLoaded();
    // Always keep at least one scope enabled if user toggles off.
    if (!enabled && enabledScopes.length <= 1 && isScopeEnabled(mode)) {
      return;
    }
    final changed = enabled
        ? _disabledScopes.remove(mode.name)
        : _disabledScopes.add(mode.name);
    if (changed) _save();
  }

  List<OmniLauncherMode> get enabledScopes {
    ensureLoaded();
    final out = <OmniLauncherMode>[
      for (final m in kSpotlightAllScopes)
        if (!_disabledScopes.contains(m.name)) m,
    ];
    return out.isEmpty ? kSpotlightAllScopes : out;
  }

  bool isAppCategoryEnabled(String id) {
    ensureLoaded();
    return !_disabledAppCategories.contains(id);
  }

  void setAppCategoryEnabled(String id, bool enabled) {
    ensureLoaded();
    final changed = enabled
        ? _disabledAppCategories.remove(id)
        : _disabledAppCategories.add(id);
    if (changed) _save();
  }

  List<({String id, String en, String zh})> get enabledAppCategories {
    ensureLoaded();
    return <({String id, String en, String zh})>[
      for (final cat in kSpotlightAppCategories.skip(1))
        if (!_disabledAppCategories.contains(cat.id)) cat,
    ];
  }

  bool get hasCustomizations {
    ensureLoaded();
    return _disabledSearchSources.isNotEmpty ||
        _disabledScopes.isNotEmpty ||
        _disabledAppCategories.isNotEmpty ||
        _appViewMode != 'grid' ||
        _appGridColumns != 7 ||
        !_showAppCategories ||
        !_showSuggestedAppsRow ||
        !_showGlobalFilterPills ||
        _footerMode != SpotlightFooterMode.auto;
  }

  void resetAll() {
    ensureLoaded();
    _disabledSearchSources = <String>{};
    _disabledScopes = <String>{};
    _disabledAppCategories = <String>{};
    _appViewMode = 'grid';
    _appGridColumns = 7;
    _showAppCategories = true;
    _showSuggestedAppsRow = true;
    _showGlobalFilterPills = true;
    _footerMode = SpotlightFooterMode.auto;
    _save();
  }
}

final OmniSpotlightPrefs shellSpotlightPrefs = OmniSpotlightPrefs();
