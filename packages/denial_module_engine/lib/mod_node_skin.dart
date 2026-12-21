/// Rich declarative skinning primitives for [KitModNode]: multi-stop linear and
/// radial gradients, 3D raised/sunken bevels, per-corner radii, drop shadows and
/// glows, 9-slice bitmap backgrounds, text shadows, and native 120fps hover,
/// pressed, and active state styling.
library;

import 'dart:io' show File;
import 'dart:math' as math;

import 'package:denial_design/kit_style.dart';
import 'package:flutter/widgets.dart';

import 'mod_eval.dart';
import 'mod_node_style.dart';
import 'mod_schema.dart';

Color? _parseSkinColor(
  BuildContext context,
  Object? raw,
  Map<String, Object?> ctx,
) {
  if (raw is int) return Color(raw & 0xFFFFFFFF);
  if (raw is! String || raw.trim().isEmpty) return null;
  final s = evalKitModTemplate(raw, ctx).trim();
  return resolveKitModHctOrHexColor(s, ctx) ??
      resolveKitModColor(context, s, null, ctx);
}

/// Resolves per-corner [BorderRadius] from `cornerRadii` (`[tl, tr, br, bl]`)
/// or uniform `radius`.
BorderRadius resolveKitModBorderRadius(
  KitModNode node,
  KitStyle style, {
  required double defaultRadius,
  Map<String, Object?>? stateOverride,
}) {
  final rawRadii = stateOverride?['cornerRadii'] ?? node.cornerRadii;
  if (rawRadii is List && rawRadii.length == 4) {
    double r(int i) => rawRadii[i] is num && (rawRadii[i] as num).isFinite
        ? (rawRadii[i] as num).toDouble().clamp(0.0, 128.0).toDouble()
        : 0.0;
    return BorderRadius.only(
      topLeft: Radius.circular(r(0)),
      topRight: Radius.circular(r(1)),
      bottomRight: Radius.circular(r(2)),
      bottomLeft: Radius.circular(r(3)),
    );
  }
  final rawUniform = stateOverride?['radius'];
  final rad = rawUniform is num && rawUniform.isFinite
      ? rawUniform.toDouble()
      : (node.radius ?? defaultRadius);
  final resolved = node.atomOptions['exactRadius'] == true
      ? rad
      : style.corner(rad);
  return BorderRadius.circular(resolved);
}

/// Resolves a multi-stop linear or radial [Gradient] from a pure-data map.
Gradient? resolveKitModGradient(
  BuildContext context,
  Object? raw,
  Map<String, Object?> ctx,
) {
  if (raw is! Map) return null;
  final rawColors = raw['colors'];
  if (rawColors is! List || rawColors.length < 2) return null;
  final colors = <Color>[];
  for (final c in rawColors) {
    final parsed = _parseSkinColor(context, c, ctx);
    if (parsed != null) colors.add(parsed);
  }
  if (colors.length < 2) return null;
  List<double>? stops;
  if (raw['stops'] is List && (raw['stops'] as List).length == colors.length) {
    final s = <double>[];
    var ok = true;
    for (final v in raw['stops'] as List) {
      if (v is! num || !v.isFinite) {
        ok = false;
        break;
      }
      s.add(v.toDouble().clamp(0.0, 1.0).toDouble());
    }
    if (ok) stops = s;
  }
  final type = raw['type']?.toString().toLowerCase() ?? 'linear';
  if (type == 'radial') {
    final radius = (raw['radius'] as num?)?.toDouble().clamp(0.1, 3.0) ?? 0.7;
    final cx = (raw['centerX'] as num?)?.toDouble().clamp(-1.0, 1.0) ?? 0.0;
    final cy = (raw['centerY'] as num?)?.toDouble().clamp(-1.0, 1.0) ?? 0.0;
    return RadialGradient(
      center: Alignment(cx, cy),
      radius: radius,
      colors: colors,
      stops: stops,
    );
  }
  final angleDeg = (raw['angle'] ?? raw['angleDeg']) is num
      ? ((raw['angle'] ?? raw['angleDeg']) as num).toDouble()
      : 90.0;
  final rad = angleDeg * math.pi / 180.0;
  final dx = math.cos(rad);
  final dy = math.sin(rad);
  return LinearGradient(
    begin: Alignment(-dx, -dy),
    end: Alignment(dx, dy),
    colors: colors,
    stops: stops,
  );
}

/// Resolves a classic 3D raised/sunken [Border] bevel (`highlight`, `shadow`,
/// `width`, `inset`).
BoxBorder? resolveKitModBevelBorder(
  BuildContext context,
  Object? raw,
  Map<String, Object?> ctx,
) {
  if (raw is! Map) return null;
  final w = (raw['width'] as num?)?.toDouble().clamp(0.5, 8.0) ?? 1.5;
  final inset = raw['inset'] == true;
  final hi =
      _parseSkinColor(context, raw['highlight'], ctx) ??
      const Color(0xCCFFFFFF);
  final sh =
      _parseSkinColor(context, raw['shadow'], ctx) ?? const Color(0x99000000);
  final topLeft = inset ? sh : hi;
  final bottomRight = inset ? hi : sh;
  return Border(
    top: BorderSide(color: topLeft, width: w),
    left: BorderSide(color: topLeft, width: w),
    right: BorderSide(color: bottomRight, width: w),
    bottom: BorderSide(color: bottomRight, width: w),
  );
}

