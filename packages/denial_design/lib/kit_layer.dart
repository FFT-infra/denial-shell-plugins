import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui show BlendMode;

import 'package:denial_flutter_sdk/effects.dart' show ShellBackdropBlur;
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/models.dart' show DisplayLayout;
import 'package:denial_flutter_sdk/panels.dart';
import 'package:denial_flutter_sdk/popups.dart';
import 'package:denial_flutter_sdk/rendering.dart' show translationOnPixelGrid;
import 'package:denial_flutter_sdk/state.dart'
    show denialBridgeProvider, displayLayoutProvider;
import 'package:denial_flutter_sdk/surfaces.dart' show ShellScaleViewport;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart' show Ticker, TickerProvider;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'glass_card.dart';
import 'kit_material.dart';
import 'kit_motion.dart';
import 'kit_output_target.dart';
import 'kit_panel_place.dart';
import 'kit_pressable.dart' show keyboardInput, watchKitInput;
import 'kit_springs.dart';
import 'kit_style.dart';

export 'kit_panel_place.dart';

/// The popup slot every panel and menu of the shell shares, so opening one
/// closes the other whichever plugin it belongs to.
const String kitPanelKey = 'denial_shell_kit.panel';
const String kitDialogKey = 'denial_shell_kit.dialog';

/// Id of the panel that is open, or null. The items that open panels light
/// up from this.
final ValueNotifier<String?> kitOpenPanel = ValueNotifier<String?>(null);

/// Monitor ID currently hosting [kitOpenPanel], or null when no panel is open.
final ValueNotifier<int?> kitOpenPanelMonitorId = ValueNotifier<int?>(null);

/// Output-scoped map of `monitorId -> openPanelId` so multi-monitor bars and
/// status atoms only highlight on the monitor hosting the active panel.
final ValueNotifier<Map<int, String>> kitOpenPanelsByMonitor =
    ValueNotifier<Map<int, String>>(const <int, String>{});

final KitOutputPanelTracker _kitPanelTracker = KitOutputPanelTracker();

/// Returns the active panel ID on [monitorId], or null when none is open there.
///
/// Falls back to [kitOpenPanel] when the active panel has no monitor tag.
String? kitOpenPanelForMonitor(int monitorId) {
  final tracked = _kitPanelTracker.panelForMonitor(monitorId);
  if (tracked != null) return tracked;
  if (_kitPanelTracker.activeMonitorId == null) return kitOpenPanel.value;
  return null;
}

void _syncKitOpenPanelNotifiers() {
  kitOpenPanel.value = _kitPanelTracker.activePanelId;
  kitOpenPanelMonitorId.value = _kitPanelTracker.activeMonitorId;
  kitOpenPanelsByMonitor.value = _kitPanelTracker.snapshot();
}

/// Answers a press outside an open panel: the action of the shell item under
/// the pointer, or null where there is none. A plugin adds one for the items
/// it draws, so a press on another item switches straight to it, the way a
/// menu bar hands over between titles.
typedef KitPressTarget = VoidCallback? Function(Offset position);

final Set<KitPressTarget> kitPressTargets = <KitPressTarget>{};

/// Answers a secondary (right-click) press outside an open panel: the context
/// action of the shell item under the pointer, or null where there is none.
/// Kept separate from [kitPressTargets] so right-clicking never triggers a
/// primary left-click action while dismissing an open popup.
final Set<KitPressTarget> kitSecondaryPressTargets = <KitPressTarget>{};

final Map<String, KitPressTarget> _keyedPressTargets =
    <String, KitPressTarget>{};
final Map<String, KitPressTarget> _keyedSecondaryPressTargets =
    <String, KitPressTarget>{};

/// Registers a surface-scoped click-through target resolver (A5 primitive) so
/// multi-instance bars, docks, and atoms can hand off popups on single click
/// without colliding or leaking stale callbacks across hot reloads/disposes.
void registerKitPressTarget(
  String key,
  KitPressTarget target, {
  bool secondary = false,
}) {
  if (secondary) {
    _keyedSecondaryPressTargets[key] = target;
  } else {
    _keyedPressTargets[key] = target;
  }
}

/// Unregisters a previously registered surface-scoped target resolver.
void unregisterKitPressTarget(String key, {bool secondary = false}) {
  if (secondary) {
    _keyedSecondaryPressTargets.remove(key);
  } else {
    _keyedPressTargets.remove(key);
  }
}

_KitLayerState? _currentPanel;
final Map<int, _KitLayerState> _currentPanelByMonitor = <int, _KitLayerState>{};
final Map<String, _KitLayerState> _openDialogs = <String, _KitLayerState>{};
final Map<String, ({ShellPopupController controller, int id})>
_kitPopupHandlesByKey = <String, ({ShellPopupController controller, int id})>{};

String? _lastOutsideDismissedPanelId;
int? _lastOutsideDismissedMonitorId;
DateTime _lastOutsideDismissedAt = DateTime.fromMillisecondsSinceEpoch(0);

/// Returns true (and consumes the guard) if [panelId] on [monitorId] was just
/// dismissed by a [ShellOutsidePressScope] pointer-down within the last 250ms,
/// preventing a same-gesture pointer-up on its trigger from immediately
/// reopening the panel.
bool kitConsumeRecentOutsideDismiss(String panelId, [int? monitorId]) {
  if (_lastOutsideDismissedPanelId != panelId) return false;
  if (monitorId != null &&
      _lastOutsideDismissedMonitorId != null &&
      _lastOutsideDismissedMonitorId != monitorId) {
    return false;
  }
  final elapsed = DateTime.now().difference(_lastOutsideDismissedAt);
  _lastOutsideDismissedPanelId = null;
  _lastOutsideDismissedMonitorId = null;
  return elapsed <= const Duration(milliseconds: 250);
}

/// Drives keyboard navigation on the currently active [KitLayer] dialog or
/// panel for developer debug automation (`panelkey <tab|shift-tab|up|down|left|right|enter|space|esc>`).
bool dispatchKitPanelKey(String key) {
  final dialog = _openDialogs.values.isEmpty ? null : _openDialogs.values.last;
  final active = (dialog != null && dialog.mounted) ? dialog : _currentPanel;
  if (active == null || !active.mounted) return false;
  return active.dispatchDebugKey(key);
}

/// The rectangle of [key]'s widget on the screen, once it is laid out.
Rect? kitSceneRect(GlobalKey key) {
  final render = key.currentContext?.findRenderObject();
  if (render is! RenderBox || !render.hasSize) return null;
  return kitScreenRect(render);
}

/// Where [box] is drawn, in the screen's units. The shell may lay a surface
/// out in units of its own and draw it larger, so the size a box has for
/// itself is not the size it takes on the screen.
Rect kitScreenRect(RenderBox box) => MatrixUtils.transformRect(
  box.getTransformTo(null),
  Offset.zero & box.size,
);

