import 'dart:async';

import 'package:denial_design/kit_icons.dart' show BarGlyph, BarIcons, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_style.dart' show KitThemed;
import 'package:denial_flutter_sdk/input.dart'
    show ShellKeyboardPolicy, ShellPointerPolicy;
import 'package:denial_flutter_sdk/models.dart' show DesktopNotification;
import 'package:denial_flutter_sdk/popups.dart'
    show ShellDismissPolicy, shellPopupControllerProvider;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show
        audioDevicesProvider,
        desktopNotificationsProvider,
        desktopPowerModesProvider,
        displayBrightnessProvider,
        displayLayoutProvider,
        displaySoftwareDimmingProvider,
        microphonesProvider;
import 'package:denial_flutter_sdk/surfaces.dart' show ShellSurfaceEnvironment;
import 'package:denial_flutter_sdk/system_services.dart' show PowerProfile;
import 'package:denial_module_engine/island_engine.dart' show IslandLevelGate;
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellActionEnvelope, shellActions;
import 'package:denial_services/caffeine.dart' show caffeineProvider;
import 'package:denial_services/night_light.dart' show NightLight;
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_services/shell_pack_helpers.dart'
    show audioLevelStateProvider;
import 'dux_theme.dart';

enum _DuxOsdKind { volume, brightness, status }

class _DuxOsdPayload {
  const _DuxOsdPayload({
    required this.kind,
    required this.icon,
    required this.label,
    this.value,
    this.muted = false,
  });

  final _DuxOsdKind kind;
  final IconData icon;
  final String label;
  final double? value;
  final bool muted;
}

/// Interactive floating capsule OSD (`atomId: 'osd.capsule'`, alias `'dux.osd'`)
/// plus desktop top-right notification toast banner queue (`Notifications/Popup`).
///
/// Uses `ShellPointerPolicy.childBounds` so background clicks pass directly to
/// desktop windows while hovering, dragging, scrolling, or clicking the OSD
/// capsule or notification banners works natively.
class DuxOsdHost extends ConsumerStatefulWidget {
  const DuxOsdHost({
    required this.services,
    required this.environment,
    super.key,
  });

  final ShellServices services;
  final ShellSurfaceEnvironment environment;

  @override
  ConsumerState<DuxOsdHost> createState() => _DuxOsdHostState();
}

class _DuxOsdHostState extends ConsumerState<DuxOsdHost> {
  static const String _osdPopupKey = 'dux.osd.capsule';
  static const String _toastPopupKey = 'dux.notifications.toasts';

  static final ValueNotifier<_DuxOsdPayload?> _payload =
      ValueNotifier<_DuxOsdPayload?>(null);
  static final ValueNotifier<bool> _osdExpanded = ValueNotifier<bool>(false);
  static Timer? _osdHideTimer;
  static bool _osdHovered = false;

  static final ValueNotifier<List<DesktopNotification>> _toasts =
      ValueNotifier<List<DesktopNotification>>(const <DesktopNotification>[]);
  static final Set<int> _seenNotificationIds = <int>{};
  static final Map<int, Timer> _toastTimers = <int, Timer>{};
  static final Set<int> _hoveredToastIds = <int>{};

  late final IslandLevelGate _brightnessGate = IslandLevelGate(
    born: DateTime.now(),
  );
  double? _lastVol;
  double? _lastMicLevel;
  bool? _lastMuted;
  bool? _lastDnd;
  bool? _lastCaffeine;
  bool? _lastMicMuted;
  String? _lastPowerProfile;
  String? _lastMediaTitle;

  @override
  void initState() {
    super.initState();
    final monitorId = widget.environment.output.monitorId;
    _lastVol = ref.read(widget.services.volume);
    _lastMuted = ref.read(audioLevelStateProvider).value?.muted ?? false;
    final initialBrightness =
        ref.read(displayBrightnessProvider).levels[monitorId] ??
        ref.read(displaySoftwareDimmingProvider).levels[monitorId];
    _brightnessGate.feed(initialBrightness, DateTime.now());
    _lastDnd = ref.read(desktopNotificationsProvider).doNotDisturb;
    _lastCaffeine = ref.read(caffeineProvider).active;
    _lastMicMuted = ref.read(microphonesProvider)?.muted ?? false;
    _lastMicLevel = ref.read(microphonesProvider)?.level;
    _lastPowerProfile = ref.read(desktopPowerModesProvider).systemProfile;
    _lastMediaTitle = ref.read(widget.services.media).value?.title;
    for (final rec in ref.read(desktopNotificationsProvider).history) {
      _seenNotificationIds.add(rec.notification.id);
    }
  }

