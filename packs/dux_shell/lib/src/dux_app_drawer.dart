import 'dart:async';

import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_store.dart' show kitStore;
import 'package:denial_flutter_sdk/models.dart' show DenialWindow;
import 'package:denial_flutter_sdk/services.dart'
    show LaunchableApplication, ShellServices;
import 'package:denial_flutter_sdk/state.dart' show shellControllerProvider;
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellActionEnvelope, shellActions;
import 'package:denial_module_engine/shell_pack_ui_sdk.dart'
    show KitModPanelScope, ShellSurfaceHostScope;
import 'package:denial_module_engine/shell_surface_runtime.dart'
    show shellSurfaceRuntime;
import 'package:flutter/services.dart' show KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dux_theme.dart';

/// One row of the drawer catalog: a launchable app plus any live window.
class _DuxDrawerEntry {
  const _DuxDrawerEntry({
    required this.launchId,
    required this.appId,
    required this.name,
    required this.category,
    this.windowId,
  });

  final String launchId;
  final String appId;
  final String name;
  final String category;
  final int? windowId;

  bool get running => windowId != null;
}

/// 1:1 translation of `Modules/AppDrawer/AppDrawerPopout.qml` and
/// `ARCHIVE/.../app_drawer.js` as a native 120Hz panel.
///
/// M3 rounded search pill, category filter chips, grid/list switch with the
/// exact 4-column 96px tiles, running-app dots, keyboard navigation, and
/// one-click launch or focus. Bound to `dux.launcher` in `launcherPanel`.
class DuxAppDrawerPanel extends ConsumerStatefulWidget {
  const DuxAppDrawerPanel({
    required this.services,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;

  @override
  ConsumerState<DuxAppDrawerPanel> createState() => _DuxAppDrawerPanelState();
}

class _DuxAppDrawerPanelState extends ConsumerState<DuxAppDrawerPanel> {
  static const List<(String, String, String)> _categories = <(
    String,
    String,
    String,
  )>[
    ('all', '全部', 'All'),
    ('running', '运行中', 'Running'),
    ('dev', '开发', 'Dev'),
    ('net', '网络', 'Net'),
    ('media', '媒体', 'Media'),
    ('system', '系统', 'System'),
    ('other', '其他', 'Other'),
  ];

  static const List<String> _devKeys = <String>[
    'code',
    'terminal',
    'kitty',
    'alacritty',
    'wezterm',
    'konsole',
    'vim',
    'neovim',
    'android',
    'intellij',
    'idea',
    'git',
    'docker',
    'postman',
  ];
  static const List<String> _netKeys = <String>[
    'firefox',
    'chromium',
    'chrome',
    'browser',
    'mail',
    'thunderbird',
    'telegram',
    'discord',
    'slack',
    'signal',
    'element',
    'whatsapp',
    'zoom',
  ];
  static const List<String> _mediaKeys = <String>[
    'mpv',
    'vlc',
    'spotify',
    'music',
    'player',
    'obs',
    'kdenlive',
    'audacity',
    'gimp',
    'photo',
    'image',
    'camera',
  ];
  static const List<String> _systemKeys = <String>[
    'settings',
    'control',
    'files',
    'nautilus',
    'dolphin',
    'thunar',
    'system',
    'monitor',
    'archive',
    'calculator',
    'software',
  ];

  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode(debugLabel: 'dux_drawer_search');
  final FocusNode _rootFocus = FocusNode(debugLabel: 'dux_drawer_root');
  final ScrollController _scroll = ScrollController();
  String _query = '';
  String _category = 'all';
  late bool _grid = kitStore.read()['duxDrawerGrid'] != false;
  int _selected = 0;

  @override
  void initState() {
    super.initState();
    _searchFocus.onKeyEvent = _handleKey;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _consumePendingQuery();
      _searchFocus.requestFocus();
    });
  }

  void _consumePendingQuery() {
    final panelScope = KitModPanelScope.of(context);
    final surfaceScope = ShellSurfaceHostScope.maybeOf(context);
    final outName =
        panelScope.output?.name ?? surfaceScope?.output.name ?? '';
    final surfaceId =
        panelScope.surfaceId ?? surfaceScope?.surface.id ?? '';
    if (outName.isEmpty || surfaceId.isEmpty) return;
    final state = shellSurfaceRuntime.localState(outName, surfaceId);
    final rawQuery = state['query']?.toString();
    if (rawQuery != null && rawQuery.isNotEmpty) {
      _search.value = TextEditingValue(
        text: rawQuery,
        selection: TextSelection.collapsed(offset: rawQuery.length),
      );
      setState(() {
        _query = rawQuery;
        _selected = 0;
      });
      shellSurfaceRuntime.setLocalState(outName, surfaceId, 'query', null);
    }
  }

