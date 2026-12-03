import 'dart:async';
import 'dart:io';

import 'package:denial_dock_ui/src/dock_extras.dart';
import 'package:denial_dock_ui/src/dock_trash_watch.dart';

Future<void> _waitUntil(
  bool Function() predicate, {
  Duration timeout = const Duration(seconds: 2),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!predicate()) {
    if (DateTime.now().isAfter(deadline)) {
      throw StateError('Timed out waiting for DockTrashWatcher event');
    }
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }
}

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}

Future<void> main() async {
  final tempBase = Directory.systemTemp.createTempSync('denial_trash_watch_');
  try {
    // Tests 1-3: File add, file delete, and external delete-and-recreate of
    // `files/` (inode replacement self-healing).
    final trashRoot = Directory('${tempBase.path}/case1/Trash');
    final filesDir = Directory('${trashRoot.path}/files')
      ..createSync(recursive: true);

    var changeCount = 0;
    final watcher = DockTrashWatcher(
      resolveRoots: () async => <String>[trashRoot.path],
      onChange: () => changeCount++,
      debounce: const Duration(milliseconds: 40),
    );
    await watcher.start();
    _expect(watcher.activeWatcherCount >= 2, 'attaches files and parent watchers');

    // Test 1: Adding a file fires onChange promptly.
    final probeA = File('${filesDir.path}/a.txt')..writeAsStringSync('hello');
    await _waitUntil(() => changeCount >= 1);
    _expect(
      DockExtras.countTrash(<String>[trashRoot.path]) == 1,
      'trash count increments on create',
    );

    // Test 2: Removing a file fires onChange promptly.
    final beforeDelete = changeCount;
    probeA.deleteSync();
    await _waitUntil(() => changeCount > beforeDelete);
    _expect(
      DockExtras.countTrash(<String>[trashRoot.path]) == 0,
      'trash count decrements on delete',
    );

    // Test 3: External delete-and-recreate of `files/` re-attaches watcher to
    // the new inode so subsequent writes still fire immediately.
    final beforeRecreate = changeCount;
    filesDir.deleteSync(recursive: true);
    await _waitUntil(() => changeCount > beforeRecreate);
    await Future<void>.delayed(const Duration(milliseconds: 60));

    final beforeRecreatedCreate = changeCount;
    filesDir.createSync(recursive: true);
    await _waitUntil(() => changeCount > beforeRecreatedCreate);
    await Future<void>.delayed(const Duration(milliseconds: 60));

    final beforePostHealWrite = changeCount;
    File('${filesDir.path}/after_heal.txt').writeAsStringSync('reattached');
    await _waitUntil(() => changeCount > beforePostHealWrite);
    _expect(
      DockExtras.countTrash(<String>[trashRoot.path]) == 1,
      'detects new files after files/ inode replacement',
    );

    // Test 5 (part 1): Clean disposal drops every watcher and ignores events.
    await watcher.dispose();
    _expect(
      watcher.activeWatcherCount == 0,
      'dispose drops all active watchers',
    );
    final countAfterDispose = changeCount;
    File('${filesDir.path}/ignored.txt').writeAsStringSync('nope');
    await Future<void>.delayed(const Duration(milliseconds: 120));
    _expect(
      changeCount == countAfterDispose,
      'disposed watcher never fires onChange',
    );

    // Test 4: Starting when only `~/.local/share` exists, then creating
    // `Trash/files` later automatically picks up the new directory and events
    // with zero polling timer.
    final dataShare = Directory('${tempBase.path}/case2/share')
      ..createSync(recursive: true);
    final lazyTrashRoot = Directory('${dataShare.path}/Trash');
    var lazyChanges = 0;
    final lazyWatcher = DockTrashWatcher(
      resolveRoots: () async => <String>[lazyTrashRoot.path],
      onChange: () => lazyChanges++,
      debounce: const Duration(milliseconds: 40),
    );
    await lazyWatcher.start();
    _expect(
      lazyWatcher.activeWatcherCount >= 1,
      'attaches ancestor watcher before Trash/files exists',
    );

    final lazyFiles = Directory('${lazyTrashRoot.path}/files')
      ..createSync(recursive: true);
    await _waitUntil(() => lazyChanges >= 1);
    await Future<void>.delayed(const Duration(milliseconds: 60));

    final beforeLazyWrite = lazyChanges;
    File('${lazyFiles.path}/first.txt').writeAsStringSync('late_trash');
    await _waitUntil(() => lazyChanges > beforeLazyWrite);
    _expect(
      DockExtras.countTrash(<String>[lazyTrashRoot.path]) == 1,
      'counts items created after delayed Trash/files creation',
    );

    await lazyWatcher.dispose();
    _expect(
      lazyWatcher.activeWatcherCount == 0,
      'lazy watcher cleans up cleanly on dispose',
    );

    // Test helper for default mount watch directories.
    final mounts = defaultTrashMountWatchDirs(<String, String>{'USER': 'alice'});
    _expect(
      mounts.length == 2 &&
          mounts[0] == '/run/media/alice' &&
          mounts[1] == '/media/alice',
      'defaultTrashMountWatchDirs resolves per-user media directories',
    );
    _expect(
      defaultTrashMountWatchDirs(const <String, String>{}).isEmpty,
      'defaultTrashMountWatchDirs returns empty when USER is unset',
    );

    // Test 6: Removable-media mount hotplug under mountWatchDirs creates a new
    // mount directory + `.Trash-1000/files` dynamically and fires onChange.
    final mediaRoot = Directory('${tempBase.path}/case3/media')
      ..createSync(recursive: true);
    var hotplugChanges = 0;
    Future<List<String>> resolveHotplugRoots() async {
      final roots = <String>[];
      if (mediaRoot.existsSync()) {
        for (final entity in mediaRoot.listSync(followLinks: false)) {
          if (entity is Directory) {
            roots.add('${entity.path}/.Trash-1000');
          }
        }
      }
      return roots;
    }

    final hotplugWatcher = DockTrashWatcher(
      resolveRoots: resolveHotplugRoots,
      mountWatchDirs: <String>[mediaRoot.path],
      onChange: () => hotplugChanges++,
      debounce: const Duration(milliseconds: 40),
    );
    await hotplugWatcher.start();
    _expect(
      hotplugWatcher.activeWatcherCount >= 1,
      'attaches mountWatchDirs subscription before removable media mounts',
    );

    final usbFiles = Directory('${mediaRoot.path}/usb_drive/.Trash-1000/files')
      ..createSync(recursive: true);
    await _waitUntil(() => hotplugChanges >= 1);
    await Future<void>.delayed(const Duration(milliseconds: 60));

    final beforeUsbWrite = hotplugChanges;
    File('${usbFiles.path}/pic.png').writeAsStringSync('mount_item');
    await _waitUntil(() => hotplugChanges > beforeUsbWrite);
    final mountedRoots = await resolveHotplugRoots();
    _expect(
      DockExtras.countTrash(mountedRoots) == 1,
      'hotplug mount trash item is counted immediately without polling',
    );

    await hotplugWatcher.dispose();
    _expect(
      hotplugWatcher.activeWatcherCount == 0,
      'hotplug watcher cleans up cleanly on dispose',
    );

    // 7. Regression: unreadable (chmod 000) mounts and non-directory paths
    // (like nsfs / root-only /run/credentials) must NEVER livelock start() or
    // block real trash notifications.
    final lockedDir = Directory('${tempBase.path}/locked_mount')..createSync();
    final fakeFileMount = File('${tempBase.path}/nsfs_file')
      ..writeAsStringSync('ns');
    final realTrash = Directory('${tempBase.path}/healthy/Trash/files')
      ..createSync(recursive: true);
    Process.runSync('chmod', <String>['000', lockedDir.path]);
    try {
      var healthyChanges = 0;
      final resilient = DockTrashWatcher(
        resolveRoots: () async => <String>[
          '${tempBase.path}/healthy/Trash',
          '${lockedDir.path}/.Trash-1000',
          '${fakeFileMount.path}/.Trash-1000',
        ],
        onChange: () => healthyChanges++,
        debounce: const Duration(milliseconds: 40),
      );
      final sw = Stopwatch()..start();
      await resilient.start().timeout(const Duration(seconds: 2));
      sw.stop();
      _expect(
        sw.elapsedMilliseconds < 1500,
        'start() finishes quickly without livelock on unreadable mounts (${sw.elapsedMilliseconds}ms)',
      );
      File('${realTrash.path}/ok.txt').writeAsStringSync('works');
      await _waitUntil(() => healthyChanges >= 1);
      await resilient.dispose();
    } finally {
      Process.runSync('chmod', <String>['755', lockedDir.path]);
    }

    stdout.writeln('All dock trash watch tests passed.');
  } finally {
    if (tempBase.existsSync()) {
      tempBase.deleteSync(recursive: true);
    }
  }
}
