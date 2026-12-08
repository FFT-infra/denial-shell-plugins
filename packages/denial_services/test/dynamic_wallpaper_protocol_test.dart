import 'dart:convert';
import 'dart:io';

import 'package:denial_services/dynamic_wallpaper_protocol.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('Test failed: $message');
}

Future<void> main() async {
  final tmp = await Directory.systemTemp.createTemp('denial-dynwall-');
  try {
    final runtimeDir = Directory('${tmp.path}/rt');
    final proto = DynamicWallpaperProtocol(runtimeDir: runtimeDir);

    // Disabled state performs zero I/O and emits zero files.
    _expect(!proto.enabled, 'Starts disabled');
    final skipped = await proto.emit(DynamicWallpaperCommand.apply);
    _expect(!skipped, 'Disabled protocol must not emit apply');
    _expect(!runtimeDir.existsSync(), 'Disabled protocol must not create runtimeDir');
    final disabledState = await proto.readState();
    _expect(!disabledState.enabled && !disabledState.ready, 'Disabled state');

    // Enabling emits start signal cleanly.
    await proto.setEnabled(true);
    _expect(proto.signalFile('start').existsSync(), 'start signal emitted');
    await proto.emit(
      DynamicWallpaperCommand.media,
      payload: const <String, Object?>{'path': '/tmp/loop.mp4'},
    );
    _expect(
      proto.signalFile('media').readAsStringSync().contains('/tmp/loop.mp4'),
      'media payload written',
    );

    // Backend reports ready + state with dominantColorHex.
    await proto.signalFile('ready').writeAsString('1');
    await proto.signalFile('state').writeAsString(
      jsonEncode(<String, Object?>{
        'enabled': true,
        'ready': true,
        'running': true,
        'mediaPath': '/tmp/loop.mp4',
        'dominantColorHex': '#4da3ff',
        'backendId': 'liuguang',
      }),
    );
    final activeState = await proto.readState();
    _expect(
      activeState.ready &&
          activeState.running &&
          activeState.dominantColorHex == '#4da3ff' &&
          activeState.backendId == 'liuguang',
      'Active state parsed cleanly',
    );

    // Disabling emits stop and cleans up stale start/ready files.
    await proto.setEnabled(false);
    _expect(proto.signalFile('stop').existsSync(), 'stop signal emitted');
    _expect(!proto.signalFile('start').existsSync(), 'start cleaned on disable');
    _expect(!proto.signalFile('ready').existsSync(), 'ready cleaned on disable');
  } finally {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  }
  stdout.writeln('dynamic_wallpaper_protocol_test passed');
}
