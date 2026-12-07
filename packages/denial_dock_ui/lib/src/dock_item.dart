import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/surfaces.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        PointerDeviceKind,
        PointerScrollEvent,
        PointerSignalEvent,
        kPrimaryButton,
        kSecondaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'package:denial_design/glass_card.dart';
import 'package:denial_module_engine/preset_dock_menu_packs.dart';

import 'dock_app_menu_atoms.dart';
import 'dock_attention_bridge.dart';
import 'dock_look_style.dart';
import 'dock_click.dart';
import 'dock_debug.dart';
import 'dock_desktop_actions.dart';
import 'dock_drag.dart';
import 'dock_extras.dart';
import 'dock_icon.dart';
import 'dock_launch.dart';
import 'dock_look.dart';
import 'dock_menu.dart';
import 'dock_metrics.dart';
import 'dock_motion.dart';
import 'dock_recent_docs.dart';
import 'dock_scroll.dart';
import 'dock_settings.dart';
import 'dock_touch_math.dart';

part 'dock_item_overlays.dart';
part 'dock_item_parts.dart';

/// Windows `MouseHoverSize`, 4 px.
const double _hoverRestExtent = 4;

/// Opacity of a pinned application that has no window, when dimming is on.
const double _inactivePinOpacity = 0.62;

/// A single application icon in the dock. Menus and window previews live in the
/// shell overlay; a shell surface has no Navigator or Scaffold of its own.
class DockItemWidget extends StatefulWidget {
  const DockItemWidget({
    required this.appId,
    required this.launchId,
    required this.name,
    required this.windows,
    required this.pinned,
    required this.dragging,
    required this.services,
    required this.monitorId,
    required this.monitorBounds,
    required this.position,
    required this.size,
    required this.lift,
    required this.clickAction,
    required this.scrollAction,
    required this.workspaceStatus,
    required this.scrollGate,
    required this.scrollReversed,
    required this.scrollWraps,
    required this.motion,
    required this.launchFeedback,
    required this.indicatorStyle,
    this.markerColor = DockMarkerColor.auto,
    this.metrics = DockMetrics.denial,
    this.markerOffset = 2.5,
    this.cellExtent,
    this.title,
    this.hoverPreviews = true,
    required this.previewStyle,
    required this.previewHover,
    this.previewDelayMs = DockSettings.defaultPreviewDelayMs,
    this.dockShape = DockShape.floating,
    required this.dimInactivePinned,
    required this.badge,
    required this.progress,
    required this.attention,
    required this.audioMuted,
    required this.middleClickAction,
    required this.showDesktopActions,
    required this.previewMiddleClose,
    required this.activation,
    required this.iconMode,
    required this.iconOpacity,
    required this.tintColor,
    required this.onTogglePin,
    required this.onCloseWindows,
    required this.onOverlayChanged,
    required this.previewOwner,
    required this.onPreviewOwnerChanged,
    this.hoverAnimationStyle = DockHoverAnimationStyle.magnify,
    this.previewMaxColumns = DockSettings.defaultPreviewMaxColumns,
    this.previewShowCloseButton = true,
    this.shiftClickAction = DockModifierClickAction.newWindow,
    this.ctrlClickAction = DockModifierClickAction.none,
    this.altClickAction = DockModifierClickAction.none,
    this.hotkeyAction = DockHotkeyAction.activate,
    this.distinctFocusedIndicator = true,
    this.outputs = const <({int monitorId, String name})>[],
    this.workspaceByWindowId = const <int, int>{},
    this.onActivateWindow,
    this.onMoveToWorkspace,
    this.onMoveToOutput,
    this.onForceQuit,
    this.previewHoverDelayMs = DockSettings.defaultPreviewHoverDelayMs,
    this.previewThumbSize = DockSettings.defaultPreviewThumbSize,
    this.indicatorPosition = DockIndicatorPosition.edge,
    this.indicatorSize = DockSettings.defaultIndicatorSize,
    this.attentionStyle = DockAttentionStyle.bounce,
    this.onAdjustVolume,
    this.arranging = false,
    this.touchLongPressMs = DockSettings.defaultTouchLongPressMs,
    this.touchLongPressAction = DockTouchLongPressAction.menuAndDrag,
    this.touchSwipeInwardAction = DockTouchSwipeAction.previews,
    this.touchEdgeSwipeThreshold = DockSettings.defaultTouchEdgeSwipeThreshold,
    this.touchHitSlop = DockSettings.defaultTouchHitSlop,
    this.onDragStart,
    this.onDragUpdate,
    this.onDragEnd,
    this.onDragCancel,
    this.onEditModeTap,
    super.key,
  });

  /// Icon identity.
  final String appId;

  /// Persistent launch identity from [LaunchableApplication.id].
  final String? launchId;

  final String name;
  final List<ApplicationWindow> windows;
  final bool pinned;

  /// True while another pinned icon is being dragged; hover previews stay shut.
  final bool dragging;

  final ShellServices services;
  final int monitorId;
  final Rect? monitorBounds;

  /// Which screen edge the dock is attached to.
  final DockPosition position;

  /// Painted edge length for the current magnification.
  final double size;

  /// Extra offset away from the screen edge for the magnified icon.
  final double lift;

  /// What a click on the front-most application does.
  final DockClickAction clickAction;

  /// What a wheel turn over this icon does.
  final DockScrollAction scrollAction;

  /// Workspace count and active workspace, resolved by the container so the
  /// wheel handler does not need to listen to a provider itself.
  final WorkspaceStatus workspaceStatus;

  /// The dock's single wheel gate. Shared by every icon and the capsule, so
  /// crossing icons mid-swipe cannot step twice.
  final DockScrollGate scrollGate;

  /// Inverts the wheel direction, and lets the last workspace wrap.
  final bool scrollReversed;
  final bool scrollWraps;

  /// The dock's motion policy; it decides how attention shows.
  final DockMotion motion;

  /// The launch feedback in effect, which with reduced motion is never the
  /// hop.
  final DockLaunchFeedback launchFeedback;
  final DockIndicatorStyle indicatorStyle;

  /// What colour the running marker takes.
  final DockMarkerColor markerColor;

  /// The measures of the look in force: the marker's, and how an icon
  /// answers a press.
  final DockMetrics metrics;

  /// From the icon's edge out to the middle of the running marker, which
  /// rests on the plate under the icon.
  final double markerOffset;

  /// The length of this item's cell along the row when it is longer than
  /// the icon, as a task button's is; null for a cell the size of the icon.
  final double? cellExtent;

  /// What a task button says beside its icon; null shows the icon alone.
  final String? title;
  final bool hoverPreviews;
  final DockPreviewStyle previewStyle;

  /// Focuses a previewed window when the pointer moves onto its row.
  final DockPreviewHover previewHover;

  /// How long the pointer rests on the icon before its previews open.
  final int previewDelayMs;
  final DockShape dockShape;

  /// Fades a pinned icon that has no window.
  final bool dimInactivePinned;

  /// Unread notifications for this application; zero hides the badge.
  final int badge;

  /// Progress the application publishes, from zero to one; null hides the bar.
  final double? progress;

  /// The application is asking for attention.
  final bool attention;

  /// Null while the application plays nothing, otherwise whether every stream
  /// of it is silent.
  final bool? audioMuted;

  final DockMiddleClickAction middleClickAction;

  /// Lists the desktop file's own actions in the menu.
  final bool showDesktopActions;

  /// A middle click on a window preview closes that window.
  final bool previewMiddleClose;

  /// A shortcut's request to act as if this icon had been clicked.
  final ValueListenable<({String key, int serial})?> activation;

  final DockIconMode iconMode;
  final double iconOpacity;

  /// Resolved tinted-mode colour.
  final Color tintColor;

  final VoidCallback onTogglePin;

  /// Closes every listed window through the compositor's close request. Denial
  /// has no app-level quit, so this is what "quit" means here: the application
  /// exits once its last window closes, unless it keeps running in the tray.
  final ValueChanged<List<int>> onCloseWindows;

  /// Which icon owns the preview overlay. The container keeps one owner at a
  /// time so a stack open on one icon closes as the pointer moves to another.
  final String? previewOwner;