  @override
  void dispose() {
    _osdHideTimer?.cancel();
    _osdHideTimer = null;
    _osdExpanded.value = false;
    _payload.value = null;
    for (final timer in _toastTimers.values) {
      timer.cancel();
    }
    _toastTimers.clear();
    _hoveredToastIds.clear();
    _toasts.value = const <DesktopNotification>[];
    super.dispose();
  }

  void _scheduleOsdHide() {
    _osdHideTimer?.cancel();
    if (_osdHovered || _osdExpanded.value) return;
    _osdHideTimer = Timer(const Duration(milliseconds: 2600), _closeOsd);
  }

  void _closeOsd() {
    _osdHideTimer?.cancel();
    _osdExpanded.value = false;
    _payload.value = null;
    if (!mounted) return;
    for (final p in ref.read(shellPopupControllerProvider)) {
      if (p.keyName == _osdPopupKey) {
        ref.read(shellPopupControllerProvider.notifier).close(p.id);
      }
    }
  }

  void _showOsd(_DuxOsdPayload next) {
    _payload.value = next;
    final controller = ref.read(shellPopupControllerProvider.notifier);
    final open = ref
        .read(shellPopupControllerProvider)
        .any((p) => p.keyName == _osdPopupKey);
    if (!open) {
      controller.show(
        keyName: _osdPopupKey,
        debugLabel: 'Interactive Capsule OSD',
        dismissPolicy: ShellDismissPolicy.none,
        transitionDuration: Duration.zero,
        barrierColor: const Color(0x00000000),
        pointerPolicy: ShellPointerPolicy.childBounds,
        keyboardPolicy: ShellKeyboardPolicy.none,
        builder: (context, popup) => KitThemed(
          child: ValueListenableBuilder<_DuxOsdPayload?>(
            valueListenable: _payload,
            builder: (ctx, data, _) {
              if (data == null) return const SizedBox.shrink();
              return _InteractiveOsdCapsule(
                payload: data,
                services: widget.services,
                output: widget.environment.output,
                expandedListenable: _osdExpanded,
                onHoverChanged: (hover) {
                  _osdHovered = hover;
                  if (hover) {
                    _osdHideTimer?.cancel();
                  } else {
                    _scheduleOsdHide();
                  }
                },
                onToggleExpanded: () {
                  _osdExpanded.value = !_osdExpanded.value;
                  if (_osdExpanded.value) {
                    _osdHideTimer?.cancel();
                  } else {
                    _scheduleOsdHide();
                  }
                },
                onInteraction: _scheduleOsdHide,
              );
            },
          ),
        ),
      );
    }
    _scheduleOsdHide();
  }

  // ── Live Desktop Notification Banner Toast Queue ──────────────────────────

  void _enqueueToast(DesktopNotification note) {
    final next = <DesktopNotification>[
      note,
      ..._toasts.value.where((n) => n.id != note.id),
    ].take(3).toList(growable: false);
    _toasts.value = next;
    _armToastTimer(note.id);

    final controller = ref.read(shellPopupControllerProvider.notifier);
    final open = ref
        .read(shellPopupControllerProvider)
        .any((p) => p.keyName == _toastPopupKey);
    if (!open) {
      controller.show(
        keyName: _toastPopupKey,
        debugLabel: 'Dux Notification Banners',
        dismissPolicy: ShellDismissPolicy.none,
        transitionDuration: Duration.zero,
        barrierColor: const Color(0x00000000),
        pointerPolicy: ShellPointerPolicy.childBounds,
        keyboardPolicy: ShellKeyboardPolicy.none,
        builder: (context, popup) => KitThemed(
          child: ValueListenableBuilder<List<DesktopNotification>>(
            valueListenable: _toasts,
            builder: (ctx, items, _) {
              if (items.isEmpty) return const SizedBox.shrink();
              return _DuxNotificationBannerStack(
                items: items,
                onDismiss: _dismissToast,
                onHoverChanged: (id, hovering) {
                  if (hovering) {
                    _hoveredToastIds.add(id);
                    _toastTimers[id]?.cancel();
                  } else {
                    _hoveredToastIds.remove(id);
                    _armToastTimer(id);
                  }
                },
                onAction: (id, actionKey) {
                  ref
                      .read(desktopNotificationsProvider.notifier)
                      .invokeAction(id, actionKey);
                  _dismissToast(id);
                },
                onTapBody: (id) {
                  ref
                      .read(desktopNotificationsProvider.notifier)
                      .invokeDefaultAction(id);
                  _dismissToast(id);
                },
              );
            },
          ),
        ),
      );
    }
  }

