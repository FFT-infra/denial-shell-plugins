/// Authentic Windows 11 23H2/24H2 declarative Fluent Start Menu atom
/// (`start.menu`):
/// - Pill search bar with Fluent 2 accent focus line, Mandarin pinyin +
///   acronym + multi-word ranking, keyboard Arrow/Enter selection, and
///   two-column Best Match action preview card
/// - Paged Pinned grid (6x3 per page) with vertical pagination dots,
///   scroll-wheel page switching, persistent Start pins, and right-click
///   Pin/Unpin to Start & Taskbar menu
/// - All Apps view with clickable letter headers flipping into the 4x7
///   `# A-Z` alphabet jump grid
/// - Shaded footer with user Account flyout, quick folder shortcuts, and
///   Power flyout
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show KitModPanelScope;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_services/recent_items.dart';

import '../surface/shell_drag_handle.dart' show ShellDragHandle;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart'
    show
        InputBorder,
        InputDecoration,
        Material,
        MaterialType,
        TextField,
        TextInputAction;
import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_menu.dart';
import '../launcher/omni_launcher_sources.dart' show readOmniDockPinnedAppList;
import '../launcher/omni_pinyin.dart' show omniAcronymOf, omniPinyinOf;
import '../surface/panel_context_menu.dart' show PanelContextMenuScope;
import 'fluent_start_menu_sections.dart';
import 'fluent_taskbar_model.dart' show toggleFluentTaskbarPin;

void _dispatch(ShellActionEnvelope env) => unawaited(shellActions.dispatch(env));

String _normId(String raw) {
  final lower = raw.trim().toLowerCase();
  return lower.endsWith('.desktop')
      ? lower.substring(0, lower.length - 8)
      : lower;
}

