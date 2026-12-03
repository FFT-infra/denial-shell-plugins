import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, TileMode;

import 'package:denial_flutter_sdk/system_services.dart'
    show MprisPlaybackState;
import 'package:denial_shell_kit/kit_motion.dart';
import 'package:denial_shell_kit/kit_springs.dart';
import 'package:denial_shell_kit/kit_cached_vector.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:denial_design/kit_glyphs.dart' show AnimatedPlayPauseGlyph;
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_services/media_art.dart';
import 'island_cards.dart' show IslandRoundButton;
import 'island_motion.dart';
import 'island_skin.dart';
import 'package:denial_design/mac_kit.dart' show Pressable, macBlue;

const Color _green = Color(0xff30d158);

class IslandCover extends StatelessWidget {
  const IslandCover({
    required this.url,
    required this.size,
    required this.radius,
    this.paused = false,
    super.key,
  });

  final String url;
  final double size;
  final double radius;

  /// When true, softly shrinks and dims the cover artwork like macOS/iOS
  /// Dynamic Island paused playback.
  final bool paused;

  @override
  Widget build(BuildContext context) {
    final skin = IslandSkin.of(context);
    final reduced = KitMotion.reduced(context);
    final duration = reduced
        ? Duration.zero
        : KitMotion.duration(context, const Duration(milliseconds: 280));
    // A new track's cover takes the old one's place: the old one draws
    // back and the new one comes up from small, on the look's own curve.
    return SizedBox.square(
      dimension: size,
      child: AnimatedScale(
        scale: paused ? 0.86 : 1.0,
        duration: duration,
        curve: Curves.easeOutCubic,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            IslandSwap(
              shrink: 0.35,
              child: MediaArtwork(
                key: ValueKey<String>(url),
                url: url,
                size: size,
                radius: radius,
                fallback: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    color: skin.plate,
                    borderRadius: BorderRadius.circular(radius),
                  ),
                  child: BarGlyph(
                    BarIcons.playFill,
                    size: size * 0.45,
                    color: skin.dim,
                  ),
                ),
              ),
            ),
            IgnorePointer(
              child: AnimatedOpacity(
                opacity: paused ? 0.26 : 0.0,
                duration: duration,
                curve: Curves.easeOutCubic,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xff000000),
                    borderRadius: BorderRadius.circular(radius),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bars that move while something plays and rest as dots when it does not.
/// The ticker only runs while playing (and never under reduced motion).
class IslandEqualizer extends StatefulWidget {
  const IslandEqualizer({
    required this.playing,
    this.bars = 4,
    this.height = 14,
    this.colour,
    super.key,
  });

  /// The bars' colour; the skin's ink unless given.
  final Color? colour;
  final bool playing;
  final int bars;
  final double height;

  @override
  State<IslandEqualizer> createState() => _IslandEqualizerState();
}

class _IslandEqualizerState extends State<IslandEqualizer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: KitMotion.now.scaled(KitMotion.wave),
  );
  Timer? _settleStop;
  bool _reduced = false;

  static const List<double> _rates = <double>[3, 5, 2, 4, 3, 5];
  static const List<double> _harmonics = <double>[5, 3, 7, 2, 6, 4];
  static const List<double> _phases = <double>[0, 1.7, 0.9, 2.6, 0.4, 2.1];

  /// A repeat keeps the period it started with, so a speed change re-arms the
  /// running controller from its current value instead of restarting it.
  void _repace() {
    _controller.duration = KitMotion.now.scaled(KitMotion.wave);
    if (_controller.isAnimating && !_reduced) _controller.repeat();
  }

  void _syncTicker() {
    _settleStop?.cancel();
    if (_reduced) {
      if (_controller.isAnimating) _controller.stop();
      return;
    }
    if (widget.playing) {
      if (!_controller.isAnimating) _controller.repeat();
    } else if (_controller.isAnimating) {
      // Keep the wave gliding smoothly while `Sprung(target: 0)` eases the bars
      // down into resting dots instead of freezing stiffly mid-stride.
      _settleStop = Timer(const Duration(milliseconds: 360), () {
        if (mounted && !widget.playing) _controller.stop();
      });
    }
  }

  @override
  void initState() {
    super.initState();
    kitSpeed.addListener(_repace);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = KitMotion.reduced(context);
    _syncTicker();
  }

  @override
  void dispose() {
    _settleStop?.cancel();
    kitSpeed.removeListener(_repace);
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(IslandEqualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.playing == oldWidget.playing) return;
    _syncTicker();
  }

  @override
  Widget build(BuildContext context) {
    const bar = 2.2;
    const gap = 2.2;
    final skin = IslandSkin.of(context);
    final feel = IslandFeel.of(skin.style);
    final colour = widget.colour ?? skin.ink;
    final width = widget.bars * bar + (widget.bars - 1) * gap;
    return SizedBox(
      width: width,
      height: widget.height,
      // Single CustomPaint pass with crisp gradient pill bars; zero ticker
      // activity when paused or under reduced motion.
      child: Sprung(
        target: widget.playing ? 1 : 0,
        tuning: feel.level,
        builder: (context, energy, _) => CustomPaint(
          size: Size(width, widget.height),
          painter: _EqualizerPainter(
            phaseListenable: _controller,
            energy: energy.clamp(0.0, 1.15),
            bars: widget.bars,
            barWidth: bar,
            gap: gap,
            colour: colour,
            cornerRadius: skin.corner(bar / 2, bar),
            reduced: _reduced,
            rates: _rates,
            harmonics: _harmonics,
            phases: _phases,
          ),
        ),
      ),
    );
  }
}

class _EqualizerPainter extends CustomPainter {
  _EqualizerPainter({
    required this.phaseListenable,
    required this.energy,
    required this.bars,
    required this.barWidth,
    required this.gap,
    required this.colour,
    required this.cornerRadius,
    required this.reduced,
    required this.rates,
    required this.harmonics,
    required this.phases,
  }) : super(repaint: phaseListenable);