/// The units a layer is laid out in. The shell draws itself larger than the
/// screen's scale on some outputs, and a layer follows the output it opens
/// on: it covers that output alone, its origin is the output's corner and one
/// of its units takes [scale] of the screen's.
///
/// Everything that reaches a layer from outside it, an anchor or a pointer
/// position, arrives in the screen's units and is brought over here.
class KitLayerSpace extends InheritedWidget {
  const KitLayerSpace({
    required this.origin,
    required this.scale,
    required super.child,
    super.key,
  });

  /// The output's corner on the screen.
  final Offset origin;
  final double scale;

  static KitLayerSpace? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KitLayerSpace>();

  /// [screen] in the layer of [context]. Outside a layer it stays as it is.
  static Rect rectIn(BuildContext context, Rect screen) =>
      maybeOf(context)?.rect(screen) ?? screen;

  /// The rectangle [box] takes in the layer of [context].
  static Rect boxIn(BuildContext context, RenderBox box) =>
      rectIn(context, kitScreenRect(box));

  Offset point(Offset screen) => (screen - origin) / scale;

  Rect rect(Rect screen) => point(screen.topLeft) & (screen.size / scale);

  @override
  bool updateShouldNotify(KitLayerSpace old) =>
      origin != old.origin || scale != old.scale;
}

/// The output of [layout] a layer near [near] (or explicitly pinned to
/// [monitorId]) opens on, falling back to the main one: its rectangle on
/// [canvas], in the screen's units, and the shell's scale there.
({Rect rect, double scale}) kitOutputAt(
  DisplayLayout? layout,
  Offset? near,
  Rect canvas, {
  int? monitorId,
}) {
  if (layout == null) return (rect: canvas, scale: 1.0);
  var output = layout.mainOutput;
  var matchedByMonitor = false;
  if (monitorId != null) {
    for (final candidate in layout.outputs) {
      if (candidate.monitorId == monitorId) {
        output = candidate;
        matchedByMonitor = true;
        break;
      }
    }
  }
  if (!matchedByMonitor && near != null) {
    for (final candidate in layout.outputs) {
      if (candidate.logicalRect.contains(near)) {
        output = candidate;
        break;
      }
    }
  }
  final rect = output?.logicalRect.intersect(canvas);
  if (output == null || rect == null || rect.isEmpty) {
    return (rect: canvas, scale: 1.0);
  }
  return (rect: rect, scale: layout.shellScaleOf(output.monitorId));
}

/// The rectangle [box] takes in the overlay that entries opened from
/// [context] go to, and that overlay's size. A surface's overlay is laid out
/// in the shell's units like the surface, so a position on the screen is not
/// one in it.
({Rect rect, Size size})? kitOverlayRect(BuildContext context, RenderBox box) {
  final overlay = Overlay.maybeOf(context)?.context.findRenderObject();
  if (overlay is! RenderBox || !overlay.hasSize || !box.hasSize) return null;
  return (
    rect: MatrixUtils.transformRect(
      box.getTransformTo(overlay),
      Offset.zero & box.size,
    ),
    size: overlay.size,
  );
}

/// Lays a layer's content out on one output, in the shell's units there: the
/// output [monitorId] or [near] is on, or the main one.
class _KitLayerOutput extends ConsumerWidget {
  const _KitLayerOutput({
    required this.near,
    required this.child,
    this.monitorId,
  });

  final Offset? near;
  final int? monitorId;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (:rect, :scale) = kitOutputAt(
      ref.watch(displayLayoutProvider),
      near,
      Offset.zero & MediaQuery.sizeOf(context),
      monitorId: monitorId,
    );
    return ValueListenableBuilder<double?>(
      valueListenable: kitShellScale,
      builder: (context, override, _) {
        final effectiveScale = resolveKitScale(scale, override);
        final space = KitLayerSpace(
          origin: rect.topLeft,
          scale: effectiveScale,
          child: KitScaleScope(effectiveScale: effectiveScale, child: child),
        );
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            Positioned.fromRect(
              rect: rect,
              // The viewport tells its child the size it has; at a scale of 1 it
              // steps aside, and the size of one output among several is told
              // here.
              child: (effectiveScale - 1.0).abs() <= 1e-4
                  ? MediaQuery(
                      data: MediaQuery.of(context).copyWith(size: rect.size),
                      child: space,
                    )
                  : ShellScaleViewport(scale: effectiveScale, child: space),
            ),
          ],
        );
      },
    );
  }
}

extension KitEdgeOfPanelEdge on PanelEdge {
  /// The edge a panel opens away from. A hidden bar counts as the top.
  KitEdge get kitEdge => switch (this) {
    PanelEdge.bottom => KitEdge.bottom,
    PanelEdge.left => KitEdge.left,
    PanelEdge.right => KitEdge.right,
    _ => KitEdge.top,
  };
}

/// What a popup's content can reach: its open/close progress and a way to
/// close with the exit animation.
class KitLayer extends InheritedWidget {
  const KitLayer({
    required this.animation,
    required this.dismiss,
    required super.child,
    this.interceptBack,
    this.interceptOutsideTap,
    this.finish,
    super.key,
  });

  final Animation<double> animation;
  final VoidCallback dismiss;

  /// Hands the layer a question it asks before Escape closes it: answering true
  /// means the content stepped back a level itself (left a detail page, ended
  /// an edit) and the layer stays. Null clears it.
  final ValueChanged<bool Function()?>? interceptBack;

  /// Optional outside-tap handler receiving the scene pointer position (or null
  /// for synthetic debug outside-taps). Returning true keeps the layer open
  /// (e.g. stepping back a subpage or absorbing an outer edge-buffer tap).
  final ValueChanged<bool Function(Offset? position)?>? interceptOutsideTap;

  /// Set only on a layer shown with `contentEndsClose`: the content calls it
  /// once its own exit has come to rest, and the layer goes away then.
  final VoidCallback? finish;

  static KitLayer of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KitLayer>()!;

  @override
  bool updateShouldNotify(KitLayer oldWidget) =>
      animation != oldWidget.animation;
}

