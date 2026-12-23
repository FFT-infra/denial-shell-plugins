import 'dart:async';

import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/services.dart'
    show LaunchableApplication, ShellServices;
import 'package:denial_module_engine/shell_pack_ui_sdk.dart'
    show KitModPanelScope, ShellSurfaceHostScope;
import 'package:denial_module_engine/shell_surface_runtime.dart'
    show shellSurfaceRuntime;
import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'noctalia_common.dart';
import 'noctalia_theme.dart';

/// 1:1 Noctalia floating rounded capsule launcher (580px, max 520px tall).
///
/// Pill search field, keyboard Up/Down/Enter/Escape navigation, HCT focus
/// ring, application icon grid, and quick shell commands.
class NoctaliaLauncherSurface extends ConsumerStatefulWidget {
  const NoctaliaLauncherSurface({
    required this.services,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;

  @override
  ConsumerState<NoctaliaLauncherSurface> createState() =>
      _NoctaliaLauncherSurfaceState();
}

class _NoctaliaLauncherSurfaceState
    extends ConsumerState<NoctaliaLauncherSurface> {
  final TextEditingController _query = TextEditingController();
  final FocusNode _focus = FocusNode(debugLabel: 'noctalia.launcher.search');
  int _selected = 0;

  static const List<_QuickCommand> _commands = <_QuickCommand>[
    _QuickCommand('Settings', '设置', KitIcons.gear, 'panel.settings'),
    _QuickCommand(
      'Do Not Disturb',
      '勿扰模式',
      KitIcons.bellSlash,
      'notifications.toggle_dnd',
    ),
    _QuickCommand('Lock', '锁定', KitIcons.lock, 'power.lock'),
    _QuickCommand('Screenshot', '截图', KitIcons.camera, 'capture.region'),
    _QuickCommand('Dark Mode', '深色模式', KitIcons.moon, 'theme.toggle'),
    _QuickCommand(
      'Night Light',
      '夜间模式',
      KitIcons.sunMax,
      'display.toggle_night_light',
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _consumePendingQuery();
      _focus.requestFocus();
    });
    _query.addListener(() => setState(() => _selected = 0));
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

  List<LaunchableApplication> _filteredApps(
    List<LaunchableApplication> apps,
    String query,
  ) {
    if (query.isEmpty) return apps.take(24).toList();
    final lower = query.toLowerCase();
    return apps
        .where(
          (app) =>
              app.name.toLowerCase().contains(lower) ||
              app.appId.toLowerCase().contains(lower),
        )
        .take(24)
        .toList();
  }

  List<_QuickCommand> _filteredCommands(String query) {
    if (query.isEmpty) return _commands;
    final lower = query.toLowerCase();
    return _commands
        .where(
          (cmd) =>
              cmd.label.toLowerCase().contains(lower) ||
              cmd.zhLabel.contains(query),
        )
        .toList();
  }

  KeyEventResult _handleKey(
    KeyEvent event,
    List<LaunchableApplication> apps,
    List<_QuickCommand> commands,
  ) {
    final total = apps.length + commands.length;
    if (total == 0) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      setState(() => _selected = (_selected + 1) % total);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      setState(() => _selected = _selected <= 0 ? total - 1 : _selected - 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (_selected < apps.length) {
        unawaited(widget.services.launchApplication(apps[_selected].id));
        _dismiss();
      } else {
        final cmd = commands[_selected - apps.length];
        noctaliaDispatch(cmd.actionId);
        _dismiss();
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      _dismiss();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _dismiss() {
    noctaliaDispatch('surface.close');
  }

  @override
  Widget build(BuildContext context) {
    final c = NoctaliaColors.of(context);
    final zh = kitIsChinese(context);
    final apps = ref.watch(widget.services.applications);
    final query = _query.text.trim();
    final filteredApps = _filteredApps(apps, query);
    final filteredCommands = _filteredCommands(query);

    return Focus(
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent) {
          return _handleKey(event, filteredApps, filteredCommands);
        }
        return KeyEventResult.ignored;
      },
      child: Container(
        constraints: const BoxConstraints(
          maxWidth: NoctaliaMetrics.launcherWidth,
          maxHeight: NoctaliaMetrics.launcherMaxHeight,
        ),
        decoration: BoxDecoration(
          color: c.surface.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: c.accent.withValues(alpha: 0.28)),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: c.accent.withValues(alpha: 0.16),
              blurRadius: 40,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(NoctaliaMetrics.cardPadding),
              child: _SearchField(
                controller: _query,
                focusNode: _focus,
                color: c,
                hint: zh ? '搜索应用或命令' : 'Search apps or commands',
              ),
            ),
            if (filteredApps.isEmpty && filteredCommands.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 36),
                child: Text(
                  zh ? '没有匹配结果' : 'No results',
                  style: TextStyle(
                    fontSize: NoctaliaMetrics.fontCaption,
                    color: c.textFaint,
                    decoration: TextDecoration.none,
                  ),
                ),
              )
            else
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    NoctaliaMetrics.cardPadding,
                    0,
                    NoctaliaMetrics.cardPadding,
                    NoctaliaMetrics.cardPadding,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (filteredApps.isNotEmpty) ...<Widget>[
                        NoctaliaSectionLabel(text: zh ? '应用' : 'Applications'),
                        _AppGrid(
                          apps: filteredApps,
                          services: widget.services,
                          color: c,
                          selectedIndex: _selected,
                          onLaunch: (app) {
                            unawaited(
                              widget.services.launchApplication(app.id),
                            );
                            _dismiss();
                          },
                        ),
                        const SizedBox(height: NoctaliaMetrics.spaceMd),
                      ],
                      if (filteredCommands.isNotEmpty) ...<Widget>[
                        NoctaliaSectionLabel(text: zh ? '快捷命令' : 'Commands'),
                        Wrap(
                          spacing: NoctaliaMetrics.spaceSm,
                          runSpacing: NoctaliaMetrics.spaceSm,
                          children: <Widget>[
                            for (var i = 0; i < filteredCommands.length; i++)
                              _CommandChip(
                                command: filteredCommands[i],
                                zh: zh,
                                color: c,
                                selected: _selected == filteredApps.length + i,
                                onTap: () {
                                  noctaliaDispatch(
                                    filteredCommands[i].actionId,
                                  );
                                  _dismiss();
                                },
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            _LauncherFooter(color: c, zh: zh),
          ],
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.color,
    required this.hint,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final NoctaliaColors color;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: NoctaliaMetrics.spaceLg),
      decoration: BoxDecoration(
        color: color.surface.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(23),
        border: Border.all(
          color: focusNode.hasFocus
              ? color.accent.withValues(alpha: 0.7)
              : color.cardBorder,
          width: 1.4,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: color.accent.withValues(alpha: 0.12),
            blurRadius: 16,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Row(
        children: <Widget>[
          BarGlyph(KitIcons.search, size: 16, color: color.accent),
          const SizedBox(width: NoctaliaMetrics.spaceMd),
          Expanded(
            child: EditableText(
              controller: controller,
              focusNode: focusNode,
              style: TextStyle(
                fontSize: NoctaliaMetrics.fontBody,
                fontWeight: FontWeight.w500,
                color: color.text,
                decoration: TextDecoration.none,
              ),
              cursorColor: color.accent,
              backgroundCursorColor: color.textFaint,
              selectionColor: color.accent.withValues(alpha: 0.3),
            ),
          ),
          Text(
            hint,
            style: TextStyle(
              fontSize: NoctaliaMetrics.fontMini,
              color: color.textFaint,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }
}

class _AppGrid extends StatelessWidget {
  const _AppGrid({
    required this.apps,
    required this.services,
    required this.color,
    required this.selectedIndex,
    required this.onLaunch,
  });

  final List<LaunchableApplication> apps;
  final ShellServices services;
  final NoctaliaColors color;
  final int selectedIndex;
  final ValueChanged<LaunchableApplication> onLaunch;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 6,
        mainAxisSpacing: NoctaliaMetrics.spaceSm,
        crossAxisSpacing: NoctaliaMetrics.spaceSm,
        childAspectRatio: 0.92,
      ),
      itemCount: apps.length,
      itemBuilder: (context, index) => _AppTile(
        app: apps[index],
        services: services,
        color: color,
        selected: index == selectedIndex,
        onTap: () => onLaunch(apps[index]),
      ),
    );
  }
}

class _AppTile extends StatefulWidget {
  const _AppTile({
    required this.app,
    required this.services,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final LaunchableApplication app;
  final ShellServices services;
  final NoctaliaColors color;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_AppTile> createState() => _AppTileState();
}

class _AppTileState extends State<_AppTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.color;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: NoctaliaMetrics.fast,
          curve: NoctaliaMetrics.spatial,
          padding: const EdgeInsets.all(NoctaliaMetrics.spaceSm),
          decoration: BoxDecoration(
            color: widget.selected || _hovered
                ? c.capsuleHover
                : const Color(0x00000000),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: widget.selected
                  ? c.accent.withValues(alpha: 0.7)
                  : const Color(0x00000000),
              width: 1.4,
            ),
          ),
          child: Column(
            children: <Widget>[
              Expanded(
                child: SizedBox.square(
                  dimension: 42,
                  child: widget.services.buildApplicationIcon(
                    context,
                    widget.app.appId,
                  ),
                ),
              ),
              const SizedBox(height: NoctaliaMetrics.spaceXs),
              Text(
                widget.app.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: NoctaliaMetrics.fontMini,
                  fontWeight: FontWeight.w500,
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

class _CommandChip extends StatefulWidget {
  const _CommandChip({
    required this.command,
    required this.zh,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final _QuickCommand command;
  final bool zh;
  final NoctaliaColors color;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_CommandChip> createState() => _CommandChipState();
}

class _CommandChipState extends State<_CommandChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.color;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: NoctaliaMetrics.fast,
          curve: NoctaliaMetrics.spatial,
          padding: const EdgeInsets.symmetric(
            horizontal: NoctaliaMetrics.spaceMd,
            vertical: NoctaliaMetrics.spaceSm,
          ),
          decoration: BoxDecoration(
            color: widget.selected
                ? c.accent
                : _hovered
                ? c.capsuleHover
                : c.surface.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: widget.selected ? c.accent : c.cardBorder,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              BarGlyph(
                widget.command.icon,
                size: 13,
                color: widget.selected ? c.onAccent : c.textMuted,
              ),
              const SizedBox(width: NoctaliaMetrics.spaceXs + 1),
              Text(
                widget.zh ? widget.command.zhLabel : widget.command.label,
                style: TextStyle(
                  fontSize: NoctaliaMetrics.fontMini,
                  fontWeight: FontWeight.w600,
                  color: widget.selected ? c.onAccent : c.text,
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

class _LauncherFooter extends StatelessWidget {
  const _LauncherFooter({required this.color, required this.zh});

  final NoctaliaColors color;
  final bool zh;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: NoctaliaMetrics.cardPadding,
        vertical: NoctaliaMetrics.spaceSm,
      ),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: color.cardBorder)),
      ),
      child: Row(
        children: <Widget>[
          BarGlyph(KitIcons.sparkles, size: 11, color: color.accent),
          const SizedBox(width: NoctaliaMetrics.spaceSm),
          Text(
            zh ? '↑↓ 选择  Enter 打开  Esc 关闭' : '↑↓ select  Enter open  Esc close',
            style: TextStyle(
              fontSize: NoctaliaMetrics.fontMini,
              color: color.textFaint,
              decoration: TextDecoration.none,
            ),
          ),
          const Spacer(),
          Text(
            zh ? 'Noctalia 启动器' : 'Noctalia Launcher',
            style: TextStyle(
              fontSize: NoctaliaMetrics.fontMini,
              fontWeight: FontWeight.w600,
              color: color.textMuted,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickCommand {
  const _QuickCommand(this.label, this.zhLabel, this.icon, this.actionId);

  final String label;
  final String zhLabel;
  final IconData icon;
  final String actionId;
}
