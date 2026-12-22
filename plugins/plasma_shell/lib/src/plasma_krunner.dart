import 'dart:async';

import 'package:denial_design/kit_form_controls.dart' show KitTextField;
import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/services.dart'
    show LaunchableApplication, ShellServices;
import 'package:denial_module_engine/shell_pack_ui_sdk.dart'
    show KitModPanelScope, ShellSurfaceHostScope;
import 'package:denial_module_engine/shell_surface_runtime.dart'
    show shellSurfaceRuntime;
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, KeyDownEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'plasma_common.dart';
import 'plasma_krunner_eval.dart';
import 'plasma_theme.dart';

enum _KRunnerSection { calculator, applications, system }

final class _KRunnerEntry {
  const _KRunnerEntry({
    required this.section,
    required this.title,
    required this.subtitle,
    required this.onActivate,
    this.icon,
    this.app,
    this.badge,
    this.danger = false,
  });

  final _KRunnerSection section;
  final String title;
  final String subtitle;
  final VoidCallback onActivate;
  final IconData? icon;
  final LaunchableApplication? app;
  final String? badge;
  final bool danger;
}

final class _KRunnerCommand {
  const _KRunnerCommand({
    required this.enTitle,
    required this.zhTitle,
    required this.enSubtitle,
    required this.zhSubtitle,
    required this.keywords,
    required this.icon,
    required this.onRun,
    this.danger = false,
  });

  final String enTitle;
  final String zhTitle;
  final String enSubtitle;
  final String zhSubtitle;
  final String keywords;
  final IconData icon;
  final VoidCallback onRun;
  final bool danger;
}