/// Shows [builder] on its own full-scene layer. The layer runs its own enter
/// and exit animation, so the host's fade is switched off.
///
/// This is the one place the shell's plugins reach the host's popups.
///
/// With [contentEndsClose] the layer outlives its own exit animation and
/// leaves when the content calls [KitLayer.finish]: for content that goes out
/// on a spring, whose length the layer cannot know in advance. A layer whose
/// content never answers still leaves after a moment.
///
/// The content is laid out on one output, the one [near] is on (a point on
/// the screen, usually the middle of what opened the layer) or the main one,
/// and in the shell's units there; see [KitLayerSpace].
void showKitLayer({
  required WidgetRef ref,
  required String keyName,
  required Widget Function(BuildContext context, VoidCallback close) builder,
  String? panelId,
  int? monitorId,
  String? debugLabel,
  Duration open = KitMotion.travel,
  Duration close = KitMotion.layerExit,
  bool dismissOnOutsideTap = true,
  bool passthrough = false,
  bool claimFocusWhenPassthrough = false,
  bool useOutsidePressScope = false,
  bool contentEndsClose = false,
  bool trackDialog = false,
  ShellKeyboardPolicy? keyboardPolicy,
  Color? scrim,
  Offset? near,
}) {
  final layout = ref.read(displayLayoutProvider);
  var resolvedMonitorId = monitorId;
  if (resolvedMonitorId == null && layout != null) {
    if (near != null) {
      for (final candidate in layout.outputs) {
        if (candidate.logicalRect.contains(near)) {
          resolvedMonitorId = candidate.monitorId;
          break;
        }
      }
    }
    resolvedMonitorId ??= layout.mainOutput?.monitorId;
  }
  final controller = ref.read(shellPopupControllerProvider.notifier);
  final prevHandle = _kitPopupHandlesByKey.remove(keyName);
  if (prevHandle != null) {
    try {
      prevHandle.controller.completeClose(prevHandle.id);
    } catch (_) {}
  }
  for (final popup in ref.read(shellPopupControllerProvider)) {
    // Use completeClose so popups replaced before their first frame (e.g. while
    // outputs are powered off) do not remain stuck with closing=true forever.
    if (popup.keyName == keyName) controller.completeClose(popup.id);
  }
  final effectiveKeyboardPolicy =
      keyboardPolicy ??
      (passthrough ? ShellKeyboardPolicy.none : ShellKeyboardPolicy.capture);
  // Denial 0.7.5 ShellOutsidePressScope lets clicks outside non-scrim popovers,
  // menus, and passthrough layers both dismiss the layer and reach their target
  // (application window or another shell control) in a single press.
  final scopedOutside =
      dismissOnOutsideTap &&
      scrim == null &&
      !trackDialog &&
      (passthrough || useOutsidePressScope);
  late final ShellPopupHandle handle;
  handle = controller.show(
    keyName: keyName,
    debugLabel: debugLabel ?? 'Shell ${panelId ?? keyName}',
    dismissPolicy: ShellDismissPolicy.none,
    transitionDuration: Duration.zero,
    barrierColor: Colors.transparent,
    pointerPolicy: (passthrough || scopedOutside)
        ? ShellPointerPolicy.none
        : ShellPointerPolicy.fullScene,
    keyboardPolicy: scopedOutside
        ? ShellKeyboardPolicy.none
        : effectiveKeyboardPolicy,
    builder: (context, popup) => KitThemed(
      child: _KitLayerHost(
        keyName: keyName,
        debugLabel: debugLabel,
        trackDialog: trackDialog,
        scopedOutside: scopedOutside,
        keyboardPolicy: effectiveKeyboardPolicy,
        passthrough: passthrough,
        claimFocus:
            !passthrough ||
            claimFocusWhenPassthrough ||
            effectiveKeyboardPolicy != ShellKeyboardPolicy.none,
        panelId: panelId,
        monitorId: resolvedMonitorId,
        open: open,
        close: close,
        dismissOnOutsideTap: dismissOnOutsideTap,
        contentEndsClose: contentEndsClose,
        scrim: scrim,
        near: near,
        onClosed: () {
          if (_kitPopupHandlesByKey[keyName]?.id == popup.id) {
            _kitPopupHandlesByKey.remove(keyName);
          }
          // _KitLayerHost already completed its own exit animation and
          // transitionDuration is Duration.zero, so completeClose immediately
          // avoids leaving an invisible opaque barrier in ShellPopupHost.
          controller.completeClose(popup.id);
        },
        builder: builder,
      ),
    ),
  );
  _kitPopupHandlesByKey[keyName] = (controller: controller, id: handle.id);
}

class _KitLayerHost extends StatefulWidget {
  const _KitLayerHost({
    required this.keyName,
    required this.debugLabel,
    required this.trackDialog,
    required this.panelId,
    required this.monitorId,
    required this.scopedOutside,
    required this.keyboardPolicy,
    required this.passthrough,
    required this.claimFocus,
    required this.open,
    required this.close,
    required this.dismissOnOutsideTap,
    required this.contentEndsClose,
    required this.scrim,
    required this.near,
    required this.onClosed,
    required this.builder,
  });

  final String keyName;
  final String? debugLabel;
  final bool trackDialog;
  final Offset? near;
  final String? panelId;
  final int? monitorId;
  final bool scopedOutside;
  final ShellKeyboardPolicy keyboardPolicy;
  final bool passthrough;
  final bool claimFocus;
  final Duration open;
  final Duration close;
  final bool dismissOnOutsideTap;
  final bool contentEndsClose;
  final Color? scrim;
  final VoidCallback onClosed;
  final Widget Function(BuildContext context, VoidCallback close) builder;

  @override
  State<_KitLayerHost> createState() => _KitLayerState();
}

class _ClampedLayerAnimation extends Animation<double>
    with AnimationLocalListenersMixin, AnimationLocalStatusListenersMixin {
  _ClampedLayerAnimation({
    required TickerProvider vsync,
    required double value,
    required this.duration,
    required this.reverseDuration,
  }) : _value = value.clamp(0.0, 1.0).toDouble() {
    _ticker = vsync.createTicker(_tick);
  }

  @override
  void didRegisterListener() {}

  @override
  void didUnregisterListener() {}

  late final Ticker _ticker;
  double _value;
  AnimationStatus _status = AnimationStatus.dismissed;
  Duration duration;
  Duration reverseDuration;
  int _direction = 1;
  Duration? _last;
  VoidCallback? _onDismissed;

  @override
  double get value => _value;

  @override
  AnimationStatus get status => _status;

  void _setStatus(AnimationStatus next) {
    if (_status == next) return;
    _status = next;
    notifyStatusListeners(_status);
  }

  void forward() {
    _onDismissed = null;
    if (duration <= Duration.zero) {
      _ticker.stop();
      _value = 1.0;
      _setStatus(AnimationStatus.completed);
      notifyListeners();
      return;
    }
    if (_value >= 1.0) {
      _ticker.stop();
      _value = 1.0;
      _setStatus(AnimationStatus.completed);
      return;
    }
    _direction = 1;
    _setStatus(AnimationStatus.forward);
    _last = null;
    if (!_ticker.isActive) _ticker.start();
  }

  void reverse({VoidCallback? onDismissed}) {
    _onDismissed = onDismissed;
    if (reverseDuration <= Duration.zero || _value <= 0.0) {
      _ticker.stop();
      _value = 0.0;
      _setStatus(AnimationStatus.dismissed);
      notifyListeners();
      final cb = _onDismissed;
      _onDismissed = null;
      cb?.call();
      return;
    }
    _direction = -1;
    _setStatus(AnimationStatus.reverse);
    _last = null;
    if (!_ticker.isActive) _ticker.start();
  }

  void _tick(Duration elapsed) {
    final last = _last;
    _last = elapsed;
    final dt = last == null
        ? 1 / 120
        : ((elapsed - last).inMicroseconds / 1e6).clamp(0.0, 1 / 30);
    final activeDuration = _direction > 0 ? duration : reverseDuration;
    final durSec = activeDuration.inMicroseconds / 1e6;
    if (durSec <= 0) {
      if (_direction > 0) {
        _ticker.stop();
        _value = 1.0;
        _setStatus(AnimationStatus.completed);
        notifyListeners();
      } else {
        _ticker.stop();
        _value = 0.0;
        _setStatus(AnimationStatus.dismissed);
        notifyListeners();
        final cb = _onDismissed;
        _onDismissed = null;
        cb?.call();
      }
      return;
    }
    final next = (_value + _direction * (dt / durSec)).clamp(0.0, 1.0);
    _value = next;
    if (_direction > 0 && next >= 1.0) {
      _value = 1.0;
      _ticker.stop();
      _setStatus(AnimationStatus.completed);
      notifyListeners();
    } else if (_direction < 0 && next <= 0.0) {
      _value = 0.0;
      _ticker.stop();
      _setStatus(AnimationStatus.dismissed);
      notifyListeners();
      final cb = _onDismissed;
      _onDismissed = null;
      cb?.call();
    } else {
      notifyListeners();
    }
  }

  void dispose() {
    _onDismissed = null;
    _ticker.dispose();
    clearListeners();
    clearStatusListeners();
  }
}

