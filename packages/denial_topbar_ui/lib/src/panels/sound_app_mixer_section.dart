import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final RegExp _audioProfileSuffix = RegExp(
  r'\s+(Analog|Digital|Pro|Stereo|Mono|HDMI|DisplayPort|S/PDIF|Surround)\b.*$',
);

/// Human-friendly display label for [device], preferring its cleaned
/// PipeWire/PulseAudio description and avoiding raw `alsa_output.*` node IDs.
String outputDeviceLabel(AudioOutputDevice device) {
  final desc = device.description.trim();
  if (desc.isNotEmpty) {
    final cleaned = desc.replaceFirst(_audioProfileSuffix, '').trim();
    if (cleaned.isNotEmpty) return cleaned;
    return desc;
  }
  final raw = device.name.trim();
  if (raw.isEmpty ||
      raw.startsWith('alsa_output.') ||
      raw.startsWith('alsa_input.') ||
      raw.startsWith('bluez_output.')) {
    return '';
  }
  return raw;
}

/// Icon glyph classifying an audio output device (headphones, HDMI/TV, speaker).
IconData outputDeviceIcon(AudioOutputDevice device) {
  final text = '${device.name} ${device.description}'.toLowerCase();
  if (text.contains('bluez') ||
      text.contains('head') ||
      text.contains('buds') ||
      text.contains('pods')) {
    return BarIcons.headphones;
  }
  if (text.contains('hdmi') || text.contains('displayport')) {
    return BarIcons.tv;
  }
  return BarIcons.speaker3Fill;
}

/// Master mute button and percentage readout backed natively by
/// `services.muted` and `services.setMuted(...)`.
class SoundMasterHeaderTrailing extends ConsumerWidget {
  const SoundMasterHeaderTrailing({
    required this.services,
    super.key,
  });

