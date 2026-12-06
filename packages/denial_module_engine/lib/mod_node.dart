/// Pure-Dart recursive UI node tree schema ([KitModNodeKind] & [KitModNode]).
///
/// Kept 100% pure data (no Flutter widgets or Dart closures) so nodes serialize
/// cleanly across JSON, scripts, and pure-Dart tests.
library;

import 'mod_canvas_schema.dart';
import 'mod_types.dart';

/// Composable UI node primitive inside a declarative module tree.
enum KitModNodeKind {
  row('Row', '横排'),
  column('Column', '竖排'),
  stack('Stack', '层叠'),
  grid('Grid', '网格'),
  tileGrid('Tile Grid', '磁贴网格'),
  scroll('Scroll', '滚动容器'),
  card('Card', '卡片'),
  spacer('Spacer', '留白'),
  divider('Divider', '分割线'),
  text('Text', '文字'),
  icon('Icon', '图标'),
  image('Image', '图片'),
  ring('Ring Gauge', '环形进度'),
  bar('Progress Bar', '进度条'),
  chart('Sparkline', '迷你图表'),
  canvas('Canvas', '矢量画布'),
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
    KitModNodeKind.tileGrid ||
    KitModNodeKind.scroll ||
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

/// Immutable recursive UI component tree node for a declarative module.
class KitModNode {
  const KitModNode({
    required this.id,
    required this.kind,
    this.keyExpr = '',
    this.text = '',
    this.zhText = '',
    this.icon = '',
    this.imageUrl = '',
    this.valueExpr = '',
    this.maxValue = 100,
    this.seriesExpr = '',
    this.seriesExprs = const <String>[],
    this.seriesColors = const <String>[],
    this.barStyle = 'solid',
    this.orientation = 'horizontal',
    this.quarterTurns = 0,
    this.fontSize,
    this.fontWeight = 'normal',
    this.colorRole = 'primary',
    this.customColorRgb,
    this.bgRole = 'none',
    this.customBgRgb,
    this.borderWidth,
    this.borderColorRole = '',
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
    this.onSubmit,
    this.onHoverEnter,
    this.onHoverExit,
    this.commands = const <KitModCanvasCommand>[],
    this.contextMenu = const <KitModContextMenuItem>[],
    this.shortcuts = const <KitModShortcutSpec>[],
    this.placeholder = '',
    this.value = '',
    this.direction = 'vertical',
    this.maxHeight,
    this.opacity,
    this.shape = 'rect',
    this.tabularFigures = false,
    this.letterSpacing,
    this.maxLines,
    this.multiline = false,
    this.readOnly = false,
    this.autofocus = false,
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
  final String zhText;
  final String icon;
  final String imageUrl;
  final String valueExpr;
  final double maxValue;
  final String seriesExpr;

  /// Optional multiple series binding paths for multi-line [KitModNodeKind.chart].
  final List<String> seriesExprs;

  /// Optional per-series color role or `#RRGGBB` strings matching [seriesExprs].
  final List<String> seriesColors;

  /// Progress bar visual style for [KitModNodeKind.bar]: `'solid'` or `'wavy'`.
  final String barStyle;

  /// Control orientation for [KitModNodeKind.bar] / [KitModNodeKind.slider]:
  /// `'horizontal'` (default) or `'vertical'`.
  final String orientation;

  /// Clockwise 90-degree rotation count (`0..3`), applied via `RotatedBox`.
  final int quarterTurns;

  final double? fontSize;
  final String fontWeight;
  final String colorRole;
  final int? customColorRgb;
  final String bgRole;
  final int? customBgRgb;

  /// Optional explicit stroke width for node container / card border.
  final double? borderWidth;

  /// Optional border color role (HCT token or legacy role) paired with [borderWidth].
  final String borderColorRole;

  /// Optional glass surface profile for [KitModNodeKind.card] nodes:
  /// `''` / `'auto'` (follow look), `'flat'` (flat frosted glass),
  /// `'convex'` (3D convex crystal pillow glass), `'convexInteractive'`
  /// (pointer-tracking convex liquid glass shell), or `'solid'` (opaque).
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
  final KitModAction? onSubmit;
  final KitModAction? onHoverEnter;
  final KitModAction? onHoverExit;
  final List<KitModCanvasCommand> commands;
  final List<KitModContextMenuItem> contextMenu;
  final List<KitModShortcutSpec> shortcuts;
  final String placeholder;
  final String value;
  final String direction;
  final double? maxHeight;
  final double? opacity;
  final String shape;
  final bool tabularFigures;
  final double? letterSpacing;
  final int? maxLines;
  final bool multiline;
  final bool readOnly;
  final bool autofocus;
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
    String? zhText,
    String? icon,
    String? imageUrl,
    String? valueExpr,
    double? maxValue,
    String? seriesExpr,
    List<String>? seriesExprs,
    List<String>? seriesColors,
    String? barStyle,
    String? orientation,
    int? quarterTurns,
    double? fontSize,
    bool clearFontSize = false,
    String? fontWeight,
    String? colorRole,
    int? customColorRgb,
    bool clearCustomColor = false,
    String? bgRole,
    int? customBgRgb,
    bool clearCustomBg = false,
    double? borderWidth,
    bool clearBorderWidth = false,
    String? borderColorRole,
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
    KitModAction? onSubmit,
    bool clearOnSubmit = false,
    KitModAction? onHoverEnter,
    bool clearOnHoverEnter = false,
    KitModAction? onHoverExit,
    bool clearOnHoverExit = false,
    List<KitModCanvasCommand>? commands,
    List<KitModContextMenuItem>? contextMenu,
    List<KitModShortcutSpec>? shortcuts,
    String? placeholder,
    String? value,
    String? direction,
    double? maxHeight,
    double? opacity,
    String? shape,
    bool? tabularFigures,
    double? letterSpacing,
    int? maxLines,
    bool? multiline,
    bool? readOnly,
    bool? autofocus,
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
    zhText: zhText ?? this.zhText,
    icon: icon ?? this.icon,
    imageUrl: imageUrl ?? this.imageUrl,
    valueExpr: valueExpr ?? this.valueExpr,
    maxValue: maxValue ?? this.maxValue,
    seriesExpr: seriesExpr ?? this.seriesExpr,
    seriesExprs: seriesExprs ?? this.seriesExprs,
    seriesColors: seriesColors ?? this.seriesColors,
    barStyle: barStyle ?? this.barStyle,
    orientation: orientation ?? this.orientation,
    quarterTurns: quarterTurns ?? this.quarterTurns,
    fontSize: clearFontSize ? null : (fontSize ?? this.fontSize),
    fontWeight: fontWeight ?? this.fontWeight,
    colorRole: colorRole ?? this.colorRole,
    customColorRgb: clearCustomColor
        ? null
        : (customColorRgb ?? this.customColorRgb),
    bgRole: bgRole ?? this.bgRole,
    customBgRgb: clearCustomBg ? null : (customBgRgb ?? this.customBgRgb),
    borderWidth: clearBorderWidth ? null : (borderWidth ?? this.borderWidth),
    borderColorRole: borderColorRole ?? this.borderColorRole,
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
    onSubmit: clearOnSubmit ? null : (onSubmit ?? this.onSubmit),
    onHoverEnter:
        clearOnHoverEnter ? null : (onHoverEnter ?? this.onHoverEnter),
    onHoverExit: clearOnHoverExit ? null : (onHoverExit ?? this.onHoverExit),
    commands: commands ?? this.commands,
    contextMenu: contextMenu ?? this.contextMenu,
    shortcuts: shortcuts ?? this.shortcuts,
    placeholder: placeholder ?? this.placeholder,
    value: value ?? this.value,
    direction: direction ?? this.direction,
    maxHeight: maxHeight ?? this.maxHeight,
    opacity: opacity ?? this.opacity,
    shape: shape ?? this.shape,
    tabularFigures: tabularFigures ?? this.tabularFigures,
    letterSpacing: letterSpacing ?? this.letterSpacing,
    maxLines: maxLines ?? this.maxLines,
    multiline: multiline ?? this.multiline,
    readOnly: readOnly ?? this.readOnly,
    autofocus: autofocus ?? this.autofocus,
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
    if (zhText.isNotEmpty) 'zhText': zhText,
    if (icon.isNotEmpty) 'icon': icon,
    if (imageUrl.isNotEmpty) 'imageUrl': imageUrl,
    if (valueExpr.isNotEmpty) 'valueExpr': valueExpr,
    if (maxValue != 100) 'maxValue': maxValue,
    if (seriesExpr.isNotEmpty) 'seriesExpr': seriesExpr,
    if (seriesExprs.isNotEmpty) 'seriesExprs': seriesExprs,
    if (seriesColors.isNotEmpty) 'seriesColors': seriesColors,
    if (barStyle != 'solid') 'barStyle': barStyle,
    if (orientation != 'horizontal') 'orientation': orientation,
    if (quarterTurns != 0) 'quarterTurns': quarterTurns,
    if (fontSize != null) 'fontSize': fontSize,
    if (fontWeight != 'normal') 'fontWeight': fontWeight,
    if (colorRole != 'primary') 'colorRole': colorRole,
    if (customColorRgb != null) 'customColorRgb': customColorRgb,
    if (bgRole != 'none') 'bgRole': bgRole,
    if (customBgRgb != null) 'customBgRgb': customBgRgb,
    if (borderWidth != null) 'borderWidth': borderWidth,
    if (borderColorRole.isNotEmpty) 'borderColorRole': borderColorRole,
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
    if (onSubmit != null && onSubmit!.isActive) 'onSubmit': onSubmit!.toJson(),
    if (onHoverEnter != null && onHoverEnter!.isActive)
      'onHoverEnter': onHoverEnter!.toJson(),
    if (onHoverExit != null && onHoverExit!.isActive)
      'onHoverExit': onHoverExit!.toJson(),
    if (commands.isNotEmpty)
      'commands': <Map<String, Object?>>[for (final c in commands) c.toJson()],
    if (contextMenu.isNotEmpty)
      'contextMenu': <Map<String, Object?>>[
        for (final m in contextMenu) m.toJson(),
      ],
    if (shortcuts.isNotEmpty)
      'shortcuts': <Map<String, Object?>>[
        for (final s in shortcuts) s.toJson(),
      ],
    if (placeholder.isNotEmpty) 'placeholder': placeholder,
    if (value.isNotEmpty) 'value': value,
    if (direction != 'vertical') 'direction': direction,
    if (maxHeight != null) 'maxHeight': maxHeight,
    if (opacity != null) 'opacity': opacity,
    if (shape != 'rect') 'shape': shape,
    if (tabularFigures) 'tabularFigures': true,
    if (letterSpacing != null) 'letterSpacing': letterSpacing,
    if (maxLines != null) 'maxLines': maxLines,
    if (multiline) 'multiline': true,
    if (readOnly) 'readOnly': true,
    if (autofocus) 'autofocus': true,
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
    List<String> strList(Object? v) => v is List
        ? List<String>.unmodifiable(<String>[
            for (final item in v)
              if (item is String && item.trim().isNotEmpty) item.trim(),
          ])
        : const <String>[];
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
    final rawBarStyle = raw['barStyle'] ?? raw['style'];
    final barStyle = rawBarStyle == 'wavy' ? 'wavy' : 'solid';
    final orientation = raw['orientation'] == 'vertical'
        ? 'vertical'
        : 'horizontal';
    final qtRaw = raw['quarterTurns'];
    final quarterTurns = qtRaw is num && qtRaw.isFinite
        ? qtRaw.round().clamp(0, 3)
        : 0;
    return KitModNode(
      id: resolvedId,
      kind: KitModNodeKind.parse(raw['kind']),
      keyExpr: raw['keyExpr'] is String ? raw['keyExpr'] as String : '',
      text: raw['text'] is String ? raw['text'] as String : '',
      zhText: raw['zhText'] is String ? raw['zhText'] as String : '',
      icon: raw['icon'] is String ? raw['icon'] as String : '',
      imageUrl: raw['imageUrl'] is String ? raw['imageUrl'] as String : '',
      valueExpr: raw['valueExpr'] is String ? raw['valueExpr'] as String : '',
      maxValue: numOpt(raw['maxValue']) ?? 100,
      seriesExpr:
          raw['seriesExpr'] is String ? raw['seriesExpr'] as String : '',
      seriesExprs: strList(raw['seriesExprs']),
      seriesColors: strList(raw['seriesColors']),
      barStyle: barStyle,
      orientation: orientation,
      quarterTurns: quarterTurns,
      fontSize: numOpt(raw['fontSize']),
      fontWeight: raw['fontWeight'] is String
          ? raw['fontWeight'] as String
          : 'normal',
      colorRole:
          raw['colorRole'] is String ? raw['colorRole'] as String : 'primary',
      customColorRgb: rgbOpt(raw['customColorRgb']),
      bgRole: raw['bgRole'] is String ? raw['bgRole'] as String : 'none',
      customBgRgb: rgbOpt(raw['customBgRgb']),
      borderWidth: numOpt(raw['borderWidth']),
      borderColorRole: raw['borderColorRole'] is String
          ? raw['borderColorRole'] as String
          : '',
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
      onSubmit: KitModAction.fromJson(raw['onSubmit']),
      onHoverEnter: KitModAction.fromJson(raw['onHoverEnter']),
      onHoverExit: KitModAction.fromJson(raw['onHoverExit']),
      commands: parseCanvasCommands(raw['commands']),
      contextMenu: parseContextMenuItems(raw['contextMenu']),
      shortcuts: parseShortcutSpecs(raw['shortcuts']),
      placeholder: raw['placeholder'] is String
          ? raw['placeholder'] as String
          : '',
      value: raw['value'] is String ? raw['value'] as String : '',
      direction: raw['direction'] == 'horizontal' ? 'horizontal' : 'vertical',
      maxHeight: numOpt(raw['maxHeight']),
      opacity: numOpt(raw['opacity'])?.clamp(0.0, 1.0),
      shape: raw['shape'] is String && (raw['shape'] as String).isNotEmpty
          ? (raw['shape'] as String)
          : 'rect',
      tabularFigures: raw['tabularFigures'] == true,
      letterSpacing: numOpt(raw['letterSpacing']),
      maxLines: raw['maxLines'] is num && (raw['maxLines'] as num).isFinite
          ? (raw['maxLines'] as num).round().clamp(1, 100)
          : null,
      multiline: raw['multiline'] == true,
      readOnly: raw['readOnly'] == true,
      autofocus: raw['autofocus'] == true,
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
