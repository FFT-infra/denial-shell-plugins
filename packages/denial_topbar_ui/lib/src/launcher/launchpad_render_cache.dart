import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:denial_flutter_sdk/wallpaper.dart'
    show WallpaperResource, wallpaperImageProvider;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';

import 'launchpad_physics.dart';
import 'launchpad_prefs.dart';

/// Shared map of `desktopId -> displayName` populated by `LaunchpadView` so
/// settings chips (e.g. Hidden Apps) show localized human-readable names.
final Map<String, String> launchpadKnownAppNames = <String, String>{};

void _disposeImageSafely(ui.Image? image) {
  if (image == null) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    try {
      image.dispose();
    } catch (_) {}
  });
}

/// Cached GPU-baked pre-blurred Launchpad wallpaper plus its 64x64 sRGB pixel
/// buffer for instant multi-pixel luminance & dynamic shadow contrast scoring.
class LaunchpadWallpaperBakedEntry {
  const LaunchpadWallpaperBakedEntry({
    required this.blurredImage,
    required this.contrastRgba,
    required this.contrastSize,
  });

  final ui.Image blurredImage;
  final Uint8List? contrastRgba;
  final int contrastSize;

  LaunchpadWallpaperContrastResult resolveContrast({
    required LaunchpadContrastMode mode,
    required double scrimOpacity,
    required double wallpaperDarkness,
    required bool darkAppearance,
  }) {
    final rgba = contrastRgba;
    if (rgba == null) {
      return LaunchpadWallpaperContrastResult(
        usesWhiteText: mode != LaunchpadContrastMode.darkText,
        shadow: mode == LaunchpadContrastMode.darkText
            ? LaunchpadLabelShadow.none
            : LaunchpadLabelShadow.fallbackLightText,
      );
    }
    return computeLaunchpadWallpaperContrast(
      rgba: rgba,
      width: contrastSize,
      height: contrastSize,
      darkAppearance: darkAppearance,
      scrimOpacity: scrimOpacity,
      wallpaperDarkness: wallpaperDarkness,
      mode: mode,
    );
  }
}

/// Static GPU texture cache of offscreen pre-blurred Launchpad wallpapers and
/// 64x64 contrast pixel buffers.
///
/// Baking the Gaussian blur ONCE onto a `360px`-wide offscreen `ui.Image`
/// (with proportionally scaled sigma) cuts GPU blur work by ~1000x compared to
/// a live full-resolution `ImageFiltered(sigma: 34)` on HiDPI displays and
/// keeps Launchpad enter, exit, paging, and dragging at a locked 120fps.
class LaunchpadBlurredWallpaperCache {
  static const int _maxEntries = 4;
  static const int _contrastSide = 64;
  static final Map<String, LaunchpadWallpaperBakedEntry> _entries =
      <String, LaunchpadWallpaperBakedEntry>{};
  static final Set<String> _inFlight = <String>{};
  static final List<VoidCallback> _listeners = <VoidCallback>[];

  static void addListener(VoidCallback cb) => _listeners.add(cb);
  static void removeListener(VoidCallback cb) => _listeners.remove(cb);

  static void clear() {
    for (final e in _entries.values) {
      _disposeImageSafely(e.blurredImage);
    }
    _entries.clear();
  }

  static String _keyFor({
    required WallpaperResource resource,
    required Alignment alignment,
    required double darkness,
    required double blurSigma,
    required Size screenSize,
  }) =>
      '${resource.persistenceValue}|'
      '${alignment.x.toStringAsFixed(2)},${alignment.y.toStringAsFixed(2)}|'
      '${(darkness * 100).round()}|${blurSigma.round()}|'
      '${screenSize.width.round()}x${screenSize.height.round()}';

  static LaunchpadWallpaperBakedEntry? lookupOrBake({
    required WallpaperResource resource,
    required Alignment alignment,
    required double darkness,
    required double blurSigma,
    required Size screenSize,
  }) {
    final key = _keyFor(
      resource: resource,
      alignment: alignment,
      darkness: darkness,
      blurSigma: blurSigma,
      screenSize: screenSize,
    );
    final hit = _entries[key];
    if (hit != null) return hit;
    if (_inFlight.add(key)) {
      unawaited(
        _bake(
          key: key,
          resource: resource,
          alignment: alignment,
          darkness: darkness,
          blurSigma: blurSigma,
          screenSize: screenSize,
        ),
      );
    }
    return null;
  }

