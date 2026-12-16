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

  print('PASS: launchpad_model_test');
}
