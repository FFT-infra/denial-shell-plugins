import 'dart:io';

import 'package:denial_services/shell_window_rules_store.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('shell_window_rules_store_test failed: $message');
}

Future<void> main() async {
  final tmp = await Directory.systemTemp.createTemp('denial-winrules-');
  try {
    final file = File('${tmp.path}/denial_window_rules.json');
    final store = ShellWindowRulesStore(file: file);
    _expect(store.rules.isEmpty, 'Missing file loads empty rules');

    final saved = store.save(const <ShellWindowRuleEntry>[
      ShellWindowRuleEntry(
        appId: 'org.mozilla.firefox',
        workspace: 2,
        floating: false,
      ),
      ShellWindowRuleEntry(
        appId: 'pavucontrol',
        floating: true,
        width: 720,
        height: 480,
        alignX: 0.0,
        alignY: 0.0,
      ),
    ]);
    _expect(saved, 'Rules saved cleanly');

    final reloaded = ShellWindowRulesStore(file: file);
    _expect(reloaded.rules.length == 2, 'Expected 2 reloaded rules');
    _expect(
      reloaded.rules[0].appId == 'org.mozilla.firefox' &&
          reloaded.rules[0].workspace == 2 &&
          reloaded.rules[1].floating &&
          reloaded.rules[1].width == 720 &&
          reloaded.rules[1].height == 480,
      'Reloaded rules preserve all fields',
    );
  } finally {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  }
  stdout.writeln('shell_window_rules_store_test passed');
}
