import 'dart:async';
import 'dart:io';

import 'detached_run.dart';

/// Standard macOS-inspired desktop feedback sound cues mapped to freedesktop
/// sound theme assets.
enum ShellSoundCue {
  volumePop('audio-volume-change'),
  screenshotShutter('camera-shutter'),
  trashEmpty('trash-empty');

  const ShellSoundCue(this.freedesktopName);

  final String freedesktopName;
}

typedef SoundCommandSpawner = Future<void> Function(
  String program,
  List<String> args,
);

/// Non-blocking desktop micro-sound player backed by `detached_run.dart`.
///
/// Zero audio daemon sockets or persistent timers; resolves standard
/// freedesktop `.oga` / `.ogg` / `.wav` files and fires a short-lived `pw-play`
/// (or `paplay` / `canberra-gtk-play`) command when enabled.
class ShellUiSounds {
  ShellUiSounds._();

  /// Runtime enabled flag synchronized with `kitStore['uiSoundsEnabled']`.
  static bool enabled = true;

  static final Map<ShellSoundCue, DateTime> _lastPlayedAt =
      <ShellSoundCue, DateTime>{};

  static const List<String> _soundDirs = <String>[
    '/usr/share/sounds/freedesktop/stereo',
    '/usr/share/sounds/ocean/stereo',
    '/usr/share/sounds/Yaru/stereo',
  ];

  /// Resolves the first existing audio file for [cue] under [soundDirs].
  static String? resolveSoundFile(
    ShellSoundCue cue, {
    List<String> soundDirs = _soundDirs,
  }) {
    for (final dir in soundDirs) {
      for (final ext in const <String>['.oga', '.ogg', '.wav']) {
        final path = '$dir/${cue.freedesktopName}$ext';
        if (File(path).existsSync()) return path;
      }
    }
    return null;
  }

  /// Resolves the best available CLI audio player (`pw-play` -> `paplay`).
  static String? resolvePlayer({
    List<String> binDirs = const <String>['/usr/bin', '/usr/local/bin', '/bin'],
  }) {
    for (final prog in const <String>['pw-play', 'paplay']) {
      for (final dir in binDirs) {
        if (File('$dir/$prog').existsSync()) return '$dir/$prog';
      }
    }
    return null;
  }

  /// Plays [cue] asynchronously if [enabled] is true and not muted by
  /// [suppress] (for example, holding `Shift` while adjusting volume on macOS).
  static void play(
    ShellSoundCue cue, {
    bool suppress = false,
    Duration minInterval = const Duration(milliseconds: 90),
    SoundCommandSpawner? spawner,
    List<String> soundDirs = _soundDirs,
    List<String>? binDirs,
  }) {
    if (!enabled || suppress) return;
    final now = DateTime.now();
    final prev = _lastPlayedAt[cue];
    if (prev != null && now.difference(prev) < minInterval) return;
    _lastPlayedAt[cue] = now;

    final file = resolveSoundFile(cue, soundDirs: soundDirs);
    final player = binDirs != null
        ? resolvePlayer(binDirs: binDirs)
        : resolvePlayer();
    final spawn = spawner ?? spawnDetachedFireAndForget;
    if (file != null && player != null) {
      unawaited(spawn(player, <String>[file]));
      return;
    }
    // Fallback to canberra-gtk-play event ID when sound files live elsewhere.
    if (File('/usr/bin/canberra-gtk-play').existsSync()) {
      unawaited(
        spawn('/usr/bin/canberra-gtk-play', <String>[
          '-i',
          cue.freedesktopName,
        ]),
      );
    }
  }
}