/// 1:1 KDE Plasma 6 Breeze KRunner top-center quick-command bar
/// (`atomId: 'plasma.krunner'`, slot `omniLauncher`).
///
/// Combines instant application search, a live Calculator runner with
/// Enter-to-copy, and Plasma system/session commands routed through confirmed
/// canonical shell actions.
class PlasmaKRunnerSurface extends ConsumerStatefulWidget {
  const PlasmaKRunnerSurface({
    required this.services,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;

  @override
  ConsumerState<PlasmaKRunnerSurface> createState() =>
      _PlasmaKRunnerSurfaceState();
}

class _PlasmaKRunnerSurfaceState extends ConsumerState<PlasmaKRunnerSurface> {
  final TextEditingController _query = TextEditingController();
  final FocusNode _searchFocus = FocusNode(debugLabel: 'plasma.krunner.search');
  int _selected = 0;
  String? _copiedValue;
  Timer? _copiedTimer;

  late final List<_KRunnerCommand> _commands = <_KRunnerCommand>[
    _KRunnerCommand(
      enTitle: 'System Settings',
      zhTitle: '系统设置',
      enSubtitle: 'Configure KDE Plasma appearance and panels',
      zhSubtitle: '配置 KDE Plasma 外观、面板与桌面设置',
      keywords: 'settings systemsettings preferences appearance theme config 设置 系统',
      icon: KitIcons.gear,
      onRun: () {
        _dismiss();
        plasmaDispatch(
          'panel.settings',
          params: const <String, Object?>{'page': 'appearance'},
        );
      },
    ),
    _KRunnerCommand(
      enTitle: 'Toggle Dark / Light Theme',
      zhTitle: '切换深色 / 浅色外观',
      enSubtitle: 'Switch between Breeze Dark and Breeze Light',
      zhSubtitle: '在 Breeze 深色与浅色外观间切换',
      keywords: 'theme dark light breeze appearance color 深色 浅色 主题 外观',
      icon: KitIcons.moon,
      onRun: () {
        _dismiss();
        plasmaDispatch('theme.toggle');
      },
    ),
    _KRunnerCommand(
      enTitle: 'System Tray',
      zhTitle: '系统托盘',
      enSubtitle: 'Open networks, audio, Bluetooth, and power applets',
      zhSubtitle: '打开网络、音频、蓝牙与电源小程序',
      keywords: 'tray status network wifi audio bluetooth power 托盘 网络 音量 蓝牙',
      icon: KitIcons.sliderHorizontal3,
      onRun: () => plasmaOpenTray(PlasmaTrayTab.overview),
    ),
    _KRunnerCommand(
      enTitle: 'Clipboard History',
      zhTitle: '剪贴板历史',
      enSubtitle: 'Browse and paste recent Klipper entries',
      zhSubtitle: '浏览并粘贴最近的剪贴板记录',
      keywords: 'clipboard klipper copy paste history 剪贴板 粘贴 复制',
      icon: KitIcons.clipboard,
      onRun: () => plasmaOpenTray(PlasmaTrayTab.clipboard),
    ),
    _KRunnerCommand(
      enTitle: 'Region Screenshot (Spectacle)',
      zhTitle: '区域截图 (Spectacle)',
      enSubtitle: 'Capture a rectangular region of the screen',
      zhSubtitle: '框选并截取屏幕局部区域',
      keywords: 'screenshot capture spectacle region snip 截图 区域',
      icon: KitIcons.camera,
      onRun: () {
        _dismiss();
        plasmaDispatch('capture.region');
      },
    ),
    _KRunnerCommand(
      enTitle: 'Full Screenshot (Spectacle)',
      zhTitle: '全屏截图 (Spectacle)',
      enSubtitle: 'Capture the entire display',
      zhSubtitle: '截取整个屏幕画面',
      keywords: 'screenshot capture spectacle full screen 全屏 截图',
      icon: KitIcons.display,
      onRun: () {
        _dismiss();
        plasmaDispatch('capture.full');
      },
    ),
    _KRunnerCommand(
      enTitle: 'Color Picker',
      zhTitle: '屏幕取色器',
      enSubtitle: 'Pick a color anywhere on screen',
      zhSubtitle: '吸取屏幕任意像素颜色',
      keywords: 'color picker eyedropper hex 取色 颜色',
      icon: KitIcons.dropFill,
      onRun: () {
        _dismiss();
        plasmaDispatch('capture.color_picker');
      },
    ),
    _KRunnerCommand(
      enTitle: 'Peek at Desktop',
      zhTitle: '显示桌面',
      enSubtitle: 'Toggle minimizing windows to reveal the desktop',
      zhSubtitle: '最小化或恢复窗口以查看桌面',
      keywords: 'desktop peek minimize windows show 显示桌面 桌面',
      icon: KitIcons.desktopcomputer,
      onRun: () {
        _dismiss();
        plasmaDispatch('window.toggle_desktop');
      },
    ),
    _KRunnerCommand(
      enTitle: 'Lock Screen',
      zhTitle: '锁定屏幕',
      enSubtitle: 'Lock the current Plasma session',
      zhSubtitle: '锁定当前 Plasma 会话',
      keywords: 'lock screen session security 锁屏 锁定',
      icon: KitIcons.lock,
      onRun: () {
        _dismiss();
        plasmaDispatch('power.lock');
      },
    ),
    _KRunnerCommand(
      enTitle: 'Sleep',
      zhTitle: '挂起',
      enSubtitle: 'Suspend the system to memory',
      zhSubtitle: '将系统挂起到内存',
      keywords: 'sleep suspend standby power 睡眠 挂起 休眠',
      icon: KitIcons.moonFill,
      onRun: () {
        _dismiss();
        plasmaDispatch('power.suspend');
      },
    ),
    _KRunnerCommand(
      enTitle: 'Restart',
      zhTitle: '重新启动',
      enSubtitle: 'Confirm and reboot the system',
      zhSubtitle: '确认后重启系统',
      keywords: 'restart reboot power 重启 重新启动',
      icon: KitIcons.arrowClockwise,
      onRun: () {
        _dismiss();
        plasmaDispatch('power.reboot');
      },
    ),
    _KRunnerCommand(
      enTitle: 'Shut Down',
      zhTitle: '关机',
      enSubtitle: 'Confirm and power off the system',
      zhSubtitle: '确认后关闭电源',
      keywords: 'shutdown poweroff halt power 关机 关闭电源',
      icon: KitIcons.power,
      danger: true,
      onRun: () {
        _dismiss();
        plasmaDispatch('power.poweroff');
      },
    ),
    _KRunnerCommand(
      enTitle: 'Log Out',
      zhTitle: '注销',
      enSubtitle: 'Confirm and end the current session',
      zhSubtitle: '确认后退出当前会话',
      keywords: 'logout signout session exit 注销 退出登录',
      icon: KitIcons.person,
      onRun: () {
        _dismiss();
        plasmaDispatch('power.logout');
      },
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _consumePendingQuery();
      _searchFocus.requestFocus();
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
    _copiedTimer?.cancel();
    _query.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _dismiss() => plasmaClosePanel();

  void _launchApp(LaunchableApplication app) {
    unawaited(widget.services.launchApplication(app.id));
    _dismiss();
  }

  void _copyMath(PlasmaMathResult mathResult) {
    unawaited(Clipboard.setData(ClipboardData(text: mathResult.formatted)));
    _copiedTimer?.cancel();
    setState(() => _copiedValue = mathResult.formatted);
    _copiedTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) _dismiss();
    });
  }

  List<_KRunnerEntry> _buildEntries(
    List<LaunchableApplication> apps,
    bool zh,
  ) {
    final raw = _query.text.trim();
    final q = raw.toLowerCase();
    final entries = <_KRunnerEntry>[];

    final mathResult = plasmaEvaluateMath(raw);
    if (mathResult != null) {
      final copied = _copiedValue == mathResult.formatted;
      entries.add(
        _KRunnerEntry(
          section: _KRunnerSection.calculator,
          title: '= ${mathResult.formatted}',
          subtitle: mathResult.expression,
          icon: KitIcons.sparkles,
          badge: copied
              ? (zh ? '已复制' : 'Copied')
              : (zh ? '按 Enter 复制' : 'Enter to copy'),
          onActivate: () => _copyMath(mathResult),
        ),
      );
    }

    final matchedApps = _rankApps(apps, q).take(q.isEmpty ? 5 : 6);
    for (final app in matchedApps) {
      entries.add(
        _KRunnerEntry(
          section: _KRunnerSection.applications,
          title: app.name,
          subtitle: app.appId,
          app: app,
          onActivate: () => _launchApp(app),
        ),
      );
    }

    final matchedCommands = _commands
        .where((cmd) {
          if (q.isEmpty) return true;
          return cmd.enTitle.toLowerCase().contains(q) ||
              cmd.zhTitle.toLowerCase().contains(q) ||
              cmd.enSubtitle.toLowerCase().contains(q) ||
              cmd.zhSubtitle.toLowerCase().contains(q) ||
              cmd.keywords.toLowerCase().contains(q);
        })
        .take(q.isEmpty ? 4 : 6);
    for (final cmd in matchedCommands) {
      entries.add(
        _KRunnerEntry(
          section: _KRunnerSection.system,
          title: zh ? cmd.zhTitle : cmd.enTitle,
          subtitle: zh ? cmd.zhSubtitle : cmd.enSubtitle,
          icon: cmd.icon,
          danger: cmd.danger,
          onActivate: cmd.onRun,
        ),
      );
    }

    return entries;
  }

  List<LaunchableApplication> _rankApps(
    List<LaunchableApplication> apps,
    String query,
  ) {
    if (query.isEmpty) {
      final sorted = apps.toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return sorted;
    }
    final startsWith = <LaunchableApplication>[];
    final contains = <LaunchableApplication>[];
    for (final app in apps) {
      final name = app.name.toLowerCase();
      final id = app.appId.toLowerCase();
      if (name.startsWith(query) || id.startsWith(query)) {
        startsWith.add(app);
      } else if (name.contains(query) || id.contains(query)) {
        contains.add(app);
      }
    }
    startsWith.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    contains.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return <LaunchableApplication>[...startsWith, ...contains];
  }

  KeyEventResult _onKey(KeyEvent event, List<_KRunnerEntry> entries) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _dismiss();
      return KeyEventResult.handled;
    }
    if (entries.isEmpty) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowDown) {
      setState(() => _selected = (_selected + 1) % entries.length);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      setState(
        () => _selected = _selected <= 0 ? entries.length - 1 : _selected - 1,
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      final index = _selected.clamp(0, entries.length - 1);
      entries[index].onActivate();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    final zh = kitIsChinese(context);
    final apps = ref.watch(widget.services.applications);
    final entries = _buildEntries(apps, zh);
    final activeIndex = entries.isEmpty
        ? -1
        : _selected.clamp(0, entries.length - 1);

    return Focus(
      onKeyEvent: (node, event) => _onKey(event, entries),
      child: PlasmaPlate(
        radius: PlasmaMetrics.popupRadius,
        fill: c.cardFill,
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(PlasmaMetrics.popupRadius),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Iconic Plasma 6 Breeze 2px top accent bar.
              Container(height: 2, color: c.accent),
              _KRunnerSearchBar(
                controller: _query,
                focusNode: _searchFocus,
                zh: zh,
                color: c,
                onOpenSettings: () {
                  _dismiss();
                  plasmaDispatch(
                    'panel.settings',
                    params: const <String, Object?>{'page': 'appearance'},
                  );
                },
                onClose: _dismiss,
              ),
              Container(height: 1, color: c.cardBorder),
              Flexible(
                child: entries.isEmpty
                    ? _KRunnerEmptyState(
                        zh: zh,
                        query: _query.text.trim(),
                        color: c,
                      )
                    : _KRunnerResultsList(
                        entries: entries,
                        activeIndex: activeIndex,
                        zh: zh,
                        services: widget.services,
                        color: c,
                        onHover: (index) {
                          if (_selected != index) {
                            setState(() => _selected = index);
                          }
                        },
                      ),
              ),
              Container(height: 1, color: c.cardBorder),
              _KRunnerFooter(count: entries.length, zh: zh, color: c),
            ],
          ),
        ),
      ),
    );
  }
}

