import 'dart:async';

import 'package:denial_design/continuous_corners.dart';
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_stage_manager_prefs.dart';
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:denial_flutter_sdk/models.dart' show DenialWindow;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart' show shellControllerProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/macos_control_bridge.dart';
import 'package:denial_services/stage_manager_model.dart';
import 'package:material_ui/material_ui.dart' show Colors, Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'stage_manager_card.dart';

/// Optional debug demo state (`stage demo|clear`) displaying sample 3D cards
/// even when the desktop has no open windows, for deterministic 3K inspection.
final ValueNotifier<int?> debugStageManagerDemoMonitor = ValueNotifier<int?>(
  null,
);

/// Master enable/disable helper shared by Control Center, Settings, IPC, and
/// the global `denial_shell.stage_manager.toggle` shortcut action.
Future<void> setStageManagerMasterEnabled(bool enabled) async {
  var source = kitStageManagerSource.value;
  if (enabled && source == StageManagerSourceMode.off) {
    setKitStageManagerSource(StageManagerSourceMode.builtin);
    source = StageManagerSourceMode.builtin;
  }
  setKitStageManagerEnabled(enabled);
  if (source == StageManagerSourceMode.builtin) {
    // Automatically disable legacy external `denial_stage` when built-in Stage
    // Manager turns on so two sidebars never appear simultaneously.
    if (enabled) {
      await StageManagerBridge.instance.setEnabled(false);
    }
  } else if (source == StageManagerSourceMode.external) {
    await StageManagerBridge.instance.setEnabled(enabled);
  }
}

/// Toggles Stage Manager on or off cleanly.
Future<void> toggleStageManagerMaster() =>
    setStageManagerMasterEnabled(!kitStageManagerEnabled.value);

/// Built-in macOS Stage Manager overlay mounted on `aboveWindows`.
///
/// Zero-idle: returns [SizedBox.shrink] with no timers or input regions when
/// Stage Manager is disabled or delegated to external `denial_stage`.
class StageManagerOverlay extends ConsumerStatefulWidget {
  const StageManagerOverlay({
    required this.monitorId,
    required this.outputRect,
    required this.services,
    super.key,
  });

  final int monitorId;
  final Rect outputRect;
  final ShellServices services;

  @override
  ConsumerState<StageManagerOverlay> createState() =>
      _StageManagerOverlayState();
}

class _StageManagerOverlayState extends ConsumerState<StageManagerOverlay> {
  late final StageManagerEngine _engine = StageManagerEngine(
    initialCustomGroups: kitStageManagerCustomGroups.value,
  );
  int? _hoveredIndex;
  bool _pointerRevealed = false;
  bool _menuOpen = false;
  bool _draggingCard = false;
  bool _wasBuiltinActive = false;
  int? _lastAutoSwappedFocusId;
  DateTime _suppressAutoSwapUntil = DateTime(0);
  Timer? _edgeRevealTimer;
  Timer? _autoHideTimer;

  @override
  void initState() {
    super.initState();
    _wasBuiltinActive = kitStageManagerBuiltinActive;
    kitStageManagerEnabled.addListener(_onPrefsChanged);
    kitStageManagerSource.addListener(_onPrefsChanged);
    kitStageManagerAutoHide.addListener(_onPrefsChanged);
    kitStageManagerAutoSwap.addListener(_onPrefsChanged);
    kitStageManagerSide.addListener(_onPrefsChanged);
    kitStageManagerPerspective3d.addListener(_onPrefsChanged);
    kitStageManagerCardSize.addListener(_onPrefsChanged);
    kitStageManagerCustomGroups.addListener(_onCustomGroupsChanged);
    debugStageManagerDemoMonitor.addListener(_onPrefsChanged);
  }

  @override
  void dispose() {
    _edgeRevealTimer?.cancel();
    _autoHideTimer?.cancel();
    kitStageManagerEnabled.removeListener(_onPrefsChanged);
    kitStageManagerSource.removeListener(_onPrefsChanged);
    kitStageManagerAutoHide.removeListener(_onPrefsChanged);
    kitStageManagerAutoSwap.removeListener(_onPrefsChanged);
    kitStageManagerSide.removeListener(_onPrefsChanged);
    kitStageManagerPerspective3d.removeListener(_onPrefsChanged);
    kitStageManagerCardSize.removeListener(_onPrefsChanged);
    kitStageManagerCustomGroups.removeListener(_onCustomGroupsChanged);
    debugStageManagerDemoMonitor.removeListener(_onPrefsChanged);
    super.dispose();
  }