  final Animation<double> phaseListenable;
  final double energy;
  final int bars;
  final double barWidth;
  final double gap;
  final Color colour;
  final double cornerRadius;
  final bool reduced;
  final List<double> rates;
  final List<double> harmonics;
  final List<double> phases;

  @override
  void paint(Canvas canvas, Size size) {
    final topColor = Color.lerp(colour, const Color(0xffffffff), 0.22)!;
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[topColor, colour],
      ).createShader(Offset.zero & size);
    final phase = phaseListenable.value * math.pi * 2;
    final radius = Radius.circular(cornerRadius);
    for (var i = 0; i < bars; i++) {
      final double amp;
      if (reduced) {
        // Static balanced bars under reduced motion.
        amp = const <double>[0.45, 0.85, 0.62, 0.92, 0.54, 0.72][i % 6];
      } else {
        final w1 = math.sin(phase * rates[i % 6] + phases[i % 6]);
        final w2 = math.sin(phase * harmonics[i % 6] + phases[(i + 2) % 6]);
        amp = 0.5 + 0.5 * (0.65 * w1 + 0.35 * w2);
      }
      final h = math.max(
        barWidth,
        barWidth + (size.height - barWidth) * energy * (0.18 + 0.82 * amp),
      );
      final left = i * (barWidth + gap);
      final top = (size.height - h) / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(left, top, barWidth, h), radius),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_EqualizerPainter old) =>
      old.energy != energy ||
      old.bars != bars ||
      old.barWidth != barWidth ||
      old.gap != gap ||
      old.colour != colour ||
      old.cornerRadius != cornerRadius ||
      old.reduced != reduced;
}

class IslandLevel extends StatelessWidget {
  const IslandLevel({
    required this.level,
    this.height = 6,
    this.colour,
    this.edgeBump = 0,
    this.edgeRepaint,
    this.edgeBumpOf,
    super.key,
  });

  final double level;
  final double height;

  /// The fill's colour; the skin's ink unless given.
  final Color? colour;

  /// Static elastic boundary stretch (-1 at 0%, +1 at 100%).
  final double edgeBump;

  /// Optional live spring listenable so boundary squash/stretch animates even
  /// when the surrounding HUD face is built once outside the spring builder.
  final Listenable? edgeRepaint;
  final double Function()? edgeBumpOf;

