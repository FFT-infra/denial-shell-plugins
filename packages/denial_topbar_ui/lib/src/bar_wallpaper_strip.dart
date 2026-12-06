import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/wallpaper.dart';
import 'package:denial_design/kit_bar_backdrop.dart';
import 'package:denial_design/kit_palette.dart';
import 'package:denial_services/shell_data_bus.dart';
import 'package:denial_services/wallpaper_hct.dart';
import 'package:denial_services/wallpaper_sampler.dart';
import 'package:flutter/widgets.dart';

/// Asynchronously samples the actual wallpaper strip sitting behind the menu
/// bar for a given output and bar edge, matching macOS SkyLight's top-strip
/// contrast sensing instead of guessing from the whole-image accent seed.
///
/// Decodes a small `256×160` downsampled image once per unique wallpaper key
/// and caches the resulting [KitBarBackdropSample] so steady-state frames do
/// zero image work.
class BarWallpaperStripCache {
  BarWallpaperStripCache._();

  static final ChangeNotifier _updates = ChangeNotifier();
  static final Map<String, KitBarBackdropSample> _samples =
      <String, KitBarBackdropSample>{};
  static final Set<String> _inFlight = <String>{};
  static WallpaperHctScheme? _latestHctDark;
  static WallpaperHctScheme? _latestHctLight;
  static String? _latestHctKey;

  /// Most recently sampled Material 3 HCT dark scheme for the active wallpaper.
  static WallpaperHctScheme? get latestHctDark => _latestHctDark;

  /// Most recently sampled Material 3 HCT light scheme for the active wallpaper.
  static WallpaperHctScheme? get latestHctLight => _latestHctLight;

  /// Seeds the live wallpaper HCT palette from [seedArgb] when no decoded
  /// image pixels have been published yet (e.g. solid-colour wallpaper or first
  /// frame before async decode completes).
  static void seedFallback(int seedArgb) {
    final seedKey = 'seed:${seedArgb & 0xffffff}';
    if (_latestHctKey != null && !_latestHctKey!.startsWith('seed:')) return;
    if (_latestHctKey == seedKey) return;
    _publishHct(
      sourceKey: seedKey,
      dark: WallpaperHctScheme.fromSeed(seedArgb, dark: true),
      light: WallpaperHctScheme.fromSeed(seedArgb, dark: false),
    );
  }

  static KitTones _tonesFromHct(WallpaperHctScheme s) => KitTones(
    background: s.surface & 0xffffff,
    surface: s.surfaceContainer & 0xffffff,
    raised: s.surfaceContainerHigh & 0xffffff,
    text: s.onSurface & 0xffffff,
    subtext: s.onSurfaceVariant & 0xffffff,
    faint: s.outline & 0xffffff,
    outline: s.outlineVariant & 0xffffff,
    accent: s.primary & 0xffffff,
    onAccent: s.onPrimary & 0xffffff,
  );

  static void _publishHct({
    required String sourceKey,
    required WallpaperHctScheme dark,
    required WallpaperHctScheme light,
  }) {
    _latestHctKey = sourceKey;
    _latestHctDark = dark;
    _latestHctLight = light;
    kitWallpaperPalette.update(
      KitPalette(
        id: 'wallpaper_hct',
        label: 'Wallpaper HCT',
        dark: _tonesFromHct(dark),
        light: _tonesFromHct(light),
      ),
      sourceKey: sourceKey,
    );
  }

  static void addListener(VoidCallback listener) =>
      _updates.addListener(listener);

  static void removeListener(VoidCallback listener) =>
      _updates.removeListener(listener);

  static String _keyOf({
    required WallpaperResource resource,
    required WallpaperSpanAlignment alignment,
    required double darkness,
    required double zoom,
    required PanelEdge side,
    required double aspectRatio,
  }) {
    final arBucket = (aspectRatio * 10).round();
    final darkBucket = (darkness * 100).round();
    final zoomBucket = (zoom * 100).round();
    return '${resource.persistenceValue}|${alignment.x},${alignment.y}|$darkBucket|$zoomBucket|${side.name}|$arBucket';
  }

