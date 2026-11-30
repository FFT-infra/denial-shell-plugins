import 'dart:async';

import 'package:denial_shell_kit/kit_requests.dart';

Future<void> main() async {
  // All canonical request constants are distinct non-empty names.
  const requests = <String>[
    KitRequests.about,
    KitRequests.controlCentre,
    KitRequests.notificationCentre,
    KitRequests.settings,
    KitRequests.workspaceOverview,
    KitRequests.nextWorkspace,
    KitRequests.prevWorkspace,
    KitRequests.clipboard,
    KitRequests.caffeine,
    KitRequests.dnd,
    KitRequests.widgetGallery,
    KitRequests.toggleIsland,
    KitRequests.toggleBarAutoHide,
    KitRequests.toggleDockVisibility,
    KitRequests.toggleDockAutoHide,
    KitRequests.toggleTrayFold,
    KitRequests.toggleTrayAlwaysHidden,
    KitRequests.commandPalette,
    KitRequests.search,
  ];
  _expect(
    requests.every((r) => r.trim().isNotEmpty),
    'all request constants must be non-empty',
  );
  _expect(
    requests.toSet().length == requests.length,
    'all request constants must be unique',
  );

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
