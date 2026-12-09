import 'dart:convert';
import 'dart:io';

import 'package:denial_services/kit_ipc.dart';

void _expect(bool ok, String message) {
  if (!ok) throw StateError('FAIL: $message');
}

Future<void> main() async {
  // 1. Line parsing ignores blanks and comments, splits verb + args + rest.
  _expect(parseKitIpcLine('') == null, 'blank line ignored');
  _expect(parseKitIpcLine('  # comment') == null, 'comment ignored');

  final cmd = parseKitIpcLine('  ACTION custom.command   notify-send   hi  ');
  _expect(cmd != null, 'valid line parsed');
  _expect(cmd!.verb == 'action', 'verb lowercased');
  _expect(cmd.args.length == 3, 'args split');
  _expect(cmd.rest == 'custom.command   notify-send   hi', 'rest preserved');

  // 2. Socket path respects XDG_RUNTIME_DIR and falls back to user-private config dir.
  _expect(
    kitIpcSocketPath(env: const <String, String>{'XDG_RUNTIME_DIR': '/run/user/1000'}) ==
        '/run/user/1000/denial-shell.sock',
    'XDG_RUNTIME_DIR socket path',
  );
  _expect(
    kitIpcSocketPath(env: const <String, String>{'XDG_CONFIG_HOME': '/home/alice/.config'}) ==
        '/home/alice/.config/denial/plugins/denial-shell.sock',
    'XDG_CONFIG_HOME fallback socket path avoids shared /tmp',
  );
  _expect(
    kitIpcSocketPath(env: const <String, String>{'HOME': '/home/alice'}) ==
        '/home/alice/.config/denial/plugins/denial-shell.sock',
    'HOME fallback socket path avoids shared /tmp',
  );

  // 3. Live Unix domain socket round-trip handles rapid multi-line commands.
  final tmpDir = Directory.systemTemp.createTempSync('denial_ipc_test_');
  final sockPath = '${tmpDir.path}/shell.sock';
  final ipcFile = '${tmpDir.path}/shell.ipc';
  final received = <String>[];
  final server = KitIpcServer(socketPath: sockPath, ipcFilePath: ipcFile);

  try {
    await server.start((c) {
      received.add('${c.verb}:${c.rest}');
      if (c.verb == 'ping') return 'pong';
      return 'ok:${c.verb}';
    });

    final client = await Socket.connect(
      InternetAddress(sockPath, type: InternetAddressType.unix),
      0,
    );
    client.write('ping\naction panel.control_center\n');
    await client.flush();
    await client.close();

    final reply = await utf8.decodeStream(client);
    _expect(reply.contains('pong'), 'socket replied pong');
    _expect(reply.contains('ok:action'), 'socket replied ok:action');
    _expect(received.length == 2, 'both rapid commands received');
    _expect(
      received[1] == 'action:panel.control_center',
      'second command payload preserved',
    );

    // 4. Owner-token lifecycle: an older owner's late dispose cannot stop a newer owner.
    final ownerA = Object();
    final ownerB = Object();
    await server.start((_) => 'from-b', owner: ownerB);
    await server.stop(owner: ownerA);
    _expect(server.isRunning, 'stale owner stop does not shut down new owner');

    // 5. Refuses to overwrite a regular file at socket path and resets running state.
    final regularPath = '${tmpDir.path}/not_a_socket';
    File(regularPath).writeAsStringSync('keep-me');
    final blockedServer = KitIpcServer(socketPath: regularPath, ipcFilePath: '');
    await blockedServer.start((_) => 'ok');
    _expect(
      !blockedServer.isRunning &&
          File(regularPath).readAsStringSync() == 'keep-me',
      'bind refuses to delete non-socket regular file and resets running flag',
    );
  } finally {
    await server.stop();
    if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
  }
}