  static Future<void> _bake({
    required String key,
    required WallpaperResource resource,
    required Alignment alignment,
    required double darkness,
    required double blurSigma,
    required Size screenSize,
  }) async {
    try {
      final sw = screenSize.width > 1 ? screenSize.width : 1440.0;
      final sh = screenSize.height > 1 ? screenSize.height : 900.0;
      final aspect = (sw / sh).clamp(0.5, 3.5);
      const targetW = 360;
      final targetH = (targetW / aspect).round().clamp(160, 360);

      final provider = wallpaperImageProvider(
        resource,
        targetPixelSize: Size(targetW.toDouble(), targetH.toDouble()),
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
      final src = await completer.future.timeout(
        const Duration(seconds: 3),
        onTimeout: () {
          stream.removeListener(listener);
          return null;
        },
      );
      if (src == null) return;
      try {
        final smallSigma = (blurSigma * (targetW / sw)).clamp(0.5, 18.0);
        final dstSize = Size(targetW.toDouble(), targetH.toDouble());
        final srcSize = Size(src.width.toDouble(), src.height.toDouble());
        final fitted = applyBoxFit(BoxFit.cover, srcSize, dstSize);
        final srcRect = alignment.inscribe(
          fitted.source,
          Offset.zero & srcSize,
        );
        final dstRect = Alignment.center.inscribe(
          Size(
            fitted.destination.width * 1.08,
            fitted.destination.height * 1.08,
          ),
          Offset.zero & dstSize,
        );

        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder, Offset.zero & dstSize);
        final paint = Paint()
          ..filterQuality = FilterQuality.medium
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: smallSigma,
            sigmaY: smallSigma,
            tileMode: ui.TileMode.clamp,
          );
        canvas.drawImageRect(src, srcRect, dstRect, paint);
        if (darkness > 0.01) {
          canvas.drawRect(
            Offset.zero & dstSize,
            Paint()
              ..color = const Color(0xFF000000).withValues(
                alpha: darkness.clamp(0.0, 0.75),
              ),
          );
        }
        final picture = recorder.endRecording();
        final baked = await picture.toImage(targetW, targetH);
        picture.dispose();

        // Sample a 64x64 sRGB copy once for true multi-pixel contrast scoring.
        Uint8List? contrastRgba;
        try {
          final cRec = ui.PictureRecorder();
          const cSize = Size(64, 64);
          final cCanvas = Canvas(cRec, Offset.zero & cSize);
          cCanvas.drawImageRect(
            src,
            srcRect,
            Offset.zero & cSize,
            Paint()..filterQuality = FilterQuality.medium,
          );
          final cPic = cRec.endRecording();
          final cImg = await cPic.toImage(_contrastSide, _contrastSide);
          cPic.dispose();
          final data = await cImg.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          cImg.dispose();
          if (data != null) {
            contrastRgba = Uint8List.fromList(
              data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
            );
          }
        } catch (_) {}

        if (_entries.length >= _maxEntries) {
          final oldestKey = _entries.keys.first;
          _disposeImageSafely(_entries.remove(oldestKey)?.blurredImage);
        }
        _disposeImageSafely(_entries[key]?.blurredImage);
        _entries[key] = LaunchpadWallpaperBakedEntry(
          blurredImage: baked,
          contrastRgba: contrastRgba,
          contrastSize: _contrastSide,
        );
        for (final cb in List<VoidCallback>.of(_listeners)) {
          cb();
        }
      } finally {
        src.dispose();
      }
    } finally {
      _inFlight.remove(key);
    }
  }
}

class _FolderBitmapEntry {
  _FolderBitmapEntry({
    required this.image,
    required this.bytes,
    required this.lastUse,
  });

  final ui.Image image;
  final int bytes;
  int lastUse;
}

