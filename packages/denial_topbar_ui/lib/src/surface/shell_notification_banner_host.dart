import 'dart:async';
import 'dart:io' show File;
import 'dart:math' as math;

import 'package:denial_design/continuous_corners.dart'
    show continuousRoundedRectPath;
import 'package:denial_design/kit_chrome_spec.dart'
    show KitBannerAnchor, KitOverlayChromeSkin;
import 'package:denial_design/kit_glass.dart' show KitGlass, kitMaterialOf;
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_layer.dart' show kitOpenPanel;
import 'package:denial_design/kit_material.dart' show KitSurfaceMode, KitTier;
import 'package:denial_design/kit_notification_routing.dart';
import 'package:denial_design/kit_store.dart' show kitStore;
import 'package:denial_design/kit_style.dart'
    show KitScaleScope, KitStyle, kitDockEnabled, kitShellScale, resolveKitScale;
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:denial_flutter_sdk/models.dart'
    show
        DesktopNotification,
        DesktopNotificationAction,
        DesktopNotificationUrgency,
        PanelEdge,
        ShellPopupAnchor,
        ShellPopupPlacement;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/settings.dart'
    show ShellOverlaySurface, shellSettingsProvider;
import 'package:denial_flutter_sdk/state.dart'
    show desktopNotificationsProvider;
import 'package:denial_flutter_sdk/surfaces.dart'
    show ShellScaleViewport, ShellSurfaceEnvironment;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_reserve.dart' show KitBarMode;
import 'package:denial_module_engine/shell_surface_runtime.dart'
    show shellSurfaceRuntime;
import 'package:denial_services/notification_history_store.dart'
    show
        NotificationFilterRule,
        NotificationRuleAction,
        shellNotificationHistory;
import 'package:flutter/physics.dart' show SpringDescription, SpringSimulation;
import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../island/island_options.dart';
import 'shell_manifest_work_area.dart' show BarSideEdge, effectiveTopBarSide;
import 'shell_top_right_stack.dart'
    show
        SystemStatusCategory,
        SystemStatusPreferences,
        doesOpenPanelBlockTopRightSurface,
        isDuplicateExternalSystemNotification,
        shellMountedIslands,
        shellSystemStatusPrefs,
        shellTopRightStack,
        shouldSurfaceBannerUnderDnd;

const String _kNotificationDeliveryStoreKey = 'notificationDeliveryMode';

const ShellPopupPlacement _kSuppressedCoreBannerPlacement =
    ShellPopupPlacement(
      anchor: ShellPopupAnchor.topRight,
      width: 0,
      height: 0,
      margin: 0,
      hoverTriggerEnabled: false,
    );

/// Exact critically-damped entrance spring measured frame-by-frame on
/// `macOS`: starts completely off the right screen edge,
/// settles to `0` in ~390 ms with zero overshoot.
const SpringDescription _kMacEnterSpring = SpringDescription(
  mass: 1.0,
  stiffness: 450.0,
  damping: 42.43,
);

/// Brisk rubber-band return spring when a partial horizontal swipe is released
/// below the dismiss threshold.
const SpringDescription _kMacSnapBackSpring = SpringDescription(
  mass: 1.0,
  stiffness: 520.0,
  damping: 36.0,
);

/// Exit fling duration matching real `macOS` (`~240 ms` accelerating off
/// the right screen edge).
const Duration _kMacExitDuration = Duration(milliseconds: 240);

/// Persisted notification banner delivery preference, defaulting to macOS's
/// native top-right Liquid Glass banner stack while keeping the Dynamic Island
/// free for Live Activities.
final ValueNotifier<KitNotificationDeliveryMode> kitNotificationDeliveryMode =
    ValueNotifier<KitNotificationDeliveryMode>(
      KitNotificationDeliveryMode.fromKey(
        kitStore.read()[_kNotificationDeliveryStoreKey],
      ),
    );

/// Updates and persists the notification banner delivery route.
void setKitNotificationDeliveryMode(KitNotificationDeliveryMode mode) {
  if (kitNotificationDeliveryMode.value == mode) return;
  kitNotificationDeliveryMode.value = mode;
  kitStore.put(_kNotificationDeliveryStoreKey, mode.key);
}

/// Shared single-source-of-truth router consumed by both the top-right banner
/// host and the Dynamic Island so no notification ever double-pops.
bool shouldRouteNotificationToIsland({
  required DesktopNotification notification,
  required bool islandPresent,
  required bool islandNotificationsAllowed,
}) {
  final target = resolveNotificationBannerTarget(
    mode: kitNotificationDeliveryMode.value,
    islandPresent: islandPresent,
    islandNotificationsAllowed: islandNotificationsAllowed,
    isCritical: notification.urgency == DesktopNotificationUrgency.critical,
  );
  return target == KitNotificationTarget.island;
}

/// Resolves whether the Dynamic Island is currently mounted and visible on the
/// top bar (or standalone notch/floating surface) for [env] and [settings].
bool isDynamicIslandVisibleForNotifications({
  required ShellSurfaceEnvironment env,
  required BarSettings settings,
}) {
  if (env.fullscreen || env.locked || env.overview) return false;
  if (shellMountedIslands.isMountedOn(env.output.monitorId)) {
    return true;
  }
  if (shellMountedIslands.hasAnyMounted) {
    // At least one monitor has a live Island mounted, and this output does not.
    return false;
  }
  final hostSide = effectiveTopBarSide(env.settings.layout);
  final side = settings.barSide.resolve(hostSide);
  final isTop = side == PanelEdge.top || side == PanelEdge.hidden;
  if (!isTop) return false;
  final mode = shellSurfaceRuntime.effectiveBarMode(
    dockEnabled: kitDockEnabled.value,
  );
  if (mode == KitBarMode.hidden) return false;
  return IslandOptions(settings, mode: mode, top: true).present;
}

