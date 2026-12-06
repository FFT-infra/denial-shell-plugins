/// Pure-Dart schema, blueprint catalog, expression evaluator, and registry
/// for composable declarative modules shared across Top Bar, Dock,
/// Control Centre, and Widgets.
///
/// Kept free of Flutter imports so serialization, tree editing, template
/// evaluation, and persistence can be tested directly under `dart`.
library;

import 'dart:convert';

import 'package:denial_services/shell_action_envelope.dart';

import 'kit_tiles.dart' show KitTileSize;
import 'kit_widgets.dart' show KitWidgetSize;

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

/// Composable UI node primitive inside a declarative module tree.
enum KitModNodeKind {
  row('Row', '横排'),
  column('Column', '竖排'),
  stack('Stack', '层叠'),
  grid('Grid', '网格'),
  card('Card', '卡片'),
  spacer('Spacer', '留白'),
  divider('Divider', '分割线'),
  text('Text', '文字'),
  icon('Icon', '图标'),
  image('Image', '图片'),
  ring('Ring Gauge', '环形进度'),
  bar('Progress Bar', '进度条'),
  chart('Sparkline', '迷你图表'),
  list('List', '动态列表'),
  button('Button', '按钮'),
  toggle('Toggle', '开关'),
  slider('Slider', '滑块'),
  popover('Popover', '弹出卡片'),
  expandable('Expandable / Subpage', '可展开子页'),
  tabs('Tabs', '标签页'),
  input('Input', '输入框'),
  atom('Native Component', '原生系统组件');

  const KitModNodeKind(this.label, this.zhLabel);
  final String label;
  final String zhLabel;

  bool get isContainer => switch (this) {
    KitModNodeKind.row ||
    KitModNodeKind.column ||
    KitModNodeKind.stack ||
    KitModNodeKind.grid ||
    KitModNodeKind.card ||
    KitModNodeKind.popover ||
    KitModNodeKind.expandable ||
    KitModNodeKind.tabs => true,
    _ => false,
  };

