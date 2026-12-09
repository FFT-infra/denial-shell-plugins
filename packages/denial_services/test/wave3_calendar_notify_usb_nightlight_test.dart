import 'dart:convert';
import 'dart:io';

import 'package:denial_services/calendar_agenda_service.dart';
import 'package:denial_services/night_light_state.dart';
import 'package:denial_services/notification_history_store.dart';
import 'package:denial_services/removable_storage_service.dart';
import 'package:denial_services/shell_data_bus.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError(
      'wave3_calendar_notify_usb_nightlight_test failed: $message',
    );
  }
}

Future<void> _testRemoteIcsAndCalDavSync() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  var icsRequests = 0;
  var calDavMethodSeq = <String>[];
  String? capturedAuth;

  server.listen((req) async {
    final path = req.uri.path;
    if (path == '/feed.ics') {
      icsRequests++;
      final inm = req.headers.value(HttpHeaders.ifNoneMatchHeader);
      if (inm == '"etag-v1"') {
        req.response.statusCode = HttpStatus.notModified;
        await req.response.close();
        return;
      }
      req.response.statusCode = HttpStatus.ok;
      req.response.headers.set(HttpHeaders.etagHeader, '"etag-v1"');
      req.response.headers.set(
        HttpHeaders.lastModifiedHeader,
        'Mon, 07 Dec 2026 08:00:00 GMT',
      );
      req.response.write('''
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:remote-1
SUMMARY:Remote Team Standup
DTSTART:20261207T150000
DTEND:20261207T153000
END:VEVENT
END:VCALENDAR
''');
      await req.response.close();
      return;
    }

    if (path == '/caldav/report') {
      calDavMethodSeq.add(req.method);
      capturedAuth = req.headers.value(HttpHeaders.authorizationHeader);
      req.response.statusCode = 207;
      req.response.write('''
<?xml version="1.0" encoding="utf-8"?>
<D:multistatus xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">
  <D:response>
    <D:propstat>
      <D:prop>
        <C:calendar-data>BEGIN:VCALENDAR
BEGIN:VEVENT
UID:caldav-1
SUMMARY:CalDAV Sprint Review
DTSTART:20261207T160000
DTEND:20261207T170000
END:VEVENT
</VCALENDAR></C:calendar-data>
      </D:prop>
    </D:propstat>
  </D:response>
</D:multistatus>
''');
      await req.response.close();
      return;
    }

    if (path == '/caldav/propfind/') {
      calDavMethodSeq.add(req.method);
      if (req.method == 'REPORT') {
        req.response.statusCode = HttpStatus.methodNotAllowed;
        await req.response.close();
        return;
      }
      if (req.method == 'PROPFIND') {
        req.response.statusCode = 207;
        req.response.write('''
<?xml version="1.0" encoding="utf-8"?>
<D:multistatus xmlns:D="DAV:">
  <D:response><D:href>/caldav/propfind/item.ics</D:href></D:response>
</D:multistatus>
''');
        await req.response.close();
        return;
      }
    }

    if (path == '/caldav/propfind/item.ics') {
      req.response.statusCode = HttpStatus.ok;
      req.response.write('''
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:propfind-1
SUMMARY:PROPFIND Fallback Event
DTSTART:20261207T180000
DTEND:20261207T190000
END:VEVENT
END:VCALENDAR
''');
      await req.response.close();
      return;
    }

    req.response.statusCode = HttpStatus.notFound;
    await req.response.close();
  });

  try {
    final base = 'http://127.0.0.1:${server.port}';
    final client = CalendarRemoteSyncClient(
      environment: const <String, String>{'CAL_PASS': 's3cr3t'},
    );

    const webcalSub = CalendarSubscriptionConfig(
      id: 'sub_webcal',
      name: 'WebCal',
      url: 'webcal://example.com/team.ics',
    );
    _expect(
      webcalSub.normalizedHttpUrl == 'https://example.com/team.ics',
      'webcal:// must normalize to https://',
    );

    final icsSub = CalendarSubscriptionConfig(
      id: 'sub_ics',
      name: 'Remote ICS',
      url: '$base/feed.ics',
      colorHex: '#0a84ff',
    );

    final firstIcs = await client.syncSubscription(icsSub);
    _expect(
      firstIcs.ok &&
          !firstIcs.fromCache &&
          firstIcs.events.length == 1 &&
          firstIcs.events.single.title == 'Remote Team Standup' &&
          firstIcs.events.single.calendarName == 'Remote ICS',
      'Initial ICS fetch failed',
    );

    final secondIcs = await client.syncSubscription(icsSub);
    _expect(
      secondIcs.ok &&
          secondIcs.fromCache &&
          secondIcs.events.length == 1 &&
          icsRequests == 2,
      'Second ICS fetch should hit ETag 304 cache',
    );

    final caldavSub = CalendarSubscriptionConfig(
      id: 'sub_caldav',
      name: 'Work CalDAV',
      url: '$base/caldav/report',
      kind: 'caldav',
      username: 'alice',
      passwordEnvVar: 'CAL_PASS',
    );
    final caldavRes = await client.syncSubscription(caldavSub);
    _expect(
      caldavRes.ok &&
          caldavRes.events.length == 1 &&
          caldavRes.events.single.title == 'CalDAV Sprint Review',
      'CalDAV REPORT sync failed: ${caldavRes.error}',
    );
    _expect(
      capturedAuth == 'Basic ${base64Encode(utf8.encode('alice:s3cr3t'))}',
      'CalDAV Basic auth header mismatch: $capturedAuth',
    );

    final propfindSub = CalendarSubscriptionConfig(
      id: 'sub_prop',
      name: 'Propfind CalDAV',
      url: '$base/caldav/propfind/',
      kind: 'caldav',
      username: 'alice',
      token: 'tok',
    );
    final propRes = await client.syncSubscription(propfindSub);
    _expect(
      propRes.ok &&
          propRes.events.length == 1 &&
          propRes.events.single.title == 'PROPFIND Fallback Event' &&
          calDavMethodSeq.contains('PROPFIND'),
      'CalDAV PROPFIND fallback failed',
    );

    // Cross-origin CalDAV hrefs must be ignored to prevent SSRF/credential leak.
    final filteredHrefs = extractCalDavIcsHrefs(
      '''
<D:multistatus xmlns:D="DAV:">
  <D:response><D:href>/caldav/ok.ics</D:href></D:response>
  <D:response><D:href>https://evil.example/steal.ics</D:href></D:response>
  <D:response><D:href>http://127.0.0.1:9999/other-port.ics</D:href></D:response>
</D:multistatus>
''',
      Uri.parse('$base/caldav/'),
    );
    _expect(
      filteredHrefs.length == 1 && filteredHrefs.single.path == '/caldav/ok.ics',
      'extractCalDavIcsHrefs must drop cross-origin hrefs: $filteredHrefs',
    );

    // CalendarAgendaService bus merge test.
    final tmpDir = await Directory.systemTemp.createTemp('denial_cal_remote_');
    try {
      final bus = ShellDataBus();
      final now = DateTime(2026, 12, 7, 14, 0, 0);
      final svc = CalendarAgendaService(
        bus: bus,
        directories: <String>[tmpDir.path],
        clock: () => now,
        remoteSyncClient: client,
        subscriptionsProvider: () => <CalendarSubscriptionConfig>[
          icsSub,
          caldavSub,
        ],
      );
      final payload = await svc.refresh(force: true);
      _expect(
        payload['todayCount'] == 2 &&
            payload['subscriptionCount'] == 2 &&
            payload['remoteEventCount'] == 2,
        'CalendarAgendaService must merge remote events onto bus: $payload',
      );
      svc.dispose();
    } finally {
      if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
    }
  } finally {
    await server.close(force: true);
  }
}

