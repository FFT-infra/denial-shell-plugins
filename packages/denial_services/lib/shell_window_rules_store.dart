/// Pure-Dart persistent window rules store (`denial_window_rules.json`) feeding
/// Denial SDK's [ShellWindowRules] extension point.
library;

import 'dart:convert';
import 'dart:io';

import 'package:denial_design/kit_store.dart';

/// Serializable window placement rule persisted in
/// `$XDG_CONFIG_HOME/denial/plugins/denial_window_rules.json`.
class ShellWindowRuleEntry {
  const ShellWindowRuleEntry({
    required this.appId,
    this.title,
    this.output,
    this.workspace,
    this.follow = true,
    this.floating = false,
    this.width,
    this.height,
    this.alignX,
    this.alignY,
  });

  final String appId;
  final String? title;
  final String? output;
  final int? workspace;
  final bool follow;
  final bool floating;
  final double? width;
  final double? height;
  final double? alignX;
  final double? alignY;

  Map<String, Object?> toJson() => <String, Object?>{
    'appId': appId,
    if (title != null && title!.isNotEmpty) 'title': title,
    if (output != null && output!.isNotEmpty) 'output': output,
    if (workspace != null && workspace! >= 1) 'workspace': workspace,
    'follow': follow,
    'floating': floating,
    if (width != null && height != null) 'size': <num>[width!, height!],
    if (alignX != null && alignY != null) 'position': <num>[alignX!, alignY!],
  };

  static double? _asDouble(Object? v) {
    if (v is num && v.isFinite) return v.toDouble();
    return null;
  }

  static int? _asInt(Object? v) {
    if (v is int) return v;
    if (v is num && v.isFinite) return v.toInt();
    return null;
  }

  static ShellWindowRuleEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final appId = raw['appId']?.toString().trim() ?? '';
    if (appId.isEmpty) return null;
    double? w;
    double? h;
    final rawSize = raw['size'];
    if (rawSize is List && rawSize.length >= 2) {
      final rw = _asDouble(rawSize[0]);
      final rh = _asDouble(rawSize[1]);
      if (rw != null && rh != null && rw > 0 && rh > 0) {
        w = rw;
        h = rh;
      }
    }
    double? ax;
    double? ay;
    final rawPos = raw['position'];
    if (rawPos is List && rawPos.length >= 2) {
      final rx = _asDouble(rawPos[0]);
      final ry = _asDouble(rawPos[1]);
      if (rx != null && ry != null) {
        ax = rx.clamp(-1.0, 1.0);
        ay = ry.clamp(-1.0, 1.0);
      }
    }
    final rawWs = _asInt(raw['workspace']);
    return ShellWindowRuleEntry(
      appId: appId,
      title: raw['title']?.toString().trim(),
      output: raw['output']?.toString().trim(),
      workspace: rawWs != null && rawWs >= 1 ? rawWs : null,
      follow: raw['follow'] != false,
      floating: raw['floating'] == true,
      width: w,
      height: h,
      alignX: ax,
      alignY: ay,
    );
  }
}

/// Pure-Dart observable store for user window rules.
class ShellWindowRulesStore {
  ShellWindowRulesStore({File? file}) : _explicitFile = file;

  final File? _explicitFile;
  final List<void Function()> _listeners = <void Function()>[];
  List<ShellWindowRuleEntry>? _cached;

  File? get file =>
      _explicitFile ?? KitJsonFileStore.pluginFile('denial_window_rules.json');

  List<ShellWindowRuleEntry> get rules => _cached ??= _loadFromDisk();

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void _notify() {
    for (final fn in List<void Function()>.of(_listeners)) {
      fn();
    }
  }

  List<ShellWindowRuleEntry> _loadFromDisk() {
    final target = file;
    if (target == null || !target.existsSync()) {
      return const <ShellWindowRuleEntry>[];
    }
    try {
      final decoded = jsonDecode(target.readAsStringSync());
      final list = decoded is List
          ? decoded
          : (decoded is Map && decoded['rules'] is List
                ? decoded['rules'] as List
                : const <Object?>[]);
      final parsed = <ShellWindowRuleEntry>[];
      for (final item in list) {
        try {
          final rule = ShellWindowRuleEntry.fromJson(item);
          if (rule != null) parsed.add(rule);
        } on Object {
          // Skip malformed entries rather than discarding valid rules.
        }
      }
      return List<ShellWindowRuleEntry>.unmodifiable(parsed);
    } on Object {
      return const <ShellWindowRuleEntry>[];
    }
  }

  void reload() {
    _cached = _loadFromDisk();
    _notify();
  }

  bool save(List<ShellWindowRuleEntry> next) {
    _cached = List<ShellWindowRuleEntry>.unmodifiable(next);
    final target = file;
    var ok = false;
    if (target != null) {
      try {
        target.parent.createSync(recursive: true);
        final payload = const JsonEncoder.withIndent('  ').convert(
          <String, Object?>{
            'version': 1,
            'rules': <Map<String, Object?>>[for (final r in next) r.toJson()],
          },
        );
        final tmp = File('${target.path}.$pid.tmp');
        tmp.writeAsStringSync('$payload\n', flush: true);
        tmp.renameSync(target.path);
        ok = true;
      } on Object {
        ok = false;
      }
    }
    _notify();
    return ok;
  }
}

final ShellWindowRulesStore shellWindowRulesStore = ShellWindowRulesStore();
