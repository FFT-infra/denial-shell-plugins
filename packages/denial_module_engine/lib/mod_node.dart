/// Pure-Dart recursive UI node tree schema ([KitModNodeKind] & [KitModNode]).
///
/// Kept 100% pure data (no Flutter widgets or Dart closures) so nodes serialize
/// cleanly across JSON, scripts, and pure-Dart tests.
library;

import 'mod_canvas_schema.dart';
import 'mod_node_codec.dart';
import 'mod_types.dart';

/// Composable UI node primitive inside a declarative module tree.
enum KitModNodeKind {
  row('Row', '横排'),
  column('Column', '竖排'),
  stack('Stack', '层叠'),
  grid('Grid', '网格'),
  tileGrid('Tile Grid', '磁贴网格'),
  scroll('Scroll', '滚动容器'),
  dropZone('Drop Zone', '拖放接收区'),
  card('Card', '卡片'),
  spacer('Spacer', '留白'),
  divider('Divider', '分割线'),
  text('Text', '文字'),
  markdown('Markdown', '富文本'),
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
  select('Select', '下拉选择'),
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
    KitModNodeKind.dropZone ||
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
    this.fontFamily = '',
    this.textShadow,
    this.colorRole = 'primary',
    this.customColorRgb,
    this.bgRole = 'none',
    this.customBgRgb,
    this.gradient,
    this.bevel,
    this.cornerRadii = const <double>[],
    this.boxShadow,
    this.nineSlice,
    this.stateStyles,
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
    this.onPointerDown,
    this.onPointerMove,
    this.onPointerUp,
    this.onHover,
    this.onDrop,
    this.mimeTypes = const <String>[],
    this.dragSource,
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
    this.obscureText = false,
    this.stickToBottom = false,
    this.tooltip = '',
    this.options = const <Map<String, Object?>>[],
    this.selectedValue = '',
    this.translateX,
    this.translateY,
    this.scale,
    this.rotation,
    this.animate,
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
  final List<String> seriesExprs;
  final List<String> seriesColors;
  final String barStyle;
  final String orientation;
  final int quarterTurns;
  final double? fontSize;
  final String fontWeight;
  final String fontFamily;
  final Map<String, Object?>? textShadow;
  final String colorRole;
  final int? customColorRgb;
  final String bgRole;
  final int? customBgRgb;
  final Map<String, Object?>? gradient;
  final Map<String, Object?>? bevel;
  final List<double> cornerRadii;
  final Map<String, Object?>? boxShadow;
  final Map<String, Object?>? nineSlice;
  final Map<String, Object?>? stateStyles;
  final double? borderWidth;
  final String borderColorRole;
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
  final KitModAction? onPointerDown;
  final KitModAction? onPointerMove;
  final KitModAction? onPointerUp;
  final KitModAction? onHover;
  final KitModAction? onDrop;
  final List<String> mimeTypes;
  final Map<String, Object?>? dragSource;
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
  final bool obscureText;
  final bool stickToBottom;
  final String tooltip;
  final List<Map<String, Object?>> options;
  final String selectedValue;
  final double? translateX;
  final double? translateY;
  final double? scale;
  final double? rotation;
  final Map<String, Object?>? animate;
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
    String? fontFamily,
    Map<String, Object?>? textShadow,
    String? colorRole,
    int? customColorRgb,
    bool clearCustomColor = false,
    String? bgRole,
    int? customBgRgb,
    bool clearCustomBg = false,
    Map<String, Object?>? gradient,
    Map<String, Object?>? bevel,
    List<double>? cornerRadii,
    Map<String, Object?>? boxShadow,
    Map<String, Object?>? nineSlice,
    Map<String, Object?>? stateStyles,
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
    KitModAction? onPointerDown,
    bool clearOnPointerDown = false,
    KitModAction? onPointerMove,
    bool clearOnPointerMove = false,
    KitModAction? onPointerUp,
    bool clearOnPointerUp = false,
    KitModAction? onHover,
    bool clearOnHover = false,
    KitModAction? onDrop,
    bool clearOnDrop = false,
    List<String>? mimeTypes,
    Map<String, Object?>? dragSource,
    bool clearDragSource = false,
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
    bool? obscureText,
    bool? stickToBottom,
    String? tooltip,
    List<Map<String, Object?>>? options,
    String? selectedValue,
    double? translateX,
    double? translateY,
    double? scale,
    double? rotation,
    Map<String, Object?>? animate,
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
    fontFamily: fontFamily ?? this.fontFamily,
    textShadow: textShadow ?? this.textShadow,
    colorRole: colorRole ?? this.colorRole,
    customColorRgb: clearCustomColor
        ? null
        : (customColorRgb ?? this.customColorRgb),
    bgRole: bgRole ?? this.bgRole,
    customBgRgb: clearCustomBg ? null : (customBgRgb ?? this.customBgRgb),
    gradient: gradient ?? this.gradient,
    bevel: bevel ?? this.bevel,
    cornerRadii: cornerRadii ?? this.cornerRadii,
    boxShadow: boxShadow ?? this.boxShadow,
    nineSlice: nineSlice ?? this.nineSlice,
    stateStyles: stateStyles ?? this.stateStyles,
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
    onPointerDown:
        clearOnPointerDown ? null : (onPointerDown ?? this.onPointerDown),
    onPointerMove:
        clearOnPointerMove ? null : (onPointerMove ?? this.onPointerMove),
    onPointerUp: clearOnPointerUp ? null : (onPointerUp ?? this.onPointerUp),
    onHover: clearOnHover ? null : (onHover ?? this.onHover),
    onDrop: clearOnDrop ? null : (onDrop ?? this.onDrop),
    mimeTypes: mimeTypes ?? this.mimeTypes,
    dragSource: clearDragSource ? null : (dragSource ?? this.dragSource),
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
    obscureText: obscureText ?? this.obscureText,
    stickToBottom: stickToBottom ?? this.stickToBottom,
    tooltip: tooltip ?? this.tooltip,
    options: options ?? this.options,
    selectedValue: selectedValue ?? this.selectedValue,
    translateX: translateX ?? this.translateX,
    translateY: translateY ?? this.translateY,
    scale: scale ?? this.scale,
    rotation: rotation ?? this.rotation,
    animate: animate ?? this.animate,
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

  Map<String, Object?> toJson() => modNodeToJson(this);

  static KitModNode fromJson(
    Object? raw, {
    int depth = 0,
    String fallbackId = 'node',
  }) => modNodeFromJson(raw, depth: depth, fallbackId: fallbackId);
}
