import 'dart:async';
import 'dart:math' as math;

import 'package:denial_shell_kit/kit_material.dart';
import 'package:denial_shell_kit/kit_motion.dart';
import 'package:denial_shell_kit/kit_style.dart';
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

import 'package:denial_shell_kit/glass_card.dart';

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
    unawaited(_loadRecentDocs());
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

  void _closeWindows() {
    final ids = [for (final window in widget.windows) window.id];
    _closeOverlay();
    if (ids.isEmpty) return;
    widget.onCloseWindows(ids);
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
    final indicator =
        running && widget.indicatorStyle != DockIndicatorStyle.none
        ? _buildIndicator(
            color: switch (widget.markerColor) {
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
            count: widget.windows.length,
            style: widget.indicatorStyle,
            front: focusedIndicator,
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
                    if (_longPressFired) {
                      _longPressFired = false;
                      return;
                    }
                    _handlePrimaryTap();
                  },
                  onSecondaryTapDown: (_) {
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
                          widget.attentionStyle == DockAttentionStyle.bounce
                          ? widget.motion.attentionLift(_attention.value, size)
                          : 0.0;
                      final bounceOpacity =
                          widget.attentionStyle == DockAttentionStyle.bounce
                          ? widget.motion.attentionOpacity(_attention.value)
                          : 1.0;
                      final glowAlpha =
                          widget.attention &&
                              widget.attentionStyle == DockAttentionStyle.glow
                          ? 0.35 +
                              0.45 *
                                  (0.5 -
                                      0.5 *
                                          math.cos(
                                            _attention.value * 2 * math.pi,
                                          ))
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
                            child: glowAlpha > 0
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
                          else if (widget.attention &&
                              widget.attentionStyle ==
                                  DockAttentionStyle.badge &&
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

  /// The gap between panel and dock, as an input region. Without it the
  /// pointer crossing to a preview reports a leave and a retracted dock slides
  /// away; it stops at the dock edge so it never takes the icon's hover.
  Rect _bridgeRect(Rect panel, Rect anchor, Rect output) {
    const reach = 12.0;
    final strip = switch (widget.position) {
      DockPosition.bottom => Rect.fromLTWH(
        panel.left,
        panel.bottom,
        panel.width,
        (anchor.top - panel.bottom).clamp(0.0, reach),
      ),
      DockPosition.top => Rect.fromLTWH(
        panel.left,
        anchor.bottom,
        panel.width,
        (panel.top - anchor.bottom).clamp(0.0, reach),
      ),
      DockPosition.left => Rect.fromLTWH(
        panel.right,
        panel.top,
        (anchor.left - panel.right).clamp(0.0, reach),
        panel.height,
      ),
      DockPosition.right => Rect.fromLTWH(
        anchor.right,
        panel.top,
        (panel.left - anchor.right).clamp(0.0, reach),
        panel.height,
      ),
    };
    if (strip.width <= 0 || strip.height <= 0) return Rect.zero;
    final clipped = strip.intersect(output);
    return clipped.isEmpty ? Rect.zero : clipped;
  }

  Widget _bridgeStrip(Rect rect) {
    if (rect.isEmpty) return const SizedBox.shrink();
    return Positioned.fromRect(
      rect: rect,
      child: ShellInputRegion(
        debugLabel: 'Dock preview bridge',
        child: MouseRegion(
          onEnter: (_) => _setPreviewsHovered(true),
          onExit: (_) => _setPreviewsHovered(false),
          child: const ColoredBox(color: Color(0x00000000)),
        ),
      ),
    );
  }

  ({Rect anchor, Rect output}) _geometry(OverlayChildLayoutInfo layout) {
    final anchor = MatrixUtils.transformRect(
      layout.childPaintTransform,
      Offset.zero & layout.childSize,
    );
    final scene = Offset.zero & layout.overlaySize;
    final bounds = widget.monitorBounds;
    final output = bounds == null ? scene : bounds.intersect(scene);
    return (anchor: anchor, output: output.isEmpty ? scene : output);
  }

  ApplicationWindow? get _targetWindow {
    if (widget.windows.isEmpty) return null;
    for (final window in widget.windows) {
      if (window.active) return window;
    }
    return widget.windows.first;
  }

  IconData _desktopActionIcon(DesktopAction action) {
    final hint = '${action.icon ?? ''} ${action.id}'.toLowerCase();
    if (hint.contains('trash') ||
        hint.contains('delete') ||
        hint.contains('uninstall') ||
        hint.contains('remove')) {
      return Icons.delete_outline;
    }
    if (hint.contains('private') ||
        hint.contains('incognito') ||
        hint.contains('secret')) {
      return Icons.visibility_off_outlined;
    }
    if (hint.contains('new-window') ||
        hint.contains('window-new') ||
        hint.contains('window')) {
      return Icons.open_in_new;
    }
    if (hint.contains('tab')) return Icons.tab_outlined;
    if (hint.contains('pref') ||
        hint.contains('setting') ||
        hint.contains('config')) {
      return Icons.tune_outlined;
    }
    if (hint.contains('mail') || hint.contains('compose')) {
      return Icons.mail_outline;
    }
    if (hint.contains('profile') || hint.contains('user')) {
      return Icons.person_outline;
    }
    return Icons.bolt_outlined;
  }

  List<Widget> _buildWindowList(bool chinese, ShellColorScheme colors) {
    if (widget.windows.isEmpty) return const <Widget>[];
    final shown = _shownWindows.take(8);
    return <Widget>[
      for (final window in shown)
        DockMenuRow(
          icon: window.minimized
              ? Icons.minimize_rounded
              : window.active
              ? Icons.check
              : Icons.crop_square,
          label: window.title.trim().isEmpty
              ? (chinese ? '未命名窗口' : 'Untitled window')
              : window.title,
          onMiddleTap: () {
            if (widget.windows.length <= 1) _closeOverlay();
            widget.onCloseWindows([window.id]);
          },
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_offWorkspaceOf(window) case final ws?)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Text(
                    'W$ws',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: colors.textTertiary,
                    ),
                  ),
                ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (window.minimized) {
                    _activateWindow(window.id);
                  } else {
                    widget.services.minimizeWindow(window.id);
                    _closeOverlay();
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Icon(
                    window.minimized
                        ? Icons.open_in_full_rounded
                        : Icons.remove_rounded,
                    size: 14,
                    color: colors.textSecondary,
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (widget.windows.length <= 1) _closeOverlay();
                  widget.onCloseWindows([window.id]);
                },
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          onTap: () {
            _closeOverlay();
            _activateWindow(window.id);
          },
        ),
      if (widget.windows.length > 8)
        DockMenuRow(
          icon: Icons.window_outlined,
          label: chinese ? '显示所有窗口' : 'Show all windows',
          onTap: _showPreviews,
        ),
    ];
  }

  List<Widget> _buildMoveSubmenus(bool chinese) {
    final target = _targetWindow;
    if (target == null) return const <Widget>[];
    final wsCount = widget.workspaceStatus.count;
    final canMoveWorkspace = wsCount > 1 && widget.onMoveToWorkspace != null;
    final canMoveOutput =
        widget.outputs.length > 1 && widget.onMoveToOutput != null;
    if (!canMoveWorkspace && !canMoveOutput) return const <Widget>[];
    final currentWorkspace = widget.workspaceByWindowId[target.id];
    return <Widget>[
      if (canMoveWorkspace)
        DockMenuSubmenuRow(
          icon: Icons.space_dashboard_outlined,
          label: chinese ? '移动到工作区' : 'Move to Workspace',
          submenu: (context) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var ws = 1; ws <= wsCount; ws++)
                DockMenuRow(
                  icon: Icons.looks_one_outlined,
                  label: chinese ? '工作区 $ws' : 'Workspace $ws',
                  selected: currentWorkspace == ws,
                  onTap: () {
                    _closeOverlay();
                    widget.onMoveToWorkspace!(target.id, ws);
                  },
                ),
            ],
          ),
        ),
      if (canMoveOutput)
        DockMenuSubmenuRow(
          icon: Icons.monitor_outlined,
          label: chinese ? '移动到显示器' : 'Move to Display',
          submenu: (context) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final output in widget.outputs)
                DockMenuRow(
                  icon: Icons.desktop_windows_outlined,
                  label: output.name,
                  selected: output.monitorId == widget.monitorId,
                  onTap: () {
                    _closeOverlay();
                    widget.onMoveToOutput!(target.id, output.monitorId);
                  },
                ),
            ],
          ),
        ),
    ];
  }

  Widget? _buildForceQuitRow(bool chinese) {
    final forceQuit = widget.onForceQuit;
    if (widget.windows.isEmpty || forceQuit == null) return null;
    return DockMenuRow(
      icon: Icons.dangerous_outlined,
      label: chinese ? '强制退出' : 'Force Quit',
      onTap: () {
        _closeOverlay();
        unawaited(forceQuit());
      },
    );
  }

  Widget _buildMenu(BuildContext context, OverlayChildLayoutInfo layout) {
    final geometry = _geometry(layout);
    final output = geometry.output;
    final theme = context.shellTheme;
    final colors = theme.colors;
    final chinese = Localizations.localeOf(context).languageCode == 'zh';
    final arch = KitStyle.of(context).archetype;
    final isWindows = arch == KitShellArchetype.windows;
    final isPlasma = arch == KitShellArchetype.plasma;
    final isGnome = arch == KitShellArchetype.gnome;
    final isTaskbarBar = widget.dockShape == DockShape.bar;
    final flatDesktopMenu =
        isWindows || isPlasma || isGnome || isTaskbarBar;
    final width = math.min(
      isWindows ? 252.0 : dockLookMetrics.menuWidth,
      math.max(0.0, output.width - 16),
    );
    final placement = dockMenuAnchor(
      anchor: geometry.anchor,
      output: output,
      width: width,
      position: widget.position,
    );
    if (placement == null) return const SizedBox.shrink();
    final maxHeight = switch (widget.position) {
      DockPosition.bottom => math.max(0.0, geometry.anchor.top - output.top - 16),
      DockPosition.top => math.max(0.0, output.bottom - geometry.anchor.bottom - 16),
      DockPosition.left || DockPosition.right => math.max(0.0, output.height - 16),
    };
    final radius = isWindows ? BorderRadius.circular(8) : dockMenuRadius(context);
    final pinLabel = isWindows || isTaskbarBar
        ? (widget.pinned
              ? (chinese ? '从任务栏取消固定' : 'Unpin from taskbar')
              : (chinese ? '固定到任务栏' : 'Pin to taskbar'))
        : isPlasma
        ? (widget.pinned
              ? (chinese ? '从任务管理器取消固定' : 'Unpin from Task Manager')
              : (chinese ? '固定到任务管理器' : 'Pin to Task Manager'))
        : isGnome
        ? (widget.pinned
              ? (chinese ? '取消固定' : 'Unpin')
              : (chinese ? '固定到常用栏' : 'Pin to Dash'))
        : (widget.pinned
              ? (chinese ? '从 Dock 中移除' : 'Remove from Dock')
              : (chinese ? '保留在 Dock' : 'Keep in Dock'));
    final closeLabel = isWindows || isTaskbarBar
        ? (widget.windows.length > 1
              ? (chinese ? '关闭全部窗口' : 'Close all windows')
              : (chinese ? '关闭窗口' : 'Close window'))
        : isPlasma
        ? (widget.windows.length > 1
              ? (chinese ? '关闭全部' : 'Close All')
              : (chinese ? '关闭' : 'Close'))
        : (chinese ? '退出' : 'Quit');
    return ShellInputRegion(
      debugLabel: 'Dock application menu',
      pointerPolicy: ShellPointerPolicy.fullScene,
      keyboardPolicy: ShellKeyboardPolicy.capture,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _closeOverlay,
        },
        child: Focus(
          autofocus: true,
          child: Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (event) {
                    // macOS behavior: repeated right-click on the same icon
                    // keeps its menu open and magnification rock-steady.
                    if (event.buttons == kSecondaryMouseButton &&
                        geometry.anchor.contains(event.position)) {
                      return;
                    }
                    DockOverlayDismissTracker.record(event.position);
                    _closeOverlay();
                  },
                  child: const ColoredBox(color: Color(0x00000000)),
                ),
              ),
              DockMenuLayer(
                anchor: placement,
                overlaySize: layout.overlaySize,
                child: DockMenuPanel(
                  radius: radius,
                  maxHeight: maxHeight,
                  tail: flatDesktopMenu ? DockMenuTail.none : placement.tail,
                  tailAlignment: placement.tailAlignment,
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: isWindows ? 0 : 4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (isWindows) ...[
                            if (widget.windows.isNotEmpty) ...[
                              DockMenuSectionLabel(
                                chinese ? '打开的窗口' : 'Open Windows',
                              ),
                              ..._buildWindowList(chinese, colors),
                              ..._buildMoveSubmenus(chinese),
                              const DockMenuSeparator(),
                            ],
                            if (_recentDocs.isNotEmpty) ...[
                              DockMenuSectionLabel(chinese ? '最近' : 'Recent'),
                              for (final doc in _recentDocs.take(5))
                                DockMenuRow(
                                  icon: Icons.insert_drive_file_outlined,
                                  label: doc.name,
                                  onTap: () {
                                    _closeOverlay();
                                    unawaited(DockExtras.openPath(doc.path));
                                  },
                                ),
                            ],
                            if (widget.showDesktopActions &&
                                (_desktopActions?.isNotEmpty ?? false)) ...[
                              if (_recentDocs.isNotEmpty) DockMenuSeparator(),
                              DockMenuSectionLabel(chinese ? '任务' : 'Tasks'),
                              for (final action
                                  in _desktopActions ?? const <DesktopAction>[])
                                DockMenuRow(
                                  icon: _desktopActionIcon(action),
                                  label: action.name,
                                  onTap: () {
                                    _closeOverlay();
                                    unawaited(DesktopActions.run(action));
                                  },
                                ),
                            ],
                            if (_recentDocs.isNotEmpty ||
                                (widget.showDesktopActions &&
                                    (_desktopActions?.isNotEmpty ?? false)))
                              DockMenuSeparator(),
                            Container(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              color: colors.surfaceContainerLow.withValues(
                                alpha: 0.65,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  DockMenuRow(
                                    leading: SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: widget.services
                                          .buildApplicationIcon(
                                            context,
                                            widget.appId,
                                          ),
                                    ),
                                    label: widget.name,
                                    onTap: () {
                                      _closeOverlay();
                                      _launch();
                                    },
                                  ),
                                  if (widget.windows.isNotEmpty)
                                    DockMenuRow(
                                      icon: Icons.open_in_new,
                                      label: chinese ? '新建窗口' : 'New Window',
                                      onTap: () {
                                        _closeOverlay();
                                        _launch();
                                      },
                                    ),
                                  DockMenuRow(
                                    icon: widget.pinned
                                        ? Icons.push_pin
                                        : Icons.push_pin_outlined,
                                    label: pinLabel,
                                    onTap: () {
                                      _closeOverlay();
                                      widget.onTogglePin();
                                    },
                                  ),
                                  if (widget.windows.isNotEmpty)
                                    DockMenuRow(
                                      icon: Icons.close_rounded,
                                      label: closeLabel,
                                      onTap: _closeWindows,
                                    ),
                                  ?_buildForceQuitRow(chinese),
                                ],
                              ),
                            ),
                          ] else ...[
                            if (!flatDesktopMenu)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
                                child: Text(
                                  widget.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.text.systemBarCaption.inLook
                                      .copyWith(color: colors.textTertiary),
                                ),
                              ),
                            ..._buildWindowList(chinese, colors),
                            ..._buildMoveSubmenus(chinese),
                            if (widget.windows.isNotEmpty) DockMenuSeparator(),
                            if (_recentDocs.isNotEmpty) ...[
                              DockMenuSectionLabel(
                                chinese ? '最近文档' : 'Recent Documents',
                              ),
                              for (final doc in _recentDocs.take(5))
                                DockMenuRow(
                                  icon: Icons.description_outlined,
                                  label: doc.name,
                                  onTap: () {
                                    _closeOverlay();
                                    unawaited(DockExtras.openPath(doc.path));
                                  },
                                ),
                              DockMenuSeparator(),
                            ],
                            if (flatDesktopMenu) ...[
                              if (widget.showDesktopActions)
                                for (final action
                                    in _desktopActions ??
                                        const <DesktopAction>[])
                                  DockMenuRow(
                                    icon: _desktopActionIcon(action),
                                    label: action.name,
                                    onTap: () {
                                      _closeOverlay();
                                      unawaited(DesktopActions.run(action));
                                    },
                                  ),
                              if (widget.showDesktopActions &&
                                  (_desktopActions?.isNotEmpty ?? false))
                                DockMenuSeparator(),
                              DockMenuRow(
                                icon: Icons.open_in_new,
                                label: widget.windows.isEmpty
                                    ? (chinese ? '打开' : 'Open')
                                    : (chinese ? '新建窗口' : 'New Window'),
                                onTap: () {
                                  _closeOverlay();
                                  _launch();
                                },
                              ),
                              DockMenuRow(
                                icon: widget.pinned
                                    ? Icons.push_pin
                                    : Icons.push_pin_outlined,
                                label: pinLabel,
                                onTap: () {
                                  _closeOverlay();
                                  widget.onTogglePin();
                                },
                              ),
                              if (isPlasma && widget.windows.isNotEmpty)
                                DockMenuRow(
                                  icon: Icons.vertical_align_bottom,
                                  label: widget.windows.length > 1
                                      ? (chinese
                                            ? '最小化全部窗口'
                                            : 'Minimize All')
                                      : (chinese ? '最小化' : 'Minimize'),
                                  onTap: _minimizeAll,
                                ),
                              if (widget.windows.isNotEmpty) ...[
                                DockMenuSeparator(),
                                DockMenuRow(
                                  icon: Icons.close,
                                  label: closeLabel,
                                  onTap: _closeWindows,
                                ),
                                ?_buildForceQuitRow(chinese),
                              ],
                            ] else ...[
                              DockMenuSubmenuRow(
                                icon: Icons.tune,
                                label: chinese ? '选项' : 'Options',
                                submenu: (context) => Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    DockMenuRow(
                                      icon: widget.pinned
                                          ? Icons.push_pin
                                          : Icons.push_pin_outlined,
                                      label: pinLabel,
                                      onTap: () {
                                        _closeOverlay();
                                        widget.onTogglePin();
                                      },
                                    ),
                                    if (widget.windows.isNotEmpty)
                                      DockMenuRow(
                                        icon: Icons.vertical_align_bottom,
                                        label: widget.windows.length > 1
                                            ? (chinese
                                                  ? '最小化全部窗口'
                                                  : 'Minimize all windows')
                                            : (chinese ? '最小化' : 'Minimize'),
                                        onTap: _minimizeAll,
                                      ),
                                    if (widget.windows.isNotEmpty)
                                      DockMenuRow(
                                        icon: Icons.close,
                                        label: widget.windows.length > 1
                                            ? (chinese
                                                  ? '关闭全部窗口'
                                                  : 'Close all windows')
                                            : (chinese
                                                  ? '关闭窗口'
                                                  : 'Close window'),
                                        onTap: _closeWindows,
                                      ),
                                  ],
                                ),
                              ),
                              DockMenuSeparator(),
                              DockMenuRow(
                                icon: Icons.open_in_new,
                                label: widget.windows.isEmpty
                                    ? (chinese ? '打开' : 'Open')
                                    : (chinese ? '新窗口' : 'New window'),
                                onTap: () {
                                  _closeOverlay();
                                  _launch();
                                },
                              ),
                              if (widget.showDesktopActions)
                                for (final action
                                    in _desktopActions ??
                                        const <DesktopAction>[])
                                  DockMenuRow(
                                    icon: _desktopActionIcon(action),
                                    label: action.name,
                                    onTap: () {
                                      _closeOverlay();
                                      unawaited(DesktopActions.run(action));
                                    },
                                  ),
                              if (widget.windows.isNotEmpty) ...[
                                DockMenuSeparator(),
                                DockMenuRow(
                                  icon: Icons.power_settings_new,
                                  label: closeLabel,
                                  onTap: _closeWindows,
                                ),
                                ?_buildForceQuitRow(chinese),
                              ],
                            ],
                          ],
                          if (_launchError case final error?)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
                              child: Text(
                                error,
                                style: theme.text.systemBarCaption.inLook
                                    .copyWith(
                                      color: colors.performanceWarning,
                                    ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The rows the panel shows. While it is open this is the list captured at
  /// open time, so a window coming forward cannot reshuffle the rows; a window
  /// that closed in the meantime drops out without moving the others.
  List<ApplicationWindow> get _shownWindows {
    if (!_previewsOpen) return widget.windows;
    final live = {for (final window in widget.windows) window.id};
    return [
      for (final window in _previewWindows)
        if (live.contains(window.id)) window,
    ];
  }

  Widget _buildPreviews(BuildContext context, OverlayChildLayoutInfo layout) {
    final windows = _shownWindows;
    if (windows.isEmpty) {
      _clearEmphasis();
      return const SizedBox.shrink();
    }
    return widget.previewStyle == DockPreviewStyle.stack
        ? _buildPreviewStack(context, layout, windows)
        : _buildPreviewCards(context, layout, windows);
  }

  Widget _buildPreviewCards(
    BuildContext context,
    OverlayChildLayoutInfo layout,
    List<ApplicationWindow> windows,
  ) {
    final geometry = _geometry(layout);
    final output = geometry.output;
    final theme = context.shellTheme;
    final side = widget.position.isVertical;
    final available = math.max(0.0, output.width - 16);
    final maxHeight = math.min(
      200.0,
      side
          ? math.max(0.0, output.height - 16)
          : widget.position == DockPosition.top
          ? math.max(0.0, output.bottom - geometry.anchor.bottom - 40)
          : math.max(0.0, geometry.anchor.top - output.top - 40),
    );
    if (available <= 0 || maxHeight <= 0) {
      _clearEmphasis();
      return const SizedBox.shrink();
    }
    final arch = KitStyle.of(context).archetype;
    final headerOnTop = _isTaskbar;
    final cardRadius = arch == KitShellArchetype.windows
        ? 8.0
        : arch == KitShellArchetype.plasma
        ? 6.0
        : headerOnTop
        ? 8.0
        : 16.0;
    final sizes = [
      for (final window in windows)
        _previewSize(
          window.previewSize,
          math.min(widget.previewThumbSize, available),
          maxHeight,
        ),
    ];
    final cols = math.max(
      1,
      math.min(windows.length, widget.previewMaxColumns),
    );
    final rows = (windows.length / cols).ceil();
    final cardHeight = sizes
        .map((size) => size.height + (headerOnTop ? 30 : 22))
        .reduce(math.max);
    final rowWidths = <double>[
      for (var r = 0; r < rows; r++)
        () {
          final start = r * cols;
          final end = math.min(windows.length, start + cols);
          var w = 0.0;
          for (var i = start; i < end; i++) {
            w += sizes[i].width;
          }
          return w + (end - start - 1) * 8;
        }(),
    ];
    final contentWidth = rowWidths.reduce(math.max);
    final width = math.min(available, contentWidth + 16);
    final maxPanelHeight = side
        ? math.max(0.0, output.height - 16)
        : widget.position == DockPosition.top
        ? math.max(0.0, output.bottom - geometry.anchor.bottom - 24)
        : math.max(0.0, geometry.anchor.top - output.top - 24);
    final desiredHeight = rows * cardHeight + (rows - 1) * 8 + 16;
    final height = math.min(maxPanelHeight, desiredHeight);
    final left = switch (widget.position) {
      DockPosition.bottom || DockPosition.top =>
        (geometry.anchor.center.dx - width / 2).clamp(
          output.left + 8,
          math.max(output.left + 8, output.right - width - 8),
        ),
      DockPosition.left => math.max(
        output.left + 8,
        geometry.anchor.right + 12,
      ),
      DockPosition.right => math.max(
        output.left + 8,
        geometry.anchor.left - width - 12,
      ),
    };
    final top =
        (widget.position == DockPosition.bottom
                ? geometry.anchor.top - height - 12
                : widget.position == DockPosition.top
                ? geometry.anchor.bottom + 12
                : geometry.anchor.center.dy - height / 2)
            .clamp(
              output.top + 8,
              math.max(output.top + 8, output.bottom - height - 8),
            );
    final panel = Rect.fromLTWH(left.toDouble(), top.toDouble(), width, height);
    return Stack(
      children: [
        _bridgeStrip(_bridgeRect(panel, geometry.anchor, output)),
        Positioned.fromRect(
          rect: panel,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: 1),
            duration: KitMotion.duration(
              context,
              KitMotion.enterLarge,
            ),
            curve: KitMotion.outCubic,
            builder: (context, t, child) => Transform.scale(
              scale: 0.96 + 0.04 * t,
              alignment: switch (widget.position) {
                DockPosition.bottom => Alignment.bottomCenter,
                DockPosition.top => Alignment.topCenter,
                DockPosition.left => Alignment.centerLeft,
                DockPosition.right => Alignment.centerRight,
              },
              child: child,
            ),
            child: ShellInputRegion(
              debugLabel: 'Dock window previews',
              child: MouseRegion(
                onEnter: (_) => _setPreviewsHovered(true),
                onExit: (_) => _setPreviewsHovered(false),
                child: GlassCard(
                  tier: headerOnTop ? KitTier.popover : KitTier.menu,
                  radius: cardRadius,
                  blurStrength: 0.65,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: SingleChildScrollView(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var r = 0; r < rows; r++) ...[
                              if (r > 0) const SizedBox(height: 8),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  for (
                                    var index = r * cols;
                                    index <
                                        math.min(windows.length, (r + 1) * cols);
                                    index++
                                  ) ...[
                                    if (index > r * cols)
                                      const SizedBox(width: 8),
                                    SizedBox(
                                      width: sizes[index].width,
                                      height: cardHeight,
                                      child: _buildPreviewCard(
                                        context,
                                        theme: theme,
                                        arch: arch,
                                        window: windows[index],
                                        headerOnTop: headerOnTop,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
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
      ],
    );
  }

  String? _workspaceBadgeLabel(ApplicationWindow window) {
    final ws = _offWorkspaceOf(window);
    if (ws == null) return null;
    final chinese = Localizations.localeOf(context).languageCode == 'zh';
    return chinese ? '工作区 $ws' : 'WS $ws';
  }

  Widget _buildPreviewCard(
    BuildContext context, {
    required ShellThemeData theme,
    required KitShellArchetype arch,
    required ApplicationWindow window,
    required bool headerOnTop,
  }) {
    final workspaceTag = _workspaceBadgeLabel(window);
    return MouseRegion(
      onEnter: (_) => _previewHover(window.id, inside: true),
      onExit: (_) => _previewHover(window.id, inside: false),
      child: Semantics(
        label: window.title,
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _activateWindow(window.id),
          onTertiaryTapUp: widget.previewMiddleClose
              ? (_) => widget.onCloseWindows([window.id])
              : null,
          child: headerOnTop
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Windows 11 Fluent / Plasma top title bar:
                    // small icon + left-aligned title + optional × close button.
                    SizedBox(
                      height: 24,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: widget.services.buildApplicationIcon(
                              context,
                              widget.appId,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              window.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.text.systemBarCaption.inLook.copyWith(
                                fontSize: 11.5,
                                color: theme.colors.textPrimary,
                              ),
                            ),
                          ),
                          if (widget.previewShowCloseButton) ...[
                            const SizedBox(width: 4),
                            _WindowsPreviewCloseButton(
                              dangerRed: arch == KitShellArchetype.windows,
                              hitSlop: widget.touchHitSlop,
                              onTap: () => widget.onCloseWindows([window.id]),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _PreviewFrame(
                            radius: BorderRadius.circular(
                              arch == KitShellArchetype.windows ? 4 : 3,
                            ),
                            hovered: _hoverPreview == window.id,
                            active: window.active,
                            accent: theme.kitAccent,
                            child: ColoredBox(
                              color: theme.cardColor(
                                theme.colors.surfaceContainerHigh,
                              ),
                              child: widget.services.buildWindowPreview(
                                context,
                                window.id,
                              ),
                            ),
                          ),
                          if (workspaceTag != null)
                            Positioned(
                              top: 4,
                              left: 4,
                              child: _PreviewWorkspaceBadge(
                                label: workspaceTag,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _PreviewFrame(
                            radius: BorderRadius.circular(
                              kitStyle.value.radius(theme, 10),
                            ),
                            hovered: _hoverPreview == window.id,
                            accent: theme.kitAccent,
                            child: ColoredBox(
                              color: theme.cardColor(
                                theme.colors.surfaceContainerHigh,
                              ),
                              child: widget.services.buildWindowPreview(
                                context,
                                window.id,
                              ),
                            ),
                          ),
                          if (workspaceTag != null)
                            Positioned(
                              top: 4,
                              left: 4,
                              child: _PreviewWorkspaceBadge(
                                label: workspaceTag,
                              ),
                            ),
                          if (widget.previewShowCloseButton &&
                              (_hoverPreview == window.id ||
                                  _touchOpenedPreviews))
                            Positioned(
                              top: 4,
                              right: 4,
                              child: _PreviewCloseButton(
                                hitSlop: widget.touchHitSlop,
                                onTap: () => widget.onCloseWindows([window.id]),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      window.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: theme.text.systemBarCaption.inLook.copyWith(
                        color: theme.colors.textPrimary,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  /// The vertical style: a narrow column of rows anchored to the icon, each
  /// row a thumbnail with its title underneath and a close badge on hover.
  /// Omarchy's dock opens it after 300 ms, grows it out of the dock edge over
  /// 140 ms, and keeps it open for a single window too.
  Widget _buildPreviewStack(
    BuildContext context,
    OverlayChildLayoutInfo layout,
    List<ApplicationWindow> windows,
  ) {
    final geometry = _geometry(layout);
    final output = geometry.output;
    final theme = context.shellTheme;
    final side = widget.position.isVertical;
    const pad = 6.0;
    const gap = 6.0;
    const titleHeight = 15.0;
    final thumbWidth = math.min(
      widget.previewThumbSize,
      math.max(110.0, output.width - 32),
    );
    final maxThumbHeight = side
        ? math.max(
            0.0,
            (output.height - 48) / windows.length - titleHeight - gap,
          )
        : widget.position == DockPosition.top
        ? math.max(
            0.0,
            (output.bottom - geometry.anchor.bottom - 24) / windows.length -
                titleHeight -
                gap,
          )
        : math.max(
            0.0,
            (geometry.anchor.top - output.top - 24) / windows.length -
                titleHeight -
                gap,
          );
    if (maxThumbHeight <= 0) {
      _clearEmphasis();
      return const SizedBox.shrink();
    }
    final sizes = [
      for (final window in windows)
        _previewSize(window.previewSize, thumbWidth, maxThumbHeight),
    ];
    final width = sizes.map((size) => size.width).reduce(math.max) + pad * 2;
    final height =
        sizes.fold<double>(
          0.0,
          (sum, size) => sum + size.height + titleHeight,
        ) +
        gap * (sizes.length - 1) +
        pad * 2;
    final left = switch (widget.position) {
      DockPosition.bottom || DockPosition.top =>
        (geometry.anchor.center.dx - width / 2).clamp(
          output.left + 8,
          math.max(output.left + 8, output.right - width - 8),
        ),
      DockPosition.left => math.max(
        output.left + 8,
        geometry.anchor.right + 12,
      ),
      DockPosition.right => math.max(
        output.left + 8,
        geometry.anchor.left - width - 12,
      ),
    };
    final top =
        (side
                ? geometry.anchor.center.dy - height / 2
                : widget.position == DockPosition.top
                ? geometry.anchor.bottom + 12
                : geometry.anchor.top - height - 12)
            .clamp(
              output.top + 8,
              math.max(output.top + 8, output.bottom - height - 8),
            );
    final panel = Rect.fromLTWH(left.toDouble(), top.toDouble(), width, height);
    return Stack(
      children: [
        _bridgeStrip(_bridgeRect(panel, geometry.anchor, output)),
        Positioned.fromRect(
          rect: panel,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: 1),
            duration: KitMotion.duration(
              context,
              KitMotion.enterLarge,
            ),
            curve: KitMotion.outCubic,
            builder: (context, t, child) => Transform.scale(
              scale: 0.96 + 0.04 * t,
              alignment: switch (widget.position) {
                DockPosition.bottom => Alignment.bottomCenter,
                DockPosition.top => Alignment.topCenter,
                DockPosition.left => Alignment.centerLeft,
                DockPosition.right => Alignment.centerRight,
              },
              child: child,
            ),
            child: ShellInputRegion(
              debugLabel: 'Dock window previews',
              child: MouseRegion(
                onEnter: (_) => _setPreviewsHovered(true),
                onExit: (_) => _setPreviewsHovered(false),
                child: GlassCard(
                  radius: 16,
                  blurStrength: 0.65,
                  child: Padding(
                    padding: const EdgeInsets.all(pad),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (index, window) in windows.indexed) ...[
                          if (index > 0) const SizedBox(height: gap),
                          SizedBox(
                            height: sizes[index].height + titleHeight,
                            child: _PreviewRow(
                              window: window,
                              radius: BorderRadius.circular(kitStyle.value.radius(theme, 10)),
                              titleStyle: theme.text.systemBarCaption.inLook.copyWith(
                                color: theme.colors.textPrimary,
                              ),
                              preview: widget.services.buildWindowPreview(
                                context,
                                window.id,
                              ),
                              onActivate: () => _activateWindow(window.id),
                              onClose: () => widget.onCloseWindows([window.id]),
                              showCloseButton: widget.previewShowCloseButton,
                              alwaysShowCloseButton: _touchOpenedPreviews,
                              hitSlop: widget.touchHitSlop,
                              middleClose: widget.previewMiddleClose,
                              hovered: _hoverPreview == window.id,
                              workspaceTag: _workspaceBadgeLabel(window),
                              onHover: (inside) =>
                                  _previewHover(window.id, inside: inside),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One row of the vertical preview style. The close badge only appears while
/// the row is hovered, so the column stays quiet.
class _PreviewRow extends StatelessWidget {
  const _PreviewRow({
    required this.window,
    required this.radius,
    required this.hovered,
    required this.titleStyle,
    required this.preview,
    required this.onActivate,
    required this.onClose,
    required this.showCloseButton,
    this.alwaysShowCloseButton = false,
    this.hitSlop = 0,
    required this.middleClose,
    required this.onHover,
    this.workspaceTag,
  });

  final bool showCloseButton;
  final bool alwaysShowCloseButton;
  final double hitSlop;
  final bool middleClose;

  final ApplicationWindow window;
  final BorderRadius radius;
  final bool hovered;
  final Widget preview;
  final TextStyle titleStyle;
  final VoidCallback onActivate;
  final VoidCallback onClose;
  final ValueChanged<bool> onHover;
  final String? workspaceTag;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return MouseRegion(
      onEnter: (_) => onHover(true),
      onExit: (_) => onHover(false),
      child: Semantics(
        label: window.title,
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onActivate,
          onTertiaryTapUp: middleClose ? (_) => onClose() : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: _PreviewFrame(
                        radius: radius,
                        hovered: hovered,
                        accent: theme.kitAccent,
                        child: ColoredBox(
                          color: theme.cardColor(
                            theme.colors.surfaceContainerHigh,
                          ),
                          child: preview,
                        ),
                      ),
                    ),
                    if (workspaceTag != null)
                      Positioned(
                        top: 4,
                        left: 4,
                        child: _PreviewWorkspaceBadge(label: workspaceTag!),
                      ),
                    if (showCloseButton && (hovered || alwaysShowCloseButton))
                      Positioned(
                        top: 4,
                        right: 4,
                        child: _PreviewCloseButton(
                          hitSlop: hitSlop,
                          onTap: onClose,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 11,
                child: Text(
                  window.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: titleStyle.copyWith(fontSize: 11),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PreviewWorkspaceBadge extends StatelessWidget {
  const _PreviewWorkspaceBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xA6000000),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: const Color(0x2EFFFFFF),
          width: 0.6,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        child: Text(
          label,
          maxLines: 1,
          style: const TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            color: Color(0xFFFFFFFF),
            height: 1.05,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    ),
  );
}

/// One thumbnail; the pointer resting on it lifts it and draws an accent ring.
class _PreviewFrame extends StatelessWidget {
  const _PreviewFrame({
    required this.radius,
    required this.hovered,
    required this.accent,
    required this.child,
    this.active = false,
  });

  final BorderRadius radius;
  final bool hovered;
  final bool active;
  final Color accent;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: hovered ? 1 : 0),
      duration: KitMotion.duration(context, KitMotion.fade),
      curve: KitMotion.outCubic,
      builder: (context, t, child) => Transform.scale(
        scale: 1 + 0.02 * t,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipRRect(borderRadius: radius, child: child),
            if (active || t > 0)
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(
                      color: accent.withValues(
                        alpha: math.max(active ? 0.42 : 0.0, 0.9 * t),
                      ),
                      width: t > 0 ? 1.5 : 1,
                    ),
                  ),
                ),
              ),
            if (active)
              Positioned(
                left: 14,
                right: 14,
                bottom: 2,
                child: IgnorePointer(
                  child: Container(
                    height: 2,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      child: child,
    );
  }
}

class _PreviewCloseButton extends StatelessWidget {
  const _PreviewCloseButton({required this.onTap, this.hitSlop = 0});

  final VoidCallback onTap;
  final double hitSlop;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final chinese = Localizations.localeOf(context).languageCode == 'zh';
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.all(hitSlop.clamp(0.0, 12.0)),
        child: Semantics(
          label: chinese ? '关闭窗口' : 'Close window',
          button: true,
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              borderRadius: kitStyle.value.disc(18),
              color: theme.colors.background.withValues(alpha: 0.72),
              border: Border.all(color: theme.colors.hairline),
            ),
            child: Icon(
              Icons.close_rounded,
              size: 11,
              color: theme.colors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// One running marker. It grows in when its window appears, and its colour
/// eases when the application comes to the front or leaves it, so the row of
/// markers never blinks.
class _Dot extends StatelessWidget {
  const _Dot({required this.width, required this.height, required this.color});

  final double width;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(begin: 0, end: 1),
    duration: KitMotion.duration(context, KitMotion.fill),
    // Only a liquid look lets the marker pop past its size.
    curve: KitMotion.growCurve(context),
    builder: (context, grown, child) => Transform.scale(
      scale: grown,
      child: Opacity(opacity: grown.clamp(0.0, 1.0), child: child),
    ),
    child: TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: color),
      duration: KitMotion.duration(context, KitMotion.fill),
      curve: KitMotion.out,
      // The length eases too, so the marker of an application coming to
      // the front stretches into place; a liquid look lets it overshoot.
      builder: (context, shade, _) => AnimatedContainer(
        duration: KitMotion.duration(context, KitMotion.swap),
        curve: KitMotion.growCurve(context),
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(
            KitStyle.of(context).pill(math.min(width, height)),
          ),
          color: shade ?? color,
        ),
      ),
    ),
  );
}

/// The bar an application's own progress fills across the foot of its icon.
class _Progress extends StatelessWidget {
  const _Progress({
    required this.value,
    required this.height,
    required this.track,
    required this.fill,
  });

  final double value;
  final double height;
  final Color track;
  final Color fill;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(kitStyle.value.pill(height)),
    child: SizedBox(
      height: height,
      child: ColoredBox(
        color: track,
        child: FractionallySizedBox(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: value.clamp(0.0, 1.0),
          child: ColoredBox(color: fill),
        ),
      ),
    ),
  );
}

/// The unread count macOS paints on an icon's corner: a red pill that stays
/// round until the number needs room.
class _Badge extends StatelessWidget {
  const _Badge({required this.count, required this.size, required this.style});

  final int count;
  final double size;
  final TextStyle style;

  static const Color _red = Color(0xFFFF3B30);

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(minWidth: size, minHeight: size),
    padding: EdgeInsets.symmetric(horizontal: size * 0.28),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: _red,
      borderRadius: BorderRadius.circular(kitStyle.value.pill(size)),
    ),
    child: Text(
      count > 99 ? '99+' : '$count',
      maxLines: 1,
      style: style.copyWith(
        color: const Color(0xFFFFFFFF),
        fontSize: size * 0.52,
        fontWeight: FontWeight.w700,
        height: 1,
      ),
    ),
  );
}

Size _previewSize(Size source, double maxWidth, double maxHeight) {
  final ratio = !source.isEmpty && source.isFinite ? source.aspectRatio : 1.5;
  final height = math.min(maxHeight, maxWidth / ratio);
  return Size(height * ratio, height);
}

/// Top-right close button inside Windows 11 Fluent / Plasma taskbar window
/// thumbnail previews; highlights red (`#c42b1c`) on hover in Windows 11.
class _WindowsPreviewCloseButton extends StatefulWidget {
  const _WindowsPreviewCloseButton({
    required this.onTap,
    this.dangerRed = true,
    this.hitSlop = 0,
  });

  final VoidCallback onTap;
  final bool dangerRed;
  final double hitSlop;

  @override
  State<_WindowsPreviewCloseButton> createState() =>
      _WindowsPreviewCloseButtonState();
}

class _WindowsPreviewCloseButtonState
    extends State<_WindowsPreviewCloseButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final bg = _hovered
        ? (widget.dangerRed
              ? const Color(0xffc42b1c)
              : theme.colors.textPrimary.withValues(alpha: 0.14))
        : const Color(0x00000000);
    final fg = _hovered && widget.dangerRed
        ? const Color(0xffffffff)
        : theme.colors.textSecondary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: widget.hitSlop * 0.4),
          child: Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Icon(Icons.close_rounded, size: 13, color: fg),
          ),
        ),
      ),
    );
  }
}
