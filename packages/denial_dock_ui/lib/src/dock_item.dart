import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:denial_design/kit_l10n.dart' show kitIsChinese, kitLocaleOverride;
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_pressable.dart';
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
import 'package:material_ui/material_ui.dart';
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
import 'dock_finder_icon.dart';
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
part 'dock_item_motion.dart';
part 'dock_item_badge.dart';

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
    this.multiWindowDots = false,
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
    this.onToggleAudioMute,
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
    this.metaClickAction = DockModifierClickAction.showInFiles,
    this.hotkeyAction = DockHotkeyAction.activate,
    this.distinctFocusedIndicator = true,
    this.outputs = const <({int monitorId, String name})>[],
    this.workspaceByWindowId = const <int, int>{},
    this.onActivateWindow,
    this.onMoveToWorkspace,
    this.onMoveToOutput,
    this.onForceQuit,
    this.onHideOthers,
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
  final bool multiWindowDots;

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

  /// Optional native single-app audio mute callback invoked when tapping the
  /// Dock audio indicator badge.
  final VoidCallback? onToggleAudioMute;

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
  final DockModifierClickAction metaClickAction;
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
  final VoidCallback? onHideOthers;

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
  int _previewHoverDepth = 0;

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

  /// The desktop file's actions, read when the menu first opens (and reloaded
  /// if the active UI locale changes).
  List<DesktopAction>? _desktopActions;
  String? _desktopActionsLocale;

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
      case DockClickKind.activate || DockClickKind.raiseAll:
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
      _desktopActionsLocale = null;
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
                      alpha: math.max(
                        dark ? 0.85 : 0.78,
                        widget.metrics.markerAlphaFor(
                          dark: dark,
                          front: focusedIndicator,
                        ),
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
                        _buildAnimatedIconSlot(
                          context,
                          theme: theme,
                          colors: colors,
                          size: size,
                          active: active,
                          inactivePin: inactivePin,
                          liquid: liquid,
                          title: title,
                          attentionPresentation: attentionPresentation,
                          taskbarAmber: taskbarAmber,
                          offset: offset,
                          progress: progress,
                          muted: muted,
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

  void _refreshItemState(VoidCallback fn) => setState(fn);
}
