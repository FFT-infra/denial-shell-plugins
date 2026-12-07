/// Pure-Dart SVG document parser supporting `<svg>`/`<g>` presentation
/// attribute & inline CSS `style` inheritance, 2D affine transforms, primitive
/// shapes, and `file://` URI path normalization.
library;

import 'dart:math' as math;

import 'mod_svg_path_parser.dart';

export 'mod_svg_path_parser.dart';

/// Normalizes a local SVG path or `file://` URI into a plain filesystem path.
String normalizeSvgFilePath(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  if (trimmed.startsWith('file://')) {
    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.scheme == 'file') {
      try {
        return uri.toFilePath();
      } on Object {
        return Uri.decodeFull(trimmed.substring(7));
      }
    }
    return Uri.decodeFull(trimmed.substring(7));
  }
  return trimmed;
}

/// Pure-Dart rectangle.
class SvgRect {
  const SvgRect(this.left, this.top, this.width, this.height);
  final double left;
  final double top;
  final double width;
  final double height;
}

/// Pure-Dart vector shape parsed from an SVG document with fully resolved
/// inherited presentation attributes.
class SvgVectorShape {
  const SvgVectorShape({
    required this.ops,
    required this.fillArgb,
    required this.strokeArgb,
    required this.strokeWidth,
    required this.strokeLineCap,
    required this.strokeLineJoin,
    required this.opacity,
    required this.fillOpacity,
    required this.strokeOpacity,
    this.useCurrentColorFill = false,
    this.useCurrentColorStroke = false,
  });

  final List<SvgPathOp> ops;
  final int? fillArgb;
  final int? strokeArgb;
  final double strokeWidth;
  final String strokeLineCap;
  final String strokeLineJoin;
  final double opacity;
  final double fillOpacity;
  final double strokeOpacity;
  final bool useCurrentColorFill;
  final bool useCurrentColorStroke;
}

/// Pure-Dart parsed SVG tree ready for both Flutter painting and pure-Dart tests.
class ParsedSvgTree {
  const ParsedSvgTree({required this.viewBox, required this.shapes});

  final SvgRect viewBox;
  final List<SvgVectorShape> shapes;

