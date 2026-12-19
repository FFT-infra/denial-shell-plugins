import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:math' as math;
import 'dart:ui' as ui show BlendMode;
import 'dart:ui' show PointerDeviceKind;

import 'package:denial_design/continuous_corners.dart';
import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_dock_minimize_prefs.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_services/dock_minimize_bridge.dart';
import 'package:denial_services/genie_mesh_math.dart';
import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_design/kit_layer.dart'
    show
        closeAllKitDialogs,
        closeKitDialog,
        kitOpenPanel,
        kitOpenPanelForMonitor,
        showKitDialog;
import 'package:denial_design/kit_glass.dart';
import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_panel_place.dart' show KitEdge;
import 'package:denial_module_engine/kit_part.dart';
import 'package:denial_design/kit_pressable.dart'
    show touchInput, watchKitInput;
import 'package:denial_services/kit_requests.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_services/kit_system_settings.dart';
import 'package:denial_flutter_sdk/applications.dart'
    show applicationRecentsProvider;
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/models.dart' show DenialWindow;
import 'package:denial_flutter_sdk/popups.dart';
import 'package:denial_flutter_sdk/rendering.dart'
    show BackdropSample, BackdropSampler;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart' show ShellScale;
import 'package:denial_flutter_sdk/shell.dart';
import 'package:denial_flutter_sdk/state.dart'
    show
        appAudioProvider,
        denialBridgeProvider,
        desktopNotificationsProvider,
        displayLayoutProvider,
        shellControllerProvider;
import 'package:denial_flutter_sdk/surfaces.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_flutter_sdk/wallpaper.dart';
import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        PointerScrollEvent,
        PointerSignalEvent,
        kMiddleMouseButton,
        kPrimaryButton,
        kSecondaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dock_accessory_parting.dart';
import 'dock_app_group_item.dart';
import 'dock_attention_bridge.dart';
import 'dock_autohide.dart';
import 'dock_badges.dart';
import 'dock_cell.dart';
import 'dock_drag_artwork.dart';
import 'dock_drop_logic.dart';
import 'dock_file_drop.dart';
import 'dock_file_picker.dart';
import 'dock_desktop_actions.dart';
import 'dock_recents.dart';
import 'dock_drag.dart';
import 'dock_extras.dart';
import 'dock_finder_icon.dart';
import 'dock_extras_item.dart';
import 'dock_icon.dart';
import 'dock_mac_icons.dart';
import 'dock_debug.dart';
import 'dock_hotkeys.dart';
import 'dock_ink.dart';
import 'dock_instance_mutations.dart';
import 'dock_instance_override_helper.dart';
import 'dock_item.dart';
import 'dock_live_edit_helper.dart';
import 'dock_mixed_order_layout.dart';

import 'package:denial_services/launcher_entry.dart';
import 'package:denial_services/launcher_entry_bus.dart';

import 'package:denial_module_engine/preset_dock_menu_packs.dart'
    show PresetDockSystemMenuPacks;

import 'dock_layout.dart';
import 'dock_look.dart';
import 'dock_look_style.dart';
import 'dock_menu.dart';
import 'dock_menu_atoms.dart';
import 'dock_mime_drop.dart';
import 'dock_stack_style.dart' show DockCalloutPath, DockStackPalette;
import 'dock_metrics.dart';
import 'dock_touch_math.dart';
import 'dock_motion.dart';
import 'dock_parts.dart';
import 'dock_preferences.dart';
import 'dock_scroll.dart';
import 'dock_sections.dart';
import 'dock_settings_panel.dart';
import 'dock_stack_thumbs.dart';
import 'dock_windows.dart';

part 'dock_container_menu.dart';
part 'dock_container_drag_actions.dart';
part 'dock_container_items.dart';
part 'dock_container_surface.dart';
part 'dock_container_actions.dart';
part 'dock_container_layout.dart';


/// The floating dock. Icons are laid out by [DockLayout] along the dock's main
/// axis, so the same kernel serves a bottom dock and a side dock.
///
/// Drag offsets are deltas of absolute scene positions: Denial starts a button
/// pointer at the scene origin, so gesture-local deltas cannot be trusted.
class DockContainer extends ConsumerStatefulWidget {
  const DockContainer({
    required this.monitorId,
    required this.services,
    required this.environment,
    this.surfaceId = 'primary',
    this.surface,
    super.key,
  });

  final int monitorId;
  final ShellServices services;
  final ShellSurfaceEnvironment environment;
  final String surfaceId;
  final ShellSurfaceSpec? surface;

  @override
  ConsumerState<DockContainer> createState() => _DockContainerState();
}