Future<void> _testNotificationHistoryStore() async {
  final tmp = await Directory.systemTemp.createTemp('denial_w3_notif_');
  try {
    final file = File('${tmp.path}/history.json');
    var nowMs = 1700000000000;
    final store = NotificationHistoryStore(
      file: file,
      maxEntries: 50,
      clock: () => DateTime.fromMillisecondsSinceEpoch(nowMs),
    );

    store.setRules(const <NotificationFilterRule>[
      NotificationFilterRule(
        id: 'mute_spam',
        appPattern: 'PromoApp',
        action: NotificationRuleAction.mute,
      ),
      NotificationFilterRule(
        id: 'pin_ci',
        keywordPattern: 'deploy failed',
        action: NotificationRuleAction.pinTop,
      ),
    ]);

    final muted = store.record(
      appName: 'PromoApp',
      summary: '50% off',
      body: 'Click now',
    );
    _expect(muted == null, 'Mute rule must suppress notification');

    nowMs += 1000;
    final pinned = store.record(
      appName: 'GitLab',
      summary: 'Pipeline alert',
      body: 'Deploy failed on main',
    );
    _expect(pinned != null && pinned.pinned, 'pinTop rule must pin entry');

    nowMs += 1000;
    store.record(
      appName: 'Slack',
      summary: 'New message',
      body: 'Hello team',
    );
    nowMs += 1000;
    final dup = store.record(
      appName: 'Slack',
      summary: 'New message',
      body: 'Hello team',
    );
    _expect(dup != null && dup.count == 2, 'Duplicate should increment count');

    final all = store.entries();
    _expect(
      all.length == 2 && all.first.appName == 'GitLab' && all.first.pinned,
      'Pinned entry must sort before newer unpinned entry',
    );

    final searched = store.entries(query: 'hello');
    _expect(
      searched.length == 1 && searched.single.appName == 'Slack',
      'Search query filter failed',
    );

    final byApp = store.entries(appName: 'gitlab');
    _expect(
      byApp.length == 1 && byApp.single.summary == 'Pipeline alert',
      'App name filter failed',
    );

    store.markRead(pinned!.id);
    _expect(store.unreadCount == 1, 'unreadCount after markRead should be 1');

    // Reload from disk into fresh instance.
    final reloaded = NotificationHistoryStore(file: file)..load();
    _expect(
      reloaded.totalCount == 2 &&
          reloaded.rules.length == 2 &&
          reloaded.entries().first.pinned,
      'Notification history and rules must persist across reloads',
    );
  } finally {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  }
}

