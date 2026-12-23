import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_layer.dart'
    show kitOpenPanel, kitPressTargets, kitSceneRect;
import 'package:denial_design/kit_store.dart';
import 'package:denial_flutter_sdk/drops.dart' show ApplicationDrop;
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_sdk/system.dart' show BatteryStatus;
import 'package:denial_services/mic_watch.dart';
import 'package:denial_services/night_light.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_settings.dart';
import '../debug_remote.dart';
import '../surface/shell_drag_handle.dart' show ShellDragYieldScope;
import '../surface/shell_notification_banner_host.dart'
    show selectLiveNotificationForIsland;
import '../surface/shell_top_right_stack.dart' show shellMountedIslands;
import 'island_body.dart';
import 'island_chrome.dart';
import 'island_drop_shelf.dart';
import 'island_face.dart';
import 'island_gestures.dart';
import 'island_hud_controller.dart';
import 'island_lyric_source.dart';
import 'island_motion.dart';
import 'island_shape.dart';
import 'island_skin.dart';
import 'island_springs.dart';
import 'island_subline.dart';
import 'island_timer.dart';

export 'island_hud_controller.dart'
    show
        defaultIslandHomeActions,
        ensureIslandHomeActionsLoaded,
        islandHomeActionCatalog,
        islandHomeActions,
        islandHomeModuleId,
        setIslandHomeActions,
        setIslandHomeModuleId;

/// How far below the bar the island may grow; the bar's surface reserves it.
const double islandReach = 240;

const String _islandHideWhenIdleStoreKey = 'islandHideWhenIdle';

/// When `true`, the Dynamic Island hides its resting black capsule whenever no
/// live activity, HUD, notification, or expanded card is active ("Activity
/// Only" mode), letting users keep a pure macOS menu bar at idle.
final ValueNotifier<bool> kitIslandHideWhenIdle = ValueNotifier<bool>(
  kitStore.read()[_islandHideWhenIdleStoreKey] == true,
);

void setKitIslandHideWhenIdle(bool hide) {
  if (kitIslandHideWhenIdle.value == hide) return;
  kitIslandHideWhenIdle.value = hide;
  kitStore.put(_islandHideWhenIdleStoreKey, hide);
}

/// The island. It lives in the bar and grows in place: the same black shape
/// is the resting pill, the compact activity, and the open panel.
///
/// The outline (width, height, corner) runs on one set of springs that keep
/// their velocity when the target changes; what is inside crosses over on a
/// spring of its own, so the shape leads and the content follows.
class Island extends ConsumerStatefulWidget {
  const Island({
    required this.services,
    required this.monitorId,
    required this.settings,
    required this.height,
    required this.reserved,
    this.workspace,
    this.workspaceWidth = 0,
    this.timeLabel = '',
    this.dateLabel = '',
    this.dateLabelFor,
    this.onControlCenter,
    this.onNotifications,
    this.subline,
    this.notch = false,
    this.toggleSignal,
    this.backgroundOpacity,
    this.customBorderRadius,
    this.showSpectrum = true,
    super.key,
  });

  final ShellServices services;
  final int monitorId;
  final BarSettings settings;
  final double height;

  /// Receives the width the bar should keep clear for the compact pill.
  final ValueNotifier<double> reserved;
  final Widget? workspace;
  final double workspaceWidth;

  /// What the home card shows and opens. When [timeLabel] is empty, the home
  /// card watches [services.clock] directly so clock ticks never rebuild the
  /// entire top bar.
  final String timeLabel;
  final String dateLabel;
  final String Function(BuildContext context, DateTime now)? dateLabelFor;
  final VoidCallback? onControlCenter;
  final VoidCallback? onNotifications;

  /// A second line for the playback card. Left null, the card shows the
  /// lyrics found on this machine for the track; see [IslandLyricSource].
  final IslandSubline? subline;
  final bool notch;

  /// Fires when an external action/hotkey asks to expand or collapse the island.
  final Listenable? toggleSignal;

  /// Optional explicit fill opacity override for this Island instance.
  final double? backgroundOpacity;

