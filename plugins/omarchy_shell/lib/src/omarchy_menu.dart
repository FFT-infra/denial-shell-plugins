import 'dart:async';

import 'package:denial_design/kit_icons.dart' show KitGlyph, KitIcons;
import 'package:denial_flutter_sdk/services.dart'
    show LaunchableApplication, ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show desktopNotificationsProvider;
import 'package:denial_module_engine/shell_pack_ui_sdk.dart'
    show KitModPanelScope, ShellSurfaceHostScope;
import 'package:denial_module_engine/shell_surface_runtime.dart'
    show shellSurfaceRuntime;
import 'package:denial_services/caffeine.dart' show caffeineProvider;
import 'package:denial_services/night_light.dart' show NightLight;
import 'package:denial_services/screen_tools.dart' show ScreenTools;
import 'package:flutter/services.dart'
    show KeyDownEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'omarchy_common.dart';
import 'omarchy_theme.dart';

enum _MenuMode { apps, themes, system, power }

class _MenuRow {
  const _MenuRow({
    required this.label,
    required this.detail,
    required this.icon,
    required this.onRun,
    this.leading,
    this.active = false,
    this.accent = false,
  });

  final String label;
  final String detail;
  final IconData icon;
  final VoidCallback onRun;
  final Widget? leading;
  final bool active;
  final bool accent;
}