Future<void> _testRemovableStorageAndEject() async {
  const sampleLsblk = '''
{
  "blockdevices": [
    {
      "name": "nvme0n1",
      "path": "/dev/nvme0n1",
      "type": "disk",
      "tran": "nvme",
      "rm": false,
      "hotplug": false,
      "size": 512110190592,
      "children": [
        {
          "name": "nvme0n1p1",
          "path": "/dev/nvme0n1p1",
          "pkname": "nvme0n1",
          "type": "part",
          "fstype": "ext4",
          "size": 512000000000,
          "mountpoints": ["/"]
        }
      ]
    },
    {
      "name": "sdb",
      "path": "/dev/sdb",
      "type": "disk",
      "tran": "usb",
      "rm": true,
      "hotplug": true,
      "model": "SanDisk Ultra",
      "vendor": "SanDisk",
      "size": 31000000000,
      "children": [
        {
          "name": "sdb1",
          "path": "/dev/sdb1",
          "pkname": "sdb",
          "type": "part",
          "label": "BACKUP_USB",
          "fstype": "exfat",
          "size": 30999000000,
          "mountpoints": ["/run/media/user/BACKUP_USB"]
        }
      ]
    }
  ]
}
''';

  final parsed = parseLsblkRemovableDrives(sampleLsblk);
  _expect(
    parsed.length == 1 &&
        parsed.single.devicePath == '/dev/sdb1' &&
        parsed.single.parentDevicePath == '/dev/sdb' &&
        parsed.single.displayName == 'BACKUP_USB' &&
        parsed.single.isMounted,
    'lsblk parser failed: $parsed',
  );

  final invoked = <String>[];
  var unmountFail = false;
  final bus = ShellDataBus();
  final svc = RemovableStorageService(
    bus: bus,
    runner: (program, args, {timeout}) async {
      invoked.add('$program ${args.join(' ')}');
      if (program == 'lsblk') {
        return const (exitCode: 0, stdout: sampleLsblk);
      }
      if (program == 'udisksctl' && args.first == 'unmount' && unmountFail) {
        return const (exitCode: 1, stdout: 'target is busy');
      }
      return const (exitCode: 0, stdout: '');
    },
  );

  svc.attachToBus();
  _expect(!svc.isPolling && invoked.isEmpty, 'Zero-idle before subscribe');

  final sub = bus.subscribe(<String>['storage'], () {});
  await Future<void>.delayed(const Duration(milliseconds: 20));
  _expect(svc.isPolling, 'Polling activates on storage subscribe');

  final storageTopic = bus.readTopic('storage');
  _expect(
    storageTopic['available'] == true && storageTopic['count'] == 1,
    'storage bus payload mismatch: $storageTopic',
  );

  unmountFail = true;
  final failEject = await svc.safeEject(parsed.single);
  _expect(
    !failEject.ok &&
        failEject.message.contains('busy') &&
        !invoked.any((c) => c.startsWith('udisksctl power-off')),
    'Failed unmount must abort power-off',
  );

  unmountFail = false;
  invoked.clear();
  final okEject = await svc.safeEject(parsed.single);
  _expect(
    okEject.ok &&
        invoked.contains('udisksctl unmount -b /dev/sdb1') &&
        invoked.contains('udisksctl power-off -b /dev/sdb'),
    'safeEject must unmount partition then power-off parent disk: $invoked',
  );

  sub.cancel();
  svc.dispose();

  // Regression guard: unchanged refreshes must not re-notify subscribers, and
  // rapid re-subscribe (1 -> 0 -> 1) within refreshInterval must not trigger a
  // self-exciting lsblk loop.
  var now = DateTime.utc(2026, 12, 8, 12, 0, 0);
  var lsblkCalls = 0;
  var busNotifications = 0;
  final bus2 = ShellDataBus();
  final svc2 = RemovableStorageService(
    bus: bus2,
    clock: () => now,
    refreshInterval: const Duration(seconds: 30),
    runner: (program, args, {timeout}) async {
      if (program == 'lsblk') {
        lsblkCalls++;
        return const (exitCode: 0, stdout: sampleLsblk);
      }
      return const (exitCode: 0, stdout: '');
    },
  )..attachToBus();

  var sub2 = bus2.subscribe(<String>['storage'], () => busNotifications++);
  await Future<void>.delayed(const Duration(milliseconds: 20));
  _expect(
    lsblkCalls == 1 && busNotifications == 1,
    'Initial subscribe must probe once and notify once',
  );
  // Bounce demand 1 -> 0 -> 1 repeatedly within refreshInterval.
  for (var i = 0; i < 5; i++) {
    sub2.cancel();
    sub2 = bus2.subscribe(<String>['storage'], () => busNotifications++);
  }
  await Future<void>.delayed(const Duration(milliseconds: 20));
  _expect(
    lsblkCalls == 1,
    'Rapid resubscribe within refreshInterval must not re-run lsblk (got $lsblkCalls)',
  );
  // Forced refresh with identical drives must not re-notify subscribers.
  now = now.add(const Duration(seconds: 5));
  await svc2.refresh(force: true);
  _expect(
    lsblkCalls == 2 && busNotifications == 1,
    'Identical lsblk output must suppress redundant bus notifications',
  );
  sub2.cancel();
  svc2.dispose();

  // Event-driven block monitor disables polling timer and refreshes on events.
  void Function()? emitBlockEvent;
  void Function(bool)? setAvail;
  var eventLsblkCalls = 0;
  final bus3 = ShellDataBus();
  final svc3 = RemovableStorageService(
    bus: bus3,
    runner: (program, args, {timeout}) async {
      if (program == 'lsblk') eventLsblkCalls++;
      return const (exitCode: 0, stdout: sampleLsblk);
    },
    monitorFactory: ({required onEvent, required onAvailabilityChanged}) {
      emitBlockEvent = onEvent;
      setAvail = onAvailabilityChanged;
      return _FakeStorageMonitor(onStart: () async => true);
    },
  )..attachToBus();
  final sub3 = bus3.subscribe(<String>['storage'], () {});
  await Future<void>.delayed(const Duration(milliseconds: 20));
  _expect(
    svc3.isEventDriven && svc3.isPolling && eventLsblkCalls == 1,
    'Event-driven storage monitor should activate cleanly',
  );
  emitBlockEvent?.call();
  await Future<void>.delayed(const Duration(milliseconds: 20));
  _expect(
    eventLsblkCalls == 2,
    'Block event should trigger on-demand lsblk refresh',
  );
  setAvail?.call(false);
  _expect(
    !svc3.isEventDriven && svc3.isPolling,
    'Monitor exit should fall back to periodic timer seamlessly',
  );
  sub3.cancel();
  svc3.dispose();
}

