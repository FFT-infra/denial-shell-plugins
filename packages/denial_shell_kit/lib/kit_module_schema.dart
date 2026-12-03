/// Pure-Dart schema, blueprint catalog, expression evaluator, and registry
/// for composable declarative modules shared across Top Bar, Dock,
/// Control Centre, and Widgets.
///
/// Kept free of Flutter imports so serialization, tree editing, template
/// evaluation, and persistence can be tested directly under `dart`.
library;

import 'dart:convert';

import 'kit_store.dart';
import 'kit_tiles.dart' show KitTileSize;
import 'kit_widgets.dart' show KitWidgetSize;

/// Target shell surface where a declarative module can be placed.
enum KitModHost {
  bar('Top Bar', '顶栏'),
  dock('Dock', '程序坞'),
  controlCenter('Control Centre', '控制中心'),
  widget('Widget', '小组件');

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
class KitModAction {
  const KitModAction({
    this.kind = KitModActionKind.none,
    this.target = '',
    this.arg = '',
    this.key = 'active',
    this.delta = 1,
  });

  final KitModActionKind kind;
  final String target;
  final String arg;
  final String key;
  final num delta;

  KitModAction copyWith({
    KitModActionKind? kind,
    String? target,
    String? arg,
    String? key,
    num? delta,
  }) => KitModAction(
    kind: kind ?? this.kind,
    target: target ?? this.target,
    arg: arg ?? this.arg,
    key: key ?? this.key,
    delta: delta ?? this.delta,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'kind': kind.name,
    if (target.isNotEmpty) 'target': target,
    if (arg.isNotEmpty) 'arg': arg,
    if (key != 'active') 'key': key,
    if (delta != 1) 'delta': delta,
  };