  @override
  void dispose() {
    _searchFocus.onKeyEvent = null;
    _search.dispose();
    _searchFocus.dispose();
    _rootFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _dispatch(String id, [Map<String, Object?> params = const {}]) {
    unawaited(
      shellActions.dispatch(ShellActionEnvelope(id: id, params: params)),
    );
  }

  String _categoryOf(String appId, String name) {
    final hay = '${appId.toLowerCase()} ${name.toLowerCase()}';
    bool has(List<String> keys) => keys.any(hay.contains);
    if (has(_devKeys)) return 'dev';
    if (has(_netKeys)) return 'net';
    if (has(_mediaKeys)) return 'media';
    if (has(_systemKeys)) return 'system';
    return 'other';
  }

  List<_DuxDrawerEntry> _buildCatalog(
    List<LaunchableApplication> apps,
    List<DenialWindow> windows,
  ) {
    final byAppId = <String, LaunchableApplication>{};
    for (final app in apps) {
      byAppId[app.appId] = app;
    }
    final entries = <_DuxDrawerEntry>[];
    final seen = <String>{};
    for (final win in windows) {
      final appId = win.appId.trim();
      if (appId.isEmpty || !seen.add(appId)) continue;
      final catalog = byAppId[appId];
      final name = catalog?.name ?? appId;
      entries.add(
        _DuxDrawerEntry(
          launchId: catalog?.id ?? appId,
          appId: appId,
          name: name,
          category: _categoryOf(appId, name),
          windowId: win.windowId,
        ),
      );
    }
    for (final app in apps) {
      if (!seen.add(app.appId)) continue;
      entries.add(
        _DuxDrawerEntry(
          launchId: app.id,
          appId: app.appId,
          name: app.name,
          category: _categoryOf(app.appId, app.name),
        ),
      );
    }
    entries.sort((a, b) {
      if (a.running != b.running) return a.running ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return entries;
  }

  List<_DuxDrawerEntry> _filtered(List<_DuxDrawerEntry> catalog) {
    final q = _query.trim().toLowerCase();
    return <_DuxDrawerEntry>[
      for (final entry in catalog)
        if ((_category == 'all' ||
                (_category == 'running'
                    ? entry.running
                    : entry.category == _category)) &&
            (q.isEmpty ||
                entry.name.toLowerCase().contains(q) ||
                entry.appId.toLowerCase().contains(q)))
          entry,
    ];
  }

  void _launch(_DuxDrawerEntry entry) {
    final windowId = entry.windowId;
    if (windowId != null) {
      widget.services.activateWindow(windowId);
    } else {
      unawaited(widget.services.launchApplication(entry.launchId));
    }
    _dispatch('surface.close');
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _dispatch('surface.close');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      setState(() => _selected += 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      setState(() => _selected -= 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      final catalog = _buildCatalog(
        ref.read(widget.services.applications),
        ref.read(shellControllerProvider).openAppWindows,
      );
      final list = _filtered(catalog);
      if (list.isNotEmpty) {
        _launch(list[_selected.clamp(0, list.length - 1)]);
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final apps = ref.watch(widget.services.applications);
    final windows = ref.watch(
      shellControllerProvider.select((s) => s.openAppWindows),
    );
    final catalog = _buildCatalog(apps, windows);
    final filtered = _filtered(catalog);
    final selected = filtered.isEmpty
        ? 0
        : _selected.clamp(0, filtered.length - 1);

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth < 360 ? 3 : 4;
        return Focus(
          focusNode: _rootFocus,
          onKeyEvent: _handleKey,
          child: DuxPopoutSurface(
            radius: 24,
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _buildHeader(context, zh),
                const SizedBox(height: 10),
                _buildCategories(context, zh),
                const SizedBox(height: 10),
                if (filtered.isEmpty)
                  _buildEmpty(context, zh)
                else if (_grid)
                  _buildGrid(context, filtered, selected, columns)
                else
                  _buildList(context, filtered, selected, zh),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context, bool zh) {
    final c = DuxThemeColors.of(context);
    return Row(
      children: <Widget>[
        Expanded(
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: c.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(19),
            ),
            child: Row(
              children: <Widget>[
                BarGlyph(KitIcons.search, size: 13, color: c.textMuted),
                const SizedBox(width: 8),
                Expanded(
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: <Widget>[
                      if (_search.text.isEmpty)
                        Text(
                          zh ? '搜索应用或输入名称...' : 'Search apps or type a name...',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: c.textMuted,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      EditableText(
                        controller: _search,
                        focusNode: _searchFocus,
                        maxLines: 1,
                        autofocus: true,
                        style: TextStyle(fontSize: 12.5, color: c.text),
                        cursorColor: c.primary,
                        backgroundCursorColor: c.textMuted,
                        onChanged: (value) => setState(() {
                          _query = value;
                          _selected = 0;
                        }),
                        onSubmitted: (_) {
                          final list = _filtered(
                            _buildCatalog(
                              ref.read(widget.services.applications),
                              ref.read(shellControllerProvider).openAppWindows,
                            ),
                          );
                          if (list.isNotEmpty) {
                            _launch(list[_selected.clamp(0, list.length - 1)]);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        _roundAction(
          c,
          icon: _grid ? KitIcons.lineHorizontal3 : KitIcons.squareGrid,
          label: zh ? '切换网格/列表' : 'Toggle grid or list',
          onTap: () => setState(() {
            _grid = !_grid;
            kitStore.put('duxDrawerGrid', _grid);
          }),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () {
            _search.clear();
            setState(() {
              _query = '';
              _category = 'all';
              _selected = 0;
            });
            _searchFocus.requestFocus();
          },
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              zh ? '全部应用' : 'All Apps',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: c.onPrimaryContainer,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _roundAction(
    DuxThemeColors c, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: c.surfaceContainerHigh,
            shape: BoxShape.circle,
          ),
          child: Center(child: BarGlyph(icon, size: 15, color: c.text)),
        ),
      ),
    );
  }

  Widget _buildCategories(BuildContext context, bool zh) {
    final c = DuxThemeColors.of(context);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: <Widget>[
        for (final cat in _categories)
          _categoryChip(
            c,
            zh ? cat.$2 : cat.$3,
            cat.$1 == _category,
            () => setState(() {
              _category = cat.$1;
              _selected = 0;
            }),
          ),
      ],
    );
  }

  Widget _categoryChip(
    DuxThemeColors c,
    String label,
    bool selected,
    VoidCallback onTap,
  ) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: DuxBarMetrics.fastSpatial,
          curve: DuxBarMetrics.fastSpatialCurve,
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? c.secondaryContainer : c.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Center(
            widthFactor: 1.0,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? c.onSecondaryContainer : c.textMuted,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmpty(BuildContext context, bool zh) {
    final c = DuxThemeColors.of(context);
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            zh ? '未找到匹配应用' : 'No matching apps',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: c.text,
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: () {
              _search.clear();
              setState(() {
                _query = '';
                _category = 'all';
                _selected = 0;
              });
              _searchFocus.requestFocus();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: c.primary,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                zh ? '清除筛选查看全部应用' : 'Clear filter and show all apps',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: c.onPrimary,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGrid(
    BuildContext context,
    List<_DuxDrawerEntry> entries,
    int selected,
    int columns,
  ) {
    final c = DuxThemeColors.of(context);
    const gap = 8.0;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 360),
      child: SingleChildScrollView(
        controller: _scroll,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final tileWidth =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: <Widget>[
                for (var i = 0; i < entries.length; i++)
                  SizedBox(
                    width: tileWidth,
                    child: _gridTile(
                      context,
                      c,
                      entries[i],
                      i == selected,
                      i == selected && _searchFocus.hasFocus,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _gridTile(
    BuildContext context,
    DuxThemeColors c,
    _DuxDrawerEntry entry,
    bool selected,
    bool highlighted,
  ) {
    return Semantics(
      button: true,
      selected: highlighted,
      label: entry.running
          ? '${entry.name}, ${kitIsChinese(context) ? '运行中' : 'running'}'
          : entry.name,
      child: GestureDetector(
        onTap: () => _launch(entry),
        child: Container(
          height: 96,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: selected ? c.surfaceContainerHighest : c.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(18),
            border: highlighted
                ? Border.all(color: c.primary.withValues(alpha: 0.7))
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              SizedBox.square(
                dimension: 42,
                child: widget.services.buildApplicationIcon(
                  context,
                  entry.appId,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                entry.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: c.text,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: 14,
                height: 3,
                decoration: BoxDecoration(
                  color: entry.running ? c.primary : const Color(0x00000000),
                  borderRadius: BorderRadius.circular(1.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildList(
    BuildContext context,
    List<_DuxDrawerEntry> entries,
    int selected,
    bool zh,
  ) {
    final c = DuxThemeColors.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 360),
      child: SingleChildScrollView(
        controller: _scroll,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (var i = 0; i < entries.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: 6),
              _listRow(context, c, entries[i], i == selected, zh),
            ],
          ],
        ),
      ),
    );
  }

  Widget _listRow(
    BuildContext context,
    DuxThemeColors c,
    _DuxDrawerEntry entry,
    bool selected,
    bool zh,
  ) {
    return GestureDetector(
      onTap: () => _launch(entry),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: selected ? c.surfaceContainerHighest : c.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: <Widget>[
            SizedBox.square(
              dimension: 28,
              child: widget.services.buildApplicationIcon(
                context,
                entry.appId,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    entry.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: c.text,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    entry.running
                        ? (zh ? '运行中，点击聚焦' : 'Running, click to focus')
                        : entry.appId,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: entry.running ? c.primary : c.textMuted,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
            ),
            BarGlyph(KitIcons.chevronRight, size: 12, color: c.textMuted),
          ],
        ),
      ),
    );
  }
}
