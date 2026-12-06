/// Pure-Dart primitive enums, actions, data sources, and atom option metadata
/// for declarative shell modules.
///
/// Kept free of Flutter imports so serialization and validation run directly
/// under `dart test`.
library;

import 'dart:convert';

import 'package:denial_services/shell_action_envelope.dart';

/// Target shell surface where a declarative module can be placed.
enum KitModHost {
  bar('Top Bar', '顶栏'),
  dock('Dock', '程序坞'),
  controlCenter('Control Centre', '控制中心'),
  widget('Widget', '小组件'),
  island('Dynamic Island', '灵动岛'),
  drawer('Side Drawer', '侧边抽屉');

  const KitModHost(this.label, this.zhLabel);
  final String label;
  final String zhLabel;

  static KitModHost? tryParse(Object? raw) {
    if (raw is! String) return null;
    for (final h in values) {
      if (h.name == raw) return h;
    }
    return null;
  }
}

/// Live data source kind for a declarative module.
enum KitModDataSourceKind {
  builtin('System Telemetry', '系统实时数据'),
  shell('Shell Command / Waybar JSON', 'Shell 命令 / Waybar 脚本'),
  http('HTTP JSON API', 'HTTP JSON 接口'),
  localState('Module Local State', '模块本地持久状态');

  const KitModDataSourceKind(this.label, this.zhLabel);
  final String label;
  final String zhLabel;

  static KitModDataSourceKind parse(Object? raw) {
    if (raw is String) {
      for (final item in values) {
        if (item.name == raw) return item;
      }
    }
    return KitModDataSourceKind.builtin;
  }
}

/// Interaction action bound to tap, secondary tap, or control change.
enum KitModActionKind {
  none('None', '无动作'),
  shellCommand('Run Shell Command', '运行 Shell 命令'),
  openUrl('Open URL', '打开网址'),
  shellAction('Trigger Shell Action', '触发外壳内置操作'),
  toggleState('Toggle Local State', '切换本地开关状态'),
  incrementState('Increment Local Counter', '增减本地计数'),
  setStateValue('Set Local Value', '写入本地状态值'),
  openPopover('Open Popover Card', '打开弹出卡片');

  const KitModActionKind(this.label, this.zhLabel);
  final String label;
  final String zhLabel;

  static KitModActionKind parse(Object? raw) {
    if (raw is String) {
      for (final item in values) {
        if (item.name == raw) return item;
      }
    }
    return KitModActionKind.none;
  }
}

/// Parsed output from a shell command data source (plain text or Waybar JSON).
class KitShellOutput {
  const KitShellOutput({
    this.text = '',
    this.tooltip = '',
    this.cssClass = '',
    this.percentage,
  });

  final String text;
  final String tooltip;
  final String cssClass;
  final int? percentage;
}

/// Parses raw stdout from a shell command data source in either `plain` or
/// `waybarJson` format (auto-detecting JSON objects when [format] is empty).
KitShellOutput parseKitShellOutput(String raw, String format) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return const KitShellOutput();
  final tryJson =
      format == 'waybarJson' ||
      format == 'json' ||
      (format != 'plain' && trimmed.startsWith('{'));
  if (tryJson) {
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) {
        final text = decoded['text']?.toString().trim() ?? '';
        final tooltip = decoded['tooltip']?.toString().trim() ?? '';
        final clsRaw = decoded['class'];
        final cssClass = clsRaw is List
            ? clsRaw.map((e) => e.toString()).join(' ')
            : (clsRaw?.toString().trim() ?? '');
        final pctRaw = decoded['percentage'];
        final pct = pctRaw is num && pctRaw.isFinite
            ? pctRaw.round().clamp(0, 100)
            : null;
        return KitShellOutput(
          text: text,
          tooltip: tooltip,
          cssClass: cssClass,
          percentage: pct,
        );
      }
    } on FormatException {
      // Fall through to plain-text first-line extraction.
    }
  }
  final lines = trimmed
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();
  return KitShellOutput(
    text: lines.isEmpty ? '' : lines.first,
    tooltip: lines.length > 1 ? lines.skip(1).join('\n') : '',
  );
}

/// Named interaction action attached to a declarative node.
///
/// Supports both v1 pure-JSON [ShellActionEnvelope] (`{id, params?, target?}`)
/// and legacy `{kind, target, arg, key, delta}` format for zero-breakage
/// round-trip compatibility.
class KitModAction {
  const KitModAction({
    this.kind = KitModActionKind.none,
    this.target = '',
    this.arg = '',
    this.key = 'active',
    this.delta = 1,
    this.envelope,
  });

