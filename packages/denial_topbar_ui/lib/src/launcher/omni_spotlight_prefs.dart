/// Persistent user preferences for the macOS 27 Spotlight launcher skin:
/// customizable search result categories, scope buttons, Applications & Files
/// layouts, live thumbnail previews, corner badges, panel width & glass boost,
/// Quick Look preview, inline completion, and footer behavior.
///
/// Pure Dart listener list so unit tests run directly under standalone `dart`.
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
  /// when a destructive action is armed — matches native macOS cleanliness.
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

/// Empty-query sectioning mode for Spotlight's Files (`Ctrl+2`) grid.
enum SpotlightFileGrouping {
  /// Native macOS 27 layout: one 5-item "Suggested" row + hairline + "Recents" grid.
  suggestedAndRecents,

  /// Group files by modification recency (`Today` / `Yesterday` / `This Week` / `Earlier`).
  byDate,

  /// Continuous flat grid with no section headers.
  flat;

  static SpotlightFileGrouping parse(Object? raw) => switch (raw?.toString()) {
    'byDate' => SpotlightFileGrouping.byDate,
    'flat' => SpotlightFileGrouping.flat,
    _ => SpotlightFileGrouping.suggestedAndRecents,
  };
}

/// Panel width & density preset for Spotlight.
enum SpotlightPanelWidthPreset {
  compact(baseWidth: 580.0, gridWidth: 740.0, previewWidth: 720.0),
  standard(baseWidth: 640.0, gridWidth: 844.0, previewWidth: 780.0),
  wide(baseWidth: 700.0, gridWidth: 920.0, previewWidth: 860.0);

  const SpotlightPanelWidthPreset({
    required this.baseWidth,
    required this.gridWidth,
    required this.previewWidth,
  });

  final double baseWidth;
  final double gridWidth;
  final double previewWidth;

  static SpotlightPanelWidthPreset parse(Object? raw) =>
      switch (raw?.toString()) {
        'compact' => SpotlightPanelWidthPreset.compact,
        'wide' => SpotlightPanelWidthPreset.wide,
        _ => SpotlightPanelWidthPreset.standard,
      };
}

/// Light-mode Spotlight panel glass brightness preset.
enum SpotlightGlassTone {
  /// Crisp luminous frosted white glass calibrated to macOS 27 Spotlight.
  luminous,

  /// Follow global `KitTier.popover` Regular glass opacity verbatim.
  system,

  /// Extra high-contrast opaque-leaning white sheet for busy wallpapers.
  frosted;

