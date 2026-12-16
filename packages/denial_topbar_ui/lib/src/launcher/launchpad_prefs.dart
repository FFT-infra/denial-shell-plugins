/// Pure-Dart customizable preferences for Launchpad (`omni.launchpad`),
/// persisted via [kitStore] under `classicLaunchpadPrefs`.
///
/// Kept free of Flutter imports so unit tests run directly under standalone
/// `dart`.
library;

import 'package:denial_design/kit_store.dart';

const String _launchpadPrefsStoreKey = 'classicLaunchpadPrefs';

/// Adaptive label ink mode over the Launchpad wallpaper backdrop.
enum LaunchpadContrastMode {
  /// Light labels over dark blur scrim (classic macOS default), or dark labels
  /// automatically when a very bright low-scrim light backdrop is used.
  auto,
  lightText,
  darkText;

  static LaunchpadContrastMode parse(Object? raw) => switch (raw?.toString()) {
    'lightText' => LaunchpadContrastMode.lightText,
    'darkText' => LaunchpadContrastMode.darkText,
    _ => LaunchpadContrastMode.auto,
  };
}

/// Launchpad presentation footprint: classic fullscreen or floating 4:3 card.
enum LaunchpadDisplayMode {
  fullscreen,
  windowed;

  static LaunchpadDisplayMode parse(Object? raw) => switch (raw?.toString()) {
    'windowed' => LaunchpadDisplayMode.windowed,
    _ => LaunchpadDisplayMode.fullscreen,
  };
}

/// Launchpad background visual treatment.
enum LaunchpadBackgroundStyle {
  gaussian,
  glass,
  clear;

  static LaunchpadBackgroundStyle parse(Object? raw) => switch (raw?.toString()) {
    'glass' => LaunchpadBackgroundStyle.glass,
    'clear' => LaunchpadBackgroundStyle.clear,
    _ => LaunchpadBackgroundStyle.gaussian,
  };
}

/// Inner folder presentation mode: paginated 6x3 pages or smooth vertical scroll.
enum LaunchpadFolderLayoutMode {
  paged,
  vertical;

  static LaunchpadFolderLayoutMode parse(Object? raw) =>
      switch (raw?.toString()) {
        'vertical' => LaunchpadFolderLayoutMode.vertical,
        _ => LaunchpadFolderLayoutMode.paged,
      };
}

/// Label font weight options matching macOS typography scale.
enum LaunchpadLabelWeight {
  light,
  regular,
  medium,
  semibold,
  bold;

  static LaunchpadLabelWeight parse(Object? raw) => switch (raw?.toString()) {
    'light' => LaunchpadLabelWeight.light,
    'regular' => LaunchpadLabelWeight.regular,
    'semibold' => LaunchpadLabelWeight.semibold,
    'bold' => LaunchpadLabelWeight.bold,
    _ => LaunchpadLabelWeight.medium,
  };
}

/// Persistent preferences store for Launchpad.
class LaunchpadPrefsStore {
  LaunchpadPrefsStore({this.persist = true});

  final bool persist;
  final List<void Function()> _listeners = <void Function()>[];
  bool _loaded = false;
  int _revision = 0;

  int _columns = 7;
  int _rows = 5;
  double _columnSpacing = 20.0;
  double _rowSpacing = 14.0;
  double _iconScale = 1.0;
  bool _showLabels = true;
  double _labelFontSize = 13.0;
  double _blurSigma = 34.0;
  double _scrimOpacity = 0.34;
  bool _hoverMagnification = true;
  double _hoverMagnificationScale = 1.10;
  bool _activePressEffect = true;
  bool _animationsEnabled = true;
  bool _naturalScrollPaging = true;
  bool _rememberLastPage = true;
  bool _lockLayout = false;
  bool _folderLiquidGlass = true;
  bool _folderQuickLaunch = true;
  double _folderDropZoneScale = 0.78;
  bool _showHiddenAppsInSearch = true;
  bool _fuzzySearchEnabled = true;
  double _scrollSensitivity = 1.0;
  bool _showQuickRefreshButton = true;
  LaunchpadFolderLayoutMode _folderLayoutMode = LaunchpadFolderLayoutMode.paged;
  LaunchpadLabelWeight _labelWeight = LaunchpadLabelWeight.medium;
  LaunchpadDisplayMode _displayMode = LaunchpadDisplayMode.fullscreen;
  LaunchpadBackgroundStyle _backgroundStyle = LaunchpadBackgroundStyle.gaussian;
  LaunchpadContrastMode _contrastMode = LaunchpadContrastMode.auto;

