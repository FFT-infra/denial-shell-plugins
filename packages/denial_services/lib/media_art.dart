import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data' show BytesBuilder;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'detached_run.dart';
import 'kit_mpris.dart';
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
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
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
  final Widget Function(
    BuildContext context,
    Color accent,
    bool hasArtworkColor,
  )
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

final LocalVideoThumbCache localVideoThumbs = LocalVideoThumbCache();

/// Asynchronous cached frame extractor for local videos whose MPRIS player
/// exposes `xesam:url` (`file://...`) without an embedded `mpris:artUrl`.
class LocalVideoThumbCache extends ChangeNotifier {
  static const int _maxEntries = 64;

  final LinkedHashMap<String, String?> _cache =
      LinkedHashMap<String, String?>();
  final Set<String> _inFlight = <String>{};

  String? artUrlFor(String mediaUrl) {
    final key = mediaUrl.trim();
    if (!isLocalVideoMediaUrl(key)) return null;
    if (_cache.containsKey(key)) {
      final value = _cache.remove(key);
      _cache[key] = value;
      return value;
    }
    if (_inFlight.add(key)) {
      unawaited(_extract(key));
    }
    return null;
  }

  static String _cacheDirPath() {
    final env = Platform.environment;
    final xdg = env['XDG_CACHE_HOME'];
    if (xdg != null && xdg.isNotEmpty) return '$xdg/denial/media-thumbs';
    final home = env['HOME'];
    if (home != null && home.isNotEmpty) {
      return '$home/.cache/denial/media-thumbs';
    }
    return '/tmp/denial-media-thumbs';
  }

  Future<void> _extract(String key) async {
    String? resolved;
    try {
      final String srcPath;
      if (key.startsWith('/')) {
        srcPath = key;
      } else {
        srcPath = Uri.parse(key).toFilePath();
      }
      final file = File(srcPath);
      if (!await file.exists()) {
        _store(key, null);
        return;
      }
      final stat = await file.stat();
      final digest = localVideoThumbCacheKey(
        srcPath,
        stat.modified.millisecondsSinceEpoch,
        stat.size,
      );
      final dirPath = _cacheDirPath();
      final outPath = '$dirPath/$digest.jpg';
      final outFile = File(outPath);
      if (await outFile.exists() && await outFile.length() > 0) {
        resolved = Uri.file(outPath).toString();
        return;
      }
      await Directory(dirPath).create(recursive: true);
      final tmpPath = '$dirPath/$digest.tmp.jpg';
      Future<bool> runSeek(String sec) async {
        final result = await runDetached('ffmpeg', <String>[
          '-y',
          '-ss',
          sec,
          '-i',
          srcPath,
          '-frames:v',
          '1',
          '-vf',
          'scale=480:-2',
          '-q:v',
          '3',
          tmpPath,
        ], timeout: const Duration(seconds: 4));
        if (result.exitCode != 0) return false;
        final tmp = File(tmpPath);
        return await tmp.exists() && await tmp.length() > 0;
      }

      var ok = await runSeek('2');
      if (!ok) ok = await runSeek('0');
      if (ok) {
        await File(tmpPath).rename(outPath);
        resolved = Uri.file(outPath).toString();
      } else {
        try {
          final tmp = File(tmpPath);
          if (await tmp.exists()) await tmp.delete();
        } on Object {
          // Best-effort temp cleanup.
        }
      }
    } on Object {
      resolved = null;
    } finally {
      _inFlight.remove(key);
      _store(key, resolved);
    }
  }

  void _store(String key, String? value) {
    _cache.remove(key);
    _cache[key] = value;
    while (_cache.length > _maxEntries) {
      _cache.remove(_cache.keys.first);
    }
    notifyListeners();
  }
}

final LinkedHashMap<String, double> _mediaArtAspectCache =
    LinkedHashMap<String, double>();

void _cacheMediaArtAspect(String url, double aspect) {
  if (url.isEmpty || aspect <= 0 || !aspect.isFinite) return;
  _mediaArtAspectCache.remove(url);
  _mediaArtAspectCache[url] = aspect;
  while (_mediaArtAspectCache.length > 64) {
    _mediaArtAspectCache.remove(_mediaArtAspectCache.keys.first);
  }
}

/// Cover art for the current track.
///
/// MPRIS hands the artwork over as `mpris:artUrl`, which the SDK has already
/// filtered to `file`, `http` or `https`. Players on this desktop publish a
/// local file far more often than a URL, and `Image.network` cannot read
/// `file://`, so the scheme picks the provider. Anything else, and any load
/// failure, falls back to the caller's placeholder.
class MediaArtwork extends StatefulWidget {
  const MediaArtwork({
    required this.url,
    required this.size,
    required this.radius,
    required this.fallback,
    this.adaptLandscape = false,
    super.key,
  });

  final String url;
  final double size;
  final double radius;
  final Widget fallback;

  /// When true, widens landscape thumbnails (such as 16:9 YouTube/Bilibili
  /// frames) into a 16:10 rounded box instead of cropping them into a square.
  final bool adaptLandscape;

  @override
  State<MediaArtwork> createState() => _MediaArtworkState();
}

class _MediaArtworkState extends State<MediaArtwork> {
  ImageStream? _stream;
  ImageStreamListener? _listener;

  void _untrackAspect() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    _stream = null;
    _listener = null;
  }

  void _syncAspectProbe() {
    _untrackAspect();
    final key = widget.url.trim();
    if (!widget.adaptLandscape || key.isEmpty) return;
    if (_mediaArtAspectCache.containsKey(key)) return;
    final provider = mediaArtImageProvider(key);
    if (provider == null) return;
    final stream = provider.resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener((ImageInfo info, bool _) {
      final w = info.image.width;
      final h = info.image.height;
      if (w > 0 && h > 0) {
        final aspect = w / h;
        _cacheMediaArtAspect(key, aspect);
        if (mounted) setState(() {});
      }
      _untrackAspect();
    }, onError: (Object _, StackTrace? _) => _untrackAspect());
    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
  }

  @override
  void initState() {
    super.initState();
    _syncAspectProbe();
  }

  @override
  void didUpdateWidget(covariant MediaArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url ||
        oldWidget.adaptLandscape != widget.adaptLandscape) {
      _syncAspectProbe();
    }
  }

  @override
  void dispose() {
    _untrackAspect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final key = widget.url.trim();
    final provider = mediaArtImageProvider(key);
    final aspect = widget.adaptLandscape ? _mediaArtAspectCache[key] : null;
    final bool isLandscape = aspect != null && aspect > 1.25;
    final double boxW = widget.size;
    final double boxH = isLandscape
        ? (widget.size * 0.60).roundToDouble()
        : widget.size;
    final dpr = math.max(
      MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0,
      2.0,
    );
    final targetShort = (widget.size * dpr).round().clamp(64, 512);
    final maxSide = (targetShort * 1.8).round().clamp(96, 768);
    final resized = provider == null
        ? null
        : ResizeImage(
            provider,
            width: maxSide,
            height: maxSide,
            policy: ResizeImagePolicy.fit,
          );
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: SizedBox(
        width: boxW,
        height: boxH,
        child: resized == null
            ? widget.fallback
            : Image(
                image: resized,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
                isAntiAlias: true,
                errorBuilder: (context, _, _) => widget.fallback,
              ),
      ),
    );
  }
}
