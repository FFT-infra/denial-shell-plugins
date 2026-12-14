/// Pure-Dart customizable preferences for the classic macOS 15 Launchpad
/// (`omni.launchpad`), persisted via [kitStore] under `classicLaunchpadPrefs`.
///
/// Kept free of Flutter imports so unit tests run directly under standalone
/// `dart`.
library;

import 'package:denial_design/kit_store.dart';

const String _launchpadPrefsStoreKey = 'classicLaunchpadPrefs';

/// Adaptive label ink mode over the Launchpad wallpaper backdrop.
enum LaunchpadContrastMode {
  /// Light labels over dark blur scrim (classic macOS Sequoia default), or dark
  /// labels automatically when a very bright low-scrim light backdrop is used.
  auto,
  lightText,
  darkText;

  static LaunchpadContrastMode parse(Object? raw) => switch (raw?.toString()) {
    'lightText' => LaunchpadContrastMode.lightText,
    'darkText' => LaunchpadContrastMode.darkText,
    _ => LaunchpadContrastMode.auto,
  };
}

/// Persistent preferences store for classic full-screen Launchpad.
class LaunchpadPrefsStore {
  LaunchpadPrefsStore({this.persist = true});

  final bool persist;
  final List<void Function()> _listeners = <void Function()>[];
  bool _loaded = false;

  int _columns = 7;
  int _rows = 5;
  double _iconScale = 1.0;
  bool _showLabels = true;
  double _labelFontSize = 13.0;
  double _blurSigma = 34.0;
  double _scrimOpacity = 0.34;
  bool _hoverMagnification = true;
  bool _animationsEnabled = true;
  bool _naturalScrollPaging = true;
  bool _lockLayout = false;
  LaunchpadContrastMode _contrastMode = LaunchpadContrastMode.auto;

  int get columns => _columns;
  int get rows => _rows;
  int get perPage => _columns * _rows;
  double get iconScale => _iconScale;
  bool get showLabels => _showLabels;
  double get labelFontSize => _labelFontSize;
  double get blurSigma => _blurSigma;
  double get scrimOpacity => _scrimOpacity;
  bool get hoverMagnification => _hoverMagnification;
  bool get animationsEnabled => _animationsEnabled;
  bool get naturalScrollPaging => _naturalScrollPaging;
  bool get lockLayout => _lockLayout;
  LaunchpadContrastMode get contrastMode => _contrastMode;

  bool get hasCustomizations =>
      _columns != 7 ||
      _rows != 5 ||
      (_iconScale - 1.0).abs() > 0.001 ||
      !_showLabels ||
      (_labelFontSize - 13.0).abs() > 0.01 ||
      (_blurSigma - 34.0).abs() > 0.1 ||
      (_scrimOpacity - 0.34).abs() > 0.005 ||
      !_hoverMagnification ||
      !_animationsEnabled ||
      !_naturalScrollPaging ||
      _lockLayout ||
      _contrastMode != LaunchpadContrastMode.auto;

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final cb in List<void Function()>.of(_listeners)) {
      cb();
    }
  }

  void ensureLoaded() {
    if (_loaded) return;
    reloadFromStore();
  }

  void reloadFromStore() {
    _loaded = true;
    if (!persist) return;
    final raw = kitStore.read()[_launchpadPrefsStoreKey];
    if (raw is Map) {
      applyJson(raw);
    } else {
      _columns = 7;
      _rows = 5;
      _iconScale = 1.0;
      _showLabels = true;
      _labelFontSize = 13.0;
      _blurSigma = 34.0;
      _scrimOpacity = 0.34;
      _hoverMagnification = true;
      _animationsEnabled = true;
      _naturalScrollPaging = true;
      _lockLayout = false;
      _contrastMode = LaunchpadContrastMode.auto;
    }
    _notify();
  }

  void applyJson(Map<Object?, Object?> raw) {
    final c = raw['columns'];
    if (c is num) _columns = c.round().clamp(5, 9);
    final r = raw['rows'];
    if (r is num) _rows = r.round().clamp(3, 7);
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
    final an = raw['animationsEnabled'];
    if (an is bool) _animationsEnabled = an;
    final ns = raw['naturalScrollPaging'];
    if (ns is bool) _naturalScrollPaging = ns;
    final lk = raw['lockLayout'];
    if (lk is bool) _lockLayout = lk;
    if (raw.containsKey('contrastMode')) {
      _contrastMode = LaunchpadContrastMode.parse(raw['contrastMode']);
    }
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'columns': _columns,
    'rows': _rows,
    'iconScale': _iconScale,
    'showLabels': _showLabels,
    'labelFontSize': _labelFontSize,
    'blurSigma': _blurSigma,
    'scrimOpacity': _scrimOpacity,
    'hoverMagnification': _hoverMagnification,
    'animationsEnabled': _animationsEnabled,
    'naturalScrollPaging': _naturalScrollPaging,
    'lockLayout': _lockLayout,
    'contrastMode': _contrastMode.name,
  };

  void _save() {
    if (persist) {
      kitStore.put(_launchpadPrefsStoreKey, toJson());
    }
    _notify();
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

  set lockLayout(bool v) {
    ensureLoaded();
    if (_lockLayout == v) return;
    _lockLayout = v;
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
    _columns = 7;
    _rows = 5;
    _iconScale = 1.0;
    _showLabels = true;
    _labelFontSize = 13.0;
    _blurSigma = 34.0;
    _scrimOpacity = 0.34;
    _hoverMagnification = true;
    _animationsEnabled = true;
    _naturalScrollPaging = true;
    _lockLayout = false;
    _contrastMode = LaunchpadContrastMode.auto;
    _save();
  }
}

final LaunchpadPrefsStore shellLaunchpadPrefs = LaunchpadPrefsStore();
