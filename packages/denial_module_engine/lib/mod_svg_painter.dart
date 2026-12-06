/// Lightweight pure-Flutter SVG vector renderer for pack assets & `.svg` URLs
/// without adding external `flutter_svg` package dependencies.
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Parses an SVG document string into scalable vector shapes (`viewBox`, `<g>`,
/// `<path d>`, `<rect>`, `<circle>`, `<ellipse>`, `<line>`, `<polyline>`,
/// `<polygon>`) and paints them crisp at any size with `currentColor` support.
class KitModSvgView extends StatefulWidget {
  const KitModSvgView({
    super.key,
    required this.source,
    required this.color,
    required this.width,
    required this.height,
    this.fallback,
  });

  final String source;
  final Color color;
  final double width;
  final double height;
  final Widget? fallback;

  @override
  State<KitModSvgView> createState() => _KitModSvgViewState();
}

class _KitModSvgViewState extends State<KitModSvgView> {
  ParsedSvgDocument? _doc;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(KitModSvgView old) {
    super.didUpdateWidget(old);
    if (old.source != widget.source) _load();
  }

  Future<void> _load() async {
    final src = widget.source.trim();
    if (src.isEmpty) {
      if (mounted) setState(() => _doc = null);
      return;
    }
    if (src.startsWith('<svg')) {
      final parsed = ParsedSvgDocument.parse(src);
      if (mounted) setState(() => _doc = parsed);
      return;
    }
    try {
      final f = File(src);
      if (!await f.exists()) {
        if (mounted) setState(() => _doc = null);
        return;
      }
      final text = await f.readAsString();
      final parsed = ParsedSvgDocument.parse(text);
      if (mounted) setState(() => _doc = parsed);
    } on Object {
      if (mounted) setState(() => _doc = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final doc = _doc;
    if (doc == null || doc.shapes.isEmpty) {
      return widget.fallback ?? SizedBox(width: widget.width, height: widget.height);
    }
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _SvgDocPainter(doc: doc, currentColor: widget.color),
        ),
      ),
    );
  }
}

class SvgShapeNode {
  const SvgShapeNode({
    required this.path,
    required this.fillColor,
    required this.strokeColor,
    required this.strokeWidth,
    required this.opacity,
    this.useCurrentColorFill = false,
    this.useCurrentColorStroke = false,
  });

  final Path path;
  final Color? fillColor;
  final Color? strokeColor;
  final double strokeWidth;
  final double opacity;
  final bool useCurrentColorFill;
  final bool useCurrentColorStroke;
}

class ParsedSvgDocument {
  const ParsedSvgDocument({required this.viewBox, required this.shapes});

  final Rect viewBox;
  final List<SvgShapeNode> shapes;

  static ParsedSvgDocument? parse(String xml) {
    final svgTag = RegExp(r'<svg\b([^>]*)>', caseSensitive: false).firstMatch(xml);
    if (svgTag == null) return null;
    final svgAttrs = _parseAttrs(svgTag.group(1) ?? '');
    final viewBox = _parseViewBox(svgAttrs) ?? const Rect.fromLTWH(0, 0, 24, 24);
    final shapes = <SvgShapeNode>[];

    // Tokenize tags (`<g ...>`, `</g>`, and self-closing or paired primitives).
    final tagRe = RegExp(r'<\s*(/?)([a-zA-Z0-9:_-]+)([^>]*?)(/?)\s*>');
    final transformStack = <Matrix4>[Matrix4.identity()];

    for (final m in tagRe.allMatches(xml)) {
      final isClosing = m.group(1) == '/';
      final tag = (m.group(2) ?? '').toLowerCase();
      final attrsRaw = m.group(3) ?? '';
      final selfClosing = m.group(4) == '/';

      if (tag == 'g') {
        if (isClosing) {
          if (transformStack.length > 1) transformStack.removeLast();
        } else if (!selfClosing) {
          final attrs = _parseAttrs(attrsRaw);
          final local = _parseTransform(attrs['transform']);
          transformStack.add(transformStack.last.multiplied(local));
        }
        continue;
      }
      if (isClosing) continue;

      final attrs = _parseAttrs(attrsRaw);
      final basePath = _shapePathForTag(tag, attrs);
      if (basePath == null) continue;
      final localTx = _parseTransform(attrs['transform']);
      final combinedTx = transformStack.last.multiplied(localTx);
      final finalPath = basePath.transform(combinedTx.storage);

      final rawFill = attrs['fill']?.trim() ?? 'currentColor';
      final rawStroke = attrs['stroke']?.trim() ?? 'none';
      final sw = double.tryParse(attrs['stroke-width'] ?? '') ?? 1.5;
      final op = (double.tryParse(attrs['opacity'] ?? '') ?? 1.0).clamp(0.0, 1.0);

      final fillIsCurrent = rawFill.toLowerCase() == 'currentcolor';
      final strokeIsCurrent = rawStroke.toLowerCase() == 'currentcolor';
      final fillColor = rawFill == 'none' || fillIsCurrent
          ? null
          : (_parseCssColor(rawFill) ?? const Color(0xff000000));
      final strokeColor = rawStroke == 'none' || strokeIsCurrent
          ? null
          : _parseCssColor(rawStroke);

      shapes.add(
        SvgShapeNode(
          path: finalPath,
          fillColor: fillColor,
          strokeColor: strokeColor,
          strokeWidth: sw,
          opacity: op,
          useCurrentColorFill: fillIsCurrent,
          useCurrentColorStroke: strokeIsCurrent,
        ),
      );
    }

    return ParsedSvgDocument(viewBox: viewBox, shapes: shapes);
  }
}