class _KRunnerSearchBar extends StatelessWidget {
  const _KRunnerSearchBar({
    required this.controller,
    required this.focusNode,
    required this.zh,
    required this.color,
    required this.onOpenSettings,
    required this.onClose,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool zh;
  final PlasmaColors color;
  final VoidCallback onOpenSettings;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = color;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      child: Row(
        children: <Widget>[
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: c.accentSoft,
              borderRadius: BorderRadius.circular(PlasmaMetrics.controlRadius),
            ),
            child: Center(
              child: BarGlyph(KitIcons.search, size: 14, color: c.accent),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: KitTextField(
              controller: controller,
              focusNode: focusNode,
              hintText: zh
                  ? '搜索应用、计算表达式或运行系统命令...'
                  : 'Search applications, calculate, or run commands...',
              autofocus: true,
              showClearButton: true,
            ),
          ),
          const SizedBox(width: 6),
          _KRunnerIconButton(
            icon: KitIcons.gear,
            label: zh ? '系统设置' : 'System Settings',
            color: c,
            onTap: onOpenSettings,
          ),
          const SizedBox(width: 2),
          _KRunnerIconButton(
            icon: KitIcons.xmark,
            label: zh ? '关闭 KRunner' : 'Close KRunner',
            color: c,
            onTap: onClose,
          ),
        ],
      ),
    );
  }
}