  /// Returns the cached strip sample for the current wallpaper/output/edge, or
  /// kicks off an async decode + sample and returns `null` until ready.
  static KitBarBackdropSample? sampleFor({
    required WallpaperResource resource,
    required WallpaperSpanAlignment alignment,
    required double darkness,
    required double zoom,
    required PanelEdge side,
    required double aspectRatio,
    String outputName = '',
  }) {
    final key = _keyOf(
      resource: resource,
      alignment: alignment,
      darkness: darkness,
      zoom: zoom,
      side: side,
      aspectRatio: aspectRatio,
    );
    final cached = _samples[key];
    if (cached != null) {
      if (outputName.isNotEmpty && cached.valid) {
        final luma = KitBarBackdrop.relativeLuminance(
          cached.red,
          cached.green,
          cached.blue,
        );
        final darkInk = !KitBarBackdrop.styleForSample(cached).useLightForeground;
        shellDataBus.publishPaletteStrip(
          outputName: outputName,
          edge: side.name,
          luma: luma,
          darkInk: darkInk,
        );
      }
      return cached;
    }
    if (_inFlight.add(key)) {
      unawaited(
        _compute(
          key: key,
          resource: resource,
          alignment: alignment,
          darkness: darkness,
          zoom: zoom,
          side: side,
          aspectRatio: aspectRatio,
          outputName: outputName,
        ),
      );
    }
    return null;
  }

