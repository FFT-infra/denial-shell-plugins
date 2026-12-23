import 'dart:typed_data';

import '../lib/src/launcher/launchpad_model.dart';
import '../lib/src/launcher/launchpad_physics.dart';
import '../lib/src/launcher/launchpad_prefs.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw StateError('FAIL: $msg');
}

void main() {
  // 1. Smart default folders seeded automatically on first launch.
  final seededStore = LaunchpadLayoutStore(persist: false);
  final realisticApps = <LaunchpadAppMeta>[
    const LaunchpadAppMeta(id: 'desktop:firefox.desktop', name: 'Firefox', appId: 'firefox.desktop'),
    const LaunchpadAppMeta(id: 'desktop:google-chrome.desktop', name: 'Google Chrome', appId: 'google-chrome.desktop'),
    const LaunchpadAppMeta(id: 'desktop:Alacritty.desktop', name: 'Alacritty', appId: 'Alacritty.desktop'),
    const LaunchpadAppMeta(id: 'desktop:ghostty.desktop', name: 'Ghostty', appId: 'ghostty.desktop'),
    const LaunchpadAppMeta(id: 'desktop:blender.desktop', name: 'Blender', appId: 'blender.desktop'),
    const LaunchpadAppMeta(id: 'desktop:gimp.desktop', name: 'GNU 图像处理程序', appId: 'gimp.desktop'),
    const LaunchpadAppMeta(id: 'desktop:fcitx5-configtool.desktop', name: 'Fcitx 5 配置', appId: 'fcitx5-configtool.desktop'),
    const LaunchpadAppMeta(id: 'desktop:systemsettings.desktop', name: 'KDE 系统设置', appId: 'systemsettings.desktop'),
    const LaunchpadAppMeta(id: 'desktop:kos-calendar.desktop', name: 'KOS 日历', appId: 'kos-calendar.desktop'),
    const LaunchpadAppMeta(id: 'desktop:kos-calc.desktop', name: 'KOS 计算器', appId: 'kos-calc.desktop'),
  ];
  final seededPages = seededStore.reconcilePages(realisticApps, perPage: 35, zh: true);
  _expect(seededPages.length == 1, '10 realistic apps fit on 1 page with default folders');
  final folderNames = <String>[
    for (final e in seededPages.first)
      if (e.isFolder) e.folderName!,
  ];
  _expect(
    folderNames.contains('开发工具') &&
        folderNames.contains('创意与影音') &&
        folderNames.contains('效率与工具') &&
        folderNames.contains('其他'),
    'smart default seeding creates 开发工具 / 创意与影音 / 效率与工具 / 其他 folders',
  );
  _expect(
    seededPages.first.any((e) => !e.isFolder && e.appId == 'desktop:firefox.desktop'),
    'daily flagship apps like Firefox remain top-level standalone icons',
  );

  // 2. Mandarin pinyin + initials + folder name search + Show-in-Layout locate.
  final folderLookup = seededStore.folderNameByAppId();
  final pinyinHits = launchpadSearchApps(
    apps: realisticApps,
    query: 'shezhi',
    hiddenAppIds: const <String>{},
    folderNameByAppId: folderLookup,
  );
  _expect(
    pinyinHits.any((h) => h.app.id == 'desktop:systemsettings.desktop'),
    'Mandarin pinyin "shezhi" finds KDE 系统设置',
  );
  final folderSearchHits = launchpadSearchApps(
    apps: realisticApps,
    query: 'kaifa',
    hiddenAppIds: const <String>{},
    folderNameByAppId: folderLookup,
  );
  _expect(
    folderSearchHits.any((h) => h.app.id == 'desktop:Alacritty.desktop'),
    'searching folder pinyin "kaifa" surfaces apps inside 开发工具',
  );
  final loc = seededStore.locateApp('desktop:Alacritty.desktop');
  _expect(
    loc != null && loc.pageIndex == 0 && loc.folderId == 'lp_default_dev',
    'locateApp finds nested folder app for Show in Layout',
  );

  // 3. True per-page preservation + creating a real new trailing page!
  final store = LaunchpadLayoutStore(persist: false);
  store.resetLayout(flatAlphabetical: true);
  final flatApps = <LaunchpadAppMeta>[
    for (var i = 0; i < 40; i++)
      LaunchpadAppMeta(id: 'app_$i.desktop', name: 'App $i', appId: 'app_$i.desktop'),
  ];
  final pages = store.reconcilePages(flatApps, perPage: 35, zh: true);
  _expect(
    pages.length == 2 && pages[0].length == 35 && pages[1].length == 5,
    'flat reconcile splits 40 items into 35 + 5',
  );

  // Hide app_0 on Page 0 -> Page 1 MUST still start with app_35 (independent pages!).
  store.hideApp('app_0.desktop');
  final afterHide = store.reconcilePages(flatApps, perPage: 35, zh: true);
  _expect(
    afterHide.length == 2 &&
        afterHide[0].length == 34 &&
        afterHide[1].first.appId == 'app_35.desktop',
    'hiding Page 0 app preserves Page 1 without pulling apps backward',
  );
  store.unhideApp('app_0.desktop');
  store.reconcilePages(flatApps, perPage: 35, zh: true);

  // Dragging an app past the last page creates a brand-new Page 2!
  final newPageDest = store.moveItemToSlot(
    fromPage: 0,
    fromLocal: 0,
    toPage: 2,
    toLocal: 0,
    perPage: 35,
  );
  _expect(
    newPageDest != null &&
        newPageDest.page == 2 &&
        store.pages.length == 3 &&
        store.pages[2].length == 1,
    'moveItemToSlot creates a real new trailing page',
  );

  // Moving the only item off Page 2 prunes the empty page automatically.
  store.moveItemToSlot(
    fromPage: 2,
    fromLocal: 0,
    toPage: 0,
    toLocal: 0,
    perPage: 35,
  );
  _expect(store.pages.length == 2, 'pruning removes empty trailing page');

  // 4. Non-mutating live-gap preview for a page.
  final preview = launchpadPreviewPageEntries(
    store.pages[0],
    draggedEntry: store.pages[0][0],
    hoverLocalIndex: 4,
  );
  _expect(
    preview[4].key == store.pages[0][0].key && store.pages[0][0].key != store.pages[0][4].key,
    'launchpadPreviewPageEntries shifts neighbors without mutating store',
  );

  // 5. Batch multi-select folder merge & batch move.
  final batchA = store.pages[0][1].appId!;
  final batchB = store.pages[0][2].appId!;
  final batchFolderId = store.mergeAppsIntoSlot(
    draggedAppIds: <String>[batchA, batchB],
    targetPage: 0,
    targetLocal: 0,
    defaultName: 'Batch Folder',
  );
  _expect(
    batchFolderId != null &&
        store.pages[0][0].isFolder &&
        store.pages[0][0].folderAppIds.length == 3,
    'mergeAppsIntoSlot merges batch of 2 apps onto target app into a 3-app folder',
  );

  // 6. Folder drag-out handoff to a different page + auto-dissolve.
  final extracted = store.pages[0][0].folderAppIds.last;
  final handoffPos = store.extractAppFromFolderToSlot(
    batchFolderId!,
    extracted,
    targetPage: 1,
    targetLocal: 0,
    perPage: 35,
  );
  _expect(
    handoffPos != null &&
        handoffPos.page == 1 &&
        store.pages[1][0].appId == extracted &&
        store.pages[0][0].folderAppIds.length == 2,
    'extractAppFromFolderToSlot supports continuous cross-page handoff',
  );

  // 7. Dissolve folder expands apps cleanly in place.
  store.dissolveFolder(batchFolderId, perPage: 35);
  _expect(!store.pages[0][0].isFolder, 'dissolveFolder restores standalone apps');

  // 8. 2D per-page keyboard cursor navigation across page boundaries.
  final curPages = store.pages;
  final jumpRight = launchpadNextPageCursor(
    current: const LaunchpadGridCursor(0, 6),
    dir: LaunchpadNavDir.right,
    pages: curPages,
    columns: 7,
    rows: 5,
  );
  _expect(
    jumpRight == const LaunchpadGridCursor(1, 0),
    'stepping right from col 6 jumps to row 0 col 0 on next page',
  );
  final jumpLeft = launchpadNextPageCursor(
    current: const LaunchpadGridCursor(1, 0),
    dir: LaunchpadNavDir.left,
    pages: curPages,
    columns: 7,
    rows: 5,
  );
  _expect(
    jumpLeft == const LaunchpadGridCursor(0, 6),
    'stepping left from page 1 col 0 returns to page 0 last col',
  );

  // 9. Last-page recall.
  store.setLastPage(1);
  _expect(store.lastPage == 1, 'setLastPage remembers visited page');

  // 10. Physics: rubber-band curve, icon sizing, and real luminance auto-contrast.
  final rbSmall = launchpadRubberBand(20, limit: 300);
  final rbHuge = launchpadRubberBand(5000, limit: 300);
  _expect(
    rbSmall > 0 && rbSmall < 20 && rbHuge < 300 && rbHuge > 250,
    'rubberBand smoothly damps overscroll strictly inside limit',
  );
  final icon3k = computeLaunchpadIconSize(
    screenWidth: 1524,
    screenHeight: 1016,
    columns: 7,
    rows: 5,
    iconScale: 1.0,
    horizPad: 134,
    topPad: 44,
  );
  _expect(icon3k >= 80 && icon3k <= 108, '3K logical screen yields generous macOS icon size ($icon3k)');
  _expect(
    resolveLaunchpadLightText(
      mode: LaunchpadContrastMode.auto,
      scrimOpacity: 0.14,
      sampledRed: 0.96,
      sampledGreen: 0.96,
      sampledBlue: 0.95,
    ) ==
        false,
    'auto contrast switches to dark ink on unmistakably bright low-scrim wallpaper',
  );
  _expect(
    resolveLaunchpadLightText(
      mode: LaunchpadContrastMode.auto,
      scrimOpacity: 0.34,
      sampledRed: 0.25,
      sampledGreen: 0.28,
      sampledBlue: 0.35,
    ) ==
        true,
    'auto contrast keeps crisp white ink on dark/mixed wallpaper',
  );

  // 11. Prefs clamping & JSON round-trip.
  final prefs = LaunchpadPrefsStore(persist: false);
  prefs.columns = 99;
  prefs.rows = 1;
  prefs.iconScale = 2.5;
  prefs.blurSigma = 24.0;
  final copy = LaunchpadPrefsStore(persist: false)..applyJson(prefs.toJson());
  _expect(
    copy.columns == 9 && copy.rows == 3 && copy.iconScale == 1.35 && copy.blurSigma == 24.0,
    'LaunchpadPrefsStore clamps and round-trips JSON cleanly',
  );

  // 12. Refined default folder classification (system tools -> other, audio -> media).
  _expect(
    classifyLaunchpadDefaultFolder(
          const LaunchpadAppMeta(
            id: 'desktop:custom-desktop-settings.desktop',
            name: '自定义桌面设置',
            appId: 'custom-desktop-settings.desktop',
          ),
        ) ==
        'other',
    '自定义桌面设置 classifies into other',
  );
  _expect(
    classifyLaunchpadDefaultFolder(
          const LaunchpadAppMeta(
            id: 'desktop:denial-welcome.desktop',
            name: '欢迎使用 Denial',
            appId: 'denial-welcome.desktop',
          ),
        ) ==
        'other',
    '欢迎使用 Denial classifies into other',
  );
  _expect(
    classifyLaunchpadDefaultFolder(
          const LaunchpadAppMeta(
            id: 'desktop:blueman-manager.desktop',
            name: '蓝牙管理器',
            appId: 'blueman-manager.desktop',
          ),
        ) ==
        'other',
    '蓝牙管理器 classifies into other',
  );
  _expect(
    classifyLaunchpadDefaultFolder(
          const LaunchpadAppMeta(
            id: 'desktop:simple-scan.desktop',
            name: '文档扫描仪',
            appId: 'simple-scan.desktop',
          ),
        ) ==
        'other',
    '文档扫描仪 classifies into other',
  );
  _expect(
    classifyLaunchpadDefaultFolder(
          const LaunchpadAppMeta(
            id: 'desktop:amberol.desktop',
            name: '音频播放器',
            appId: 'amberol.desktop',
          ),
        ) ==
        'media',
    '音频播放器 classifies into media',
  );

  // 13. Freedesktop XDG Categories fallback classification.
  _expect(
    classifyLaunchpadDefaultFolder(
          const LaunchpadAppMeta(
            id: 'desktop:custom-ide.desktop',
            name: 'My Custom Tool',
            appId: 'custom-ide.desktop',
          ),
          xdgCategories: const <String>['Development', 'IDE'],
        ) ==
        'dev',
    'XDG Development category classifies into dev',
  );
  _expect(
    classifyLaunchpadDefaultFolder(
          const LaunchpadAppMeta(
            id: 'desktop:custom-paint.desktop',
            name: 'Canvas App',
            appId: 'custom-paint.desktop',
          ),
          xdgCategories: const <String>['Graphics', '2DGraphics'],
        ) ==
        'media',
    'XDG Graphics category classifies into media',
  );

  // 14. Smart default seeding respects custom perPage without overflowing.
  final smallPageStore = LaunchpadLayoutStore(persist: false);
  final manyApps = <LaunchpadAppMeta>[
    for (var i = 0; i < 28; i++)
      LaunchpadAppMeta(
        id: 'standalone_$i.desktop',
        name: 'Standalone $i',
        appId: 'standalone_$i.desktop',
      ),
  ];
  final smallPages = smallPageStore.reconcilePages(
    manyApps,
    perPage: 15,
    zh: false,
  );
  _expect(
    smallPages.length == 2 &&
        smallPages[0].length == 15 &&
        smallPages[1].length == 13,
    'smart seeding splits by custom perPage (15) instead of hardcoded 35',
  );

  // 15. Atomic mergeExtractedAppFromFolder avoids off-by-one shift and
  // commitLaunchpadDragDrop cancels extraction when dropped outside the grid.
  final extractStore = LaunchpadLayoutStore(persist: false);
  extractStore.resetLayout(flatAlphabetical: true);
  final extractApps = <LaunchpadAppMeta>[
    for (var i = 0; i < 5; i++)
      LaunchpadAppMeta(
        id: 'ext_$i.desktop',
        name: 'Ext $i',
        appId: 'ext_$i.desktop',
      ),
  ];
  extractStore.reconcilePages(extractApps, perPage: 35, zh: false);
  final srcFolderId = extractStore.mergeAppsIntoSlot(
    draggedAppIds: const <String>['ext_1.desktop'],
    targetPage: 0,
    targetLocal: 0,
    defaultName: 'Pair',
  )!;
  // Page 0: [Folder(ext_0, ext_1), ext_2, ext_3, ext_4]
  final outsideOutcome = commitLaunchpadDragDrop(
    store: extractStore,
    entry: const LaunchpadGridEntry.app('ext_1.desktop'),
    currentPage: 0,
    currentPageLength: extractStore.pages[0].length,
    perPage: 35,
    zh: false,
    handoffFolderId: srcFolderId,
    reorderLocal: null,
    mergePage: null,
    mergeLocal: null,
  );
  _expect(
    outsideOutcome.dest == null &&
        !outsideOutcome.merging &&
        extractStore.pages[0][0].isFolder &&
        extractStore.pages[0][0].folderAppIds.length == 2,
    'dropping an extracted folder app outside the grid cancels cleanly',
  );
  final merged = extractStore.mergeExtractedAppFromFolder(
    folderId: srcFolderId,
    appId: 'ext_1.desktop',
    targetPage: 0,
    targetLocal: 2, // ext_3 (to the right of source folder)
    defaultName: 'Merged',
  );
  _expect(
    merged != null &&
        extractStore.pages[0][0].appId == 'ext_0.desktop' &&
        extractStore.pages[0][1].appId == 'ext_2.desktop' &&
        extractStore.pages[0][2].isFolder &&
        extractStore.pages[0][2].folderAppIds.contains('ext_3.desktop') &&
        extractStore.pages[0][2].folderAppIds.contains('ext_1.desktop'),
    'mergeExtractedAppFromFolder targets exact slot without off-by-one shift',
  );

  // 16. Damped spring page-snap curve (`damping: 0.78, frequency: 1.4`).
  _expect(
    launchpadSpringEaseOut(0.0) == 0.0 && launchpadSpringEaseOut(1.0) == 1.0,
    'springEaseOut hits exact 0 and 1 endpoints',
  );
  double springPeak = 0.0;
  for (var i = 1; i < 100; i++) {
    final v = launchpadSpringEaseOut(i / 100.0);
    if (v > springPeak) springPeak = v;
  }
  _expect(
    springPeak > 1.005 && springPeak < 1.06,
    'springEaseOut produces calm ~2% overshoot ($springPeak)',
  );

  // 17. Drop-preview state machine: immediate merge, 150ms debounced insert,
  // immediate merge exit, and no timer reset when staying on same pending slot.
  const nonePreview = LaunchpadDropPreview.none();
  const insertSlot3 = LaunchpadDropPreview.insert(page: 0, local: 3);
  const insertSlot4 = LaunchpadDropPreview.insert(page: 0, local: 4);
  const mergeSlot3 = LaunchpadDropPreview.merge(
    page: 0,
    local: 3,
    targetKey: 'app:target',
  );
  final toInsert = decideLaunchpadDropPreviewTransition(
    displayed: nonePreview,
    pending: null,
    requested: insertSlot3,
  );
  _expect(
    toInsert.immediate == null &&
        toInsert.delayed == insertSlot3 &&
        toInsert.cancelPendingTimer,
    'entering insert schedules delayed 150ms preview without immediate thrash',
  );
  final repeatPending = decideLaunchpadDropPreviewTransition(
    displayed: nonePreview,
    pending: insertSlot3,
    requested: insertSlot3,
  );
  _expect(
    repeatPending.immediate == null &&
        repeatPending.delayed == null &&
        !repeatPending.cancelPendingTimer,
    'staying on pending insert slot keeps existing 150ms timer running',
  );
  final toMerge = decideLaunchpadDropPreviewTransition(
    displayed: insertSlot4,
    pending: insertSlot3,
    requested: mergeSlot3,
  );
  _expect(
    toMerge.immediate == mergeSlot3 &&
        toMerge.delayed == null &&
        toMerge.cancelPendingTimer,
    'entering merge applies immediately and cancels pending insert timer',
  );
  final leaveMergeToInsert = decideLaunchpadDropPreviewTransition(
    displayed: mergeSlot3,
    pending: null,
    requested: insertSlot4,
  );
  _expect(
    leaveMergeToInsert.immediate == nonePreview &&
        leaveMergeToInsert.delayed == insertSlot4 &&
        leaveMergeToInsert.cancelPendingTimer,
    'leaving merge clears merge highlight immediately and debounces next insert',
  );

  // 18. Merge vs insert hit-test with boundary hysteresis.
  final hitCenter = launchpadHitTestSlot(
    posX: 100 + 50,
    posY: 100 + 50 - 8,
    areaLeft: 100,
    areaTop: 100,
    areaWidth: 700,
    areaHeight: 500,
    horizPad: 0,
    iconSize: 80,
    columns: 7,
    rows: 5,
    folderDropZoneScale: 0.78,
  );
  final hitGapEdge = launchpadHitTestSlot(
    posX: 100 + 5,
    posY: 100 + 50 - 8,
    areaLeft: 100,
    areaTop: 100,
    areaWidth: 700,
    areaHeight: 500,
    horizPad: 0,
    iconSize: 80,
    columns: 7,
    rows: 5,
    folderDropZoneScale: 0.78,
  );
  // Boundary dx = 33px (baseHalf = 31.2px, hysteresis half = 36.0px).
  final hitBoundaryFresh = launchpadHitTestSlot(
    posX: 100 + 50 + 33,
    posY: 100 + 50 - 8,
    areaLeft: 100,
    areaTop: 100,
    areaWidth: 700,
    areaHeight: 500,
    horizPad: 0,
    iconSize: 80,
    columns: 7,
    rows: 5,
    folderDropZoneScale: 0.78,
    currentlyMergingSlot: null,
  );
  final hitBoundarySticky = launchpadHitTestSlot(
    posX: 100 + 50 + 33,
    posY: 100 + 50 - 8,
    areaLeft: 100,
    areaTop: 100,
    areaWidth: 700,
    areaHeight: 500,
    horizPad: 0,
    iconSize: 80,
    columns: 7,
    rows: 5,
    folderDropZoneScale: 0.78,
    currentlyMergingSlot: 0,
  );
  _expect(
    hitCenter != null &&
        hitCenter.local == 0 &&
        hitCenter.inMergeBox &&
        hitGapEdge != null &&
        hitGapEdge.local == 0 &&
        !hitGapEdge.inMergeBox &&
        hitBoundaryFresh != null &&
        !hitBoundaryFresh.inMergeBox &&
        hitBoundarySticky != null &&
        hitBoundarySticky.inMergeBox,
    'launchpadHitTestSlot cleanly separates gap insert, center merge, and boundary hysteresis',
  );

  // 19. Cascading full-page preview never spills past perPage.
  final fullPage = <LaunchpadGridEntry>[
    for (var i = 0; i < 35; i++) LaunchpadGridEntry.app('p0_$i.desktop'),
  ];
  final cascaded = launchpadPreviewPageEntries(
    fullPage,
    draggedEntry: const LaunchpadGridEntry.app('from_p1.desktop'),
    hoverLocalIndex: 2,
    perPage: 35,
  );
  _expect(
    cascaded.length == 35 &&
        cascaded[2].appId == 'from_p1.desktop' &&
        !cascaded.any((e) => e.appId == 'p0_34.desktop'),
    'launchpadPreviewPageEntries clamps full-page cross-page drag to perPage cleanly',
  );

  // 20. Folder 3x3 preview geometry & 4:3 windowed Launchpad layout.
  final fm = launchpadFolderPreviewMetrics(90);
  final r0 = fm.miniIconRect(0);
  final r8 = fm.miniIconRect(8);
  _expect(
    fm.plateSide == 79.0 &&
        (fm.cornerRadius - 79.0 * 0.24).abs() < 0.01 &&
        r0 != null &&
        r8 != null &&
        r8.left > r0.left &&
        r8.top > r0.top &&
        fm.miniIconRect(9) == null,
    'launchpadFolderPreviewMetrics yields optical 0.88x plate with 0.24x radius and 3x3 tiles',
  );
  final win3k = computeLaunchpadWindowSize(screenWidth: 1524, screenHeight: 1016);
  final winUltrawide = computeLaunchpadWindowSize(
    screenWidth: 3440,
    screenHeight: 1440,
  );
  _expect(
    ((win3k.width / win3k.height) - (4.0 / 3.0)).abs() < 0.02 &&
        win3k.width < 1524 &&
        win3k.height < 1016 &&
        winUltrawide.width <= 1180,
    'computeLaunchpadWindowSize maintains crisp 4:3 card bounds across aspect ratios',
  );

  // 21. Extended prefs presets, revision tracking, and JSON round-trip.
  final p2 = LaunchpadPrefsStore(persist: false);
  final rev0 = p2.revision;
  p2.applyGridPreset('compact');
  p2.displayMode = LaunchpadDisplayMode.windowed;
  p2.backgroundStyle = LaunchpadBackgroundStyle.glass;
  p2.folderLiquidGlass = false;
  p2.folderQuickLaunch = false;
  p2.rememberLastPage = false;
  p2.folderDropZoneScale = 0.90;
  p2.hoverMagnificationScale = 1.18;
  p2.folderLayoutMode = LaunchpadFolderLayoutMode.vertical;
  p2.labelWeight = LaunchpadLabelWeight.semibold;
  p2.showHiddenAppsInSearch = false;
  p2.fuzzySearchEnabled = false;
  p2.scrollSensitivity = 1.5;
  p2.showQuickRefreshButton = false;
  final p2Copy = LaunchpadPrefsStore(persist: false)..applyJson(p2.toJson());
  _expect(
    p2.revision > rev0 &&
        p2Copy.columns == 6 &&
        p2Copy.rows == 4 &&
        p2Copy.displayMode == LaunchpadDisplayMode.windowed &&
        p2Copy.backgroundStyle == LaunchpadBackgroundStyle.glass &&
        !p2Copy.folderLiquidGlass &&
        !p2Copy.folderQuickLaunch &&
        !p2Copy.rememberLastPage &&
        p2Copy.folderLayoutMode == LaunchpadFolderLayoutMode.vertical &&
        p2Copy.labelWeight == LaunchpadLabelWeight.semibold &&
        !p2Copy.showHiddenAppsInSearch &&
        !p2Copy.fuzzySearchEnabled &&
        (p2Copy.scrollSensitivity - 1.5).abs() < 0.001 &&
        !p2Copy.showQuickRefreshButton &&
        (p2Copy.folderDropZoneScale - 0.90).abs() < 0.001 &&
        (p2Copy.hoverMagnificationScale - 1.18).abs() < 0.001,
    'extended LaunchpadPrefsStore presets and fields round-trip cleanly',
  );

  // 22. Batch createFolderFromApps, folder quick-launch pinning, and JSON backup/restore.
  final featStore = LaunchpadLayoutStore(persist: false);
  featStore.resetLayout(flatAlphabetical: true);
  featStore.reconcilePages(realisticApps, perPage: 35, zh: true);
  final created = featStore.createFolderFromApps(
    const <String>[
      'desktop:firefox.desktop',
      'desktop:ghostty.desktop',
      'desktop:blender.desktop',
    ],
    defaultName: 'Pinned Set',
    perPage: 35,
  );
  _expect(
    created != null &&
        featStore.pages[created.page][created.local].isFolder &&
        featStore.pages[created.page][created.local].folderAppIds.length == 3,
    'createFolderFromApps gathers batch-selected apps into a folder at first slot',
  );
  final pinnedNow = featStore.toggleFolderQuickLaunchPin(
    created!.folderId,
    'desktop:blender.desktop',
  );
  _expect(
    pinnedNow &&
        featStore
                .pages[created.page][created.local]
                .orderedQuickLaunchIds
                .first ==
            'desktop:blender.desktop',
    'toggleFolderQuickLaunchPin moves pinned app to top of folder quick-launch list',
  );
  featStore.hideApp('desktop:kos-calc.desktop');
  final backupJson = featStore.exportLayoutJson();
  final restoredStore = LaunchpadLayoutStore(persist: false);
  _expect(
    !restoredStore.importLayoutJson('{bad json'),
    'importLayoutJson safely rejects malformed JSON',
  );
  _expect(
    restoredStore.importLayoutJson(backupJson) &&
        restoredStore.isHidden('desktop:kos-calc.desktop') &&
        restoredStore.isFolderQuickLaunchPinned(
          created.folderId,
          'desktop:blender.desktop',
        ),
    'exportLayoutJson / importLayoutJson round-trips folders, quick-launch pins, and hidden apps',
  );

  // 23. Search toggles: includeHidden=false excludes hidden apps; fuzzyEnabled=false enforces substring.
  final hiddenFiltered = launchpadSearchApps(
    apps: realisticApps,
    query: '计算器',
    hiddenAppIds: const <String>{'desktop:kos-calc.desktop'},
    includeHidden: false,
  );
  _expect(
    hiddenFiltered.isEmpty,
    'launchpadSearchApps respects includeHidden: false',
  );
  final strictSub = launchpadSearchApps(
    apps: realisticApps,
    query: 'ffx',
    hiddenAppIds: const <String>{},
    fuzzyEnabled: false,
  );
  _expect(
    strictSub.isEmpty,
    'launchpadSearchApps respects fuzzyEnabled: false for non-substring query',
  );

  // 24. Multi-page LaunchpadReorderPlan: source compaction, target insert,
  // 3-page cascading spill, and empty source page pruning.
  final page0 = <LaunchpadGridEntry>[
    for (var i = 0; i < 4; i++) LaunchpadGridEntry.app('p0_$i'),
  ];
  final page1 = <LaunchpadGridEntry>[
    for (var i = 0; i < 4; i++) LaunchpadGridEntry.app('p1_$i'),
  ];
  final page2 = <LaunchpadGridEntry>[
    const LaunchpadGridEntry.app('p2_0'),
  ];
  final planCascade = launchpadPreviewPagesWithPlan(
    canonicalPages: <List<LaunchpadGridEntry>>[page0, page1, page2],
    fromPage: 0,
    fromLocal: 0,
    toPage: 1,
    toLocal: 1,
    perPage: 4,
  );
  _expect(
    planCascade != null &&
        planCascade.destinationPage == 1 &&
        planCascade.destinationLocal == 1 &&
        planCascade.pages.length == 3 &&
        planCascade.pages[0].length == 3 &&
        planCascade.pages[0].first.appId == 'p0_1' &&
        planCascade.pages[1].length == 4 &&
        planCascade.pages[1][1].appId == 'p0_0' &&
        planCascade.pages[2].length == 2 &&
        planCascade.pages[2].first.appId == 'p1_3',
    'launchpadPreviewPagesWithPlan compacts source, inserts on target, and cascades spilled tail onto page 2',
  );
  final planPrune = launchpadPreviewPagesWithPlan(
    canonicalPages: <List<LaunchpadGridEntry>>[
      <LaunchpadGridEntry>[const LaunchpadGridEntry.app('solo')],
      <LaunchpadGridEntry>[
        const LaunchpadGridEntry.app('b0'),
        const LaunchpadGridEntry.app('b1'),
      ],
    ],
    fromPage: 0,
    fromLocal: 0,
    toPage: 1,
    toLocal: 1,
    perPage: 4,
  );
  _expect(
    planPrune != null &&
        planPrune.pages.length == 1 &&
        planPrune.destinationPage == 0 &&
        planPrune.destinationLocal == 1 &&
        planPrune.pages[0][1].appId == 'solo',
    'launchpadPreviewPagesWithPlan prunes emptied source page and adjusts destination index',
  );

  // 25. Bounded cubic Hermite motion: endpoints, strict [0, 1] bounds, and
  // velocity-continuous mid-flight reversal.
  final openMotion = LaunchpadHermiteMotion(
    start: 0.0,
    target: 1.0,
    baseDurationSeconds: 0.26,
  );
  _expect(
    openMotion.positionAt(0.0) == 0.0 && openMotion.positionAt(1.0) == 1.0,
    'LaunchpadHermiteMotion hits exact 0 and 1 endpoints',
  );
  final midPos = openMotion.positionAt(0.11);
  final midVel = openMotion.velocityAt(0.11);
  final revMotion = LaunchpadHermiteMotion(
    start: midPos,
    target: 0.0,
    initialVelocity: midVel,
    baseDurationSeconds: 0.26,
  );
  _expect(
    (revMotion.positionAt(0.0) - midPos).abs() < 1e-6 &&
        revMotion.positionAt(revMotion.durationSeconds) == 0.0,
    'LaunchpadHermiteMotion mid-flight reversal starts continuously from current position and settles at 0',
  );
  for (var i = 0; i <= 40; i++) {
    final v = revMotion.positionAt(revMotion.durationSeconds * i / 40.0);
    _expect(
      v >= 0.0 && v <= 1.0,
      'LaunchpadHermiteMotion stays strictly bounded within [0, 1] ($v)',
    );
  }

  // 26. 64x64 pixel-luminance contrast & monotonic neutral shadow curve.
  Uint8List solidRgba(int r, int g, int b, {int count = 64}) {
    final out = Uint8List(count * 4);
    for (var i = 0; i < count; i++) {
      out[i * 4] = r;
      out[i * 4 + 1] = g;
      out[i * 4 + 2] = b;
      out[i * 4 + 3] = 255;
    }
    return out;
  }

  final darkContrast = computeLaunchpadWallpaperContrast(
    rgba: solidRgba(18, 22, 32),
    width: 8,
    height: 8,
    darkAppearance: true,
    scrimOpacity: 0.24,
  );
  _expect(
    darkContrast.usesWhiteText && !darkContrast.shadow.isVisible,
    'uniform dark wallpaper uses white text with zero muddy shadow',
  );
  final brightContrast = computeLaunchpadWallpaperContrast(
    rgba: solidRgba(248, 248, 250),
    width: 8,
    height: 8,
    darkAppearance: false,
    scrimOpacity: 0.10,
  );
  _expect(
    !brightContrast.usesWhiteText && !brightContrast.shadow.isVisible,
    'unmistakably bright wallpaper (>= 2/3 pixels >= 0.45) uses crisp dark text',
  );
  final mixedRgba = Uint8List(64 * 4);
  for (var i = 0; i < 64; i++) {
    final bright = i < 24; // 37.5% bright (< 2/3), 62.5% dark
    mixedRgba[i * 4] = bright ? 245 : 22;
    mixedRgba[i * 4 + 1] = bright ? 245 : 24;
    mixedRgba[i * 4 + 2] = bright ? 245 : 30;
    mixedRgba[i * 4 + 3] = 255;
  }
  final mixedContrast = computeLaunchpadWallpaperContrast(
    rgba: mixedRgba,
    width: 8,
    height: 8,
    darkAppearance: true,
    scrimOpacity: 0.10,
  );
  _expect(
    mixedContrast.usesWhiteText &&
        mixedContrast.shadow.isVisible &&
        mixedContrast.shadow.opacity > 0.30 &&
        mixedContrast.shadow.opacity <= 0.81 &&
        mixedContrast.shadow.radius >= 0.80 &&
        mixedContrast.shadow.radius <= 1.51 &&
        (mixedContrast.shadow.offset - 0.50).abs() < 1e-6,
    'mixed highlight wallpaper uses white text with bounded neutral adaptive shadow',
  );

  // 27. Scoped fullscreen vs 4:3 windowed prefs + fullscreen Dock/TopBar flags.
  final scopedPrefs = LaunchpadPrefsStore(persist: false);
  scopedPrefs.columns = 8;
  scopedPrefs.rows = 5;
  scopedPrefs.iconScale = 1.15;
  scopedPrefs.showDockInFullscreen = true;
  scopedPrefs.showTopBarInFullscreen = true;
  scopedPrefs.displayMode = LaunchpadDisplayMode.windowed;
  _expect(
    scopedPrefs.columns == 6 && scopedPrefs.rows == 4,
    'switching to windowed mode loads independent 6x4 windowed scope',
  );
  scopedPrefs.columns = 5;
  scopedPrefs.iconScale = 0.90;
  scopedPrefs.displayMode = LaunchpadDisplayMode.fullscreen;
  _expect(
    scopedPrefs.columns == 8 &&
        scopedPrefs.rows == 5 &&
        (scopedPrefs.iconScale - 1.15).abs() < 0.001,
    'switching back to fullscreen preserves 8x5 / 1.15 fullscreen scope',
  );
  final scopedCopy = LaunchpadPrefsStore(persist: false)
    ..applyJson(scopedPrefs.toJson());
  _expect(
    scopedCopy.showDockInFullscreen &&
        scopedCopy.showTopBarInFullscreen &&
        scopedCopy.fullscreenScope.columns == 8 &&
        scopedCopy.windowedScope.columns == 5 &&
        (scopedCopy.windowedScope.iconScale - 0.90).abs() < 0.001,
    'scoped fullscreen/windowed preferences and fullscreen visibility toggles round-trip JSON',
  );

  // 28. Forward same-page merge returns exact post-compaction folder destination,
  // and cross-page merge that empties page 0 prunes the empty page cleanly.
  final mergeStore = LaunchpadLayoutStore(persist: false);
  mergeStore.resetLayout(flatAlphabetical: true);
  mergeStore.reconcilePages(realisticApps.take(6).toList(), perPage: 35, zh: true);
  final p0Before = mergeStore.pages.first;
  final draggedEntry = p0Before[1];
  final targetEntry = p0Before[4];
  final forwardMerge = commitLaunchpadDragDrop(
    store: mergeStore,
    entry: draggedEntry,
    currentPage: 0,
    currentPageLength: p0Before.length,
    perPage: 35,
    zh: true,
    fromPage: 0,
    fromLocal: 1,
    mergePage: 0,
    mergeLocal: 4,
    batchAppIds: <String>[draggedEntry.appId!],
  );
  _expect(
    forwardMerge.merging &&
        forwardMerge.createdOrMergedFolderId != null &&
        forwardMerge.dest != null &&
        forwardMerge.dest!.page == 0 &&
        forwardMerge.dest!.local == 3 &&
        mergeStore.pages[0][3].isFolder &&
        mergeStore.pages[0][3].folderAppIds.contains(targetEntry.appId) &&
        mergeStore.pages[0][3].folderAppIds.contains(draggedEntry.appId),
    'same-page forward merge resolves post-compaction slot (local 3, not stale 4)',
  );

  // Cross-page merge that removes the only app on page 0 must prune empty page 0.
  final crossStore = LaunchpadLayoutStore(persist: false);
  crossStore.resetLayout(flatAlphabetical: true);
  crossStore.reconcilePages(realisticApps.take(3).toList(), perPage: 2, zh: true);
  // Move item 1 of page 0 to page 1 so page 0 has exactly 1 solo app.
  crossStore.moveItemToSlot(
    fromPage: 0,
    fromLocal: 1,
    toPage: 1,
    toLocal: 1,
    perPage: 5,
  );
  _expect(
    crossStore.pages.length == 2 && crossStore.pages[0].length == 1,
    'setup produces solo-item page 0 before cross-page merge',
  );
  final soloEntry = crossStore.pages[0][0];
  final crossMerge = commitLaunchpadDragDrop(
    store: crossStore,
    entry: soloEntry,
    currentPage: 1,
    currentPageLength: crossStore.pages[1].length,
    perPage: 5,
    zh: true,
    fromPage: 0,
    fromLocal: 0,
    mergePage: 1,
    mergeLocal: 0,
    batchAppIds: <String>[soloEntry.appId!],
  );
  _expect(
    crossMerge.merging &&
        crossStore.pages.length == 1 &&
        crossMerge.dest != null &&
        crossMerge.dest!.page == 0 &&
        crossMerge.dest!.local == 0 &&
        crossStore.pages[0][0].isFolder,
    'cross-page merge emptying page 0 prunes empty page and reports dest page 0',
  );

  // 29. LaunchpadPrefsStore.hasCustomizations inspects both fullscreen and windowed scopes.
  final customPrefs = LaunchpadPrefsStore(persist: false);
  _expect(
    !customPrefs.hasCustomizations,
    'fresh LaunchpadPrefsStore reports hasCustomizations == false',
  );
  customPrefs.displayMode = LaunchpadDisplayMode.windowed;
  customPrefs.columns = 5;
  customPrefs.displayMode = LaunchpadDisplayMode.fullscreen;
  _expect(
    customPrefs.hasCustomizations,
    'customizing windowedScope keeps hasCustomizations == true even back in default fullscreen mode',
  );
  customPrefs.resetAll();
  _expect(
    !customPrefs.hasCustomizations,
    'resetAll clears customizations across both fullscreen and windowed scopes',
  );

  // 30. Responsive Launchpad grid & icon sizing: desktop stays untouched while
  // narrow portrait and short landscape screens adapt without overflowing cells.
  final desktopGrid = resolveLaunchpadEffectiveGrid(
    viewportWidth: 1440,
    viewportHeight: 900,
    windowed: false,
    prefColumns: 7,
    prefRows: 5,
    prefColumnSpacing: 20,
    prefRowSpacing: 14,
  );
  _expect(
    desktopGrid.columns == 7 &&
        desktopGrid.rows == 5 &&
        desktopGrid.columnSpacing == 20 &&
        desktopGrid.rowSpacing == 14 &&
        (desktopGrid.horizPad - 1440 * 0.088).abs() < 0.01,
    'desktop 1440x900 keeps persisted 7x5 Launchpad grid verbatim',
  );
  final portraitGrid = resolveLaunchpadEffectiveGrid(
    viewportWidth: 493,
    viewportHeight: 1097,
    windowed: false,
    prefColumns: 7,
    prefRows: 5,
    prefColumnSpacing: 20,
    prefRowSpacing: 14,
  );
  final portraitIcon = computeLaunchpadIconSize(
    screenWidth: 493,
    screenHeight: 1097,
    columns: portraitGrid.columns,
    rows: portraitGrid.rows,
    iconScale: 1.0,
    horizPad: portraitGrid.horizPad,
    topPad: portraitGrid.topPad,
    columnSpacing: portraitGrid.columnSpacing,
    rowSpacing: portraitGrid.rowSpacing,
  );
  final portraitCellW =
      (493 - portraitGrid.horizPad * 2 - portraitGrid.columnSpacing * (portraitGrid.columns - 1)) /
      portraitGrid.columns;
  _expect(
    portraitGrid.columns == 4 &&
        portraitGrid.rows == 5 &&
        portraitIcon > 45 &&
        portraitIcon <= portraitCellW * 0.85,
    'portrait 493x1097 adapts to 4x5 Launchpad grid with icon fitting cleanly inside cell',
  );
  final landscapeGrid = resolveLaunchpadEffectiveGrid(
    viewportWidth: 1097,
    viewportHeight: 493,
    windowed: false,
    prefColumns: 7,
    prefRows: 5,
    prefColumnSpacing: 20,
    prefRowSpacing: 14,
  );
  _expect(
    landscapeGrid.columns == 7 && landscapeGrid.rows == 3,
    'short landscape 1097x493 adapts to 7x3 Launchpad grid',
  );
  final tinyIcon = computeLaunchpadIconSize(
    screenWidth: 320,
    screenHeight: 480,
    columns: 7,
    rows: 5,
    iconScale: 1.0,
    horizPad: 16,
    topPad: 12,
    columnSpacing: 12,
    rowSpacing: 10,
  );
  _expect(
    tinyIcon >= 24 && tinyIcon <= 40,
    'computeLaunchpadIconSize caps safely on cramped 320x480 fallback without throwing',
  );

  print('PASS: launchpad_model_test');
}
