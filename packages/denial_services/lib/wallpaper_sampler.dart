import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'wallpaper_hct.dart';

/// Cached 64px wallpaper color sampler feeding pure-Dart [WallpaperHctScheme].
///
/// Decodes candidate wallpaper files into a `64x64` RGBA grid at most once per
/// cache key (LRU bounded at 24 wallpapers) so theme switches and live preview
/// cards do zero redundant bitmap decoding.
abstract final class WallpaperSampler {
  static final LinkedHashMap<String, WallpaperHctScheme> _cache =
      LinkedHashMap<String, WallpaperHctScheme>();
  static const int _maxEntries = 24;

  static void clearCache() => _cache.clear();

  /// Computes a quantized vibrant/dominant seed from raw RGBA [pixels]
  /// (`length == width * height * 4`) and produces a 26-role [WallpaperHctScheme].
  static WallpaperHctScheme sampleRgba(
    Uint8List pixels, {
    required bool dark,
    String? cacheKey,
    int fallbackArgb = 0xff0a84ff,
  }) {
    final fullKey = cacheKey == null ? null : '$cacheKey|${dark ? 'd' : 'l'}';
    if (fullKey != null) {
      final hit = _cache[fullKey];
      if (hit != null) return hit;
    }

    // Histogram quantized to 5-bit per channel RGB buckets, scored by saturation
    // and frequency so tiny vivid highlights beat vast muted gray sky/shadows.
    final counts = <int, double>{};
    for (var i = 0; i + 3 < pixels.length; i += 4) {
      final a = pixels[i + 3];
      if (a < 128) continue;
      final r = pixels[i];
      final g = pixels[i + 1];
      final b = pixels[i + 2];
      final maxC = math.max(r, math.max(g, b));
      final minC = math.min(r, math.min(g, b));
      final chromaWeight = 1.0 + ((maxC - minC) / 255.0) * 3.5;
      final key = ((r >> 3) << 10) | ((g >> 3) << 5) | (b >> 3);
      counts[key] = (counts[key] ?? 0.0) + chromaWeight;
    }

    var bestArgb = fallbackArgb;
    var bestScore = -1.0;
    for (final entry in counts.entries) {
      if (entry.value > bestScore) {
        bestScore = entry.value;
        final k = entry.key;
        final r = ((k >> 10) & 0x1f) * 8 + 4;
        final g = ((k >> 5) & 0x1f) * 8 + 4;
        final b = (k & 0x1f) * 8 + 4;
        bestArgb = 0xff000000 | (r << 16) | (g << 8) | b;
      }
    }

    final scheme = WallpaperHctScheme.fromSeed(bestArgb, dark: dark);
    if (fullKey != null) {
      if (_cache.length >= _maxEntries) {
        _cache.remove(_cache.keys.first);
      }
      _cache[fullKey] = scheme;
    }
    return scheme;
  }

  /// Asynchronously decodes a local wallpaper image at [path] down to `64x64`
  /// and extracts its cached 26-role [WallpaperHctScheme].
  static Future<WallpaperHctScheme> sampleFile(
    String path, {
    required bool dark,
    int fallbackArgb = 0xff0a84ff,
  }) async {
    final fullKey = '$path|${dark ? 'd' : 'l'}';
    final cached = _cache[fullKey];
    if (cached != null) return cached;
    try {
      final file = File(path);
      if (!await file.exists()) {
        return WallpaperHctScheme.fromSeed(fallbackArgb, dark: dark);
      }
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 64,
        targetHeight: 64,
      );
      final frame = await codec.getNextFrame();
      final byteData = await frame.image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      frame.image.dispose();
      codec.dispose();
      if (byteData == null) {
        return WallpaperHctScheme.fromSeed(fallbackArgb, dark: dark);
      }
      return sampleRgba(
        byteData.buffer.asUint8List(),
        dark: dark,
        cacheKey: path,
        fallbackArgb: fallbackArgb,
      );
    } on Object {
      return WallpaperHctScheme.fromSeed(fallbackArgb, dark: dark);
    }
  }
}