/// Bounded 4 MiB LRU cache of pre-composited 3x3 Launchpad folder bitmaps.
///
/// Once a folder's 3x3 mini-icon grid paints cleanly, capturing it into a
/// single GPU `ui.Image` collapses 9 live child application-icon subtrees into
/// a single `RawImage` quad across paging, warm reopen, dragging, and hover.
class LaunchpadFolderBitmapCache {
  static const int _byteLimit = 4 * 1024 * 1024;
  static final Map<String, _FolderBitmapEntry> _entries =
      <String, _FolderBitmapEntry>{};
  static final Set<String> _verifiedKeys = <String>{};
  static int _totalBytes = 0;
  static int _clock = 0;
  static int _generation = 0;

  static int get generation => _generation;
  static bool isVerified(String key) => _verifiedKeys.contains(key);
  static void markVerified(String key) => _verifiedKeys.add(key);

  static String keyFor({
    required List<String> topAppIds,
    required double size,
    required bool liquidGlass,
    required bool lightText,
    required double pixelRatio,
  }) {
    final ids = topAppIds.length > 9 ? topAppIds.sublist(0, 9) : topAppIds;
    return '${ids.join("|")}|${size.round()}|${liquidGlass ? 1 : 0}|'
        '${lightText ? 1 : 0}|${pixelRatio.toStringAsFixed(2)}';
  }

  static ui.Image? lookup(String key) {
    final hit = _entries[key];
    if (hit == null) return null;
    hit.lastUse = ++_clock;
    return hit.image;
  }

  static void insert(String key, ui.Image image, {required int generation}) {
    if (generation != _generation) {
      _disposeImageSafely(image);
      return;
    }
    final bytes = image.width * image.height * 4;
    if (bytes <= 0 || bytes > _byteLimit) {
      _disposeImageSafely(image);
      return;
    }
    final existing = _entries.remove(key);
    if (existing != null) {
      _totalBytes -= existing.bytes;
      _disposeImageSafely(existing.image);
    }
    while (_totalBytes > _byteLimit - bytes && _entries.isNotEmpty) {
      String? oldestKey;
      var oldestUse = 1 << 60;
      for (final e in _entries.entries) {
        if (e.value.lastUse < oldestUse) {
          oldestUse = e.value.lastUse;
          oldestKey = e.key;
        }
      }
      if (oldestKey == null) break;
      final removed = _entries.remove(oldestKey);
      if (removed != null) {
        _totalBytes -= removed.bytes;
        _disposeImageSafely(removed.image);
      }
    }
    _entries[key] = _FolderBitmapEntry(
      image: image,
      bytes: bytes,
      lastUse: ++_clock,
    );
    _totalBytes += bytes;
  }

  static void clear() {
    _generation++;
    for (final e in _entries.values) {
      _disposeImageSafely(e.image);
    }
    _entries.clear();
    _verifiedKeys.clear();
    _totalBytes = 0;
  }

  /// Captures a live [RenderRepaintBoundary] into the bitmap cache once its
  /// paint pass completes.
  static Future<ui.Image?> captureBoundary({
    required GlobalKey boundaryKey,
    required String cacheKey,
    required double pixelRatio,
  }) async {
    final gen = _generation;
    final ctx = boundaryKey.currentContext;
    if (ctx == null) return null;
    final ro = ctx.findRenderObject();
    if (ro is! RenderRepaintBoundary || !ro.hasSize) return null;
    if (ro.size.width < 1 || ro.size.height < 1) return null;
    if (ro.debugNeedsPaint) return null;
    try {
      final safeDpr = pixelRatio.clamp(1.0, 2.5);
      final img = await ro.toImage(pixelRatio: safeDpr);
      insert(cacheKey, img, generation: gen);
      return lookup(cacheKey);
    } catch (_) {
      return null;
    }
  }
}

/// Computes the exact pixel ratio cap for crisp folder icon snapshots without
/// inflating memory on ultra-high-DPI displays.
double launchpadFolderSnapshotDpr(BuildContext context) =>
    math.min(2.0, MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.5));
