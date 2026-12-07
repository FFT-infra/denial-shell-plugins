import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart';
import 'package:denial_flutter_sdk/wallpaper.dart';
import 'package:denial_services/audio_spectrum_feed.dart';
import 'package:denial_services/kit_device_usage.dart';
import 'package:denial_services/lyric_service.dart';
import 'package:denial_services/shell_data_bus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Domain publisher handling `media`, `lyrics`, `media.spectrum`, `audio`,
/// `privacy`, `clipboard`, and `wallpaper` topics on [ShellDataBus].
class ShellDataBusMediaPublisher {
  ShellDataBusMediaPublisher({
    required this.ref,
    required this.services,
    required this.outputName,
    required this.isMounted,
    required this.bus,
    required this.setTopicSubs,
  });

  final WidgetRef ref;
  final ShellServices services;
  final String outputName;
  final bool Function() isMounted;
  final ShellDataBus bus;
  final void Function(
    String topic,
    bool active,
    List<ProviderSubscription<Object?>> Function() attach,
    void Function() publishNow,
  ) setTopicSubs;

  final Object _spectrumToken = Object();
  bool _disposed = false;
  bool _spectrumListening = false;
  Timer? _privacyTimer;
  final Map<int, String> _clipThumbPaths = <int, String>{};
  final Set<int> _clipThumbInFlight = <int>{};
  final Map<String, String> _artAccentCache = <String, String>{};
  final Set<String> _artAccentInFlight = <String>{};

  bool _demands(String topic) =>
      bus.hasSubscribers(topic) || bus.hasSubscribers('*');

  void reconcileAll() {
    reconcileMedia();
    reconcileSpectrum();
    reconcileAudio();
    reconcilePrivacy();
    reconcileClipboard();
    reconcileWallpaper();
  }

  void dispose() {
    _disposed = true;
    shellLyricService.follow(null);
    if (_spectrumListening) {
      AudioSpectrumFeed.instance.removeListener(_onSpectrumChanged);
      AudioSpectrumFeed.instance.release(_spectrumToken);
      _spectrumListening = false;
    }
    _privacyTimer?.cancel();
    _privacyTimer = null;
  }