  static KitModAction? fromJson(Object? raw) {
    if (raw is! Map) return null;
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
    if (radius != null) 'radius': radius,
    if (padding != 0) 'padding': padding,
    if (gap != 6) 'gap': gap,
    if (width != null) 'width': width,
    if (height != null) 'height': height,
    if (flex != 0) 'flex': flex,
    if (align != 'start') 'align': align,
    if (columns != 2) 'columns': columns,
    if (visibleWhen.isNotEmpty) 'visibleWhen': visibleWhen,
    if (onTap != null && onTap!.kind != KitModActionKind.none)
      'onTap': onTap!.toJson(),
    if (onSecondaryTap != null && onSecondaryTap!.kind != KitModActionKind.none)
      'onSecondaryTap': onSecondaryTap!.toJson(),
    if (onChanged != null && onChanged!.kind != KitModActionKind.none)
      'onChanged': onChanged!.toJson(),
    if (onScrollUp != null && onScrollUp!.kind != KitModActionKind.none)
      'onScrollUp': onScrollUp!.toJson(),
    if (onScrollDown != null && onScrollDown!.kind != KitModActionKind.none)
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

  static KitModNode fromJson(Object? raw, {int depth = 0}) {
    if (raw is! Map || depth > 16) {
      return const KitModNode(id: 'root', kind: KitModNodeKind.column);
    }
    double? numOpt(Object? v) =>
        v is num && v.isFinite ? v.toDouble() : null;
    int? rgbOpt(Object? v) =>
        v is num && v.isFinite ? v.toInt() & 0x00ffffff : null;
    final rawChildren = raw['children'];
    final children = <KitModNode>[
      if (rawChildren is List)
        for (final entry in rawChildren.take(48))
          fromJson(entry, depth: depth + 1),
    ];
    final rawId = raw['id'];
    return KitModNode(
      id: rawId is String && rawId.trim().isNotEmpty ? rawId.trim() : 'node',
      kind: KitModNodeKind.parse(raw['kind']),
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
          ? fromJson(raw['popoverContent'], depth: depth + 1)
          : null,
      itemTemplate: raw['itemTemplate'] is Map
          ? fromJson(raw['itemTemplate'], depth: depth + 1)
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

/// Resolves a dotted binding path (e.g. `battery.percent` or `state.count`)
/// against [context].
Object? lookupKitModPath(String path, Map<String, Object?> context) {
  final parts = path.trim().split('.');
  Object? current = context;
  for (final part in parts) {
    if (part.isEmpty) continue;
    if (current is Map && current.containsKey(part)) {
      current = current[part];
    } else if (current is List) {
      final index = int.tryParse(part);
      if (index == null || index < 0 || index >= current.length) return null;
      current = current[index];
    } else {
      return null;
    }
  }
  return current;
}

final RegExp _templatePattern = RegExp(r'\{\{([^}]+)\}\}');

/// Interpolates `{{path}}` placeholders (with optional pipes such as
/// `| round`, `| upper`, `| lower`, `| trim`, `| default:<fallback>`) inside
/// [template] against [context].
String evalKitModTemplate(String template, Map<String, Object?> context) {
  if (!template.contains('{{')) return template;
  return template.replaceAllMapped(_templatePattern, (m) {
    final segments = m.group(1)!.split('|');
    Object? val = lookupKitModPath(segments.first.trim(), context);
    for (var i = 1; i < segments.length; i++) {
      final pipe = segments[i].trim();
      if (pipe == 'round') {
        final num? n = val is num ? val : num.tryParse('${val ?? ''}');
        if (n != null && n.isFinite) val = n.round();
      } else if (pipe == 'upper') {
        val = '${val ?? ''}'.toUpperCase();
      } else if (pipe == 'lower') {
        val = '${val ?? ''}'.toLowerCase();
      } else if (pipe == 'trim') {
        val = '${val ?? ''}'.trim();
      } else if (pipe.startsWith('default:')) {
        final textVal = val == null ? '' : '$val'.trim();
        if (textVal.isEmpty) val = pipe.substring('default:'.length);
      }
    }
    if (val == null) return '';
    if (val is double) {
      return val == val.roundToDouble()
          ? val.round().toString()
          : val.toStringAsFixed(1);
    }
    return val.toString();
  });
}

/// Evaluates [expr] (a literal number or `{{path}}` / dotted path) as a double.
double evalKitModNumber(String? expr, Map<String, Object?> context) {
  if (expr == null || expr.trim().isEmpty) return 0;
  final trimmed = expr.trim();
  final direct = double.tryParse(trimmed);
  if (direct != null) return direct;
  final interpolated = _templatePattern.hasMatch(trimmed)
      ? evalKitModTemplate(trimmed, context)
      : '${lookupKitModPath(trimmed, context) ?? ''}';
  final numMatch = RegExp(r'-?\d+(?:\.\d+)?').firstMatch(interpolated);
  return numMatch == null ? 0 : (double.tryParse(numMatch.group(0)!) ?? 0);
}

/// Evaluates a simple visibility / toggle boolean condition expression.
/// Supports negation `!path` and comparisons (`>=`, `<=`, `!=`, `==`, `>`, `<`).
bool evalKitModBool(String? expr, Map<String, Object?> context) {
  if (expr == null || expr.trim().isEmpty) return true;
  final raw = expr.trim();
  if (raw == 'true') return true;
  if (raw == 'false') return false;
  if (raw.startsWith('!')) {
    return !evalKitModBool(raw.substring(1), context);
  }
  final clean = raw.replaceAll('{{', '').replaceAll('}}', '').trim();
  for (final op in const <String>['>=', '<=', '!=', '==', '>', '<']) {
    final idx = clean.indexOf(op);
    if (idx <= 0) continue;
    final leftExpr = clean.substring(0, idx).trim();
    final rightRaw = clean.substring(idx + op.length).trim();
    final rightNum = double.tryParse(rightRaw);
    if (rightNum != null) {
      final leftNum = evalKitModNumber(leftExpr, context);
      return switch (op) {
        '>=' => leftNum >= rightNum,
        '<=' => leftNum <= rightNum,
        '>' => leftNum > rightNum,
        '<' => leftNum < rightNum,
        '!=' => leftNum != rightNum,
        _ => leftNum == rightNum,
      };
    }
    final leftStr = '${lookupKitModPath(leftExpr, context) ?? ''}'.trim();
    final unquoted = rightRaw.replaceAll('"', '').replaceAll("'", '');
    if (op == '==') return leftStr == unquoted;
    if (op == '!=') return leftStr != unquoted;
  }
  final val = lookupKitModPath(clean, context);
  if (val is bool) return val;
  if (val is num) return val != 0;
  if (val is String) {
    return val.isNotEmpty && val != 'false' && val != '0';
  }
  if (val is List) return val.isNotEmpty;
  return val != null;
}

/// Extracts a list of numeric series points for `chart` nodes or generic lists.
List<double> evalKitModSeries(String? expr, Map<String, Object?> context) {
  if (expr == null || expr.trim().isEmpty) return const <double>[];
  final clean = expr.trim().replaceAll('{{', '').replaceAll('}}', '').trim();
  final raw = lookupKitModPath(clean, context);
  if (raw is List) {
    return <double>[
      for (final item in raw)
        if (item is num && item.isFinite) item.toDouble(),
    ];
  }
  return const <double>[];
}

/// Evaluates an iterable list for `list` nodes.
List<Object?> evalKitModList(String? expr, Map<String, Object?> context) {
  if (expr == null || expr.trim().isEmpty) return const <Object?>[];
  final clean = expr.trim().replaceAll('{{', '').replaceAll('}}', '').trim();
  final raw = lookupKitModPath(clean, context);
  if (raw is List) return raw.cast<Object?>();
  return const <Object?>[];
}

/// Catalog of grouped point-and-click system telemetry bindings for the editor.
const List<({String group, String zhGroup, List<({String path, String label, String zhLabel, String sample})> items})>
kitModBuiltinBindings =
    <({String group, String zhGroup, List<({String path, String label, String zhLabel, String sample})> items})>[
      (
        group: 'Time & Date',
        zhGroup: '时间与日期',
        items: <({String path, String label, String zhLabel, String sample})>[
          (path: 'time.hhmm', label: 'Time (HH:MM)', zhLabel: '时间 (HH:MM)', sample: '16:20'),
          (path: 'time.weekday', label: 'Weekday', zhLabel: '星期', sample: 'Sunday'),
          (path: 'time.day', label: 'Day of Month', zhLabel: '日期数字', sample: '29'),
          (path: 'time.monthYear', label: 'Month & Year', zhLabel: '年月', sample: 'Nov 2026'),
        ],
      ),
      (
        group: 'Battery',
        zhGroup: '电池电量',
        items: <({String path, String label, String zhLabel, String sample})>[
          (path: 'battery.percent', label: 'Battery %', zhLabel: '电量百分比', sample: '82'),
          (path: 'battery.status', label: 'Battery Status', zhLabel: '充放电状态', sample: 'Charging'),
        ],
      ),
      (
        group: 'System Vitals',
        zhGroup: '系统监测',
        items: <({String path, String label, String zhLabel, String sample})>[
          (path: 'system.cpu', label: 'CPU %', zhLabel: 'CPU 占用', sample: '24'),
          (path: 'system.ram', label: 'Memory %', zhLabel: '内存占用', sample: '48'),
          (path: 'system.temp', label: 'Temperature °C', zhLabel: '温度 °C', sample: '46'),
          (path: 'system.netRx', label: 'Download Speed', zhLabel: '下行网速', sample: '2.4 MB/s'),
          (path: 'system.cpuHistory', label: 'CPU History Series', zhLabel: 'CPU 历史曲线', sample: '[18,22,29,24]'),
        ],
      ),
      (
        group: 'Audio & Display',
        zhGroup: '音量与亮度',
        items: <({String path, String label, String zhLabel, String sample})>[
          (path: 'audio.volume', label: 'Volume %', zhLabel: '音量百分比', sample: '65'),
          (path: 'display.brightness', label: 'Brightness %', zhLabel: '屏幕亮度百分比', sample: '70'),
        ],
      ),
      (
        group: 'Connectivity & Status',
        zhGroup: '网络与通知',
        items: <({String path, String label, String zhLabel, String sample})>[
          (path: 'wifi.ssid', label: 'Wi-Fi SSID', zhLabel: 'Wi-Fi 名称', sample: 'Home-5G'),
          (path: 'bluetooth.summary', label: 'Bluetooth Summary', zhLabel: '蓝牙连接概况', sample: '2 devices'),
          (path: 'notifications.unread', label: 'Unread Notifications', zhLabel: '未读通知数', sample: '3'),
          (path: 'notifications.dnd', label: 'Focus / DND Active', zhLabel: '专注模式状态', sample: 'false'),
          (path: 'workspaces.active', label: 'Active Workspace', zhLabel: '当前工作区', sample: '1'),
        ],
      ),
      (
        group: 'Media Player',
        zhGroup: '媒体播放',
        items: <({String path, String label, String zhLabel, String sample})>[
          (path: 'media.title', label: 'Track Title', zhLabel: '曲目标题', sample: 'Midnight City'),
          (path: 'media.artist', label: 'Artist', zhLabel: '歌手/艺术家', sample: 'M83'),
          (path: 'media.progress', label: 'Track Progress %', zhLabel: '播放进度 %', sample: '42'),
          (path: 'media.playing', label: 'Is Playing', zhLabel: '是否正在播放', sample: 'true'),
        ],
      ),
      (
        group: 'Custom Source & State',
        zhGroup: '外部源与本地状态',
        items: <({String path, String label, String zhLabel, String sample})>[
          (path: 'source.text', label: 'Command / HTTP Text', zhLabel: '命令或接口文本输出', sample: 'OK'),
          (path: 'source.percentage', label: 'Command / HTTP %', zhLabel: '命令或接口百分比', sample: '64'),
          (path: 'source.tooltip', label: 'Command Tooltip', zhLabel: '命令提示说明', sample: 'Up 3h'),
          (path: 'state.count', label: 'Local Counter (state.count)', zhLabel: '本地计数器', sample: '5'),
          (path: 'state.active', label: 'Local Switch (state.active)', zhLabel: '本地开关状态', sample: 'true'),
        ],
      ),
    ];

/// Realistic sample telemetry used both for Module Studio live preview when
/// "Mock Data" is turned on and for offline schema tests.
const Map<String, Object?> kitModSampleContext = <String, Object?>{
  'time': <String, Object?>{
    'hhmm': '16:20',
    'weekday': 'Sunday',
    'day': '29',
    'monthYear': 'Nov 2026',
  },
  'battery': <String, Object?>{'percent': 76, 'status': 'Discharging'},
  'system': <String, Object?>{
    'cpu': 28,
    'ram': 52,
    'temp': 44,
    'netRx': '1.8 MB/s',
    'cpuHistory': <double>[18, 25, 22, 34, 30, 26, 28, 36, 31, 28],
  },
  'audio': <String, Object?>{'volume': 64},
  'display': <String, Object?>{'brightness': 72},
  'wifi': <String, Object?>{'ssid': 'Studio-5G'},
  'bluetooth': <String, Object?>{'summary': 'AirPods Pro'},
  'notifications': <String, Object?>{'unread': 2, 'dnd': false},
  'workspaces': <String, Object?>{'active': 1},
  'media': <String, Object?>{
    'title': 'Midnight City',
    'artist': 'M83',
    'progress': 46,
    'playing': true,
  },
  'source': <String, Object?>{
    'text': '24 °C · Clear',
    'percentage': 68,
    'tooltip': 'Updated just now',
  },
  'state': <String, Object?>{'count': 3, 'active': true},
};

/// Ten complete, immediately usable & cloneable starter blueprints spanning
/// every host surface and widget/control family in the shell.
abstract final class KitModBlueprints {
  static const KitModSpec batteryRing = KitModSpec(
    id: 'blueprint.battery_ring',
    name: 'Battery Ring Card',
    description: 'High-contrast macOS-style battery ring and status card.',
    icon: 'battery.full',
    category: 'Essentials',
    hosts: <KitModHost>{KitModHost.widget, KitModHost.controlCenter},
    tileSize: KitTileSize.s1x1,
    widgetSize: KitWidgetSize.small,
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.card,
      bgRole: 'surface',
      padding: 12,
      radius: 18,
      gap: 6,
      children: <KitModNode>[
        KitModNode(
          id: 'ring',
          kind: KitModNodeKind.ring,
          valueExpr: '{{battery.percent}}',
          maxValue: 100,
          text: '{{battery.percent}}%',
          width: 64,
          height: 64,
          colorRole: 'accent',
        ),
        KitModNode(
          id: 'status',
          kind: KitModNodeKind.text,
          text: '{{battery.status}}',
          fontSize: 11.5,
          colorRole: 'secondary',
        ),
      ],
    ),
  );

  static const KitModSpec systemVitals = KitModSpec(
    id: 'blueprint.system_vitals',
    name: 'System Vitals',
    description: 'CPU & Memory progress bars paired with a live sparkline chart.',
    icon: 'cpu',
    category: 'System',
    hosts: <KitModHost>{KitModHost.widget, KitModHost.controlCenter},
    tileSize: KitTileSize.s2x2,
    widgetSize: KitWidgetSize.medium,
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.card,
      bgRole: 'dark',
      padding: 14,
      radius: 18,
      gap: 8,
      children: <KitModNode>[
        KitModNode(
          id: 'hdr',
          kind: KitModNodeKind.row,
          gap: 6,
          children: <KitModNode>[
            KitModNode(
              id: 'ic',
              kind: KitModNodeKind.icon,
              icon: 'cpu',
              fontSize: 15,
              colorRole: 'accent',
            ),
            KitModNode(
              id: 'title',
              kind: KitModNodeKind.text,
              text: 'CPU {{system.cpu}}% · RAM {{system.ram}}%',
              fontSize: 12.5,
              fontWeight: 'semibold',
              colorRole: 'primary',
            ),
          ],
        ),
        KitModNode(
          id: 'cpu_bar',
          kind: KitModNodeKind.bar,
          valueExpr: '{{system.cpu}}',
          maxValue: 100,
          height: 6,
          colorRole: 'accent',
        ),
        KitModNode(
          id: 'chart',
          kind: KitModNodeKind.chart,
          seriesExpr: '{{system.cpuHistory}}',
          height: 40,
          colorRole: 'accent',
        ),
      ],
    ),
  );

  static const KitModSpec mediaCard = KitModSpec(
    id: 'blueprint.media_card',
    name: 'Now Playing Card',
    description: 'Media track info, progress bar, and playback action buttons.',
    icon: 'play.fill',
    category: 'Media',
    hosts: <KitModHost>{KitModHost.widget, KitModHost.controlCenter},
    tileSize: KitTileSize.s2x2,
    widgetSize: KitWidgetSize.medium,
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.card,
      bgRole: 'glass',
      padding: 14,
      radius: 20,
      gap: 8,
      children: <KitModNode>[
        KitModNode(
          id: 'track',
          kind: KitModNodeKind.text,
          text: '{{media.title}}',
          fontSize: 14,
          fontWeight: 'semibold',
        ),
        KitModNode(
          id: 'artist',
          kind: KitModNodeKind.text,
          text: '{{media.artist}}',
          fontSize: 12,
          colorRole: 'secondary',
        ),
        KitModNode(
          id: 'prog',
          kind: KitModNodeKind.bar,
          valueExpr: '{{media.progress}}',
          maxValue: 100,
          height: 4,
          colorRole: 'primary',
        ),
        KitModNode(
          id: 'controls',
          kind: KitModNodeKind.row,
          gap: 12,
          children: <KitModNode>[
            KitModNode(
              id: 'prev',
              kind: KitModNodeKind.button,
              icon: 'backward',
              onTap: KitModAction(
                kind: KitModActionKind.shellAction,
                target: 'media.prev',
              ),
            ),
            KitModNode(
              id: 'play',
              kind: KitModNodeKind.button,
              icon: 'play.fill',
              bgRole: 'accent',
              colorRole: 'onAccent',
              onTap: KitModAction(
                kind: KitModActionKind.shellAction,
                target: 'media.play_pause',
              ),
            ),
            KitModNode(
              id: 'next',
              kind: KitModNodeKind.button,
              icon: 'forward',
              onTap: KitModAction(
                kind: KitModActionKind.shellAction,
                target: 'media.next',
              ),
            ),
          ],
        ),
      ],
    ),
  );

  static const KitModSpec clockCard = KitModSpec(
    id: 'blueprint.clock_card',
    name: 'Paper Calendar Card',
    description: 'Bright high-contrast date & clock widget card.',
    icon: 'calendar',
    category: 'Essentials',
    hosts: <KitModHost>{KitModHost.widget},
    widgetSize: KitWidgetSize.small,
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.card,
      bgRole: 'light',
      padding: 14,
      radius: 20,
      gap: 4,
      children: <KitModNode>[
        KitModNode(
          id: 'day',
          kind: KitModNodeKind.text,
          text: '{{time.day}}',
          fontSize: 34,
          fontWeight: 'bold',
        ),
        KitModNode(
          id: 'wk',
          kind: KitModNodeKind.text,
          text: '{{time.weekday}} · {{time.hhmm}}',
          fontSize: 12,
          colorRole: 'secondary',
        ),
      ],
    ),
  );

