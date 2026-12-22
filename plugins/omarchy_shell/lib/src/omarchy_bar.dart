import 'dart:async';

import 'package:denial_design/kit_icons.dart' show KitGlyph, KitIcons;
import 'package:denial_flutter_sdk/services.dart'
    show ShellServices, WorkspaceStatus;
import 'package:denial_flutter_sdk/theme.dart' show ShellThemeBuildContext;
import 'package:denial_flutter_sdk/state.dart'
    show
        desktopNotificationsProvider,
        screenRecordingProvider,
        shellControllerProvider;
import 'package:denial_services/caffeine.dart' show caffeineProvider;
import 'package:denial_services/system_telemetry.dart'
    show systemTelemetryProvider;
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'omarchy_common.dart';
import 'omarchy_theme.dart';

/// 1:1 Omarchy Waybar strip: an opaque, edge-to-edge, square-cornered bar
/// with the Omarchy mark, numbered workspaces, focused window title, a
/// genuinely centered clock, and the telemetry / audio / battery / tray /
/// system cluster on the right.
class OmarchyBarSurface extends ConsumerStatefulWidget {
  const OmarchyBarSurface({
    required this.monitorId,
    required this.services,
    this.options = const <String, Object?>{},
    super.key,
  });

  final int monitorId;
  final ShellServices services;
  final Map<String, Object?> options;

  @override
  ConsumerState<OmarchyBarSurface> createState() => _OmarchyBarSurfaceState();
}

class _OmarchyBarSurfaceState extends ConsumerState<OmarchyBarSurface> {
  double get _thickness =>
      ((widget.options['thickness'] as num?)?.toDouble() ?? 28.0).clamp(
        26.0,
        36.0,
      );

