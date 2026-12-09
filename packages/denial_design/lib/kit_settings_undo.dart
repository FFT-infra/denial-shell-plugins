/// Pure-Dart Settings UX Core:
/// - [KitSettingsUndoStack] (`kitSettingsUndo`): Undo over Confirmation (`Ctrl+Z` / `Ctrl+Shift+Z`)
/// - [KitSettingsIntentRegistry] (`kitSettingsIntents`): Natural-language Intent-Driven `Ctrl+K`
/// - [KitSettingsContext] (`kitSettingsContext`): Live Context-Aware filtering
library;

import 'dart:async';

// -----------------------------------------------------------------------------
// 1. Undo Over Confirmation (`kitSettingsUndo`)
// -----------------------------------------------------------------------------

/// One reversible settings transaction stored on [KitSettingsUndoStack].
class KitSettingsUndoAction {
  const KitSettingsUndoAction({
    required this.label,
    required this.zhLabel,
    required this.undo,
    required this.redo,
    this.id = '',
  });

  final String id;
  final String label;
  final String zhLabel;
  final void Function() undo;
  final void Function() redo;

  String displayLabel({required bool chinese}) =>
      chinese && zhLabel.isNotEmpty ? zhLabel : label;
}

/// Bounded Undo / Redo transaction history + floating Undo Banner state.
class KitSettingsUndoStack {
  KitSettingsUndoStack({
    this.maxDepth = 40,
    this.bannerDuration = const Duration(seconds: 8),
  });

  final int maxDepth;
  final Duration bannerDuration;

  final List<KitSettingsUndoAction> _undoStack = <KitSettingsUndoAction>[];
  final List<KitSettingsUndoAction> _redoStack = <KitSettingsUndoAction>[];
  final List<void Function()> _listeners = <void Function()>[];

  KitSettingsUndoAction? _bannerAction;
  bool _bannerWasUndo = false;
  Timer? _bannerTimer;

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void _notify() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;
  int get undoDepth => _undoStack.length;
  int get redoDepth => _redoStack.length;

  /// Latest action surfaced in the floating bottom Undo Bar, or `null` when
  /// dismissed/expired.
  KitSettingsUndoAction? get bannerAction => _bannerAction;

  /// True when the banner is announcing that an Undo just occurred (so the bar
  /// offers Redo instead of Undo).
  bool get bannerWasUndo => _bannerWasUndo;

  /// Records a completed reversible action and surfaces the bottom Undo Bar.
  void push(KitSettingsUndoAction action, {bool showBanner = true}) {
    _undoStack.add(action);
    if (_undoStack.length > maxDepth) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
    if (showBanner) {
      _armBanner(action, wasUndo: false);
    } else {
      _notify();
    }
  }

  /// Undoes the most recent settings transaction.
  bool undo() {
    if (_undoStack.isEmpty) return false;
    final action = _undoStack.removeLast();
    action.undo();
    _redoStack.add(action);
    _armBanner(action, wasUndo: true);
    return true;
  }

  /// Redoes the most recently undone settings transaction.
  bool redo() {
    if (_redoStack.isEmpty) return false;
    final action = _redoStack.removeLast();
    action.redo();
    _undoStack.add(action);
    _armBanner(action, wasUndo: false);
    return true;
  }

  void dismissBanner() {
    _bannerTimer?.cancel();
    _bannerTimer = null;
    if (_bannerAction != null) {
      _bannerAction = null;
      _notify();
    }
  }

  void clear() {
    _bannerTimer?.cancel();
    _bannerTimer = null;
    _undoStack.clear();
    _redoStack.clear();
    _bannerAction = null;
    _bannerWasUndo = false;
    _notify();
  }

  void _armBanner(KitSettingsUndoAction action, {required bool wasUndo}) {
    _bannerTimer?.cancel();
    _bannerAction = action;
    _bannerWasUndo = wasUndo;
    _bannerTimer = Timer(bannerDuration, () {
      _bannerAction = null;
      _bannerTimer = null;
      _notify();
    });
    _notify();
  }
}

/// Shared Settings Undo / Redo transaction history.
final KitSettingsUndoStack kitSettingsUndo = KitSettingsUndoStack();

// -----------------------------------------------------------------------------
// 2. Intent-Driven Action Registry (`kitSettingsIntents`)
// -----------------------------------------------------------------------------

/// A user-goal intent executable directly from the centered `Ctrl+K` palette
/// (e.g. "太亮了 / 护眼" -> enable warm Night Light immediately).
class KitSettingsIntent {
  const KitSettingsIntent({
    required this.id,
    required this.title,
    required this.zhTitle,
    required this.subtitle,
    required this.zhSubtitle,
    required this.phrases,
    required this.onExecute,
    this.iconName = 'sparkles',
    this.featured = false,
    this.sectionId,
  });

  final String id;
  final String title;
  final String zhTitle;
  final String subtitle;
  final String zhSubtitle;
  final List<String> phrases;
  final void Function() onExecute;
  final String iconName;
  final bool featured;
  final String? sectionId;

  String displayTitle({required bool chinese}) =>
      chinese && zhTitle.isNotEmpty ? zhTitle : title;