  static const KitModSpec ccToggle = KitModSpec(
    id: 'blueprint.cc_toggle',
    name: 'Focus Toggle Tile',
    description: 'Control Centre 2x1 capsule tile with local or shell toggle.',
    icon: 'moon',
    category: 'Controls',
    hosts: <KitModHost>{KitModHost.controlCenter},
    tileSize: KitTileSize.s2x1,
    initialState: <String, Object?>{'active': false},
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.card,
      bgRole: 'glass',
      padding: 12,
      radius: 18,
      onTap: KitModAction(
        kind: KitModActionKind.shellAction,
        target: 'system.dnd',
      ),
      children: <KitModNode>[
        KitModNode(
          id: 'row',
          kind: KitModNodeKind.row,
          gap: 10,
          children: <KitModNode>[
            KitModNode(
              id: 'ic',
              kind: KitModNodeKind.icon,
              icon: 'moon',
              fontSize: 18,
              colorRole: 'accent',
            ),
            KitModNode(
              id: 'col',
              kind: KitModNodeKind.column,
              gap: 2,
              children: <KitModNode>[
                KitModNode(
                  id: 'title',
                  kind: KitModNodeKind.text,
                  text: 'Focus Mode',
                  fontSize: 13,
                  fontWeight: 'semibold',
                ),
                KitModNode(
                  id: 'sub',
                  kind: KitModNodeKind.text,
                  text: 'Unread: {{notifications.unread}}',
                  fontSize: 11,
                  colorRole: 'secondary',
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  );

  static const KitModSpec ccSlider = KitModSpec(
    id: 'blueprint.cc_slider',
    name: 'Audio Slider Tile',
    description: 'Interactive 4x1 slider row displaying live percentage.',
    icon: 'speaker.wave.3.fill',
    category: 'Controls',
    hosts: <KitModHost>{KitModHost.controlCenter, KitModHost.widget},
    tileSize: KitTileSize.s4x1,
    widgetSize: KitWidgetSize.medium,
    initialState: <String, Object?>{'level': 65},
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.card,
      bgRole: 'glass',
      padding: 12,
      radius: 18,
      gap: 6,
      children: <KitModNode>[
        KitModNode(
          id: 'top',
          kind: KitModNodeKind.row,
          gap: 6,
          children: <KitModNode>[
            KitModNode(
              id: 'ic',
              kind: KitModNodeKind.icon,
              icon: 'speaker.wave.3.fill',
              fontSize: 15,
            ),
            KitModNode(
              id: 'lbl',
              kind: KitModNodeKind.text,
              text: 'Volume {{audio.volume}}%',
              fontSize: 12.5,
              fontWeight: 'medium',
            ),
          ],
        ),
        KitModNode(
          id: 'slider',
          kind: KitModNodeKind.slider,
          valueExpr: '{{audio.volume}}',
          maxValue: 100,
          onChanged: KitModAction(
            kind: KitModActionKind.shellAction,
            target: 'system.volume_set',
            arg: '{{value}}',
          ),
        ),
      ],
    ),
  );

  static const KitModSpec barCapsule = KitModSpec(
    id: 'blueprint.bar_capsule',
    name: 'Bar Live Pill',
    description: 'Compact Top Bar or Dock capsule showing CPU and network rate.',
    icon: 'cpu',
    category: 'Top Bar',
    hosts: <KitModHost>{KitModHost.bar, KitModHost.dock},
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.row,
      gap: 5,
      onTap: KitModAction(
        kind: KitModActionKind.shellAction,
        target: 'panel.control_center',
      ),
      children: <KitModNode>[
        KitModNode(
          id: 'ic',
          kind: KitModNodeKind.icon,
          icon: 'cpu',
          fontSize: 13,
        ),
        KitModNode(
          id: 'txt',
          kind: KitModNodeKind.text,
          text: '{{system.cpu}}% · {{system.netRx}}',
          fontSize: 12,
          fontWeight: 'medium',
        ),
      ],
    ),
  );

  static const KitModSpec barPopover = KitModSpec(
    id: 'blueprint.bar_popover',
    name: 'Bar Popover Menu',
    description: 'Menu bar pill that opens a multi-action glass popover card.',
    icon: 'camera',
    category: 'Top Bar',
    hosts: <KitModHost>{KitModHost.bar, KitModHost.dock},
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.popover,
      gap: 5,
      children: <KitModNode>[
        KitModNode(
          id: 'trigger_icon',
          kind: KitModNodeKind.icon,
          icon: 'camera',
          fontSize: 13.5,
        ),
        KitModNode(
          id: 'trigger_label',
          kind: KitModNodeKind.text,
          text: 'Tools',
          fontSize: 12,
          fontWeight: 'medium',
        ),
      ],
      popoverContent: KitModNode(
        id: 'pop',
        kind: KitModNodeKind.column,
        padding: 10,
        gap: 8,
        children: <KitModNode>[
          KitModNode(
            id: 'pop_title',
            kind: KitModNodeKind.text,
            text: 'Quick Capture',
            fontSize: 13,
            fontWeight: 'bold',
          ),
          KitModNode(
            id: 'shot_region',
            kind: KitModNodeKind.button,
            icon: 'camera',
            text: 'Screenshot Region',
            onTap: KitModAction(
              kind: KitModActionKind.shellAction,
              target: 'capture.region',
            ),
          ),
          KitModNode(
            id: 'pick_color',
            kind: KitModNodeKind.button,
            icon: 'paintbrush',
            text: 'Color Picker',
            onTap: KitModAction(
              kind: KitModActionKind.shellAction,
              target: 'capture.color_picker',
            ),
          ),
        ],
      ),
    ),
  );

  static const KitModSpec quickCounter = KitModSpec(
    id: 'blueprint.quick_counter',
    name: 'Interactive Counter',
    description: 'Stateful card using persistent local counter buttons (- / +).',
    icon: 'bolt',
    category: 'Productivity',
    hosts: <KitModHost>{KitModHost.widget, KitModHost.controlCenter},
    tileSize: KitTileSize.s2x1,
    widgetSize: KitWidgetSize.small,
    initialState: <String, Object?>{'count': 0},
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.card,
      bgRole: 'surface',
      padding: 14,
      radius: 18,
      gap: 8,
      children: <KitModNode>[
        KitModNode(
          id: 'lbl',
          kind: KitModNodeKind.text,
          text: 'Counter',
          fontSize: 12,
          colorRole: 'secondary',
        ),
        KitModNode(
          id: 'val',
          kind: KitModNodeKind.text,
          text: '{{state.count}}',
          fontSize: 28,
          fontWeight: 'bold',
        ),
        KitModNode(
          id: 'btns',
          kind: KitModNodeKind.row,
          gap: 8,
          children: <KitModNode>[
            KitModNode(
              id: 'dec',
              kind: KitModNodeKind.button,
              text: '-1',
              onTap: KitModAction(
                kind: KitModActionKind.incrementState,
                key: 'count',
                delta: -1,
              ),
            ),
            KitModNode(
              id: 'inc',
              kind: KitModNodeKind.button,
              text: '+1',
              bgRole: 'accent',
              colorRole: 'onAccent',
              onTap: KitModAction(
                kind: KitModActionKind.incrementState,
                key: 'count',
                delta: 1,
              ),
            ),
          ],
        ),
      ],
    ),
  );

  static const KitModSpec shellMonitor = KitModSpec(
    id: 'blueprint.shell_monitor',
    name: 'Script / API Monitor',
    description: 'Runs a shell script or HTTP API and renders text + progress bar.',
    icon: 'terminal',
    category: 'Custom',
    hosts: <KitModHost>{KitModHost.bar, KitModHost.widget},
    widgetSize: KitWidgetSize.medium,
    dataSources: <KitModDataSource>[
      KitModDataSource(
        id: 'source',
        kind: KitModDataSourceKind.shell,
        command: 'echo \'{"text":"Disk OK","percentage":42}\'',
        intervalSeconds: 30,
        defaultValue: 'Ready',
      ),
    ],
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.card,
      bgRole: 'glass',
      padding: 12,
      radius: 16,
      gap: 6,
      children: <KitModNode>[
        KitModNode(
          id: 'hdr',
          kind: KitModNodeKind.row,
          gap: 6,
          children: <KitModNode>[
            KitModNode(
              id: 'ic',
              kind: KitModNodeKind.icon,
              icon: 'terminal',
              fontSize: 14,
              colorRole: 'accent',
            ),
            KitModNode(
              id: 'txt',
              kind: KitModNodeKind.text,
              text: '{{source.text}}',
              fontSize: 13,
              fontWeight: 'semibold',
            ),
          ],
        ),
        KitModNode(
          id: 'bar',
          kind: KitModNodeKind.bar,
          valueExpr: '{{source.percentage}}',
          maxValue: 100,
          height: 5,
          colorRole: 'accent',
        ),
      ],
    ),
  );

  static const KitModSpec audioDisplayDeck = KitModSpec(
    id: 'blueprint.audio_display_deck',
    name: 'Live Audio & Display Deck',
    description:
        'Composes native bidirectional Sound & Display sliders for Control Centre or Widgets.',
    icon: 'speaker.wave.3.fill',
    category: 'System',
    hosts: <KitModHost>{KitModHost.widget, KitModHost.controlCenter},
    tileSize: KitTileSize.s2x2,
    widgetSize: KitWidgetSize.medium,
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.card,
      bgRole: 'surface',
      padding: 12,
      radius: 18,
      gap: 10,
      children: <KitModNode>[
        KitModNode(
          id: 'snd_atom',
          kind: KitModNodeKind.atom,
          atomId: 'audio.slider',
        ),
        KitModNode(
          id: 'disp_atom',
          kind: KitModNodeKind.atom,
          atomId: 'display.slider',
        ),
      ],
    ),
  );