  final ShellServices services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final audible = ref.watch(services.volumeAvailable);
    if (!audible) return const SizedBox.shrink();
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final volume = ref.watch(services.volume);
    final muted = ref.watch(services.muted);
    final effectivelySilent = muted || volume <= 0.001;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Pressable(
          onTap: () => services.setMuted(!muted),
          scale: Pressable.small,
          wash: true,
          shape: style.disc(24),
          child: SizedBox(
            width: 24,
            height: 24,
            child: Center(
              child: BarGlyph(
                effectivelySilent
                    ? BarIcons.speakerSlashFill
                    : BarIcons.speaker3Fill,
                size: 13,
                color: effectivelySilent
                    ? theme.colors.textTertiary
                    : style.accent(theme),
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        Padding(
          padding: const EdgeInsets.only(right: 4),
          child: Text(
            '${(volume * 100).round()}%',
            style: BarType.caption.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: muted
                  ? theme.colors.textTertiary
                  : theme.colors.textSecondary,
              fontFeatures: const <FontFeature>[
                FontFeature.tabularFigures(),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Master volume slider backed natively by `services.volume` and
/// `services.muted`. Preserves the remembered volume visually while muted and
/// automatically unmutes when dragged.
class SoundMasterSlider extends ConsumerWidget {
  const SoundMasterSlider({
    required this.services,
    super.key,
  });

  final ShellServices services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final volume = ref.watch(services.volume);
    final audible = ref.watch(services.volumeAvailable);
    final muted = ref.watch(services.muted);
    final silent = muted || volume <= 0.001;

    return Opacity(
      opacity: muted ? 0.48 : 1.0,
      child: MacSlider(
        value: volume,
        enabled: audible,
        leading: silent ? BarIcons.speakerSlashFill : BarIcons.speaker1Fill,
        trailing: BarIcons.speaker3Fill,
        onChangeStart: () {
          services.beginVolumeInteraction();
          if (muted) services.setMuted(false);
        },
        onChanged: (value) {
          if (ref.read(services.muted) && value > 0.001) {
            services.setMuted(false);
          }
          services.setVolume(value);
        },
        onChangeEnd: (value) {
          if (ref.read(services.muted) && value > 0.001) {
            services.setMuted(false);
          }
          services.commitVolume(value);
        },
      ),
    );
  }
}

/// Per-application audio mixer list backed natively by Denial 0.6.14's
/// [AppAudioStream] (`muted`, `appId`, `deviceId`) and [AppAudioController]
/// (`setMuted`, `sendTo`).
///
/// Renders real application icons via `services.buildApplicationIcon`, keeps
/// muted sliders visibly at their remembered levels with auto-unmute on drag,
/// and provides 1-click inline output device routing when multiple outputs are
/// available.
class SoundAppMixerSection extends ConsumerStatefulWidget {
  const SoundAppMixerSection({
    required this.services,
    required this.devices,
    required this.streams,
    this.deviceIcon = outputDeviceIcon,
    this.deviceLabel = outputDeviceLabel,
    this.maxHeight = 190,
    this.compact = false,
    super.key,
  });

  final ShellServices services;
  final List<AudioOutputDevice> devices;
  final List<AppAudioStream> streams;
  final IconData Function(AudioOutputDevice device) deviceIcon;
  final String Function(AudioOutputDevice device) deviceLabel;
  final double? maxHeight;
  final bool compact;

  @override
  ConsumerState<SoundAppMixerSection> createState() =>
      _SoundAppMixerSectionState();
}

class _SoundAppMixerSectionState extends ConsumerState<SoundAppMixerSection> {
  int? _routingStreamId;

  static String _normId(String raw) {
    final trimmed = raw.trim().toLowerCase();
    return trimmed.endsWith('.desktop')
        ? trimmed.substring(0, trimmed.length - 8)
        : trimmed;
  }

  LaunchableApplication? _matchApp(
    AppAudioStream stream,
    List<LaunchableApplication> catalog,
  ) {
    final target = _normId(stream.appId);
    if (target.isEmpty) return null;
    for (final app in catalog) {
      if (_normId(app.appId) == target || _normId(app.id) == target) {
        return app;
      }
      for (final wid in app.windowAppIds) {
        if (_normId(wid) == target) return app;
      }
    }
    return null;
  }

  AudioOutputDevice? _currentDeviceFor(AppAudioStream stream) {
    if (widget.devices.isEmpty) return null;
    if (stream.deviceId != 0) {
      for (final device in widget.devices) {
        if (device.id == stream.deviceId) return device;
      }
    }
    for (final device in widget.devices) {
      if (device.active) return device;
    }
    return widget.devices.first;
  }

  String _shortDeviceLabel(AudioOutputDevice device) {
    final cleaned = widget.deviceLabel(device).trim();
    if (cleaned.isNotEmpty) return cleaned;
    return device.description.isNotEmpty ? device.description : device.name;
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final catalog = ref.watch(widget.services.applications);
    final apps = ref.read(appAudioProvider.notifier);
    final canRoute = widget.devices.length > 1;

    final rows = <Widget>[
      for (final stream in widget.streams)
        _buildStreamRow(
          context,
          theme: theme,
          style: style,
          accent: accent,
          catalog: catalog,
          apps: apps,
          stream: stream,
          canRoute: canRoute,
        ),
    ];

    if (widget.maxHeight == null) {
      return ListView(padding: EdgeInsets.zero, children: rows);
    }

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: widget.maxHeight!),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        ),
      ),
    );
  }

  Widget _buildStreamRow(
    BuildContext context, {
    required ShellThemeData theme,
    required KitStyle style,
    required Color accent,
    required List<LaunchableApplication> catalog,
    required AppAudioController apps,
    required AppAudioStream stream,
    required bool canRoute,
  }) {
    final matched = _matchApp(stream, catalog);
    final iconAppId = (matched?.appId ?? stream.appId).trim();
    final displayName = (matched?.name.trim().isNotEmpty ?? false)
        ? matched!.name.trim()
        : stream.name;
    final muted = stream.muted;
    final silent = muted || stream.level <= 0.001;
    final currentSink = _currentDeviceFor(stream);
    final routeOpen = canRoute && _routingStreamId == stream.id;
    final pad = widget.compact
        ? const EdgeInsets.only(bottom: 6)
        : const EdgeInsets.fromLTRB(6, 3, 4, 5);

    return Padding(
      padding: pad,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (iconAppId.isNotEmpty) ...<Widget>[
                SizedBox.square(
                  dimension: widget.compact ? 16 : 18,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: widget.services.buildApplicationIcon(
                      context,
                      iconAppId,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.caption.copyWith(
                    fontSize: widget.compact ? 11.5 : 12,
                    fontWeight: FontWeight.w500,
                    color: muted
                        ? theme.colors.textSecondary
                        : theme.colors.textPrimary,
                  ),
                ),
              ),
              if (canRoute && currentSink != null) ...<Widget>[
                const SizedBox(width: 4),
                Pressable(
                  onTap: () => setState(() {
                    _routingStreamId = routeOpen ? null : stream.id;
                  }),
                  scale: Pressable.small,
                  wash: true,
                  shape: BorderRadius.circular(style.corner(8)),
                  child: Container(
                    constraints: BoxConstraints(
                      maxWidth: widget.compact ? 88 : 108,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: routeOpen
                          ? accent.withValues(alpha: 0.16)
                          : theme.colors.textPrimary.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(style.corner(8)),
                      border: Border.all(
                        color: routeOpen
                            ? accent.withValues(alpha: 0.45)
                            : theme.colors.hairline.withValues(alpha: 0.45),
                        width: 0.7,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        BarGlyph(
                          widget.deviceIcon(currentSink),
                          size: 10.5,
                          color: routeOpen
                              ? accent
                              : theme.colors.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            _shortDeviceLabel(currentSink),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BarType.caption.copyWith(
                              fontSize: 10.5,
                              color: routeOpen
                                  ? accent
                                  : theme.colors.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        BarGlyph(
                          routeOpen
                              ? BarIcons.chevronUp
                              : BarIcons.chevronDown,
                          size: 9,
                          color: routeOpen
                              ? accent
                              : theme.colors.textTertiary,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 4),
              Pressable(
                onTap: () => apps.setMuted(stream.id, !muted),
                scale: Pressable.small,
                wash: true,
                shape: style.disc(22),
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: Center(
                    child: BarGlyph(
                      silent
                          ? BarIcons.speakerSlashFill
                          : BarIcons.speaker1Fill,
                      size: 12,
                      color: silent
                          ? theme.colors.textTertiary
                          : accent,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 2),
              SizedBox(
                width: 30,
                child: Text(
                  '${(stream.level * 100).round()}%',
                  textAlign: TextAlign.right,
                  style: BarType.caption.copyWith(
                    fontSize: widget.compact ? 10.5 : 11,
                    color: muted
                        ? theme.colors.textTertiary
                        : theme.colors.textSecondary,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Opacity(
            opacity: muted ? 0.46 : 1.0,
            child: MacSlider(
              height: 14,
              inList: !widget.compact,
              value: stream.level,
              onChanged: (value) {
                if (muted && value > 0.001) {
                  apps.setMuted(stream.id, false);
                }
                apps.setVolume(stream.id, value);
              },
              onChangeEnd: (value) {
                if (muted && value > 0.001) {
                  apps.setMuted(stream.id, false);
                }
                apps.commitVolume(stream.id, value);
              },
            ),
          ),
          AnimatedSize(
            duration: KitMotion.duration(context, KitMotion.fill),
            curve: KitMotion.outCubic,
            child: routeOpen
                ? Padding(
                    padding: const EdgeInsets.only(top: 5, bottom: 2),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colors.textPrimary.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(style.corner(8)),
                        border: Border.all(
                          color: theme.colors.hairline.withValues(alpha: 0.45),
                          width: 0.7,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          for (final device in widget.devices)
                            _buildRouteOption(
                              context,
                              theme: theme,
                              style: style,
                              accent: accent,
                              device: device,
                              selected: currentSink?.id == device.id &&
                                  currentSink?.name == device.name,
                              onSelect: () {
                                apps.sendTo(stream.id, device);
                                setState(() => _routingStreamId = null);
                              },
                            ),
                        ],
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildRouteOption(
    BuildContext context, {
    required ShellThemeData theme,
    required KitStyle style,
    required Color accent,
    required AudioOutputDevice device,
    required bool selected,
    required VoidCallback onSelect,
  }) {
    return Pressable(
      onTap: onSelect,
      scale: Pressable.small,
      wash: true,
      shape: BorderRadius.circular(style.corner(6)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          children: <Widget>[
            BarGlyph(
              widget.deviceIcon(device),
              size: 12,
              color: selected ? accent : theme.colors.textSecondary,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                _shortDeviceLabel(device),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BarType.caption.copyWith(
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected
                      ? theme.colors.textPrimary
                      : theme.colors.textSecondary,
                ),
              ),
            ),
            if (selected)
              BarGlyph(
                BarIcons.checkmark,
                size: 11,
                color: accent,
              ),
          ],
        ),
      ),
    );
  }
}
