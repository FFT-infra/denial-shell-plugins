import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_material.dart' show KitTier;
import 'package:denial_flutter_sdk/models.dart' show DenialWindow;
import 'package:denial_flutter_sdk/services.dart'
    show ApplicationWindow, ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show bluetoothProvider, desktopNotificationsProvider, shellControllerProvider;
import 'package:denial_sdk/system.dart' show BatteryStatus;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'plasma_common.dart';
import 'plasma_theme.dart';

/// 1:1 KDE Plasma 6 Breeze floating bottom panel (`atomId: 'plasma.panel'`,
/// slot `primaryBar`).
///
/// The panel stays 6px off the screen edges with a 14px Breeze radius while
/// floating, and smoothly defloots to a 0px flush edge when a maximized or
/// fullscreen window touches it, matching `PanelView::updateFloating`.
/// Contents, left to right: Kickoff launcher, workspace pager, icon-only task
/// manager with a 3px top Breeze blue active bar, system tray (audio wheel,
/// network, Bluetooth, battery %, unread bell, chevron into the system tray
/// flyout), digital clock over the short date, and Peek at Desktop.
class PlasmaPanelSurface extends ConsumerStatefulWidget {
  const PlasmaPanelSurface({
    required this.monitorId,
    required this.services,
    this.options = const <String, Object?>{},
    super.key,
  });

  final int monitorId;
  final ShellServices services;
  final Map<String, Object?> options;

  @override
  ConsumerState<PlasmaPanelSurface> createState() =>
      _PlasmaPanelSurfaceState();
}

class _PlasmaPanelSurfaceState extends ConsumerState<PlasmaPanelSurface> {
  bool get _showLauncher => widget.options['showLauncher'] != false;
  bool get _showPager => widget.options['showPager'] != false;
  bool get _showTasks => widget.options['showTasks'] != false;
  bool get _showTray => widget.options['showTray'] != false;
  bool get _showClock => widget.options['showClock'] != false;
  bool get _showPeek => widget.options['showPeek'] != false;
  bool get _showDate => widget.options['clockShowDate'] != false;

