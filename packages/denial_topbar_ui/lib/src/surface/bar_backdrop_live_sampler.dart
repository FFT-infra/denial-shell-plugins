import 'package:denial_design/kit_bar_backdrop.dart' show KitBarBackdropSample;
import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/rendering.dart'
    show BackdropSample, BackdropSampler;
import 'package:flutter/widgets.dart';

/// Converts a live Denial 0.7.5 [BackdropSample] (composited windows +
/// wallpaper behind a shell surface) into a [KitBarBackdropSample] compatible
/// with [BarGroundLayer]. Returns `null` when nothing is covered so callers
/// fall back cleanly to static wallpaper strip sampling.
KitBarBackdropSample? liveBackdropToBarSample(
  BackdropSample? live, {
  Rect fraction = const Rect.fromLTWH(0, 0, 1, 1),
}) {
  if (live == null || !live.covered) return null;
  final mean = live.mean(fraction);
  if (!mean.covered) return null;
  final c = mean.color;
  final detail = (live.busyness(fraction) * 38.0).clamp(0.0, 64.0).toDouble();
  return KitBarBackdropSample(
    valid: true,
    red: c.r * 255.0,
    green: c.g * 255.0,
    blue: c.b * 255.0,
    detail: detail,
  );
}

/// Resolves hysteresis-stabilized foreground ink (`#FFFFFF` or `#000000`) from
/// a live [BackdropSample] so bar text never flickers over moving or scrolling
/// windows.
Color? resolveLiveBackdropInk(
  BackdropSample? live, {
  required Color? previousInk,
  Rect fraction = const Rect.fromLTWH(0, 0, 1, 1),
  double hysteresis = 1.18,
}) {
  if (live == null || !live.covered) return null;
  return live.inkFor(
    fraction: fraction,
    current: previousInk,
    hysteresis: hysteresis,
  );
}

/// Coarse quantized fingerprint for a live backdrop sample + hysteresis ink.
///
/// Prevents 1/255 sub-pixel jitter from triggering redundant bar rebuilds while
/// still reacting immediately when a window slides beneath the strip or the
/// wallpaper brightness shifts noticeably.
int? quantizeLiveBackdropSignature(
  KitBarBackdropSample? sample,
  Color? liveInk,
) {
  if (sample == null || !sample.valid) return null;
  final rq = (sample.red / 6.0).round().clamp(0, 43);
  final gq = (sample.green / 6.0).round().clamp(0, 43);
  final bq = (sample.blue / 6.0).round().clamp(0, 43);
  final dq = (sample.detail / 4.0).round().clamp(0, 16);
  final inkBit = liveInk == null
      ? 0
      : (liveInk.toARGB32() == 0xffffffff ? 1 : 2);
  return (rq << 18) | (gq << 12) | (bq << 6) | (dq << 2) | inkBit;
}

/// Snapshot emitted by [LiveEdgeBackdropProbe] only when the quantized
/// backdrop signature meaningfully changes.
class LiveBarBackdropUpdate {
  const LiveBarBackdropUpdate({
    required this.stripSample,
    required this.liveInk,
    required this.signature,
  });

  final KitBarBackdropSample stripSample;
  final Color? liveInk;
  final int signature;
}

/// Non-interactive [BackdropSampler] probe sized strictly to one [PanelEdge]
/// strip of [thickness] logical pixels.
///
/// Used inside full-output overlay surfaces (such as [BarStripSurface]) so the
/// compositor samples ONLY the actual menu bar strip behind the bar and never
/// the expanded Dynamic Island or window area below it.
class LiveEdgeBackdropProbe extends StatefulWidget {
  const LiveEdgeBackdropProbe({
    required this.enabled,
    required this.side,
    required this.thickness,
    required this.onChanged,
    this.cells = 6,
    this.interval = const Duration(milliseconds: 140),
    super.key,
  });

  final bool enabled;
  final PanelEdge side;
  final double thickness;
  final ValueChanged<LiveBarBackdropUpdate?> onChanged;
  final int cells;
  final Duration interval;

