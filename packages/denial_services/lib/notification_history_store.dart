/// Pure-Dart persistent notification history store with app/keyword mute &
/// priority filter rules, deduplication, pin sorting, and search filtering.
library;

import 'dart:io';

import 'package:denial_design/kit_store.dart';

/// Action applied by a [NotificationFilterRule] when matched.
///
/// - `allow`: normal delivery.
/// - `mute`: drop completely (no banner, not stored in history).
/// - `silentHistory`: record quietly in Notification Center history without
///   popping a desktop banner.
/// - `pinTop`: pin in history and allow breaking through Do Not Disturb.
enum NotificationRuleAction { allow, mute, pinTop, silentHistory }

/// Rule matching notification app name and/or summary/body keywords, with an
/// optional expiry timestamp ([expiresAtMs]) for temporary mutes (e.g. 1 hour).
class NotificationFilterRule {
  const NotificationFilterRule({
    required this.id,
    this.appPattern = '',
    this.keywordPattern = '',
    this.action = NotificationRuleAction.allow,
    this.enabled = true,
    this.expiresAtMs,
  });

  final String id;
  final String appPattern;
  final String keywordPattern;
  final NotificationRuleAction action;
  final bool enabled;
  final int? expiresAtMs;

  bool isExpired(int nowMs) => expiresAtMs != null && nowMs >= expiresAtMs!;

  bool matches({
    required String appName,
    required String summary,
    required String body,
    int? nowMs,
  }) {
    if (!enabled) return false;
    if (expiresAtMs != null &&
        (nowMs ?? DateTime.now().millisecondsSinceEpoch) >= expiresAtMs!) {
      return false;
    }
    final appPat = appPattern.trim().toLowerCase();
    final kwPat = keywordPattern.trim().toLowerCase();
    if (appPat.isEmpty && kwPat.isEmpty) return false;
    if (appPat.isNotEmpty && !appName.toLowerCase().contains(appPat)) {
      return false;
    }
    if (kwPat.isNotEmpty) {
      final hay = '$summary\n$body'.toLowerCase();
      if (!hay.contains(kwPat)) return false;
    }
    return true;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'appPattern': appPattern,
    'keywordPattern': keywordPattern,
    'action': action.name,
    'enabled': enabled,
    if (expiresAtMs != null) 'expiresAtMs': expiresAtMs,
  };

  static NotificationFilterRule? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    if (id.isEmpty) return null;
    final actionRaw = raw['action']?.toString().trim() ?? 'allow';
    final action = NotificationRuleAction.values.firstWhere(
      (v) => v.name == actionRaw,
      orElse: () => NotificationRuleAction.allow,
    );
    final rawExp = raw['expiresAtMs'];
    return NotificationFilterRule(
      id: id,
      appPattern: raw['appPattern']?.toString() ?? '',
      keywordPattern: raw['keywordPattern']?.toString() ?? '',
      action: action,
      enabled: raw['enabled'] != false,
      expiresAtMs: rawExp is num ? rawExp.toInt() : null,
    );
  }
}

/// Immutable persisted notification history item.
class NotificationHistoryEntry {
  const NotificationHistoryEntry({
    required this.id,
    required this.appName,
    required this.summary,
    this.body = '',
    this.urgency = 'normal',
    required this.timestampMs,
    this.pinned = false,
    this.read = false,
    this.count = 1,
    this.iconName = '',
    this.actions = const <String>[],
  });

  final String id;
  final String appName;
  final String summary;
  final String body;
  final String urgency;
  final int timestampMs;
  final bool pinned;
  final bool read;
  final int count;
  final String iconName;
  final List<String> actions;

  String get dedupKey =>
      '${appName.trim().toLowerCase()}\u0000${summary.trim()}\u0000${body.trim()}';

  NotificationHistoryEntry copyWith({
    String? id,
    String? appName,
    String? summary,
    String? body,
    String? urgency,
    int? timestampMs,
    bool? pinned,
    bool? read,
    int? count,
    String? iconName,
    List<String>? actions,
  }) => NotificationHistoryEntry(
    id: id ?? this.id,
    appName: appName ?? this.appName,
    summary: summary ?? this.summary,
    body: body ?? this.body,
    urgency: urgency ?? this.urgency,
    timestampMs: timestampMs ?? this.timestampMs,
    pinned: pinned ?? this.pinned,
    read: read ?? this.read,
    count: count ?? this.count,
    iconName: iconName ?? this.iconName,
    actions: actions ?? this.actions,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'appName': appName,
    'summary': summary,
    'body': body,
    'urgency': urgency,
    'timestampMs': timestampMs,
    'pinned': pinned,
    'read': read,
    'count': count,
    if (iconName.isNotEmpty) 'iconName': iconName,
    if (actions.isNotEmpty) 'actions': actions,
  };

