import 'dart:async';

import 'package:denial_design/kit_glyphs.dart' show AnimatedPlayPauseGlyph;
import 'package:denial_design/kit_icons.dart' show BarGlyph, BarIcons;
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/mac_kit.dart' show macOrange, macRed;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_services/caffeine.dart';
import 'package:denial_services/clipboard_watch.dart';
import 'package:denial_services/mic_watch.dart';
import 'package:denial_services/system_telemetry.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_button.dart';
import 'bar_preferences.dart';
import 'bar_settings.dart';
import 'bar_status_cell.dart';
import 'bar_status_menus.dart';
import 'bar_tokens.dart';
import 'l10n.dart';

export 'bar_status_cell.dart'
    show BarPeekPill, HyprSplitBadge, barKeyboardLayoutBadge, barPartPillBox;

/// Compact Caffeine / idle-inhibitor bar module (`BarPart.caffeine`).
///
/// Shows cup/bolt icon plus live remaining countdown when timed, toggles or
/// opens [CaffeinePopover] on tap, and toggles directly on middle-click.
class BarCaffeinePill extends ConsumerWidget {
  const BarCaffeinePill({
    required this.ink,
    this.onTap,
    this.onToggle,
    this.open = false,
    this.peek = false,
    this.horizontal = true,
    this.crossExtent = BarTokens.height,
    this.showCountdown = true,
    super.key,
  });

  final Color ink;
  final VoidCallback? onTap;
  final VoidCallback? onToggle;
  final bool open;
  final bool peek;
  final bool horizontal;
  final double crossExtent;
  final bool showCountdown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final caffeine = ref.watch(caffeineProvider);
    final active = caffeine.active;
    final countdown = showCountdown && caffeine.isTimed
        ? caffeine.formattedRemaining
        : '';
    final glyphColor = active ? macOrange : ink.withValues(alpha: 0.78);
    final tooltip = active
        ? (countdown.isNotEmpty
              ? '${context.tr('Keep Awake')} ($countdown)'
              : context.tr('Keep Awake'))
        : context.tr('Keep Awake');

    void toggle() {
      if (onToggle != null) {
        onToggle!();
      } else {
        unawaited(ref.read(caffeineProvider.notifier).toggle());
      }
    }

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (event.kind == PointerDeviceKind.mouse &&
            (event.buttons & kMiddleMouseButton) != 0) {
          toggle();
        }
      },
      child: countdown.isNotEmpty && horizontal
          ? BarButton(
              ink: ink,
              open: open,
              onTap: onTap ?? toggle,
              tooltip: tooltip,
              padding: const EdgeInsets.symmetric(horizontal: 7),
              child: BarPeekPill(
                peek: peek,
                open: open,
                icon: BarGlyph(
                  active ? BarIcons.boltFill : BarIcons.bolt,
                  size: BarTokens.statusIconSize - 1,
                  color: glyphColor,
                ),
                readout: Text(
                  countdown,
                  style: BarType.caption.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: active ? macOrange : ink,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
            )
          : BarStatusCell(
              ink: ink,
              width: horizontal ? BarTokens.statusCellWidth : crossExtent,
              open: open,
              onTap: onTap ?? toggle,
              tooltip: tooltip,
              child: BarGlyph(
                active ? BarIcons.boltFill : BarIcons.bolt,
                size: BarTokens.statusIconSize,
                color: glyphColor,
              ),
            ),
    );
  }
}

/// Compact system vitals bar pill (`BarPart.vitals`) displaying configured
/// metrics (`cpu`, `ram`, `gpu`, `temp`, `net`) with optional icons.
class BarVitalsPill extends ConsumerWidget {
  const BarVitalsPill({
    required this.services,
    required this.settings,
    required this.ink,
    this.onTap,
    this.open = false,
    this.horizontal = true,
    this.crossExtent = BarTokens.height,
    this.metrics,
    this.showIcons,
    super.key,
  });

  final ShellServices services;
  final BarSettings settings;
  final Color ink;
  final VoidCallback? onTap;
  final bool open;
  final bool horizontal;
  final double crossExtent;
  final List<String>? metrics;
  final bool? showIcons;

