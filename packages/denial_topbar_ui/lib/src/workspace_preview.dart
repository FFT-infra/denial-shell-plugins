import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/platform.dart' show DenialBridge;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_panel.dart';
import 'bar_preferences.dart';
import 'bar_settings.dart';
import 'l10n.dart';
import 'workspace_overview.dart'
    show resolveWorkspaceOverviewBounds, showWorkspaceOverview;
import 'workspace_overview_cards.dart';
import 'workspace_overview_layout.dart';
import 'workspace_overview_overlays.dart';

/// Coordinates hover state and leave-grace auto-close across both the
/// workspace indicator strip and the opened preview/overview popup.
class WorkspaceHoverSession {
  WorkspaceHoverSession({
    required this.openedByHover,
    required this.hoverClose,
    required this.leaveGrace,
    required this.onDismiss,
    int? initialWorkspace,
  }) : hoveredWorkspace = ValueNotifier<int?>(initialWorkspace);

  final bool openedByHover;
  final bool hoverClose;
  final Duration leaveGrace;
  final VoidCallback onDismiss;
  final ValueNotifier<int?> hoveredWorkspace;

  bool _indicatorHovered = false;
  bool _popupHovered = false;
  bool _pinned = false;
  bool _disposed = false;
  Timer? _leaveTimer;

  bool get pinned => _pinned;

  /// Promotes a hover-opened popup to pinned so leaving no longer auto-closes it.
  void pin() {
    if (_disposed || _pinned) return;
    _pinned = true;
    _leaveTimer?.cancel();
    _leaveTimer = null;
  }

  void setIndicatorHovered(bool value) {
    if (_disposed) return;
    if (_indicatorHovered == value) return;
    _indicatorHovered = value;
    _reconcile();
  }

  void setPopupHovered(bool value) {
    if (_disposed) return;
    if (_popupHovered == value) return;
    _popupHovered = value;
    _reconcile();
  }

  void _reconcile() {
    if (!openedByHover || !hoverClose || _pinned || _disposed) {
      _leaveTimer?.cancel();
      _leaveTimer = null;
      return;
    }
    if (_indicatorHovered || _popupHovered) {
      _leaveTimer?.cancel();
      _leaveTimer = null;
    } else {
      _leaveTimer ??= Timer(leaveGrace, () {
        _leaveTimer = null;
        if (!_disposed &&
            !_pinned &&
            !_indicatorHovered &&
            !_popupHovered) {
          onDismiss();
        }
      });
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _leaveTimer?.cancel();
    _leaveTimer = null;
    hoveredWorkspace.dispose();
  }
}

/// Opens the workspace preview popup according to [mode].
void showWorkspacePreview({
  required WidgetRef ref,
  required BuildContext context,
  required GlobalKey anchor,
  required ShellServices services,
  required int monitorId,
  required PanelEdge side,
  required double barHeight,
  required BarWorkspacePreviewMode mode,
  WorkspaceHoverSession? hoverSession,
}) {
  void openOverview({WorkspaceHoverSession? session}) => showWorkspaceOverview(
    ref: ref,
    context: context,
    anchor: anchor,
    services: services,
    monitorId: monitorId,
    side: side,
    barHeight: barHeight,
    hoverSession: session,
  );

  if (mode == BarWorkspacePreviewMode.overview) {
    openOverview(session: hoverSession);
    return;
  }

  final settings = ref.read(barSettingsProvider).value ?? BarSettings.defaults;
  final frame = resolveWorkspaceOverviewBounds(
    ref: ref,
    context: context,
    anchor: anchor,
    services: services,
    monitorId: monitorId,
    side: side,
    barHeight: barHeight,
  );

  void expandOverview() {
    closeKitPanel(OverviewTuning.panelId);
    openOverview();
  }

  if (mode == BarWorkspacePreviewMode.tooltip) {
    final width = math.min(frame.maxWidth, 248.0);
    showBarPanel(
      ref: ref,
      panelId: OverviewTuning.panelId,
      anchor: anchor,
      side: side,
      barHeight: barHeight,
      placement: BarPanelAnchor.centred,
      width: width,
      radius: 14,
      builder: (context, close) => WorkspaceTooltipPreview(
        services: services,
        monitorId: monitorId,
        hoverSession: hoverSession,
        onOpenOverview: expandOverview,
        onClose: close,
      ),
    );
    return;
  }

  final cardBounds = overviewCardBounds(
    preset: overviewCardPreset(settings.overviewCardSize),
    baseWidth: settings.overviewCardWidth,
  );
  final width = math
      .min(frame.maxWidth, math.max(280.0, cardBounds.maxCard * 1.15))
      .toDouble();
  showBarPanel(
    ref: ref,
    panelId: OverviewTuning.panelId,
    anchor: anchor,
    side: side,
    barHeight: barHeight,
    placement: BarPanelAnchor.centred,
    width: width,
    builder: (context, close) => FocusedWorkspacePreview(
      services: services,
      monitorId: monitorId,
      maxHeight: frame.maxHeight,
      aspect: frame.aspect,
      hoverSession: hoverSession,
      onExpandOverview: expandOverview,
      onClose: close,
    ),
  );
}

/// Single-workspace live preview card shown on hover when
/// [BarWorkspacePreviewMode.focusedSpace] is active.
class FocusedWorkspacePreview extends ConsumerStatefulWidget {
  const FocusedWorkspacePreview({
    required this.services,
    required this.monitorId,
    required this.maxHeight,
    required this.aspect,
    required this.onExpandOverview,
    required this.onClose,
    this.hoverSession,
    super.key,
  });