  static NotificationHistoryEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    final summary = raw['summary']?.toString() ?? '';
    if (id.isEmpty || summary.isEmpty) return null;
    final rawActions = raw['actions'];
    return NotificationHistoryEntry(
      id: id,
      appName: raw['appName']?.toString() ?? '',
      summary: summary,
      body: raw['body']?.toString() ?? '',
      urgency: raw['urgency']?.toString() ?? 'normal',
      timestampMs: raw['timestampMs'] is num
          ? (raw['timestampMs'] as num).toInt()
          : 0,
      pinned: raw['pinned'] == true,
      read: raw['read'] == true,
      count: raw['count'] is num ? (raw['count'] as num).toInt().clamp(1, 9999) : 1,
      iconName: raw['iconName']?.toString() ?? '',
      actions: rawActions is List
          ? List<String>.unmodifiable(rawActions.map((e) => e.toString()))
          : const <String>[],
    );
  }
}

/// Persistent notification history + mute/pin filter store.
class NotificationHistoryStore {
  NotificationHistoryStore({
    File? file,
    this.maxEntries = 200,
    DateTime Function()? clock,
  }) : _io = KitJsonFileStore(file),
       _clock = clock ?? DateTime.now;

  final KitJsonFileStore _io;
  final int maxEntries;
  final DateTime Function() _clock;

  final List<NotificationHistoryEntry> _entries = <NotificationHistoryEntry>[];
  final List<NotificationFilterRule> _rules = <NotificationFilterRule>[];
  bool _loaded = false;
  int _seq = 0;

  List<NotificationFilterRule> get rules =>
      List<NotificationFilterRule>.unmodifiable(_rules);

  int get totalCount => _entries.length;
  int get unreadCount => _entries.where((e) => !e.read).length;

  /// Loads entries and filter rules from disk (once, unless [force] is true).
  void load({bool force = false}) {
    if (_loaded && !force) return;
    _loaded = true;
    final raw = _io.readSync();
    _entries.clear();
    _rules.clear();
    final rawEntries = raw['entries'];
    if (rawEntries is List) {
      for (final item in rawEntries) {
        final parsed = NotificationHistoryEntry.fromJson(item);
        if (parsed != null) _entries.add(parsed);
      }
    }
    final rawRules = raw['rules'];
    if (rawRules is List) {
      for (final item in rawRules) {
        final parsed = NotificationFilterRule.fromJson(item);
        if (parsed != null) _rules.add(parsed);
      }
    }
    _sortEntries();
  }

  /// Atomically persists current entries and filter rules to disk.
  bool save() => _io.writeSync(<String, Object?>{
    'version': 1,
    'entries': <Map<String, Object?>>[for (final e in _entries) e.toJson()],
    'rules': <Map<String, Object?>>[for (final r in _rules) r.toJson()],
  }, pretty: true);

  void _ensureLoaded() {
    if (!_loaded) load();
  }

