import '../lib/src/launcher/omni_launcher_models.dart';
import '../lib/src/launcher/omni_math_converter.dart';
import '../lib/src/launcher/omni_spotlight_logic.dart';
import '../lib/src/launcher/omni_spotlight_prefs.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw StateError('FAIL: $msg');
}

void main() {
  // 1. Search history recall & deduplication.
  final hist = OmniSearchHistory(maxEntries: 3, persist: false);
  hist
    ..record('firefox')
    ..record('downloads')
    ..record('firefox')
    ..record('settings')
    ..record('terminal');
  _expect(
    hist.entries.length == 3 &&
        hist.entries[0] == 'firefox' &&
        hist.entries[1] == 'settings' &&
        hist.entries[2] == 'terminal',
    'history deduplicates and caps ring buffer: ${hist.entries}',
  );
  _expect(hist.step(null, -1) == 2, 'Up from empty lands on newest');
  _expect(hist.step(2, -1) == 1, 'Up walks older');
  _expect(hist.step(0, -1) == 0, 'Up clamps at oldest');
  _expect(hist.step(2, 1) == null, 'Down past newest returns null (empty)');
  _expect(hist.step(null, 1) == null, 'Down from empty stays null');

  // 2. Top Hit inline ghost autocomplete.
  _expect(
    computeSpotlightInlineCompletion('fir', 'Firefox') == 'efox',
    'prefix completion returns remaining casing from topTitle',
  );
  _expect(
    computeSpotlightInlineCompletion('Firefox', 'Firefox') == '',
    'exact match has no ghost suffix',
  );
  _expect(
    computeSpotlightInlineCompletion('f:doc', 'documents') == '',
    'mode prefix suppresses inline ghost completion',
  );
  _expect(
    computeSpotlightInlineCompletion('=2+2', '4') == '',
    'calc prefix suppresses inline ghost completion',
  );

  // 3. Per-item contextual actions (including destructive trash confirmation).
  const fileEntry = OmniLauncherEntry(
    id: 'file:/tmp/notes.md',
    mode: OmniLauncherMode.files,
    title: 'notes.md',
    filePath: '/tmp/notes.md',
  );
  final fileActions = buildOmniItemActions(fileEntry, zh: true);
  _expect(
    fileActions.any((a) => a.id == 'reveal') &&
        fileActions.any((a) => a.id == 'trash' && a.destructive),
    'file actions include reveal and destructive trash',
  );

  // 4. Grouped sections (Calc hero -> Top Hit -> categorized buckets) + jump.
  const entries = <OmniLauncherEntry>[
    OmniLauncherEntry(id: 'app1', mode: OmniLauncherMode.apps, title: 'Firefox'),
    OmniLauncherEntry(
      id: 'calc1',
      mode: OmniLauncherMode.calc,
      title: '42',
      mathResult: '42',
    ),
    OmniLauncherEntry(
      id: 'file1',
      mode: OmniLauncherMode.files,
      title: 'report.pdf',
      filePath: '/home/u/report.pdf',
    ),
    OmniLauncherEntry(
      id: 'app2',
      mode: OmniLauncherMode.apps,
      title: 'Files',
    ),
    OmniLauncherEntry(
      id: 'set1',
      mode: OmniLauncherMode.settings,
      title: 'Display',
    ),
  ];
  final grouped = buildSpotlightSections(
    entries,
    activeMode: OmniLauncherMode.all,
    hasQuery: true,
    zh: false,
  );
  _expect(
    grouped.sections.length == 5 &&
        grouped.sections[0].id == 'calc' &&
        grouped.sections[1].id == 'top_hit' &&
        grouped.sections[1].entries.first.title == 'Firefox' &&
        grouped.sections[2].id == 'apps' &&
        grouped.sections[3].id == 'settings' &&
        grouped.sections[4].id == 'files',
    'sections order Calc -> Top Hit -> Apps -> Settings -> Files',
  );
  _expect(
    jumpSpotlightSection(grouped.sections, 0, 1) == 1 &&
        jumpSpotlightSection(grouped.sections, 1, 1) == 2 &&
        jumpSpotlightSection(grouped.sections, 2, -1) == 1,
    'Cmd/Ctrl+Up/Down jumps cleanly across section start indices',
  );
  _expect(
    spotlightPathForEntry(fileEntry) == '/tmp/notes.md',
    'spotlightPathForEntry resolves filePath',
  );
  _expect(
    classifySpotlightAppCategory(
          rawCategories: 'Development;IDE;TextEditor;',
          appId: 'code.desktop',
          title: 'Visual Studio Code',
        ) ==
        'dev' &&
        classifySpotlightAppCategory(
              rawCategories: 'AudioVideo;Music;',
              appId: 'ariesmusic.desktop',
              title: 'AriesMusic',
            ) ==
            'media' &&
        classifySpotlightAppCategory(
              rawCategories: '',
              appId: 'org.mozilla.firefox.desktop',
              title: 'Firefox',
            ) ==
            'net',
    'classifySpotlightAppCategory maps desktop categories and fallbacks',
  );

  _expect(
    spotlightPrimaryActionVerb(entries[0], zh: true) == '打开' &&
        spotlightPrimaryActionVerb(entries[0], zh: false) == 'Open' &&
        spotlightPrimaryActionVerb(fileEntry, zh: true) == '打开' &&
        spotlightPrimaryActionVerb(entries[1], zh: true) == '复制',
    'spotlightPrimaryActionVerb returns concise macOS header action verbs',
  );

  // 4. Customizable Spotlight preferences (in-memory).
  final prefs = OmniSpotlightPrefs(persist: false);
  _expect(
    prefs.appViewMode == 'grid' &&
        prefs.appGridColumns == 7 &&
        prefs.fileViewMode == 'grid' &&
        prefs.fileGridColumns == 5 &&
        prefs.fileGrouping == SpotlightFileGrouping.suggestedAndRecents &&
        prefs.fileLiveThumbnails &&
        prefs.fileTypeBadges &&
        prefs.showFileFilterChips &&
        prefs.panelWidth == SpotlightPanelWidthPreset.standard &&
        prefs.glassTone == SpotlightGlassTone.luminous &&
        prefs.showInlineCompletion &&
        prefs.showScopeButtons &&
        !prefs.autoOpenPreview &&
        prefs.spaceQuickLook &&
        prefs.footerMode == SpotlightFooterMode.auto &&
        prefs.enabledScopes.length == 4 &&
        !prefs.hasCustomizations,
    'OmniSpotlightPrefs starts with native macOS 27 defaults',
  );
  prefs.appViewMode = 'list';
  prefs.appGridColumns = 8;
  prefs.fileViewMode = 'list';
  prefs.fileGridColumns = 4;
  prefs.fileGrouping = SpotlightFileGrouping.byDate;
  prefs.fileLiveThumbnails = false;
  prefs.fileTypeBadges = false;
  prefs.showFileFilterChips = false;
  prefs.panelWidth = SpotlightPanelWidthPreset.wide;
  prefs.glassTone = SpotlightGlassTone.frosted;
  prefs.showInlineCompletion = false;
  prefs.showScopeButtons = false;
  prefs.autoOpenPreview = true;
  prefs.spaceQuickLook = false;
  prefs.setSearchSourceEnabled('wallpaper', false);
  prefs.setScopeEnabled(OmniLauncherMode.clipboard, false);
  prefs.setAppCategoryEnabled('media', false);
  _expect(
    prefs.appViewMode == 'list' &&
        prefs.appGridColumns == 8 &&
        prefs.fileViewMode == 'list' &&
        prefs.fileGridColumns == 4 &&
        prefs.fileGrouping == SpotlightFileGrouping.byDate &&
        !prefs.fileLiveThumbnails &&
        !prefs.fileTypeBadges &&
        !prefs.showFileFilterChips &&
        prefs.panelWidth == SpotlightPanelWidthPreset.wide &&
        prefs.glassTone == SpotlightGlassTone.frosted &&
        !prefs.showInlineCompletion &&
        !prefs.showScopeButtons &&
        prefs.autoOpenPreview &&
        !prefs.spaceQuickLook &&
        !prefs.isSearchSourceEnabled('wallpaper') &&
        prefs.enabledScopes.length == 3 &&
        !prefs.isAppCategoryEnabled('media') &&
        prefs.hasCustomizations,
    'OmniSpotlightPrefs toggles all customization axes cleanly',
  );
  prefs.resetAll();
  _expect(
    !prefs.hasCustomizations &&
        prefs.appViewMode == 'grid' &&
        prefs.appGridColumns == 7 &&
        prefs.fileViewMode == 'grid' &&
        prefs.fileGridColumns == 5 &&
        prefs.fileGrouping == SpotlightFileGrouping.suggestedAndRecents &&
        prefs.fileLiveThumbnails &&
        prefs.fileTypeBadges &&
        prefs.panelWidth == SpotlightPanelWidthPreset.standard &&
        prefs.glassTone == SpotlightGlassTone.luminous &&
        prefs.isSearchSourceEnabled('wallpaper') &&
        prefs.enabledScopes.length == 4,
    'OmniSpotlightPrefs.resetAll restores all defaults cleanly',
  );

  // 5. Strict fuzzy matching (no scattered cross-word noise like "anti" matching
  // unrelated apps) + flat sections + empty Ctrl+1 Suggested + A-Z ordering +
  // compact file subtitle.
  _expect(
    OmniFrecencyStore.fuzzyTextScore('anti', 'Antivirus') > 500 &&
        OmniFrecencyStore.fuzzyTextScore(
              'anti',
              'Files',
              secondary: 'application/file-manager utilities',
            ) ==
            0 &&
        OmniFrecencyStore.fuzzyTextScore(
              'anti',
              '音量控制',
              secondary: 'audio control settings mixer',
            ) ==
            0,
    'strict fuzzyTextScore prevents scattered secondary subsequence noise',
  );
  final flatGrouped = buildSpotlightSections(
    entries,
    activeMode: OmniLauncherMode.all,
    hasQuery: true,
    zh: true,
    flat: true,
  );
  _expect(
    flatGrouped.sections.length == 1 &&
        flatGrouped.sections.first.title.isEmpty &&
        flatGrouped.ordered.first.mode == OmniLauncherMode.calc,
    'flat Spotlight list has no section headers and keeps Calc hero first',
  );
  final orderedEmpty = orderSpotlightAppsForEmptyGrid(
    const <OmniLauncherEntry>[
      OmniLauncherEntry(id: 'a', mode: OmniLauncherMode.apps, title: 'Zed'),
      OmniLauncherEntry(id: 'b', mode: OmniLauncherMode.apps, title: 'Chrome'),
      OmniLauncherEntry(id: 'c', mode: OmniLauncherMode.apps, title: 'VLC'),
      OmniLauncherEntry(id: 'd', mode: OmniLauncherMode.apps, title: 'Alacritty'),
    ],
    columns: 2,
    showSuggestedRow: true,
  );
  _expect(
    orderedEmpty[0].title == 'Zed' &&
        orderedEmpty[1].title == 'Chrome' &&
        orderedEmpty[2].title == 'Alacritty' &&
        orderedEmpty[3].title == 'VLC',
    'orderSpotlightAppsForEmptyGrid preserves Row 1 suggested and sorts rest A-Z',
  );
  _expect(
    formatSpotlightFileSubtitle(fileEntry, zh: true) == '文本文稿, tmp',
    'formatSpotlightFileSubtitle outputs compact macOS-style file detail',
  );

  // 8. Natural-language unit conversions (English + Chinese + time/speed/area).
  final kmToMi = evaluateOmniMathOrUnit('5km to miles');
  _expect(
    kmToMi != null && kmToMi.isConversion && kmToMi.resultText.contains('3.10'),
    '5km to miles converts accurately: ${kmToMi?.resultText}',
  );
  final zhTemp = evaluateOmniMathOrUnit('30摄氏度转华氏度');
  _expect(
    zhTemp != null && zhTemp.isConversion && zhTemp.resultText == '86 °F',
    '30摄氏度转华氏度 -> 86 °F (got ${zhTemp?.resultText})',
  );
  final zhTime = evaluateOmniMathOrUnit('2小时转分钟');
  _expect(
    zhTime != null && zhTime.isConversion && zhTime.resultText == '120 min',
    '2小时转分钟 -> 120 min (got ${zhTime?.resultText})',
  );
  final dataConv = evaluateOmniMathOrUnit('2.5gb->mb');
  _expect(
    dataConv != null && dataConv.isConversion && dataConv.resultText == '2500 MB',
    '2.5gb->mb -> 2500 MB (got ${dataConv?.resultText})',
  );
  final zhMass = evaluateOmniMathOrUnit('10斤转公斤');
  _expect(
    zhMass != null && zhMass.isConversion && zhMass.resultText == '5 kg',
    '10斤转公斤 -> 5 kg (got ${zhMass?.resultText})',
  );

  // 9. Action category formatting, deduplicated Suggested + Category sections,
  //    stage width clamping, and content-fitted grid canvas height.
  _expect(
    formatSpotlightActionSubtitle('media.prev', zh: true) == '媒体播放' &&
        formatSpotlightActionSubtitle('workspace.prev', zh: false) ==
            'Workspaces' &&
        formatSpotlightActionSubtitle('capture.region', zh: true) == '截图与取色',
    'formatSpotlightActionSubtitle maps raw action IDs to clean labels',
  );
  final actionEntries = <OmniLauncherEntry>[
    const OmniLauncherEntry(
      id: 'action:workspace.prev',
      mode: OmniLauncherMode.actions,
      title: '上一个工作区',
      actionId: 'workspace.prev',
    ),
    const OmniLauncherEntry(
      id: 'action:capture.region',
      mode: OmniLauncherMode.actions,
      title: '区域截图',
      actionId: 'capture.region',
    ),
    const OmniLauncherEntry(
      id: 'action:media.prev',
      mode: OmniLauncherMode.actions,
      title: '上一曲',
      actionId: 'media.prev',
    ),
    const OmniLauncherEntry(
      id: 'action:media.prev.dup',
      mode: OmniLauncherMode.actions,
      title: '上一曲',
      actionId: 'media.prev',
    ),
  ];
  final groupedActions = buildSpotlightSections(
    actionEntries,
    activeMode: OmniLauncherMode.actions,
    hasQuery: false,
    zh: true,
  );
  _expect(
    groupedActions.ordered.length == 3 &&
        groupedActions.sections.first.id == 'suggested' &&
        groupedActions.sections.first.entries.first.actionId ==
            'capture.region' &&
        groupedActions.sections.any((s) => s.id == 'act_media') &&
        groupedActions.sections.any((s) => s.id == 'act_workspace'),
    'empty Actions scope builds deduplicated Suggested + category sections',
  );
  _expect(
    clampSpotlightStageWidth(
              targetWidth: 844,
              viewportWidth: 1920,
              parentMaxWidth: 780,
            ) ==
            780 &&
        clampSpotlightStageWidth(
              targetWidth: 844,
              viewportWidth: 1920,
              parentMaxWidth: 880,
            ) ==
            844 &&
        clampSpotlightStageWidth(
              targetWidth: 844,
              viewportWidth: 700,
              parentMaxWidth: 880,
            ) ==
            668,
    'clampSpotlightStageWidth clamps cleanly to both parent and viewport',
  );
  final sparseH = computeSpotlightGridCanvasHeight(
    itemCount: 10,
    columns: 7,
    rowHeight: 102,
    rowGap: 10,
    verticalPadding: 30,
    maxListHeight: 410,
    showDivider: true,
  );
  final denseH = computeSpotlightGridCanvasHeight(
    itemCount: 40,
    columns: 7,
    rowHeight: 102,
    rowGap: 10,
    verticalPadding: 30,
    maxListHeight: 410,
    showDivider: true,
  );
  _expect(
    sparseH < 300 && sparseH > 220 && denseH == 410,
    'computeSpotlightGridCanvasHeight shrinks sparse grids ($sparseH) and caps dense ($denseH)',
  );

  // Dynamic Spotlight Files filter chips & classification.
  final fileSamples = <OmniLauncherEntry>[
    const OmniLauncherEntry(
      id: 'f1',
      mode: OmniLauncherMode.files,
      title: 'Pictures',
      subtitle: '/home/u',
      badge: 'Folder',
      iconName: 'folder',
      filePath: '/home/u/Pictures',
    ),
    const OmniLauncherEntry(
      id: 'f2',
      mode: OmniLauncherMode.files,
      title: 'docs',
      subtitle: '/home/u',
      badge: 'Folder',
      iconName: 'folder',
      filePath: '/home/u/docs',
    ),
    const OmniLauncherEntry(
      id: 'f3',
      mode: OmniLauncherMode.files,
      title: 'acemusic.mp3',
      subtitle: '/home/u/Music',
      badge: 'MP3',
      filePath: '/home/u/Music/acemusic.mp3',
    ),
    const OmniLauncherEntry(
      id: 'f4',
      mode: OmniLauncherMode.files,
      title: 'ARCHITECTURE.md',
      subtitle: '/home/u/repo',
      badge: 'MD',
      filePath: '/home/u/repo/ARCHITECTURE.md',
    ),
    const OmniLauncherEntry(
      id: 'f5',
      mode: OmniLauncherMode.files,
      title: 'main.dart',
      subtitle: '/home/u/repo',
      badge: 'DART',
      filePath: '/home/u/repo/main.dart',
    ),
  ];
  final availFileChips = availableSpotlightFileFilters(fileSamples);
  _expect(
    availFileChips.length == 4 &&
        availFileChips.first == 'folder' &&
        availFileChips.contains('audio') &&
        availFileChips.contains('doc') &&
        availFileChips.contains('code') &&
        !availFileChips.contains('pdf'),
    'availableSpotlightFileFilters returns present buckets sorted by frequency ($availFileChips)',
  );
  _expect(
    matchesSpotlightFileFilter(fileSamples[0], 'folder') &&
        !matchesSpotlightFileFilter(fileSamples[2], 'folder') &&
        matchesSpotlightFileFilter(fileSamples[2], 'audio') &&
        matchesSpotlightFileFilter(fileSamples[3], 'doc') &&
        matchesSpotlightFileFilter(fileSamples[4], 'code') &&
        matchesSpotlightFileFilter(fileSamples[4], 'all') &&
        spotlightFileFilterLabel('folder', zh: true) == '文件夹' &&
        spotlightFileFilterLabel('audio', zh: true) == '音频',
    'matchesSpotlightFileFilter and spotlightFileFilterLabel classify accurately',
  );

  print('PASS: omni_spotlight_logic_test');
}
