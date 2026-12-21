import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/tray_address.dart';
import 'package:denial_services/tray_names.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../bar_settings.dart';
import '../tray_fold_bar.dart' show canonicalTrayItemKey;

/// Signature Hero Card 4 (`shell.bar#items` - Visual Tray Studio):
/// - 4 visual selectable fold-style cards with schematic mini-diagrams
/// - Trigger chevron style selector (`自动跟随停靠边` / `双箭头 <<` / `圆点` / `极简隐藏`)
/// - `trayPopoutOnAttention` urgent popout switch
/// - Live 3-lane drag-and-drop tray organizer (`常显区` / `折叠区` / `隐藏区`)
class SettingsTrayStudioCard extends StatelessWidget {
  const SettingsTrayStudioCard({
    required this.settings,
    required this.trayIds,
    required this.onSave,
    this.services,
    super.key,
  });

  final BarSettings settings;
  final ShellServices? services;
  final List<String> trayIds;
  final void Function(BarSettings Function(BarSettings) change) onSave;

  void _assignTier(String key, TrayItemTier tier) {
    if (_looksEphemeralDbusKey(key)) return;
    final cleanOrder = settings.trayOrder
        .where((k) => !_looksEphemeralDbusKey(k))
        .toList(growable: false);
    final cleanShown = settings.trayShown
        .where((k) => !_looksEphemeralDbusKey(k))
        .toSet();
    final cleanHidden = settings.trayHidden
        .where((k) => !_looksEphemeralDbusKey(k))
        .toSet();
    final cleanAlways = settings.trayAlwaysHidden
        .where((k) => !_looksEphemeralDbusKey(k))
        .toSet();
    final cleanNever = settings.trayNever
        .where((k) => !_looksEphemeralDbusKey(k))
        .toSet();
    final update = setTrayItemTier(
      key: key,
      tier: tier,
      order: cleanOrder,
      shown: cleanShown,
      hidden: cleanHidden,
      alwaysHidden: cleanAlways,
      never: cleanNever,
    );
    onSave(
      (s) => s.copyWith(
        collapseItems: tier == TrayItemTier.hidden ? true : s.collapseItems,
        trayOrder: update.order,
        trayShown: update.shown,
        trayHidden: update.hidden.toList(growable: false),
        trayAlwaysHidden: update.alwaysHidden,
        trayNever: update.never.toList(growable: false),
      ),
    );
  }

  List<({String key, String label, String? liveId})> _resolvedTrayItems(
    bool zh,
  ) {
    final seen = <String>{};
    final out = <({String key, String label, String? liveId})>[];
    var unnamedIndex = 0;

    void addItem(String key, String label, {String? liveId}) {
      if (key.isEmpty || !seen.add(key)) return;
      out.add((key: key, label: label, liveId: liveId));
    }

    // 1. Live tray icons resolved through TrayNames (exact key + friendly title).
    for (final id in trayIds) {
      final info = trayNames.of(id);
      final k = canonicalTrayItemKey(info.key.isNotEmpty ? info.key : id);
      final rawTitle = info.title.trim();
      final fallback = trayFallbackName(id);
      final parsedTitle = !_looksGenericTrayLabel(rawTitle)
          ? rawTitle
          : !_looksGenericTrayLabel(fallback)
          ? fallback
          : '';
      final label = parsedTitle.isNotEmpty
          ? parsedTitle
          : !_looksEphemeralDbusKey(k) && !_looksGenericTrayLabel(k)
          ? _friendlyFallbackLabel(k, zh)
          : (zh ? '托盘应用 #${++unnamedIndex}' : 'Tray App #${++unnamedIndex}');
      addItem(k, label, liveId: id);
    }

    // 2. Built-in collapsible status items & persisted non-ephemeral user rules.
    final persisted = <String>[
      ...settings.trayShown,
      ...settings.trayHidden,
      ...settings.trayAlwaysHidden,
      ...settings.trayNever,
    ];
    for (final raw in persisted) {
      final k = canonicalTrayItemKey(raw);
      if (k.isEmpty || _looksEphemeralDbusKey(k)) continue;
      addItem(k, _friendlyFallbackLabel(k, zh));
    }
    return out;
  }