  static ParsedSvgTree? parse(String xml) {
    final svgTag = RegExp(r'<svg\b([^>]*)>', caseSensitive: false).firstMatch(xml);
    if (svgTag == null) return null;
    final rootAttrs = _mergeStyleAttrs(_parseAttrs(svgTag.group(1) ?? ''));
    final viewBox = _parseViewBox(rootAttrs) ?? const SvgRect(0, 0, 24, 24);
    final shapes = <SvgVectorShape>[];

    final rootStyle = _SvgStyleState.fromRoot(rootAttrs);
    final transformStack = <SvgMatrix2D>[SvgMatrix2D.identity];
    final styleStack = <_SvgStyleState>[rootStyle];

    final cleanXml = xml.replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');
    const ignoredContainers = <String>{'defs', 'clippath', 'mask', 'symbol'};
    var skipDepth = 0;

    final tagRe = RegExp(r'<\s*(/?)([a-zA-Z0-9:_-]+)([^>]*?)(/?)\s*>');
    for (final m in tagRe.allMatches(cleanXml)) {
      final isClosing = m.group(1) == '/';
      final tag = (m.group(2) ?? '').toLowerCase();
      final attrsRaw = m.group(3) ?? '';
      final selfClosing = m.group(4) == '/';

      if (ignoredContainers.contains(tag)) {
        if (isClosing) {
          if (skipDepth > 0) skipDepth--;
        } else if (!selfClosing) {
          skipDepth++;
        }
        continue;
      }
      if (skipDepth > 0) continue;

      if (tag == 'svg') continue;
      if (tag == 'g') {
        if (isClosing) {
          if (transformStack.length > 1) transformStack.removeLast();
          if (styleStack.length > 1) styleStack.removeLast();
        } else if (!selfClosing) {
          final attrs = _mergeStyleAttrs(_parseAttrs(attrsRaw));
          final local = _parseTransform(attrs['transform']);
          transformStack.add(transformStack.last.multiply(local));
          styleStack.add(styleStack.last.inherit(attrs));
        }
        continue;
      }
      if (isClosing) continue;

      final attrs = _mergeStyleAttrs(_parseAttrs(attrsRaw));
      final baseOps = _shapeOpsForTag(tag, attrs);
      if (baseOps == null || baseOps.isEmpty) continue;

      final localTx = _parseTransform(attrs['transform']);
      final combinedTx = transformStack.last.multiply(localTx);
      final finalOps = combinedTx.isIdentity
          ? baseOps
          : <SvgPathOp>[for (final op in baseOps) op.transform(combinedTx)];
      final st = styleStack.last.inherit(attrs);

      final rawFill = st.fill.trim();
      final rawStroke = st.stroke.trim();
      final fillLower = rawFill.toLowerCase();
      final strokeLower = rawStroke.toLowerCase();
      final fillIsCurrent = fillLower == 'currentcolor';
      final strokeIsCurrent = strokeLower == 'currentcolor';
      final fillArgb =
          fillLower == 'none' || fillLower == 'transparent' || fillIsCurrent
          ? null
          : (_parseCssColorArgb(rawFill) ?? 0xff000000);
      final strokeArgb =
          strokeLower == 'none' ||
              strokeLower == 'transparent' ||
              strokeIsCurrent
          ? null
          : _parseCssColorArgb(rawStroke);

      shapes.add(
        SvgVectorShape(
          ops: List<SvgPathOp>.unmodifiable(finalOps),
          fillArgb: fillArgb,
          strokeArgb: strokeArgb,
          strokeWidth: st.strokeWidth,
          strokeLineCap: st.strokeLineCap,
          strokeLineJoin: st.strokeLineJoin,
          opacity: st.opacity,
          fillOpacity: st.fillOpacity,
          strokeOpacity: st.strokeOpacity,
          useCurrentColorFill: fillIsCurrent,
          useCurrentColorStroke: strokeIsCurrent,
        ),
      );
    }

    return ParsedSvgTree(
      viewBox: viewBox,
      shapes: List<SvgVectorShape>.unmodifiable(shapes),
    );
  }
}

class _SvgStyleState {
  const _SvgStyleState({
    required this.fill,
    required this.stroke,
    required this.strokeWidth,
    required this.strokeLineCap,
    required this.strokeLineJoin,
    required this.opacity,
    required this.fillOpacity,
    required this.strokeOpacity,
  });

  final String fill;
  final String stroke;
  final double strokeWidth;
  final String strokeLineCap;
  final String strokeLineJoin;
  final double opacity;
  final double fillOpacity;
  final double strokeOpacity;

  static _SvgStyleState fromRoot(Map<String, String> attrs) {
    final hasExplicitFill = attrs.containsKey('fill');
    final hasExplicitStroke = attrs.containsKey('stroke');
    final defaultFill = hasExplicitFill
        ? attrs['fill']!
        : (hasExplicitStroke ? 'none' : 'currentColor');
    final defaultStroke = hasExplicitStroke ? attrs['stroke']! : 'none';
    return _SvgStyleState(
      fill: defaultFill,
      stroke: defaultStroke,
      strokeWidth: _parseStrokeWidth(attrs['stroke-width']) ?? 1.5,
      strokeLineCap: _parseLineCap(attrs['stroke-linecap']) ?? 'round',
      strokeLineJoin: _parseLineJoin(attrs['stroke-linejoin']) ?? 'round',
      opacity: _parseUnitDouble(attrs['opacity']) ?? 1.0,
      fillOpacity: _parseUnitDouble(attrs['fill-opacity']) ?? 1.0,
      strokeOpacity: _parseUnitDouble(attrs['stroke-opacity']) ?? 1.0,
    );
  }