/// 1:1 Walker / omarchy-menu: a keyboard-first square card with a 2px accent
/// border, a `> ` prompt with instant filtering, `[1] APPS [2] THEMES
/// [3] SYSTEM [4] POWER` tabs, and Up/Down/Enter/Esc/Tab navigation.
class OmarchyMenuSurface extends ConsumerStatefulWidget {
  const OmarchyMenuSurface({
    required this.services,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;

  @override
  ConsumerState<OmarchyMenuSurface> createState() => _OmarchyMenuSurfaceState();
}

class _OmarchyMenuSurfaceState extends ConsumerState<OmarchyMenuSurface> {
  final TextEditingController _query = TextEditingController();
  final FocusNode _focus = FocusNode(debugLabel: 'omarchy.menu.prompt');
  _MenuMode _mode = _MenuMode.apps;
  int _selected = 0;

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

  void _setMode(_MenuMode mode) {
    setState(() {
      _mode = mode;
      _selected = 0;
    });
  }

  void _dismiss() {
    omarchyDispatch('surface.close');
  }

  String get _needle => _query.text.trim().toLowerCase();

  bool _matches(String label, String detail) =>
      _needle.isEmpty ||
      label.toLowerCase().contains(_needle) ||
      detail.toLowerCase().contains(_needle);

  List<_MenuRow> _rows(
    BuildContext context,
    List<LaunchableApplication> apps,
  ) {
    final zh = omarchyChinese(context);
    final rows = <_MenuRow>[];
    switch (_mode) {
      case _MenuMode.apps:
        for (final app in apps) {
          if (!_matches(app.name, app.appId)) continue;
          rows.add(
            _MenuRow(
              label: app.name,
              detail: app.appId,
              icon: KitIcons.squareGrid,
              leading: SizedBox(
                width: 18,
                height: 18,
                child: widget.services.buildApplicationIcon(
                  context,
                  app.appId,
                ),
              ),
              onRun: () {
                unawaited(widget.services.launchApplication(app.id));
                _dismiss();
              },
            ),
          );
          if (rows.length >= 18) break;
        }
      case _MenuMode.themes:
        final activeId = OmarchyThemes.effectiveEntry.id;
        for (final theme in OmarchyThemes.all) {
          if (!_matches(theme.label, theme.id)) continue;
          rows.add(
            _MenuRow(
              label: theme.label,
              detail: theme.id,
              icon: KitIcons.paintbrushFill,
              active: theme.id == activeId,
              accent: true,
              onRun: () {
                OmarchyThemes.select(theme.id);
                _dismiss();
              },
            ),
          );
        }
      case _MenuMode.system:
        final systemRows = <_MenuRow>[
          _MenuRow(
            label: zh ? '设置' : 'Settings',
            detail: 'panel.settings',
            icon: KitIcons.gear,
            onRun: () {
              _dismiss();
              omarchyDispatch(
                'panel.settings',
                params: const <String, Object?>{'page': 'appearance'},
              );
            },
          ),
          _MenuRow(
            label: zh ? '控制中心' : 'Control Center',
            detail: 'surface.toggle primaryPanel',
            icon: KitIcons.sliderHorizontal3,
            onRun: () => omarchyToggleSlot('primaryPanel'),
          ),
          _MenuRow(
            label: zh ? '通知' : 'Notifications',
            detail: 'surface.toggle notificationPanel',
            icon: KitIcons.bell,
            onRun: () => omarchyToggleSlot('notificationPanel'),
          ),
          _MenuRow(
            label: zh ? '截图' : 'Screenshot',
            detail: 'capture.region',
            icon: KitIcons.camera,
            onRun: () {
              unawaited(ScreenTools.captureRegion());
              _dismiss();
            },
          ),
          _MenuRow(
            label: zh ? '夜览' : 'Night Light',
            detail: 'display.toggle_night_light',
            icon: KitIcons.moon,
            active: NightLight.enabled.value,
            onRun: () {
              unawaited(NightLight.toggle());
              _dismiss();
            },
          ),
          _MenuRow(
            label: zh ? '勿扰' : 'Do Not Disturb',
            detail: 'notifications.toggle_dnd',
            icon: KitIcons.bellSlash,
            active: ref.read(desktopNotificationsProvider).doNotDisturb,
            onRun: () {
              ref
                  .read(desktopNotificationsProvider.notifier)
                  .toggleDoNotDisturb();
              _dismiss();
            },
          ),
          _MenuRow(
            label: zh ? '保持唤醒' : 'Caffeine',
            detail: 'power.caffeine_toggle',
            icon: KitIcons.boltFill,
            active: ref.read(caffeineProvider).active,
            onRun: () {
              unawaited(ref.read(caffeineProvider.notifier).toggle());
              _dismiss();
            },
          ),
          _MenuRow(
            label: zh ? '锁定' : 'Lock',
            detail: 'power.lock',
            icon: KitIcons.lock,
            onRun: () {
              _dismiss();
              omarchyDispatch('power.lock');
            },
          ),
        ];
        for (final row in systemRows) {
          if (_matches(row.label, row.detail)) rows.add(row);
        }
      case _MenuMode.power:
        void power(String actionId) {
          _dismiss();
          omarchyDispatch(actionId);
        }

        final powerRows = <_MenuRow>[
          _MenuRow(
            label: zh ? '锁定' : 'Lock',
            detail: 'power.lock',
            icon: KitIcons.lock,
            onRun: () => power('power.lock'),
          ),
          _MenuRow(
            label: zh ? '注销' : 'Log Out',
            detail: 'power.logout',
            icon: KitIcons.arrowUp,
            onRun: () => power('power.logout'),
          ),
          _MenuRow(
            label: zh ? '挂起' : 'Suspend',
            detail: 'power.suspend',
            icon: KitIcons.moon,
            onRun: () => power('power.suspend'),
          ),
          _MenuRow(
            label: zh ? '重启' : 'Reboot',
            detail: 'power.reboot',
            icon: KitIcons.arrowClockwise,
            onRun: () => power('power.reboot'),
          ),
          _MenuRow(
            label: zh ? '关机' : 'Shut Down',
            detail: 'power.poweroff',
            icon: KitIcons.power,
            onRun: () => power('power.poweroff'),
          ),
        ];
        for (final row in powerRows) {
          if (_matches(row.label, row.detail)) rows.add(row);
        }
    }
    return rows;
  }

  KeyEventResult _handleKey(KeyEvent event, List<_MenuRow> rows) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final count = rows.length;
    if (key == LogicalKeyboardKey.arrowDown) {
      if (count > 0) {
        setState(() => _selected = (_selected + 1) % count);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      if (count > 0) {
        setState(() => _selected = (_selected <= 0 ? count : _selected) - 1);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.tab) {
      final next = (_mode.index + 1) % _MenuMode.values.length;
      _setMode(_MenuMode.values[next]);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (count > 0 && _selected >= 0 && _selected < count) {
        rows[_selected].onRun();
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      _dismiss();
      return KeyEventResult.handled;
    }
    if (_query.text.isEmpty) {
      final digit = switch (key) {
        LogicalKeyboardKey.digit1 ||
        LogicalKeyboardKey.numpad1 => 0,
        LogicalKeyboardKey.digit2 ||
        LogicalKeyboardKey.numpad2 => 1,
        LogicalKeyboardKey.digit3 ||
        LogicalKeyboardKey.numpad3 => 2,
        LogicalKeyboardKey.digit4 ||
        LogicalKeyboardKey.numpad4 => 3,
        _ => -1,
      };
      if (digit >= 0) {
        _setMode(_MenuMode.values[digit]);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    final zh = omarchyChinese(context);
    final apps = ref.watch(widget.services.applications);
    final rows = _rows(context, apps);
    final selected = rows.isEmpty ? -1 : _selected.clamp(0, rows.length - 1);
    return Focus(
      onKeyEvent: (node, event) => _handleKey(event, rows),
      child: OmarchyPanel(
        color: c.background,
        borderColor: c.accent,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _MenuHeader(
              mode: _mode,
              zh: zh,
              onMode: _setMode,
              onClose: _dismiss,
            ),
            _PromptRow(
              controller: _query,
              focusNode: _focus,
              count: rows.length,
              zh: zh,
            ),
            Container(height: 1, color: c.outline),
            if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: OmarchyMetrics.spaceHuge * 2,
                ),
                child: Center(
                  child: Text(
                    zh ? '没有匹配项' : 'No matches',
                    style: c.textStyle(
                      size: OmarchyMetrics.fontBody,
                      color: c.faint,
                    ),
                  ),
                ),
              )
            else
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    vertical: OmarchyMetrics.spaceSm,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (var i = 0; i < rows.length; i++)
                        _MenuRowView(
                          row: rows[i],
                          selected: i == selected,
                        ),
                    ],
                  ),
                ),
              ),
            Container(height: 1, color: c.outline),
            _MenuFooter(zh: zh),
          ],
        ),
      ),
    );
  }
}

