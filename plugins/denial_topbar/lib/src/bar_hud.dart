import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/panels.dart';
import 'package:denial_flutter_sdk/popups.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/surfaces.dart' show ShellScaleViewport;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_shell_kit/kit_layer.dart'
    show KitCard, kitOpenPanel, kitOutputAt;
import 'package:denial_shell_kit/kit_material.dart';
import 'package:denial_shell_kit/kit_motion.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_icons.dart';
import 'bar_settings.dart';
import 'bar_type.dart';
import 'island/island_engine.dart' show IslandLevelGate;
import 'panels/mac_kit.dart' show macGreen, macOrange;
import 'panels/popovers.dart' show outputDeviceIcon;

const String _barHudKeyName = 'denial_topbar.hud';

/// Kind of fallback macOS Tahoe top-right HUD capsule.
enum BarHudKind { volume, brightness, charging, status }

/// Snapshot rendered inside the non-interactive top-right Tahoe HUD capsule.
@immutable
class BarHudSnapshot {
  const BarHudSnapshot({
    required this.kind,
    required this.title,
    required this.leadingIcon,
    this.subtitle,
    this.level,
    this.trailingIcon,
    this.accent,
    this.muted = false,
  });

  final BarHudKind kind;
  final String title;
  final String? subtitle;
  final double? level;
  final IconData leadingIcon;
  final IconData? trailingIcon;
  final Color? accent;
  final bool muted;
}

/// Shared non-interactive overlay controller for the top-right macOS Tahoe HUD.
///
/// Updates in-place via [ValueNotifier] so rapid volume/brightness key repeats
/// glide smoothly at 120 Hz without recreating the popup layer.
class BarHudHost {
  BarHudHost._();

  static final ValueNotifier<BarHudSnapshot?> snapshot =
      ValueNotifier<BarHudSnapshot?>(null);
  static final ValueNotifier<bool> visible = ValueNotifier<bool>(false);
  static final ValueNotifier<({PanelEdge side, double barHeight, Offset? near})>
  placement = ValueNotifier<({PanelEdge side, double barHeight, Offset? near})>(
    (side: PanelEdge.top, barHeight: 28, near: null),
  );

  static Timer? _holdTimer;
  static Timer? _closeTimer;
  static bool _mounted = false;

  /// Shows or updates the top-right Tahoe HUD capsule for [hold].
  static void show(
    WidgetRef ref,
    BarHudSnapshot next, {
    required PanelEdge side,
    required double barHeight,
    required Duration hold,
    Offset? near,
  }) {
    _holdTimer?.cancel();
    _closeTimer?.cancel();
    snapshot.value = next;
    placement.value = (side: side, barHeight: barHeight, near: near);
    visible.value = true;

    final controller = ref.read(shellPopupControllerProvider.notifier);
    final alreadyOpen = ref
        .read(shellPopupControllerProvider)
        .any((p) => p.keyName == _barHudKeyName);
    if (!_mounted || !alreadyOpen) {
      _mounted = true;
      for (final popup in ref.read(shellPopupControllerProvider)) {
        if (popup.keyName == _barHudKeyName) controller.close(popup.id);
      }
      controller.show(
        keyName: _barHudKeyName,
        debugLabel: 'Topbar HUD',
        dismissPolicy: ShellDismissPolicy.none,
        transitionDuration: Duration.zero,
        barrierColor: Colors.transparent,
        pointerPolicy: ShellPointerPolicy.none,
        keyboardPolicy: ShellKeyboardPolicy.none,
        builder: (context, popup) => KitThemed(
          child: _BarHudLayer(onExited: () => _finishClose(popup.close)),
        ),
      );
    }

    _holdTimer = Timer(hold, () {
      visible.value = false;
      _closeTimer?.cancel();
      _closeTimer = Timer(const Duration(milliseconds: 240), () {
        if (!visible.value) {
          _mounted = false;
          for (final popup in ref.read(shellPopupControllerProvider)) {
            if (popup.keyName == _barHudKeyName) controller.close(popup.id);
          }
        }
      });
    });
  }

