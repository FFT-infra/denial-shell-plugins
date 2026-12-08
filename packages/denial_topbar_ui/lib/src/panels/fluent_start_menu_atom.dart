/// Generic declarative Fluent Start Menu atom (`start.menu`).
///
/// Driven purely by `atomOptions` (`columns`, `pinnedRows`, `recommendedLimit`,
/// `showSearch`, `showRecommended`, `showPowerFooter`) with zero preset-name
/// branching so any manifest or extension pack can reuse it.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show KitModPanelScope;
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_services/recent_items.dart';
import 'package:flutter/material.dart'
    show
        InputBorder,
        InputDecoration,
        Material,
        MaterialType,
        TextField,
        TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'fluent_start_menu_sections.dart';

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
  bool _showAllApps = false;
  bool _powerMenuOpen = false;
  List<String> _pinnedIds = const <String>[];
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
    final wantsFocus = state['autoFocusSearch'] == true;
    final wantsAllApps = state['initialAllApps'] == true;
    if (!wantsFocus && !wantsAllApps) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (wantsFocus) {
        shellSurfaceRuntime.setLocalState(out, sid, 'autoFocusSearch', false);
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
    shellSurfaceRuntime.addListener(_onRuntimeIntentChanged);
    unawaited(_loadPinnedAndRecents());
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
    shellSurfaceRuntime.removeListener(_onRuntimeIntentChanged);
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
        _powerMenuOpen = false;
      });
    }
  }

  Future<void> _loadPinnedAndRecents() async {
    final pinned = <String>[];
    final home = Platform.environment['HOME'];
    if (home != null && home.startsWith('/')) {
      final env = Platform.environment['XDG_CONFIG_HOME'];
      final root = env != null && env.startsWith('/') ? env : '$home/.config';
      try {
        final file = File('$root/denial/plugins/denial_dock.json');
        if (await file.exists()) {
          final decoded = jsonDecode(await file.readAsString());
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
                    pinned.add(item.trim());
                  } else if (item is Map) {
                    final candidate =
                        (item['appId'] ?? item['desktopId'] ?? item['id'])
                            ?.toString()
                            .trim();
                    if (candidate != null && candidate.isNotEmpty) {
                      pinned.add(candidate);
                    }
                  }
                }
                if (pinned.isNotEmpty) break;
              }
            }
          }
        }
      } on Object {
        // Ignore missing or unreadable dock config.
      }
    }
    final recentIds = readRecentApplicationIds();
    final recentDocs = readRecentDocuments(limit: _recommendedLimit);
    if (!mounted) return;
    setState(() {
      _pinnedIds = List<String>.unmodifiable(pinned);
      _recentAppIds = List<String>.unmodifiable(recentIds);
      _recentDocs = List<RecentDocument>.unmodifiable(recentDocs);
    });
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
    final maxCount = _columns * _pinnedRows;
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
    for (final raw in _pinnedIds) {
      final match = byId[_normId(raw)];
      if (match != null && seen.add(match.id)) {
        out.add(match);
        if (out.length >= maxCount) return out;
      }
    }
    final sorted = List<LaunchableApplication>.of(catalog)
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    for (final app in sorted) {
      if (seen.add(app.id)) {
        out.add(app);
        if (out.length >= maxCount) break;
      }
    }
    return out;
  }

  List<LaunchableApplication> _filterApps(
    List<LaunchableApplication> catalog,
    String q,
  ) {
    final needle = q.trim().toLowerCase();
    if (needle.isEmpty) return const <LaunchableApplication>[];
    final prefix = <LaunchableApplication>[];
    final contains = <LaunchableApplication>[];
    for (final app in catalog) {
      final name = app.name.toLowerCase();
      final appId = app.appId.toLowerCase();
      final id = app.id.toLowerCase();
      if (name.startsWith(needle) || appId.startsWith(needle)) {
        prefix.add(app);
      } else if (name.contains(needle) ||
          appId.contains(needle) ||
          id.contains(needle)) {
        contains.add(app);
      }
    }
    prefix.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    contains.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return <LaunchableApplication>[...prefix, ...contains];
  }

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

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: _powerMenuOpen
          ? () => setState(() => _powerMenuOpen = false)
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
                  padding: const EdgeInsets.fromLTRB(26, 22, 26, 16),
                  child: _buildSearchField(
                    theme: theme,
                    accent: accent,
                    dark: dark,
                    zh: zh,
                    topMatch: matches.firstOrNull,
                  ),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  26,
                  _showSearch ? 0 : 20,
                  26,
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
                        onLaunch: _launchApp,
                      )
                    : _showAllApps
                    ? buildStartAllAppsView(
                        context: context,
                        services: widget.services,
                        theme: theme,
                        dark: dark,
                        zh: zh,
                        catalog: catalog,
                        onBack: () => setState(() => _showAllApps = false),
                        onLaunch: _launchApp,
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
                  powerMenuOpen: _powerMenuOpen,
                  onTogglePowerMenu: () =>
                      setState(() => _powerMenuOpen = !_powerMenuOpen),
                  onDispatch: _dispatch,
                ),
            ],
          ),
          if (_powerMenuOpen)
            Positioned(
              right: 22,
              bottom: 64,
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
    required LaunchableApplication? topMatch,
  }) {
    final fill = dark
        ? const Color(0xff1b1c20).withValues(alpha: 0.72)
        : const Color(0xffffffff).withValues(alpha: 0.84);
    final border = theme.colors.textPrimary.withValues(
      alpha: dark ? 0.14 : 0.12,
    );
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border, width: 0.9),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: <Widget>[
          Icon(
            KitIcons.search,
            size: 15,
            color: accent.withValues(alpha: 0.95),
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
                  if (topMatch != null) _launchApp(topMatch);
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
              shape: BorderRadius.circular(10),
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
    final rows = <List<LaunchableApplication>>[];
    for (var i = 0; i < pinned.length; i += _columns) {
      final end = (i + _columns).clamp(0, pinned.length);
      rows.add(pinned.sublist(i, end));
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
                zh ? '暂无已安装应用' : 'No installed applications found',
                style: KitTypography.caption.copyWith(
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
          )
        else
          for (var r = 0; r < rows.length; r++) ...<Widget>[
            if (r > 0) const SizedBox(height: 6),
            Row(
              children: <Widget>[
                for (var c = 0; c < _columns; c++)
                  Expanded(
                    child: c < rows[r].length
                        ? _buildPinnedTile(theme, rows[r][c])
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
          ],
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
          _buildRecommendedGrid(theme, accent, recommended),
        ],
      ],
    );
  }

  Widget _buildPinnedTile(ShellThemeData theme, LaunchableApplication app) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (d) => shellCrossSurfaceDragBus.beginDrag(
        ShellDragPayload(
          kind: ShellDragPayloadKind.launcherApp,
          id: app.id,
          sourceSurfaceId: 'launcher',
          label: app.name,
          extra: <String, Object?>{'appId': app.appId},
        ),
        ShellDragPoint(d.globalPosition.dx, d.globalPosition.dy),
      ),
      onPanUpdate: (d) => shellCrossSurfaceDragBus.updatePointer(
        ShellDragPoint(d.globalPosition.dx, d.globalPosition.dy),
      ),
      onPanEnd: (_) => shellCrossSurfaceDragBus.endDrag(commit: true),
      onPanCancel: () => shellCrossSurfaceDragBus.cancelDrag(),
      child: Pressable(
        onTap: () => _launchApp(app),
        scale: 0.96,
        wash: true,
        shape: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SizedBox(
                width: 34,
                height: 34,
                child: widget.services.buildApplicationIcon(context, app.appId),
              ),
              const SizedBox(height: 6),
              Text(
                app.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: KitTypography.caption.copyWith(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: theme.colors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRecommendedGrid(
    ShellThemeData theme,
    Color accent,
    List<StartRecommendedEntry> items,
  ) {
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
                      ? _buildRecommendedTile(theme, accent, rows[r][c])
                      : const SizedBox.shrink(),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildRecommendedTile(
    ShellThemeData theme,
    Color accent,
    StartRecommendedEntry entry,
  ) {
    return Pressable(
      onTap: () {
        if (entry.app != null) {
          _launchApp(entry.app!);
        } else if (entry.doc != null) {
          _openDoc(entry.doc!);
        }
      },
      scale: 0.98,
      wash: true,
      shape: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 28,
              height: 28,
              child: entry.app != null
                  ? widget.services.buildApplicationIcon(
                      context,
                      entry.app!.appId,
                    )
                  : Center(
                      child: Icon(
                        entry.doc?.directory == true
                            ? KitIcons.folder
                            : KitIcons.doc,
                        size: 20,
                        color: accent,
                      ),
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
                      fontSize: 12.2,
                      fontWeight: FontWeight.w500,
                      color: theme.colors.textPrimary,
                    ),
                  ),
                  Text(
                    entry.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KitTypography.caption.copyWith(
                      fontSize: 10.8,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
