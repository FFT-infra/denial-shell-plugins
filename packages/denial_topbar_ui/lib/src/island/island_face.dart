import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:denial_design/kit_glyphs.dart'
    show AnimatedBrightnessGlyph, AnimatedVolumeGlyph;
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_flutter_sdk/input.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_sdk/system.dart' show BatteryStatus;
import 'package:denial_services/media_art.dart' show MediaArtAccentBuilder;
import 'package:flutter/widgets.dart';

import '../bar_settings.dart';
import '../l10n.dart';
import 'island_cards.dart';
import 'island_hud_controller.dart';
import 'island_motion.dart';
import 'island_parts.dart';
import 'island_skin.dart';
import 'island_timer.dart';

final String _islandNotchHost = () {
  final user = Platform.environment['USER'] ?? 'user';
  final host = Platform.localHostname;
  return host.isEmpty ? user : '$user@$host';
}();

String resolveIslandNotchText(BarSettings settings) {
  final custom = settings.islandNotchLabel?.trim();
  return custom != null && custom.isNotEmpty ? custom : _islandNotchHost;
}

String resolveIslandCompactLabel({
  required IslandKind kind,
  required String compactLyric,
  required MprisPlaybackState? playback,
  required DesktopNotification? note,
  required IslandHudController hud,
  required DateTime now,
}) => switch (kind) {
  IslandKind.media => compactLyric,
  IslandKind.track => playback?.title ?? '',
  IslandKind.notice => (note?.summary ?? '').replaceAll('\n', ' '),
  IslandKind.status => hud.statusLabel,
  IslandKind.timer => clockSpan(islandTimer.remaining(now)),
  IslandKind.recording => clockSpan(now.difference(hud.recordingSince ?? now)),
  _ => '',
};

double measureIslandText(BuildContext context, String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    maxLines: 1,
    textDirection: Directionality.of(context),
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

double computeIslandCompactWidth(
  BuildContext context, {
  required IslandKind kind,
  required String label,
  required double rest,
  required BarSettings settings,
  required bool hasWorkspace,
  required double workspaceWidth,
  required bool notch,
  required String statusDetail,
  String compactLyric = '',
}) => switch (kind) {
  IslandKind.home =>
    hasWorkspace
        ? math.max(rest, workspaceWidth + 24)
        : notch
        ? math.max(
            rest,
            (measureIslandText(
                      context,
                      resolveIslandNotchText(settings),
                      BarType.islandLabel,
                    ) +
                    36)
                .clamp(112.0, 210.0),
          )
        : rest,
  // An activity never makes the pill narrower than it rests: on a long
  // pill it shows at the two ends, as beside a camera housing.
  IslandKind.media =>
    compactLyric.isEmpty
        ? math.max(rest, IslandMetrics.media)
        : (measureIslandText(
                    context,
                    compactLyric,
                    BarType.islandLabel.copyWith(fontSize: 11.5),
                  ) +
                  78)
              .clamp(
                math.max(rest, IslandMetrics.media),
                IslandMetrics.textMax + 40,
              ),
  IslandKind.hud => math.max(rest, IslandMetrics.hud),
  IslandKind.charging => math.max(rest, IslandMetrics.charging),
  IslandKind.timer || IslandKind.recording => math.max(
    rest,
    IslandMetrics.timer + (label.length > 5 ? 18 : 0),
  ),
  IslandKind.progress => math.max(rest, IslandMetrics.progress),
  IslandKind.status =>
    (measureIslandText(context, label, BarType.islandLabel) +
            measureIslandText(context, statusDetail, BarType.islandLabel) +
            58)
        .clamp(IslandMetrics.textMin, IslandMetrics.textMax + 40),
  IslandKind.track || IslandKind.notice => (measureIslandText(
            context,
            label,
            BarType.islandLabel,
          ) +
          74)
      .clamp(IslandMetrics.textMin, IslandMetrics.textMax),
};

class IslandNoticeIcon extends StatelessWidget {
  const IslandNoticeIcon({
    required this.services,
    required this.note,
    required this.glyph,
    required this.skin,
    super.key,
  });

  final ShellServices services;
  final DesktopNotification? note;
  final double glyph;
  final IslandSkin skin;

  @override
  Widget build(BuildContext context) {
    final id = note == null
        ? ''
        : (note!.desktopEntry.isNotEmpty ? note!.desktopEntry : note!.appName);
    if (id.isEmpty) {
      return BarGlyph(BarIcons.bellFill, size: glyph, color: skin.ink);
    }
    return services.buildApplicationIcon(context, id);
  }
}

/// The second live activity, rendered as a disc beside the pill.
class IslandActivityBubble extends StatelessWidget {
  const IslandActivityBubble({
    required this.kind,
    required this.height,
    required this.skin,
    required this.playback,
    required this.progress,
    required this.onPick,
    super.key,
  });

  final IslandKind kind;
  final double height;
  final IslandSkin skin;
  final MprisPlaybackState? playback;
  final Map<String, double> progress;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final Widget content = switch (kind) {
      IslandKind.timer => IslandRing(
        value: islandTimerFraction(DateTime.now()),
        colour: skin.tone(macOrange),
        size: height - 12,
        child: BarGlyph(
          BarIcons.timer,
          size: 9,
          color: skin.tone(macOrange),
        ),
      ),
      IslandKind.recording => const IslandPulse(),
      IslandKind.progress => IslandRing(
        value: progress.values.firstOrNull ?? 0,
        colour: skin.tone(macBlue),
        size: height - 12,
      ),
      _ => IslandCover(
        url: playback?.artUrl ?? '',
        size: height - 10,
        radius: skin.corner(5, height - 10),
      ),
    };
    return ShellInputRegion(
      debugLabel: 'denial_topbar.island.second',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPick,
        // The island's body paints the bubble's plate, joined to the pill.
        child: SizedBox.square(
          dimension: height,
          child: Center(child: content),
        ),
      ),
    );
  }
}