  /// Dismisses any active top-right HUD immediately (e.g. when the Dynamic
  /// Island is turned back on or Control Centre opens over it).
  static void dismiss(WidgetRef ref) {
    _holdTimer?.cancel();
    _closeTimer?.cancel();
    visible.value = false;
    _mounted = false;
    final controller = ref.read(shellPopupControllerProvider.notifier);
    for (final popup in ref.read(shellPopupControllerProvider)) {
      if (popup.keyName == _barHudKeyName) controller.close(popup.id);
    }
  }

  static void _finishClose(VoidCallback closePopup) {
    if (visible.value) return;
    _closeTimer?.cancel();
    _mounted = false;
    closePopup();
  }
}

/// Invisible watcher mounted inside the menu bar that routes live system HUDs
/// (volume, brightness, charging, Wi-Fi/Bluetooth connections) to the top-right
/// macOS Tahoe capsule *only* when the Dynamic Island is not active in the bar.
class BarHudWatcher extends ConsumerStatefulWidget {
  const BarHudWatcher({
    required this.services,
    required this.settings,
    required this.monitorId,
    required this.side,
    required this.barHeight,
    required this.enabled,
    super.key,
  });

  final ShellServices services;
  final BarSettings settings;
  final int monitorId;
  final PanelEdge side;
  final double barHeight;
  final bool enabled;

  @override
  ConsumerState<BarHudWatcher> createState() => _BarHudWatcherState();
}

class _BarHudWatcherState extends ConsumerState<BarHudWatcher> {
  final DateTime _born = DateTime.now();
  late final IslandLevelGate _volumeGate = IslandLevelGate(born: _born);
  late final IslandLevelGate _brightnessGate = IslandLevelGate(born: _born);
  bool? _wasPlugged;
  String? _lastWifiSsid;
  Set<String>? _lastBtConnected;
  bool _initialisedStatus = false;

  DateTime get _now => DateTime.now();

  bool get _pastStartup =>
      _now.difference(_born) >= const Duration(seconds: 4);

  Duration get _hudHold => Duration(
    milliseconds: widget.settings.islandHudHoldMs.clamp(1200, 6000),
  );

  Duration get _statusHold => Duration(
    milliseconds: widget.settings.islandStatusHoldMs.clamp(1400, 8000),
  );

  @override
  void didUpdateWidget(BarHudWatcher old) {
    super.didUpdateWidget(old);
    if (widget.settings.showsIsland && !old.settings.showsIsland) {
      BarHudHost.dismiss(ref);
    }
  }

  void _showVolumeHud(double level) {
    final openPanel = kitOpenPanel.value;
    if (!barHudShouldRouteToTopRight(
      islandInBar: widget.settings.showsIsland,
      activityEnabled: widget.settings.activityHud,
      panelCoversHud: openPanel == 'volume' || openPanel == 'controlcenter',
    )) {
      return;
    }
    final activeDevice = ref.read(audioDevicesProvider).activeDevice;
    final headphones =
        activeDevice != null &&
        outputDeviceIcon(activeDevice) == BarIcons.headphones;
    final muted = level <= 0.001;
    final pct = (level.clamp(0.0, 1.0) * 100).round();
    final title =
        (activeDevice != null && activeDevice.name.trim().isNotEmpty)
        ? activeDevice.name.trim()
        : (headphones ? 'Headphones' : 'Sound');
    final displayTitle = (title == 'Sound' || title == 'Headphones')
        ? _trSafe(title)
        : title;
    BarHudHost.show(
      ref,
      BarHudSnapshot(
        kind: BarHudKind.volume,
        title: displayTitle,
        subtitle: muted ? _trSafe('Muted') : '$pct%',
        level: level.clamp(0.0, 1.0),
        leadingIcon: headphones
            ? BarIcons.headphones
            : (muted ? BarIcons.speakerSlashFill : BarIcons.volumeDown),
        trailingIcon: BarIcons.volumeUp,
        muted: muted,
      ),
      side: widget.side,
      barHeight: widget.barHeight,
      hold: _hudHold,
    );
  }

