import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_layer.dart' show kitOpenPanel;
import 'package:denial_design/kit_store.dart' show kitStore;
import 'package:denial_design/kit_window_app_rules.dart';
import 'package:denial_flutter_sdk/models.dart' show DenialWindow;
import 'package:denial_flutter_sdk/shell.dart' show userAppWindowsProvider;
import 'package:denial_flutter_sdk/state.dart' show shellControllerProvider;
import 'package:denial_flutter_sdk/surfaces.dart' show ShellSurfaceEnvironment;
import 'package:denial_services/window_edge_color_sampler.dart'
    show sampleWaylandRegionMedianArgb;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const String _kWindowAppRulesStoreKey = 'windowAppTitlebarRules';

/// Persisted per-app window titlebar appearance rules and global auto-fusion
/// switch.
final ValueNotifier<KitWindowAppRulesState> kitWindowAppRules =
    ValueNotifier<KitWindowAppRulesState>(
      KitWindowAppRulesState.fromJson(
        kitStore.read()[_kWindowAppRulesStoreKey],
      ),
    );

void _persistWindowAppRules(KitWindowAppRulesState next) {
  if (kitWindowAppRules.value == next) return;
  kitWindowAppRules.value = next;
  kitStore.put(_kWindowAppRulesStoreKey, next.toJson());
}

void setKitWindowAutoFusionEnabled(bool enabled) {
  _persistWindowAppRules(kitWindowAppRules.value.withAutoFusion(enabled));
}

void setKitWindowAppRule(KitWindowAppRule rule) {
  _persistWindowAppRules(kitWindowAppRules.value.withRule(rule));
}

void removeKitWindowAppRule(String appId) {
  _persistWindowAppRules(kitWindowAppRules.value.withoutRule(appId));
}

/// Live top-edge sampled colors for SSD windows, keyed by `'obj:<id>'` and
/// `'app:<normalizedAppId>'`.
final ValueNotifier<Map<String, int>> kitWindowSampledColors =
    ValueNotifier<Map<String, int>>(const <String, int>{});

String _objSampleKey(int objectId) => 'obj:$objectId';

/// Looks up the best available auto-fusion color for [window]:
/// 1. Compositor-reported opaque `window.statusColorArgb`
/// 2. Per-window top-edge sample (`obj:<objectId>`)
/// 3. Cached per-app sample (`app:<normalizedAppId>`)
int? lookupWindowSampledColor(DenialWindow window) {
  final reported = window.statusColorArgb;
  if (reported != null && ((reported >> 24) & 0xFF) >= 0xC0) {
    return 0xFF000000 | (reported & 0x00FFFFFF);
  }
  final cache = kitWindowSampledColors.value;
  final byObj = cache[_objSampleKey(window.objectId)];
  if (byObj != null) return byObj;
  final norm = normalizeWindowAppId(window.appId);
  if (norm.isEmpty) return null;
  return cache['app:$norm'];
}

/// Looks up the most recently sampled top-edge color for [appId], used by the
/// Settings preview swatch.
int? lookupAppSampledColor(String appId) {
  final norm = normalizeWindowAppId(appId);
  if (norm.isEmpty) return null;
  return kitWindowSampledColors.value['app:$norm'];
}

/// Records a newly sampled top-edge color for [objectId] / [appId] with
/// RGB-distance hysteresis (`>= 10.0`) so subtle toolbar animations or cursor
/// blinks never cause titlebar flicker.
///
/// Transient child dialogs pass [updateAppCache] = `false` so a light modal
/// dialog (e.g. "About" or File Picker) never contaminates a dark parent app's
/// shared `app:<appId>` color cache.
void recordWindowSampledColor({
  required int objectId,
  required String appId,
  required int argb,
  bool updateAppCache = true,
}) {
  final opaque = 0xFF000000 | (argb & 0x00FFFFFF);
  final current = kitWindowSampledColors.value;
  final objKey = _objSampleKey(objectId);
  final norm = normalizeWindowAppId(appId);
  final appKey = (updateAppCache && norm.isNotEmpty) ? 'app:$norm' : null;

  final prevObj = current[objKey];
  final prevApp = appKey != null ? current[appKey] : null;
  final objChanged =
      prevObj == null || kitRgbColorDistance(prevObj, opaque) >= 10.0;
  final appChanged =
      appKey != null &&
      (prevApp == null || kitRgbColorDistance(prevApp, opaque) >= 10.0);
  if (!objChanged && !appChanged) return;

  final next = Map<String, int>.from(current);
  if (objChanged) next[objKey] = opaque;
  if (appChanged) next[appKey] = opaque;
  kitWindowSampledColors.value = Map<String, int>.unmodifiable(next);
}