class _KitLayerState extends State<_KitLayerHost>
    with SingleTickerProviderStateMixin {
  // The first values apply to the forward() below, before any build. The
  // build method refreshes them from the pace, and the speed setting rebuilds
  // the tree, so a later forward or reverse uses the new multiplier without
  // this state being recreated.
  late final _ClampedLayerAnimation _controller = _ClampedLayerAnimation(
    vsync: this,
    value: 0.005,
    duration: KitMotion.timedNow.duration(widget.open),
    reverseDuration: KitMotion.timedNow.duration(widget.close),
  );
  bool _closing = false;
  bool Function()? _back;
  bool Function(Offset? position)? _outsideTap;
  bool _closed = false;
  Timer? _closeGuard;
  final FocusScopeNode _panelScope = FocusScopeNode(debugLabel: 'kit panel');

  bool _steppedBack() => !_closing && (_back?.call() ?? false);

  bool _steppedOutsideTap([Offset? position]) {
    if (_closing) return false;
    final handler = _outsideTap;
    if (handler != null) return handler(position);
    return _back?.call() ?? false;
  }

  static bool _isEditingText(FocusNode? node) {
    final at = node?.context;
    if (at == null) return false;
    return at.widget is EditableText ||
        at.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  KeyEventResult _onPanelKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (event is KeyDownEvent) {
        if (!_steppedBack()) dismiss();
      }
      return KeyEventResult.handled;
    }
    final primary = FocusManager.instance.primaryFocus;
    final editingText = _isEditingText(primary);
    final target = (primary != null && primary.context != null)
        ? primary
        : _panelScope;
    if (key == LogicalKeyboardKey.tab) {
      keyboardInput.value = true;
      HardwareKeyboard.instance.isShiftPressed
          ? target.previousFocus()
          : target.nextFocus();
      return KeyEventResult.handled;
    }
    final direction = key == LogicalKeyboardKey.arrowLeft
        ? TraversalDirection.left
        : key == LogicalKeyboardKey.arrowRight
        ? TraversalDirection.right
        : key == LogicalKeyboardKey.arrowUp
        ? TraversalDirection.up
        : key == LogicalKeyboardKey.arrowDown
        ? TraversalDirection.down
        : null;
    if (direction == null) return KeyEventResult.ignored;
    // Keep Left / Right for caret motion inside text fields, while letting
    // Up / Down escape single-line inputs in dialogs and popovers.
    if (editingText &&
        (direction == TraversalDirection.left ||
            direction == TraversalDirection.right)) {
      return KeyEventResult.ignored;
    }
    keyboardInput.value = true;
    if (primary == null || primary == _panelScope) {
      if (direction == TraversalDirection.up ||
          direction == TraversalDirection.left) {
        _panelScope.previousFocus();
      } else {
        _panelScope.nextFocus();
      }
      return KeyEventResult.handled;
    }
    if (!target.focusInDirection(direction)) {
      // Fall back to sequential order inside linear vertical popovers so
      // Up/Down still advance cleanly across headers, sections, and lists.
      if (direction == TraversalDirection.down) {
        target.nextFocus();
      } else if (direction == TraversalDirection.up) {
        target.previousFocus();
      }
    }
    return KeyEventResult.handled;
  }

  bool dispatchDebugKey(String key) {
    keyboardInput.value = true;
    final primary = FocusManager.instance.primaryFocus;
    final atRoot = primary == null || primary == _panelScope;
    final target = (primary != null && primary.context != null)
        ? primary
        : _panelScope;
    switch (key) {
      case 'tab':
        target.nextFocus();
        return true;
      case 'shift-tab':
        target.previousFocus();
        return true;
      case 'right':
        return atRoot
            ? _panelScope.nextFocus()
            : target.focusInDirection(TraversalDirection.right);
      case 'left':
        return atRoot
            ? _panelScope.previousFocus()
            : target.focusInDirection(TraversalDirection.left);
      case 'up':
        return atRoot
            ? _panelScope.previousFocus()
            : (target.focusInDirection(TraversalDirection.up) ||
                target.previousFocus());
      case 'down':
        return atRoot
            ? _panelScope.nextFocus()
            : (target.focusInDirection(TraversalDirection.down) ||
                target.nextFocus());
      case 'enter':
        final ctx = FocusManager.instance.primaryFocus?.context;
        if (ctx != null) Actions.maybeInvoke(ctx, const ActivateIntent());
        return true;
      case 'esc':
        if (!_steppedBack()) dismiss();
        return true;
      case 'outside-tap':
        if (!_steppedOutsideTap()) dismiss();
        return true;
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    watchKitInput();
    if (widget.panelId != null) {
      _currentPanel = this;
      final panelId = widget.panelId!;
      final monitorId = widget.monitorId;
      if (monitorId != null) {
        _currentPanelByMonitor[monitorId] = this;
      }
      // The notifier feeds widgets that may be mid-build right now.
      scheduleMicrotask(() {
        final stillOwns = monitorId != null
            ? identical(_currentPanelByMonitor[monitorId], this)
            : identical(_currentPanel, this);
        if (stillOwns && !_released) {
          _kitPanelTracker.setOpen(panelId, monitorId: monitorId);
          _syncKitOpenPanelNotifiers();
        }
      });
    } else if (widget.trackDialog) {
      _openDialogs[widget.keyName] = this;
    }
    // Let frame 0 mount, lay out, and submit its initial shaders/backdrop at
    // alpha ~0.004 before ticking the clamped clock so Frame 1 starts at
    // the beginning of the curve without skipping on heavy shader compilation.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_closing) _controller.forward();
    });
  }

  bool _released = false;

  @override
  void dispose() {
    if (_openDialogs[widget.keyName] == this) {
      _openDialogs.remove(widget.keyName);
    }
    _closeGuard?.cancel();
    _release();
    if (!_closed) {
      _closed = true;
      final onClosed = widget.onClosed;
      Timer.run(() {
        try {
          onClosed();
        } catch (_) {}
      });
    }
    _panelScope.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _release() {
    if (_released) return;
    _released = true;
    final wasCurrent = identical(_currentPanel, this);
    if (wasCurrent) {
      _currentPanel = null;
    }
    final panelId = widget.panelId;
    final monitorId = widget.monitorId;
    final ownsMonitorSlot =
        monitorId != null && identical(_currentPanelByMonitor[monitorId], this);
    if (ownsMonitorSlot) {
      _currentPanelByMonitor.remove(monitorId);
    }
    if (panelId == null) return;
    if (monitorId != null && !ownsMonitorSlot) return;
    if (monitorId == null && !wasCurrent) return;
    scheduleMicrotask(() {
      if (monitorId != null && _currentPanelByMonitor.containsKey(monitorId)) {
        return;
      }
      if (monitorId == null && _currentPanel != null) {
        return;
      }
      _kitPanelTracker.clear(panelId: panelId, monitorId: monitorId);
      _syncKitOpenPanelNotifiers();
    });
  }

  void dismiss() {
    if (_closing) return;
    _closing = true;
    _release();
    if (widget.scopedOutside && mounted) {
      setState(() {});
    }
    if (widget.contentEndsClose) {
      // The content's exit decides; the guard only covers content that never
      // reports back.
      _closeGuard = Timer(const Duration(seconds: 3), _finish);
      _controller.reverse();
      return;
    }
    _controller.reverse(onDismissed: _finish);
  }

  void _onOutsideScopePress() {
    if (_closing) return;
    if (_steppedOutsideTap()) return;
    final panelId = widget.panelId;
    if (panelId != null) {
      _lastOutsideDismissedPanelId = panelId;
      _lastOutsideDismissedMonitorId = widget.monitorId;
      _lastOutsideDismissedAt = DateTime.now();
    }
    dismiss();
  }

  void _finish() {
    if (!_closing || _closed || !mounted) return;
    _closed = true;
    _closeGuard?.cancel();
    widget.onClosed();
  }

  void _outside(PointerDownEvent event) {
    final isMouse = event.kind == PointerDeviceKind.mouse;
    final isSecondary =
        isMouse && (event.buttons & kSecondaryMouseButton) != 0;
    final isPrimary =
        !isMouse || (event.buttons & kPrimaryMouseButton) != 0;
    VoidCallback? target;
    if (isSecondary) {
      for (final resolve in _keyedSecondaryPressTargets.values) {
        target = resolve(event.position);
        if (target != null) break;
      }
      if (target == null) {
        for (final resolve in kitSecondaryPressTargets) {
          target = resolve(event.position);
          if (target != null) break;
        }
      }
    } else if (isPrimary) {
      for (final resolve in _keyedPressTargets.values) {
        target = resolve(event.position);
        if (target != null) break;
      }
      if (target == null) {
        for (final resolve in kitPressTargets) {
          target = resolve(event.position);
          if (target != null) break;
        }
      }
    }
    if (target == null && _steppedOutsideTap(event.position)) return;
    dismiss();
    target?.call();
  }

  @override
  Widget build(BuildContext context) {
    final pace = KitMotion.timed(context);
    _controller
      ..duration = pace.duration(widget.open)
      ..reverseDuration = pace.duration(widget.close);
    if (widget.scopedOutside) {
      Widget layerChild = KitLayer(
        animation: _controller,
        dismiss: dismiss,
        interceptBack: (handler) => _back = handler,
        interceptOutsideTap: (handler) => _outsideTap = handler,
        finish: widget.contentEndsClose ? _finish : null,
        child: _KitLayerOutput(
          near: widget.near,
          monitorId: widget.monitorId,
          child: Builder(
            builder: (context) => widget.builder(context, dismiss),
          ),
        ),
      );
      if (widget.claimFocus) {
        layerChild = FocusScope(
          node: _panelScope,
          autofocus: true,
          onKeyEvent: _onPanelKey,
          child: FocusTraversalGroup(child: layerChild),
        );
      }
      return ShellOutsidePressScope(
        debugLabel:
            widget.debugLabel ?? 'KitLayer ${widget.panelId ?? widget.keyName}',
        active: !_closing,
        keyboardPolicy: widget.keyboardPolicy,
        onOutsidePress: _onOutsideScopePress,
        child: layerChild,
      );
    }
    if (widget.passthrough) {
      final layerChild = KitLayer(
        animation: _controller,
        dismiss: dismiss,
        interceptBack: (handler) => _back = handler,
        interceptOutsideTap: (handler) => _outsideTap = handler,
        finish: widget.contentEndsClose ? _finish : null,
        child: _KitLayerOutput(
          near: widget.near,
          monitorId: widget.monitorId,
          child: Builder(
            builder: (context) => widget.builder(context, dismiss),
          ),
        ),
      );
      if (!widget.claimFocus) return layerChild;
      return FocusScope(
        node: _panelScope,
        autofocus: true,
        onKeyEvent: _onPanelKey,
        child: FocusTraversalGroup(child: layerChild),
      );
    }
    final scrim = widget.scrim;
    return FocusScope(
      node: _panelScope,
      autofocus: true,
      onKeyEvent: _onPanelKey,
      child: FocusTraversalGroup(
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: widget.dismissOnOutsideTap ? _outside : null,
              child: scrim == null
                  ? const SizedBox.expand()
                  : FadeTransition(
                      opacity: _controller,
                      child: ColoredBox(color: scrim),
                    ),
            ),
            KitLayer(
              animation: _controller,
              dismiss: dismiss,
              interceptBack: (handler) => _back = handler,
              interceptOutsideTap: (handler) => _outsideTap = handler,
              finish: widget.contentEndsClose ? _finish : null,
              child: _KitLayerOutput(
                near: widget.near,
                monitorId: widget.monitorId,
                child: Builder(
                  builder: (context) => widget.builder(context, dismiss),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// How a panel is drawn: a menu is the lighter kind, fading in place, and a
/// popover grows out of the item that opened it.
enum KitPanelKind { menu, popover }

/// Opens one panel at a time, placed from the item that opened it and the
/// edge its host sits on; see [kitPanelPlace]. Asking for the panel that is
/// open closes it.
///
/// [anchor] is where the item is on the screen, as [kitSceneRect] gives it.
void showKitPanel({
  required WidgetRef ref,
  required String panelId,
  required Rect? anchor,
  required KitEdge edge,
  required double hostExtent,
  required double gap,
  required double radius,
  required double width,
  required Widget Function(BuildContext context, VoidCallback close) builder,
  int? monitorId,
  KitPanelKind kind = KitPanelKind.popover,
  KitPanelAlign align = KitPanelAlign.anchorCenter,
  double alignOffset = 0,
  bool glass = true,
  bool frameless = false,
  Color? fill,
  String? debugLabel,
  Size? bead,
  bool cornerOrigin = false,
  bool? fadeOnly,
  Duration? openDuration,
  Duration? closeDuration,
  double settleDrop = 6,
}) {
  if (closeKitPanel(panelId, monitorId)) return;
  if (kitConsumeRecentOutsideDismiss(panelId, monitorId)) return;
  final menu = kind == KitPanelKind.menu;
  showKitLayer(
    ref: ref,
    keyName: kitPanelKey,
    panelId: panelId,
    monitorId: monitorId,
    debugLabel: debugLabel,
    open: openDuration ?? (menu ? KitMotion.tap : KitMotion.enter),
    close: closeDuration ?? (menu ? KitMotion.ease : KitMotion.fill),
    useOutsidePressScope: true,
    near: anchor?.center,
    builder: (context, close) => KitPanelFrame(
      anchor: anchor,
      edge: edge,
      hostExtent: hostExtent,
      gap: gap,
      radius: radius,
      width: width,
      kind: kind,
      align: align,
      alignOffset: alignOffset,
      glass: glass,
      frameless: frameless,
      fill: fill,
      bead: bead,
      cornerOrigin: cornerOrigin,
      fadeOnly: fadeOnly,
      settleDrop: settleDrop,
      child: builder(context, close),
    ),
  );
}

/// Closes the open panel with its exit animation. With [panelId], only when
/// that is the panel open. Answers whether a panel was closed.
bool closeKitPanel([String? panelId, int? monitorId]) {
  final current = _currentPanel;
  if (current == null) return false;
  if (panelId != null && current.widget.panelId != panelId) return false;
  if (monitorId != null &&
      current.widget.monitorId != null &&
      current.widget.monitorId != monitorId) {
    return false;
  }
  current.dismiss();
  return true;
}

/// Closes an open dialog registered under [keyName] (with exit animation).
bool closeKitDialog(String keyName) {
  final current = _openDialogs[keyName];
  if (current == null) return false;
  current.dismiss();
  return true;
}

/// Immediately removes any [showKitLayer] entry registered under [keyName]
/// from `ShellPopupHost` without requiring a live `WidgetRef`, making it safe
/// to call from `State.dispose()` or timer fallbacks.
bool forceCloseKitLayer(String keyName) {
  final dialog = _openDialogs.remove(keyName);
  dialog?._closeGuard?.cancel();
  dialog?._release();
  if (dialog != null) dialog._closed = true;
  final entry = _kitPopupHandlesByKey.remove(keyName);
  if (entry == null) return dialog != null;
  Timer.run(() {
    try {
      entry.controller.completeClose(entry.id);
    } catch (_) {}
  });
  return true;
}

/// Returns whether a tracked dialog registered under [keyName] is currently open
/// and not already dismissing.
bool isKitDialogOpen(String keyName) {
  final current = _openDialogs[keyName];
  return current != null && current.mounted && !current._closing;
}

/// Returns whether ANY blocking (non-passthrough) tracked shell dialog is
/// currently open and active.
bool hasAnyKitDialogOpen() => _openDialogs.values.any(
  (d) => d.mounted && !d._closing && !d.widget.passthrough,
);

/// Closes all currently open tracked dialogs (with exit animation).
void closeAllKitDialogs() {
  for (final dialog in List<_KitLayerState>.of(_openDialogs.values)) {
    dialog.dismiss();
  }
}

/// A window in the middle of the screen: an about box, a password prompt, a
/// plugin's settings.
void showKitDialog({
  required WidgetRef ref,
  required Widget Function(BuildContext context, VoidCallback close) builder,
  double width = 420,
  double radius = 26,
  Color? fill,
  double minOpacity = 0.90,
  String keyName = kitDialogKey,
  String? debugLabel,
  bool dismissOnOutsideTap = true,
  bool closeOpenPanel = true,
  bool passthrough = false,
  bool captureKeyboardWhenActive = false,
  ShellKeyboardPolicy? keyboardPolicy,
  Alignment alignment = Alignment.center,
  EdgeInsets insetPadding = const EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 32,
  ),
}) {
  if (closeOpenPanel) closeKitPanel();
  final clientPresses = passthrough && captureKeyboardWhenActive
      ? ref
            .read(denialBridgeProvider)
            .shellActions
            .where((event) => event.action.name == 'clientPointerPressed')
      : null;
  showKitLayer(
    ref: ref,
    keyName: keyName,
    debugLabel: debugLabel,
    open: KitMotion.enterLarge,
    close: KitMotion.fill,
    dismissOnOutsideTap: dismissOnOutsideTap,
    passthrough: passthrough,
    claimFocusWhenPassthrough: captureKeyboardWhenActive,
    keyboardPolicy:
        keyboardPolicy ??
        (passthrough ? ShellKeyboardPolicy.none : ShellKeyboardPolicy.capture),
    trackDialog: true,
    builder: (context, close) => KitWindow(
      width: width,
      radius: radius,
      fill: fill,
      minOpacity: minOpacity,
      alignment: alignment,
      insetPadding: insetPadding,
      passthrough: passthrough,
      captureKeyboardWhenActive: captureKeyboardWhenActive,
      debugLabel: debugLabel,
      clientPointerPresses: clientPresses,
      child: builder(context, close),
    ),
  );
}

/// The enter/exit motion shared by popovers and windows: the card grows out
/// of [alignment] on the look's spring and goes back the same way. A new
/// direction keeps the velocity, so a popup closed while it opens turns round
/// without a jump. The fade belongs to [KitCard], because a backdrop blur has
/// to be faded by the blur itself.
class KitSwell extends StatefulWidget {
  const KitSwell({
    required this.alignment,
    required this.child,
    this.fadeOnly = false,
    this.slideOnly = false,
    this.bead,
    this.settleDrop = 6,
    super.key,
  });

  final Alignment alignment;
  final bool fadeOnly;

  /// When true, uses a 1:1 pixel-aligned translation instead of scale transforms
  /// so frameless Liquid Glass modules keep live backdrop blur on every frame.
  final bool slideOnly;

  /// The share of its size the card starts from, in place of the look's.
  final Size? bead;
  final double settleDrop;
  final Widget child;

  @override
  State<KitSwell> createState() => _KitSwellState();
}

class _KitSwellState extends State<KitSwell>
    with SingleTickerProviderStateMixin {
  late final KitSpring _grow = KitSpring(0, KitStyle.denial.panelGrow);
  late final KitSprings _springs = KitSprings(this, <KitSpring>[_grow]);
  Animation<double>? _layer;
  bool _started = false;

  /// How far a card travels under a look whose panels slide in.
  static const double _slide = 18;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final layer = KitLayer.of(context).animation;
    if (layer != _layer) {
      _layer?.removeStatusListener(_onStatus);
      _layer = layer..addStatusListener(_onStatus);
    }
    if (!_started) {
      _started = true;
      if (layer.status == AnimationStatus.reverse) {
        _head(false);
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _layer?.status != AnimationStatus.reverse) _head(true);
        });
      }
    }
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.reverse) _head(false);
    if (status == AnimationStatus.forward) _head(true);
  }

  void _head(bool open) {
    final style = KitStyle.of(context);
    _grow
      ..tune(open ? style.panelGrow : style.panelShrink)
      ..target = open ? 1 : 0;
    _springs.kick(reduceMotion: KitMotion.reduced(context));
  }

  @override
  void dispose() {
    _layer?.removeStatusListener(_onStatus);
    _springs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.fadeOnly) return widget.child;
    final style = KitStyle.of(context);
    final bead = widget.bead ?? style.panelBead;
    // A card that names its own bead grows from it whatever the look.
    final entry = widget.bead != null ? KitPanelEntry.grow : style.entry;
    if (!widget.slideOnly && entry == KitPanelEntry.fade) return widget.child;
    return AnimatedBuilder(
      animation: _springs,
      builder: (context, child) {
        final grown = _grow.value;
        if (widget.slideOnly) {
          return Transform.translate(
            offset: translationOnPixelGrid(
              Offset(0, widget.alignment.y * 8 * (1 - grown)),
              devicePixelRatio: MediaQuery.maybeDevicePixelRatioOf(context),
            ),
            child: child,
          );
        }
        switch (entry) {
          case KitPanelEntry.slide:
            // From the side the card hangs by, the way it opens.
            return Transform.translate(
              offset: Offset(
                widget.alignment.x * _slide * (1 - grown),
                widget.alignment.y * _slide * (1 - grown),
              ),
              child: child,
            );
          case KitPanelEntry.zoom:
            final least = math.min(bead.width, bead.height);
            return Transform.scale(
              scale: least + (1 - least) * grown,
              child: child,
            );
          case KitPanelEntry.grow || KitPanelEntry.fade:
            final scaled = Transform.scale(
              alignment: widget.alignment,
              scaleX: bead.width + (1 - bead.width) * grown,
              scaleY: bead.height + (1 - bead.height) * grown,
              child: child,
            );
            if (widget.bead == null) return scaled;
            return Transform.translate(
              offset: translationOnPixelGrid(
                Offset(0, widget.alignment.y * widget.settleDrop * (1 - grown)),
                devicePixelRatio: MediaQuery.maybeDevicePixelRatioOf(context),
              ),
              child: scaled,
            );
        }
      },
      child: widget.child,
    );
  }
}

