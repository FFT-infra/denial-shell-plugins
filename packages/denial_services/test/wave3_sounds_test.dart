import 'dart:io';

import 'package:denial_services/shell_ui_sounds.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw StateError('FAIL: $msg');
}

Future<void> main() async {
  final tmp = await Directory.systemTemp.createTemp('denial_wave3_sounds_');
  try {
    final soundDir = Directory('${tmp.path}/stereo');
    await soundDir.create(recursive: true);
    final popFile = File('${soundDir.path}/audio-volume-change.oga');
    await popFile.writeAsBytes(const <int>[1, 2, 3]);
    final binDir = Directory('${tmp.path}/bin');
    await binDir.create(recursive: true);
    final fakePlayer = File('${binDir.path}/pw-play');
    await fakePlayer.writeAsString('#!/bin/sh\n');

    final resolved = ShellUiSounds.resolveSoundFile(
      ShellSoundCue.volumePop,
      soundDirs: <String>[soundDir.path],
    );
    _expect(resolved == popFile.path, 'resolves freedesktop .oga cue file');

    final spawned = <(String, List<String>)>[];
    ShellUiSounds.enabled = true;
    ShellUiSounds.play(
      ShellSoundCue.volumePop,
      suppress: true,
      minInterval: Duration.zero,
      soundDirs: <String>[soundDir.path],
      binDirs: <String>[binDir.path],
      spawner: (p, a) async => spawned.add((p, a)),
    );
    _expect(spawned.isEmpty, 'suppress: true (Shift held) mutes volume pop');

    ShellUiSounds.enabled = false;
    ShellUiSounds.play(
      ShellSoundCue.volumePop,
      minInterval: Duration.zero,
      soundDirs: <String>[soundDir.path],
      binDirs: <String>[binDir.path],
      spawner: (p, a) async => spawned.add((p, a)),
    );
    _expect(spawned.isEmpty, 'disabled flag suppresses sound');

    ShellUiSounds.enabled = true;
    ShellUiSounds.play(
      ShellSoundCue.volumePop,
      minInterval: Duration.zero,
      soundDirs: <String>[soundDir.path],
      binDirs: <String>[binDir.path],
      spawner: (p, a) async => spawned.add((p, a)),
    );
    _expect(
      spawned.length == 1 && spawned.first.$2.contains(popFile.path),
      'plays cue file when enabled',
    );
  } finally {
    await tmp.delete(recursive: true);
  }
  print('PASS: wave3_sounds_test');
}