  @override
  Widget build(BuildContext context) {
    final skin = IslandSkin.of(context);
    final radius = BorderRadius.circular(skin.corner(height / 2, height));
    final fill = colour ?? skin.ink;
    final bar = LayoutBuilder(
      builder: (context, constraints) => Container(
        height: height,
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(color: skin.faint, borderRadius: radius),
        // The fill follows its level on a spring, so a level that keeps
        // changing is one motion and not a run of restarted eases.
        child: Sprung(
          target: level.clamp(0.0, 1.0),
          tuning: IslandFeel.of(skin.style).level,
          builder: (context, shown, _) {
            final v = shown.clamp(0.0, 1.0);
            final fillW = constraints.maxWidth * v;
            return Container(
              width: fillW <= 0.5 ? 0.0 : fillW,
              height: height,
              decoration: BoxDecoration(
                color: fillW <= 0.5 ? const Color(0x00000000) : fill,
                borderRadius: radius,
              ),
            );
          },
        ),
      ),
    );
    // The outer pill already applies elastic boundary lean and squash on 0%/100%
    // hits; avoid stacking a second transform distortion onto the level track.
    return bar;
  }
}

/// A battery drawn to the level: body, cap, fill, and a bolt while charging.
class BatteryGlyph extends StatelessWidget {
  const BatteryGlyph({
    required this.level,
    required this.colour,
    this.charging = false,
    this.width = 25,
    this.fill,
    super.key,
  });

  final double level;
  final Color colour;
  final bool charging;
  final double width;

  /// Colour of the charge inside; defaults to [colour].
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final weight = KitStyle.of(context).look.iconWeight;
    final fillColour = fill ?? colour;
    final bucketLevel = (level.clamp(0.0, 1.0) * 100).round();
    return KitCachedVector(
      cacheKey: (
        'battery_glyph',
        bucketLevel,
        colour.toARGB32(),
        fillColour.toARGB32(),
        charging,
        (weight * 100).round(),
      ),
      width: width,
      height: width * 0.48,
      painter: _BatteryPainter(level, colour, fillColour, charging, weight),
    );
  }
}

class _BatteryPainter extends CustomPainter {
  const _BatteryPainter(
    this.level,
    this.colour,
    this.fill,
    this.charging,
    this.weight,
  );

  final double level;
  final Color colour;
  final Color fill;
  final bool charging;
  final double weight;

  @override
  void paint(Canvas canvas, Size size) {
    // The bolt is cut out of the charge with dstOut, which would otherwise
    // eat into whatever the battery is drawn over.
    if (charging) canvas.saveLayer(Offset.zero & size, Paint());
    final cap = size.width * 0.07;
    final body = Rect.fromLTWH(
      0.5,
      0.5,
      size.width - cap - 1.5,
      size.height - 1,
    );
    final radius = Radius.circular(size.height * 0.28);
    canvas.drawRRect(
      RRect.fromRectAndRadius(body, radius),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1 * weight
        ..color = colour.withValues(alpha: 0.5),
    );
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(
          size.width - cap,
          size.height * 0.32,
          cap,
          size.height * 0.36,
        ),
        topRight: Radius.circular(cap),
        bottomRight: Radius.circular(cap),
      ),
      Paint()..color = colour.withValues(alpha: 0.5),
    );
    final inner = body.deflate(1.6);
    final charge = Rect.fromLTWH(
      inner.left,
      inner.top,
      math.max(2, inner.width * level.clamp(0.0, 1.0)),
      inner.height,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(charge, Radius.circular(size.height * 0.16)),
      Paint()..color = fill,
    );
    if (!charging) return;
    final c = body.center;
    final s = size.height * 0.42;
    final bolt = Path()
      ..moveTo(c.dx + s * 0.25, c.dy - s)
      ..lineTo(c.dx - s * 0.6, c.dy + s * 0.12)
      ..lineTo(c.dx - s * 0.05, c.dy + s * 0.12)
      ..lineTo(c.dx - s * 0.25, c.dy + s)
      ..lineTo(c.dx + s * 0.6, c.dy - s * 0.12)
      ..lineTo(c.dx + s * 0.05, c.dy - s * 0.12)
      ..close();
    canvas.drawPath(
      bolt,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xff000000)
        ..blendMode = BlendMode.dstOut,
    );
    canvas.drawPath(bolt, Paint()..color = colour);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BatteryPainter old) =>
      old.level != level ||
      old.colour != colour ||
      old.fill != fill ||
      old.charging != charging ||
      old.weight != weight;
}

String _clock(Duration value) {
  final total = value.inSeconds.clamp(0, 359999);
  return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
}

class _Control extends StatefulWidget {
  const _Control(
    this.icon,
    this.size,
    this.onTap, {
    this.enabled = true,
    this.plate = false,
    this.nudgeX = 0.0,
    this.customChild,
  });