/// Renders the compact resting or active pill face for the current [kind].
class IslandCompactFace extends StatelessWidget {
  const IslandCompactFace({
    required this.kind,
    required this.label,
    required this.height,
    required this.skin,
    required this.services,
    required this.notch,
    required this.notchText,
    required this.workspace,
    required this.playback,
    required this.note,
    required this.battery,
    required this.progress,
    required this.hovered,
    required this.hud,
    required this.hudEdgeRepaint,
    required this.hudEdgeBumpOf,
    required this.onStartHudScrub,
    required this.onUpdateHudScrub,
    required this.onEndHudScrub,
    required this.onDismissNotice,
    this.showSpectrum = true,
    super.key,
  });

  final IslandKind? kind;
  final String label;
  final double height;
  final IslandSkin skin;
  final ShellServices services;
  final bool notch;
  final String notchText;
  final Widget? workspace;
  final MprisPlaybackState? playback;
  final DesktopNotification? note;
  final BatteryStatus battery;
  final Map<String, double> progress;
  final bool hovered;
  final IslandHudController hud;
  final Listenable hudEdgeRepaint;
  final double Function() hudEdgeBumpOf;
  final void Function(double dx, double width) onStartHudScrub;
  final void Function(double dx, double width) onUpdateHudScrub;
  final VoidCallback onEndHudScrub;
  final VoidCallback? onDismissNotice;
  final bool showSpectrum;

  @override
  Widget build(BuildContext context) {
    final edge = (height - IslandMetrics.cover) / 2 + 1;
    return switch (kind) {
      null || IslandKind.home => _buildHome(),
      IslandKind.media => _buildMedia(edge),
      IslandKind.track => _buildTrack(edge),
      IslandKind.timer => _buildTimer(),
      IslandKind.recording => _buildRecording(),
      IslandKind.progress => _buildProgress(context),
      IslandKind.status => _buildStatus(),
      IslandKind.hud => _buildHud(),
      IslandKind.charging => _buildCharging(context),
      IslandKind.notice => _buildNotice(),
    };
  }

