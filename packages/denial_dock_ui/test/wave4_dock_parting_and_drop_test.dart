import 'package:denial_dock_ui/src/dock_drop_logic.dart';
import 'package:denial_dock_ui/src/dock_mime_drop.dart';
import 'package:denial_dock_ui/src/dock_sections.dart';
import 'package:denial_dock_ui/src/dock_settings.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('FAIL: $message');
  }
}

void _expectClose(double actual, double expected, String label) {
  if ((actual - expected).abs() > 1e-6) {
    throw StateError('FAIL ($label): expected $expected, got $actual');
  }
}

void _expectListEquals<T>(List<T> actual, List<T> expected, String label) {
  if (actual.length != expected.length) {
    throw StateError('FAIL ($label): expected $expected, got $actual');
  }
  for (var i = 0; i < actual.length; i++) {
    if (actual[i] != expected[i]) {
      throw StateError(
        'FAIL ($label[$i]): expected ${expected[i]}, got ${actual[i]}',
      );
    }
  }
}

Future<void> main() async {
  // 1. .desktop MimeType= compatibility filtering (hover offer + drop targets).
  final subclasses = DockMimeDrop.parseSubclasses(const <String>[
    'application/json text/plain',
    'text/markdown text/plain',
    'application/x-yaml text/plain',
  ]);

  const imageViewer = DesktopDropEntry(
    exec: 'imv %F',
    mimeTypes: <String>['image/png', 'image/jpeg', 'image/webp'],
  );
  const textEditor = DesktopDropEntry(
    exec: 'kate %U',
    mimeTypes: <String>['text/plain'],
  );
  const browser = DesktopDropEntry(
    exec: 'firefox %U',
    mimeTypes: <String>[
      'text/html',
      'x-scheme-handler/http',
      'x-scheme-handler/https',
    ],
  );
  const fileManager = DesktopDropEntry(
    exec: 'nautilus %U',
    mimeTypes: <String>['inode/directory'],
  );
  const universalApp = DesktopDropEntry(
    exec: 'opener %F',
    mimeTypes: <String>['application/octet-stream'],
  );
  const genericTool = DesktopDropEntry(exec: 'term %F', mimeTypes: <String>[]);

  _expect(
    DockMimeDrop.acceptsOfferedMimes(
      imageViewer,
      const <String>['text/uri-list', 'text/plain', 'image/png'],
      subclasses: subclasses,
    ),
    'imageViewer should accept image/png while ignoring transport text/plain',
  );
  _expect(
    !DockMimeDrop.acceptsOfferedMimes(
      imageViewer,
      const <String>['text/uri-list', 'application/pdf'],
      subclasses: subclasses,
    ),
    'imageViewer must reject concrete application/pdf offer',
  );
  _expect(
    DockMimeDrop.acceptsOfferedMimes(
      imageViewer,
      const <String>['text/uri-list', 'x-special/gnome-copied-files'],
      subclasses: subclasses,
    ),
    'transport-only Wayland offer defers decision to drop-time path check',
  );
  _expect(
    DockMimeDrop.acceptsOfferedMimes(
      textEditor,
      const <String>['text/uri-list', 'application/json;charset=utf-8'],
      subclasses: subclasses,
    ),
    'textEditor should accept inherited MIME with charset parameter',
  );
  _expect(
    DockMimeDrop.acceptsOfferedMimes(
      fileManager,
      const <String>['text/uri-list', 'application/pdf'],
      subclasses: subclasses,
    ),
    'fileManager (inode/directory) accepts arbitrary dropped offers',
  );
  _expect(
    DockMimeDrop.acceptsOfferedMimes(
      universalApp,
      const <String>['video/mp4'],
      subclasses: subclasses,
    ),
    'universal application/octet-stream handler accepts all offers',
  );
  _expect(
    DockMimeDrop.acceptsOfferedMimes(
      genericTool,
      const <String>['application/pdf'],
      subclasses: subclasses,
    ),
    'app without MimeType= stays generic and accepts drops',
  );

  // Strict macOS hover feedback filtering (acceptsHoverOffer):
  // - Apps with no MimeType= stay silent on hover
  // - URL-scheme-only apps stay silent on transport-only Wayland offers
  // - Concrete incompatible MIME types stay silent; compatible ones highlight
  const schemeOnlyApp = DesktopDropEntry(
    exec: 'clash-verge %u',
    mimeTypes: <String>['x-scheme-handler/clash', 'x-scheme-handler/mihomo'],
  );
  _expect(
    !DockMimeDrop.hasFileMimeTypes(const <String>[]) &&
        !DockMimeDrop.hasFileMimeTypes(schemeOnlyApp.mimeTypes) &&
        DockMimeDrop.hasFileMimeTypes(imageViewer.mimeTypes) &&
        DockMimeDrop.hasFileMimeTypes(browser.mimeTypes),
    'hasFileMimeTypes distinguishes file handlers from empty and scheme-only apps',
  );
  _expect(
    !DockMimeDrop.acceptsHoverOffer(
      genericTool,
      const <String>['text/uri-list', 'audio/mpeg'],
      subclasses: subclasses,
    ),
    'app without MimeType= stays calm and unhighlighted on hover',
  );
  _expect(
    !DockMimeDrop.acceptsHoverOffer(
      schemeOnlyApp,
      const <String>['text/uri-list'],
      subclasses: subclasses,
    ),
    'scheme-only app stays calm on transport-only Wayland file drag hover',
  );
  _expect(
    !DockMimeDrop.acceptsHoverOffer(
      imageViewer,
      const <String>['text/uri-list', 'audio/mpeg'],
      subclasses: subclasses,
    ),
    'imageViewer stays calm when hovering an audio/mpeg drag',
  );
  _expect(
    DockMimeDrop.acceptsHoverOffer(
      imageViewer,
      const <String>['text/uri-list', 'image/png'],
      subclasses: subclasses,
    ) &&
        DockMimeDrop.acceptsHoverOffer(
          imageViewer,
          const <String>['text/uri-list'],
          subclasses: subclasses,
        ),
    'file-capable imageViewer highlights for matching concrete MIME or transport-only file offer',
  );

  // Immediate hover visual filtering for Wayland transport-only offers:
  // sweeping a file over narrow apps stays calm immediately; concrete MIME
  // offers and file managers/universal handlers highlight immediately.
  _expect(
    !DockMimeDrop.hasConcreteMimeOffer(const <String>['text/uri-list', 'text/plain']) &&
        DockMimeDrop.hasConcreteMimeOffer(const <String>['text/uri-list', 'audio/mpeg']),
    'hasConcreteMimeOffer distinguishes transport-only vs concrete MIME offers',
  );
  _expect(
    !DockMimeDrop.acceptsImmediateHoverVisual(
          imageViewer,
          const <String>['text/uri-list'],
          subclasses: subclasses,
        ) &&
        DockMimeDrop.acceptsImmediateHoverVisual(
          imageViewer,
          const <String>['text/uri-list', 'image/png'],
          subclasses: subclasses,
        ) &&
        DockMimeDrop.acceptsImmediateHoverVisual(
          fileManager,
          const <String>['text/uri-list'],
          subclasses: subclasses,
        ),
    'immediate hover visual stays calm on transport-only offers for narrow apps',
  );

  // Hysteresis-safe parted insertion index: stays rock-steady inside the open
  // gap even when pointerMain crosses the un-parted restCenter, and glides
  // cleanly once pointerMain crosses the shifted visual centre.
  const restC = <double>[800.0, 860.0];
  const partedVisualC = <double>[770.0, 890.0]; // slot 1 open by 60px
  _expect(
    DockAccessoryPartingMath.computePartedInsertIndex(
          restCenters: restC,
          visualCenters: partedVisualC,
          pointerMain: 792.0, // inside open gap, < restC[0] but > partedVisualC[0]
          currentSlot: 1,
          openness: 1.0,
        ) ==
        1,
    'open gap stays steady without oscillating when pointer is inside shifted gap',
  );
  _expect(
    DockAccessoryPartingMath.computePartedInsertIndex(
          restCenters: restC,
          visualCenters: partedVisualC,
          pointerMain: 760.0, // crossed left of partedVisualC[0]
          currentSlot: 1,
          openness: 1.0,
        ) ==
        0 &&
        DockAccessoryPartingMath.computePartedInsertIndex(
              restCenters: restC,
              visualCenters: partedVisualC,
              pointerMain: 900.0, // crossed right of partedVisualC[1]
              currentSlot: 1,
              openness: 1.0,
            ) ==
            2,
    'open gap glides left/right once pointer crosses shifted visual icon centre',
  );

  final filteredImages = DockMimeDrop.filterAcceptedTargets(
    imageViewer,
    const <String>[
      '/home/user/photo.png',
      '/home/user/report.pdf',
      'https://example.com/page',
      '/home/user/cover.webp',
    ],
    subclasses: subclasses,
  );
  _expectListEquals(
    filteredImages,
    const <String>['/home/user/photo.png', '/home/user/cover.webp'],
    'filterAcceptedTargets for imageViewer',
  );

  final filteredBrowser = DockMimeDrop.filterAcceptedTargets(
    browser,
    const <String>[
      'https://example.com/docs',
      '/home/user/index.html',
      '/home/user/song.mp3',
    ],
    subclasses: subclasses,
  );
  _expectListEquals(
    filteredBrowser,
    const <String>['https://example.com/docs', '/home/user/index.html'],
    'filterAcceptedTargets for browser URLs and html',
  );

  // 2. accessoryOrder mixed folders, files, and shortcuts in DockSections.build.
  const folderDocs = DockFolder(path: '/home/user/Docs', label: 'Docs');
  const folderPics = DockFolder(path: '/home/user/Pics', label: 'Pics');
  const fileTodo = DockFile(path: '/home/user/todo.md', label: 'todo.md');
  const fileNotes = DockFile(path: '/home/user/notes.txt', label: 'notes.txt');
  const shortcutTerm = DockCustomShortcut(
    id: 'term',
    label: 'Terminal',
    command: 'foot',
  );

  final mixedOrder = <String>[
    DockAccessoryKey.fileKey(fileTodo.path),
    DockAccessoryKey.shortcutKey(shortcutTerm.id),
    DockAccessoryKey.folderKey(folderDocs.path),
    DockAccessoryKey.fileKey(fileNotes.path),
    DockAccessoryKey.folderKey(folderPics.path),
  ];

  final mixedSettings = DockSettings(
    folders: const <DockFolder>[folderDocs, folderPics],
    files: const <DockFile>[fileTodo, fileNotes],
    customShortcuts: const <DockCustomShortcut>[shortcutTerm],
    accessoryOrder: mixedOrder,
  );

  List<String> describeSlots(DockSettings s) => <String>[
    for (final slot in DockSections.build(
      entryCount: 1,
      isPinned: (_) => true,
      settings: s,
    ))
      switch (slot.kind) {
        DockSlotKind.app => 'app:${slot.index}',
        DockSlotKind.launcher => 'launcher',
        DockSlotKind.folder => 'folder:${slot.folder!.label}',
        DockSlotKind.file => 'file:${slot.file!.label}',
        DockSlotKind.shortcut => 'shortcut:${slot.shortcut!.id}',
        DockSlotKind.trash => 'trash',
        DockSlotKind.divider => 'divider:${slot.dividerKey}',
        DockSlotKind.spacer => 'spacer:${slot.dividerKey}',
        DockSlotKind.part => 'part:${slot.partId}',
      },
  ];

  _expectListEquals(
    describeSlots(mixedSettings),
    const <String>[
      'launcher',
      'divider:leading',
      'app:0',
      'divider:trailing',
      'file:todo.md',
      'shortcut:term',
      'folder:Docs',
      'file:notes.txt',
      'folder:Pics',
      'trash',
    ],
    'DockSections.build mixed accessoryOrder',
  );

  // Legacy layout fallback when accessoryOrder is empty: folders -> files -> shortcuts.
  final legacySettings = mixedSettings.copyWith(accessoryOrder: const <String>[]);
  _expectListEquals(
    describeSlots(legacySettings),
    const <String>[
      'launcher',
      'divider:leading',
      'app:0',
      'divider:trailing',
      'folder:Docs',
      'folder:Pics',
      'file:todo.md',
      'file:notes.txt',
      'shortcut:term',
      'trash',
    ],
    'DockSections.build legacy fallback order',
  );

  // JSON codec round-trip preserves mixed accessoryOrder.
  final roundTripped = DockSettings.fromJson(<String, Object?>{
    'folders': <Map<String, Object?>>[folderDocs.toJson(), folderPics.toJson()],
    'files': <Map<String, Object?>>[fileTodo.toJson(), fileNotes.toJson()],
    'customShortcuts': <Map<String, Object?>>[shortcutTerm.toJson()],
    'accessoryOrder': mixedOrder,
  });
  _expectListEquals(
    roundTripped.normalizedAccessoryOrder,
    mixedOrder,
    'accessoryOrder JSON round-trip',
  );

  // 3. insertAccessoriesAt (withInsertedAccessoriesAt) multi-file sequential insertion.
  const dirs = <String>{'/home/user/Docs', '/home/user/Projects'};
  const files = <String>{'/home/user/todo.md', '/home/user/a.png', '/home/user/b.txt'};
  final dropPlan = DockPinDropPlanner.planPins(
    paths: const <String>[
      '/home/user/a.png',
      '/home/user/Projects/',
      '/home/user/Docs/',
      '/home/user/b.txt',
      '/home/user/a.png',
    ],
    existingFolders: const <DockFolder>[folderDocs],
    existingFiles: const <DockFile>[fileTodo],
    isDirectory: dirs.contains,
    exists: (p) => dirs.contains(p) || files.contains(p),
    labelFor: (p) => folderLabel(p, home: '/home/user'),
  );
  _expectListEquals(
    dropPlan.orderedKeys,
    const <String>[
      'file:/home/user/a.png',
      'folder:/home/user/Projects',
      'file:/home/user/b.txt',
    ],
    'DockPinDropPlanner interleaved orderedKeys',
  );

  final baseSettings = const DockSettings(
    folders: <DockFolder>[folderDocs],
    files: <DockFile>[fileTodo],
    customShortcuts: <DockCustomShortcut>[shortcutTerm],
    accessoryOrder: <String>[
      'folder:/home/user/Docs',
      'file:/home/user/todo.md',
      'shortcut:term',
    ],
  );

  final insertedMiddle = baseSettings.withInsertedAccessoriesAt(
    foldersToAdd: dropPlan.foldersToAdd,
    filesToAdd: dropPlan.filesToAdd,
    orderedKeys: dropPlan.orderedKeys,
    insertIndex: 1,
  );
  _expectListEquals(
    insertedMiddle.normalizedAccessoryOrder,
    const <String>[
      'folder:/home/user/Docs',
      'file:/home/user/a.png',
      'folder:/home/user/Projects',
      'file:/home/user/b.txt',
      'file:/home/user/todo.md',
      'shortcut:term',
    ],
    'withInsertedAccessoriesAt sequential middle insertion',
  );

  final insertedStart = baseSettings.withInsertedAccessoriesAt(
    foldersToAdd: dropPlan.foldersToAdd,
    filesToAdd: dropPlan.filesToAdd,
    orderedKeys: dropPlan.orderedKeys,
    insertIndex: 0,
  );
  _expectListEquals(
    insertedStart.normalizedAccessoryOrder.take(3).toList(),
    dropPlan.orderedKeys,
    'withInsertedAccessoriesAt leading insertion',
  );

  // 4. reorderAccessory (withReorderedAccessory).
  final movedShortcutFirst = baseSettings.withReorderedAccessory(
    'shortcut:term',
    0,
  );
  _expectListEquals(
    movedShortcutFirst.normalizedAccessoryOrder,
    const <String>[
      'shortcut:term',
      'folder:/home/user/Docs',
      'file:/home/user/todo.md',
    ],
    'withReorderedAccessory shortcut -> 0',
  );

  final movedFolderEnd = movedShortcutFirst.withReorderedAccessory(
    'folder:/home/user/Docs',
    99,
  );
  _expectListEquals(
    movedFolderEnd.normalizedAccessoryOrder,
    const <String>[
      'shortcut:term',
      'file:/home/user/todo.md',
      'folder:/home/user/Docs',
    ],
    'withReorderedAccessory clamps out-of-range target index',
  );

  // 5. DockAccessoryPartingMath parting offsets & slot indices.
  final centers = const <double>[300.0, 360.0, 420.0];
  _expect(
    DockAccessoryPartingMath.computeInsertIndex(
          restCenters: centers,
          pointerMain: 280.0,
        ) ==
        0,
    'pointer left of first restCenter inserts at 0',
  );
  _expect(
    DockAccessoryPartingMath.computeInsertIndex(
          restCenters: centers,
          pointerMain: 340.0,
        ) ==
        1,
    'pointer between 0 and 1 inserts at 1',
  );
  _expect(
    DockAccessoryPartingMath.computeInsertIndex(
          restCenters: centers,
          pointerMain: 450.0,
        ) ==
        3,
    'pointer right of last restCenter appends at 3',
  );

  _expect(
    DockAccessoryPartingMath.computeReorderTargetIndex(
          restCenters: centers,
          pointerMain: 295.0,
          draggedIndex: 2,
        ) ==
        0,
    'dragging item 2 left of item 0 targets 0',
  );
  _expect(
    DockAccessoryPartingMath.computeReorderTargetIndex(
          restCenters: centers,
          pointerMain: 430.0,
          draggedIndex: 0,
        ) ==
        2,
    'dragging item 0 right of item 2 targets 2',
  );

  // Slots: [0:app, 1:divider, 2:acc0, 3:acc1, 4:trash], insert at slot 1 (between acc0 & acc1).
  final floatPart = DockAccessoryPartingMath.computeExternalParting(
    slotCount: 5,
    accessorySlotIndices: const <int>[2, 3],
    virtualBoundarySlotIndex: 4,
    animatedInsertSlot: 1.0,
    openness: 1.0,
    slotStep: 60.0,
    isBarSpread: false,
    extrasLeading: false,
  );
  _expectClose(floatPart.capsuleStartDelta, -30.0, 'float capsuleStartDelta');
  _expectClose(floatPart.extentDelta, 60.0, 'float extentDelta');
  _expectClose(floatPart.offsets[0], -30.0, 'float app offset');
  _expectClose(floatPart.offsets[1], -30.0, 'float divider offset');
  _expectClose(floatPart.offsets[2], -30.0, 'float acc0 offset');
  _expectClose(floatPart.offsets[3], 30.0, 'float acc1 offset');
  _expectClose(floatPart.offsets[4], 30.0, 'float trash offset');

  // Empty accessory zone (k == 0) before trash at index 2: [0:app, 1:divider, 2:trash].
  final emptyFloatPart = DockAccessoryPartingMath.computeExternalParting(
    slotCount: 3,
    accessorySlotIndices: const <int>[],
    virtualBoundarySlotIndex: 2,
    animatedInsertSlot: 0.0,
    openness: 1.0,
    slotStep: 60.0,
    isBarSpread: false,
    extrasLeading: false,
  );
  _expectClose(emptyFloatPart.extentDelta, 60.0, 'k=0 extentDelta');
  _expectClose(emptyFloatPart.offsets[0], -30.0, 'k=0 app offset');
  _expectClose(emptyFloatPart.offsets[1], -30.0, 'k=0 divider offset');
  _expectClose(emptyFloatPart.offsets[2], 30.0, 'k=0 trash offset');

  // Bar spread (trailing): capsule stays fixed, trash stays anchored at 0, preceding items shift left.
  final barPart = DockAccessoryPartingMath.computeExternalParting(
    slotCount: 5,
    accessorySlotIndices: const <int>[2, 3],
    virtualBoundarySlotIndex: 4,
    animatedInsertSlot: 1.0,
    openness: 1.0,
    slotStep: 60.0,
    isBarSpread: true,
    extrasLeading: false,
  );
  _expectClose(barPart.capsuleStartDelta, 0.0, 'bar capsuleStartDelta');
  _expectClose(barPart.extentDelta, 0.0, 'bar extentDelta');
  _expectClose(barPart.offsets[2], -60.0, 'bar acc0 shifts left');
  _expectClose(barPart.offsets[3], 0.0, 'bar acc1 stays right of gap');
  _expectClose(barPart.offsets[4], 0.0, 'bar trash stays anchored');

  // Internal reorder offsets: moving acc0 -> acc2 shifts acc1 and acc2 left by 1 slotStep.
  final reorderOffsets = DockAccessoryPartingMath.computeReorderOffsets(
    slotCount: 5,
    accessorySlotIndices: const <int>[2, 3, 4],
    draggedAccessoryIndex: 0,
    animatedTargetSlot: 2.0,
    openness: 1.0,
    slotStep: 60.0,
  );
  _expectClose(reorderOffsets[0], 0.0, 'reorder leaves app unshifted');
  _expectClose(reorderOffsets[3], -60.0, 'reorder shifts acc1 left by 1 slot');
  _expectClose(reorderOffsets[4], -60.0, 'reorder shifts acc2 left by 1 slot');

  // Smooth drag-out slot collapse for left-zone Apps: pulling slot 2 out of a
  // 5-slot floating Dock shrinks capsule symmetrically by 60px and closes hole.
  final appCollapse = DockAccessoryPartingMath.computeSlotCollapse(
    slotCount: 5,
    collapsedSlotIndex: 2,
    collapse: 1.0,
    slotStep: 60.0,
    isBarSpread: false,
  );
  _expectClose(appCollapse.capsuleStartDelta, 30.0, 'app collapse startDelta');
  _expectClose(appCollapse.extentDelta, -60.0, 'app collapse extentDelta');
  _expectClose(appCollapse.offsets[0], 30.0, 'app collapse slot 0 inward');
  _expectClose(appCollapse.offsets[1], 30.0, 'app collapse slot 1 inward');
  _expectClose(appCollapse.offsets[3], -30.0, 'app collapse slot 3 inward');
  _expectClose(appCollapse.offsets[4], -30.0, 'app collapse slot 4 inward');

  // Smooth drag-out collapse during right-zone reorder (both k=3 and k=1):
  // Slots: [0:app, 1:div, 2:acc0, 3:acc1, 4:acc2, 5:trash]. Drag acc0 -> target 1,
  // then pull outside (collapse = 1.0). Capsule shrinks by 60px, acc1 & acc2
  // sit seamlessly 60px apart between div and trash.
  final accCollapse = DockAccessoryPartingMath.computeReorderAndCollapse(
    slotCount: 6,
    accessorySlotIndices: const <int>[2, 3, 4],
    draggedAccessoryIndex: 0,
    animatedTargetSlot: 1.0,
    openness: 1.0,
    collapse: 1.0,
    slotStep: 60.0,
    isBarSpread: false,
    extrasLeading: false,
  );
  _expectClose(accCollapse.capsuleStartDelta, 30.0, 'acc collapse startDelta');
  _expectClose(accCollapse.extentDelta, -60.0, 'acc collapse extentDelta');
  _expectClose(accCollapse.offsets[1], 30.0, 'acc collapse div inward');
  _expectClose(accCollapse.offsets[3], -30.0, 'acc collapse acc1 fills slot');
  _expectClose(accCollapse.offsets[4], -30.0, 'acc collapse acc2 fills slot');
  _expectClose(accCollapse.offsets[5], -30.0, 'acc collapse trash inward');

  final singleAccCollapse = DockAccessoryPartingMath.computeReorderAndCollapse(
    slotCount: 4,
    accessorySlotIndices: const <int>[2],
    draggedAccessoryIndex: 0,
    animatedTargetSlot: 0.0,
    openness: 1.0,
    collapse: 1.0,
    slotStep: 60.0,
    isBarSpread: false,
    extrasLeading: false,
  );
  _expectClose(singleAccCollapse.extentDelta, -60.0, 'k=1 collapse extentDelta');
  _expectClose(singleAccCollapse.offsets[1], 30.0, 'k=1 collapse prev inward');
  _expectClose(singleAccCollapse.offsets[3], -30.0, 'k=1 collapse trash inward');

  // Left-zone parting gap for Omni Launcher -> Dock app drag:
  final leftPart = DockAccessoryPartingMath.computeLeftZoneParting(
    slotCount: 5,
    pinnedAppSlotIndices: const <int>[1, 2],
    virtualBoundarySlotIndex: 3,
    animatedInsertSlot: 1.0,
    openness: 1.0,
    slotStep: 60.0,
    isBarSpread: false,
  );
  _expectClose(leftPart.extentDelta, 60.0, 'left-zone parting extentDelta');
  _expectClose(leftPart.offsets[1], -30.0, 'left-zone app0 left');
  _expectClose(leftPart.offsets[2], 30.0, 'left-zone app1 right');

  // Empty accessory zone drop bounds: dragging files onto a Dock with zero
  // pinned folders/files must expose a generous parting band across the
  // trailing divider without overlapping the centre of the last App or Trash.
  const emptyDockSlots = <({double start, double end, double half})>[
    (start: 110.0, end: 158.0, half: 24.0), // 0: app (center 134)
    (start: 166.0, end: 174.0, half: 4.0), // 1: trailing divider
    (start: 182.0, end: 230.0, half: 24.0), // 2: trash (center 206)
  ];
  final emptyWithDiv = DockAccessoryPartingMath.computeEmptyAccessoryZoneBounds(
    capsuleStart: 100.0,
    capsuleEnd: 240.0,
    slotBounds: emptyDockSlots,
    virtualBoundarySlotIndex: 2,
    slotStep: 56.0,
    dividerBeforeBoundary: true,
  );
  _expect(
    emptyWithDiv.end - emptyWithDiv.start >= 38.0 &&
        emptyWithDiv.start > 134.0 &&
        emptyWithDiv.end < 206.0,
    'empty right zone with divider gives generous hit band without stealing app/trash centers',
  );
  // No-divider layout (showDividers: false): never cover the last app center.
  const noDivSlots = <({double start, double end, double half})>[
    (start: 110.0, end: 158.0, half: 24.0), // 0: app (center 134)
    (start: 166.0, end: 214.0, half: 24.0), // 1: trash (center 190)
  ];
  final emptyNoDiv = DockAccessoryPartingMath.computeEmptyAccessoryZoneBounds(
    capsuleStart: 100.0,
    capsuleEnd: 224.0,
    slotBounds: noDivSlots,
    virtualBoundarySlotIndex: 1,
    slotStep: 56.0,
    dividerBeforeBoundary: false,
  );
  _expect(
    emptyNoDiv.end - emptyNoDiv.start >= 24.0 &&
        emptyNoDiv.start > 134.0 &&
        emptyNoDiv.end < 190.0,
    'empty right zone without divider keeps app and trash centers unobstructed',
  );
  // No-Trash trailing end (split == n): exposes trailing edge band.
  final emptyNoTrash = DockAccessoryPartingMath.computeEmptyAccessoryZoneBounds(
    capsuleStart: 100.0,
    capsuleEnd: 170.0,
    slotBounds: const <({double start, double end, double half})>[
      (start: 110.0, end: 158.0, half: 24.0),
    ],
    virtualBoundarySlotIndex: 1,
    slotStep: 56.0,
    dividerBeforeBoundary: false,
  );
  _expect(
    emptyNoTrash.end == 170.0 &&
        emptyNoTrash.end - emptyNoTrash.start >= 22.0 &&
        emptyNoTrash.start > 134.0,
    'empty right zone without trash exposes trailing edge band',
  );

  // Copy hygiene check: zero middle dots in Wave 4 user-facing copy.
  for (final copy in <String>[
    DockDropCopy.copiedToFolder(
      count: 2,
      folderName: 'Docs',
      move: false,
      zh: true,
    ),
    DockDropCopy.copiedToFolder(
      count: 1,
      folderName: 'Docs',
      move: true,
      zh: false,
    ),
    DockDropCopy.pinnedItems(folders: 1, files: 2, zh: true),
    DockDropCopy.pinnedItems(folders: 1, files: 2, zh: false),
  ]) {
    _expect(!copy.contains('\u00B7'), 'copy must never contain middle dot');
  }

  print('PASS: wave4_dock_parting_and_drop_test');
}