  /// Returns a [Positioned] widget aligned to [side] with exact [thickness]
  /// so callers can drop it straight into a [Stack] without extra boilerplate.
  static Widget positioned({
    required bool enabled,
    required PanelEdge side,
    required double thickness,
    required ValueChanged<LiveBarBackdropUpdate?> onChanged,
    int cells = 6,
    Duration interval = const Duration(milliseconds: 140),
    Key? key,
  }) {
    final horizontal = side.isHorizontal;
    return Positioned(
      left: horizontal ? 0 : (side == PanelEdge.left ? 0 : null),
      right: horizontal ? 0 : (side == PanelEdge.right ? 0 : null),
      top: !horizontal ? 0 : (side == PanelEdge.top ? 0 : null),
      bottom: !horizontal ? 0 : (side == PanelEdge.bottom ? 0 : null),
      width: horizontal ? null : thickness,
      height: horizontal ? thickness : null,
      child: LiveEdgeBackdropProbe(
        key: key,
        enabled: enabled,
        side: side,
        thickness: thickness,
        onChanged: onChanged,
        cells: cells,
        interval: interval,
      ),
    );
  }

  @override
  State<LiveEdgeBackdropProbe> createState() => _LiveEdgeBackdropProbeState();
}

class _LiveEdgeBackdropProbeState extends State<LiveEdgeBackdropProbe> {
  Color? _lastInk;
  int? _lastSignature;
  bool _pendingNotify = false;
  LiveBarBackdropUpdate? _pendingUpdate;

  void _scheduleNotify(LiveBarBackdropUpdate? update) {
    _pendingUpdate = update;
    if (_pendingNotify) return;
    _pendingNotify = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pendingNotify = false;
      if (!mounted) return;
      widget.onChanged(_pendingUpdate);
    });
  }

  void _handleSample(BackdropSample? sample) {
    final strip = liveBackdropToBarSample(sample);
    if (strip == null) {
      if (_lastSignature != null) {
        _lastSignature = null;
        _lastInk = null;
        _scheduleNotify(null);
      }
      return;
    }
    final liveInk = resolveLiveBackdropInk(
      sample,
      previousInk: _lastInk,
    );
    _lastInk = liveInk ?? _lastInk;
    final sig = quantizeLiveBackdropSignature(strip, _lastInk);
    if (sig == null || sig == _lastSignature) return;
    _lastSignature = sig;
    _scheduleNotify(
      LiveBarBackdropUpdate(
        stripSample: strip,
        liveInk: _lastInk,
        signature: sig,
      ),
    );
  }

  @override
  void didUpdateWidget(covariant LiveEdgeBackdropProbe oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled && !widget.enabled && _lastSignature != null) {
      _lastSignature = null;
      _lastInk = null;
      _scheduleNotify(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return const SizedBox.shrink();
    final horizontal = widget.side.isHorizontal;
    final count = widget.cells.clamp(1, 8);
    return IgnorePointer(
      child: BackdropSampler(
        columns: horizontal ? count : 1,
        rows: horizontal ? 1 : count,
        interval: widget.interval,
        builder: (context, sample, _) {
          _handleSample(sample);
          return const SizedBox.expand();
        },
      ),
    );
  }
}

/// Opt-in Denial 0.7.5 [BackdropSampler] wrapper for tightly-sized adaptive
/// strips and floating capsules (such as [BarChromeShell]).
///
/// Only registers a GPU backdrop sample request while [enabled] is true,
/// keeping GPU cost strictly zero when fixed ink is chosen.
class LiveBarBackdropSampler extends StatefulWidget {
  const LiveBarBackdropSampler({
    required this.enabled,
    required this.horizontal,
    required this.builder,
    this.cells = 4,
    this.interval = const Duration(milliseconds: 140),
    super.key,
  });

  final bool enabled;
  final bool horizontal;
  final int cells;
  final Duration interval;
  final Widget Function(
    BuildContext context,
    BackdropSample? liveSample,
    Color? previousInk,
    void Function(Color ink) rememberInk,
  )
  builder;

  @override
  State<LiveBarBackdropSampler> createState() => _LiveBarBackdropSamplerState();
}

class _LiveBarBackdropSamplerState extends State<LiveBarBackdropSampler> {
  Color? _lastInk;

  void _rememberInk(Color ink) {
    _lastInk = ink;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) {
      return widget.builder(context, null, _lastInk, _rememberInk);
    }
    final count = widget.cells.clamp(1, 8);
    return BackdropSampler(
      columns: widget.horizontal ? count : 1,
      rows: widget.horizontal ? 1 : count,
      interval: widget.interval,
      builder: (context, sample, _) =>
          widget.builder(context, sample, _lastInk, _rememberInk),
    );
  }
}
