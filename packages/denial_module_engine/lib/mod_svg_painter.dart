/// Lightweight pure-Flutter SVG vector renderer for pack assets & `.svg` URLs
/// powered by the pure-Dart [ParsedSvgTree] parser (`A`/`a` arcs, `<svg>`/`<g>`
/// style inheritance, transforms, and `file://` path loading).
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'mod_svg_parser.dart';

export 'mod_svg_parser.dart'
    show
        ParsedSvgTree,
        SvgPathOp,
        SvgPathOpKind,
        SvgVectorShape,
        normalizeSvgFilePath,
        parseSvgPathOps,
        svgArcToCubicBeziers;

/// Renders an inline `<svg>...</svg>` string or local `.svg` / `file://` path
/// with crisp vector scaling and `currentColor` inheritance.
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
    if (src.startsWith('<svg') || src.startsWith('<?xml')) {
      final parsed = ParsedSvgDocument.parse(src);
      if (mounted) setState(() => _doc = parsed);
      return;
    }
    try {
      final filePath = normalizeSvgFilePath(src);
      if (filePath.isEmpty) {
        if (mounted) setState(() => _doc = null);
        return;
      }
      final f = File(filePath);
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
      return widget.fallback ??
          SizedBox(width: widget.width, height: widget.height);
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
    this.fillOpacity = 1.0,
    this.strokeOpacity = 1.0,
    this.strokeCap = StrokeCap.round,
    this.strokeJoin = StrokeJoin.round,
    this.useCurrentColorFill = false,
    this.useCurrentColorStroke = false,
  });

  final Path path;
  final Color? fillColor;
  final Color? strokeColor;
  final double strokeWidth;
  final double opacity;
  final double fillOpacity;
  final double strokeOpacity;
  final StrokeCap strokeCap;
  final StrokeJoin strokeJoin;
  final bool useCurrentColorFill;
  final bool useCurrentColorStroke;
}

class ParsedSvgDocument {
  const ParsedSvgDocument({required this.viewBox, required this.shapes});

  final Rect viewBox;
  final List<SvgShapeNode> shapes;

  static ParsedSvgDocument? parse(String xml) {
    final tree = ParsedSvgTree.parse(xml);
    if (tree == null) return null;
    final vb = Rect.fromLTWH(
      tree.viewBox.left,
      tree.viewBox.top,
      tree.viewBox.width,
      tree.viewBox.height,
    );
    final shapes = <SvgShapeNode>[
      for (final s in tree.shapes)
        SvgShapeNode(
          path: _opsToPath(s.ops),
          fillColor: s.fillArgb == null ? null : Color(s.fillArgb!),
          strokeColor: s.strokeArgb == null ? null : Color(s.strokeArgb!),
          strokeWidth: s.strokeWidth,
          opacity: s.opacity,
          fillOpacity: s.fillOpacity,
          strokeOpacity: s.strokeOpacity,
          strokeCap: _toStrokeCap(s.strokeLineCap),
          strokeJoin: _toStrokeJoin(s.strokeLineJoin),
          useCurrentColorFill: s.useCurrentColorFill,
          useCurrentColorStroke: s.useCurrentColorStroke,
        ),
    ];
    return ParsedSvgDocument(
      viewBox: vb,
      shapes: List<SvgShapeNode>.unmodifiable(shapes),
    );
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
        final alpha = (fill.a * s.opacity * s.fillOpacity).clamp(0.0, 1.0);
        canvas.drawPath(
          s.path,
          Paint()
            ..style = PaintingStyle.fill
            ..color = fill.withValues(alpha: alpha)
            ..isAntiAlias = true,
        );
      }
      final stroke = s.useCurrentColorStroke ? currentColor : s.strokeColor;
      if (stroke != null && s.strokeWidth > 0) {
        final alpha = (stroke.a * s.opacity * s.strokeOpacity).clamp(0.0, 1.0);
        canvas.drawPath(
          s.path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = s.strokeWidth
            ..strokeCap = s.strokeCap
            ..strokeJoin = s.strokeJoin
            ..color = stroke.withValues(alpha: alpha)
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

/// Converts standard SVG `<path d="...">` commands (including `A`/`a` arcs)
/// into a Flutter [Path].
Path parseSvgPathData(String d) => _opsToPath(parseSvgPathOps(d));

Path _opsToPath(List<SvgPathOp> ops) {
  final path = Path();
  for (final op in ops) {
    switch (op.kind) {
      case SvgPathOpKind.moveTo:
        path.moveTo(op.args[0], op.args[1]);
      case SvgPathOpKind.lineTo:
        path.lineTo(op.args[0], op.args[1]);
      case SvgPathOpKind.cubicTo:
        path.cubicTo(
          op.args[0],
          op.args[1],
          op.args[2],
          op.args[3],
          op.args[4],
          op.args[5],
        );
      case SvgPathOpKind.quadTo:
        path.quadraticBezierTo(op.args[0], op.args[1], op.args[2], op.args[3]);
      case SvgPathOpKind.close:
        path.close();
    }
  }
  return path;
}

StrokeCap _toStrokeCap(String raw) => switch (raw) {
  'butt' => StrokeCap.butt,
  'square' => StrokeCap.square,
  _ => StrokeCap.round,
};

StrokeJoin _toStrokeJoin(String raw) => switch (raw) {
  'miter' => StrokeJoin.miter,
  'bevel' => StrokeJoin.bevel,
  _ => StrokeJoin.round,
};
