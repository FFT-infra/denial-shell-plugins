/// Pure-Dart Omni Launcher modes, visual skin resolution, unified entry
/// models, fuzzy scoring, and persistent DMS-style frecency storage.
///
/// Kept strictly free of Flutter imports so unit tests execute directly under
/// standalone `dart`.
library;

import 'dart:io';

import 'package:denial_design/kit_store.dart';

import 'omni_pinyin.dart';

/// Filter modes exposed as tabs/prefixes in the Omni Launcher.
enum OmniLauncherMode {
  all('All', '全部'),
  apps('Apps', '应用'),
  files('Files', '文件'),
  clipboard('Clipboard', '剪贴板'),
  calc('Calc', '计算'),
  wallpaper('Wallpaper', '壁纸'),
  settings('Settings', '设置'),
  actions('Actions', '动作'),
  scripts('Scripts', '脚本');

  const OmniLauncherMode(this.labelEn, this.labelZh);

  final String labelEn;
  final String labelZh;

  String label({required bool zh}) => zh ? labelZh : labelEn;

  static OmniLauncherMode? tryParse(String? raw) {
    final clean = raw?.trim().toLowerCase() ?? '';
    if (clean.isEmpty) return null;
    for (final m in values) {
      if (m.name == clean) return m;
    }
    return switch (clean) {
      'app' => OmniLauncherMode.apps,
      'file' => OmniLauncherMode.files,
      'clip' => OmniLauncherMode.clipboard,
      'math' || 'calculator' || 'convert' => OmniLauncherMode.calc,
      'wall' || 'wallpapers' || 'bg' => OmniLauncherMode.wallpaper,
      'setting' || 'prefs' => OmniLauncherMode.settings,
      'action' || 'cmd' || 'commands' => OmniLauncherMode.actions,
      'script' || 'js' || 'packs' => OmniLauncherMode.scripts,
      _ => null,
    };
  }
}

/// Visual presentation layout for the Omni Launcher.
enum OmniLauncherSkin {
  spotlight,
  fluent,
  terminal,
  bento,
  grid;

  static OmniLauncherSkin? tryParse(String? raw) {
    final clean = raw?.trim().toLowerCase() ?? '';
    for (final s in values) {
      if (s.name == clean) return s;
    }
    return null;
  }
}

const Map<String, OmniLauncherSkin> _kPresetAutoSkins =
    <String, OmniLauncherSkin>{
      'dms': OmniLauncherSkin.bento,
      'noctalia': OmniLauncherSkin.bento,
      'caelestia': OmniLauncherSkin.bento,
      'capsule': OmniLauncherSkin.bento,
      'material': OmniLauncherSkin.bento,
      'gnome': OmniLauncherSkin.grid,
      'cutefish': OmniLauncherSkin.grid,
      'cosmic': OmniLauncherSkin.grid,
      'mac': OmniLauncherSkin.spotlight,
      'denial': OmniLauncherSkin.spotlight,
      'taskbar': OmniLauncherSkin.fluent,
      'windows': OmniLauncherSkin.fluent,
      'plasma': OmniLauncherSkin.fluent,
      'omarchy': OmniLauncherSkin.terminal,
      'hyprpanel': OmniLauncherSkin.terminal,
      'clavis': OmniLauncherSkin.terminal,
      'axshell': OmniLauncherSkin.spotlight,
    };

/// Resolves effective [OmniLauncherSkin] from configured preference
/// (`'auto'|'spotlight'|'fluent'|'terminal'|'bento'|'grid'`), active
/// `KitChromeSpec.launcherSkin`, and legacy preset / archetype fallbacks.
OmniLauncherSkin resolveOmniLauncherSkin({
  required String configuredSkin,
  String? chromeLauncherSkin,
  String archetypeName = '',
  String presetId = '',
}) {
  final explicit = OmniLauncherSkin.tryParse(configuredSkin);
  if (explicit != null) return explicit;
  final fromChrome = OmniLauncherSkin.tryParse(chromeLauncherSkin);
  if (fromChrome != null) return fromChrome;
  final presetKey = presetId.trim().toLowerCase();
  if (_kPresetAutoSkins.containsKey(presetKey)) {
    return _kPresetAutoSkins[presetKey]!;
  }
  final archKey = archetypeName.trim().toLowerCase();
  return _kPresetAutoSkins[archKey] ?? OmniLauncherSkin.spotlight;
}