/// Evaluates whether [note] passes user rules (mute / temporary mute /
/// silentHistory), DND (`pinTop` / `critical` passthrough), low-urgency quiet
/// delivery, and external daemon deduplication. Shared by both the top-right
/// banner host and the Dynamic Island so rules behave identically everywhere.
bool shouldSurfaceDesktopNotification({
  required DesktopNotification note,
  required bool doNotDisturb,
  required BarSettings barSettings,
  required SystemStatusPreferences statusPrefs,
}) {
  final appName = _displayAppName(note);
  final ruleAction = shellNotificationHistory.evaluateAction(
    appName: appName,
    summary: note.summary,
    body: note.body,
  );
  if (ruleAction == NotificationRuleAction.mute ||
      ruleAction == NotificationRuleAction.silentHistory) {
    return false;
  }
  final isCritical = note.urgency == DesktopNotificationUrgency.critical;
  final isPinnedRule = ruleAction == NotificationRuleAction.pinTop;
  if (!shouldSurfaceBannerUnderDnd(
    doNotDisturb: doNotDisturb,
    isCritical: isCritical,
    isPinnedRule: isPinnedRule,
  )) {
    return false;
  }
  if (note.urgency == DesktopNotificationUrgency.low && !isPinnedRule) {
    return false;
  }
  if (isDuplicateExternalSystemNotification(
    appName: appName,
    summary: note.summary,
    body: note.body,
    isCritical: isCritical,
    bluetoothAlertsEnabled:
        barSettings.activityStatus &&
        statusPrefs.isCategoryEnabled(SystemStatusCategory.bluetooth),
    wifiAlertsEnabled:
        barSettings.activityStatus &&
        statusPrefs.isCategoryEnabled(SystemStatusCategory.wifi),
    dedupEnabled: statusPrefs.externalStatusDedup,
  )) {
    return false;
  }
  return true;
}

/// Selects the highest-priority live desktop notification routed to the
/// Dynamic Island, applying the exact same filter, DND passthrough, and dedup
/// rules as [ShellNotificationBannerHost].
DesktopNotification? selectLiveNotificationForIsland({
  required Map<int, DesktopNotification> active,
  required List<int> bannerQueue,
  required Set<int> pendingDismissals,
  required bool doNotDisturb,
  required BarSettings barSettings,
}) {
  final statusPrefs = shellSystemStatusPrefs.value;
  for (final id in bannerQueue) {
    final note = active[id];
    if (note == null || note.historyOnly || pendingDismissals.contains(id)) {
      continue;
    }
    if (!shouldSurfaceDesktopNotification(
      note: note,
      doNotDisturb: doNotDisturb,
      barSettings: barSettings,
      statusPrefs: statusPrefs,
    )) {
      continue;
    }
    if (!shouldRouteNotificationToIsland(
      notification: note,
      islandPresent: true,
      islandNotificationsAllowed: barSettings.activityNotifications,
    )) {
      continue;
    }
    return note;
  }
  return null;
}

class _TrackedBanner {
  _TrackedBanner({required this.notification});

  DesktopNotification notification;
  bool exiting = false;
}

/// Display-adaptive macOS Liquid Glass top-right desktop notification banner
/// stack mounted on the primary output's `aboveWindows` layer.
///
/// Uses [resolveMacBannerGeometry] to adapt width, margins, stack gap,
/// typography, and continuous corners automatically to the active monitor's
/// logical resolution, matching real `macOS` (`AXUIElement` 0.5 pt
/// baseline at `2560 x 1440`) and scaling smoothly across `1080p`, ultrawide,
/// and `4K` displays.
class ShellNotificationBannerHost extends ConsumerStatefulWidget {
  const ShellNotificationBannerHost({
    required this.environment,
    required this.services,
    required this.topBarHeight,
    this.bottomBarHeight = 0.0,
    super.key,
  });

  final ShellSurfaceEnvironment environment;
  final ShellServices services;
  final double topBarHeight;
  final double bottomBarHeight;

  @override
  ConsumerState<ShellNotificationBannerHost> createState() =>
      _ShellNotificationBannerHostState();
}