  _SvgStyleState inherit(Map<String, String> attrs) {
    final localOp = _parseUnitDouble(attrs['opacity']);
    return _SvgStyleState(
      fill: _nonInherit(attrs['fill']) ?? fill,
      stroke: _nonInherit(attrs['stroke']) ?? stroke,
      strokeWidth: _parseStrokeWidth(attrs['stroke-width']) ?? strokeWidth,
      strokeLineCap: _parseLineCap(attrs['stroke-linecap']) ?? strokeLineCap,
      strokeLineJoin: _parseLineJoin(attrs['stroke-linejoin']) ?? strokeLineJoin,
      opacity: localOp == null ? opacity : (opacity * localOp).clamp(0.0, 1.0),
      fillOpacity: _parseUnitDouble(attrs['fill-opacity']) ?? fillOpacity,
      strokeOpacity: _parseUnitDouble(attrs['stroke-opacity']) ?? strokeOpacity,
    );
  }

  static String? _nonInherit(String? raw) {
    if (raw == null) return null;
    final clean = raw.trim();
    if (clean.isEmpty || clean.toLowerCase() == 'inherit') return null;
    return clean;
  }

  static double? _parseStrokeWidth(String? raw) {
    if (raw == null) return null;
    final v = double.tryParse(raw.trim().replaceAll('px', '').trim());
    return (v != null && v.isFinite && v >= 0) ? v : null;
  }

  static double? _parseUnitDouble(String? raw) {
    if (raw == null) return null;
    final v = double.tryParse(raw.trim());
    return (v != null && v.isFinite) ? v.clamp(0.0, 1.0) : null;
  }

  static String? _parseLineCap(String? raw) {
    if (raw == null) return null;
    final v = raw.trim().toLowerCase();
    return (v == 'butt' || v == 'round' || v == 'square') ? v : null;
  }

  static String? _parseLineJoin(String? raw) {
    if (raw == null) return null;
    final v = raw.trim().toLowerCase();
    return (v == 'miter' || v == 'round' || v == 'bevel') ? v : null;
  }
}

Map<String, String> _parseAttrs(String raw) {
  final map = <String, String>{};
  final re = RegExp(r'''([a-zA-Z0-9:_-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')''');
  for (final m in re.allMatches(raw)) {
    map[m.group(1)!.toLowerCase()] = m.group(2) ?? m.group(3) ?? '';
  }
  return map;
}

Map<String, String> _mergeStyleAttrs(Map<String, String> attrs) {
  final style = attrs['style'];
  if (style == null || style.trim().isEmpty) return attrs;
  final merged = Map<String, String>.of(attrs);
  for (final decl in style.split(';')) {
    final idx = decl.indexOf(':');
    if (idx <= 0) continue;
    final key = decl.substring(0, idx).trim().toLowerCase();
    final val = decl.substring(idx + 1).trim();
    if (key.isNotEmpty && val.isNotEmpty) merged[key] = val;
  }
  return merged;
}

SvgRect? _parseViewBox(Map<String, String> attrs) {
  final vb = attrs['viewbox'];
  if (vb != null) {
    final nums = _parseNums(vb);
    if (nums.length == 4 && nums[2] > 0 && nums[3] > 0) {
      return SvgRect(nums[0], nums[1], nums[2], nums[3]);
    }
  }
  final w = double.tryParse((attrs['width'] ?? '').replaceAll('px', '').trim());
  final h = double.tryParse((attrs['height'] ?? '').replaceAll('px', '').trim());
  if (w != null && h != null && w > 0 && h > 0) return SvgRect(0, 0, w, h);
  return null;
}