  bool get _showSeconds => widget.options['clockShowSeconds'] == true;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    final theme = context.shellTheme;
    final thickness = _thickness;
    final stripHeight = ((widget.options['stripHeight'] as num?)?.toDouble() ??
            26.0)
        .clamp(24.0, thickness);
    return RepaintBoundary(
      child: SizedBox(
        height: thickness,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: c.background,
            border: Border(
              bottom: BorderSide(
                color: theme.brightness == Brightness.dark
                    ? c.outline.withValues(alpha: 0.8)
                    : c.outline,
                width: 1,
              ),
            ),
          ),
          child: Center(
            child: SizedBox(
              height: stripHeight,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: ((widget.options['contentPadding'] as num?)
                              ?.toDouble() ??
                          8.0)
                      .clamp(4.0, 16.0),
                ),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final wide = box.maxWidth >= 900;
                    final compact = box.maxWidth < 720;
                    return Stack(
                      alignment: Alignment.center,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            _LeftCluster(
                              monitorId: widget.monitorId,
                              services: widget.services,
                              showTitle: !compact,
                            ),
                            const Spacer(),
                            _RightCluster(
                              monitorId: widget.monitorId,
                              services: widget.services,
                              showTelemetry: wide,
                              showTray: box.maxWidth >= 640,
                            ),
                          ],
                        ),
                        _CenterClock(
                          showSeconds: _showSeconds,
                          showDate: widget.options['clockShowDate'] != false,
                          monitorId: widget.monitorId,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Left cluster: Omarchy mark, numbered workspaces, focused title.
class _LeftCluster extends ConsumerWidget {
  const _LeftCluster({
    required this.monitorId,
    required this.services,
    required this.showTitle,
  });

  final int monitorId;
  final ShellServices services;
  final bool showTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = OmarchyColors.of(context);
    final ws = ref.watch(services.workspace(monitorId));
    final fg = ref.watch(
      shellControllerProvider.select((s) => s.foregroundWindow),
    );
    final zh = omarchyChinese(context);
    final title = omarchyWindowLabel(fg?.title, fg?.appId);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        OmarchyButton(
          padding: const EdgeInsets.symmetric(
            horizontal: OmarchyMetrics.spaceMd,
          ),
          semanticLabel: zh ? 'Omarchy 菜单' : 'Omarchy menu',
          onTap: () => omarchyToggleSlot(
            'launcherPanel',
            monitorId: monitorId,
          ),
          child: _OmarchyMark(color: c.accent, size: 13),
        ),
        const SizedBox(width: OmarchyMetrics.spaceSm),
        _Workspaces(
          monitorId: monitorId,
          services: services,
          status: ws,
        ),
        if (showTitle && title.isNotEmpty) ...<Widget>[
          const SizedBox(width: OmarchyMetrics.spaceLg),
          Container(width: 1, height: 12, color: c.outline),
          const SizedBox(width: OmarchyMetrics.spaceLg),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: c.textStyle(
                size: OmarchyMetrics.fontSmall,
                color: c.subtext,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Monospace numbered workspaces `1..N` with the focused slot filled in the
/// theme accent.
class _Workspaces extends StatelessWidget {
  const _Workspaces({
    required this.monitorId,
    required this.services,
    required this.status,
  });

  final int monitorId;
  final ShellServices services;
  final WorkspaceStatus status;

  @override
  Widget build(BuildContext context) {
    final count = status.count.clamp(1, 10);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var id = 1; id <= count; id++)
          _WorkspaceCell(
            id: id,
            active: status.active == id,
            occupied: status.occupied.contains(id),
            onTap: () => services.switchWorkspace(
              monitorId: monitorId,
              workspaceId: id,
            ),
          ),
      ],
    );
  }
}

class _WorkspaceCell extends StatefulWidget {
  const _WorkspaceCell({
    required this.id,
    required this.active,
    required this.occupied,
    required this.onTap,
  });

  final int id;
  final bool active;
  final bool occupied;
  final VoidCallback onTap;

  @override
  State<_WorkspaceCell> createState() => _WorkspaceCellState();
}

class _WorkspaceCellState extends State<_WorkspaceCell> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    final bg = widget.active
        ? c.accent
        : _hovered
        ? c.fillHover
        : const Color(0x00000000);
    final fg = widget.active
        ? c.onAccent
        : widget.occupied
        ? c.text
        : c.faint;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedContainer(
          duration: OmarchyMetrics.fast,
          curve: OmarchyMetrics.easeOut,
          width: 20,
          height: 20,
          margin: const EdgeInsets.symmetric(horizontal: 1),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            border: Border.all(
              color: widget.active
                  ? c.accent
                  : widget.occupied
                  ? c.borderNormal
                  : c.borderHover,
              width: 1,
            ),
          ),
          child: Text(
            '${widget.id}',
            style: c.textStyle(
              size: OmarchyMetrics.fontSmall,
              weight: widget.active ? FontWeight.w700 : FontWeight.w500,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}

/// Clustered update / recording / DND indicators plus the centered clock.
class _CenterClock extends ConsumerStatefulWidget {
  const _CenterClock({
    required this.showSeconds,
    required this.showDate,
    required this.monitorId,
  });

  final bool showSeconds;
  final bool showDate;
  final int monitorId;

  @override
  ConsumerState<_CenterClock> createState() => _CenterClockState();
}

class _CenterClockState extends ConsumerState<_CenterClock> {
  Timer? _clockTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _scheduleTimer();
  }

  @override
  void didUpdateWidget(covariant _CenterClock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showSeconds != widget.showSeconds) {
      _clockTimer?.cancel();
      _scheduleTimer();
    }
  }

  void _scheduleTimer() {
    _clockTimer = Timer.periodic(
      Duration(seconds: widget.showSeconds ? 1 : 15),
      (_) {
        if (!mounted) return;
        final next = DateTime.now();
        if (widget.showSeconds ||
            next.minute != _now.minute ||
            next.hour != _now.hour ||
            next.day != _now.day) {
          setState(() => _now = next);
        }
      },
    );
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    final zh = omarchyChinese(context);
    final now = _now;
    final showSeconds = widget.showSeconds;
    final showDate = widget.showDate;
    final monitorId = widget.monitorId;
    final recording = ref.watch(
      screenRecordingProvider.select((s) => s.recording),
    );
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );
    final caffeine = ref.watch(caffeineProvider.select((s) => s.active));
    final time = omarchyClock(now, seconds: showSeconds);
    return Semantics(
      button: true,
      label: '$time. ${zh ? '通知' : 'Notifications'}',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (recording) ...<Widget>[
            _IndicatorDot(color: c.red),
            const SizedBox(width: OmarchyMetrics.spaceSm),
          ],
          if (dnd)
            Padding(
              padding: const EdgeInsets.only(right: OmarchyMetrics.spaceSm),
              child: KitGlyph(KitIcons.bellSlash, size: 12, color: c.subtext),
            ),
          if (caffeine)
            Padding(
              padding: const EdgeInsets.only(right: OmarchyMetrics.spaceSm),
              child: KitGlyph(KitIcons.boltFill, size: 12, color: c.accent),
            ),
          OmarchyButton(
            padding: const EdgeInsets.symmetric(
              horizontal: OmarchyMetrics.spaceMd,
            ),
            semanticLabel: zh ? '打开通知中心' : 'Open notifications',
            onTap: () => omarchyToggleSlot(
              'notificationPanel',
              monitorId: monitorId,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (showDate) ...<Widget>[
                  Text(
                    omarchyWeekday(now, zh: zh).toUpperCase(),
                    style: c.textStyle(
                      size: OmarchyMetrics.fontCaption,
                      weight: FontWeight.w700,
                      color: c.subtext,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(width: OmarchyMetrics.spaceMd),
                ],
                Text(
                  time,
                  style: c.textStyle(
                    size: OmarchyMetrics.fontBody,
                    weight: FontWeight.w700,
                    color: c.text,
                    letterSpacing: 0.4,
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

class _IndicatorDot extends StatelessWidget {
  const _IndicatorDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(width: 6, height: 6, color: color);
  }
}

/// Right cluster: CPU / RAM telemetry, network, audio with scroll, battery,
/// system tray and the `[SYS]` menu trigger.
class _RightCluster extends ConsumerWidget {
  const _RightCluster({
    required this.monitorId,
    required this.services,
    required this.showTelemetry,
    required this.showTray,
  });

  final int monitorId;
  final ShellServices services;
  final bool showTelemetry;
  final bool showTray;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = OmarchyColors.of(context);
    final zh = omarchyChinese(context);
    final wifi = ref.watch(services.connectedWifi);
    final volume = ref.watch(services.volume);
    final muted = ref.watch(services.muted);
    final battery = ref.watch(services.battery);
    final capacity = battery.capacity;
    final trayVisible = ref.watch(services.trayVisible);
    final trayIds = ref.watch(services.trayItemIds);
    final showTrayNow = showTray && trayVisible && trayIds.isNotEmpty;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (showTelemetry) ...<Widget>[
          _OmarchyTelemetryStrip(
            monitorId: monitorId,
            services: services,
            zh: zh,
          ),
          const SizedBox(width: OmarchyMetrics.spaceLg),
          Container(width: 1, height: 12, color: c.outline),
          const SizedBox(width: OmarchyMetrics.spaceLg),
        ],
        OmarchyButton(
          padding: const EdgeInsets.symmetric(
            horizontal: OmarchyMetrics.spaceMd,
          ),
          semanticLabel: wifi == null
              ? (zh ? '无线网络未连接' : 'Wi-Fi disconnected')
              : 'Wi-Fi ${wifi.ssid}',
          onTap: () => omarchyToggleSlot(
            'primaryPanel',
            monitorId: monitorId,
          ),
          child: KitGlyph(
            wifi == null ? KitIcons.wifiSlash : KitIcons.wifi,
            size: 13,
            color: wifi == null ? c.faint : c.text,
          ),
        ),
        const SizedBox(width: OmarchyMetrics.spaceXs),
        OmarchyButton(
          padding: const EdgeInsets.symmetric(
            horizontal: OmarchyMetrics.spaceMd,
          ),
          semanticLabel: muted
              ? (zh ? '静音' : 'Muted')
              : '${zh ? '音量' : 'Volume'} ${(volume * 100).round()}%',
          onTap: () => services.setMuted(!muted),
          child: Listener(
            onPointerSignal: (signal) {
              if (signal is PointerScrollEvent &&
                  signal.scrollDelta.dy != 0) {
                final next =
                    (volume + (signal.scrollDelta.dy < 0 ? 0.05 : -0.05))
                        .clamp(0.0, 1.0);
                services
                  ..beginVolumeInteraction()
                  ..setVolume(next)
                  ..commitVolume(next);
              }
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                KitGlyph(
                  muted
                      ? KitIcons.volumeMute
                      : volume < 0.34
                      ? KitIcons.volumeDown
                      : KitIcons.volumeUp,
                  size: 13,
                  color: muted ? c.danger : c.text,
                ),
                const SizedBox(width: OmarchyMetrics.spaceSm),
                Text(
                  muted ? 'MUTE' : '${(volume * 100).round()}%',
                  style: c.textStyle(
                    size: OmarchyMetrics.fontCaption,
                    weight: FontWeight.w700,
                    color: muted ? c.danger : c.subtext,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: OmarchyMetrics.spaceXs),
        OmarchyButton(
          padding: const EdgeInsets.symmetric(
            horizontal: OmarchyMetrics.spaceMd,
          ),
          semanticLabel: '${zh ? '电池' : 'Battery'} ${capacity ?? '--'}%',
          onTap: () => omarchyToggleSlot(
            'primaryPanel',
            monitorId: monitorId,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              KitGlyph(
                battery.charging
                    ? KitIcons.boltFill
                    : _batteryGlyph(capacity),
                size: 13,
                color: battery.charging
                    ? c.green
                    : _batteryColor(c, capacity),
              ),
              const SizedBox(width: OmarchyMetrics.spaceSm),
              Text(
                capacity == null ? '--%' : '$capacity%',
                style: c.textStyle(
                  size: OmarchyMetrics.fontCaption,
                  weight: FontWeight.w700,
                  color: c.subtext,
                ),
              ),
            ],
          ),
        ),
        if (showTrayNow) ...<Widget>[
          const SizedBox(width: OmarchyMetrics.spaceLg),
          Container(width: 1, height: 12, color: c.outline),
          const SizedBox(width: OmarchyMetrics.spaceMd),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 136),
            child: ClipRect(
              child: services.buildSystemTray(
                context,
                horizontal: true,
                foregroundColor: c.text,
                itemIds: trayIds.take(5).toList(growable: false),
              ),
            ),
          ),
        ],
        const SizedBox(width: OmarchyMetrics.spaceLg),
        OmarchyButton(
          padding: const EdgeInsets.symmetric(
            horizontal: OmarchyMetrics.spaceMd,
          ),
          semanticLabel: zh ? '系统菜单' : 'System menu',
          onTap: () => omarchyToggleSlot(
            'primaryPanel',
            monitorId: monitorId,
          ),
          child: Text(
            '[SYS]',
            style: c.textStyle(
              size: OmarchyMetrics.fontCaption,
              weight: FontWeight.w700,
              color: c.accent,
              letterSpacing: 0.6,
            ),
          ),
        ),
      ],
    );
  }

  static IconData _batteryGlyph(int? capacity) {
    if (capacity == null || capacity <= 15) return KitIcons.batteryEmpty;
    if (capacity <= 60) return KitIcons.battery75;
    return KitIcons.batteryFull;
  }

  static Color _batteryColor(OmarchyColors c, int? capacity) {
    if (capacity == null) return c.faint;
    if (capacity <= 15) return c.danger;
    if (capacity <= 30) return c.warning;
    return c.subtext;
  }
}

class _OmarchyTelemetryStrip extends ConsumerWidget {
  const _OmarchyTelemetryStrip({
    required this.monitorId,
    required this.services,
    required this.zh,
  });

  final int monitorId;
  final ShellServices services;
  final bool zh;

  static Color _loadColor(OmarchyColors c, int? pct) {
    if (pct == null) return c.faint;
    if (pct >= 90) return c.danger;
    if (pct >= 70) return c.warning;
    return c.subtext;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = OmarchyColors.of(context);
    final telCpuPct = ref.watch(
      systemTelemetryProvider.select(
        (t) => t.cpuUsage == null ? null : (t.cpuUsage! * 100).round().clamp(0, 100),
      ),
    );
    final fallbackCpuPct = telCpuPct != null
        ? null
        : ref.watch(
            services.cpu.select(
              (s) => s.current == null ? null : (s.current! * 100).round().clamp(0, 100),
            ),
          );
    final cpuPct = telCpuPct ?? fallbackCpuPct;
    final ramPct = ref.watch(
      systemTelemetryProvider.select(
        (t) => t.memory.ramTotalBytes > 0
            ? (t.memory.ramUsageRatio * 100).round().clamp(0, 100)
            : null,
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _TelemetryReadout(
          icon: KitIcons.cpu,
          value: cpuPct == null ? '--' : '$cpuPct%',
          color: _loadColor(c, cpuPct),
          semanticLabel: zh ? 'CPU 占用' : 'CPU usage',
          onTap: () => omarchyToggleSlot(
            'primaryPanel',
            monitorId: monitorId,
          ),
        ),
        const SizedBox(width: OmarchyMetrics.spaceSm),
        _TelemetryReadout(
          icon: KitIcons.rectangleStack,
          value: ramPct == null ? '--' : '$ramPct%',
          color: _loadColor(c, ramPct),
          semanticLabel: zh ? '内存占用' : 'Memory usage',
          onTap: () => omarchyToggleSlot(
            'primaryPanel',
            monitorId: monitorId,
          ),
        ),
      ],
    );
  }
}

class _TelemetryReadout extends StatelessWidget {
  const _TelemetryReadout({
    required this.icon,
    required this.value,
    required this.color,
    required this.semanticLabel,
    required this.onTap,
  });

  final IconData icon;
  final String value;
  final Color color;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    return OmarchyButton(
      padding: const EdgeInsets.symmetric(horizontal: OmarchyMetrics.spaceSm),
      semanticLabel: '$semanticLabel $value',
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          KitGlyph(icon, size: 12, color: c.faint),
          const SizedBox(width: OmarchyMetrics.spaceXs + 1),
          Text(
            value,
            style: c.textStyle(
              size: OmarchyMetrics.fontCaption,
              weight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// The Omarchy mark drawn from square strokes: an arch with a centre stem.
class _OmarchyMark extends StatelessWidget {
  const _OmarchyMark({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _OmarchyMarkPainter(color)),
    );
  }
}

class _OmarchyMarkPainter extends CustomPainter {
  const _OmarchyMarkPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = (w * 0.13).clamp(1.4, 2.2);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter;
    final left = stroke / 2;
    final right = w - stroke / 2;
    final bottom = h - stroke / 2;
    final top = stroke / 2;
    final archTop = h * 0.42;
    final path = Path()
      ..moveTo(left, bottom)
      ..lineTo(left, archTop)
      ..quadraticBezierTo(left, top, w / 2, top)
      ..quadraticBezierTo(right, top, right, archTop)
      ..lineTo(right, bottom);
    canvas.drawPath(path, paint);
    canvas.drawLine(
      Offset(w / 2, h * 0.34),
      Offset(w / 2, bottom),
      Paint()
        ..color = color
        ..strokeWidth = stroke,
    );
  }

  @override
  bool shouldRepaint(_OmarchyMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}