  int get revision => _revision;
  int get columns => _columns;
  int get rows => _rows;
  int get perPage => _columns * _rows;
  double get columnSpacing => _columnSpacing;
  double get rowSpacing => _rowSpacing;
  double get iconScale => _iconScale;
  bool get showLabels => _showLabels;
  double get labelFontSize => _labelFontSize;
  double get blurSigma => _blurSigma;
  double get scrimOpacity => _scrimOpacity;
  bool get hoverMagnification => _hoverMagnification;
  double get hoverMagnificationScale => _hoverMagnificationScale;
  bool get activePressEffect => _activePressEffect;
  bool get animationsEnabled => _animationsEnabled;
  bool get naturalScrollPaging => _naturalScrollPaging;
  bool get rememberLastPage => _rememberLastPage;
  bool get lockLayout => _lockLayout;
  bool get folderLiquidGlass => _folderLiquidGlass;
  bool get folderQuickLaunch => _folderQuickLaunch;
  double get folderDropZoneScale => _folderDropZoneScale;
  bool get showHiddenAppsInSearch => _showHiddenAppsInSearch;
  bool get fuzzySearchEnabled => _fuzzySearchEnabled;
  double get scrollSensitivity => _scrollSensitivity;
  bool get showQuickRefreshButton => _showQuickRefreshButton;
  LaunchpadFolderLayoutMode get folderLayoutMode => _folderLayoutMode;
  LaunchpadLabelWeight get labelWeight => _labelWeight;
  LaunchpadDisplayMode get displayMode => _displayMode;
  bool get isWindowed => _displayMode == LaunchpadDisplayMode.windowed;
  LaunchpadBackgroundStyle get backgroundStyle => _backgroundStyle;
  LaunchpadContrastMode get contrastMode => _contrastMode;

