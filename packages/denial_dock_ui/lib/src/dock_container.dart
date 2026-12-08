import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:math' as math;
import 'dart:ui' as ui show BlendMode;
import 'dart:ui' show PointerDeviceKind;

import 'package:denial_design/glass_card.dart';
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
import 'dock_drop_logic.dart';
import 'dock_file_drop.dart';
import 'dock_file_picker.dart';
import 'dock_desktop_actions.dart';
import 'dock_recents.dart';
import 'dock_drag.dart';
import 'dock_extras.dart';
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

class _DockTickNotifier extends ChangeNotifier {
  void bump() => notifyListeners();
}

/// Observes compositor window geometry in isolation so 1px window drags only
/// re-evaluate Dock auto-hide / defloat collision without rebuilding the Dock.
class _DockCollisionObserver extends ConsumerWidget {
  const _DockCollisionObserver({
    required this.dockRect,
    required this.position,
    required this.edgeMargin,
    required this.autoHideEdgeDepth,
    required this.origin,
    required this.effectiveScale,
    required this.monitorId,
    required this.workspaceId,
    required this.outputScale,
    required this.outputWidth,
    required this.desktopVisible,
    required this.hideScope,
    required this.visibility,
    required this.defloatOnTouch,
    required this.activeIds,
    required this.previousConflict,
    required this.previousDefloatConflict,
    required this.ready,
    required this.onChanged,
  });

