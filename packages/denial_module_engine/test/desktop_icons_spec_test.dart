import 'package:denial_module_engine/desktop_icons_spec.dart';
import 'package:denial_module_engine/shell_surface_manifest.dart';

void _expect(bool ok, String what) {
  if (!ok) throw StateError('desktop_icons_spec_test failed: $what');
}

void main() {
  // 1. All 5 built-in presets resolve to distinct, spec-accurate policies.
  final mac = desktopIconsPolicyForPreset('mac');
  final taskbar = desktopIconsPolicyForPreset('taskbar');
  final material = desktopIconsPolicyForPreset('material');
  final capsule = desktopIconsPolicyForPreset('capsule');
  final omarchy = desktopIconsPolicyForPreset('omarchy');

  _expect(
    mac.defaultEnabled &&
        mac.defaultFlow == DesktopIconsFlow.topRightVertical &&
        mac.visualStyle == DesktopIconsVisualStyle.macSplit &&
        mac.defaultShowVolumes &&
        !mac.defaultShowTrash &&
        !mac.defaultSnapToGrid &&
        mac.macKeybindings,
    'mac policy matches macOS Finder (including freeform placement)',
  );
  _expect(
    taskbar.defaultEnabled &&
        taskbar.defaultFlow == DesktopIconsFlow.topLeftVertical &&
        taskbar.visualStyle == DesktopIconsVisualStyle.fluentBox &&
        taskbar.defaultShowHome &&
        taskbar.defaultShowTrash &&
        taskbar.defaultSnapToGrid &&
        !taskbar.macKeybindings,
    'taskbar policy matches Windows 11 Explorer',
  );
  _expect(
    material.defaultEnabled &&
        material.visualStyle == DesktopIconsVisualStyle.materialTonal,
    'material policy uses M3 tonal style',
  );
  _expect(
    capsule.defaultEnabled &&
        capsule.visualStyle == DesktopIconsVisualStyle.capsulePill,
    'capsule policy uses frosted pill style',
  );
  _expect(
    !omarchy.defaultEnabled &&
        omarchy.visualStyle == DesktopIconsVisualStyle.omarchyMono,
    'omarchy defaults off and uses monochrome style when enabled',
  );

  // 2. Display-size guard prevents wiping layouts during 0x0 monitor reconfig.
  _expect(!DesktopIconsGridEngine.isValidDisplaySize(0, 0), 'rejects 0x0');
  _expect(!DesktopIconsGridEngine.isValidDisplaySize(120, 120), 'rejects tiny');
  _expect(
    DesktopIconsGridEngine.isValidDisplaySize(1920, 1080),
    'accepts 1920x1080',
  );
  _expect(
    DesktopIconsGridEngine.layoutKeyForOutput('DP-1', 2560, 1440) ==
        'DP-1@2560x1440',
    'formats per-output per-resolution key',
  );

  // 3. macOS topRightVertical places col 0 at right edge, expanding leftward.
  const workArea = DesktopGridRect(0, 32, 1920, 960);
  final macMetrics = DesktopIconsGridEngine.computeMetrics(
    workArea: workArea,
    flow: DesktopIconsFlow.topRightVertical,
    sizePreset: DesktopIconsSizePreset.large,
    gapX: 10,
    gapY: 12,
    edgePadding: 18,
  );
  final r0 = macMetrics.rectForCell(const DesktopGridCoord(0, 0));
  final r1 = macMetrics.rectForCell(const DesktopGridCoord(1, 0));
  _expect(
    r0.right == workArea.right - 18 && r1.left < r0.left,
    'topRightVertical anchors col 0 at right edge and expands left',
  );

  // 4. Desktop widget avoidance skips blocked cells deterministically.
  final widgetAvoid = DesktopGridRect(r0.left, r0.top, 200, 160);
  final placed = DesktopIconsGridEngine.layout(
    orderedIds: const <String>['file:a.txt', 'file:b.txt'],
    metrics: macMetrics,
    autoArrange: true,
    avoidRects: <DesktopGridRect>[widgetAvoid],
  );
  for (final rect in placed.rects.values) {
    _expect(
      !rect.overlaps(widgetAvoid),
      'placed desktop icons never overlap desktop widgets',
    );
  }

  // 5. Saved coordinates are preserved & collisions resolve without stacking.
  final customPlaced = DesktopIconsGridEngine.layout(
    orderedIds: const <String>['file:a', 'file:b'],
    metrics: macMetrics,
    savedCoords: const <String, DesktopGridCoord>{
      'file:a': DesktopGridCoord(2, 3),
      'file:b': DesktopGridCoord(2, 3), // deliberate collision
    },
    autoArrange: false,
  );
  _expect(
    customPlaced.coords['file:a'] == const DesktopGridCoord(2, 3) &&
        customPlaced.coords['file:b'] != customPlaced.coords['file:a'],
    'resolves colliding saved coords without invisible stacking',
  );

  // 6. Marquee selection and spatial arrow navigation.
  final leftMetrics = DesktopIconsGridEngine.computeMetrics(
    workArea: workArea,
    flow: DesktopIconsFlow.topLeftVertical,
    sizePreset: DesktopIconsSizePreset.medium,
  );
  final grid = DesktopIconsGridEngine.layout(
    orderedIds: const <String>['i0', 'i1', 'i2'],
    metrics: leftMetrics,
    autoArrange: true,
  );
  final hits = DesktopIconsGridEngine.idsIntersectingMarquee(
    grid.rects,
    DesktopGridRect(
      grid.rects['i0']!.left,
      grid.rects['i0']!.top,
      10,
      grid.rects['i1']!.bottom - grid.rects['i0']!.top,
    ),
  );
  _expect(
    hits.contains('i0') && hits.contains('i1') && !hits.contains('i2'),
    'marquee intersects exact overlapping icon subset',
  );
  _expect(
    DesktopIconsGridEngine.nextIdForArrow(
          currentId: 'i0',
          rects: grid.rects,
          dx: 0,
          dy: 1,
        ) ==
        'i1',
    'Down arrow selects tile directly below',
  );

  // 7. macOS-style freeform pixel placement (`snapToGrid == false`) allows
  //    placing icons anywhere inside workArea with safe clamping, avoids
  //    spawning new items on top of them, and snaps smoothly when toggling on.
  final freeLayout = DesktopIconsGridEngine.layout(
    orderedIds: const <String>['file:free', 'file:clamped', 'file:new'],
    metrics: macMetrics,
    savedFreePositions: const <String, DesktopFreePos>{
      'file:free': DesktopFreePos(317.5, 429.0),
      'file:clamped': DesktopFreePos(-500.0, 99999.0),
    },
    autoArrange: false,
    snapToGrid: false,
  );
  final freeRect = freeLayout.rects['file:free']!;
  _expect(
    (freeRect.left - (workArea.left + 317.5)).abs() < 0.01 &&
        (freeRect.top - (workArea.top + 429.0)).abs() < 0.01,
    'freeform mode honors exact workArea-relative pixel coordinates',
  );
  final clampedRect = freeLayout.rects['file:clamped']!;
  _expect(
    clampedRect.left >= workArea.left &&
        clampedRect.right <= workArea.right &&
        clampedRect.top >= workArea.top &&
        clampedRect.bottom <= workArea.bottom,
    'freeform clamping keeps out-of-range icons inside safe workArea',
  );
  _expect(
    !freeLayout.rects['file:new']!.overlaps(freeRect),
    'unplaced items never spawn on top of explicitly placed freeform icons',
  );

  // Toggling Snap to Grid ON snaps freeform icons to their nearest free cell.
  final snappedFromFree = DesktopIconsGridEngine.layout(
    orderedIds: const <String>['file:free'],
    metrics: macMetrics,
    savedFreePositions: const <String, DesktopFreePos>{
      'file:free': DesktopFreePos(317.5, 429.0),
    },
    autoArrange: false,
    snapToGrid: true,
  );
  final snappedCoord = snappedFromFree.coords['file:free']!;
  _expect(
    snappedFromFree.rects['file:free'] == macMetrics.rectForCell(snappedCoord),
    'enabling snapToGrid aligns previously freeform icons onto grid slots',
  );

  // 8. Finder View Options: independent font size, right-side labels, and item info.
  final bottomDims = DesktopIconDimensions.fromPreset(
    DesktopIconsSizePreset.large,
  );
  final infoDims = DesktopIconDimensions.fromPreset(
    DesktopIconsSizePreset.large,
    customFontSize: 15.0,
    showItemInfo: true,
  );
  _expect(
    infoDims.fontSize == 15.0 && infoDims.cellHeight > bottomDims.cellHeight,
    'custom font size and item info expand cell height cleanly',
  );
  final rightDims = DesktopIconDimensions.fromPreset(
    DesktopIconsSizePreset.medium,
    labelPosition: DesktopLabelPosition.right,
  );
  _expect(
    rightDims.cellWidth > bottomDims.cellWidth &&
        rightDims.cellHeight < bottomDims.cellHeight,
    'right label position widens cell horizontally and compacts height',
  );

  // 9. Spring-loaded folder timing schedule: calm grace window + smooth ramp.
  _expect(
    DesktopSpringLoadSchedule.clampDelayMs(100) ==
            DesktopSpringLoadSchedule.minDelayMs &&
        DesktopSpringLoadSchedule.clampDelayMs(5000) ==
            DesktopSpringLoadSchedule.maxDelayMs,
    'clamps spring-load delay into 500..2000ms range',
  );
  final grace = DesktopSpringLoadSchedule.graceDelayMs(1000);
  _expect(
    grace == 350 &&
        DesktopSpringLoadSchedule.ringProgress(
              elapsedMs: 0,
              totalDelayMs: 1000,
            ) ==
            0.0 &&
        DesktopSpringLoadSchedule.ringProgress(
              elapsedMs: grace,
              totalDelayMs: 1000,
            ) ==
            0.0,
    'suppresses countdown ring during initial calm grace period',
  );
  final pMid = DesktopSpringLoadSchedule.ringProgress(
    elapsedMs: 675,
    totalDelayMs: 1000,
  );
  final pLate = DesktopSpringLoadSchedule.ringProgress(
    elapsedMs: 900,
    totalDelayMs: 1000,
  );
  final pEnd = DesktopSpringLoadSchedule.ringProgress(
    elapsedMs: 1000,
    totalDelayMs: 1000,
  );
  _expect(
    pMid > 0.0 && pMid < pLate && pLate < 1.0 && pEnd == 1.0,
    'ramps spring-load ring monotonically from grace end to 1.0',
  );

  // 10. Plugin-owned DesktopIconsPresetPolicy + ShellManifestCapabilities JSON round-trip.
  const customPolicy = DesktopIconsPresetPolicy(
    presetId: 'custom_pack',
    defaultEnabled: false,
    defaultFlow: DesktopIconsFlow.topLeftVertical,
    defaultSize: DesktopIconsSizePreset.small,
    visualStyle: DesktopIconsVisualStyle.omarchyMono,
    defaultShowHome: false,
    defaultShowTrash: false,
    defaultShowVolumes: false,
    defaultUseStacks: false,
    defaultAutoArrange: true,
    defaultSnapToGrid: true,
    macKeybindings: false,
    gridGapX: 6,
    gridGapY: 8,
    edgePadding: 10,
  );
  const manifest = ShellManifest(
    id: 'custom_pack',
    capabilities: ShellManifestCapabilities.nonMacDefaults,
    desktopIconsPolicy: customPolicy,
  );
  final roundTripped = ShellManifest.fromJson(manifest.toJson());
  _expect(
    roundTripped != null &&
        !roundTripped.capabilities.desktopWidgets &&
        !roundTripped.capabilities.desktopRevealOnClick &&
        !roundTripped.capabilities.stageManager &&
        !roundTripped.capabilities.launchpad &&
        !roundTripped.capabilities.hotCorners &&
        roundTripped.desktopIconsPolicy?.presetId == 'custom_pack' &&
        roundTripped.desktopIconsPolicy?.defaultEnabled == false &&
        roundTripped.desktopIconsPolicy?.visualStyle ==
            DesktopIconsVisualStyle.omarchyMono &&
        roundTripped.desktopIconsPolicy?.gridGapX == 6,
    'ShellManifest capabilities and plugin-owned desktopIconsPolicy round-trip losslessly',
  );
}