class _FakeStorageMonitor implements StorageEventMonitorHandle {
  _FakeStorageMonitor({required this.onStart});
  final Future<bool> Function() onStart;
  @override
  Future<bool> start() => onStart();
  @override
  void dispose() {}
}

Future<void> _testNightLightDiagnostics() async {
  final fixedClock = DateTime.utc(2026, 12, 7, 12, 0, 0);

  final missing = await probeNightLightAvailability(
    clock: () => fixedClock,
    runner: (_, __, {timeout}) async => const (exitCode: 127, stdout: ''),
  );
  _expect(
    missing.checked &&
        !missing.available &&
        missing.lastExitCode == 127 &&
        missing.reason.isNotEmpty &&
        missing.zhReason.isNotEmpty,
    'Missing denialctl diagnostic mismatch',
  );

  final failed = await probeNightLightAvailability(
    clock: () => fixedClock,
    runner: (_, __, {timeout}) async => const (exitCode: 2, stdout: ''),
  );
  _expect(
    failed.checked && !failed.available && failed.lastExitCode == 2,
    'Failing denialctl diagnostic mismatch',
  );

  final ok = await probeNightLightAvailability(
    clock: () => fixedClock,
    runner: (_, __, {timeout}) async =>
        const (exitCode: 0, stdout: 'desktop LUT: none\n'),
  );
  _expect(
    ok.checked && ok.available && ok.lastExitCode == 0 && ok.reason.isEmpty,
    'Healthy denialctl diagnostic mismatch',
  );

  final coord = NightLightCoordinator(applyBackend: (_) async => true);
  coord.updateDiagnostic(missing);
  _expect(
    coord.diagnostic == missing &&
        coord.diagnostic.toJson()['lastExitCode'] == 127,
    'NightLightCoordinator diagnostic tracking mismatch',
  );
}

Future<void> main() async {
  await _testRemoteIcsAndCalDavSync();
  await _testNotificationHistoryStore();
  await _testRemovableStorageAndEject();
  await _testNightLightDiagnostics();
  stdout.writeln('wave3_calendar_notify_usb_nightlight_test passed');
}
