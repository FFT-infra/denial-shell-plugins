import 'dart:async';

import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show bluetoothProvider, shellControllerProvider, upowerProvider;
import 'package:denial_services/audio_spectrum_feed.dart'
    show AudioSpectrumFeed;
import 'package:denial_services/system_telemetry.dart'
    show systemTelemetryProvider;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'noctalia_common.dart';
import 'noctalia_theme.dart';

/// 1:1 Noctalia concave fused capsule top bar.
///
/// Geometry follows upstream `BarConfig` (`thickness: 38`, `margin_ends: 20`,
/// `padding: 14`, `widget_spacing: 6`) and `bar_corner_shape.h` concave inner
/// edge carve. Every module is a rounded capsule pod with a 14px radius.
class NoctaliaBarSurface extends ConsumerStatefulWidget {
  const NoctaliaBarSurface({
    required this.monitorId,
    required this.services,
    this.options = const <String, Object?>{},
    super.key,
  });

  final int monitorId;
  final ShellServices services;
  final Map<String, Object?> options;

  @override
  ConsumerState<NoctaliaBarSurface> createState() => _NoctaliaBarSurfaceState();
}

class _NoctaliaBarSurfaceState extends ConsumerState<NoctaliaBarSurface> {
  double get _thickness =>
      ((widget.options['thickness'] as num?)?.toDouble() ??
              NoctaliaMetrics.barThickness)
          .clamp(32.0, 48.0);
  double get _endInset =>
      ((widget.options['endInset'] as num?)?.toDouble() ?? 20.0).clamp(
        0.0,
        48.0,
      );
  double get _edgeMargin =>
      ((widget.options['edgeMargin'] as num?)?.toDouble() ?? 6.0).clamp(
        0.0,
        20.0,
      );
  double get _frost =>
      ((widget.options['frostOpacity'] as num?)?.toDouble() ?? 0.80).clamp(
        0.55,
        0.98,
      );
  bool get _concave => widget.options['concaveEdge'] != false;
  bool get _showSeconds => widget.options['clockShowSeconds'] == true;
  bool get _showDate => widget.options['clockShowDate'] != false;

