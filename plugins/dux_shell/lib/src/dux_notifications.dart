import 'dart:async';

import 'package:denial_design/kit_icons.dart' show BarGlyph, BarIcons, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/models.dart' show DesktopNotification;
import 'package:denial_flutter_sdk/state.dart' show desktopNotificationsProvider;
import 'package:denial_services/notification_history_store.dart'
    show
        NotificationFilterRule,
        NotificationRuleAction,
        shellNotificationHistory;
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, KeyDownEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dux_theme.dart';

/// Shared DND timer controller translated 1:1 from
/// `Modules/Notifications/DndPresets.qml`.
abstract final class DuxDndPresets {
  static Timer? _timer;
  static DateTime? until;
  static String? activeLabel;

  static int minutesUntilTomorrowMorning() {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1, 8, 0);
    final diff = tomorrow.difference(now).inMinutes;
    return diff < 1 ? 1 : diff;
  }

  static List<({String label, String zhLabel, int minutes, bool tomorrow})>
  options() => const [
    (label: 'For 15 min', zhLabel: '15 分钟', minutes: 15, tomorrow: false),
    (label: 'For 30 min', zhLabel: '30 分钟', minutes: 30, tomorrow: false),
    (label: 'For 1 hour', zhLabel: '1 小时', minutes: 60, tomorrow: false),
    (label: 'For 3 hours', zhLabel: '3 小时', minutes: 180, tomorrow: false),
    (label: 'For 8 hours', zhLabel: '8 小时', minutes: 480, tomorrow: false),
    (
      label: 'Until tomorrow, 8:00 AM',
      zhLabel: '直到明早 8:00',
      minutes: 0,
      tomorrow: true,
    ),
    (
      label: 'Until I turn it off',
      zhLabel: '直到手动关闭',
      minutes: 0,
      tomorrow: false,
    ),
  ];

  static void apply(
    WidgetRef ref, {
    required int minutes,
    required bool tomorrow,
    required String label,
  }) {
    _timer?.cancel();
    _timer = null;
    final state = ref.read(desktopNotificationsProvider);
    final notifier = ref.read(desktopNotificationsProvider.notifier);
    if (!state.doNotDisturb) {
      notifier.toggleDoNotDisturb();
    }
    activeLabel = label;
    final effectiveMins = tomorrow ? minutesUntilTomorrowMorning() : minutes;
    if (effectiveMins > 0) {
      until = DateTime.now().add(Duration(minutes: effectiveMins));
      _timer = Timer(Duration(minutes: effectiveMins), () {
        until = null;
        activeLabel = null;
        if (ref.read(desktopNotificationsProvider).doNotDisturb) {
          ref.read(desktopNotificationsProvider.notifier).toggleDoNotDisturb();
        }
      });
    } else {
      until = null;
    }
  }

  static void turnOff(WidgetRef ref) {
    _timer?.cancel();
    _timer = null;
    until = null;
    activeLabel = null;
    if (ref.read(desktopNotificationsProvider).doNotDisturb) {
      ref.read(desktopNotificationsProvider.notifier).toggleDoNotDisturb();
    }
  }
}

/// 1:1 source translation of `Modules/Notifications/Center/NotificationCenterPopout.qml`,
/// `DndPresets.qml`, `NotificationSwipeRow.qml`, and `NotificationCard.qml`.
class DuxNotificationCenterPanel extends ConsumerStatefulWidget {
  const DuxNotificationCenterPanel({this.embedded = false, super.key});

  final bool embedded;

  @override
  ConsumerState<DuxNotificationCenterPanel> createState() =>
      _DuxNotificationCenterPanelState();
}

