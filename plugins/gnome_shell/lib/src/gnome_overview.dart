import 'dart:async';

import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/models.dart' show DenialWindow;
import 'package:denial_flutter_sdk/services.dart'
    show LaunchableApplication, ShellServices;
import 'package:denial_flutter_sdk/state.dart' show shellControllerProvider;
import 'package:denial_module_engine/shell_pack_ui_sdk.dart'
    show KitModPanelScope, ShellSurfaceHostScope;
import 'package:denial_module_engine/shell_surface_runtime.dart'
    show shellSurfaceRuntime;
import 'package:flutter/services.dart'
    show KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'gnome_theme.dart';

/// 1:1 GNOME Activities Overview and Application Grid (`gnome.overview`):
/// - Full-screen darkened Adwaita canvas (clicking empty space dismisses)
/// - Centered pill Search bar (`Type to search`, autofocus, Up/Down/Enter/Esc)
/// - Interactive Workspace switcher strip + running windows strip
/// - Clean 6-column Adwaita Application Grid with instant search filtering
class GnomeOverviewSurface extends ConsumerStatefulWidget {
  const GnomeOverviewSurface({
    required this.monitorId,
    required this.services,
    this.options = const <String, Object?>{},
    super.key,
  });

  final int monitorId;
  final ShellServices services;
  final Map<String, Object?> options;

  @override
  ConsumerState<GnomeOverviewSurface> createState() =>
      _GnomeOverviewSurfaceState();
}

class _GnomeOverviewSurfaceState extends ConsumerState<GnomeOverviewSurface> {
  final TextEditingController _query = TextEditingController();
  final FocusNode _focus = FocusNode(debugLabel: 'gnome.overview.search');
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

  void _dismiss() => gnomeDispatch('surface.close');

  void _launch(LaunchableApplication app) {
    unawaited(widget.services.launchApplication(app.id));
    _dismiss();
  }

  void _focusWindow(DenialWindow win) {
    widget.services.activateWindow(win.windowId);
    _dismiss();
  }

  List<LaunchableApplication> _filterApps(List<LaunchableApplication> apps) {
    final q = _query.text.trim().toLowerCase();
    if (q.isEmpty) return apps.take(36).toList(growable: false);
    return apps
        .where(
          (a) =>
              a.name.toLowerCase().contains(q) ||
              a.appId.toLowerCase().contains(q),
        )
        .take(36)
        .toList(growable: false);
  }