  static bool _looksGenericTrayLabel(String s) {
    final lower = s.trim().toLowerCase();
    return lower.isEmpty ||
        lower == 'statusnotifieritem' ||
        lower == 'sni' ||
        lower == 'tray app' ||
        lower == '托盘应用' ||
        lower.startsWith('tray_icon_') ||
        lower.startsWith('status_notifier:') ||
        lower.startsWith('status-notifier:') ||
        RegExp(r'^:?\d+\.\d+(?:[/:]|$)').hasMatch(lower);
  }

  static bool _looksEphemeralDbusKey(String key) => isEphemeralTrayKey(key);

  TrayItemTier _tierOf(String key) {
    if (settings.trayNever.contains(key)) return TrayItemTier.never;
    if (settings.trayHidden.contains(key) ||
        settings.trayAlwaysHidden.contains(key)) {
      return TrayItemTier.hidden;
    }
    if (settings.trayShown.contains(key)) return TrayItemTier.shown;
    return settings.collapseItems ? TrayItemTier.hidden : TrayItemTier.shown;
  }

  String _friendlyFallbackLabel(String key, bool zh) {
    if (key.startsWith('status.')) {
      return switch (key) {
        'status.wifi' => zh ? '无线网络' : 'Wi-Fi',
        'status.bluetooth' => zh ? '蓝牙' : 'Bluetooth',
        'status.battery' => zh ? '电池' : 'Battery',
        'status.volume' => zh ? '声音' : 'Sound',
        'status.caffeine' => zh ? '防休眠' : 'Caffeine',
        'status.clipboard' => zh ? '剪贴板' : 'Clipboard',
        'status.vitals' => zh ? '系统监测' : 'Vitals',
        'status.media' => zh ? '正在播放' : 'Now Playing',
        'status.keyboard' => zh ? '输入法' : 'Input',
        'status.bell' => zh ? '通知' : 'Notifications',
        'status.mic' => zh ? '麦克风' : 'Microphone',
        'status.privacy' => zh ? '隐私指示' : 'Privacy',
        _ => key.substring('status.'.length),
      };
    }
    final cleaned = key
        .replaceAll(RegExp(r'^org\.kde\.|^org\.freedesktop\.|^com\.|^io\.'), '')
        .replaceAll(RegExp(r'[_-]+'), ' ')
        .trim();
    if (cleaned.isEmpty) return key;
    return cleaned[0].toUpperCase() + cleaned.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;

    final allItems = _resolvedTrayItems(zh);
    final labelByKey = <String, String>{
      for (final item in allItems) item.key: item.label,
    };
    final liveIdByKey = <String, String>{
      for (final item in allItems)
        if (item.liveId != null) item.key: item.liveId!,
    };
    Widget? iconOf(String key) {
      final liveId = liveIdByKey[key];
      final svc = services;
      if (liveId == null || svc == null) return null;
      return IgnorePointer(
        child: SizedBox(
          width: 15,
          height: 15,
          child: Center(
            child: svc.buildSystemTray(
              context,
              horizontal: true,
              itemIds: <String>[liveId],
            ),
          ),
        ),
      );
    }
    final shownKeys = <String>[];
    final foldedKeys = <String>[];
    final neverKeys = <String>[];
    for (final item in allItems) {
      switch (_tierOf(item.key)) {
        case TrayItemTier.shown:
        case TrayItemTier.auto:
          shownKeys.add(item.key);
        case TrayItemTier.hidden:
        case TrayItemTier.alwaysHidden:
          foldedKeys.add(item.key);
        case TrayItemTier.never:
          neverKeys.add(item.key);
      }
    }

    final foldModes = <(BarTrayFold mode, String en, String zhLabel, String sub)>[
      (
        BarTrayFold.popover,
        'Windows Grid',
        'Windows ^ 溢出方格',
        zh ? '经典 3-4 列方形浮窗' : 'Compact 3-4 col grid',
      ),
      (
        BarTrayFold.inline,
        'macOS Inline',
        'macOS << 行内展开',
        zh ? '平滑原地滑开收起' : 'Smooth inline reveal',
      ),
      (
        BarTrayFold.labeledDrawer,
        'Labeled Drawer',
        '标签抽屉',
        zh ? '纵向带名称清单抽屉' : 'Vertical named drawer',
      ),
      (
        BarTrayFold.controlCenter,
        'Control Center',
        '并入控制中心',
        zh ? '收入控制中心面板内' : 'Inside Control Center',
      ),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: ink.withValues(alpha: dark ? 0.048 : 0.035),
          borderRadius: BorderRadius.circular(style.corner(14)),
          border: Border.all(
            color: ink.withValues(alpha: dark ? 0.09 : 0.10),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.space_dashboard_outlined, size: 17, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    zh ? '可视化托盘收纳工坊' : 'Visual Tray Studio',
                    style: KitSettingsType.rowLabel(context).copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                KitSettingsStatusPill(
                  label: zh
                      ? '常显 ${shownKeys.length} / 折叠 ${foldedKeys.length}'
                      : '${shownKeys.length} shown / ${foldedKeys.length} folded',
                  dotColor: accent,
                ),
              ],
            ),
            const SizedBox(height: 12),
            // 4 Visual Fold-Style Cards (2x2 grid)
            LayoutBuilder(
              builder: (context, constraints) {
                const gap = 8.0;
                final cardW = (constraints.maxWidth - gap) / 2;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: <Widget>[
                    for (final item in foldModes)
                      SizedBox(
                        width: cardW,
                        child: _FoldModeCard(
                          mode: item.$1,
                          title: zh ? item.$3 : item.$2,
                          subtitle: item.$4,
                          selected: settings.trayFold == item.$1,
                          onTap: () => onSave(
                            (s) => s.copyWith(
                              collapseItems: true,
                              trayFold: item.$1,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            // Chevron Trigger Style Selector
            Text(
              zh ? '触发按钮样式' : 'Trigger Button Style',
              style: KitSettingsType.caption(
                context,
                color: theme.colors.textSecondary,
              ).copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final opt in <(BarTrayChevronStyle?, String, String)>[
                  (null, 'Follow Style', '跟随风格默认'),
                  (BarTrayChevronStyle.autoEdge, 'Auto Edge', '自动跟随停靠边'),
                  (BarTrayChevronStyle.doubleChevron, 'Double <<', '双箭头 <<'),
                  (BarTrayChevronStyle.dots, 'Dots', '圆点'),
                  (BarTrayChevronStyle.autoHide, 'Auto-Hide', '极简隐藏'),
                ])
                  KitSettingsChip(
                    label: zh ? opt.$3 : opt.$2,
                    selected: settings.trayChevronStyle == opt.$1,
                    onTap: () => onSave(
                      (s) => s.copyWith(trayChevronStyle: opt.$1),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            KitSettingsToggle(
              label: zh
                  ? '有提醒时自动冒出折叠图标'
                  : 'Pop out folded icon on attention',
              note: zh
                  ? '当折叠区内的应用发出新消息提醒时，临时显示到常显区。'
                  : 'Temporarily surfaces folded tray icons when an app requests attention.',
              value: settings.trayPopoutOnAttention,
              onChanged: (v) => onSave(
                (s) => s.copyWith(trayPopoutOnAttention: v),
              ),
            ),
            const SizedBox(height: 10),
            // 3-Lane Drag-and-Drop Tray Organizer
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    zh
                        ? '三区拖放编排（拖拽图标胶囊即可跨区移动）'
                        : '3-Lane Tray Organizer (drag chips between lanes)',
                    style: KitSettingsType.caption(
                      context,
                      color: theme.colors.textSecondary,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                if (allItems.isNotEmpty)
                  Pressable(
                    onTap: () => onSave(
                      (s) => s.copyWith(
                        trayShown: const <String>{},
                        trayHidden: const <String>[],
                        trayAlwaysHidden: const <String>{},
                        trayNever: const <String>[],
                      ),
                    ),
                    scale: 0.96,
                    child: Text(
                      zh ? '重置分区' : 'Reset Lanes',
                      style: KitSettingsType.note(context, color: accent)
                          .copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: _TrayLaneBox(
                    title: zh ? '常显区' : 'Always Shown',
                    accent: const Color(0xff30a46c),
                    keys: shownKeys,
                    labelOf: (k) => labelByKey[k] ?? _friendlyFallbackLabel(k, zh),
                    iconOf: iconOf,
                    emptyText: zh ? '拖入此处常驻显示' : 'Drop here to pin',
                    onDropKey: (k) => _assignTier(k, TrayItemTier.shown),
                    onQuickCycle: (k) => _assignTier(k, TrayItemTier.hidden),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _TrayLaneBox(
                    title: zh ? '折叠区' : 'Folded',
                    accent: accent,
                    keys: foldedKeys,
                    labelOf: (k) => labelByKey[k] ?? _friendlyFallbackLabel(k, zh),
                    iconOf: iconOf,
                    emptyText: zh ? '拖入此处收进浮窗' : 'Drop here to fold',
                    onDropKey: (k) => _assignTier(k, TrayItemTier.hidden),
                    onQuickCycle: (k) => _assignTier(k, TrayItemTier.never),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _TrayLaneBox(
                    title: zh ? '隐藏区' : 'Hidden',
                    accent: theme.colors.textTertiary,
                    keys: neverKeys,
                    labelOf: (k) => labelByKey[k] ?? _friendlyFallbackLabel(k, zh),
                    iconOf: iconOf,
                    emptyText: zh ? '拖入此处彻底隐藏' : 'Drop here to hide',
                    onDropKey: (k) => _assignTier(k, TrayItemTier.never),
                    onQuickCycle: (k) => _assignTier(k, TrayItemTier.shown),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FoldModeCard extends StatelessWidget {
  const _FoldModeCard({
    required this.mode,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final BarTrayFold mode;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    final radius = BorderRadius.circular(style.corner(11));

    Widget schematic() {
      final dot = selected ? accent : ink.withValues(alpha: 0.45);
      final plate = selected
          ? accent.withValues(alpha: 0.20)
          : ink.withValues(alpha: 0.09);
      Widget gridRow(double alpha) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: <Widget>[
          for (var i = 0; i < 3; i++)
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: dot.withValues(alpha: alpha),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
        ],
      );
      return Container(
        width: 48,
        height: 34,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: plate,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: selected
                ? accent.withValues(alpha: 0.5)
                : ink.withValues(alpha: 0.12),
          ),
        ),
        child: switch (mode) {
          BarTrayFold.popover => Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              gridRow(1.0),
              gridRow(0.65),
              Text(
                '^',
                style: TextStyle(
                  fontSize: 8,
                  height: 0.8,
                  fontWeight: FontWeight.w800,
                  color: dot,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
          BarTrayFold.inline => Center(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: <Widget>[
                Text(
                  '«',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: dot,
                    decoration: TextDecoration.none,
                  ),
                ),
                for (var i = 0; i < 3; i++)
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: dot,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ),
          BarTrayFold.labeledDrawer => Column(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: <Widget>[
              for (var i = 0; i < 3; i++)
                Row(
                  children: <Widget>[
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Container(
                        height: 3.5,
                        decoration: BoxDecoration(
                          color: dot.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          _ => Center(
            child: Icon(Icons.tune_rounded, size: 17, color: dot),
          ),
        },
      );
    }

    return Pressable(
      onTap: onTap,
      scale: 0.97,
      shape: radius,
      builder: (context, hovered, _) => AnimatedContainer(
        duration: KitMotion.duration(context, KitMotion.fade),
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: dark ? 0.16 : 0.10)
              : hovered
              ? ink.withValues(alpha: dark ? 0.08 : 0.06)
              : ink.withValues(alpha: dark ? 0.038 : 0.028),
          borderRadius: radius,
          border: Border.all(
            color: selected
                ? accent.withValues(alpha: 0.62)
                : ink.withValues(alpha: dark ? 0.09 : 0.10),
            width: selected ? 1.3 : 0.8,
          ),
        ),
        child: Row(
          children: <Widget>[
            schematic(),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KitSettingsType.caption(
                      context,
                      color: theme.colors.textPrimary,
                    ).copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KitSettingsType.note(context).copyWith(fontSize: 10.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      child: const SizedBox.shrink(),
    );
  }
}

class _TrayLaneBox extends StatelessWidget {
  const _TrayLaneBox({
    required this.title,
    required this.accent,
    required this.keys,
    required this.labelOf,
    required this.iconOf,
    required this.emptyText,
    required this.onDropKey,
    required this.onQuickCycle,
  });

  final String title;
  final Color accent;
  final List<String> keys;
  final String Function(String key) labelOf;
  final Widget? Function(String key) iconOf;
  final String emptyText;
  final ValueChanged<String> onDropKey;
  final ValueChanged<String> onQuickCycle;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;

    return DragTarget<String>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (details) => onDropKey(details.data),
      builder: (context, candidates, _) {
        final activeDrop = candidates.isNotEmpty;
        return AnimatedContainer(
          duration: KitMotion.duration(context, KitMotion.fade),
          constraints: const BoxConstraints(minHeight: 88),
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: activeDrop
                ? accent.withValues(alpha: dark ? 0.22 : 0.14)
                : ink.withValues(alpha: dark ? 0.036 : 0.028),
            borderRadius: BorderRadius.circular(style.corner(10)),
            border: Border.all(
              color: activeDrop
                  ? accent
                  : ink.withValues(alpha: dark ? 0.10 : 0.11),
              width: activeDrop ? 1.5 : 0.8,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitSettingsType.note(
                        context,
                        color: theme.colors.textPrimary,
                      ).copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    '${keys.length}',
                    style: KitSettingsType.note(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (keys.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    emptyText,
                    textAlign: TextAlign.center,
                    style: KitSettingsType.note(context).copyWith(fontSize: 10.5),
                  ),
                )
              else
                Wrap(
                  spacing: 5,
                  runSpacing: 5,
                  children: <Widget>[
                    for (final key in keys)
                      Draggable<String>(
                        data: key,
                        feedback: _TrayChip(label: labelOf(key), accent: accent, dragging: true),
                        childWhenDragging: Opacity(
                          opacity: 0.35,
                          child: _TrayChip(label: labelOf(key), accent: accent, leading: iconOf(key)),
                        ),
                        child: Pressable(
                          onTap: () => onQuickCycle(key),
                          scale: 0.96,
                          child: _TrayChip(label: labelOf(key), accent: accent, leading: iconOf(key)),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

class _TrayChip extends StatelessWidget {
  const _TrayChip({
    required this.label,
    required this.accent,
    this.leading,
    this.dragging = false,
  });

  final String label;
  final Color accent;
  final Widget? leading;
  final bool dragging;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: dragging
            ? accent
            : ink.withValues(alpha: dark ? 0.09 : 0.07),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: dragging ? accent : ink.withValues(alpha: 0.14),
          width: 0.7,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          leading ??
              Icon(
                Icons.drag_indicator_rounded,
                size: 11,
                color: dragging
                    ? const Color(0xffffffff)
                    : theme.colors.textTertiary,
              ),
          const SizedBox(width: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 96),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KitSettingsType.note(
                context,
                color: dragging
                    ? const Color(0xffffffff)
                    : theme.colors.textPrimary,
              ).copyWith(fontSize: 11, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}
