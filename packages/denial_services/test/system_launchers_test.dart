import 'dart:io';

import 'package:denial_services/system_launchers.dart';

void _expect(bool ok, String message) {
  if (!ok) throw StateError('system_launchers_test failed: $message');
}

Future<void> main() async {
  _expect(parseCommandLine('') == null, 'empty string returns null');
  _expect(parseCommandLine('   ') == null, 'blank string returns null');

  final simple = parseCommandLine('kitty');
  _expect(
    simple != null && simple.executable == 'kitty' && simple.args.isEmpty,
    'single executable parses cleanly',
  );

  final withFlags = parseCommandLine('kitty --single-instance --title "My Term"');
  _expect(
    withFlags != null &&
        withFlags.executable == 'kitty' &&
        withFlags.args.length == 3 &&
        withFlags.args[0] == '--single-instance' &&
        withFlags.args[1] == '--title' &&
        withFlags.args[2] == 'My Term',
    'flags and quoted args parse cleanly',
  );

  final singleQuoted = parseCommandLine("/usr/bin/foot -a 'dev box'");
  _expect(
    singleQuoted != null &&
        singleQuoted.executable == '/usr/bin/foot' &&
        singleQuoted.args.length == 2 &&
        singleQuoted.args[1] == 'dev box',
    'single-quoted args parse cleanly',
  );

  // Captive portal URI safety guard: reject non-http(s) schemes and empty hosts.
  _expect(
    !(await launchExternalUri('')),
    'rejects empty captive portal URI',
  );
  _expect(
    !(await launchExternalUri('file:///etc/passwd')),
    'rejects file:// URI',
  );
  _expect(
    !(await launchExternalUri('javascript:alert(1)')),
    'rejects javascript: URI',
  );
  _expect(
    !(await launchExternalUri('https:///missing-host')),
    'rejects URI without host',
  );

  stdout.writeln('system_launchers_test passed');
}