/// The card every popup draws on: continuous corners, backdrop blur, a
/// hairline and a soft shadow. Inside a [KitLayer] it fades with the layer.
class KitCard extends StatelessWidget {
  const KitCard({
    required this.radius,
    required this.child,
    this.fill,
    this.elevation = 1,
    this.minOpacity = 0,
    this.tier = KitTier.popover,
    super.key,
  });

  final double radius;
  final Color? fill;
  final double elevation;

  /// See [GlassCard.minOpacity] and [GlassCard.tier].
  final double minOpacity;
  final KitTier tier;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final layer = context.dependOnInheritedWidgetOfExactType<KitLayer>();
    final together =
        context.dependOnInheritedWidgetOfExactType<_KitCardGroupMarker>() !=
        null;
    return GlassCard(
      radius: radius,
      fill: fill,
      elevation: elevation,
      minOpacity: minOpacity,
      tier: tier,
      grouped: together,
      fade: together || layer == null ? null : _KitCardFade(layer.animation),
      child: child,
    );
  }
}

/// Applies [KitMotion.out] when opening and a steady linear fade when closing
/// so popovers dissolve out cleanly right from the first frame instead of
/// dwelling at high opacity.
class _KitCardFade extends Animation<double> with AnimationWithParentMixin<double> {
  _KitCardFade(this.parent);

