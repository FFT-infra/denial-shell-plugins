import 'dart:async';

import 'package:denial_design/kit_layer.dart' show closeKitPanel, kitOpenPanel;
import 'package:denial_flutter_sdk/input.dart'
    show ShellInputRegion, ShellKeyboardPolicy, ShellPointerPolicy;
import 'package:denial_flutter_sdk/models.dart' show DisplayOutput;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_module_engine/kit_module_runtime.dart'
    show KitModPanelCallbacks, KitModPanelScope;
import 'package:denial_module_engine/kit_module_schema.dart'
    show shellManifestRegistry;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../workspace_overview_cards.dart' show resolveWorkspaceOutputWallpaper;
import 'launchpad_prefs.dart';
import 'launchpad_render_cache.dart' show LaunchpadBlurredWallpaperCache;
import 'launchpad_view.dart';

/// Singleton lifecycle controller for the permanently warm Launchpad surface.
///
/// Mirrors native window `orderFront` / `orderOut`: Launchpad mounts lazily on
/// first open, then stays warm in memory (`Offstage + TickerMode(false)` with
/// `ShellInputRegion(active: false)` when hidden) so subsequent opens execute
/// zero widget-tree construction, zero icon decoding, and zero blur baking.
class LaunchpadRuntimeController extends ChangeNotifier {
  bool _isOpen = false;
  bool _hasEverOpened = false;
  int? _targetMonitorId;
  bool _dockPeekActive = false;
  int _openEpoch = 0;

  bool get isOpen => _isOpen;
  bool get hasEverOpened => _hasEverOpened;
  int? get targetMonitorId => _targetMonitorId;
  bool get dockPeekActive => _dockPeekActive;
  int get openEpoch => _openEpoch;

  bool isVisibleOnOutput({
    required int monitorId,
    required bool isActiveOverlayTarget,
  }) {
    if (!_isOpen) return false;
    if (_targetMonitorId == null) return isActiveOverlayTarget;
    return _targetMonitorId == monitorId;
  }

  /// Whether the Dock should be promoted above Launchpad in `aboveWindows`
  /// z-order (windowed card mode, explicit fullscreen Dock toggle, or live
  /// bottom-edge drag-to-Dock peek).
  bool shouldKeepDockAbove({
    required int monitorId,
    required bool isActiveOverlayTarget,
  }) {
    if (!isVisibleOnOutput(
      monitorId: monitorId,
      isActiveOverlayTarget: isActiveOverlayTarget,
    )) {
      return false;
    }
    return shellLaunchpadPrefs.isWindowed ||
        shellLaunchpadPrefs.showDockInFullscreen ||
        _dockPeekActive;
  }

  /// Whether the Top Bar should stay above Launchpad in `aboveWindows` z-order.
  bool shouldKeepTopBarAbove({
    required int monitorId,
    required bool isActiveOverlayTarget,
  }) {
    if (!isVisibleOnOutput(
      monitorId: monitorId,
      isActiveOverlayTarget: isActiveOverlayTarget,
    )) {
      return false;
    }
    return shellLaunchpadPrefs.isWindowed ||
        shellLaunchpadPrefs.showTopBarInFullscreen;
  }

  void open({int? monitorId}) {
    closeKitPanel();
    _hasEverOpened = true;
    _targetMonitorId = monitorId;
    _dockPeekActive = false;
    _isOpen = true;
    _openEpoch++;
    notifyListeners();
  }

  void close() {
    if (!_isOpen && !_dockPeekActive) return;
    _isOpen = false;
    _dockPeekActive = false;
    notifyListeners();
  }

  void toggle({int? monitorId}) {
    if (_isOpen &&
        (monitorId == null ||
            _targetMonitorId == null ||
            _targetMonitorId == monitorId)) {
      close();
    } else {
      open(monitorId: monitorId);
    }
  }

  void setDockPeek(bool active) {
    final next = active && _isOpen;
    if (_dockPeekActive == next) return;
    _dockPeekActive = next;
    notifyListeners();
  }
}

final LaunchpadRuntimeController shellLaunchpadRuntime =
    LaunchpadRuntimeController();

/// Permanently warm overlay host mounted inside `ShellLayerHost` on the
/// `aboveWindows` layer.
///
/// - Before first open: renders `SizedBox.shrink()` (0 widgets, 0 memory).
/// - Once opened: retains `LaunchpadView` mounted across closes, freezing all
///   tickers (`TickerMode(enabled: false)`), layout/paint (`Offstage`), and
///   Wayland input capture (`ShellInputRegion(active: false)`) while hidden.
class LaunchpadWarmOverlayHost extends ConsumerStatefulWidget {
  const LaunchpadWarmOverlayHost({
    required this.output,
    required this.isActiveOverlayTarget,
    required this.services,
    this.topInsetReserve = 0.0,
    this.bottomInsetReserve = 0.0,
    super.key,
  });

  final DisplayOutput output;
  final bool isActiveOverlayTarget;
  final ShellServices services;
  final double topInsetReserve;
  final double bottomInsetReserve;

  @override
  ConsumerState<LaunchpadWarmOverlayHost> createState() =>
      _LaunchpadWarmOverlayHostState();
}