  final IconData icon;
  final double size;
  final VoidCallback onTap;
  final bool enabled;

  /// The main control sits on a plate.
  final bool plate;

  /// Optional directional SF-Symbols bounce offset on tap (-1 left, +1 right).
  final double nudgeX;

  /// Optional animated glyph replacing the static [BarGlyph] (e.g. play/pause).
  final Widget? customChild;

  @override
  State<_Control> createState() => _ControlState();
}

class _ControlState extends State<_Control>
    with SingleTickerProviderStateMixin {
  late final AnimationController _kick = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );

  @override
  void dispose() {
    _kick.dispose();
    super.dispose();
  }

  void _handleTap() {
    if (widget.nudgeX != 0.0 && !KitMotion.reduced(context)) {
      _kick.forward(from: 0.0);
    }
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final skin = IslandSkin.of(context);
    final extent = widget.plate ? 46.0 : 42.0;
    final glyph =
        widget.customChild ??
        IslandSwap(
          shrink: 0.5,
          child: BarGlyph(
            widget.icon,
            key: ValueKey<int>(widget.icon.codePoint),
            size: widget.size,
            color: skin.ink.withValues(alpha: widget.enabled ? 1 : 0.3),
          ),
        );
    return Pressable(
      onTap: widget.enabled ? _handleTap : null,
      scale: 0.86,
      child: Container(
        width: extent,
        height: extent,
        alignment: Alignment.center,
        decoration: widget.plate
            ? BoxDecoration(color: skin.plate, borderRadius: skin.disc(extent))
            : null,
        child: widget.nudgeX == 0.0
            ? glyph
            : AnimatedBuilder(
                animation: _kick,
                builder: (context, child) {
                  final env = math.sin(_kick.value * math.pi);
                  return Transform.translate(
                    offset: Offset(widget.nudgeX * env * 3.5, 0),
                    child: child,
                  );
                },
                child: glyph,
              ),
      ),
    );
  }
}

/// Now Playing, opened: the cover (drawn by the island so it can travel from
/// the pill), title and artist, the elapsed bar, the transport, and where
/// the sound comes from and goes to.
///
/// Expanded media card with optional MPRIS seek interaction.
class IslandMediaCard extends StatelessWidget {
  const IslandMediaCard({
    required this.playback,
    required this.onPrevious,
    required this.onPlayPause,
    required this.onNext,
    required this.coverSlot,
    required this.padding,
    required this.nothing,
    this.onSeek,
    this.turn = 1,
    this.subline,
    this.output = '',
    this.outputIcon,
    this.onSwitchOutput,
    this.coverRepaint,
    this.showInlineCover,
    super.key,
  });

  final MprisPlaybackState? playback;
  final VoidCallback onPrevious;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;
  final ValueChanged<Duration>? onSeek;
  final double coverSlot;
  final double padding;
  final String nothing;

  /// Which way the track last changed: 1 forward, -1 back. The new title
  /// comes in from that side.
  final int turn;

  /// A second line under the title, shown in the artist's place whenever
  /// its source has one.
  final ValueListenable<String?>? subline;

  /// The output the sound plays on, when the shell knows it.
  final String output;
  final IconData? outputIcon;

  /// Cycles to the next available audio output device when tapped.
  final VoidCallback? onSwitchOutput;

  /// Optional repaint source & predicate for rendering the inline [IslandCover]
  /// once the island open/close hero cover flight has settled, so horizontal
  /// page swipes transition the cover cleanly with the card.
  final Listenable? coverRepaint;
  final bool Function()? showInlineCover;