  static const KitModSpec mediaMultiSurface = KitModSpec(
    id: 'blueprint.media_multi_surface',
    name: 'Adaptive Now Playing',
    description:
        'Multi-variant module: compact pill on Menu Bar + full native player card in Widgets.',
    icon: 'play.fill',
    category: 'Media',
    hosts: <KitModHost>{KitModHost.bar, KitModHost.widget},
    tileSize: KitTileSize.s2x2,
    widgetSize: KitWidgetSize.medium,
    root: KitModNode(
      id: 'root',
      kind: KitModNodeKind.atom,
      atomId: 'media.player',
    ),
    variants: <KitModHost, KitModNode>{
      KitModHost.bar: KitModNode(
        id: 'bar_root',
        kind: KitModNodeKind.row,
        bgRole: 'pill',
        padding: 4,
        gap: 6,
        onTap: KitModAction(
          kind: KitModActionKind.shellAction,
          target: 'media.play_pause',
        ),
        onScrollUp: KitModAction(
          kind: KitModActionKind.shellAction,
          target: 'media.prev',
        ),
        onScrollDown: KitModAction(
          kind: KitModActionKind.shellAction,
          target: 'media.next',
        ),
        children: <KitModNode>[
          KitModNode(
            id: 'bar_ic',
            kind: KitModNodeKind.icon,
            icon: 'play.fill',
            fontSize: 13,
            colorRole: 'accent',
          ),
          KitModNode(
            id: 'bar_txt',
            kind: KitModNodeKind.text,
            text: '{{media.title | default:Paused}}',
            fontSize: 12,
            fontWeight: 'medium',
          ),
        ],
      ),
    },
  );

