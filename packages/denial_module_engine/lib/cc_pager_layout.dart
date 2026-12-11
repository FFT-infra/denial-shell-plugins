/// Pure-Dart multi-page Control Center layout partitioning, tile visual skins,
/// and per-tile inline configuration option schemas.
///
/// Kept 100% free of Flutter imports so unit tests run directly under `dart`.
library;

import 'kit_options.dart';

/// Native visual skin identifier applied to a preset's editable tile grid.
enum CcTileVisualSkin {
  liquidGlass,
  fluent,
  bento,
  noctalia,
  flat,
  plasma,
  gnome,
  cosmic,
  terminal,
  material;

  static const Map<String, CcTileVisualSkin> _aliases = <String, CcTileVisualSkin>{
    'liquidglass': CcTileVisualSkin.liquidGlass,
    'liquid_glass': CcTileVisualSkin.liquidGlass,
    'glass': CcTileVisualSkin.liquidGlass,
    'mac': CcTileVisualSkin.liquidGlass,
    'denial': CcTileVisualSkin.liquidGlass,
    'fluent': CcTileVisualSkin.fluent,
    'windows': CcTileVisualSkin.fluent,
    'tile': CcTileVisualSkin.fluent,
    'bento': CcTileVisualSkin.bento,
    'dms': CcTileVisualSkin.bento,
    'pill': CcTileVisualSkin.bento,
    'noctalia': CcTileVisualSkin.noctalia,
    'flat': CcTileVisualSkin.flat,
    'cutefish': CcTileVisualSkin.flat,
    'plasma': CcTileVisualSkin.plasma,
    'breeze': CcTileVisualSkin.plasma,
    'gnome': CcTileVisualSkin.gnome,
    'adwaita': CcTileVisualSkin.gnome,
    'cosmic': CcTileVisualSkin.cosmic,
    'terminal': CcTileVisualSkin.terminal,
    'omarchy': CcTileVisualSkin.terminal,
    'hyprpanel': CcTileVisualSkin.terminal,
    'material': CcTileVisualSkin.material,
    'm3': CcTileVisualSkin.material,
    'caelestia': CcTileVisualSkin.material,
  };

  static CcTileVisualSkin parse(Object? raw, {CcTileVisualSkin fallback = CcTileVisualSkin.liquidGlass}) {
    if (raw is CcTileVisualSkin) return raw;
    return raw is String ? (_aliases[raw.trim().toLowerCase()] ?? fallback) : fallback;
  }
}

/// Pure pagination & group splitter for Control Center `controls` lists.
class CcTilePagePartition {
  const CcTilePagePartition._();

  static const String pageBreakPrefix = 'pageBreak';

  static bool isPageBreakMarker(String id) {
    final t = id.trim();
    return t == pageBreakPrefix || t.startsWith('$pageBreakPrefix:') || t.startsWith('$pageBreakPrefix#') || t.startsWith('${pageBreakPrefix}_');
  }

  static String nextPageBreakMarker(Iterable<String> existing) {
    final used = existing.toSet();
    if (!used.contains(pageBreakPrefix)) return pageBreakPrefix;
    var index = 2;
    while (used.contains('$pageBreakPrefix:$index')) {
      index++;
    }
    return '$pageBreakPrefix:$index';
  }

  static List<List<String>> splitPages(
    List<String> order, {
    int? maxItemsPerPage,
    bool keepEmptyExplicitPages = false,
  }) {
    final segments = <List<String>>[<String>[]];
    var sawMarker = false;
    for (final raw in order) {
      if (isPageBreakMarker(raw)) {
        sawMarker = true;
        if (keepEmptyExplicitPages || segments.last.isNotEmpty) segments.add(<String>[]);
        continue;
      }
      final id = raw.trim();
      if (id.isNotEmpty) segments.last.add(id);
    }
    if (!keepEmptyExplicitPages) {
      segments.removeWhere((p) => p.isEmpty);
    } else if (sawMarker && segments.length > 1 && segments.first.isEmpty && order.isNotEmpty && isPageBreakMarker(order.first)) {
      segments.removeAt(0);
    }
    if (segments.isEmpty) return <List<String>>[<String>[]];
    final cap = maxItemsPerPage;
    if (cap == null || cap <= 0) return <List<String>>[for (final s in segments) List<String>.of(s)];
    final out = <List<String>>[];
    for (final seg in segments) {
      if (seg.isEmpty) {
        if (keepEmptyExplicitPages) out.add(<String>[]);
        continue;
      }
      for (var i = 0; i < seg.length; i += cap) {
        out.add(List<String>.of(seg.sublist(i, i + cap < seg.length ? i + cap : seg.length)));
      }
    }
    return out.isEmpty ? <List<String>>[<String>[]] : out;
  }

