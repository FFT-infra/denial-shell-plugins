import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/wallpaper.dart';
import 'package:denial_services/dynamic_wallpaper_protocol.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opt-in flag enabling external dynamic/video wallpaper handshake signals.
/// Defaults strictly to `false` (zero background processes or I/O).
final ValueNotifier<bool> kitDynamicWallpaperEnabled = ValueNotifier<bool>(
  kitStore.read()['dynamicWallpaperEnabled'] == true,
);

/// Shared runtime protocol instance wired into [WallpaperRotationController].
final DynamicWallpaperProtocol shellDynamicWallpaperProtocol =
    DynamicWallpaperProtocol();

/// Zero-Idle automatic wallpaper rotation controller driven by
/// [kitWallpaperRotateEnabled], [kitWallpaperRotateMinutes],
/// [kitWallpaperShuffle], [kitWallpaperTargetOutput], and
/// [kitDynamicWallpaperEnabled].
///
/// Holds zero timers and performs zero dynamic-wallpaper I/O when disabled.
class WallpaperRotationController {
  WallpaperRotationController({
    required this.ref,
    required this.isMounted,
  });

  final WidgetRef ref;
  final bool Function() isMounted;

  static final math.Random _rng = math.Random();
  Timer? _timer;
  bool _started = false;
  bool _disposed = false;
  int _activeMinutes = 0;

  void start() {
    if (_started || _disposed) return;
    _started = true;
    kitWallpaperRotateEnabled.addListener(_syncTimer);
    kitWallpaperRotateMinutes.addListener(_syncTimer);
    kitDynamicWallpaperEnabled.addListener(_syncDynamicWallpaper);
    _syncTimer();
    _syncDynamicWallpaper();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    kitWallpaperRotateEnabled.removeListener(_syncTimer);
    kitWallpaperRotateMinutes.removeListener(_syncTimer);
    kitDynamicWallpaperEnabled.removeListener(_syncDynamicWallpaper);
    _stopTimer();
    if (shellDynamicWallpaperProtocol.enabled) {
      unawaited(shellDynamicWallpaperProtocol.setEnabled(false));
    }
  }

  void _syncDynamicWallpaper() {
    if (_disposed || !isMounted()) return;
    final want = kitDynamicWallpaperEnabled.value;
    if (want == shellDynamicWallpaperProtocol.enabled) return;
    unawaited(shellDynamicWallpaperProtocol.setEnabled(want));
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
    _activeMinutes = 0;
  }

  void _syncTimer() {
    if (_disposed || !isMounted() || !kitWallpaperRotateEnabled.value) {
      _stopTimer();
      return;
    }
    final mins = kitWallpaperRotateMinutes.value.clamp(1, 1440);
    if (_timer != null && _activeMinutes == mins) return;
    _stopTimer();
    _activeMinutes = mins;
    _timer = Timer.periodic(Duration(minutes: mins), (_) {
      if (!_disposed && isMounted() && kitWallpaperRotateEnabled.value) {
        unawaited(rotateOnce(ref));
      } else {
        _stopTimer();
      }
    });
  }

  /// Resolves the active [WallpaperTarget] from [kitWallpaperTargetOutput].
  static WallpaperTarget activeTarget() {
    final out = kitWallpaperTargetOutput.value.trim();
    return out.isEmpty
        ? const WallpaperTarget.all()
        : WallpaperTarget.output(out);
  }

  /// Advances the wallpaper once (sequentially or shuffled) against
  /// [localWallpaperSourceProvider] and commits it via [wallpaperControllerProvider].
  static Future<bool> rotateOnce(
    WidgetRef ref, {
    WallpaperTarget? targetOverride,
    bool? shuffleOverride,
  }) async {
    try {
      final source = ref.read(localWallpaperSourceProvider);
      final page = await source.search(
        const WallpaperQuery(
          text: '',
          page: 1,
          limit: 64,
          targetPixelSize: Size(1920, 1080),
        ),
      );
      final items = page.items;
      if (items.isEmpty) return false;

      final ctrl = ref.read(wallpaperControllerProvider.notifier);
      final exp = ref.read(wallpaperControllerProvider);
      final target = targetOverride ?? activeTarget();
      final currentPath = exp.assignment.forTarget(target).path;
      final shuffle = shuffleOverride ?? kitWallpaperShuffle.value;

      WallpaperCandidate chosen;
      if (shuffle && items.length > 1) {
        final pool = items
            .where((c) => c.resource?.path != currentPath)
            .toList(growable: false);
        final list = pool.isNotEmpty ? pool : items;
        chosen = list[_rng.nextInt(list.length)];
      } else {
        final idx = items.indexWhere((c) => c.resource?.path == currentPath);
        chosen = items[(idx + 1) % items.length];
      }

      final resource = chosen.resource ?? await ctrl.resolveCandidate(chosen);
      if (resource == null) return false;
      ctrl.commitCandidate(
        chosen,
        resource,
        revealOriginFraction: const Offset(0.5, 0.5),
        target: target,
      );
      return true;
    } on Object {
      return false;
    }
  }
}