class _MenuHeader extends StatelessWidget {
  const _MenuHeader({
    required this.mode,
    required this.zh,
    required this.onMode,
    required this.onClose,
  });

  final _MenuMode mode;
  final bool zh;
  final ValueChanged<_MenuMode> onMode;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    final labels = <String>[
      zh ? '应用' : 'APPS',
      zh ? '主题' : 'THEMES',
      zh ? '系统' : 'SYSTEM',
      zh ? '电源' : 'POWER',
    ];
    return Container(
      height: OmarchyMetrics.controlHeight,
      padding: const EdgeInsets.symmetric(horizontal: OmarchyMetrics.spaceLg),
      decoration: BoxDecoration(
        color: c.panel,
        border: Border(bottom: BorderSide(color: c.outline, width: 1)),
      ),
      child: Row(
        children: <Widget>[
          Text(
            'OMARCHY',
            style: c.textStyle(
              size: OmarchyMetrics.fontSmall,
              weight: FontWeight.w700,
              color: c.text,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(width: OmarchyMetrics.spaceXxl),
          for (var i = 0; i < _MenuMode.values.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: OmarchyMetrics.spaceSm),
            _MenuTab(
              label: '[${i + 1}] ${labels[i]}',
              active: mode.index == i,
              onTap: () => onMode(_MenuMode.values[i]),
            ),
          ],
          const Spacer(),
          OmarchyButton(
            padding: const EdgeInsets.symmetric(
              horizontal: OmarchyMetrics.spaceSm,
              vertical: OmarchyMetrics.spaceXxs,
            ),
            semanticLabel: zh ? '关闭' : 'Close',
            onTap: onClose,
            child: KitGlyph(KitIcons.xmark, size: 11, color: c.subtext),
          ),
        ],
      ),
    );
  }
}