  static int pageCount(List<String> order, {int? maxItemsPerPage, bool keepEmptyExplicitPages = false}) =>
      splitPages(order, maxItemsPerPage: maxItemsPerPage, keepEmptyExplicitPages: keepEmptyExplicitPages).length;

  static int pageOfTile(
    List<String> order,
    String tileId, {
    int? maxItemsPerPage,
    bool keepEmptyExplicitPages = false,
  }) {
    final pages = splitPages(order, maxItemsPerPage: maxItemsPerPage, keepEmptyExplicitPages: keepEmptyExplicitPages);
    for (var i = 0; i < pages.length; i++) {
      if (pages[i].contains(tileId)) return i;
    }
    return -1;
  }

  /// Flattens [pages] into a flat order list separated by unique page-break
  /// markers (`pageBreak`, `pageBreak:2`, ...).
  static List<String> flattenPages(
    List<List<String>> pages, {
    bool dropEmptyPages = false,
  }) {
    final cleaned = <List<String>>[];
    for (final page in pages) {
      final items = <String>[
        for (final id in page)
          if (!isPageBreakMarker(id) && id.trim().isNotEmpty) id.trim(),
      ];
      if (!dropEmptyPages || items.isNotEmpty) {
        cleaned.add(items);
      }
    }
    if (cleaned.isEmpty) return const <String>[];
    final out = <String>[];
    for (var i = 0; i < cleaned.length; i++) {
      if (i > 0) {
        out.add(nextPageBreakMarker(out));
      }
      out.addAll(cleaned[i]);
    }
    return out;
  }

  /// Moves [tileId] to 0-based [targetPage] (creating trailing pages if needed).
  static List<String> moveTileToPage(
    List<String> order,
    String tileId,
    int targetPage, {
    int? maxItemsPerPage,
    int? insertIndex,
  }) {
    if (isPageBreakMarker(tileId) || tileId.trim().isEmpty) return order;
    final pages = splitPages(
      order,
      maxItemsPerPage: maxItemsPerPage,
      keepEmptyExplicitPages: true,
    );
    final safeTarget = targetPage < 0 ? 0 : targetPage;
    for (final page in pages) {
      page.remove(tileId);
    }
    while (pages.length <= safeTarget) {
      pages.add(<String>[]);
    }
    final dest = pages[safeTarget];
    final idx = insertIndex == null
        ? dest.length
        : insertIndex.clamp(0, dest.length);
    dest.insert(idx, tileId);
    return flattenPages(pages);
  }

  /// Inserts a new blank page either after [afterPage] or at the end.
  static List<String> insertPageBreak(
    List<String> order, {
    int? afterPage,
    int? maxItemsPerPage,
  }) {
    final pages = splitPages(
      order,
      maxItemsPerPage: maxItemsPerPage,
      keepEmptyExplicitPages: true,
    );
    if (afterPage == null || afterPage >= pages.length - 1) {
      pages.add(<String>[]);
    } else {
      final insertAt = (afterPage + 1).clamp(1, pages.length);
      pages.insert(insertAt, <String>[]);
    }
    return flattenPages(pages);
  }

  /// Removes leading, trailing, and consecutive empty page-break markers.
  static List<String> removeEmptyPages(
    List<String> order, {
    int? maxItemsPerPage,
  }) => flattenPages(
    splitPages(
      order,
      maxItemsPerPage: maxItemsPerPage,
      keepEmptyExplicitPages: false,
    ),
    dropEmptyPages: true,
  );

  /// Deletes empty page [pageIndex] (or merges its items left/right if occupied).
  static List<String> removePage(
    List<String> order,
    int pageIndex, {
    int? maxItemsPerPage,
  }) {
    final pages = splitPages(
      order,
      maxItemsPerPage: maxItemsPerPage,
      keepEmptyExplicitPages: true,
    );
    if (pages.length <= 1 || pageIndex < 0 || pageIndex >= pages.length) {
      return order;
    }
    final removed = pages.removeAt(pageIndex);
    if (removed.isNotEmpty) {
      final destIdx = pageIndex > 0 ? pageIndex - 1 : 0;
      pages[destIdx].addAll(removed);
    }
    return flattenPages(pages);
  }