  void _showBrightnessHud(double level) {
    final openPanel = kitOpenPanel.value;
    if (!barHudShouldRouteToTopRight(
      islandInBar: widget.settings.showsIsland,
      activityEnabled: widget.settings.activityHud,
      panelCoversHud: openPanel == 'controlcenter',
    )) {
      return;
    }
    final pct = (level.clamp(0.0, 1.0) * 100).round();
    BarHudHost.show(
      ref,
      BarHudSnapshot(
        kind: BarHudKind.brightness,
        title: _trSafe('Display'),
        subtitle: '$pct%',
        level: level.clamp(0.0, 1.0),
        leadingIcon: BarIcons.sunMax,
        trailingIcon: BarIcons.sunMaxFill,
      ),
      side: widget.side,
      barHeight: widget.barHeight,
      hold: _hudHold,
    );
  }

  void _showChargingHud(int? capacity, bool plugged) {
    if (!barHudShouldRouteToTopRight(
      islandInBar: widget.settings.showsIsland,
      activityEnabled: widget.settings.activityCharging,
    )) {
      return;
    }
    final pct = capacity?.clamp(0, 100);
    BarHudHost.show(
      ref,
      BarHudSnapshot(
        kind: BarHudKind.charging,
        title: _trSafe(plugged ? 'Charging' : 'On Battery'),
        subtitle: pct == null ? null : '$pct%',
        level: pct == null ? null : pct / 100.0,
        leadingIcon: plugged ? BarIcons.boltFill : BarIcons.battery75,
        accent: plugged ? macGreen : macOrange,
      ),
      side: widget.side,
      barHeight: widget.barHeight,
      hold: _statusHold,
    );
  }

  void _showStatusHud({
    required String title,
    required String subtitle,
    required IconData icon,
    Color? accent,
  }) {
    if (!barHudShouldRouteToTopRight(
      islandInBar: widget.settings.showsIsland,
      activityEnabled: widget.settings.activityStatus,
    )) {
      return;
    }
    BarHudHost.show(
      ref,
      BarHudSnapshot(
        kind: BarHudKind.status,
        title: title,
        subtitle: subtitle,
        leadingIcon: icon,
        accent: accent,
      ),
      side: widget.side,
      barHeight: widget.barHeight,
      hold: _statusHold,
    );
  }

  String _trSafe(String key) =>
      mounted ? _trLookup(context, key) : key;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return const SizedBox.shrink();

    // Keep level gates fed even while the Island is enabled so toggling the
    // Island off later never triggers a phantom startup HUD.
    ref.listen<bool>(widget.services.volumeAvailable, (_, next) {
      if (!next) _volumeGate.feed(null, _now);
    });
    ref.listen<double>(widget.services.volume, (previous, next) {
      if (!ref.read(widget.services.volumeAvailable)) {
        _volumeGate.feed(null, _now);
        return;
      }
      final changed = _volumeGate.feed(next, _now, from: previous);
      if (changed) _showVolumeHud(next);
    });
    ref.listen<({double? level, bool loading})>(
      displayBrightnessProvider.select(
        (state) => (
          level: state.levels[widget.monitorId],
          loading: state.loading.contains(widget.monitorId),
        ),
      ),
      (previous, next) {
        final changed = _brightnessGate.feed(
          next.level,
          _now,
          from: previous == null || previous.loading ? null : previous.level,
          loading: next.loading,
        );
        final level = next.level;
        if (changed && level != null) _showBrightnessHud(level);
      },
    );

    // Charging edge transition.
    ref.listen<({bool plugged, int? capacity})>(
      widget.services.battery.select((b) {
        final onBattery = ref.read(upowerProvider).snapshot?.onBattery;
        return (
          plugged: b.charging || onBattery == false,
          capacity: b.capacity,
        );
      }),
      (_, next) {
        final prev = _wasPlugged;
        _wasPlugged = next.plugged;
        if (prev != null && prev != next.plugged && _pastStartup) {
          _showChargingHud(next.capacity, next.plugged);
        }
      },
    );

    // Wi-Fi connect/disconnect transition.
    ref.listen<String?>(
      widget.services.connectedWifi.select((w) => w?.ssid),
      (_, nextSsid) {
        final prev = _lastWifiSsid;
        _lastWifiSsid = nextSsid;
        if (!_initialisedStatus) return;
        if (!_pastStartup || prev == nextSsid) return;
        if (nextSsid != null && nextSsid.isNotEmpty) {
          _showStatusHud(
            title: 'Wi-Fi',
            subtitle: nextSsid,
            icon: BarIcons.wifi,
          );
        }
      },
    );

