import 'dart:async';

import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/services.dart'
    show LaunchableApplication, ShellServices;
import 'package:denial_module_engine/shell_pack_ui_sdk.dart'
    show KitModPanelScope, ShellSurfaceHostScope;
import 'package:denial_module_engine/shell_surface_runtime.dart'
    show shellSurfaceRuntime;
import 'package:flutter/services.dart'
    show KeyDownEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'cosmic_common.dart';
import 'cosmic_controls.dart';
import 'cosmic_theme.dart';

/// Launcher categories, mirroring the `cosmic-app-library` section chips
/// (Library / Home / Office / System / Utilities).
enum CosmicLauncherCategory { library, home, office, system, utilities }

/// 1:1 floating COSMIC application library (`cosmic.applet-launcher`): a
/// rounded 16px surface with a "Type to search apps..." field, category chips,
/// and an instant-search icon grid driven by Up/Down/Enter/Escape.
class CosmicLauncher extends ConsumerStatefulWidget {
  const CosmicLauncher({
    required this.services,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;

  @override
  ConsumerState<CosmicLauncher> createState() => _CosmicLauncherState();
}

class _CosmicLauncherState extends ConsumerState<CosmicLauncher> {
  final TextEditingController _query = TextEditingController();
  final FocusNode _focus = FocusNode(debugLabel: 'cosmic.launcher.search');
  CosmicLauncherCategory _category = CosmicLauncherCategory.library;
  int _selected = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _consumePendingQuery();
      _focus.requestFocus();
    });
    _query.addListener(() {
      if (mounted) setState(() => _selected = 0);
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
      _query.value = TextEditingValue(
        text: rawQuery,
        selection: TextSelection.collapsed(offset: rawQuery.length),
      );
      shellSurfaceRuntime.setLocalState(outName, surfaceId, 'query', null);
    }
  }