  final ShellServices services;
  final int monitorId;
  final double maxHeight;
  final double aspect;
  final VoidCallback onExpandOverview;
  final VoidCallback onClose;
  final WorkspaceHoverSession? hoverSession;

  @override
  ConsumerState<FocusedWorkspacePreview> createState() =>
      _FocusedWorkspacePreviewState();
}

class _FocusedWorkspacePreviewState
    extends ConsumerState<FocusedWorkspacePreview> {
  final GlobalKey _rootKey = GlobalKey();
  late final DenialBridge _bridge;
  WorkspaceContextMenuData? _contextMenu;

  @override
  void initState() {
    super.initState();
    _bridge = ref.read(denialBridgeProvider);
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(widget.services.workspace(widget.monitorId));
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final bounds =
        ref.watch(widget.services.monitorBounds(widget.monitorId)) ??
        (Offset.zero & MediaQuery.sizeOf(context));
    final windows = ref
        .watch(shellControllerProvider)
        .openAppWindows
        .where((w) => w.monitorId == widget.monitorId)
        .toList();
    final wallpaper = settings.overviewShowWallpaper
        ? resolveWorkspaceOutputWallpaper(ref, widget.monitorId)
        : null;

    final hoveredListenable = widget.hoverSession?.hoveredWorkspace;
    return MouseRegion(
      onEnter: (_) => widget.hoverSession?.setPopupHovered(true),
      onExit: (_) => widget.hoverSession?.setPopupHovered(false),
      child: Listener(
        onPointerDown: (_) => widget.hoverSession?.pin(),
        child: hoveredListenable == null
            ? _buildForHovered(
                context,
                hovered: status.active,
                status: status,
                settings: settings,
                bounds: bounds,
                windows: windows,
                wallpaper: wallpaper,
              )
            : ValueListenableBuilder<int?>(
                valueListenable: hoveredListenable,
                builder: (context, hovered, _) => _buildForHovered(
                  context,
                  hovered: hovered,
                  status: status,
                  settings: settings,
                  bounds: bounds,
                  windows: windows,
                  wallpaper: wallpaper,
                ),
              ),
      ),
    );
  }

  Widget _buildForHovered(
    BuildContext context, {
    required int? hovered,
    required WorkspaceStatus status,
    required BarSettings settings,
    required Rect bounds,
    required List<DenialWindow> windows,
    required WorkspaceOutputWallpaper? wallpaper,
  }) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final space = (hovered ?? status.active)
        .clamp(1, math.max(1, status.count))
        .toInt();
    final active = space == status.active;
    final spaceWindows = <DenialWindow>[
      for (final w in windows)
        if (w.workspaceId == space && !w.minimized) w,
    ];
    final title = WorkspaceNames.formatCardTitle(
      space,
      names: settings.workspaceNames,
      defaultPrefix: context.tr('Desktop'),
      style: settings.workspaceIndicatorStyle,
    );
    final countLabel = spaceWindows.isEmpty
        ? context.tr('Empty')
        : (spaceWindows.length == 1
              ? context.tr('1 window')
              : context.tr('{} windows', spaceWindows.length));

    return LayoutBuilder(
      builder: (context, constraints) {
        final cardW = math.max(160.0, constraints.maxWidth - 24);
        final maxCardH = math.max(90.0, widget.maxHeight - 62);
        final rawH = cardW / (widget.aspect > 0 ? widget.aspect : 16 / 9);
        final cardH = math.min(maxCardH, rawH);
        final totalH = cardH + 54;
        return SizedBox(
          key: _rootKey,
          width: constraints.maxWidth,
          height: totalH,
          child: Stack(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    _buildHeader(context, theme, style, title, countLabel),
                    const SizedBox(height: 8),
                    _buildCard(
                      context,
                      theme: theme,
                      style: style,
                      space: space,
                      active: active,
                      cardW: cardW,
                      cardH: cardH,
                      bounds: bounds,
                      spaceWindows: spaceWindows,
                      wallpaper: wallpaper,
                      settings: settings,
                    ),
                  ],
                ),
              ),
              if (_contextMenu != null)
                WorkspaceOverviewContextMenuOverlay(
                  menu: _contextMenu!,
                  bounds: Size(constraints.maxWidth, totalH),
                  onClose: () => setState(() => _contextMenu = null),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeader(
    BuildContext context,
    ShellThemeData theme,
    KitStyle style,
    String title,
    String countLabel,
  ) {
    return SizedBox(
      height: 22,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.title.copyWith(
                fontSize: 12.5,
                color: theme.colors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            countLabel,
            style: BarType.caption.copyWith(
              fontSize: 11,
              color: theme.colors.textSecondary,
            ),
          ),
          const SizedBox(width: 6),
          Pressable(
            scale: Pressable.small,
            wash: true,
            shape: BorderRadius.circular(style.corner(6)),
            onTap: widget.onExpandOverview,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              child: BarGlyph(
                BarIcons.squareGrid,
                size: 12,
                color: theme.colors.textSecondary,
                semanticLabel: context.tr('Open Overview'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard(
    BuildContext context, {
    required ShellThemeData theme,
    required KitStyle style,
    required int space,
    required bool active,
    required double cardW,
    required double cardH,
    required Rect bounds,
    required List<DenialWindow> spaceWindows,
    required WorkspaceOutputWallpaper? wallpaper,
    required BarSettings settings,
  }) {
    final ink = theme.colors.textPrimary;
    final accent = style.accent(theme);
    final radius = style.radius(theme, 10);
    final allowLive = active
        ? settings.overviewLiveCurrentWorkspace
        : settings.overviewLiveOtherWorkspaces;
    return Pressable(
      scale: Pressable.large,
      wash: true,
      shape: BorderRadius.circular(radius),
      onTap: () {
        widget.services.switchWorkspace(
          monitorId: widget.monitorId,
          workspaceId: space,
        );
        if (settings.overviewCloseOnSwitch) widget.onClose();
      },
      child: Container(
        width: cardW,
        height: cardH,
        decoration: BoxDecoration(
          color: ink.withValues(alpha: active ? 0.09 : 0.06),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: active ? accent : ink.withValues(alpha: 0.14),
            width: active ? 1.8 : 1,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(math.max(0.0, radius - 1.5)),
          child: Stack(
            children: <Widget>[
              if (wallpaper != null)
                Positioned.fill(
                  child: WorkspaceCardWallpaper(
                    wallpaper: wallpaper,
                    width: cardW,
                    height: cardH,
                  ),
                ),
              if (spaceWindows.isEmpty)
                Center(
                  child: Text(
                    '$space',
                    style: BarType.caption.copyWith(
                      fontSize: cardH * 0.34,
                      fontWeight: FontWeight.w600,
                      color: wallpaper != null
                          ? const Color(0xffffffff).withValues(alpha: 0.38)
                          : ink.withValues(alpha: 0.16),
                    ),
                  ),
                ),
              for (var i = 0; i < spaceWindows.length; i++)
                _buildWindowTile(
                  context,
                  window: spaceWindows[i],
                  index: i,
                  total: spaceWindows.length,
                  active: active,
                  allowLive: allowLive,
                  cardW: cardW,
                  cardH: cardH,
                  bounds: bounds,
                  style: style,
                  settings: settings,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWindowTile(
    BuildContext context, {
    required DenialWindow window,
    required int index,
    required int total,
    required bool active,
    required bool allowLive,
    required double cardW,
    required double cardH,
    required Rect bounds,
    required KitStyle style,
    required BarSettings settings,
  }) {
    final r = mapWindowToCard(
      window: workspaceOvRect(window.presentationCoordinateRect),
      screen: workspaceOvRect(bounds),
      cardWidth: cardW,
      cardHeight: cardH,
    );
    final isLive =
        workspaceHasSurface(window) &&
        allowLive &&
        overviewLiveSlot(index, total, settings.overviewLiveLimit);
    return Positioned(
      left: r.left,
      top: r.top,
      width: r.width,
      height: r.height,
      child: WorkspaceWindowThumb(
        services: widget.services,
        window: window,
        live: isLive,
        standIn: !active || !isLive,
        faded: false,
        focused: false,
        radius: math.max(0.0, style.corner(5)),
        middleClickCloses: settings.overviewMiddleClickCloses,
        showWindowTitles: settings.overviewShowWindowTitles,
        onTap: () {
          widget.services.switchWorkspace(
            monitorId: widget.monitorId,
            workspaceId: window.workspaceId,
          );
          widget.services.activateWindow(window.objectId);
          widget.onClose();
        },
        onClose: () => _bridge.closeWindow(window),
        onSecondaryTap: (pos) => _openWindowMenu(context, window, pos),
        onDragStart: null,
        onDragMove: (_) {},
        onDragEnd: () {},
        onDragCancel: () {},
      ),
    );
  }

  void _openWindowMenu(
    BuildContext context,
    DenialWindow window,
    Offset globalPos,
  ) {
    widget.hoverSession?.pin();
    final box = _rootKey.currentContext?.findRenderObject();
    final local = box is RenderBox ? box.globalToLocal(globalPos) : Offset.zero;
    setState(() {
      _contextMenu = WorkspaceContextMenuData(
        anchor: local,
        entries: <WorkspaceMenuEntry>[
          WorkspaceMenuEntry(
            label: context.tr('Focus'),
            icon: BarIcons.macwindow,
            onTap: () {
              widget.services.switchWorkspace(
                monitorId: widget.monitorId,
                workspaceId: window.workspaceId,
              );
              widget.services.activateWindow(window.objectId);
              widget.onClose();
            },
          ),
          WorkspaceMenuEntry(
            label: context.tr('Minimize'),
            icon: BarIcons.minus,
            onTap: () => _bridge.minimizeWindow(window),
          ),
          WorkspaceMenuEntry(
            label: context.tr('Close'),
            icon: BarIcons.xmark,
            destructive: true,
            onTap: () => _bridge.closeWindow(window),
          ),
        ],
      );
    });
  }
}

/// Compact glass tooltip pill shown on hover when
/// [BarWorkspacePreviewMode.tooltip] is active.
class WorkspaceTooltipPreview extends ConsumerWidget {
  const WorkspaceTooltipPreview({
    required this.services,
    required this.monitorId,
    required this.onOpenOverview,
    required this.onClose,
    this.hoverSession,
    super.key,
  });

  final ShellServices services;
  final int monitorId;
  final VoidCallback onOpenOverview;
  final VoidCallback onClose;
  final WorkspaceHoverSession? hoverSession;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(services.workspace(monitorId));
    final settings =
        ref.watch(barSettingsProvider).value ?? BarSettings.defaults;
    final windows = ref
        .watch(shellControllerProvider)
        .openAppWindows
        .where((w) => w.monitorId == monitorId)
        .toList();

    final hoveredListenable = hoverSession?.hoveredWorkspace;
    return MouseRegion(
      onEnter: (_) => hoverSession?.setPopupHovered(true),
      onExit: (_) => hoverSession?.setPopupHovered(false),
      child: hoveredListenable == null
          ? _buildForHovered(context, status.active, status, settings, windows)
          : ValueListenableBuilder<int?>(
              valueListenable: hoveredListenable,
              builder: (context, hovered, _) => _buildForHovered(
                context,
                hovered,
                status,
                settings,
                windows,
              ),
            ),
    );
  }

  Widget _buildForHovered(
    BuildContext context,
    int? hovered,
    WorkspaceStatus status,
    BarSettings settings,
    List<DenialWindow> windows,
  ) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final space = (hovered ?? status.active)
        .clamp(1, math.max(1, status.count))
        .toInt();
    final spaceWindows = <DenialWindow>[
      for (final w in windows)
        if (w.workspaceId == space && !w.minimized) w,
    ];
    final title = WorkspaceNames.formatCardTitle(
      space,
      names: settings.workspaceNames,
      defaultPrefix: context.tr('Desktop'),
      style: settings.workspaceIndicatorStyle,
    );
    final countText = spaceWindows.isEmpty
        ? context.tr('Empty')
        : (spaceWindows.length == 1
              ? context.tr('1 window')
              : context.tr('{} windows', spaceWindows.length));
    const maxIcons = 5;
    final shownIcons = spaceWindows.take(maxIcons).toList();
    final extra = spaceWindows.length - shownIcons.length;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (space != status.active) {
          services.switchWorkspace(monitorId: monitorId, workspaceId: space);
          onClose();
        } else {
          onOpenOverview();
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.title.copyWith(fontSize: 12.5, color: ink),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: (space == status.active ? style.accent(theme) : ink)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(style.corner(8)),
                  ),
                  child: Text(
                    countText,
                    style: BarType.caption.copyWith(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      color: space == status.active
                          ? style.accent(theme)
                          : theme.colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            if (shownIcons.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  for (final w in shownIcons) ...<Widget>[
                    SizedBox.square(
                      dimension: 16,
                      child: services.buildApplicationIcon(context, w.appId),
                    ),
                    const SizedBox(width: 5),
                  ],
                  if (extra > 0)
                    Text(
                      '+$extra',
                      style: BarType.caption.copyWith(
                        fontSize: 10.5,
                        color: theme.colors.textSecondary,
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
