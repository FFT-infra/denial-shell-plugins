import 'dart:io';

import 'package:denial_module_engine/kit_module_schema.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('wave1_cross_surface_and_capsule_test failed: $message');
  }
}

void main() {
  // 1. computeCrossSurfaceBarDropSlot (edge gaps + center 40% merge).
  final emptySlot = computeCrossSurfaceBarDropSlot(
    pointerMain: 120,
    itemSpans: const <({String id, double start, double end})>[],
    allowCenterMerge: true,
  );
  _expect(
    emptySlot.insertIndex == 0 && emptySlot.mergeTargetId == null,
    'empty zone resolves insertIndex 0 without merge target',
  );

  const spans = <({String id, double start, double end})>[
    (id: 'workspaces', start: 100, end: 200),
    (id: 'clock', start: 220, end: 320),
    (id: 'vitals', start: 340, end: 440),
  ];

  final leftEdge = computeCrossSurfaceBarDropSlot(
    pointerMain: 112, // < 100 + 30 = 130 (outer left 30%)
    itemSpans: spans,
    allowCenterMerge: true,
  );
  _expect(
    leftEdge.mergeTargetId == null && leftEdge.insertIndex == 0,
    'left outer 30% resolves leading edge insertIndex 0',
  );

  final centerHit = computeCrossSurfaceBarDropSlot(
    pointerMain: 270, // within [250..290] center 40% of clock
    itemSpans: spans,
    allowCenterMerge: true,
  );
  _expect(
    centerHit.mergeTargetId == 'clock',
    'center 40% hits mergeTargetId when allowCenterMerge is true',
  );

  final centerNoMerge = computeCrossSurfaceBarDropSlot(
    pointerMain: 270,
    itemSpans: spans,
    allowCenterMerge: false,
  );
  _expect(
    centerNoMerge.mergeTargetId == null && centerNoMerge.insertIndex == 1,
    'allowCenterMerge false never triggers center merge',
  );

  final trailingEdge = computeCrossSurfaceBarDropSlot(
    pointerMain: 425, // > 440 - 30 = 410
    itemSpans: spans,
    allowCenterMerge: true,
  );
  _expect(
    trailingEdge.mergeTargetId == null && trailingEdge.insertIndex == 3,
    'trailing outer 30% resolves end insertIndex 3',
  );

  // 2. ShellCrossSurfaceDragBus priority, remove zone guard, commit & cancel.
  final bus = ShellCrossSurfaceDragBus();
  final dropLog = <String>[];
  var notifyCount = 0;
  bus.addListener(() => notifyCount++);

  bus.registerTarget(
    'low',
    ShellCrossSurfaceDropTarget(
      surfaceId: 'dock',
      zone: 'dock',
      priority: 5,
      accepts: (p) => p.kind == ShellDragPayloadKind.barPart,
      hitTest: (_, _) => const ShellDropHover(
        targetSurfaceId: 'dock',
        targetZone: 'dock',
      ),
      onDrop: (p, h) => dropLog.add('low:${p.id}->${h.targetSurfaceId}'),
    ),
  );
  bus.registerTarget(
    'high',
    ShellCrossSurfaceDropTarget(
      surfaceId: 'primary',
      zone: 'end',
      priority: 10,
      accepts: (p) => p.kind == ShellDragPayloadKind.barPart,
      hitTest: (pt, _) => pt.dx < 500
          ? const ShellDropHover(
              targetSurfaceId: 'primary',
              targetZone: 'end',
              insertIndex: 1,
            )
          : null,
      onDrop: (p, h) => dropLog.add('high:${p.id}@${h.insertIndex}'),
    ),
  );

  const payload = ShellDragPayload(
    kind: ShellDragPayloadKind.barPart,
    id: 'vitals',
    sourceSurfaceId: 'primary',
    sourceZone: 'start',
    sourceIndex: 0,
    label: 'Vitals',
  );

  bus.beginDrag(payload, const ShellDragPoint(200, 12));
  _expect(
    bus.isDragging && bus.hover?.targetSurfaceId == 'primary',
    'higher priority target wins when both match',
  );

  bus.updatePointer(const ShellDragPoint(620, 800));
  _expect(
    bus.hover?.targetSurfaceId == 'dock',
    'pointer move switches hover to matching lower priority target',
  );

  _expect(bus.endDrag(commit: true), 'endDrag commits active drop target');
  _expect(
    dropLog.single == 'low:vitals->dock' && !bus.isDragging,
    'onDrop invoked once and bus resets cleanly',
  );

  // Remove zone suppresses commit on endDrag.
  bus.beginDrag(payload, const ShellDragPoint(200, 12));
  bus.markRemoveZone(sourceSurfaceId: 'primary', sourceZone: 'start');
  _expect(
    bus.hover?.isRemoveZone == true,
    'markRemoveZone sets isRemoveZone flag',
  );
  _expect(
    !bus.endDrag(commit: true) && dropLog.length == 1,
    'endDrag returns false and skips onDrop when isRemoveZone is true',
  );

  bus.unregisterTarget('low');
  bus.unregisterTarget('high');
  _expect(notifyCount >= 4, 'bus emitted change notifications across lifecycle');

  // 3. BarCapsuleGroup ops: groupBarZoneRuns, merge, append, remove, ungroup.
  _expect(
    isBarPartGroupable('vitals') &&
        !isBarPartGroupable('spacer') &&
        !isBarPartGroupable('spacer.fixed') &&
        !isBarPartGroupable('separator') &&
        !isBarPartGroupable('gap') &&
        !isBarPartGroupable('island'),
    'isBarPartGroupable excludes layout and island structural parts',
  );

  const g1 = BarCapsuleGroupSpec(
    id: 'sys_pill',
    members: <String>['audio', 'network', 'battery'],
    accordion: true,
    accordionDirection: 'start',
    accordionDelayMs: 180,
    accordionDurationMs: 220,
  );
  final runs = groupBarZoneRuns(
    const <String>['clock', 'audio', 'network', 'separator', 'battery'],
    const <BarCapsuleGroupSpec>[g1],
  );
  _expect(
    runs.length == 4 &&
        runs[0].partId == 'clock' &&
        runs[1].isGroup &&
        runs[1].members.length == 2 &&
        runs[2].partId == 'separator' &&
        !runs[3].isGroup &&
        runs[3].partId == 'battery',
    'groupBarZoneRuns collapses contiguous members and leaves split singletons ungrouped',
  );

  // Merge part from start zone into end zone clock creates contiguous group.
  final merged1 = mergeBarPartsIntoCapsuleGroup(
    start: const <String>['system', 'vitals'],
    center: const <String>['island'],
    end: const <String>['clock', 'status'],
    capsuleGroups: const <BarCapsuleGroupSpec>[],
    sourceId: 'vitals',
    targetId: 'clock',
    sourceZoneIndex: 0,
    sourcePartIndex: 1,
  );
  _expect(
    merged1.start.length == 1 &&
        merged1.end.join(',') == 'clock,vitals,status' &&
        merged1.capsuleGroups.length == 1 &&
        merged1.group?.members.join(',') == 'clock,vitals',
    'mergeBarPartsIntoCapsuleGroup creates contiguous group across zones',
  );

  // Merge third part onto first group's second member appends to same group.
  final merged2 = mergeBarPartsIntoCapsuleGroup(
    start: merged1.start,
    center: merged1.center,
    end: merged1.end,
    capsuleGroups: merged1.capsuleGroups,
    sourceId: 'caffeine',
    targetId: 'vitals',
  );
  _expect(
    merged2.capsuleGroups.length == 1 &&
        merged2.capsuleGroups.first.members.join(',') == 'clock,vitals,caffeine' &&
        merged2.end.join(',') == 'clock,vitals,caffeine,status',
    'merging onto existing capsule member appends without fragmenting group',
  );

  // Reject merging spacer.fixed into capsule group.
  final rejected = mergeBarPartsIntoCapsuleGroup(
    start: merged2.start,
    center: merged2.center,
    end: merged2.end,
    capsuleGroups: merged2.capsuleGroups,
    sourceId: 'spacer.fixed',
    targetId: 'clock',
  );
  _expect(rejected.group == null, 'spacer.fixed cannot merge into capsule');

  // Remove 1 member from 3-member group -> 2-member group survives.
  final afterRem1 = removeBarPartFromCapsuleGroups(
    merged2.capsuleGroups,
    'vitals',
  );
  _expect(
    afterRem1.length == 1 &&
        afterRem1.first.members.join(',') == 'clock,caffeine',
    '3-member group shrinks to 2 members cleanly',
  );

  // Remove another -> falls below 2 and dissolves automatically.
  final afterRem2 = removeBarPartFromCapsuleGroups(afterRem1, 'caffeine');
  _expect(afterRem2.isEmpty, 'group dissolves when fewer than 2 members remain');

  _expect(
    ungroupBarCapsuleGroup(merged2.capsuleGroups, merged1.group!.id).isEmpty,
    'ungroupBarCapsuleGroup removes group by id',
  );

  // 4. Standalone Island corner HUD pivots and normalized placement snap.
  final tl = resolveCornerHudPivot(0.05, 0.05);
  final tr = resolveCornerHudPivot(0.95, 0.05);
  final bl = resolveCornerHudPivot(0.05, 0.95);
  final br = resolveCornerHudPivot(0.95, 0.95);
  _expect(
    tl.pivotX == 0.0 &&
        tl.pivotY == 0.0 &&
        tr.pivotX == 1.0 &&
        tr.pivotY == 0.0 &&
        bl.pivotX == 0.0 &&
        bl.pivotY == 1.0 &&
        br.pivotX == 1.0 &&
        br.pivotY == 1.0,
    'resolveCornerHudPivot maps all 4 quadrants accurately',
  );

  final sNotch = snapIslandPlacementFromNorm(0.50, 0.04);
  final sTop = snapIslandPlacementFromNorm(0.50, 0.18);
  final sBottom = snapIslandPlacementFromNorm(0.50, 0.92);
  final sCorner = snapIslandPlacementFromNorm(0.96, 0.05);
  final sInvalid = snapIslandPlacementFromNorm(double.nan, double.infinity);
  _expect(
    sNotch.mode == 'edgeNotch' &&
        sTop.mode == 'topFloating' &&
        sBottom.mode == 'bottomFloating' &&
        sCorner.mode == 'cornerHud' &&
        sCorner.xNorm == 0.98 &&
        sCorner.yNorm == 0.03 &&
        sInvalid.mode == 'edgeNotch',
    'snapIslandPlacementFromNorm snaps edgeNotch/topFloating/bottomFloating/cornerHud cleanly',
  );

  // 5. Global macOS drag payloads, spring-load progress, and release outcomes.
  final filePayload = ShellDragPayload(
    kind: ShellDragPayloadKind.file,
    id: '/tmp/photo.png',
    sourceSurfaceId: 'screenshotCard',
    label: 'photo.png',
    extra: const <String, Object?>{
      'paths': <String>['/tmp/photo.png', '/tmp/doc.pdf'],
      'thumbnailPath': '/tmp/photo.png',
    },
  );
  _expect(
    filePayload.itemCount == 2 &&
        filePayload.filePaths.length == 2 &&
        filePayload.thumbnailPath == '/tmp/photo.png',
    'file payload reports multi-item count, paths, and thumbnail',
  );

  final winPayload = ShellDragPayload(
    kind: ShellDragPayloadKind.window,
    id: 'group:firefox',
    sourceSurfaceId: 'stageManager',
    label: 'Firefox',
    extra: const <String, Object?>{
      'windowIds': <int>[101, 102],
      'appId': 'org.mozilla.firefox',
    },
  );
  _expect(
    winPayload.itemCount == 2 &&
        winPayload.windowIds.length == 2 &&
        winPayload.appId == 'org.mozilla.firefox',
    'window payload reports windowIds, itemCount, and appId',
  );

  final gBus = ShellCrossSurfaceDragBus();
  gBus.beginDrag(filePayload, const ShellDragPoint(100, 200));
  _expect(
    gBus.origin == const ShellDragPoint(100, 200),
    'bus records origin on beginDrag',
  );
  gBus.setSpringLoadProgress('ws:2', 0.65);
  _expect(
    gBus.springLoadTargetKey == 'ws:2' &&
        (gBus.springLoadProgress - 0.65).abs() < 1e-6,
    'setSpringLoadProgress tracks hovered spring-load target',
  );
  gBus.updatePointer(const ShellDragPoint(180, 260));
  gBus.cancelDrag();
  _expect(
    gBus.lastEnded?.outcome == ShellDragEndOutcome.snapBack &&
        gBus.lastEnded?.from == const ShellDragPoint(180, 260) &&
        gBus.lastEnded?.origin == const ShellDragPoint(100, 200) &&
        gBus.springLoadProgress == 0.0,
    'cancelled drag produces snapBack snapshot from pointer to origin',
  );

  gBus.beginDrag(filePayload, const ShellDragPoint(10, 10));
  gBus.markRemoveZone(sourceSurfaceId: 'bar.primary');
  gBus.endDrag(commit: true);
  _expect(
    gBus.lastEnded?.outcome == ShellDragEndOutcome.evaporate,
    'remove-zone drag release produces evaporate outcome',
  );

  gBus.beginDrag(winPayload, const ShellDragPoint(50, 50));
  gBus.endDrag(commit: false, outcomeOverride: ShellDragEndOutcome.dropped);
  _expect(
    gBus.lastEnded?.outcome == ShellDragEndOutcome.dropped,
    'outcomeOverride cleanly marks external bridge drops without snapBack',
  );

  // Unified session geometry: explicit origin, sourceBounds yield latching,
  // clipboardEntryId, widgetGridSpan, and live copyModifierActive tracking.
  const clipPayload = ShellDragPayload(
    kind: ShellDragPayloadKind.text,
    id: 'clipboard:42',
    sourceSurfaceId: 'clipboard.popover',
    label: 'hello',
    extra: <String, Object?>{
      'clipboardEntryId': 42,
      'widgetCols': 2,
      'widgetRows': 1,
    },
  );
  _expect(clipPayload.clipboardEntryId == 42, 'exposes clipboardEntryId');
  _expect(
    clipPayload.widgetGridSpan?.cols == 2 &&
        clipPayload.widgetGridSpan?.rows == 1,
    'exposes widgetGridSpan',
  );
  const bounds = ShellDragRect(left: 100, top: 40, width: 240, height: 300);
  gBus.beginDrag(
    clipPayload,
    const ShellDragPoint(130, 80),
    origin: const ShellDragPoint(120, 74),
    sourceBounds: bounds,
    yieldMargin: 12.0,
    copyModifierActive: false,
  );
  _expect(
    gBus.origin == const ShellDragPoint(120, 74),
    'beginDrag preserves explicit press origin separate from pointer',
  );
  _expect(
    !gBus.isSourceYielded('clipboard.popover'),
    'source does not yield while pointer stays inside sourceBounds + margin',
  );
  gBus.updatePointer(const ShellDragPoint(348, 120));
  _expect(
    !gBus.isSourceYielded('clipboard.popover'),
    'source stays visible inside yieldMargin hysteresis band',
  );
  gBus.updatePointer(const ShellDragPoint(360, 120));
  _expect(
    gBus.isSourceYielded('clipboard.popover') &&
        !gBus.isSourceYielded('dock.stack'),
    'source yields once pointer leaves sourceBounds + yieldMargin',
  );
  gBus.updatePointer(const ShellDragPoint(180, 120));
  _expect(
    gBus.isSourceYielded('clipboard.popover'),
    'source yield latches for remainder of drag session to avoid flicker',
  );
  gBus.setCopyModifierActive(true);
  _expect(gBus.isCopyModifierActive, 'tracks live copyModifierActive');
  gBus.cancelDrag();
  _expect(
    !gBus.isSourceYielded('clipboard.popover') &&
        !gBus.isCopyModifierActive &&
        gBus.lastEnded?.origin == const ShellDragPoint(120, 74),
    'endDrag resets source yield and copy modifier while snapping back to press origin',
  );

  stdout.writeln('All Wave 1.2 cross-surface and capsule tests passed.');
}