class _MenuTab extends StatefulWidget {
  const _MenuTab({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_MenuTab> createState() => _MenuTabState();
}

class _MenuTabState extends State<_MenuTab> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    return Semantics(
      button: true,
      selected: widget.active,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: Container(
            height: 20,
            padding: const EdgeInsets.symmetric(
              horizontal: OmarchyMetrics.spaceSm,
            ),
            alignment: Alignment.center,
            color: widget.active
                ? c.accent
                : _hovered
                ? c.fillHover
                : const Color(0x00000000),
            child: Text(
              widget.label,
              style: c.textStyle(
                size: OmarchyMetrics.fontCaption,
                weight: FontWeight.w700,
                color: widget.active ? c.onAccent : c.subtext,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PromptRow extends StatelessWidget {
  const _PromptRow({
    required this.controller,
    required this.focusNode,
    required this.count,
    required this.zh,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final int count;
  final bool zh;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: OmarchyMetrics.spaceLg),
      color: c.panel,
      child: Row(
        children: <Widget>[
          Text(
            '>',
            style: c.textStyle(
              size: OmarchyMetrics.fontTitle,
              weight: FontWeight.w700,
              color: c.accent,
            ),
          ),
          const SizedBox(width: OmarchyMetrics.spaceMd),
          Expanded(
            child: EditableText(
              controller: controller,
              focusNode: focusNode,
              style: c.textStyle(
                size: OmarchyMetrics.fontTitle,
                weight: FontWeight.w500,
                color: c.text,
              ),
              cursorColor: c.accent,
              backgroundCursorColor: c.faint,
              selectionColor: c.accent.withValues(alpha: 0.3),
              maxLines: 1,
            ),
          ),
          const SizedBox(width: OmarchyMetrics.spaceLg),
          Text(
            '$count',
            style: c.textStyle(
              size: OmarchyMetrics.fontSmall,
              weight: FontWeight.w700,
              color: c.faint,
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuRowView extends StatefulWidget {
  const _MenuRowView({required this.row, required this.selected});

  final _MenuRow row;
  final bool selected;

  @override
  State<_MenuRowView> createState() => _MenuRowViewState();
}

class _MenuRowViewState extends State<_MenuRowView> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    final row = widget.row;
    final selected = widget.selected;
    final ink = selected
        ? (row.accent ? c.accent : c.text)
        : _hovered
        ? c.text
        : c.subtext;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: row.onRun,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: OmarchyMetrics.spaceLg),
          decoration: BoxDecoration(
            color: selected
                ? c.fillSelected
                : _hovered
                ? c.fillHover
                : const Color(0x00000000),
            border: Border(
              left: BorderSide(
                color: selected ? c.accent : const Color(0x00000000),
                width: 2,
              ),
            ),
          ),
          child: Row(
            children: <Widget>[
              if (row.leading != null) ...<Widget>[
                row.leading!,
                const SizedBox(width: OmarchyMetrics.spaceMd),
              ] else ...<Widget>[
                KitGlyph(
                  row.icon,
                  size: 13,
                  color: selected
                      ? c.accent
                      : row.active
                      ? c.accent
                      : c.faint,
                ),
                const SizedBox(width: OmarchyMetrics.spaceMd),
              ],
              Expanded(
                child: Text(
                  row.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: c.textStyle(
                    size: OmarchyMetrics.fontBody,
                    weight: selected || row.active
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: ink,
                  ),
                ),
              ),
              if (row.active)
                Padding(
                  padding: const EdgeInsets.only(right: OmarchyMetrics.spaceMd),
                  child: Text(
                    '[x]',
                    style: c.textStyle(
                      size: OmarchyMetrics.fontSmall,
                      weight: FontWeight.w700,
                      color: c.accent,
                    ),
                  ),
                ),
              Text(
                row.detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: c.textStyle(
                  size: OmarchyMetrics.fontCaption,
                  color: c.faint,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuFooter extends StatelessWidget {
  const _MenuFooter({required this.zh});

  final bool zh;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    final hint = zh
        ? '↑↓ 选择   ↵ 执行   TAB 切换模式   ESC 关闭'
        : '↑↓ select   ENTER run   TAB mode   ESC close';
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: OmarchyMetrics.spaceLg),
      alignment: Alignment.centerLeft,
      color: c.panel,
      child: Text(
        hint,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: c.textStyle(
          size: OmarchyMetrics.fontCaption,
          weight: FontWeight.w700,
          color: c.faint,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}