  @override
  void dispose() {
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  List<LaunchableApplication> _visibleApps(List<LaunchableApplication> apps) {
    final query = _query.text.trim().toLowerCase();
    final filtered = apps.where((app) {
      if (query.isEmpty) return true;
      return app.name.toLowerCase().contains(query) ||
          app.appId.toLowerCase().contains(query);
    }).toList(growable: false);
    if (query.isNotEmpty) return filtered.take(30).toList(growable: false);
    return _sectionApps(filtered, _category);
  }

  /// Groups the installed applications into COSMIC's library sections by their
  /// desktop entry categories, falling back to Library for anything else.
  List<LaunchableApplication> _sectionApps(
    List<LaunchableApplication> apps,
    CosmicLauncherCategory category,
  ) {
    if (category == CosmicLauncherCategory.library) {
      return apps.take(30).toList(growable: false);
    }
    final matched = apps.where((app) {
      final id = app.appId.toLowerCase();
      switch (category) {
        case CosmicLauncherCategory.library:
          return true;
        case CosmicLauncherCategory.home:
          return id.contains('file') ||
              id.contains('photo') ||
              id.contains('music') ||
              id.contains('video') ||
              id.contains('player');
        case CosmicLauncherCategory.office:
          return id.contains('office') ||
              id.contains('writer') ||
              id.contains('calc') ||
              id.contains('doc') ||
              id.contains('pdf');
        case CosmicLauncherCategory.system:
          return id.contains('setting') ||
              id.contains('control') ||
              id.contains('system') ||
              id.contains('store') ||
              id.contains('terminal');
        case CosmicLauncherCategory.utilities:
          return id.contains('util') ||
              id.contains('calculator') ||
              id.contains('archive') ||
              id.contains('disk') ||
              id.contains('monitor');
      }
    }).take(30).toList(growable: false);
    return matched.isEmpty ? apps.take(30).toList(growable: false) : matched;
  }

  void _launch(LaunchableApplication app) {
    unawaited(widget.services.launchApplication(app.id));
    _dismiss();
  }

  void _dismiss() => cosmicDispatch('surface.close');

  KeyEventResult _handleKey(KeyEvent event, List<LaunchableApplication> apps) {
    if (apps.isEmpty) {
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        _dismiss();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      setState(() => _selected = (_selected + 1) % apps.length);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      setState(() => _selected = _selected <= 0 ? apps.length - 1 : _selected - 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _launch(apps[_selected.clamp(0, apps.length - 1)]);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      _dismiss();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final c = CosmicColors.of(context);
    final zh = kitIsChinese(context);
    final apps = ref.watch(widget.services.applications);
    final visible = _visibleApps(apps);
    final categories = <({CosmicLauncherCategory value, String label})>[
      (value: CosmicLauncherCategory.library, label: zh ? '资源库' : 'Library'),
      (value: CosmicLauncherCategory.home, label: zh ? '家庭' : 'Home'),
      (value: CosmicLauncherCategory.office, label: zh ? '办公' : 'Office'),
      (value: CosmicLauncherCategory.system, label: zh ? '系统' : 'System'),
      (value: CosmicLauncherCategory.utilities, label: zh ? '工具' : 'Utilities'),
    ];

    return Focus(
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent) return _handleKey(event, visible);
        return KeyEventResult.ignored;
      },
      child: CosmicSurfaceCard(
        colors: c,
        padding: const EdgeInsets.all(CosmicMetrics.spaceM),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _SearchField(
              controller: _query,
              focusNode: _focus,
              colors: c,
              hint: zh ? '输入以搜索应用...' : 'Type to search apps...',
            ),
            const SizedBox(height: CosmicMetrics.spaceS),
            CosmicSegmentedTabs<CosmicLauncherCategory>(
              tabs: categories,
              selected: _category,
              colors: c,
              onSelect: (value) => setState(() {
                _category = value;
                _selected = 0;
              }),
            ),
            const SizedBox(height: CosmicMetrics.spaceM),
            if (visible.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: CosmicMetrics.spaceL,
                ),
                child: Text(
                  zh ? '没有匹配的应用' : 'No matching apps',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: CosmicMetrics.fontSize,
                    color: c.textFaint,
                    decoration: TextDecoration.none,
                  ),
                ),
              )
            else
              Flexible(
                child: SingleChildScrollView(
                  child: _AppGrid(
                    apps: visible,
                    services: widget.services,
                    colors: c,
                    selected: _selected,
                    onLaunch: _launch,
                  ),
                ),
              ),
            const SizedBox(height: CosmicMetrics.spaceS),
            CosmicDivider(colors: c),
            Padding(
              padding: const EdgeInsets.only(top: CosmicMetrics.spaceS),
              child: Row(
                children: <Widget>[
                  BarGlyph(
                    KitIcons.search,
                    size: CosmicMetrics.fontCaption,
                    color: c.textFaint,
                  ),
                  const SizedBox(width: CosmicMetrics.spaceS),
                  Expanded(
                    child: Text(
                      zh
                          ? '↑↓ 选择   Enter 打开   Esc 关闭'
                          : '↑↓ select   Enter open   Esc close',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: CosmicMetrics.fontCaption,
                        color: c.textFaint,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                  Text(
                    zh ? '${visible.length} 个应用' : '${visible.length} apps',
                    style: TextStyle(
                      fontSize: CosmicMetrics.fontCaption,
                      fontWeight: FontWeight.w600,
                      color: c.textMuted,
                      decoration: TextDecoration.none,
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

class _SearchField extends StatefulWidget {
  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.colors,
    required this.hint,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final CosmicColors colors;
  final String hint;

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocusChanged);
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final focused = widget.focusNode.hasFocus;
    final empty = widget.controller.text.isEmpty;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.focusNode.requestFocus,
      child: AnimatedContainer(
        duration: CosmicMetrics.fast,
        curve: CosmicMetrics.easeOut,
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: CosmicMetrics.spaceM),
        decoration: BoxDecoration(
          color: c.panel,
          borderRadius: BorderRadius.circular(CosmicMetrics.rowRadius),
          border: Border.all(
            color: focused ? c.accent : c.outline,
            width: focused ? 1.4 : 1,
          ),
        ),
        child: Row(
          children: <Widget>[
            BarGlyph(
              KitIcons.search,
              size: CosmicMetrics.appletIconSize,
              color: focused ? c.accent : c.textMuted,
            ),
            const SizedBox(width: CosmicMetrics.spaceS),
            Expanded(
              child: Stack(
                alignment: Alignment.centerLeft,
                children: <Widget>[
                  if (empty)
                    Text(
                      widget.hint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: CosmicMetrics.fontTitle,
                        color: c.textFaint,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  EditableText(
                    controller: widget.controller,
                    focusNode: widget.focusNode,
                    style: TextStyle(
                      fontSize: CosmicMetrics.fontTitle,
                      fontWeight: FontWeight.w500,
                      color: c.text,
                      decoration: TextDecoration.none,
                    ),
                    cursorColor: c.accent,
                    backgroundCursorColor: c.textFaint,
                    selectionColor: c.accentSoft,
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

class _AppGrid extends StatelessWidget {
  const _AppGrid({
    required this.apps,
    required this.services,
    required this.colors,
    required this.selected,
    required this.onLaunch,
  });

  final List<LaunchableApplication> apps;
  final ShellServices services;
  final CosmicColors colors;
  final int selected;
  final ValueChanged<LaunchableApplication> onLaunch;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const columns = 5;
        const gap = CosmicMetrics.spaceS;
        final cell = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: <Widget>[
            for (var i = 0; i < apps.length; i++)
              SizedBox(
                width: cell,
                child: _AppTile(
                  app: apps[i],
                  services: services,
                  colors: colors,
                  selected: i == selected,
                  onTap: () => onLaunch(apps[i]),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _AppTile extends StatefulWidget {
  const _AppTile({
    required this.app,
    required this.services,
    required this.colors,
    required this.selected,
    required this.onTap,
  });

  final LaunchableApplication app;
  final ShellServices services;
  final CosmicColors colors;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_AppTile> createState() => _AppTileState();
}

class _AppTileState extends State<_AppTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final active = widget.selected || _hovered;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: CosmicMetrics.fast,
          curve: CosmicMetrics.easeOut,
          height: 84,
          padding: const EdgeInsets.all(CosmicMetrics.spaceS),
          decoration: BoxDecoration(
            color: active ? c.hover : null,
            borderRadius: BorderRadius.circular(CosmicMetrics.cardRadius),
            border: widget.selected
                ? Border.all(color: c.accent.withValues(alpha: 0.6))
                : null,
          ),
          child: Column(
            children: <Widget>[
              Expanded(
                child: SizedBox.square(
                  dimension: 40,
                  child: widget.services.buildApplicationIcon(
                    context,
                    widget.app.appId,
                  ),
                ),
              ),
              const SizedBox(height: CosmicMetrics.spaceXS),
              Text(
                widget.app.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: CosmicMetrics.fontCaption,
                  fontWeight: FontWeight.w600,
                  color: c.text,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
