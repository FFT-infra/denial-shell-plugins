import 'dart:collection';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Bounded LRU cache of 2x supersampled offscreen [ui.Image]s for custom-painted
/// vector icons and status-bar glyphs.
///
/// Rasterizing once at a bucketed 2x oversampled resolution through Impeller's
/// 4x MSAA offscreen `DisplayListToTexture` and drawing with
/// [FilterQuality.medium] mipmaps delivers 8-16x effective anti-aliasing on
/// Denial's single-sample root output targets with zero per-frame path
/// tessellation.
class KitCachedVector extends StatelessWidget {
  const KitCachedVector({
    required this.cacheKey,
    required this.width,
    required this.height,
    required this.painter,
    super.key,
  });

  final Object cacheKey;
  final double width;
  final double height;
  final CustomPainter painter;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _CachedVectorPainter(
          cacheKey: cacheKey,
          dpr: dpr,
          delegate: painter,
        ),
      ),
    );
  }
}

class _CachedVectorPainter extends CustomPainter {
  const _CachedVectorPainter({
    required this.cacheKey,
    required this.dpr,
    required this.delegate,
  });

  final Object cacheKey;
  final double dpr;
  final CustomPainter delegate;

  static const int _maxEntries = 64;
  static final LinkedHashMap<(Object, int, int), ui.Image> _cache =
      LinkedHashMap<(Object, int, int), ui.Image>();

  static int _bucketPx(double logicalExtent, double dpr) {
    final raw = (logicalExtent * dpr * 2.0).ceil();
    final bucket = ((raw + 15) ~/ 16) * 16;
    return bucket.clamp(48, 256);
  }

  static ui.Image? _resolve(
    Object key,
    int pxW,
    int pxH,
    Size logicalSize,
    CustomPainter delegate,
  ) {
    final fullKey = (key, pxW, pxH);
    final existing = _cache.remove(fullKey);
    if (existing != null) {
      _cache[fullKey] = existing;
      return existing;
    }
    try {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.scale(pxW / logicalSize.width, pxH / logicalSize.height);
      delegate.paint(canvas, logicalSize);
      final picture = recorder.endRecording();
      try {
        final image = picture.toImageSync(pxW, pxH);
        if (_cache.length >= _maxEntries) {
          final oldestKey = _cache.keys.first;
          final oldest = _cache.remove(oldestKey);
          oldest?.dispose();
        }
        _cache[fullKey] = image;
        return image;
      } finally {
        picture.dispose();
      }
    } catch (_) {
      return null;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final pxW = _bucketPx(size.width, dpr);
    final pxH = _bucketPx(size.height, dpr);
    final image = _resolve(cacheKey, pxW, pxH, size, delegate);
    if (image == null) {
      delegate.paint(canvas, size);
      return;
    }
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(_CachedVectorPainter old) =>
      old.cacheKey != cacheKey || old.dpr != dpr;
}
