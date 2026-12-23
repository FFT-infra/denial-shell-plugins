import 'dart:async';

import 'package:denial_design/kit_glyphs.dart' show WifiGlyph;
import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show
        bluetoothProvider,
        desktopNotificationsProvider,
        shellControllerProvider,
        upowerProvider;
import 'package:denial_services/signal.dart' show wifiSignalArcs;
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'cosmic_common.dart';
import 'cosmic_controls.dart';
import 'cosmic_theme.dart';

/// Tiling indicator state for the system panel, persisted in the kit store so
/// it survives restarts. Upstream `cosmic-applet-tiling` shows whether tiling
/// is engaged; the icon badge mirrors it here.
final ValueNotifier<bool> cosmicTilingEnabled = ValueNotifier<bool>(true);

/// 1:1 Pop!_OS COSMIC system panel: a flat 32px charcoal/light strip with the
/// workspaces button, applications button, numbered workspace pills on the
/// left, a clean date and time button at the true geometric center, and the
/// COSMIC applet cluster (tiling, audio, network, Bluetooth, battery,
/// notifications, and power) on the right.
class CosmicBarSurface extends ConsumerStatefulWidget {
  const CosmicBarSurface({
    required this.monitorId,
    required this.services,
    this.options = const <String, Object?>{},
    super.key,
  });

  final int monitorId;
  final ShellServices services;
  final Map<String, Object?> options;

  @override
  ConsumerState<CosmicBarSurface> createState() => _CosmicBarSurfaceState();
}

class _CosmicBarSurfaceState extends ConsumerState<CosmicBarSurface> {
  double get _thickness =>
      ((widget.options['thickness'] as num?)?.toDouble() ?? 32.0).clamp(
        28.0,
        44.0,
      );
  bool _flag(String key, {bool fallback = true}) {
    final raw = widget.options[key];
    return raw is bool ? raw : fallback;
  }

  void _openPanel(CosmicPanelTab tab) =>
      cosmicOpenPanel(tab, monitorId: widget.monitorId);

  void _adjustVolume(double delta) {
    final services = widget.services;
    final next = (ref.read(services.volume) + delta * 0.05).clamp(0.0, 1.0);
    services.setVolume(next);
    services.commitVolume(next);
  }

  @override
  Widget build(BuildContext context) {
    final c = CosmicColors.of(context);
    final zh = kitIsChinese(context);
    final height = _thickness;

    return RepaintBoundary(
      child: SizedBox(
        height: height,
        child: ColoredBox(
          color: c.panel,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final compact = width > 0 && width < 740;
              final ultraCompact = width > 0 && width < 560;
              final left = _LeftCluster(
                monitorId: widget.monitorId,
                services: widget.services,
                colors: c,
                zh: zh,
                showWorkspaces:
                    _flag('showWorkspaces') &&
                    !(ultraCompact && _flag('showAppButton')),
                showAppButton: _flag('showAppButton'),
              );
              final clock = _flag('showClock')
                  ? _ClockButton(
                      zh: zh,
                      colors: c,
                      compact: compact,
                      onTap: () => cosmicToggleSlot(
                        'notificationPanel',
                        monitorId: widget.monitorId,
                      ),
                    )
                  : null;
              final right = _RightCluster(
                monitorId: widget.monitorId,
                services: widget.services,
                colors: c,
                zh: zh,
                showTiling: _flag('showTiling') && !compact,
                showAudio: _flag('showAudio'),
                showNetwork: _flag('showNetwork'),
                showBluetooth: _flag('showBluetooth') && !compact,
                showBattery: _flag('showBattery'),
                showNotifications: _flag('showNotifications'),
                showPower: _flag('showPower') && !ultraCompact,
                onOpenPanel: _openPanel,
                onAdjustVolume: _adjustVolume,
              );
              if (compact) {
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: CosmicMetrics.barPadding,
                  ),
                  child: Row(
                    children: <Widget>[
                      left,
                      const Spacer(),
                      if (clock != null) ...<Widget>[clock, const Spacer()],
                      right,
                    ],
                  ),
                );
              }
              return Stack(
                children: <Widget>[
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: CosmicMetrics.barPadding,
                      ),
                      child: Align(alignment: Alignment.centerLeft, child: left),
                    ),
                  ),
                  if (clock != null) Positioned.fill(child: Center(child: clock)),
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: CosmicMetrics.barPadding,
                      ),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: right,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _LeftCluster extends ConsumerWidget {
  const _LeftCluster({
    required this.monitorId,
    required this.services,
    required this.colors,
    required this.zh,
    required this.showWorkspaces,
    required this.showAppButton,
  });

  final int monitorId;
  final ShellServices services;
  final CosmicColors colors;
  final bool zh;
  final bool showWorkspaces;
  final bool showAppButton;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(services.workspace(monitorId));
    final count = status.count > 0 ? status.count : 4;
    final active = status.active.clamp(0, count - 1);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (showWorkspaces)
          CosmicAppletButton(
            colors: colors,
            icon: KitIcons.rectangle3,
            semanticLabel: zh ? '工作区概览' : 'Workspaces',
            onTap: () => cosmicDispatch(
              'workspace.overview',
              monitorId: monitorId,
            ),
          ),
        if (showAppButton)
          CosmicAppletButton(
            colors: colors,
            icon: KitIcons.squareGrid,
            semanticLabel: zh ? '应用' : 'Applications',
            onTap: () => cosmicToggleSlot(
              'launcherPanel',
              monitorId: monitorId,
            ),
          ),
        const SizedBox(width: CosmicMetrics.appletGap),
        _WorkspacePills(
          colors: colors,
          count: count,
          active: active,
          occupied: status.occupied,
          onSelect: (index) => services.switchWorkspace(
            monitorId: monitorId,
            workspaceId: index,
          ),
          onWheel: (dy) {
            if (count <= 1) return;
            final next = (active + (dy > 0 ? 1 : -1)) % count;
            services.switchWorkspace(
              monitorId: monitorId,
              workspaceId: next < 0 ? next + count : next,
            );
          },
        ),
      ],
    );
  }
}