/// Resolves one or more [BoxShadow] entries from a pure-data shadow map.
List<BoxShadow>? resolveKitModBoxShadows(
  BuildContext context,
  Object? raw,
  Map<String, Object?> ctx,
) {
  if (raw is! Map) return null;
  final color = _parseSkinColor(context, raw['color'], ctx);
  if (color == null) return null;
  final blur = (raw['blur'] as num?)?.toDouble().clamp(0.0, 64.0) ?? 8.0;
  final spread = (raw['spread'] as num?)?.toDouble().clamp(-16.0, 32.0) ?? 0.0;
  final dx = (raw['offsetX'] as num?)?.toDouble().clamp(-48.0, 48.0) ?? 0.0;
  final dy = (raw['offsetY'] as num?)?.toDouble().clamp(-48.0, 48.0) ?? 2.0;
  return <BoxShadow>[
    BoxShadow(
      color: color,
      blurRadius: blur,
      spreadRadius: spread,
      offset: Offset(dx, dy),
    ),
  ];
}

/// Resolves optional [TextStyle.shadows] from `node.textShadow`.
List<Shadow>? resolveKitModTextShadows(
  BuildContext context,
  Map<String, Object?>? raw,
  Map<String, Object?> ctx,
) {
  if (raw == null || raw.isEmpty) return null;
  final color = _parseSkinColor(context, raw['color'], ctx);
  if (color == null) return null;
  final blur = (raw['blur'] as num?)?.toDouble().clamp(0.0, 32.0) ?? 0.0;
  final dx = (raw['offsetX'] as num?)?.toDouble().clamp(-16.0, 16.0) ?? 0.0;
  final dy = (raw['offsetY'] as num?)?.toDouble().clamp(-16.0, 16.0) ?? 1.0;
  return <Shadow>[
    Shadow(color: color, blurRadius: blur, offset: Offset(dx, dy)),
  ];
}

/// Builds a 9-slice bitmap background layer from `node.nineSlice`.
Widget? buildKitModNineSliceLayer(
  Object? raw,
  Map<String, Object?> ctx,
) {
  if (raw is! Map) return null;
  final rawPath = raw['image']?.toString().trim() ?? '';
  if (rawPath.isEmpty) return null;
  final evaluated = evalKitModTemplate(rawPath, ctx).trim();
  final resolved = KitModAssetResolver.resolveUrlOrPath(evaluated) ?? evaluated;
  final filePath = resolved.startsWith('file://')
      ? resolved.substring(7)
      : resolved;
  final file = File(filePath);
  if (!file.existsSync()) return null;
  final left = (raw['left'] as num?)?.toDouble();
  final top = (raw['top'] as num?)?.toDouble();
  final right = (raw['right'] as num?)?.toDouble();
  final bottom = (raw['bottom'] as num?)?.toDouble();
  final hasSlice = left != null && top != null && right != null && bottom != null;
  return Image.file(
    file,
    fit: BoxFit.fill,
    filterQuality: FilterQuality.medium,
    centerSlice: hasSlice ? Rect.fromLTRB(left, top, right, bottom) : null,
    errorBuilder: (_, _, _) => const SizedBox.shrink(),
  );
}

/// Returns true when [node] uses any rich skinning property beyond simple solid
/// `bgRole` / uniform `border`.
bool nodeHasRichSkin(KitModNode node) =>
    (node.gradient != null && node.gradient!.isNotEmpty) ||
    (node.bevel != null && node.bevel!.isNotEmpty) ||
    node.cornerRadii.length == 4 ||
    (node.boxShadow != null && node.boxShadow!.isNotEmpty) ||
    (node.nineSlice != null && node.nineSlice!.isNotEmpty) ||
    (node.stateStyles != null && node.stateStyles!.isNotEmpty);

/// Wraps [child] in a decorated box supporting gradients, 3D bevels, per-corner
/// radii, shadows, 9-slice skins, and native hover/pressed/active state styles.
Widget buildKitModSkinnedBox(
  BuildContext context, {
  required KitModNode node,
  required Map<String, Object?> ctx,
  required Widget child,
  required Color? baseBg,
  required BoxBorder? baseBorder,
  required bool isBar,
  required bool isSelfSized,
  required bool interactive,
}) {
  final hasStates =
      node.stateStyles != null && node.stateStyles!.isNotEmpty && interactive;
  if (!hasStates) {
    return _paintSkinnedBox(
      context,
      node: node,
      ctx: ctx,
      child: child,
      baseBg: baseBg,
      baseBorder: baseBorder,
      isBar: isBar,
      isSelfSized: isSelfSized,
      statePatch: _resolvePassiveStatePatch(node, ctx),
    );
  }
  return _KitModStatefulSkinBox(
    node: node,
    ctx: ctx,
    baseBg: baseBg,
    baseBorder: baseBorder,
    isBar: isBar,
    isSelfSized: isSelfSized,
    child: child,
  );
}

