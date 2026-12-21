import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/panels.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_springs.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellCrossSurfaceDropTarget,
        ShellDragPayload,
        ShellDragPayloadKind,
        ShellDropAction,
        ShellDropHover,
        shellCrossSurfaceDragBus;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_panel.dart';
import 'bar_settings.dart';
import 'package:denial_design/kit_typography.dart';
import 'debug_remote.dart';
import 'workspace_overview.dart';
import 'workspace_overview_layout.dart';

IndicatorMetrics _metricsFor(
  BarWorkspaceStyle style, {
  WorkspaceLabelStyle? indicatorStyle,
  bool gnome = false,
}) {
  final effective =
      indicatorStyle ??
      (style == BarWorkspaceStyle.numbers
          ? WorkspaceLabelStyle.numbers
          : WorkspaceLabelStyle.dots);
  return switch (effective) {
    WorkspaceLabelStyle.dots =>
      gnome ? const IndicatorMetrics.gnome() : const IndicatorMetrics.dots(),
    WorkspaceLabelStyle.numbers ||
    WorkspaceLabelStyle.pills => const IndicatorMetrics.numbers(),
    WorkspaceLabelStyle.roman => const IndicatorMetrics.roman(),
    WorkspaceLabelStyle.kanji => const IndicatorMetrics.kanji(),
  };
}

/// Length of the indicator along the bar, so a host can size itself first.
double workspacesExtent(
  int count,
  BarWorkspaceStyle style, {
  bool gnome = false,
  WorkspaceLabelStyle? indicatorStyle,
  bool showEmpty = true,
  Set<int> occupied = const <int>{},
  int active = 1,
}) {
  final visibleCount = showEmpty
      ? count
      : visibleWorkspacesFor(
          count,
          active,
          occupied,
          showEmpty: false,
        ).length;
  return _metricsFor(
    style,
    indicatorStyle: indicatorStyle,
    gnome: gnome,
  ).extent(visibleCount);
}

/// The workspace indicator. The current space is a droplet that slides
/// between the marks and stretches on the way; spaces with windows are
/// solid, empty ones are hollow. Tap a mark to go there, tap the current
/// one, hold or right-click for the overview, scroll or swipe to step.
class BarWorkspaces extends ConsumerStatefulWidget {
  const BarWorkspaces({
    required this.services,
    required this.monitorId,
    required this.ink,
    required this.settings,
    this.vertical = false,
    this.side = PanelEdge.top,
    this.barHeight = 28,
    super.key,
  });

  final ShellServices services;
  final int monitorId;
  final Color ink;
  final BarSettings settings;
  final bool vertical;
  final PanelEdge side;
  final double barHeight;

  @override
  ConsumerState<BarWorkspaces> createState() => _BarWorkspacesState();
}

