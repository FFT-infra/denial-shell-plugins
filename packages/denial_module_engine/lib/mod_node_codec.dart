/// Pure-Dart JSON serialization and parsing helpers for [KitModNode].
library;

import 'mod_canvas_schema.dart';
import 'mod_node.dart';
import 'mod_types.dart';

Map<String, Object?> modNodeToJson(KitModNode node) => <String, Object?>{
  'id': node.id,
  'kind': node.kind.name,
  if (node.keyExpr.isNotEmpty) 'keyExpr': node.keyExpr,
  if (node.text.isNotEmpty) 'text': node.text,
  if (node.zhText.isNotEmpty) 'zhText': node.zhText,
  if (node.icon.isNotEmpty) 'icon': node.icon,
  if (node.imageUrl.isNotEmpty) 'imageUrl': node.imageUrl,
  if (node.valueExpr.isNotEmpty) 'valueExpr': node.valueExpr,
  if (node.maxValue != 100) 'maxValue': node.maxValue,
  if (node.seriesExpr.isNotEmpty) 'seriesExpr': node.seriesExpr,
  if (node.seriesExprs.isNotEmpty) 'seriesExprs': node.seriesExprs,
  if (node.seriesColors.isNotEmpty) 'seriesColors': node.seriesColors,
  if (node.barStyle != 'solid') 'barStyle': node.barStyle,
  if (node.orientation != 'horizontal') 'orientation': node.orientation,
  if (node.quarterTurns != 0) 'quarterTurns': node.quarterTurns,
  if (node.fontSize != null) 'fontSize': node.fontSize,
  if (node.fontWeight != 'normal') 'fontWeight': node.fontWeight,
  if (node.fontFamily.isNotEmpty) 'fontFamily': node.fontFamily,
  if (node.textShadow != null && node.textShadow!.isNotEmpty)
    'textShadow': node.textShadow,
  if (node.colorRole != 'primary') 'colorRole': node.colorRole,
  if (node.customColorRgb != null) 'customColorRgb': node.customColorRgb,
  if (node.bgRole != 'none') 'bgRole': node.bgRole,
  if (node.customBgRgb != null) 'customBgRgb': node.customBgRgb,
  if (node.gradient != null && node.gradient!.isNotEmpty)
    'gradient': node.gradient,
  if (node.bevel != null && node.bevel!.isNotEmpty) 'bevel': node.bevel,
  if (node.cornerRadii.length == 4) 'cornerRadii': node.cornerRadii,
  if (node.boxShadow != null && node.boxShadow!.isNotEmpty)
    'boxShadow': node.boxShadow,
  if (node.nineSlice != null && node.nineSlice!.isNotEmpty)
    'nineSlice': node.nineSlice,
  if (node.stateStyles != null && node.stateStyles!.isNotEmpty)
    'stateStyles': node.stateStyles,
  if (node.borderWidth != null) 'borderWidth': node.borderWidth,
  if (node.borderColorRole.isNotEmpty)
    'borderColorRole': node.borderColorRole,
  if (node.glassProfile.isNotEmpty) 'glassProfile': node.glassProfile,
  if (node.radius != null) 'radius': node.radius,
  if (node.padding != 0) 'padding': node.padding,
  if (node.gap != 6) 'gap': node.gap,
  if (node.width != null) 'width': node.width,
  if (node.height != null) 'height': node.height,
  if (node.flex != 0) 'flex': node.flex,
  if (node.align != 'start') 'align': node.align,
  if (node.columns != 2) 'columns': node.columns,
  if (node.visibleWhen.isNotEmpty) 'visibleWhen': node.visibleWhen,
  if (node.onTap != null && node.onTap!.isActive)
    'onTap': node.onTap!.toJson(),
  if (node.onSecondaryTap != null && node.onSecondaryTap!.isActive)
    'onSecondaryTap': node.onSecondaryTap!.toJson(),
  if (node.onMiddleTap != null && node.onMiddleTap!.isActive)
    'onMiddleTap': node.onMiddleTap!.toJson(),
  if (node.onDoubleTap != null && node.onDoubleTap!.isActive)
    'onDoubleTap': node.onDoubleTap!.toJson(),
  if (node.onLongPress != null && node.onLongPress!.isActive)
    'onLongPress': node.onLongPress!.toJson(),
  if (node.onChanged != null && node.onChanged!.isActive)
    'onChanged': node.onChanged!.toJson(),
  if (node.onScrollUp != null && node.onScrollUp!.isActive)
    'onScrollUp': node.onScrollUp!.toJson(),
  if (node.onScrollDown != null && node.onScrollDown!.isActive)
    'onScrollDown': node.onScrollDown!.toJson(),
  if (node.onSubmit != null && node.onSubmit!.isActive)
    'onSubmit': node.onSubmit!.toJson(),
  if (node.onHoverEnter != null && node.onHoverEnter!.isActive)
    'onHoverEnter': node.onHoverEnter!.toJson(),
  if (node.onHoverExit != null && node.onHoverExit!.isActive)
    'onHoverExit': node.onHoverExit!.toJson(),
  if (node.onPointerDown != null && node.onPointerDown!.isActive)
    'onPointerDown': node.onPointerDown!.toJson(),
  if (node.onPointerMove != null && node.onPointerMove!.isActive)
    'onPointerMove': node.onPointerMove!.toJson(),
  if (node.onPointerUp != null && node.onPointerUp!.isActive)
    'onPointerUp': node.onPointerUp!.toJson(),
  if (node.onHover != null && node.onHover!.isActive)
    'onHover': node.onHover!.toJson(),
  if (node.onDrop != null && node.onDrop!.isActive)
    'onDrop': node.onDrop!.toJson(),
  if (node.mimeTypes.isNotEmpty) 'mimeTypes': node.mimeTypes,
  if (node.dragSource != null && node.dragSource!.isNotEmpty)
    'dragSource': node.dragSource,
  if (node.commands.isNotEmpty)
    'commands': <Map<String, Object?>>[
      for (final c in node.commands) c.toJson(),
    ],
  if (node.contextMenu.isNotEmpty)
    'contextMenu': <Map<String, Object?>>[
      for (final m in node.contextMenu) m.toJson(),
    ],
  if (node.shortcuts.isNotEmpty)
    'shortcuts': <Map<String, Object?>>[
      for (final s in node.shortcuts) s.toJson(),
    ],
  if (node.placeholder.isNotEmpty) 'placeholder': node.placeholder,
  if (node.value.isNotEmpty) 'value': node.value,
  if (node.direction != 'vertical') 'direction': node.direction,
  if (node.maxHeight != null) 'maxHeight': node.maxHeight,
  if (node.opacity != null) 'opacity': node.opacity,
  if (node.shape != 'rect') 'shape': node.shape,
  if (node.tabularFigures) 'tabularFigures': true,
  if (node.letterSpacing != null) 'letterSpacing': node.letterSpacing,
  if (node.maxLines != null) 'maxLines': node.maxLines,
  if (node.multiline) 'multiline': true,
  if (node.readOnly) 'readOnly': true,
  if (node.autofocus) 'autofocus': true,
  if (node.obscureText) 'obscureText': true,
  if (node.stickToBottom) 'stickToBottom': true,
  if (node.tooltip.isNotEmpty) 'tooltip': node.tooltip,
  if (node.options.isNotEmpty) 'options': node.options,
  if (node.selectedValue.isNotEmpty) 'selectedValue': node.selectedValue,
  if (node.translateX != null) 'translateX': node.translateX,
  if (node.translateY != null) 'translateY': node.translateY,
  if (node.scale != null) 'scale': node.scale,
  if (node.rotation != null) 'rotation': node.rotation,
  if (node.animate != null && node.animate!.isNotEmpty)
    'animate': node.animate,
  if (node.atomId.isNotEmpty) 'atomId': node.atomId,
  if (node.atomOptions.isNotEmpty) 'atomOptions': node.atomOptions,
  if (node.children.isNotEmpty)
    'children': <Map<String, Object?>>[
      for (final child in node.children) child.toJson(),
    ],
  if (node.popoverContent != null)
    'popoverContent': node.popoverContent!.toJson(),
  if (node.itemTemplate != null) 'itemTemplate': node.itemTemplate!.toJson(),
};