  // ---------------------------------------------------------------------------
  // Media, Lyrics & PipeWire Spectrum
  // ---------------------------------------------------------------------------
  void reconcileMedia() {
    final active =
        _demands('media') ||
        _demands('lyrics') ||
        _demands('media.spectrum');
    setTopicSubs(
      'media',
      active,
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(services.media, (_, _) => publishMedia()),
        ref.listenManual(services.mediaPlayers, (_, _) => publishMedia()),
      ],
      publishMedia,
    );
    if (!active) {
      shellLyricService.follow(null);
      reconcileSpectrum();
    }
  }

  void syncLyricsFromMedia() {
    if (_disposed || !isMounted()) return;
    final media = ref.read(services.media).value;
    if (media == null || !media.available) {
      shellLyricService.follow(null);
      return;
    }
    shellLyricService.follow(
      LyricTrackDescriptor(
        serviceName: media.serviceName,
        title: media.title,
        artist: media.artistLabel,
        album: media.album,
        length: media.length,
        playing: media.playing,
        positionAt: media.positionAt,
      ),
    );
  }

  void publishMedia() {
    if (_disposed || !isMounted()) return;
    final media = ref.read(services.media).value;
    final players =
        ref.read(services.mediaPlayers).value ?? const <MprisPlaybackState>[];

    if (_demands('lyrics')) syncLyricsFromMedia();
    reconcileSpectrum();

    final now = DateTime.now();
    final lenMs = media?.length.inMilliseconds ?? 0;
    final posMs = media != null ? media.positionAt(now).inMilliseconds : 0;
    final progress = lenMs > 0
        ? ((posMs / lenMs) * 100).round().clamp(0, 100)
        : 0;
    final remMs = lenMs > posMs ? lenMs - posMs : 0;

    Map<String, Object?> encodePlayer(MprisPlaybackState p) {
      final pLen = p.length.inMilliseconds;
      final pPos = p.positionAt(now).inMilliseconds;
      return <String, Object?>{
        'available': p.available,
        'playing': p.playing,
        'status': p.status.name,
        'serviceName': p.serviceName,
        'identity': p.identity,
        'desktopEntry': p.desktopEntry,
        'title': p.title,
        'artist': p.artistLabel,
        'album': p.album,
        'artUrl': p.artUrl,
        'positionMs': pPos,
        'lengthMs': pLen,
        'progress': pLen > 0 ? ((pPos / pLen) * 100).round().clamp(0, 100) : 0,
        'canNext': p.canGoNext,
        'canPrev': p.canGoPrevious,
        'canSeek': p.seekable,
        'canRaise': p.canRaise,
      };
    }

    final artUrl = media?.artUrl ?? '';
    final cachedAccent = artUrl.isNotEmpty ? _artAccentCache[artUrl] : null;
    if (artUrl.isNotEmpty &&
        cachedAccent == null &&
        !_artAccentInFlight.contains(artUrl)) {
      _artAccentInFlight.add(artUrl);
      unawaited(_computeArtAccent(artUrl));
    }

    bus.publish('media', <String, Object?>{
      'available': media?.available ?? false,
      'playing': media?.playing ?? false,
      'status': media?.status.name ?? 'stopped',
      'serviceName': media?.serviceName ?? '',
      'identity': media?.identity ?? '',
      'desktopEntry': media?.desktopEntry ?? '',
      'title': media?.title ?? '',
      'artist': media?.artistLabel ?? '',
      'album': media?.album ?? '',
      'artUrl': artUrl,
      if (cachedAccent != null) 'artAccentHex': cachedAccent,
      'positionMs': posMs,
      'lengthMs': lenMs,
      'progress': progress,
      'elapsedLabel': _formatMmSs(posMs),
      'remainingLabel': lenMs > 0 ? '-${_formatMmSs(remMs)}' : '-0:00',
      'canNext': media?.canGoNext ?? false,
      'canPrev': media?.canGoPrevious ?? false,
      'canSeek': media?.seekable ?? false,
      'canRaise': media?.canRaise ?? false,
      'players': <Map<String, Object?>>[for (final p in players) encodePlayer(p)],
    });
  }

  Future<void> _computeArtAccent(String artUrl) async {
    try {
      Uint8List? bytes;
      if (artUrl.startsWith('/') || artUrl.startsWith('file://')) {
        final path = artUrl.startsWith('file://') ? artUrl.substring(7) : artUrl;
        final file = File(path);
        if (await file.exists()) {
          bytes = await file.readAsBytes();
        }
      } else if (artUrl.startsWith('http://') || artUrl.startsWith('https://')) {
        final uri = Uri.tryParse(artUrl);
        if (uri != null) {
          final client = HttpClient()
            ..connectionTimeout = const Duration(seconds: 4);
          try {
            final req = await client.getUrl(uri);
            final resp = await req.close();
            if (resp.statusCode >= 200 && resp.statusCode < 300) {
              final builder = BytesBuilder(copy: false);
              await for (final chunk in resp) {
                builder.add(chunk);
                if (builder.length > 4 * 1024 * 1024) break;
              }
              bytes = builder.takeBytes();
            }
          } finally {
            client.close(force: true);
          }
        }
      }
      if (bytes == null || bytes.isEmpty) return;
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 24,
        targetHeight: 24,
      );
      final frame = await codec.getNextFrame();
      codec.dispose();
      final bd = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      frame.image.dispose();
      if (bd == null || bd.lengthInBytes < 4) return;
      final raw = bd.buffer.asUint8List();
      var bestScore = -1.0;
      var bestR = 77;
      var bestG = 163;
      var bestB = 255;
      for (var i = 0; i + 3 < raw.length; i += 4) {
        final a = raw[i + 3];
        if (a < 128) continue;
        final r = raw[i];
        final g = raw[i + 1];
        final b = raw[i + 2];
        final maxC = math.max(r, math.max(g, b));
        final minC = math.min(r, math.min(g, b));
        final chroma = (maxC - minC).toDouble();
        final lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
        final midBoost = 1.0 - ((lum - 128.0).abs() / 160.0).clamp(0.0, 0.7);
        final score = chroma * midBoost;
        if (score > bestScore) {
          bestScore = score;
          bestR = r;
          bestG = g;
          bestB = b;
        }
      }
      String hx(int v) => v.toRadixString(16).padLeft(2, '0').toUpperCase();
      final hex = '#${hx(bestR)}${hx(bestG)}${hx(bestB)}';
      if (_artAccentCache.length > 24) _artAccentCache.clear();
      _artAccentCache[artUrl] = hex;
      if (!_disposed && isMounted()) {
        bus.publishPath('media.artAccentHex', hex);
      }
    } catch (_) {
      // Malformed or transient artwork bytes fail silently.
    } finally {
      _artAccentInFlight.remove(artUrl);
    }
  }

  void reconcileSpectrum() {
    final wants = _demands('media.spectrum');
    final playing =
        wants &&
        isMounted() &&
        (ref.read(services.media).value?.playing ?? false);
    if (wants && !_spectrumListening) {
      _spectrumListening = true;
      AudioSpectrumFeed.instance.addListener(_onSpectrumChanged);
    } else if (!wants && _spectrumListening) {
      _spectrumListening = false;
      AudioSpectrumFeed.instance.removeListener(_onSpectrumChanged);
      AudioSpectrumFeed.instance.release(_spectrumToken);
      return;
    }
    if (_spectrumListening) {
      AudioSpectrumFeed.instance.setDemand(_spectrumToken, active: playing);
    }
  }

  void _onSpectrumChanged() {
    if (_disposed || !_spectrumListening) return;
    bus.publishPath('media.spectrum', AudioSpectrumFeed.instance.bands);
  }

  static String _formatMmSs(int ms) {
    final sec = (ms < 0 ? 0 : ms) ~/ 1000;
    final m = sec ~/ 60;
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  // ---------------------------------------------------------------------------
  // Audio & Privacy
  // ---------------------------------------------------------------------------
  void reconcileAudio() {
    setTopicSubs(
      'audio',
      _demands('audio'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(services.volumeAvailable, (_, _) => publishAudio()),
        ref.listenManual(services.volume, (_, _) => publishAudio()),
        ref.listenManual(services.muted, (_, _) => publishAudio()),
        ref.listenManual(audioDevicesProvider, (_, _) => publishAudio()),
        ref.listenManual(appAudioProvider, (_, _) => publishAudio()),
        ref.listenManual(microphonesProvider, (_, _) => publishAudio()),
      ],
      publishAudio,
    );
  }

  static String _audioIconKind(AudioOutputDevice d) {
    final lower = '${d.name} ${d.description}'.toLowerCase();
    if (lower.contains('bluez') || lower.contains('bluetooth')) {
      return 'bluetooth';
    }
    if (lower.contains('headphone') ||
        lower.contains('headset') ||
        lower.contains('ear')) {
      return 'headphones';
    }
    if (lower.contains('hdmi') || lower.contains('displayport')) return 'hdmi';
    return 'speaker';
  }

  void publishAudio() {
    if (_disposed || !isMounted()) return;
    final avail = ref.read(services.volumeAvailable);
    final vol = (ref.read(services.volume) * 100).round().clamp(0, 100);
    final muted = ref.read(services.muted);
    final devState = ref.read(audioDevicesProvider);
    final appState = ref.read(appAudioProvider);
    final mic = ref.read(microphonesProvider);

    final byId = <int, String>{
      for (final d in devState.devices) d.id: d.name,
    };
    final activeOut = devState.activeDevice;
    AudioDevice? activeIn;
    if (mic != null) {
      for (final d in mic.devices) {
        if (d.active) {
          activeIn = d;
          break;
        }
      }
    }

    bus.publish('audio', <String, Object?>{
      'available': avail,
      'volume': vol,
      'muted': muted,
      'activeOutput': activeOut == null
          ? null
          : <String, Object?>{
              'id': activeOut.id,
              'name': activeOut.name,
              'description': activeOut.description,
              'iconKind': _audioIconKind(activeOut),
            },
      'outputs': <Map<String, Object?>>[
        for (final d in devState.devices)
          <String, Object?>{
            'id': d.id,
            'name': d.name,
            'description': d.description,
            'active': d.active,
            'available': d.available,
            'iconKind': _audioIconKind(d),
          },
      ],
      'apps': <Map<String, Object?>>[
        for (final s in appState.streams)
          <String, Object?>{
            'id': s.id,
            'name': s.name,
            'appId': s.appId,
            'volume': (s.level * 100).round().clamp(0, 100),
            'muted': s.muted,
            'deviceId': s.deviceId,
            'outputName': byId[s.deviceId] ?? '',
            'sinkName': byId[s.deviceId] ?? '',
          },
      ],
      'mic': <String, Object?>{
        'available': mic != null && mic.devices.isNotEmpty,
        'volume': mic == null ? 0 : (mic.level * 100).round().clamp(0, 100),
        'muted': mic?.muted ?? false,
        'activeInput': activeIn == null
            ? null
            : <String, Object?>{
                'id': activeIn.id,
                'name': activeIn.name,
                'description': activeIn.description,
              },
        'inputs': <Map<String, Object?>>[
          if (mic != null)
            for (final d in mic.devices)
              <String, Object?>{
                'id': d.id,
                'name': d.name,
                'description': d.description,
                'active': d.active,
                'available': d.available,
              },
        ],
      },
    });
  }

  void reconcilePrivacy() {
    final active = _demands('privacy');
    setTopicSubs(
      'privacy',
      active,
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(microphonesProvider, (_, _) => unawaited(probePrivacy())),
        ref.listenManual(screenRecordingProvider, (_, _) => unawaited(probePrivacy())),
      ],
      () => unawaited(probePrivacy()),
    );
    if (active && _privacyTimer == null) {
      _privacyTimer = Timer.periodic(
        const Duration(seconds: 4),
        (_) => unawaited(probePrivacy()),
      );
    } else if (!active && _privacyTimer != null) {
      _privacyTimer?.cancel();
      _privacyTimer = null;
    }
  }

  Future<void> probePrivacy() async {
    if (_disposed || !isMounted()) return;
    final uses = await KitDeviceUsage.probe();
    if (_disposed || !isMounted()) return;
    final mic = ref.read(microphonesProvider);
    final rec = ref.read(screenRecordingProvider);

    final micUsers = <Map<String, Object?>>[
      for (final u in uses)
        if (u.kind == KitDeviceUseKind.microphone)
          <String, Object?>{'pid': u.pid, 'appId': u.appId, 'name': u.name},
      if (mic != null)
        for (final r in mic.recordings)
          if (!uses.any((u) => u.kind == KitDeviceUseKind.microphone && u.name == r.name))
            <String, Object?>{'pid': 0, 'appId': r.appId, 'name': r.name},
    ];
    final camUsers = <Map<String, Object?>>[
      for (final u in uses)
        if (u.kind == KitDeviceUseKind.camera)
          <String, Object?>{'pid': u.pid, 'appId': u.appId, 'name': u.name},
    ];
    final screenUsers = <Map<String, Object?>>[
      for (final u in uses)
        if (u.kind == KitDeviceUseKind.systemAudio)
          <String, Object?>{'pid': u.pid, 'appId': u.appId, 'name': u.name},
      if (rec.recording)
        const <String, Object?>{
          'pid': 0,
          'appId': 'org.denial.ScreenRecorder',
          'name': 'Screen Recording',
        },
    ];

    bus.publish('privacy', <String, Object?>{
      'micActive': micUsers.isNotEmpty,
      'cameraActive': camUsers.isNotEmpty,
      'screenCaptureActive': screenUsers.isNotEmpty || rec.recording,
      'micUsers': micUsers,
      'cameraUsers': camUsers,
      'screenCaptureUsers': screenUsers,
    });
  }

  // ---------------------------------------------------------------------------
  // Clipboard History (`clipboard.*`) — Denial 0.6.14 ClipboardHistoryService
  // ---------------------------------------------------------------------------
  void reconcileClipboard() {
    setTopicSubs(
      'clipboard',
      _demands('clipboard'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(clipboardHistoryProvider, (_, _) => publishClipboard()),
      ],
      publishClipboard,
    );
  }

  void publishClipboard() {
    if (_disposed || !isMounted()) return;
    final state = ref.read(clipboardHistoryProvider);
    final snap = state.snapshot;
    final entries = state.entries;
    bus.publish('clipboard', <String, Object?>{
      'available': snap != null,
      'loading': state.loading,
      'paused': snap?.paused ?? false,
      'locked': snap?.locked ?? false,
      'revision': snap?.revision ?? 0,
      'activeId': snap?.activeId,
      'count': entries.length,
      'items': <Map<String, Object?>>[
        for (final entry in entries.take(40))
          () {
            String? thumbPath;
            if (entry.isImage) {
              thumbPath = _clipThumbPaths[entry.id];
              if (thumbPath == null &&
                  !_clipThumbInFlight.contains(entry.id) &&
                  _clipThumbInFlight.length < 4 &&
                  entry.mimeTypes.isNotEmpty) {
                unawaited(_ensureClipThumb(entry.id, entry.primaryMimeType));
              }
            }
            return <String, Object?>{
              'id': entry.id,
              'preview': entry.preview,
              'mimeType': entry.mimeTypes.isNotEmpty ? entry.primaryMimeType : '',
              'kind': entry.kind.name,
              'isImage': entry.isImage,
              if (thumbPath != null) 'thumbnailPath': thumbPath,
              if (thumbPath != null) 'imagePath': thumbPath,
              'width': entry.width,
              'height': entry.height,
              'byteLength': entry.byteLength,
              'pinned': entry.pinned,
              'active': entry.active,
              'sourceAppId': entry.sourceAppId,
              'sourceTitle': entry.sourceTitle,
              'capturedAtMs': entry.capturedAt.millisecondsSinceEpoch,
            };
          }(),
      ],
    });
  }

  Future<void> _ensureClipThumb(int itemId, String mimeType) async {
    if (_disposed || _clipThumbInFlight.contains(itemId)) return;
    _clipThumbInFlight.add(itemId);
    try {
      final ext = switch (mimeType) {
        'image/jpeg' || 'image/jpg' => 'jpg',
        'image/webp' => 'webp',
        'image/gif' => 'gif',
        _ => 'png',
      };
      final env = Platform.environment;
      final cacheBase = env['XDG_CACHE_HOME'] ?? '${env['HOME']}/.cache';
      final dir = Directory('$cacheBase/denial/clipboard_thumbs');
      await dir.create(recursive: true);
      final target = File('${dir.path}/clip_$itemId.$ext');
      if (await target.exists()) {
        _clipThumbPaths[itemId] = target.path;
        if (!_disposed && isMounted()) publishClipboard();
        return;
      }
      final data = await ref
          .read(clipboardHistoryServiceProvider)
          .readData(itemId, mimeType);
      if (_disposed || data.bytes.isEmpty || data.bytes.length > 8 * 1024 * 1024) {
        return;
      }
      final tmp = File('${target.path}.$pid.tmp');
      await tmp.writeAsBytes(data.bytes, flush: true);
      await tmp.rename(target.path);
      _clipThumbPaths[itemId] = target.path;
      if (_clipThumbPaths.length > 32) {
        final evictId = _clipThumbPaths.keys.first;
        final evictPath = _clipThumbPaths.remove(evictId);
        if (evictPath != null) {
          try {
            await File(evictPath).delete();
          } on FileSystemException {
            // Ignore cleanup race.
          }
        }
      }
      if (!_disposed && isMounted()) publishClipboard();
    } on Object {
      // Ignore transient clipboard read errors cleanly.
    } finally {
      _clipThumbInFlight.remove(itemId);
    }
  }

  // ---------------------------------------------------------------------------
  // Wallpaper (`wallpaper.*`) — Denial 0.6.14 WallpaperController
  // ---------------------------------------------------------------------------
  void reconcileWallpaper() {
    setTopicSubs(
      'wallpaper',
      _demands('wallpaper'),
      () => <ProviderSubscription<Object?>>[
        ref.listenManual(wallpaperControllerProvider, (_, _) => publishWallpaper()),
      ],
      publishWallpaper,
    );
  }

  void publishWallpaper() {
    if (_disposed || !isMounted()) return;
    final wp = ref.read(wallpaperControllerProvider);
    final assignment = wp.assignment;
    final activeRes = assignment.forOutput(outputName);
    final align = assignment.alignmentForOutput(outputName);
    final darkness =
        assignment.outputDarknessOverrides[outputName] ??
        assignment.allDarkness;
    final zoom = assignment.zoomForOutput(outputName);

    bus.publish('wallpaper', <String, Object?>{
      'currentPath': activeRes.path,
      'kind': activeRes.kind.name,
      'persistenceValue': activeRes.persistenceValue,
      'darkness': darkness,
      'zoom': zoom,
      'alignmentX': align.x,
      'alignmentY': align.y,
      'selectorVisible': wp.selectorVisible,
      'loading': wp.loading,
      'candidateCount': wp.candidates.length,
      'candidates': <Map<String, Object?>>[
        for (final c in wp.candidates.take(24))
          <String, Object?>{
            'key': c.key,
            'id': c.id,
            'providerId': c.providerId,
            'label': c.label,
            'previewUri': c.previewUri.toString(),
            'width': c.width,
            'height': c.height,
            'persistenceValue': c.resource?.persistenceValue ?? '',
          },
      ],
    });
  }
}
