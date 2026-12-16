/// 120fps pure-JSON 2D vector canvas painter for `KitModNodeKind.canvas`.
library;

import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import 'mod_actions.dart';
import 'mod_schema.dart';

class _CanvasImageLruCache {
  static const int _maxEntries = 24;
  static const Duration _failedTtl = Duration(seconds: 60);
  final LinkedHashMap<String, ui.Image> _images =
      LinkedHashMap<String, ui.Image>();
  final Set<String> _inFlight = <String>{};
  final Map<String, DateTime> _failedUntil = <String, DateTime>{};
  final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 6);

  ui.Image? get(String key) {
    final hit = _images.remove(key);
    if (hit != null) _images[key] = hit;
    return hit;
  }

  void ensureLoaded(String rawSrc, VoidCallback onReady) {
    final resolved = KitModAssetResolver.resolveUrlOrPath(rawSrc.trim()) ?? '';
    final failedUntil = _failedUntil[resolved];
    if (failedUntil != null) {
      if (DateTime.now().isBefore(failedUntil)) return;
      _failedUntil.remove(resolved);
    }
    if (resolved.isEmpty ||
        _images.containsKey(resolved) ||
        _inFlight.contains(resolved)) {
      return;
    }
    _inFlight.add(resolved);
    unawaited(_decode(resolved, onReady));
  }

  void _markFailed(String resolved) {
    _failedUntil[resolved] = DateTime.now().add(_failedTtl);
    if (_failedUntil.length > 64) {
      final now = DateTime.now();
      _failedUntil.removeWhere((_, expiry) => !now.isBefore(expiry));
    }
  }

  Future<void> _decode(String resolved, VoidCallback onReady) async {
    try {
      Uint8List? bytes;
      if (resolved.startsWith('http://') || resolved.startsWith('https://')) {
        final uri = Uri.tryParse(resolved);
        if (uri != null) {
          final req = await _http.getUrl(uri);
          final resp = await req.close();
          if (resp.statusCode >= 200 && resp.statusCode < 300) {
            final builder = BytesBuilder(copy: false);
            await for (final chunk in resp) {
              builder.add(chunk);
              if (builder.length > 8 * 1024 * 1024) break;
            }
            bytes = builder.takeBytes();
          }
        }
      } else {
        final path = resolved.startsWith('file://')
            ? resolved.substring(7)
            : resolved;
        final file = File(path);
        if (await file.exists()) {
          bytes = await file.readAsBytes();
        }
      }
      if (bytes == null || bytes.isEmpty) {
        _markFailed(resolved);
        return;
      }
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      _images.remove(resolved);
      _images[resolved] = frame.image;
      while (_images.length > _maxEntries) {
        final oldestKey = _images.keys.first;
        final evicted = _images.remove(oldestKey);
        evicted?.dispose();
      }
      onReady();
    } catch (_) {
      _markFailed(resolved);
    } finally {
      _inFlight.remove(resolved);
    }
  }
}

final _CanvasImageLruCache _canvasImageCache = _CanvasImageLruCache();

/// Paints up to [kMaxCanvasCommands] pure-JSON vector commands inside a
/// dedicated `RepaintBoundary`, with optional pointer interaction and decoded
/// raster image caching.
class KitModCanvasView extends StatefulWidget {
  const KitModCanvasView({
    super.key,
    required this.commands,
    required this.fg,
    this.width,
    this.height,
    this.node,
    this.spec,
    this.ctx = const <String, Object?>{},
    this.interactive = true,
    this.surfaceId = '',
    this.outputName = '',
    this.monitorId,
  });

  final List<KitModCanvasCommand> commands;
  final Color fg;
  final double? width;
  final double? height;
  final KitModNode? node;
  final KitModSpec? spec;
  final Map<String, Object?> ctx;
  final bool interactive;
  final String surfaceId;
  final String outputName;
  final int? monitorId;

  @override
  State<KitModCanvasView> createState() => _KitModCanvasViewState();
}

class _KitModCanvasViewState extends State<KitModCanvasView> {
  int _imageRev = 0;
  DateTime _lastMoveAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastHoverAt = DateTime.fromMillisecondsSinceEpoch(0);

  void _onImageDecoded() {
    if (!mounted) return;
    setState(() => _imageRev++);
  }