KitModNode modNodeFromJson(
  Object? raw, {
  int depth = 0,
  String fallbackId = 'node',
}) {
  if (raw is! Map || depth > 16) {
    return KitModNode(id: fallbackId, kind: KitModNodeKind.column);
  }
  double? numOpt(Object? v) => v is num && v.isFinite ? v.toDouble() : null;
  int? rgbOpt(Object? v) =>
      v is num && v.isFinite ? v.toInt() & 0x00ffffff : null;
  List<String> strList(Object? v) => v is List
      ? List<String>.unmodifiable(<String>[
          for (final item in v)
            if (item is String && item.trim().isNotEmpty) item.trim(),
        ])
      : const <String>[];
  Map<String, Object?>? mapOpt(Object? v) => v is Map
      ? Map<String, Object?>.unmodifiable(<String, Object?>{
          for (final e in v.entries)
            if (e.key is String) e.key as String: e.value,
        })
      : null;
  List<Map<String, Object?>> optionsList(Object? v) {
    if (v is! List) return const <Map<String, Object?>>[];
    final out = <Map<String, Object?>>[];
    for (final item in v) {
      if (item is Map) {
        out.add(
          Map<String, Object?>.unmodifiable(<String, Object?>{
            for (final e in item.entries)
              if (e.key is String) e.key as String: e.value,
          }),
        );
      } else if (item is String && item.isNotEmpty) {
        out.add(
          Map<String, Object?>.unmodifiable(<String, Object?>{
            'value': item,
            'label': item,
          }),
        );
      }
    }
    return List<Map<String, Object?>>.unmodifiable(out);
  }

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
        modNodeFromJson(
          entry,
          depth: depth + 1,
          fallbackId: '${resolvedId}_$idx',
        ),
      );
      idx++;
    }
  }
  final rawBarStyle = raw['barStyle'] ?? raw['style'];
  final barStyle = rawBarStyle == 'wavy'
      ? 'wavy'
      : (rawBarStyle == 'm3Expressive' ? 'm3Expressive' : 'solid');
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
    seriesExpr: raw['seriesExpr'] is String ? raw['seriesExpr'] as String : '',
    seriesExprs: strList(raw['seriesExprs']),
    seriesColors: strList(raw['seriesColors']),
    barStyle: barStyle,
    orientation: orientation,
    quarterTurns: quarterTurns,
    fontSize: numOpt(raw['fontSize']),
    fontWeight:
        raw['fontWeight'] is String ? raw['fontWeight'] as String : 'normal',
    fontFamily:
        raw['fontFamily'] is String ? (raw['fontFamily'] as String).trim() : '',
    textShadow: mapOpt(raw['textShadow']),
    colorRole:
        raw['colorRole'] is String ? raw['colorRole'] as String : 'primary',
    customColorRgb: rgbOpt(raw['customColorRgb']),
    bgRole: raw['bgRole'] is String ? raw['bgRole'] as String : 'none',
    customBgRgb: rgbOpt(raw['customBgRgb']),
    gradient: mapOpt(raw['gradient']),
    bevel: mapOpt(raw['bevel']),
    cornerRadii: raw['cornerRadii'] is List && (raw['cornerRadii'] as List).length == 4
        ? List<double>.unmodifiable(<double>[
            for (final v in raw['cornerRadii'] as List)
              v is num && v.isFinite ? v.toDouble().clamp(0.0, 128.0) : 0.0,
          ])
        : const <double>[],
    boxShadow: mapOpt(raw['boxShadow']),
    nineSlice: mapOpt(raw['nineSlice']),
    stateStyles: mapOpt(raw['stateStyles']),
    borderWidth: numOpt(raw['borderWidth']),
    borderColorRole:
        raw['borderColorRole'] is String ? raw['borderColorRole'] as String : '',
    glassProfile:
        raw['glassProfile'] is String ? raw['glassProfile'] as String : '',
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
    onPointerDown: KitModAction.fromJson(raw['onPointerDown']),
    onPointerMove: KitModAction.fromJson(raw['onPointerMove']),
    onPointerUp: KitModAction.fromJson(raw['onPointerUp']),
    onHover: KitModAction.fromJson(raw['onHover']),
    onDrop: KitModAction.fromJson(raw['onDrop']),
    mimeTypes: strList(raw['mimeTypes']),
    dragSource: mapOpt(raw['dragSource']),
    commands: parseCanvasCommands(raw['commands']),
    contextMenu: parseContextMenuItems(raw['contextMenu']),
    shortcuts: parseShortcutSpecs(raw['shortcuts']),
    placeholder:
        raw['placeholder'] is String ? raw['placeholder'] as String : '',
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
    obscureText: raw['obscureText'] == true,
    stickToBottom: raw['stickToBottom'] == true,
    tooltip: raw['tooltip'] is String ? raw['tooltip'] as String : '',
    options: optionsList(raw['options']),
    selectedValue:
        raw['selectedValue'] is String ? raw['selectedValue'] as String : '',
    translateX: numOpt(raw['translateX']),
    translateY: numOpt(raw['translateY']),
    scale: numOpt(raw['scale']),
    rotation: numOpt(raw['rotation']),
    animate: mapOpt(raw['animate']),
    atomId: raw['atomId'] is String ? raw['atomId'] as String : '',
    atomOptions: mapOpt(raw['atomOptions']) ?? const <String, Object?>{},
    children: List<KitModNode>.unmodifiable(children),
    popoverContent: raw['popoverContent'] is Map
        ? modNodeFromJson(
            raw['popoverContent'],
            depth: depth + 1,
            fallbackId: '${resolvedId}_popover',
          )
        : null,
    itemTemplate: raw['itemTemplate'] is Map
        ? modNodeFromJson(
            raw['itemTemplate'],
            depth: depth + 1,
            fallbackId: '${resolvedId}_item',
          )
        : null,
  );
}
