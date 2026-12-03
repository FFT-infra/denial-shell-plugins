import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'media_art_color.dart';

export 'media_art_color.dart' show extractVibrantAccentArgb;

/// Cached dominant accent extractor for local/remote MPRIS album artwork.
///
/// Decodes a tiny 16x16 thumbnail off the build path once per unique `artUrl`
/// and caches up to 32 results so track changes animate smoothly with zero
/// repeated disk or image decoding work.
class MediaArtPalette extends ChangeNotifier {
  static const int _maxEntries = 32;
  static const int _maxBytes = 4 * 1024 * 1024;

  final LinkedHashMap<String, Color?> _cache = LinkedHashMap<String, Color?>();
  final Set<String> _inFlight = <String>{};

  Color? colorFor(String url) {
    final key = url.trim();
    if (key.isEmpty) return null;
    if (_cache.containsKey(key)) {
      final value = _cache.remove(key);
      _cache[key] = value;
      return value;
    }
    if (_inFlight.add(key)) {
      unawaited(_load(key));
    }
    return null;
  }

  Future<void> _load(String key) async {
    Color? resolved;
    try {
      final uri = Uri.tryParse(key);
      Uint8List? bytes;
      if (uri != null && uri.scheme == 'file') {
        final file = File(uri.toFilePath());
        if (await file.exists()) {
          final len = await file.length();
          if (len > 0 && len <= _maxBytes) {
            bytes = await file.readAsBytes();
          }
        }
      } else if (uri != null &&
          (uri.scheme == 'http' || uri.scheme == 'https')) {
        bytes = await _fetchRemote(uri);
      }
      if (bytes != null && bytes.isNotEmpty) {
        final codec = await ui.instantiateImageCodec(
          bytes,
          targetWidth: 16,
          targetHeight: 16,
        );
        try {
          final frame = await codec.getNextFrame();
          try {
            final data = await frame.image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            if (data != null) {
              final argb = extractVibrantAccentArgb(data.buffer.asUint8List());
              if (argb != null) resolved = Color(argb);
            }
          } finally {
            frame.image.dispose();
          }
        } finally {
          codec.dispose();
        }
      }
    } catch (_) {
      resolved = null;
    } finally {
      _inFlight.remove(key);
      _cache.remove(key);
      _cache[key] = resolved;
      while (_cache.length > _maxEntries) {
        _cache.remove(_cache.keys.first);
      }
      notifyListeners();
    }
  }

  static Future<Uint8List?> _fetchRemote(Uri uri) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 2);
    try {
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 2));
      final response = await request.close().timeout(
        const Duration(seconds: 2),
      );
      if (response.statusCode != HttpStatus.ok) return null;
      if (response.contentLength > _maxBytes) return null;
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 2))) {
        if (builder.length + chunk.length > _maxBytes) return null;
        builder.add(chunk);
      }
      return builder.takeBytes();
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}

/// Resolves an MPRIS `artUrl` (`file`, `http`, or `https`) to an
/// [ImageProvider], or null if unsupported/empty.
ImageProvider? mediaArtImageProvider(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null) return null;
  if (uri.scheme == 'file') {
    final path = uri.toFilePath();
    if (path.isEmpty) return null;
    return FileImage(File(path));
  }
  if (uri.scheme == 'http' || uri.scheme == 'https') {
    return NetworkImage(uri.toString());
  }
  return null;
}

final MediaArtPalette mediaArtPalette = MediaArtPalette();

/// Rebuilds when the dominant artwork accent for [url] becomes available and
/// smoothly eases between track colors.
class MediaArtAccentBuilder extends StatelessWidget {
  const MediaArtAccentBuilder({
    required this.url,
    required this.fallback,
    required this.builder,
    super.key,
  });

  final String url;
  final Color fallback;
  final Widget Function(BuildContext context, Color accent, bool hasArtworkColor)
  builder;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: mediaArtPalette,
      builder: (context, _) {
        final extracted = mediaArtPalette.colorFor(url);
        final target = extracted ?? fallback;
        return TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: target),
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          builder: (context, value, _) =>
              builder(context, value ?? target, extracted != null),
        );
      },
    );
  }
}

/// Cover art for the current track.
///
/// MPRIS hands the artwork over as `mpris:artUrl`, which the SDK has already
/// filtered to `file`, `http` or `https`. Players on this desktop publish a
/// local file far more often than a URL, and `Image.network` cannot read
/// `file://`, so the scheme picks the provider. Anything else, and any load
/// failure, falls back to the caller's placeholder.
class MediaArtwork extends StatelessWidget {
  const MediaArtwork({
    required this.url,
    required this.size,
    required this.radius,
    required this.fallback,
    super.key,
  });

  final String url;
  final double size;
  final double radius;
  final Widget fallback;

  ImageProvider? get _provider => mediaArtImageProvider(url);

  @override
  Widget build(BuildContext context) {
    final provider = _provider;
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0;
    final px = (size * dpr).round().clamp(32, 512);
    final resized = provider == null
        ? null
        : ResizeImage.resizeIfNeeded(px, px, provider);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: resized == null
            ? fallback
            : Image(
                image: resized,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
                errorBuilder: (context, _, _) => fallback,
              ),
      ),
    );
  }
}
