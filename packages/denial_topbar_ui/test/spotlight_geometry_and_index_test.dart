import 'dart:io';

import 'package:denial_design/kit_store.dart';
import 'package:denial_topbar_ui/src/launcher/omni_file_index.dart';
import 'package:denial_topbar_ui/src/surface/declarative_panel_geometry_model.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('spotlight_geometry_and_index_test failed: $message');
  }
}

Future<void> main() async {
  // 1. DeclarativePanelGeometryConfig & JSON round-trip.
  final cfg = DeclarativePanelGeometryConfig.fromConfig(const <String, Object?>{
    'draggable': true,
    'resizable': true,
    'rememberGeometry': true,
    'minWidth': 520.0,
    'maxWidth': 1240.0,
    'minHeight': 220.0,
    'maxHeight': 920.0,
  });
  _expect(
    cfg.enabled &&
        cfg.draggable &&
        cfg.resizable &&
        cfg.minWidth == 520.0 &&
        cfg.maxWidth == 1240.0,
    'config parses draggable/resizable bounds',
  );

  const sampleGeo = DeclarativePanelGeometry(
    dx: 140.0,
    dy: -80.0,
    width: 920.0,
    height: 540.0,
    splitRatio: 0.46,
  );
  final roundTripped = DeclarativePanelGeometry.fromJson(sampleGeo.toJson());
  _expect(roundTripped == sampleGeo, 'geometry JSON round-trip matches');

  // 2. Safe-area clamping never strands a dragged panel off-screen.
  final clamped = clampDeclarativePanelGeometry(
    geometry: const DeclarativePanelGeometry(dx: 2000.0, dy: -900.0),
    sceneWidth: 1512.0,
    sceneHeight: 982.0,
    leftPad: 16.0,
    rightPad: 16.0,
    minTop: 38.0,
    defaultTop: 203.0,
    bottomPad: 16.0,
    visibleCardWidth: 640.0,
  );
  _expect(
    clamped.topY == 38.0 &&
        clamped.availHeight == 982.0 - 38.0 - 16.0 &&
        (clamped.dx - ((1512.0 - 32.0 - 640.0) * 0.5)).abs() < 0.01,
    'clampDeclarativePanelGeometry keeps panel inside work-area',
  );

  // 2b. Anchored edge/corner resize keeps opposite edge pinned to 0.0px drift.
  const snap = AnchoredResizeSnapshot(
    startLeft: 436.0,
    startRight: 1076.0, // width 640 centered on 1512 (stageCenterX = 756)
    startTop: 200.0,
    startBodyHeight: 360.0,
    stageCenterX: 756.0,
    leftPad: 16.0,
    rightPad: 16.0,
    sceneWidth: 1512.0,
    sceneHeight: 982.0,
    bottomPad: 16.0,
    headerHeight: 56.0,
  );
  final rightDrag = computeAnchoredPanelResize(
    snapshot: snap,
    totalDeltaDx: 180.0,
    totalDeltaDy: 120.0,
    edgeX: 1,
    edgeY: 1,
    minWidth: 520.0,
    maxWidth: 1240.0,
    minBodyHeight: 220.0,
    maxBodyHeight: 920.0,
  );
  final rightDragLeft = 756.0 + rightDrag.dx - rightDrag.width! * 0.5;
  final rightDragRight = 756.0 + rightDrag.dx + rightDrag.width! * 0.5;
  _expect(
    (rightDragLeft - snap.startLeft).abs() < 0.001 &&
        (rightDragRight - (snap.startRight + 180.0)).abs() < 0.001 &&
        (rightDrag.height! - 480.0).abs() < 0.001,
    'bottom-right resize pins left edge to 0.0px drift and tracks 1:1',
  );

  final leftDrag = computeAnchoredPanelResize(
    snapshot: snap,
    totalDeltaDx: -140.0,
    totalDeltaDy: 0.0,
    edgeX: -1,
    edgeY: 0,
    minWidth: 520.0,
    maxWidth: 1240.0,
    minBodyHeight: 220.0,
    maxBodyHeight: 920.0,
  );
  final leftDragRight = 756.0 + leftDrag.dx + leftDrag.width! * 0.5;
  final leftDragLeft = 756.0 + leftDrag.dx - leftDrag.width! * 0.5;
  _expect(
    (leftDragRight - snap.startRight).abs() < 0.001 &&
        (leftDragLeft - (snap.startLeft - 140.0)).abs() < 0.001 &&
        leftDrag.height == null,
    'left-edge resize pins right edge to 0.0px drift and tracks 1:1',
  );

  // 3. Persistent geometry store save/read/resetBySuffix.
  final tmpDir = await Directory.systemTemp.createTemp('denial_spot_geo_test_');
  try {
    final store = KitStore(File('${tmpDir.path}/store.json'));
    final geoStore = DeclarativePanelGeometryStore(store: store);
    geoStore.save('mac.omni_launcher', 'DSI-1', sampleGeo);
    _expect(
      geoStore.read('mac.omni_launcher', 'DSI-1') == sampleGeo,
      'geoStore persists per-output geometry',
    );
    final cleared = geoStore.resetBySuffix('.omni_launcher');
    _expect(
      cleared && geoStore.read('mac.omni_launcher', 'DSI-1').isDefault,
      'resetBySuffix clears saved omni_launcher geometry',
    );

    // 4. Shallow in-memory file index supports 0ms 1-char & acronym queries.
    final docs = Directory('${tmpDir.path}/Documents')..createSync();
    final ignored = Directory('${tmpDir.path}/Documents/node_modules')
      ..createSync();
    File('${docs.path}/quarterly_report.pdf').writeAsStringSync('pdf');
    File('${docs.path}/alpha_notes.md').writeAsStringSync('notes');
    File('${ignored.path}/alpha_ignored.js').writeAsStringSync('ignored');

    final index = OmniShallowFileIndex(maxEntries: 200, maxDepth: 3);
    await index.refresh(rootDir: tmpDir.path);
    final oneChar = index.querySync('a');
    _expect(
      oneChar.any((e) => e.title == 'alpha_notes.md') &&
          !oneChar.any((e) => e.title == 'alpha_ignored.js'),
      '1-char index search hits alpha_notes.md and excludes node_modules',
    );
    final acronym = index.querySync('qr');
    _expect(
      acronym.any((e) => e.title == 'quarterly_report.pdf'),
      'acronym search hits quarterly_report.pdf via initials',
    );

    // 5. URL recognition and web-search fallback.
    _expect(
      normalizeSpotlightUrl('github.com/denialwm/denial') ==
          'https://github.com/denialwm/denial',
      'bare domain normalizes to https URL',
    );
    _expect(
      normalizeSpotlightUrl('localhost:3000/api') == 'http://localhost:3000/api',
      'localhost normalizes to http URL',
    );
    _expect(
      normalizeSpotlightUrl('main.dart') == null &&
          normalizeSpotlightUrl('screenshot.png') == null,
      'source and image filenames are not misclassified as URLs',
    );
    final urlEntry = buildSpotlightUrlEntry('https://example.com', zh: true);
    _expect(
      urlEntry != null && urlEntry.metadata['openUrl'] == 'https://example.com',
      'buildSpotlightUrlEntry creates openUrl action',
    );
    final webEntry = buildSpotlightWebSearchEntry('wayland compositor', zh: true);
    _expect(
      webEntry != null &&
          (webEntry.metadata['openUrl'] as String).contains('wayland+compositor'),
      'buildSpotlightWebSearchEntry builds encoded web search URL',
    );
    _expect(
      buildSpotlightWebSearchEntry('= 2 + 2', zh: true) == null &&
          buildSpotlightWebSearchEntry('github.com', zh: true) == null,
      'web search fallback skips math and URLs',
    );
  } finally {
    if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
  }

  // Regression guard: narrow portrait viewports (< 520dp, e.g. handheld @1.75x)
  // must clamp minWidth/minHeight <= maxSafeWidth/availBodyH before .clamp().
  final viewSrc = File(
    'lib/src/launcher/omni_spotlight_view.dart',
  ).readAsStringSync();
  _expect(
    viewSrc.contains('desired.clamp(math.min(minCfgW, maxSafeW), maxSafeW)') &&
        viewSrc.contains('.clamp(math.min(geo.config.minHeight, availBodyH), availBodyH)'),
    'omni_spotlight_view.dart must guard narrow-viewport minWidth/minHeight bounds before clamp()',
  );

  print('spotlight_geometry_and_index_test: all assertions passed');
}