  @override
  final Animation<double> parent;

  @override
  double get value => status == AnimationStatus.reverse
      ? parent.value
      : KitMotion.out.transform(parent.value);
}

/// Cards below move as one body, the way a column of notifications slides
/// in. They share a single backdrop and skip their own fade: a column of
/// cards that each read the screen back and fade on their own costs a frame's
/// budget several times over.
class KitCardGroup extends StatelessWidget {
  const KitCardGroup({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final translucent = context.shellTheme.effectivePanelOpacity < 1;
    // Stagecraft 0.7+ zero-draw BackdropGroup frost anchor: keeps the shared
    // group frost stable across animated card additions/slides without extra
    // draw cost (BlendMode.dst writes zero pixels).
    final content = translucent
        ? Stack(
            fit: StackFit.passthrough,
            clipBehavior: Clip.none,
            children: <Widget>[
              const Positioned(
                left: 0,
                top: 0,
                width: 1,
                height: 1,
                child: IgnorePointer(
                  child: ShellBackdropBlur(
                    grouped: true,
                    blur: true,
                    blendMode: ui.BlendMode.dst,
                    child: SizedBox.expand(),
                  ),
                ),
              ),
              child,
            ],
          )
        : child;
    return BackdropGroup(child: _KitCardGroupMarker(child: content));
  }
}

class _KitCardGroupMarker extends InheritedWidget {
  const _KitCardGroupMarker({required super.child});