class FluentStartMenuAtom extends ConsumerStatefulWidget {
  const FluentStartMenuAtom({
    required this.services,
    required this.options,
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;

  @override
  ConsumerState<FluentStartMenuAtom> createState() =>
      _FluentStartMenuAtomState();
}

class _FluentStartMenuAtomState extends ConsumerState<FluentStartMenuAtom> {
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  String _query = '';
  int _selectedSearchIndex = 0;
  int _pinnedPage = 0;
  bool _showAllApps = false;
  bool _powerMenuOpen = false;
  bool _accountMenuOpen = false;
  bool _searchFocused = false;
  bool _hasCustomStartPins = false;

  List<String> _startPinnedIds = const <String>[];
  List<String> _taskbarPinnedIds = const <String>[];
  List<String> _recentAppIds = const <String>[];
  List<RecentDocument> _recentDocs = const <RecentDocument>[];

  int get _columns =>
      ((widget.options['columns'] as num?)?.round() ?? 6).clamp(3, 8);
  int get _pinnedRows =>
      ((widget.options['pinnedRows'] as num?)?.round() ?? 3).clamp(1, 5);
  int get _recommendedLimit =>
      ((widget.options['recommendedLimit'] as num?)?.round() ?? 6).clamp(2, 8);
  bool get _showSearch => widget.options['showSearch'] != false;
  bool get _showRecommended => widget.options['showRecommended'] != false;
  bool get _showPowerFooter => widget.options['showPowerFooter'] != false;

  bool _consumedInitialIntent = false;

  void _consumeLaunchIntent() {
    final panel = KitModPanelScope.of(context);
    final sid = panel.surfaceId;
    if (sid == null || sid.isEmpty) return;
    final out = panel.output?.name ?? '';
    final state = shellSurfaceRuntime.localState(out, sid);
    final wantsFocus =
        state['autoFocusSearch'] == true ||
        widget.options['autoFocusSearch'] == true;
    final wantsAllApps = state['initialAllApps'] == true;
    final rawQuery = state['query']?.toString();
    final hasQuery = rawQuery != null && rawQuery.isNotEmpty;
    if (!wantsFocus && !wantsAllApps && !hasQuery) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (hasQuery) {
        shellSurfaceRuntime.setLocalState(out, sid, 'query', null);
        _searchCtrl.value = TextEditingValue(
          text: rawQuery,
          selection: TextSelection.collapsed(offset: rawQuery.length),
        );
      }
      if (wantsFocus || hasQuery) {
        if (state['autoFocusSearch'] == true) {
          shellSurfaceRuntime.setLocalState(out, sid, 'autoFocusSearch', false);
        }
        if (_showSearch) _searchFocus.requestFocus();
      }
      if (wantsAllApps) {
        shellSurfaceRuntime.setLocalState(out, sid, 'initialAllApps', false);
        if (!_showAllApps) {
          setState(() => _showAllApps = true);
        }
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onSearchChanged);
    _searchFocus.addListener(_onFocusChanged);
    shellSurfaceRuntime.addListener(_onRuntimeIntentChanged);
    shellSurfaceInstances.addListener(_reloadTaskbarPins);
    _reloadTaskbarPins();
    unawaited(_loadPinnedAndRecents());
  }

  void _onFocusChanged() {
    if (mounted && _searchFocus.hasFocus != _searchFocused) {
      setState(() => _searchFocused = _searchFocus.hasFocus);
    }
  }

  void _onRuntimeIntentChanged() {
    if (mounted) _consumeLaunchIntent();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_consumedInitialIntent) {
      _consumedInitialIntent = true;
      _consumeLaunchIntent();
    }
  }

  @override
  void dispose() {
    shellSurfaceInstances.removeListener(_reloadTaskbarPins);
    shellSurfaceRuntime.removeListener(_onRuntimeIntentChanged);
    _searchFocus.removeListener(_onFocusChanged);
    _searchCtrl.removeListener(_onSearchChanged);
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final next = _searchCtrl.text;
    if (next != _query && mounted) {
      setState(() {
        _query = next;
        _selectedSearchIndex = 0;
        _powerMenuOpen = false;
        _accountMenuOpen = false;
      });
    }
  }

  void _reloadTaskbarPins() {
    final primary = shellSurfaceInstances.byId('primary');
    final explicit = primary?.pinnedApps;
    final ids = explicit != null
        ? List<String>.of(explicit)
        : readOmniDockPinnedAppList();
    if (mounted) {
      setState(() => _taskbarPinnedIds = ids);
    } else {
      _taskbarPinnedIds = ids;
    }
  }

  Future<void> _loadPinnedAndRecents() async {
    final startPins = <String>[];
    var customStart = false;
    final startStore = KitJsonFileStore(
      KitJsonFileStore.pluginFile('windows_start_pinned.json'),
    );
    final rawStart = startStore.readSync();
    if (rawStart['pinnedApps'] is List) {
      customStart = true;
      for (final item in rawStart['pinnedApps'] as List) {
        final s = item?.toString().trim() ?? '';
        if (s.isNotEmpty) startPins.add(s);
      }
    }
    if (!customStart) {
      final dockFile = KitJsonFileStore.pluginFile('denial_dock.json');
      if (dockFile != null) {
        try {
          if (await dockFile.exists()) {
            final decoded = jsonDecode(await dockFile.readAsString());
            if (decoded is Map) {
              for (final key in const <String>[
                'pinnedApplications',
                'pinned',
                'pinnedApps',
              ]) {
                final raw = decoded[key];
                if (raw is List) {
                  for (final item in raw) {
                    if (item is String && item.trim().isNotEmpty) {
                      startPins.add(item.trim());
                    } else if (item is Map) {
                      final candidate =
                          (item['appId'] ?? item['desktopId'] ?? item['id'])
                              ?.toString()
                              .trim();
                      if (candidate != null && candidate.isNotEmpty) {
                        startPins.add(candidate);
                      }
                    }
                  }
                  if (startPins.isNotEmpty) break;
                }
              }
            }
          }
        } on Object {
          // Ignore unreadable dock config.
        }
      }
    }
    final recentIds = readRecentApplicationIds();
    final recentDocs = readRecentDocuments(limit: _recommendedLimit);
    if (!mounted) return;
    setState(() {
      _hasCustomStartPins = customStart;
      _startPinnedIds = List<String>.unmodifiable(startPins);
      _recentAppIds = List<String>.unmodifiable(recentIds);
      _recentDocs = List<RecentDocument>.unmodifiable(recentDocs);
    });
  }

  void _persistStartPins(List<String> nextPins) {
    final clean = List<String>.unmodifiable(nextPins);
    setState(() {
      _hasCustomStartPins = true;
      _startPinnedIds = clean;
    });
    KitJsonFileStore(
      KitJsonFileStore.pluginFile('windows_start_pinned.json'),
    ).writeSync(<String, Object?>{'pinnedApps': clean});
  }

  void _togglePinToStart(
    LaunchableApplication app,
    List<LaunchableApplication> currentPinned,
  ) {
    final seed = _hasCustomStartPins
        ? _startPinnedIds
        : <String>[
            for (final a in currentPinned)
              a.appId.isNotEmpty ? a.appId : a.id,
          ];
    final pinId = app.appId.isNotEmpty ? app.appId : app.id;
    _persistStartPins(toggleFluentTaskbarPin(seed, pinId));
  }

  void _togglePinToTaskbar(LaunchableApplication app) {
    final pinId = app.appId.isNotEmpty ? app.appId : app.id;
    final next = toggleFluentTaskbarPin(_taskbarPinnedIds, pinId);
    final existing = shellSurfaceInstances.byId('primary');
    final updated = existing != null
        ? existing.copyWith(pinnedApps: () => next)
        : ShellSurfaceInstanceConfig(
            surfaceId: 'primary',
            kind: ShellSurfaceInstanceKind.dock,
            name: 'Taskbar',
            edge: ShellSurfaceEdge.bottom,
            thickness: 48.0,
            autoHide: ShellAutoHideMode.never,
            reserveWorkArea: true,
            pinnedApps: next,
          );
    shellSurfaceInstances.upsert(updated);
  }

  bool _isPinnedToStart(
    LaunchableApplication app,
    List<LaunchableApplication> resolvedPinned,
  ) {
    final idKey = _normId(app.id);
    final appKey = _normId(app.appId);
    if (_hasCustomStartPins) {
      return _startPinnedIds.any((raw) {
        final k = _normId(raw);
        return k == idKey || k == appKey;
      });
    }
    return resolvedPinned.any((p) => p.id == app.id);
  }

  bool _isPinnedToTaskbar(LaunchableApplication app) {
    final idKey = _normId(app.id);
    final appKey = _normId(app.appId);
    return _taskbarPinnedIds.any((raw) {
      final k = _normId(raw);
      return k == idKey || k == appKey;
    });
  }

  void _showAppContextMenu(
    LaunchableApplication app,
    Offset globalPosition,
    List<LaunchableApplication> resolvedPinned,
    bool zh,
  ) {
    final menuHandle = PanelContextMenuScope.maybeOf(context);
    if (menuHandle == null) return;
    final pinnedStart = _isPinnedToStart(app, resolvedPinned);
    final pinnedTaskbar = _isPinnedToTaskbar(app);
    menuHandle.show(
      globalPosition: globalPosition,
      minWidth: 210,
      entries: <BarMenuEntry>[
        BarMenuHeader(app.name),
        BarMenuItem(
          label: zh ? '打开' : 'Open',
          icon: KitIcons.macwindow,
          onSelected: () => _launchApp(app),
        ),
        const BarMenuSeparator(),
        BarMenuItem(
          label: pinnedStart
              ? (zh ? '从「开始」屏幕取消固定' : 'Unpin from Start')
              : (zh ? '固定到「开始」屏幕' : 'Pin to Start'),
          icon: pinnedStart ? KitIcons.minusCircle : KitIcons.plusCircle,
          onSelected: () => _togglePinToStart(app, resolvedPinned),
        ),
        BarMenuItem(
          label: pinnedTaskbar
              ? (zh ? '从任务栏取消固定' : 'Unpin from taskbar')
              : (zh ? '固定到任务栏' : 'Pin to taskbar'),
          icon: pinnedTaskbar ? KitIcons.minusCircle : KitIcons.plusCircle,
          onSelected: () => _togglePinToTaskbar(app),
        ),
      ],
    );
  }

  void _launchApp(LaunchableApplication app) {
    _dispatch(const ShellActionEnvelope(id: 'surface.close'));
    unawaited(widget.services.launchApplication(app.id));
  }

  void _openDoc(RecentDocument doc) {
    _dispatch(const ShellActionEnvelope(id: 'surface.close'));
    openPath(doc.path);
  }

  List<LaunchableApplication> _resolvePinned(
    List<LaunchableApplication> catalog,
  ) {
    final byId = <String, LaunchableApplication>{};
    for (final app in catalog) {
      byId.putIfAbsent(_normId(app.id), () => app);
      byId.putIfAbsent(_normId(app.appId), () => app);
      for (final wid in app.windowAppIds) {
        byId.putIfAbsent(_normId(wid), () => app);
      }
    }
    final out = <LaunchableApplication>[];
    final seen = <String>{};
    for (final raw in _startPinnedIds) {
      final match = byId[_normId(raw)];
      if (match != null && seen.add(match.id)) {
        out.add(match);
      }
    }
    if (!_hasCustomStartPins) {
      final targetCount = math.min(catalog.length, _columns * _pinnedRows * 2);
      final sorted = List<LaunchableApplication>.of(catalog)
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      for (final app in sorted) {
        if (out.length >= targetCount) break;
        if (seen.add(app.id)) out.add(app);
      }
    }
    return out;
  }

  List<LaunchableApplication> _filterApps(
    List<LaunchableApplication> catalog,
    String q,
  ) => _filterStartMenuApps(catalog, q);

  List<StartRecommendedEntry> _buildRecommended(
    List<LaunchableApplication> catalog,
    bool zh,
  ) {
    final entries = <StartRecommendedEntry>[];
    final byId = <String, LaunchableApplication>{};
    for (final app in catalog) {
      byId.putIfAbsent(_normId(app.id), () => app);
      byId.putIfAbsent(_normId(app.appId), () => app);
      for (final wid in app.windowAppIds) {
        byId.putIfAbsent(_normId(wid), () => app);
      }
    }
    final seenApps = <String>{};
    for (final id in _recentAppIds) {
      final app = byId[_normId(id)];
      if (app != null && seenApps.add(app.id)) {
        entries.add(
          StartRecommendedEntry.app(
            app: app,
            subtitle: zh ? '最近使用' : 'Recently used',
          ),
        );
        if (entries.length >= (_recommendedLimit ~/ 2).clamp(1, 3)) break;
      }
    }
    for (final doc in _recentDocs) {
      if (entries.length >= _recommendedLimit) break;
      final cleanName = doc.name.trim();
      if (cleanName.isEmpty || cleanName == '/') continue;
      entries.add(
        StartRecommendedEntry.doc(
          doc: doc,
          subtitle: _formatRelativeAge(doc.modified, zh),
        ),
      );
    }
    if (entries.length < _recommendedLimit) {
      final sorted = List<LaunchableApplication>.of(catalog)
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      for (final app in sorted.reversed) {
        if (entries.length >= _recommendedLimit) break;
        if (seenApps.add(app.id)) {
          entries.add(
            StartRecommendedEntry.app(
              app: app,
              subtitle: zh ? '已安装应用' : 'Installed app',
            ),
          );
        }
      }
    }
    return entries;
  }

  String _formatRelativeAge(DateTime when, bool zh) {
    final diff = DateTime.now().difference(when);
    if (diff.inMinutes < 2) return zh ? '刚刚' : 'Just now';
    if (diff.inMinutes < 60) {
      return zh ? '${diff.inMinutes} 分钟前' : '${diff.inMinutes}m ago';
    }
    if (diff.inHours < 24) {
      return zh ? '${diff.inHours} 小时前' : '${diff.inHours}h ago';
    }
    if (diff.inDays < 7) {
      return zh ? '${diff.inDays} 天前' : '${diff.inDays}d ago';
    }
    return '${when.month}/${when.day}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final accent = KitStyle.of(context).accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final zh = kitIsChinese(context);
    final catalog = ref.watch(widget.services.applications);
    final searching = _query.trim().isNotEmpty;
    final matches = searching
        ? _filterApps(catalog, _query)
        : const <LaunchableApplication>[];
    final pinned = _resolvePinned(catalog);
    final recommended = _buildRecommended(catalog, zh);
    final safeSearchIdx = matches.isEmpty
        ? 0
        : _selectedSearchIndex.clamp(0, matches.length - 1);

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: (_powerMenuOpen || _accountMenuOpen)
          ? () => setState(() {
              _powerMenuOpen = false;
              _accountMenuOpen = false;
            })
          : null,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (_showSearch)
                Padding(
                  padding: const EdgeInsets.fromLTRB(30, 24, 30, 18),
                  child: _buildSearchField(
                    theme: theme,
                    accent: accent,
                    dark: dark,
                    zh: zh,
                    matches: matches,
                    selectedIndex: safeSearchIdx,
                  ),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  30,
                  _showSearch ? 0 : 22,
                  30,
                  18,
                ),
                child: searching
                    ? buildStartSearchResults(
                        context: context,
                        services: widget.services,
                        theme: theme,
                        accent: accent,
                        dark: dark,
                        zh: zh,
                        matches: matches,
                        selectedIndex: safeSearchIdx,
                        onSelectIndex: (idx) =>
                            setState(() => _selectedSearchIndex = idx),
                        onLaunch: _launchApp,
                        isPinnedStart: (app) => _isPinnedToStart(app, pinned),
                        isPinnedTaskbar: _isPinnedToTaskbar,
                        onTogglePinStart: (app) =>
                            _togglePinToStart(app, pinned),
                        onTogglePinTaskbar: _togglePinToTaskbar,
                      )
                    : _showAllApps
                    ? FluentStartAllAppsView(
                        services: widget.services,
                        theme: theme,
                        accent: accent,
                        dark: dark,
                        zh: zh,
                        catalog: catalog,
                        onBack: () => setState(() => _showAllApps = false),
                        onLaunch: _launchApp,
                        onAppContextMenu: (app, pos) =>
                            _showAppContextMenu(app, pos, pinned, zh),
                      )
                    : _buildPinnedAndRecommended(
                        theme: theme,
                        accent: accent,
                        dark: dark,
                        zh: zh,
                        pinned: pinned,
                        recommended: recommended,
                      ),
              ),
              if (_showPowerFooter)
                buildStartFooterStrip(
                  theme: theme,
                  accent: accent,
                  dark: dark,
                  zh: zh,
                  accountMenuOpen: _accountMenuOpen,
                  powerMenuOpen: _powerMenuOpen,
                  onToggleAccountMenu: () => setState(() {
                    _accountMenuOpen = !_accountMenuOpen;
                    if (_accountMenuOpen) _powerMenuOpen = false;
                  }),
                  onTogglePowerMenu: () => setState(() {
                    _powerMenuOpen = !_powerMenuOpen;
                    if (_powerMenuOpen) _accountMenuOpen = false;
                  }),
                  onDispatch: _dispatch,
                ),
            ],
          ),
          if (_accountMenuOpen)
            Positioned(
              left: 26,
              bottom: 70,
              child: buildStartAccountPopover(
                theme: theme,
                dark: dark,
                zh: zh,
                onDismiss: () => setState(() => _accountMenuOpen = false),
                onDispatch: _dispatch,
              ),
            ),
          if (_powerMenuOpen)
            Positioned(
              right: 24,
              bottom: 70,
              child: buildStartPowerPopover(
                theme: theme,
                dark: dark,
                zh: zh,
                onDismiss: () => setState(() => _powerMenuOpen = false),
                onDispatch: _dispatch,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSearchField({
    required ShellThemeData theme,
    required Color accent,
    required bool dark,
    required bool zh,
    required List<LaunchableApplication> matches,
    required int selectedIndex,
  }) {
    final fill = dark
        ? const Color(0xff1b1c20).withValues(alpha: 0.78)
        : const Color(0xffffffff).withValues(alpha: 0.90);
    final border = _searchFocused
        ? accent.withValues(alpha: 0.80)
        : theme.colors.textPrimary.withValues(alpha: dark ? 0.14 : 0.11);
    return Focus(
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent || matches.isEmpty) {
          return KeyEventResult.ignored;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
          setState(
            () => _selectedSearchIndex = (selectedIndex + 1) % matches.length,
          );
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
          setState(
            () => _selectedSearchIndex =
                (selectedIndex - 1 + matches.length) % matches.length,
          );
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        height: 36,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: border,
            width: _searchFocused ? 1.2 : 0.9,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: <Widget>[
            Icon(
              KitIcons.search,
              size: 14.5,
              color: _searchFocused
                  ? accent
                  : theme.colors.textPrimary.withValues(alpha: 0.80),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Material(
                type: MaterialType.transparency,
                child: TextField(
                  controller: _searchCtrl,
                  focusNode: _searchFocus,
                  maxLines: 1,
                  textInputAction: TextInputAction.go,
                  onSubmitted: (_) {
                    if (matches.isNotEmpty) _launchApp(matches[selectedIndex]);
                  },
                  style: KitTypography.menuRow.copyWith(
                    fontSize: 13,
                    color: theme.colors.textPrimary,
                  ),
                  cursorColor: accent,
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    border: InputBorder.none,
                    hintText: zh
                        ? '搜索应用、设置和文档'
                        : 'Search for apps, settings, and documents',
                    hintStyle: KitTypography.menuRow.copyWith(
                      fontSize: 13,
                      color: theme.colors.textSecondary.withValues(alpha: 0.85),
                    ),
                  ),
                ),
              ),
            ),
            if (_query.isNotEmpty)
              Pressable(
                onTap: () => _searchCtrl.clear(),
                scale: Pressable.small,
                shape: BorderRadius.circular(4),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    KitIcons.xmark,
                    size: 13,
                    color: theme.colors.textSecondary,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPinnedAndRecommended({
    required ShellThemeData theme,
    required Color accent,
    required bool dark,
    required bool zh,
    required List<LaunchableApplication> pinned,
    required List<StartRecommendedEntry> recommended,
  }) {
    final pageSize = _columns * _pinnedRows;
    final pageCount = math.max(1, (pinned.length + pageSize - 1) ~/ pageSize);
    final safePage = _pinnedPage.clamp(0, pageCount - 1);
    final pageStart = safePage * pageSize;
    final pageEnd = math.min(pinned.length, pageStart + pageSize);
    final pageItems = pinned.isEmpty
        ? const <LaunchableApplication>[]
        : pinned.sublist(pageStart, pageEnd);

    final rows = <List<LaunchableApplication>>[];
    for (var i = 0; i < pageItems.length; i += _columns) {
      final end = (i + _columns).clamp(0, pageItems.length);
      rows.add(pageItems.sublist(i, end));
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        buildStartSectionHeader(
          theme: theme,
          dark: dark,
          title: zh ? '已固定' : 'Pinned',
          buttonLabel: zh ? '所有应用' : 'All apps',
          buttonIcon: KitIcons.chevronRight,
          iconTrailing: true,
          onButtonTap: () => setState(() => _showAllApps = true),
        ),
        const SizedBox(height: 12),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: Text(
                zh ? '暂无已固定应用' : 'No pinned applications',
                style: KitTypography.caption.copyWith(
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
          )
        else
          Listener(
            onPointerSignal: (event) {
              if (pageCount <= 1 || event is! PointerScrollEvent) return;
              final next = event.scrollDelta.dy > 0
                  ? (safePage + 1).clamp(0, pageCount - 1)
                  : (safePage - 1).clamp(0, pageCount - 1);
              if (next != _pinnedPage) {
                setState(() => _pinnedPage = next);
              }
            },
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      for (var r = 0; r < rows.length; r++) ...<Widget>[
                        if (r > 0) const SizedBox(height: 6),
                        Row(
                          children: <Widget>[
                            for (var c = 0; c < _columns; c++)
                              Expanded(
                                child: c < rows[r].length
                                    ? _buildPinnedTile(
                                        theme,
                                        rows[r][c],
                                        pinned,
                                        zh,
                                      )
                                    : const SizedBox.shrink(),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (pageCount > 1)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        for (var p = 0; p < pageCount; p++)
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => setState(() => _pinnedPage = p),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                                vertical: 4,
                              ),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 140),
                                width: p == safePage ? 6 : 4.5,
                                height: p == safePage ? 6 : 4.5,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: p == safePage
                                      ? accent
                                      : theme.colors.textSecondary.withValues(
                                          alpha: 0.45,
                                        ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        if (_showRecommended && recommended.isNotEmpty) ...<Widget>[
          const SizedBox(height: 22),
          buildStartSectionHeader(
            theme: theme,
            dark: dark,
            title: zh ? '推荐的项目' : 'Recommended',
            buttonLabel: zh ? '更多' : 'More',
            buttonIcon: KitIcons.chevronRight,
            iconTrailing: true,
            onButtonTap: () => setState(() => _showAllApps = true),
          ),
          const SizedBox(height: 10),
          _buildRecommendedGrid(theme, accent, recommended, pinned, zh),
        ],
      ],
    );
  }

  Widget _buildPinnedTile(
    ShellThemeData theme,
    LaunchableApplication app,
    List<LaunchableApplication> resolvedPinned,
    bool zh,
  ) => _FluentStartPinnedTile(
    services: widget.services,
    theme: theme,
    app: app,
    onLaunch: () => _launchApp(app),
    onContextMenu: (pos) =>
        _showAppContextMenu(app, pos, resolvedPinned, zh),
  );

  Widget _buildRecommendedGrid(
    ShellThemeData theme,
    Color accent,
    List<StartRecommendedEntry> items,
    List<LaunchableApplication> resolvedPinned,
    bool zh,
  ) => _FluentStartRecommendedGrid(
    services: widget.services,
    theme: theme,
    accent: accent,
    items: items,
    onLaunchApp: _launchApp,
    onOpenDoc: _openDoc,
    onAppContextMenu: (app, pos) =>
        _showAppContextMenu(app, pos, resolvedPinned, zh),
  );
}

List<LaunchableApplication> _filterStartMenuApps(
  List<LaunchableApplication> catalog,
  String q,
) {
  final needle = q.trim().toLowerCase();
  if (needle.isEmpty) return const <LaunchableApplication>[];
  final tokens = needle
      .split(RegExp(r'\s+'))
      .where((t) => t.isNotEmpty)
      .toList(growable: false);

  final scored = <(int score, LaunchableApplication app)>[];
  for (final app in catalog) {
    final name = app.name.toLowerCase();
    final appId = app.appId.toLowerCase();
    final id = app.id.toLowerCase();
    final pinyin = omniPinyinOf(app.name);
    final pinyinParts = pinyin.isEmpty
        ? const <String>[]
        : pinyin.split(' ').where((p) => p.isNotEmpty).toList(growable: false);
    final acronym = omniAcronymOf(app.name);
    final haystack = '$name $appId $id $pinyin $acronym';

    if (!tokens.every(haystack.contains)) continue;

    var score = 10;
    if (name == needle) {
      score = 100;
    } else if (pinyinParts.contains(needle)) {
      score = 94 - (name.length - 2).clamp(0, 12);
    } else if (name.startsWith(needle)) {
      score = 88;
    } else if (pinyinParts.any((p) => p.startsWith(needle))) {
      score = 80;
    } else if (acronym.isNotEmpty && acronym == needle) {
      score = 76;
    } else if (acronym.isNotEmpty && acronym.startsWith(needle)) {
      score = 70;
    } else if (appId.startsWith(needle)) {
      score = 62;
    } else if (name.contains(needle)) {
      score = 52;
    }
    scored.add((score, app));
  }

  scored.sort((a, b) {
    final cmp = b.$1.compareTo(a.$1);
    if (cmp != 0) return cmp;
    return a.$2.name.toLowerCase().compareTo(b.$2.name.toLowerCase());
  });
  return <LaunchableApplication>[for (final entry in scored) entry.$2];
}

class _FluentStartPinnedTile extends StatelessWidget {
  const _FluentStartPinnedTile({
    required this.services,
    required this.theme,
    required this.app,
    required this.onLaunch,
    required this.onContextMenu,
  });

  final ShellServices services;
  final ShellThemeData theme;
  final LaunchableApplication app;
  final VoidCallback onLaunch;
  final ValueChanged<Offset> onContextMenu;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (event) {
        if (event.kind == PointerDeviceKind.mouse &&
            event.buttons == kSecondaryMouseButton) {
          onContextMenu(event.position);
        }
      },
      child: ShellDragHandle(
        payloadBuilder: () => ShellDragPayload(
          kind: ShellDragPayloadKind.launcherApp,
          id: app.id,
          sourceSurfaceId: 'launcher',
          label: app.name,
          extra: <String, Object?>{'appId': app.appId},
        ),
        child: Pressable(
          onTap: onLaunch,
          scale: 0.96,
          wash: true,
          shape: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SizedBox(
                  width: 32,
                  height: 32,
                  child: services.buildApplicationIcon(context, app.appId),
                ),
                const SizedBox(height: 6),
                Text(
                  app.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: KitTypography.caption.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w400,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FluentStartRecommendedGrid extends StatelessWidget {
  const _FluentStartRecommendedGrid({
    required this.services,
    required this.theme,
    required this.accent,
    required this.items,
    required this.onLaunchApp,
    required this.onOpenDoc,
    required this.onAppContextMenu,
  });

  final ShellServices services;
  final ShellThemeData theme;
  final Color accent;
  final List<StartRecommendedEntry> items;
  final ValueChanged<LaunchableApplication> onLaunchApp;
  final ValueChanged<RecentDocument> onOpenDoc;
  final void Function(LaunchableApplication app, Offset pos) onAppContextMenu;

  @override
  Widget build(BuildContext context) {
    final rows = <List<StartRecommendedEntry>>[];
    for (var i = 0; i < items.length; i += 2) {
      final end = (i + 2).clamp(0, items.length);
      rows.add(items.sublist(i, end));
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var r = 0; r < rows.length; r++) ...<Widget>[
          if (r > 0) const SizedBox(height: 4),
          Row(
            children: <Widget>[
              for (var c = 0; c < 2; c++)
                Expanded(
                  child: c < rows[r].length
                      ? _buildTile(context, rows[r][c])
                      : const SizedBox.shrink(),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildTile(BuildContext context, StartRecommendedEntry entry) {
    return Listener(
      onPointerDown: (event) {
        if (entry.app != null &&
            event.kind == PointerDeviceKind.mouse &&
            event.buttons == kSecondaryMouseButton) {
          onAppContextMenu(entry.app!, event.position);
        }
      },
      child: Pressable(
        onTap: () {
          if (entry.app != null) {
            onLaunchApp(entry.app!);
          } else if (entry.doc != null) {
            onOpenDoc(entry.doc!);
          }
        },
        scale: 0.98,
        wash: true,
        shape: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 28,
                height: 28,
                child: entry.app != null
                    ? services.buildApplicationIcon(context, entry.app!.appId)
                    : Container(
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        alignment: Alignment.center,
                        child: Icon(KitIcons.doc, size: 15, color: accent),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      entry.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitTypography.menuRow.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: theme.colors.textPrimary,
                      ),
                    ),
                    Text(
                      entry.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitTypography.caption.copyWith(
                        fontSize: 11,
                        color: theme.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