class _DuxNotificationCenterPanelState
    extends ConsumerState<DuxNotificationCenterPanel> {
  final FocusNode _focusNode = FocusNode();
  int _tab = 0; // 0 = Active, 1 = History
  int _selectedIdx = -1;
  bool _dndMenuOpen = false;
  bool _showShortcuts = false;
  final Set<String> _collapsedGroups = <String>{};

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  KeyEventResult _handleKey(
    List<DesktopNotification> liveItems,
    dynamic notifier,
    KeyEvent event,
  ) {
    if (event is! KeyDownEvent || _tab != 0 || liveItems.isEmpty) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      setState(() => _selectedIdx = (_selectedIdx + 1) % liveItems.length);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      setState(
        () => _selectedIdx = _selectedIdx <= 0
            ? liveItems.length - 1
            : _selectedIdx - 1,
      );
      return KeyEventResult.handled;
    }
    if (_selectedIdx >= 0 && _selectedIdx < liveItems.length) {
      final item = liveItems[_selectedIdx];
      if (key == LogicalKeyboardKey.delete ||
          key == LogicalKeyboardKey.backspace) {
        notifier.dismissFromHistory(item.id);
        setState(() {
          if (_selectedIdx >= liveItems.length - 1) _selectedIdx--;
        });
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.enter) {
        notifier.invokeDefaultAction(item.id);
        return KeyEventResult.handled;
      }
    }
    if (key == LogicalKeyboardKey.slash) {
      setState(() => _showShortcuts = !_showShortcuts);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  String _formatTimestamp(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final state = ref.watch(desktopNotificationsProvider);
    final notifier = ref.read(desktopNotificationsProvider.notifier);
    final dnd = state.doNotDisturb;

    final liveItems = <DesktopNotification>[
      for (final rec in state.history) rec.notification,
    ];
    final historyEntries = shellNotificationHistory.entries();

    // Group active notifications by appName (matches NotificationService.groupedNotifications)
    final grouped = <String, List<DesktopNotification>>{};
    for (final n in liveItems) {
      final app = n.appName.trim().isNotEmpty ? n.appName.trim() : 'System';
      grouped.putIfAbsent(app, () => <DesktopNotification>[]).add(n);
    }

    final inner = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Header row: title + Active/History tabs + DND presets toggle + Clear All
        Row(
          children: <Widget>[
            BarGlyph(
              dnd ? BarIcons.bellSlash : BarIcons.bell,
              size: 15,
              color: dnd ? c.primary : c.text,
            ),
            const SizedBox(width: 8),
            Text(
              zh ? '通知中心' : 'Notifications',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: c.text,
                decoration: TextDecoration.none,
              ),
            ),
            const Spacer(),
            _pillTab(
              c,
              label: zh ? '当前 (${liveItems.length})' : 'Active (${liveItems.length})',
              active: _tab == 0,
              onTap: () => setState(() => _tab = 0),
            ),
            const SizedBox(width: 6),
            _pillTab(
              c,
              label: zh
                  ? '历史 (${historyEntries.length})'
                  : 'History (${historyEntries.length})',
              active: _tab == 1,
              onTap: () => setState(() => _tab = 1),
            ),
            const SizedBox(width: 4),
            _textAction(
              c,
              label: '?',
              onTap: () => setState(() => _showShortcuts = !_showShortcuts),
            ),
          ],
        ),
        if (_showShortcuts)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: c.popoutCardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.popoutBorder),
            ),
            child: Text(
              zh
                  ? '快捷键: ↑/↓ 选择  Enter 打开  Del 清除  滑动卡片清除'
                  : 'Shortcuts: ↑/↓ Select  Enter Open  Del Dismiss  Swipe to clear',
              style: TextStyle(
                fontSize: 11,
                color: c.textMuted,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        const SizedBox(height: 10),
        // Action strip: DND preset trigger + Mark Read + Clear All
        Row(
          children: <Widget>[
            GestureDetector(
              onTap: () => setState(() => _dndMenuOpen = !_dndMenuOpen),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: dnd ? c.primary : c.popoutCardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: dnd ? c.primary : c.popoutBorder,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    BarGlyph(
                      dnd ? BarIcons.bellSlash : KitIcons.moon,
                      size: 12.5,
                      color: dnd ? c.onPrimary : c.text,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      dnd
                          ? (DuxDndPresets.activeLabel ??
                                (zh ? '勿扰已开启' : 'DND Active'))
                          : (zh ? '勿扰定时' : 'DND Presets'),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: dnd ? c.onPrimary : c.text,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(width: 4),
                    BarGlyph(
                      _dndMenuOpen
                          ? KitIcons.chevronUp
                          : KitIcons.chevronDown,
                      size: 10,
                      color: dnd ? c.onPrimary : c.textMuted,
                    ),
                  ],
                ),
              ),
            ),
            const Spacer(),
            if (_tab == 0 && liveItems.isNotEmpty)
              _textAction(
                c,
                label: zh ? '全部清空' : 'Clear All',
                onTap: notifier.clearAll,
              )
            else if (_tab == 1 && historyEntries.isNotEmpty)
              _textAction(
                c,
                label: zh ? '清空历史' : 'Clear History',
                onTap: () {
                  shellNotificationHistory.clear();
                  setState(() {});
                },
              ),
          ],
        ),
        if (_dndMenuOpen) ...<Widget>[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: c.popoutCardBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.primary.withValues(alpha: 0.4)),
            ),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final opt in DuxDndPresets.options())
                  GestureDetector(
                    onTap: () {
                      DuxDndPresets.apply(
                        ref,
                        minutes: opt.minutes,
                        tomorrow: opt.tomorrow,
                        label: zh ? opt.zhLabel : opt.label,
                      );
                      setState(() => _dndMenuOpen = false);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: c.popoutBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.popoutBorder),
                      ),
                      child: Text(
                        zh ? opt.zhLabel : opt.label,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: c.text,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ),
                if (dnd)
                  GestureDetector(
                    onTap: () {
                      DuxDndPresets.turnOff(ref);
                      setState(() => _dndMenuOpen = false);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: c.danger.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: c.danger.withValues(alpha: 0.55),
                        ),
                      ),
                      child: Text(
                        zh ? '关闭勿扰' : 'Turn Off DND',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: c.danger,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: 160,
            maxHeight: widget.embedded ? 340 : 440,
          ),
          child: _tab == 0
              ? _buildActiveList(c, zh, grouped, notifier)
              : _buildHistoryList(c, zh, historyEntries),
        ),
      ],
    );

    if (widget.embedded) return inner;

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (_, event) => _handleKey(liveItems, notifier, event),
      child: DuxPopoutSurface(
        radius: 22,
        padding: const EdgeInsets.all(14),
        child: inner,
      ),
    );
  }

  String _formatRelativeTime(int timeMs, bool zh) {
    if (timeMs <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(timeMs);
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return zh ? '刚刚' : 'now';
    if (diff.inMinutes < 60) {
      return zh ? '${diff.inMinutes}分钟前' : '${diff.inMinutes}m';
    }
    if (diff.inHours < 24) {
      return zh ? '${diff.inHours}小时前' : '${diff.inHours}h';
    }
    return _formatTimestamp(dt);
  }

  Widget _buildActiveList(
    DuxThemeColors c,
    bool zh,
    Map<String, List<DesktopNotification>> grouped,
    dynamic notifier,
  ) {
    if (grouped.isEmpty) {
      return _emptyState(
        c,
        zh ? '没有未处理的通知' : 'All caught up',
        zh ? '新通知到达后会按应用分组展示，支持左右滑动清除。' : 'Notifications are grouped by app. Swipe any card to dismiss.',
      );
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final entry in grouped.entries) ...<Widget>[
            _buildGroupHeader(
              c,
              zh,
              entry.key,
              entry.value.length,
              onClearGroup: () {
                for (final item in entry.value) {
                  notifier.dismissFromHistory(item.id);
                }
              },
            ),
            if (!_collapsedGroups.contains(entry.key))
              for (final item in entry.value)
                _DuxSwipeNotificationCard(
                  appName: entry.key,
                  summary: item.summary,
                  body: item.body,
                  timeLabel: _formatRelativeTime(item.timeMs, zh),
                  actions: <(String, VoidCallback)>[
                    for (final act in item.actions)
                      if (act.label.trim().isNotEmpty && act.key != 'default')
                        (
                          act.label.trim(),
                          () => notifier.invokeAction(item.id, act.key),
                        ),
                  ],
                  onDismiss: () => notifier.dismissFromHistory(item.id),
                  onMuteApp: () {
                    shellNotificationHistory.addRule(
                      NotificationFilterRule(
                        id: 'mute_${entry.key.toLowerCase()}',
                        appPattern: entry.key,
                        action: NotificationRuleAction.mute,
                      ),
                    );
                    for (final n in entry.value) {
                      notifier.dismissFromHistory(n.id);
                    }
                  },
                  onTap: () => notifier.invokeDefaultAction(item.id),
                ),
            const SizedBox(height: 6),
          ],
        ],
      ),
    );
  }

  Widget _buildHistoryList(
    DuxThemeColors c,
    bool zh,
    List<dynamic> entries,
  ) {
    if (entries.isEmpty) {
      return _emptyState(
        c,
        zh ? '暂无历史通知' : 'No notification history',
        zh ? '桌面通知会自动归档在这里以便回看。' : 'Past desktop notifications appear here for review.',
      );
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final entry in entries.take(30))
            _DuxSwipeNotificationCard(
              appName: entry.appName as String,
              summary: entry.summary as String,
              body: entry.body as String,
              timeLabel: _formatTimestamp(
                DateTime.fromMillisecondsSinceEpoch(entry.timestampMs as int),
              ),
              onDismiss: () {
                shellNotificationHistory.remove(entry.id as String);
                setState(() {});
              },
            ),
        ],
      ),
    );
  }

  Widget _buildGroupHeader(
    DuxThemeColors c,
    bool zh,
    String app,
    int count, {
    VoidCallback? onClearGroup,
  }) {
    final collapsed = _collapsedGroups.contains(app);
    return GestureDetector(
      onTap: () => setState(() {
        if (collapsed) {
          _collapsedGroups.remove(app);
        } else {
          _collapsedGroups.add(app);
        }
      }),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 5, top: 2),
        child: Row(
          children: <Widget>[
            Text(
              app,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: c.primary,
                decoration: TextDecoration.none,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: c.primary.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: c.primary,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
            const Spacer(),
            if (onClearGroup != null) ...<Widget>[
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onClearGroup,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    zh ? '清空' : 'Clear',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      color: c.textMuted,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ],
            BarGlyph(
              collapsed ? KitIcons.chevronRight : KitIcons.chevronDown,
              size: 10,
              color: c.textMuted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState(DuxThemeColors c, String title, String subtitle) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: c.popoutCardBg,
                shape: BoxShape.circle,
                border: Border.all(color: c.popoutBorder),
              ),
              child: Center(
                child: BarGlyph(BarIcons.bell, size: 18, color: c.textMuted),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: c.text,
                decoration: TextDecoration.none,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                color: c.textMuted,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pillTab(
    DuxThemeColors c, {
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: active ? c.primary : c.popoutCardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? c.primary : c.popoutBorder),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: active ? c.onPrimary : c.textMuted,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }

  Widget _textAction(
    DuxThemeColors c, {
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            color: c.textMuted,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }
}

/// 1:1 translation of `Modules/Notifications/NotificationSwipeRow.qml`:
/// horizontal drag gesture slides the card and reveals a red dismiss pill;
/// releasing past threshold (`72px`) dismisses cleanly.
class _DuxSwipeNotificationCard extends StatefulWidget {
  const _DuxSwipeNotificationCard({
    required this.appName,
    required this.summary,
    required this.body,
    required this.timeLabel,
    required this.onDismiss,
    this.actions = const <(String, VoidCallback)>[],
    this.onMuteApp,
    this.onTap,
  });

  final String appName;
  final String summary;
  final String body;
  final String timeLabel;
  final VoidCallback onDismiss;
  final List<(String, VoidCallback)> actions;
  final VoidCallback? onMuteApp;
  final VoidCallback? onTap;

  @override
  State<_DuxSwipeNotificationCard> createState() =>
      _DuxSwipeNotificationCardState();
}

class _DuxSwipeNotificationCardState extends State<_DuxSwipeNotificationCard> {
  double _dx = 0;
  bool _menuOpen = false;

  @override
  Widget build(BuildContext context) {
    final c = DuxThemeColors.of(context);
    final zh = kitIsChinese(context);
    final dismissProgress = (_dx.abs() / 72.0).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          children: <Widget>[
            if (_dx != 0)
              Positioned.fill(
                child: Container(
                  color: c.danger.withValues(alpha: 0.22 + 0.35 * dismissProgress),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment:
                      _dx < 0 ? Alignment.centerRight : Alignment.centerLeft,
                  child: BarGlyph(KitIcons.xmark, size: 14, color: c.danger),
                ),
              ),
            GestureDetector(
              onTap: widget.onTap,
              onSecondaryTap: () => setState(() => _menuOpen = !_menuOpen),
              onHorizontalDragUpdate: (d) {
                setState(() => _dx = (_dx + d.delta.dx).clamp(-140.0, 140.0));
              },
              onHorizontalDragEnd: (_) {
                if (_dx.abs() >= 72.0) {
                  widget.onDismiss();
                } else {
                  setState(() => _dx = 0);
                }
              },
              child: Transform.translate(
                offset: Offset(_dx, 0),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: c.popoutCardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: c.popoutBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              widget.summary.isNotEmpty
                                  ? widget.summary
                                  : widget.appName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: c.text,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                          if (widget.timeLabel.isNotEmpty) ...<Widget>[
                            const SizedBox(width: 6),
                            Text(
                              widget.timeLabel,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: c.textMuted,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ],
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: () {
                              final text = widget.body.isNotEmpty
                                  ? '${widget.summary}\n${widget.body}'.trim()
                                  : widget.summary;
                              if (text.isNotEmpty) {
                                unawaited(
                                  Clipboard.setData(ClipboardData(text: text)),
                                );
                              }
                            },
                            child: BarGlyph(
                              KitIcons.clipboard,
                              size: 10.5,
                              color: c.textMuted,
                            ),
                          ),
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: widget.onDismiss,
                            child: BarGlyph(
                              KitIcons.xmark,
                              size: 10.5,
                              color: c.textMuted,
                            ),
                          ),
                        ],
                      ),
                      if (widget.body.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 3),
                        Text(
                          widget.body,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: c.textMuted,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ],
                      if (widget.actions.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 7),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: <Widget>[
                            for (final act in widget.actions.take(3))
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: act.$2,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: c.primary.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(9),
                                    border: Border.all(
                                      color: c.primary.withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: Text(
                                    act.$1,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: c.primary,
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                      if (_menuOpen) ...<Widget>[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: <Widget>[
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                final text = widget.body.isNotEmpty
                                    ? '${widget.summary}\n${widget.body}'.trim()
                                    : widget.summary;
                                if (text.isNotEmpty) {
                                  unawaited(
                                    Clipboard.setData(ClipboardData(text: text)),
                                  );
                                }
                                setState(() => _menuOpen = false);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: c.popoutBg,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: c.popoutBorder),
                                ),
                                child: Text(
                                  zh ? '复制内容' : 'Copy',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: c.text,
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                              ),
                            ),
                            if (widget.onMuteApp != null)
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  setState(() => _menuOpen = false);
                                  widget.onMuteApp!();
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: c.danger.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: c.danger.withValues(alpha: 0.45),
                                    ),
                                  ),
                                  child: Text(
                                    zh
                                        ? '静音 ${widget.appName}'
                                        : 'Mute ${widget.appName}',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: c.danger,
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