  /// Asks the container to hand the overlay to [appId], or to no icon.
  final ValueChanged<String?> onPreviewOwnerChanged;

  /// Keeps the dock expanded while a menu or preview tray is open.
  final ValueChanged<bool> onOverlayChanged;

  final DockHoverAnimationStyle hoverAnimationStyle;
  final int previewMaxColumns;
  final bool previewShowCloseButton;
  final DockModifierClickAction shiftClickAction;
  final DockModifierClickAction ctrlClickAction;
  final DockModifierClickAction altClickAction;
  final DockHotkeyAction hotkeyAction;
  final bool distinctFocusedIndicator;
  final int previewHoverDelayMs;
  final double previewThumbSize;
  final DockIndicatorPosition indicatorPosition;
  final double indicatorSize;
  final DockAttentionStyle attentionStyle;
  final ValueChanged<int>? onAdjustVolume;
  final bool arranging;
  final int touchLongPressMs;
  final DockTouchLongPressAction touchLongPressAction;
  final DockTouchSwipeAction touchSwipeInwardAction;
  final double touchEdgeSwipeThreshold;
  final double touchHitSlop;
  final List<({int monitorId, String name})> outputs;
  final Map<int, int> workspaceByWindowId;
  final ValueChanged<int>? onActivateWindow;
  final void Function(int windowId, int workspaceId)? onMoveToWorkspace;
  final void Function(int windowId, int monitorId)? onMoveToOutput;
  final Future<void> Function()? onForceQuit;

  /// Pinned icons can be dragged along the dock to reorder, or away from the
  /// screen edge to remove them. Null on unpinned running entries. The
  /// callbacks carry the pointer's scene position: the shell's button pointer
  /// can start at the scene origin, so the dock tracks absolute positions
  /// instead of deltas.
  final ValueChanged<Offset>? onDragStart;
  final ValueChanged<Offset>? onDragUpdate;
  final VoidCallback? onDragEnd;

  /// Puts a picked-up icon back without dropping it anywhere: a finger that
  /// held the icon and let go where it was, or a touch the system took away.
  final VoidCallback? onDragCancel;

  /// When set (in Edit Mode), tapping or secondary-tapping opens the Dock
  /// slot config popover instead of launching/minimizing the application.
  final VoidCallback? onEditModeTap;

  @override
  State<DockItemWidget> createState() => _DockItemWidgetState();
}