class _KRunnerIconButton extends StatelessWidget {
  const _KRunnerIconButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final PlasmaColors color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = color;
    return PlasmaTappable(
      onTap: onTap,
      radius: PlasmaMetrics.controlRadius,
      semanticLabel: label,
      builder: (context, hovered, pressed) => Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: pressed
              ? c.pressed
              : (hovered ? c.hover : const Color(0x00000000)),
          borderRadius: BorderRadius.circular(PlasmaMetrics.controlRadius),
        ),
        child: Center(child: BarGlyph(icon, size: 13, color: c.subtext)),
      ),
    );
  }
}

class _KRunnerResultsList extends StatelessWidget {
  const _KRunnerResultsList({
    required this.entries,
    required this.activeIndex,
    required this.zh,
    required this.services,
    required this.color,
    required this.onHover,
  });

  final List<_KRunnerEntry> entries;
  final int activeIndex;
  final bool zh;
  final ShellServices services;
  final PlasmaColors color;
  final ValueChanged<int> onHover;

  String _sectionLabel(_KRunnerSection section) => switch (section) {
    _KRunnerSection.calculator => zh ? '计算器' : 'Calculator',
    _KRunnerSection.applications => zh ? '应用程序' : 'Applications',
    _KRunnerSection.system => zh ? '系统与会话' : 'System & Session',
  };