    // Bluetooth device connect transition.
    ref.listen<List<String>>(
      bluetoothProvider.select(
        (bt) => <String>[
          for (final d in bt.devices)
            if (d.connected) d.name,
        ],
      ),
      (_, nextNames) {
        final nextSet = nextNames.toSet();
        final prev = _lastBtConnected;
        _lastBtConnected = nextSet;
        if (!_initialisedStatus) {
          _initialisedStatus = true;
          return;
        }
        if (!_pastStartup || prev == null) return;
        final added = nextSet.difference(prev);
        if (added.isNotEmpty) {
          _showStatusHud(
            title: _trSafe('Bluetooth'),
            subtitle: added.first,
            icon: BarIcons.bluetooth,
          );
        }
      },
    );

    return const SizedBox.shrink();
  }
}

String _trLookup(BuildContext context, String key) {
  final isZh = Localizations.localeOf(context).languageCode == 'zh';
  if (!isZh) return key;
  return switch (key) {
    'Sound' => '声音',
    'Headphones' => '耳机',
    'Muted' => '静音',
    'Display' => '显示器',
    'Charging' => '正在充电',
    'On Battery' => '使用电池',
    'Bluetooth' => '蓝牙',
    _ => key,
  };
}

class _BarHudLayer extends ConsumerStatefulWidget {
  const _BarHudLayer({required this.onExited});

  final VoidCallback onExited;

  @override
  ConsumerState<_BarHudLayer> createState() => _BarHudLayerState();
}