class _DockItemWidgetState extends State<DockItemWidget>
    with TickerProviderStateMixin {
  final OverlayPortalController _portal = OverlayPortalController();
  final FocusNode _focus = FocusNode(debugLabel: 'Dock application');

  /// One ticker drives both the hop and its landing glide. The hop runs until
  /// a window appears (with a 500 ms floor and a 15 s ceiling); the glide then
  /// eases the icon back to the row instead of dropping it.
  late final Ticker _launchTicker;
  Duration _launchLastTick = Duration.zero;
  DateTime? _launchStartedAt;
  bool _launchHopping = false;
  double _launchPhase = 0;
  double _launchLift = 0;
  double _launchPulse = 1;
  double _landingProgress = 1;
  double _landingStartLift = 0;
  bool _launchFailed = false;

  /// The press under way, or null between presses and for any button but the
  /// primary one. A mouse picks the icon up by travelling; a finger or pen has
  /// to rest on it first, so a swipe across the dock leaves the row alone.
  DockPress? _press;
  DockPointerKind _pressKind = DockPointerKind.precise;

  /// The pointer that owns [_press], so a second finger cannot end it.
  int _pressPointer = -1;

  /// Touch and pen have no right button, so resting on the icon is their long
  /// press. It lifts the icon; letting go without moving opens the menu the
  /// secondary button opens. The flag keeps that release from also counting
  /// as a click.
  Timer? _longPressTimer;
  bool _longPressFired = false;
  bool _touchSwipeFired = false;
  bool _touchOpenedPreviews = false;

  /// Press feedback: a light wash that appears on press and fades out, as in
  /// the reference docks.
  Timer? _pressTimer;
  bool _pressed = false;

  Timer? _showPreviewTimer;
  Timer? _hidePreviewTimer;
  Offset? _hoverRestPoint;
  Timer? _emphasisTimer;
  Timer? _hoverSwitchTimer;
  VoidCallback? _emphasisRelease;
  int? _emphasisWindow;

  /// The window whose preview the pointer is on. It gets the accent ring,
  /// whether or not the previews switch focus.
  int? _hoverPreview;

  Offset? _downPosition;
  int _downButtons = 0;

  bool _menuOpen = false;
  bool _previewsOpen = false;

  /// The windows the panel was built from, in the order it showed them.
  ///
  /// The host reports windows by stacking order, so activating one reorders
  /// the list and swaps the rows under the pointer; the row that slid into
  /// place then activates too, and the panel oscillates. The order is taken
  /// once when the panel opens and kept until it closes.
  List<ApplicationWindow> _previewWindows = const [];
  bool _launching = false;
  String? _launchError;

  /// Hops the icon for as long as the application asks for attention.
  late final AnimationController _attention;

  /// Drives hover hop/pulse animations when [DockHoverAnimationStyle] is set.
  late final AnimationController _hoverAnim;
  bool _itemHovered = false;

  /// The desktop file's actions, read when the menu first opens.
  List<DesktopAction>? _desktopActions;

  /// Resolved `.desktop` file path for "Show in Files" & "Open at Login".
  String? _desktopFilePath;
  bool _desktopFileProbed = false;
  bool _autostartEnabled = false;

  /// Per-app recent documents parsed asynchronously from `recently-used.xbel`.
  List<DockRecentDocument> _recentDocs = const <DockRecentDocument>[];

  /// Keyboard focus state when navigated via Tab/arrow keys.
  bool _keyFocused = false;

  /// True when [_openMenu] programmatically requested focus solely to capture
  /// Escape, so pointer/touch right-click never paints a keyboard focus ring.
  bool _menuRequestedFocus = false;

  bool get _overlayOpen => _menuOpen || _previewsOpen;

  /// Unit vector pointing away from the screen edge the dock is attached to.
  Offset get _away => switch (widget.position) {
    DockPosition.bottom => const Offset(0, -1),
    DockPosition.top => const Offset(0, 1),
    DockPosition.left => const Offset(1, 0),
    DockPosition.right => const Offset(-1, 0),
  };

  @override
  void initState() {
    super.initState();
    _launchTicker = createTicker(_onLaunchTick);
    _attention = AnimationController(
      vsync: this,
      // The attention rhythm is a loop, so only the speed scales it: under
      // reduced motion the icon holds still and dims in the same rhythm.
      duration: KitMotion.now.scaled(DockMotion.attentionPeriod),
    );
    _hoverAnim = AnimationController(
      vsync: this,
      duration: KitMotion.now.scaled(
        widget.hoverAnimationStyle == DockHoverAnimationStyle.pulse
            ? const Duration(milliseconds: 850)
            : const Duration(milliseconds: 360),
      ),
    );
    if (widget.attention) unawaited(_attention.repeat());
    widget.activation.addListener(_onActivation);
    _debug = DockDebug.commands.listen(_onDebug);
  }

  StreamSubscription<List<String>>? _debug;

  void _onDebug(List<String> words) {
    if (!mounted) return;
    if (words.first == 'close') return _closeOverlay();
    if (words.length < 2 || !appIdentity(widget.appId).contains(words[1])) {
      return;
    }
    switch (words.first) {
      case 'preview':
        _showPreviews();
      case 'menu':
        _openMenu();
    }
  }

  void _onActivation() {
    final request = widget.activation.value;
    if (request == null || !mounted) return;
    final launch = widget.launchId;
    if (request.key != appIdentity(widget.appId) &&
        (launch == null || request.key != appIdentity(launch))) {
      return;
    }
    switch (DockClick.resolveHotkey(
      action: widget.hotkeyAction,
      hasWindows: widget.windows.isNotEmpty,
    )) {
      case DockClickKind.activate:
        _activate();
      case DockClickKind.previews:
        if (_previewsOpen) {
          _closeOverlay();
        } else {
          _showPreviewTimer?.cancel();
          _showPreviewTimer = null;
          _showPreviews();
        }
      case DockClickKind.minimize || DockClickKind.nothing:
        unawaited(_launch());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!ShellSurfacePresentation.visibleOf(context) && _portal.isShowing) {
      _hideImmediately();
    }
  }

  @override
  void didUpdateWidget(covariant DockItemWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activation != oldWidget.activation) {
      oldWidget.activation.removeListener(_onActivation);
      widget.activation.addListener(_onActivation);
    }
    if (widget.attention != oldWidget.attention) {
      if (widget.attention) {
        unawaited(_attention.repeat());
      } else {
        _attention
          ..stop()
          ..value = 0;
      }
    }
    if (widget.motion.pace.speed != oldWidget.motion.pace.speed ||
        widget.hoverAnimationStyle != oldWidget.hoverAnimationStyle) {
      // A loop keeps its rhythm; only a new speed changes its period.
      _attention.duration = KitMotion.now.scaled(DockMotion.attentionPeriod);
      _hoverAnim.duration = KitMotion.now.scaled(
        widget.hoverAnimationStyle == DockHoverAnimationStyle.pulse
            ? const Duration(milliseconds: 850)
            : const Duration(milliseconds: 360),
      );
      if (widget.hoverAnimationStyle != DockHoverAnimationStyle.hop &&
          widget.hoverAnimationStyle != DockHoverAnimationStyle.pulse) {
        _hoverAnim
          ..stop()
          ..value = 0;
      } else if (_itemHovered &&
          widget.hoverAnimationStyle == DockHoverAnimationStyle.pulse &&
          !_hoverAnim.isAnimating) {
        unawaited(_hoverAnim.repeat(reverse: true));
      }
    }
    if (widget.launchId != oldWidget.launchId ||
        widget.appId != oldWidget.appId) {
      _desktopActions = null;
      _recentDocs = const <DockRecentDocument>[];
    }
    if (widget.windows.isEmpty &&
        oldWidget.windows.isNotEmpty &&
        _overlayOpen) {
      _closeOverlay();
    }
    final ids = widget.windows.map((window) => window.id).toSet();
    if (_emphasisWindow != null && !ids.contains(_emphasisWindow)) {
      _clearEmphasis();
    }
    // Only the stack style hands its overlay to a neighbouring icon; the cards
    // style keeps the owner null, so comparing against it unconditionally
    // closed every cards preview on the rebuild its own open had just asked
    // for.
    if (widget.previewStyle == DockPreviewStyle.stack &&
        _previewsOpen &&
        widget.previewOwner != widget.appId) {
      // Give the counted hold back, or the dock stays held for good.
      _previewsOpen = false;
      _previewWindows = const [];
      _previewHoverDepth = 0;
      _clearEmphasis();
      _portal.hide();
      widget.onOverlayChanged(false);
    }
  }

  @override
  void dispose() {
    _showPreviewTimer?.cancel();
    _hidePreviewTimer?.cancel();
    _longPressTimer?.cancel();
    _pressTimer?.cancel();
    _hoverSwitchTimer?.cancel();
    _clearEmphasis();
    widget.activation.removeListener(_onActivation);
    unawaited(_debug?.cancel());
    _attention.dispose();
    _hoverAnim.dispose();
    // Give the counted hold back, or the dock never retracts again.
    if (_overlayOpen) widget.onOverlayChanged(false);
    _focus.dispose();
    _launchTicker.dispose();
    super.dispose();
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final action = widget.scrollAction;
    if (action == DockScrollAction.nothing) return;
    if (action == DockScrollAction.cycleWindows && widget.windows.isEmpty) {
      return;
    }
    if (action == DockScrollAction.switchWorkspace &&
        widget.workspaceStatus.count <= 1) {
      return;
    }
    if (action == DockScrollAction.volume && widget.onAdjustVolume == null) {
      return;
    }
    final step = widget.scrollGate.feed(
      event.scrollDelta.dy,
      event.timeStamp.inMilliseconds,
    );
    if (step == null) return;
    final direction = widget.scrollReversed ? -step : step;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      switch (action) {
        case DockScrollAction.nothing:
          return;
        case DockScrollAction.cycleWindows:
          final windows = _cycleWindows;
          final next = DockClick.scrollIndex(
            count: windows.length,
            activeIndex: DockClick.activeIndex(
              windows.map((window) => window.active),
            ),
            down: direction > 0,
          );
          if (next != null) _requestActivateWindow(windows[next].id);
        case DockScrollAction.switchWorkspace:
          final status = widget.workspaceStatus;
          final target = nextWorkspace(
            count: status.count,
            active: status.active,
            step: direction,
            wrap: widget.scrollWraps,
          );
          if (target == null) return;
          widget.services.switchWorkspace(
            monitorId: widget.monitorId,
            workspaceId: target,
          );
        case DockScrollAction.volume:
          widget.onAdjustVolume?.call(direction);
      }
    });
  }

  bool get _isTaskbar {
    final arch = KitStyle.of(context).archetype;
    return widget.dockShape == DockShape.bar ||
        arch == KitShellArchetype.windows ||
        arch == KitShellArchetype.plasma;
  }

  /// Taskbar styles and stacked previews open on any running app (`>= 1`
  /// window); standard floating cards open when an app has `>= 2` windows.
  bool get _wantsPreviews =>
      widget.hoverPreviews &&
      ((_isTaskbar || widget.previewStyle == DockPreviewStyle.stack)
          ? widget.windows.isNotEmpty
          : widget.windows.length > 1);

  void _enter() {
    _hidePreviewTimer?.cancel();
    _hidePreviewTimer = null;
    _hoverRestPoint = null;
    if (!_itemHovered && !widget.dragging) {
      _itemHovered = true;
      switch (widget.hoverAnimationStyle) {
        case DockHoverAnimationStyle.hop:
          if (!widget.motion.reduced) {
            unawaited(_hoverAnim.forward(from: 0));
          }
        case DockHoverAnimationStyle.pulse:
          unawaited(_hoverAnim.repeat(reverse: true));
        case DockHoverAnimationStyle.magnify || DockHoverAnimationStyle.none:
          break;
      }
    }
    if (widget.dragging || _menuOpen || !_wantsPreviews) return;
    // Every icon waits out its own dwell; a neighbour that opened at once
    // flashed a panel for each icon the pointer crossed.
    if (_showPreviewTimer == null) _armPreviewTimer();
  }

  void _armPreviewTimer() {
    _showPreviewTimer?.cancel();
    _showPreviewTimer = Timer(Duration(milliseconds: widget.previewDelayMs), () {
      _showPreviewTimer = null;
      if (mounted && _wantsPreviews) _showPreviews();
    });
  }

  /// Restarts the dwell while the pointer is still travelling, so the clock
  /// measures rest instead of approach.
  void _restartPreviewOnMove(PointerHoverEvent event) {
    if (_showPreviewTimer == null || _previewsOpen) return;
    final last = _hoverRestPoint;
    _hoverRestPoint = event.position;
    if (last == null) return;
    if ((event.position - last).distance < _hoverRestExtent) return;
    _armPreviewTimer();
  }

  /// Regions holding the pointer: icon, gap, panel. A counter because a
  /// hand-over sends the exit before the enter.
  int _previewHoverDepth = 0;
  bool get _previewsHovered => _previewHoverDepth > 0;

  void _leave() {
    _showPreviewTimer?.cancel();
    _showPreviewTimer = null;
    if (_itemHovered) {
      _itemHovered = false;
      if (widget.hoverAnimationStyle == DockHoverAnimationStyle.pulse) {
        _hoverAnim
          ..stop()
          ..value = 0;
      }
    }
    if (!_previewsOpen) return;
    _scheduleHide();
  }

  /// Closes the panel shortly after the pointer leaves it, so the next icon's
  /// panel has to wait out its own dwell. Handing the open panel over instead
  /// left it on screen through that dwell and the swap read as no delay.
  void _scheduleHide() {
    _hidePreviewTimer?.cancel();
    _hidePreviewTimer = Timer(const Duration(milliseconds: 120), () {
      _hidePreviewTimer = null;
      if (!mounted || !_previewsOpen) return;
      if (_previewsHovered) return;
      _closeOverlay();
    });
  }

  void _setPreviewsHovered(bool inside) {
    final was = _previewsHovered;
    _previewHoverDepth = math.max(0, _previewHoverDepth + (inside ? 1 : -1));
    if (_previewsHovered) {
      _hidePreviewTimer?.cancel();
      _hidePreviewTimer = null;
    } else if (was) {
      _leave();
    }
  }

  void _showPreviews({bool fromTouch = false}) {
    if (_previewsOpen || widget.windows.isEmpty) return;
    setState(() {
      _previewsOpen = true;
      _menuOpen = false;
      _touchOpenedPreviews = fromTouch;
      _previewWindows = widget.windows;
    });
    if (!_portal.isShowing) _portal.show();
    if (widget.previewStyle == DockPreviewStyle.stack) {
      widget.onPreviewOwnerChanged(widget.appId);
    }
    widget.onOverlayChanged(true);
  }

  void _openMenu() {
    _showPreviewTimer?.cancel();
    _showPreviewTimer = null;
    _hidePreviewTimer?.cancel();
    _clearEmphasis();
    if (!_focus.hasFocus) {
      _menuRequestedFocus = true;
    }
    setState(() {
      _menuOpen = true;
      _previewsOpen = false;
      _keyFocused = false;
    });
    if (!_portal.isShowing) _portal.show();
    _focus.requestFocus();
    widget.onOverlayChanged(true);
    if (widget.showDesktopActions && _desktopActions == null) {
      unawaited(_loadDesktopActions());
    }
    if (!_desktopFileProbed) {
      unawaited(_loadDesktopFilePath());
    }
    unawaited(_loadRecentDocs());
  }

  Future<void> _loadDesktopFilePath() async {
    _desktopFileProbed = true;
    final path = await DesktopActions.findFilePath([
      ?widget.launchId,
      widget.appId,
    ]);
    if (!mounted || path == null) return;
    final autostart = await DesktopActions.isAutostartEnabled(path);
    if (!mounted) return;
    setState(() {
      _desktopFilePath = path;
      _autostartEnabled = autostart;
    });
  }

  Future<void> _toggleAutostart() async {
    final path = _desktopFilePath;
    if (path == null) return;
    final next = !_autostartEnabled;
    final ok = await DesktopActions.setAutostartEnabled(path, enabled: next);
    if (ok && mounted) {
      setState(() => _autostartEnabled = next);
    }
  }

  Future<void> _loadRecentDocs() async {
    final docs = await DockRecentDocs.loadForApp(
      appId: widget.appId,
      name: widget.name,
    );
    if (!mounted) return;
    if (docs.length != _recentDocs.length ||
        (docs.isNotEmpty &&
            (_recentDocs.isEmpty || docs.first.path != _recentDocs.first.path))) {
      setState(() => _recentDocs = docs);
    }
  }

  Future<void> _loadDesktopActions() async {
    final locale = Localizations.localeOf(context);
    final country = locale.countryCode;
    final actions = await DesktopActions.load(
      [?widget.launchId, widget.appId],
      locale: country == null || country.isEmpty
          ? locale.languageCode
          : '${locale.languageCode}_$country',
    );
    if (!mounted) return;
    setState(() => _desktopActions = actions);
  }

  void _closeOverlay() {
    _hidePreviewTimer?.cancel();
    _previewHoverDepth = 0;
    _previewWindows = const [];
    _clearEmphasis();
    if (!_overlayOpen) return;
    final gaveUpPreviews = _previewsOpen;
    setState(() {
      _menuOpen = false;
      _previewsOpen = false;
      _touchOpenedPreviews = false;
    });
    if (_menuRequestedFocus) {
      _menuRequestedFocus = false;
      if (_focus.hasFocus) _focus.unfocus();
    }
    _portal.hide();
    widget.onOverlayChanged(false);
    if (gaveUpPreviews && widget.previewOwner == widget.appId) {
      widget.onPreviewOwnerChanged(null);
    }
  }

  void _hideImmediately() {
    _showPreviewTimer?.cancel();
    _hidePreviewTimer?.cancel();
    _previewHoverDepth = 0;
    _previewWindows = const [];
    _clearEmphasis();
    if (!_overlayOpen) return;
    final gaveUpPreviews = _previewsOpen;
    _menuOpen = false;
    _previewsOpen = false;
    _portal.hide();
    widget.onOverlayChanged(false);
    if (gaveUpPreviews && widget.previewOwner == widget.appId) {
      widget.onPreviewOwnerChanged(null);
    }
  }

  /// A mouse and a trackpad steer a cursor. Everything else lands on the
  /// icon directly, and may only be passing over it.
  static DockPointerKind _pointerKind(PointerDeviceKind kind) => switch (kind) {
    PointerDeviceKind.mouse ||
    PointerDeviceKind.trackpad => DockPointerKind.precise,
    _ => DockPointerKind.touch,
  };

  void _pointerDown(PointerDownEvent event) {
    // A second finger must not take over an icon another one already holds.
    if (_press == DockPress.lifted || _press == DockPress.dragging) return;
    // The pan's start position is unreliable in this shell (the button
    // pointer begins at the scene origin), but the down event carries the
    // real grab point.
    _downPosition = event.position;
    _downButtons = event.buttons;
    _longPressTimer?.cancel();
    _longPressTimer = null;
    _longPressFired = false;
    _touchSwipeFired = false;
    _press = null;
    if (event.buttons != kPrimaryButton) return;
    _pressDown();
    _press = DockPress.down;
    _pressKind = _pointerKind(event.kind);
    _pressPointer = event.pointer;
    if (_pressKind == DockPointerKind.touch) {
      if (widget.arranging && widget.onDragStart != null && !widget.dragging) {
        _press = DockPress.lifted;
        widget.onDragStart!(event.position);
      } else {
        _longPressTimer = Timer(
          Duration(milliseconds: widget.touchLongPressMs),
          _pointerRested,
        );
      }
    }
  }

  /// The finger or pen has stayed on the icon for the long-press time.
  void _pointerRested() {
    _longPressTimer = null;
    final press = _press;
    final origin = _downPosition;
    if (!mounted || press == null || origin == null) return;
    if (DockDrag.pressRested(press, _pressKind) != DockPress.lifted) return;
    // Whatever the release does now, it is not a click.
    _longPressFired = true;
    switch (widget.touchLongPressAction) {
      case DockTouchLongPressAction.menuOnly:
        _press = null;
        _openMenu();
        return;
      case DockTouchLongPressAction.previews:
        _press = null;
        if (widget.windows.isNotEmpty) {
          _showPreviews(fromTouch: true);
        } else {
          _openMenu();
        }
        return;
      case DockTouchLongPressAction.dragOnly:
      case DockTouchLongPressAction.menuAndDrag:
        break;
    }
    final start = widget.onDragStart;
    if (start == null) {
      if (widget.touchLongPressAction == DockTouchLongPressAction.dragOnly) {
        _press = null;
        return;
      }
      // Locked items cannot be picked up, so there is nothing to tell apart
      // and the menu opens under the finger, as it does without the lock.
      _press = null;
      _openMenu();
      return;
    }
    if (widget.dragging) {
      // Another icon is already in the air; this hold must not steer it.
      _press = null;
      return;
    }
    _press = DockPress.lifted;
    // The container draws the icon raised off the row, exactly as it does for
    // a drag. That lift is the cue that the hold has armed.
    start(origin);
  }

  void _pointerMove(PointerMoveEvent event) {
    final press = _press;
    final origin = _downPosition;
    // A mouse is followed by the pan recogniser below.
    if (press == null ||
        origin == null ||
        _pressKind != DockPointerKind.touch ||
        event.pointer != _pressPointer) {
      return;
    }
    final delta = event.position - origin;
    if (!_touchSwipeFired &&
        !widget.arranging &&
        (press == DockPress.down || press == DockPress.swipe) &&
        widget.touchSwipeInwardAction != DockTouchSwipeAction.none &&
        DockTouchMath.isInwardIconSwipe(
          widget.position,
          dx: delta.dx,
          dy: delta.dy,
          threshold: widget.touchEdgeSwipeThreshold,
        )) {
      _touchSwipeFired = true;
      _longPressFired = true;
      _longPressTimer?.cancel();
      _longPressTimer = null;
      _press = DockPress.swipe;
      switch (widget.touchSwipeInwardAction) {
        case DockTouchSwipeAction.previews:
          if (widget.windows.isNotEmpty) {
            _showPreviews(fromTouch: true);
          } else {
            unawaited(_launch());
          }
        case DockTouchSwipeAction.newWindow:
          unawaited(_launch());
        case DockTouchSwipeAction.menu:
          _openMenu();
        case DockTouchSwipeAction.none:
          break;
      }
      return;
    }
    final next = DockDrag.leftRest(delta.distance)
        ? DockDrag.pressTravelled(press, _pressKind)
        : press;
    _press = next;
    switch (next) {
      case DockPress.swipe:
        _longPressTimer?.cancel();
        _longPressTimer = null;
      case DockPress.lifted || DockPress.dragging:
        // Fed from the raw pointer: the pan recogniser waits out its own,
        // wider touch slop, which would hold the lifted icon still and then
        // make it jump.
        widget.onDragUpdate?.call(event.position);
      case DockPress.down:
        break;
    }
  }

  void _pointerUp(PointerEvent event, {required bool cancelled}) {
    final press = _press;
    if (press != null &&
        _pressKind == DockPointerKind.touch &&
        event.pointer != _pressPointer) {
      return;
    }
    _pressUp();
    _longPressTimer?.cancel();
    _longPressTimer = null;
    _press = null;
    _downPosition = null;
    _downButtons = 0;
    // A mouse drag is ended by the pan recogniser below.
    if (press == null || _pressKind != DockPointerKind.touch) return;
    final end = DockDrag.pressReleased(press);
    if (end == DockPressEnd.none) return;
    if (cancelled) {
      // A touch the system took away decided nothing, so nothing is dropped.
      widget.onDragCancel?.call();
      return;
    }
    switch (end) {
      case DockPressEnd.menu:
        widget.onDragCancel?.call();
        if (widget.touchLongPressAction != DockTouchLongPressAction.dragOnly) {
          _openMenu();
        }
      case DockPressEnd.drop:
        widget.onDragEnd?.call();
      case DockPressEnd.none:
        break;
    }
  }

  void _pressDown() {
    _pressTimer?.cancel();
    if (!_pressed) setState(() => _pressed = true);
  }

  void _pressUp() {
    if (!_pressed) return;
    _pressTimer?.cancel();
    _pressTimer = Timer(const Duration(milliseconds: 45), () {
      if (mounted && _pressed) setState(() => _pressed = false);
    });
  }

  /// The application's windows in the order a click or a wheel turn steps
  /// through them, which must not change as windows come to the front.
  List<ApplicationWindow> get _cycleWindows =>
      DockClick.stable(widget.windows, (window) => window.id);

  void _handlePrimaryTap() {
    final keyboard = HardwareKeyboard.instance;
    final modifier = DockClick.resolveModifier(
      shift: keyboard.isShiftPressed,
      ctrl: keyboard.isControlPressed,
      alt: keyboard.isAltPressed,
      shiftAction: widget.shiftClickAction,
      ctrlAction: widget.ctrlClickAction,
      altAction: widget.altClickAction,
      hasWindows: widget.windows.isNotEmpty,
    );
    switch (modifier) {
      case DockModifierResult.normal:
        _activate();
      case DockModifierResult.newWindow:
        unawaited(_launch());
      case DockModifierResult.minimize:
        final windows = widget.windows;
        if (windows.isEmpty) return;
        final activeIndex = DockClick.activeIndex(
          windows.map((window) => window.active),
        );
        final target = windows[activeIndex < 0 ? 0 : activeIndex];
        widget.services.minimizeWindow(target.id);
        _closeOverlay();
      case DockModifierResult.cycle:
        if (widget.windows.isNotEmpty) _runClickAction(DockClickAction.cycle);
      case DockModifierResult.raise:
        if (widget.windows.isNotEmpty) _runClickAction(DockClickAction.raise);
      case DockModifierResult.close:
        final windows = widget.windows;
        if (windows.isEmpty) return;
        final activeIndex = DockClick.activeIndex(
          windows.map((window) => window.active),
        );
        final target = windows[activeIndex < 0 ? 0 : activeIndex];
        _closeOverlay();
        widget.onCloseWindows([target.id]);
      case DockModifierResult.previews:
        if (_previewsOpen) {
          _closeOverlay();
        } else {
          _showPreviewTimer?.cancel();
          _showPreviewTimer = null;
          _showPreviews();
        }
      case DockModifierResult.nothing:
        break;
    }
  }

  /// Clicking an application follows macOS: a stopped application starts, a
  /// front-most one minimizes or cycles to its next window, and one in the
  /// background comes forward.
  void _activate() {
    if (_menuOpen) {
      _closeOverlay();
      return;
    }
    if (widget.windows.isEmpty) {
      _launch();
      return;
    }
    final clickAction =
        _isTaskbar &&
            widget.windows.length > 1 &&
            widget.clickAction == DockClickAction.minimize
        ? DockClickAction.previews
        : widget.clickAction;
    _runClickAction(clickAction);
  }

  void _runClickAction(DockClickAction clickAction) {
    final windows = _cycleWindows;
    if (windows.isEmpty) return;
    final activeIndex = DockClick.activeIndex(
      windows.map((window) => window.active),
    );
    final click = DockClick.resolve(
      action: clickAction,
      count: windows.length,
      activeIndex: activeIndex,
      minimized: windows.map((window) => window.minimized),
    );
    switch (click.kind) {
      case DockClickKind.previews:
        if (_previewsOpen) {
          _closeOverlay();
        } else {
          _showPreviewTimer?.cancel();
          _showPreviewTimer = null;
          _showPreviews();
        }
        return;
      case DockClickKind.activate:
        _requestActivateWindow(windows[click.index].id);
      case DockClickKind.minimize:
        widget.services.minimizeWindow(windows[click.index].id);
      case DockClickKind.nothing:
        break;
    }
    _closeOverlay();
  }

  /// The middle button. With no window open every choice but "nothing" starts
  /// the application, since there is nothing to close or minimize.
  void _middleClick() {
    final action = widget.middleClickAction;
    if (action == DockMiddleClickAction.nothing) return;
    final windows = widget.windows;
    if (windows.isEmpty) {
      _activate();
      return;
    }
    final activeIndex = DockClick.activeIndex(
      windows.map((window) => window.active),
    );
    final target = windows[activeIndex < 0 ? 0 : activeIndex];
    switch (action) {
      case DockMiddleClickAction.newWindow:
        _launch();
      case DockMiddleClickAction.close:
        _closeOverlay();
        widget.onCloseWindows([target.id]);
      case DockMiddleClickAction.minimize:
        widget.services.minimizeWindow(target.id);
        _closeOverlay();
      case DockMiddleClickAction.nothing:
        break;
    }
  }

  Future<void> _launch() async {
    if (_launching) return;
    final chinese = Localizations.localeOf(context).languageCode == 'zh';
    final launchId = widget.launchId;
    if (launchId == null) {
      _launchError = chinese
          ? '这个窗口没有可用的启动项'
          : 'This window has no launch entry';
      _openMenu();
      return;
    }
    setState(() {
      _launching = true;
      _launchFailed = false;
      _launchError = null;
    });
    if (widget.launchFeedback != DockLaunchFeedback.none) {
      _startLaunchFeedback();
    }
    var launched = false;
    try {
      launched = await widget.services.launchApplication(
        launchId,
        monitorId: widget.monitorId,
      );
    } on Object {
      launched = false;
    }
    if (!mounted) return;
    setState(() {
      _launching = false;
      _launchFailed = !launched;
      if (!launched) {
        _launchError = chinese ? '无法启动应用' : 'Could not launch the application';
      }
    });
    if (!launched) _openMenu();
  }

  void _startLaunchFeedback() {
    _launchStartedAt = DateTime.now();
    _launchHopping = true;
    _launchPhase = 0;
    _launchLift = 0;
    _launchPulse = 1;
    _landingProgress = 1;
    _landingStartLift = 0;
    _launchLastTick = Duration.zero;
    if (!_launchTicker.isActive) _launchTicker.start();
  }

  /// Each frame asks the release rule whether the feedback may end. A window
  /// appearing ends it after the 500 ms floor; a failed launch ends it at once;
  /// a launch that never opens a window stops at the timeout.
  void _onLaunchTick(Duration elapsed) {
    if (_launchLastTick == Duration.zero) {
      _launchLastTick = elapsed;
      return;
    }
    final dt = (elapsed - _launchLastTick).inMicroseconds / 1000000.0;
    _launchLastTick = elapsed;
    // The hop's own clock runs at the shell's speed; the release rule keeps
    // its wall-clock floor, so a window appearing ends the feedback when it
    // appears at any speed.
    final hopDt = dt * KitMotion.speed;

    if (_launchHopping) {
      final started = _launchStartedAt ?? DateTime.now();
      final sinceStart = DateTime.now().difference(started);
      final done = DockLaunch.release(
        elapsed: sinceStart,
        windowReady: widget.windows.isNotEmpty,
        failed: _launchFailed,
      );
      if (!done) {
        if (widget.launchFeedback == DockLaunchFeedback.pulse) {
          // The feedback can turn from a hop into a pulse while it runs (the
          // reduced-motion setting does that), and a pulse stays on the row.
          _launchLift = 0;
          _launchPulse = DockLaunch.pulseOpacity(
            sinceStart.inMilliseconds / 1000.0,
          );
          setState(() {});
          return;
        }
        _launchPhase = DockLaunch.advancePhase(_launchPhase, hopDt);
        _launchLift = DockLaunch.hopLift(_launchPhase, widget.size);
        setState(() {});
        return;
      }
      _launchHopping = false;
      _launchPulse = 1;
      if (widget.launchFeedback == DockLaunchFeedback.pulse) {
        _launchLift = 0;
        _launchStartedAt = null;
        _launchTicker.stop();
        _launchLastTick = Duration.zero;
        setState(() {});
        return;
      }
      _landingStartLift = _launchLift;
      _landingProgress = 0;
    }

    if (_landingProgress < 1) {
      _landingProgress = DockLaunch.advanceLanding(_landingProgress, hopDt);
      _launchLift = DockLaunch.landingLift(_landingStartLift, _landingProgress);
      setState(() {});
      return;
    }

    _launchLift = 0;
    _launchPulse = 1;
    _launchStartedAt = null;
    _launchTicker.stop();
    _launchLastTick = Duration.zero;
    setState(() {});
  }

  void _minimizeAll() {
    for (final window in widget.windows) {
      widget.services.minimizeWindow(window.id);
    }
    _closeOverlay();
  }

  void _showAllWindows() {
    for (final window in widget.windows) {
      _requestActivateWindow(window.id);
    }
    _closeOverlay();
  }

  void _requestActivateWindow(int id) {
    final handler = widget.onActivateWindow;
    if (handler != null) {
      handler(id);
    } else {
      widget.services.activateWindow(id);
    }
  }

  int? _offWorkspaceOf(ApplicationWindow window) {
    if (widget.workspaceStatus.count <= 1) return null;
    final ws = widget.workspaceByWindowId[window.id];
    if (ws == null || ws <= 0 || ws == widget.workspaceStatus.active) {
      return null;
    }
    return ws;
  }

  void _activateWindow(int id) {
    _requestActivateWindow(id);
    _closeOverlay();
  }

  /// The pointer reaching a window's preview, in either preview style.
  ///
  /// The accent ring marks the preview under the pointer and always shows: it
  /// says where the pointer is, which is useful whether or not the window
  /// takes focus.
  ///
  /// [DockSettings.previewHover] decides the rest. Highlighting fades the
  /// other windows and leaves focus and stacking alone, so moving away puts
  /// everything back; focusing switches for good.
  void _previewHover(int id, {required bool inside}) {
    _hoverSwitchTimer?.cancel();
    _hoverSwitchTimer = null;
    if (inside) {
      if (_hoverPreview != id) setState(() => _hoverPreview = id);
      if (widget.previewHover == DockPreviewHover.nothing) return;
      if (widget.previewHover == DockPreviewHover.highlight) {
        _emphasisEnter(id);
        return;
      }
      // Windows and macOS never raise a window just because the pointer
      // crossed its thumbnail; a pointer sweeping the panel would otherwise
      // raise every window it passed. The ring follows at once, the switch
      // waits for the pointer to settle.
      _hoverSwitchTimer = Timer(
        Duration(milliseconds: widget.previewHoverDelayMs),
        () {
          _hoverSwitchTimer = null;
          if (!mounted || !_previewsOpen || _hoverPreview != id) return;
          _emphasisEnter(id);
          _requestActivateWindow(id);
        },
      );
      return;
    }
    if (_hoverPreview == id) setState(() => _hoverPreview = null);
    _emphasisLeave(id);
  }

  void _emphasisEnter(int id) {
    final ws = widget.workspaceByWindowId[id];
    if (ws != null &&
        ws > 0 &&
        widget.workspaceStatus.active > 0 &&
        ws != widget.workspaceStatus.active) {
      return;
    }
    if (_emphasisWindow == id) return;
    _clearEmphasis();
    _emphasisWindow = id;
    _emphasisTimer = Timer(
      Duration(milliseconds: widget.previewHoverDelayMs),
      () {
        if (!mounted || _emphasisWindow != id) return;
        _emphasisRelease = widget.services.emphasizeWindow(
          id,
          monitorId: widget.monitorId,
        );
      },
    );
  }

  void _emphasisLeave(int id) {
    if (_emphasisWindow == id) _clearEmphasis();
  }

  void _clearEmphasis() {
    _hoverSwitchTimer?.cancel();
    _hoverSwitchTimer = null;
    _emphasisTimer?.cancel();
    _emphasisTimer = null;
    _emphasisWindow = null;
    _hoverPreview = null;
    final release = _emphasisRelease;
    _emphasisRelease = null;
    release?.call();
  }

  /// The running marker, resting on the plate under the icon. Dots count
  /// windows, up to three, as macOS does; a line is one bar the width of the
  /// icon, as GNOME and Plasma draw it; a pill is one short capsule. The
  /// marker of the application in front is longer where the look says so.
  Widget _buildIndicator({
    required Color color,
    required int count,
    required DockIndicatorStyle style,
    required bool front,
  }) {
    final metrics = widget.metrics;
    final bar =
        style == DockIndicatorStyle.line ||
        style == DockIndicatorStyle.segments;
    // A bar as thick as a dot would be a slab.
    final baseThickness = bar
        ? math.min(metrics.markerSize, 3.0)
        : metrics.markerSize;
    final thickness = baseThickness * widget.indicatorSize;
    // How far past the icon's edge the marker's far side lies.
    final reach = widget.markerOffset + thickness / 2;
    final horizontal = !widget.position.isVertical;
    final square = KitStyle.of(context).square;
    Widget along(Widget child, {double inset = 0}) {
      if (widget.indicatorPosition == DockIndicatorPosition.underIcon) {
        return switch (widget.position) {
          DockPosition.bottom => Positioned(
            left: inset,
            right: inset,
            bottom: 1,
            height: thickness,
            child: child,
          ),
          DockPosition.top => Positioned(
            left: inset,
            right: inset,
            top: 1,
            height: thickness,
            child: child,
          ),
          DockPosition.left => Positioned(
            top: inset,
            bottom: inset,
            left: 1,
            width: thickness,
            child: child,
          ),
          DockPosition.right => Positioned(
            top: inset,
            bottom: inset,
            right: 1,
            width: thickness,
            child: child,
          ),
        };
      }
      final opposite =
          widget.indicatorPosition == DockIndicatorPosition.opposite;
      return switch (widget.position) {
        DockPosition.bottom => Positioned(
          left: inset,
          right: inset,
          top: opposite ? -reach : null,
          bottom: opposite ? null : -reach,
          height: thickness,
          child: child,
        ),
        DockPosition.top => Positioned(
          left: inset,
          right: inset,
          bottom: opposite ? -reach : null,
          top: opposite ? null : -reach,
          height: thickness,
          child: child,
        ),
        DockPosition.left => Positioned(
          top: inset,
          bottom: inset,
          right: opposite ? -reach : null,
          left: opposite ? null : -reach,
          width: thickness,
          child: child,
        ),
        DockPosition.right => Positioned(
          top: inset,
          bottom: inset,
          left: opposite ? -reach : null,
          right: opposite ? null : -reach,
          width: thickness,
          child: child,
        ),
      };
    }
    if (bar) {
      final pieces = style == DockIndicatorStyle.segments
          ? math.min(4, math.max(1, count))
          : 1;
      final piece = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(square ? 0 : thickness / 2),
          color: color,
        ),
      );
      // One piece per window, as Windows' taskbar splits its underline.
      final bar = pieces == 1
          ? piece
          : Flex(
              direction: horizontal ? Axis.horizontal : Axis.vertical,
              children: [
                for (var i = 0; i < pieces; i++) ...[
                  if (i > 0) SizedBox.square(dimension: thickness),
                  Expanded(child: piece),
                ],
              ],
            );
      // A task button's bar runs under the whole button.
      return along(bar, inset: widget.title == null ? widget.size * 0.22 : 8);
    }
    final dashes = style == DockIndicatorStyle.dashes;
    final pill = style == DockIndicatorStyle.pill;
    final dotCount = pill ? 1 : math.min(dashes ? 4 : 3, math.max(1, count));
    final stretch = front && dotCount == 1 ? metrics.markerFrontStretch : 1.0;
    final length =
        (dashes
            ? thickness * 2.2
            : pill
            ? metrics.markerLength * widget.indicatorSize
            : thickness) *
        stretch;
    final spacing = thickness * 0.45;
    return along(
      Center(
        child: Flex(
          direction: horizontal ? Axis.horizontal : Axis.vertical,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < dotCount; i++) ...[
              if (i > 0) SizedBox.square(dimension: spacing),
              _Dot(
                width: horizontal ? length : thickness,
                height: horizontal ? thickness : length,
                color: color,
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final colors = theme.colors;
    final running = widget.windows.isNotEmpty;
    final inactivePin = widget.dimInactivePinned && widget.pinned && !running;
    final active = widget.windows.any((window) => window.active);
    final focusedIndicator = active && widget.distinctFocusedIndicator;
    final size = widget.size;
    final dark = theme.brightness == Brightness.dark;
    final liquid = KitStyle.of(context).liquid;
    final title = widget.title;
    final attentionPresentation = DockAttentionBridge.resolvePresentation(
      attention: widget.attention,
      isTaskbarBar: widget.dockShape == DockShape.bar,
      preferredStyle: widget.attentionStyle,
    );
    final taskbarAmber =
        attentionPresentation == DockAttentionPresentation.taskbarAmber;
    final indicator =
        (running || taskbarAmber) &&
            widget.indicatorStyle != DockIndicatorStyle.none
        ? _buildIndicator(
            color: taskbarAmber
                ? const Color(DockAttentionBridge.taskbarAmberPillArgb)
                : switch (widget.markerColor) {
                    DockMarkerColor.auto =>
                      focusedIndicator
                          ? theme.kitAccent
                          : colors.textPrimary.withValues(
                              alpha: widget.metrics.markerAlphaFor(dark: dark),
                            ),
                    DockMarkerColor.accent => theme.kitAccent,
                    DockMarkerColor.ink => colors.textPrimary.withValues(
                      alpha: widget.metrics.markerAlphaFor(
                        dark: dark,
                        front: focusedIndicator,
                      ),
                    ),
                  },
            count: math.max(1, widget.windows.length),
            style: widget.indicatorStyle,
            front: focusedIndicator || taskbarAmber,
          )
        : null;

    final offset =
        _away *
        -(DockLaunch.iconOffset(
          hoverLift: widget.lift,
          launchLift: _launchLift,
        ));

    final progress = widget.progress;
    final muted = widget.audioMuted;

    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _portal,
      overlayChildBuilder: (context, layout) => _menuOpen
          ? _buildMenu(context, layout)
          : _previewsOpen
          ? _buildPreviews(context, layout)
          : const SizedBox.shrink(),
      child: MouseRegion(
        onEnter: (_) {
          _setPreviewsHovered(true);
          _enter();
        },
        onExit: (_) => _setPreviewsHovered(false),
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.contextMenu): _openMenu,
            const SingleActivator(LogicalKeyboardKey.f10, shift: true):
                _openMenu,
            const SingleActivator(LogicalKeyboardKey.escape): _closeOverlay,
          },
          child: Focus(
            focusNode: _focus,
            onFocusChange: (focused) {
              if (!focused) {
                _menuRequestedFocus = false;
              }
              final showRing =
                  focused &&
                  !_menuOpen &&
                  !_menuRequestedFocus &&
                  FocusManager.instance.highlightMode ==
                      FocusHighlightMode.traditional;
              if (_keyFocused != showRing) {
                setState(() => _keyFocused = showRing);
              }
            },
            onKeyEvent: (node, event) {
              if (event is! KeyDownEvent) return KeyEventResult.ignored;
              final key = event.logicalKey;
              if (key == LogicalKeyboardKey.enter ||
                  key == LogicalKeyboardKey.numpadEnter ||
                  key == LogicalKeyboardKey.space) {
                _activate();
                return KeyEventResult.handled;
              }
              if (key == LogicalKeyboardKey.contextMenu) {
                _menuOpen ? _closeOverlay() : _openMenu();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: Semantics(
              label: widget.name,
              value: '${widget.windows.length}',
              selected: active,
              button: true,
              child: Listener(
                onPointerSignal: _onPointerSignal,
                onPointerHover: _restartPreviewOnMove,
                onPointerDown: _pointerDown,
                onPointerMove: _pointerMove,
                onPointerUp: (event) => _pointerUp(event, cancelled: false),
                onPointerCancel: (event) => _pointerUp(event, cancelled: true),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (widget.onEditModeTap != null) {
                      widget.onEditModeTap!();
                      return;
                    }
                    if (_longPressFired) {
                      _longPressFired = false;
                      return;
                    }
                    _handlePrimaryTap();
                  },
                  onSecondaryTapDown: (_) {
                    if (widget.onEditModeTap != null) {
                      widget.onEditModeTap!();
                      return;
                    }
                    if (!_menuOpen) _openMenu();
                  },
                  // By default the middle button asks for another window of an
                  // application that is already running, as Omarchy and Plasma
                  // do.
                  onTertiaryTapDown: (_) => _middleClick(),
                  // Secondary-button drags must not reorder or pin anything; a
                  // right-drag is a menu gesture. The pan drives a mouse drag
                  // only: a finger or pen is followed by the listener above,
                  // which knows whether it rested on the icon first.
                  onPanStart: widget.onDragStart == null
                      ? null
                      : (details) {
                          if (_downButtons != kPrimaryButton) return;
                          if (_pressKind == DockPointerKind.touch) return;
                          _press = DockDrag.pressTravelled(
                            _press ?? DockPress.down,
                            _pressKind,
                          );
                          widget.onDragStart!(
                            _downPosition ?? details.globalPosition,
                          );
                        },
                  onPanUpdate: widget.onDragUpdate == null
                      ? null
                      : (details) {
                          if (_pressKind == DockPointerKind.touch) return;
                          widget.onDragUpdate!(details.globalPosition);
                        },
                  onPanEnd: widget.onDragEnd == null
                      ? null
                      : (_) {
                          if (_pressKind == DockPointerKind.touch) return;
                          widget.onDragEnd!();
                        },
                  onPanCancel: widget.onDragEnd == null
                      ? null
                      : () {
                          if (_pressKind == DockPointerKind.touch) return;
                          widget.onDragEnd!();
                        },
                  child: Container(
                      width: widget.cellExtent ?? size,
                      height: size,
                      decoration: (_keyFocused || (widget.arranging && !widget.dragging))
                          ? BoxDecoration(
                              borderRadius: BorderRadius.circular(
                                kitStyle.value.corner(12),
                              ),
                              border: Border.all(
                                color: _keyFocused
                                    ? context.shellTheme.kitAccent
                                    : context.shellTheme.kitAccent.withValues(
                                        alpha: 0.55,
                                      ),
                                width: _keyFocused ? 1.8 : 1.2,
                              ),
                            )
                          : null,
                      child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: Row(
                            children: [
                              AnimatedBuilder(
                    animation: Listenable.merge(<Listenable>[
                      _attention,
                      _hoverAnim,
                    ]),
                    builder: (context, child) {
                      final hoverT = _hoverAnim.value;
                      final hoverHopLift =
                          widget.hoverAnimationStyle ==
                                  DockHoverAnimationStyle.hop &&
                              !widget.motion.reduced &&
                              hoverT > 0 &&
                              hoverT < 1
                          ? math.sin(hoverT * math.pi) * size * 0.22
                          : 0.0;
                      final pulseWave =
                          widget.hoverAnimationStyle ==
                              DockHoverAnimationStyle.pulse
                          ? 0.5 - 0.5 * math.cos(hoverT * math.pi)
                          : 0.0;
                      final pulseScale =
                          !widget.motion.reduced &&
                              widget.hoverAnimationStyle ==
                                  DockHoverAnimationStyle.pulse &&
                              _itemHovered
                          ? 1.0 + 0.07 * pulseWave
                          : 1.0;
                      final pulseOpacity =
                          widget.motion.reduced &&
                              widget.hoverAnimationStyle ==
                                  DockHoverAnimationStyle.pulse &&
                              _itemHovered
                          ? 1.0 - 0.20 * pulseWave
                          : 1.0;
                      final bounceLift =
                          attentionPresentation ==
                              DockAttentionPresentation.bounce
                          ? widget.motion.attentionLift(_attention.value, size)
                          : 0.0;
                      final bounceOpacity =
                          attentionPresentation ==
                              DockAttentionPresentation.bounce
                          ? widget.motion.attentionOpacity(_attention.value)
                          : 1.0;
                      final attentionWave =
                          0.5 - 0.5 * math.cos(_attention.value * 2 * math.pi);
                      final glowAlpha =
                          attentionPresentation ==
                              DockAttentionPresentation.glow
                          ? 0.35 + 0.45 * attentionWave
                          : 0.0;
                      final amberWashAlpha = taskbarAmber
                          ? (widget.motion.reduced
                                ? 0.18
                                : 0.12 + 0.14 * attentionWave)
                          : 0.0;
                      return Transform.translate(
                        // One hop at the start of each period, then a rest.
                        offset: offset + _away * (bounceLift + hoverHopLift),
                        // With reduced motion nothing hops, and the dock has no
                        // still marker for attention, so the icon dims in the
                        // same rhythm instead.
                        child: Transform.scale(
                          scale: pulseScale,
                          child: Opacity(
                            opacity: bounceOpacity * pulseOpacity,
                            child: amberWashAlpha > 0
                                ? DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: const Color(
                                        DockAttentionBridge
                                            .taskbarAmberGlowArgb,
                                      ).withValues(alpha: amberWashAlpha),
                                      borderRadius: BorderRadius.circular(
                                        kitStyle.value.corner(8),
                                      ),
                                      boxShadow: <BoxShadow>[
                                        BoxShadow(
                                          color: const Color(
                                            DockAttentionBridge
                                                .taskbarAmberPillArgb,
                                          ).withValues(
                                            alpha: amberWashAlpha * 0.9,
                                          ),
                                          blurRadius: size * 0.24,
                                        ),
                                      ],
                                    ),
                                    child: child,
                                  )
                                : glowAlpha > 0
                                ? DecoratedBox(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(
                                        size * 0.24,
                                      ),
                                      boxShadow: <BoxShadow>[
                                        BoxShadow(
                                          color: theme.kitAccent.withValues(
                                            alpha: glowAlpha,
                                          ),
                                          blurRadius: size * 0.28,
                                          spreadRadius: 1,
                                        ),
                                      ],
                                    ),
                                    child: child,
                                  )
                                : child,
                          ),
                        ),
                      );
                    },
                    child: SizedBox(
                      width: size,
                      height: size,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: AnimatedOpacity(
                              duration: KitMotion.duration(
                                context,
                                KitMotion.turn,
                              ),
                              curve: KitMotion.out,
                              opacity:
                                  (inactivePin ? _inactivePinOpacity : 1.0) *
                                  _launchPulse,
                              // A held icon gives a little, and a liquid
                              // look lets it spring back past its size.
                              child: AnimatedScale(
                                scale: _pressed
                                    ? widget.metrics.pressScale
                                    : 1,
                                duration: KitMotion.duration(
                                  context,
                                  liquid ? KitMotion.turn : KitMotion.tap,
                                ),
                                curve: liquid && !_pressed
                                    ? KitMotion.outBack
                                    : KitMotion.outCubic,
                                child: () {
                                  final icon = DockIcon(
                                    mode: widget.iconMode,
                                    opacity: widget.iconOpacity,
                                    accent: widget.tintColor,
                                    child: widget.services.buildApplicationIcon(
                                      context,
                                      widget.appId,
                                    ),
                                  );
                                  return _menuOpen
                                      ? ColorFiltered(
                                          colorFilter: const ColorFilter.mode(
                                            Color(0x38000000),
                                            BlendMode.srcATop,
                                          ),
                                          child: icon,
                                        )
                                      : icon;
                                }(),
                              ),
                            ),
                          ),
                          if (widget.badge > 0 && !widget.dragging)
                            Positioned(
                              top: -size * 0.06,
                              right: -size * 0.06,
                              child: _Badge(
                                count: widget.badge,
                                size: math.max(16, size * 0.36),
                                style: theme.text.systemBarCaption.inLook,
                              ),
                            )
                          else if (attentionPresentation ==
                                  DockAttentionPresentation.badge &&
                              !widget.dragging)
                            Positioned(
                              top: -size * 0.04,
                              right: -size * 0.04,
                              child: Container(
                                width: math.max(10, size * 0.22),
                                height: math.max(10, size * 0.22),
                                decoration: BoxDecoration(
                                  color: theme.kitAccent,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: colors.background,
                                    width: 1.5,
                                  ),
                                ),
                              ),
                            ),
                          if (progress != null && !widget.dragging)
                            Positioned(
                              left: size * 0.12,
                              right: size * 0.12,
                              bottom: size * 0.07,
                              child: IgnorePointer(
                                child: _Progress(
                                  value: progress,
                                  height: math.max(3, size * 0.075),
                                  track: const Color(0xFF000000)
                                      .withValues(alpha: 0.45),
                                  fill: theme.kitAccent,
                                ),
                              ),
                            ),
                          if (muted != null && !widget.dragging)
                            Positioned(
                              left: -size * 0.06,
                              top: -size * 0.06,
                              child: IgnorePointer(
                                child: Container(
                                  width: math.max(14, size * 0.32),
                                  height: math.max(14, size * 0.32),
                                  decoration: BoxDecoration(
                                    borderRadius: kitStyle.value.disc(
                                      math.max(14, size * 0.32),
                                    ),
                                    color: colors.background.withValues(
                                      alpha: 0.78,
                                    ),
                                  ),
                                  child: Icon(
                                    muted
                                        ? Icons.volume_off_rounded
                                        : Icons.volume_up_rounded,
                                    size: math.max(9, size * 0.2),
                                    color: colors.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          Positioned.fill(
                            child: IgnorePointer(
                              child: AnimatedOpacity(
                                duration: KitMotion.duration(
                                  context,
                                  KitMotion.tap,
                                ),
                                curve: KitMotion.out,
                                opacity: _pressed ? 1 : 0,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(
                                      size * 0.24,
                                    ),
                                    color: const Color(0xFF000000)
                                        .withValues(alpha: 0.16),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                              ),
                              if (title != null) ...[
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.text.systemBarCaption.inLook
                                        .copyWith(
                                          color: active
                                              ? colors.textPrimary
                                              : colors.textSecondary,
                                          fontWeight: active
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                        ),
                                  ),
                                ),
                                // More than one window: say how many.
                                if (widget.windows.length > 1)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 4),
                                    child: Text(
                                      '${widget.windows.length}',
                                      style: theme.text.systemBarCaption.inLook
                                          .copyWith(
                                            color: colors.textTertiary,
                                          ),
                                    ),
                                  ),
                                const SizedBox(width: 6),
                              ],
                            ],
                          ),
                        ),
                        ?indicator,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
