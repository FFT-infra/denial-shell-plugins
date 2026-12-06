import 'dart:io';

import 'package:denial_module_engine/src/script/script_host_capabilities.dart';
import 'package:denial_module_engine/src/script/script_host_http_stream.dart';
import 'package:denial_module_engine/src/script/script_host_net_dbus.dart';
import 'package:denial_module_engine/src/script/script_pack_bridge.dart';
import 'package:denial_module_engine/src/script/script_permissions_store.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw StateError('script_stage4c_commit3_test failed: $msg');
}

void _testFsCrudSandbox() {
  final tmp = Directory.systemTemp.createTempSync('denial_fs_crud_');
  try {
    final caps = ScriptHostCapabilities(
      rootDirectory: () => tmp,
      permissionsForPack: (_) => const <String>{},
      onHostEvent: (_, _) {},
    );
    _expect(
      caps.executeFsSync('p1', <String, Object?>{'op': 'fs.mkdir', 'path': 'notes/sub'})['ok'] == true,
      'fs.mkdir inside sandbox succeeds',
    );
    _expect(
      caps.executeFsSync('p1', <String, Object?>{
        'op': 'fs.writeText',
        'path': 'notes/sub/a.txt',
        'text': 'hello',
      })['ok'] == true,
      'fs.writeText succeeds',
    );
    _expect(
      caps.executeFsSync('p1', <String, Object?>{'op': 'fs.exists', 'path': 'notes/sub/a.txt'})['exists'] == true,
      'fs.exists detects file',
    );
    final stat = caps.executeFsSync('p1', <String, Object?>{'op': 'fs.stat', 'path': 'notes/sub/a.txt'});
    _expect(stat['type'] == 'file' && stat['size'] == 5, 'fs.stat size=5');
    final list = caps.executeFsSync('p1', <String, Object?>{'op': 'fs.listDir', 'path': 'notes/sub'});
    _expect((list['entries'] as List).contains('a.txt'), 'fs.listDir contains a.txt');
    _expect(
      caps.executeFsSync('p1', <String, Object?>{'op': 'fs.remove', 'path': 'notes/sub/a.txt'})['ok'] == true,
      'fs.remove removes file',
    );
    _expect(
      caps.executeFsSync('p1', <String, Object?>{'op': 'fs.exists', 'path': '../escape'})['ok'] == false,
      'fs.exists blocks .. traversal',
    );
  } finally {
    tmp.deleteSync(recursive: true);
  }
}

void _testSseAndDbusParsers() {
  final parser = SseFrameParser();
  _expect(parser.addLine(': ping') == null, 'Ignore SSE comment');
  _expect(parser.addLine('event: status') == null, 'Buffer event');
  _expect(parser.addLine('id: 42') == null, 'Buffer id');
  _expect(parser.addLine('data: line1') == null, 'Buffer data1');
  _expect(parser.addLine('data: line2') == null, 'Buffer data2');
  final frame = parser.addLine('');
  _expect(
    frame != null &&
        frame.event == 'status' &&
        frame.id == '42' &&
        frame.data == 'line1\nline2',
    'Complete SSE frame with multiline data',
  );

  final sig = parseBusctlMonitorLine(
    '{"type":"signal","sender":":1.25","path":"/org/mpris/MediaPlayer2","interface":"org.freedesktop.DBus.Properties","member":"PropertiesChanged","payload":{"data":["org.mpris.MediaPlayer2.Player"]}}',
  );
  _expect(
    sig != null &&
        sig['member'] == 'PropertiesChanged' &&
        sig['path'] == '/org/mpris/MediaPlayer2',
    'Parse busctl JSON signal frame',
  );

  final bad = buildDbusMonitorArgs(<String, Object?>{
    'sender': '--exec',
  });
  _expect(bad.error != null, 'Reject flag-like sender in dbus.watchSignal');
}

void _testPermissionsStoreAndLogRingBuffer() {
  final tmp = Directory.systemTemp.createTempSync('denial_perms_test_');
  try {
    final store = ScriptPermissionsStore(rootDirectory: () => tmp);
    final declared = const <String>{'system.exec', 'network.http'};
    _expect(store.isGranted('demo', 'system.exec', declaredPermissions: declared), 'Default granted');
    store.setGranted('demo', 'system.exec', false);

    final store2 = ScriptPermissionsStore(rootDirectory: () => tmp);
    _expect(
      !store2.isGranted('demo', 'system.exec', declaredPermissions: declared),
      'Revocation persists across instances',
    );
    _expect(
      store2.effectivePermissions('demo', declared).length == 1 &&
          store2.effectivePermissions('demo', declared).contains('network.http'),
      'Effective permissions exclude revoked entry',
    );

    var buf = const <String>[];
    buf = appendScriptConsoleLogs(buf, List<String>.generate(120, (i) => 'log: item_$i'));
    _expect(buf.length == 100 && buf.first == 'log: item_20', 'Console ring buffer caps at 100 entries');
  } finally {
    tmp.deleteSync(recursive: true);
  }
}

void main() {
  _testFsCrudSandbox();
  _testSseAndDbusParsers();
  _testPermissionsStoreAndLogRingBuffer();
  stdout.writeln('script_stage4c_commit3_test passed');
}