class _WorkspacePills extends StatelessWidget {
  const _WorkspacePills({
    required this.colors,
    required this.count,
    required this.active,
    required this.occupied,
    required this.onSelect,
    required this.onWheel,
  });

  final CosmicColors colors;
  final int count;
  final int active;
  final Set<int> occupied;
  final ValueChanged<int> onSelect;
  final ValueChanged<double> onWheel;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    return Listener(
      onPointerSignal: (signal) {
        if (signal is PointerScrollEvent && signal.scrollDelta.dy != 0) {
          onWheel(signal.scrollDelta.dy);
        }
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var i = 0; i < count; i++)
            _WorkspacePill(
              index: i,
              active: i == active,
              occupied: occupied.contains(i),
              colors: c,
              onTap: () => onSelect(i),
            ),
        ],
      ),
    );
  }
}

class _WorkspacePill extends StatefulWidget {
  const _WorkspacePill({
    required this.index,
    required this.active,
    required this.occupied,
    required this.colors,
    required this.onTap,
  });

  final int index;
  final bool active;
  final bool occupied;
  final CosmicColors colors;
  final VoidCallback onTap;

  @override
  State<_WorkspacePill> createState() => _WorkspacePillState();
}

class _WorkspacePillState extends State<_WorkspacePill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final bg = widget.active
        ? c.accent
        : (_hovered ? c.hover : const Color(0x00000000));
    final ink = widget.active
        ? c.onAccent
        : (widget.occupied ? c.text : c.textFaint);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: CosmicMetrics.fast,
          curve: CosmicMetrics.easeOut,
          margin: const EdgeInsets.symmetric(horizontal: 1),
          constraints: const BoxConstraints(minWidth: 22),
          height: 22,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(CosmicMetrics.pillRadius),
          ),
          child: Center(
            child: Text(
              '${widget.index + 1}',
              style: TextStyle(
                fontSize: CosmicMetrics.fontCaption + 1,
                fontWeight: FontWeight.w700,
                color: ink,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClockButton extends StatefulWidget {
  const _ClockButton({
    required this.zh,
    required this.colors,
    required this.onTap,
    this.compact = false,
  });

  final bool zh;
  final CosmicColors colors;
  final VoidCallback onTap;
  final bool compact;

  @override
  State<_ClockButton> createState() => _ClockButtonState();
}

class _ClockButtonState extends State<_ClockButton> {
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
    final label = widget.compact
        ? cosmicClock(_now)
        : cosmicClockLabel(_now, chinese: widget.zh);
    return CosmicAppletButton(
      colors: widget.colors,
      semanticLabel: cosmicClockLabel(_now, chinese: widget.zh),
      onTap: widget.onTap,
      horizontalPadding: widget.compact
          ? CosmicMetrics.spaceS
          : CosmicMetrics.spaceM,
      child: Text(
        label,
        maxLines: 1,
        style: TextStyle(
          fontSize: CosmicMetrics.fontSize,
          fontWeight: FontWeight.w600,
          color: widget.colors.text,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}

class _RightCluster extends ConsumerWidget {
  const _RightCluster({
    required this.monitorId,
    required this.services,
    required this.colors,
    required this.zh,
    required this.showTiling,
    required this.showAudio,
    required this.showNetwork,
    required this.showBluetooth,
    required this.showBattery,
    required this.showNotifications,
    required this.showPower,
    required this.onOpenPanel,
    required this.onAdjustVolume,
  });

  final int monitorId;
  final ShellServices services;
  final CosmicColors colors;
  final bool zh;
  final bool showTiling;
  final bool showAudio;
  final bool showNetwork;
  final bool showBluetooth;
  final bool showBattery;
  final bool showNotifications;
  final bool showPower;
  final ValueChanged<CosmicPanelTab> onOpenPanel;
  final ValueChanged<double> onAdjustVolume;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = colors;
    final volume = ref.watch(services.volume);
    final muted = ref.watch(services.muted);
    final wifi = ref.watch(services.connectedWifi);
    final bluetooth = ref.watch(bluetoothProvider);
    final battery = ref.watch(services.battery);
    final plugged = ref.watch(
      upowerProvider.select((s) => s.snapshot?.onBattery == false),
    );
    final unread = ref.watch(
      desktopNotificationsProvider.select((s) => s.unreadCount),
    );
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );
    final locked = ref.watch(shellControllerProvider.select((s) => s.locked));
    final capacity = battery.capacity;
    final charging = battery.charging || battery.held || plugged;
    final batteryIcon = capacity == null
        ? KitIcons.batteryEmpty
        : (charging
              ? KitIcons.batteryFull
              : (capacity > 60
                    ? KitIcons.batteryFull
                    : (capacity > 20
                          ? KitIcons.battery75
                          : KitIcons.batteryEmpty)));

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (showTiling)
          ValueListenableBuilder<bool>(
            valueListenable: cosmicTilingEnabled,
            builder: (context, tiling, _) => CosmicAppletButton(
              colors: c,
              active: tiling,
              icon: KitIcons.grid,
              semanticLabel: zh ? '平铺窗口' : 'Tiling',
              onTap: () =>
                  cosmicTilingEnabled.value = !cosmicTilingEnabled.value,
            ),
          ),
        if (showAudio)
          CosmicAppletButton(
            colors: c,
            icon: muted || volume <= 0.001
                ? KitIcons.speakerSlashFill
                : (volume < 0.5 ? KitIcons.volumeDown : KitIcons.volumeUp),
            semanticLabel: zh ? '音量' : 'Volume',
            onWheel: onAdjustVolume,
            onTap: () => onOpenPanel(CosmicPanelTab.audio),
          ),
        if (showNetwork)
          CosmicAppletButton(
            colors: c,
            semanticLabel: zh ? '网络' : 'Network',
            onTap: () => onOpenPanel(CosmicPanelTab.network),
            child: WifiGlyph(
              size: CosmicMetrics.iconSize,
              strength: wifi == null ? 0 : wifiSignalArcs(wifi.strength),
              color: wifi == null ? c.textFaint : c.text,
            ),
          ),
        if (showBluetooth)
          CosmicAppletButton(
            colors: c,
            icon: KitIcons.bluetooth,
            active: bluetooth.powered,
            semanticLabel: zh ? '蓝牙' : 'Bluetooth',
            onTap: () => onOpenPanel(CosmicPanelTab.bluetooth),
          ),
        if (showBattery)
          CosmicAppletButton(
            colors: c,
            semanticLabel: zh ? '电池' : 'Battery',
            onTap: () => onOpenPanel(CosmicPanelTab.power),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                BarGlyph(
                  batteryIcon,
                  size: CosmicMetrics.iconSize,
                  color: capacity != null && capacity <= 15 && !charging
                      ? c.danger
                      : c.text,
                ),
                const SizedBox(width: 4),
                Text(
                  capacity == null ? '--' : '$capacity%',
                  style: TextStyle(
                    fontSize: CosmicMetrics.fontCaption + 0.5,
                    fontWeight: FontWeight.w600,
                    color: c.text,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ),
          ),
        if (showNotifications)
          CosmicAppletButton(
            colors: c,
            semanticLabel: zh ? '通知' : 'Notifications',
            onTap: () => cosmicToggleSlot(
              'notificationPanel',
              monitorId: monitorId,
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                BarGlyph(
                  dnd
                      ? KitIcons.bellSlash
                      : (unread > 0 ? KitIcons.bellFill : KitIcons.bell),
                  size: CosmicMetrics.iconSize,
                  color: dnd ? c.textMuted : c.text,
                ),
                if (unread > 0 && !dnd)
                  Positioned(
                    right: -4,
                    top: -3,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 12),
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      height: 12,
                      decoration: BoxDecoration(
                        color: c.accent,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Center(
                        child: Text(
                          unread > 9 ? '9+' : '$unread',
                          style: TextStyle(
                            fontSize: 8,
                            height: 1,
                            fontWeight: FontWeight.w700,
                            color: c.onAccent,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (showPower)
          CosmicAppletButton(
            colors: c,
            icon: locked ? KitIcons.lockFill : KitIcons.power,
            semanticLabel: zh ? '控制面板' : 'Power',
            onTap: () => onOpenPanel(CosmicPanelTab.quick),
          ),
      ],
    );
  }
}
