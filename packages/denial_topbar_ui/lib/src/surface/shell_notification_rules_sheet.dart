/// Notification History & Filter Rules panes (`Live | History | Rules`) for
/// [ShellNotificationsStackAtom], wired directly to [shellNotificationHistory].
library;

import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/notification_history_store.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

/// Active view mode inside [ShellNotificationsStackAtom].
enum NotificationCenterTab { live, history, rules }

/// Compact pill bar switching between Live notifications, persistent History,
/// and Mute/Pin Filter Rules.
class ShellNotificationTabsBar extends StatelessWidget {
  const ShellNotificationTabsBar({
    required this.activeTab,
    required this.onSelect,
    required this.liveCount,
    required this.unreadHistoryCount,
    required this.rulesCount,
    super.key,
  });

  final NotificationCenterTab activeTab;
  final ValueChanged<NotificationCenterTab> onSelect;
  final int liveCount;
  final int unreadHistoryCount;
  final int rulesCount;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final bg = theme.colors.textPrimary.withValues(alpha: 0.06);

    Widget pill(NotificationCenterTab tab, String label, int badge) {
      final selected = activeTab == tab;
      return Expanded(
        child: Pressable(
          onTap: () => onSelect(tab),
          scale: Pressable.small,
          shape: BorderRadius.circular(style.corner(7)),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: selected ? accent : const Color(0x00000000),
              borderRadius: BorderRadius.circular(style.corner(7)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KitTypography.caption.copyWith(
                      fontSize: 11.2,
                      fontWeight: FontWeight.w600,
                      color: selected
                          ? style.onAccent(theme)
                          : theme.colors.textSecondary,
                    ),
                  ),
                ),
                if (badge > 0) ...<Widget>[
                  const SizedBox(width: 4),
                  Text(
                    '$badge',
                    style: KitTypography.caption.copyWith(
                      fontSize: 10.2,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? style.onAccent(theme).withValues(alpha: 0.88)
                          : accent,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(style.corner(9)),
      ),
      child: Row(
        children: <Widget>[
          pill(NotificationCenterTab.live, zh ? '实时' : 'Live', liveCount),
          pill(
            NotificationCenterTab.history,
            zh ? '历史' : 'History',
            unreadHistoryCount,
          ),
          pill(NotificationCenterTab.rules, zh ? '规则' : 'Rules', rulesCount),
        ],
      ),
    );
  }
}

/// Persistent notification history viewer with unread filter, search query,
/// Pin, Mark Read, Mute App, Add Keyword Rule, Mark All Read, and Clear.
class ShellNotificationHistoryPane extends StatefulWidget {
  const ShellNotificationHistoryPane({
    required this.query,
    required this.onCreateKeywordRule,
    required this.onStoreChanged,
    super.key,
  });

  final String query;
  final void Function(String appPattern, String keywordPattern)
  onCreateKeywordRule;
  final VoidCallback onStoreChanged;

  @override
  State<ShellNotificationHistoryPane> createState() =>
      _ShellNotificationHistoryPaneState();
}

class _ShellNotificationHistoryPaneState
    extends State<ShellNotificationHistoryPane> {
  bool _unreadOnly = false;

  @override
  void initState() {
    super.initState();
    shellNotificationHistory.load();
  }

  String _formatAge(int timestampMs, bool zh) {
    final diff = DateTime.now().millisecondsSinceEpoch - timestampMs;
    if (diff < 60000) return zh ? '刚刚' : 'now';
    final mins = diff ~/ 60000;
    if (mins < 60) return zh ? '$mins分钟前' : '${mins}m';
    final hrs = mins ~/ 60;
    if (hrs < 24) return zh ? '$hrs小时前' : '${hrs}h';
    final days = hrs ~/ 24;
    return zh ? '$days天前' : '${days}d';
  }

  void _muteApp(NotificationHistoryEntry entry) {
    final app = entry.appName.trim();
    if (app.isEmpty) return;
    shellNotificationHistory.addRule(
      NotificationFilterRule(
        id: 'mute_${app.toLowerCase()}_${DateTime.now().millisecondsSinceEpoch}',
        appPattern: app,
        action: NotificationRuleAction.mute,
      ),
    );
    setState(() {});
    widget.onStoreChanged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final zh = kitIsChinese(context);
    final items = shellNotificationHistory.entries(
      query: widget.query,
      includeRead: !_unreadOnly,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Pressable(
              onTap: () => setState(() => _unreadOnly = !_unreadOnly),
              scale: Pressable.small,
              shape: BorderRadius.circular(style.corner(6)),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _unreadOnly
                      ? accent.withValues(alpha: 0.16)
                      : theme.colors.textPrimary.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(style.corner(6)),
                ),
                child: Text(
                  zh ? '仅未读' : 'Unread only',
                  style: KitTypography.caption.copyWith(
                    fontSize: 10.8,
                    fontWeight: FontWeight.w600,
                    color: _unreadOnly ? accent : theme.colors.textSecondary,
                  ),
                ),
              ),
            ),
            const Spacer(),
            if (shellNotificationHistory.unreadCount > 0)
              Pressable(
                onTap: () {
                  shellNotificationHistory.markAllRead();
                  setState(() {});
                  widget.onStoreChanged();
                },
                scale: Pressable.small,
                wash: true,
                shape: BorderRadius.circular(style.corner(6)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 4,
                  ),
                  child: Text(
                    zh ? '全部已读' : 'Mark Read',
                    style: KitTypography.caption.copyWith(
                      fontSize: 10.8,
                      color: accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            if (shellNotificationHistory.totalCount > 0) ...<Widget>[
              const SizedBox(width: 4),
              Pressable(
                onTap: () {
                  shellNotificationHistory.clear(keepPinned: true);
                  setState(() {});
                  widget.onStoreChanged();
                },
                scale: Pressable.small,
                wash: true,
                shape: BorderRadius.circular(style.corner(6)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 4,
                  ),
                  child: Text(
                    zh ? '清空非置顶' : 'Clear',
                    style: KitTypography.caption.copyWith(
                      fontSize: 10.8,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: Text(
                zh ? '暂无符合条件的通知记录' : 'No recorded notifications',
                style: KitTypography.caption.copyWith(
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
          )
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 320),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (var i = 0; i < items.length; i++) ...<Widget>[
                    if (i > 0) const SizedBox(height: 6),
                    _buildHistoryRow(items[i], theme, style, accent, zh),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildHistoryRow(
    NotificationHistoryEntry entry,
    ShellThemeData theme,
    KitStyle style,
    Color accent,
    bool zh,
  ) {
    final bg = theme.colors.textPrimary.withValues(
      alpha: entry.read ? 0.04 : 0.08,
    );
    return Pressable(
      onTap: () {
        shellNotificationHistory.markRead(entry.id);
        setState(() {});
        widget.onStoreChanged();
      },
      shape: BorderRadius.circular(style.corner(9)),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(style.corner(9)),
          border: entry.pinned
              ? Border.all(color: accent.withValues(alpha: 0.38))
              : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      if (!entry.read)
                        Container(
                          width: 6,
                          height: 6,
                          margin: const EdgeInsets.only(right: 5),
                          decoration: BoxDecoration(
                            color: accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                      Flexible(
                        child: Text(
                          entry.appName.isEmpty
                              ? (zh ? '系统通知' : 'System')
                              : entry.appName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: KitTypography.caption.copyWith(
                            fontSize: 10.6,
                            fontWeight: FontWeight.w600,
                            color: theme.colors.textSecondary,
                          ),
                        ),
                      ),
                      if (entry.count > 1) ...<Widget>[
                        const SizedBox(width: 4),
                        Text(
                          'x${entry.count}',
                          style: KitTypography.caption.copyWith(
                            fontSize: 10,
                            color: accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                      const SizedBox(width: 6),
                      Text(
                        _formatAge(entry.timestampMs, zh),
                        style: KitTypography.caption.copyWith(
                          fontSize: 10,
                          color: theme.colors.textTertiary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    entry.summary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KitTypography.menuRow.copyWith(
                      fontSize: 12.2,
                      fontWeight: FontWeight.w600,
                      color: theme.colors.textPrimary,
                    ),
                  ),
                  if (entry.body.trim().isNotEmpty)
                    Text(
                      entry.body.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: KitTypography.caption.copyWith(
                        fontSize: 11,
                        color: theme.colors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    _miniIconBtn(
                      icon: entry.pinned
                          ? Icons.push_pin_rounded
                          : Icons.push_pin_outlined,
                      color: entry.pinned ? accent : theme.colors.textSecondary,
                      onTap: () {
                        shellNotificationHistory.togglePin(entry.id);
                        setState(() {});
                        widget.onStoreChanged();
                      },
                    ),
                    if (entry.appName.trim().isNotEmpty)
                      _miniIconBtn(
                        icon: KitIcons.bellSlash,
                        color: theme.colors.textSecondary,
                        onTap: () => _muteApp(entry),
                      ),
                    _miniIconBtn(
                      icon: Icons.filter_alt_rounded,
                      color: theme.colors.textSecondary,
                      onTap: () => widget.onCreateKeywordRule(
                        entry.appName,
                        entry.summary,
                      ),
                    ),
                    _miniIconBtn(
                      icon: KitIcons.trash,
                      color: theme.colors.textTertiary,
                      onTap: () {
                        shellNotificationHistory.remove(entry.id);
                        setState(() {});
                        widget.onStoreChanged();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Interactive Mute / PinTop / Allow rule manager backed by
/// [shellNotificationHistory].
class ShellNotificationRulesPane extends StatefulWidget {
  const ShellNotificationRulesPane({
    required this.onStoreChanged,
    this.initialAppPattern = '',
    this.initialKeywordPattern = '',
    super.key,
  });

  final VoidCallback onStoreChanged;
  final String initialAppPattern;
  final String initialKeywordPattern;

  @override
  State<ShellNotificationRulesPane> createState() =>
      _ShellNotificationRulesPaneState();
}

class _ShellNotificationRulesPaneState
    extends State<ShellNotificationRulesPane> {
  final TextEditingController _appCtrl = TextEditingController();
  final TextEditingController _kwCtrl = TextEditingController();
  NotificationRuleAction _action = NotificationRuleAction.mute;
  String? _error;

  @override
  void initState() {
    super.initState();
    shellNotificationHistory.load();
    _appCtrl.text = widget.initialAppPattern;
    _kwCtrl.text = widget.initialKeywordPattern;
  }

  @override
  void didUpdateWidget(ShellNotificationRulesPane old) {
    super.didUpdateWidget(old);
    if (widget.initialAppPattern != old.initialAppPattern &&
        widget.initialAppPattern.isNotEmpty) {
      _appCtrl.text = widget.initialAppPattern;
    }
    if (widget.initialKeywordPattern != old.initialKeywordPattern &&
        widget.initialKeywordPattern.isNotEmpty) {
      _kwCtrl.text = widget.initialKeywordPattern;
    }
  }

  @override
  void dispose() {
    _appCtrl.dispose();
    _kwCtrl.dispose();
    super.dispose();
  }

  void _addRule() {
    final zh = kitIsChinese(context);
    final app = _appCtrl.text.trim();
    final kw = _kwCtrl.text.trim();
    if (app.isEmpty && kw.isEmpty) {
      setState(() {
        _error = zh
            ? '请至少填写应用名称或关键词之一'
            : 'Specify an app pattern or keyword';
      });
      return;
    }
    shellNotificationHistory.addRule(
      NotificationFilterRule(
        id: 'rule_${DateTime.now().millisecondsSinceEpoch}',
        appPattern: app,
        keywordPattern: kw,
        action: _action,
      ),
    );
    _appCtrl.clear();
    _kwCtrl.clear();
    setState(() => _error = null);
    widget.onStoreChanged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final zh = kitIsChinese(context);
    final rules = shellNotificationHistory.rules;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KitTextField(
          controller: _appCtrl,
          hintText: zh ? '应用名称匹配 (可选)' : 'App name contains (optional)',
        ),
        const SizedBox(height: 6),
        KitTextField(
          controller: _kwCtrl,
          hintText: zh ? '标题/正文关键词 (可选)' : 'Summary/body keyword (optional)',
        ),
        const SizedBox(height: 6),
        Row(
          children: <Widget>[
            _actionPill(
              NotificationRuleAction.mute,
              zh ? '静音忽略' : 'Mute',
              accent,
              theme,
              style,
            ),
            const SizedBox(width: 6),
            _actionPill(
              NotificationRuleAction.silentHistory,
              zh ? '静默入历史' : 'Quiet',
              accent,
              theme,
              style,
            ),
            const SizedBox(width: 6),
            _actionPill(
              NotificationRuleAction.pinTop,
              zh ? '置顶重要' : 'Pin Top',
              accent,
              theme,
              style,
            ),
            const SizedBox(width: 6),
            _actionPill(
              NotificationRuleAction.allow,
              zh ? '仅记录' : 'Allow',
              accent,
              theme,
              style,
            ),
            const Spacer(),
            Pressable(
              onTap: _addRule,
              scale: Pressable.small,
              shape: BorderRadius.circular(style.corner(7)),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(style.corner(7)),
                ),
                child: Text(
                  zh ? '添加规则' : 'Add Rule',
                  style: KitTypography.caption.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: style.onAccent(theme),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 4),
          Text(
            _error!,
            style: KitTypography.caption.copyWith(
              fontSize: 10.8,
              color: const Color(0xffff453a),
            ),
          ),
        ],
        const SizedBox(height: 8),
        if (rules.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Center(
              child: Text(
                zh ? '暂无过滤规则' : 'No notification filter rules yet',
                style: KitTypography.caption.copyWith(
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
          )
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 210),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (var i = 0; i < rules.length; i++) ...<Widget>[
                    if (i > 0) const SizedBox(height: 5),
                    _buildRuleRow(rules[i], theme, style, accent, zh),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _actionPill(
    NotificationRuleAction val,
    String label,
    Color accent,
    ShellThemeData theme,
    KitStyle style,
  ) {
    final selected = _action == val;
    return Pressable(
      onTap: () => setState(() => _action = val),
      scale: Pressable.small,
      shape: BorderRadius.circular(style.corner(6)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.18)
              : theme.colors.textPrimary.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(style.corner(6)),
        ),
        child: Text(
          label,
          style: KitTypography.caption.copyWith(
            fontSize: 10.8,
            fontWeight: FontWeight.w600,
            color: selected ? accent : theme.colors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildRuleRow(
    NotificationFilterRule rule,
    ShellThemeData theme,
    KitStyle style,
    Color accent,
    bool zh,
  ) {
    final parts = <String>[
      if (rule.appPattern.trim().isNotEmpty) 'app: ${rule.appPattern.trim()}',
      if (rule.keywordPattern.trim().isNotEmpty)
        'kw: ${rule.keywordPattern.trim()}',
    ];
    final actionText = switch (rule.action) {
      NotificationRuleAction.mute =>
        rule.expiresAtMs != null
            ? (zh ? '临时静音' : 'Muted')
            : (zh ? '静音' : 'Mute'),
      NotificationRuleAction.silentHistory => zh ? '静默入历史' : 'Quiet',
      NotificationRuleAction.pinTop => zh ? '置顶' : 'Pin',
      NotificationRuleAction.allow => zh ? '允许' : 'Allow',
    };
    final actionColor = switch (rule.action) {
      NotificationRuleAction.mute => const Color(0xffff453a),
      NotificationRuleAction.silentHistory => const Color(0xffff9f0a),
      NotificationRuleAction.pinTop => accent,
      NotificationRuleAction.allow => theme.colors.textSecondary,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colors.textPrimary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(style.corner(8)),
      ),
      child: Row(
        children: <Widget>[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: actionColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(
              actionText,
              style: KitTypography.caption.copyWith(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: actionColor,
              ),
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              parts.join(' / '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KitTypography.caption.copyWith(
                fontSize: 11.2,
                color: theme.colors.textPrimary,
              ),
            ),
          ),
          _miniIconBtn(
            icon: KitIcons.trash,
            color: theme.colors.textTertiary,
            onTap: () {
              shellNotificationHistory.removeRule(rule.id);
              setState(() {});
              widget.onStoreChanged();
            },
          ),
        ],
      ),
    );
  }
}

Widget _miniIconBtn({
  required IconData icon,
  required Color color,
  required VoidCallback onTap,
}) {
  return Pressable(
    onTap: onTap,
    scale: Pressable.small,
    wash: true,
    shape: BorderRadius.circular(5),
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Icon(icon, size: 12.5, color: color),
    ),
  );
}
