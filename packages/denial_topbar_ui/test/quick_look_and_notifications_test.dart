import 'dart:io';
import 'dart:typed_data';

import 'package:denial_services/notification_history_store.dart';
import 'package:denial_topbar_ui/src/launcher/omni_quick_look_engine.dart';
import 'package:denial_topbar_ui/src/surface/shell_notification_system_logic.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('quick_look_and_notifications_test failed: $message');
  }
}

Future<void> main() async {
  // === Iteration A: Quick Look Engine ===

  // 1. PNG / GIF / BMP / JPEG header dimension parsing.
  final pngHeader = Uint8List(24)
    ..setRange(0, 8, const <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    ..[16] = 0x00
    ..[17] = 0x00
    ..[18] = 0x0B
    ..[19] = 0xE8 // 3048
    ..[20] = 0x00
    ..[21] = 0x00
    ..[22] = 0x07
    ..[23] = 0xF0; // 2032
  final pngDims = parseImageDimensionsFromBytes(pngHeader);
  _expect(
    pngDims != null && pngDims.width == 3048 && pngDims.height == 2032,
    'PNG IHDR parser extracts 3048x2032',
  );

  final gifHeader = Uint8List(10)
    ..setRange(0, 6, 'GIF89a'.codeUnits)
    ..[6] = 0x40
    ..[7] = 0x01 // 320
    ..[8] = 0xF0
    ..[9] = 0x00; // 240
  final gifDims = parseImageDimensionsFromBytes(gifHeader);
  _expect(
    gifDims != null && gifDims.width == 320 && gifDims.height == 240,
    'GIF89a parser extracts 320x240',
  );

  // 2. pdfinfo & ffprobe parsers.
  _expect(
    parsePdfPageCount('Title: Spec\nPages:          14\nEncrypted: no\n') == 14,
    'parsePdfPageCount extracts 14 pages',
  );
  final media = parseFfprobeSummary('''
  {
    "format": {
      "duration": "125.4",
      "bit_rate": "320000",
      "tags": {"artist": "Daft Punk", "album": "Discovery"}
    },
    "streams": [
      {"codec_type": "video", "width": 1920, "height": 1080}
    ]
  }
  ''');
  _expect(
    media.width == 1920 &&
        media.height == 1080 &&
        media.bitrateKbps == 320 &&
        media.artist == 'Daft Punk' &&
        formatMediaDuration(media.durationSeconds!) == '2:05',
    'parseFfprobeSummary parses duration, resolution, bitrate, and tags',
  );

  // 3. Directory child sorting (folders first, then newest modified).
  final tOld = DateTime(2026, 12, 20);
  final tNew = DateTime(2026, 12, 23);
  final sortedDirs = sortDirectoryPreviewChildren(<OmniDirectoryPreviewChild>[
    OmniDirectoryPreviewChild(
      name: 'old.txt',
      path: '/a/old.txt',
      isDir: false,
      sizeBytes: 100,
      modified: tOld,
    ),
    OmniDirectoryPreviewChild(
      name: 'src',
      path: '/a/src',
      isDir: true,
      modified: tOld,
    ),
    OmniDirectoryPreviewChild(
      name: 'recent.dart',
      path: '/a/recent.dart',
      isDir: false,
      sizeBytes: 500,
      modified: tNew,
    ),
    OmniDirectoryPreviewChild(
      name: 'docs',
      path: '/a/docs',
      isDir: true,
      modified: tNew,
    ),
  ]);
  _expect(
    sortedDirs[0].name == 'docs' &&
        sortedDirs[1].name == 'src' &&
        sortedDirs[2].name == 'recent.dart' &&
        sortedDirs[3].name == 'old.txt',
    'sortDirectoryPreviewChildren places folders first and sorts by newest mtime',
  );

  // 4. Apple-style compact subtitle formatting (zero middle dots).
  final sub = formatQuickLookSubtitle(
    path: '/home/alice/Documents/report.pdf',
    isDirectory: false,
    sizeBytes: 2457600,
    pdfPageCount: 12,
    modified: DateTime(2026, 12, 23, 14, 20),
    homeDir: '/home/alice',
    now: DateTime(2026, 12, 23, 15, 0),
    zh: true,
  );
  _expect(
    sub.contains('Documents') &&
        sub.contains('12 页') &&
        sub.contains('2.3 MB') &&
        sub.contains('今天 14:20') &&
        !sub.contains('\u00B7'),
    'formatQuickLookSubtitle renders concise Chinese subtitle with zero middle dots ($sub)',
  );

  // 5. Diff, Markdown, and Dart code tokenization.
  final diffLines = tokenizeQuickLookText(
    '@@ -1,2 +1,2 @@\n-old line\n+new line\n',
    extension: '.patch',
  );
  _expect(
    diffLines[0].lineKind == OmniQuickLookTokenKind.diffHunk &&
        diffLines[1].lineKind == OmniQuickLookTokenKind.diffRemove &&
        diffLines[2].lineKind == OmniQuickLookTokenKind.diffAdd,
    'diff tokenizer classifies hunk/remove/add lines',
  );

  final mdLines = tokenizeQuickLookText(
    '# Heading\nUse `dart test` now\n```\nfinal x = 1;\n```',
    extension: '.md',
  );
  _expect(
    mdLines[0].lineKind == OmniQuickLookTokenKind.mdHeading &&
        mdLines[1].spans.any((s) => s.kind == OmniQuickLookTokenKind.mdCode) &&
        mdLines[3].spans.any((s) => s.kind == OmniQuickLookTokenKind.keyword),
    'markdown tokenizer styles headings, inline code, and fenced code',
  );

  final codeLines = tokenizeQuickLookText(
    'final count = 42; // answer\nconst name = "denial";',
    extension: '.dart',
  );
  _expect(
    codeLines[0].spans.any((s) => s.kind == OmniQuickLookTokenKind.keyword) &&
        codeLines[0].spans.any((s) => s.kind == OmniQuickLookTokenKind.number) &&
        codeLines[0].spans.any((s) => s.kind == OmniQuickLookTokenKind.comment) &&
        codeLines[1].spans.any((s) => s.kind == OmniQuickLookTokenKind.string),
    'code tokenizer highlights keywords, numbers, comments, and strings',
  );

  // === Iteration B: Dynamic Island, BarHud, Toast & Notification Routing ===

  // 6. Single-source-of-truth route decision (handles fullscreen fallback).
  _expect(
    resolveSystemStatusRoute(
          activityEnabled: true,
          islandEffectivelyVisible: true,
        ) ==
        SystemStatusRoute.island,
    'visible island takes transient hardware alerts',
  );
  _expect(
    resolveSystemStatusRoute(
          activityEnabled: true,
          islandEffectivelyVisible: false,
        ) ==
        SystemStatusRoute.topRightHud,
    'fullscreen or hidden island falls back seamlessly to top-right HUD',
  );
  _expect(
    resolveSystemStatusRoute(
          activityEnabled: true,
          islandEffectivelyVisible: false,
          panelCoversHud: true,
        ) ==
        SystemStatusRoute.suppressed,
    'open control panel suppresses redundant HUD',
  );

  // 7. Shared battery threshold milestones.
  _expect(
    checkBatteryThresholdEvent(previous: 21, current: 20, plugged: false) ==
            BatteryThresholdEvent.low20 &&
        checkBatteryThresholdEvent(previous: 11, current: 10, plugged: false) ==
            BatteryThresholdEvent.low10 &&
        checkBatteryThresholdEvent(previous: 19, current: 18, plugged: false) ==
            BatteryThresholdEvent.none &&
        checkBatteryThresholdEvent(previous: 99, current: 100, plugged: true) ==
            BatteryThresholdEvent.full,
    'checkBatteryThresholdEvent fires once at 20%, 10%, and 100% full',
  );

  // 8. Bluetooth category classification, battery title & 2.5s debounce.
  _expect(
    resolveBluetoothDeviceCategory(
          icon: 'audio-headset',
          name: 'AirPods Pro',
        ) ==
        BluetoothDeviceCategory.headphones,
    'headset maps to headphones',
  );
  _expect(
    resolveBluetoothDeviceCategory(icon: '', name: 'MX Master 3S') ==
        BluetoothDeviceCategory.mouse,
    'MX Master maps to mouse',
  );
  _expect(
    resolveBluetoothDeviceCategory(icon: 'input-gaming', name: 'Xbox Pad') ==
        BluetoothDeviceCategory.gamepad,
    'gaming icon maps to gamepad',
  );
  final btTitle = formatBluetoothStatusTitle(
    name: 'AirPods Pro',
    batteryPercent: 85,
    fallbackTitle: 'Bluetooth',
  );
  _expect(
    btTitle == 'AirPods Pro 85%' && !btTitle.contains('\u00B7'),
    'Bluetooth battery title uses natural spacing without middle dot',
  );

  final debouncer = SystemStatusDebouncer(
    window: const Duration(milliseconds: 2500),
  );
  _expect(
    debouncer.shouldEmit('bt:aa:bb', connected: true, nowMs: 1000) == true &&
        debouncer.shouldEmit('bt:aa:bb', connected: true, nowMs: 2000) ==
            false &&
        debouncer.shouldEmit('bt:aa:bb', connected: false, nowMs: 1900) ==
            false &&
        debouncer.shouldEmit('bt:aa:bb', connected: false, nowMs: 2500) ==
            true &&
        debouncer.shouldEmit('bt:aa:bb', connected: true, nowMs: 3200) ==
            true,
    'SystemStatusDebouncer suppresses duplicate/brief flaps but confirms real reconnects',
  );

  // 9. External duplicate notification deduplication.
  _expect(
    isDuplicateExternalSystemNotification(
          appName: 'Blueman',
          summary: 'AirPods Pro',
          body: 'Connected',
          isCritical: false,
          bluetoothAlertsEnabled: true,
          wifiAlertsEnabled: false,
          dedupEnabled: true,
        ) ==
        true,
    'routine Blueman connected notice deduplicated when BT status alerts enabled',
  );
  _expect(
    isDuplicateExternalSystemNotification(
          appName: 'Blueman',
          summary: 'Pairing Request',
          body: 'Confirm PIN 123456',
          isCritical: false,
          bluetoothAlertsEnabled: true,
          wifiAlertsEnabled: false,
          dedupEnabled: true,
        ) ==
        false,
    'Bluetooth pairing confirmation is NEVER suppressed',
  );
  _expect(
    isDuplicateExternalSystemNotification(
          appName: 'NetworkManager',
          summary: 'Connection Established',
          body: 'Connected to HomeWiFi',
          isCritical: false,
          bluetoothAlertsEnabled: true,
          wifiAlertsEnabled: false,
          dedupEnabled: true,
        ) ==
        false,
    'NetworkManager notice not suppressed when shell Wi-Fi status alerts are disabled',
  );
  _expect(
    isDuplicateExternalSystemNotification(
          appName: 'nm-applet',
          summary: 'Connection Established',
          body: 'Connected to HomeWiFi',
          isCritical: true,
          bluetoothAlertsEnabled: true,
          wifiAlertsEnabled: true,
          dedupEnabled: true,
        ) ==
        false,
    'critical alerts are NEVER suppressed by dedup',
  );

  // 10. Top-right stack vertical coordination.
  final offsets = computeTopRightStackOffsets(hudHeight: 62.0, toastHeight: 74.0);
  _expect(
    offsets.toastOffset == 72.0 && offsets.bannerOffset == 156.0,
    'top-right coordinator stacks HUD -> Toast -> Banners cleanly without overlap',
  );
  final noHud = computeTopRightStackOffsets(hudHeight: 0.0, toastHeight: 74.0);
  _expect(
    noHud.toastOffset == 0.0 && noHud.bannerOffset == 84.0,
    'top-right coordinator collapses HUD slot when inactive',
  );

  // 11. DND passthrough + silentHistory + 1-hour temporary mute rules.
  _expect(
    shouldSurfaceBannerUnderDnd(
          doNotDisturb: true,
          isCritical: false,
          isPinnedRule: false,
        ) ==
        false &&
        shouldSurfaceBannerUnderDnd(
          doNotDisturb: true,
          isCritical: false,
          isPinnedRule: true,
        ) ==
            true &&
        shouldSurfaceBannerUnderDnd(
          doNotDisturb: true,
          isCritical: true,
          isPinnedRule: false,
        ) ==
            true,
    'DND blocks normal banners while surfacing critical and pinTop rules',
  );

  final tmpDir = await Directory.systemTemp.createTemp('denial_ntf_rules_');
  try {
    var fakeNow = DateTime(2026, 12, 23, 10, 0);
    final store = NotificationHistoryStore(
      file: File('${tmpDir.path}/history.json'),
      clock: () => fakeNow,
    );
    store.addRule(
      NotificationFilterRule(
        id: 'mute_1h_chat',
        appPattern: 'ChatApp',
        action: NotificationRuleAction.mute,
        expiresAtMs: fakeNow.add(const Duration(hours: 1)).millisecondsSinceEpoch,
      ),
    );
    store.addRule(
      const NotificationFilterRule(
        id: 'quiet_mail',
        appPattern: 'MailApp',
        action: NotificationRuleAction.silentHistory,
      ),
    );
    _expect(
      store.evaluateAction(appName: 'ChatApp', summary: 'hi') ==
          NotificationRuleAction.mute,
      '1-hour mute rule is active before expiry',
    );
    _expect(
      store.evaluateAction(appName: 'MailApp', summary: 'new mail') ==
          NotificationRuleAction.silentHistory,
      'silentHistory rule matches MailApp',
    );
    final quietEntry = store.record(appName: 'MailApp', summary: 'new mail');
    _expect(
      quietEntry != null && store.totalCount == 1,
      'silentHistory still records entry in Notification Center history',
    );

    fakeNow = fakeNow.add(const Duration(hours: 1, minutes: 1));
    _expect(
      store.evaluateAction(appName: 'ChatApp', summary: 'hi') ==
          NotificationRuleAction.allow,
      '1-hour mute rule automatically expires after 1 hour',
    );
  } finally {
    await tmpDir.delete(recursive: true);
  }

  // 12. SystemStatusPreferences defaults & JSON round-trip.
  const def = SystemStatusPreferences.defaults;
  _expect(
    def.bluetoothAlerts &&
        def.powerAlerts &&
        !def.wifiAlerts &&
        def.deviceAndFocusAlerts &&
        def.externalStatusDedup,
    'SystemStatusPreferences defaults match restrained design (Wi-Fi off by default)',
  );
  final custom = def.copyWith(wifiAlerts: true, externalStatusDedup: false);
  _expect(
    SystemStatusPreferences.fromJson(custom.toJson()) == custom,
    'SystemStatusPreferences JSON round-trip matches',
  );

  // 13. Spotlight plain-Space Quick Look text-input interception guard.
  _expect(
    isSingleSpaceInsertion('', ' ', 1) == true,
    'single space into empty search box is recognized',
  );
  _expect(
    isSingleSpaceInsertion('dart', 'dart ', 5) == true,
    'trailing single space insertion is recognized',
  );
  _expect(
    isSingleSpaceInsertion('ab', 'a b', 2) == true,
    'mid-text single space insertion is recognized',
  );
  _expect(
    isSingleSpaceInsertion('', 'a', 1) == false,
    'non-space character is not intercepted',
  );
  _expect(
    isSingleSpaceInsertion('foo ', 'foo', 3) == false,
    'deletion is not intercepted',
  );
  _expect(
    isSingleSpaceInsertion('', '  ', 2) == false,
    'multi-char paste is not intercepted',
  );

  // 14. Panel-collision predicates for Spotlight, Control Center, and Island.
  _expect(
    doesOpenPanelBlockTopRightSurface(null) == false &&
        doesOpenPanelBlockTopRightSurface('mac.omni_launcher') == false &&
        doesOpenPanelBlockTopRightSurface('settings') == false &&
        doesOpenPanelBlockTopRightSurface('mac.control_center') == true &&
        doesOpenPanelBlockTopRightSurface('mac.notification_center') == true &&
        doesOpenPanelBlockTopRightSurface('bluetooth') == true,
    'Spotlight and Settings do not hide top-right banners/toasts, while top-right panels do',
  );
  _expect(
    doesOpenPanelBlockIslandHud(
          'mac.omni_launcher',
          isVolume: true,
          isBrightness: false,
        ) ==
        false &&
        doesOpenPanelBlockIslandHud(
          'volume',
          isVolume: true,
          isBrightness: false,
        ) ==
        true &&
        doesOpenPanelBlockIslandHud(
          'mac.control_center',
          isVolume: false,
          isBrightness: true,
        ) ==
        true &&
        doesOpenPanelBlockIslandHud(
          'bluetooth',
          isVolume: true,
          isBrightness: false,
        ) ==
        false,
    'Dynamic Island volume/brightness HUD only yields to matching slider panels',
  );
  _expect(
    doesOpenPanelBlockIslandStatus('mac.omni_launcher') == false &&
        doesOpenPanelBlockIslandStatus('mac.control_center') == false &&
        doesOpenPanelBlockIslandStatus('bluetooth') == false &&
        doesOpenPanelBlockIslandStatus('overview') == true &&
        doesOpenPanelBlockIslandStatus('launchpad') == true,
    'Dynamic Island status alerts remain active over Spotlight/CC/Bluetooth and yield only to immersive overlays',
  );

  print('quick_look_and_notifications_test: all assertions passed');
}