  Widget _second(IslandSkin skin, String artist) {
    Widget line(String text, {bool sung = false}) => Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: BarType.islandCaption.copyWith(
        fontSize: 13,
        color: sung ? skin.ink.withValues(alpha: 0.86) : skin.dim,
      ),
    );
    final source = subline;
    if (source == null) return line(artist);
    return ValueListenableBuilder<String?>(
      valueListenable: source,
      builder: (context, value, _) {
        final sung = value != null && value.isNotEmpty;
        final text = sung ? value : artist;
        return IslandSwap(
          from: const Offset(0, 1),
          distance: 6,
          alignment: Alignment.centerLeft,
          child: KeyedSubtree(
            key: ValueKey<String>(text),
            child: line(text, sung: sung),
          ),
        );
      },
    );
  }

  Widget _chip(IslandSkin skin, IconData? icon, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      if (icon != null) ...<Widget>[
        BarGlyph(icon, size: 11, color: skin.dim),
        const SizedBox(width: 5),
      ],
      Flexible(
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: BarType.islandCaption.copyWith(color: skin.dim),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final skin = IslandSkin.of(context);
    final state = playback;
    final playing = state?.playing ?? false;
    final length = state?.length ?? Duration.zero;
    final position = state?.positionAt(DateTime.now()) ?? Duration.zero;
    final progress = length <= Duration.zero
        ? 0.0
        : (position.inMilliseconds / length.inMilliseconds).clamp(0.0, 1.0);
    final title = state != null && state.title.isNotEmpty
        ? state.title
        : nothing;
    final artist = state == null
        ? ''
        : (state.artists.isEmpty ? state.album : state.artistLabel);
    final player = state?.identity ?? '';
    final time = BarType.islandCaption.copyWith(
      fontSize: 10,
      fontWeight: FontWeight.w500,
      color: skin.dim,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    final artUrl = state?.artUrl ?? '';
    final fallbackTone = skin.tone(skin.ink);
    return MediaArtAccentBuilder(
      url: artUrl,
      fallback: fallbackTone,
      builder: (context, artAccent, hasArtColor) {
        final eqColor = hasArtColor ? artAccent : fallbackTone;
        final artProvider = mediaArtImageProvider(artUrl);
        final reduced = KitMotion.reduced(context);
        final glowDuration = reduced
            ? Duration.zero
            : KitMotion.duration(context, const Duration(milliseconds: 360));
        final inlineCoverSlot = coverRepaint != null && showInlineCover != null
            ? AnimatedBuilder(
                animation: coverRepaint!,
                builder: (context, _) => SizedBox(
                  width: coverSlot + 14,
                  child: showInlineCover!()
                      ? Align(
                          alignment: Alignment.centerLeft,
                          child: IslandCover(
                            url: artUrl,
                            size: coverSlot,
                            radius: skin.corner(14, coverSlot),
                            paused: !playing,
                          ),
                        )
                      : null,
                ),
              )
            : SizedBox(width: coverSlot + 14);
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            // Guard-7-safe foreground 2× blurred ambient artwork glow
            // (zero BackdropFilter): 32×32 decoded thumbnail blurred once inside
            // RepaintBoundary and faded smoothly on play/pause.
            if (artProvider != null)
              IgnorePointer(
                child: RepaintBoundary(
                  child: AnimatedOpacity(
                    opacity: playing ? 0.44 : 0.0,
                    duration: glowDuration,
                    curve: Curves.easeOutCubic,
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (bounds) => const RadialGradient(
                        center: Alignment(-0.74, -0.34),
                        radius: 1.18,
                        colors: <Color>[
                          Color(0xffffffff),
                          Color(0x70ffffff),
                          Color(0x00ffffff),
                        ],
                        stops: <double>[0.0, 0.46, 1.0],
                      ).createShader(bounds),
                      child: Transform.scale(
                        scale: 2.0,
                        alignment: const Alignment(-0.74, -0.34),
                        child: ImageFiltered(
                          imageFilter: ImageFilter.blur(
                            sigmaX: 18,
                            sigmaY: 18,
                            tileMode: TileMode.decal,
                          ),
                          child: Image(
                            image: ResizeImage.resizeIfNeeded(
                              32,
                              32,
                              artProvider,
                            ),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              )
            else if (hasArtColor)
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(-0.76, -0.32),
                      radius: 1.25,
                      colors: <Color>[
                        artAccent.withValues(alpha: 0.22),
                        artAccent.withValues(alpha: 0.07),
                        const Color(0x00000000),
                      ],
                      stops: const <double>[0.0, 0.52, 1.0],
                    ),
                  ),
                ),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(padding, padding, padding, 14),
              child: Column(
                children: <Widget>[
                  SizedBox(
                    height: coverSlot,
                    child: Row(
                      children: <Widget>[
                        inlineCoverSlot,
                        Expanded(
                          child: IslandSwap(
                            from: Offset(turn.toDouble(), 0),
                            distance: 14,
                            alignment: Alignment.centerLeft,
                            child: Column(
                              key: ValueKey<String>('$title\n$artist'),
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: BarType.islandTitle.copyWith(
                                    fontSize: 16,
                                    color: skin.ink,
                                  ),
                                ),
                                if (artist.isNotEmpty || subline != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: _second(skin, artist),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        IslandEqualizer(
                          playing: playing,
                          bars: 6,
                          height: 22,
                          colour: eqColor,
                        ),
                        const SizedBox(width: 4),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _IslandMediaSeekRow(
                    length: length,
                    position: position,
                    progress: progress,
                    timeStyle: time,
                    colour: eqColor,
                    onSeek: onSeek,
                  ),
                  const Spacer(),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: player.isEmpty
                              ? null
                              : _chip(skin, BarIcons.playFill, player),
                        ),
                      ),
                      _Control(
                        BarIcons.backward,
                        20,
                        onPrevious,
                        enabled: state?.canGoPrevious ?? false,
                        nudgeX: -1.0,
                      ),
                      const SizedBox(width: 14),
                      _Control(
                        playing ? BarIcons.pauseFill : BarIcons.playFill,
                        22,
                        onPlayPause,
                        enabled: state?.available ?? false,
                        plate: true,
                        customChild: AnimatedPlayPauseGlyph(
                          playing: playing,
                          size: 20,
                          color: skin.ink.withValues(
                            alpha: (state?.available ?? false) ? 1 : 0.3,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      _Control(
                        BarIcons.forward,
                        20,
                        onNext,
                        enabled: state?.canGoNext ?? false,
                        nudgeX: 1.0,
                      ),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: output.isEmpty
                              ? null
                              : onSwitchOutput == null
                              ? _chip(skin, outputIcon, output)
                              : Pressable(
                                  onTap: onSwitchOutput,
                                  scale: 0.92,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: skin.plate,
                                      borderRadius: skin.disc(22),
                                    ),
                                    child: _chip(skin, outputIcon, output),
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _IslandMediaSeekRow extends StatefulWidget {
  const _IslandMediaSeekRow({
    required this.length,
    required this.position,
    required this.progress,
    required this.timeStyle,
    required this.colour,
    this.onSeek,
  });

  final Duration length;
  final Duration position;
  final double progress;
  final TextStyle timeStyle;
  final Color colour;
  final ValueChanged<Duration>? onSeek;

  @override
  State<_IslandMediaSeekRow> createState() => _IslandMediaSeekRowState();
}

class _IslandMediaSeekRowState extends State<_IslandMediaSeekRow> {
  double? _scrubFraction;

  double _fractionFor(double dx, double width) =>
      width <= 0 ? 0.0 : (dx / width).clamp(0.0, 1.0);

  void _commit(double fraction) {
    final onSeek = widget.onSeek;
    if (onSeek == null || widget.length <= Duration.zero) return;
    final us = (widget.length.inMicroseconds * fraction).round();
    onSeek(Duration(microseconds: us));
  }

  @override
  Widget build(BuildContext context) {
    final canSeek = widget.onSeek != null && widget.length > Duration.zero;
    final shownFraction = _scrubFraction ?? widget.progress;
    final shownPos = _scrubFraction == null
        ? widget.position
        : Duration(
            microseconds: (widget.length.inMicroseconds * shownFraction)
                .round(),
          );
    final levelBar = IslandLevel(
      level: shownFraction,
      height: _scrubFraction != null ? 7 : 5,
      colour: widget.colour,
    );
    return Row(
      children: <Widget>[
        SizedBox(
          width: 36,
          child: Text(_clock(shownPos), style: widget.timeStyle),
        ),
        Expanded(
          child: !canSeek
              ? levelBar
              : LayoutBuilder(
                  builder: (context, constraints) => MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) => setState(
                        () => _scrubFraction = _fractionFor(
                          d.localPosition.dx,
                          constraints.maxWidth,
                        ),
                      ),
                      onTapUp: (d) {
                        final f = _fractionFor(
                          d.localPosition.dx,
                          constraints.maxWidth,
                        );
                        setState(() => _scrubFraction = null);
                        _commit(f);
                      },
                      onTapCancel: () => setState(() => _scrubFraction = null),
                      onHorizontalDragStart: (d) => setState(
                        () => _scrubFraction = _fractionFor(
                          d.localPosition.dx,
                          constraints.maxWidth,
                        ),
                      ),
                      onHorizontalDragUpdate: (d) => setState(
                        () => _scrubFraction = _fractionFor(
                          d.localPosition.dx,
                          constraints.maxWidth,
                        ),
                      ),
                      onHorizontalDragEnd: (_) {
                        final f = _scrubFraction;
                        setState(() => _scrubFraction = null);
                        if (f != null) _commit(f);
                      },
                      onHorizontalDragCancel: () =>
                          setState(() => _scrubFraction = null),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: levelBar,
                      ),
                    ),
                  ),
                ),
        ),
        SizedBox(
          width: 40,
          child: Text(
            widget.length > Duration.zero
                ? '−${_clock(widget.length - shownPos)}'
                : '',
            textAlign: TextAlign.right,
            style: widget.timeStyle,
          ),
        ),
      ],
    );
  }
}

/// A notification, opened: who it is from, what it says, and the answers
/// it offers.
class IslandNoticeCard extends StatelessWidget {
  const IslandNoticeCard({
    required this.icon,
    required this.app,
    required this.summary,
    required this.body,
    required this.onOpen,
    required this.onDismiss,
    this.actions = const <(String, VoidCallback)>[],
    super.key,
  });

  /// The card's height without, and with, a row of answers.
  static const double plain = 96;
  static const double answered = 140;

  final Widget icon;
  final String app;
  final String summary;
  final String body;
  final VoidCallback? onOpen;
  final VoidCallback? onDismiss;

  /// The notification's own actions, by label.
  final List<(String, VoidCallback)> actions;

  @override
  Widget build(BuildContext context) {
    final skin = IslandSkin.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 16, 16),
        child: Column(
          children: <Widget>[
            Expanded(
              child: Row(
                children: <Widget>[
                  SizedBox(width: 44, height: 44, child: icon),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        if (app.isNotEmpty && summary.isNotEmpty)
                          Text(
                            app,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BarType.islandCaption.copyWith(
                              color: skin.dim,
                            ),
                          ),
                        Text(
                          summary.isEmpty ? app : summary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BarType.islandTitle.copyWith(color: skin.ink),
                        ),
                        if (body.isNotEmpty)
                          Text(
                            body,
                            maxLines: app.isNotEmpty && summary.isNotEmpty
                                ? 1
                                : 2,
                            overflow: TextOverflow.ellipsis,
                            style: BarType.islandCaption.copyWith(
                              fontSize: 12,
                              color: skin.dim,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  IslandRoundButton(
                    icon: BarIcons.xmark,
                    size: 28,
                    onTap: onDismiss,
                  ),
                ],
              ),
            ),
            if (actions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: <Widget>[
                    for (final (index, action) in actions.indexed) ...<Widget>[
                      if (index > 0) const SizedBox(width: 8),
                      Expanded(
                        child: Pressable(
                          onTap: action.$2,
                          scale: Pressable.large,
                          child: Container(
                            height: 32,
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: index == 0
                                  ? skin.tone(macBlue).withValues(alpha: 0.26)
                                  : skin.plate,
                              borderRadius: skin.disc(32),
                              border: index == 0
                                  ? Border.all(
                                      color: skin
                                          .tone(macBlue)
                                          .withValues(alpha: 0.42),
                                      width: 0.75,
                                    )
                                  : null,
                            ),
                            child: Text(
                              action.$1,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BarType.islandLabel.copyWith(
                                color: skin.ink,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class IslandChargeCard extends StatelessWidget {
  const IslandChargeCard({
    required this.percent,
    required this.plugged,
    required this.label,
    this.detail = '',
    super.key,
  });

  final int percent;
  final bool plugged;
  final String label;

  /// How long until it is full, or empty, when the battery says.
  final String detail;

  @override
  Widget build(BuildContext context) {
    final skin = IslandSkin.of(context);
    final colour = plugged ? skin.tone(_green, meaning: true) : skin.ink;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: BarType.islandCaption.copyWith(
                    fontSize: 12,
                    color: skin.dim,
                  ),
                ),
                Text(
                  '$percent%',
                  style: BarType.display.copyWith(
                    fontSize: 34,
                    height: 1.15,
                    color: colour,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
                if (detail.isNotEmpty)
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.islandCaption.copyWith(
                      fontSize: 12,
                      color: skin.dim,
                    ),
                  ),
              ],
            ),
          ),
          BatteryGlyph(
            level: percent / 100,
            colour: colour,
            charging: plugged,
            width: 72,
          ),
        ],
      ),
    );
  }
}