class _BarWorkspacesState extends ConsumerState<BarWorkspaces>
    with SingleTickerProviderStateMixin {
  // The droplet's front runs ahead and its back follows, so it stretches
  // while it travels. A look that is not liquid moves both ends as one.
  static const KitSpringTuning _lead = KitSpringTuning(560, 0.82);
  static const KitSpringTuning _follow = KitSpringTuning(200, 0.78);

  final GlobalKey _key = GlobalKey();
  final Map<int, GlobalKey> _pillKeys = <int, GlobalKey>{};
  late final KitSpring _head = KitSpring(0, _lead);
  late final KitSpring _tail = KitSpring(0, _follow);
  late final KitSprings _springs = KitSprings(this, <KitSpring>[
    _head,
    _tail,
  ], tolerance: 0.002);

  Timer? _intent;
  Timer? _dragSpringTimer;
  Timer? _internalSpringTick;
  DateTime? _internalSpringStartedAt;
  StreamSubscription<Offset>? _cursorSub;
  StreamSubscription<Offset>? _dragCursorSub;
  ValueListenable<Object?>? _dragListenable;
  WorkspaceHoverSession? _hoverSession;
  DateTime _lastStep = DateTime(0);
  double _swiped = 0;
  bool _pointerOverStrip = false;
  int? _hoveredWorkspace;
  int? _dragHoveredWorkspace;
  int? _dragSpringTarget;

  String get _busTargetKey =>
      'bar.workspaces:${widget.monitorId}:${identityHashCode(this)}';

  @override
  void initState() {
    super.initState();
    debugCommand.addListener(_debug);
    kitOpenPanel.addListener(_panelChanged);
    kitPressTargets.add(_pressTargetAt);
    final drag = ref.read(denialBridgeProvider).shellDrops.drag;
    _dragListenable = drag;
    drag.addListener(_onExternalDragChanged);
    if (drag.value != null) _onExternalDragChanged();
    shellCrossSurfaceDragBus.addListener(_onInternalBusDragChanged);
    _registerWindowDropTarget();
  }

  void _registerWindowDropTarget() {
    shellCrossSurfaceDragBus.registerTarget(
      _busTargetKey,
      ShellCrossSurfaceDropTarget(
        surfaceId: 'bar.workspaces',
        zone: 'workspaces',
        monitorId: widget.monitorId,
        priority: 35,
        accepts: (payload) =>
            payload.kind == ShellDragPayloadKind.window &&
            payload.windowIds.isNotEmpty,
        hitTest: (pos, payload) {
          final ws = _workspaceAtScenePoint(Offset(pos.dx, pos.dy));
          if (ws == null) return null;
          final zh = mounted && kitIsChinese(context);
          return ShellDropHover(
            targetSurfaceId: 'bar.workspaces',
            targetZone: 'workspace:$ws',
            insertIndex: ws,
            monitorId: widget.monitorId,
            action: ShellDropAction.switchWorkspace,
            actionLabel: zh ? '移至工作区 $ws' : 'Move to Space $ws',
          );
        },
        onDrop: _handleWindowDropOnWorkspace,
      ),
    );
  }

  int? _workspaceAtScenePoint(Offset globalPos) {
    final rect = kitSceneRect(_key);
    if (rect == null || !rect.inflate(10).contains(globalPos)) return null;
    final box = _key.currentContext?.findRenderObject();
    if (box is! RenderBox ||
        !box.hasSize ||
        rect.width <= 0 ||
        rect.height <= 0) {
      return null;
    }
    final local = Offset(
      ((globalPos.dx - rect.left) / rect.width * box.size.width).clamp(
        0.0,
        box.size.width,
      ),
      ((globalPos.dy - rect.top) / rect.height * box.size.height).clamp(
        0.0,
        box.size.height,
      ),
    );
    final status = ref.read(widget.services.workspace(widget.monitorId));
    if (status.count <= 0) return null;
    return _workspaceAtLocal(local, status);
  }

  void _handleWindowDropOnWorkspace(
    ShellDragPayload payload,
    ShellDropHover hover,
  ) {
    final targetWs = hover.insertIndex;
    if (targetWs == null || targetWs <= 0) return;
    final bridge = ref.read(denialBridgeProvider);
    final shell = ref.read(shellControllerProvider);
    final ids = payload.windowIds.toSet();
    var moved = 0;
    for (final w in shell.openAppWindows) {
      if (!ids.contains(w.windowId) && !ids.contains(w.objectId)) continue;
      bridge.moveWindowToWorkspace(
        w,
        monitorId: widget.monitorId,
        workspaceId: targetWs,
        follow: false,
      );
      moved++;
    }
    if (moved > 0) {
      KitHaptics.click();
    }
  }

  void _onInternalBusDragChanged() {
    if (!mounted) return;
    final payload = shellCrossSurfaceDragBus.activePayload;
    final pt = shellCrossSurfaceDragBus.pointer;
    if (payload == null || pt == null) {
      if (_dragListenable?.value == null) {
        _cancelInternalSpringLoad();
        if (_dragHoveredWorkspace != null) {
          setState(() => _dragHoveredWorkspace = null);
        }
      }
      return;
    }
    final supportsSpring =
        payload.kind == ShellDragPayloadKind.file ||
        payload.kind == ShellDragPayloadKind.dockFile ||
        payload.kind == ShellDragPayloadKind.text ||
        payload.kind == ShellDragPayloadKind.window;
    if (!supportsSpring) return;
    final ws = _workspaceAtScenePoint(Offset(pt.dx, pt.dy));
    if (ws == null) {
      _cancelInternalSpringLoad();
      if (_dragHoveredWorkspace != null && _dragListenable?.value == null) {
        setState(() => _dragHoveredWorkspace = null);
      }
      return;
    }
    if (_dragHoveredWorkspace != ws) {
      setState(() => _dragHoveredWorkspace = ws);
    }
    if (payload.kind == ShellDragPayloadKind.window) {
      _cancelInternalSpringLoad();
      return;
    }
    final status = ref.read(widget.services.workspace(widget.monitorId));
    if (ws == status.active) {
      _cancelInternalSpringLoad();
      return;
    }
    _armInternalSpringLoad(ws);
  }

  void _armInternalSpringLoad(int ws) {
    if (_dragSpringTarget == ws && (_internalSpringTick?.isActive ?? false)) {
      return;
    }
    _cancelInternalSpringLoad();
    _dragSpringTarget = ws;
    _internalSpringStartedAt = DateTime.now();
    const totalMs = 420;
    _internalSpringTick = Timer.periodic(const Duration(milliseconds: 30), (t) {
      if (!mounted || !shellCrossSurfaceDragBus.isDragging) {
        _cancelInternalSpringLoad();
        return;
      }
      final started = _internalSpringStartedAt;
      if (started == null || _dragSpringTarget != ws) {
        _cancelInternalSpringLoad();
        return;
      }
      final elapsed = DateTime.now().difference(started).inMilliseconds;
      final progress = (elapsed / totalMs).clamp(0.0, 1.0);
      shellCrossSurfaceDragBus.setSpringLoadProgress(_busTargetKey, progress);
      if (elapsed >= totalMs) {
        _cancelInternalSpringLoad();
        KitHaptics.click();
        _go(ws);
      }
    });
  }

  void _cancelInternalSpringLoad() {
    _internalSpringTick?.cancel();
    _internalSpringTick = null;
    _internalSpringStartedAt = null;
    if (shellCrossSurfaceDragBus.springLoadTargetKey == _busTargetKey) {
      shellCrossSurfaceDragBus.setSpringLoadProgress(_busTargetKey, 0.0);
    }
  }

  void _onExternalDragChanged() {
    if (!mounted) return;
    final active = _dragListenable?.value != null;
    if (active) {
      _dragCursorSub ??= ref
          .read(denialBridgeProvider)
          .cursorPositions
          .listen(_onDragCursorMove);
      return;
    }
    _clearDragSpringState();
  }

  void _clearDragSpringState() {
    _dragSpringTimer?.cancel();
    _dragSpringTimer = null;
    _dragSpringTarget = null;
    _dragCursorSub?.cancel();
    _dragCursorSub = null;
    if (_dragHoveredWorkspace != null && mounted) {
      setState(() => _dragHoveredWorkspace = null);
    } else {
      _dragHoveredWorkspace = null;
    }
  }

  void _onDragCursorMove(Offset globalPos) {
    if (!mounted || _dragListenable?.value == null) return;
    final rect = kitSceneRect(_key);
    if (rect == null || !rect.inflate(6).contains(globalPos)) {
      _dragSpringTimer?.cancel();
      _dragSpringTimer = null;
      _dragSpringTarget = null;
      if (_dragHoveredWorkspace != null) {
        setState(() => _dragHoveredWorkspace = null);
      }
      return;
    }
    final box = _key.currentContext?.findRenderObject();
    if (box is! RenderBox ||
        !box.hasSize ||
        rect.width <= 0 ||
        rect.height <= 0) {
      return;
    }
    final local = Offset(
      (globalPos.dx - rect.left) / rect.width * box.size.width,
      (globalPos.dy - rect.top) / rect.height * box.size.height,
    );
    final status = ref.read(widget.services.workspace(widget.monitorId));
    if (status.count <= 0) return;
    final ws = _workspaceAtLocal(local, status);
    if (_dragHoveredWorkspace != ws) {
      setState(() => _dragHoveredWorkspace = ws);
    }
    if (ws == status.active) {
      _dragSpringTimer?.cancel();
      _dragSpringTimer = null;
      _dragSpringTarget = null;
      return;
    }
    if (_dragSpringTarget == ws && (_dragSpringTimer?.isActive ?? false)) {
      return;
    }
    _dragSpringTimer?.cancel();
    _dragSpringTarget = ws;
    _dragSpringTimer = Timer(const Duration(milliseconds: 450), () {
      _dragSpringTimer = null;
      if (!mounted || _dragListenable?.value == null) return;
      if (_dragSpringTarget != ws) return;
      _go(ws);
    });
  }

  void _debug() {
    if (mounted && debugWords().firstOrNull == 'spaces') _openSpaces();
  }

  void _panelChanged() {
    if (!mounted) return;
    if (kitOpenPanel.value != OverviewTuning.panelId) {
      _clearHoverSession();
      if (!_pointerOverStrip && _hoveredWorkspace != null) {
        setState(() => _hoveredWorkspace = null);
      }
    }
  }

  void _clearHoverSession() {
    _cursorSub?.cancel();
    _cursorSub = null;
    _hoverSession?.dispose();
    _hoverSession = null;
  }

  @override
  void dispose() {
    _cancelInternalSpringLoad();
    shellCrossSurfaceDragBus.removeListener(_onInternalBusDragChanged);
    shellCrossSurfaceDragBus.unregisterTarget(_busTargetKey);
    _dragListenable?.removeListener(_onExternalDragChanged);
    _dragSpringTimer?.cancel();
    _dragCursorSub?.cancel();
    kitPressTargets.remove(_pressTargetAt);
    kitOpenPanel.removeListener(_panelChanged);
    debugCommand.removeListener(_debug);
    _intent?.cancel();
    _clearHoverSession();
    _springs.dispose();
    super.dispose();
  }

  VoidCallback? _pressTargetAt(Offset position) {
    if (!mounted || kitOpenPanel.value != OverviewTuning.panelId) return null;
    final rect = kitSceneRect(_key);
    if (rect == null || !rect.contains(position)) return null;
    final session = _hoverSession;
    // When a hover-opened preview is open, clicking a mark on the strip acts
    // on that mark; when pinned overview is open, clicking outside dismisses.
    if (session == null || session.pinned) return null;
    return () {
      if (!mounted) return;
      final box = _key.currentContext?.findRenderObject();
      if (box is RenderBox &&
          box.hasSize &&
          rect.width > 0 &&
          rect.height > 0) {
        final local = Offset(
          (position.dx - rect.left) / rect.width * box.size.width,
          (position.dy - rect.top) / rect.height * box.size.height,
        );
        _handleTapAt(local);
      }
    };
  }

  void _follows(int activeSlot, KitStyle style, bool reduced) {
    final target = activeSlot.toDouble();
    if (_head.target == 0) {
      // First sight of the workspace: the droplet is simply there.
      _head
        ..value = target
        ..target = target;
      _tail
        ..value = target
        ..target = target;
      return;
    }
    _head.tune(style.liquid ? _lead : style.panelGrow);
    _tail.tune(style.liquid ? _follow : style.panelGrow);
    if (_head.target == target) return;
    _head.target = target;
    _tail.target = target;
    _springs.kick(reduceMotion: reduced);
  }

  List<int> _visible(WorkspaceStatus status) => visibleWorkspacesFor(
    status.count,
    status.active,
    status.occupied,
    showEmpty: widget.settings.workspaceShowEmpty,
  );

  int _workspaceAtLocal(Offset localPosition, WorkspaceStatus status) {
    final visible = _visible(status);
    if (visible.isEmpty) return status.active;
    if (widget.settings.workspaceIndicatorStyle == WorkspaceLabelStyle.pills) {
      final stripBox = _key.currentContext?.findRenderObject();
      if (stripBox is RenderBox) {
        final global = stripBox.localToGlobal(localPosition);
        var best = visible.first;
        var bestDist = double.infinity;
        for (final ws in visible) {
          final pillBox = _pillKeys[ws]?.currentContext?.findRenderObject();
          if (pillBox is! RenderBox || !pillBox.hasSize) continue;
          final pillOrigin = pillBox.localToGlobal(Offset.zero);
          final rect = pillOrigin & pillBox.size;
          if (rect.contains(global)) return ws;
          final d = widget.vertical
              ? (rect.center.dy - global.dy).abs()
              : (rect.center.dx - global.dx).abs();
          if (d < bestDist) {
            bestDist = d;
            best = ws;
          }
        }
        return best;
      }
    }
    final at = widget.vertical ? localPosition.dy : localPosition.dx;
    final wsStyle = KitStyle.of(context).chrome.workspaceStyle;
    final gnome = wsStyle == KitWorkspaceChromeStyle.gnome && !widget.vertical;
    final activeSlot = (visible.indexOf(status.active) + 1)
        .clamp(1, visible.length)
        .toInt();
    final slot = _metricsFor(
      widget.settings.workspaceStyle,
      indicatorStyle: widget.settings.workspaceIndicatorStyle,
      gnome: gnome,
    ).workspaceAt(at, visible.length, activeSlot);
    return visible[(slot - 1).clamp(0, visible.length - 1).toInt()];
  }

  void _updateHoveredAt(Offset localPosition) {
    final status = ref.read(widget.services.workspace(widget.monitorId));
    if (status.count <= 0) return;
    final ws = _workspaceAtLocal(localPosition, status);
    _hoverSession?.hoveredWorkspace.value = ws;
    if (_hoveredWorkspace != ws) {
      setState(() => _hoveredWorkspace = ws);
    }
  }

  void _onCursorMove(Offset globalPos) {
    final session = _hoverSession;
    if (!mounted ||
        session == null ||
        session.pinned ||
        kitOpenPanel.value != OverviewTuning.panelId) {
      return;
    }
    final rect = kitSceneRect(_key);
    if (rect == null) return;
    final inStrip = rect.inflate(4).contains(globalPos);
    session.setIndicatorHovered(inStrip);
    if (inStrip) {
      final box = _key.currentContext?.findRenderObject();
      if (box is RenderBox &&
          box.hasSize &&
          rect.width > 0 &&
          rect.height > 0) {
        final local = Offset(
          (globalPos.dx - rect.left) / rect.width * box.size.width,
          (globalPos.dy - rect.top) / rect.height * box.size.height,
        );
        _updateHoveredAt(local);
      }
    } else if (_hoveredWorkspace != null) {
      setState(() => _hoveredWorkspace = null);
    }
  }

  void _handleTapAt(Offset localPosition) {
    _intent?.cancel();
    _intent = null;
    final status = ref.read(widget.services.workspace(widget.monitorId));
    if (status.count <= 0) return;
    final workspace = _workspaceAtLocal(localPosition, status);
    if (workspace != status.active) {
      _go(workspace);
    } else if (widget.settings.workspaceTapActiveOpensOverview) {
      _openSpaces();
    }
  }

  void _tapped(TapUpDetails details) => _handleTapAt(details.localPosition);

  void _go(int workspace) => widget.services.switchWorkspace(
    monitorId: widget.monitorId,
    workspaceId: workspace,
  );

  void _step(int delta) {
    final status = ref.read(widget.services.workspace(widget.monitorId));
    final next = stepWorkspace(
      active: status.active,
      count: status.count,
      delta: delta,
      wrap: widget.settings.workspaceScrollWrap,
      reverse: widget.settings.workspaceScrollReverse,
    );
    if (next != null) _go(next);
  }

  void _scroll(PointerSignalEvent event) {
    _intent?.cancel();
    _intent = null;
    if (!widget.settings.workspaceScroll || event is! PointerScrollEvent) {
      return;
    }
    if (HardwareKeyboard.instance.isShiftPressed) return;
    final delta = event.scrollDelta.dy.abs() >= event.scrollDelta.dx.abs()
        ? event.scrollDelta.dy
        : event.scrollDelta.dx;
    final now = DateTime.now();
    if (delta == 0 || now.difference(_lastStep).inMilliseconds < 140) return;
    _lastStep = now;
    _step(delta > 0 ? 1 : -1);
  }

  void _swipe(DragUpdateDetails details) {
    _intent?.cancel();
    _intent = null;
    if (!widget.settings.workspaceScroll) return;
    _swiped += details.primaryDelta ?? 0;
    if (_swiped.abs() < 22) return;
    _step(_swiped > 0 ? 1 : -1);
    _swiped = 0;
  }

  void _openHoverPreview() {
    _intent?.cancel();
    _intent = null;
    if (!mounted || !_pointerOverStrip) return;
    if (kitOpenPanel.value != null) return;
    _clearHoverSession();

    final status = ref.read(widget.services.workspace(widget.monitorId));
    final session = WorkspaceHoverSession(
      openedByHover: true,
      hoverClose: widget.settings.workspacePreviewHoverClose,
      leaveGrace: widget.settings.workspacePreviewLeaveGrace,
      onDismiss: () {
        if (mounted) closeKitPanel(OverviewTuning.panelId);
      },
      initialWorkspace: _hoveredWorkspace ?? status.active,
    )..setIndicatorHovered(true);
    _hoverSession = session;
    _cursorSub = ref
        .read(denialBridgeProvider)
        .cursorPositions
        .listen(_onCursorMove);

    showWorkspacePreview(
      ref: ref,
      context: context,
      anchor: _key,
      services: widget.services,
      monitorId: widget.monitorId,
      side: widget.side,
      barHeight: widget.barHeight,
      mode: widget.settings.workspacePreviewMode,
      hoverSession: session,
    );
  }

  void _openSpaces() {
    _intent?.cancel();
    _intent = null;
    final session = _hoverSession;
    if (session != null &&
        !session.pinned &&
        kitOpenPanel.value == OverviewTuning.panelId) {
      _clearHoverSession();
      closeKitPanel(OverviewTuning.panelId);
    } else if (kitOpenPanel.value == OverviewTuning.panelId) {
      return;
    }
    showWorkspaceOverview(
      ref: ref,
      context: context,
      anchor: _key,
      services: widget.services,
      monitorId: widget.monitorId,
      side: widget.side,
      barHeight: widget.barHeight,
    );
  }

  @override
  Widget build(BuildContext context) {
    final services = widget.services;
    if (!ref.watch(services.workspacesEnabled)) return const SizedBox.shrink();
    final status = ref.watch(services.workspace(widget.monitorId));
    if (status.count <= 0) return const SizedBox.shrink();
    final urgentKey = ref.watch(
      shellControllerProvider.select((shell) {
        final fgId = shell.foregroundWindow?.objectId;
        final ids = <int>{};
        for (final w in shell.openAppWindows) {
          if (!w.isUserApp || w.monitorId != widget.monitorId) continue;
          if (w.wantsAttention && (w.objectId != fgId || w.minimized)) {
            ids.add(w.workspaceId);
          }
        }
        if (ids.isEmpty) return '';
        final sorted = ids.toList()..sort();
        return sorted.join(',');
      }),
    );
    final urgentWorkspaces = urgentKey.isEmpty
        ? const <int>{}
        : <int>{
            for (final token in urgentKey.split(','))
              if (int.tryParse(token) case final id?) id,
          };

    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final wsStyle = style.chrome.workspaceStyle;
    final cosmic = wsStyle == KitWorkspaceChromeStyle.cosmic;
    final gnome = wsStyle == KitWorkspaceChromeStyle.gnome && !widget.vertical;
    final indicatorStyle = widget.settings.workspaceIndicatorStyle;
    final visible = _visible(status);
    final activeSlot = (visible.indexOf(status.active) + 1)
        .clamp(1, math.max(1, visible.length))
        .toInt();
    final accentPill =
        wsStyle == KitWorkspaceChromeStyle.tilingPill || cosmic;
    final activeColor = accentPill ? style.accent(theme) : widget.ink;

    Widget visual;
    if (indicatorStyle == WorkspaceLabelStyle.pills) {
      _pillKeys.removeWhere((k, _) => !visible.contains(k));
      for (final ws in visible) {
        _pillKeys.putIfAbsent(ws, GlobalKey.new);
      }
      visual = _PillsStrip(
        visible: visible,
        active: status.active,
        occupied: status.occupied,
        urgent: urgentWorkspaces,
        hoveredWorkspace: _dragHoveredWorkspace ?? _hoveredWorkspace,
        dragHoveredWorkspace: _dragHoveredWorkspace,
        accent: style.accent(theme),
        showWindowDots: widget.settings.workspaceShowWindowDots,
        names: widget.settings.workspaceNames,
        vertical: widget.vertical,
        ink: widget.ink,
        activeColor: activeColor,
        onAccentInk: style.onAccent(theme),
        corner: style.corner(7),
        pillKeys: _pillKeys,
      );
    } else {
      final metrics = _metricsFor(
        widget.settings.workspaceStyle,
        indicatorStyle: indicatorStyle,
        gnome: gnome,
      );
      _follows(activeSlot, style, KitMotion.reduced(context));
      final along = metrics.extent(visible.length);
      final across = metrics.dot + 12;
      final isLabelMode = indicatorStyle != WorkspaceLabelStyle.dots;
      visual = CustomPaint(
        size: widget.vertical ? Size(across, along) : Size(along, across),
        painter: _IndicatorPainter(
          springs: _springs,
          head: _head,
          tail: _tail,
          metrics: metrics,
          visible: visible,
          active: status.active,
          hoveredWorkspace: _dragHoveredWorkspace ?? _hoveredWorkspace,
          dragHoveredWorkspace: _dragHoveredWorkspace,
          accent: style.accent(theme),
          occupied: status.occupied,
          urgent: urgentWorkspaces,
          showWindowDots: widget.settings.workspaceShowWindowDots,
          indicatorStyle: indicatorStyle,
          ink: widget.ink,
          activePill: accentPill ? style.accent(theme) : null,
          vertical: widget.vertical,
          isLabelMode: isLabelMode,
          omarchy: wsStyle == KitWorkspaceChromeStyle.omarchy,
          cosmic: cosmic,
          gnome: gnome,
          pillInk: style.onAccent(theme),
          corner: style.corner(isLabelMode ? 6 : metrics.dot / 2),
          type: BarType.caption.copyWith(fontSize: 12),
        ),
      );
    }

    return MouseRegion(
      onEnter: (event) {
        _pointerOverStrip = true;
        _updateHoveredAt(event.localPosition);
        if (_hoverSession != null &&
            !_hoverSession!.pinned &&
            kitOpenPanel.value == OverviewTuning.panelId) {
          _hoverSession!.setIndicatorHovered(true);
          return;
        }
        if (!widget.settings.workspacePreview) return;
        // Do not open hover preview if another unrelated panel is open.
        if (kitOpenPanel.value != null) return;
        _intent?.cancel();
        _intent = Timer(widget.settings.workspacePreviewDelay, () {
          if (mounted && _pointerOverStrip && kitOpenPanel.value == null) {
            _openHoverPreview();
          }
        });
      },
      onHover: (event) {
        _pointerOverStrip = true;
        _updateHoveredAt(event.localPosition);
      },
      onExit: (_) {
        _pointerOverStrip = false;
        _intent?.cancel();
        _intent = null;
        // When a hover-opened popup layer mounts over the bar, MouseRegion
        // emits a synthetic onExit; cursorPositions tracks the real pointer.
        if (_hoverSession != null &&
            !_hoverSession!.pinned &&
            kitOpenPanel.value == OverviewTuning.panelId) {
          return;
        }
        if (_hoveredWorkspace != null) {
          setState(() => _hoveredWorkspace = null);
        }
      },
      child: Listener(
        onPointerSignal: _scroll,
        onPointerDown: (_) {
          _intent?.cancel();
          _intent = null;
        },
        child: GestureDetector(
          key: _key,
          behavior: HitTestBehavior.opaque,
          onTapUp: _tapped,
          onLongPress: _openSpaces,
          onSecondaryTap: _openSpaces,
          onHorizontalDragStart: widget.vertical
              ? null
              : (_) {
                  _intent?.cancel();
                  _intent = null;
                  _swiped = 0;
                },
          onHorizontalDragUpdate: widget.vertical ? null : _swipe,
          onVerticalDragStart: widget.vertical
              ? (_) {
                  _intent?.cancel();
                  _intent = null;
                  _swiped = 0;
                }
              : null,
          onVerticalDragUpdate: widget.vertical ? _swipe : null,
          child: visual,
        ),
      ),
    );
  }
}