  static SpotlightGlassTone parse(Object? raw) => switch (raw?.toString()) {
    'system' => SpotlightGlassTone.system,
    'frosted' => SpotlightGlassTone.frosted,
    _ => SpotlightGlassTone.luminous,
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
  int _appGridColumns = 7; // 5 | 6 | 7 | 8
  bool _showAppCategories = true;
  bool _showSuggestedAppsRow = true;

  // Files (Ctrl+2) customization
  String _fileViewMode = 'grid'; // 'grid' | 'list'
  int _fileGridColumns = 5; // 4 | 5 | 6
  SpotlightFileGrouping _fileGrouping =
      SpotlightFileGrouping.suggestedAndRecents;
  bool _showFileFilterChips = true;
  bool _fileLiveThumbnails = true;
  bool _fileTypeBadges = true;

  // Appearance, search & Quick Look customization
  SpotlightPanelWidthPreset _panelWidth = SpotlightPanelWidthPreset.standard;
  SpotlightGlassTone _glassTone = SpotlightGlassTone.luminous;
  bool _showGlobalFilterPills = true;
  bool _showInlineCompletion = true;
  bool _showScopeButtons = true;
  bool _autoOpenPreview = false;
  bool _spaceQuickLook = true;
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
    if (cols is num && cols >= 5 && cols <= 8) {
      _appGridColumns = cols.round();
    }
    if (raw['showAppCategories'] is bool) {
      _showAppCategories = raw['showAppCategories'] as bool;
    }
    if (raw['showSuggestedAppsRow'] is bool) {
      _showSuggestedAppsRow = raw['showSuggestedAppsRow'] as bool;
    }
    final fvm = raw['fileViewMode']?.toString();
    if (fvm == 'grid' || fvm == 'list') _fileViewMode = fvm!;
    final fcols = raw['fileGridColumns'];
    if (fcols is num && fcols >= 4 && fcols <= 6) {
      _fileGridColumns = fcols.round();
    }
    if (raw['fileGrouping'] != null) {
      _fileGrouping = SpotlightFileGrouping.parse(raw['fileGrouping']);
    }
    if (raw['showFileFilterChips'] is bool) {
      _showFileFilterChips = raw['showFileFilterChips'] as bool;
    }
    if (raw['fileLiveThumbnails'] is bool) {
      _fileLiveThumbnails = raw['fileLiveThumbnails'] as bool;
    }
    if (raw['fileTypeBadges'] is bool) {
      _fileTypeBadges = raw['fileTypeBadges'] as bool;
    }
    if (raw['panelWidth'] != null) {
      _panelWidth = SpotlightPanelWidthPreset.parse(raw['panelWidth']);
    }
    if (raw['glassTone'] != null) {
      _glassTone = SpotlightGlassTone.parse(raw['glassTone']);
    }
    if (raw['showGlobalFilterPills'] is bool) {
      _showGlobalFilterPills = raw['showGlobalFilterPills'] as bool;
    }
    if (raw['showInlineCompletion'] is bool) {
      _showInlineCompletion = raw['showInlineCompletion'] as bool;
    }
    if (raw['showScopeButtons'] is bool) {
      _showScopeButtons = raw['showScopeButtons'] as bool;
    }
    if (raw['autoOpenPreview'] is bool) {
      _autoOpenPreview = raw['autoOpenPreview'] as bool;
    }
    if (raw['spaceQuickLook'] is bool) {
      _spaceQuickLook = raw['spaceQuickLook'] as bool;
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
        'fileViewMode': _fileViewMode,
        'fileGridColumns': _fileGridColumns,
        'fileGrouping': _fileGrouping.name,
        'showFileFilterChips': _showFileFilterChips,
        'fileLiveThumbnails': _fileLiveThumbnails,
        'fileTypeBadges': _fileTypeBadges,
        'panelWidth': _panelWidth.name,
        'glassTone': _glassTone.name,
        'showGlobalFilterPills': _showGlobalFilterPills,
        'showInlineCompletion': _showInlineCompletion,
        'showScopeButtons': _showScopeButtons,
        'autoOpenPreview': _autoOpenPreview,
        'spaceQuickLook': _spaceQuickLook,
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
    final next = value.clamp(5, 8);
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

  String get fileViewMode {
    ensureLoaded();
    return _fileViewMode;
  }

  set fileViewMode(String value) {
    ensureLoaded();
    final next = value == 'list' ? 'list' : 'grid';
    if (_fileViewMode == next) return;
    _fileViewMode = next;
    _save();
  }

  int get fileGridColumns {
    ensureLoaded();
    return _fileGridColumns;
  }

  set fileGridColumns(int value) {
    ensureLoaded();
    final next = value.clamp(4, 6);
    if (_fileGridColumns == next) return;
    _fileGridColumns = next;
    _save();
  }

  SpotlightFileGrouping get fileGrouping {
    ensureLoaded();
    return _fileGrouping;
  }

  set fileGrouping(SpotlightFileGrouping value) {
    ensureLoaded();
    if (_fileGrouping == value) return;
    _fileGrouping = value;
    _save();
  }

  bool get showFileFilterChips {
    ensureLoaded();
    return _showFileFilterChips;
  }

  set showFileFilterChips(bool value) {
    ensureLoaded();
    if (_showFileFilterChips == value) return;
    _showFileFilterChips = value;
    _save();
  }

  bool get fileLiveThumbnails {
    ensureLoaded();
    return _fileLiveThumbnails;
  }

  set fileLiveThumbnails(bool value) {
    ensureLoaded();
    if (_fileLiveThumbnails == value) return;
    _fileLiveThumbnails = value;
    _save();
  }

  bool get fileTypeBadges {
    ensureLoaded();
    return _fileTypeBadges;
  }

  set fileTypeBadges(bool value) {
    ensureLoaded();
    if (_fileTypeBadges == value) return;
    _fileTypeBadges = value;
    _save();
  }

  SpotlightPanelWidthPreset get panelWidth {
    ensureLoaded();
    return _panelWidth;
  }

  set panelWidth(SpotlightPanelWidthPreset value) {
    ensureLoaded();
    if (_panelWidth == value) return;
    _panelWidth = value;
    _save();
  }

  SpotlightGlassTone get glassTone {
    ensureLoaded();
    return _glassTone;
  }

  set glassTone(SpotlightGlassTone value) {
    ensureLoaded();
    if (_glassTone == value) return;
    _glassTone = value;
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

  bool get showInlineCompletion {
    ensureLoaded();
    return _showInlineCompletion;
  }

  set showInlineCompletion(bool value) {
    ensureLoaded();
    if (_showInlineCompletion == value) return;
    _showInlineCompletion = value;
    _save();
  }

  bool get showScopeButtons {
    ensureLoaded();
    return _showScopeButtons;
  }

  set showScopeButtons(bool value) {
    ensureLoaded();
    if (_showScopeButtons == value) return;
    _showScopeButtons = value;
    _save();
  }

  bool get autoOpenPreview {
    ensureLoaded();
    return _autoOpenPreview;
  }

  set autoOpenPreview(bool value) {
    ensureLoaded();
    if (_autoOpenPreview == value) return;
    _autoOpenPreview = value;
    _save();
  }

  bool get spaceQuickLook {
    ensureLoaded();
    return _spaceQuickLook;
  }

  set spaceQuickLook(bool value) {
    ensureLoaded();
    if (_spaceQuickLook == value) return;
    _spaceQuickLook = value;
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
        _fileViewMode != 'grid' ||
        _fileGridColumns != 5 ||
        _fileGrouping != SpotlightFileGrouping.suggestedAndRecents ||
        !_showFileFilterChips ||
        !_fileLiveThumbnails ||
        !_fileTypeBadges ||
        _panelWidth != SpotlightPanelWidthPreset.standard ||
        _glassTone != SpotlightGlassTone.luminous ||
        !_showGlobalFilterPills ||
        !_showInlineCompletion ||
        !_showScopeButtons ||
        _autoOpenPreview ||
        !_spaceQuickLook ||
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
    _fileViewMode = 'grid';
    _fileGridColumns = 5;
    _fileGrouping = SpotlightFileGrouping.suggestedAndRecents;
    _showFileFilterChips = true;
    _fileLiveThumbnails = true;
    _fileTypeBadges = true;
    _panelWidth = SpotlightPanelWidthPreset.standard;
    _glassTone = SpotlightGlassTone.luminous;
    _showGlobalFilterPills = true;
    _showInlineCompletion = true;
    _showScopeButtons = true;
    _autoOpenPreview = false;
    _spaceQuickLook = true;
    _footerMode = SpotlightFooterMode.auto;
    _save();
  }
}

final OmniSpotlightPrefs shellSpotlightPrefs = OmniSpotlightPrefs();