  @override
  Widget build(BuildContext context) {
    final c = NoctaliaColors.of(context, frostOpacity: _frost);
    return RepaintBoundary(
      child: BackdropGroup(
        child: SizedBox(
          height: _thickness,
          child: Padding(
            padding: EdgeInsets.fromLTRB(_endInset, _edgeMargin, _endInset, 0),
            child: Stack(
              children: <Widget>[
                Positioned.fill(
                  child: CustomPaint(
                    painter: NoctaliaConcaveCornerPainter(
                      fill: c.barPlate,
                      border: c.cardBorder.withValues(alpha: 0.7),
                      radius: NoctaliaMetrics.plateRadius,
                      concaveRadius: _concave ? NoctaliaMetrics.concaveRadius : 0,
                      concaveBottom: _concave,
                      borderWidth: 1,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: NoctaliaMetrics.barPadding - 6,
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.maxWidth;
                      final compact = width > 0 && width < 760;
                      final ultraCompact = width > 0 && width < 600;
                      return Row(
                        children: <Widget>[
                          _LeftPod(
                            monitorId: widget.monitorId,
                            services: widget.services,
                            frost: _frost,
                            showFocusedApp: !compact,
                          ),
                          const Spacer(),
                          _CenterPod(
                            services: widget.services,
                            showSeconds: _showSeconds && !compact,
                            showDate: _showDate && !compact,
                            showMedia: !compact,
                            frost: _frost,
                          ),
                          const Spacer(),
                          _RightPod(
                            monitorId: widget.monitorId,
                            services: widget.services,
                            frost: _frost,
                            showVitals: !compact,
                            compactStatus: ultraCompact,
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LeftPod extends ConsumerWidget {
  const _LeftPod({
    required this.monitorId,
    required this.services,
    required this.frost,
    this.showFocusedApp = true,
  });

  final int monitorId;
  final ShellServices services;
  final double frost;
  final bool showFocusedApp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = NoctaliaColors.of(context, frostOpacity: frost);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        NoctaliaCapsule(
          circular: true,
          height: NoctaliaMetrics.capsuleHeight,
          frostOpacity: frost,
          semanticLabel: 'Launcher',
          onTap: () =>
              noctaliaToggleSlot('launcherPanel', monitorId: monitorId),
          child: BarGlyph(KitIcons.sparkles, size: 14, color: c.accent),
        ),
        const SizedBox(width: NoctaliaMetrics.widgetSpacing),
        _WorkspaceCapsules(
          monitorId: monitorId,
          services: services,
          frost: frost,
        ),
        if (showFocusedApp) ...<Widget>[
          const SizedBox(width: NoctaliaMetrics.widgetSpacing),
          _FocusedAppPod(services: services, frost: frost, monitorId: monitorId),
        ],
      ],
    );
  }
}

/// Animated morphing workspace capsules: inactive slots stay narrow dots,
/// the active workspace expands into a wide glowing accent pill. Scroll to
/// cycle workspaces, matching upstream workspace capsule behaviour.
class _WorkspaceCapsules extends ConsumerWidget {
  const _WorkspaceCapsules({
    required this.monitorId,
    required this.services,
    required this.frost,
  });

  final int monitorId;
  final ShellServices services;
  final double frost;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = NoctaliaColors.of(context, frostOpacity: frost);
    final status = ref.watch(services.workspace(monitorId));
    final count = status.count > 0 ? status.count : 4;
    final active = status.active.clamp(0, count - 1);
    return NoctaliaCapsule(
      frostOpacity: frost,
      horizontalPadding: NoctaliaMetrics.capsulePadding,
      semanticLabel: 'Workspaces',
      onWheel: (dy) {
        if (count <= 1) return;
        final delta = dy > 0 ? 1 : -1;
        final next = (active + delta) % count;
        services.switchWorkspace(
          monitorId: monitorId,
          workspaceId: next < 0 ? next + count : next,
        );
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var i = 0; i < count; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: NoctaliaMetrics.spaceXs + 1),
            _WorkspaceSlot(
              index: i,
              active: i == active,
              occupied: status.occupied.contains(i),
              color: c,
              onTap: () => services.switchWorkspace(
                monitorId: monitorId,
                workspaceId: i,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WorkspaceSlot extends StatefulWidget {
  const _WorkspaceSlot({
    required this.index,
    required this.active,
    required this.occupied,
    required this.color,
    required this.onTap,
  });

  final int index;
  final bool active;
  final bool occupied;
  final NoctaliaColors color;
  final VoidCallback onTap;

  @override
  State<_WorkspaceSlot> createState() => _WorkspaceSlotState();
}

class _WorkspaceSlotState extends State<_WorkspaceSlot> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.color;
    final width = widget.active ? 24.0 : 8.0;
    final height = widget.active ? 10.0 : 8.0;
    final fill = widget.active
        ? c.accent
        : widget.occupied
        ? c.textMuted.withValues(alpha: _hovered ? 0.85 : 0.55)
        : c.textFaint.withValues(alpha: _hovered ? 0.6 : 0.28);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: NoctaliaMetrics.normal,
          curve: NoctaliaMetrics.spatial,
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(height / 2),
            boxShadow: widget.active
                ? <BoxShadow>[
                    BoxShadow(
                      color: c.accent.withValues(alpha: 0.55),
                      blurRadius: 10,
                      spreadRadius: 1,
                    ),
                  ]
                : null,
          ),
        ),
      ),
    );
  }
}

class _FocusedAppPod extends ConsumerWidget {
  const _FocusedAppPod({
    required this.services,
    required this.frost,
    required this.monitorId,
  });

  final ShellServices services;
  final double frost;
  final int monitorId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = NoctaliaColors.of(context, frostOpacity: frost);
    final fg = ref.watch(
      shellControllerProvider.select((s) => s.foregroundWindow),
    );
    final title = (fg?.title ?? '').trim();
    final appId = (fg?.appId ?? '').trim();
    final label = _conciseLabel(title, appId);
    return NoctaliaCapsule(
      frostOpacity: frost,
      horizontalPadding: 10,
      semanticLabel: 'Focused window $label',
      onTap: () => noctaliaToggleSlot('primaryPanel', monitorId: monitorId),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 190),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (appId.isNotEmpty)
              SizedBox.square(
                dimension: 15,
                child: services.buildApplicationIcon(context, appId),
              )
            else
              BarGlyph(KitIcons.macwindow, size: 13, color: c.textMuted),
            const SizedBox(width: NoctaliaMetrics.spaceSm - 2),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: NoctaliaMetrics.fontMini + 0.5,
                  fontWeight: FontWeight.w500,
                  color: c.text,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _conciseLabel(String title, String appId) {
    if (title.isNotEmpty) {
      final split = title.split(RegExp(r'\s+[-|]\s+'));
      final candidate = split.length > 1 && split.last.length <= 24
          ? split.last.trim()
          : title;
      if (candidate.isNotEmpty) return candidate;
    }
    if (appId.isNotEmpty) {
      final segs = appId.split('.');
      return segs.isNotEmpty && segs.last.isNotEmpty ? segs.last : appId;
    }
    return 'Desktop';
  }
}

class _CenterPod extends ConsumerStatefulWidget {
  const _CenterPod({
    required this.services,
    required this.showSeconds,
    required this.showDate,
    required this.frost,
    this.showMedia = true,
  });

  final ShellServices services;
  final bool showSeconds;
  final bool showDate;
  final double frost;
  final bool showMedia;

  @override
  ConsumerState<_CenterPod> createState() => _CenterPodState();
}

class _CenterPodState extends ConsumerState<_CenterPod> {
  Timer? _clockTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _scheduleTimer();
  }

  @override
  void didUpdateWidget(covariant _CenterPod oldWidget) {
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
    final c = NoctaliaColors.of(context, frostOpacity: widget.frost);
    final zh = kitIsChinese(context);
    final now = _now;
    final dateLabel = _dateLabel(zh, now);
    return NoctaliaCapsule(
      frostOpacity: widget.frost,
      horizontalPadding: 12,
      semanticLabel: 'Clock ${noctaliaClock(now, seconds: widget.showSeconds)}',
      onTap: () => noctaliaToggleSlot('notificationPanel'),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            noctaliaClock(now, seconds: widget.showSeconds),
            style: TextStyle(
              fontSize: NoctaliaMetrics.fontCaption,
              fontWeight: FontWeight.w700,
              color: c.text,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              decoration: TextDecoration.none,
            ),
          ),
          if (widget.showDate) ...<Widget>[
            const SizedBox(width: NoctaliaMetrics.spaceSm),
            Text(
              dateLabel,
              style: TextStyle(
                fontSize: NoctaliaMetrics.fontMini,
                fontWeight: FontWeight.w500,
                color: c.textMuted,
                decoration: TextDecoration.none,
              ),
            ),
          ],
          if (widget.showMedia) ...<Widget>[
            const SizedBox(width: NoctaliaMetrics.spaceSm),
            _MediaTicker(services: widget.services, frost: widget.frost),
          ],
        ],
      ),
    );
  }

  String _dateLabel(bool zh, DateTime now) {
    const en = <String>['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const zhDays = <String>['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    if (zh) {
      return '${now.month}月${now.day}日 ${zhDays[now.weekday - 1]}';
    }
    return '${en[now.weekday - 1]} ${now.day}/${now.month}';
  }
}

/// Compact live Now Playing waveform ticker; clicking opens the drawer Media
/// tab.
class _MediaTicker extends ConsumerStatefulWidget {
  const _MediaTicker({required this.services, required this.frost});

  final ShellServices services;
  final double frost;

  @override
  ConsumerState<_MediaTicker> createState() => _MediaTickerState();
}

class _MediaTickerState extends ConsumerState<_MediaTicker>
    with SingleTickerProviderStateMixin {
  final Object _token = Object();
  List<double> _bands = const <double>[];
  late final AnimationController _fallback = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  void _onSpectrum() {
    if (!mounted) return;
    setState(() => _bands = AudioSpectrumFeed.instance.bands);
  }

  @override
  void initState() {
    super.initState();
    AudioSpectrumFeed.instance.addListener(_onSpectrum);
  }

  @override
  void dispose() {
    AudioSpectrumFeed.instance.removeListener(_onSpectrum);
    AudioSpectrumFeed.instance.release(_token);
    _fallback.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = NoctaliaColors.of(context, frostOpacity: widget.frost);
    final playback = ref.watch(widget.services.media).value;
    final playing = playback?.playing == true;
    AudioSpectrumFeed.instance.setDemand(_token, active: playing);
    final title = (playback?.title ?? '').trim();
    if (title.isEmpty) return const SizedBox.shrink();
    final hasBands = _bands.length >= 4 && _bands.any((v) => v > 0.04);
    if (playing && !hasBands && !_fallback.isAnimating) {
      _fallback.repeat(reverse: true);
    } else if ((!playing || hasBands) && _fallback.isAnimating) {
      _fallback.stop();
    }
    final line = title.length > 26 ? '${title.substring(0, 26)}...' : title;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        noctaliaDrawerTabRequest.value = NoctaliaDrawerTab.media;
        noctaliaToggleSlot('primaryPanel');
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AnimatedBuilder(
              animation: _fallback,
              builder: (_, _) => Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  for (var i = 0; i < 4; i++)
                    Container(
                      width: 2.2,
                      height: _barHeight(i, hasBands, playing),
                      margin: const EdgeInsets.only(right: 1.8),
                      decoration: BoxDecoration(
                        color: playing ? c.accent : c.textFaint,
                        borderRadius: BorderRadius.circular(1.5),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 5),
            Text(
              line,
              style: TextStyle(
                fontSize: NoctaliaMetrics.fontMini,
                fontWeight: FontWeight.w500,
                color: c.textMuted,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }

  double _barHeight(int i, bool hasBands, bool playing) {
    if (hasBands) {
      final idx = (i * _bands.length ~/ 4).clamp(0, _bands.length - 1);
      return 3.0 + 9.0 * _bands[idx].clamp(0.0, 1.0);
    }
    if (!playing) return 3.5;
    final phase = (_fallback.value + i * 0.27) % 1.0;
    final wave = phase > 0.5 ? (1.0 - phase) * 2 : phase * 2;
    return 3.5 + 7.0 * wave;
  }
}

class _RightPod extends StatelessWidget {
  const _RightPod({
    required this.monitorId,
    required this.services,
    required this.frost,
    this.showVitals = true,
    this.compactStatus = false,
  });

  final int monitorId;
  final ShellServices services;
  final double frost;
  final bool showVitals;
  final bool compactStatus;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (showVitals) ...<Widget>[
          _VitalsPod(monitorId: monitorId, services: services, frost: frost),
          const SizedBox(width: NoctaliaMetrics.widgetSpacing),
        ],
        _StatusPods(
          monitorId: monitorId,
          services: services,
          frost: frost,
          compact: compactStatus,
        ),
      ],
    );
  }
}

class _VitalsPod extends ConsumerWidget {
  const _VitalsPod({
    required this.monitorId,
    required this.services,
    required this.frost,
  });

  final int monitorId;
  final ShellServices services;
  final double frost;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = NoctaliaColors.of(context, frostOpacity: frost);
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

    return NoctaliaCapsule(
      frostOpacity: frost,
      horizontalPadding: 9,
      semanticLabel: 'CPU ${cpuPct ?? 0}% RAM ${ramPct ?? 0}%',
      onTap: () {
        noctaliaDrawerTabRequest.value = NoctaliaDrawerTab.system;
        noctaliaToggleSlot('primaryPanel', monitorId: monitorId);
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          BarGlyph(
            KitIcons.cpu,
            size: 13,
            color: _level(c, cpuPct, 60, 80),
          ),
          const SizedBox(width: 4),
          _metric(c, cpuPct),
          const SizedBox(width: 8),
          BarGlyph(
            KitIcons.rectangleStack,
            size: 13,
            color: _level(c, ramPct, 75, 90),
          ),
          const SizedBox(width: 4),
          _metric(c, ramPct),
        ],
      ),
    );
  }

  Widget _metric(NoctaliaColors c, int? pct) => Text(
    pct == null ? '--%' : '$pct%',
    style: TextStyle(
      fontSize: NoctaliaMetrics.fontMini,
      fontWeight: FontWeight.w600,
      color: c.text,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      decoration: TextDecoration.none,
    ),
  );

  Color _level(NoctaliaColors c, int? pct, int warn, int danger) {
    if (pct == null) return c.textMuted;
    if (pct > danger) return c.danger;
    if (pct > warn) return c.warning;
    return c.text;
  }
}

class _StatusPods extends ConsumerWidget {
  const _StatusPods({
    required this.monitorId,
    required this.services,
    required this.frost,
    this.compact = false,
  });

  final int monitorId;
  final ShellServices services;
  final double frost;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = NoctaliaColors.of(context, frostOpacity: frost);
    final wifi = ref.watch(services.connectedWifi);
    final btPowered = ref.watch(bluetoothProvider.select((s) => s.powered));
    final volume = ref.watch(services.volume);
    final muted = ref.watch(services.muted);
    final battery = ref.watch(services.battery);
    final plugged = ref.watch(
      upowerProvider.select((s) => s.snapshot?.onBattery == false),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        NoctaliaCapsule(
          circular: true,
          frostOpacity: frost,
          semanticLabel: wifi == null ? 'Wi-Fi offline' : 'Wi-Fi ${wifi.ssid}',
          onTap: () => noctaliaToggleSlot('primaryPanel', monitorId: monitorId),
          child: BarGlyph(
            wifi == null ? KitIcons.wifiSlash : KitIcons.wifi,
            size: 13,
            color: wifi == null ? c.textFaint : c.text,
          ),
        ),
        if (!compact) ...<Widget>[
          const SizedBox(width: NoctaliaMetrics.widgetSpacing),
          NoctaliaCapsule(
            circular: true,
            frostOpacity: frost,
            active: btPowered,
            semanticLabel: 'Bluetooth ${btPowered ? 'on' : 'off'}',
            onTap: () =>
                noctaliaToggleSlot('primaryPanel', monitorId: monitorId),
            child: BarGlyph(
              KitIcons.bluetooth,
              size: 13,
              color: btPowered ? c.accent : c.textFaint,
            ),
          ),
          const SizedBox(width: NoctaliaMetrics.widgetSpacing),
          NoctaliaCapsule(
            circular: true,
            frostOpacity: frost,
            semanticLabel: 'Volume ${(volume * 100).round()}%',
            onWheel: (dy) {
              final next = (volume + (dy < 0 ? 0.05 : -0.05)).clamp(0.0, 1.0);
              services.beginVolumeInteraction();
              services.setVolume(next);
              services.commitVolume(next);
            },
            onTap: () => services.setMuted(!muted),
            child: BarGlyph(
              muted
                  ? KitIcons.volumeMute
                  : volume < 0.34
                  ? KitIcons.volumeDown
                  : KitIcons.volumeUp,
              size: 13,
              color: muted ? c.danger : c.text,
            ),
          ),
        ],
        const SizedBox(width: NoctaliaMetrics.widgetSpacing),
        NoctaliaCapsule(
          frostOpacity: frost,
          horizontalPadding: 9,
          semanticLabel: 'Battery ${battery.capacity ?? 0}%',
          onTap: () {
            noctaliaDrawerTabRequest.value = NoctaliaDrawerTab.system;
            noctaliaToggleSlot('primaryPanel', monitorId: monitorId);
          },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              BarGlyph(
                battery.charging || plugged
                    ? KitIcons.boltFill
                    : _batteryIcon(battery.capacity),
                size: 13,
                color: (battery.charging || plugged)
                    ? c.success
                    : _batteryColor(c, battery.capacity),
              ),
              const SizedBox(width: 4),
              Text(
                battery.capacity == null ? '--%' : '${battery.capacity}%',
                style: TextStyle(
                  fontSize: NoctaliaMetrics.fontMini,
                  fontWeight: FontWeight.w600,
                  color: c.text,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: NoctaliaMetrics.widgetSpacing),
        NoctaliaCapsule(
          circular: true,
          frostOpacity: frost,
          semanticLabel: 'Control drawer',
          onTap: () => noctaliaToggleSlot('primaryPanel', monitorId: monitorId),
          child: BarGlyph(
            KitIcons.sliderHorizontal3,
            size: 13,
            color: c.accent,
          ),
        ),
      ],
    );
  }

  IconData _batteryIcon(int? capacity) {
    if (capacity == null) return KitIcons.batteryEmpty;
    if (capacity <= 15) return KitIcons.batteryEmpty;
    if (capacity <= 60) return KitIcons.battery75;
    return KitIcons.batteryFull;
  }

  Color _batteryColor(NoctaliaColors c, int? capacity) {
    if (capacity == null) return c.textMuted;
    if (capacity <= 15) return c.danger;
    if (capacity <= 30) return c.warning;
    return c.text;
  }
}