  void _dispatchPointer(
    KitModAction? action,
    Offset local,
    int buttons,
    double w,
    double h,
  ) {
    final spec = widget.spec;
    if (action == null || !action.isActive || spec == null) return;
    final normX = w > 0 ? (local.dx / w).clamp(0.0, 1.0) : 0.0;
    final normY = h > 0 ? (local.dy / h).clamp(0.0, 1.0) : 0.0;
    final payload = <String, Object?>{
      'x': local.dx,
      'y': local.dy,
      'normX': normX,
      'normY': normY,
      'width': w,
      'height': h,
      'buttons': buttons,
    };
    unawaited(
      runKitModAction(
        context,
        spec,
        action,
        evalContext: widget.ctx,
        newValue: payload,
        surfaceId: widget.surfaceId.isNotEmpty ? widget.surfaceId : null,
        outputName: widget.outputName.isNotEmpty ? widget.outputName : null,
        monitorId: widget.monitorId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final w = widget.width ?? 160;
    final h = widget.height ?? 96;
    final palette = <String, Color>{
      'primary': widget.fg,
      'fg': widget.fg,
      'text': theme.colors.textPrimary,
      'secondary': theme.colors.textSecondary,
      'muted': theme.colors.textSecondary,
      'accent': style.accent(theme),
      'surface': theme.colors.panelBackground,
      'danger': const Color(0xffff453a),
      'ok': const Color(0xff30d158),
      'warning': const Color(0xffff9f0a),
    };
    for (final cmd in widget.commands.take(kMaxCanvasCommands)) {
      if (cmd.kind == KitModCanvasCommandKind.image) {
        final rawSrc = (cmd.data['src'] ?? cmd.data['url'] ?? '').toString();
        if (rawSrc.isNotEmpty) {
          _canvasImageCache.ensureLoaded(rawSrc, _onImageDecoded);
        }
      }
    }

    Widget canvasWidget = SizedBox(
      width: w,
      height: h,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _KitModCanvasPainter(
            commands: widget.commands,
            palette: palette,
            fontFamily: style.fontFamily,
            fontPackage: style.fontFamily == null ? null : style.fontPackage,
            imageRevision: _imageRev,
          ),
        ),
      ),
    );

    final node = widget.node;
    if (widget.interactive && node != null && widget.spec != null) {
      final hasListener =
          (node.onPointerDown?.isActive ?? false) ||
          (node.onPointerMove?.isActive ?? false) ||
          (node.onPointerUp?.isActive ?? false);
      if (hasListener) {
        canvasWidget = Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: node.onPointerDown?.isActive == true
              ? (e) => _dispatchPointer(
                  node.onPointerDown,
                  e.localPosition,
                  e.buttons,
                  w,
                  h,
                )
              : null,
          onPointerMove: node.onPointerMove?.isActive == true
              ? (e) {
                  final now = DateTime.now();
                  if (now.difference(_lastMoveAt).inMilliseconds < 16) return;
                  _lastMoveAt = now;
                  _dispatchPointer(
                    node.onPointerMove,
                    e.localPosition,
                    e.buttons,
                    w,
                    h,
                  );
                }
              : null,
          onPointerUp: node.onPointerUp?.isActive == true
              ? (e) => _dispatchPointer(
                  node.onPointerUp,
                  e.localPosition,
                  e.buttons,
                  w,
                  h,
                )
              : null,
          child: canvasWidget,
        );
      }
      if (node.onHover?.isActive == true) {
        canvasWidget = MouseRegion(
          onHover: (e) {
            final now = DateTime.now();
            if (now.difference(_lastHoverAt).inMilliseconds < 16) return;
            _lastHoverAt = now;
            _dispatchPointer(node.onHover, e.localPosition, e.buttons, w, h);
          },
          child: canvasWidget,
        );
      }
    }
    return canvasWidget;
  }
}

class _KitModCanvasPainter extends CustomPainter {
  _KitModCanvasPainter({
    required this.commands,
    required this.palette,
    required this.fontFamily,
    required this.fontPackage,
    required this.imageRevision,
  });

  final List<KitModCanvasCommand> commands;
  final Map<String, Color> palette;
  final String? fontFamily;
  final String? fontPackage;
  final int imageRevision;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    var savedDepth = 0;