class _DockContainerState extends ConsumerState<DockContainer>
    with SingleTickerProviderStateMixin {
  /// One gate for the whole dock: icons and the capsule share it, so a swipe
  /// that crosses icons still steps once.
  final DockScrollGate _scrollGate = DockScrollGate();

  /// Distance from the screen edge to the capsule. A bar that reserves the
  /// dock's own edge adds its thickness, so the two never share pixels.
  double _reserved = 0;
  double get _effectiveEdgeMargin {
    if (_look.shape == DockShape.bar && !_look.defloatOnTouch) return 0;
    final base =
        _settings.floatingMarginOverride ??
        (_settings.baseInset != DockSettings.defaultBaseInset
            ? _settings.baseInset
            : _look.edgeMargin);
    return base * _floatFraction;
  }

  double get _effectiveCorner {
    if (_look.shape == DockShape.bar && !_look.defloatOnTouch) return 0;
    return (_settings.cornerRadiusOverride ?? _look.radius) * _floatFraction;
  }

  double get _edgeInset => _effectiveEdgeMargin + _reserved;

  late final Ticker _ticker;
  Duration _lastTick = Duration.zero;

  /// How the dock's own animations advance: every value the ticker chases and
  /// every timed move of an icon goes through it, so the shell's speed and
  /// the system's reduced-motion setting are honoured in one place.
  DockMotion _motion = DockMotion(pace: KitMotion.now);

  /// Pointer position along the dock's main axis, in surface coordinates.
  /// Storing surface coordinates keeps the target valid while the capsule
  /// changes length under a still pointer.
  double _pointer = 0;
  double _pointerTarget = 0;
  double _hover = 0;
  double _hoverTarget = 0;
  double _reveal = 1;
  double _revealTarget = 1;
  double _floatFraction = 1;
  double _floatTarget = 1;

  bool _insideCapsule = false;
  bool _bottomHover = false;
  bool _edgeHover = false;

  /// Counted, because two icons hold an overlay during a hand-over.
  int _overlayHolds = 0;
  bool get _overlayHold => _overlayHolds > 0;
  bool _settingsOpen = false;
  bool _menuOpen = false;
  bool _tickerScheduled = false;
  bool _conflict = false;

  /// A dock that starts retracted must not paint one revealed frame first.
  bool _bootResolved = false;

  Timer? _hideTimer;
  Timer? _revealTimer;
  ProviderSubscription<Object?>? _settingsPopupSub;
  StreamSubscription<DockHotkey>? _hotkeys;
  StreamSubscription<DockCommand>? _commands;
  StreamSubscription<({String name, int? monitorId})>? _requests;
  DockVisibilityMode? _lastHideMode;
  StreamSubscription<Offset>? _cursorMonitorSub;
  bool _cursorOnThisOutput = false;
  List<({int monitorId, Rect logicalRect})> _outputRects = const [];
  final ValueNotifier<({String key, int serial})?> _activation = ValueNotifier(
    null,
  );
  Timer? _audioTimer;
  int _audioRequestSerial = 0;
  List<int> _minimizedOrder = const <int>[];
  String? _previewOwner;

  bool _edgeTapHold = false;
  Timer? _edgeTapTimer;

  final OverlayPortalController _menuPortal = OverlayPortalController();
  double _menuAnchor = 0;

  /// True when the dock menu was opened from the launcher icon, which adds
  /// the system's own entries above the dock's.
  bool _menuFromLauncher = false;

  /// One dwell timer gates the first name label; moving between icons keeps the
  /// visible label continuous instead of restarting the delay.
  Timer? _labelTimer;
  String? _labelKey;
  bool _labelShown = false;

  DockSettings _settings = DockSettings.defaults;
  bool _isPrimaryDock = true;
  List<DockOrderItem>? _resolvedDockOrder;
  ShellSurfaceMaterial? _resolvedMaterial;

  /// How the capsule is drawn and spaced: the preset of the shell look in
  /// force with the user's own changes on top. Resolved once per build.
  DockLook _look = DockLook.denial;

  /// [_look] as the settings give it, before its spacing follows the icons.
  DockLook _baseLook = DockLook.denial;
  Map<String, Object?> _chosenLook = const <String, Object?>{};
  BorderRadius? _customCorners;

  /// The wallpaper's colour, which a translucent plate mostly shows.
  Color _backdrop = const Color(0xFF000000);

  /// Live compositor backdrop mean colour behind the visible dock capsule
  /// (from Denial 0.7.5 [BackdropSampler]); falls back to [_backdrop] when
  /// hidden, on GLES, or before the first sample arrives.
  Color? _liveBackdrop;
  double _liveBackdropBusyness = 0.0;
  int? _liveBackdropSig;

  void _onDockBackdropSample(BackdropSample? sample) {
    final bool covered = sample != null && sample.covered;
    final Color? nextColor = covered ? sample.mean().color : null;
    final double nextBusy = covered ? sample.busyness().clamp(0.0, 1.0) : 0.0;
    final int busyStep = (nextBusy * 8).round().clamp(0, 8);
    final int? nextSig = nextColor == null
        ? null
        : (((nextColor.r * 15).round() << 12) |
              ((nextColor.g * 15).round() << 8) |
              ((nextColor.b * 15).round() << 4) |
              busyStep);
    if (nextSig == _liveBackdropSig) return;
    _liveBackdropSig = nextSig;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_liveBackdrop == nextColor &&
          (_liveBackdropBusyness - nextBusy).abs() < 0.01) {
        return;
      }
      _refreshState(() {
        _liveBackdrop = nextColor;
        _liveBackdropBusyness = nextBusy;
      });
    });
  }

  /// How much larger than the look's own the spacing is drawn.
  double _spacing = 1;

  /// The metrics of the look in force, with what the user set over them.
  DockMetrics _fit = DockMetrics.denial;

  /// The icon size the row was shrunk to so it fits its edge; null while it
  /// fits at the size asked for.
  double? _fitIcon;

  /// How long a task button is on a bar that shows titles; zero when none
  /// does.
  double _taskExtent = 0;

  /// Cross width on a vertical taskbar when window titles sit beside icons.
  double _verticalTaskCross = 0;
  WorkspaceStatus _workspaceStatus = WorkspaceStatus(
    count: 1,
    active: 1,
    occupied: const {},
  );

  DockLayoutFrame? _frame;

  /// The trash icon's rectangle in scene coordinates, or null when the dock
  /// hides the trash. A folder stack uses it as its drop target.
  Rect? _trashRect;
  Map<int, int> _entrySlots = const {};
  List<_LabelTarget?> _labels = const [];
  double _capsuleStart = 0;
  double _capsuleCross = DockSettings.defaultBaseInset;
  double _capsuleFar = DockSettings.defaultBaseInset;
  double _surfaceWidth = 0;
  double _surfaceHeight = 0;

  /// Application drag: the dragged entry key, its rest centre and the candidate
  /// insertion slot. A running, unpinned entry carries [_dragNewPin] and can be
  /// dropped among the pins. The dragged icon follows the pointer while
  /// neighbours make room via spring-settled displacement.
  String? _dragKey;
  DockPin? _dragNewPin;

  /// The entries of the last build. The drop rule reads them so it sees the
  /// application's state as it is when the pointer is released, not as it was
  /// when the drag began.
  List<_DockEntry> _builtEntries = const [];

  /// The recents section and the ids parked outside it, from the last build.
  /// Saved when they differ from the stored ones, so a slot survives a
  /// restart.
  List<String> _recentsOrder = const [];
  List<String> _recentsShown = const [];
  List<String> _baseUnpinnedKeys = const [];
  List<String> _parkedRecents = const [];
  bool _recentsSaveScheduled = false;
  int _dragFrom = -1;
  int _dragTo = -1;
  int _dragRecentFrom = -1;
  int _dragRecentTo = -1;
  double _dragDx = 0;
  double _dragDy = 0;
  double _dragOriginX = 0;
  double _dragOriginY = 0;

  /// Scene position where the grab started, used to turn absolute pointer
  /// positions into a drag offset.
  double _dragStartX = 0;
  double _dragStartY = 0;
  List<double> _pinCenters = const [];
  List<double> _recentCenters = const [];
  double? _recentsDividerCenter;

  /// Where a new pin appended after the last pinned icon would land.
  double _appendCenter = 0;
  List<({String id, double center, double half, bool isGroup})>
      _mergeDwellTargets = const [];
  final Map<String, GlobalKey> _editSlotKeys = <String, GlobalKey>{};
  late final DockAppMergeDwellController _mergeDwell =
      DockAppMergeDwellController(onChanged: _onMergeDwellChanged);
  late final DockAccessoryPartingController _parting =
      DockAccessoryPartingController(onNeedsTick: _scheduleTicker);

  void _onMergeDwellChanged() {
    if (mounted) setState(() {});
  }

  GlobalKey _editSlotKey(String id) =>
      _editSlotKeys.putIfAbsent(id, GlobalKey.new);

  /// After release the icon keeps following the pointer while it glides into
  /// its new slot during the settling phase, then the row takes over.
  bool _settling = false;
  double _settleT = 0;
  Offset _settleFrom = Offset.zero;
  Offset _settleTo = Offset.zero;
  List<DockPin>? _settledDisplayPins;
  List<String>? _settledRecentsKeys;
  double _appDragCollapse = 0.0;
  double _appDragCollapseTarget = 0.0;

  /// Left-zone parting gap while dragging an application from Omni Launcher
  /// onto the Dock capsule.
  bool _launcherDragHover = false;
  int _launcherInsertSlot = 0;
  double _launcherPartOpen = 0.0;
  double _launcherPartOpenTarget = 0.0;
  double _launcherPartAnimatedSlot = 0.0;

  /// Unified native pointer drag state for right-zone accessories (folders,
  /// files, shortcuts), sharing the exact coordinate and settle physics of
  /// left-zone application drags.
  String? _accDragKey;
  _SlotSpec? _accDragSpec;
  double _accDragDx = 0;
  double _accDragDy = 0;
  double _accDragOriginX = 0;
  double _accDragOriginY = 0;
  double _accDragStartX = 0;
  double _accDragStartY = 0;
  bool _accSettling = false;
  double _accSettleT = 0;
  Offset _accSettleFrom = Offset.zero;
  Offset _accSettleTo = Offset.zero;
  String? _accHoverAppId;
  List<double> _lastSlotOffsets = const <double>[];

  /// Icon size while a divider drag is in progress, before the write lands.
  double? _dragIconSize;
  bool _resizing = false;
  bool _arranging = false;
  void _toggleArranging() => setState(() => _arranging = !_arranging);
  bool _touchScrubbing = false;
  Offset? _edgeSwipeStart;
  bool _edgeSwipeActed = false;
  Offset? _capsuleSwipeStart;
  bool _capsuleSwipeActed = false;

  double get _iconSize => _fitIcon ?? _dragIconSize ?? _fit.iconSize;
  double get _crossExtent =>
      _vertical && _verticalTaskCross > _iconSize ? _verticalTaskCross : _iconSize;
  double get _capsuleHeight => _crossExtent + _look.padding * 2;
  double get _halfIcon => _iconSize / 2;

  DockPosition get _position => _settings.position;
  bool get _vertical => _position.isVertical;
  double get _effectiveScale =>
      resolveKitScale(widget.environment.shellScale, kitShellScale.value);
  double get _relativeScale {
    final hostScale = widget.environment.shellScale;
    return _effectiveScale / (hostScale > 0 ? hostScale : 1.0);
  }

  Rect _scaleByRelative(Rect rect) {
    final rel = _relativeScale;
    if ((rel - 1.0).abs() <= 1e-4) return rect;
    return ShellScale.toShell(
      rect,
      widget.environment.output.logicalRect.topLeft,
      rel,
    );
  }

  Rect get _output => _scaleByRelative(widget.environment.output.logicalRect);
  Rect get _workArea => _scaleByRelative(widget.environment.workArea);

  /// The output as the overlay the dock's menus open in has it. Where the
  /// shell draws itself at a scale of its own, each output has an overlay
  /// that starts at the output's corner; elsewhere the overlay is the scene.
  Rect get _overlayOutput =>
      widget.environment.shellScale == 1.0 &&
          (_relativeScale - 1.0).abs() <= 1e-4
      ? _output
      : Offset.zero & _output.size;

  Rect get _overlayWorkArea =>
      widget.environment.shellScale == 1.0 &&
          (_relativeScale - 1.0).abs() <= 1e-4
      ? _workArea
      : _workArea.shift(-_output.topLeft);

  bool get _pointerOverDock => _insideCapsule || _bottomHover;

  bool get _held =>
      _pointerOverDock ||
      _edgeHover ||
      _overlayHold ||
      _settingsOpen ||
      _menuOpen ||
      _edgeTapHold ||
      _dragKey != null ||
      _parting.isActive ||
      kitDesktopEditMode.value ||
      // A part of the dock opened a panel: the dock it hangs from stays.
      (_hasParts && kitOpenPanelForMonitor(widget.monitorId) != null);

  /// Whether the row holds parts of another plugin.
  bool _hasParts = false;

  /// The length each such part takes along the row, as last measured.
  final Map<String, double> _partExtents = <String, double>{};

  /// The slots of the last build, for telling what the pointer is over.
  List<_SlotSpec> _builtSpecs = const [];

  KitEdge get _kitEdge => switch (_position) {
    DockPosition.bottom => KitEdge.bottom,
    DockPosition.top => KitEdge.top,
    DockPosition.left => KitEdge.left,
    DockPosition.right => KitEdge.right,
  };

  /// The dock that last told the shell about each surface.
  static final Map<String, _DockContainerState> _speakers =
      <String, _DockContainerState>{};
  final _DockTickNotifier _animTick = _DockTickNotifier();
  (String, String, KitEdge, double, bool)? _lastShellReport;

  void _onShellState() {
    if (!mounted) return;
    setState(() {});
    _evaluateHide();
  }

  void _applyLayout(Map<String, Object?> changes) {
    if (!mounted || !_isPrimaryDock) return;
    unawaited(ref.read(dockSettingsProvider.notifier).applyLayout(changes));
  }

  /// Tells the rest of the shell what this dock draws and how much of its
  /// edge it holds. Run after the frame: listeners rebuild.
  void _reportToShell(DockSettings settings) {
    if (!mounted) return;
    final currentSpeaker = _speakers[widget.surfaceId];
    final primarySpeak =
        widget.environment.isMainOutput || currentSpeaker == null;
    if (widget.environment.isMainOutput || currentSpeaker == null) {
      _speakers[widget.surfaceId] = this;
    }
    final layout = settings.layoutJson(kitStyle.value.id);
    final margin = _look.shape == DockShape.bar && !_look.defloatOnTouch
        ? 0.0
        : (settings.floatingMarginOverride ?? _look.edgeMargin);
    final thickness = (margin + _capsuleHeight) * _relativeScale;
    final pinned = settings.visibility == DockVisibilityMode.always;
    final extras = <String, Object?>{
      'position': settings.position.key,
      'iconSize': settings.iconSize,
      'magnificationAmount': settings.magnificationAmount,
      'pins': <Map<String, Object?>>[
        for (final p in settings.pinned) p.toJson(),
      ],
      'folders': <Map<String, Object?>>[
        for (final f in settings.folders) f.toJson(),
      ],
      'appGroups': <Map<String, Object?>>[
        for (final g in settings.appGroups) g.toJson(),
      ],
    };
    final outName = widget.environment.output.name;
    final report = (
      primarySpeak ? jsonEncode(layout) : outName,
      jsonEncode(extras),
      _kitEdge,
      thickness,
      pinned,
    );
    if (_lastShellReport == report) return;
    _lastShellReport = report;
    final dockRuntime = shellSurfaceRuntime.dockRuntime(widget.surfaceId);
    if (primarySpeak) {
      dockRuntime.publish(layout, extras: extras);
    }
    dockRuntime.reportHostState(
      KitHostState(
        edge: _kitEdge,
        thickness: thickness,
        pinned: pinned,
      ),
      outputName: outName,
      updateDefault: primarySpeak,
    );
  }

  void _measuredPart(String id, double extent) {
    if (!mounted || !extent.isFinite) return;
    final known = _partExtents[id];
    if (known != null && (known - extent).abs() < 0.5) return;
    setState(() => _partExtents[id] = extent);
  }

  bool get _anyInternalDrag => _dragKey != null || _accDragKey != null;

  double get _dragCenterX => _dragOriginX + _dragDx;
  double get _dragCenterY => _dragOriginY + _dragDy;
  double get _dragLocalX => _dragCenterX - _output.left;
  double get _dragLocalY => _dragCenterY - _output.top;
  double get _dragLocalMain => _vertical ? _dragLocalY : _dragLocalX;

  /// Cross-axis drag distance beyond the Dock capsule (in icon-size multiples)
  /// required before releasing removes an item, balancing accidental-unpin
  /// protection during horizontal reorder against crisp pull-out removal.
  static const double _dragOutRemovalFactor = 1.25;

  bool get _dragOutside => switch (_position) {
    DockPosition.bottom =>
      _dragLocalY <
      _surfaceHeight - _capsuleFar - _iconSize * _dragOutRemovalFactor,
    DockPosition.top =>
      _dragLocalY > _capsuleFar + _iconSize * _dragOutRemovalFactor,
    DockPosition.left =>
      _dragLocalX > _capsuleFar + _iconSize * _dragOutRemovalFactor,
    DockPosition.right =>
      _dragLocalX <
      _surfaceWidth - _capsuleFar - _iconSize * _dragOutRemovalFactor,
  };

  double get _accDragCenterX => _accDragOriginX + _accDragDx;
  double get _accDragCenterY => _accDragOriginY + _accDragDy;
  double get _accDragLocalX => _accDragCenterX - _output.left;
  double get _accDragLocalY => _accDragCenterY - _output.top;
  double get _accDragLocalMain => _vertical ? _accDragLocalY : _accDragLocalX;

  bool get _accDragOutside => switch (_position) {
    DockPosition.bottom =>
      _accDragLocalY <
      _surfaceHeight - _capsuleFar - _iconSize * _dragOutRemovalFactor,
    DockPosition.top =>
      _accDragLocalY > _capsuleFar + _iconSize * _dragOutRemovalFactor,
    DockPosition.left =>
      _accDragLocalX > _capsuleFar + _iconSize * _dragOutRemovalFactor,
    DockPosition.right =>
      _accDragLocalX <
      _surfaceWidth - _capsuleFar - _iconSize * _dragOutRemovalFactor,
  };

  double get _dragOriginMain =>
      _vertical ? _dragOriginY - _output.top : _dragOriginX - _output.left;

  /// A running/recent entry joins the pins when dragged left across the
  /// Pinned/Recent divider (with hysteresis to prevent divider oscillation).
  /// When no apps are pinned yet, dragging within the recent row reorders
  /// recent apps smoothly in place; pulling past the leading edge pins it.
  bool get _dragInPinRegion {
    if (_pinCenters.isEmpty) {
      if (_recentCenters.isEmpty) return false;
      final boundary = _recentCenters.first - _iconSize * 0.55;
      return DockDrag.isInPinRegionWithHysteresis(
        pointerMain: _dragLocalMain,
        dividerBoundary: boundary,
        currentlyInPinned: _dragTo >= 0,
      );
    }
    final boundary =
        _recentsDividerCenter ?? (_pinCenters.last + _iconSize * 0.72);
    return DockDrag.isInPinRegionWithHysteresis(
      pointerMain: _dragLocalMain,
      dividerBoundary: boundary,
      currentlyInPinned: _dragTo >= 0,
    );
  }

  static bool _thumbsWarmedOnce = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    // The speed is a value, so a change of it reaches a running dock at once.
    kitSpeed.addListener(_onSpeed);
    // Build the thumbnail index and sweep stale previews once per process so
    // multi-monitor startups do not duplicate disk scans N times.
    if (!_thumbsWarmedOnce) {
      _thumbsWarmedOnce = true;
      DockStackThumbs.warm();
      DockStackThumbs.sweepCache();
    }
    _hotkeys = DockHotkeys.requests.listen(_onHotkey);
    _commands = DockHotkeys.commands.listen(_onCommand);
    _requests = KitRequests.stream.listen(_onKitRequest);
    _debug = DockDebug.commands.listen(_onDebug);
    kitOpenPanel.addListener(_onShellState);
    shellSurfaceRuntime.addListener(_onShellState);
    kitShellScale.addListener(_onShellState);
    kitDockMonitorOverrides.addListener(_onShellState);
    kitMonitorSyncEnabled.addListener(_onShellState);
    shellSurfaceInstances.addListener(_onShellState);
    kitDesktopEditMode.addListener(_onShellState);
    kitDockMinimizeIntoAppIcon.addListener(_onShellState);
    watchKitInput();
    touchInput.addListener(_onShellState);
    _cursorOnThisOutput = widget.environment.isMainOutput;
    shellSurfaceRuntime.dockRuntime(widget.surfaceId).attach(_applyLayout);
    registerDockSettingsPages();
    registerDockParts();
  }

  void _onSpeed() {
    if (!mounted) return;
    // The pace is held as a value, so a new speed has to be read into it here:
    // a change of the setting does not run didChangeDependencies.
    setState(() => _motion = DockMotion(pace: KitMotion.pace(context)));
  }

  StreamSubscription<List<String>>? _debug;

  /// The mixer answers a request and never pushes, so the speaker badge asks
  /// again every few seconds for as long as it is switched on.
  void _syncAudioPolling(bool enabled) {
    if (!enabled) {
      _audioTimer?.cancel();
      _audioTimer = null;
      return;
    }
    if (_audioTimer != null) return;
    void ask() {
      if (mounted) ref.read(appAudioProvider.notifier).refresh();
    }

    _audioTimer = Timer.periodic(const Duration(seconds: 3), (_) => ask());
    // Asking changes the provider, which a build may not do.
    SchedulerBinding.instance.addPostFrameCallback((_) => ask());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The same signal the settings panel and the stack view read. Depending
    // on it here means a change of the setting reaches a running dock; a
    // change of the speed arrives through [_onSpeed].
    _motion = DockMotion(pace: KitMotion.pace(context));
  }

  @override
  void dispose() {
    kitSpeed.removeListener(_onSpeed);
    kitOpenPanel.removeListener(_onShellState);
    shellSurfaceRuntime.removeListener(_onShellState);
    kitShellScale.removeListener(_onShellState);
    kitDockMonitorOverrides.removeListener(_onShellState);
    kitMonitorSyncEnabled.removeListener(_onShellState);
    shellSurfaceInstances.removeListener(_onShellState);
    kitDesktopEditMode.removeListener(_onShellState);
    kitDockMinimizeIntoAppIcon.removeListener(_onShellState);
    DockMinimizeBridge.removeMonitor(widget.monitorId);
    _mergeDwell.dispose();
    _parting.dispose();
    _editSlotKeys.clear();
    touchInput.removeListener(_onShellState);
    final outName = widget.environment.output.name;
    // Listeners rebuild, which they may not do while the tree is torn down.
    scheduleMicrotask(() {
      final dockRuntime = shellSurfaceRuntime.dockRuntime(widget.surfaceId);
      dockRuntime.detach(_applyLayout);
      final isSpeaker = identical(_speakers[widget.surfaceId], this);
      if (isSpeaker) _speakers.remove(widget.surfaceId);
      dockRuntime.reportHostState(
        null,
        outputName: outName,
        updateDefault: isSpeaker,
      );
    });
    _hideTimer?.cancel();
    _revealTimer?.cancel();
    _settingsPopupSub?.close();
    _settingsPopupSub = null;
    _labelTimer?.cancel();
    _edgeTapTimer?.cancel();
    _audioTimer?.cancel();
    _cancelPendingActivation();
    unawaited(_hotkeys?.cancel());
    unawaited(_commands?.cancel());
    unawaited(_requests?.cancel());
    unawaited(_debug?.cancel());
    unawaited(_cursorMonitorSub?.cancel());
    _cursorMonitorSub = null;
    _lastShellReport = null;
    _activation.dispose();
    _ticker.dispose();
    _animTick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final storedSettings = ref.watch(dockSettingsProvider);
    final baseSettings = storedSettings.value ?? DockSettings.defaults;
    final catalog = ref.watch(widget.services.applications);
    final resolved = resolveDockInstanceConfig(
      baseSettings: baseSettings,
      surfaceId: widget.surfaceId,
      surface: widget.surface,
      outputName: widget.environment.output.name,
      catalog: catalog,
    );
    if (resolved.hidden) {
      if (_lastShellReport != null) {
        _lastShellReport = null;
        final outName = widget.environment.output.name;
        final sid = widget.surfaceId;
        SchedulerBinding.instance.addPostFrameCallback((_) {
          final isSpeaker = identical(_speakers[sid], this);
          if (isSpeaker) _speakers.remove(sid);
          shellSurfaceRuntime.dockRuntime(sid).reportHostState(
            null,
            outputName: outName,
            updateDefault: isSpeaker,
          );
        });
      }
      return const SizedBox.shrink();
    }
    final settings = resolved.settings;
    _isPrimaryDock = resolved.isPrimary;
    _resolvedDockOrder = resolved.dockOrder;
    _resolvedMaterial = resolved.material;
    _customCorners = resolved.customCorners;
    _chosenLook = effectiveDockChosen(settings.look, resolved);
    final displayLayout = ref.watch(displayLayoutProvider);
    _outputRects = <({int monitorId, Rect logicalRect})>[
      for (final out in displayLayout?.outputs ?? const [])
        if (!out.inputOnly)
          (monitorId: out.monitorId, logicalRect: out.logicalRect),
    ];
    _syncCursorMonitor(
      resolved.isPrimary ? settings.monitorMode : DockMonitorMode.all,
    );
    if (resolved.isPrimary) {
      if (settings.monitorMode == DockMonitorMode.primaryOnly &&
          !widget.environment.isMainOutput) {
        return const SizedBox.shrink();
      }
      if (settings.monitorMode == DockMonitorMode.followCursor &&
          !_cursorOnThisOutput) {
        return const SizedBox.shrink();
      }
    }
    _settings = settings;
    _baseLook = dockLookNow(settings);
    _look = resolveEffectiveDockLook(_baseLook, resolved);
    _fit = dockMetricsNow(settings, _look.shape);
    if (_dragIconSize != null &&
        (_dragIconSize! - _fit.iconSize).abs() < 0.5) {
      _dragIconSize = null;
    }
    final outputs = <({int monitorId, String name})>[
      for (final out in displayLayout?.outputs ?? const [])
        if (!out.inputOnly) (monitorId: out.monitorId, name: out.name),
    ];
    final ownWindows = ref.watch(widget.services.windows(widget.monitorId));
    final placement = ref.watch(
      userAppWindowsProvider.select(
        (windows) => DockWindowPlacementSnapshot.fromEntries(
          windows.map(
            (w) => (
              id: w.objectId,
              monitorId: w.monitorId,
              workspaceId: w.workspaceId,
            ),
          ),
        ),
      ),
    );
    final monitorById = placement.monitorById;
    final workspaceByWindowId = placement.workspaceById;
    _syncTrackedTrashWindow();
    final List<ApplicationWindow> allWindows;
    if (settings.currentMonitorOnly) {
      allWindows = DockWindows.onMonitor(
        ownWindows,
        idOf: (window) => window.id,
        monitorById: monitorById,
        monitorId: widget.monitorId,
      );
    } else if (outputs.length > 1) {
      final merged = <ApplicationWindow>[...ownWindows];
      final seenIds = <int>{for (final w in ownWindows) w.id};
      for (final out in outputs) {
        if (out.monitorId == widget.monitorId) continue;
        for (final w in ref.watch(widget.services.windows(out.monitorId))) {
          if (seenIds.add(w.id)) merged.add(w);
        }
      }
      allWindows = merged;
    } else {
      allWindows = ownWindows;
    }
    final windows = settings.currentWorkspaceOnly
        ? DockWindows.onWorkspace(
            allWindows,
            idOf: (window) => window.id,
            workspaceById: workspaceByWindowId,
            workspace: widget.environment.workspaceId,
          )
        : allWindows;
    // Room kept free on the dock's edge belongs only to bars or earlier
    // stacked surfaces on that same edge (never the dock's own reservation).
    _reserved = 0;
    if (settings.avoidReservedEdge) {
      final ownSurfaceId = widget.surface?.id ?? widget.surfaceId;
      if (shellSurfaceRuntime.reservationsManaged) {
        _reserved = shellSurfaceRuntime.reservedEdgeInsetFor(
          _kitEdge,
          outputName: widget.environment.output.name,
          surfaceId: ownSurfaceId,
        );
      } else {
        final barEdgeThickness = shellSurfaceRuntime.barThicknessForEdge(
          _kitEdge,
          outputName: widget.environment.output.name,
        );
        if (barEdgeThickness > 0) {
          _reserved = barEdgeThickness;
        } else {
          final dockEdge = switch (settings.position) {
            DockPosition.bottom => PanelEdge.bottom,
            DockPosition.top => PanelEdge.top,
            DockPosition.left => PanelEdge.left,
            DockPosition.right => PanelEdge.right,
          };
          if (displayLayout != null &&
              displayLayout.systemBarSide == dockEdge &&
              displayLayout.hostsSystemBar(widget.environment.output)) {
            final bar = displayLayout.systemBarRectWithin(
              widget.environment.screenRect,
            );
            final safeScale = _effectiveScale > 0 ? _effectiveScale : 1.0;
            _reserved = (_vertical ? bar.width : bar.height) / safeScale;
          }
        }
      }
    }
    if (!storedSettings.isLoading) {
      SchedulerBinding.instance.addPostFrameCallback(
        (_) => _reportToShell(settings),
      );
    }
    final launcherEntries =
        settings.showBadges || settings.showProgress || settings.showAttention
        ? ref.watch(launcherEntriesProvider)
        : const <String, LauncherEntry>{};
    final attentionKey = settings.showAttention
        ? ref.watch(
            shellControllerProvider.select((state) {
              final fgId = state.foregroundWindow?.objectId;
              final ids = DockAttentionBridge.collectAttentionAppIds(
                state.openAppWindows
                    .where((w) => w.isUserApp)
                    .map(
                      (w) => (
                        appId: w.appId,
                        wantsAttention: w.wantsAttention,
                        active: w.objectId == fgId && !w.minimized,
                      ),
                    ),
              ).toList()
                ..sort();
              return ids.join('\n');
            }),
          )
        : '';
    final attentionAppIds = attentionKey.isEmpty
        ? const <String>{}
        : attentionKey.split('\n').toSet();
    if (dockActionToastsEnabled.value != settings.showActionToasts) {
      dockActionToastsEnabled.value = settings.showActionToasts;
    }
    _syncAudioPolling(settings.showAudioIndicator);
    // A line per stream, so a poll that changes nothing rebuilds nothing.
    final audio = settings.showAudioIndicator
        ? ref.watch(
            appAudioProvider.select(
              (state) => [
                for (final stream in state.streams)
                  '${stream.muted || stream.level <= 0 ? 1 : 0}${stream.name}',
              ].join('\n'),
            ),
          )
        : '';
    final recents = ref.watch(applicationRecentsProvider);
    _workspaceStatus = ref.watch(widget.services.workspace(widget.monitorId));
    _latestWorkspaceByWindowId = workspaceByWindowId;
    _latestMonitorByWindowId = monitorById;
    _latestMinimizedByWindowId = <int, bool>{
      for (final w in allWindows) w.id: w.minimized,
    };
    final pendingActivation = _pendingWindowActivation;
    if (pendingActivation != null &&
        pendingActivation.monitorId == widget.monitorId &&
        (_workspaceStatus.active == pendingActivation.workspaceId ||
            widget.environment.workspaceId == pendingActivation.workspaceId)) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            _pendingWindowActivation?.windowId == pendingActivation.windowId) {
          _completePendingActivation();
        }
      });
    }
    _backdrop = ref.watch(wallpaperAccentProvider).color;
    final viewport = _buildDockViewport(
      context,
      storedSettings: storedSettings,
      catalog: catalog,
      settings: settings,
      outputs: outputs,
      allWindows: allWindows,
      windows: windows,
      workspaceByWindowId: workspaceByWindowId,
      launcherEntries: launcherEntries,
      attentionAppIds: attentionAppIds,
      audio: audio,
      recents: recents,
    );
    final rel = _relativeScale;
    final scoped = KitScaleScope(
      effectiveScale: _effectiveScale,
      child: viewport,
    );
    return (rel - 1.0).abs() <= 1e-4
        ? scoped
        : ShellScaleViewport(
            scale: rel,
            child: ShellOverlayHost(child: scoped),
          );
  }

  ({int windowId, int monitorId, int workspaceId})? _pendingWindowActivation;
  Timer? _pendingActivationFallback;
  Timer? _pendingActivationExpiry;
  Map<int, int> _latestWorkspaceByWindowId = const <int, int>{};
  Map<int, int> _latestMonitorByWindowId = const <int, int>{};
  Map<int, bool> _latestMinimizedByWindowId = const <int, bool>{};
  int? _trackedTrashWindowId;
  Set<int>? _preTrashLaunchWindowIds;
  DateTime? _trashLaunchPendingUntil;

  void _refreshState(VoidCallback fn) => setState(fn);
}
