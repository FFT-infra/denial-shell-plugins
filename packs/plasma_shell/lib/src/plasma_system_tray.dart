import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/models.dart' show DisplayOutput;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'plasma_common.dart';
import 'plasma_theme.dart';
import 'plasma_tray_tabs.dart';

/// 1:1 KDE Plasma 6 Breeze system tray flyout (`atomId: 'plasma.system_tray'`,
/// slot `primaryPanel`).
///
/// A Breeze header (applet title plus Pin and Settings), an icon tab strip
/// with a 2px `#3daee9` indicator, and the live applet body for Overview,
/// Networks, Audio, Bluetooth, Power and Brightness, or Clipboard.
class PlasmaSystemTrayPanel extends ConsumerStatefulWidget {
  const PlasmaSystemTrayPanel({
    required this.services,
    required this.output,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final DisplayOutput? output;
  final Map<String, Object?> options;

  @override
  ConsumerState<PlasmaSystemTrayPanel> createState() =>
      _PlasmaSystemTrayPanelState();
}

class _PlasmaSystemTrayPanelState extends ConsumerState<PlasmaSystemTrayPanel> {
  PlasmaTrayTab _tab = PlasmaTrayTab.overview;

  @override
  void initState() {
    super.initState();
    final requested = plasmaTrayTabRequest.value;
    if (widget.options['initialTab'] == 'network') {
      _tab = PlasmaTrayTab.network;
    } else if (widget.options['initialTab'] == 'audio') {
      _tab = PlasmaTrayTab.audio;
    } else if (widget.options['initialTab'] == 'bluetooth') {
      _tab = PlasmaTrayTab.bluetooth;
    } else if (widget.options['initialTab'] == 'power') {
      _tab = PlasmaTrayTab.power;
    } else if (widget.options['initialTab'] == 'clipboard') {
      _tab = PlasmaTrayTab.clipboard;
    } else {
      _tab = requested;
    }
  }

  String _title(bool zh) => switch (_tab) {
    PlasmaTrayTab.overview => zh ? '系统托盘' : 'System Tray',
    PlasmaTrayTab.network => zh ? '网络' : 'Networks',
    PlasmaTrayTab.audio => zh ? '音频' : 'Audio',
    PlasmaTrayTab.bluetooth => zh ? '蓝牙' : 'Bluetooth',
    PlasmaTrayTab.power => zh ? '电源与亮度' : 'Power & Brightness',
    PlasmaTrayTab.clipboard => zh ? '剪贴板' : 'Clipboard',
  };

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    final zh = kitIsChinese(context);
    final output = widget.output;

    return PlasmaPlate(
      radius: PlasmaMetrics.popupRadius,
      fill: c.cardFill,
      padding: EdgeInsets.zero,
      child: SizedBox(
        height: 416,
        child: Column(
          children: <Widget>[
            _TrayHeader(
              title: _title(zh),
              zh: zh,
              isDark: c.isDark,
              onToggleTheme: () => plasmaDispatch('theme.toggle'),
              onSettings: () {
                plasmaClosePanel();
                plasmaDispatch(
                  'panel.settings',
                  params: const <String, Object?>{'page': 'appearance'},
                );
              },
              onClose: plasmaClosePanel,
            ),
            Container(height: 1, color: c.cardBorder),
            _TrayTabStrip(
              selected: _tab,
              zh: zh,
              onSelect: (tab) => setState(() => _tab = tab),
            ),
            Container(height: 1, color: c.cardBorder),
            Expanded(
              child: PlasmaTrayTabBody(
                tab: _tab,
                services: widget.services,
                output: output,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrayHeader extends StatelessWidget {
  const _TrayHeader({
    required this.title,
    required this.zh,
    required this.isDark,
    required this.onToggleTheme,
    required this.onSettings,
    required this.onClose,
  });

  final String title;
  final bool zh;
  final bool isDark;
  final VoidCallback onToggleTheme;
  final VoidCallback onSettings;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    return SizedBox(
      height: PlasmaMetrics.headerHeight,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 6, 0),
        child: Row(
          children: <Widget>[
            Container(
              width: 18,
              height: 18,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.accentSoft,
                borderRadius: BorderRadius.circular(4),
              ),
              child: BarGlyph(KitIcons.sliderHorizontal3, size: 11, color: c.accent),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: c.textStyle(size: 12.5, weight: FontWeight.w600),
              ),
            ),
            PlasmaIconButton(
              icon: isDark ? KitIcons.moonFill : KitIcons.sunMax,
              label: isDark
                  ? (zh ? '切换浅色主题' : 'Switch to Light')
                  : (zh ? '切换深色主题' : 'Switch to Dark'),
              size: 26,
              iconSize: 12,
              onTap: onToggleTheme,
            ),
            const SizedBox(width: 2),
            PlasmaIconButton(
              icon: KitIcons.gear,
              label: zh ? '设置' : 'Settings',
              size: 26,
              iconSize: 13,
              onTap: onSettings,
            ),
            const SizedBox(width: 2),
            PlasmaIconButton(
              icon: KitIcons.xmark,
              label: zh ? '关闭' : 'Close',
              size: 26,
              iconSize: 12,
              onTap: onClose,
            ),
          ],
        ),
      ),
    );
  }
}

class _TrayTabStrip extends StatelessWidget {
  const _TrayTabStrip({
    required this.selected,
    required this.zh,
    required this.onSelect,
  });

  final PlasmaTrayTab selected;
  final bool zh;
  final ValueChanged<PlasmaTrayTab> onSelect;

  static const List<({PlasmaTrayTab tab, IconData icon, String en, String cn})>
  _tabs = <({PlasmaTrayTab tab, IconData icon, String en, String cn})>[
    (tab: PlasmaTrayTab.overview, icon: KitIcons.squareGrid, en: 'Overview', cn: '概览'),
    (tab: PlasmaTrayTab.network, icon: KitIcons.wifi, en: 'Networks', cn: '网络'),
    (tab: PlasmaTrayTab.audio, icon: KitIcons.volumeUp, en: 'Audio', cn: '音频'),
    (tab: PlasmaTrayTab.bluetooth, icon: KitIcons.bluetooth, en: 'Bluetooth', cn: '蓝牙'),
    (tab: PlasmaTrayTab.power, icon: KitIcons.boltFill, en: 'Power', cn: '电源'),
    (tab: PlasmaTrayTab.clipboard, icon: KitIcons.clipboard, en: 'Clipboard', cn: '剪贴板'),
  ];

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    return SizedBox(
      height: PlasmaMetrics.tabStripHeight,
      child: Row(
        children: <Widget>[
          for (final entry in _tabs)
            Expanded(
              child: _TrayTabButton(
                icon: entry.icon,
                label: zh ? entry.cn : entry.en,
                selected: entry.tab == selected,
                onTap: () => onSelect(entry.tab),
                color: c,
              ),
            ),
        ],
      ),
    );
  }
}

class _TrayTabButton extends StatefulWidget {
  const _TrayTabButton({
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
  State<_TrayTabButton> createState() => _TrayTabButtonState();
}

class _TrayTabButtonState extends State<_TrayTabButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.color;
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: PlasmaMetrics.fast,
            curve: PlasmaMetrics.curve,
            color: _hovered && !widget.selected
                ? c.hover
                : const Color(0x00000000),
            child: Column(
              children: <Widget>[
                Expanded(
                  child: Center(
                    child: BarGlyph(
                      widget.icon,
                      size: 17,
                      color: widget.selected ? c.accent : c.subtext,
                    ),
                  ),
                ),
                AnimatedContainer(
                  duration: PlasmaMetrics.fast,
                  curve: PlasmaMetrics.curve,
                  height: PlasmaMetrics.tabIndicatorHeight,
                  color: widget.selected ? c.accent : const Color(0x00000000),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