  bool get hasCustomizations =>
      _columns != 7 ||
      _rows != 5 ||
      (_columnSpacing - 20.0).abs() > 0.1 ||
      (_rowSpacing - 14.0).abs() > 0.1 ||
      (_iconScale - 1.0).abs() > 0.001 ||
      !_showLabels ||
      (_labelFontSize - 13.0).abs() > 0.01 ||
      (_blurSigma - 34.0).abs() > 0.1 ||
      (_scrimOpacity - 0.34).abs() > 0.005 ||
      !_hoverMagnification ||
      (_hoverMagnificationScale - 1.10).abs() > 0.005 ||
      !_activePressEffect ||
      !_animationsEnabled ||
      !_naturalScrollPaging ||
      !_rememberLastPage ||
      _lockLayout ||
      !_folderLiquidGlass ||
      !_folderQuickLaunch ||
      (_folderDropZoneScale - 0.78).abs() > 0.005 ||
      !_showHiddenAppsInSearch ||
      !_fuzzySearchEnabled ||
      (_scrollSensitivity - 1.0).abs() > 0.005 ||
      !_showQuickRefreshButton ||
      _folderLayoutMode != LaunchpadFolderLayoutMode.paged ||
      _labelWeight != LaunchpadLabelWeight.medium ||
      _displayMode != LaunchpadDisplayMode.fullscreen ||
      _backgroundStyle != LaunchpadBackgroundStyle.gaussian ||
      _contrastMode != LaunchpadContrastMode.auto;

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    _revision++;
    for (final cb in List<void Function()>.of(_listeners)) {
      cb();
    }
  }

  void ensureLoaded() {
    if (_loaded) return;
    reloadFromStore();
  }

  void _resetFields() {
    _columns = 7;
    _rows = 5;
    _columnSpacing = 20.0;
    _rowSpacing = 14.0;
    _iconScale = 1.0;
    _showLabels = true;
    _labelFontSize = 13.0;
    _blurSigma = 34.0;
    _scrimOpacity = 0.34;
    _hoverMagnification = true;
    _hoverMagnificationScale = 1.10;
    _activePressEffect = true;
    _animationsEnabled = true;
    _naturalScrollPaging = true;
    _rememberLastPage = true;
    _lockLayout = false;
    _folderLiquidGlass = true;
    _folderQuickLaunch = true;
    _folderDropZoneScale = 0.78;
    _showHiddenAppsInSearch = true;
    _fuzzySearchEnabled = true;
    _scrollSensitivity = 1.0;
    _showQuickRefreshButton = true;
    _folderLayoutMode = LaunchpadFolderLayoutMode.paged;
    _labelWeight = LaunchpadLabelWeight.medium;
    _displayMode = LaunchpadDisplayMode.fullscreen;
    _backgroundStyle = LaunchpadBackgroundStyle.gaussian;
    _contrastMode = LaunchpadContrastMode.auto;
  }

  void reloadFromStore() {
    _loaded = true;
    if (!persist) return;
    final raw = kitStore.read()[_launchpadPrefsStoreKey];
    if (raw is Map) {
      applyJson(raw);
    } else {
      _resetFields();
    }
    _notify();
  }

  void applyJson(Map<Object?, Object?> raw) {
    final c = raw['columns'];
    if (c is num) _columns = c.round().clamp(5, 9);
    final r = raw['rows'];
    if (r is num) _rows = r.round().clamp(3, 7);
    final cs = raw['columnSpacing'];
    if (cs is num) _columnSpacing = cs.toDouble().clamp(8.0, 44.0);
    final rs = raw['rowSpacing'];
    if (rs is num) _rowSpacing = rs.toDouble().clamp(6.0, 40.0);
    final s = raw['iconScale'];
    if (s is num) _iconScale = s.toDouble().clamp(0.75, 1.35);
    final sl = raw['showLabels'];
    if (sl is bool) _showLabels = sl;
    final fs = raw['labelFontSize'];
    if (fs is num) _labelFontSize = fs.toDouble().clamp(11.0, 16.0);
    final bl = raw['blurSigma'];
    if (bl is num) _blurSigma = bl.toDouble().clamp(0.0, 50.0);
    final sc = raw['scrimOpacity'];
    if (sc is num) _scrimOpacity = sc.toDouble().clamp(0.08, 0.65);
    final hm = raw['hoverMagnification'];
    if (hm is bool) _hoverMagnification = hm;
    final hms = raw['hoverMagnificationScale'];
    if (hms is num) _hoverMagnificationScale = hms.toDouble().clamp(1.0, 1.30);
    final ap = raw['activePressEffect'];
    if (ap is bool) _activePressEffect = ap;
    final an = raw['animationsEnabled'];
    if (an is bool) _animationsEnabled = an;
    final ns = raw['naturalScrollPaging'];
    if (ns is bool) _naturalScrollPaging = ns;
    final rlp = raw['rememberLastPage'];
    if (rlp is bool) _rememberLastPage = rlp;
    final lk = raw['lockLayout'];
    if (lk is bool) _lockLayout = lk;
    final flg = raw['folderLiquidGlass'];
    if (flg is bool) _folderLiquidGlass = flg;
    final fql = raw['folderQuickLaunch'];
    if (fql is bool) _folderQuickLaunch = fql;
    final fdz = raw['folderDropZoneScale'];
    if (fdz is num) _folderDropZoneScale = fdz.toDouble().clamp(0.55, 1.10);
    final shs = raw['showHiddenAppsInSearch'];
    if (shs is bool) _showHiddenAppsInSearch = shs;
    final fse = raw['fuzzySearchEnabled'];
    if (fse is bool) _fuzzySearchEnabled = fse;
    final ss = raw['scrollSensitivity'];
    if (ss is num) _scrollSensitivity = ss.toDouble().clamp(0.5, 2.0);
    final sqr = raw['showQuickRefreshButton'];
    if (sqr is bool) _showQuickRefreshButton = sqr;
    if (raw.containsKey('folderLayoutMode')) {
      _folderLayoutMode = LaunchpadFolderLayoutMode.parse(
        raw['folderLayoutMode'],
      );
    }
    if (raw.containsKey('labelWeight')) {
      _labelWeight = LaunchpadLabelWeight.parse(raw['labelWeight']);
    }
    if (raw.containsKey('displayMode')) {
      _displayMode = LaunchpadDisplayMode.parse(raw['displayMode']);
    }
    if (raw.containsKey('backgroundStyle')) {
      _backgroundStyle = LaunchpadBackgroundStyle.parse(raw['backgroundStyle']);
    }
    if (raw.containsKey('contrastMode')) {
      _contrastMode = LaunchpadContrastMode.parse(raw['contrastMode']);
    }
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'columns': _columns,
    'rows': _rows,
    'columnSpacing': _columnSpacing,
    'rowSpacing': _rowSpacing,
    'iconScale': _iconScale,
    'showLabels': _showLabels,
    'labelFontSize': _labelFontSize,
    'blurSigma': _blurSigma,
    'scrimOpacity': _scrimOpacity,
    'hoverMagnification': _hoverMagnification,
    'hoverMagnificationScale': _hoverMagnificationScale,
    'activePressEffect': _activePressEffect,
    'animationsEnabled': _animationsEnabled,
    'naturalScrollPaging': _naturalScrollPaging,
    'rememberLastPage': _rememberLastPage,
    'lockLayout': _lockLayout,
    'folderLiquidGlass': _folderLiquidGlass,
    'folderQuickLaunch': _folderQuickLaunch,
    'folderDropZoneScale': _folderDropZoneScale,
    'showHiddenAppsInSearch': _showHiddenAppsInSearch,
    'fuzzySearchEnabled': _fuzzySearchEnabled,
    'scrollSensitivity': _scrollSensitivity,
    'showQuickRefreshButton': _showQuickRefreshButton,
    'folderLayoutMode': _folderLayoutMode.name,
    'labelWeight': _labelWeight.name,
    'displayMode': _displayMode.name,
    'backgroundStyle': _backgroundStyle.name,
    'contrastMode': _contrastMode.name,
  };

  void _save() {
    if (persist) {
      kitStore.put(_launchpadPrefsStoreKey, toJson());
    }
    _notify();
  }

  /// Applies a quick density preset (`classic`, `compact`, `dense`).
  void applyGridPreset(String presetId) {
    ensureLoaded();
    switch (presetId) {
      case 'compact':
        _columns = 6;
        _rows = 4;
        _iconScale = 1.08;
        _columnSpacing = 24.0;
        _rowSpacing = 18.0;
      case 'dense':
        _columns = 8;
        _rows = 5;
        _iconScale = 0.92;
        _columnSpacing = 16.0;
        _rowSpacing = 12.0;
      default:
        _columns = 7;
        _rows = 5;
        _iconScale = 1.0;
        _columnSpacing = 20.0;
        _rowSpacing = 14.0;
    }
    _save();
  }

  set columns(int v) {
    ensureLoaded();
    final clamped = v.clamp(5, 9);
    if (_columns == clamped) return;
    _columns = clamped;
    _save();
  }

  set rows(int v) {
    ensureLoaded();
    final clamped = v.clamp(3, 7);
    if (_rows == clamped) return;
    _rows = clamped;
    _save();
  }

  set columnSpacing(double v) {
    ensureLoaded();
    final clamped = v.clamp(8.0, 44.0);
    if ((_columnSpacing - clamped).abs() < 0.1) return;
    _columnSpacing = clamped;
    _save();
  }

  set rowSpacing(double v) {
    ensureLoaded();
    final clamped = v.clamp(6.0, 40.0);
    if ((_rowSpacing - clamped).abs() < 0.1) return;
    _rowSpacing = clamped;
    _save();
  }

  set iconScale(double v) {
    ensureLoaded();
    final clamped = v.clamp(0.75, 1.35);
    if ((_iconScale - clamped).abs() < 0.001) return;
    _iconScale = clamped;
    _save();
  }

  set showLabels(bool v) {
    ensureLoaded();
    if (_showLabels == v) return;
    _showLabels = v;
    _save();
  }

  set labelFontSize(double v) {
    ensureLoaded();
    final clamped = v.clamp(11.0, 16.0);
    if ((_labelFontSize - clamped).abs() < 0.01) return;
    _labelFontSize = clamped;
    _save();
  }

  set blurSigma(double v) {
    ensureLoaded();
    final clamped = v.clamp(0.0, 50.0);
    if ((_blurSigma - clamped).abs() < 0.1) return;
    _blurSigma = clamped;
    _save();
  }

  set scrimOpacity(double v) {
    ensureLoaded();
    final clamped = v.clamp(0.08, 0.65);
    if ((_scrimOpacity - clamped).abs() < 0.005) return;
    _scrimOpacity = clamped;
    _save();
  }

  set hoverMagnification(bool v) {
    ensureLoaded();
    if (_hoverMagnification == v) return;
    _hoverMagnification = v;
    _save();
  }

  set hoverMagnificationScale(double v) {
    ensureLoaded();
    final clamped = v.clamp(1.0, 1.30);
    if ((_hoverMagnificationScale - clamped).abs() < 0.005) return;
    _hoverMagnificationScale = clamped;
    _save();
  }

  set activePressEffect(bool v) {
    ensureLoaded();
    if (_activePressEffect == v) return;
    _activePressEffect = v;
    _save();
  }

  set animationsEnabled(bool v) {
    ensureLoaded();
    if (_animationsEnabled == v) return;
    _animationsEnabled = v;
    _save();
  }

  set naturalScrollPaging(bool v) {
    ensureLoaded();
    if (_naturalScrollPaging == v) return;
    _naturalScrollPaging = v;
    _save();
  }

  set rememberLastPage(bool v) {
    ensureLoaded();
    if (_rememberLastPage == v) return;
    _rememberLastPage = v;
    _save();
  }

  set lockLayout(bool v) {
    ensureLoaded();
    if (_lockLayout == v) return;
    _lockLayout = v;
    _save();
  }

  set folderLiquidGlass(bool v) {
    ensureLoaded();
    if (_folderLiquidGlass == v) return;
    _folderLiquidGlass = v;
    _save();
  }

  set folderQuickLaunch(bool v) {
    ensureLoaded();
    if (_folderQuickLaunch == v) return;
    _folderQuickLaunch = v;
    _save();
  }

  set folderDropZoneScale(double v) {
    ensureLoaded();
    final clamped = v.clamp(0.55, 1.10);
    if ((_folderDropZoneScale - clamped).abs() < 0.005) return;
    _folderDropZoneScale = clamped;
    _save();
  }

  set showHiddenAppsInSearch(bool v) {
    ensureLoaded();
    if (_showHiddenAppsInSearch == v) return;
    _showHiddenAppsInSearch = v;
    _save();
  }

  set fuzzySearchEnabled(bool v) {
    ensureLoaded();
    if (_fuzzySearchEnabled == v) return;
    _fuzzySearchEnabled = v;
    _save();
  }

  set scrollSensitivity(double v) {
    ensureLoaded();
    final clamped = v.clamp(0.5, 2.0);
    if ((_scrollSensitivity - clamped).abs() < 0.005) return;
    _scrollSensitivity = clamped;
    _save();
  }

  set showQuickRefreshButton(bool v) {
    ensureLoaded();
    if (_showQuickRefreshButton == v) return;
    _showQuickRefreshButton = v;
    _save();
  }

  set folderLayoutMode(LaunchpadFolderLayoutMode v) {
    ensureLoaded();
    if (_folderLayoutMode == v) return;
    _folderLayoutMode = v;
    _save();
  }

  set labelWeight(LaunchpadLabelWeight v) {
    ensureLoaded();
    if (_labelWeight == v) return;
    _labelWeight = v;
    _save();
  }

  set displayMode(LaunchpadDisplayMode v) {
    ensureLoaded();
    if (_displayMode == v) return;
    _displayMode = v;
    _save();
  }

  set backgroundStyle(LaunchpadBackgroundStyle v) {
    ensureLoaded();
    if (_backgroundStyle == v) return;
    _backgroundStyle = v;
    _save();
  }

  set contrastMode(LaunchpadContrastMode v) {
    ensureLoaded();
    if (_contrastMode == v) return;
    _contrastMode = v;
    _save();
  }

  void resetAll() {
    ensureLoaded();
    _resetFields();
    _save();
  }
}

final LaunchpadPrefsStore shellLaunchpadPrefs = LaunchpadPrefsStore();