  @override
  bool updateShouldNotify(_KitCardGroupMarker old) => false;
}

/// A centred window. Drag it by a [KitWindowHandle], or anywhere while the
/// Super key is held.
class KitWindow extends StatefulWidget {
  const KitWindow({
    required this.width,
    required this.child,
    this.radius = 26,
    this.fill,
    this.minOpacity = 0.90,
    this.alignment = Alignment.center,
    this.insetPadding = const EdgeInsets.symmetric(
      horizontal: 16,
      vertical: 32,
    ),
    this.passthrough = false,
    this.captureKeyboardWhenActive = false,
    this.debugLabel,
    this.clientPointerPresses,
    super.key,
  });

  final double width;
  final Widget child;
  final double radius;
  final Color? fill;
  final double minOpacity;
  final Alignment alignment;
  final EdgeInsets insetPadding;
  final bool passthrough;
  final bool captureKeyboardWhenActive;
  final String? debugLabel;
  final Stream<Object?>? clientPointerPresses;

  @override
  State<KitWindow> createState() => KitWindowState();
}

class KitWindowState extends State<KitWindow> {
  Offset _offset = Offset.zero;
  bool _super = false;
  late bool _keyboardCaptured =
      widget.passthrough && widget.captureKeyboardWhenActive;
  StreamSubscription<Object?>? _clientPressSub;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    _super = HardwareKeyboard.instance.isMetaPressed;
    if (widget.passthrough && widget.captureKeyboardWhenActive) {
      _clientPressSub = widget.clientPointerPresses?.listen((_) {
        _releaseKeyboard();
      });
      kitOpenPanel.addListener(_onPanelChanged);
    }
  }