  void _onPrefsChanged() {
    final nowActive = kitStageManagerBuiltinActive;
    final turnedOn = nowActive && !_wasBuiltinActive;
    _wasBuiltinActive = nowActive;
    if (!nowActive) {
      _lastAutoSwappedFocusId = null;
    } else if (turnedOn) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && kitStageManagerBuiltinActive) {
          final fgId = ref.read(shellControllerProvider).foregroundObjectId;
          _tryAutoSwapForFocus(fgId, force: true);
        }
      });
    }
    if (mounted) setState(() {});
  }

  void _onCustomGroupsChanged() {
    _engine.replaceCustomGroups(kitStageManagerCustomGroups.value);
    if (mounted) setState(() {});
  }

  void _suppressAutoSwap([Duration d = const Duration(milliseconds: 450)]) {
    _suppressAutoSwapUntil = DateTime.now().add(d);
  }

  List<StageWindowSnapshot> _snapshotsFrom(
    List<DenialWindow> openWindows,
    int? foregroundObjectId,
  ) {
    final out = <StageWindowSnapshot>[];
    for (final w in openWindows) {
      final g = w.geometry;
      out.add(
        StageWindowSnapshot(
          windowId: w.windowId,
          objectId: w.objectId,
          appId: w.appId,
          title: w.title,
          monitorId: w.monitorId,
          workspaceId: w.workspaceId,
          minimized: w.minimized,
          isUserApp: w.isUserApp,
          active: foregroundObjectId != null && w.objectId == foregroundObjectId,
          left: g?.left ?? 0,
          top: g?.top ?? 0,
          width: g?.width ?? 0,
          height: g?.height ?? 0,
        ),
      );
    }
    return out;
  }

  List<StageGroupCard> _demoGroups() => const <StageGroupCard>[
    StageGroupCard(
      groupKey: 'app:demo.browser',
      primaryAppId: 'org.mozilla.firefox',
      appIds: <String>['org.mozilla.firefox'],
      windows: <StageWindowSnapshot>[
        StageWindowSnapshot(
          windowId: -1,
          objectId: -1,
          appId: 'org.mozilla.firefox',
          title: 'Firefox - Docs',
          monitorId: 0,
          minimized: true,
          isUserApp: true,
        ),
        StageWindowSnapshot(
          windowId: -2,
          objectId: -2,
          appId: 'org.mozilla.firefox',
          title: 'Firefox - GitHub',
          monitorId: 0,
          minimized: true,
          isUserApp: true,
        ),
      ],
      isCustomMultiApp: false,
      isActiveStage: false,
    ),
    StageGroupCard(
      groupKey: 'group:demo_dev',
      primaryAppId: 'code',
      appIds: <String>['code', 'com.mitchellh.ghostty'],
      windows: <StageWindowSnapshot>[
        StageWindowSnapshot(
          windowId: -3,
          objectId: -3,
          appId: 'code',
          title: 'VS Code',
          monitorId: 0,
          minimized: true,
          isUserApp: true,
        ),
        StageWindowSnapshot(
          windowId: -4,
          objectId: -4,
          appId: 'com.mitchellh.ghostty',
          title: 'Ghostty',
          monitorId: 0,
          minimized: true,
          isUserApp: true,
        ),
      ],
      isCustomMultiApp: true,
      isActiveStage: false,
    ),
    StageGroupCard(
      groupKey: 'app:demo.files',
      primaryAppId: 'org.gnome.Nautilus',
      appIds: <String>['org.gnome.Nautilus'],
      windows: <StageWindowSnapshot>[
        StageWindowSnapshot(
          windowId: -5,
          objectId: -5,
          appId: 'org.gnome.Nautilus',
          title: 'Finder / Files',
          monitorId: 0,
          minimized: true,
          isUserApp: true,
        ),
      ],
      isCustomMultiApp: false,
      isActiveStage: false,
    ),
  ];

  void _executePlan(StageSwapPlan plan) {
    if (plan.isEmpty) return;
    _suppressAutoSwap();
    for (final objectId in plan.activateObjectIds) {
      if (objectId >= 0) widget.services.activateWindow(objectId);
    }
    for (final windowId in plan.minimizeWindowIds) {
      if (windowId >= 0) widget.services.minimizeWindow(windowId);
    }
  }

  void _tryAutoSwapForFocus(int? nextObjectId, {bool force = false}) {
    if (!kitStageManagerBuiltinActive || nextObjectId == null) return;
    if (!force && nextObjectId == _lastAutoSwappedFocusId) return;

    final state = ref.read(shellControllerProvider);
    final activeWorkspace = ref
        .read(widget.services.workspace(widget.monitorId))
        .active;
    final snaps = _snapshotsFrom(state.openAppWindows, nextObjectId);

    // Wait until `_refreshWindows` has populated the newly focused window in
    // `openAppWindows` before locking `_lastAutoSwappedFocusId`.
    StageWindowSnapshot? focusedWin;
    for (final w in snaps) {
      if (w.objectId == nextObjectId &&
          w.isUserApp &&
          w.monitorId == widget.monitorId &&
          w.workspaceId == activeWorkspace &&
          !w.minimized) {
        focusedWin = w;
        break;
      }
    }
    if (focusedWin == null) return;

    _lastAutoSwappedFocusId = nextObjectId;
    _engine.touchRecency(_engine.groupKeyForApp(focusedWin.appId));

    if (!kitStageManagerAutoSwap.value) return;
    if (!force && DateTime.now().isBefore(_suppressAutoSwapUntil)) return;

    final plan = _engine.planAutoSwapForFocus(
      monitorId: widget.monitorId,
      workspaceId: activeWorkspace,
      focusedObjectId: nextObjectId,
      windows: snaps,
    );
    _executePlan(plan);
  }

  void _switchTo(
    String groupKey,
    List<StageWindowSnapshot> snaps,
    int activeWorkspace,
  ) {
    _executePlan(
      _engine.planSwitchToGroup(
        monitorId: widget.monitorId,
        workspaceId: activeWorkspace,
        targetGroupKey: groupKey,
        windows: snaps,
      ),
    );
  }

  void _mergeIntoActive(
    String groupKey,
    List<StageWindowSnapshot> snaps,
    int activeWorkspace,
  ) {
    final plan = _engine.planMergeIntoActiveStage(
      monitorId: widget.monitorId,
      workspaceId: activeWorkspace,
      sourceGroupKey: groupKey,
      windows: snaps,
    );
    setKitStageManagerCustomGroups(_engine.customGroups);
    _executePlan(plan);
  }

  void _splitGroup(String groupKey) {
    if (_engine.splitGroup(groupKey)) {
      _suppressAutoSwap();
      setKitStageManagerCustomGroups(_engine.customGroups);
    }
  }

  void _removeAppFromGroup(
    String appId,
    List<StageWindowSnapshot> snaps,
    int activeWorkspace, {
    bool minimizeRemoved = false,
  }) {
    if (!_engine.removeAppFromCustomGroup(appId)) return;
    _suppressAutoSwap();
    setKitStageManagerCustomGroups(_engine.customGroups);
    if (minimizeRemoved) {
      final norm = StageManagerEngine.normalizeAppId(appId);
      for (final w in snaps) {
        if (w.isUserApp &&
            w.monitorId == widget.monitorId &&
            w.workspaceId == activeWorkspace &&
            !w.minimized &&
            StageManagerEngine.normalizeAppId(w.appId) == norm &&
            w.windowId >= 0) {
          widget.services.minimizeWindow(w.windowId);
        }
      }
    }
  }

  void _minimizeGroup(StageGroupCard group) {
    _suppressAutoSwap();
    for (final w in group.windows) {
      if (w.windowId >= 0 && !w.minimized) {
        widget.services.minimizeWindow(w.windowId);
      }
    }
  }

  void _onEdgeEnter() {
    _autoHideTimer?.cancel();
    if (_pointerRevealed) return;
    _edgeRevealTimer?.cancel();
    _edgeRevealTimer = Timer(const Duration(milliseconds: 200), () {
      if (mounted) setState(() => _pointerRevealed = true);
    });
  }

  void _onEdgeExit() => _edgeRevealTimer?.cancel();

  void _onStripEnter() => _autoHideTimer?.cancel();

  void _onStripExit() {
    if (_hoveredIndex != null && mounted) {
      setState(() => _hoveredIndex = null);
    }
    if (!_pointerRevealed || _menuOpen || _draggingCard) return;
    _autoHideTimer?.cancel();
    _autoHideTimer = Timer(const Duration(milliseconds: 520), () {
      if (mounted && !_menuOpen && !_draggingCard) {
        setState(() => _pointerRevealed = false);
      }
    });
  }

  /// Compact pill shown above the sidebar when the currently active stage holds
  /// a merged multi-app workspace, allowing single-app removal or full split.
  Widget _buildActiveMultiAppPill(
    BuildContext context,
    StageGroupCard activeStage,
    List<StageWindowSnapshot> snaps,
    int activeWorkspace,
  ) {
    final zh = kitIsChinese(context);
    final dark = context.shellTheme.brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: ShapeDecoration(
        shape: ContinuousCorners(
          radius: 12,
          side: BorderSide(
            color: dark
                ? Colors.white.withValues(alpha: 0.18)
                : Colors.black.withValues(alpha: 0.10),
          ),
        ),
        color: dark ? const Color(0xD61B1D24) : const Color(0xECFFFFFF),
        shadows: const <BoxShadow>[
          BoxShadow(
            color: Color(0x36000000),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  zh ? '当前合并舞台' : 'Active Group',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: dark ? Colors.white70 : const Color(0xFF555558),
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _splitGroup(activeStage.groupKey),
                child: Text(
                  zh ? '拆分' : 'Split',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0A84FF),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final appId in activeStage.appIds)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: widget.services.buildApplicationIcon(context, appId),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      appId.split('.').last,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: dark ? Colors.white : const Color(0xFF1D1D1F),
                      ),
                    ),
                  ),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _removeAppFromGroup(
                      appId,
                      snaps,
                      activeWorkspace,
                      minimizeRemoved: true,
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      size: 13,
                      color: dark ? Colors.white54 : const Color(0xFF6E6E73),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCenterDropZone(
    BuildContext context,
    List<StageWindowSnapshot> snaps,
    int activeWorkspace,
  ) {
    final zh = kitIsChinese(context);
    final dark = context.shellTheme.brightness == Brightness.dark;
    return Align(
      alignment: Alignment.center,
      child: ShellInputRegion(
        debugLabel: 'stage-manager-drop-zone',
        child: DragTarget<String>(
          onAcceptWithDetails: (details) =>
              _mergeIntoActive(details.data, snaps, activeWorkspace),
          builder: (context, candidates, _) {
            final hot = candidates.isNotEmpty;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              decoration: ShapeDecoration(
                shape: ContinuousCorners(
                  radius: 18,
                  side: BorderSide(
                    color: hot
                        ? const Color(0xFF0A84FF)
                        : Colors.white.withValues(alpha: dark ? 0.24 : 0.65),
                    width: hot ? 1.8 : 1.0,
                  ),
                ),
                color: dark
                    ? const Color(0xD81B1D22)
                    : const Color(0xEBF5F7FA),
                shadows: const <BoxShadow>[
                  BoxShadow(
                    color: Color(0x45000000),
                    blurRadius: 24,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    Icons.add_to_photos_rounded,
                    size: 18,
                    color: hot
                        ? const Color(0xFF0A84FF)
                        : (dark ? Colors.white : const Color(0xFF1D1D1F)),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    zh
                        ? '释放以合并到当前工作舞台'
                        : 'Drop to add to current stage',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: dark ? Colors.white : const Color(0xFF1D1D1F),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDemo = debugStageManagerDemoMonitor.value == widget.monitorId;
    if (!kitStageManagerBuiltinActive && !isDemo) {
      return const SizedBox.shrink();
    }

    ref.listen<(int?, int)>(
      shellControllerProvider.select(
        (s) => (
          s.foregroundObjectId,
          s.openAppWindows.where((w) => !w.minimized).length,
        ),
      ),
      (_, next) => _tryAutoSwapForFocus(next.$1),
    );

    final openWindows = ref.watch(
      shellControllerProvider.select((s) => s.openAppWindows),
    );
    final fgObjectId = ref.watch(
      shellControllerProvider.select((s) => s.foregroundWindow?.objectId),
    );
    final activeWorkspace = ref
        .watch(widget.services.workspace(widget.monitorId))
        .active;
    final snaps = _snapshotsFrom(openWindows, fgObjectId);
    final built = _engine.buildGroups(
      monitorId: widget.monitorId,
      workspaceId: activeWorkspace,
      windows: snaps,
      maxSidebarGroups: 6,
    );
    final groups = built.sidebarGroups.isNotEmpty
        ? built.sidebarGroups
        : (isDemo ? _demoGroups() : const <StageGroupCard>[]);
    final activeMultiApp =
        built.activeStage != null && built.activeStage!.isCustomMultiApp
        ? built.activeStage
        : null;
    if (groups.isEmpty && activeMultiApp == null) {
      return const SizedBox.shrink();
    }

    final side = kitStageManagerSide.value;
    final isRight = side == StageManagerSide.right;
    final metrics = StageCardMetrics.forSizeMode(kitStageManagerCardSize.value);
    final perspective3d = kitStageManagerPerspective3d.value;

    final stripTop = widget.outputRect.top + 56.0;
    final stripHeight = (widget.outputRect.height - 148.0).clamp(
      180.0,
      widget.outputRect.height,
    );
    final stripLeft = isRight
        ? widget.outputRect.right - metrics.panelWidth
        : widget.outputRect.left;

    final covered =
        !isDemo &&
        StageManagerEngine.isSidebarCovered(
          monitorId: widget.monitorId,
          workspaceId: activeWorkspace,
          windows: snaps,
          sidebarLeft: stripLeft,
          sidebarTop: stripTop,
          sidebarWidth: metrics.panelWidth,
          sidebarHeight: stripHeight,
        );
    final hidden =
        kitStageManagerAutoHide.value &&
        covered &&
        !_pointerRevealed &&
        !_menuOpen &&
        !_draggingCard;

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        if (_draggingCard) _buildCenterDropZone(context, snaps, activeWorkspace),
        if (hidden)
          Positioned(
            left: isRight ? null : 0,
            right: isRight ? 0 : null,
            top: 56,
            bottom: 92,
            width: 8,
            child: ShellInputRegion(
              debugLabel: 'stage-manager-edge-trigger.${widget.monitorId}',
              child: MouseRegion(
                onEnter: (_) => _onEdgeEnter(),
                onExit: (_) => _onEdgeExit(),
                child: const ColoredBox(color: Color(0x00000000)),
              ),
            ),
          ),
        Positioned(
          left: isRight ? null : 10,
          right: isRight ? 10 : null,
          top: 48,
          bottom: 92,
          width: metrics.panelWidth,
          child: IgnorePointer(
            ignoring: hidden,
            child: AnimatedSlide(
              offset: hidden
                  ? Offset(isRight ? 1.15 : -1.15, 0)
                  : Offset.zero,
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              child: AnimatedOpacity(
                opacity: hidden ? 0.0 : 1.0,
                duration: const Duration(milliseconds: 180),
                child: Center(
                  child: ShellInputRegion(
                    debugLabel: 'stage-manager-strip.${widget.monitorId}',
                    active: !hidden,
                    child: MouseRegion(
                      onEnter: (_) => _onStripEnter(),
                      onExit: (_) => _onStripExit(),
                      child: SingleChildScrollView(
                        clipBehavior: Clip.none,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: isRight
                              ? CrossAxisAlignment.end
                              : CrossAxisAlignment.start,
                          children: <Widget>[
                            if (activeMultiApp != null)
                              _buildActiveMultiAppPill(
                                context,
                                activeMultiApp,
                                snaps,
                                activeWorkspace,
                              ),
                            for (var i = 0; i < groups.length; i++) ...<Widget>[
                              if (i > 0) SizedBox(height: metrics.cardGap),
                              StageManagerGroupCardWidget(
                                key: ValueKey<String>(groups[i].groupKey),
                                group: groups[i],
                                metrics: metrics,
                                side: side,
                                perspective3d: perspective3d,
                                scale: StageCardMetrics.cardScale(
                                  i,
                                  _hoveredIndex,
                                ),
                                hovered: _hoveredIndex == i,
                                services: widget.services,
                                onHoverChanged: (hover) {
                                  if (!mounted) return;
                                  setState(() {
                                    if (hover) {
                                      _hoveredIndex = i;
                                    } else if (_hoveredIndex == i) {
                                      _hoveredIndex = null;
                                    }
                                  });
                                },
                                onSwitch: () => _switchTo(
                                  groups[i].groupKey,
                                  snaps,
                                  activeWorkspace,
                                ),
                                onMerge: () => _mergeIntoActive(
                                  groups[i].groupKey,
                                  snaps,
                                  activeWorkspace,
                                ),
                                onSplit: () => _splitGroup(groups[i].groupKey),
                                onRemoveApp: (appId) => _removeAppFromGroup(
                                  appId,
                                  snaps,
                                  activeWorkspace,
                                ),
                                onMinimizeGroup: () =>
                                    _minimizeGroup(groups[i]),
                                onMenuOpenChanged: (open) {
                                  if (mounted) {
                                    setState(() => _menuOpen = open);
                                  }
                                },
                                onDragChanged: (dragging) {
                                  if (mounted) {
                                    setState(() => _draggingCard = dragging);
                                  }
                                },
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
}