  /// Optional independent 4-corner border radius clip.
  final BorderRadius? customBorderRadius;

  /// Whether the compact/track equalizer spectrum animates inside this Island.
  final bool showSpectrum;

  @override
  ConsumerState<Island> createState() => _IslandState();
}

class _IslandState extends ConsumerState<Island> with TickerProviderStateMixin {
  final IslandEngine _engine = IslandEngine();
  final IslandLyricSource _lyrics = IslandLyricSource();
  final IslandLyricSource _localLyrics = IslandLyricSource(allowOnline: false);
  final IslandTransitionTracker _transitions = IslandTransitionTracker();
  late final IslandSpringRig _rig = IslandSpringRig(this);
  late final IslandHudController _hud = IslandHudController(
    isMounted: () => mounted,
    onShow: _show,
    onSync: _sync,
    onSetOpen: _setOpen,
    onTurn: _turn,
    onRequestState: _requestState,
    onHudEdgeBump: (dir, fresh) => _rig.onHudEdgeBump(context, dir, fresh),
    onHudEdgeRelease: () => _rig.onHudEdgeRelease(context),
    getHudEdgeTarget: () => _rig.hudEdge.target,
  );
  late final IslandGestureController _gestures = IslandGestureController(
    isMounted: () => mounted,
    getContext: () => context,
    getRef: () => ref,
    getSettings: () => widget.settings,
    getBarHeight: () => widget.height,
    getSkin: () => _skin,
    getEngine: () => _engine,
    getRig: () => _rig,
    getCardSize: _cardSize,
    onSync: _sync,
    onSetOpen: _setOpen,
    onTakeKeys: _takeKeys,
    onTurn: _turn,
    onRequestState: _requestState,
  );

  Timer? _deadline;
  Timer? _progress;
  Timer? _clock;
  Timer? _mediaPauseGrace;
  StreamSubscription<Object?>? _outside;
  StreamSubscription<Offset>? _externalDragCursorSub;
  ValueListenable<Object?>? _externalDrag;
  bool _externalDragActive = false;
  bool _externalDragNear = false;
  bool _internalDropDragActive = false;
  bool _internalDropNear = false;
  bool _internalDropHovered = false;
  final GlobalKey _islandDropKey = GlobalKey(debugLabel: 'island_drop_shelf');

  IslandKind _bubble = IslandKind.media;
  IslandKind _bubbleLeft = IslandKind.media;
  IslandSkin _skin = IslandSkin.plain;
  int _progressCount = 1;
  bool _noticeAnswers = false;
  bool _wasPlaying = false;
  bool _mediaGraceActive = false;

  ShellServices get _services => widget.services;
  DateTime get _now => DateTime.now();

  void _requestState() {
    if (mounted) setState(() {});
  }

  Size _cardSize(IslandKind kind) => islandCardSize(
    kind,
    progressCount: _progressCount,
    noticeAnswers: _noticeAnswers,
  );

  @override
  void initState() {
    super.initState();
    shellMountedIslands.register(widget.monitorId);
    _hud.init();
    kitOpenPanel.addListener(_onPanel);
    kitIslandHideWhenIdle.addListener(_requestState);
    widget.toggleSignal?.addListener(_onToggleSignal);
    islandHomeActions.addListener(_requestState);
    islandDropShelf.addListener(_requestState);
    NightLight.enabled.addListener(_requestState);
    final drag = ref.read(denialBridgeProvider).shellDrops.drag;
    _externalDrag = drag;
    _externalDragActive = drag.value != null;
    drag.addListener(_onExternalDragChanged);
    if (_externalDragActive) _startExternalDragCursorWatch();
    shellCrossSurfaceDragBus.addListener(_onInternalDragChanged);
    _registerIslandDropTarget();
    islandTimer.addListener(_onTimer);
    micWatch.addListener(_onMic);
    _lyrics.line.addListener(_onCompactLyric);
    _localLyrics.line.addListener(_onCompactLyric);
    debugCommand.addListener(_debug);
    _rig.shape.onRest = () {
      if (!_rig.cardBuilt || _engine.expanded || _gestures.dragFrom != null) {
        return;
      }
      scheduleMicrotask(() {
        if (mounted && !_engine.expanded) setState(() {});
      });
    };
    GestureBinding.instance.pointerRouter.addGlobalRoute(_gestures.anyPointer);
    kitPressTargets.add(_pressTarget);
    _outside = ref
        .read(denialBridgeProvider)
        .shellActions
        .where((event) => event.action.name == 'clientPointerPressed')
        .listen((_) => _gestures.pressedOutside());
  }