  @override
  Widget build(BuildContext context) {
    final c = color;
    final children = <Widget>[];
    _KRunnerSection? currentSection;

    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      if (entry.section != currentSection) {
        currentSection = entry.section;
        children.add(
          Padding(
            padding: EdgeInsets.fromLTRB(
              14,
              children.isEmpty ? 8 : 10,
              14,
              4,
            ),
            child: Text(
              _sectionLabel(entry.section),
              style: c.textStyle(
                size: 11,
                weight: FontWeight.w600,
                color: c.faint,
              ),
            ),
          ),
        );
      }
      children.add(
        _KRunnerRow(
          entry: entry,
          selected: i == activeIndex,
          services: services,
          color: c,
          onHover: () => onHover(i),
        ),
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 360),
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

class _KRunnerRow extends StatelessWidget {
  const _KRunnerRow({
    required this.entry,
    required this.selected,
    required this.services,
    required this.color,
    required this.onHover,
  });

  final _KRunnerEntry entry;
  final bool selected;
  final ShellServices services;
  final PlasmaColors color;
  final VoidCallback onHover;

  @override
  Widget build(BuildContext context) {
    final c = color;
    final isCalc = entry.section == _KRunnerSection.calculator;
    final iconColor = entry.danger
        ? c.danger
        : (isCalc || selected ? c.accent : c.subtext);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1.5),
      child: MouseRegion(
        onEnter: (_) => onHover(),
        child: PlasmaTappable(
          onTap: entry.onActivate,
          selected: selected,
          radius: PlasmaMetrics.controlRadius,
          semanticLabel: entry.title,
          builder: (context, hovered, pressed) {
            final bg = pressed
                ? c.pressed
                : (selected
                    ? c.selected
                    : (hovered ? c.hover : const Color(0x00000000)));
            return Container(
              padding: const EdgeInsets.fromLTRB(8, 7, 10, 7),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(
                  PlasmaMetrics.controlRadius,
                ),
                border: Border.all(
                  color: selected
                      ? c.accent.withValues(alpha: 0.45)
                      : const Color(0x00000000),
                  width: 1,
                ),
              ),
              child: Row(
                children: <Widget>[
                  AnimatedContainer(
                    duration: PlasmaMetrics.fast,
                    width: 3,
                    height: isCalc ? 26 : 20,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: selected ? c.accent : const Color(0x00000000),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: entry.app != null
                        ? services.buildApplicationIcon(
                            context,
                            entry.app!.appId,
                          )
                        : DecoratedBox(
                            decoration: BoxDecoration(
                              color: isCalc
                                  ? c.accentSoft
                                  : (c.isDark
                                      ? const Color(0x14FFFFFF)
                                      : const Color(0x0D000000)),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Center(
                              child: BarGlyph(
                                entry.icon ?? KitIcons.sparkles,
                                size: 15,
                                color: iconColor,
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          entry.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: c.textStyle(
                            size: isCalc ? 15 : 13,
                            weight: isCalc || selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: entry.danger ? c.danger : c.text,
                          ),
                        ),
                        if (entry.subtitle.isNotEmpty)
                          Text(
                            entry.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: c.textStyle(size: 11, color: c.faint),
                          ),
                      ],
                    ),
                  ),
                  if (entry.badge != null) ...<Widget>[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: c.accentSoft,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        entry.badge!,
                        style: c.textStyle(
                          size: 10.5,
                          weight: FontWeight.w600,
                          color: c.accent,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _KRunnerEmptyState extends StatelessWidget {
  const _KRunnerEmptyState({
    required this.zh,
    required this.query,
    required this.color,
  });

  final bool zh;
  final String query;
  final PlasmaColors color;

  @override
  Widget build(BuildContext context) {
    final c = color;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          BarGlyph(KitIcons.search, size: 22, color: c.faint),
          const SizedBox(height: 8),
          Text(
            zh ? '未找到匹配“$query”的结果' : 'No matches for "$query"',
            style: c.textStyle(size: 13, color: c.subtext),
          ),
          const SizedBox(height: 3),
          Text(
            zh
                ? '可尝试搜索应用名称、系统命令或输入算式 (如 1024*8)'
                : 'Try an app name, system command, or math expression (e.g. 1024*8)',
            style: c.textStyle(size: 11, color: c.faint),
          ),
        ],
      ),
    );
  }
}

class _KRunnerFooter extends StatelessWidget {
  const _KRunnerFooter({
    required this.count,
    required this.zh,
    required this.color,
  });

  final int count;
  final bool zh;
  final PlasmaColors color;

  @override
  Widget build(BuildContext context) {
    final c = color;
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      color: c.isDark ? const Color(0x14000000) : const Color(0x0A000000),
      child: Row(
        children: <Widget>[
          Text(
            zh ? 'KRunner' : 'KRunner',
            style: c.textStyle(
              size: 10.5,
              weight: FontWeight.w600,
              color: c.accent,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            zh
                ? '↑↓ 选择   Enter 执行   Esc 关闭'
                : 'Up/Down Select   Enter Run   Esc Close',
            style: c.textStyle(size: 10.5, color: c.faint),
          ),
          const Spacer(),
          Text(
            zh ? '$count 项结果' : '$count results',
            style: c.textStyle(size: 10.5, color: c.faint),
          ),
        ],
      ),
    );
  }
}