SvgMatrix2D _parseTransform(String? raw) {
  var mat = SvgMatrix2D.identity;
  if (raw == null || raw.trim().isEmpty) return mat;
  final re = RegExp(r'([a-zA-Z]+)\s*\(([^)]*)\)');
  for (final m in re.allMatches(raw)) {
    final fn = m.group(1)!.toLowerCase();
    final args = _parseNums(m.group(2) ?? '');
    if (fn == 'translate' && args.isNotEmpty) {
      mat = mat.multiply(
        SvgMatrix2D.translate(args[0], args.length > 1 ? args[1] : 0.0),
      );
    } else if (fn == 'scale' && args.isNotEmpty) {
      mat = mat.multiply(
        SvgMatrix2D.scale(args[0], args.length > 1 ? args[1] : args[0]),
      );
    } else if (fn == 'rotate' && args.isNotEmpty) {
      mat = mat.multiply(
        SvgMatrix2D.rotate(
          args[0],
          args.length >= 3 ? args[1] : 0.0,
          args.length >= 3 ? args[2] : 0.0,
        ),
      );
    } else if (fn == 'matrix' && args.length >= 6) {
      mat = mat.multiply(
        SvgMatrix2D(args[0], args[1], args[2], args[3], args[4], args[5]),
      );
    }
  }
  return mat;
}

List<SvgPathOp>? _shapeOpsForTag(String tag, Map<String, String> a) {
  double d(String k, [double fb = 0]) => double.tryParse(a[k] ?? '') ?? fb;
  switch (tag) {
    case 'path':
      return parseSvgPathOps(a['d'] ?? '');
    case 'rect':
      final w = d('width');
      final h = d('height');
      if (w <= 0 || h <= 0) return null;
      final x = d('x');
      final y = d('y');
      final rx = math.min(w / 2, d('rx', d('ry')));
      final ry = math.min(h / 2, d('ry', rx));
      if (rx <= 0 || ry <= 0) {
        return <SvgPathOp>[
          SvgPathOp(SvgPathOpKind.moveTo, <double>[x, y]),
          SvgPathOp(SvgPathOpKind.lineTo, <double>[x + w, y]),
          SvgPathOp(SvgPathOpKind.lineTo, <double>[x + w, y + h]),
          SvgPathOp(SvgPathOpKind.lineTo, <double>[x, y + h]),
          const SvgPathOp(SvgPathOpKind.close),
        ];
      }
      const k = 0.5522847498307936;
      final ox = rx * k;
      final oy = ry * k;
      return <SvgPathOp>[
        SvgPathOp(SvgPathOpKind.moveTo, <double>[x + rx, y]),
        SvgPathOp(SvgPathOpKind.lineTo, <double>[x + w - rx, y]),
        SvgPathOp(SvgPathOpKind.cubicTo, <double>[
          x + w - rx + ox, y, x + w, y + ry - oy, x + w, y + ry,
        ]),
        SvgPathOp(SvgPathOpKind.lineTo, <double>[x + w, y + h - ry]),
        SvgPathOp(SvgPathOpKind.cubicTo, <double>[
          x + w, y + h - ry + oy, x + w - rx + ox, y + h, x + w - rx, y + h,
        ]),
        SvgPathOp(SvgPathOpKind.lineTo, <double>[x + rx, y + h]),
        SvgPathOp(SvgPathOpKind.cubicTo, <double>[
          x + rx - ox, y + h, x, y + h - ry + oy, x, y + h - ry,
        ]),
        SvgPathOp(SvgPathOpKind.lineTo, <double>[x, y + ry]),
        SvgPathOp(SvgPathOpKind.cubicTo, <double>[
          x, y + ry - oy, x + rx - ox, y, x + rx, y,
        ]),
        const SvgPathOp(SvgPathOpKind.close),
      ];
    case 'circle':
      final r = d('r');
      return r <= 0 ? null : _ellipseOps(d('cx'), d('cy'), r, r);
    case 'ellipse':
      final rx = d('rx');
      final ry = d('ry');
      return (rx <= 0 || ry <= 0) ? null : _ellipseOps(d('cx'), d('cy'), rx, ry);
    case 'line':
      return <SvgPathOp>[
        SvgPathOp(SvgPathOpKind.moveTo, <double>[d('x1'), d('y1')]),
        SvgPathOp(SvgPathOpKind.lineTo, <double>[d('x2'), d('y2')]),
      ];
    case 'polyline':
    case 'polygon':
      final nums = _parseNums(a['points'] ?? '');
      if (nums.length < 4) return null;
      final ops = <SvgPathOp>[
        SvgPathOp(SvgPathOpKind.moveTo, <double>[nums[0], nums[1]]),
      ];
      for (var i = 2; i + 1 < nums.length; i += 2) {
        ops.add(SvgPathOp(SvgPathOpKind.lineTo, <double>[nums[i], nums[i + 1]]));
      }
      if (tag == 'polygon') ops.add(const SvgPathOp(SvgPathOpKind.close));
      return ops;
    default:
      return null;
  }
}