  static Future<void> _compute({
    required String key,
    required WallpaperResource resource,
    required WallpaperSpanAlignment alignment,
    required double darkness,
    required double zoom,
    required PanelEdge side,
    required double aspectRatio,
    String outputName = '',
  }) async {
    try {
      final safeAr = aspectRatio.isFinite && aspectRatio > 0.2
          ? aspectRatio.clamp(0.4, 4.0)
          : 1.5;
      const targetW = 256.0;
      final targetH = (targetW / safeAr).clamp(64.0, 256.0);
      final provider = wallpaperImageProvider(
        resource,
        targetPixelSize: Size(targetW, targetH),
      );
      final stream = provider.resolve(ImageConfiguration.empty);
      final completer = Completer<ui.Image?>();
      late final ImageStreamListener listener;
      listener = ImageStreamListener(
        (ImageInfo info, bool _) {
          stream.removeListener(listener);
          if (!completer.isCompleted) {
            completer.complete(info.image.clone());
          }
          info.dispose();
        },
        onError: (Object _, StackTrace? _) {
          stream.removeListener(listener);
          if (!completer.isCompleted) completer.complete(null);
        },
      );
      stream.addListener(listener);
      final image = await completer.future.timeout(
        const Duration(seconds: 3),
        onTimeout: () {
          stream.removeListener(listener);
          return null;
        },
      );
      if (image == null) return;
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        if (data == null) return;
        final rgba = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
        final hctKey = 'img:${resource.persistenceValue}';
        if (_latestHctKey != hctKey) {
          final hctDark = WallpaperSampler.sampleRgba(
            rgba,
            dark: true,
            cacheKey: hctKey,
          );
          final hctLight = WallpaperSampler.sampleRgba(
            rgba,
            dark: false,
            cacheKey: hctKey,
          );
          _publishHct(sourceKey: hctKey, dark: hctDark, light: hctLight);
        }
        final sample = _sampleEdge(
          rgba: rgba,
          width: image.width,
          height: image.height,
          alignment: alignment,
          darkness: darkness,
          zoom: zoom,
          side: side,
          screenAspect: safeAr,
        );
        if (sample.valid) {
          if (_samples.length >= 24) {
            _samples.remove(_samples.keys.first);
          }
          _samples[key] = sample;
          if (outputName.isNotEmpty) {
            final luma = KitBarBackdrop.relativeLuminance(
              sample.red,
              sample.green,
              sample.blue,
            );
            final darkInk =
                !KitBarBackdrop.styleForSample(sample).useLightForeground;
            shellDataBus.publishPaletteStrip(
              outputName: outputName,
              edge: side.name,
              luma: luma,
              darkInk: darkInk,
            );
          }
          // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
          _updates.notifyListeners();
        }
      } finally {
        image.dispose();
      }
    } catch (_) {
      // Fall back silently to wallpaperAccentProvider when decode fails.
    } finally {
      _inFlight.remove(key);
    }
  }

  /// Extracts the visible `BoxFit.cover` + [zoom] + [alignment] edge strip
  /// corresponding to [side], applies wallpaper [darkness], and feeds it to
  /// [KitBarBackdrop.sampleRgbaStrip].
  static KitBarBackdropSample _sampleEdge({
    required Uint8List rgba,
    required int width,
    required int height,
    required WallpaperSpanAlignment alignment,
    required double darkness,
    required double zoom,
    required PanelEdge side,
    required double screenAspect,
  }) {
    if (width <= 0 || height <= 0 || rgba.length < width * height * 4) {
      return const KitBarBackdropSample();
    }
    final imgAspect = width / height;
    final safeZoom = zoom.clamp(1.0, 4.0);
    double visW;
    double visH;
    if (imgAspect > screenAspect) {
      visH = height / safeZoom;
      visW = visH * screenAspect;
    } else {
      visW = width / safeZoom;
      visH = visW / screenAspect;
    }
    visW = visW.clamp(1.0, width.toDouble());
    visH = visH.clamp(1.0, height.toDouble());
    final ax = (alignment.x + 1.0) * 0.5;
    final ay = (alignment.y + 1.0) * 0.5;
    final int left = ((width - visW) * ax).round().clamp(0, width - 1).toInt();
    final int top = ((height - visH) * ay).round().clamp(0, height - 1).toInt();
    final int right = math.min(width, left + math.max(1, visW.round()));
    final int bottom = math.min(height, top + math.max(1, visH.round()));
    final int cw = right - left;
    final int ch = bottom - top;
    if (cw <= 0 || ch <= 0) return const KitBarBackdropSample();

    // Sample the ~5% edge band where the bar sits (at least 6 px thick).
    final int sx0;
    final int sy0;
    final int sw;
    final int sh;
    switch (side) {
      case PanelEdge.top:
      case PanelEdge.hidden:
        sx0 = left;
        sy0 = top;
        sw = cw;
        sh = math.max(6, (ch * 0.06).round()).clamp(1, ch).toInt();
      case PanelEdge.bottom:
        sx0 = left;
        sh = math.max(6, (ch * 0.06).round()).clamp(1, ch).toInt();
        sy0 = bottom - sh;
        sw = cw;
      case PanelEdge.left:
        sx0 = left;
        sy0 = top;
        sw = math.max(6, (cw * 0.06).round()).clamp(1, cw).toInt();
        sh = ch;
      case PanelEdge.right:
        sw = math.max(6, (cw * 0.06).round()).clamp(1, cw).toInt();
        sx0 = right - sw;
        sy0 = top;
        sh = ch;
    }

    final darkScale = (1.0 - darkness.clamp(0.0, 0.85)).toDouble();
    final strip = Uint8List(sw * sh * 4);
    var out = 0;
    for (var y = sy0; y < sy0 + sh; y++) {
      final rowStart = y * width * 4;
      for (var x = sx0; x < sx0 + sw; x++) {
        final src = rowStart + x * 4;
        strip[out++] = (rgba[src] * darkScale).round().clamp(0, 255);
        strip[out++] = (rgba[src + 1] * darkScale).round().clamp(0, 255);
        strip[out++] = (rgba[src + 2] * darkScale).round().clamp(0, 255);
        strip[out++] = 255;
      }
    }
    return KitBarBackdrop.sampleRgbaStrip(rgba: strip, width: sw, height: sh);
  }
}