  final Rect dockRect;
  final DockPosition position;
  final double edgeMargin;
  final double autoHideEdgeDepth;
  final Offset origin;
  final double effectiveScale;
  final int monitorId;
  final int workspaceId;
  final double outputScale;
  final double outputWidth;
  final bool desktopVisible;
  final DockHideScope hideScope;
  final DockVisibilityMode visibility;
  final bool defloatOnTouch;
  final Set<int> activeIds;
  final bool Function() previousConflict;
  final bool Function() previousDefloatConflict;
  final bool ready;
  final void Function({
    required bool wantsHidden,
    required bool defloatTouch,
    required bool ready,
  })
  onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final denialWindows = ref.watch(userAppWindowsProvider);
    final conflict = DockAutoHide.hasConflict(
      windows: denialWindows,
      trigger: ShellScale.toScreen(
        DockAutoHide.intentionalOverlap(
          dockRect,
          position: position,
          depth: autoHideEdgeDepth,
        ),
        origin,
        effectiveScale,
      ),
      release: ShellScale.toScreen(dockRect, origin, effectiveScale),
      previousConflict: previousConflict(),
      monitorId: monitorId,
      workspaceId: workspaceId,
      outputScale: outputScale,
      outputWidth: outputWidth,
      desktopVisible: desktopVisible,
      scope: hideScope,
      activeIds: activeIds,
    );
    var defloatTouch = false;
    if (defloatOnTouch &&
        visibility == DockVisibilityMode.always &&
        !desktopVisible) {
      if (conflict) {
        defloatTouch = true;
      } else {
        final pad = edgeMargin + 4.0;
        final touchRect = switch (position) {
          DockPosition.bottom => Rect.fromLTRB(
            dockRect.left,
            dockRect.top - pad,
            dockRect.right,
            dockRect.bottom,
          ),
          DockPosition.top => Rect.fromLTRB(
            dockRect.left,
            dockRect.top,
            dockRect.right,
            dockRect.bottom + pad,
          ),
          DockPosition.left => Rect.fromLTRB(
            dockRect.left,
            dockRect.top,
            dockRect.right + pad,
            dockRect.bottom,
          ),
          DockPosition.right => Rect.fromLTRB(
            dockRect.left - pad,
            dockRect.top,
            dockRect.right,
            dockRect.bottom,
          ),
        };
        final screenTouch = ShellScale.toScreen(
          touchRect,
          origin,
          effectiveScale,
        );
        defloatTouch = DockAutoHide.hasConflict(
          windows: denialWindows,
          trigger: screenTouch,
          release: screenTouch,
          previousConflict: previousDefloatConflict(),
          monitorId: monitorId,
          workspaceId: workspaceId,
          outputScale: outputScale,
          outputWidth: outputWidth,
          desktopVisible: desktopVisible,
          scope: DockHideScope.all,
          activeIds: activeIds,
        );
      }
    }
    onChanged(
      wantsHidden: DockVisibility.wantsHidden(
        mode: visibility,
        conflict: conflict,
      ),
      defloatTouch: defloatTouch,
      ready: ready,
    );
    return const SizedBox.shrink();
  }
}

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
  Timer? _settingsPollTimer;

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
  List<String> _parkedRecents = const [];
  bool _recentsSaveScheduled = false;
  int _dragFrom = -1;
  int _dragTo = -1;
  double _dragDx = 0;
  double _dragDy = 0;
  double _dragOriginX = 0;
  double _dragOriginY = 0;

  /// Scene position where the grab started, used to turn absolute pointer
  /// positions into a drag offset.
  double _dragStartX = 0;
  double _dragStartY = 0;
  List<double> _pinCenters = const [];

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

  double get _dragCenterX => _dragOriginX + _dragDx;
  double get _dragCenterY => _dragOriginY + _dragDy;
  double get _dragLocalX => _dragCenterX - _output.left;
  double get _dragLocalY => _dragCenterY - _output.top;
  double get _dragLocalMain => _vertical ? _dragLocalY : _dragLocalX;

  bool get _dragOutside => switch (_position) {
    DockPosition.bottom =>
      _dragLocalY < _surfaceHeight - _capsuleFar - _iconSize,
    DockPosition.top => _dragLocalY > _capsuleFar + _iconSize,
    DockPosition.left => _dragLocalX > _capsuleFar + _iconSize,
    DockPosition.right => _dragLocalX < _surfaceWidth - _capsuleFar - _iconSize,
  };

  /// A running entry only joins the pins when it is dragged past the last
  /// pinned slot (plus three quarters of an icon of slack). Dragging it within
  /// the running section leaves the order alone.
  bool get _dragInPinRegion {
    final lastPin = _pinCenters.isNotEmpty ? _pinCenters.last : _appendCenter;
    return _dragLocalMain <= lastPin + _iconSize * 0.75;
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    // The speed is a value, so a change of it reaches a running dock at once.
    kitSpeed.addListener(_onSpeed);
    // The thumbnail index is built before a folder is opened, so the fan shows
    // previews on its first frame instead of a column of type icons, and stale
    // generated previews are dropped so the cache cannot grow without bound.
    DockStackThumbs.warm();
    DockStackThumbs.sweepCache();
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

  void _onDebug(List<String> words) {
    if (!mounted || !widget.environment.isMainOutput) return;
    final number = words.length > 1 ? int.tryParse(words[1]) ?? 0 : 0;
    switch (words.first) {
      case 'settings':
        if (words.length > 1 && int.tryParse(words[1]) == null) {
          _openSettings(pageId: words[1]);
        } else {
          _openSettings(page: number);
        }
      case 'click':
        _onHotkey((slot: number, monitorId: widget.monitorId));
      case 'dockmenu':
        _openDockMenu((_vertical ? _surfaceHeight : _surfaceWidth) / 2);
      case 'iconmode':
        if (words.length > 1) {
          unawaited(
            ref
                .read(dockSettingsProvider.notifier)
                .setIconMode(DockIconMode.parse(words[1])),
          );
        }
      case 'emptytrashdialog':
        _showEmptyTrashDialog(count: 1, onConfirm: () async {});
      case 'close':
        _closeDockMenu();
        closeKitDialog('denial_dock.empty_trash_confirm');
        closeAllKitDialogs();
        closeKitSettings();
    }
  }

  StreamSubscription<DockHotkey>? _hotkeys;
  StreamSubscription<DockCommand>? _commands;
  StreamSubscription<({String name, int? monitorId})>? _requests;

  void _onKitRequest(({String name, int? monitorId}) request) {
    if (!mounted) return;
    final monitor = request.monitorId;
    if (monitor == null
        ? !widget.environment.isMainOutput
        : monitor != widget.monitorId) {
      return;
    }
    switch (request.name) {
      case KitRequests.openDockMenu:
        _openDockMenu((_vertical ? _surfaceHeight : _surfaceWidth) / 2);
      case KitRequests.toggleDockMagnify:
        unawaited(
          setDockInstanceMagnification(
            ref,
            widget.surfaceId,
            magnification: !_fit.magnify,
            surface: widget.surface,
          ),
        );
      case KitRequests.toggleDockAutoHide:
        final current = _settings.visibility;
        final next = current == DockVisibilityMode.always
            ? (_lastHideMode ?? DockVisibilityMode.smart)
            : DockVisibilityMode.always;
        if (current != DockVisibilityMode.always) {
          _lastHideMode = current;
        }
        unawaited(
          setDockInstanceAutoHide(
            ref,
            widget.surfaceId,
            next,
            surface: widget.surface,
          ),
        );
      case KitRequests.toggleDockVisibility:
        final curEnabled = _isPrimaryDock
            ? kitDockEnabled.value
            : (shellSurfaceInstances.byId(widget.surfaceId)?.enabled ?? true);
        setDockInstanceVisibilityEnabled(
          ref,
          widget.surfaceId,
          !curEnabled,
          surface: widget.surface,
        );
    }
  }
  DockVisibilityMode? _lastHideMode;
  StreamSubscription<Offset>? _cursorMonitorSub;
  bool _cursorOnThisOutput = false;
  List<({int monitorId, Rect logicalRect})> _outputRects = const [];

  void _syncCursorMonitor(DockMonitorMode mode) {
    if (mode != DockMonitorMode.followCursor) {
      if (_cursorMonitorSub != null) {
        unawaited(_cursorMonitorSub?.cancel());
        _cursorMonitorSub = null;
      }
      return;
    }
    if (_cursorMonitorSub != null) return;
    _cursorMonitorSub = ref.read(denialBridgeProvider).cursorPositions.listen((
      point,
    ) {
      if (!mounted) return;
      int? hitMonitor;
      for (final out in _outputRects) {
        if (out.logicalRect.contains(point)) {
          hitMonitor = out.monitorId;
          break;
        }
      }
      if (hitMonitor == null) return;
      final onThis = hitMonitor == widget.monitorId;
      if (onThis != _cursorOnThisOutput) {
        setState(() => _cursorOnThisOutput = onThis);
      }
    });
  }

  void _onCommand(DockCommand command) {
    if (!mounted) return;
    final monitor = command.monitorId;
    if (monitor == null
        ? !widget.environment.isMainOutput
        : monitor != widget.monitorId) {
      return;
    }
    switch (command.kind) {
      case DockCommandKind.toggleVisibility:
        break;
      case DockCommandKind.toggleAutoHide:
        final current = _settings.visibility;
        final next = current == DockVisibilityMode.always
            ? (_lastHideMode ?? DockVisibilityMode.smart)
            : DockVisibilityMode.always;
        if (current != DockVisibilityMode.always) {
          _lastHideMode = current;
        }
        unawaited(
          setDockInstanceAutoHide(
            ref,
            widget.surfaceId,
            next,
            surface: widget.surface,
          ),
        );
    }
  }

  /// The application a shortcut asked for, with a serial so the same slot can
  /// be asked for twice in a row.
  final ValueNotifier<({String key, int serial})?> _activation = ValueNotifier(
    null,
  );

  void _onHotkey(DockHotkey request) {
    final monitor = request.monitorId;
    if (monitor == null
        ? !widget.environment.isMainOutput
        : monitor != widget.monitorId) {
      return;
    }
    final entries = _builtEntries;
    if (request.slot < 1 || request.slot > entries.length) return;
    _activation.value = (
      key: appIdentity(entries[request.slot - 1].appId),
      serial: (_activation.value?.serial ?? 0) + 1,
    );
  }

  Timer? _audioTimer;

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
    _settingsPollTimer?.cancel();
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

  void _ensureTicker() {
    if (_ticker.isActive) return;
    _lastTick = Duration.zero;
    _ticker.start();
  }

  /// Called from build, so the ticker start is deferred one frame.
  void _requestReveal(double target) {
    if ((_revealTarget - target).abs() < 0.001) return;
    _revealTarget = target;
    _scheduleTicker();
  }

  void _requestFloat(double target) {
    if ((_floatTarget - target).abs() < 0.001) return;
    _floatTarget = target;
    _scheduleTicker();
  }

  void _scheduleTicker() {
    if (_ticker.isActive || _tickerScheduled) return;
    _tickerScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _tickerScheduled = false;
      if (mounted) _ensureTicker();
    });
    SchedulerBinding.instance.scheduleFrame();
  }

  void _onTick(Duration elapsed) {
    if (_lastTick == Duration.zero) {
      _lastTick = elapsed;
      return;
    }
    final dt = (elapsed - _lastTick).inMicroseconds / 1000000.0;
    _lastTick = elapsed;
    final pointer = _motion.advance(
      _pointer,
      _pointerTarget,
      dt,
      // Cosine magnification response: the wave follows the pointer within
      // a few frames instead of trailing it.
      responseSeconds: 0.026,
    );
    final hover = _motion.advance(
      _hover,
      _hoverTarget,
      dt,
      responseSeconds: 0.055,
    );
    final reveal = _motion.advance(
      _reveal,
      _revealTarget,
      dt,
      responseSeconds: 0.10,
    );
    final floatFraction = _motion.advance(
      _floatFraction,
      _floatTarget,
      dt,
      responseSeconds: 0.10,
    );
    final partingSettled = _parting.advance(dt, motion: _motion);
    var dragDx = _dragDx;
    var dragDy = _dragDy;
    var settleFinished = false;
    if (_settling) {
      _settleT = _motion.glide(_settleT, dt, DockSettings.dragSettleSeconds);
      final t = _settleT.clamp(0.0, 1.0);
      final eased = KitMotion.outCubic.transform(t);
      dragDx = _settleFrom.dx + (_settleTo.dx - _settleFrom.dx) * eased;
      dragDy = _settleFrom.dy + (_settleTo.dy - _settleFrom.dy) * eased;
      settleFinished = t >= 1;
    }
    final nextReveal = (reveal - _revealTarget).abs() < 1e-3
        ? _revealTarget
        : reveal;
    final nextFloat = (floatFraction - _floatTarget).abs() < 1e-3
        ? _floatTarget
        : floatFraction;
    final settled =
        (pointer - _pointer).abs() < 0.001 &&
        (hover - _hover).abs() < 0.001 &&
        nextReveal == _revealTarget &&
        nextFloat == _floatTarget &&
        !_settling &&
        partingSettled;
    _pointer = pointer;
    _hover = hover;
    _reveal = nextReveal;
    _floatFraction = nextFloat;
    _dragDx = dragDx;
    _dragDy = dragDy;
    _syncLabel();
    _animTick.bump();
    if (settleFinished) _finishDrag();
    if (settled) {
      _ticker.stop();
      _lastTick = Duration.zero;
    }
  }

  void _tapEdge(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.touch &&
        event.kind != PointerDeviceKind.stylus &&
        event.kind != PointerDeviceKind.invertedStylus) {
      return;
    }
    _edgeSwipeStart = event.position;
    _edgeSwipeActed = false;
    if (_reveal > 0.5) return;
    _revealByTouch();
  }

  void _revealByTouch() {
    _revealTimer?.cancel();
    _revealTimer = null;
    _requestReveal(1);
    _ensureTicker();
    _edgeTapHold = true;
    _edgeTapTimer?.cancel();
    _edgeTapTimer = Timer(const Duration(seconds: 4), () {
      _edgeTapTimer = null;
      if (!mounted) return;
      _edgeTapHold = false;
      _evaluateHide();
    });
    _evaluateHide();
  }

  void _dismissByTouch() {
    _revealTimer?.cancel();
    _revealTimer = null;
    _edgeTapTimer?.cancel();
    _edgeTapTimer = null;
    _edgeTapHold = false;
    _insideCapsule = false;
    _edgeHover = false;
    _touchScrubbing = false;
    _hoverTarget = 0;
    _syncLabel();
    _requestReveal(0);
    _ensureTicker();
  }

  void _onEdgePointerMove(PointerMoveEvent event) {
    if (event.kind != PointerDeviceKind.touch &&
        event.kind != PointerDeviceKind.stylus &&
        event.kind != PointerDeviceKind.invertedStylus) {
      return;
    }
    if (!_settings.touchEdgeSwipeReveal || _edgeSwipeActed) return;
    final start = _edgeSwipeStart;
    if (start == null) return;
    final delta = event.position - start;
    final dir = DockTouchMath.classifyEdgeSwipe(
      _position,
      dx: delta.dx,
      dy: delta.dy,
      threshold: _settings.touchEdgeSwipeThreshold,
    );
    if (dir == DockSwipeDirection.inward && _reveal < 0.5) {
      _edgeSwipeActed = true;
      _revealByTouch();
    } else if (dir == DockSwipeDirection.outward &&
        _reveal > 0.5 &&
        _settings.visibility != DockVisibilityMode.always) {
      _edgeSwipeActed = true;
      _dismissByTouch();
    }
  }

  void _onEdgePointerEnd(PointerEvent _) {
    _edgeSwipeStart = null;
    _edgeSwipeActed = false;
  }

  void _onCapsuleTouchDown(PointerDownEvent event) {
    if (event.kind == PointerDeviceKind.mouse) return;
    _capsuleSwipeStart = event.position;
    _capsuleSwipeActed = false;
    if (_settings.touchMagnify && _dragKey == null) {
      final local = _vertical ? event.localPosition.dy : event.localPosition.dx;
      _pointerTarget = _capsuleStart + local;
      _hoverTarget = _overPart(_pointerTarget) ? 0 : 1;
      _touchScrubbing = true;
      _ensureTicker();
      _syncLabel();
    }
  }

  void _onCapsuleTouchMove(PointerMoveEvent event) {
    if (event.kind == PointerDeviceKind.mouse || _dragKey != null) return;
    final start = _capsuleSwipeStart;
    if (_settings.touchEdgeSwipeReveal &&
        !_capsuleSwipeActed &&
        start != null &&
        _settings.visibility != DockVisibilityMode.always) {
      final delta = event.position - start;
      if (DockTouchMath.classifyEdgeSwipe(
            _position,
            dx: delta.dx,
            dy: delta.dy,
            threshold: _settings.touchEdgeSwipeThreshold,
          ) ==
          DockSwipeDirection.outward) {
        _capsuleSwipeActed = true;
        _dismissByTouch();
        return;
      }
    }
    if (_settings.touchMagnify) {
      final local = _vertical ? event.localPosition.dy : event.localPosition.dx;
      _pointerTarget = _capsuleStart + local;
      _hoverTarget = _overPart(_pointerTarget) ? 0 : 1;
      _touchScrubbing = true;
      _ensureTicker();
      _syncLabel();
    }
  }

  void _onCapsuleTouchEnd(PointerEvent event) {
    if (event.kind == PointerDeviceKind.mouse) return;
    _capsuleSwipeStart = null;
    _capsuleSwipeActed = false;
    if (_touchScrubbing) {
      _touchScrubbing = false;
      if (!_overlayHold && !_menuOpen) {
        _hoverTarget = 0;
        _ensureTicker();
      }
      _syncLabel();
    }
  }

  void _handleCollisionUpdate({
    required bool wantsHidden,
    required bool defloatTouch,
    required bool ready,
  }) {
    final wasBootResolved = _bootResolved;
    final prevReveal = _reveal;
    _syncConflict(wantsHidden, ready: ready);
    _requestFloat(defloatTouch ? 0.0 : 1.0);
    if (!wasBootResolved &&
        _bootResolved &&
        (_reveal - prevReveal).abs() > 1e-3) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _animTick.bump();
      });
    }
  }

  /// Hide only after a short, stable overlap; reveal as soon as the space is
  /// free. A window parked on the boundary must not make the dock flap.
  /// [ready] is false until the saved settings are in, so a dock saved as
  /// retracted opens retracted instead of flashing out and sliding back.
  void _syncConflict(bool conflict, {required bool ready}) {
    if (!_bootResolved) {
      if (!ready) return;
      _bootResolved = true;
      _conflict = conflict;
      _reveal = conflict ? 0 : 1;
      _revealTarget = _reveal;
      return;
    }
    if (_conflict == conflict) return;
    _conflict = conflict;
    _evaluateHide();
  }

  void _evaluateHide() {
    _hideTimer?.cancel();
    _hideTimer = null;
    if (!_conflict || _held) {
      // A cursor parked on the screen edge pulls the dock out only after a
      // short pause (reference: smartHideHoverShowDelay), so brushing past the
      // edge does not flash the capsule.
      if (_conflict && _edgeHover && !_pointerOverDock && _revealTarget < 0.5) {
        _revealTimer ??= Timer(
          Duration(milliseconds: _settings.revealDelayMs),
          () {
            _revealTimer = null;
            if (!mounted) return;
            _requestReveal(1);
            _evaluateHide();
          },
        );
        return;
      }
      _revealTimer?.cancel();
      _revealTimer = null;
      _requestReveal(1);
      return;
    }
    _hideTimer = Timer(Duration(milliseconds: _settings.hideDelayMs), () {
      if (!mounted) return;
      if (_conflict && !_held) {
        _revealTarget = 0;
        _ensureTicker();
      }
    });
  }

  void _onHover(PointerEvent event) {
    _insideCapsule = true;
    _revealTarget = 1;
    _updateHover(event);
  }

  void _onBottomHover(PointerEvent event) {
    _bottomHover = true;
    _updateHover(event);
  }

  void _updateHover(PointerEvent event) {
    final local = _vertical ? event.localPosition.dy : event.localPosition.dx;
    _pointerTarget = _capsuleStart + local;
    // A part is not an icon: over one the row stays at rest.
    _hoverTarget = _pointerOverDock && !_overPart(_pointerTarget) ? 1 : 0;
    _ensureTicker();
    _syncLabel();
    _evaluateHide();
  }

  bool _overPart(double pointer) {
    final nearest = _frame?.nearest(pointer);
    if (nearest == null) return false;
    final (index, slot, distance) = nearest;
    return index < _builtSpecs.length &&
        _builtSpecs[index].kind == _SlotKind.part &&
        distance <= slot.half;
  }

  int _audioRequestSerial = 0;
  List<int> _minimizedOrder = const <int>[];

  void _moveMinimizedWindow(int id, int delta) {
    setState(() {
      _minimizedOrder = DockWindows.moveMinimizedWindowId(
        _minimizedOrder,
        id,
        delta,
      );
    });
  }

  Future<void> _openDroppedFile(String appId, String path) async {
    final launched = await DockMimeDrop.openDroppedPath(appId, path);
    if (!launched) {
      await DockExtras.openPathWithApp(path, appId);
    }
  }

  Future<void> _adjustVolume(int direction) async {
    final bridge = ref.read(denialBridgeProvider);
    final current = await bridge.readAudioLevel();
    if (!mounted) return;
    final base = current ?? 0.5;
    final nextPercent = ((base - direction * 0.05).clamp(0.0, 1.0) * 100)
        .round()
        .clamp(0, 100);
    bridge.setAudioLevel(nextPercent, requestSerial: ++_audioRequestSerial);
  }

  /// Wheel over the capsule background, which only sees events the icons did
  /// not claim.
  void _onCapsuleScroll(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final settings = _settings;
    final useVolume =
        settings.emptyScrollAction == DockEmptyScrollAction.volume ||
        (settings.emptyScrollAction == DockEmptyScrollAction.none &&
            settings.scrollAction == DockScrollAction.volume);
    if (useVolume) {
      final step = _scrollGate.feed(
        event.scrollDelta.dy,
        event.timeStamp.inMilliseconds,
      );
      if (step == null) return;
      final direction = settings.scrollReversed ? -step : step;
      GestureBinding.instance.pointerSignalResolver.register(event, (_) {
        unawaited(_adjustVolume(direction));
      });
      return;
    }
    final useWorkspace =
        settings.emptyScrollAction == DockEmptyScrollAction.switchWorkspace ||
        (settings.emptyScrollAction == DockEmptyScrollAction.none &&
            settings.scrollAction == DockScrollAction.switchWorkspace);
    if (!useWorkspace) return;
    final status = _workspaceStatus;
    if (status.count <= 1) return;
    final step = _scrollGate.feed(
      event.scrollDelta.dy,
      event.timeStamp.inMilliseconds,
    );
    if (step == null) return;
    final direction = settings.scrollReversed ? -step : step;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      final target = nextWorkspace(
        count: status.count,
        active: status.active,
        step: direction,
        wrap: settings.scrollWraps,
      );
      if (target == null) return;
      widget.services.switchWorkspace(
        monitorId: widget.monitorId,
        workspaceId: target,
      );
    });
  }

  void _onExit(PointerExitEvent event) {
    _insideCapsule = false;
    // Hold the magnification wave under an open context menu / preview panel,
    // matching macOS Dock right-click behavior.
    if (!_pointerOverDock && !_overlayHold && !_menuOpen) {
      _hoverTarget = 0;
      _ensureTicker();
    }
    _syncLabel();
    _evaluateHide();
  }

  void _onBottomExit(PointerExitEvent event) {
    _bottomHover = false;
    if (!_pointerOverDock && !_overlayHold && !_menuOpen) {
      _hoverTarget = 0;
      _ensureTicker();
    }
    _syncLabel();
    _evaluateHide();
  }

  void _onEdgeEnter(PointerEnterEvent event) {
    if (_edgeHover) return;
    _edgeHover = true;
    _evaluateHide();
  }

  void _onEdgeExit(PointerExitEvent event) {
    _revealTimer?.cancel();
    _revealTimer = null;
    if (!_edgeHover) return;
    _edgeHover = false;
    _evaluateHide();
  }

  bool _isGlobalPointInCapsule(Offset globalPos) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return false;
    final local = box.globalToLocal(globalPos);
    final frame = _frame;
    final capsuleExtent = frame?.extent ?? 0;
    if (capsuleExtent <= 0) return false;
    final rect = switch (_position) {
      DockPosition.bottom => Rect.fromLTWH(
        _capsuleStart,
        _surfaceHeight - _capsuleFar,
        capsuleExtent,
        _capsuleHeight,
      ),
      DockPosition.top => Rect.fromLTWH(
        _capsuleStart,
        _capsuleCross,
        capsuleExtent,
        _capsuleHeight,
      ),
      DockPosition.left => Rect.fromLTWH(
        _capsuleCross,
        _capsuleStart,
        _capsuleHeight,
        capsuleExtent,
      ),
      DockPosition.right => Rect.fromLTWH(
        _surfaceWidth - _capsuleFar,
        _capsuleStart,
        _capsuleHeight,
        capsuleExtent,
      ),
    };
    return rect.inflate(16).contains(local);
  }

  void _releaseOverlayMagnification() {
    if (_overlayHold || _menuOpen) return;
    final dismissPos = DockOverlayDismissTracker.takeRecent();
    if (dismissPos != null && _isGlobalPointInCapsule(dismissPos)) {
      final box = context.findRenderObject();
      if (box is RenderBox && box.hasSize) {
        final local = box.globalToLocal(dismissPos);
        _pointerTarget = _vertical ? local.dy : local.dx;
      }
      _insideCapsule = true;
      _hoverTarget = _overPart(_pointerTarget) ? 0 : 1;
      _ensureTicker();
      return;
    }
    if (!_pointerOverDock && !_touchScrubbing) {
      _hoverTarget = 0;
      _ensureTicker();
    }
  }

  void _setOverlayHold(bool hold) {
    final was = _overlayHold;
    _overlayHolds = math.max(0, _overlayHolds + (hold ? 1 : -1));
    if (was == _overlayHold) return;
    if (!_overlayHold) {
      _releaseOverlayMagnification();
    }
    _syncLabel();
    _evaluateHide();
  }

  /// The icon whose preview stack is open. Only the stack style follows the
  /// pointer, so only it needs an owner.
  String? _previewOwner;

  void _setPreviewOwner(String? appId) {
    if (_previewOwner == appId) return;
    setState(() => _previewOwner = appId);
  }

  /// The label appears after a 250 ms dwell on the same slot. Once visible it
  /// follows the pointer between icons without restarting the delay, which is
  /// what makes sliding along the row readable.
  void _syncLabel() {
    // A name bubble under a menu or a window preview only repeats what the
    // overlay already says, and it sits between the icon and the panel.
    final key =
        _dragKey == null &&
            !_parting.isReordering &&
            !_overlayHold &&
            _hover >= 0.2
        ? _currentLabelKey()
        : null;
    if (key == _labelKey) {
      if (key == null && _labelShown) {
        setState(() => _labelShown = false);
      }
      return;
    }
    _labelKey = key;
    _labelTimer?.cancel();
    _labelTimer = null;
    if (key == null) {
      if (_labelShown) setState(() => _labelShown = false);
      return;
    }
    if (_labelShown) return;
    final dwellMs = _settings.labelDwellMs;
    if (dwellMs <= 0) {
      setState(() => _labelShown = true);
      return;
    }
    final expected = key;
    _labelTimer = Timer(Duration(milliseconds: dwellMs), () {
      _labelTimer = null;
      if (!mounted || _labelKey != expected) return;
      setState(() => _labelShown = true);
    });
  }

  String? _currentLabelKey() {
    final frame = _frame;
    if (frame == null) return null;
    final nearest = frame.nearest(_pointer);
    if (nearest == null) return null;
    final (index, slot, distance) = nearest;
    if (distance > slot.half + 20) return null;
    final label = index < _labels.length ? _labels[index] : null;
    return label?.key;
  }

  void _openDockMenu(double surfaceMain, {bool launcher = false}) {
    if (_menuOpen) {
      return;
    }
    _menuAnchor = surfaceMain;
    _menuFromLauncher = launcher;
    _menuOpen = true;
    _menuPortal.show();
    setState(() {});
    _evaluateHide();
  }

  void _closeDockMenu() {
    if (!_menuOpen) return;
    _menuPortal.hide();
    _menuOpen = false;
    _releaseOverlayMagnification();
    setState(() {});
    _evaluateHide();
  }

  void _showEmptyTrashDialog({
    required int count,
    required Future<void> Function() onConfirm,
  }) {
    if (!mounted || count <= 0) return;
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    showKitDialog(
      ref: ref,
      width: 296,
      radius: 26,
      minOpacity: 0.92,
      keyName: 'denial_dock.empty_trash_confirm',
      debugLabel: 'Empty Trash confirmation',
      builder: (_, close) => DockEmptyTrashDialog(
        zh: zh,
        onCancel: close,
        onConfirm: onConfirm,
      ),
    );
  }

  /// Opens the shell's settings window: at one of the dock's pages, or at
  /// its first page when [page] is null.
  ///
  /// The window is a managed shell popup, not an OverlayPortal menu, so the
  /// dock keeps its own hold: without it the capsule retracts behind the
  /// window when a window is parked on the dock strip.
  void _openSettings({int? page = 0, String? pageId}) {
    _closeDockMenu();
    showKitSettings(
      ref: ref,
      page: pageId ??
          (page == null
              ? null
              : dockSettingsPageInfo[page.clamp(
                  0,
                  dockSettingsPageInfo.length - 1,
                )].id),
    );
    if (_settingsOpen) return;
    _settingsOpen = true;
    _evaluateHide();
    // The popup has no completion callback; poll the popup list so the hold
    // is released once the window has finished its closing transition.
    _settingsPollTimer?.cancel();
    _settingsPollTimer = Timer.periodic(const Duration(milliseconds: 120), (
      timer,
    ) {
      if (!mounted) {
        timer.cancel();
        if (identical(_settingsPollTimer, timer)) _settingsPollTimer = null;
        return;
      }
      final open = ref
          .read(shellPopupControllerProvider)
          .any((popup) => popup.keyName == kitSettingsKey);
      if (open) return;
      timer.cancel();
      if (identical(_settingsPollTimer, timer)) _settingsPollTimer = null;
      if (!mounted) return;
      _settingsOpen = false;
      _evaluateHide();
    });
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
    final environment = widget.environment;
    final theme = context.shellTheme;
    final colors = theme.colors;
    final chinese = Localizations.localeOf(context).languageCode == 'zh';
    final launcherLabel = chinese ? '启动台' : 'Launcher';

    final rawMinimized = <ApplicationWindow>[
      for (final w in windows)
        if (w.minimized) w,
    ];
    final minById = <int, ApplicationWindow>{
      for (final w in rawMinimized) w.id: w,
    };
    final minOrder = DockWindows.syncMinimizedWindowOrder(
      _minimizedOrder,
      <int>[for (final w in rawMinimized) w.id],
    );
    _minimizedOrder = minOrder;
    final minimizedWindows = <ApplicationWindow>[
      for (final id in minOrder) ?minById[id],
    ];
    final baseEntries = _entries(settings, catalog, windows, null, recents);
    final badges = settings.showBadges
        ? DockBadges.counts(
            ref
                .watch(desktopNotificationsProvider.select((s) => s.history))
                .map(
                  (record) => (
                    desktopEntry: record.notification.desktopEntry,
                    appName: record.notification.appName,
                    unread: record.unread,
                  ),
                ),
            baseEntries.map(
              (entry) => (
                key: appIdentity(entry.appId),
                appId: entry.appId,
                launchId: entry.launchId,
                name: entry.name,
              ),
            ),
          )
        : const <String, int>{};
    final tintColor = dockTintColor(settings.tintColor, theme.kitAccent);
    final activeIds = <int>{
      for (final window in allWindows)
        if (window.active) window.id,
    };
    final labelArch = KitStyle.of(context).archetype;
    final isTaskbar =
        _look.shape == DockShape.bar ||
        labelArch == KitShellArchetype.windows ||
        labelArch == KitShellArchetype.plasma;
    final origin = widget.environment.output.logicalRect.topLeft;
    final effectiveScale = _effectiveScale;
    final needsWindowCollisionWatch =
        settings.visibility != DockVisibilityMode.always ||
        _look.defloatOnTouch;

    final viewport = LayoutBuilder(
      builder: (context, constraints) {
        _surfaceWidth = constraints.maxWidth;
        _surfaceHeight = constraints.maxHeight;
        final surfaceMain = _vertical ? _surfaceHeight : _surfaceWidth;
        final baseSpecs = _fitSpecs(
          surfaceMain,
          baseEntries,
          settings,
          minimized: minimizedWindows,
        );
        final restFrame = _layout(surfaceMain, baseSpecs, hover: 0);
        _saveRecentsOrder(settings, ready: !storedSettings.isLoading);

        // Collision uses the rectangle the dock would occupy at full reveal,
        // never the animated one, so a retracted dock still reports the space
        // it claims and a window parked there does not make it flap.
        final dockRect = DockAutoHide.visibleDockRect(
          output: _output,
          position: _position,
          // A bar holds its whole edge, wherever its icons end.
          extent: _look.shape == DockShape.bar ? surfaceMain : restFrame.extent,
          thickness: _capsuleHeight,
          inset: _edgeInset,
        );
        if (!needsWindowCollisionWatch) {
          _handleCollisionUpdate(
            wantsHidden: false,
            defloatTouch: false,
            ready: !storedSettings.isLoading,
          );
        }

        final animatedDock = AnimatedBuilder(
          animation: _animTick,
          builder: (context, _) {
            var entries = baseEntries;
            var specs = baseSpecs;
            if (_dragKey != null && !_settling && _dragTo >= 0) {
              final displayPins = _displayPins(settings.pinned);
              entries = _entries(
                settings,
                catalog,
                windows,
                displayPins,
                recents,
              );
              specs = _specsFor(entries, settings, minimized: minimizedWindows);
            }
            _builtEntries = entries;
            _builtSpecs = specs;
            _hasParts = specs.any((spec) => spec.kind == _SlotKind.part);

            final frame = _layout(
              surfaceMain,
              specs,
              hover: _dragKey == null && !_parting.isReordering ? _hover : 0,
            );
            _frame = frame;
            _syncAccessoryParting(specs, frame, settings, surfaceMain);
            final parting = _parting.computeFrameOffsets();
            final capsuleExtent = frame.extent + parting.extentDelta;
            _capsuleStart = frame.capsuleStart + parting.capsuleStartDelta;
            _entrySlots = {
              for (var i = 0; i < specs.length; i++) ?specs[i].entry: i,
            };
            _labels = [
              for (var i = 0; i < specs.length; i++)
                _labelForSlot(
                  specs,
                  i,
                  entries,
                  launcherLabel,
                  chinese,
                  isTaskbar: isTaskbar,
                  hoverPreviews: settings.hoverPreviews,
                  previewStyle: settings.previewStyle,
                ),
            ];
            final hideOffset =
                (1 - _reveal) * (_capsuleHeight + 14 + _edgeInset);
            _capsuleCross = _edgeInset - hideOffset;
            _capsuleFar = _capsuleCross + _capsuleHeight;
            _trashRect = _trashSlotRect(specs, frame, offsets: parting.offsets);

            if (_dragKey != null) {
              final baseFrame = _layout(surfaceMain, baseSpecs, hover: 0);
              final pinCenters = [
                for (var i = 0; i < baseSpecs.length; i++)
                  if (baseSpecs[i].kind == _SlotKind.app &&
                      baseEntries[baseSpecs[i].entry!].pinned)
                    baseFrame.slots[i].center,
              ];
              // The last centre is where a new pin at the end would land, so a
              // running entry can be dropped after every existing pin.
              final firstApp = _firstAppCenter(baseFrame, baseSpecs);
              final appendCenter = pinCenters.isNotEmpty
                  ? pinCenters.last + _iconSize + _look.gap
                  : firstApp ??
                        baseFrame.capsuleStart + _look.endPadding + _halfIcon;
              _pinCenters = pinCenters;
              _appendCenter = appendCenter;
              _mergeDwellTargets = [
                for (var i = 0; i < specs.length; i++)
                  if (specs[i].kind == _SlotKind.app &&
                      entries[specs[i].entry!].pinned &&
                      appIdentity(entries[specs[i].entry!].appId) != _dragKey)
                    (
                      id: appIdentity(entries[specs[i].entry!].appId),
                      center: frame.slots[i].center,
                      half: frame.slots[i].half,
                      isGroup: false,
                    )
                  else if (specs[i].kind == _SlotKind.appGroup &&
                      specs[i].appGroup != null)
                    (
                      id: specs[i].appGroup!.id,
                      center: frame.slots[i].center,
                      half: frame.slots[i].half,
                      isGroup: true,
                    ),
              ];
              _refreshDragTarget();
            }

            final labelIndex = _labelShown ? _indexForKey(_labelKey) : null;
            final label = labelIndex == null ? null : _labels[labelIndex];
            final labelSlot =
                labelIndex == null ? null : frame.slots[labelIndex];
            final labelLift = labelSlot == null
                ? 0.0
                : (labelSlot.scale - 1.0) * _iconSize * _settings.liftRatio;
            final touchLabelClear = DockTouchMath.labelClearOffset(
              touchActive: _touchScrubbing,
              iconSize: _iconSize,
            );
            final bubble = label == null
                ? null
                : _DockLabelBubble(
                    text: label.name,
                    iconSize: _iconSize * (labelSlot?.scale ?? 1.0),
                    // A caption over a bright wallpaper needs a solid ground; the
                    // panel's own translucency leaves the text fighting whatever
                    // is behind it.
                    background: theme
                        .panelColor(colors.surfaceContainer)
                        .withValues(alpha: 0.94),
                    border: colors.hairline,
                    foreground: colors.textPrimary,
                    horizontal: _vertical,
                    tailLeading:
                        _position == DockPosition.left ||
                        _position == DockPosition.top,
                    shape: _fit.label,
                    fontSize: _fit.labelFontSize,
                    weight: _fit.labelWeight,
                  );
            final nameLabel = bubble == null
                ? null
                : switch (_position) {
                    DockPosition.bottom => Positioned(
                      left: (label!.center - 110).clamp(
                        12.0,
                        math.max(12.0, _surfaceWidth - 232.0),
                      ),
                      bottom:
                          _capsuleCross +
                          _look.padding +
                          (labelSlot?.half ?? _halfIcon) * 2 +
                          labelLift +
                          touchLabelClear +
                          _fit.labelGap,
                      width: 220,
                      child: IgnorePointer(child: Center(child: bubble)),
                    ),
                    DockPosition.top => Positioned(
                      left: (label!.center - 110).clamp(
                        12.0,
                        math.max(12.0, _surfaceWidth - 232.0),
                      ),
                      top:
                          _capsuleCross +
                          _look.padding +
                          (labelSlot?.half ?? _halfIcon) * 2 +
                          labelLift +
                          touchLabelClear +
                          _fit.labelGap,
                      width: 220,
                      child: IgnorePointer(child: Center(child: bubble)),
                    ),
                    DockPosition.left => Positioned(
                      left: _capsuleFar + _fit.labelGap + 4 + touchLabelClear,
                      top: (label!.center - 14).clamp(
                        8.0,
                        math.max(8.0, _surfaceHeight - 36.0),
                      ),
                      width: 220,
                      child: IgnorePointer(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: bubble,
                        ),
                      ),
                    ),
                    DockPosition.right => Positioned(
                      right: _capsuleFar + _fit.labelGap + 4 + touchLabelClear,
                      top: (label!.center - 14).clamp(
                        8.0,
                        math.max(8.0, _surfaceHeight - 36.0),
                      ),
                      width: 220,
                      child: IgnorePointer(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: bubble,
                        ),
                      ),
                    ),
                  };

            _DockEntry? dragEntry;
            for (final entry in entries) {
              if (appIdentity(entry.appId) == _dragKey) {
                dragEntry = entry;
                break;
              }
            }
            final willRemove =
                DockDrag.removalFor(
                  pinned: dragEntry?.pinned ?? false,
                  suggestion: dragEntry?.suggestion ?? false,
                  running: dragEntry?.windows.isNotEmpty ?? false,
                  outside: _dragOutside,
                ) !=
                DockRemoval.none;

            return OverlayPortal.overlayChildLayoutBuilder(
              controller: _menuPortal,
              overlayChildBuilder: (context, layout) => _menuOpen
                  ? _buildDockMenu(context, layout)
                  : const SizedBox.shrink(),
              child: Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  // A bar lies along the whole edge, so its plate is drawn behind
                  // the capsule at the surface's full length; the capsule keeps
                  // its own extent and everything in it stays where it was.
                  if (_look.shape == DockShape.bar)
                    _placeInSurface(
                      main: _look.defloatOnTouch ? _effectiveEdgeMargin : 0,
                      cross: _capsuleCross,
                      mainExtent: _look.defloatOnTouch
                          ? math.max(
                              0.0,
                              surfaceMain - _effectiveEdgeMargin * 2,
                            )
                          : surfaceMain,
                      crossExtent: _capsuleHeight,
                      child: IgnorePointer(
                        child: _capsuleSurface(context, theme),
                      ),
                    ),
                  if (_position == DockPosition.bottom)
                    _placeInSurface(
                      main: _capsuleStart,
                      cross: 0,
                      mainExtent: capsuleExtent,
                      crossExtent: _revealTarget > 0.5
                          ? _edgeInset + _capsuleHeight
                          : 0,
                      child: ShellInputRegion(
                        debugLabel: 'Dock bottom hover',
                        active: _revealTarget > 0.5,
                        child: MouseRegion(
                          opaque: false,
                          hitTestBehavior: HitTestBehavior.translucent,
                          onEnter: _onBottomHover,
                          onHover: _onBottomHover,
                          onExit: _onBottomExit,
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  _placeInSurface(
                    main: _capsuleStart,
                    cross: _capsuleCross,
                    mainExtent: capsuleExtent,
                    crossExtent: _capsuleHeight,
                    child: ShellInputRegion(
                      debugLabel: 'Dock capsule',
                      active: _reveal > 0.5,
                      child: MouseRegion(
                        onEnter: _onHover,
                        onHover: _onHover,
                        onExit: _onExit,
                        child: FocusScope(
                          onKeyEvent: (node, event) {
                            if (event is! KeyDownEvent) {
                              return KeyEventResult.ignored;
                            }
                            final key = event.logicalKey;
                            if ((!_vertical &&
                                    key == LogicalKeyboardKey.arrowRight) ||
                                (_vertical &&
                                    key == LogicalKeyboardKey.arrowDown)) {
                              node.nextFocus();
                              return KeyEventResult.handled;
                            }
                            if ((!_vertical &&
                                    key == LogicalKeyboardKey.arrowLeft) ||
                                (_vertical &&
                                    key == LogicalKeyboardKey.arrowUp)) {
                              node.previousFocus();
                              return KeyEventResult.handled;
                            }
                            return KeyEventResult.ignored;
                          },
                          child: Listener(
                            onPointerSignal: _onCapsuleScroll,
                            onPointerDown: _onCapsuleTouchDown,
                            onPointerMove: _onCapsuleTouchMove,
                            onPointerUp: _onCapsuleTouchEnd,
                            onPointerCancel: _onCapsuleTouchEnd,
                            child: DockIconStyleScope(
                              mode: dockIconModeNow(settings),
                              opacity: settings.iconOpacity,
                              accent: tintColor,
                              child: DockCrossSurfaceDropHost(
                                surfaceId: widget.surfaceId,
                                monitorId: widget.monitorId,
                                outputName: environment.output.name,
                                borderRadius: BorderRadius.circular(
                                  _effectiveCorner,
                                ),
                                child: DockAccessoryPartingHost(
                                  controller: _parting,
                                  vertical: _vertical,
                                  capsuleCross: _capsuleHeight,
                                  iconSize: _iconSize,
                                  padding: _look.padding,
                                  zh: chinese,
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      Positioned.fill(
                                        child: _DockSurfaceGestureWrapper(
                                          gestures: settings.effectivePlateGestures(
                                            KitStyle.of(context).archetype,
                                          ),
                                          monitorId: widget.monitorId,
                                          onOpenDockMenuAtPosition: (local) =>
                                              _openDockMenu(
                                                _capsuleStart +
                                                    (_vertical ? local.dy : local.dx),
                                              ),
                                          fallbackTap:
                                              settings.emptyClickAction ==
                                                  DockEmptyClickAction.none
                                              ? null
                                              : _onEmptyTap,
                                          fallbackDoubleTap:
                                              settings.emptyDoubleClickAction ==
                                                  DockEmptyClickAction.none
                                              ? null
                                              : _onEmptyDoubleTap,
                                          child: _look.shape == DockShape.bar
                                              ? const SizedBox.expand()
                                              : _capsuleSurface(context, theme),
                                        ),
                                      ),
                                      for (var i = 0; i < specs.length; i++)
                                        if (_slotChild(
                                              context,
                                              spec: specs[i],
                                              slot: frame.slots[i],
                                              mainOffset: parting.offsets[i],
                                              entries: entries,
                                              badges: badges,
                                              launcherEntries: launcherEntries,
                                              attentionAppIds: attentionAppIds,
                                              audio: audio,
                                              dragging: _dragKey != null,
                                              launcherLabel: launcherLabel,
                                              settings: settings,
                                              tintColor: tintColor,
                                              chinese: chinese,
                                              outputs: outputs,
                                              workspaceByWindowId:
                                                  workspaceByWindowId,
                                            )
                                            case final Widget child)
                                          child,
                                    ],
                                  ),
                                ),
                            ),
                          ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (dragEntry != null)
                    Positioned(
                      left: _dragLocalX - _iconSize * 0.55,
                      top: _dragLocalY - _iconSize * 0.55,
                      width: _iconSize * 1.1,
                      height: _iconSize * 1.1,
                      child: IgnorePointer(
                        // The dragged source lifts off the dock: it grows slightly
                        // and turns translucent while held, as in the reference.
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0.0, end: 1.0),
                          duration: KitMotion.duration(context, KitMotion.fade),
                          curve: KitMotion.outCubic,
                          builder: (context, t, child) => Transform.scale(
                            scale: 1 + 0.10 * t,
                            child: Opacity(
                              opacity:
                                  (1 - 0.12 * t) * (willRemove ? 0.55 : 1),
                              child: child,
                            ),
                          ),
                          child: DockIcon(
                            mode: dockIconModeNow(settings),
                            opacity: settings.iconOpacity,
                            accent: tintColor,
                            child: widget.services.buildApplicationIcon(
                              context,
                              dragEntry.appId,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (dragEntry != null && willRemove)
                    // The icon has left the row and letting go will drop it, so
                    // the dock says so instead of leaving the user to guess.
                    Positioned(
                      left: (_dragLocalX - 60).clamp(
                        8.0,
                        math.max(8.0, _surfaceWidth - 128.0),
                      ),
                      top: _vertical
                          ? (_dragLocalY + _iconSize * 0.75).clamp(
                              8.0,
                              math.max(8.0, _surfaceHeight - 48.0),
                            )
                          : (_dragLocalY - _iconSize * 1.15).clamp(
                              8.0,
                              math.max(8.0, _surfaceHeight - 48.0),
                            ),
                      width: 120,
                      child: IgnorePointer(
                        child: Center(
                          child: _DockLabelBubble(
                            text: chinese ? '移除' : 'Remove',
                            iconSize: _iconSize,
                            background: theme.panelColor(
                              colors.performanceWarning.withValues(alpha: 0.92),
                            ),
                            border: colors.hairline,
                            foreground: colors.textPrimary,
                            horizontal: _vertical,
                            tailLeading: _position == DockPosition.left,
                          ),
                        ),
                      ),
                    ),
                  ?nameLabel,
                  if (settings.revealIndicator && _reveal < 0.5)
                    _placeInSurface(
                      main: 0,
                      cross: _position == DockPosition.bottom ? 0.0 : _reserved,
                      mainExtent: surfaceMain,
                      crossExtent: 8,
                      child: IgnorePointer(child: _revealHandle(theme)),
                    ),
                  () {
                    final bottomDock = _position == DockPosition.bottom;
                    final activeTouch = touchInput.value;
                    final touchWake =
                        settings.touchEdgeSwipeReveal &&
                        activeTouch &&
                        _reveal <= 0.5;
                    final edgeCross = bottomDock ? 0.0 : _reserved;
                    final edgeExtent = bottomDock
                        ? retractedEdgeStripExtent(
                            position: _position,
                            reserved: 0,
                            shellScale: effectiveScale,
                            touchEdgeSwipeReveal: settings.touchEdgeSwipeReveal,
                            touchHitSlop: settings.touchHitSlop,
                            activeTouchInput: touchWake,
                          )
                        : (_reveal > 0.5
                              ? math.max(
                                  _reserved > 0 ? 10.0 : 4.0,
                                  _capsuleCross - _reserved + 2.0,
                                )
                              : retractedEdgeStripExtent(
                                  position: _position,
                                  reserved: _reserved,
                                  shellScale: effectiveScale,
                                  touchEdgeSwipeReveal:
                                      settings.touchEdgeSwipeReveal,
                                  touchHitSlop: settings.touchHitSlop,
                                  activeTouchInput: activeTouch,
                                ));
                    final translucentBottom = bottomDock && !touchWake;
                    final edgeBehavior = translucentBottom
                        ? HitTestBehavior.translucent
                        : HitTestBehavior.opaque;
                    return _placeInSurface(
                      main: 0,
                      cross: edgeCross,
                      mainExtent: surfaceMain,
                      crossExtent: edgeExtent,
                      child: ShellInputRegion(
                        debugLabel: 'Dock reveal edge',
                        child: MouseRegion(
                          // Keep the final pixel translucent on bottom docks so
                          // `Dock bottom hover` below continues receiving hover
                          // events and maintains wave magnification to the edge.
                          opaque: !translucentBottom,
                          hitTestBehavior: edgeBehavior,
                          onEnter: _onEdgeEnter,
                          onExit: _onEdgeExit,
                          child: Listener(
                            behavior: edgeBehavior,
                            onPointerDown: _tapEdge,
                            onPointerMove: _onEdgePointerMove,
                            onPointerUp: _onEdgePointerEnd,
                            onPointerCancel: _onEdgePointerEnd,
                            child: translucentBottom
                                ? const SizedBox.expand()
                                : const ColoredBox(color: Color(0x01000000)),
                          ),
                        ),
                      ),
                    );
                  }(),
                ],
              ),
            );
          },
        );

        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            animatedDock,
            if (needsWindowCollisionWatch)
              Positioned(
                width: 0,
                height: 0,
                child: _DockCollisionObserver(
                  dockRect: dockRect,
                  position: _position,
                  edgeMargin:
                      settings.floatingMarginOverride ?? _look.edgeMargin,
                  autoHideEdgeDepth: settings.autoHideEdgeDepth,
                  origin: origin,
                  effectiveScale: effectiveScale,
                  monitorId: widget.monitorId,
                  workspaceId: environment.workspaceId,
                  outputScale:
                      environment.output.scale / environment.shellScale,
                  outputWidth: environment.screenRect.width,
                  desktopVisible: environment.desktopVisible,
                  hideScope: settings.hideScope,
                  visibility: settings.visibility,
                  defloatOnTouch: _look.defloatOnTouch,
                  activeIds: activeIds,
                  previousConflict: () => _conflict,
                  previousDefloatConflict: () => _floatTarget < 0.5,
                  ready: !storedSettings.isLoading,
                  onChanged: _handleCollisionUpdate,
                ),
              ),
          ],
        );
      },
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