/// Parsed query prefix steering mode and normalized search needle.
({OmniLauncherMode? forcedMode, String needle}) parseOmniLauncherQuery(
  String rawQuery,
) {
  final trimmed = rawQuery.trimLeft();
  if (trimmed.isEmpty) {
    return (forcedMode: null, needle: '');
  }
  if (trimmed.startsWith('>')) {
    return (
      forcedMode: OmniLauncherMode.actions,
      needle: trimmed.substring(1).trim(),
    );
  }
  if (trimmed.startsWith('=')) {
    return (
      forcedMode: OmniLauncherMode.calc,
      needle: trimmed.substring(1).trim(),
    );
  }
  if (trimmed.startsWith('~/') || trimmed.startsWith('/')) {
    return (forcedMode: OmniLauncherMode.files, needle: trimmed.trim());
  }
  final lower = trimmed.toLowerCase();
  const prefixes = <String, OmniLauncherMode>{
    'f:': OmniLauncherMode.files,
    'a:': OmniLauncherMode.apps,
    'c:': OmniLauncherMode.clipboard,
    'w:': OmniLauncherMode.wallpaper,
    's:': OmniLauncherMode.settings,
    'cmd:': OmniLauncherMode.actions,
    'js:': OmniLauncherMode.scripts,
  };
  for (final entry in prefixes.entries) {
    if (lower.startsWith(entry.key)) {
      return (
        forcedMode: entry.value,
        needle: trimmed.substring(entry.key.length).trim(),
      );
    }
  }
  return (forcedMode: null, needle: trimmed.trim());
}

/// Unified entry surfaced across all Omni Launcher modes and Quick Look.
class OmniLauncherEntry {
  const OmniLauncherEntry({
    required this.id,
    required this.mode,
    required this.title,
    this.subtitle = '',
    this.badge = '',
    this.iconName = 'magnifyingglass',
    this.searchableText = '',
    this.appId,
    this.desktopId,
    this.filePath,
    this.clipboardId,
    this.clipboardIsImage = false,
    this.wallpaperPath,
    this.wallpaperKey,
    this.actionId,
    this.actionArg,
    this.settingsPageId,
    this.settingsTabId,
    this.settingsFocusId,
    this.scriptPackId,
    this.scriptItemId,
    this.mathResult,
    this.conversionBreakdown,
    this.isPinnedToDock = false,
    this.metadata = const <String, Object?>{},
    this.score = 0,
  });

  final String id;
  final OmniLauncherMode mode;
  final String title;
  final String subtitle;
  final String badge;
  final String iconName;
  final String searchableText;
  final String? appId;
  final String? desktopId;
  final String? filePath;
  final int? clipboardId;
  final bool clipboardIsImage;
  final String? wallpaperPath;
  final String? wallpaperKey;
  final String? actionId;
  final String? actionArg;
  final String? settingsPageId;
  final String? settingsTabId;
  final String? settingsFocusId;
  final String? scriptPackId;
  final String? scriptItemId;
  final String? mathResult;
  final String? conversionBreakdown;
  final bool isPinnedToDock;
  final Map<String, Object?> metadata;
  final int score;

  bool get supportsDockPin =>
      mode == OmniLauncherMode.apps &&
      (appId != null && appId!.trim().isNotEmpty);

  OmniLauncherEntry copyWith({int? score, bool? isPinnedToDock}) =>
      OmniLauncherEntry(
        id: id,
        mode: mode,
        title: title,
        subtitle: subtitle,
        badge: badge,
        iconName: iconName,
        searchableText: searchableText,
        appId: appId,
        desktopId: desktopId,
        filePath: filePath,
        clipboardId: clipboardId,
        clipboardIsImage: clipboardIsImage,
        wallpaperPath: wallpaperPath,
        wallpaperKey: wallpaperKey,
        actionId: actionId,
        actionArg: actionArg,
        settingsPageId: settingsPageId,
        settingsTabId: settingsTabId,
        settingsFocusId: settingsFocusId,
        scriptPackId: scriptPackId,
        scriptItemId: scriptItemId,
        mathResult: mathResult,
        conversionBreakdown: conversionBreakdown,
        isPinnedToDock: isPinnedToDock ?? this.isPinnedToDock,
        metadata: metadata,
        score: score ?? this.score,
      );
}

/// Persisted launch frequency and timestamp for a single entry ID.
class OmniFrecencyRecord {
  const OmniFrecencyRecord({required this.count, required this.lastUsedMs});

  final int count;
  final int lastUsedMs;

  Map<String, Object?> toJson() => <String, Object?>{
    'count': count,
    'lastUsedMs': lastUsedMs,
  };

