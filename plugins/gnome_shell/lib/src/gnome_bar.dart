import 'dart:async';

import 'package:denial_design/kit_glyphs.dart' show WifiGlyph;
import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show
        bluetoothProvider,
        desktopNotificationsProvider,
        microphonesProvider,
        shellControllerProvider,
        upowerProvider;
import 'package:denial_services/night_light.dart' show NightLight;
import 'package:denial_services/signal.dart' show wifiSignalArcs;
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'gnome_theme.dart';

/// 1:1 GNOME 46/47/48 Adwaita Top Bar (`gnome-shell-sass/widgets/_panel.scss`):
/// - Solid 32px black top plate
/// - Left: Activities dynamic workspace dots pill (active workspace elongates
///   into an 18px rounded pill; click toggles Activities Overview; wheel
///   cycles workspaces)
/// - True geometric center: Date and Time pill with unread notification dot
///   (click toggles the centered dual-pane DateMenu popover)
/// - Right: Unified System Indicators pill (network, volume with wheel adjust,
///   battery percentage, plus active DND / Night Light / mic badges; click
///   toggles Quick Settings)
class GnomeBarSurface extends ConsumerStatefulWidget {
  const GnomeBarSurface({
    required this.monitorId,
    required this.services,
    this.options = const <String, Object?>{},
    super.key,
  });

  final int monitorId;
  final ShellServices services;
  final Map<String, Object?> options;

  @override
  ConsumerState<GnomeBarSurface> createState() => _GnomeBarSurfaceState();
}

class _GnomeBarSurfaceState extends ConsumerState<GnomeBarSurface> {
  DateTime _lastHotCornerTrigger = DateTime.fromMillisecondsSinceEpoch(0);

  double get _thickness =>
      ((widget.options['thickness'] as num?)?.toDouble() ??
              GnomeMetrics.barHeight)
          .clamp(28.0, 42.0);

  void _cycleWorkspace(double dy) {
    final status = ref.read(widget.services.workspace(widget.monitorId));
    if (status.count <= 1) return;
    final step = dy > 0 ? 1 : -1;
    final next = (status.active + step) % status.count;
    widget.services.switchWorkspace(
      monitorId: widget.monitorId,
      workspaceId: next < 0 ? next + status.count : next,
    );
  }

  void _adjustVolume(double dy) {
    final services = widget.services;
    final cur = ref.read(services.volume);
    final next = (cur + (dy < 0 ? 0.05 : -0.05)).clamp(0.0, 1.0);
    services
      ..beginVolumeInteraction()
      ..setVolume(next)
      ..commitVolume(next);
  }

  void _onTopLeftHotCornerEnter() {
    final now = DateTime.now();
    if (now.difference(_lastHotCornerTrigger) <
        const Duration(milliseconds: 650)) {
      return;
    }
    _lastHotCornerTrigger = now;
    gnomeToggleSlot('launcherPanel', monitorId: widget.monitorId);
  }