  static KitModNodeKind parse(Object? raw) {
    if (raw is String) {
      for (final item in values) {
        if (item.name == raw) return item;
      }
    }
    return KitModNodeKind.column;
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

/// Named interaction action attached to a [KitModNode].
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
    // v1 ShellActionEnvelope format: { "id": "domain.verb", "params": {...}, "target": {...} }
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

/// Immutable recursive UI component tree node for a declarative module.
class KitModNode {
  const KitModNode({
    required this.id,
    required this.kind,
    this.keyExpr = '',
    this.text = '',
    this.icon = '',
    this.imageUrl = '',
    this.valueExpr = '',
    this.maxValue = 100,
    this.seriesExpr = '',
    this.fontSize,
    this.fontWeight = 'normal',
    this.colorRole = 'primary',
    this.customColorRgb,
    this.bgRole = 'none',
    this.customBgRgb,
    this.glassProfile = '',
    this.radius,
    this.padding = 0,
    this.gap = 6,
    this.width,
    this.height,
    this.flex = 0,
    this.align = 'start',
    this.columns = 2,
    this.visibleWhen = '',
    this.onTap,
    this.onSecondaryTap,
    this.onMiddleTap,
    this.onDoubleTap,
    this.onLongPress,
    this.onChanged,
    this.onScrollUp,
    this.onScrollDown,
    this.atomId = '',
    this.atomOptions = const <String, Object?>{},
    this.children = const <KitModNode>[],
    this.popoverContent,
    this.itemTemplate,
  });

  final String id;
  final KitModNodeKind kind;
  final String keyExpr;
  final String text;
  final String icon;
  final String imageUrl;
  final String valueExpr;
  final double maxValue;
  final String seriesExpr;
  final double? fontSize;
  final String fontWeight;
  final String colorRole;
  final int? customColorRgb;
  final String bgRole;
  final int? customBgRgb;

  /// Optional glass surface profile for [KitModNodeKind.card] nodes:
  /// `''` / `'auto'` (follow look), `'flat'` (flat frosted glass),
  /// `'convex'` (3D convex crystal pillow glass), or `'solid'` (opaque).
  final String glassProfile;
  final double? radius;
  final double padding;
  final double gap;
  final double? width;
  final double? height;
  final int flex;
  final String align;
  final int columns;
  final String visibleWhen;
  final KitModAction? onTap;
  final KitModAction? onSecondaryTap;
  final KitModAction? onMiddleTap;
  final KitModAction? onDoubleTap;
  final KitModAction? onLongPress;
  final KitModAction? onChanged;
  final KitModAction? onScrollUp;
  final KitModAction? onScrollDown;
  final String atomId;
  final Map<String, Object?> atomOptions;
  final List<KitModNode> children;
  final KitModNode? popoverContent;
  final KitModNode? itemTemplate;

  KitModNode copyWith({
    String? id,
    KitModNodeKind? kind,
    String? keyExpr,
    String? text,
    String? icon,
    String? imageUrl,
    String? valueExpr,
    double? maxValue,
    String? seriesExpr,
    double? fontSize,
    bool clearFontSize = false,
    String? fontWeight,
    String? colorRole,
    int? customColorRgb,
    bool clearCustomColor = false,
    String? bgRole,
    int? customBgRgb,
    bool clearCustomBg = false,
    String? glassProfile,
    double? radius,
    bool clearRadius = false,
    double? padding,
    double? gap,
    double? width,
    bool clearWidth = false,
    double? height,
    bool clearHeight = false,
    int? flex,
    String? align,
    int? columns,
    String? visibleWhen,
    KitModAction? onTap,
    bool clearOnTap = false,
    KitModAction? onSecondaryTap,
    bool clearOnSecondaryTap = false,
    KitModAction? onMiddleTap,
    bool clearOnMiddleTap = false,
    KitModAction? onDoubleTap,
    bool clearOnDoubleTap = false,
    KitModAction? onLongPress,
    bool clearOnLongPress = false,
    KitModAction? onChanged,
    bool clearOnChanged = false,
    KitModAction? onScrollUp,
    bool clearOnScrollUp = false,
    KitModAction? onScrollDown,
    bool clearOnScrollDown = false,
    String? atomId,
    Map<String, Object?>? atomOptions,
    List<KitModNode>? children,
    KitModNode? popoverContent,
    bool clearPopover = false,
    KitModNode? itemTemplate,
    bool clearItemTemplate = false,
  }) => KitModNode(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    keyExpr: keyExpr ?? this.keyExpr,
    text: text ?? this.text,
    icon: icon ?? this.icon,
    imageUrl: imageUrl ?? this.imageUrl,
    valueExpr: valueExpr ?? this.valueExpr,
    maxValue: maxValue ?? this.maxValue,
    seriesExpr: seriesExpr ?? this.seriesExpr,
    fontSize: clearFontSize ? null : (fontSize ?? this.fontSize),
    fontWeight: fontWeight ?? this.fontWeight,
    colorRole: colorRole ?? this.colorRole,
    customColorRgb: clearCustomColor
        ? null
        : (customColorRgb ?? this.customColorRgb),
    bgRole: bgRole ?? this.bgRole,
    customBgRgb: clearCustomBg ? null : (customBgRgb ?? this.customBgRgb),
    glassProfile: glassProfile ?? this.glassProfile,
    radius: clearRadius ? null : (radius ?? this.radius),
    padding: padding ?? this.padding,
    gap: gap ?? this.gap,
    width: clearWidth ? null : (width ?? this.width),
    height: clearHeight ? null : (height ?? this.height),
    flex: flex ?? this.flex,
    align: align ?? this.align,
    columns: columns ?? this.columns,
    visibleWhen: visibleWhen ?? this.visibleWhen,
    onTap: clearOnTap ? null : (onTap ?? this.onTap),
    onSecondaryTap: clearOnSecondaryTap
        ? null
        : (onSecondaryTap ?? this.onSecondaryTap),
    onMiddleTap: clearOnMiddleTap ? null : (onMiddleTap ?? this.onMiddleTap),
    onDoubleTap: clearOnDoubleTap ? null : (onDoubleTap ?? this.onDoubleTap),
    onLongPress: clearOnLongPress ? null : (onLongPress ?? this.onLongPress),
    onChanged: clearOnChanged ? null : (onChanged ?? this.onChanged),
    onScrollUp: clearOnScrollUp ? null : (onScrollUp ?? this.onScrollUp),
    onScrollDown:
        clearOnScrollDown ? null : (onScrollDown ?? this.onScrollDown),
    atomId: atomId ?? this.atomId,
    atomOptions: atomOptions ?? this.atomOptions,
    children: children ?? this.children,
    popoverContent: clearPopover
        ? null
        : (popoverContent ?? this.popoverContent),
    itemTemplate: clearItemTemplate
        ? null
        : (itemTemplate ?? this.itemTemplate),
  );

  /// Finds the node with [targetId] in this subtree, or returns null.
  KitModNode? findById(String targetId) {
    if (id == targetId) return this;
    for (final child in children) {
      final hit = child.findById(targetId);
      if (hit != null) return hit;
    }
    if (popoverContent != null) {
      final hit = popoverContent!.findById(targetId);
      if (hit != null) return hit;
    }
    if (itemTemplate != null) {
      final hit = itemTemplate!.findById(targetId);
      if (hit != null) return hit;
    }
    return null;
  }

  /// Returns a new tree with the node matching [targetId] transformed by [fn].
  KitModNode replaceById(String targetId, KitModNode Function(KitModNode) fn) {
    if (id == targetId) return fn(this);
    var changed = false;
    final nextChildren = <KitModNode>[
      for (final child in children)
        () {
          final updated = child.replaceById(targetId, fn);
          if (!identical(updated, child)) changed = true;
          return updated;
        }(),
    ];
    final nextPop = popoverContent?.replaceById(targetId, fn);
    if (!identical(nextPop, popoverContent)) changed = true;
    final nextTpl = itemTemplate?.replaceById(targetId, fn);
    if (!identical(nextTpl, itemTemplate)) changed = true;
    if (!changed) return this;
    return copyWith(
      children: List<KitModNode>.unmodifiable(nextChildren),
      popoverContent: nextPop,
      itemTemplate: nextTpl,
    );
  }

  /// Inserts [childNode] inside the container node matching [parentId].
  KitModNode insertChild(String parentId, KitModNode childNode) =>
      replaceById(parentId, (parent) {
        if (parent.kind == KitModNodeKind.popover &&
            parent.popoverContent == null) {
          return parent.copyWith(popoverContent: childNode);
        }
        return parent.copyWith(
          children: List<KitModNode>.unmodifiable(<KitModNode>[
            ...parent.children,
            childNode,
          ]),
        );
      });

  /// Removes the descendant node matching [targetId] (root itself cannot be removed).
  KitModNode removeById(String targetId) {
    if (id == targetId) return this;
    final filtered = <KitModNode>[];
    var changed = false;
    for (final child in children) {
      if (child.id == targetId) {
        changed = true;
        continue;
      }
      final updated = child.removeById(targetId);
      if (!identical(updated, child)) changed = true;
      filtered.add(updated);
    }
    KitModNode? nextPop = popoverContent;
    if (nextPop?.id == targetId) {
      nextPop = null;
      changed = true;
    } else if (nextPop != null) {
      final updatedPop = nextPop.removeById(targetId);
      if (!identical(updatedPop, nextPop)) {
        nextPop = updatedPop;
        changed = true;
      }
    }
    if (!changed) return this;
    return copyWith(
      children: List<KitModNode>.unmodifiable(filtered),
      popoverContent: nextPop,
      clearPopover: nextPop == null,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'kind': kind.name,
    if (keyExpr.isNotEmpty) 'keyExpr': keyExpr,
    if (text.isNotEmpty) 'text': text,
    if (icon.isNotEmpty) 'icon': icon,
    if (imageUrl.isNotEmpty) 'imageUrl': imageUrl,
    if (valueExpr.isNotEmpty) 'valueExpr': valueExpr,
    if (maxValue != 100) 'maxValue': maxValue,
    if (seriesExpr.isNotEmpty) 'seriesExpr': seriesExpr,
    if (fontSize != null) 'fontSize': fontSize,
    if (fontWeight != 'normal') 'fontWeight': fontWeight,
    if (colorRole != 'primary') 'colorRole': colorRole,
    if (customColorRgb != null) 'customColorRgb': customColorRgb,
    if (bgRole != 'none') 'bgRole': bgRole,
    if (customBgRgb != null) 'customBgRgb': customBgRgb,
    if (glassProfile.isNotEmpty) 'glassProfile': glassProfile,
    if (radius != null) 'radius': radius,
    if (padding != 0) 'padding': padding,
    if (gap != 6) 'gap': gap,
    if (width != null) 'width': width,
    if (height != null) 'height': height,
    if (flex != 0) 'flex': flex,
    if (align != 'start') 'align': align,
    if (columns != 2) 'columns': columns,
    if (visibleWhen.isNotEmpty) 'visibleWhen': visibleWhen,
    if (onTap != null && onTap!.isActive) 'onTap': onTap!.toJson(),
    if (onSecondaryTap != null && onSecondaryTap!.isActive)
      'onSecondaryTap': onSecondaryTap!.toJson(),
    if (onMiddleTap != null && onMiddleTap!.isActive)
      'onMiddleTap': onMiddleTap!.toJson(),
    if (onDoubleTap != null && onDoubleTap!.isActive)
      'onDoubleTap': onDoubleTap!.toJson(),
    if (onLongPress != null && onLongPress!.isActive)
      'onLongPress': onLongPress!.toJson(),
    if (onChanged != null && onChanged!.isActive)
      'onChanged': onChanged!.toJson(),
    if (onScrollUp != null && onScrollUp!.isActive)
      'onScrollUp': onScrollUp!.toJson(),
    if (onScrollDown != null && onScrollDown!.isActive)
      'onScrollDown': onScrollDown!.toJson(),
    if (atomId.isNotEmpty) 'atomId': atomId,
    if (atomOptions.isNotEmpty) 'atomOptions': atomOptions,
    if (children.isNotEmpty)
      'children': <Map<String, Object?>>[
        for (final child in children) child.toJson(),
      ],
    if (popoverContent != null) 'popoverContent': popoverContent!.toJson(),
    if (itemTemplate != null) 'itemTemplate': itemTemplate!.toJson(),
  };

  static KitModNode fromJson(
    Object? raw, {
    int depth = 0,
    String fallbackId = 'node',
  }) {
    if (raw is! Map || depth > 16) {
      return KitModNode(id: fallbackId, kind: KitModNodeKind.column);
    }
    double? numOpt(Object? v) =>
        v is num && v.isFinite ? v.toDouble() : null;
    int? rgbOpt(Object? v) =>
        v is num && v.isFinite ? v.toInt() & 0x00ffffff : null;
    final rawId = raw['id'];
    final resolvedId = rawId is String && rawId.trim().isNotEmpty
        ? rawId.trim()
        : fallbackId;
    final rawChildren = raw['children'];
    final children = <KitModNode>[];
    if (rawChildren is List) {
      var idx = 0;
      for (final entry in rawChildren.take(48)) {
        children.add(
          fromJson(
            entry,
            depth: depth + 1,
            fallbackId: '${resolvedId}_$idx',
          ),
        );
        idx++;
      }
    }
    return KitModNode(
      id: resolvedId,
      kind: KitModNodeKind.parse(raw['kind']),
      keyExpr: raw['keyExpr'] is String ? raw['keyExpr'] as String : '',
      text: raw['text'] is String ? raw['text'] as String : '',
      icon: raw['icon'] is String ? raw['icon'] as String : '',
      imageUrl: raw['imageUrl'] is String ? raw['imageUrl'] as String : '',
      valueExpr: raw['valueExpr'] is String ? raw['valueExpr'] as String : '',
      maxValue: numOpt(raw['maxValue']) ?? 100,
      seriesExpr:
          raw['seriesExpr'] is String ? raw['seriesExpr'] as String : '',
      fontSize: numOpt(raw['fontSize']),
      fontWeight: raw['fontWeight'] is String
          ? raw['fontWeight'] as String
          : 'normal',
      colorRole:
          raw['colorRole'] is String ? raw['colorRole'] as String : 'primary',
      customColorRgb: rgbOpt(raw['customColorRgb']),
      bgRole: raw['bgRole'] is String ? raw['bgRole'] as String : 'none',
      customBgRgb: rgbOpt(raw['customBgRgb']),
      glassProfile: raw['glassProfile'] is String
          ? raw['glassProfile'] as String
          : '',
      radius: numOpt(raw['radius']),
      padding: numOpt(raw['padding']) ?? 0,
      gap: numOpt(raw['gap']) ?? 6,
      width: numOpt(raw['width']),
      height: numOpt(raw['height']),
      flex: raw['flex'] is num && (raw['flex'] as num).isFinite
          ? (raw['flex'] as num).round().clamp(0, 12)
          : 0,
      align: raw['align'] is String ? raw['align'] as String : 'start',
      columns: raw['columns'] is num && (raw['columns'] as num).isFinite
          ? (raw['columns'] as num).round().clamp(1, 6)
          : 2,
      visibleWhen:
          raw['visibleWhen'] is String ? raw['visibleWhen'] as String : '',
      onTap: KitModAction.fromJson(raw['onTap']),
      onSecondaryTap: KitModAction.fromJson(raw['onSecondaryTap']),
      onMiddleTap: KitModAction.fromJson(raw['onMiddleTap']),
      onDoubleTap: KitModAction.fromJson(raw['onDoubleTap']),
      onLongPress: KitModAction.fromJson(raw['onLongPress']),
      onChanged: KitModAction.fromJson(raw['onChanged']),
      onScrollUp: KitModAction.fromJson(raw['onScrollUp']),
      onScrollDown: KitModAction.fromJson(raw['onScrollDown']),
      atomId: raw['atomId'] is String ? raw['atomId'] as String : '',
      atomOptions: raw['atomOptions'] is Map
          ? Map<String, Object?>.unmodifiable(<String, Object?>{
              for (final e in (raw['atomOptions'] as Map).entries)
                if (e.key is String) e.key as String: e.value,
            })
          : const <String, Object?>{},
      children: List<KitModNode>.unmodifiable(children),
      popoverContent: raw['popoverContent'] is Map
          ? fromJson(
              raw['popoverContent'],
              depth: depth + 1,
              fallbackId: '${resolvedId}_popover',
            )
          : null,
      itemTemplate: raw['itemTemplate'] is Map
          ? fromJson(
              raw['itemTemplate'],
              depth: depth + 1,
              fallbackId: '${resolvedId}_item',
            )
          : null,
    );
  }
}

/// Complete declarative module specification reusable across Top Bar, Dock,
/// Control Centre, and Widgets.
class KitModSpec {
  const KitModSpec({
    required this.id,
    required this.name,
    this.description = '',
    this.icon = 'square.grid.2x2',
    this.category = 'Custom',
    this.hosts = const <KitModHost>{KitModHost.widget},
    this.tileSize = KitTileSize.s2x1,
    this.widgetSize = KitWidgetSize.medium,
    this.dataSources = const <KitModDataSource>[],
    this.initialState = const <String, Object?>{},
    required this.root,
    this.variants = const <KitModHost, KitModNode>{},
  });

  final String id;
  final String name;
  final String description;
  final String icon;
  final String category;
  final Set<KitModHost> hosts;
  final KitTileSize tileSize;
  final KitWidgetSize widgetSize;
  final List<KitModDataSource> dataSources;
  final Map<String, Object?> initialState;
  final KitModNode root;
  final Map<KitModHost, KitModNode> variants;

  /// Resolves the UI tree for [host], falling back to [root] when no
  /// host-specific variant is defined (adaptive surface widgets).
  KitModNode rootFor(KitModHost host) => variants[host] ?? root;

  /// Returns a copy with an independent layout tree for [host], or restores
  /// sharing [root] when [node] is `null`.
  KitModSpec withVariant(KitModHost host, KitModNode? node) {
    final next = Map<KitModHost, KitModNode>.of(variants);
    if (node == null) {
      next.remove(host);
    } else {
      next[host] = node;
    }
    return copyWith(variants: Map<KitModHost, KitModNode>.unmodifiable(next));
  }

  KitModSpec copyWith({
    String? id,
    String? name,
    String? description,
    String? icon,
    String? category,
    Set<KitModHost>? hosts,
    KitTileSize? tileSize,
    KitWidgetSize? widgetSize,
    List<KitModDataSource>? dataSources,
    Map<String, Object?>? initialState,
    KitModNode? root,
    Map<KitModHost, KitModNode>? variants,
  }) => KitModSpec(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    icon: icon ?? this.icon,
    category: category ?? this.category,
    hosts: hosts ?? this.hosts,
    tileSize: tileSize ?? this.tileSize,
    widgetSize: widgetSize ?? this.widgetSize,
    dataSources: dataSources ?? this.dataSources,
    initialState: initialState ?? this.initialState,
    root: root ?? this.root,
    variants: variants ?? this.variants,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'schema': 1,
    'id': id,
    'name': name,
    if (description.isNotEmpty) 'description': description,
    if (icon != 'square.grid.2x2') 'icon': icon,
    if (category != 'Custom') 'category': category,
    'hosts': <String>[for (final h in hosts) h.name],
    'tileSize': tileSize.code,
    'widgetSize': widgetSize.code,
    if (dataSources.isNotEmpty)
      'dataSources': <Map<String, Object?>>[
        for (final s in dataSources) s.toJson(),
      ],
    if (initialState.isNotEmpty) 'initialState': initialState,
    'root': root.toJson(),
    if (variants.isNotEmpty)
      'variants': <String, Object?>{
        for (final entry in variants.entries) entry.key.name: entry.value.toJson(),
      },
  };

  String exportJsonString() =>
      const JsonEncoder.withIndent('  ').convert(toJson());

  static KitModSpec? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final rawId = raw['id'];
    final rawName = raw['name'];
    if (rawId is! String || rawId.trim().isEmpty) return null;
    if (rawName is! String || rawName.trim().isEmpty) return null;
    final hostsRaw = raw['hosts'];
    final hosts = <KitModHost>{};
    if (hostsRaw is List) {
      for (final h in hostsRaw) {
        final parsed = KitModHost.tryParse(h);
        if (parsed != null) hosts.add(parsed);
      }
    }
    if (hosts.isEmpty) hosts.add(KitModHost.widget);

    final dsRaw = raw['dataSources'];
    final sources = <KitModDataSource>[
      if (dsRaw is List)
        for (final entry in dsRaw) ?KitModDataSource.fromJson(entry),
    ];

    final initRaw = raw['initialState'];
    final initState = initRaw is Map
        ? <String, Object?>{
            for (final e in initRaw.entries)
              if (e.key is String) e.key as String: e.value,
          }
        : const <String, Object?>{};

    final varsRaw = raw['variants'];
    final variants = <KitModHost, KitModNode>{};
    if (varsRaw is Map) {
      for (final e in varsRaw.entries) {
        final host = KitModHost.tryParse(e.key);
        if (host != null && e.value is Map) {
          variants[host] = KitModNode.fromJson(e.value);
        }
      }
    }

    return KitModSpec(
      id: rawId.trim(),
      name: rawName.trim(),
      description:
          raw['description'] is String ? raw['description'] as String : '',
      icon: raw['icon'] is String && (raw['icon'] as String).isNotEmpty
          ? raw['icon'] as String
          : 'square.grid.2x2',
      category:
          raw['category'] is String && (raw['category'] as String).isNotEmpty
          ? raw['category'] as String
          : 'Custom',
      hosts: Set<KitModHost>.unmodifiable(hosts),
      tileSize: KitTileSize.tryParse(raw['tileSize']) ?? KitTileSize.s2x1,
      widgetSize: KitWidgetSize.tryParse(raw['widgetSize']) ?? KitWidgetSize.medium,
      dataSources: List<KitModDataSource>.unmodifiable(sources),
      initialState: Map<String, Object?>.unmodifiable(initState),
      root: KitModNode.fromJson(raw['root']),
      variants: Map<KitModHost, KitModNode>.unmodifiable(variants),
    );
  }

  static ({KitModSpec? spec, String? error}) importJsonString(String text) {
    try {
      final decoded = jsonDecode(text);
      final parsed = fromJson(decoded);
      if (parsed == null) {
        return (spec: null, error: 'Missing required "id" or "name" field.');
      }
      return (spec: parsed, error: null);
    } on FormatException catch (e) {
      return (spec: null, error: 'Invalid JSON: ${e.message}');
    }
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