class _ShellNotificationBannerHostState
    extends ConsumerState<ShellNotificationBannerHost> {
  static const double _reach = 6.0;

  final List<_TrackedBanner> _tracked = <_TrackedBanner>[];
  final Map<int, double> _heights = <int, double>{};
  bool _suppressScheduled = false;

  @override
  void initState() {
    super.initState();
    kitNotificationDeliveryMode.addListener(_onChanged);
    kitOpenPanel.addListener(_onChanged);
    kitShellScale.addListener(_onChanged);
    shellTopRightStack.addListener(_onChanged);
    shellSystemStatusPrefs.addListener(_onChanged);
    shellMountedIslands.addListener(_onChanged);
  }

  @override
  void dispose() {
    kitNotificationDeliveryMode.removeListener(_onChanged);
    kitOpenPanel.removeListener(_onChanged);
    kitShellScale.removeListener(_onChanged);
    shellTopRightStack.removeListener(_onChanged);
    shellSystemStatusPrefs.removeListener(_onChanged);
    shellMountedIslands.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _ensureCoreBannerSuppressed() {
    final corePlacement = ref.watch(
      shellSettingsProvider.select((s) => s.overlays.notifications),
    );
    if (corePlacement.width <= 0.0 && corePlacement.height <= 0.0) return;
    if (_suppressScheduled) return;
    _suppressScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _suppressScheduled = false;
      if (!mounted) return;
      final current = ref.read(shellSettingsProvider).overlays.notifications;
      if (current.width <= 0.0 && current.height <= 0.0) return;
      ref
          .read(shellSettingsProvider.notifier)
          .setOverlayPlacement(
            ShellOverlaySurface.notifications,
            _kSuppressedCoreBannerPlacement,
          );
    });
  }

  void _reconcileTracked(List<DesktopNotification> liveVisible) {
    final liveById = <int, DesktopNotification>{
      for (final n in liveVisible) n.id: n,
    };

    for (final entry in _tracked) {
      final updated = liveById[entry.notification.id];
      if (updated != null) {
        entry.notification = updated;
      } else {
        entry.exiting = true;
      }
    }

    final existingIds = <int>{for (final e in _tracked) e.notification.id};
    var insertAt = 0;
    for (final note in liveVisible) {
      if (!existingIds.contains(note.id)) {
        _tracked.insert(insertAt, _TrackedBanner(notification: note));
        insertAt++;
      }
    }
  }

  void _markExiting(int id) {
    if (!mounted) return;
    for (final e in _tracked) {
      if (e.notification.id == id && !e.exiting) {
        setState(() => e.exiting = true);
        return;
      }
    }
  }

  void _removeExited(int id) {
    if (!mounted) return;
    final before = _tracked.length;
    _tracked.removeWhere((e) => e.notification.id == id);
    _heights.remove(id);
    if (_tracked.length != before) {
      setState(() {});
    }
  }

  void _recordHeight(int id, double height) {
    if (height <= 0.0) return;
    final prev = _heights[id];
    if (prev != null && (prev - height).abs() < 0.5) return;
    _heights[id] = height;
    if (mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    _ensureCoreBannerSuppressed();

    final env = widget.environment;
    if (env.locked ||
        env.overview ||
        doesOpenPanelBlockTopRightSurface(kitOpenPanel.value)) {
      _tracked.clear();
      _heights.clear();
      return const SizedBox.shrink();
    }

    final barSettings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final islandPresent = isDynamicIslandVisibleForNotifications(
      env: env,
      settings: barSettings,
    );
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
    final statusPrefs = shellSystemStatusPrefs.value;

    final liveVisible = <DesktopNotification>[];
    final seenApps = <String>{};
    for (final id in notifSlice.queue) {
      final note = notifSlice.active[id];
      if (note == null ||
          note.historyOnly ||
          notifSlice.pending.contains(id)) {
        continue;
      }
      if (!shouldSurfaceDesktopNotification(
        note: note,
        doNotDisturb: notifSlice.dnd,
        barSettings: barSettings,
        statusPrefs: statusPrefs,
      )) {
        continue;
      }
      final appName = _displayAppName(note);
      final isCritical = note.urgency == DesktopNotificationUrgency.critical;
      if (shouldRouteNotificationToIsland(
        notification: note,
        islandPresent: islandPresent,
        islandNotificationsAllowed: barSettings.activityNotifications,
      )) {
        continue;
      }
      // Coalesce multiple live banners from the same app so the newest alert
      // replaces the older banner cleanly (matching macOS), while older
      // notifications remain accessible in Notification Center history.
      final appKey = appName.toLowerCase();
      if (appKey.isNotEmpty && !isCritical && !seenApps.add(appKey)) {
        continue;
      }
      liveVisible.add(note);
      if (liveVisible.length >=
          MacNotificationBannerMetrics.maxVisibleBanners) {
        break;
      }
    }

    _reconcileTracked(liveVisible);
    if (_tracked.isEmpty) return const SizedBox.shrink();

    final hostScale = env.shellScale > 0 ? env.shellScale : 1.0;
    final effectiveScale = resolveKitScale(env.shellScale, kitShellScale.value);
    final relativeScale = effectiveScale / hostScale;
    final shellW = env.output.logicalRect.width / relativeScale;
    final shellH = env.output.logicalRect.height / relativeScale;
    final geom = resolveMacBannerGeometry(
      logicalWidth: shellW,
      logicalHeight: shellH,
    );
    final defaultBoxH = 68.0 + _reach;

    final style = KitStyle.of(context);
    final anchor = style.chrome.notificationAnchor;
    final skin = style.chrome.overlaySkin;
    final accent = style.accent(context.shellTheme);

    final topBase = env.fullscreen
        ? geom.topGap
        : (widget.topBarHeight > 0.0 ? widget.topBarHeight : 30.0) +
              geom.topGap;
    final bottomBase = env.fullscreen
        ? 14.0
        : (widget.bottomBarHeight > 0.0 ? widget.bottomBarHeight : 0.0) + 12.0;

    final controller = ref.read(desktopNotificationsProvider.notifier);

    var activeCursorY = 0.0;
    final slotOffsets = <int, double>{};
    var maxExtent = 0.0;
    for (final entry in _tracked) {
      final id = entry.notification.id;
      final boxH = _heights[id] ?? defaultBoxH;
      final plateH = math.max(0.0, boxH - _reach);
      slotOffsets[id] = activeCursorY;
      maxExtent = math.max(maxExtent, activeCursorY + boxH + 28.0);
      if (!entry.exiting) {
        activeCursorY += plateH + geom.stackGap;
      }
    }

    final stackWidth = geom.width + _reach * 2;
    final stackHeight = math.max(160.0, maxExtent);
    final isBottom = anchor == KitBannerAnchor.bottomRight;
    final isTopCenter = anchor == KitBannerAnchor.topCenter;
    final coordinatedTop = math.max(
      8.0,
      topBase +
          (anchor == KitBannerAnchor.topRight
              ? shellTopRightStack.bannerTopOffset
              : 0.0) -
          _reach,
    );
    final centeredLeft = math.max(8.0, (shellW - stackWidth) / 2.0);
    final scaledBody = KitScaleScope(
      effectiveScale: effectiveScale,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          AnimatedPositioned(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            top: isBottom ? null : coordinatedTop,
            bottom: isBottom ? bottomBase : null,
            left: isTopCenter ? centeredLeft : null,
            right: isTopCenter ? null : geom.rightMargin - _reach,
            width: stackWidth,
            height: stackHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                for (final entry in _tracked)
                  AnimatedPositioned(
                    key: ValueKey<int>(entry.notification.id),
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOutCubic,
                    left: 0.0,
                    right: 0.0,
                    top: isBottom
                        ? null
                        : (slotOffsets[entry.notification.id] ?? 0.0),
                    bottom: isBottom
                        ? (slotOffsets[entry.notification.id] ?? 0.0)
                        : null,
                    child: _MeasureHeight(
                      onHeight: (h) =>
                          _recordHeight(entry.notification.id, h),
                      child: _MacNotificationBannerCard(
                        notification: entry.notification,
                        services: widget.services,
                        geom: geom,
                        reach: _reach,
                        skin: skin,
                        anchor: anchor,
                        accent: accent,
                        externalExit: entry.exiting,
                        onExitStart: () =>
                            _markExiting(entry.notification.id),
                        onHideRequest: () =>
                            controller.hideBanner(entry.notification.id),
                        onExitComplete: () =>
                            _removeExited(entry.notification.id),
                        onActivate: () => controller.invokeDefaultAction(
                          entry.notification.id,
                        ),
                        onAction: (actionKey) => controller.invokeAction(
                          entry.notification.id,
                          actionKey,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    return Positioned.fill(
      child: (relativeScale - 1.0).abs() > 0.005
          ? ShellScaleViewport(scale: relativeScale, child: scaledBody)
          : scaledBody,
    );
  }
}

class _MacNotificationBannerCard extends StatefulWidget {
  const _MacNotificationBannerCard({
    required this.notification,
    required this.services,
    required this.geom,
    required this.reach,
    required this.skin,
    required this.anchor,
    required this.accent,
    required this.externalExit,
    required this.onExitStart,
    required this.onHideRequest,
    required this.onExitComplete,
    required this.onActivate,
    required this.onAction,
  });

  final DesktopNotification notification;
  final ShellServices services;
  final MacBannerGeometry geom;
  final double reach;
  final KitOverlayChromeSkin skin;
  final KitBannerAnchor anchor;
  final Color accent;
  final bool externalExit;
  final VoidCallback onExitStart;
  final VoidCallback onHideRequest;
  final VoidCallback onExitComplete;
  final VoidCallback onActivate;
  final ValueChanged<String> onAction;

  @override
  State<_MacNotificationBannerCard> createState() =>
      _MacNotificationBannerCardState();
}

class _MacNotificationBannerCardState
    extends State<_MacNotificationBannerCard>
    with SingleTickerProviderStateMixin {
  static final RegExp _newlineCollapse = RegExp(r'\s*\n\s*');

  late final AnimationController _slideX = AnimationController.unbounded(
    vsync: this,
    value: widget.geom.offscreenDx,
  );
  Timer? _autoHideTimer;
  bool _hovered = false;
  bool _closeHovered = false;
  bool _optionsOpen = false;
  bool _dragging = false;
  bool _exiting = false;

  bool get _isCritical =>
      widget.notification.urgency == DesktopNotificationUrgency.critical;

  @override
  void initState() {
    super.initState();
    unawaited(
      _slideX.animateWith(
        SpringSimulation(
          _kMacEnterSpring,
          widget.geom.offscreenDx,
          0.0,
          0.0,
        ),
      ),
    );
    _armAutoHide(MacNotificationBannerMetrics.autoHideMs);
  }

  @override
  void didUpdateWidget(covariant _MacNotificationBannerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.externalExit && !_exiting) {
      _runExitFling(notifyHide: false);
      return;
    }
    if (oldWidget.notification.summary != widget.notification.summary ||
        oldWidget.notification.body != widget.notification.body ||
        oldWidget.notification.progress != widget.notification.progress) {
      if (!_hovered && !_exiting) {
        _armAutoHide(MacNotificationBannerMetrics.autoHideMs);
      }
    }
  }

  @override
  void dispose() {
    _autoHideTimer?.cancel();
    _slideX.dispose();
    super.dispose();
  }

  void _armAutoHide(int durationMs) {
    _autoHideTimer?.cancel();
    if (_isCritical || _exiting || _optionsOpen) return;
    _autoHideTimer = Timer(Duration(milliseconds: durationMs), () {
      if (!mounted || _hovered || _dragging || _exiting || _optionsOpen) return;
      _runExitFling(notifyHide: true);
    });
  }

  void _muteApp(String appName, {Duration? duration}) {
    final clean = appName.trim();
    if (clean.isNotEmpty) {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      shellNotificationHistory.addRule(
        NotificationFilterRule(
          id: duration != null
              ? 'mute_1h_${clean.toLowerCase()}'
              : 'mute_${nowMs}',
          appPattern: clean,
          action: NotificationRuleAction.mute,
          expiresAtMs: duration == null ? null : nowMs + duration.inMilliseconds,
        ),
      );
    }
    _runExitFling(notifyHide: true);
  }

  void _deliverQuietly(String appName) {
    final clean = appName.trim();
    if (clean.isNotEmpty) {
      shellNotificationHistory.addRule(
        NotificationFilterRule(
          id: 'quiet_${clean.toLowerCase()}',
          appPattern: clean,
          action: NotificationRuleAction.silentHistory,
        ),
      );
    }
    _runExitFling(notifyHide: true);
  }

  void _runExitFling({required bool notifyHide, double velocity = 0.0}) {
    if (_exiting) return;
    _exiting = true;
    _autoHideTimer?.cancel();
    widget.onExitStart();
    if (_hovered || _closeHovered) {
      setState(() {
        _hovered = false;
        _closeHovered = false;
      });
    }
    final offscreen = widget.geom.offscreenDx;
    final remaining = (offscreen - _slideX.value).clamp(24.0, offscreen);
    final fraction = (remaining / offscreen).clamp(0.35, 1.0);
    final ms = (_kMacExitDuration.inMilliseconds * fraction).round();
    unawaited(
      _slideX
          .animateTo(
            offscreen,
            duration: Duration(milliseconds: math.max(95, ms)),
            curve: velocity > 480.0 ? Curves.easeOutCubic : Curves.easeInCubic,
          )
          .whenComplete(() {
            if (!mounted) return;
            if (notifyHide) widget.onHideRequest();
            widget.onExitComplete();
          }),
    );
  }

  void _handleDragStart(DragStartDetails _) {
    if (_exiting) return;
    _dragging = true;
    _autoHideTimer?.cancel();
    _slideX.stop();
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (_exiting) return;
    final next = _slideX.value + details.delta.dx;
    _slideX.value = next >= 0.0 ? next : next * 0.20;
  }

  void _handleDragEnd(DragEndDetails details) {
    if (_exiting) return;
    _dragging = false;
    final vx = details.velocity.pixelsPerSecond.dx;
    if (_slideX.value >= widget.geom.swipeDismissThreshold || vx >= 480.0) {
      _runExitFling(notifyHide: true, velocity: vx);
      return;
    }
    unawaited(
      _slideX.animateWith(
        SpringSimulation(_kMacSnapBackSpring, _slideX.value, 0.0, vx),
      ),
    );
    if (!_hovered) {
      _armAutoHide(MacNotificationBannerMetrics.hoverResumeMs);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final isDark = theme.brightness == Brightness.dark;
    final geom = widget.geom;
    final note = widget.notification;
    final title = note.summary.trim().isNotEmpty
        ? note.summary.trim()
        : _displayAppName(note);
    final appName = _displayAppName(note);
    final showSubtitle =
        appName.isNotEmpty && appName.toLowerCase() != title.toLowerCase();
    final body = note.body.trim().replaceAll(_newlineCollapse, ' ');
    final iconId = note.desktopEntry.trim().isNotEmpty
        ? note.desktopEntry.trim()
        : (note.appIcon.trim().isNotEmpty
              ? note.appIcon.trim()
              : note.appName.trim());
    final imagePath = note.imagePath.trim();
    final actions = _visibleActions(note.actions);
    final reach = widget.reach;

    final cardContent = _buildCardBody(
      context,
      geom: geom,
      isDark: isDark,
      zh: kitIsChinese(context),
      appName: appName,
      title: title,
      subtitle: showSubtitle ? appName : '',
      body: body,
      iconId: iconId,
      imagePath: imagePath,
      progress: note.hasProgress ? note.progress.clamp(0, 100) / 100.0 : null,
      actions: actions,
    );

    return AnimatedBuilder(
      animation: _slideX,
      builder: (context, child) {
        final offset =
            widget.anchor == KitBannerAnchor.topCenter && !_dragging
            ? Offset(0.0, -_slideX.value * 0.24)
            : Offset(_slideX.value, 0.0);
        return Transform.translate(offset: offset, child: child);
      },
      child: Semantics(
        liveRegion: true,
        label: body.isEmpty ? title : '$title: $body',
        child: ShellInputRegion(
          debugLabel: 'denial_shell.banner.${note.id}',
          child: MouseRegion(
            onEnter: (_) {
              if (_exiting) return;
              _autoHideTimer?.cancel();
              if (!_hovered) setState(() => _hovered = true);
            },
            onExit: (_) {
              if (_hovered || _closeHovered) {
                setState(() {
                  _hovered = false;
                  _closeHovered = false;
                });
              }
              if (!_dragging && !_exiting) {
                _armAutoHide(MacNotificationBannerMetrics.hoverResumeMs);
              }
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (_exiting) return;
                widget.onActivate();
                _runExitFling(notifyHide: true);
              },
              onHorizontalDragStart: _handleDragStart,
              onHorizontalDragUpdate: _handleDragUpdate,
              onHorizontalDragEnd: _handleDragEnd,
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  Padding(
                    padding: EdgeInsets.fromLTRB(reach, reach, reach, 0.0),
                    child: _BannerSurfacePlate(
                      geom: geom,
                      skin: widget.skin,
                      accent: widget.accent,
                      isDark: isDark,
                      isCritical: _isCritical,
                      hovered: _hovered,
                      child: cardContent,
                    ),
                  ),
                  Positioned(
                    left: 0.0,
                    top: 0.0,
                    child: IgnorePointer(
                      ignoring: !_hovered || _exiting,
                      child: AnimatedScale(
                        scale: (_hovered && !_exiting) ? 1.0 : 0.01,
                        duration: const Duration(milliseconds: 140),
                        curve: Curves.easeOutBack,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          onEnter: (_) => setState(() => _closeHovered = true),
                          onExit: (_) => setState(() => _closeHovered = false),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _runExitFling(notifyHide: true),
                            child: Container(
                              width: geom.closeButtonSize,
                              height: geom.closeButtonSize,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isDark
                                    ? (_closeHovered
                                          ? const Color(0xFF4F5461)
                                          : const Color(0xF0353944))
                                    : (_closeHovered
                                          ? const Color(0xFFFFFFFF)
                                          : const Color(0xF5F4F6FA)),
                                border: Border.all(
                                  color: isDark
                                      ? const Color(0x42FFFFFF)
                                      : const Color(0x2E000000),
                                  width: 0.55,
                                ),
                                boxShadow: const <BoxShadow>[
                                  BoxShadow(
                                    color: Color(0x26000000),
                                    blurRadius: 6,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                KitIcons.xmark,
                                size: (geom.closeButtonSize * 0.52).clamp(
                                  9.0,
                                  12.0,
                                ),
                                color: isDark
                                    ? const Color(0xEBFFFFFF)
                                    : const Color(0xC8000000),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCardBody(
    BuildContext context, {
    required MacBannerGeometry geom,
    required bool isDark,
    required bool zh,
    required String appName,
    required String title,
    required String subtitle,
    required String body,
    required String iconId,
    required String imagePath,
    required double? progress,
    required List<DesktopNotificationAction> actions,
  }) {
    final primaryInk = isDark
        ? const Color(0xEBFFFFFF)
        : const Color(0xDF000000);
    final bodyInk = isDark
        ? const Color(0xD2FFFFFF)
        : const Color(0xCC000000);
    final showOptionsTrigger = (_hovered || _optionsOpen) && !_exiting;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        geom.padLeft,
        geom.padTop,
        geom.padRight,
        geom.padBottom,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          _BannerAppIcon(
            iconId: iconId,
            imagePath: imagePath,
            size: geom.appIconSize,
            radius: geom.appIconRadius,
            services: widget.services,
            isDark: isDark,
            isCritical: _isCritical,
          ),
          SizedBox(width: geom.iconTextGap),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    if (_isCritical)
                      Container(
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.only(right: 5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isDark
                              ? const Color(0xFFFF4245)
                              : const Color(0xFFFF383C),
                        ),
                      ),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: MacNotificationBannerMetrics.maxTitleLines,
                        overflow: TextOverflow.ellipsis,
                        style: KitTypography.menuRow.copyWith(
                          fontSize: geom.fontSize,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.08,
                          height: geom.lineHeight,
                          color: primaryInk,
                        ),
                      ),
                    ),
                    if (showOptionsTrigger) ...<Widget>[
                      const SizedBox(width: 6),
                      _BannerActionPill(
                        label: zh
                            ? (_optionsOpen ? '收起' : '选项')
                            : (_optionsOpen ? 'Less' : 'Options'),
                        fontSize: math.max(10.5, geom.fontSize - 1.5),
                        isDark: isDark,
                        onTap: () {
                          _autoHideTimer?.cancel();
                          setState(() => _optionsOpen = !_optionsOpen);
                        },
                      ),
                    ],
                  ],
                ),
                if (subtitle.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(top: geom.lineGap),
                    child: Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitTypography.menuRow.copyWith(
                        fontSize: geom.fontSize,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.06,
                        height: geom.lineHeight,
                        color: primaryInk,
                      ),
                    ),
                  ),
                if (body.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(top: geom.lineGap),
                    child: Text(
                      body,
                      maxLines: MacNotificationBannerMetrics.maxBodyLines,
                      overflow: TextOverflow.ellipsis,
                      style: KitTypography.menuRow.copyWith(
                        fontSize: geom.fontSize,
                        fontWeight: FontWeight.w400,
                        letterSpacing: -0.04,
                        height: geom.lineHeight,
                        color: bodyInk,
                      ),
                    ),
                  ),
                if (progress != null)
                  Padding(
                    padding: EdgeInsets.only(
                      top: math.max(5.0, 6.5 * geom.scale),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: SizedBox(
                        height: math.max(3.5, 4.0 * geom.scale),
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            ColoredBox(
                              color: isDark
                                  ? const Color(0x22FFFFFF)
                                  : const Color(0x16000000),
                            ),
                            AnimatedFractionallySizedBox(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              alignment: Alignment.centerLeft,
                              widthFactor: progress.clamp(0.0, 1.0),
                              child: ColoredBox(
                                color: isDark
                                    ? const Color(0xFF0091FF)
                                    : const Color(0xFF007AFF),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (_optionsOpen)
                  Padding(
                    padding: EdgeInsets.only(
                      top: math.max(5.0, 7.0 * geom.scale),
                    ),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: <Widget>[
                        if (appName.isNotEmpty) ...<Widget>[
                          _BannerActionPill(
                            label: zh ? '静音 1 小时' : 'Mute 1h',
                            fontSize: math.max(11.0, geom.fontSize - 1.0),
                            isDark: isDark,
                            onTap: () => _muteApp(
                              appName,
                              duration: const Duration(hours: 1),
                            ),
                          ),
                          _BannerActionPill(
                            label: zh ? '静默入历史' : 'Deliver Quietly',
                            fontSize: math.max(11.0, geom.fontSize - 1.0),
                            isDark: isDark,
                            onTap: () => _deliverQuietly(appName),
                          ),
                          _BannerActionPill(
                            label: zh ? '静音此应用' : 'Mute App',
                            fontSize: math.max(11.0, geom.fontSize - 1.0),
                            isDark: isDark,
                            onTap: () => _muteApp(appName),
                          ),
                        ],
                        _BannerActionPill(
                          label: zh ? '关闭横幅' : 'Dismiss',
                          fontSize: math.max(11.0, geom.fontSize - 1.0),
                          isDark: isDark,
                          onTap: () => _runExitFling(notifyHide: true),
                        ),
                      ],
                    ),
                  )
                else if (actions.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(top: math.max(5.0, 7.0 * geom.scale)),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: <Widget>[
                        for (final action in actions.take(3))
                          _BannerActionPill(
                            label: action.label,
                            fontSize: math.max(11.0, geom.fontSize - 1.0),
                            isDark: isDark,
                            onTap: () {
                              if (_exiting) return;
                              widget.onAction(action.key);
                              _runExitFling(notifyHide: true);
                            },
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BannerSurfacePlate extends StatelessWidget {
  const _BannerSurfacePlate({
    required this.geom,
    required this.skin,
    required this.accent,
    required this.isDark,
    required this.isCritical,
    required this.hovered,
    required this.child,
  });

  final MacBannerGeometry geom;
  final KitOverlayChromeSkin skin;
  final Color accent;
  final bool isDark;
  final bool isCritical;
  final bool hovered;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final criticalColor = isDark
        ? const Color(0xFFFF453A)
        : const Color(0xFFD92D20);

    switch (skin) {
      case KitOverlayChromeSkin.liquidGlass:
        final radius = geom.cornerRadius;
        final glass = KitGlass(
          material: kitMaterialOf(context, KitTier.card),
          tier: KitTier.card,
          radius: radius,
          opticalSizeHint: 68.0 * geom.scale,
          hover: hovered ? 1.0 : 0.0,
          fill: isDark ? const Color(0x701C1E26) : const Color(0x52FFFFFF),
          overrideLiquidAlpha: true,
          child: child,
        );
        if (!isCritical) return glass;
        return CustomPaint(
          foregroundPainter: _CriticalRimPainter(
            radius: radius,
            isDark: isDark,
          ),
          child: glass,
        );

      case KitOverlayChromeSkin.omarchy:
        return Container(
          decoration: BoxDecoration(
            color: theme.colors.panelBackground.withValues(alpha: 1.0),
            borderRadius: BorderRadius.zero,
            border: Border.all(
              color: isCritical
                  ? criticalColor
                  : accent.withValues(alpha: hovered ? 0.95 : 0.72),
              width: 2.0,
            ),
          ),
          child: child,
        );

      case KitOverlayChromeSkin.adwaita:
        return Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFA2B2B2E) : const Color(0xFAFFFFFF),
            borderRadius: BorderRadius.circular(20.0),
            border: Border.all(
              color: isCritical
                  ? criticalColor.withValues(alpha: 0.75)
                  : (isDark
                        ? const Color(0x24FFFFFF)
                        : const Color(0x1C000000)),
              width: 1.0,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: const Color(0xFF000000).withValues(
                  alpha: isDark ? 0.38 : 0.16,
                ),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: child,
        );

      case KitOverlayChromeSkin.cosmic:
        return Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xF523252C) : const Color(0xF7F2F4F8),
            borderRadius: BorderRadius.circular(14.0),
            border: Border.all(
              color: isCritical
                  ? criticalColor.withValues(alpha: 0.85)
                  : (hovered
                        ? accent.withValues(alpha: 0.75)
                        : (isDark
                              ? const Color(0x2BFFFFFF)
                              : const Color(0x1F000000))),
              width: 1.0,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: const Color(0xFF000000).withValues(
                  alpha: isDark ? 0.34 : 0.14,
                ),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: child,
        );

      case KitOverlayChromeSkin.fluent:
        return KitGlass(
          material: kitMaterialOf(context, KitTier.card),
          tier: KitTier.card,
          radius: 8.0,
          surfaceMode: KitSurfaceMode.blur,
          convexityOverride: 0.0,
          fill: isDark ? const Color(0xD8292929) : const Color(0xE8F9F9F9),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8.0),
              border: Border.all(
                color: isCritical
                    ? criticalColor.withValues(alpha: 0.85)
                    : (isDark
                          ? const Color(0x22FFFFFF)
                          : const Color(0x18000000)),
                width: 1.0,
              ),
            ),
            child: child,
          ),
        );

      case KitOverlayChromeSkin.breeze:
        final stripColor = isCritical ? criticalColor : accent;
        return KitGlass(
          material: kitMaterialOf(context, KitTier.card),
          tier: KitTier.card,
          radius: 6.0,
          surfaceMode: KitSurfaceMode.blur,
          convexityOverride: 0.0,
          fill: theme.colors.panelBackground.withValues(
            alpha: isDark ? 0.90 : 0.94,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6.0),
              border: Border.all(
                color: isDark
                    ? const Color(0x28FFFFFF)
                    : const Color(0x22000000),
                width: 1.0,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Container(
                  height: 2.5,
                  decoration: BoxDecoration(
                    color: stripColor,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(5.5),
                    ),
                  ),
                ),
                child,
              ],
            ),
          ),
        );

      case KitOverlayChromeSkin.frosted:
        return KitGlass(
          material: kitMaterialOf(context, KitTier.card),
          tier: KitTier.card,
          radius: 16.0,
          surfaceMode: KitSurfaceMode.blur,
          convexityOverride: 0.0,
          fill: theme.colors.panelBackground.withValues(
            alpha: isDark ? 0.84 : 0.88,
          ),
          child: isCritical
              ? DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16.0),
                    border: Border.all(
                      color: criticalColor.withValues(alpha: 0.8),
                      width: 1.0,
                    ),
                  ),
                  child: child,
                )
              : child,
        );
    }
  }
}

class _BannerSquircleClipper extends CustomClipper<Path> {
  const _BannerSquircleClipper({required this.radius});

  final double radius;

  @override
  Path getClip(Size size) =>
      continuousRoundedRectPath(Offset.zero & size, radius);

  @override
  bool shouldReclip(covariant _BannerSquircleClipper old) =>
      old.radius != radius;
}

class _CriticalRimPainter extends CustomPainter {
  const _CriticalRimPainter({required this.radius, required this.isDark});

  final double radius;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final outerPath = continuousRoundedRectPath(
      (Offset.zero & size).deflate(0.4),
      radius,
    );
    canvas.drawPath(
      outerPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = isDark ? const Color(0x88FF4245) : const Color(0x66FF383C),
    );
  }

  @override
  bool shouldRepaint(covariant _CriticalRimPainter old) =>
      old.radius != radius || old.isDark != isDark;
}

class _BannerAppIcon extends StatelessWidget {
  const _BannerAppIcon({
    required this.iconId,
    required this.imagePath,
    required this.size,
    required this.radius,
    required this.services,
    required this.isDark,
    required this.isCritical,
  });

  final String iconId;
  final String imagePath;
  final double size;
  final double radius;
  final ShellServices services;
  final bool isDark;
  final bool isCritical;

  @override
  Widget build(BuildContext context) {
    Widget inner;
    if (imagePath.startsWith('/') && File(imagePath).existsSync()) {
      inner = Image.file(
        File(imagePath),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _buildFallbackIcon(context, size),
      );
    } else {
      inner = _buildFallbackIcon(context, size);
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x1C000000),
            blurRadius: 5,
            offset: Offset(0, 1.5),
          ),
        ],
      ),
      child: ClipPath(
        clipper: _BannerSquircleClipper(radius: radius),
        child: inner,
      ),
    );
  }

  Widget _buildFallbackIcon(BuildContext context, double size) {
    if (iconId.isNotEmpty) {
      return SizedBox(
        width: size,
        height: size,
        child: services.buildApplicationIcon(context, iconId),
      );
    }
    return ColoredBox(
      color: isCritical
          ? const Color(0x28FF383C)
          : (isDark ? const Color(0x1EFFFFFF) : const Color(0x12000000)),
      child: Center(
        child: Icon(
          KitIcons.bell,
          size: (size * 0.52).clamp(16.0, 22.0),
          color: isCritical
              ? (isDark ? const Color(0xFFFF4245) : const Color(0xFFFF383C))
              : (isDark ? const Color(0xCCFFFFFF) : const Color(0xB8000000)),
        ),
      ),
    );
  }
}

class _BannerActionPill extends StatefulWidget {
  const _BannerActionPill({
    required this.label,
    required this.fontSize,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final double fontSize;
  final bool isDark;
  final VoidCallback onTap;

  @override
  State<_BannerActionPill> createState() => _BannerActionPillState();
}

class _BannerActionPillState extends State<_BannerActionPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: widget.isDark
                ? (_hovered
                      ? const Color(0x30FFFFFF)
                      : const Color(0x1CFFFFFF))
                : (_hovered
                      ? const Color(0x1D000000)
                      : const Color(0x0E000000)),
            border: Border.all(
              color: widget.isDark
                  ? const Color(0x24FFFFFF)
                  : const Color(0x16000000),
              width: 0.5,
            ),
          ),
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: KitTypography.caption.copyWith(
              fontSize: widget.fontSize,
              fontWeight: FontWeight.w500,
              color: widget.isDark
                  ? const Color(0xEBFFFFFF)
                  : const Color(0xDD000000),
            ),
          ),
        ),
      ),
    );
  }
}

class _MeasureHeight extends SingleChildRenderObjectWidget {
  const _MeasureHeight({required this.onHeight, super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasureHeight(onHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderMeasureHeight renderObject,
  ) {
    renderObject.onHeight = onHeight;
  }
}

class _RenderMeasureHeight extends RenderProxyBox {
  _RenderMeasureHeight(this.onHeight);

  ValueChanged<double> onHeight;
  double? _lastHeight;

  @override
  void performLayout() {
    super.performLayout();
    final h = size.height;
    if (_lastHeight == null || (_lastHeight! - h).abs() >= 0.5) {
      _lastHeight = h;
      onHeight(h);
    }
  }
}

String _displayAppName(DesktopNotification note) {
  final name = note.appName.trim();
  if (name.isNotEmpty) return name;
  return note.sender.trim();
}

List<DesktopNotificationAction> _visibleActions(
  List<DesktopNotificationAction> raw,
) => <DesktopNotificationAction>[
  for (final a in raw)
    if (a.key != 'default' && a.label.trim().isNotEmpty) a,
];