  static OmniFrecencyRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final c = raw['count'];
    final ts = raw['lastUsedMs'];
    if (c is! num || ts is! num) return null;
    return OmniFrecencyRecord(
      count: c.toInt().clamp(0, 100000),
      lastUsedMs: ts.toInt(),
    );
  }
}

/// Persistent DMS-style frecency (`usageCount * 50` capped + recency decay +
/// fuzzy text matching) store for Omni Launcher entries.
class OmniFrecencyStore {
  OmniFrecencyStore({File? file, DateTime Function()? clock})
    : _io = KitJsonFileStore(file),
      _clock = clock ?? DateTime.now;

  final KitJsonFileStore _io;
  final DateTime Function() _clock;
  final Map<String, OmniFrecencyRecord> _records =
      <String, OmniFrecencyRecord>{};
  bool _loaded = false;

  void load({bool force = false}) {
    if (_loaded && !force) return;
    _loaded = true;
    _records.clear();
    final raw = _io.readSync()['entries'];
    if (raw is Map) {
      for (final e in raw.entries) {
        final parsed = OmniFrecencyRecord.fromJson(e.value);
        if (parsed != null && e.key is String && (e.key as String).isNotEmpty) {
          _records[e.key as String] = parsed;
        }
      }
    }
  }

  bool save() => _io.writeSync(<String, Object?>{
    'version': 1,
    'entries': <String, Object?>{
      for (final e in _records.entries) e.key: e.value.toJson(),
    },
  }, pretty: true);

  OmniFrecencyRecord? recordFor(String id) {
    if (!_loaded) load();
    return _records[id];
  }

  /// Number of remembered entries, for settings summaries.
  int get entryCount {
    if (!_loaded) load();
    return _records.length;
  }

  /// Drops every remembered launch so ranking returns to a clean slate.
  /// Returns the previous records so a caller can offer Undo.
  Map<String, OmniFrecencyRecord> clearAll() {
    if (!_loaded) load();
    final snapshot = Map<String, OmniFrecencyRecord>.of(_records);
    _records.clear();
    save();
    return snapshot;
  }

  /// Puts back a snapshot taken by [clearAll].
  void restore(Map<String, OmniFrecencyRecord> snapshot) {
    if (!_loaded) load();
    _records
      ..clear()
      ..addAll(snapshot);
    save();
  }

  void recordLaunch(String id, {int? nowMs}) {
    final clean = id.trim();
    if (clean.isEmpty) return;
    if (!_loaded) load();
    final prev = _records[clean];
    final ts = nowMs ?? _clock().millisecondsSinceEpoch;
    _records[clean] = OmniFrecencyRecord(
      count: (prev?.count ?? 0) + 1,
      lastUsedMs: ts,
    );
    save();
  }

  /// Computes DMS-style frequency + recency bonus (`usageCount * 50` capped at
  /// 500 + recency tier up to 200).
  int frecencyBonus(String id, {int? nowMs}) {
    if (!_loaded) load();
    final rec = _records[id];
    if (rec == null || rec.count <= 0) return 0;
    final freq = (rec.count * 50).clamp(0, 500);
    final ageMs = (nowMs ?? _clock().millisecondsSinceEpoch) - rec.lastUsedMs;
    final recency = ageMs <= 3600000
        ? 200
        : ageMs <= 86400000
        ? 120
        : ageMs <= 604800000
        ? 60
        : ageMs <= 2592000000
        ? 20
        : 0;
    return freq + recency;
  }

  /// Computes fuzzy text match score between [query] and [primary] /
  /// [secondary], including Mandarin pinyin readings (full + initials),
  /// English multi-word acronyms, and multi-term queries. Returns `0` when
  /// [query] is non-empty and does not match.
  static int fuzzyTextScore(
    String query,
    String primary, {
    String secondary = '',
  }) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return 100;
    final p = primary.trim().toLowerCase();
    final s = secondary.trim().toLowerCase();

    if (p == q) return 1000;
    if (p.startsWith(q)) return 750 - (p.length - q.length).clamp(0, 100);
    final words = p.split(RegExp(r'[\s._/-]+'));
    for (final w in words) {
      if (w.startsWith(q)) return 620;
    }
    final subIdx = p.indexOf(q);
    if (subIdx >= 0) return 450 - subIdx.clamp(0, 80);

    // Acronym match on primary ("Visual Studio Code" -> "vsc").
    final acronym = omniAcronymOf(p);
    if (acronym.isNotEmpty) {
      if (acronym == q) return 520;
      if (acronym.startsWith(q)) return 460;
      if (acronym.contains(q)) return 400;
    }