  Widget _buildHome() {
    if (workspace != null) {
      return Center(child: workspace);
    }
    if (notch) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            notchText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: BarType.islandLabel.copyWith(
              fontSize: 11.5,
              color: skin.ink,
            ),
          ),
        ),
      );
    }
    return const SizedBox.expand();
  }

  Widget _buildMedia(double edge) {
    const gap = SizedBox(width: IslandMetrics.cover + 8);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: edge),
      child: Row(
        children: <Widget>[
          gap,
          if (label.isNotEmpty)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: IslandSwap(
                  from: const Offset(0, 1),
                  distance: 6,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    label,
                    key: ValueKey<String>(label),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.islandLabel.copyWith(
                      fontSize: 11.5,
                      color: skin.ink,
                    ),
                  ),
                ),
              ),
            )
          else
            const Spacer(),
          if (showSpectrum) ...<Widget>[
            MediaArtAccentBuilder(
              url: playback?.artUrl ?? '',
              fallback: skin.tone(skin.ink),
              builder: (_, accent, hasArt) => IslandEqualizer(
                playing: playback?.playing ?? false,
                colour: hasArt ? accent : skin.tone(skin.ink),
              ),
            ),
            const SizedBox(width: 3),
          ],
        ],
      ),
    );
  }

  Widget _buildTrack(double edge) {
    const gap = SizedBox(width: IslandMetrics.cover + 8);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: edge),
      child: Row(
        children: <Widget>[
          gap,
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.islandLabel.copyWith(color: skin.ink),
            ),
          ),
          if (showSpectrum) ...<Widget>[
            const SizedBox(width: 8),
            MediaArtAccentBuilder(
              url: playback?.artUrl ?? '',
              fallback: skin.tone(skin.ink),
              builder: (_, accent, hasArt) => IslandEqualizer(
                playing: playback?.playing ?? false,
                colour: hasArt ? accent : skin.tone(skin.ink),
              ),
            ),
            const SizedBox(width: 3),
          ],
        ],
      ),
    );
  }

  Widget _buildTimer() {
    final colour = islandTimer.paused ? skin.dim : skin.tone(macOrange);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: <Widget>[
          BarGlyph(BarIcons.timer, size: 14, color: colour),
          const Spacer(),
          Text(
            label,
            style: BarType.islandLabel.copyWith(
              color: colour,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecording() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 13),
      child: Row(
        children: <Widget>[
          const IslandPulse(),
          const Spacer(),
          Text(
            label,
            style: BarType.islandLabel.copyWith(
              color: macRed,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgress(BuildContext context) {
    final icon = progress.isEmpty
        ? BarGlyph(BarIcons.arrowDown, size: 12, color: skin.ink)
        : services.buildApplicationIcon(context, progress.keys.first);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9),
      child: Row(
        children: <Widget>[
          SizedBox.square(dimension: 18, child: icon),
          const Spacer(),
          IslandRing(
            value: progress.values.firstOrNull ?? 0,
            colour: skin.tone(macBlue),
          ),
        ],
      ),
    );
  }

  Widget _buildStatus() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: <Widget>[
          BarGlyph(
            hud.statusIcon,
            size: 14,
            color: hud.statusTint ?? skin.ink,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.islandLabel.copyWith(color: skin.ink),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            hud.statusDetail,
            style: BarType.islandLabel.copyWith(color: skin.dim),
          ),
        ],
      ),
    );
  }

  Widget _buildHud() {
    final Widget hudGlyph = hud.hudIsBrightness
        ? AnimatedBrightnessGlyph(
            level: hud.hudLevel,
            size: 16,
            color: skin.ink,
          )
        : AnimatedVolumeGlyph(
            volume: hud.hudLevel,
            muted: hud.hudMuted || hud.hudLevel <= 0.001,
            size: 16,
            color: skin.ink,
          );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 13),
      child: Row(
        children: <Widget>[
          SizedBox(width: 24, child: Center(child: hudGlyph)),
          const SizedBox(width: 8),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) =>
                      onStartHudScrub(d.localPosition.dx, constraints.maxWidth),
                  onTapUp: (_) => onEndHudScrub(),
                  onTapCancel: onEndHudScrub,
                  onHorizontalDragStart: (d) =>
                      onStartHudScrub(d.localPosition.dx, constraints.maxWidth),
                  onHorizontalDragUpdate: (d) => onUpdateHudScrub(
                    d.localPosition.dx,
                    constraints.maxWidth,
                  ),
                  onHorizontalDragEnd: (_) => onEndHudScrub(),
                  onHorizontalDragCancel: onEndHudScrub,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: IslandLevel(
                      level: hud.hudLevel,
                      edgeRepaint: hudEdgeRepaint,
                      edgeBumpOf: hudEdgeBumpOf,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 9),
          // The number rolls the way the level went.
          SizedBox(
            width: 26,
            child: IslandSwap(
              from: Offset(0, hud.hudTurn.toDouble()),
              distance: 7,
              alignment: Alignment.centerRight,
              duration: const Duration(milliseconds: 120),
              reverseDuration: const Duration(milliseconds: 90),
              blurs: false,
              child: Text(
                '${(hud.hudLevel * 100).round()}',
                key: ValueKey<int>((hud.hudLevel * 100).round()),
                textAlign: TextAlign.right,
                style: BarType.islandLabel.copyWith(
                  color: skin.dim,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCharging(BuildContext context) {
    final plugged = hud.wasPlugged ?? false;
    final full = plugged && (battery.capacity ?? 0) >= 100;
    final low = islandIsBatteryLow(plugged, battery.capacity);
    final colour = plugged
        ? const Color(0xff30d158)
        : low
        ? const Color(0xffff453a)
        : skin.ink;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 13),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              context.tr(
                full
                    ? 'Battery Full'
                    : plugged
                    ? 'Charging'
                    : low
                    ? 'Low Battery'
                    : 'On Battery',
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.islandLabel.copyWith(color: skin.ink),
            ),
          ),
          Text(
            '${battery.capacity ?? 0}%',
            style: BarType.islandLabel.copyWith(color: colour),
          ),
          const SizedBox(width: 6),
          BatteryGlyph(
            level: (battery.capacity ?? 0) / 100,
            colour: colour,
            charging: plugged,
            width: 24,
          ),
        ],
      ),
    );
  }

  Widget _buildNotice() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 18,
            height: 18,
            child: IslandNoticeIcon(
              services: services,
              note: note,
              glyph: 12,
              skin: skin,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.islandLabel.copyWith(color: skin.ink),
            ),
          ),
          if (hovered && note != null) ...<Widget>[
            const SizedBox(width: 6),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onDismissNotice,
              child: Container(
                width: 18,
                height: 18,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: skin.plate,
                  shape: BoxShape.circle,
                ),
                child: BarGlyph(
                  BarIcons.xmark,
                  size: 9,
                  color: skin.ink.withValues(alpha: 0.85),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Hosts the animated compact face transition inside a [RepaintBoundary].
class IslandFaceLayer extends StatelessWidget {
  const IslandFaceLayer({
    required this.faceKey,
    required this.faceFrom,
    required this.face,
    super.key,
  });

  final String faceKey;
  final Offset faceFrom;
  final Widget face;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: IslandSwap(
        from: faceFrom,
        child: KeyedSubtree(key: ValueKey<String>(faceKey), child: face),
      ),
    );
  }
}

/// Hosts an animated secondary activity bubble inside a [RepaintBoundary].
class IslandBubbleLayer extends StatelessWidget {
  const IslandBubbleLayer({
    required this.kind,
    required this.height,
    required this.skin,
    required this.playback,
    required this.progress,
    required this.onPick,
    super.key,
  });

  final IslandKind kind;
  final double height;
  final IslandSkin skin;
  final MprisPlaybackState? playback;
  final Map<String, double> progress;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: IslandSwap(
        shrink: 0.4,
        child: KeyedSubtree(
          key: ValueKey<IslandKind>(kind),
          child: IslandActivityBubble(
            kind: kind,
            height: height,
            skin: skin,
            playback: playback,
            progress: progress,
            onPick: onPick,
          ),
        ),
      ),
    );
  }
}