class _SvgDocPainter extends CustomPainter {
  const _SvgDocPainter({required this.doc, required this.currentColor});

  final ParsedSvgDocument doc;
  final Color currentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final vb = doc.viewBox;
    if (vb.width <= 0 || vb.height <= 0 || size.isEmpty) return;
    final scale = math.min(size.width / vb.width, size.height / vb.height);
    final dx = (size.width - vb.width * scale) / 2;
    final dy = (size.height - vb.height * scale) / 2;
    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(scale, scale);
    canvas.translate(-vb.left, -vb.top);

    for (final s in doc.shapes) {
      final fill = s.useCurrentColorFill ? currentColor : s.fillColor;
      if (fill != null) {
        canvas.drawPath(
          s.path,
          Paint()
            ..style = PaintingStyle.fill
            ..color = fill.withValues(alpha: fill.a * s.opacity)
            ..isAntiAlias = true,
        );
      }
      final stroke = s.useCurrentColorStroke ? currentColor : s.strokeColor;
      if (stroke != null) {
        canvas.drawPath(
          s.path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = s.strokeWidth
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = stroke.withValues(alpha: stroke.a * s.opacity)
            ..isAntiAlias = true,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SvgDocPainter old) =>
      old.doc != doc || old.currentColor != currentColor;
}

Map<String, String> _parseAttrs(String raw) {
  final map = <String, String>{};
  final re = RegExp(r'''([a-zA-Z0-9_-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')''');
  for (final m in re.allMatches(raw)) {
    map[m.group(1)!.toLowerCase()] = m.group(2) ?? m.group(3) ?? '';
  }
  return map;
}

Rect? _parseViewBox(Map<String, String> attrs) {
  final vb = attrs['viewbox'];
  if (vb != null) {
    final nums = _parseNums(vb);
    if (nums.length == 4 && nums[2] > 0 && nums[3] > 0) {
      return Rect.fromLTWH(nums[0], nums[1], nums[2], nums[3]);
    }
  }
  final w = double.tryParse((attrs['width'] ?? '').replaceAll('px', '').trim());
  final h = double.tryParse((attrs['height'] ?? '').replaceAll('px', '').trim());
  if (w != null && h != null && w > 0 && h > 0) {
    return Rect.fromLTWH(0, 0, w, h);
  }
  return null;
}

Matrix4 _parseTransform(String? raw) {
  final mat = Matrix4.identity();
  if (raw == null || raw.trim().isEmpty) return mat;
  final re = RegExp(r'([a-zA-Z]+)\s*\(([^)]*)\)');
  for (final m in re.allMatches(raw)) {
    final fn = m.group(1)!.toLowerCase();
    final args = _parseNums(m.group(2) ?? '');
    if (fn == 'translate' && args.isNotEmpty) {
      mat.translateByDouble(args[0], args.length > 1 ? args[1] : 0.0, 0.0, 1.0);
    } else if (fn == 'scale' && args.isNotEmpty) {
      mat.scaleByDouble(args[0], args.length > 1 ? args[1] : args[0], 1.0, 1.0);
    } else if (fn == 'rotate' && args.isNotEmpty) {
      final rad = args[0] * math.pi / 180.0;
      if (args.length >= 3) {
        mat.translateByDouble(args[1], args[2], 0.0, 1.0);
        mat.rotateZ(rad);
        mat.translateByDouble(-args[1], -args[2], 0.0, 1.0);
      } else {
        mat.rotateZ(rad);
      }
    }
  }
  return mat;
}

Path? _shapePathForTag(String tag, Map<String, String> a) {
  double d(String k, [double fb = 0]) => double.tryParse(a[k] ?? '') ?? fb;
  switch (tag) {
    case 'path':
      return parseSvgPathData(a['d'] ?? '');
    case 'rect':
      final w = d('width');
      final h = d('height');
      if (w <= 0 || h <= 0) return null;
      final rx = d('rx', d('ry'));
      final rect = Rect.fromLTWH(d('x'), d('y'), w, h);
      return rx > 0
          ? (Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(rx))))
          : (Path()..addRect(rect));
    case 'circle':
      final r = d('r');
      if (r <= 0) return null;
      return Path()..addOval(Rect.fromCircle(center: Offset(d('cx'), d('cy')), radius: r));
    case 'ellipse':
      final rx = d('rx');
      final ry = d('ry');
      if (rx <= 0 || ry <= 0) return null;
      return Path()
        ..addOval(Rect.fromCenter(center: Offset(d('cx'), d('cy')), width: rx * 2, height: ry * 2));
    case 'line':
      return Path()
        ..moveTo(d('x1'), d('y1'))
        ..lineTo(d('x2'), d('y2'));
    case 'polyline':
    case 'polygon':
      final nums = _parseNums(a['points'] ?? '');
      if (nums.length < 4) return null;
      final p = Path()..moveTo(nums[0], nums[1]);
      for (var i = 2; i + 1 < nums.length; i += 2) {
        p.lineTo(nums[i], nums[i + 1]);
      }
      if (tag == 'polygon') p.close();
      return p;
    default:
      return null;
  }
}