class _PillsStrip extends StatelessWidget {
  const _PillsStrip({
    required this.visible,
    required this.active,
    required this.occupied,
    required this.urgent,
    required this.hoveredWorkspace,
    required this.dragHoveredWorkspace,
    required this.accent,
    required this.showWindowDots,
    required this.names,
    required this.vertical,
    required this.ink,
    required this.activeColor,
    required this.onAccentInk,
    required this.corner,
    required this.pillKeys,
  });

  final List<int> visible;
  final int active;
  final Set<int> occupied;
  final Set<int> urgent;
  final int? hoveredWorkspace;
  final int? dragHoveredWorkspace;
  final Color accent;
  final bool showWindowDots;
  final Map<int, String> names;
  final bool vertical;
  final Color ink;
  final Color activeColor;
  final Color onAccentInk;
  final double corner;
  final Map<int, GlobalKey> pillKeys;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      for (var i = 0; i < visible.length; i++) ...<Widget>[
        if (i > 0) SizedBox(width: vertical ? 0 : 3, height: vertical ? 3 : 0),
        _pill(context, visible[i]),
      ],
    ];
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: vertical ? 2 : 3,
        vertical: vertical ? 3 : 2,
      ),
      child: vertical
          ? Column(mainAxisSize: MainAxisSize.min, children: children)
          : Row(mainAxisSize: MainAxisSize.min, children: children),
    );
  }

  static const Color _urgentAmber = Color(0xFFF59E0B);

  Widget _pill(BuildContext context, int ws) {
    final isActive = ws == active;
    final isDragHovered = ws == dragHoveredWorkspace;
    final isHovered = ws == hoveredWorkspace && !isActive;
    final isOccupied = occupied.contains(ws);
    final isUrgent = urgent.contains(ws);
    final label = WorkspaceNames.formatLabel(
      ws,
      style: WorkspaceLabelStyle.pills,
      names: names,
      maxCustomLength: vertical ? 3 : 10,
    );
    final useAccentInk = isActive && activeColor != ink;
    final fill = isDragHovered
        ? ink.withValues(alpha: 0.24)
        : isActive
        ? activeColor.withValues(alpha: useAccentInk ? 0.92 : 0.22)
        : isHovered
        ? ink.withValues(alpha: 0.12)
        : (isOccupied && showWindowDots
              ? ink.withValues(alpha: 0.07)
              : const Color(0x00000000));
    final textColor = useAccentInk
        ? onAccentInk
        : ink.withValues(
            alpha: isActive || isDragHovered
                ? 0.98
                : (isHovered ? 0.92 : (isOccupied ? 0.84 : 0.64)),
          );
    return AnimatedContainer(
      key: pillKeys[ws],
      duration: KitMotion.duration(context, KitMotion.fill),
      curve: KitMotion.outCubic,
      constraints: BoxConstraints(maxWidth: vertical ? 40 : 84),
      padding: EdgeInsets.symmetric(
        horizontal: vertical ? 4 : 7,
        vertical: 2.5,
      ),
      decoration: BoxDecoration(
        color: isUrgent && !isActive && !isDragHovered
            ? _urgentAmber.withValues(alpha: 0.16)
            : fill,
        borderRadius: BorderRadius.circular(corner),
        border: isDragHovered
            ? Border.all(color: ink.withValues(alpha: 0.44), width: 1.0)
            : isUrgent && !isActive
            ? Border.all(
                color: _urgentAmber.withValues(alpha: 0.55),
                width: 0.8,
              )
            : isActive && !useAccentInk
            ? Border.all(color: ink.withValues(alpha: 0.24), width: 0.8)
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.caption.copyWith(
                fontSize: 11,
                fontWeight: isActive
                    ? FontWeight.w700
                    : (isOccupied ? FontWeight.w500 : FontWeight.w400),
                color: textColor,
              ),
            ),
          ),
          if (isUrgent) ...<Widget>[
            const SizedBox(width: 3),
            Container(
              width: 4.5,
              height: 4.5,
              decoration: const BoxDecoration(
                color: _urgentAmber,
                shape: BoxShape.circle,
              ),
            ),
          ] else if (showWindowDots && isOccupied && !isActive) ...<Widget>[
            const SizedBox(width: 3),
            Container(
              width: 3.5,
              height: 3.5,
              decoration: BoxDecoration(
                color: ink.withValues(alpha: 0.68),
                shape: BoxShape.circle,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _IndicatorPainter extends CustomPainter {
  _IndicatorPainter({
    required this.springs,
    required this.head,
    required this.tail,
    required this.metrics,
    required this.visible,
    required this.active,
    required this.hoveredWorkspace,
    required this.dragHoveredWorkspace,
    required this.accent,
    required this.occupied,
    required this.urgent,
    required this.showWindowDots,
    required this.indicatorStyle,
    required this.ink,
    required this.activePill,
    required this.vertical,
    required this.isLabelMode,
    required this.omarchy,
    required this.cosmic,
    required this.gnome,
    required this.pillInk,
    required this.corner,
    required this.type,
  }) : super(repaint: springs);

  final KitSprings springs;
  final KitSpring head;
  final KitSpring tail;
  final IndicatorMetrics metrics;
  final List<int> visible;
  final int active;
  final int? hoveredWorkspace;
  final int? dragHoveredWorkspace;
  final Color accent;
  final Set<int> occupied;
  final Set<int> urgent;
  final bool showWindowDots;
  final WorkspaceLabelStyle indicatorStyle;
  final Color ink;
  final Color? activePill;
  final bool vertical;
  final bool isLabelMode;
  final bool omarchy;
  final bool cosmic;
  final bool gnome;
  final Color pillInk;
  final double corner;
  final TextStyle type;

  /// A rectangle given along and across the bar, whichever way it runs.
  Rect _rect(double along, double across, double length, double thickness) =>
      vertical
      ? Rect.fromLTWH(across, along, thickness, length)
      : Rect.fromLTWH(along, across, length, thickness);

  Offset _point(double along, double across) =>
      vertical ? Offset(across, along) : Offset(along, across);

  @override
  void paint(Canvas canvas, Size size) {
    final count = visible.length;
    if (count <= 0) return;
    final across = vertical ? size.width : size.height;
    final thick = metrics.dot;
    final top = (across - thick) / 2;
    final radius = Radius.circular(corner);
    final at = (head.value + tail.value) / 2;
    final drop = metrics.droplet(head.value, tail.value);
    final body = RRect.fromRectAndRadius(
      _rect(drop.start, top, drop.length, thick),
      radius,
    );

    if (isLabelMode) {
      if (omarchy) {
        // Omarchy: crisp numbers/labels without boxes, active replaced by
        // small solid rounded-square glyph.
        for (var i = 1; i <= count; i++) {
          final ws = visible[i - 1];
          final near = metrics.weight(i, at);
          final full = occupied.contains(ws);
          final hovered = hoveredWorkspace == ws;
          final centre = _point(metrics.centre(i, at, count), across / 2);
          if (near > 0.5) {
            final glyph = RRect.fromRectAndRadius(
              Rect.fromCenter(center: centre, width: 7.5, height: 7.5),
              const Radius.circular(1.5),
            );
            canvas.drawRRect(glyph, Paint()..color = ink);
          } else {
            if (hovered) {
              canvas.drawRRect(
                RRect.fromRectAndRadius(
                  _rect(
                    metrics.centre(i, at, count) - thick / 2,
                    top,
                    thick,
                    thick,
                  ),
                  radius,
                ),
                Paint()..color = ink.withValues(alpha: 0.14),
              );
            }
            final label = WorkspaceNames.formatIndex(ws, indicatorStyle);
            final painter = TextPainter(
              text: TextSpan(
                text: label,
                style: type.copyWith(
                  fontSize: indicatorStyle == WorkspaceLabelStyle.roman
                      ? 10.5
                      : 11.5,
                  fontWeight: FontWeight.w500,
                  color: ink.withValues(
                    alpha: hovered ? 0.96 : (full ? 0.92 : 0.46),
                  ),
                ),
              ),
              textDirection: TextDirection.ltr,
            )..layout();
            painter.paint(
              canvas,
              centre - Offset(painter.width / 2, painter.height / 2),
            );
            painter.dispose();
          }
        }
        return;
      }
      if (cosmic) {
        for (var i = 1; i <= count; i++) {
          final ws = visible[i - 1];
          final near = metrics.weight(i, at);
          final full = occupied.contains(ws);
          final hovered = hoveredWorkspace == ws;
          final cx = metrics.centre(i, at, count);
          final pillRect = RRect.fromRectAndRadius(
            _rect(cx - thick / 2, top, thick, thick),
            Radius.circular(thick / 2),
          );
          if (near > 0.5) {
            final pillColor = activePill ?? ink;
            canvas.drawRRect(
              pillRect,
              Paint()..color = pillColor.withValues(alpha: 0.24),
            );
            canvas.drawRRect(
              pillRect.deflate(0.6),
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.2
                ..color = pillColor,
            );
          } else if (hovered) {
            canvas.drawRRect(
              pillRect,
              Paint()..color = ink.withValues(alpha: 0.14),
            );
          } else if (showWindowDots && full) {
            canvas.drawRRect(
              pillRect.deflate(0.6),
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 0.8
                ..color = ink.withValues(alpha: 0.28),
            );
          }
          final label = WorkspaceNames.formatIndex(ws, indicatorStyle);
          final painter = TextPainter(
            text: TextSpan(
              text: label,
              style: type.copyWith(
                fontSize: indicatorStyle == WorkspaceLabelStyle.roman
                    ? 10.5
                    : 12,
                fontWeight: near > 0.5 ? FontWeight.w700 : FontWeight.w500,
                color: near > 0.5
                    ? (activePill ?? ink)
                    : ink.withValues(
                        alpha: hovered ? 0.95 : (full ? 0.90 : 0.48),
                      ),
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          final centre = _point(cx, across / 2);
          painter.paint(
            canvas,
            centre - Offset(painter.width / 2, painter.height / 2),
          );
          painter.dispose();
        }
        return;
      }
      if (corner <= 0.5) {
        // Square/tiling bars: crisp 2px bottom indicator line.
        final line = _rect(drop.start + 3, top + thick - 1.5, drop.length - 6, 2);
        canvas.drawRect(line, Paint()..color = ink.withValues(alpha: 0.92));
      } else {
        canvas.drawRRect(body, Paint()..color = ink.withValues(alpha: 0.22));
      }
      for (var i = 1; i <= count; i++) {
        final ws = visible[i - 1];
        final near = metrics.weight(i, at);
        final full = occupied.contains(ws);
        final hovered = hoveredWorkspace == ws;
        final rest = hovered ? 0.92 : (full ? 0.8 : 0.4);
        final cx = metrics.centre(i, at, count);
        if (ws == dragHoveredWorkspace) {
          final ring = RRect.fromRectAndRadius(
            _rect(cx - thick / 2, top, thick, thick),
            radius,
          );
          canvas.drawRRect(ring, Paint()..color = ink.withValues(alpha: 0.24));
          canvas.drawRRect(
            ring.deflate(0.5),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.0
              ..color = ink.withValues(alpha: 0.45),
          );
        } else if (hovered && near < 0.5) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              _rect(cx - thick / 2, top, thick, thick),
              radius,
            ),
            Paint()..color = ink.withValues(alpha: 0.12),
          );
        }
        final label = WorkspaceNames.formatIndex(ws, indicatorStyle);
        final painter = TextPainter(
          text: TextSpan(
            text: label,
            style: type.copyWith(
              fontSize: indicatorStyle == WorkspaceLabelStyle.roman
                  ? 10.5
                  : 12,
              fontWeight: near > 0.5
                  ? FontWeight.w700
                  : (full ? FontWeight.w500 : FontWeight.w400),
              color: ink.withValues(alpha: rest + (1 - rest) * near),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final centre = _point(cx, across / 2);
        painter.paint(
          canvas,
          centre - Offset(painter.width / 2, painter.height / 2),
        );
        painter.dispose();
        // A workspace with windows carries a pip beside its label; an urgent
        // workspace upgrades the pip to a crisp amber attention dot.
        if (urgent.contains(ws)) {
          canvas.drawCircle(
            _point(cx, top + thick + 2.5),
            2.1,
            Paint()..color = const Color(0xFFF59E0B),
          );
        } else if (showWindowDots && full && near < 0.5) {
          canvas.drawCircle(
            _point(cx, top + thick + 2.5),
            1.2,
            Paint()..color = ink.withValues(alpha: 0.7),
          );
        }
      }
      return;
    }

    if (gnome) {
      const gnomePillH = 8.0;
      const gnomeDot = 6.0;
      final gnomeTop = (across - gnomePillH) / 2;
      final dotTop = (across - gnomeDot) / 2;
      final dotR = Radius.circular(gnomeDot / 2);
      for (var i = 1; i <= count; i++) {
        final ws = visible[i - 1];
        final near = metrics.weight(i, at);
        if (near > 0.65) continue;
        final hovered = hoveredWorkspace == ws;
        final cx = metrics.centre(i, at, count);
        if (hovered) {
          canvas.drawCircle(
            _point(cx, across / 2),
            gnomeDot * 0.9,
            Paint()..color = ink.withValues(alpha: 0.20),
          );
        }
        final mark = RRect.fromRectAndRadius(
          _rect(cx - gnomeDot / 2, dotTop, gnomeDot, gnomeDot),
          dotR,
        );
        canvas.drawRRect(
          mark,
          Paint()
            ..color = ink.withValues(
              alpha: hovered
                  ? 0.85
                  : (showWindowDots && occupied.contains(ws) ? 0.55 : 0.35),
            ),
        );
      }
      final activeBody = RRect.fromRectAndRadius(
        _rect(drop.start, gnomeTop, drop.length, gnomePillH),
        const Radius.circular(gnomePillH / 2),
      );
      canvas.drawRRect(activeBody, Paint()..color = ink);
      return;
    }

    for (var i = 1; i <= count; i++) {
      final ws = visible[i - 1];
      final hovered = hoveredWorkspace == ws;
      final cx = metrics.centre(i, at, count);
      final mark = RRect.fromRectAndRadius(
        _rect(cx - thick / 2, top, thick, thick),
        radius,
      );
      if (ws == dragHoveredWorkspace) {
        final ring = mark.inflate(2.8);
        canvas.drawRRect(ring, Paint()..color = ink.withValues(alpha: 0.26));
        canvas.drawRRect(
          ring,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0
            ..color = ink.withValues(alpha: 0.46),
        );
      } else if (hovered) {
        canvas.drawRRect(
          mark.inflate(2.5),
          Paint()..color = ink.withValues(alpha: 0.22),
        );
      }
      if (!showWindowDots) {
        canvas.drawRRect(
          mark,
          Paint()..color = ink.withValues(alpha: hovered ? 0.82 : 0.52),
        );
      } else if (occupied.contains(ws)) {
        canvas.drawRRect(
          mark,
          Paint()..color = ink.withValues(alpha: hovered ? 0.92 : 0.72),
        );
      } else {
        // An empty workspace is a ring, so it differs in shape and not only
        // in strength.
        canvas.drawRRect(
          mark.deflate(0.6),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = ink.withValues(alpha: hovered ? 0.80 : 0.45),
        );
      }
      if (urgent.contains(ws)) {
        canvas.drawCircle(
          _point(cx + thick * 0.42, top - 1.2),
          2.2,
          Paint()..color = const Color(0xFFF59E0B),
        );
      }
    }
    canvas.drawRRect(body, Paint()..color = activePill ?? ink);
  }

  @override
  bool shouldRepaint(_IndicatorPainter old) =>
      old.metrics != metrics ||
      old.visible.length != visible.length ||
      !_listEquals(old.visible, visible) ||
      old.active != active ||
      old.hoveredWorkspace != hoveredWorkspace ||
      old.dragHoveredWorkspace != dragHoveredWorkspace ||
      old.accent != accent ||
      old.occupied.length != occupied.length ||
      !old.occupied.containsAll(occupied) ||
      old.urgent.length != urgent.length ||
      !old.urgent.containsAll(urgent) ||
      old.showWindowDots != showWindowDots ||
      old.indicatorStyle != indicatorStyle ||
      old.ink != ink ||
      old.activePill != activePill ||
      old.vertical != vertical ||
      old.isLabelMode != isLabelMode ||
      old.omarchy != omarchy ||
      old.cosmic != cosmic ||
      old.gnome != gnome ||
      old.pillInk != pillInk ||
      old.corner != corner ||
      old.type != type;

  static bool _listEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