    for (final cmd in commands.take(kMaxCanvasCommands)) {
      final m = cmd.data;
      switch (cmd.kind) {
        case KitModCanvasCommandKind.save:
          canvas.save();
          savedDepth++;
        case KitModCanvasCommandKind.restore:
          if (savedDepth > 0) {
            canvas.restore();
            savedDepth--;
          }
        case KitModCanvasCommandKind.translate:
          canvas.translate(_d(m['x'] ?? m['dx'], 0), _d(m['y'] ?? m['dy'], 0));
        case KitModCanvasCommandKind.rotate:
          final rad = m['deg'] != null
              ? _d(m['deg'], 0) * math.pi / 180.0
              : _d(m['angle'] ?? m['radians'], 0);
          canvas.rotate(rad);
        case KitModCanvasCommandKind.scale:
          final sx = _d(m['x'] ?? m['sx'] ?? m['scale'], 1.0).clamp(-32.0, 32.0);
          final sy = _d(m['y'] ?? m['sy'] ?? m['scale'], sx).clamp(-32.0, 32.0);
          canvas.scale(sx, sy);
        case KitModCanvasCommandKind.clipRect:
          canvas.save();
          savedDepth++;
          canvas.clipRect(_readRect(m, size));
        case KitModCanvasCommandKind.clipRRect:
          canvas.save();
          savedDepth++;
          final rect = _readRect(m, size);
          final r = _d(m['r'] ?? m['radius'], 8);
          canvas.clipRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)));
        case KitModCanvasCommandKind.line:
          final p1 = Offset(_d(m['x1'], 0), _d(m['y1'], 0));
          final p2 = Offset(_d(m['x2'], size.width), _d(m['y2'], size.height));
          canvas.drawLine(p1, p2, _strokePaint(m));
        case KitModCanvasCommandKind.rect:
          _drawShapeRect(canvas, _readRect(m, size), m, radius: 0);
        case KitModCanvasCommandKind.rrect:
          _drawShapeRect(
            canvas,
            _readRect(m, size),
            m,
            radius: _d(m['r'] ?? m['radius'], 8),
          );
        case KitModCanvasCommandKind.circle:
          final center = Offset(
            _d(m['x'], size.width / 2),
            _d(m['y'], size.height / 2),
          );
          final radius = _d(m['r'] ?? m['radius'], 12).clamp(0.0, 4096.0);
          _paintWithFillAndStroke(
            m,
            (paint) => canvas.drawCircle(center, radius, paint),
          );
        case KitModCanvasCommandKind.arc:
          final rect = _readRect(m, size);
          final start = _d(m['startAngle'], 0);
          final sweep = _d(m['sweepAngle'], math.pi);
          final useCenter = m['useCenter'] == true;
          _paintWithFillAndStroke(
            m,
            (paint) => canvas.drawArc(rect, start, sweep, useCenter, paint),
            defaultStroke: true,
          );
        case KitModCanvasCommandKind.cubic:
          final p = Path()
            ..moveTo(_d(m['x1'], 0), _d(m['y1'], size.height / 2))
            ..cubicTo(
              _d(m['cx1'], size.width * 0.33),
              _d(m['cy1'], 0),
              _d(m['cx2'], size.width * 0.66),
              _d(m['cy2'], size.height),
              _d(m['x2'], size.width),
              _d(m['y2'], size.height / 2),
            );
          _paintWithFillAndStroke(
            m,
            (paint) => canvas.drawPath(p, paint),
            defaultStroke: true,
          );
        case KitModCanvasCommandKind.path:
          final p = _buildPath(m);
          if (p != null) {
            _paintWithFillAndStroke(
              m,
              (paint) => canvas.drawPath(p, paint),
              defaultStroke: m['fill'] == null,
            );
          }
        case KitModCanvasCommandKind.linearGradient:
          _drawLinearGradient(canvas, size, m);
        case KitModCanvasCommandKind.radialGradient:
          _drawRadialGradient(canvas, size, m);
        case KitModCanvasCommandKind.text:
          _drawText(canvas, m);
        case KitModCanvasCommandKind.image:
          _drawImage(canvas, size, m);
      }
    }

    while (savedDepth > 0) {
      canvas.restore();
      savedDepth--;
    }
    canvas.restore();
  }

  void _drawImage(Canvas canvas, Size size, Map<String, Object?> m) {
    final rawSrc = (m['src'] ?? m['url'] ?? '').toString().trim();
    if (rawSrc.isEmpty) return;
    final resolved = KitModAssetResolver.resolveUrlOrPath(rawSrc) ?? '';
    if (resolved.isEmpty) return;
    final img = _canvasImageCache.get(resolved);
    if (img == null) return;
    final dst = _readRect(m, size);
    if (dst.isEmpty) return;
    final srcSize = Size(img.width.toDouble(), img.height.toDouble());
    final fit = switch (m['fit']?.toString()) {
      'contain' => BoxFit.contain,
      'fill' => BoxFit.fill,
      'fitWidth' => BoxFit.fitWidth,
      'fitHeight' => BoxFit.fitHeight,
      _ => BoxFit.cover,
    };
    final fitted = applyBoxFit(fit, srcSize, dst.size);
    final srcRect = Alignment.center.inscribe(
      fitted.source,
      Offset.zero & srcSize,
    );
    final dstSub = Alignment.center.inscribe(fitted.destination, dst);
    final op = _d(m['opacity'], 1.0).clamp(0.0, 1.0);
    canvas.save();
    canvas.clipRect(dst);
    canvas.drawImageRect(
      img,
      srcRect,
      dstSub,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(255, 255, 255, op),
    );
    canvas.restore();
  }

  void _drawShapeRect(
    Canvas canvas,
    Rect rect,
    Map<String, Object?> m, {
    required double radius,
  }) {
    _paintWithFillAndStroke(m, (paint) {
      if (radius > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(radius)),
          paint,
        );
      } else {
        canvas.drawRect(rect, paint);
      }
    });
  }

  void _paintWithFillAndStroke(
    Map<String, Object?> m,
    void Function(Paint paint) draw, {
    bool defaultStroke = false,
  }) {
    final hasFill = m['fill'] != null || (!defaultStroke && m['stroke'] == null);
    final hasStroke = m['stroke'] != null || defaultStroke;
    if (hasFill) {
      final fillColor = _resolveColor(m['fill'] ?? m['color'], palette['accent']!);
      final op = _d(m['opacity'], 1.0).clamp(0.0, 1.0);
      draw(
        Paint()
          ..style = PaintingStyle.fill
          ..color = fillColor.withValues(alpha: fillColor.a * op)
          ..isAntiAlias = true,
      );
    }
    if (hasStroke && (m['stroke'] != null || defaultStroke)) {
      draw(_strokePaint(m));
    }
  }

  Paint _strokePaint(Map<String, Object?> m) {
    final c = _resolveColor(m['stroke'] ?? m['color'], palette['primary']!);
    final op = _d(m['opacity'], 1.0).clamp(0.0, 1.0);
    return Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _d(m['strokeWidth'], 2.0).clamp(0.25, 64.0)
      ..strokeCap = m['cap'] == 'square'
          ? StrokeCap.square
          : (m['cap'] == 'butt' ? StrokeCap.butt : StrokeCap.round)
      ..strokeJoin = StrokeJoin.round
      ..color = c.withValues(alpha: c.a * op)
      ..isAntiAlias = true;
  }

  void _drawLinearGradient(Canvas canvas, Size size, Map<String, Object?> m) {
    final rect = _readRect(m, size);
    final colors = _resolveColorList(m['colors']);
    if (colors.length < 2) return;
    final begin = Offset(_d(m['x1'], rect.left), _d(m['y1'], rect.top));
    final end = Offset(_d(m['x2'], rect.right), _d(m['y2'], rect.bottom));
    final paint = Paint()
      ..shader = ui.Gradient.linear(
        begin,
        end,
        colors,
        _resolveStops(m['stops'], colors.length),
      );
    final r = _d(m['r'] ?? m['radius'], 0);
    if (r > 0) {
      canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)), paint);
    } else {
      canvas.drawRect(rect, paint);
    }
  }

  void _drawRadialGradient(Canvas canvas, Size size, Map<String, Object?> m) {
    final center = Offset(_d(m['x'], size.width / 2), _d(m['y'], size.height / 2));
    final radius = _d(
      m['r'] ?? m['radius'],
      math.min(size.width, size.height) / 2,
    );
    final colors = _resolveColorList(m['colors']);
    if (colors.length < 2 || radius <= 0) return;
    final paint = Paint()
      ..shader = ui.Gradient.radial(
        center,
        radius,
        colors,
        _resolveStops(m['stops'], colors.length),
      );
    canvas.drawCircle(center, radius, paint);
  }

  void _drawText(Canvas canvas, Map<String, Object?> m) {
    final text = m['text']?.toString() ?? '';
    if (text.isEmpty) return;
    final color = _resolveColor(m['color'] ?? m['fill'], palette['primary']!);
    final maxWidth = m['maxWidth'] is num
        ? _d(m['maxWidth'], double.infinity).clamp(12.0, 4096.0)
        : double.infinity;
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: fontFamily,
          package: fontFamily == null ? null : fontPackage,
          fontSize: _d(m['fontSize'], 12).clamp(6.0, 120.0),
          fontWeight: m['fontWeight'] == 'bold'
              ? FontWeight.w700
              : (m['fontWeight'] == 'medium' ? FontWeight.w500 : FontWeight.w400),
          fontFeatures: m['tabularFigures'] == true
              ? const <FontFeature>[FontFeature.tabularFigures()]
              : null,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: maxWidth.isFinite ? 1 : null,
      ellipsis: (m['ellipsis']?.toString().isNotEmpty ?? false)
          ? m['ellipsis'].toString()
          : (maxWidth.isFinite ? '...' : null),
    )..layout(maxWidth: maxWidth);
    var dx = _d(m['x'], 0);
    var dy = _d(m['y'], 0);
    if (m['align'] == 'center') dx -= tp.width / 2;
    if (m['align'] == 'right' || m['align'] == 'end') dx -= tp.width;
    final valign = m['valign']?.toString();
    if (valign == 'middle' || valign == 'center') dy -= tp.height / 2;
    if (valign == 'bottom') dy -= tp.height;
    tp.paint(canvas, Offset(dx, dy));
  }

  Path? _buildPath(Map<String, Object?> m) {
    final path = Path();
    if (m['points'] is List) {
      final pts = <Offset>[];
      for (final raw in m['points'] as List) {
        if (raw is List && raw.length >= 2) {
          pts.add(Offset(_d(raw[0], 0), _d(raw[1], 0)));
        } else if (raw is Map) {
          pts.add(Offset(_d(raw['x'], 0), _d(raw['y'], 0)));
        }
      }
      if (pts.isEmpty) return null;
      path.moveTo(pts.first.dx, pts.first.dy);
      for (var i = 1; i < pts.length; i++) {
        path.lineTo(pts[i].dx, pts[i].dy);
      }
      if (m['close'] == true) path.close();
      return path;
    }
    if (m['ops'] is List) {
      for (final raw in m['ops'] as List) {
        if (raw is! Map) continue;
        switch (raw['op']?.toString()) {
          case 'moveTo':
            path.moveTo(_d(raw['x'], 0), _d(raw['y'], 0));
          case 'lineTo':
            path.lineTo(_d(raw['x'], 0), _d(raw['y'], 0));
          case 'quadTo':
            path.quadraticBezierTo(
              _d(raw['cx'], 0),
              _d(raw['cy'], 0),
              _d(raw['x'], 0),
              _d(raw['y'], 0),
            );
          case 'cubicTo':
            path.cubicTo(
              _d(raw['cx1'], 0),
              _d(raw['cy1'], 0),
              _d(raw['cx2'], 0),
              _d(raw['cy2'], 0),
              _d(raw['x'], 0),
              _d(raw['y'], 0),
            );
          case 'close':
            path.close();
        }
      }
      return path;
    }
    return null;
  }

  Rect _readRect(Map<String, Object?> m, Size size) => Rect.fromLTWH(
    _d(m['x'], 0),
    _d(m['y'], 0),
    _d(m['w'] ?? m['width'], size.width),
    _d(m['h'] ?? m['height'], size.height),
  );

  double _d(Object? raw, double fallback) =>
      raw is num && raw.isFinite ? raw.toDouble() : fallback;

  Color _resolveColor(Object? raw, Color fallback) {
    if (raw is int) return Color(raw <= 0xffffff ? (0xff000000 | raw) : raw);
    if (raw is String) {
      final clean = raw.trim();
      final token = palette[clean.toLowerCase()];
      if (token != null) return token;
      if (clean.startsWith('#')) {
        final hex = clean.substring(1);
        final val = int.tryParse(hex, radix: 16);
        if (val != null) {
          return Color(hex.length <= 6 ? (0xff000000 | val) : val);
        }
      }
    }
    return fallback;
  }

  List<Color> _resolveColorList(Object? raw) {
    if (raw is! List) return const <Color>[];
    return <Color>[
      for (final c in raw) _resolveColor(c, palette['accent']!),
    ];
  }

  List<double>? _resolveStops(Object? raw, int len) {
    if (raw is! List || raw.length != len) return null;
    return <double>[
      for (final s in raw) _d(s, 0).clamp(0.0, 1.0),
    ];
  }

  @override
  bool shouldRepaint(_KitModCanvasPainter old) {
    if (old.imageRevision != imageRevision ||
        old.fontFamily != fontFamily ||
        old.fontPackage != fontPackage ||
        old.palette.length != palette.length ||
        old.commands.length != commands.length) {
      return true;
    }
    for (final entry in palette.entries) {
      if (old.palette[entry.key] != entry.value) return true;
    }
    for (var i = 0; i < commands.length; i++) {
      if (old.commands[i] != commands[i]) return true;
    }
    return false;
  }
}
