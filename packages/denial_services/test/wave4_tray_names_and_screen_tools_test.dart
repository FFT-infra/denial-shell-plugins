import 'package:denial_services/screen_tools.dart';
import 'package:denial_services/tray_address.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('wave4_tray_names_and_screen_tools_test failed: $message');
  }
}

Future<void> main() async {
  // 1. status_notifier::1.* D-Bus address normalization & fallback naming.
  final addr1 = trayAddress('status_notifier::1.84');
  _expect(
    addr1 != null && addr1.service == ':1.84' && addr1.path == '/StatusNotifierItem',
    'status_notifier::1.84 resolves to :1.84 /StatusNotifierItem',
  );

  final addr2 = trayAddress(
    'status_notifier::1.84::/org/ayatana/NotificationItem/nm_applet',
  );
  _expect(
    addr2 != null &&
        addr2.service == ':1.84' &&
        addr2.path == '/org/ayatana/NotificationItem/nm_applet',
    'status_notifier::1.84::/org/... resolves service and path',
  );

  final addr3 = trayAddress(
    'status_notifier::org.kde.StatusNotifierItem-2201-1/StatusNotifierItem',
  );
  _expect(
    addr3 != null &&
        addr3.service == 'org.kde.StatusNotifierItem-2201-1' &&
        addr3.path == '/StatusNotifierItem',
    'named SNI address resolves cleanly',
  );

  _expect(
    isEphemeralTrayKey('status_notifier::1.84') &&
        isEphemeralTrayKey(':1.84') &&
        !isEphemeralTrayKey('fcitx'),
    'isEphemeralTrayKey flags ephemeral :1.x / status_notifier:: keys cleanly',
  );

  _expect(
    trayFallbackName('status_notifier::1.84') == 'Tray App' &&
        trayFallbackName('status_notifier::1.84/org/ayatana/NotificationItem/fcitx') ==
            'fcitx',
    'trayFallbackName strips raw status_notifier::1.x leakage',
  );

  // 2. ScreenTools.captureFull / captureDelayed update latestCapture deterministically.
  ScreenTools.latestCapture.value = null;
  var notified = 0;
  void onCap() => notified++;
  ScreenTools.latestCapture.addListener(onCap);
  try {
    final fixedNow = DateTime(2026, 12, 8, 9, 30, 15);
    final saved = await ScreenTools.captureFull(
      outputPath: '/tmp/wave4-test-shot.png',
      clock: () => fixedNow,
      runner: (_, args) async => (exitCode: 0, stdout: ''),
    );
    _expect(saved == '/tmp/wave4-test-shot.png', 'captureFull returns saved path');
    _expect(
      notified == 1 &&
          ScreenTools.latestCapture.value?.path == '/tmp/wave4-test-shot.png' &&
          ScreenTools.latestCapture.value?.kind == 'full',
      'latestCapture updated on captureFull',
    );

    final failed = await ScreenTools.captureRegion(
      outputPath: '/tmp/wave4-cancelled.png',
      runner: (_, _) async => (exitCode: 1, stdout: ''),
    );
    _expect(
      failed == null && notified == 1,
      'cancelled capture leaves latestCapture unchanged',
    );
  } finally {
    ScreenTools.latestCapture.removeListener(onCap);
    ScreenTools.latestCapture.value = null;
  }
}