/// Clears the cached sample for [appId] (both app-level and any active window
/// object entries for that app) so the next focus performs a fresh one-shot
/// top-edge sample.
final ValueNotifier<int> kitWindowSampleResetNonce = ValueNotifier<int>(0);

void requestWindowAppResample(String appId, {Iterable<int> objectIds = const <int>[]}) {
  final norm = normalizeWindowAppId(appId);
  if (norm.isEmpty) return;
  final next = Map<String, int>.from(kitWindowSampledColors.value)
    ..remove('app:$norm');
  for (final id in objectIds) {
    next.remove(_objSampleKey(id));
  }
  kitWindowSampledColors.value = Map<String, int>.unmodifiable(next);
  kitWindowSampleResetNonce.value++;
}

bool _isNearPureBlack(int argb) {
  final r = (argb >> 16) & 0xFF;
  final g = (argb >> 8) & 0xFF;
  final b = argb & 0xFF;
  return r < 12 && g < 12 && b < 12;
}

/// Non-interactive `aboveWindows` controller that performs a single one-shot
/// async Wayland top-edge strip sample (~15ms on tmpfs) once per newly opened
/// opaque SSD window after it settles, so its titlebar fuses seamlessly into a
/// macOS Unified Titlebar without ever shifting color while dragging windows.
///
/// Skips translucent/glass local Flutter windows (such as Denial Settings) and
/// pauses while shell panels, overview, lock screen, or desktop view are open.
class ShellWindowColorProbe extends ConsumerStatefulWidget {
  const ShellWindowColorProbe({required this.environment, super.key});

  final ShellSurfaceEnvironment environment;

  @override
  ConsumerState<ShellWindowColorProbe> createState() =>
      _ShellWindowColorProbeState();
}

class _ShellWindowColorProbeState extends ConsumerState<ShellWindowColorProbe> {
  // Wait past Denial's ~300ms window entrance animation and the app's first
  // painted frame so grim never captures a fading/empty surface.
  static const Duration _settleDelay = Duration(milliseconds: 650);

  final Set<int> _sampledObjectIds = <int>{};
  final Set<int> _recheckedBlackObjectIds = <int>{};
  Timer? _debounceTimer;
  Timer? _blackRecheckTimer;
  int? _pendingObjectId;
  Rect? _pendingGeometry;
  bool _inFlight = false;