  static String _compactRate(double bytesPerSec) {
    final v = bytesPerSec < 0 ? 0.0 : bytesPerSec;
    if (v < 1024) return '${v.round()}B';
    if (v < 1024 * 1024) return '${(v / 1024).round()}K';
    return '${(v / (1024 * 1024)).toStringAsFixed(1)}M';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeMetrics = (metrics == null || metrics!.isEmpty)
        ? settings.vitalsMetrics
        : metrics!;
    final icons = showIcons ?? settings.vitalsShowIcons;
    final telemetry = ref.watch(systemTelemetryProvider);
    final cpuSeries = activeMetrics.contains('cpu')
        ? ref.watch(services.cpu)
        : null;
    final gpus = activeMetrics.contains('gpu')
        ? ref.watch(services.gpus)
        : const <GpuLoad>[];

    final cpuLoad = telemetry.cpuUsage ?? cpuSeries?.current;
    final tempC = telemetry.temperatureC ?? cpuSeries?.temperatureC;
    final memRatio = telemetry.memory.ramTotalBytes > 0
        ? telemetry.memory.ramUsageRatio
        : null;
    final gpuLoad = gpus.isNotEmpty ? gpus.first.series.current : null;

    final segments = <(IconData, String, Color?)>[];
    for (final metric in activeMetrics) {
      switch (metric) {
        case 'cpu':
          segments.add((
            BarIcons.cpu,
            cpuLoad == null ? '--' : '${(cpuLoad * 100).round()}%',
            (cpuLoad ?? 0) > 0.85 ? macRed : null,
          ));
        case 'ram':
          segments.add((
            BarIcons.rectangleStack,
            memRatio == null ? '--' : '${(memRatio * 100).round()}%',
            (memRatio ?? 0) > 0.9 ? macOrange : null,
          ));
        case 'gpu':
          if (gpus.isNotEmpty) {
            segments.add((
              BarIcons.display,
              gpuLoad == null ? '--' : '${(gpuLoad * 100).round()}%',
              (gpuLoad ?? 0) > 0.85 ? macOrange : null,
            ));
          }
        case 'temp':
          segments.add((
            BarIcons.sunMax,
            tempC == null ? '--' : '${tempC.round()}°',
            (tempC ?? 0) > 80 ? macRed : null,
          ));
        case 'net':
          segments.add((
            BarIcons.arrowDown,
            '↓${_compactRate(telemetry.totalRxBytesPerSec)}',
            null,
          ));
      }
    }
    if (segments.isEmpty) {
      segments.add((
        BarIcons.cpu,
        cpuLoad == null ? '--' : '${(cpuLoad * 100).round()}%',
        null,
      ));
    }

    if (!horizontal) {
      final first = segments.first;
      return BarStatusCell(
        ink: ink,
        width: crossExtent,
        open: open,
        onTap: onTap,
        tooltip: context.tr('System Vitals'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icons)
              BarGlyph(first.$1, size: 12, color: first.$3 ?? ink),
            Text(
              first.$2,
              maxLines: 1,
              style: BarType.caption.copyWith(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                color: first.$3 ?? ink,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final peek = settings.widgetPeek;
    final readoutRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 0; i < segments.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: 7),
          if (icons && (!peek || i > 0)) ...<Widget>[
            BarGlyph(
              segments[i].$1,
              size: 12,
              color: segments[i].$3 ?? ink.withValues(alpha: 0.82),
            ),
            const SizedBox(width: 3),
          ],
          Text(
            segments[i].$2,
            style: BarType.caption.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: segments[i].$3 ?? ink,
              fontFeatures: const <FontFeature>[
                FontFeature.tabularFigures(),
              ],
            ),
          ),
        ],
      ],
    );
    return BarButton(
      ink: ink,
      open: open,
      onTap: onTap,
      tooltip: context.tr('System Vitals'),
      padding: const EdgeInsets.symmetric(horizontal: 7),
      child: peek
          ? BarPeekPill(
              peek: true,
              open: open,
              gap: 3,
              icon: BarGlyph(
                segments.first.$1,
                size: 12,
                color: segments.first.$3 ?? ink.withValues(alpha: 0.82),
              ),
              readout: readoutRow,
            )
          : readoutRow,
    );
  }
}