  /// Applies an intra-page reorder on [pageIndex] while preserving all other pages
  /// and explicit page-break separators.
  static List<String> reorderWithinPage(
    List<String> order,
    int pageIndex,
    List<String> newPageOrder, {
    int? maxItemsPerPage,
    bool keepEmptyExplicitPages = true,
  }) {
    final pages = splitPages(
      order,
      maxItemsPerPage: maxItemsPerPage,
      keepEmptyExplicitPages: keepEmptyExplicitPages,
    );
    if (pageIndex < 0 || pageIndex >= pages.length) return order;
    final cleaned = <String>[
      for (final id in newPageOrder)
        if (!isPageBreakMarker(id) && id.trim().isNotEmpty) id.trim(),
    ];
    final nextSet = cleaned.toSet();
    pages[pageIndex] = <String>[
      ...cleaned,
      for (final remaining in pages[pageIndex])
        if (!nextSet.contains(remaining)) remaining,
    ];
    return flattenPages(pages);
  }

  /// Removes [tileId] from [order], optionally pruning empty dangling pages.
  static List<String> removeTile(
    List<String> order,
    String tileId, {
    bool pruneEmptyPages = true,
  }) {
    final filtered = <String>[
      for (final id in order)
        if (id != tileId) id,
    ];
    return pruneEmptyPages ? removeEmptyPages(filtered) : filtered;
  }
}

class _TileOptEntry {
  const _TileOptEntry(
    this.option, {
    required this.zhLabel,
    this.zhUnit = '',
    this.zhChoices = const <String, String>{},
  }) : zhDescription = '';

  _TileOptEntry.toggle(
    String key,
    String label,
    this.zhLabel, {
    bool def = false,
    String desc = '',
    String zhDesc = '',
  }) : option = KitPartOption.toggle(
         key: key,
         label: label,
         defaultValue: def,
         description: desc,
       ),
       zhDescription = zhDesc,
       zhUnit = '',
       zhChoices = const <String, String>{};

  final KitPartOption option;
  final String zhLabel;
  final String zhDescription;
  final String zhUnit;
  final Map<String, String> zhChoices;

  KitPartOption localized({required bool chinese}) {
    if (!chinese) return option;
    return KitPartOption(
      key: option.key,
      label: zhLabel,
      kind: option.kind,
      defaultValue: option.defaultValue,
      description: zhDescription.isNotEmpty ? zhDescription : option.description,
      min: option.min,
      max: option.max,
      step: option.step,
      unit: zhUnit.isNotEmpty ? zhUnit : option.unit,
      choices: <KitOptionChoice>[
        for (final c in option.choices)
          KitOptionChoice(value: c.value, label: zhChoices[c.value] ?? c.label),
      ],
      placeholder: option.placeholder,
      maxLength: option.maxLength,
      visibleWhen: option.visibleWhen,
    );
  }
}

/// Catalog of inline configurable `optionsSchema` descriptors per Control Center
/// tile ID (persisted under `barSettings.partOptions['cc.tile.<tileId>']`).
class CcTileOptionSchemaCatalog {
  const CcTileOptionSchemaCatalog._();

  static String canonicalTileId(String tileId) => switch (tileId.trim()) {
    'volume' || 'audio' => 'sound',
    'brightness' => 'display',
    'nightlight' => 'night',
    'dnd' => 'focus',
    'vitals.graph' => 'vitals_graph',
    'vitals.bars' => 'vitals_bars',
    'vitals.rings' => 'vitals_rings',
    'media.waveform' => 'media_waveform',
    _ => tileId.trim(),
  };

  static const _powerChoices = <KitOptionChoice>[
    KitOptionChoice(value: 'powerSave', label: 'Low Power'),
    KitOptionChoice(value: 'balanced', label: 'Balanced'),
    KitOptionChoice(value: 'performance', label: 'Performance'),
  ];

  static const _powerZh = <String, String>{
    'powerSave': '节能',
    'balanced': '平衡',
    'performance': '高性能',
  };

  static const List<_TileOptEntry> _powerEntries = <_TileOptEntry>[
    _TileOptEntry(
      KitPartOption.choice(
        key: 'defaultProfile',
        label: 'Default Profile',
        defaultValue: 'balanced',
        choices: _powerChoices,
      ),
      zhLabel: '默认电源方案',
      zhChoices: _powerZh,
    ),
  ];