Map<String, Object?>? _resolvePassiveStatePatch(
  KitModNode node,
  Map<String, Object?> ctx,
) {
  final styles = node.stateStyles;
  if (styles == null || styles.isEmpty) return null;
  final item = ctx['item'];
  final isActive =
      (item is Map && item['active'] == true) ||
      (node.valueExpr.isNotEmpty && evalKitModBool(node.valueExpr, ctx));
  final key = isActive ? 'active' : 'inactive';
  final patch = styles[key];
  if (patch is Map) {
    return <String, Object?>{
      for (final e in patch.entries)
        if (e.key is String) e.key as String: e.value,
    };
  }
  return null;
}

Widget _paintSkinnedBox(
  BuildContext context, {
  required KitModNode node,
  required Map<String, Object?> ctx,
  required Widget child,
  required Color? baseBg,
  required BoxBorder? baseBorder,
  required bool isBar,
  required bool isSelfSized,
  Map<String, Object?>? statePatch,
}) {
  final style = KitStyle.of(context);
  final radius = resolveKitModBorderRadius(
    node,
    style,
    defaultRadius: isBar ? 10 : 12,
    stateOverride: statePatch,
  );
  final gradient = resolveKitModGradient(
    context,
    statePatch?['gradient'] ?? node.gradient,
    ctx,
  );
  final bevel = resolveKitModBevelBorder(
    context,
    statePatch?['bevel'] ?? node.bevel,
    ctx,
  );
  final shadows = resolveKitModBoxShadows(
    context,
    statePatch?['boxShadow'] ?? node.boxShadow,
    ctx,
  );
  final nineSlice = buildKitModNineSliceLayer(
    statePatch?['nineSlice'] ?? node.nineSlice,
    ctx,
  );
  final stateBg = statePatch != null && statePatch.containsKey('bg')
      ? _parseSkinColor(context, statePatch['bg'], ctx)
      : baseBg;
  final effectiveBorder = bevel ?? baseBorder;

  Widget body = node.padding > 0
      ? Padding(padding: EdgeInsets.all(node.padding), child: child)
      : child;

  if (nineSlice != null) {
    body = ClipRRect(
      borderRadius: radius,
      child: Stack(
        fit: StackFit.passthrough,
        children: <Widget>[
          Positioned.fill(child: nineSlice),
          body,
        ],
      ),
    );
  }

  final hasDeco =
      gradient != null ||
      stateBg != null ||
      effectiveBorder != null ||
      shadows != null;

  Widget out = Container(
    width: isSelfSized ? null : node.width,
    height: isSelfSized ? null : node.height,
    decoration: hasDeco
        ? BoxDecoration(
            color: gradient == null ? stateBg : null,
            gradient: gradient,
            border: effectiveBorder,
            borderRadius: radius,
            boxShadow: shadows,
          )
        : null,
    child: body,
  );

  final stateOpacity = (statePatch?['opacity'] as num?)?.toDouble();
  if (stateOpacity != null && stateOpacity >= 0 && stateOpacity < 1) {
    out = Opacity(opacity: stateOpacity.clamp(0.0, 1.0), child: out);
  }
  return out;
}

class _KitModStatefulSkinBox extends StatefulWidget {
  const _KitModStatefulSkinBox({
    required this.node,
    required this.ctx,
    required this.baseBg,
    required this.baseBorder,
    required this.isBar,
    required this.isSelfSized,
    required this.child,
  });

  final KitModNode node;
  final Map<String, Object?> ctx;
  final Color? baseBg;
  final BoxBorder? baseBorder;
  final bool isBar;
  final bool isSelfSized;
  final Widget child;

  @override
  State<_KitModStatefulSkinBox> createState() => _KitModStatefulSkinBoxState();
}

class _KitModStatefulSkinBoxState extends State<_KitModStatefulSkinBox> {
  bool _hovered = false;
  bool _pressed = false;

  Map<String, Object?>? _resolveMergedPatch() {
    final styles = widget.node.stateStyles;
    if (styles == null || styles.isEmpty) return null;
    final merged = <String, Object?>{};
    void apply(String key) {
      final m = styles[key];
      if (m is Map) {
        for (final e in m.entries) {
          if (e.key is String) merged[e.key as String] = e.value;
        }
      }
    }

    final passive = _resolvePassiveStatePatch(widget.node, widget.ctx);
    if (passive != null) merged.addAll(passive);
    if (_hovered) apply('hover');
    if (_pressed) apply('pressed');
    return merged.isEmpty ? null : merged;
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => setState(() => _pressed = true),
        onPointerUp: (_) => setState(() => _pressed = false),
        onPointerCancel: (_) => setState(() => _pressed = false),
        child: _paintSkinnedBox(
          context,
          node: widget.node,
          ctx: widget.ctx,
          child: widget.child,
          baseBg: widget.baseBg,
          baseBorder: widget.baseBorder,
          isBar: widget.isBar,
          isSelfSized: widget.isSelfSized,
          statePatch: _resolveMergedPatch(),
        ),
      ),
    );
  }
}