/// Compact MPRIS media track pill (`BarPart.media`) with click play/pause,
/// middle-click next track, and optional scroll previous/next track.
class BarMediaPill extends ConsumerStatefulWidget {
  const BarMediaPill({
    required this.services,
    required this.ink,
    this.onTap,
    this.open = false,
    this.secondaryOpen = false,
    this.visibility = BarStatusVisibility.always,
    this.peek = false,
    this.horizontal = true,
    this.crossExtent = BarTokens.height,
    this.maxWidth = 170,
    this.showArtist = false,
    this.scrollSeek = true,
    super.key,
  });

  final ShellServices services;
  final Color ink;
  final VoidCallback? onTap;
  final bool open;
  final bool secondaryOpen;
  final BarStatusVisibility visibility;
  final bool peek;
  final bool horizontal;
  final double crossExtent;
  final double maxWidth;
  final bool showArtist;
  final bool scrollSeek;

  @override
  ConsumerState<BarMediaPill> createState() => _BarMediaPillState();
}

class _BarMediaPillState extends ConsumerState<BarMediaPill> {
  DateTime _lastScroll = DateTime(0);

  @override
  Widget build(BuildContext context) {
    if (widget.visibility == BarStatusVisibility.never) {
      return const SizedBox.shrink();
    }
    final playback = ref.watch(widget.services.media).value;
    final commands = ref.watch(widget.services.mediaCommands);
    final hasTrack = playback != null && playback.title.isNotEmpty;
    if (widget.visibility == BarStatusVisibility.whenActive &&
        !hasTrack &&
        !widget.open) {
      return const SizedBox.shrink();
    }
    final playing = playback?.playing ?? false;
    final ink = widget.ink;

    void openMediaVisibilityMenu(Offset globalPos) {
      showStatusVisibilityContextMenu(
        ref: ref,
        panelId: 'status-item-menu:media',
        at: globalPos,
        vertical: !widget.horizontal,
        current: widget.visibility,
        onSelect: (mode) => ref
            .read(barSettingsProvider.notifier)
            .save((s) => s.withMediaVisibility(mode)),
      );
    }

    final label = !hasTrack
        ? ''
        : (widget.showArtist && playback.artistLabel.isNotEmpty
              ? '${playback.title} - ${playback.artistLabel}'
              : playback.title);

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (event.kind == PointerDeviceKind.mouse &&
            (event.buttons & kMiddleMouseButton) != 0 &&
            (playback?.canGoNext ?? false)) {
          unawaited(commands.next());
        }
      },
      onPointerSignal: (event) {
        if (!widget.scrollSeek || event is! PointerScrollEvent || !hasTrack) {
          return;
        }
        final dy = event.scrollDelta.dy;
        if (dy == 0) return;
        final now = DateTime.now();
        if (now.difference(_lastScroll) < const Duration(milliseconds: 350)) {
          return;
        }
        _lastScroll = now;
        if (dy < 0 && playback.canGoPrevious) {
          unawaited(commands.previous());
        } else if (dy > 0 && playback.canGoNext) {
          unawaited(commands.next());
        }
      },
      child: !hasTrack || !widget.horizontal
          ? BarStatusCell(
              ink: ink,
              width: widget.horizontal
                  ? BarTokens.statusCellWidth
                  : widget.crossExtent,
              open: widget.open,
              secondaryOpen: widget.secondaryOpen,
              onTap: widget.onTap ?? () => unawaited(commands.playPause()),
              onSecondaryTapAt: openMediaVisibilityMenu,
              tooltip: hasTrack ? label : context.tr('Media'),
              child: AnimatedPlayPauseGlyph(
                playing: playing,
                size: BarTokens.statusIconSize - 1,
                color: hasTrack ? ink : ink.withValues(alpha: 0.45),
              ),
            )
          : BarButton(
              ink: ink,
              open: widget.open,
              secondaryOpen: widget.secondaryOpen,
              onTap: widget.onTap ?? () => unawaited(commands.playPause()),
              onSecondaryTapAt: openMediaVisibilityMenu,
              tooltip: label,
              padding: const EdgeInsets.symmetric(horizontal: 7),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: widget.maxWidth),
                child: BarPeekPill(
                  peek: widget.peek,
                  open: widget.open,
                  gap: 5,
                  icon: AnimatedPlayPauseGlyph(
                    playing: playing,
                    size: 12.5,
                    color: ink,
                  ),
                  readout: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: (widget.maxWidth - 28).clamp(40.0, 400.0),
                    ),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.caption.copyWith(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

/// Compact clipboard history bar pill (`BarPart.clipboard`) displaying an
/// optional entry count badge and opening [ClipboardRichPopover].
class BarClipboardPill extends ConsumerWidget {
  const BarClipboardPill({
    required this.ink,
    this.onTap,
    this.open = false,
    this.peek = false,
    this.horizontal = true,
    this.crossExtent = BarTokens.height,
    this.showCount = true,
    super.key,
  });

  final Color ink;
  final VoidCallback? onTap;
  final bool open;
  final bool peek;
  final bool horizontal;
  final double crossExtent;
  final bool showCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(barClipboardProvider);
    final count = state.entries.length;
    final paused = state.paused;
    final glyphColor = paused ? ink.withValues(alpha: 0.55) : ink;

    if (showCount && count > 0 && horizontal) {
      return BarButton(
        ink: ink,
        open: open,
        onTap: onTap,
        tooltip: paused
            ? '${context.tr('Clipboard History')} (${context.tr('Paused')})'
            : context.tr('Clipboard History'),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: BarPeekPill(
          peek: peek,
          open: open,
          icon: BarGlyph(
            BarIcons.clipboard,
            size: BarTokens.statusIconSize - 1,
            color: glyphColor,
          ),
          readout: Text(
            '$count',
            style: BarType.caption.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: glyphColor,
              fontFeatures: const <FontFeature>[
                FontFeature.tabularFigures(),
              ],
            ),
          ),
        ),
      );
    }

    return BarStatusCell(
      ink: ink,
      width: horizontal ? BarTokens.statusCellWidth : crossExtent,
      open: open,
      onTap: onTap,
      tooltip: context.tr('Clipboard History'),
      child: BarGlyph(
        BarIcons.clipboard,
        size: BarTokens.statusIconSize - 1,
        color: glyphColor,
      ),
    );
  }
}

