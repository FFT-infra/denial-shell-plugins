import 'dart:async';
import 'dart:io';

import 'package:denial_services/kit_action_registry.dart';
import 'package:denial_services/kit_requests.dart';

Future<void> main() async {
  // Automatically extract every static const String on KitRequests so new
  // constants can never drift out of uniqueness/non-emptiness verification.
  final src = File('lib/kit_requests.dart').readAsStringSync();
  final extracted = RegExp(
    r'''static\s+const\s+String\s+\w+\s*=\s*['"]([^'"]*)['"]\s*;''',
  ).allMatches(src).map((m) => m.group(1)!).toList();

  _expect(
    extracted.length >= 18,
    'expected >= 18 KitRequests constants, parsed ${extracted.length}',
  );
  _expect(
    extracted.every((r) => r.trim().isNotEmpty),
    'all KitRequests constants must be non-empty',
  );
  _expect(
    extracted.toSet().length == extracted.length,
    'all KitRequests constants must share distinct wire names',
  );

  // Every built-in KitActionSpec requestName must match a declared KitRequests constant.
  final builtins = KitActionRegistry.withBuiltins();
  final declaredSet = extracted.toSet();
  for (final spec in builtins.specs) {
    if (spec.requestName != null) {
      _expect(
        declaredSet.contains(spec.requestName),
        '${spec.id}.requestName="${spec.requestName}" missing from KitRequests',
      );
    }
  }

  // Nobody listening: a sender can tell, and sending is harmless.
  _expect(!KitRequests.answered, 'no listener at first');
  KitRequests.send(KitRequests.about);

  final seen = <KitRequest>[];
  final subscription = KitRequests.stream.listen(seen.add);
  _expect(KitRequests.answered, 'a listener answers');
  KitRequests.send(KitRequests.about, monitorId: 2);
  KitRequests.send(KitRequests.workspaceOverview, monitorId: 1);
  KitRequests.send(KitRequests.toggleDockAutoHide);
  await Future<void>.delayed(Duration.zero);
  _expect(seen.length == 3, 'all three requests arrive: ${seen.length}');
  _expect(
    seen[0].name == KitRequests.about && seen[0].monitorId == 2,
    'a request carries its name and output',
  );
  _expect(
    seen[1].name == KitRequests.workspaceOverview && seen[1].monitorId == 1,
    'workspaceOverview request preserves monitorId',
  );
  _expect(seen[2].monitorId == null, 'the output is optional');

  await subscription.cancel();
  _expect(!KitRequests.answered, 'cancelling stops the answer');
}

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}