  String displaySubtitle({required bool chinese}) =>
      chinese && zhSubtitle.isNotEmpty ? zhSubtitle : subtitle;
}

/// Ranked match returned by [KitSettingsIntentRegistry.match].
class KitSettingsIntentMatch {
  const KitSettingsIntentMatch({required this.intent, required this.score});

  final KitSettingsIntent intent;
  final int score;
}

/// Pure-Dart registry matching natural-language goals in Chinese and English.
class KitSettingsIntentRegistry {
  KitSettingsIntentRegistry();

  final Map<String, KitSettingsIntent> _intents = <String, KitSettingsIntent>{};
  final List<void Function()> _listeners = <void Function()>[];

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void _notify() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  void register(Iterable<KitSettingsIntent> items) {
    var changed = false;
    for (final item in items) {
      if (item.id.trim().isEmpty) continue;
      _intents[item.id] = item;
      changed = true;
    }
    if (changed) _notify();
  }

  void clear() {
    if (_intents.isEmpty) return;
    _intents.clear();
    _notify();
  }

  List<KitSettingsIntent> get all =>
      List<KitSettingsIntent>.unmodifiable(_intents.values);

  List<KitSettingsIntent> get featured => <KitSettingsIntent>[
    for (final i in _intents.values)
      if (i.featured) i,
  ];

  /// Matches [query] against user-goal phrases, titles, and subtitles.
  /// When [query] is empty, returns featured quick intents.
  List<KitSettingsIntentMatch> match(
    String query, {
    required bool chinese,
    int limit = 6,
  }) {
    final trimmed = query.trim().toLowerCase();
    if (trimmed.isEmpty) {
      return <KitSettingsIntentMatch>[
        for (final i in featured.take(limit))
          KitSettingsIntentMatch(intent: i, score: 50),
      ];
    }
    final terms = trimmed
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList(growable: false);
    final hits = <KitSettingsIntentMatch>[];
    for (final intent in _intents.values) {
      final title = '${intent.title} ${intent.zhTitle}'.toLowerCase();
      final sub = '${intent.subtitle} ${intent.zhSubtitle}'.toLowerCase();
      final phrases = intent.phrases.map((p) => p.toLowerCase()).toList();
      final allText = '$title $sub ${phrases.join(' ')}';

      var score = 0;
      var matchedAll = true;
      for (final term in terms) {
        if (phrases.any((p) => p == term)) {
          score += 140;
        } else if (phrases.any((p) => p.contains(term) || term.contains(p))) {
          score += 95;
        } else if (title.contains(term)) {
          score += 70;
        } else if (sub.contains(term)) {
          score += 35;
        } else if (allText.contains(term)) {
          score += 20;
        } else {
          matchedAll = false;
          break;
        }
      }
      if (matchedAll && score > 0) {
        hits.add(KitSettingsIntentMatch(intent: intent, score: score));
      }
    }
    hits.sort((a, b) => b.score.compareTo(a.score));
    return hits.length > limit ? hits.sublist(0, limit) : hits;
  }
}

/// Shared natural-language Intent Registry powering `Ctrl+K`.
final KitSettingsIntentRegistry kitSettingsIntents =
    KitSettingsIntentRegistry();

// -----------------------------------------------------------------------------
// 3. Context-Aware Live State (`kitSettingsContext`)
// -----------------------------------------------------------------------------

/// Reactive runtime environment context so Settings automatically adapt to
/// single vs multi-monitor, laptop vs desktop battery presence, active profile,
/// and dark/light appearance.
class KitSettingsContext {
  KitSettingsContext({
    String activePresetId = 'mac',
    int monitorCount = 1,
    bool hasBattery = true,
    bool isDark = true,
  }) : _activePresetId = activePresetId,
       _monitorCount = monitorCount,
       _hasBattery = hasBattery,
       _isDark = isDark;

  String _activePresetId;
  int _monitorCount;
  bool _hasBattery;
  bool _isDark;
  final List<void Function()> _listeners = <void Function()>[];

  String get activePresetId => _activePresetId;
  int get monitorCount => _monitorCount;
  bool get hasBattery => _hasBattery;
  bool get isDark => _isDark;
  bool get isMultiMonitor => _monitorCount > 1;
  bool get isTaskbarMode => _activePresetId == 'taskbar';

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void update({
    String? activePresetId,
    int? monitorCount,
    bool? hasBattery,
    bool? isDark,
  }) {
    var changed = false;
    if (activePresetId != null && activePresetId != _activePresetId) {
      _activePresetId = activePresetId;
      changed = true;
    }
    if (monitorCount != null && monitorCount != _monitorCount) {
      _monitorCount = monitorCount;
      changed = true;
    }
    if (hasBattery != null && hasBattery != _hasBattery) {
      _hasBattery = hasBattery;
      changed = true;
    }
    if (isDark != null && isDark != _isDark) {
      _isDark = isDark;
      changed = true;
    }
    if (changed) {
      for (final listener in List<void Function()>.of(_listeners)) {
        listener();
      }
    }
  }
}

/// Shared live environment context for Context-Aware Settings filtering.
final KitSettingsContext kitSettingsContext = KitSettingsContext();
