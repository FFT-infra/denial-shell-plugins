import 'dart:math' as math;

import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/audio_spectrum_feed.dart';
import 'package:denial_services/shell_data_bus.dart';
import 'package:flutter/widgets.dart';

import 'surface/desktop_visibility_gate.dart';

/// Real-time 120fps audio spectrum atom backed by [ShellDataBus] `media.spectrum`
/// (preserving Zero-Idle PipeWire capture and 2500ms linger buffer).
class ShellMediaSpectrumAtom extends StatefulWidget {
  const ShellMediaSpectrumAtom({
    super.key,
    required this.radial,
    this.options = const <String, Object?>{},
    this.compact = false,
  });

  final bool radial;
  final Map<String, Object?> options;
  final bool compact;

  @override
  State<ShellMediaSpectrumAtom> createState() => _ShellMediaSpectrumAtomState();
}

class _ShellMediaSpectrumAtomState extends State<ShellMediaSpectrumAtom> {
  ShellBusSubscription? _sub;
  List<double> _bands = const <double>[];
  bool _occluded = false;
  bool _lowBattery = false;
  int _frameTick = 0;

  @override
  void initState() {
    super.initState();
    _syncSubscription();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = DesktopVisibilityScope.maybeOf(context);
    final nextOccluded = scope?.occluded ?? false;
    final nextLow = scope?.lowBatteryDowngrade ?? false;
    if (nextOccluded != _occluded || nextLow != _lowBattery) {
      _occluded = nextOccluded;
      _lowBattery = nextLow;
      _syncSubscription();
    }
  }

  void _syncSubscription() {
    if (_occluded) {
      _sub?.cancel();
      _sub = null;
      return;
    }
    if (_sub == null) {
      _sub = shellDataBus.subscribe(
        const <String>['media.spectrum'],
        _onSpectrumChanged,
      );
      _readCurrentBands();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _sub = null;
    super.dispose();
  }

  void _onSpectrumChanged() {
    if (!mounted || _occluded) return;
    if (_lowBattery && (++_frameTick % 4 != 0)) return;
    _readCurrentBands();
    setState(() {});
  }

  void _readCurrentBands() {
    final media = shellDataBus.readTopic('media');
    final raw = media['spectrum'];
    if (raw is List && raw.isNotEmpty) {
      _bands = <double>[
        for (final item in raw)
          item is num && item.isFinite ? item.toDouble().clamp(0.0, 1.0) : 0.0,
      ];
    } else {
      _bands = AudioSpectrumFeed.instance.bands;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final colorRole = widget.options['colorRole']?.toString() ?? 'accent';
    final color = switch (colorRole) {
      'primary' => theme.colors.textPrimary,
      'secondary' => theme.colors.textSecondary,
      _ => accent,
    };

    final barCount = _optInt('barCount', widget.radial ? 24 : 16).clamp(6, 48);
    final mirror = widget.options['mirror'] == true;
    final w = _optDouble(
      'width',
      widget.radial ? (widget.compact ? 36 : 96) : (widget.compact ? 72 : 160),
    );
    final h = _optDouble(
      'height',
      widget.radial ? (widget.compact ? 36 : 96) : (widget.compact ? 18 : 42),
    );

    return SizedBox(
      width: w,
      height: h,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _SpectrumAtomPainter(
            bands: _bands,
            barCount: barCount,
            radial: widget.radial,
            mirror: mirror,
            color: color,
            idleColor: theme.colors.textPrimary.withValues(alpha: 0.20),
          ),
        ),
      ),
    );
  }

  int _optInt(String key, int fallback) {
    final v = widget.options[key];
    return v is num && v.isFinite ? v.round() : fallback;
  }

  double _optDouble(String key, double fallback) {
    final v = widget.options[key];
    return v is num && v.isFinite ? v.toDouble() : fallback;
  }
}

class _SpectrumAtomPainter extends CustomPainter {
  _SpectrumAtomPainter({
    required this.bands,
    required this.barCount,
    required this.radial,
    required this.mirror,
    required this.color,
    required this.idleColor,
  });

  final List<double> bands;
  final int barCount;
  final bool radial;
  final bool mirror;
  final Color color;
  final Color idleColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    if (radial) {
      _paintRadial(canvas, size);
    } else {
      _paintBars(canvas, size);
    }
  }

  void _paintBars(Canvas canvas, Size size) {
    final gap = math.max(1.5, size.width / (barCount * 3.2));
    final barWidth = math.max(
      1.8,
      (size.width - gap * (barCount - 1)) / barCount,
    );
    final radius = Radius.circular(barWidth / 2);
    for (var i = 0; i < barCount; i++) {
      final level = _sampleBand(i, barCount);
      final h = math.max(3.0, level * size.height);
      final x = i * (barWidth + gap);
      final y = mirror ? (size.height - h) / 2 : (size.height - h);
      final paint = Paint()
        ..color = level > 0.02
            ? color.withValues(alpha: 0.45 + level * 0.55)
            : idleColor
        ..isAntiAlias = true;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, barWidth, h), radius),
        paint,
      );
    }
  }

  void _paintRadial(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = math.min(size.width, size.height) / 2;
    final innerR = maxR * 0.44;
    final maxBarLen = math.max(4.0, maxR - innerR - 2);
    final strokeW = math.max(1.8, (2 * math.pi * innerR) / (barCount * 2.2));
    for (var i = 0; i < barCount; i++) {
      final level = _sampleBand(i, barCount);
      final angle = (i / barCount) * math.pi * 2 - math.pi / 2;
      final len = 2.0 + level * maxBarLen;
      final p1 = Offset(
        center.dx + math.cos(angle) * innerR,
        center.dy + math.sin(angle) * innerR,
      );
      final p2 = Offset(
        center.dx + math.cos(angle) * (innerR + len),
        center.dy + math.sin(angle) * (innerR + len),
      );
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = level > 0.02
              ? color.withValues(alpha: 0.50 + level * 0.50)
              : idleColor
          ..strokeWidth = strokeW
          ..strokeCap = StrokeCap.round
          ..isAntiAlias = true,
      );
    }
  }

  double _sampleBand(int idx, int count) {
    if (bands.isEmpty) return 0.0;
    final scaled = (idx * bands.length) / count;
    final base = scaled.floor().clamp(0, bands.length - 1);
    return bands[base].clamp(0.0, 1.0);
  }

  @override
  bool shouldRepaint(_SpectrumAtomPainter old) =>
      old.bands != bands ||
      old.barCount != barCount ||
      old.radial != radial ||
      old.mirror != mirror ||
      old.color != color;
}