  @override
  void didUpdateWidget(covariant Island oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.monitorId != oldWidget.monitorId) {
      shellMountedIslands.unregister(oldWidget.monitorId);
      shellMountedIslands.register(widget.monitorId);
    }
    if (widget.toggleSignal != oldWidget.toggleSignal) {
      oldWidget.toggleSignal?.removeListener(_onToggleSignal);
      widget.toggleSignal?.addListener(_onToggleSignal);
    }
    _gestures.didUpdateSettings(
      oldWidget.settings,
      widget.settings,
      expanded: _engine.expanded,
    );
  }

  void _onToggleSignal() {
    if (mounted) _setOpen(!_engine.expanded);
  }

  void _onCompactLyric() {
    if (!mounted || !widget.settings.islandCompactLyrics || _engine.expanded) {
      return;
    }
    setState(() {});
  }

  @override
  void dispose() {
    shellMountedIslands.unregister(widget.monitorId);
    _hud.dispose();
    _gestures.dispose();
    widget.toggleSignal?.removeListener(_onToggleSignal);
    _lyrics.line.removeListener(_onCompactLyric);
    _localLyrics.line.removeListener(_onCompactLyric);
    _lyrics.dispose();
    _localLyrics.dispose();
    kitOpenPanel.removeListener(_onPanel);
    kitIslandHideWhenIdle.removeListener(_requestState);
    islandHomeActions.removeListener(_requestState);
    islandDropShelf.removeListener(_requestState);
    _externalDrag?.removeListener(_onExternalDragChanged);
    _externalDragCursorSub?.cancel();
    _externalDragCursorSub = null;
    shellCrossSurfaceDragBus.removeListener(_onInternalDragChanged);
    shellCrossSurfaceDragBus.unregisterTarget(
      'island.shelf:${widget.monitorId}',
    );
    NightLight.enabled.removeListener(_requestState);
    islandTimer.removeListener(_onTimer);
    micWatch.removeListener(_onMic);
    debugCommand.removeListener(_debug);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(
      _gestures.anyPointer,
    );
    kitPressTargets.remove(_pressTarget);
    _clock?.cancel();
    _outside?.cancel();
    _deadline?.cancel();
    _progress?.cancel();
    _mediaPauseGrace?.cancel();
    _rig.dispose();
    super.dispose();
  }

  bool _isPointNearTopIsland(Offset pt) {
    final rect = kitSceneRect(_islandDropKey);
    if (rect != null) {
      final zone = Rect.fromLTRB(
        rect.left - 140,
        rect.top - 24,
        rect.right + 140,
        rect.bottom + 110,
      );
      return zone.contains(pt);
    }
    return pt.dy <= 130.0;
  }

  void _startExternalDragCursorWatch() {
    _externalDragCursorSub ??= ref
        .read(denialBridgeProvider)
        .cursorPositions
        .listen((pt) {
          if (!mounted || !_externalDragActive) return;
          final near = _isPointNearTopIsland(pt);
          if (near != _externalDragNear) {
            setState(() => _externalDragNear = near);
          }
        });
  }

  void _onExternalDragChanged() {
    final active = _externalDrag?.value != null;
    if (active == _externalDragActive || !mounted) return;
    if (active) {
      _startExternalDragCursorWatch();
      setState(() => _externalDragActive = true);
    } else {
      _externalDragCursorSub?.cancel();
      _externalDragCursorSub = null;
      setState(() {
        _externalDragActive = false;
        _externalDragNear = false;
      });
    }
  }

  void _onInternalDragChanged() {
    final payload = shellCrossSurfaceDragBus.activePayload;
    final pt = shellCrossSurfaceDragBus.pointer;
    final active =
        payload != null &&
        payload.sourceSurfaceId != 'island.shelf' &&
        (payload.kind == ShellDragPayloadKind.file ||
            payload.kind == ShellDragPayloadKind.dockFile ||
            payload.kind == ShellDragPayloadKind.text);
    final hovered =
        shellCrossSurfaceDragBus.hover?.targetSurfaceId == 'island.shelf' &&
        shellCrossSurfaceDragBus.hover?.monitorId == widget.monitorId;
    final near =
        active &&
        (hovered ||
            (pt != null && _isPointNearTopIsland(Offset(pt.dx, pt.dy))));
    if (active == _internalDropDragActive &&
        near == _internalDropNear &&
        hovered == _internalDropHovered) {
      return;
    }
    if (mounted) {
      setState(() {
        _internalDropDragActive = active;
        _internalDropNear = near;
        _internalDropHovered = hovered;
      });
    }
  }

  void _registerIslandDropTarget() {
    shellCrossSurfaceDragBus.registerTarget(
      'island.shelf:${widget.monitorId}',
      ShellCrossSurfaceDropTarget(
        surfaceId: 'island.shelf',
        zone: 'drop_shelf',
        monitorId: widget.monitorId,
        priority: 40,
        accepts: (payload) =>
            payload.sourceSurfaceId != 'island.shelf' &&
            (payload.kind == ShellDragPayloadKind.file ||
                payload.kind == ShellDragPayloadKind.dockFile ||
                payload.kind == ShellDragPayloadKind.text),
        hitTest: (pos, payload) {
          final rect = kitSceneRect(_islandDropKey);
          if (rect == null || !rect.inflate(18).contains(Offset(pos.dx, pos.dy))) {
            return null;
          }
          return ShellDropHover(
            targetSurfaceId: 'island.shelf',
            targetZone: 'drop_shelf',
            monitorId: widget.monitorId,
            action: ShellDropAction.stash,
          );
        },
        onDrop: (payload, hover) => _handleInternalDrop(payload),
      ),
    );
  }

  void _handleInternalDrop(ShellDragPayload payload) {
    final int added;
    final paths = payload.filePaths;
    if (paths.isNotEmpty) {
      added = islandDropShelf.stashPaths(paths);
    } else if (payload.textPayload != null) {
      added = islandDropShelf.stashText(payload.textPayload!);
    } else {
      added = 0;
    }
    if (added <= 0 || !mounted) return;
    KitHaptics.click();
    _openHomeShelf();
  }

  void _openHomeShelf() {
    _engine.homeCard = true;
    if (!_engine.expanded) {
      _setOpen(true);
    }
    _engine.showPage(IslandKind.home);
    _sync();
  }

  void _handleExternalDrop(ApplicationDrop drop) {
    final added = islandDropShelf.stashDrop(drop);
    if (added <= 0 || !mounted) return;
    KitHaptics.click();
    _openHomeShelf();
  }

  void _onPanel() {
    if (kitOpenPanel.value != null) _setOpen(false);
  }

  void _debug() => _hud.handleDebugCommand(debugWords(), widget.settings);
  void _onMic() => _hud.handleMicChanged(context, widget.settings);
  void _onTimer() => _hud.handleTimerChanged(context, widget.settings);

  void _sync() {
    _deadline?.cancel();
    final next = _engine.nextDeadline;
    if (next != null) {
      final wait = next.difference(_now);
      _deadline = Timer(wait.isNegative ? Duration.zero : wait, () {
        _engine.tick(_now);
        _sync();
      });
    }
    final open = _engine.expanded;
    final needsProgress = open && _engine.card == IslandKind.media;
    if (needsProgress != (_progress != null)) {
      _progress?.cancel();
      _progress = needsProgress
          ? Timer.periodic(const Duration(seconds: 1), (_) => _requestState())
          : null;
    }
    if (!open && _gestures.focus.hasFocus) _gestures.focus.unfocus();
    _requestState();
  }

  void _setOpen(bool open, {bool pinned = true}) {
    _gestures.intent?.cancel();
    _gestures.leave?.cancel();
    if (open) {
      if (kitOpenPanel.value != null || !_engine.canExpand) return;
      if (!_engine.expanded) _gestures.openedAt = _now;
      _rig.pull = Offset.zero;
      _engine.expand(pinned: pinned);
      if (pinned) _takeKeys();
      _gestures.dwell?.cancel();
      _gestures.dwelt = false;
    } else {
      if (!_engine.expanded) return;
      _engine.collapse(_now);
      if (_gestures.hovered) _gestures.armDwell();
    }
    _sync();
  }

  VoidCallback? _pressTarget(Offset position) =>
      mounted &&
          !_gestures.yields(engine: _engine, settings: widget.settings) &&
          _engine.canExpand &&
          _gestures.within(position)
      ? () => _setOpen(true)
      : null;

  void _takeKeys() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _engine.pinned) _gestures.focus.requestFocus();
    });
  }

  void _show(IslandKind kind, String id, Duration hold) {
    _engine.show(kind, id, hold, _now);
    _sync();
  }

  void _turn(int step) {
    if (step == 0 || !_engine.cycle(step)) return;
    _transitions.pageTurn = step;
    _sync();
  }

  double get _rest =>
      _skin.rest(widget.height) * widget.settings.islandWidth / 100;

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    final baseSkin = IslandSkin.of(context, notch: widget.notch);
    _skin = widget.backgroundOpacity == null
        ? baseSkin
        : IslandSkin(
            style: baseSkin.style,
            fill: baseSkin.fill.withValues(
              alpha: widget.backgroundOpacity!.clamp(0.0, 1.0).toDouble(),
            ),
            ink: baseSkin.ink,
            dim: baseSkin.dim,
            faint: baseSkin.faint,
            plate: baseSkin.plate,
            edge: baseSkin.edge,
            edgeWidth: baseSkin.edgeWidth,
            shadow: baseSkin.shadow,
            accent: baseSkin.accent,
            onAccent: baseSkin.onAccent,
            controlLine: baseSkin.controlLine,
            pours: baseSkin.pours,
          );
    _hud.skin = _skin;
    _hud.attachListeners(
      context,
      ref,
      services: _services,
      settings: settings,
      monitorId: widget.monitorId,
      engine: _engine,
    );
    final plugged = _hud.checkBatteryState(ref, _services, settings);
    final feel = IslandFeel.of(_skin.style);
    final playback = ref.watch(_services.media).value;
    _syncLiveSources(playback, settings);

    final progress = islandLauncherProgress(ref);
    if (progress.isNotEmpty) _progressCount = progress.length;
    final recording = ref.watch(
      screenRecordingProvider.select((state) => state.recording),
    );
    _hud.recordingSince = recording ? (_hud.recordingSince ?? _now) : null;
    _updateEngineAndClock(playback, progress, recording, settings);

    final notifSlice = ref.watch(
      desktopNotificationsProvider.select(
        (s) => (
          active: s.active,
          queue: s.bannerQueue,
          pending: s.pendingDismissals,
          dnd: s.doNotDisturb,
        ),
      ),
    );
    final note = selectLiveNotificationForIsland(
      active: notifSlice.active,
      bannerQueue: notifSlice.queue,
      pendingDismissals: notifSlice.pending,
      doNotDisturb: notifSlice.dnd,
      barSettings: settings,
    );
    if (note != null) _noticeAnswers = islandNoticeAnswers(note).isNotEmpty;
    final battery = ref.watch(_services.battery);
    final kind = _engine.kind;
    final compactLyric = _activeCompactLyric(playback, settings);
    final label = resolveIslandCompactLabel(
      kind: kind,
      compactLyric: compactLyric,
      playback: playback,
      note: note,
      hud: _hud,
      now: _now,
    );
    final anyDropNear =
        (_externalDragActive && _externalDragNear) ||
        (_internalDropDragActive && _internalDropNear);
    final idleHidden =
        kitIslandHideWhenIdle.value &&
        kind == IslandKind.home &&
        !_engine.expanded &&
        !anyDropNear &&
        !islandDropShelf.isNotEmpty &&
        _gestures.dragFrom == null &&
        widget.workspace == null;
    final baseCompact = idleHidden
        ? 0.0
        : computeIslandCompactWidth(
            context,
            kind: kind,
            label: label,
            rest: _rest,
            settings: settings,
            hasWorkspace: widget.workspace != null,
            workspaceWidth: widget.workspaceWidth,
            notch: widget.notch,
            statusDetail: _hud.statusDetail,
            compactLyric: compactLyric,
          );
    final compact = anyDropNear && !_engine.expanded
        ? math.max(baseCompact, 148.0)
        : baseCompact;
    final beside = _syncSideBubbles(compact, settings);
    if (idleHidden) {
      return const SizedBox.shrink();
    }

    final open = _engine.card;
    if (open != null) _gestures.card = open;
    final yields = _gestures.yields(engine: _engine, settings: settings);
    _rig.aimShape(
      context,
      compactWidth: compact,
      barHeight: widget.height,
      feelStyle: feel,
      skin: _skin,
      engine: _engine,
      cardSizeOf: _cardSize,
      dragging: _gestures.dragFrom != null,
    );
    _rig.aimFeel(
      context,
      feelStyle: feel,
      settings: settings,
      engine: _engine,
      bubbles: beside.length,
      hovered: _gestures.hovered,
      pressed: _gestures.pressed,
      yields: yields,
      onNewsWhileHovered: () => _gestures.news = true,
    );

    final faceKey = switch (kind) {
      IslandKind.media when compactLyric.isNotEmpty => 'media/lyrics',
      IslandKind.track => 'track/$label',
      _ => '${kind.name}/${_engine.transient?.id ?? ''}',
    };
    _transitions.update(
      kind: kind,
      faceKey: faceKey,
      card: _gestures.card,
      pages: _engine.pages,
      trackTurn: _hud.trackTurn,
    );

    final cardSize = _cardSize(_gestures.card);
    final faceLayer = _buildFaceLayer(
      kind,
      faceKey,
      label,
      settings,
      playback,
      note,
      battery,
      progress,
    );
    final cardLayer = _buildCardLayer(
      settings,
      cardSize,
      playback,
      note,
      battery,
      plugged,
      progress,
    );
    final rightBubble = _buildBubbleLayer(_bubble, playback, progress);
    final leftBubble = _buildBubbleLayer(_bubbleLeft, playback, progress);
    final pages = _engine.pages;
    final swipes =
        settings.islandSwipe &&
        (_engine.expanded ? pages.length > 1 : _engine.live.length > 1);
    final canDismissTransient = !swipes && _engine.transient != null;

    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[_rig.shape, _rig.feel]),
      builder: (context, _) {
        final tc = islandOpenShare(_rig.h.value, widget.height, cardSize.height);
        final coverKind = tc > 0 ? _gestures.card : kind;
        return ShellDragYieldScope(
          surfaceId: 'island.shelf',
          yieldOpacity: 0.16,
          onDropDismiss: () => _setOpen(false),
          child: IslandCapsuleShell(
          barHeight: widget.height,
          compactWidth: compact,
          cardSize: cardSize,
          rig: _rig,
          gestures: _gestures,
          skin: _skin,
          settings: settings,
          notch: widget.notch,
          expanded: _engine.expanded,
          pinned: _engine.pinned,
          yields: yields,
          canExpand: _engine.canExpand,
          overWorkspaces:
              _engine.kind == IslandKind.home && widget.workspace != null,
          hasCover:
              coverKind == IslandKind.media || coverKind == IslandKind.track,
          inlineCoverActive:
              _gestures.card == IslandKind.media &&
              tc >= 0.995 &&
              _gestures.dragFrom == null,
          coverUrl: playback?.artUrl ?? '',
          playing: playback?.playing ?? false,
          swipes: swipes,
          canDismissTransient: canDismissTransient,
          faceLayer: faceLayer,
          cardLayer: cardLayer,
          rightBubble: rightBubble,
          leftBubble: leftBubble,
          customBorderRadius: widget.customBorderRadius,
          onScroll: (signal) => _hud.handleScroll(
            signal,
            ref: ref,
            services: _services,
            settings: settings,
            monitorId: widget.monitorId,
            engine: _engine,
            yields: yields,
            hasWorkspace: widget.workspace != null,
          ),
          onPinPreview: () {
            if (!_engine.expanded || _engine.pinned) return;
            _engine.pin();
            _takeKeys();
            _sync();
          },
          onCollapseTap: () => _setOpen(false),
          onExternalDrop: _handleExternalDrop,
          dropTargetKey: _islandDropKey,
          dropHighlight: _internalDropHovered,
          dropPromptActive: anyDropNear && !_engine.expanded,
          onDragSpringOpen: _openHomeShelf,
          onHorizontalDragEnd: swipes || canDismissTransient
              ? (d) => _gestures.handleHorizontalDragEnd(
                  d,
                  swipes: swipes,
                  canDismissTransient: canDismissTransient,
                  note: note,
                )
              : null,
        ),
        );
      },
    );
  }

  void _syncLiveSources(MprisPlaybackState? playback, BarSettings settings) {
    final wantLyrics =
        settings.activityMedia &&
        widget.subline == null &&
        settings.islandLyricsEnabled;
    _lyrics.follow(wantLyrics && settings.islandOnlineLyrics ? playback : null);
    _localLyrics.follow(
      wantLyrics && !settings.islandOnlineLyrics ? playback : null,
    );
    final playing = playback?.playing ?? false;
    final mediaAvailable = playback?.available ?? false;
    if (playing) {
      _mediaPauseGrace?.cancel();
      _mediaPauseGrace = null;
      _mediaGraceActive = false;
      _wasPlaying = true;
    } else if (_wasPlaying && mediaAvailable && settings.activityMedia) {
      _wasPlaying = false;
      _mediaGraceActive = true;
      _mediaPauseGrace?.cancel();
      _mediaPauseGrace = Timer(IslandMetrics.mediaPauseGrace, () {
        _mediaPauseGrace = null;
        if (!mounted || !_mediaGraceActive) return;
        _mediaGraceActive = false;
        _sync();
      });
    } else if (!mediaAvailable || !settings.activityMedia) {
      _mediaPauseGrace?.cancel();
      _mediaPauseGrace = null;
      _mediaGraceActive = false;
      _wasPlaying = false;
    }
  }

  void _updateEngineAndClock(
    MprisPlaybackState? playback,
    Map<String, double> progress,
    bool recording,
    BarSettings settings,
  ) {
    final mediaAvailable = playback?.available ?? false;
    final mediaOpen = _engine.card == IslandKind.media && mediaAvailable;
    _engine
      ..homeCard = settings.islandHome
      ..setMedia(
        settings.activityMedia &&
            ((playback?.playing ?? false) || mediaOpen || _mediaGraceActive),
      )
      ..setLive(
        IslandKind.progress,
        settings.activityProgress && progress.isNotEmpty,
      )
      ..setLive(IslandKind.timer, settings.activityTimer && islandTimer.active)
      ..setLive(IslandKind.recording, settings.activityRecording && recording);
    final ticking = recording || (islandTimer.active && !islandTimer.paused);
    if (ticking != (_clock != null)) {
      _clock?.cancel();
      _clock = ticking
          ? Timer.periodic(const Duration(seconds: 1), (_) => _requestState())
          : null;
    }
  }

  String _activeCompactLyric(
    MprisPlaybackState? playback,
    BarSettings settings,
  ) {
    if (!settings.islandCompactLyrics ||
        !settings.islandLyricsEnabled ||
        !(playback?.playing ?? false)) {
      return '';
    }
    final source = settings.islandOnlineLyrics ? _lyrics : _localLyrics;
    return (widget.subline?.line.value ?? source.line.value ?? '').trim();
  }

  List<IslandKind> _syncSideBubbles(double compact, BarSettings settings) {
    final beside = settings.islandSplit
        ? _engine.bubbles
        : const <IslandKind>[];
    if (beside.isNotEmpty) _bubble = beside.first;
    if (beside.length > 1) _bubbleLeft = beside[1];
    final reserve =
        compact +
        (beside.isEmpty ? 0 : (widget.height + IslandMetrics.gap) * 2);
    if (widget.reserved.value != reserve) {
      scheduleMicrotask(() => widget.reserved.value = reserve);
    }
    return beside;
  }

  Widget _buildFaceLayer(
    IslandKind kind,
    String faceKey,
    String label,
    BarSettings settings,
    MprisPlaybackState? playback,
    DesktopNotification? note,
    BatteryStatus battery,
    Map<String, double> progress,
  ) {
    return IslandFaceLayer(
      faceKey: faceKey,
      faceFrom: _transitions.faceFrom,
      face: IslandCompactFace(
        kind: kind,
        label: label,
        height: widget.height,
        skin: _skin,
        services: _services,
        notch: widget.notch,
        notchText: resolveIslandNotchText(settings),
        workspace: widget.workspace,
        playback: playback,
        note: note,
        battery: battery,
        progress: progress,
        hovered: _gestures.hovered,
        showSpectrum: widget.showSpectrum,
        hud: _hud,
        hudEdgeRepaint: _rig.feel,
        hudEdgeBumpOf: () => _rig.hudEdge.value,
        onStartHudScrub: (dx, width) => _hud.startHudScrub(
          ref,
          _services,
          settings,
          widget.monitorId,
          _engine,
          dx,
          width,
        ),
        onUpdateHudScrub: (dx, width) => _hud.updateHudScrub(
          ref,
          _services,
          settings,
          widget.monitorId,
          dx,
          width,
        ),
        onEndHudScrub: () =>
            _hud.endHudScrub(ref, _services, widget.monitorId, _engine),
        onDismissNotice: note == null
            ? null
            : () {
                ref
                    .read(desktopNotificationsProvider.notifier)
                    .hideBanner(note.id);
                _engine.end(IslandKind.notice, _now, id: '${note.id}');
                _sync();
              },
      ),
    );
  }

  Widget? _buildCardLayer(
    BarSettings settings,
    Size cardSize,
    MprisPlaybackState? playback,
    DesktopNotification? note,
    BatteryStatus battery,
    bool plugged,
    Map<String, double> progress,
  ) {
    final showCard =
        _engine.expanded ||
        _gestures.dragFrom != null ||
        _rig.content.value > 0.001;
    _rig.cardBuilt = showCard;
    if (!showCard) return null;
    final pages = _engine.pages;
    return IslandCardLayer(
      card: _gestures.card,
      cardFrom: _transitions.cardFrom,
      pages: pages,
      onPickPage: (index) {
        _engine.showPage(pages[index]);
        _sync();
      },
      body: IslandExpandedBody(
        card: _gestures.card,
        skin: _skin,
        services: _services,
        monitorId: widget.monitorId,
        settings: settings,
        hud: _hud,
        playback: playback,
        note: note,
        battery: battery,
        plugged: plugged,
        progress: progress,
        timeLabel: widget.timeLabel,
        dateLabel: widget.dateLabel,
        dateLabelFor: widget.dateLabelFor,
        workspace: widget.workspace,
        onControlCenter: widget.onControlCenter,
        onNotifications: widget.onNotifications,
        subline: widget.subline,
        lyrics: _lyrics,
        localLyrics: _localLyrics,
        coverRepaint: _rig.shape,
        showInlineCover: () =>
            _gestures.card == IslandKind.media &&
            islandOpenShare(_rig.h.value, widget.height, cardSize.height) >=
                0.995 &&
            _gestures.dragFrom == null,
        onClose: () => _setOpen(false),
        onDismissNotice: (noteId) {
          _setOpen(false);
          _engine.end(IslandKind.notice, _now, id: '$noteId');
          _sync();
        },
        onRequestState: _requestState,
      ),
    );
  }

  Widget _buildBubbleLayer(
    IslandKind bubble,
    MprisPlaybackState? playback,
    Map<String, double> progress,
  ) {
    return IslandBubbleLayer(
      kind: bubble,
      height: widget.height,
      skin: _skin,
      playback: playback,
      progress: progress,
      onPick: () {
        _engine.pick(bubble);
        _sync();
      },
    );
  }
}
