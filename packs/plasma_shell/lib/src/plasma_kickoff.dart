import 'dart:async';
import 'dart:math' as math;

import 'package:denial_design/kit_form_controls.dart' show KitTextField;
import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/services.dart'
    show LaunchableApplication, ShellServices;
import 'package:denial_flutter_sdk/state.dart' show SessionPowerAction;
import 'package:flutter/services.dart'
    show KeyDownEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'plasma_common.dart';
import 'plasma_theme.dart';

enum _KickoffCategory { favorites, all, system, utilities, network, development }

enum _KickoffFooterTab { applications, places }

/// 1:1 KDE Plasma 6 Breeze Kickoff launcher (`atomId: 'plasma.kickoff'`, slot
/// `launcherPanel`).
///
/// Header avatar and account name over a Breeze search field, a two-column
/// body with the left category rail and the right application grid, and a
/// footer with Applications / Places tabs and Sleep, Restart, Shut Down, and
/// Log Out.
class PlasmaKickoffSurface extends ConsumerStatefulWidget {
  const PlasmaKickoffSurface({
    required this.services,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;

  @override
  ConsumerState<PlasmaKickoffSurface> createState() =>
      _PlasmaKickoffSurfaceState();
}

class _PlasmaKickoffSurfaceState extends ConsumerState<PlasmaKickoffSurface> {
  final TextEditingController _query = TextEditingController();
  final FocusNode _searchFocus = FocusNode(debugLabel: 'plasma.kickoff.search');
  _KickoffCategory _category = _KickoffCategory.favorites;
  _KickoffFooterTab _footer = _KickoffFooterTab.applications;
  int _selected = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
    _query.addListener(() => setState(() => _selected = 0));
  }

  @override
  void dispose() {
    _query.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _dismiss() {
    plasmaToggleSlot('launcherPanel');
  }

  void _launch(LaunchableApplication app) {
    unawaited(widget.services.launchApplication(app.id));
    _dismiss();
  }

  bool _matchesCategory(LaunchableApplication app, _KickoffCategory category) {
    final id = app.appId.toLowerCase();
    final name = app.name.toLowerCase();
    final haystack = '$id $name';
    return switch (category) {
      _KickoffCategory.favorites => _isFavorite(app),
      _KickoffCategory.all => true,
      _KickoffCategory.system => _any(haystack, const <String>[
        'settings',
        'systemsettings',
        'system',
        'info',
        'about',
        'discover',
        'software',
        'update',
        'package',
        'kcm',
        'dolphin',
        'konsole',
      ]),
      _KickoffCategory.utilities => _any(haystack, const <String>[
        'ark',
        'kate',
        'text',
        'editor',
        'calc',
        'calculator',
        'screenshot',
        'spectacle',
        'file',
        'folder',
        'terminal',
        'console',
        'clock',
        'archive',
      ]),
      _KickoffCategory.network => _any(haystack, const <String>[
        'network',
        'wifi',
        'browser',
        'firefox',
        'chrom',
        'mail',
        'kmail',
        'chat',
        'discord',
        'slack',
        'telegram',
        'signal',
        'ftp',
        'remote',
        'vpn',
      ]),
      _KickoffCategory.development => _any(haystack, const <String>[
        'code',
        'devel',
        'ide',
        'git',
        'terminal',
        'console',
        'python',
        'dart',
        'flutter',
        'android',
        'debug',
        'editor',
        'vim',
        'emacs',
      ]),
    };
  }

  static bool _any(String haystack, List<String> needles) =>
      needles.any(haystack.contains);

  /// Favorites mirror Plasma's curated default pins: the launcher, files, and
  /// the terminal, then whatever the host catalog marks as common.
  bool _isFavorite(LaunchableApplication app) {
    final id = app.appId.toLowerCase();
    final name = app.name.toLowerCase();
    final haystack = '$id $name';
    return _any(haystack, const <String>[
      'dolphin',
      'konsole',
      'firefox',
      'chrom',
      'systemsettings',
      'settings',
      'kate',
      'discover',
      'code',
      'terminal',
      'file',
      'browser',
    ]);
  }

  List<LaunchableApplication> _visibleApps(List<LaunchableApplication> apps) {
    final query = _query.text.trim().toLowerCase();
    Iterable<LaunchableApplication> pool = apps;
    if (query.isNotEmpty) {
      pool = apps.where(
        (app) =>
            app.name.toLowerCase().contains(query) ||
            app.appId.toLowerCase().contains(query),
      );
    } else {
      pool = apps.where((app) => _matchesCategory(app, _category));
    }
    final sorted = pool.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return sorted;
  }

  KeyEventResult _onKey(
    KeyEvent event,
    List<LaunchableApplication> apps,
  ) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _dismiss();
      return KeyEventResult.handled;
    }
    if (apps.isEmpty) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowDown) {
      setState(() => _selected = (_selected + 1) % apps.length);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      setState(
        () => _selected = _selected <= 0 ? apps.length - 1 : _selected - 1,
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      final index = _selected.clamp(0, apps.length - 1);
      _launch(apps[index]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _requestPower(SessionPowerAction action) async {
    _dismiss();
    final actionId = switch (action) {
      SessionPowerAction.lock => 'power.lock',
      SessionPowerAction.suspend => 'power.suspend',
      SessionPowerAction.reboot => 'power.reboot',
      SessionPowerAction.powerOff => 'power.poweroff',
      SessionPowerAction.logout => 'power.logout',
      _ => null,
    };
    if (actionId != null) plasmaDispatch(actionId);
  }

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    final zh = kitIsChinese(context);
    final apps = ref.watch(widget.services.applications);
    final visible = _visibleApps(apps);
    final user = plasmaUserName();

    final screenH = MediaQuery.sizeOf(context).height;
    final kickoffHeight = math.min(568.0, math.max(300.0, screenH - 110.0));

    return Focus(
      onKeyEvent: (node, event) => _onKey(event, visible),
      child: PlasmaPlate(
        radius: PlasmaMetrics.popupRadius,
        fill: c.cardFill,
        padding: EdgeInsets.zero,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final railWidth = constraints.maxWidth < 520.0 ? 124.0 : 176.0;
            return SizedBox(
              height: kickoffHeight,
              child: Column(
                children: <Widget>[
                  _KickoffHeader(
                    user: user,
                    zh: zh,
                    controller: _query,
                    focusNode: _searchFocus,
                    color: c,
                  ),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _CategoryRail(
                          width: railWidth,
                          selected: _category,
                          zh: zh,
                          onSelect: (category) => setState(() {
                            _category = category;
                            _selected = 0;
                          }),
                        ),
                        Container(width: 1, color: c.cardBorder),
                        Expanded(
                          child: _AppGrid(
                            apps: visible,
                            selected: _selected,
                            zh: zh,
                            query: _query.text.trim().isNotEmpty,
                            services: widget.services,
                            onLaunch: _launch,
                            onHover: (index) =>
                                setState(() => _selected = index),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(height: 1, color: c.cardBorder),
                  _KickoffFooter(
                    footer: _footer,
                    zh: zh,
                    onFooter: (f) => setState(() => _footer = f),
                    onPower: _requestPower,
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _KickoffHeader extends StatelessWidget {
  const _KickoffHeader({
    required this.user,
    required this.zh,
    required this.controller,
    required this.focusNode,
    required this.color,
  });

  final String user;
  final bool zh;
  final TextEditingController controller;
  final FocusNode focusNode;
  final PlasmaColors color;

  @override
  Widget build(BuildContext context) {
    final c = color;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              PlasmaAvatar(initial: plasmaUserInitial(user), size: 38),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      user,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: c.textStyle(size: 14, weight: FontWeight.w600),
                    ),
                    Text(
                      zh ? 'KDE Plasma 6 Breeze' : 'KDE Plasma 6 Breeze',
                      style: c.textStyle(size: 10.5, color: c.faint),
                    ),
                  ],
                ),
              ),
              PlasmaButton(
                label: zh ? '会话' : 'Session',
                icon: KitIcons.person,
                height: 28,
                onTap: () {
                  plasmaClosePanel();
                  plasmaDispatch(
                    'panel.settings',
                    params: const <String, Object?>{'page': 'appearance'},
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          KitTextField(
            controller: controller,
            focusNode: focusNode,
            hintText: zh ? '输入以搜索...' : 'Type to search...',
            autofocus: true,
            showClearButton: true,
            leading: BarGlyph(KitIcons.search, size: 13, color: c.faint),
          ),
        ],
      ),
    );
  }
}

class _CategoryRail extends StatelessWidget {
  const _CategoryRail({
    required this.selected,
    required this.zh,
    required this.onSelect,
    this.width = 176.0,
  });

  final double width;
  final _KickoffCategory selected;
  final bool zh;
  final ValueChanged<_KickoffCategory> onSelect;

  static const List<({_KickoffCategory id, IconData icon, String en, String cn})>
  _items = <({_KickoffCategory id, IconData icon, String en, String cn})>[
    (id: _KickoffCategory.favorites, icon: KitIcons.sparkles, en: 'Favorites', cn: '收藏'),
    (id: _KickoffCategory.all, icon: KitIcons.squareGrid, en: 'All Applications', cn: '所有应用'),
    (id: _KickoffCategory.system, icon: KitIcons.gear, en: 'System', cn: '系统'),
    (id: _KickoffCategory.utilities, icon: KitIcons.sliderHorizontal3, en: 'Utilities', cn: '工具'),
    (id: _KickoffCategory.network, icon: KitIcons.globe, en: 'Network', cn: '网络'),
    (id: _KickoffCategory.development, icon: KitIcons.terminal, en: 'Development', cn: '开发'),
  ];

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    return SizedBox(
      width: width,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        children: <Widget>[
          for (final item in _items)
            _CategoryRow(
              icon: item.icon,
              label: zh ? item.cn : item.en,
              selected: item.id == selected,
              onTap: () => onSelect(item.id),
              color: c,
            ),
        ],
      ),
    );
  }
}

class _CategoryRow extends StatefulWidget {
  const _CategoryRow({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.color,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final PlasmaColors color;

  @override
  State<_CategoryRow> createState() => _CategoryRowState();
}

class _CategoryRowState extends State<_CategoryRow> {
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
          duration: PlasmaMetrics.fast,
          curve: PlasmaMetrics.curve,
          height: 34,
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: widget.selected
                ? c.selected
                : _hovered
                ? c.hover
                : const Color(0x00000000),
            borderRadius: BorderRadius.circular(PlasmaMetrics.appletRadius),
            border: Border.all(
              color: widget.selected
                  ? c.accent.withValues(alpha: 0.4)
                  : const Color(0x00000000),
              width: 1,
            ),
          ),
          child: Row(
            children: <Widget>[
              BarGlyph(
                widget.icon,
                size: 14,
                color: widget.selected ? c.accent : c.subtext,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: c.textStyle(
                    size: 12,
                    weight: widget.selected
                        ? FontWeight.w600
                        : FontWeight.w400,
                    color: widget.selected ? c.text : c.subtext,
                  ),
                ),
              ),
              if (widget.selected)
                BarGlyph(KitIcons.chevronRight, size: 11, color: c.accent),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppGrid extends StatelessWidget {
  const _AppGrid({
    required this.apps,
    required this.selected,
    required this.zh,
    required this.query,
    required this.services,
    required this.onLaunch,
    required this.onHover,
  });

  final List<LaunchableApplication> apps;
  final int selected;
  final bool zh;
  final bool query;
  final ShellServices services;
  final ValueChanged<LaunchableApplication> onLaunch;
  final ValueChanged<int> onHover;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    if (apps.isEmpty) {
      return PlasmaEmptyState(
        icon: KitIcons.search,
        message: query
            ? (zh ? '没有匹配的应用' : 'No matching applications')
            : (zh ? '此分类下没有应用' : 'No applications in this category'),
        height: 200,
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 132,
        mainAxisExtent: 86,
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
      ),
      itemCount: apps.length,
      itemBuilder: (context, index) {
        final app = apps[index];
        return _AppTile(
          key: ValueKey<String>(app.id),
          app: app,
          selected: index == selected,
          services: services,
          color: c,
          onTap: () => onLaunch(app),
          onHover: () => onHover(index),
        );
      },
    );
  }
}

class _AppTile extends StatefulWidget {
  const _AppTile({
    required this.app,
    required this.selected,
    required this.services,
    required this.color,
    required this.onTap,
    required this.onHover,
    super.key,
  });

  final LaunchableApplication app;
  final bool selected;
  final ShellServices services;
  final PlasmaColors color;
  final VoidCallback onTap;
  final VoidCallback onHover;

  @override
  State<_AppTile> createState() => _AppTileState();
}

class _AppTileState extends State<_AppTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.color;
    final active = widget.selected || _hovered;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        setState(() => _hovered = true);
        widget.onHover();
      },
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: PlasmaMetrics.fast,
          curve: PlasmaMetrics.curve,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: BoxDecoration(
            color: active ? c.hover : const Color(0x00000000),
            borderRadius: BorderRadius.circular(PlasmaMetrics.appletRadius),
            border: Border.all(
              color: widget.selected
                  ? c.accent.withValues(alpha: 0.55)
                  : const Color(0x00000000),
              width: 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              SizedBox(
                width: 38,
                height: 38,
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: widget.services.buildApplicationIcon(
                    context,
                    widget.app.appId,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                widget.app.name,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: c.textStyle(
                  size: 10.5,
                  weight: FontWeight.w500,
                  height: 1.15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KickoffFooter extends StatelessWidget {
  const _KickoffFooter({
    required this.footer,
    required this.zh,
    required this.onFooter,
    required this.onPower,
  });

  final _KickoffFooterTab footer;
  final bool zh;
  final ValueChanged<_KickoffFooterTab> onFooter;
  final Future<void> Function(SessionPowerAction action) onPower;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    return SizedBox(
      height: 44,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: <Widget>[
            _FooterTab(
              icon: KitIcons.squareGrid,
              label: zh ? '应用程序' : 'Applications',
              selected: footer == _KickoffFooterTab.applications,
              onTap: () => onFooter(_KickoffFooterTab.applications),
              color: c,
            ),
            const SizedBox(width: 2),
            _FooterTab(
              icon: KitIcons.folder,
              label: zh ? '位置' : 'Places',
              selected: footer == _KickoffFooterTab.places,
              onTap: () => onFooter(_KickoffFooterTab.places),
              color: c,
            ),
            const Spacer(),
            _SessionButton(
              icon: KitIcons.moon,
              label: zh ? '睡眠' : 'Sleep',
              onTap: () => onPower(SessionPowerAction.suspend),
              color: c,
            ),
            _SessionButton(
              icon: KitIcons.arrowClockwise,
              label: zh ? '重启' : 'Restart',
              onTap: () => onPower(SessionPowerAction.reboot),
              color: c,
            ),
            _SessionButton(
              icon: KitIcons.power,
              label: zh ? '关机' : 'Shut Down',
              onTap: () => onPower(SessionPowerAction.powerOff),
              color: c,
            ),
            _SessionButton(
              icon: KitIcons.person,
              label: zh ? '注销' : 'Log Out',
              onTap: () => onPower(SessionPowerAction.logout),
              color: c,
            ),
          ],
        ),
      ),
    );
  }
}

class _FooterTab extends StatelessWidget {
  const _FooterTab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.color,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final PlasmaColors color;

  @override
  Widget build(BuildContext context) {
    final c = color;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration: BoxDecoration(
            color: selected ? c.accentSoft : const Color(0x00000000),
            borderRadius: BorderRadius.circular(PlasmaMetrics.controlRadius),
            border: Border.all(
              color: selected
                  ? c.accent.withValues(alpha: 0.45)
                  : const Color(0x00000000),
              width: 1,
            ),
          ),
          child: Row(
            children: <Widget>[
              BarGlyph(icon, size: 13, color: selected ? c.accent : c.subtext),
              const SizedBox(width: 6),
              Text(
                label,
                style: c.textStyle(
                  size: 11.5,
                  weight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? c.text : c.subtext,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SessionButton extends StatelessWidget {
  const _SessionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final PlasmaColors color;

  @override
  Widget build(BuildContext context) {
    final c = color;
    return PlasmaTappable(
      onTap: onTap,
      radius: PlasmaMetrics.controlRadius,
      semanticLabel: label,
      builder: (context, hovered, pressed) {
        return AnimatedContainer(
          duration: PlasmaMetrics.fast,
          curve: PlasmaMetrics.curve,
          width: 32,
          height: 32,
          margin: const EdgeInsets.only(left: 2),
          decoration: BoxDecoration(
            color: pressed
                ? c.pressed
                : hovered
                ? c.hover
                : const Color(0x00000000),
            borderRadius: BorderRadius.circular(PlasmaMetrics.controlRadius),
            border: Border.all(
              color: hovered ? c.cardBorder : const Color(0x00000000),
              width: 1,
            ),
          ),
          alignment: Alignment.center,
          child: BarGlyph(icon, size: 14, color: c.subtext),
        );
      },
    );
  }
}