  static const List<KitModSpec> all = <KitModSpec>[
    batteryRing,
    systemVitals,
    mediaCard,
    clockCard,
    ccToggle,
    ccSlider,
    barCapsule,
    barPopover,
    quickCounter,
    shellMonitor,
    audioDisplayDeck,
    mediaMultiSurface,
  ];
}

/// Shared registry of user-authored composable declarative modules and their
/// persistent local state, backed by `denial_shell_kit.json`.
final KitModRegistry kitModules = KitModRegistry._();

class KitModRegistry {
  KitModRegistry._() {
    reloadFromStore();
  }

  final List<KitModSpec> _modules = <KitModSpec>[];
  final Map<String, Map<String, Object?>> _stateByModule =
      <String, Map<String, Object?>>{};
  final List<void Function()> _listeners = <void Function()>[];

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final fn in List<void Function()>.of(_listeners)) {
      fn();
    }
  }

  List<KitModSpec> get all => List<KitModSpec>.unmodifiable(_modules);

  KitModSpec? byId(String id) {
    for (final m in _modules) {
      if (m.id == id) return m;
    }
    return null;
  }

  String freshId(String seed) {
    final slug = seed
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final base = slug.isEmpty ? 'mod' : slug;
    final taken = <String>{for (final m in _modules) m.id};
    var candidate = 'mod.$base';
    var n = 2;
    while (taken.contains(candidate)) {
      candidate = 'mod.${base}_$n';
      n++;
    }
    return candidate;
  }

  void reloadFromStore() {
    final raw = kitStore.read();
    loadJson(raw['declarativeModules']);
    final savedState = raw['declarativeModuleState'];
    _stateByModule.clear();
    if (savedState is Map) {
      for (final entry in savedState.entries) {
        if (entry.key is String && entry.value is Map) {
          _stateByModule[entry.key as String] = <String, Object?>{
            for (final kv in (entry.value as Map).entries)
              if (kv.key is String) kv.key as String: kv.value,
          };
        }
      }
    }
  }

  void loadJson(Object? raw, {bool persist = false}) {
    _modules.clear();
    final seen = <String>{};
    if (raw is List) {
      for (final entry in raw) {
        final spec = KitModSpec.fromJson(entry);
        if (spec != null && seen.add(spec.id)) {
          _modules.add(spec);
        }
      }
    }
    if (persist) {
      _persistModules();
    }
    _notify();
  }

  void upsert(KitModSpec spec) {
    final idx = _modules.indexWhere((m) => m.id == spec.id);
    if (idx >= 0) {
      _modules[idx] = spec;
    } else {
      _modules.add(spec);
    }
    _persistModules();
    _notify();
  }

  void remove(String id) {
    final before = _modules.length;
    _modules.removeWhere((m) => m.id == id);
    _stateByModule.remove(id);
    if (_modules.length != before) {
      _persistModules();
      _persistState();
      _notify();
    }
  }

  Map<String, Object?> stateFor(KitModSpec spec) => <String, Object?>{
    ...spec.initialState,
    ...?_stateByModule[spec.id],
  };

  void setStateKey(String moduleId, String key, Object? value) {
    final map = _stateByModule.putIfAbsent(moduleId, () => <String, Object?>{});
    map[key] = value;
    _persistState();
    _notify();
  }

  void toggleStateKey(KitModSpec spec, String key) {
    final cur = stateFor(spec)[key];
    final next = !(cur == true || cur == 'true' || (cur is num && cur != 0));
    setStateKey(spec.id, key, next);
  }

  void incrementStateKey(KitModSpec spec, String key, num delta) {
    final cur = stateFor(spec)[key];
    final base = cur is num ? cur : 0;
    setStateKey(spec.id, key, base + delta);
  }

  void _persistModules() {
    kitStore.put('declarativeModules', exportJson());
  }

  /// Exports every declarative module in canonical JSON form for preset bundles.
  List<Map<String, Object?>> exportJson() => <Map<String, Object?>>[
    for (final m in _modules) m.toJson(),
  ];

  /// Idempotently converts any legacy V1 custom bar modules, Control Centre
  /// tiles, widgets, or quick actions into canonical [KitModSpec] entries
  /// without duplicating already-migrated IDs. Returns the number of newly
  /// migrated modules.
  int migrateLegacy({
    Iterable<Object?> barModules = const <Object?>[],
    Iterable<Object?> ccTiles = const <Object?>[],
    Iterable<Object?> customWidgets = const <Object?>[],
    Iterable<Object?> quickActions = const <Object?>[],
    bool persist = true,
  }) {
    final existingIds = <String>{for (final m in _modules) m.id};
    var added = 0;
    for (final raw in barModules) {
      final spec = KitModLegacyMigrator.fromBarModuleJson(raw);
      if (spec != null && existingIds.add(spec.id)) {
        _modules.add(spec);
        added++;
      }
    }
    for (final raw in ccTiles) {
      final spec = KitModLegacyMigrator.fromCcTileJson(raw);
      if (spec != null && existingIds.add(spec.id)) {
        _modules.add(spec);
        added++;
      }
    }
    for (final raw in customWidgets) {
      final spec = KitModLegacyMigrator.fromWidgetJson(raw);
      if (spec != null && existingIds.add(spec.id)) {
        _modules.add(spec);
        added++;
      }
    }
    for (final raw in quickActions) {
      final spec = KitModLegacyMigrator.fromQuickActionJson(raw);
      if (spec != null && existingIds.add(spec.id)) {
        _modules.add(spec);
        added++;
      }
    }
    if (added > 0) {
      if (persist) _persistModules();
      _notify();
    }
    return added;
  }

  void _persistState() {
    kitStore.put('declarativeModuleState', _stateByModule);
  }
}