  void _sortEntries() {
    _entries.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      return b.timestampMs.compareTo(a.timestampMs);
    });
  }

  /// Evaluates all enabled non-expired [rules] against a notification.
  /// Priority order: `mute` > `silentHistory` > `pinTop` > `allow`.
  NotificationRuleAction evaluateAction({
    required String appName,
    required String summary,
    String body = '',
  }) {
    _ensureLoaded();
    final nowMs = _clock().millisecondsSinceEpoch;
    var matchedSilent = false;
    var matchedPin = false;
    for (final rule in _rules) {
      if (!rule.matches(
        appName: appName,
        summary: summary,
        body: body,
        nowMs: nowMs,
      )) {
        continue;
      }
      if (rule.action == NotificationRuleAction.mute) {
        return NotificationRuleAction.mute;
      }
      if (rule.action == NotificationRuleAction.silentHistory) {
        matchedSilent = true;
      } else if (rule.action == NotificationRuleAction.pinTop) {
        matchedPin = true;
      }
    }
    if (matchedSilent) return NotificationRuleAction.silentHistory;
    return matchedPin
        ? NotificationRuleAction.pinTop
        : NotificationRuleAction.allow;
  }

  void setRules(List<NotificationFilterRule> rules) {
    _ensureLoaded();
    final nowMs = _clock().millisecondsSinceEpoch;
    _rules
      ..clear()
      ..addAll(rules.where((r) => !r.isExpired(nowMs)));
    save();
  }

  void addRule(NotificationFilterRule rule) {
    _ensureLoaded();
    final nowMs = _clock().millisecondsSinceEpoch;
    _rules.removeWhere((r) => r.id == rule.id || r.isExpired(nowMs));
    if (!rule.isExpired(nowMs)) {
      _rules.add(rule);
    }
    save();
  }

  bool removeRule(String id) {
    _ensureLoaded();
    final before = _rules.length;
    _rules.removeWhere((r) => r.id == id);
    if (_rules.length == before) return false;
    save();
    return true;
  }

  /// Records a notification, applying mute/pinTop rules and deduplicating
  /// identical `(appName, summary, body)` items. Returns `null` when muted.
  NotificationHistoryEntry? record({
    String? id,
    required String appName,
    required String summary,
    String body = '',
    String urgency = 'normal',
    int? timestampMs,
    bool pinned = false,
    String iconName = '',
    List<String> actions = const <String>[],
  }) {
    _ensureLoaded();
    final ruleAction = evaluateAction(
      appName: appName,
      summary: summary,
      body: body,
    );
    if (ruleAction == NotificationRuleAction.mute) {
      return null;
    }

    final nowMs = timestampMs ?? _clock().millisecondsSinceEpoch;
    final effectivePinned =
        pinned || ruleAction == NotificationRuleAction.pinTop;
    final candidate = NotificationHistoryEntry(
      id: (id != null && id.trim().isNotEmpty) ? id.trim() : 'ntf_${nowMs}_${++_seq}',
      appName: appName.trim(),
      summary: summary.trim(),
      body: body.trim(),
      urgency: urgency,
      timestampMs: nowMs,
      pinned: effectivePinned,
      read: false,
      count: 1,
      iconName: iconName,
      actions: List<String>.unmodifiable(actions),
    );

    final dupIdx = _entries.indexWhere((e) => e.dedupKey == candidate.dedupKey);
    NotificationHistoryEntry stored;
    if (dupIdx >= 0) {
      final prev = _entries[dupIdx];
      stored = prev.copyWith(
        timestampMs: nowMs,
        urgency: urgency,
        pinned: prev.pinned || effectivePinned,
        read: false,
        count: prev.count + 1,
        iconName: iconName.isNotEmpty ? iconName : prev.iconName,
        actions: actions.isNotEmpty ? actions : prev.actions,
      );
      _entries[dupIdx] = stored;
    } else {
      stored = candidate;
      _entries.add(stored);
    }

    _sortEntries();
    while (_entries.length > maxEntries) {
      final dropIdx = _entries.lastIndexWhere((e) => !e.pinned);
      if (dropIdx >= 0) {
        _entries.removeAt(dropIdx);
      } else {
        _entries.removeLast();
      }
    }
    save();
    return stored;
  }

  /// Queries stored entries sorted with pinned items first, newest first,
  /// optionally filtered by search [query], [appName], and [includeRead].
  List<NotificationHistoryEntry> entries({
    String? query,
    String? appName,
    bool includeRead = true,
  }) {
    _ensureLoaded();
    final q = (query ?? '').trim().toLowerCase();
    final appFilter = (appName ?? '').trim().toLowerCase();
    final out = <NotificationHistoryEntry>[];
    for (final entry in _entries) {
      if (!includeRead && entry.read) continue;
      if (appFilter.isNotEmpty && entry.appName.toLowerCase() != appFilter) {
        continue;
      }
      if (q.isNotEmpty) {
        final hay =
            '${entry.appName}\n${entry.summary}\n${entry.body}'.toLowerCase();
        if (!hay.contains(q)) continue;
      }
      out.add(entry);
    }
    return List<NotificationHistoryEntry>.unmodifiable(out);
  }

  bool markRead(String id) {
    _ensureLoaded();
    final idx = _entries.indexWhere((e) => e.id == id);
    if (idx < 0 || _entries[idx].read) return false;
    _entries[idx] = _entries[idx].copyWith(read: true);
    save();
    return true;
  }

  void markAllRead() {
    _ensureLoaded();
    var changed = false;
    for (var i = 0; i < _entries.length; i++) {
      if (!_entries[i].read) {
        _entries[i] = _entries[i].copyWith(read: true);
        changed = true;
      }
    }
    if (changed) save();
  }

  bool togglePin(String id) {
    _ensureLoaded();
    final idx = _entries.indexWhere((e) => e.id == id);
    if (idx < 0) return false;
    _entries[idx] = _entries[idx].copyWith(pinned: !_entries[idx].pinned);
    _sortEntries();
    save();
    return true;
  }

  bool remove(String id) {
    _ensureLoaded();
    final before = _entries.length;
    _entries.removeWhere((e) => e.id == id);
    if (_entries.length == before) return false;
    save();
    return true;
  }

  void clear({bool keepPinned = false}) {
    _ensureLoaded();
    if (keepPinned) {
      _entries.removeWhere((e) => !e.pinned);
    } else {
      _entries.clear();
    }
    save();
  }

  /// Restores a previously captured list of history entries (used for Undo).
  void restoreEntries(List<NotificationHistoryEntry> snapshot) {
    _ensureLoaded();
    _entries
      ..clear()
      ..addAll(snapshot);
    _sortEntries();
    save();
  }
}

/// Process-wide persistent notification history store.
final NotificationHistoryStore shellNotificationHistory =
    NotificationHistoryStore(
      file: KitJsonFileStore.pluginFile('notification_history.json'),
    );