  KeyEventResult _handleKey(
    KeyEvent event,
    List<LaunchableApplication> visible,
  ) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _dismiss();
      return KeyEventResult.handled;
    }
    if (visible.isEmpty) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowDown) {
      setState(() => _selected = (_selected + 1) % visible.length);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowUp) {
      setState(
        () => _selected = (_selected - 1 + visible.length) % visible.length,
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _launch(visible[_selected.clamp(0, visible.length - 1)]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final c = GnomeColors.of(context);
    final zh = kitIsChinese(context);
    final apps = ref.watch(widget.services.applications);
    final visible = _filterApps(apps);
    final workspaces = ref.watch(
      widget.services.workspace(widget.monitorId),
    );
    final windows = ref.watch(
      shellControllerProvider.select((s) => s.openAppWindows),
    );
    final selectedIdx = visible.isEmpty
        ? 0
        : _selected.clamp(0, visible.length - 1);

    final wsCount = (workspaces.count > 0 ? workspaces.count : 4).clamp(1, 6);
    final wsActive = workspaces.active.clamp(0, wsCount - 1);
    final screenSize = MediaQuery.sizeOf(context);
    return Focus(
      onKeyEvent: (_, event) => _handleKey(event, visible),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _dismiss,
        child: SizedBox(
          width: screenSize.width,
          height: screenSize.height,
          child: ColoredBox(
            color: const Color(0xD91A1A1E),
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 48, 28, 36),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Center(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {},
                          child: _SearchPill(
                            colors: c,
                            zh: zh,
                            controller: _query,
                            focusNode: _focus,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Center(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {},
                          child: _WorkspaceStrip(
                            colors: c,
                            zh: zh,
                            count: wsCount,
                            active: wsActive,
                            occupied: workspaces.occupied,
                            onSelect: (id) {
                              widget.services.switchWorkspace(
                                monitorId: widget.monitorId,
                                workspaceId: id,
                              );
                            },
                          ),
                        ),
                      ),
                      if (windows.isNotEmpty &&
                          _query.text.trim().isEmpty) ...<Widget>[
                        const SizedBox(height: 18),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {},
                          child: _RunningWindowsRow(
                            colors: c,
                            services: widget.services,
                            windows: windows.take(6).toList(growable: false),
                            onSelect: _focusWindow,
                          ),
                        ),
                      ],
                      const SizedBox(height: 22),
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {},
                          child: visible.isEmpty
                              ? Center(
                                  child: Text(
                                    zh ? '未找到匹配应用' : 'No matching applications',
                                    style: const TextStyle(
                                      fontSize: 15.0,
                                      color: Color(0xFFC0BFBC),
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                )
                              : GridView.builder(
                                  itemCount: visible.length,
                                  gridDelegate:
                                      const SliverGridDelegateWithMaxCrossAxisExtent(
                                        maxCrossAxisExtent: 148,
                                        mainAxisSpacing: 14,
                                        crossAxisSpacing: 14,
                                        childAspectRatio: 1.0,
                                      ),
                                  itemBuilder: (context, index) => _AppTile(
                                    colors: c,
                                    services: widget.services,
                                    app: visible[index],
                                    selected: index == selectedIdx &&
                                        _query.text.trim().isNotEmpty,
                                    onTap: () => _launch(visible[index]),
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
    );
  }
}

class _SearchPill extends StatelessWidget {
  const _SearchPill({
    required this.colors,
    required this.zh,
    required this.controller,
    required this.focusNode,
  });

  final GnomeColors colors;
  final bool zh;
  final TextEditingController controller;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 360,
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF303034),
        borderRadius: BorderRadius.circular(GnomeMetrics.pillRadius),
        border: Border.all(color: const Color(0x30FFFFFF), width: 1.0),
      ),
      child: Row(
        children: <Widget>[
          const BarGlyph(
            KitIcons.search,
            size: 15,
            color: Color(0xFFC0BFBC),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Stack(
              alignment: Alignment.centerLeft,
              children: <Widget>[
                if (controller.text.isEmpty)
                  Text(
                    zh ? '输入以搜索应用...' : 'Type to search',
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: Color(0xFF9A9996),
                      decoration: TextDecoration.none,
                    ),
                  ),
                EditableText(
                  controller: controller,
                  focusNode: focusNode,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: Color(0xFFFFFFFF),
                    decoration: TextDecoration.none,
                  ),
                  cursorColor: colors.accent,
                  backgroundCursorColor: const Color(0xFF303034),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkspaceStrip extends StatelessWidget {
  const _WorkspaceStrip({
    required this.colors,
    required this.zh,
    required this.count,
    required this.active,
    required this.occupied,
    required this.onSelect,
  });

  final GnomeColors colors;
  final bool zh;
  final int count;
  final int active;
  final Set<int> occupied;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var id = 0; id < count; id++) ...<Widget>[
          if (id > 0) const SizedBox(width: 10),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onSelect(id),
              child: AnimatedContainer(
                duration: GnomeMetrics.fast,
                width: 96,
                height: 54,
                decoration: BoxDecoration(
                  color: id == active
                      ? const Color(0xFF35353B)
                      : const Color(0xFF26262B),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: id == active
                        ? colors.accent
                        : const Color(0x28FFFFFF),
                    width: id == active ? 2.0 : 1.0,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  zh ? '工作区 ${id + 1}' : 'Workspace ${id + 1}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: id == active
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: id == active
                        ? const Color(0xFFFFFFFF)
                        : occupied.contains(id)
                        ? const Color(0xFFDEDDDA)
                        : const Color(0xFF9A9996),
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _RunningWindowsRow extends StatelessWidget {
  const _RunningWindowsRow({
    required this.colors,
    required this.services,
    required this.windows,
    required this.onSelect,
  });

  final GnomeColors colors;
  final ShellServices services;
  final List<DenialWindow> windows;
  final ValueChanged<DenialWindow> onSelect;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 10,
      runSpacing: 10,
      children: <Widget>[
        for (final win in windows)
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onSelect(win),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 210),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF2E2E34),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0x24FFFFFF)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    SizedBox.square(
                      dimension: 20,
                      child: services.buildApplicationIcon(context, win.appId),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        win.title.isNotEmpty ? win.title : win.appId,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFFFFFFFF),
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _AppTile extends StatefulWidget {
  const _AppTile({
    required this.colors,
    required this.services,
    required this.app,
    required this.selected,
    required this.onTap,
  });

  final GnomeColors colors;
  final ShellServices services;
  final LaunchableApplication app;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_AppTile> createState() => _AppTileState();
}

class _AppTileState extends State<_AppTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final active = _hovered || widget.selected;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: GnomeMetrics.fast,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: active ? const Color(0x24FFFFFF) : const Color(0x00000000),
            borderRadius: BorderRadius.circular(18),
            border: widget.selected
                ? Border.all(
                    color: widget.colors.accent.withValues(alpha: 0.75),
                    width: 1.5,
                  )
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              SizedBox.square(
                dimension: 52,
                child: widget.services.buildApplicationIcon(
                  context,
                  widget.app.appId,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.app.name,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.0,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFFF6F5F4),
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