/// Lossless, pure-Dart migrators from legacy V1 custom JSON definitions
/// (`customBarModules`, `ccCustomTiles`, `customWidgets`) to V2 [KitModSpec].
abstract final class KitModLegacyMigrator {
  static String _str(Map raw, String key, [String fallback = '']) {
    final v = raw[key];
    return v is String ? v.trim() : fallback;
  }

  static int _int(Map raw, String key, int fallback) {
    final v = raw[key];
    return v is num && v.isFinite ? v.round() : fallback;
  }

  static bool _bool(Map raw, String key, bool fallback) {
    final v = raw[key];
    return v is bool ? v : fallback;
  }

  static String _v2Id(String rawId, String prefix) {
    final cleaned = rawId
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9._-]+'), '_');
    if (cleaned.isEmpty) return '';
    return cleaned.startsWith('mod.') ? cleaned : 'mod.${prefix}_$cleaned';
  }

  /// Converts a legacy V1 `customBarModules` map into a bar-hosted [KitModSpec].
  static KitModSpec? fromBarModuleJson(Object? raw) {
    if (raw is! Map) return null;
    final rawId = _str(raw, 'id');
    final label = _str(raw, 'label');
    if (rawId.isEmpty || label.isEmpty) return null;
    final id = _v2Id(rawId, 'bar');
    final cmd = _str(raw, 'command');
    final interval = _int(raw, 'intervalSeconds', 5).clamp(1, 3600);
    final fmt = _str(raw, 'format');
    final isJson = fmt == 'waybarJson' || fmt == 'json' || fmt == 'waybar';
    final prefix = _str(raw, 'prefix');
    final suffix = _str(raw, 'suffix');
    final icon = _str(raw, 'iconName', 'terminal');
    final showIcon = _bool(raw, 'showIcon', true);
    final onClick = _str(raw, 'onClickCommand');
    final onRight = _str(raw, 'onRightClickCommand');
    final onUp = _str(raw, 'onScrollUpCommand');
    final onDown = _str(raw, 'onScrollDownCommand');
    final hasAccent = raw['accentRgb'] is int;
    final textExpr = cmd.isEmpty
        ? '$prefix$label$suffix'
        : '$prefix{{src.text | default:$label}}$suffix';

    return KitModSpec(
      id: id,
      name: label,
      description: 'Migrated from legacy custom bar module ($rawId)',
      icon: icon.isEmpty ? 'terminal' : icon,
      category: 'Custom',
      hosts: const <KitModHost>{KitModHost.bar},
      dataSources: <KitModDataSource>[
        if (cmd.isNotEmpty)
          KitModDataSource(
            id: 'src',
            kind: KitModDataSourceKind.shell,
            command: cmd,
            intervalSeconds: interval,
            format: isJson ? 'waybarJson' : 'plain',
          ),
      ],
      root: KitModNode(
        id: 'root',
        kind: KitModNodeKind.row,
        bgRole: 'pill',
        padding: 4,
        gap: 5,
        onTap: onClick.isNotEmpty
            ? KitModAction(kind: KitModActionKind.shellCommand, target: onClick)
            : null,
        onSecondaryTap: onRight.isNotEmpty
            ? KitModAction(kind: KitModActionKind.shellCommand, target: onRight)
            : null,
        onScrollUp: onUp.isNotEmpty
            ? KitModAction(kind: KitModActionKind.shellCommand, target: onUp)
            : null,
        onScrollDown: onDown.isNotEmpty
            ? KitModAction(kind: KitModActionKind.shellCommand, target: onDown)
            : null,
        children: <KitModNode>[
          if (showIcon)
            KitModNode(
              id: 'ic',
              kind: KitModNodeKind.icon,
              icon: icon.isEmpty ? 'terminal' : icon,
              fontSize: 13,
              colorRole: hasAccent ? 'accent' : 'primary',
            ),
          KitModNode(
            id: 'txt',
            kind: KitModNodeKind.text,
            text: textExpr,
            fontSize: 12,
            fontWeight: 'medium',
          ),
        ],
      ),
    );
  }

  /// Converts a legacy V1 `ccCustomTiles` map into a Control Centre [KitModSpec].
  static KitModSpec? fromCcTileJson(Object? raw) {
    if (raw is! Map) return null;
    final rawId = _str(raw, 'id');
    final title = _str(raw, 'title');
    if (rawId.isEmpty || title.isEmpty) return null;
    final id = _v2Id(rawId, 'tile');
    final subtitle = _str(raw, 'subtitle');
    final icon = _str(raw, 'iconName', 'terminal');
    final cmd = _str(raw, 'command');
    final statusCmd = _str(raw, 'statusCommand');
    final isToggle = _bool(raw, 'isToggle', false);
    final sizeName = _str(raw, 'defaultSize', 's2x1');
    final tileSize = KitTileSize.values.firstWhere(
      (s) => s.name == sizeName,
      orElse: () => KitTileSize.s2x1,
    );

    return KitModSpec(
      id: id,
      name: title,
      description: subtitle.isNotEmpty
          ? subtitle
          : 'Migrated from legacy Control Centre tile ($rawId)',
      icon: icon.isEmpty ? 'terminal' : icon,
      category: 'Custom',
      hosts: const <KitModHost>{KitModHost.controlCenter},
      tileSize: tileSize,
      initialState: <String, Object?>{'active': false},
      dataSources: <KitModDataSource>[
        if (statusCmd.isNotEmpty)
          KitModDataSource(
            id: 'status',
            kind: KitModDataSourceKind.shell,
            command: statusCmd,
            intervalSeconds: 10,
            format: 'plain',
          ),
      ],
      root: KitModNode(
        id: 'root',
        kind: KitModNodeKind.card,
        bgRole: 'surface',
        padding: 10,
        radius: 16,
        onTap: cmd.isNotEmpty
            ? KitModAction(kind: KitModActionKind.shellCommand, target: cmd)
            : isToggle
            ? const KitModAction(
                kind: KitModActionKind.toggleState,
                key: 'active',
              )
            : null,
        children: <KitModNode>[
          KitModNode(
            id: 'row',
            kind: KitModNodeKind.row,
            gap: 8,
            children: <KitModNode>[
              KitModNode(
                id: 'ic',
                kind: KitModNodeKind.icon,
                icon: icon.isEmpty ? 'terminal' : icon,
                fontSize: 16,
                colorRole: 'accent',
              ),
              KitModNode(
                id: 'col',
                kind: KitModNodeKind.column,
                gap: 2,
                children: <KitModNode>[
                  KitModNode(
                    id: 'title',
                    kind: KitModNodeKind.text,
                    text: title,
                    fontSize: 13,
                    fontWeight: 'semibold',
                  ),
                  if (subtitle.isNotEmpty || statusCmd.isNotEmpty)
                    KitModNode(
                      id: 'sub',
                      kind: KitModNodeKind.text,
                      text: statusCmd.isNotEmpty
                          ? '{{status.text | default:$subtitle}}'
                          : subtitle,
                      fontSize: 11,
                      colorRole: 'secondary',
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Converts a legacy V1 `customWidgets` map into a Widget-hosted [KitModSpec].
  static KitModSpec? fromWidgetJson(Object? raw) {
    if (raw is! Map) return null;
    final rawId = _str(raw, 'id');
    final title = _str(raw, 'title');
    if (rawId.isEmpty || title.isEmpty) return null;
    final id = _v2Id(rawId, 'widget');
    final subtitle = _str(raw, 'subtitle');
    final icon = _str(raw, 'iconName', 'sparkles');
    final cmd = _str(raw, 'command');
    final noteText = _str(raw, 'noteText');
    final kind = _str(raw, 'kind', 'command');
    final format = _str(raw, 'format', 'text');
    final unit = _str(raw, 'unit');
    final refresh = _int(raw, 'refreshSeconds', 30).clamp(2, 3600);
    final sizeName = _str(raw, 'defaultSize', 'medium');
    final widgetSize = KitWidgetSize.values.firstWhere(
      (s) => s.name == sizeName,
      orElse: () => KitWidgetSize.medium,
    );

    final bodyNode = switch (format) {
      'ring' => const KitModNode(
        id: 'body',
        kind: KitModNodeKind.ring,
        valueExpr: '{{src.percentage | default:0}}',
        colorRole: 'accent',
      ),
      'bar' => const KitModNode(
        id: 'body',
        kind: KitModNodeKind.bar,
        valueExpr: '{{src.percentage | default:0}}',
        colorRole: 'accent',
      ),
      _ => KitModNode(
        id: 'body',
        kind: KitModNodeKind.text,
        text: kind == 'note'
            ? (noteText.isNotEmpty ? noteText : subtitle)
            : cmd.isNotEmpty
            ? '{{src.text | default:$subtitle}}$unit'
            : subtitle,
        fontSize: 13,
      ),
    };

    return KitModSpec(
      id: id,
      name: title,
      description: subtitle.isNotEmpty
          ? subtitle
          : 'Migrated from legacy custom widget ($rawId)',
      icon: icon.isEmpty ? 'sparkles' : icon,
      category: 'Custom',
      hosts: const <KitModHost>{KitModHost.widget},
      widgetSize: widgetSize,
      dataSources: <KitModDataSource>[
        if (cmd.isNotEmpty && kind == 'command')
          KitModDataSource(
            id: 'src',
            kind: KitModDataSourceKind.shell,
            command: cmd,
            intervalSeconds: refresh,
            format: format == 'ring' || format == 'bar' ? 'waybarJson' : 'plain',
          ),
      ],
      root: KitModNode(
        id: 'root',
        kind: KitModNodeKind.card,
        bgRole: 'surface',
        padding: 12,
        radius: 18,
        gap: 8,
        onTap: kind == 'shortcut' && cmd.isNotEmpty
            ? KitModAction(kind: KitModActionKind.shellCommand, target: cmd)
            : null,
        children: <KitModNode>[
          KitModNode(
            id: 'hdr',
            kind: KitModNodeKind.row,
            gap: 6,
            children: <KitModNode>[
              KitModNode(
                id: 'ic',
                kind: KitModNodeKind.icon,
                icon: icon.isEmpty ? 'sparkles' : icon,
                fontSize: 15,
                colorRole: 'accent',
              ),
              KitModNode(
                id: 'title',
                kind: KitModNodeKind.text,
                text: title,
                fontSize: 13,
                fontWeight: 'semibold',
              ),
            ],
          ),
          bodyNode,
        ],
      ),
    );
  }

  /// Converts a legacy V1 `quickActionsCustom` map into a Widget/CC shortcut
  /// [KitModSpec].
  static KitModSpec? fromQuickActionJson(Object? raw) {
    if (raw is! Map) return null;
    final rawId = _str(raw, 'id');
    final label = _str(raw, 'label');
    final cmd = _str(raw, 'command');
    if (rawId.isEmpty || label.isEmpty || cmd.isEmpty) return null;
    final id = _v2Id(rawId, 'action');
    final icon = _str(raw, 'iconName', 'bolt');
    return KitModSpec(
      id: id,
      name: label,
      description: 'Migrated from legacy quick action ($rawId)',
      icon: icon.isEmpty ? 'bolt' : icon,
      category: 'Custom',
      hosts: const <KitModHost>{KitModHost.controlCenter, KitModHost.widget},
      tileSize: KitTileSize.s1x1,
      widgetSize: KitWidgetSize.small,
      root: KitModNode(
        id: 'root',
        kind: KitModNodeKind.card,
        bgRole: 'surface',
        padding: 10,
        radius: 16,
        onTap: KitModAction(kind: KitModActionKind.shellCommand, target: cmd),
        children: <KitModNode>[
          KitModNode(
            id: 'row',
            kind: KitModNodeKind.row,
            gap: 8,
            children: <KitModNode>[
              KitModNode(
                id: 'ic',
                kind: KitModNodeKind.icon,
                icon: icon.isEmpty ? 'bolt' : icon,
                fontSize: 16,
                colorRole: 'accent',
              ),
              KitModNode(
                id: 'lbl',
                kind: KitModNodeKind.text,
                text: label,
                fontSize: 13,
                fontWeight: 'semibold',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