  @override
  void initState() {
    super.initState();
    kitWindowAppRules.addListener(_onChanged);
    kitOpenPanel.addListener(_onChanged);
    kitWindowSampleResetNonce.addListener(_onResetRequested);
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _blackRecheckTimer?.cancel();
    kitWindowAppRules.removeListener(_onChanged);
    kitOpenPanel.removeListener(_onChanged);
    kitWindowSampleResetNonce.removeListener(_onResetRequested);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _onResetRequested() {
    _sampledObjectIds.clear();
    _recheckedBlackObjectIds.clear();
    _blackRecheckTimer?.cancel();
    if (mounted) setState(() {});
  }

  DenialWindow? _resolveProbeTarget(KitWindowAppRulesState rules) {
    final env = widget.environment;
    if (env.overview ||
        env.locked ||
        env.desktopVisible ||
        env.fullscreen ||
        kitOpenPanel.value != null) {
      return null;
    }
    final fgId = ref.watch(
      shellControllerProvider.select((s) => s.foregroundObjectId),
    );
    if (fgId == null) return null;
    final windows = ref.watch(userAppWindowsProvider);
    for (final w in windows) {
      if (w.objectId != fgId) continue;
      if (w.monitorId != env.output.monitorId ||
          w.minimized ||
          w.fullscreen ||
          !w.serverSideDecorated ||
          w.clientTitleBar ||
          w.isLocalFlutter ||
          w.opacity < 0.99) {
        return null;
      }
      if (!rules.needsLiveSampleFor(w.appId)) return null;
      final reported = w.statusColorArgb;
      if (reported != null && ((reported >> 24) & 0xFF) >= 0xC0) return null;
      return w;
    }
    return null;
  }

  void _scheduleOneShotSample(DenialWindow target) {
    // Once a window has been sampled cleanly, never re-sample it just because
    // the user drags or moves it across different wallpaper regions.
    if (_sampledObjectIds.contains(target.objectId)) return;
    final geom = target.geometry;
    if (geom == null || geom.width < 80.0 || geom.height < 24.0) return;

    if (_pendingObjectId == target.objectId &&
        _pendingGeometry == geom &&
        _debounceTimer?.isActive == true) {
      return;
    }
    _debounceTimer?.cancel();
    _pendingObjectId = target.objectId;
    _pendingGeometry = geom;
    _debounceTimer = Timer(_settleDelay, () {
      _debounceTimer = null;
      _pendingObjectId = null;
      _pendingGeometry = null;
      unawaited(_captureSample(target.objectId));
    });
  }

  Future<void> _captureSample(int expectedObjectId) async {
    if (!mounted || _inFlight || kitOpenPanel.value != null) return;
    final env = widget.environment;
    if (env.overview || env.locked || env.desktopVisible || env.fullscreen) {
      return;
    }
    final fgId = ref.read(shellControllerProvider).foregroundObjectId;
    if (fgId != expectedObjectId) return;

    DenialWindow? target;
    for (final w in ref.read(userAppWindowsProvider)) {
      if (w.objectId == expectedObjectId) {
        target = w;
        break;
      }
    }
    if (target == null ||
        target.minimized ||
        target.fullscreen ||
        !target.serverSideDecorated ||
        target.clientTitleBar ||
        target.isLocalFlutter ||
        target.opacity < 0.99) {
      return;
    }
    // `DenialWindow.geometry` is already the screen-space client content rect
    // (positioned immediately below the server-side titlebar). Sampling 3px
    // below `geometry.top` hits the app's true top toolbar/menubar strip with
    // zero titlebar overlap and zero overshoot into lower panes.
    final screenRect = target.geometry;
    if (screenRect == null ||
        screenRect.width < 80.0 ||
        screenRect.height < 24.0) {
      return;
    }

    final outRect = env.output.logicalRect;
    final inset = math.min(32.0, screenRect.width * 0.14);
    final rawProbe = Rect.fromLTWH(
      screenRect.left + inset,
      screenRect.top + 3.0,
      math.max(32.0, screenRect.width - inset * 2.0),
      4.0,
    );
    final clipped = rawProbe.intersect(outRect);
    if (clipped.isEmpty || clipped.width < 24.0 || clipped.height < 2.0) {
      return;
    }

    _inFlight = true;
    try {
      final argb = await sampleWaylandRegionMedianArgb(
        x: clipped.left.round(),
        y: clipped.top.round(),
        width: clipped.width.round(),
        height: clipped.height.round(),
      );
      if (!mounted || argb == null || kitOpenPanel.value != null) return;
      if (ref.read(shellControllerProvider).foregroundObjectId !=
          expectedObjectId) {
        return;
      }
      _sampledObjectIds.add(expectedObjectId);
      final isTransient = target.transientParentObjectId != null;
      recordWindowSampledColor(
        objectId: target.objectId,
        appId: target.appId,
        argb: argb,
        updateAppCache: !isTransient,
      );
      // Some GPU/Electron/Java windows paint a brief black frame on startup
      // before their UI finishes rendering. Perform a single delayed re-check
      // (never triggered by dragging) when the initial sample is near-black.
      if (_isNearPureBlack(argb) &&
          _recheckedBlackObjectIds.add(expectedObjectId)) {
        _blackRecheckTimer?.cancel();
        _blackRecheckTimer = Timer(const Duration(milliseconds: 1600), () {
          if (!mounted) return;
          unawaited(_captureSample(expectedObjectId));
        });
      }
    } finally {
      _inFlight = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final target = _resolveProbeTarget(kitWindowAppRules.value);
    if (target != null) {
      _scheduleOneShotSample(target);
    }
    return const SizedBox.shrink();
  }
}