  @override
  void dispose() {
    _clientPressSub?.cancel();
    if (widget.passthrough && widget.captureKeyboardWhenActive) {
      kitOpenPanel.removeListener(_onPanelChanged);
    }
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  void _onPanelChanged() {
    if (kitOpenPanel.value != null) {
      _releaseKeyboard();
    }
  }

  bool get isKeyboardCaptured =>
      !widget.passthrough ||
      !widget.captureKeyboardWhenActive ||
      _keyboardCaptured;

  void _releaseKeyboard() {
    if (!mounted || !_keyboardCaptured) return;
    setState(() => _keyboardCaptured = false);
  }

  void activateKeyboard() {
    if (!mounted) return;
    if (widget.passthrough &&
        widget.captureKeyboardWhenActive &&
        !_keyboardCaptured) {
      setState(() => _keyboardCaptured = true);
    }
    // Only request scope focus when focus is currently outside this window;
    // unconditionally calling requestFocus() on every PointerDown steals
    // primaryFocus away from descendant TextFields and key handlers!
    final scope = FocusScope.of(context);
    if (!scope.hasFocus) {
      scope.requestFocus();
    }
  }

  bool _onKey(KeyEvent event) {
    final held = HardwareKeyboard.instance.isMetaPressed;
    if (held != _super && mounted) setState(() => _super = held);
    return false;
  }

  void moveBy(Offset delta) {
    final scene = MediaQuery.sizeOf(context);
    setState(() {
      _offset = Offset(
        (_offset.dx + delta.dx).clamp(-scene.width / 2, scene.width / 2),
        (_offset.dy + delta.dy).clamp(-scene.height / 2, scene.height / 2),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final scene = MediaQuery.sizeOf(context);
    return Padding(
      padding: widget.insetPadding,
      child: Align(
        alignment: widget.alignment,
        child: Transform.translate(
          offset: translationOnPixelGrid(
            _offset,
            devicePixelRatio: MediaQuery.maybeDevicePixelRatioOf(context),
          ),
          child: KitSwell(
            alignment: widget.alignment,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: math.min(
                  widget.width,
                  math.max(120.0, scene.width - widget.insetPadding.horizontal),
                ),
                maxHeight: math.max(
                  120.0,
                  scene.height - widget.insetPadding.vertical,
                ),
              ),
            child: Builder(
              builder: (context) {
                final cardBody = Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: widget.passthrough
                      ? (_) => activateKeyboard()
                      : null,
                  onPointerMove: _super
                      ? (event) => moveBy(event.localDelta)
                      : null,
                  child: MouseRegion(
                    cursor: _super ? SystemMouseCursors.move : MouseCursor.defer,
                    child: Builder(
                      builder: (context) {
                        final theme = context.shellTheme;
                        final style = KitStyle.of(context);
                        final resolvedFill =
                            widget.fill ??
                            (theme.brightness == Brightness.light && !style.flat
                                ? const Color(0xebffffff)
                                : null);
                        return KitCard(
                          radius: widget.radius,
                          fill: resolvedFill,
                          elevation: 1.15,
                          // Windows hold text over whatever is behind them, so
                          // they stay denser than a popup while staying bright.
                          minOpacity: widget.minOpacity,
                          child: IgnorePointer(
                            ignoring: _super,
                            child: widget.child,
                          ),
                        );
                      },
                    ),
                  ),
                );
                if (!widget.passthrough) return cardBody;
                return ShellInputRegion(
                  debugLabel: widget.debugLabel ?? 'KitWindow',
                  pointerPolicy: ShellPointerPolicy.childBounds,
                  keyboardPolicy: _keyboardCaptured
                      ? ShellKeyboardPolicy.capture
                      : ShellKeyboardPolicy.none,
                  observeClientPointerPresses: widget.captureKeyboardWhenActive,
                  child: cardBody,
                );
              },
            ),
          ),
        ),
      ),
    ),
    );
  }
}

/// A strip of a [KitWindow] that drags the window.
class KitWindowHandle extends StatelessWidget {
  const KitWindowHandle({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanUpdate: (details) => context
          .findAncestorStateOfType<KitWindowState>()
          ?.moveBy(
            // The pointer moves in screen units, the window in the layer's.
            details.delta / (KitLayerSpace.maybeOf(context)?.scale ?? 1),
          ),
      child: child,
    );
  }
}

/// Draws a panel's card where [kitPanelPlace] puts it.
class KitPanelFrame extends StatelessWidget {
  const KitPanelFrame({
    required this.anchor,
    required this.edge,
    required this.hostExtent,
    required this.gap,
    required this.radius,
    required this.width,
    required this.child,
    this.kind = KitPanelKind.popover,
    this.align = KitPanelAlign.anchorCenter,
    this.alignOffset = 0,
    this.glass = true,
    this.frameless = false,
    this.fill,
    this.bead,
    this.cornerOrigin = false,
    this.fadeOnly,
    this.settleDrop = 6,
    super.key,
  });

  /// See [KitSwell.bead].
  final Size? bead;

  /// Grows out of the panel's corner on the anchor's side, not out of the
  /// anchor's own position along the edge.
  final bool cornerOrigin;
  final bool? fadeOnly;
  final double settleDrop;

  /// Where the item that opened the panel is on the screen.
  final Rect? anchor;
  final KitEdge edge;
  final double hostExtent;
  final double gap;
  final double radius;
  final double width;
  final KitPanelKind kind;
  final KitPanelAlign align;
  final double alignOffset;
  final bool glass;

  /// When true, omits the outer [KitCard] slab so modular panels (macOS 26
  /// floating Control Centre) render each module as its own glass block.
  final bool frameless;
  final Color? fill;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final scene = MediaQuery.sizeOf(context);
    final menu = kind == KitPanelKind.menu;
    final screenAnchor = this.anchor;
    final anchor = screenAnchor == null
        ? null
        : KitLayerSpace.rectIn(context, screenAnchor);
    final place = kitPanelPlace(
      sceneWidth: scene.width,
      sceneHeight: scene.height,
      edge: edge,
      hostExtent: hostExtent,
      gap: gap,
      width: width,
      align: align,
      alignOffset: alignOffset,
      anchorLeft: anchor?.left,
      anchorTop: anchor?.top,
      anchorRight: anchor?.right,
      anchorBottom: anchor?.bottom,
    );
    final style = KitStyle.of(context);
    final dark = theme.brightness == Brightness.dark;
    final tier = menu ? KitTier.menu : KitTier.popover;
    final isMacLiquid = glass &&
        style.surfaceMode == KitSurfaceMode.liquidGlass &&
        !style.usesSystemGlass;
    final cardColor =
        fill ??
        (isMacLiquid
            ? (dark ? const Color(0xff1c1c1e) : const Color(0xffffffff))
            : glass
            ? theme.panelColor(theme.colors.panelBackground)
            : theme.panelColor(theme.colors.surfaceContainer));
    final double panelMinOpacity = !glass
        ? 0
        : isMacLiquid
        ? kitResolveEffectiveMacLiquidGlass(tier, dark: dark).fillOpacity
        : (dark ? 0.56 : 0.65);

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Positioned(
          left: place.left,
          right: place.right,
          width: width,
          top: place.top,
          bottom: place.bottom,
          child: Align(
            alignment: place.bottom != null
                ? Alignment.bottomCenter
                : Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: place.maxHeight.clamp(120.0, scene.height),
              ),
              child: KitSwell(
                alignment: Alignment(
                  cornerOrigin ? (place.originX < 0 ? -1 : 1) : place.originX,
                  place.originY,
                ),
                fadeOnly: fadeOnly ?? menu,
                slideOnly: frameless && bead == null,
                bead: bead,
                settleDrop: settleDrop,
                child: ShellInputRegion(
                  debugLabel: 'KitPanelFrame',
                  pointerPolicy: ShellPointerPolicy.childBounds,
                  child: frameless
                      ? child
                      : Listener(
                          behavior: HitTestBehavior.opaque,
                          child: KitCard(
                            radius: radius,
                            fill: cardColor,
                            minOpacity: panelMinOpacity,
                            elevation: menu ? 0.7 : 1,
                            tier: menu ? KitTier.menu : KitTier.popover,
                            child: child,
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
