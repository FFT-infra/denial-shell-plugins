import 'dart:ui' show Rect;

import 'package:denial_flutter_sdk/system_services.dart' show PowerProfile;
import 'package:denial_topbar_ui/src/island/island_drop_shelf.dart';
import 'package:denial_topbar_ui/src/shell_power_profiles.dart';
import 'package:denial_topbar_ui/src/surface/shell_window_frame_tiling.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Denial 0.7.3 power profile discovery helpers', () {
    test('normalizeOfferedPowerProfiles normalizes aliases and orders canonically', () {
      expect(
        normalizeOfferedPowerProfiles(const <String>[
          'performance',
          'power-saver',
          'balanced',
          'unknown-mode',
          'powersave',
        ]),
        equals(const <String>[
          PowerProfile.powerSave,
          PowerProfile.balanced,
          PowerProfile.performance,
        ]),
      );
      expect(
        normalizeOfferedPowerProfiles(const <String>['balanced', 'power-saver']),
        equals(const <String>[
          PowerProfile.powerSave,
          PowerProfile.balanced,
        ]),
      );
      expect(
        normalizeOfferedPowerProfiles(const <String>[]),
        isEmpty,
      );
    });

    test('filterOfferedPowerProfiles falls back to all when unknown', () {
      const all = <String>[
        PowerProfile.powerSave,
        PowerProfile.balanced,
        PowerProfile.performance,
      ];
      expect(
        filterOfferedPowerProfiles(all, (s) => s, const <String>[]),
        equals(all),
      );
      expect(
        filterOfferedPowerProfiles(
          all,
          (s) => s,
          const <String>[PowerProfile.powerSave, PowerProfile.balanced],
        ),
        equals(const <String>[PowerProfile.powerSave, PowerProfile.balanced]),
      );
    });

    test('nextAvailablePowerProfile skips unsupported profiles', () {
      const twoModes = <String>[PowerProfile.powerSave, PowerProfile.balanced];
      expect(
        nextAvailablePowerProfile(PowerProfile.balanced, twoModes),
        equals(PowerProfile.powerSave),
      );
      expect(
        nextAvailablePowerProfile(PowerProfile.powerSave, twoModes),
        equals(PowerProfile.balanced),
      );
      expect(
        nextAvailablePowerProfile(PowerProfile.balanced, const <String>[]),
        equals(PowerProfile.performance),
      );
    });
  });

  group('Dynamic Island Wayland drop shelf', () {
    test('extractIslandDropItems parses file URIs, directories, and text snippets', () {
      final fileItems = extractIslandDropItems(
        uris: <Uri>[
          Uri.file('/tmp/demo/report.pdf'),
          Uri.file('/tmp/demo/folder/'),
          Uri.file('/tmp/demo/report.pdf'),
        ],
        isDirectoryCheck: (p) => p.endsWith('/folder'),
      );
      expect(fileItems.length, equals(2));
      expect(fileItems[0].label, equals('report.pdf'));
      expect(fileItems[0].isFile, isTrue);
      expect(fileItems[0].isDirectory, isFalse);
      expect(fileItems[1].label, equals('folder'));
      expect(fileItems[1].isDirectory, isTrue);

      final textFileList = extractIslandDropItems(
        text: 'file:///tmp/alpha.txt\nfile:///tmp/beta.txt\n',
        isDirectoryCheck: (_) => false,
      );
      expect(textFileList.length, equals(2));
      expect(textFileList.map((e) => e.label), equals(<String>['alpha.txt', 'beta.txt']));

      final snippet = extractIslandDropItems(text: '  hello   world  ');
      expect(snippet.length, equals(1));
      expect(snippet.first.isFile, isFalse);
      expect(snippet.first.label, equals('hello world'));
    });

    test('IslandDropShelfStore deduplicates, caps at 12, removes, and clears', () {
      final store = IslandDropShelfStore();
      var notifications = 0;
      store.addListener(() => notifications++);

      for (var i = 0; i < 15; i++) {
        store.addItems(<IslandDropShelfItem>[
          IslandDropShelfItem(id: 'file:/tmp/f$i', label: 'f$i', path: '/tmp/f$i'),
        ]);
      }
      expect(store.length, equals(IslandDropShelfStore.maxItems));
      expect(store.items.first.label, equals('f14'));
      expect(notifications, equals(15));

      store.removeById('file:/tmp/f14');
      expect(store.length, equals(11));
      store.clear();
      expect(store.isNotEmpty, isFalse);
    });
  });

  group('Window frame inline quick-tiling math', () {
    test('computeWindowTileRect calculates left, right, center, and fill accurately', () {
      const screen = Rect.fromLTWH(100, 0, 1920, 1080);
      final left = computeWindowTileRect(screen, WindowTilePreset.leftHalf);
      final right = computeWindowTileRect(screen, WindowTilePreset.rightHalf);
      final center = computeWindowTileRect(screen, WindowTilePreset.center);
      final fill = computeWindowTileRect(screen, WindowTilePreset.maximize);

      expect(left, equals(const Rect.fromLTWH(100, 32, 960, 1048)));
      expect(right, equals(const Rect.fromLTWH(1060, 32, 960, 1048)));
      expect(fill, equals(const Rect.fromLTWH(100, 32, 1920, 1048)));
      expect(center.left, greaterThan(screen.left));
      expect(center.right, lessThan(screen.right));
      expect(center.top, greaterThan(32));
      expect(center.bottom, lessThan(1080));
    });
  });
}