  /// Constructs a v1 envelope-backed declarative action.
  const KitModAction.fromEnvelope(ShellActionEnvelope this.envelope)
    : kind = KitModActionKind.shellAction,
      target = '',
      arg = '',
      key = 'active',
      delta = 1;

  final KitModActionKind kind;
  final String target;
  final String arg;
  final String key;
  final num delta;
  final ShellActionEnvelope? envelope;

  /// Whether this action is configured to do anything when triggered.
  bool get isActive =>
      envelope != null ? !envelope!.isEmpty : kind != KitModActionKind.none;

  /// Converts this action into a canonical [ShellActionEnvelope], returning
  /// `null` for `none` or `openPopover` (which is handled inline by the
  /// renderer's popover anchor).
  ShellActionEnvelope? toEnvelope({
    String? resolvedTarget,
    String? resolvedArg,
    Object? newValue,
  }) {
    if (envelope != null) {
      if (envelope!.isEmpty) return null;
      if (newValue == null || envelope!.params.containsKey('value')) {
        return envelope;
      }
      return envelope!.copyWith(
        params: Map<String, Object?>.unmodifiable(<String, Object?>{
          ...envelope!.params,
          'value': newValue,
        }),
      );
    }
    final t = (resolvedTarget ?? target).trim();
    final a = (resolvedArg ?? arg).trim();
    return switch (kind) {
      KitModActionKind.none || KitModActionKind.openPopover => null,
      KitModActionKind.toggleState => ShellActionEnvelope(
        id: 'state.toggle',
        params: <String, Object?>{'key': key},
      ),
      KitModActionKind.incrementState => ShellActionEnvelope(
        id: 'state.increment',
        params: <String, Object?>{'key': key, 'delta': delta},
      ),
      KitModActionKind.setStateValue => ShellActionEnvelope(
        id: 'state.set',
        params: <String, Object?>{
          'key': key,
          'value': newValue ?? (t.isNotEmpty ? t : a),
        },
      ),
      KitModActionKind.shellCommand => t.isEmpty
          ? null
          : ShellActionEnvelope(
              id: 'system.exec',
              params: <String, Object?>{'command': t},
            ),
      KitModActionKind.openUrl => t.isEmpty
          ? null
          : ShellActionEnvelope(
              id: 'system.open_url',
              params: <String, Object?>{'url': t},
            ),
      KitModActionKind.shellAction => () {
        final actionId = t.isNotEmpty ? t : a;
        if (actionId.isEmpty) return null;
        final rawArg = a.isNotEmpty
            ? a
            : (newValue != null ? '$newValue' : '');
        final line = rawArg.isEmpty ? actionId : '$actionId $rawArg';
        return ShellActionEnvelope.parseIpcCommand(line) ??
            ShellActionEnvelope(id: actionId);
      }(),
    };
  }

  KitModAction copyWith({
    KitModActionKind? kind,
    String? target,
    String? arg,
    String? key,
    num? delta,
    ShellActionEnvelope? envelope,
    bool clearEnvelope = false,
  }) => KitModAction(
    kind: kind ?? this.kind,
    target: target ?? this.target,
    arg: arg ?? this.arg,
    key: key ?? this.key,
    delta: delta ?? this.delta,
    envelope: clearEnvelope ? null : (envelope ?? this.envelope),
  );

  Map<String, Object?> toJson() {
    if (envelope != null && !envelope!.isEmpty) {
      return envelope!.toJson();
    }
    return <String, Object?>{
      'kind': kind.name,
      if (target.isNotEmpty) 'target': target,
      if (arg.isNotEmpty) 'arg': arg,
      if (key != 'active') 'key': key,
      if (delta != 1) 'delta': delta,
    };
  }

  static KitModAction? fromJson(Object? raw) {
    if (raw is! Map) return null;
    if (raw['id'] is String &&
        (raw['id'] as String).trim().isNotEmpty &&
        raw['kind'] == null) {
      final env = ShellActionEnvelope.fromJson(raw);
      return env == null ? null : KitModAction.fromEnvelope(env);
    }
    final kind = KitModActionKind.parse(raw['kind']);
    if (kind == KitModActionKind.none) return null;
    final target = raw['target'] is String ? raw['target'] as String : '';
    final arg = raw['arg'] is String ? raw['arg'] as String : '';
    final key = raw['key'] is String && (raw['key'] as String).isNotEmpty
        ? raw['key'] as String
        : 'active';
    final d = raw['delta'];
    final delta = d is num && d.isFinite ? d : 1;
    return KitModAction(
      kind: kind,
      target: target,
      arg: arg,
      key: key,
      delta: delta,
    );
  }
}