  @override
  Widget build(BuildContext context) {
    final c = GnomeColors.of(context);
    final zh = kitIsChinese(context);

    return RepaintBoundary(
      child: SizedBox(
        height: _thickness,
        child: ColoredBox(
          color: c.barBg,
          child: Stack(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _ActivitiesPill(
                        colors: c,
                        monitorId: widget.monitorId,
                        services: widget.services,
                        onWheel: _cycleWorkspace,
                      ),
                    ),
                    Align(
                      alignment: Alignment.center,
                      child: _GnomeClockPill(
                        colors: c,
                        zh: zh,
                        monitorId: widget.monitorId,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: _SystemIndicatorsPill(
                        colors: c,
                        monitorId: widget.monitorId,
                        services: widget.services,
                        onWheelVolume: _adjustVolume,
                      ),
                    ),
                  ],
                ),
              ),
              // Authentic GNOME top-left Activities hot corner (6x6px hover
              // trigger on the top-left screen edge, independent of macOS
              // 4-corner hotcorners).
              Positioned(
                left: 0,
                top: 0,
                width: 6,
                height: 6,
                child: MouseRegion(
                  onEnter: (_) => _onTopLeftHotCornerEnter(),
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GnomeClockPill extends ConsumerStatefulWidget {
  const _GnomeClockPill({
    required this.colors,
    required this.zh,
    required this.monitorId,
  });

  final GnomeColors colors;
  final bool zh;
  final int monitorId;

  @override
  ConsumerState<_GnomeClockPill> createState() => _GnomeClockPillState();
}

class _GnomeClockPillState extends ConsumerState<_GnomeClockPill> {
  Timer? _clockTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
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
    _clockTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final hasUnread = ref.watch(
      desktopNotificationsProvider.select((s) => s.history.isNotEmpty),
    );
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );
    return _BarPillButton(
      key: const ValueKey<String>('gnome.bar.clock'),
      colors: c,
      onTap: () => gnomeToggleSlot(
        'notificationPanel',
        monitorId: widget.monitorId,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            gnomeBarDateTime(_now, zh: widget.zh),
            style: TextStyle(
              fontSize: 13.0,
              fontWeight: FontWeight.w600,
              color: c.barFg,
              letterSpacing: 0.1,
              decoration: TextDecoration.none,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
          if (hasUnread || dnd) ...<Widget>[
            const SizedBox(width: 7),
            if (dnd)
              BarGlyph(
                KitIcons.bellSlash,
                size: 12,
                color: c.barFg.withValues(alpha: 0.72),
              )
            else
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: c.accent,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _ActivitiesPill extends ConsumerWidget {
  const _ActivitiesPill({
    required this.colors,
    required this.monitorId,
    required this.services,
    required this.onWheel,
  });

  final GnomeColors colors;
  final int monitorId;
  final ShellServices services;
  final ValueChanged<double> onWheel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(services.workspace(monitorId));
    final count = (status.count > 0 ? status.count : 4).clamp(1, 8);
    final active = status.active.clamp(0, count - 1);

    return Listener(
      onPointerSignal: (event) {
        if (event is PointerScrollEvent && event.scrollDelta.dy != 0) {
          onWheel(event.scrollDelta.dy);
        }
      },
      child: _BarPillButton(
        key: const ValueKey<String>('gnome.bar.activities'),
        colors: colors,
        onTap: () => gnomeToggleSlot('launcherPanel', monitorId: monitorId),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var id = 0; id < count; id++) ...<Widget>[
              if (id > 0) const SizedBox(width: 5),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (id == active) {
                    gnomeToggleSlot('launcherPanel', monitorId: monitorId);
                  } else {
                    services.switchWorkspace(
                      monitorId: monitorId,
                      workspaceId: id,
                    );
                  }
                },
                child: AnimatedContainer(
                  duration: GnomeMetrics.medium,
                  curve: GnomeMetrics.easeOut,
                  width: id == active ? 20.0 : 6.0,
                  height: 6.0,
                  decoration: BoxDecoration(
                    color: id == active
                        ? colors.barFg
                        : status.occupied.contains(id)
                        ? colors.barFg.withValues(alpha: 0.65)
                        : colors.barFg.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(
                      GnomeMetrics.pillRadius,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SystemIndicatorsPill extends ConsumerWidget {
  const _SystemIndicatorsPill({
    required this.colors,
    required this.monitorId,
    required this.services,
    required this.onWheelVolume,
  });

  final GnomeColors colors;
  final int monitorId;
  final ShellServices services;
  final ValueChanged<double> onWheelVolume;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final volume = ref.watch(services.volume);
    final muted = ref.watch(services.muted);
    final volumeAvailable = ref.watch(services.volumeAvailable);
    final wifi = ref.watch(services.connectedWifi);
    final btConnected = ref.watch(
      bluetoothProvider.select((s) => s.devices.any((d) => d.connected)),
    );
    final battery = ref.watch(services.battery);
    final plugged = ref.watch(
      upowerProvider.select((s) => s.snapshot?.onBattery == false),
    );
    final micMuted = ref.watch(
      microphonesProvider.select((m) => m != null && m.muted),
    );
    final focused = ref.watch(
      shellControllerProvider.select((s) => s.foregroundWindow?.windowId),
    );
    final trayIds = ref.watch(services.trayItemIds);

    final volumeIcon = muted || volume <= 0.001
        ? KitIcons.speakerSlashFill
        : volume < 0.34
        ? KitIcons.volumeDown
        : KitIcons.volumeUp;

    final batteryCap = battery.capacity;
    final hasBattery = batteryCap != null;
    final batteryIcon = switch (batteryCap) {
      final int v when v >= 85 => KitIcons.batteryFull,
      final int v when v >= 35 => KitIcons.battery75,
      _ => KitIcons.batteryEmpty,
    };

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (trayIds.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 132, maxHeight: 24),
              child: ClipRect(
                child: services.buildSystemTray(
                  context,
                  horizontal: true,
                  foregroundColor: colors.barFg,
                  itemIds: trayIds.take(5).toList(growable: false),
                ),
              ),
            ),
          ),
        Listener(
          onPointerSignal: (event) {
            if (volumeAvailable &&
                event is PointerScrollEvent &&
                event.scrollDelta.dy != 0) {
              onWheelVolume(event.scrollDelta.dy);
            }
          },
          child: _BarPillButton(
            key: const ValueKey<String>('gnome.bar.quick_settings'),
            colors: colors,
            onTap: () =>
                gnomeToggleSlot('primaryPanel', monitorId: monitorId),
            child: ValueListenableBuilder<bool>(
              valueListenable: NightLight.enabled,
              builder: (context, nightOn, _) {
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (micMuted) ...<Widget>[
                      BarGlyph(
                        KitIcons.speakerSlashFill,
                        size: 13,
                        color: colors.barFg.withValues(alpha: 0.78),
                      ),
                      const SizedBox(width: 7),
                    ],
                    if (nightOn) ...<Widget>[
                      BarGlyph(
                        KitIcons.moonFill,
                        size: 13,
                        color: colors.barFg.withValues(alpha: 0.85),
                      ),
                      const SizedBox(width: 7),
                    ],
                    if (btConnected) ...<Widget>[
                      BarGlyph(
                        KitIcons.bluetooth,
                        size: 13,
                        color: colors.barFg,
                      ),
                      const SizedBox(width: 7),
                    ],
                    if (wifi != null)
                      WifiGlyph(
                        size: 14,
                        strength: wifiSignalArcs(wifi.strength),
                        color: colors.barFg,
                      )
                    else
                      BarGlyph(
                        KitIcons.wifiSlash,
                        size: 14,
                        color: colors.barFg.withValues(alpha: 0.65),
                      ),
                    const SizedBox(width: 8),
                    BarGlyph(
                      volumeIcon,
                      size: 14,
                      color: colors.barFg.withValues(
                        alpha: volumeAvailable ? 1.0 : 0.55,
                      ),
                    ),
                    if (hasBattery) ...<Widget>[
                      const SizedBox(width: 8),
                      BarGlyph(
                        plugged ? KitIcons.boltFill : batteryIcon,
                        size: 14,
                        color: colors.barFg,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '$batteryCap%',
                        style: TextStyle(
                          fontSize: 12.0,
                          fontWeight: FontWeight.w600,
                          color: colors.barFg,
                          decoration: TextDecoration.none,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ] else if (focused != null) ...<Widget>[
                      const SizedBox(width: 6),
                      BarGlyph(
                        KitIcons.power,
                        size: 13,
                        color: colors.barFg,
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _BarPillButton extends StatefulWidget {
  const _BarPillButton({
    required this.colors,
    required this.onTap,
    required this.child,
    super.key,
  });

  final GnomeColors colors;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_BarPillButton> createState() => _BarPillButtonState();
}

class _BarPillButtonState extends State<_BarPillButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final bg = _pressed
        ? widget.colors.barActive
        : _hovered
        ? widget.colors.barHover
        : const Color(0x00000000);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: GnomeMetrics.fast,
          curve: GnomeMetrics.easeOut,
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(GnomeMetrics.pillRadius),
          ),
          child: Center(
            widthFactor: 1.0,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