  void _armToastTimer(int id) {
    _toastTimers[id]?.cancel();
    if (_hoveredToastIds.contains(id)) return;
    _toastTimers[id] = Timer(const Duration(seconds: 5), () {
      _dismissToast(id);
    });
  }

  void _dismissToast(int id) {
    _toastTimers.remove(id)?.cancel();
    _hoveredToastIds.remove(id);
    final remaining = _toasts.value.where((n) => n.id != id).toList(growable: false);
    _toasts.value = remaining;
    if (remaining.isEmpty && mounted) {
      for (final p in ref.read(shellPopupControllerProvider)) {
        if (p.keyName == _toastPopupKey) {
          ref.read(shellPopupControllerProvider.notifier).close(p.id);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final monitorId = widget.environment.output.monitorId;

    ref.listen<double>(widget.services.volume, (prev, next) {
      if (_lastVol != null && (next - _lastVol!).abs() > 0.004) {
        final muted =
            (ref.read(audioLevelStateProvider).value?.muted ?? false) ||
            next <= 0.001;
        _showOsd(
          _DuxOsdPayload(
            kind: _DuxOsdKind.volume,
            icon: muted
                ? BarIcons.speakerSlashFill
                : (next < 0.34 ? BarIcons.volumeDown : BarIcons.volumeUp),
            label: 'Volume',
            value: next.clamp(0.0, 1.0),
            muted: muted,
          ),
        );
      }
      _lastVol = next;
    });

    ref.listen<bool?>(
      audioLevelStateProvider.select((s) => s.value?.muted),
      (prev, next) {
        if (next != null && _lastMuted != null && next != _lastMuted) {
          final vol = ref.read(widget.services.volume);
          _showOsd(
            _DuxOsdPayload(
              kind: _DuxOsdKind.volume,
              icon: next ? BarIcons.speakerSlashFill : BarIcons.volumeUp,
              label: next ? 'Muted' : 'Volume',
              value: vol.clamp(0.0, 1.0),
              muted: next,
            ),
          );
        }
        if (next != null) _lastMuted = next;
      },
    );

    ref.listen<int>(
      widget.services.workspace(monitorId).select((w) => w.active),
      (prev, next) {
        if (prev != null && prev != next) {
          _brightnessGate.suppress(
            DateTime.now(),
            const Duration(milliseconds: 2200),
          );
        }
      },
    );

    ref.listen<({double? level, bool loading})>(
      displayBrightnessProvider.select(
        (s) => (
          level: s.levels[monitorId],
          loading: s.loading.contains(monitorId),
        ),
      ),
      (prev, next) {
        final changed = _brightnessGate.feed(
          next.level,
          DateTime.now(),
          from: prev == null || prev.loading ? null : prev.level,
          loading: next.loading,
        );
        if (changed && next.level != null) {
          _showOsd(
            _DuxOsdPayload(
              kind: _DuxOsdKind.brightness,
              icon: KitIcons.sunMaxFill,
              label: 'Brightness',
              value: next.level!.clamp(0.0, 1.0),
            ),
          );
        }
      },
    );

    ref.listen<double?>(
      displaySoftwareDimmingProvider.select((s) => s.levels[monitorId]),
      (prev, next) {
        if (ref.read(displayBrightnessProvider).levels[monitorId] != null) {
          return;
        }
        final changed = _brightnessGate.feed(
          next,
          DateTime.now(),
          from: prev,
        );
        if (changed && next != null) {
          _showOsd(
            _DuxOsdPayload(
              kind: _DuxOsdKind.brightness,
              icon: KitIcons.sunMaxFill,
              label: 'Brightness',
              value: next.clamp(0.0, 1.0),
            ),
          );
        }
      },
    );

    ref.listen<bool>(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
      (prev, next) {
        if (_lastDnd != null && next != _lastDnd) {
          _showOsd(
            _DuxOsdPayload(
              kind: _DuxOsdKind.status,
              icon: next ? BarIcons.bellSlash : BarIcons.bell,
              label: next ? 'Do Not Disturb On' : 'Do Not Disturb Off',
            ),
          );
        }
        _lastDnd = next;
      },
    );

    ref.listen<bool>(
      caffeineProvider.select((s) => s.active),
      (prev, next) {
        if (_lastCaffeine != null && next != _lastCaffeine) {
          _showOsd(
            _DuxOsdPayload(
              kind: _DuxOsdKind.status,
              icon: BarIcons.boltFill,
              label: next ? 'Keep Awake On' : 'Keep Awake Off',
            ),
          );
        }
        _lastCaffeine = next;
      },
    );

    ref.listen<bool?>(
      microphonesProvider.select((s) => s?.muted),
      (prev, next) {
        if (next != null && _lastMicMuted != null && next != _lastMicMuted) {
          _showOsd(
            _DuxOsdPayload(
              kind: _DuxOsdKind.status,
              icon: next ? BarIcons.speakerSlashFill : KitIcons.speaker1Fill,
              label: next ? 'Mic Muted' : 'Mic Active',
            ),
          );
        }
        if (next != null) _lastMicMuted = next;
      },
    );

    ref.listen<double?>(
      microphonesProvider.select((s) => s?.level),
      (prev, next) {
        if (next != null &&
            _lastMicLevel != null &&
            (next - _lastMicLevel!).abs() > 0.015) {
          final muted = ref.read(microphonesProvider)?.muted ?? false;
          _showOsd(
            _DuxOsdPayload(
              kind: _DuxOsdKind.status,
              icon: muted ? BarIcons.speakerSlashFill : KitIcons.speaker1Fill,
              label: 'Mic ${(next.clamp(0.0, 1.0) * 100).round()}%',
              muted: muted,
            ),
          );
        }
        if (next != null) _lastMicLevel = next;
      },
    );

    ref.listen<String?>(
      desktopPowerModesProvider.select((s) => s.systemProfile),
      (prev, next) {
        if (next != null &&
            _lastPowerProfile != null &&
            next != _lastPowerProfile) {
          final label = switch (next) {
            PowerProfile.powerSave => 'Power Saver',
            PowerProfile.performance => 'Performance',
            _ => 'Balanced',
          };
          _showOsd(
            _DuxOsdPayload(
              kind: _DuxOsdKind.status,
              icon: BarIcons.boltFill,
              label: label,
            ),
          );
        }
        if (next != null) _lastPowerProfile = next;
      },
    );

    ref.listen<String?>(
      widget.services.media.select((s) => s.value?.title),
      (prev, next) {
        final title = next?.trim() ?? '';
        if (title.isNotEmpty &&
            _lastMediaTitle != null &&
            _lastMediaTitle!.isNotEmpty &&
            title != _lastMediaTitle) {
          _showOsd(
            _DuxOsdPayload(
              kind: _DuxOsdKind.status,
              icon: BarIcons.playFill,
              label: title.length > 28 ? '${title.substring(0, 28)}...' : title,
            ),
          );
        }
        if (title.isNotEmpty) _lastMediaTitle = title;
      },
    );

    // Watch incoming desktop notifications for top-right banner queue
    ref.listen(desktopNotificationsProvider, (prev, next) {
      if (next.doNotDisturb) {
        for (final rec in next.history) {
          _seenNotificationIds.add(rec.notification.id);
        }
        return;
      }
      for (final rec in next.history) {
        final note = rec.notification;
        if (_seenNotificationIds.add(note.id)) {
          _enqueueToast(note);
        }
      }
    });

    return const SizedBox.shrink();
  }
}

class _InteractiveOsdCapsule extends ConsumerStatefulWidget {
  const _InteractiveOsdCapsule({
    required this.payload,
    required this.services,
    required this.output,
    required this.expandedListenable,
    required this.onHoverChanged,
    required this.onToggleExpanded,
    required this.onInteraction,
  });

  final _DuxOsdPayload payload;
  final ShellServices services;
  final dynamic output;
  final ValueNotifier<bool> expandedListenable;
  final ValueChanged<bool> onHoverChanged;
  final VoidCallback onToggleExpanded;
  final VoidCallback onInteraction;

  @override
  ConsumerState<_InteractiveOsdCapsule> createState() =>
      _InteractiveOsdCapsuleState();
}

class _InteractiveOsdCapsuleState extends ConsumerState<_InteractiveOsdCapsule> {
  void _applyLevel(double next) {
    final clamped = next.clamp(0.0, 1.0);
    if (widget.payload.kind == _DuxOsdKind.volume) {
      widget.services.commitVolume(clamped);
    } else if (widget.payload.kind == _DuxOsdKind.brightness) {
      ref.read(displayBrightnessProvider.notifier).commitLevel(
        widget.output,
        clamped,
      );
    }
    widget.onInteraction();
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final v = widget.payload.value;
    final canExpand = widget.payload.kind == _DuxOsdKind.volume ||
        widget.payload.kind == _DuxOsdKind.brightness;

    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.only(top: 52),
        child: MouseRegion(
          onEnter: (_) => widget.onHoverChanged(true),
          onExit: (_) => widget.onHoverChanged(false),
          child: Listener(
            onPointerSignal: (signal) {
              if (v != null &&
                  signal is PointerScrollEvent &&
                  signal.scrollDelta.dy != 0) {
                _applyLevel(v + (signal.scrollDelta.dy < 0 ? 0.05 : -0.05));
              }
            },
            child: ValueListenableBuilder<bool>(
              valueListenable: widget.expandedListenable,
              builder: (context, expanded, _) {
                final devices =
                    expanded && widget.payload.kind == _DuxOsdKind.volume
                    ? ref
                          .watch(audioDevicesProvider)
                          .devices
                          .where((d) => d.available || d.active)
                          .toList()
                    : const [];
                final outputs =
                    expanded && widget.payload.kind == _DuxOsdKind.brightness
                    ? (ref.watch(displayLayoutProvider)?.outputs ?? const [])
                    : const [];

                return _AnimatedOsdEntrance(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      DuxPopoutSurface(
                        height: 48,
                        width: v != null ? 286 : null,
                        radius: 24,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            GestureDetector(
                              onTap: widget.payload.kind == _DuxOsdKind.volume
                                  ? () {
                                      unawaited(
                                        shellActions.dispatch(
                                          const ShellActionEnvelope(
                                            id: 'audio.toggle_mute',
                                          ),
                                        ),
                                      );
                                      widget.onInteraction();
                                    }
                                  : null,
                              child: AnimatedScale(
                                scale: (v != null && (v <= 0.005 || v >= 0.995))
                                    ? 1.07
                                    : 1.0,
                                duration: const Duration(milliseconds: 140),
                                curve: DuxBarMetrics.fastSpatialCurve,
                                child: Container(
                                  width: 30,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: widget.payload.muted ? c.danger : c.primary,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Center(
                                    child: BarGlyph(
                                      widget.payload.icon,
                                      size: 15,
                                      color: c.onPrimary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            if (v != null) ...<Widget>[
                              Expanded(
                                child: LayoutBuilder(
                                  builder: (ctx, box) => GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTapDown: (d) => _applyLevel(
                                      d.localPosition.dx / box.maxWidth,
                                    ),
                                    onHorizontalDragUpdate: (d) => _applyLevel(
                                      d.localPosition.dx / box.maxWidth,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                      child: Container(
                                        height: 8,
                                        decoration: BoxDecoration(
                                          color: c.text.withValues(alpha: 0.14),
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        child: TweenAnimationBuilder<double>(
                                          tween: Tween<double>(
                                            end: widget.payload.muted ? 0.0 : v,
                                          ),
                                          duration: const Duration(
                                            milliseconds: 180,
                                          ),
                                          curve: Curves.easeOutCubic,
                                          builder: (_, animV, _) =>
                                              FractionallySizedBox(
                                                alignment: Alignment.centerLeft,
                                                widthFactor: animV.clamp(
                                                  0.0,
                                                  1.0,
                                                ),
                                                child: Container(
                                                  color: widget.payload.muted
                                                      ? c.danger
                                                      : c.primary,
                                                ),
                                              ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 34,
                                child: Text(
                                  '${(v * 100).round()}%',
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: c.text,
                                    fontFeatures: const <FontFeature>[
                                      FontFeature.tabularFigures(),
                                    ],
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                              ),
                              if (canExpand) ...<Widget>[
                                const SizedBox(width: 6),
                                GestureDetector(
                                  onTap: widget.onToggleExpanded,
                                  child: Container(
                                    width: 24,
                                    height: 24,
                                    decoration: BoxDecoration(
                                      color: c.text.withValues(alpha: 0.08),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Center(
                                      child: BarGlyph(
                                        expanded
                                            ? KitIcons.chevronUp
                                            : KitIcons.chevronDown,
                                        size: 10,
                                        color: c.text,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ] else
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Text(
                                  widget.payload.label,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: c.text,
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 220),
                        curve: DuxBarMetrics.defaultSpatialCurve,
                        alignment: Alignment.topCenter,
                        child: expanded && canExpand
                            ? Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: _buildDetailSheet(
                                  c,
                                  zh,
                                  devices,
                                  outputs,
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailSheet(
    DuxThemeColors c,
    bool zh,
    List<dynamic> devices,
    List<dynamic> outputs,
  ) {
    return DuxPopoutSurface(
      width: 286,
      radius: 18,
      padding: const EdgeInsets.all(10),
      child: widget.payload.kind == _DuxOsdKind.brightness
          ? _buildBrightnessDetailSheet(c, zh, outputs)
          : _buildAudioDetailSheet(c, zh, devices),
    );
  }

  Widget _buildBrightnessDetailSheet(
    DuxThemeColors c,
    bool zh,
    List<dynamic> outputs,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          zh ? '显示与护眼色温' : 'Displays & Night Light',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: c.textMuted,
            decoration: TextDecoration.none,
          ),
        ),
        const SizedBox(height: 6),
        for (final out in outputs)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: <Widget>[
                BarGlyph(KitIcons.sunMaxFill, size: 12, color: c.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    out.name as String,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: c.text,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
                Text(
                  '${(((ref.watch(displayBrightnessProvider).levels[out.monitorId] ?? ref.watch(displaySoftwareDimmingProvider).levels[out.monitorId] ?? 0.5) * 100).round())}%',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: c.textMuted,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 4),
        ValueListenableBuilder<bool>(
          valueListenable: NightLight.enabled,
          builder: (ctx, nlOn, _) => Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              GestureDetector(
                onTap: () {
                  unawaited(NightLight.toggle());
                  widget.onInteraction();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: nlOn ? c.primary : c.popoutCardBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    nlOn
                        ? (zh ? '夜览已开' : 'Night On')
                        : (zh ? '开启夜览' : 'Night Off'),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: nlOn ? c.onPrimary : c.text,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
              for (final k in <double>[3200, 4000, 4800])
                GestureDetector(
                  onTap: () {
                    unawaited(
                      NightLight.setConfig(nextKelvin: k, isEnabled: true),
                    );
                    widget.onInteraction();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: c.popoutCardBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${k.round()}K',
                      style: TextStyle(
                        fontSize: 11,
                        color: c.text,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAudioDetailSheet(
    DuxThemeColors c,
    bool zh,
    List<dynamic> devices,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          zh ? '音频输出设备' : 'Output Devices',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: c.textMuted,
            decoration: TextDecoration.none,
          ),
        ),
        const SizedBox(height: 6),
        if (devices.isEmpty)
          Text(
            zh ? '未检测到输出设备' : 'No output devices',
            style: TextStyle(
              fontSize: 12,
              color: c.textMuted,
              decoration: TextDecoration.none,
            ),
          )
        else
          for (final dev in devices)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: GestureDetector(
                onTap: (dev.active as bool)
                    ? null
                    : () => ref
                          .read(audioDevicesProvider.notifier)
                          .select(dev.name as String),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: (dev.active as bool) ? c.primary : c.popoutCardBg,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Text(
                    (dev.description as String).isNotEmpty
                        ? dev.description as String
                        : dev.name as String,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: (dev.active as bool) ? c.onPrimary : c.text,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }
}

/// Top-right live notification banner queue (`Modules/Notifications/Popup/`):
/// stacked dark/light frosted cards with hover-to-pause, swipe-to-dismiss, and
/// native clickable notification Action buttons.
class _DuxNotificationBannerStack extends StatelessWidget {
  const _DuxNotificationBannerStack({
    required this.items,
    required this.onDismiss,
    required this.onHoverChanged,
    required this.onAction,
    required this.onTapBody,
  });

  final List<DesktopNotification> items;
  final ValueChanged<int> onDismiss;
  final void Function(int id, bool hovering) onHoverChanged;
  final void Function(int id, String actionKey) onAction;
  final ValueChanged<int> onTapBody;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: const EdgeInsets.only(top: 48, right: 10),
        child: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final note in items)
                _DuxBannerToastCard(
                  key: ValueKey<int>(note.id),
                  note: note,
                  onDismiss: () => onDismiss(note.id),
                  onHoverChanged: (h) => onHoverChanged(note.id, h),
                  onAction: (k) => onAction(note.id, k),
                  onTap: () => onTapBody(note.id),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DuxBannerToastCard extends StatefulWidget {
  const _DuxBannerToastCard({
    required this.note,
    required this.onDismiss,
    required this.onHoverChanged,
    required this.onAction,
    required this.onTap,
    super.key,
  });

  final DesktopNotification note;
  final VoidCallback onDismiss;
  final ValueChanged<bool> onHoverChanged;
  final ValueChanged<String> onAction;
  final VoidCallback onTap;

  @override
  State<_DuxBannerToastCard> createState() => _DuxBannerToastCardState();
}

class _DuxBannerToastCardState extends State<_DuxBannerToastCard> {
  double _dx = 0;

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final note = widget.note;
    final app = note.appName.trim().isNotEmpty ? note.appName.trim() : 'System';

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: MouseRegion(
        onEnter: (_) => widget.onHoverChanged(true),
        onExit: (_) => widget.onHoverChanged(false),
        child: GestureDetector(
          onTap: widget.onTap,
          onHorizontalDragUpdate: (d) =>
              setState(() => _dx = (_dx + d.delta.dx).clamp(-160.0, 160.0)),
          onHorizontalDragEnd: (_) {
            if (_dx.abs() >= 68) {
              widget.onDismiss();
            } else {
              setState(() => _dx = 0);
            }
          },
          child: _AnimatedOsdEntrance(
            child: Transform.translate(
              offset: Offset(_dx, 0),
              child: DuxPopoutSurface(
                radius: 18,
                padding: const EdgeInsets.all(12),
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: c.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          app,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: c.primary,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: widget.onDismiss,
                        child: BarGlyph(
                          KitIcons.xmark,
                          size: 11,
                          color: c.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    note.summary.isNotEmpty ? note.summary : app,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: c.text,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  if (note.body.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      note.body,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: c.textMuted,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                  if (note.actions.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: <Widget>[
                        for (final act in note.actions.take(3))
                          if (act.label.trim().isNotEmpty)
                            GestureDetector(
                              onTap: () => widget.onAction(act.key),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: c.primary.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: c.primary.withValues(alpha: 0.5),
                                  ),
                                ),
                                child: Text(
                                  act.label,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: c.primary,
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                              ),
                            ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            ),
          ),
        ),
      ),
    );
  }
}

/// M3 Expressive spring entrance animation (slide + scale `0.92 -> 1.0` + fade)
/// for floating Dux OSD capsules and notification toast banners.
class _AnimatedOsdEntrance extends StatefulWidget {
  const _AnimatedOsdEntrance({required this.child});

  final Widget child;

  @override
  State<_AnimatedOsdEntrance> createState() => _AnimatedOsdEntranceState();
}

class _AnimatedOsdEntranceState extends State<_AnimatedOsdEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  )..forward();

  late final Animation<double> _curved = CurvedAnimation(
    parent: _ctrl,
    curve: DuxBarMetrics.fastSpatialCurve,
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _ctrl,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, -0.32),
          end: Offset.zero,
        ).animate(_curved),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.92, end: 1.0).animate(_curved),
          child: widget.child,
        ),
      ),
    );
  }
}