/// Declarative data fetcher definition for external shell / HTTP data sources.
class KitModDataSource {
  const KitModDataSource({
    required this.id,
    required this.kind,
    this.key = '',
    this.command = '',
    this.url = '',
    this.jsonPath = '',
    this.intervalSeconds = 15,
    this.defaultValue = '',
    this.format = 'auto',
    this.mode = 'poll',
  });

  final String id;
  final KitModDataSourceKind kind;
  final String key;
  final String command;
  final String url;
  final String jsonPath;
  final int intervalSeconds;
  final String defaultValue;
  final String format;

  /// `'poll'` (interval timer) or `'listen'` (long-lived streaming line output
  /// for shell scripts, modeled after Ironbar/Eww `watch`/`deflisten`).
  final String mode;

  KitModDataSource copyWith({
    String? id,
    KitModDataSourceKind? kind,
    String? key,
    String? command,
    String? url,
    String? jsonPath,
    int? intervalSeconds,
    String? defaultValue,
    String? format,
    String? mode,
  }) => KitModDataSource(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    key: key ?? this.key,
    command: command ?? this.command,
    url: url ?? this.url,
    jsonPath: jsonPath ?? this.jsonPath,
    intervalSeconds: intervalSeconds ?? this.intervalSeconds,
    defaultValue: defaultValue ?? this.defaultValue,
    format: format ?? this.format,
    mode: mode ?? this.mode,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'kind': kind.name,
    if (key.isNotEmpty) 'key': key,
    if (command.isNotEmpty) 'command': command,
    if (url.isNotEmpty) 'url': url,
    if (jsonPath.isNotEmpty) 'jsonPath': jsonPath,
    if (intervalSeconds != 15) 'intervalSeconds': intervalSeconds,
    if (defaultValue.isNotEmpty) 'defaultValue': defaultValue,
    if (format != 'auto') 'format': format,
    if (mode != 'poll') 'mode': mode,
  };

  static KitModDataSource? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final rawId = raw['id'];
    final id = rawId is String && rawId.trim().isNotEmpty
        ? rawId.trim()
        : 'source';
    final kind = KitModDataSourceKind.parse(raw['kind']);
    final intervalRaw = raw['intervalSeconds'];
    final interval = intervalRaw is num && intervalRaw.isFinite
        ? intervalRaw.round().clamp(1, 3600)
        : 15;
    return KitModDataSource(
      id: id,
      kind: kind,
      key: raw['key'] is String ? raw['key'] as String : '',
      command: raw['command'] is String ? raw['command'] as String : '',
      url: raw['url'] is String ? raw['url'] as String : '',
      jsonPath: raw['jsonPath'] is String ? raw['jsonPath'] as String : '',
      intervalSeconds: interval,
      defaultValue:
          raw['defaultValue'] is String ? raw['defaultValue'] as String : '',
      format: raw['format'] is String && (raw['format'] as String).isNotEmpty
          ? raw['format'] as String
          : 'auto',
      mode: raw['mode'] == 'listen' ? 'listen' : 'poll',
    );
  }
}

/// Visual control type auto-rendered in Module Studio for a [KitModAtomOption].
enum KitModAtomOptionType { toggle, choice, number, text }

/// Discrete option choice for [KitModAtomOptionType.choice].
class KitModAtomChoice {
  const KitModAtomChoice({
    required this.value,
    required this.label,
    required this.zhLabel,
  });

  final String value;
  final String label;
  final String zhLabel;
}

/// Typed schema descriptor for one `atomOptions[key]` entry supported by a
/// registered native capability atom, enabling automatic form generation in
/// Module Studio without hand-editing JSON.
class KitModAtomOption {
  const KitModAtomOption({
    required this.key,
    required this.label,
    required this.zhLabel,
    required this.type,
    required this.defaultValue,
    this.note = '',
    this.zhNote = '',
    this.choices = const <KitModAtomChoice>[],
    this.min = 0,
    this.max = 100,
    this.step = 1,
  });

  final String key;
  final String label;
  final String zhLabel;
  final String note;
  final String zhNote;
  final KitModAtomOptionType type;
  final Object? defaultValue;
  final List<KitModAtomChoice> choices;
  final double min;
  final double max;
  final double step;
}