  bool _touchesPanel() {
    final monitorId = widget.monitorId;
    return ref.watch(
      shellControllerProvider.select((state) {
        for (final DenialWindow w in state.openAppWindows) {
          if (!w.isUserApp || w.minimized || w.monitorId != monitorId) {
            continue;
          }
          if (w.maximized || w.fullscreen) return true;
        }
        return false;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    final zh = kitIsChinese(context);
    final attached = _touchesPanel();
    return RepaintBoundary(
      child: BackdropGroup(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: attached ? 1.0 : 0.0),
            duration: PlasmaMetrics.defloat,
            curve: PlasmaMetrics.curve,
            builder: (context, progress, _) {
              final gap = plasmaPanelMargin(1 - progress);
              final radius = plasmaPanelRadius(1 - progress);
              final height =
                  PlasmaMetrics.panelHeight +
                  PlasmaMetrics.floatMargin * progress;
              return Padding(
                padding: EdgeInsets.fromLTRB(gap, 0, gap, gap),
                child: SizedBox(
                  height: height,
                  child: PlasmaPlate(
                    radius: radius,
                    fill: c.panelFill,
                    border: c.cardBorder,
                    grouped: true,
                    tier: KitTier.dock,
                    elevation: 1.2,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      children: <Widget>[
                        if (_showLauncher) ...<Widget>[
                          _KickoffButton(
                            zh: zh,
                            monitorId: widget.monitorId,
                            onTap: () => plasmaToggleSlot(
                              'launcherPanel',
                              monitorId: widget.monitorId,
                            ),
                          ),
                          const SizedBox(width: 2),
                        ],
                        if (_showPager) ...<Widget>[
                          _WorkspacePager(
                            monitorId: widget.monitorId,
                            services: widget.services,
                          ),
                          const SizedBox(width: 6),
                        ],
                        if (_showTasks)
                          Expanded(
                            child: _TaskManager(
                              monitorId: widget.monitorId,
                              services: widget.services,
                            ),
                          )
                        else
                          const Spacer(),
                        if (_showTray)
                          _TrayCluster(
                            monitorId: widget.monitorId,
                            services: widget.services,
                          ),
                        if (_showClock) ...<Widget>[
                          const SizedBox(width: 2),
                          _PanelClock(
                            services: widget.services,
                            showDate: _showDate,
                            zh: zh,
                            onTap: () => plasmaToggleSlot(
                              'notificationPanel',
                              monitorId: widget.monitorId,
                            ),
                          ),
                        ],
                        if (_showPeek) ...<Widget>[
                          const SizedBox(width: 2),
                          PlasmaIconButton(
                            icon: KitIcons.desktopcomputer,
                            label: zh ? '显示桌面' : 'Peek at Desktop',
                            size: 34,
                            iconSize: 16,
                            onTap: widget.services.toggleDesktop,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Breeze Kickoff launcher button: the circular KDE "K" emblem.
class _KickoffButton extends StatelessWidget {
  const _KickoffButton({
    required this.zh,
    required this.monitorId,
    required this.onTap,
  });

  final bool zh;
  final int monitorId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    return PlasmaTappable(
      onTap: onTap,
      onSecondaryTap: () =>
          plasmaDispatch('omni_launcher.toggle', monitorId: monitorId),
      radius: 19,
      semanticLabel: zh ? '启动器' : 'Launcher',
      builder: (context, hovered, pressed) {
        return AnimatedContainer(
          duration: PlasmaMetrics.fast,
          curve: PlasmaMetrics.curve,
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: pressed
                ? c.accentSoft
                : hovered
                ? c.accentSoft.withValues(alpha: 0.14)
                : c.accentSoft.withValues(alpha: 0.10),
            shape: BoxShape.circle,
            border: Border.all(
              color: c.accent.withValues(alpha: hovered ? 0.55 : 0.35),
              width: 1,
            ),
          ),
          alignment: Alignment.center,
          child: SizedBox(
            width: 20,
            height: 20,
            child: CustomPaint(
              painter: PlasmaKickoffEmblemPainter(
                color: c.accent,
                accent: c.onAccent,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Stylized KDE "K" emblem used by the panel launcher button.
class PlasmaKickoffEmblemPainter extends CustomPainter {
  const PlasmaKickoffEmblemPainter({required this.color, this.accent});

  final Color color;
  final Color? accent;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..strokeWidth = math.max(1.6, w * 0.12)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final path = Path()
      ..moveTo(w * 0.30, h * 0.16)
      ..lineTo(w * 0.30, h * 0.84)
      ..moveTo(w * 0.78, h * 0.16)
      ..lineTo(w * 0.30, h * 0.52)
      ..lineTo(w * 0.80, h * 0.84);
    canvas.drawPath(path, paint);

    if (accent != null) {
      final dot = Paint()
        ..color = accent!
        ..style = PaintingStyle.fill;
      canvas.drawCircle(
        Offset(w * 0.80, h * 0.84),
        math.max(1.0, w * 0.075),
        dot,
      );
    }
  }

  @override
  bool shouldRepaint(covariant PlasmaKickoffEmblemPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.accent != accent;
}

/// Breeze workspace pager: miniature desktop boxes; click to switch and wheel
/// to cycle workspaces.
class _WorkspacePager extends ConsumerWidget {
  const _WorkspacePager({
    required this.monitorId,
    required this.services,
  });

  final int monitorId;
  final ShellServices services;

  void _switch(int index) {
    services.switchWorkspace(monitorId: monitorId, workspaceId: index);
  }

  void _wheel(int count, int active, double dy) {
    if (count <= 1) return;
    final delta = dy > 0 ? 1 : -1;
    final next = (active + delta) % count;
    _switch(next < 0 ? next + count : next);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = PlasmaColors.of(context);
    final workspace = ref.watch(services.workspace(monitorId));
    final count = workspace.count;
    final active = workspace.active;
    final occupied = workspace.occupied;
    final total = count <= 0 ? 4 : count;
    final shown = math.min(total, 6);
    final columns = shown <= 2 ? shown : (shown <= 4 ? 2 : 3);
    final rows = (shown / columns).ceil();
    final pagerWidth = columns <= 2 ? 50.0 : 72.0;
    final zh = kitIsChinese(context);
    return PlasmaTappable(
      onWheel: (dy) => _wheel(count, active, dy),
      radius: PlasmaMetrics.controlRadius,
      semanticLabel: zh ? '工作区' : 'Workspaces',
      builder: (context, hovered, pressed) {
        return Container(
          width: pagerWidth,
          height: 32,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: hovered ? c.hover : const Color(0x00000000),
            borderRadius: BorderRadius.circular(PlasmaMetrics.controlRadius),
            border: Border.all(color: c.cardBorder, width: 1),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              for (var r = 0; r < rows; r++)
                Padding(
                  padding: EdgeInsets.only(top: r == 0 ? 0 : 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      for (var col = 0; col < columns; col++) ...<Widget>[
                        if (col > 0) const SizedBox(width: 2),
                        if (r * columns + col < shown)
                          _MiniDesktop(
                            active: r * columns + col == active,
                            occupied: occupied.contains(r * columns + col),
                            onTap: () => _switch(r * columns + col),
                          ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _MiniDesktop extends StatelessWidget {
  const _MiniDesktop({
    required this.active,
    required this.occupied,
    required this.onTap,
  });

  final bool active;
  final bool occupied;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: PlasmaMetrics.fast,
        curve: PlasmaMetrics.curve,
        width: 19,
        height: 10,
        decoration: BoxDecoration(
          color: active
              ? c.accent.withValues(alpha: 0.32)
              : occupied
              ? c.text.withValues(alpha: 0.12)
              : const Color(0x00000000),
          borderRadius: BorderRadius.circular(2),
          border: Border.all(
            color: active ? c.accent : c.outline.withValues(alpha: 0.8),
            width: active ? 1.2 : 1,
          ),
        ),
        child: occupied
            ? Center(
                child: Container(
                  width: active ? 10 : 8,
                  height: 3,
                  decoration: BoxDecoration(
                    color: active
                        ? c.accent
                        : c.text.withValues(alpha: 0.42),
                    borderRadius: BorderRadius.circular(1.5),
                  ),
                ),
              )
            : null,
      ),
    );
  }
}

/// Breeze icon-only task manager with a 3px top Breeze blue active bar.
class _TaskManager extends ConsumerWidget {
  const _TaskManager({
    required this.monitorId,
    required this.services,
  });

  final int monitorId;
  final ShellServices services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final windows = ref.watch(services.windows(monitorId));
    if (windows.isEmpty) {
      return const SizedBox.shrink();
    }
    return ClipRect(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(bottom: 2),
        child: Row(
          children: <Widget>[
            for (final w in windows)
              _TaskIcon(
                key: ValueKey<int>(w.id),
                window: w,
                services: services,
                monitorId: monitorId,
              ),
          ],
        ),
      ),
    );
  }
}

class _TaskIcon extends StatefulWidget {
  const _TaskIcon({
    required this.window,
    required this.services,
    required this.monitorId,
    super.key,
  });

  final ApplicationWindow window;
  final ShellServices services;
  final int monitorId;

  @override
  State<_TaskIcon> createState() => _TaskIconState();
}

class _TaskIconState extends State<_TaskIcon> {
  VoidCallback? _emphasizeRelease;

  void _releaseEmphasis() {
    final release = _emphasizeRelease;
    _emphasizeRelease = null;
    release?.call();
  }

  @override
  void didUpdateWidget(covariant _TaskIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.window.id != widget.window.id) {
      _releaseEmphasis();
    }
  }

  @override
  void dispose() {
    _releaseEmphasis();
    super.dispose();
  }

  void _onTap() {
    final w = widget.window;
    if (w.active && !w.minimized) {
      widget.services.minimizeWindow(w.id);
    } else {
      widget.services.activateWindow(w.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    final w = widget.window;
    final active = w.active && !w.minimized;
    final icon = widget.services.buildApplicationIcon(context, w.appId);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: Semantics(
        button: true,
        selected: active,
        label: w.title,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) {
            _releaseEmphasis();
            _emphasizeRelease = widget.services.emphasizeWindow(
              w.id,
              monitorId: widget.monitorId,
            );
          },
          onExit: (_) => _releaseEmphasis(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _onTap,
            onSecondaryTap: () => widget.services.minimizeWindow(w.id),
            child: _TaskPlate(
              icon: icon,
              active: active,
              minimized: w.minimized,
              wantsAttention: w.wantsAttention,
              colors: c,
            ),
          ),
        ),
      ),
    );
  }
}

class _TaskPlate extends StatefulWidget {
  const _TaskPlate({
    required this.icon,
    required this.active,
    required this.minimized,
    required this.wantsAttention,
    required this.colors,
  });

  final Widget icon;
  final bool active;
  final bool minimized;
  final bool wantsAttention;
  final PlasmaColors colors;

  @override
  State<_TaskPlate> createState() => _TaskPlateState();
}

class _TaskPlateState extends State<_TaskPlate> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: PlasmaMetrics.fast,
        curve: PlasmaMetrics.curve,
        width: PlasmaMetrics.taskIconSize + 4,
        height: PlasmaMetrics.appletHeight,
        decoration: BoxDecoration(
          color: _hovered
              ? c.hover
              : widget.active
              ? c.accentSoft.withValues(alpha: 0.10)
              : const Color(0x00000000),
          borderRadius: BorderRadius.circular(PlasmaMetrics.controlRadius),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            SizedBox(
              width: PlasmaMetrics.taskGlyphSize,
              height: PlasmaMetrics.taskGlyphSize,
              child: FittedBox(
                fit: BoxFit.contain,
                child: widget.icon,
              ),
            ),
            if (widget.active)
              Positioned(
                top: 2,
                left: 7,
                right: 7,
                child: Container(
                  height: PlasmaMetrics.taskIndicatorHeight,
                  decoration: BoxDecoration(
                    color: c.accent,
                    borderRadius: BorderRadius.circular(1.5),
                  ),
                ),
              )
            else if (widget.wantsAttention)
              Positioned(
                bottom: 5,
                child: Container(
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.warning,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Right-hand tray cluster: live Breeze status icons, host StatusNotifier
/// items, the unread bell, and the chevron into the system tray flyout.
class _TrayCluster extends ConsumerWidget {
  const _TrayCluster({
    required this.monitorId,
    required this.services,
  });

  final int monitorId;
  final ShellServices services;

  void _scrollVolume(WidgetRef ref, double dy) {
    final current = ref.read(services.volume);
    if (current <= 0 && dy == 0) return;
    final next = (current + (dy < 0 ? 0.05 : -0.05)).clamp(0.0, 1.0);
    services
      ..beginVolumeInteraction()
      ..setVolume(next)
      ..commitVolume(next);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(
      desktopNotificationsProvider.select((s) => s.unreadCount),
    );
    final volume = ref.watch(services.volume);
    final muted = ref.watch(services.muted);
    final volumeAvailable = ref.watch(services.volumeAvailable);
    final wifi = ref.watch(services.connectedWifi);
    final bluetoothConnected = ref.watch(
      bluetoothProvider.select((s) => s.devices.any((d) => d.connected)),
    );
    final battery = ref.watch(services.battery);
    final trayIds = ref.watch(services.trayItemIds);

    final volumeIcon = muted || volume <= 0.001
        ? KitIcons.speakerSlashFill
        : volume < 0.34
        ? KitIcons.volumeDown
        : KitIcons.volumeUp;
    final batteryIcon = switch (battery.capacity) {
      final int v when v >= 85 => KitIcons.batteryFull,
      final int v when v >= 35 => KitIcons.battery75,
      _ => KitIcons.batteryEmpty,
    };

    final zh = kitIsChinese(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (trayIds.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(right: 2),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 132, maxHeight: 30),
              child: ClipRect(
                child: services.buildSystemTray(
                  context,
                  horizontal: true,
                  foregroundColor: PlasmaColors.of(context).text,
                  itemIds: trayIds.take(5).toList(growable: false),
                ),
              ),
            ),
          ),
        PlasmaIconButton(
          key: const ValueKey<String>('plasma.tray.audio'),
          icon: volumeIcon,
          label: zh ? '音频' : 'Audio',
          size: 34,
          iconSize: 16,
          onWheel: volumeAvailable ? (dy) => _scrollVolume(ref, dy) : null,
          onTap: () {
            if (volumeAvailable) {
              services.setMuted(!muted);
            } else {
              plasmaOpenTray(PlasmaTrayTab.audio, monitorId: monitorId);
            }
          },
          onSecondaryTap: () =>
              plasmaOpenTray(PlasmaTrayTab.audio, monitorId: monitorId),
        ),
        PlasmaIconButton(
          icon: wifi == null ? KitIcons.wifiSlash : KitIcons.wifi,
          label: zh ? '网络' : 'Network',
          size: 34,
          iconSize: 16,
          active: wifi != null,
          onTap: () =>
              plasmaOpenTray(PlasmaTrayTab.network, monitorId: monitorId),
        ),
        PlasmaIconButton(
          icon: KitIcons.bluetooth,
          label: zh ? '蓝牙' : 'Bluetooth',
          size: 34,
          iconSize: 16,
          active: bluetoothConnected,
          onTap: () =>
              plasmaOpenTray(PlasmaTrayTab.bluetooth, monitorId: monitorId),
        ),
        _BatteryStatus(
          icon: batteryIcon,
          battery: battery,
          zh: zh,
          onTap: () =>
              plasmaOpenTray(PlasmaTrayTab.power, monitorId: monitorId),
        ),
        PlasmaIconButton(
          icon: unread > 0 ? KitIcons.bellFill : KitIcons.bell,
          label: zh ? '通知' : 'Notifications',
          size: 34,
          iconSize: 16,
          active: unread > 0,
          badge: unread > 0 ? (unread > 99 ? '99+' : '$unread') : null,
          onTap: () =>
              plasmaToggleSlot('notificationPanel', monitorId: monitorId),
        ),
        PlasmaIconButton(
          icon: KitIcons.chevronUp,
          label: zh ? '系统托盘' : 'System Tray',
          size: 34,
          iconSize: 14,
          onTap: () {
            plasmaTrayTabRequest.value = PlasmaTrayTab.overview;
            plasmaToggleSlot('primaryPanel', monitorId: monitorId);
          },
        ),
      ],
    );
  }
}

class _BatteryStatus extends StatelessWidget {
  const _BatteryStatus({
    required this.icon,
    required this.battery,
    required this.zh,
    required this.onTap,
  });

  final IconData icon;
  final BatteryStatus battery;
  final bool zh;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    final capacity = battery.capacity;
    final label = capacity == null ? '--' : '$capacity%';
    return PlasmaTappable(
      onTap: onTap,
      radius: PlasmaMetrics.controlRadius,
      semanticLabel: '${zh ? '电池' : 'Battery'} $label',
      builder: (context, hovered, pressed) {
        return AnimatedContainer(
          duration: PlasmaMetrics.fast,
          curve: PlasmaMetrics.curve,
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: pressed
                ? c.pressed
                : hovered
                ? c.hover
                : const Color(0x00000000),
            borderRadius: BorderRadius.circular(PlasmaMetrics.controlRadius),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              BarGlyph(
                battery.charging ? KitIcons.boltFill : icon,
                size: 16,
                color: battery.charging ? c.accent : c.text,
              ),
              const SizedBox(width: 3),
              Text(
                label,
                style: c.textStyle(size: 11, weight: FontWeight.w500),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Digital clock: `HH:mm` over the short date; opens the notification and
/// calendar panel.
class _PanelClock extends ConsumerStatefulWidget {
  const _PanelClock({
    required this.services,
    required this.showDate,
    required this.zh,
    required this.onTap,
  });

  final ShellServices services;
  final bool showDate;
  final bool zh;
  final VoidCallback onTap;

  @override
  ConsumerState<_PanelClock> createState() => _PanelClockState();
}

class _PanelClockState extends ConsumerState<_PanelClock> {
  Timer? _tick;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!mounted) return;
      final next = DateTime.now();
      if (next.minute != _now.minute ||
          next.hour != _now.hour ||
          next.day != _now.day) {
        setState(() => _now = next);
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    final now = ref.watch(widget.services.clock).value ?? _now;
    final showDate = widget.showDate;
    final zh = widget.zh;
    return PlasmaTappable(
      onTap: widget.onTap,
      radius: PlasmaMetrics.controlRadius,
      semanticLabel: zh ? '时钟' : 'Clock',
      builder: (context, hovered, pressed) {
        return AnimatedContainer(
          duration: PlasmaMetrics.fast,
          curve: PlasmaMetrics.curve,
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: pressed
                ? c.pressed
                : hovered
                ? c.hover
                : const Color(0x00000000),
            borderRadius: BorderRadius.circular(PlasmaMetrics.controlRadius),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Text(
                plasmaClock(now),
                style: c.textStyle(
                  size: 13,
                  weight: FontWeight.w600,
                  height: 1.05,
                ),
              ),
              if (showDate)
                Text(
                  plasmaShortDate(now, chinese: zh),
                  style: c.textStyle(size: 10, color: c.faint, height: 1.15),
                ),
            ],
          ),
        );
      },
    );
  }
}