List<SvgPathOp> _ellipseOps(double cx, double cy, double rx, double ry) {
  const k = 0.5522847498307936;
  final ox = rx * k;
  final oy = ry * k;
  return <SvgPathOp>[
    SvgPathOp(SvgPathOpKind.moveTo, <double>[cx + rx, cy]),
    SvgPathOp(SvgPathOpKind.cubicTo, <double>[
      cx + rx, cy + oy, cx + ox, cy + ry, cx, cy + ry,
    ]),
    SvgPathOp(SvgPathOpKind.cubicTo, <double>[
      cx - ox, cy + ry, cx - rx, cy + oy, cx - rx, cy,
    ]),
    SvgPathOp(SvgPathOpKind.cubicTo, <double>[
      cx - rx, cy - oy, cx - ox, cy - ry, cx, cy - ry,
    ]),
    SvgPathOp(SvgPathOpKind.cubicTo, <double>[
      cx + ox, cy - ry, cx + rx, cy - oy, cx + rx, cy,
    ]),
    const SvgPathOp(SvgPathOpKind.close),
  ];
}

List<double> _parseNums(String raw) => <double>[
  for (final m in RegExp(r'[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?').allMatches(raw))
    double.parse(m.group(0)!),
];

int? _parseCssColorArgb(String raw) {
  final clean = raw.trim();
  if (clean.startsWith('#')) {
    final hex = clean.substring(1);
    if (hex.length == 3) {
      final r = int.tryParse('${hex[0]}${hex[0]}', radix: 16);
      final g = int.tryParse('${hex[1]}${hex[1]}', radix: 16);
      final b = int.tryParse('${hex[2]}${hex[2]}', radix: 16);
      if (r != null && g != null && b != null) {
        return 0xff000000 | (r << 16) | (g << 8) | b;
      }
    }
    if (hex.length == 6) {
      final val = int.tryParse(hex, radix: 16);
      if (val != null) return 0xff000000 | val;
    }
    if (hex.length == 8) {
      final val = int.tryParse(hex, radix: 16);
      if (val != null) {
        final r = (val >> 24) & 0xff;
        final g = (val >> 16) & 0xff;
        final b = (val >> 8) & 0xff;
        final a = val & 0xff;
        return (a << 24) | (r << 16) | (g << 8) | b;
      }
    }
  }
  final rgbMatch = RegExp(
    r'^rgba?\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*,\s*([0-9.]+)(?:\s*,\s*([0-9.]+))?\s*\)$',
    caseSensitive: false,
  ).firstMatch(clean);
  if (rgbMatch != null) {
    final r = (double.tryParse(rgbMatch.group(1)!) ?? 0).round().clamp(0, 255);
    final g = (double.tryParse(rgbMatch.group(2)!) ?? 0).round().clamp(0, 255);
    final b = (double.tryParse(rgbMatch.group(3)!) ?? 0).round().clamp(0, 255);
    final aRaw = rgbMatch.group(4);
    final a = aRaw == null
        ? 255
        : ((double.tryParse(aRaw) ?? 1.0).clamp(0.0, 1.0) * 255).round();
    return (a << 24) | (r << 16) | (g << 8) | b;
  }
  return switch (clean.toLowerCase()) {
    'white' => 0xffffffff,
    'black' => 0xff000000,
    'red' => 0xffff3b30,
    'green' => 0xff30d158,
    'blue' => 0xff0a84ff,
    'yellow' => 0xffffd60a,
    'orange' => 0xffff9f0a,
    'gray' || 'grey' => 0xff8e8e93,
    _ => null,
  };
}
