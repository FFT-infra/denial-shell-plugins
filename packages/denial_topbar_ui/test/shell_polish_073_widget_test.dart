import 'dart:io';
import 'dart:typed_data';

import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/drops.dart' show ApplicationDrop;
import 'package:denial_flutter_sdk/system_services.dart' show PowerProfile;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellDragPayload,
        ShellDragPayloadKind,
        ShellDragPoint,
        ShellSurfaceAnchor,
        shellCrossSurfaceDragBus;
import 'package:denial_services/outbound_drag.dart' show ShellOutboundDrag;
import 'package:denial_topbar_ui/src/bar_settings.dart' show BarCcOpenMotion;
import 'package:denial_topbar_ui/src/island/island_drop_shelf.dart';
import 'package:denial_topbar_ui/src/panels/desktop_widget_drop.dart';
import 'package:denial_topbar_ui/src/shell_power_profiles.dart';
import 'package:denial_topbar_ui/src/surface/cross_surface_drag_ghost.dart';
import 'package:denial_topbar_ui/src/surface/declarative_panel_layout.dart';
import 'package:denial_topbar_ui/src/surface/shell_window_frame_tiling.dart';
import 'package:denial_topbar_ui/src/surface/shell_window_frame_touch.dart';
import 'package:flutter/widgets.dart';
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

    test(
      'computeWindowTileRect & computeWindowArrangeRects cover macOS layouts',
      () {
        const work = Rect.fromLTWH(0, 32, 1920, 1048);
        final top = computeWindowTileRect(
          work,
          WindowTilePreset.topHalf,
          topInset: 0,
        );
        final bottom = computeWindowTileRect(
          work,
          WindowTilePreset.bottomHalf,
          topInset: 0,
        );
        expect(top.top, equals(32));
        expect(top.height, equals(524));
        expect(bottom.top, equals(556));
        expect(bottom.bottom, equals(1080));

        final two = computeWindowArrangeRects(
          work,
          WindowTilePreset.arrangeLeftRight,
        );
        expect(two, hasLength(2));
        expect(two[0].right, lessThan(two[1].left));

        final three = computeWindowArrangeRects(
          work,
          WindowTilePreset.arrangeThreePane,
        );
        expect(three, hasLength(3));
        expect(three[0].height, equals(work.height));
        expect(three[1].bottom, lessThan(three[2].top));

        final four = computeWindowArrangeRects(
          work,
          WindowTilePreset.arrangeQuarters,
        );
        expect(four, hasLength(4));
        expect(four[0].right, lessThan(four[1].left));
        expect(four[0].bottom, lessThan(four[2].top));
      },
    );

    testWidgets(
      'WindowFrameFloatingTilePopover opens Full Screen submenu and fires onDisposed',
      (tester) async {
        WindowTilePreset? picked;
        var disposed = false;
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: WindowFrameFloatingTilePopover(
                dark: false,
                accent: const Color(0xFF007AFF),
                maximized: false,
                onSelect: (p) => picked = p,
                onDisposed: () => disposed = true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.bySemanticsLabel('Left'), findsOneWidget);
        expect(find.bySemanticsLabel('Full Screen'), findsOneWidget);
        expect(find.bySemanticsLabel('Entire Screen'), findsNothing);

        await tester.tap(find.bySemanticsLabel('Full Screen'));
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('Entire Screen'), findsOneWidget);

        await tester.tap(find.bySemanticsLabel('Entire Screen'));
        expect(picked, equals(WindowTilePreset.fullscreen));

        await tester.pumpWidget(const SizedBox.shrink());
        expect(disposed, isTrue);
      },
    );

    testWidgets(
      'WindowFrameTouchTrafficCapsule triggers enlarged touch actions and disposes cleanly',
      (tester) async {
        final scrub = TrafficLightTouchScrubController();
        addTearDown(scrub.dispose);
        TrafficLightTouchAction? acted;
        var disposed = false;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: WindowFrameTouchTrafficCapsule(
                dark: false,
                accent: const Color(0xFF007AFF),
                palette: KitWindowFrameSpec.macos.resolvePalette(
                  dark: false,
                  active: true,
                  accentArgb: 0xFF007AFF,
                ),
                maximized: false,
                enableTile: true,
                scrubController: scrub,
                onAction: (a) => acted = a,
                onDisposed: () => disposed = true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.bySemanticsLabel('Close'), findsOneWidget);
        expect(find.bySemanticsLabel('Minimize'), findsOneWidget);
        expect(find.bySemanticsLabel('Full Screen'), findsOneWidget);
        expect(find.bySemanticsLabel('Tile & Arrange'), findsOneWidget);

        await tester.tap(find.bySemanticsLabel('Tile & Arrange'));
        expect(acted, equals(TrafficLightTouchAction.tileMenu));

        await tester.pumpWidget(const SizedBox.shrink());
        expect(disposed, isTrue);
      },
    );
  });

  group('Control Center motion and keyed surface preservation', () {
    test('wrapDeclarativeMotion keeps floating dissolve pure in-place', () {
      const marker = SizedBox(key: ValueKey<String>('cc-inner'));
      final wrapped = wrapDeclarativeMotion(
        child: marker,
        animation: const AlwaysStoppedAnimation<double>(0.5),
        anchor: ShellSurfaceAnchor.topTrailing,
        openMotion: BarCcOpenMotion.dissolve,
        fadeOpacity: false,
        panelEntry: KitPanelEntry.grow,
      );
      expect(identical(wrapped, marker), isTrue);
    });

    testWidgets(
      'keyed positionDeclarativeSurface preserves child state when backdrop toggles',
      (tester) async {
        var initCount = 0;
        Widget buildHarness(bool showBackdrop) => Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 800,
            height: 600,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (showBackdrop)
                  const Positioned(
                    key: ValueKey<String>('declarative_backdrop_effect'),
                    right: 0,
                    top: 0,
                    width: 400,
                    height: 500,
                    child: SizedBox.expand(),
                  ),
                positionDeclarativeSurface(
                  key: const ValueKey<String>('declarative_panel_surface'),
                  child: _InitCounter(onInit: () => initCount++),
                  anchor: ShellSurfaceAnchor.topTrailing,
                  width: 342,
                  height: null,
                  leftPad: 16,
                  rightPad: 12,
                  topPad: 36,
                  bottomPad: 16,
                  sceneWidth: 800,
                ),
              ],
            ),
          ),
        );

        await tester.pumpWidget(buildHarness(true));
        expect(initCount, equals(1));

        // Toggling the optional backdrop off and back on must never remount
        // the keyed panel surface or reset subpage tileMorph state.
        await tester.pumpWidget(buildHarness(false));
        expect(initCount, equals(1));
        await tester.pumpWidget(buildHarness(true));
        expect(initCount, equals(1));
      },
    );
  });

  group('macOS global drag-and-drop interactivity', () {
    test('ShellOutboundDrag classifies images and encodes RFC 2483 URI lists', () {
      expect(ShellOutboundDrag.isImagePath('/tmp/shot.PNG'), isTrue);
      expect(ShellOutboundDrag.isImagePath('/tmp/photo.webp'), isTrue);
      expect(ShellOutboundDrag.isImagePath('/tmp/notes.md'), isFalse);
      expect(
        ShellOutboundDrag.imageMimeForPath('/tmp/photo.jpeg'),
        equals('image/jpeg'),
      );
      expect(
        ShellOutboundDrag.encodeUriList(<String>[
          '/tmp/a.png',
          '/tmp/b space.txt',
          '/tmp/a.png',
        ]),
        equals('file:///tmp/a.png\r\nfile:///tmp/b%20space.txt\r\n'),
      );
    });

    test('IslandDropShelfStore persists raw dropped image bytes to cache', () {
      final tmp = Directory.systemTemp.createTempSync('denial_island_drop_');
      try {
        final store = IslandDropShelfStore();
        final drop = ApplicationDrop(
          'image/png',
          Uint8List.fromList(const <int>[137, 80, 78, 71, 13, 10, 26, 10]),
        );
        final added = store.stashDrop(drop, cacheDir: tmp);
        expect(added, equals(1));
        expect(store.items.first.isFile, isTrue);
        expect(store.items.first.isImage, isTrue);
        expect(File(store.items.first.path!).existsSync(), isTrue);
      } finally {
        tmp.deleteSync(recursive: true);
      }
    });

    test('Desktop widget drop helpers merge notes, todos, and wallpaper paths', () {
      expect(
        mergeDroppedTextIntoNotes(
          'Line 1',
          text: 'Line 2',
        ),
        equals('Line 1\nLine 2'),
      );
      expect(
        mergeDroppedTextIntoNotes(
          '',
          filePaths: const <String>['/tmp/a.pdf', '/tmp/b.png'],
        ),
        equals('/tmp/a.pdf\n/tmp/b.png'),
      );
      expect(
        extractTodoTitlesFromDroppedText(
          '- [ ] Buy milk\n* Call Alex\n1. Ship release\n\nPlain task',
        ),
        equals(const <String>[
          'Buy milk',
          'Call Alex',
          'Ship release',
          'Plain task',
        ]),
      );
      expect(
        extractFirstDroppedImagePath(
          filePaths: const <String>['/tmp/readme.md', '/tmp/sunset.jpg'],
        ),
        equals('/tmp/sunset.jpg'),
      );
    });

    testWidgets(
      'ShellCrossSurfaceDragGhostOverlay renders multi-item card and animates snap-back',
      (tester) async {
        addTearDown(() => shellCrossSurfaceDragBus.cancelDrag());
        await tester.pumpWidget(
          const ShellTheme(
            data: ShellThemeData(),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SizedBox(
                width: 800,
                height: 600,
                child: ShellCrossSurfaceDragGhostOverlay(),
              ),
            ),
          ),
        );

        shellCrossSurfaceDragBus.beginDrag(
          const ShellDragPayload(
            kind: ShellDragPayloadKind.file,
            id: '/tmp/alpha.txt',
            sourceSurfaceId: 'island.shelf',
            label: 'alpha.txt',
            extra: <String, Object?>{
              'paths': <String>['/tmp/alpha.txt', '/tmp/beta.txt'],
              'count': 2,
            },
          ),
          const ShellDragPoint(120, 140),
        );
        await tester.pump();
        // macOS entity preview shows bare icon + count pill (no verbose text caption).
        expect(find.text('2'), findsOneWidget);
        expect(find.text('alpha.txt'), findsNothing);

        shellCrossSurfaceDragBus.updatePointer(const ShellDragPoint(240, 200));
        await tester.pump(const Duration(milliseconds: 16));
        shellCrossSurfaceDragBus.cancelDrag();
        await tester.pump(const Duration(milliseconds: 60));
        // Mid snap-back animation: preview stays alive while flying back.
        expect(find.text('2'), findsOneWidget);
        // After snap-back completes: preview settles cleanly.
        await tester.pump(const Duration(milliseconds: 260));
        expect(find.text('2'), findsNothing);
      },
    );
  });
}

class _InitCounter extends StatefulWidget {
  const _InitCounter({required this.onInit});

  final VoidCallback onInit;

  @override
  State<_InitCounter> createState() => _InitCounterState();
}

class _InitCounterState extends State<_InitCounter> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) => const SizedBox(width: 100, height: 100);
}