  static final Map<String, List<_TileOptEntry>> _entries = <String, List<_TileOptEntry>>{
    'wifi': <_TileOptEntry>[
      _TileOptEntry.toggle('showSsid', 'Show Network Name', '显示网络名称', def: true, desc: 'Display connected Wi-Fi SSID', zhDesc: '在副标题显示当前 Wi-Fi SSID'),
      _TileOptEntry.toggle('showSpeed', 'Show Link Speed', '显示连接速率状态'),
      _TileOptEntry(KitPartOption.choice(key: 'tapAction', label: 'Primary Click', defaultValue: 'toggle', choices: <KitOptionChoice>[KitOptionChoice(value: 'toggle', label: 'Toggle'), KitOptionChoice(value: 'subpage', label: 'Networks')]), zhLabel: '点击磁贴动作', zhChoices: <String, String>{'toggle': '切换开关', 'subpage': '网络列表'}),
    ],
    'bluetooth': <_TileOptEntry>[
      _TileOptEntry.toggle('showDeviceName', 'Show Device Name', '显示已连接设备名', def: true),
      _TileOptEntry.toggle('showBattery', 'Show Device Battery', '显示设备电量', def: true),
    ],
    'sound': <_TileOptEntry>[
      _TileOptEntry.toggle('showPercentage', 'Show Percentage', '显示音量百分比', def: true),
      _TileOptEntry(KitPartOption.intRange(key: 'scrollStep', label: 'Scroll Wheel Step', defaultValue: 5, min: 1, max: 20, step: 1, unit: '%'), zhLabel: '滚轮调节步长'),
      _TileOptEntry.toggle('showOutputIcon', 'Show Output Icon', '显示输出设备图标', def: true),
    ],
    'display': <_TileOptEntry>[
      _TileOptEntry.toggle('showPercentage', 'Show Percentage', '显示亮度百分比', def: true),
      _TileOptEntry.toggle('nightlightQuickToggle', 'Night Light Quick Toggle', '夜览快捷开关'),
    ],
    'media': <_TileOptEntry>[
      _TileOptEntry(KitPartOption.choice(key: 'visualStyle', label: 'Card Style', defaultValue: 'classic', choices: <KitOptionChoice>[KitOptionChoice(value: 'classic', label: 'Classic'), KitOptionChoice(value: 'waveform', label: 'Waveform')]), zhLabel: '卡片样式', zhChoices: <String, String>{'classic': '经典封面', 'waveform': '波形进度'}),
      _TileOptEntry.toggle('showAlbumArt', 'Show Album Art', '显示专辑封面', def: true),
      _TileOptEntry.toggle('showLyrics', 'Show Inline Lyrics', '显示歌词摘要'),
      _TileOptEntry.toggle('showPlayerSwitch', 'Show Player Switcher', '显示播放器切换', def: true),
    ],
    'media_waveform': <_TileOptEntry>[
      _TileOptEntry.toggle('showWaveform', 'Show Waveform Strip', '显示波形进度条', def: true),
      _TileOptEntry.toggle('showProgressRing', 'Show Artwork Ring', '显示封面进度环', def: true),
    ],
    'powermode': _powerEntries,
    'power': _powerEntries,
    'battery': <_TileOptEntry>[
      _TileOptEntry.toggle('showWattage', 'Show Power Wattage', '显示充电功率'),
      _TileOptEntry.toggle('showRemainingTime', 'Show Remaining Time', '显示剩余时间', def: true),
    ],
    'focus': <_TileOptEntry>[
      _TileOptEntry(KitPartOption.choice(key: 'defaultDuration', label: 'Timed Focus Duration', defaultValue: '60', choices: <KitOptionChoice>[KitOptionChoice(value: '0', label: 'Manual'), KitOptionChoice(value: '30', label: '30m'), KitOptionChoice(value: '60', label: '1h'), KitOptionChoice(value: '120', label: '2h')]), zhLabel: '默认专注时长', zhChoices: <String, String>{'0': '手动', '30': '30分钟', '60': '1小时', '120': '2小时'}),
    ],
    'weather': <_TileOptEntry>[
      _TileOptEntry(KitPartOption.text(key: 'weatherCity', label: 'City', defaultValue: '', placeholder: 'Auto / Beijing'), zhLabel: '城市名称'),
      _TileOptEntry(KitPartOption.choice(key: 'weatherUnit', label: 'Temperature Unit', defaultValue: 'c', choices: <KitOptionChoice>[KitOptionChoice(value: 'c', label: 'Celsius (C)'), KitOptionChoice(value: 'f', label: 'Fahrenheit (F)')]), zhLabel: '温度单位', zhChoices: <String, String>{'c': '摄氏度 (C)', 'f': '华氏度 (F)'}),
    ],
    'vitals': <_TileOptEntry>[
      _TileOptEntry(KitPartOption.choice(key: 'visualStyle', label: 'Visual Style', defaultValue: 'auto', choices: <KitOptionChoice>[KitOptionChoice(value: 'auto', label: 'Auto'), KitOptionChoice(value: 'summary', label: 'Summary'), KitOptionChoice(value: 'graph', label: 'Graph'), KitOptionChoice(value: 'bars', label: 'Bars'), KitOptionChoice(value: 'rings', label: 'Rings')]), zhLabel: '展示样式', zhChoices: <String, String>{'auto': '自动', 'summary': '摘要', 'graph': '折线图', 'bars': '负载条', 'rings': '环形仪表'}),
      _TileOptEntry(KitPartOption.multiChoice(key: 'metrics', label: 'Visible Metrics', defaultValue: <String>['cpu', 'ram'], choices: <KitOptionChoice>[KitOptionChoice(value: 'cpu', label: 'CPU'), KitOptionChoice(value: 'ram', label: 'RAM'), KitOptionChoice(value: 'temp', label: 'Temp'), KitOptionChoice(value: 'disk', label: 'Disk')]), zhLabel: '显示监测指标', zhChoices: <String, String>{'cpu': 'CPU', 'ram': '内存', 'temp': '温度', 'disk': '磁盘'}),
      _TileOptEntry.toggle('showPercentage', 'Show Usage Percentage', '显示占用百分比', def: true),
    ],
    'vitals_graph': <_TileOptEntry>[
      _TileOptEntry.toggle('showTemp', 'Show Temperature', '显示核心温度', def: true),
    ],
    'caffeine': <_TileOptEntry>[
      _TileOptEntry(KitPartOption.choice(key: 'defaultDuration', label: 'Keep Awake Duration', defaultValue: '0', choices: <KitOptionChoice>[KitOptionChoice(value: '0', label: 'Unlimited'), KitOptionChoice(value: '30', label: '30m'), KitOptionChoice(value: '60', label: '1h')]), zhLabel: '默认防休眠时长', zhChoices: <String, String>{'0': '一直唤醒', '30': '30分钟', '60': '1小时'}),
    ],
    'timer': <_TileOptEntry>[
      _TileOptEntry(KitPartOption.intRange(key: 'defaultMinutes', label: 'Quick Countdown', defaultValue: 5, min: 1, max: 60, step: 1, unit: 'min'), zhLabel: '快捷倒计时分钟数', zhUnit: '分钟'),
    ],
    'night': <_TileOptEntry>[
      _TileOptEntry(KitPartOption.intRange(key: 'warmthKelvin', label: 'Color Temperature', defaultValue: 4000, min: 2700, max: 6500, step: 100, unit: 'K'), zhLabel: '暖色色温'),
    ],
    'vpn': <_TileOptEntry>[
      _TileOptEntry.toggle('showProfileName', 'Show Active Profile Name', '显示已连接节点名', def: true),
    ],
  };

  static final List<_TileOptEntry> _fallbackEntries = <_TileOptEntry>[
    _TileOptEntry.toggle('showDetail', 'Show Status Detail', '显示状态副标题', def: true),
  ];

  static bool hasCustomSchema(String tileId) =>
      _entries.containsKey(canonicalTileId(tileId));

  /// Returns configurable options for [tileId] (localized when [chinese]).
  static List<KitPartOption> schemaFor(String tileId, {bool chinese = false}) {
    final list = _entries[canonicalTileId(tileId)] ?? _fallbackEntries;
    return List<KitPartOption>.unmodifiable(<KitPartOption>[
      for (final entry in list) entry.localized(chinese: chinese),
    ]);
  }

  /// Returns default option values for [tileId].
  static Map<String, Object?> defaultsFor(String tileId) =>
      resolveKitOptions(schemaFor(tileId), const <String, Object?>{}, null);

  /// Resolves effective options for [tileId] merging persisted [overrides].
  static Map<String, Object?> resolve(
    String tileId,
    Map<String, Object?>? overrides,
  ) => resolveKitOptions(schemaFor(tileId), defaultsFor(tileId), overrides);
}
