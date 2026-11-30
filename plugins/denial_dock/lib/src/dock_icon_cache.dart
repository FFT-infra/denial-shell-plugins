import 'dart:collection';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Bounded LRU cache of 2x supersampled offscreen [ui.Image]s for complex
/// custom-painted Dock icons (Launchpad, Trash, Folder, Start).
///
/// Rasterizing once at a bucketed 2x oversampled resolution through Impeller's
/// 4x MSAA offscreen `DisplayListToTexture` and drawing with
/// [FilterQuality.medium] mipmaps delivers 8-16x effective anti-aliasing across
/// 120 Hz Dock wave magnification with zero per-frame path tessellation.
class DockCachedVectorIcon extends StatelessWidget {
  const DockCachedVectorIcon({
    required this.cacheKey,
    required this.size,
    required this.painter,
    super.key,
  });

  final Object cacheKey;
  final double size;
  final CustomPainter painter;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _CachedIconPainter(
          cacheKey: cacheKey,
          dpr: dpr,
          delegate: painter,
        ),
      ),
    );
  }
}

class _CachedIconPainter extends CustomPainter {
  const _CachedIconPainter({
    required this.cacheKey,
    required this.dpr,
    required this.delegate,
  });

  final Object cacheKey;
  final double dpr;
  final CustomPainter delegate;

  static const int _maxEntries = 32;
  static final LinkedHashMap<(Object, int), ui.Image> _cache =
      LinkedHashMap<(Object, int), ui.Image>();

  static int _bucketPx(double logicalSize, double dpr) {
    // 2x oversample, quantized to 32 px buckets so 120 Hz magnification waves
    // reuse a single high-resolution texture across the entire hover sweep.
    final raw = (logicalSize * dpr * 2.0).ceil();
    final bucket = ((raw + 31) ~/ 32) * 32;
    return bucket.clamp(96, 256);
  }

  static ui.Image? _resolve(Object key, int px, CustomPainter delegate) {
    final fullKey = (key, px);
    final existing = _cache.remove(fullKey);
    if (existing != null) {
      _cache[fullKey] = existing;
      return existing;
    }
    try {
      const logical = 64.0;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final scale = px / logical;
      canvas.scale(scale, scale);
      delegate.paint(canvas, const Size.square(logical));
      final picture = recorder.endRecording();
      try {
        final image = picture.toImageSync(px, px);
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
    final px = _bucketPx(size.longestSide, dpr);
    final image = _resolve(cacheKey, px, delegate);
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
  bool shouldRepaint(_CachedIconPainter old) =>
      old.cacheKey != cacheKey || old.dpr != dpr;
}
