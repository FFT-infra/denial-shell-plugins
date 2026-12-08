import 'package:denial_design/kit_settings_order.dart';

typedef _Page = ({String id, int order});

void _expect(bool ok, String what) {
  if (!ok) throw StateError(what);
}

String _ids(Iterable<_Page> pages) => pages.map((page) => page.id).join(',');

void main() {
  int orderOf(_Page page) => page.order;
  String idOf(_Page page) => page.id;

  // Lowest order first, whichever plugin registered first.
  final dockFirst = <_Page>[
    (id: 'dock.visibility', order: 200),
    (id: 'dock.layout', order: 260),
    (id: 'bar.appearance', order: 100),
    (id: 'bar.layout', order: 110),
  ];
  _expect(
    _ids(kitOrderPages(dockFirst, orderOf: orderOf)) ==
        'bar.appearance,bar.layout,dock.visibility,dock.layout',
    'sorted by order: ${_ids(kitOrderPages(dockFirst, orderOf: orderOf))}',
  );
  // The same order keeps the order of registration.
  final ties = <_Page>[
    (id: 'b', order: 5),
    (id: 'a', order: 5),
    (id: 'c', order: 1),
    (id: 'd', order: 5),
  ];
  _expect(
    _ids(kitOrderPages(ties, orderOf: orderOf)) == 'c,b,a,d',
    'ties keep their order',
  );
  _expect(kitOrderPages(<_Page>[], orderOf: orderOf).isEmpty, 'none is none');
  _expect(_ids(dockFirst).startsWith('dock.visibility'), 'the input is kept');

  // Finding the page to open.
  const ids = <String>['bar.appearance', 'bar.layout', 'dock.visibility'];
  _expect(kitPageIndex(ids, 'bar.layout') == 1, 'an exact id');
  _expect(kitPageIndex(ids, 'dock') == 2, "a plugin's first page");
  _expect(kitPageIndex(ids, 'bar') == 0, "the bar's first page");
  _expect(kitPageIndex(ids, 'dock.gone') == 0, 'a missing page');
  _expect(kitPageIndex(ids, null) == 0, 'no wish');
  _expect(kitPageIndex(const <String>[], 'dock') == 0, 'no pages');
  // With only the dock running its pages are all there is.
  _expect(
    kitPageIndex(const <String>['dock.visibility', 'dock.layout'], 'bar') == 0,
    'a plugin that is not running',
  );

  // Extensible settings groups & unknown group IDs.
  _expect(kitSettingsGroupId('bar.layout') == 'bar', 'prefix extracted');
  _expect(
    kitSettingsGroupId('standalone') == 'standalone',
    'id without dot preserved as group id',
  );
  _expect(
    kitSettingsGroupId('bar.look', groupId: 'shell') == 'shell',
    'explicit groupId overrides prefix',
  );
  _expect(
    kitSettingsGroupId('custom.page', groupId: 'extensions') == 'extensions',
    'unknown explicit groupId preserved',
  );

  final groups = KitSettingsGroupRegistry();
  _expect(groups.labelFor('bar') == 'Menu Bar', 'built-in bar label');
  _expect(groups.labelFor('dock') == 'Dock', 'built-in dock label');
  _expect(groups.labelFor('shell') == 'General', 'built-in shell label');
  _expect(
    groups.labelFor('mystery_plugin') == 'mystery_plugin',
    'unknown group id preserved verbatim',
  );
  groups.register('launcher', label: 'Launcher', order: 150);
  _expect(groups.labelFor('launcher') == 'Launcher', 'custom group registered');
  _expect(groups.orderFor('launcher') == 150, 'custom group order stored');
  _expect(
    kitPageIndex(
          const <String>['bar.items', 'custom.search'],
          'launcher',
          groupOf: (id) => id == 'custom.search' ? 'launcher' : 'bar',
        ) ==
        1,
    'kitPageIndex resolves explicit custom groupOf',
  );

  // Registering: new ids are added, known ids are replaced in place.
  final pages = <_Page>[(id: 'a', order: 1), (id: 'b', order: 2)];
  final same = pages[0];
  _expect(
    !kitMergePages(pages, <_Page>[same], idOf: idOf),
    'the same page again changes nothing',
  );
  // Records with equal fields are not identical objects in general, so a
  // rebuilt page counts as a change and takes the old one's place.
  kitMergePages(
    pages,
    <_Page>[(id: 'a', order: 9), (id: 'c', order: 0)],
    idOf: idOf,
  );
  _expect(_ids(pages) == 'a,b,c', 'replaced in place, added at the end');
  _expect(pages[0].order == 9, 'the new page took the place');
  _expect(
    _ids(kitOrderPages(pages, orderOf: orderOf)) == 'c,b,a',
    'and the order follows',
  );

  // Filtering pages by query against title, group, and keywords.
  final searchable =
      <({String id, String title, String group, List<String> kw})>[
        (
          id: 'bar.look',
          title: 'Look Editor',
          group: 'Shell',
          kw: ['blur', '外观'],
        ),
        (
          id: 'bar.items',
          title: 'Menu Bar Items',
          group: 'Menu Bar',
          kw: ['tray', '托盘'],
        ),
        (
          id: 'dock.layout',
          title: 'Dock: Layout',
          group: 'Dock',
          kw: ['trash', '废纸篓'],
        ),
      ];
  _expect(
    kitFilterPages(
          searchable,
          '',
          titleOf: (p) => p.title,
          groupOf: (p) => p.group,
          keywordsOf: (p) => p.kw,
        ).length ==
        3,
    'empty query keeps all pages',
  );
  _expect(
    kitFilterPages(
          searchable,
          'tray bar',
          titleOf: (p) => p.title,
          groupOf: (p) => p.group,
          keywordsOf: (p) => p.kw,
        ).single.id ==
        'bar.items',
    'multi-term query matches keywords and group',
  );
  _expect(
    kitFilterPages(
          searchable,
          '废纸篓',
          titleOf: (p) => p.title,
          groupOf: (p) => p.group,
          keywordsOf: (p) => p.kw,
        ).single.id ==
        'dock.layout',
    'chinese keyword matches',
  );

  // 8 canonical hubs & 3 groups ordering.
  _expect(
    kitCanonicalSettingsHubIds.length == 8,
    '8 canonical hubs defined',
  );
  final hubEntries = <({String id, int order, String group})>[
    (id: 'shell.extensions', order: 210, group: 'tools'),
    (id: 'shell.dock', order: 130, group: 'appearance'),
    (id: 'shell.home', order: 100, group: 'appearance'),
    (id: 'shell.system', order: 200, group: 'tools'),
    (id: 'shell.notifications', order: 150, group: 'interaction'),
    (id: 'shell.bar', order: 120, group: 'appearance'),
    (id: 'shell.displays_windows', order: 140, group: 'interaction'),
    (id: 'shell.appearance', order: 110, group: 'appearance'),
  ];
  final orderedHubs = kitOrderPages(hubEntries, orderOf: (h) => h.order);
  _expect(
    orderedHubs.map((h) => h.id).join(',') ==
        kitCanonicalSettingsHubIds.join(','),
    '8 hubs sort in exact canonical order',
  );
  _expect(
    groups.labelFor('appearance') == 'Appearance & Desktop',
    'appearance group label',
  );
  _expect(
    groups.labelFor('interaction') == 'Displays & Interaction',
    'interaction group label',
  );
  _expect(
    groups.labelFor('tools') == 'Tools & Extensions',
    'tools group label',
  );
  _expect(groups.labelFor('desktop') == 'Desktop', 'legacy desktop group label');
  _expect(
    groups.labelFor('system') == 'Extensions & System',
    'legacy system group label',
  );

  // All legacy + new page aliases + tab aliases + #tab deep links.
  const expectedAliases = <String, (String, String)>{
    'shell.presets': ('shell.home', 'gallery'),
    'bar.appearance': ('shell.appearance', 'material'),
    'bar.look': ('shell.appearance', 'material'),
    'bar.surfaces': ('shell.bar', 'surfaces'),
    'bar.layout': ('shell.bar', 'layout'),
    'bar.items': ('shell.bar', 'items'),
    'bar.clock': ('shell.bar', 'items'),
    'bar.island': ('shell.bar', 'island'),
    'bar.workspaces': ('shell.bar', 'island'),
    'dock.behavior': ('shell.dock', 'behavior'),
    'dock.visibility': ('shell.dock', 'behavior'),
    'dock.clicks': ('shell.dock', 'behavior'),
    'dock.windows': ('shell.dock', 'behavior'),
    'dock.style': ('shell.dock', 'style'),
    'dock.appearance': ('shell.dock', 'style'),
    'dock.backplate': ('shell.dock', 'style'),
    'dock.markers': ('shell.dock', 'style'),
    'dock.content': ('shell.dock', 'content'),
    'dock.layout': ('shell.dock', 'content'),
    'dock.folders': ('shell.dock', 'content'),
    'shell.displays': ('shell.displays_windows', 'layout'),
    'shell.window_rules': ('shell.displays_windows', 'windows'),
    'shell.hot_corners': ('shell.displays_windows', 'corners'),
    'shell.control_center': ('shell.notifications', 'tiles'),
    'shell.dnd': ('shell.notifications', 'rules'),
    'shell.calendar_subscriptions': ('shell.notifications', 'calendar'),
    'shell.scripts': ('shell.extensions', 'packs'),
    'shell.modules': ('shell.extensions', 'studio'),
    'shell.automation': ('shell.system', 'automation'),
  };
  for (final entry in expectedAliases.entries) {
    final target = kitResolveSettingsTarget(entry.key);
    _expect(
      target != null &&
          target.pageId == entry.value.$1 &&
          target.tabId == entry.value.$2,
      'alias ${entry.key} -> ${entry.value.$1}#${entry.value.$2}',
    );
    final idx = kitPageIndex(kitCanonicalSettingsHubIds, entry.key);
    _expect(
      idx == kitCanonicalSettingsHubIds.indexOf(entry.value.$1),
      'kitPageIndex resolves ${entry.key} to ${entry.value.$1}',
    );
  }
  final hashTarget = kitResolveSettingsTarget(
    'shell.appearance#templates',
    focusId: 'kitty',
  );
  _expect(
    hashTarget != null &&
        hashTarget.pageId == 'shell.appearance' &&
        hashTarget.tabId == 'templates' &&
        hashTarget.focusId == 'kitty',
    '#tab and focusId deep link resolves cleanly',
  );
  final overrideTab = kitResolveSettingsTarget('bar.look', tab: 'motion');
  _expect(
    overrideTab?.pageId == 'shell.appearance' && overrideTab?.tabId == 'motion',
    'explicit tab overrides alias default tab',
  );

  // Pure-Dart declarative search matching & tab routing.
  final hubsWithItems = <
    ({String id, String title, String group, List<KitSettingsSearchItem> items})
  >[
    (
      id: 'shell.appearance',
      title: 'Appearance & Theme',
      group: 'Desktop',
      items: const <KitSettingsSearchItem>[
        KitSettingsSearchItem(
          label: '13-App Theme Templates',
          zhLabel: '应用主题模板',
          section: 'Templates',
          zhSection: '应用主题模板',
          tabId: 'templates',
          focusId: 'palette.templates',
          keywords: <String>['kitty', 'gtk4', 'gsettings', 'symlink'],
        ),
        KitSettingsSearchItem(
          label: 'Liquid Glass Optics',
          zhLabel: '液态玻璃光学参数',
          section: 'Material',
          zhSection: '视觉与材质',
          tabId: 'material',
          keywords: <String>['frost', 'refraction', 'blur'],
        ),
      ],
    ),
    (
      id: 'shell.system',
      title: 'System & Automation',
      group: 'Extensions & System',
      items: const <KitSettingsSearchItem>[
        KitSettingsSearchItem(
          label: 'Night Light Color Temperature',
          zhLabel: '护眼夜览色温',
          section: 'Display',
          zhSection: '护眼与显示',
          tabId: 'display',
          focusId: 'night_light',
          keywords: <String>['kelvin', 'gamma', 'contrast', 'lut'],
        ),
      ],
    ),
  ];

  final kittyHits = kitSearchSettingsItems(
    hubsWithItems,
    'kitty',
    idOf: (h) => h.id,
    titleOf: (h) => h.title,
    groupOf: (h) => h.group,
    searchItemsOf: (h) => h.items,
  );
  _expect(
    kittyHits.length == 1 &&
        kittyHits.first.pageId == 'shell.appearance' &&
        kittyHits.first.item.tabId == 'templates' &&
        kittyHits.first.item.focusId == 'palette.templates',
    'declarative search routes kitty to shell.appearance#templates',
  );

  final zhNightHits = kitSearchSettingsItems(
    hubsWithItems,
    '夜览',
    idOf: (h) => h.id,
    titleOf: (h) => h.title,
    groupOf: (h) => h.group,
    searchItemsOf: (h) => h.items,
  );
  _expect(
    zhNightHits.length == 1 &&
        zhNightHits.first.pageId == 'shell.system' &&
        zhNightHits.first.item.tabId == 'display',
    'Chinese declarative search routes 夜览 to shell.system#display',
  );

  final bestOnAppearance = kitBestSearchMatchForPage(
    hubsWithItems.first.items,
    'refraction',
  );
  _expect(
    bestOnAppearance != null && bestOnAppearance.tabId == 'material',
    'best match on page picks matching sub-tab',
  );
}