/// Parses standard SVG `<path d="...">` commands (`M/L/H/V/C/S/Q/T/Z`) into [Path].
Path parseSvgPathData(String d) {
  final path = Path();
  if (d.trim().isEmpty) return path;
  final tokRe = RegExp(r'[a-zA-Z]|[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?');
  final tokens = [for (final m in tokRe.allMatches(d)) m.group(0)!];
  var idx = 0;
  var cmd = '';
  var curX = 0.0;
  var curY = 0.0;
  var startX = 0.0;
  var startY = 0.0;
  var lastCx = 0.0;
  var lastCy = 0.0;
  var lastCmd = '';

  bool hasNum() => idx < tokens.length && double.tryParse(tokens[idx]) != null;
  double nextNum() => double.parse(tokens[idx++]);

  while (idx < tokens.length) {
    if (double.tryParse(tokens[idx]) == null) {
      cmd = tokens[idx++];
      if (cmd == 'Z' || cmd == 'z') {
        path.close();
        curX = startX;
        curY = startY;
        lastCmd = cmd;
        continue;
      }
    } else if (cmd == 'M') {
      cmd = 'L';
    } else if (cmd == 'm') {
      cmd = 'l';
    }
    if (!hasNum()) continue;
    switch (cmd) {
      case 'M':
      case 'm':
        final nx = (cmd == 'm' ? curX : 0.0) + nextNum();
        final ny = (cmd == 'm' ? curY : 0.0) + (hasNum() ? nextNum() : 0.0);
        curX = nx;
        curY = ny;
        startX = nx;
        startY = ny;
        path.moveTo(curX, curY);
      case 'L':
      case 'l':
        curX = (cmd == 'l' ? curX : 0.0) + nextNum();
        curY = (cmd == 'l' ? curY : 0.0) + (hasNum() ? nextNum() : 0.0);
        path.lineTo(curX, curY);
      case 'H':
      case 'h':
        curX = (cmd == 'h' ? curX : 0.0) + nextNum();
        path.lineTo(curX, curY);
      case 'V':
      case 'v':
        curY = (cmd == 'v' ? curY : 0.0) + nextNum();
        path.lineTo(curX, curY);
      case 'C':
      case 'c':
        final rel = cmd == 'c';
        final x1 = (rel ? curX : 0.0) + nextNum();
        final y1 = (rel ? curY : 0.0) + nextNum();
        final x2 = (rel ? curX : 0.0) + nextNum();
        final y2 = (rel ? curY : 0.0) + nextNum();
        final x = (rel ? curX : 0.0) + nextNum();
        final y = (rel ? curY : 0.0) + nextNum();
        path.cubicTo(x1, y1, x2, y2, x, y);
        lastCx = x2;
        lastCy = y2;
        curX = x;
        curY = y;
      case 'S':
      case 's':
        final rel = cmd == 's';
        final c1x = (lastCmd == 'C' || lastCmd == 'c' || lastCmd == 'S' || lastCmd == 's')
            ? 2 * curX - lastCx
            : curX;
        final c1y = (lastCmd == 'C' || lastCmd == 'c' || lastCmd == 'S' || lastCmd == 's')
            ? 2 * curY - lastCy
            : curY;
        final x2 = (rel ? curX : 0.0) + nextNum();
        final y2 = (rel ? curY : 0.0) + nextNum();
        final x = (rel ? curX : 0.0) + nextNum();
        final y = (rel ? curY : 0.0) + nextNum();
        path.cubicTo(c1x, c1y, x2, y2, x, y);
        lastCx = x2;
        lastCy = y2;
        curX = x;
        curY = y;
      case 'Q':
      case 'q':
        final rel = cmd == 'q';
        final cx = (rel ? curX : 0.0) + nextNum();
        final cy = (rel ? curY : 0.0) + nextNum();
        final x = (rel ? curX : 0.0) + nextNum();
        final y = (rel ? curY : 0.0) + nextNum();
        path.quadraticBezierTo(cx, cy, x, y);
        lastCx = cx;
        lastCy = cy;
        curX = x;
        curY = y;
      case 'T':
      case 't':
        final rel = cmd == 't';
        final cx = (lastCmd == 'Q' || lastCmd == 'q' || lastCmd == 'T' || lastCmd == 't')
            ? 2 * curX - lastCx
            : curX;
        final cy = (lastCmd == 'Q' || lastCmd == 'q' || lastCmd == 'T' || lastCmd == 't')
            ? 2 * curY - lastCy
            : curY;
        final x = (rel ? curX : 0.0) + nextNum();
        final y = (rel ? curY : 0.0) + nextNum();
        path.quadraticBezierTo(cx, cy, x, y);
        lastCx = cx;
        lastCy = cy;
        curX = x;
        curY = y;
      default:
        // Consume any extra numeric args cleanly so malformed/unsupported cmds don't spin.
        if (hasNum()) nextNum();
    }
    lastCmd = cmd;
  }
  return path;
}

List<double> _parseNums(String raw) => <double>[
  for (final m in RegExp(r'[-+]?(?:\d*\.\d+|\d+\.?)').allMatches(raw))
    double.parse(m.group(0)!),
];

Color? _parseCssColor(String raw) {
  final clean = raw.trim();
  if (clean.startsWith('#')) {
    final hex = clean.substring(1);
    if (hex.length == 3) {
      final r = int.parse('${hex[0]}${hex[0]}', radix: 16);
      final g = int.parse('${hex[1]}${hex[1]}', radix: 16);
      final b = int.parse('${hex[2]}${hex[2]}', radix: 16);
      return Color.fromARGB(255, r, g, b);
    }
    final val = int.tryParse(hex, radix: 16);
    if (val != null) {
      return Color(hex.length <= 6 ? (0xff000000 | val) : val);
    }
  }
  return switch (clean.toLowerCase()) {
    'white' => const Color(0xffffffff),
    'black' => const Color(0xff000000),
    'red' => const Color(0xffff3b30),
    'green' => const Color(0xff30d158),
    'blue' => const Color(0xff0a84ff),
    _ => null,
  };
}