class _LaunchpadWarmOverlayHostState
    extends ConsumerState<LaunchpadWarmOverlayHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _presentCtrl;
  Timer? _prewarmTimer;
  bool _mountedWarm = false;
  bool _wasVisibleHere = false;

  bool get _manifestSupportsLaunchpad {
    final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
    if (manifest == null) return true;
    return manifest.capabilities.launchpad &&
        manifest.surfaceBySlot('launchpad') != null;
  }

  bool get _visibleHere =>
      _manifestSupportsLaunchpad &&
      shellLaunchpadRuntime.isVisibleOnOutput(
        monitorId: widget.output.monitorId,
        isActiveOverlayTarget: widget.isActiveOverlayTarget,
      );

  @override
  void initState() {
    super.initState();
    _presentCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 210),
      reverseDuration: const Duration(milliseconds: 160),
    )..addStatusListener(_onAnimStatus);
    shellLaunchpadRuntime.addListener(_onRuntimeChanged);
    kitOpenPanel.addListener(_onKitPanelChanged);
    kitPreset.addListener(_onPresetChanged);
    _syncPresentation(initial: true);
    // Politely pre-bake the 360px blurred wallpaper + 64x64 contrast buffer
    // once after boot settles so even the very first cold open has 0ms bake.
    _prewarmTimer = Timer(const Duration(milliseconds: 900), _prewarmBackdrop);
  }

  void _onPresetChanged() {
    if (!mounted) return;
    if (!_manifestSupportsLaunchpad && shellLaunchpadRuntime.isOpen) {
      shellLaunchpadRuntime.close();
    }
    setState(() {});
  }

  void _prewarmBackdrop() {
    if (!mounted || !_manifestSupportsLaunchpad) return;
    shellLaunchpadPrefs.ensureLoaded();
    final wp = resolveWorkspaceOutputWallpaper(ref, widget.output.monitorId);
    final size = widget.output.logicalRect.size;
    if (size.width > 1 && size.height > 1) {
      LaunchpadBlurredWallpaperCache.lookupOrBake(
        resource: wp.resource,
        alignment: wp.alignment,
        darkness: wp.darkness,
        blurSigma: shellLaunchpadPrefs.blurSigma,
        screenSize: size,
      );
    }
  }

  @override
  void didUpdateWidget(covariant LaunchpadWarmOverlayHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActiveOverlayTarget != widget.isActiveOverlayTarget ||
        oldWidget.output.monitorId != widget.output.monitorId) {
      _syncPresentation();
    }
  }

  @override
  void dispose() {
    _prewarmTimer?.cancel();
    shellLaunchpadRuntime.removeListener(_onRuntimeChanged);
    kitOpenPanel.removeListener(_onKitPanelChanged);
    kitPreset.removeListener(_onPresetChanged);
    _presentCtrl.dispose();
    super.dispose();
  }

  void _onKitPanelChanged() {
    if (kitOpenPanel.value != null && shellLaunchpadRuntime.isOpen) {
      shellLaunchpadRuntime.close();
    }
  }

  void _onRuntimeChanged() {
    _syncPresentation();
  }

  void _onAnimStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && mounted) {
      setState(() {});
    }
  }

  void _syncPresentation({bool initial = false}) {
    final visible = _visibleHere;
    if (visible && !_mountedWarm) {
      _mountedWarm = true;
    }
    final animated = shellLaunchpadPrefs.animationsEnabled;
    if (visible != _wasVisibleHere) {
      _wasVisibleHere = visible;
      if (visible) {
        if (animated) {
          unawaited(_presentCtrl.forward());
        } else {
          _presentCtrl.value = 1.0;
        }
      } else {
        if (animated) {
          unawaited(_presentCtrl.reverse());
        } else {
          _presentCtrl.value = 0.0;
        }
      }
      if (!initial && mounted) setState(() {});
    } else if (!initial && mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_manifestSupportsLaunchpad || !_mountedWarm) {
      return const SizedBox.shrink();
    }
    final visible = _visibleHere;
    final fullyHidden = !visible && _presentCtrl.isDismissed;
    final captureInput = visible || !_presentCtrl.isDismissed;

    return ShellInputRegion(
      debugLabel: 'denial_shell.launchpad.${widget.output.name}',
      active: captureInput,
      pointerPolicy: ShellPointerPolicy.fullScene,
      keyboardPolicy: ShellKeyboardPolicy.capture,
      child: Offstage(
        offstage: fullyHidden,
        child: TickerMode(
          enabled: !fullyHidden,
          child: IgnorePointer(
            ignoring: !visible,
            child: KitModPanelScope(
              callbacks: KitModPanelCallbacks(
                surfaceId: 'launchpad',
                output: widget.output,
              ),
              child: LaunchpadView(
                services: widget.services,
                presentAnimation: _presentCtrl,
                warmOpenEpoch: shellLaunchpadRuntime.openEpoch,
                topReserve: widget.topInsetReserve,
                bottomReserve: widget.bottomInsetReserve,
                onRequestClose: shellLaunchpadRuntime.close,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