/// Dedicated microphone & screen-recording privacy indicator pill
/// (`BarPart.privacy`).
class BarPrivacyPill extends ConsumerWidget {
  const BarPrivacyPill({
    required this.ink,
    this.alwaysShow = false,
    this.onTap,
    this.horizontal = true,
    this.crossExtent = BarTokens.height,
    super.key,
  });

  final Color ink;
  final bool alwaysShow;
  final VoidCallback? onTap;
  final bool horizontal;
  final double crossExtent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!micWatch.wanted) {
      scheduleMicrotask(() => micWatch.setRunning(true));
    }
    final micUsers = ref.watch(barMicUsersProvider);
    final recording = ref.watch(
      screenRecordingProvider.select((state) => state.recording),
    );
    final micActive = micUsers.isNotEmpty;
    if (!micActive && !recording && !alwaysShow) {
      return const SizedBox.shrink();
    }

    final style = KitStyle.of(context);
    final tooltipParts = <String>[
      if (micActive)
        '${context.tr('Microphone in use')}: ${micUsers.join(', ')}',
      if (recording) context.tr('Screen recording active'),
    ];
    final tooltip = tooltipParts.isEmpty
        ? context.tr('Privacy')
        : tooltipParts.join(', ');

    return BarStatusCell(
      ink: ink,
      width: horizontal ? (micActive && recording ? 28 : 20) : crossExtent,
      onTap: onTap ??
          (recording
              ? () => ref.read(screenRecordingProvider.notifier).toggle()
              : null),
      tooltip: tooltip,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          if (micActive)
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: macOrange,
                borderRadius: style.disc(7),
              ),
            ),
          if (micActive && recording) const SizedBox(width: 4),
          if (recording)
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: macRed,
                borderRadius: style.disc(7),
              ),
            ),
          if (!micActive && !recording)
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: ink.withValues(alpha: 0.25),
                borderRadius: style.disc(6),
              ),
            ),
        ],
      ),
    );
  }
}
