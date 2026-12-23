import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_services/audio_spectrum_feed.dart'
    show AudioSpectrumFeed;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'noctalia_theme.dart';

/// Media tab: rich Now Playing card with transport controls plus a live
/// `CustomPainter` spectrum and smooth sine waveform driven by
/// [AudioSpectrumFeed].
class NoctaliaMediaTab extends ConsumerStatefulWidget {
  const NoctaliaMediaTab({required this.services, super.key});

  final ShellServices services;

  @override
  ConsumerState<NoctaliaMediaTab> createState() => _NoctaliaMediaTabState();
}

class _NoctaliaMediaTabState extends ConsumerState<NoctaliaMediaTab>
    with SingleTickerProviderStateMixin {
  final Object _token = Object();
  List<double> _bands = const <double>[];
  late final AnimationController _idle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat();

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
    _idle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = NoctaliaColors.of(context);
    final zh = kitIsChinese(context);
    final playback = ref.watch(widget.services.media).value;
    final commands = ref.watch(widget.services.mediaCommands);
    final playing = playback?.playing == true;
    AudioSpectrumFeed.instance.setDemand(_token, active: playing);
    final hasBands = _bands.length >= 4 && _bands.any((v) => v > 0.04);

    if (playback == null || playback.title.trim().isEmpty) {
      return _IdleCard(color: c, zh: zh);
    }

    final progress = playback.length.inMilliseconds <= 0
        ? 0.0
        : (playback.position.inMilliseconds / playback.length.inMilliseconds)
              .clamp(0.0, 1.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(NoctaliaMetrics.cardPadding),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[
                Color.lerp(c.surface, c.accent, 0.16)!,
                Color.lerp(c.surface, c.accent, 0.03)!,
              ],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: c.accent.withValues(alpha: 0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  _AlbumArt(services: widget.services, artUrl: playback.artUrl),
                  const SizedBox(width: NoctaliaMetrics.spaceMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          playback.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: NoctaliaMetrics.fontTitle,
                            fontWeight: FontWeight.w700,
                            color: c.text,
                            decoration: TextDecoration.none,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          playback.artistLabel.isEmpty
                              ? (zh ? '未知艺术家' : 'Unknown artist')
                              : playback.artistLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: NoctaliaMetrics.fontCaption,
                            color: c.textMuted,
                            decoration: TextDecoration.none,
                          ),
                        ),
                        if (playback.album.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 2),
                          Text(
                            playback.album,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: NoctaliaMetrics.fontMini,
                              color: c.textFaint,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: NoctaliaMetrics.spaceMd),
              _ProgressBar(color: c, progress: progress),
              const SizedBox(height: NoctaliaMetrics.spaceSm),
              Row(
                children: <Widget>[
                  Text(_duration(playback.position), style: _timeStyle(c)),
                  const Spacer(),
                  Text(_duration(playback.length), style: _timeStyle(c)),
                ],
              ),
              const SizedBox(height: NoctaliaMetrics.spaceSm),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  _TransportButton(
                    icon: KitIcons.backwardFill,
                    color: c,
                    onTap: playback.canGoPrevious ? commands.previous : null,
                  ),
                  const SizedBox(width: NoctaliaMetrics.spaceLg),
                  _TransportButton(
                    icon: playing ? KitIcons.pauseFill : KitIcons.playFill,
                    color: c,
                    primary: true,
                    onTap: commands.playPause,
                  ),
                  const SizedBox(width: NoctaliaMetrics.spaceLg),
                  _TransportButton(
                    icon: KitIcons.forwardFill,
                    color: c,
                    onTap: playback.canGoNext ? commands.next : null,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: NoctaliaMetrics.spaceMd),
        NoctaliaSectionLabel(
          text: zh ? '音频频谱' : 'Audio Spectrum',
          trailing: Text(
            playing ? (zh ? '实时' : 'LIVE') : (zh ? '暂停' : 'PAUSED'),
            style: TextStyle(
              fontSize: NoctaliaMetrics.fontMini,
              fontWeight: FontWeight.w700,
              color: playing ? c.accent : c.textFaint,
              decoration: TextDecoration.none,
            ),
          ),
        ),
        Container(
          height: 96,
          padding: const EdgeInsets.all(NoctaliaMetrics.spaceMd),
          decoration: BoxDecoration(
            color: c.cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.cardBorder, width: 1),
          ),
          child: AnimatedBuilder(
            animation: _idle,
            builder: (_, _) => CustomPaint(
              painter: NoctaliaSpectrumPainter(
                bands: _bands,
                phase: _idle.value,
                accent: c.accent,
                secondary: c.moonlight,
                track: c.text.withValues(alpha: 0.10),
                live: hasBands && playing,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
        const SizedBox(height: NoctaliaMetrics.spaceMd),
        NoctaliaSectionLabel(text: zh ? '波形' : 'Waveform'),
        Container(
          height: 84,
          padding: const EdgeInsets.all(NoctaliaMetrics.spaceMd),
          decoration: BoxDecoration(
            color: c.cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.cardBorder, width: 1),
          ),
          child: AnimatedBuilder(
            animation: _idle,
            builder: (_, _) => CustomPaint(
              painter: NoctaliaWaveformPainter(
                bands: _bands,
                phase: _idle.value,
                accent: c.accent,
                live: playing,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ],
    );
  }

  TextStyle _timeStyle(NoctaliaColors c) => TextStyle(
    fontSize: NoctaliaMetrics.fontMini,
    color: c.textFaint,
    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    decoration: TextDecoration.none,
  );

  String _duration(Duration value) {
    final total = value.inSeconds;
    final minutes = (total ~/ 60).toString().padLeft(2, '0');
    final seconds = (total % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}

class _AlbumArt extends StatelessWidget {
  const _AlbumArt({required this.services, required this.artUrl});

  final ShellServices services;
  final String artUrl;

  @override
  Widget build(BuildContext context) {
    final c = NoctaliaColors.of(context);
    final path = artUrl.startsWith('file://')
        ? Uri.parse(artUrl).toFilePath()
        : artUrl;
    Widget fallback = Container(
      width: 74,
      height: 74,
      decoration: BoxDecoration(
        color: c.accent.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Center(
        child: BarGlyph(KitIcons.capsuleFill, size: 28, color: c.accent),
      ),
    );
    if (path.isEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: 74,
        height: 74,
        child: Consumer(
          builder: (context, ref, _) {
            final bytes = ref.watch(services.imageBytes(path)).value;
            if (bytes == null || bytes.isEmpty) return fallback;
            return Image.memory(
              bytes,
              fit: BoxFit.cover,
              gaplessPlayback: true,
            );
          },
        ),
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.color, required this.progress});

  final NoctaliaColors color;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: SizedBox(
        height: 6,
        child: Stack(
          children: <Widget>[
            Container(color: color.text.withValues(alpha: 0.12)),
            TweenAnimationBuilder<double>(
              tween: Tween<double>(end: progress),
              duration: NoctaliaMetrics.normal,
              curve: NoctaliaMetrics.spatial,
              builder: (_, value, _) => FractionallySizedBox(
                widthFactor: value,
                child: Container(color: color.accent),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TransportButton extends StatelessWidget {
  const _TransportButton({
    required this.icon,
    required this.color,
    this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final NoctaliaColors color;
  final VoidCallback? onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final size = primary ? 46.0 : 36.0;
    final enabled = onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: primary
                ? color.accent
                : color.surface.withValues(alpha: 0.7),
            shape: BoxShape.circle,
            border: Border.all(
              color: primary
                  ? color.accent.withValues(alpha: 0.6)
                  : color.cardBorder,
            ),
          ),
          child: Center(
            child: BarGlyph(
              icon,
              size: primary ? 20 : 16,
              color: primary
                  ? color.onAccent
                  : enabled
                  ? color.text
                  : color.textFaint,
            ),
          ),
        ),
      ),
    );
  }
}

class _IdleCard extends StatelessWidget {
  const _IdleCard({required this.color, required this.zh});

  final NoctaliaColors color;
  final bool zh;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 40),
      decoration: BoxDecoration(
        color: color.cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.cardBorder, width: 1),
      ),
      child: Column(
        children: <Widget>[
          BarGlyph(KitIcons.playFill, size: 34, color: color.textFaint),
          const SizedBox(height: NoctaliaMetrics.spaceMd),
          Text(
            zh ? '没有正在播放的媒体' : 'Nothing playing',
            style: TextStyle(
              fontSize: NoctaliaMetrics.fontCaption,
              color: color.textMuted,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }
}

/// Live FFT bar spectrum with a mirrored glow floor.
class NoctaliaSpectrumPainter extends CustomPainter {
  const NoctaliaSpectrumPainter({
    required this.bands,
    required this.phase,
    required this.accent,
    required this.secondary,
    required this.track,
    required this.live,
  });

  final List<double> bands;
  final double phase;
  final Color accent;
  final Color secondary;
  final Color track;
  final bool live;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final count = bands.length >= 4 ? bands.length : 16;
    final gap = 3.0;
    final barWidth = math.max(2.0, (size.width - gap * (count - 1)) / count);
    final paint = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < count; i++) {
      final raw = i < bands.length ? bands[i].clamp(0.0, 1.0) : 0.0;
      final idle =
          0.12 +
          0.16 *
              (0.5 + 0.5 * math.sin(phase * 2 * math.pi + i * 0.6)).clamp(
                0.0,
                1.0,
              );
      final level = live ? math.max(raw, idle * 0.5) : idle;
      final h = math.max(2.0, size.height * level);
      final x = i * (barWidth + gap);
      final rect = Rect.fromLTWH(x, size.height - h, barWidth, h);
      final color = Color.lerp(accent, secondary, i / count)!;
      paint.color = color.withValues(alpha: 0.95);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(barWidth / 2)),
        paint,
      );
      paint.color = color.withValues(alpha: 0.18);
      canvas.drawRect(
        Rect.fromLTWH(x, size.height - h * 0.32, barWidth, h * 0.32),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(NoctaliaSpectrumPainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.live != live ||
      oldDelegate.accent != accent ||
      oldDelegate.secondary != secondary ||
      !_sameBands(oldDelegate.bands, bands);

  bool _sameBands(List<double> a, List<double> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Smooth composite sine waveform driven by the live band energy.
class NoctaliaWaveformPainter extends CustomPainter {
  const NoctaliaWaveformPainter({
    required this.bands,
    required this.phase,
    required this.accent,
    required this.live,
  });

  final List<double> bands;
  final double phase;
  final Color accent;
  final bool live;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final energy = bands.isEmpty
        ? 0.25
        : (bands.reduce((a, b) => a + b) / bands.length).clamp(0.0, 1.0);
    final amplitude = size.height * (live ? 0.20 + 0.28 * energy : 0.16);
    final mid = size.height / 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..color = accent;
    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..color = accent.withValues(alpha: 0.18);
    final path = Path();
    final glowPath = Path();
    const steps = 64;
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final x = t * size.width;
      final wave =
          math.sin(t * 2 * math.pi * 3 + phase * 2 * math.pi) * 0.6 +
          math.sin(t * 2 * math.pi * 5 + phase * 4 * math.pi) * 0.4;
      final y = mid - wave * amplitude;
      if (i == 0) {
        path.moveTo(x, y);
        glowPath.moveTo(x, y);
      } else {
        path.lineTo(x, y);
        glowPath.lineTo(x, y);
      }
    }
    canvas.drawPath(glowPath, glow);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(NoctaliaWaveformPainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.live != live ||
      oldDelegate.accent != accent ||
      !_sameBands(oldDelegate.bands, bands);

  bool _sameBands(List<double> a, List<double> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