    // Mandarin pinyin match on Chinese titles ("设置" -> "shezhi sz").
    // Pure whole-title pinyin matches ("设置" for "shezhi") outrank mixed
    // titles ("WeTypeX 设置") where Chinese is only a partial suffix.
    final primaryPinyin = omniHasChinese(p) ? omniPinyinOf(p) : '';
    if (primaryPinyin.isNotEmpty) {
      final pureChinese = !RegExp(r'[a-z0-9]').hasMatch(p);
      final pinyinTokens = primaryPinyin.split(' ');
      for (final tok in pinyinTokens) {
        if (tok == q) return pureChinese ? 660 : 540;
        if (tok.startsWith(q)) return pureChinese ? 560 : 480;
      }
      if (primaryPinyin.contains(q)) return 420;
    }

    // Multi-term query: every whitespace-separated term must match across
    // primary, primary pinyin, acronym, or secondary (+ secondary pinyin).
    final terms = q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    if (terms.length > 1) {
      final secPinyin = omniHasChinese(s) ? omniPinyinOf(s) : '';
      final haystack = '$p $primaryPinyin $acronym $s $secPinyin';
      if (terms.every(haystack.contains)) {
        final primaryHaystack = '$p $primaryPinyin $acronym';
        return terms.every(primaryHaystack.contains) ? 390 : 280;
      }
      return 0;
    }

    final fuzzyPrimary = _subsequenceScore(q, p);
    if (fuzzyPrimary > 0) return fuzzyPrimary;

    if (s.isNotEmpty) {
      if (s == q) return 380;
      if (s.startsWith(q)) return 320;
      if (s.contains(q)) return 260;
      if (omniHasChinese(s)) {
        final secPinyin = omniPinyinOf(s);
        if (secPinyin.contains(q)) return 250;
      }
    }
    return 0;
  }

  static int _subsequenceScore(String q, String text) {
    // Reject scattered single-char or overly-gapped subsequences so queries
    // like "anti" never drag in unrelated apps containing a...n...t...i.
    if (q.length < 2 || q.length > text.length) return 0;
    var qi = 0;
    var gaps = 0;
    var prevMatch = -1;
    for (var ti = 0; ti < text.length && qi < q.length; ti++) {
      if (text.codeUnitAt(ti) == q.codeUnitAt(qi)) {
        if (prevMatch >= 0 && ti - prevMatch > 1) {
          final stepGap = ti - prevMatch - 1;
          final isWordStart =
              ti > 0 &&
              (text.codeUnitAt(ti - 1) == 32 ||
                  text.codeUnitAt(ti - 1) == 45 ||
                  text.codeUnitAt(ti - 1) == 95 ||
                  text.codeUnitAt(ti - 1) == 46);
          if (!isWordStart && stepGap > 2) return 0;
          gaps += stepGap;
        }
        prevMatch = ti;
        qi++;
      }
    }
    if (qi < q.length) return 0;
    if (gaps > q.length * 2) return 0;
    return (210 - gaps * 12).clamp(80, 210);
  }

  /// Scores [entry] against [query], combining fuzzy text match, frecency
  /// bonus, mode priority, and Dock pin bonus.
  int scoreEntry(
    String query,
    OmniLauncherEntry entry, {
    bool isRecent = false,
    int? nowMs,
  }) {
    final q = query.trim();
    if (q.isEmpty) {
      final modeBase = switch (entry.mode) {
        OmniLauncherMode.calc => 1200,
        OmniLauncherMode.apps => 400,
        OmniLauncherMode.actions => 320,
        OmniLauncherMode.clipboard => 280,
        OmniLauncherMode.settings => 240,
        OmniLauncherMode.scripts => 220,
        OmniLauncherMode.wallpaper => 200,
        OmniLauncherMode.files => 180,
        OmniLauncherMode.all => 100,
      };
      return modeBase +
          frecencyBonus(entry.id, nowMs: nowMs) +
          (entry.isPinnedToDock ? 45 : 0) +
          (isRecent ? 35 : 0);
    }
    if (entry.mode == OmniLauncherMode.calc) {
      return 1400;
    }
    final textScore = fuzzyTextScore(
      q,
      entry.title,
      secondary: '${entry.subtitle} ${entry.searchableText}',
    );
    if (textScore <= 0) return 0;
    return textScore +
        frecencyBonus(entry.id, nowMs: nowMs) +
        (entry.isPinnedToDock ? 30 : 0) +
        (isRecent ? 20 : 0);
  }
}

/// Process-wide persistent Omni Launcher frecency store.
final OmniFrecencyStore shellOmniFrecency = OmniFrecencyStore(
  file: KitJsonFileStore.pluginFile('omni_frecency.json'),
);