class _BarHudLayerState extends ConsumerState<_BarHudLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    reverseDuration: const Duration(milliseconds: 180),
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );

  @override
  void initState() {
    super.initState();
    BarHudHost.visible.addListener(_syncVisibility);
    _controller.addStatusListener(_onStatus);
    if (BarHudHost.visible.value) _controller.forward();
  }

  @override
  void dispose() {
    BarHudHost.visible.removeListener(_syncVisibility);
    _controller
      ..removeStatusListener(_onStatus)
      ..dispose();
    super.dispose();
  }

  void _syncVisibility() {
    if (!mounted) return;
    if (BarHudHost.visible.value) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && !BarHudHost.visible.value) {
      widget.onExited();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<
      ({PanelEdge side, double barHeight, Offset? near})
    >(
      valueListenable: BarHudHost.placement,
      builder: (context, place, _) {
        final (:rect, :scale) = kitOutputAt(
          ref.watch(displayLayoutProvider),
          place.near,
          Offset.zero & MediaQuery.sizeOf(context),
        );
        return ValueListenableBuilder<double?>(
          valueListenable: kitShellScale,
          builder: (context, override, _) {
            final effectiveScale = resolveKitScale(scale, override);
            final body = ValueListenableBuilder<BarHudSnapshot?>(
              valueListenable: BarHudHost.snapshot,
              builder: (context, snap, _) {
                if (snap == null) return const SizedBox.shrink();
                return _placeHud(place.side, place.barHeight, snap);
              },
            );
            final scaled = KitScaleScope(
              effectiveScale: effectiveScale,
              child: body,
            );
            return IgnorePointer(
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  Positioned.fromRect(
                    rect: rect,
                    child: (effectiveScale - 1.0).abs() <= 1e-4
                        ? MediaQuery(
                            data: MediaQuery.of(context).copyWith(
                              size: rect.size,
                            ),
                            child: scaled,
                          )
                        : ShellScaleViewport(
                            scale: effectiveScale,
                            child: scaled,
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _placeHud(PanelEdge side, double barHeight, BarHudSnapshot snap) {
    final slideBegin = switch (side) {
      PanelEdge.bottom => const Offset(0, 0.22),
      PanelEdge.left => const Offset(-0.18, 0),
      PanelEdge.right => const Offset(0.18, 0),
      _ => const Offset(0, -0.22),
    };
    final align = switch (side) {
      PanelEdge.bottom => Alignment.bottomRight,
      PanelEdge.left => Alignment.topLeft,
      PanelEdge.right => Alignment.topRight,
      _ => Alignment.topRight,
    };
    // Guard 7: never wrap BackdropFilter/KitCard in Opacity/FadeTransition.
    final animated = SlideTransition(
      position: Tween<Offset>(begin: slideBegin, end: Offset.zero).animate(
        _curve,
      ),
      child: ScaleTransition(
        alignment: align,
        scale: Tween<double>(begin: 0.92, end: 1.0).animate(_curve),
        child: _BarHudCard(snapshot: snap),
      ),
    );
    final gap = barHeight + 8.0;
    return Stack(
      children: <Widget>[
        switch (side) {
          PanelEdge.bottom => Positioned(
            right: 12,
            bottom: gap,
            child: animated,
          ),
          PanelEdge.left => Positioned(
            left: gap,
            top: 12,
            child: animated,
          ),
          PanelEdge.right => Positioned(
            right: gap,
            top: 12,
            child: animated,
          ),
          _ => Positioned(
            right: 12,
            top: gap,
            child: animated,
          ),
        },
      ],
    );
  }
}

class _BarHudCard extends StatelessWidget {
  const _BarHudCard({required this.snapshot});

  final BarHudSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    final dim = theme.colors.textSecondary;
    final isLevel =
        snapshot.kind == BarHudKind.volume ||
        snapshot.kind == BarHudKind.brightness;

    if (isLevel) {
      final level = (snapshot.level ?? 0.0).clamp(0.0, 1.0);
      final fillColor = style.flat
          ? style.accent(theme)
          : (dark ? const Color(0xffffffff) : const Color(0xffffffff));
      final grooveColor = ink.withValues(alpha: dark ? 0.20 : 0.16);
      return SizedBox(
        width: 264,
        child: KitCard(
          radius: 22,
          tier: KitTier.popover,
          elevation: 0.9,
          minOpacity: dark ? 0.52 : 0.62,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        snapshot.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BarType.title.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: ink,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                    if (snapshot.subtitle != null) ...<Widget>[
                      const SizedBox(width: 8),
                      Text(
                        snapshot.subtitle!,
                        maxLines: 1,
                        style: BarType.caption.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: dim,
                          decoration: TextDecoration.none,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 11),
                Row(
                  children: <Widget>[
                    SizedBox(
                      width: 18,
                      child: Center(
                        child: BarGlyph(
                          snapshot.leadingIcon,
                          size: 14,
                          color: ink.withValues(
                            alpha: snapshot.muted ? 0.65 : 0.88,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 6,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final maxW = constraints.maxWidth;
                            final fillW = level <= 0.001
                                ? 0.0
                                : math.max(6.0, maxW * level);
                            return ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: Stack(
                                children: <Widget>[
                                  Positioned.fill(
                                    child: ColoredBox(color: grooveColor),
                                  ),
                                  AnimatedContainer(
                                    duration: KitMotion.duration(
                                      context,
                                      const Duration(milliseconds: 90),
                                    ),
                                    curve: Curves.easeOutCubic,
                                    width: fillW,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: fillColor,
                                      borderRadius: BorderRadius.circular(3),
                                      boxShadow: !style.flat && !dark
                                          ? const <BoxShadow>[
                                              BoxShadow(
                                                color: Color(0x22000000),
                                                blurRadius: 3,
                                                offset: Offset(0, 0.5),
                                              ),
                                            ]
                                          : null,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    if (snapshot.trailingIcon != null) ...<Widget>[
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 18,
                        child: Center(
                          child: BarGlyph(
                            snapshot.trailingIcon!,
                            size: 15,
                            color: ink.withValues(alpha: 0.90),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Compact banner capsule for charging / connectivity events when Island is off.
    final badgeAccent = snapshot.accent ?? style.accent(theme);
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 204, maxWidth: 280),
      child: KitCard(
        radius: 22,
        tier: KitTier.popover,
        elevation: 0.9,
        minOpacity: dark ? 0.52 : 0.62,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: badgeAccent.withValues(alpha: dark ? 0.24 : 0.16),
                  borderRadius: style.disc(28),
                ),
                child: BarGlyph(
                  snapshot.leadingIcon,
                  size: 14,
                  color: badgeAccent,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      snapshot.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.title.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: ink,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    if (snapshot.subtitle != null)
                      Text(
                        snapshot.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BarType.caption.copyWith(
                          fontSize: 11.5,
                          color: dim,
                          decoration: TextDecoration.none,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
