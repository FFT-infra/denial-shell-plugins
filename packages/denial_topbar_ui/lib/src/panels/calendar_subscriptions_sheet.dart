/// Inline Calendar ICS / CalDAV subscription manager panel and color parser
/// used by [FluentCalendarFocusAtom] and [FluentAgendaListAtom].
library;

import 'dart:async';

import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/calendar_agenda_service.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

/// Parses a `#RRGGBB` / `#AARRGGBB` / `0x...` hex color string, returning
/// [fallback] when empty or malformed.
Color parseCalendarHexColor(String? raw, Color fallback) {
  final s = (raw ?? '').trim();
  if (s.isEmpty) return fallback;
  var hex = s.startsWith('#') ? s.substring(1) : s;
  if (hex.toLowerCase().startsWith('0x')) {
    hex = hex.substring(2);
  }
  if (hex.length == 6) {
    hex = 'ff$hex';
  }
  if (hex.length != 8) return fallback;
  final parsed = int.tryParse(hex, radix: 16);
  return parsed == null ? fallback : Color(parsed);
}

/// Extracts typed `syncErrors` from a `calendar` [ShellDataBus] payload.
Map<String, String> readCalendarSyncErrors(Map<String, Object?> cal) {
  final raw = cal['syncErrors'];
  if (raw is! Map) return const <String, String>{};
  return <String, String>{
    for (final e in raw.entries)
      if (e.key != null && e.value != null) '${e.key}': '${e.value}',
  };
}

/// Interactive subscription manager for ICS and CalDAV calendars persisted via
/// [readCalendarSubscriptions] / [saveCalendarSubscriptions] and synced via
/// [shellCalendarAgendaService].
class CalendarSubscriptionsPane extends StatefulWidget {
  const CalendarSubscriptionsPane({
    required this.onClose,
    this.syncErrors = const <String, String>{},
    this.remoteEventCount = 0,
    this.showBack = true,
    super.key,
  });

  final VoidCallback onClose;
  final Map<String, String> syncErrors;
  final int remoteEventCount;

  /// Whether the header offers a back chevron. Settings embeds this pane as a
  /// first-class tab, so it has nothing to go back to.
  final bool showBack;

  @override
  State<CalendarSubscriptionsPane> createState() =>
      _CalendarSubscriptionsPaneState();
}

class _CalendarSubscriptionsPaneState extends State<CalendarSubscriptionsPane> {
  static const List<String> _presetColors = <String>[
    '#0a84ff',
    '#30a46c',
    '#f5a524',
    '#ff6b35',
    '#ff453a',
    '#bf5af2',
    '#5e5ce6',
    '#63d0df',
  ];

  late List<CalendarSubscriptionConfig> _subs;
  bool _syncing = false;
  bool _editing = false;
  String? _editingId;
  String _kind = 'ics';
  String _colorHex = '#0a84ff';
  String? _errorText;
  String? _statusText;

  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _urlCtrl = TextEditingController();
  final TextEditingController _userCtrl = TextEditingController();
  final TextEditingController _envCtrl = TextEditingController();
  final TextEditingController _tokenCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _subs = List<CalendarSubscriptionConfig>.from(readCalendarSubscriptions());
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _urlCtrl.dispose();
    _userCtrl.dispose();
    _envCtrl.dispose();
    _tokenCtrl.dispose();
    super.dispose();
  }

  void _openAddForm() {
    setState(() {
      _editing = true;
      _editingId = null;
      _kind = 'ics';
      _colorHex = _presetColors[_subs.length % _presetColors.length];
      _errorText = null;
      _nameCtrl.text = '';
      _urlCtrl.text = '';
      _userCtrl.text = '';
      _envCtrl.text = '';
      _tokenCtrl.text = '';
    });
  }

  void _openEditForm(CalendarSubscriptionConfig sub) {
    setState(() {
      _editing = true;
      _editingId = sub.id;
      _kind = sub.isCalDav ? 'caldav' : 'ics';
      _colorHex = sub.colorHex.trim().isNotEmpty
          ? sub.colorHex.trim()
          : _presetColors[0];
      _errorText = null;
      _nameCtrl.text = sub.name;
      _urlCtrl.text = sub.url;
      _userCtrl.text = sub.username;
      _envCtrl.text = sub.passwordEnvVar;
      _tokenCtrl.text = sub.token;
    });
  }

  Future<void> _persistAndSync({bool syncRemote = true}) async {
    saveCalendarSubscriptions(_subs);
    if (!syncRemote) return;
    if (mounted) setState(() => _syncing = true);
    try {
      final snap = await shellCalendarAgendaService.refresh(force: true);
      if (!mounted) return;
      final errs = snap['syncErrors'];
      final remoteCount = (snap['remoteEventCount'] as num?)?.round() ?? 0;
      final zh = kitIsChinese(context);
      setState(() {
        _syncing = false;
        _statusText = errs is Map && errs.isNotEmpty
            ? (zh
                  ? '同步完成，存在 ${errs.length} 个订阅异常'
                  : 'Synced with ${errs.length} error(s)')
            : (zh
                  ? '已同步 $remoteCount 条远端日程'
                  : 'Synced $remoteCount remote event(s)');
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _syncing = false;
        _statusText = '$e';
      });
    }
  }

  void _saveForm() {
    final zh = kitIsChinese(context);
    final url = _urlCtrl.text.trim();
    final name = _nameCtrl.text.trim();
    final id = _editingId ?? 'cal_${DateTime.now().millisecondsSinceEpoch}';
    final existingEnabled = _editingId == null
        ? true
        : (_subs.where((s) => s.id == _editingId).firstOrNull?.enabled ?? true);
    final candidate = CalendarSubscriptionConfig(
      id: id,
      name: name.isEmpty ? (_kind == 'caldav' ? 'CalDAV' : 'ICS') : name,
      url: url,
      kind: _kind,
      username: _userCtrl.text.trim(),
      passwordEnvVar: _envCtrl.text.trim(),
      token: _tokenCtrl.text.trim(),
      enabled: existingEnabled,
      colorHex: _colorHex,
    );
    if (candidate.normalizedHttpUrl == null) {
      setState(() {
        _errorText = zh
            ? '请输入有效的 https://、http:// 或 webcal:// 地址'
            : 'Enter a valid https://, http://, or webcal:// URL';
      });
      return;
    }

    setState(() {
      final idx = _subs.indexWhere((s) => s.id == id);
      if (idx >= 0) {
        _subs[idx] = candidate;
      } else {
        _subs.add(candidate);
      }
      _editing = false;
      _errorText = null;
    });
    unawaited(_persistAndSync());
  }

  void _toggleEnabled(CalendarSubscriptionConfig sub, bool enabled) {
    setState(() {
      final idx = _subs.indexWhere((s) => s.id == sub.id);
      if (idx >= 0) {
        _subs[idx] = CalendarSubscriptionConfig(
          id: sub.id,
          name: sub.name,
          url: sub.url,
          kind: sub.kind,
          username: sub.username,
          passwordEnvVar: sub.passwordEnvVar,
          token: sub.token,
          enabled: enabled,
          colorHex: sub.colorHex,
        );
      }
    });
    unawaited(_persistAndSync());
  }

  void _removeSub(String id) {
    setState(() => _subs.removeWhere((s) => s.id == id));
    unawaited(_persistAndSync());
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final zh = kitIsChinese(context);
    final hairline = theme.colors.textPrimary.withValues(
      alpha: dark ? 0.10 : 0.09,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (widget.showBack || _editing)
                Pressable(
                  onTap: _editing
                      ? () => setState(() => _editing = false)
                      : widget.onClose,
                  scale: Pressable.small,
                  wash: true,
                  shape: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      KitIcons.chevronLeft,
                      size: 14,
                      color: theme.colors.textPrimary,
                    ),
                  ),
                ),
              if (widget.showBack || _editing) const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _editing
                      ? (_editingId == null
                            ? (zh ? '新增日历订阅' : 'Add Subscription')
                            : (zh ? '编辑日历订阅' : 'Edit Subscription'))
                      : (zh ? 'ICS / CalDAV 订阅' : 'Calendar Subscriptions'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KitTypography.title.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              if (!_editing) ...<Widget>[
                Pressable(
                  onTap: _syncing ? null : () => unawaited(_persistAndSync()),
                  scale: Pressable.small,
                  wash: true,
                  shape: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      KitIcons.arrowClockwise,
                      size: 13,
                      color: _syncing ? accent : theme.colors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Pressable(
                  onTap: _openAddForm,
                  scale: Pressable.small,
                  wash: true,
                  shape: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(KitIcons.plus, size: 14, color: accent),
                  ),
                ),
              ],
            ],
          ),
          if (_statusText != null && !_editing) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              _statusText!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KitTypography.caption.copyWith(
                fontSize: 11,
                color: theme.colors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Container(height: 0.8, color: hairline),
          const SizedBox(height: 8),
          if (_editing)
            _buildForm(theme, style, accent, dark, zh)
          else if (_subs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    KitIcons.calendar,
                    size: 22,
                    color: theme.colors.textTertiary,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    zh
                        ? '暂无远端订阅，点击右上角 + 添加 .ics 或 CalDAV 日历'
                        : 'No remote calendars yet. Tap + to add an .ics or CalDAV feed.',
                    textAlign: TextAlign.center,
                    style: KitTypography.caption.copyWith(
                      fontSize: 11.5,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ],
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (var i = 0; i < _subs.length; i++) ...<Widget>[
                      if (i > 0) const SizedBox(height: 6),
                      _buildSubRow(_subs[i], theme, style, accent, dark, zh),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSubRow(
    CalendarSubscriptionConfig sub,
    ShellThemeData theme,
    KitStyle style,
    Color accent,
    bool dark,
    bool zh,
  ) {
    final dotColor = parseCalendarHexColor(sub.colorHex, accent);
    final err = widget.syncErrors[sub.id];
    final bg = theme.colors.textPrimary.withValues(alpha: dark ? 0.05 : 0.04);
    final statusLabel = err != null && err.isNotEmpty
        ? err
        : (!sub.enabled
              ? (zh ? '已停用' : 'Disabled')
              : (zh ? '已启用 (${widget.remoteEventCount})' : 'Active'));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(style.corner(8)),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        sub.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KitTypography.menuRow.copyWith(
                          fontSize: 12.2,
                          fontWeight: FontWeight.w600,
                          color: theme.colors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        sub.isCalDav ? 'CalDAV' : 'ICS',
                        style: KitTypography.caption.copyWith(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  sub.url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KitTypography.caption.copyWith(
                    fontSize: 10.5,
                    color: theme.colors.textSecondary,
                  ),
                ),
                Text(
                  statusLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KitTypography.caption.copyWith(
                    fontSize: 10.5,
                    color: err != null && err.isNotEmpty
                        ? const Color(0xffff453a)
                        : theme.colors.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Transform.scale(
            scale: 0.72,
            child: KitSwitch(
              value: sub.enabled,
              onChanged: (v) => _toggleEnabled(sub, v),
            ),
          ),
          Pressable(
            onTap: () => _openEditForm(sub),
            scale: Pressable.small,
            wash: true,
            shape: BorderRadius.circular(5),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.edit_rounded,
                size: 13,
                color: theme.colors.textSecondary,
              ),
            ),
          ),
          Pressable(
            onTap: () => _removeSub(sub.id),
            scale: Pressable.small,
            wash: true,
            shape: BorderRadius.circular(5),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                KitIcons.trash,
                size: 13,
                color: const Color(0xffff453a),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildForm(
    ShellThemeData theme,
    KitStyle style,
    Color accent,
    bool dark,
    bool zh,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            _kindChip('ics', 'ICS', accent, theme, style),
            const SizedBox(width: 6),
            _kindChip('caldav', 'CalDAV', accent, theme, style),
            const Spacer(),
            for (final hex in _presetColors)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Pressable(
                  onTap: () => setState(() => _colorHex = hex),
                  scale: Pressable.small,
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: parseCalendarHexColor(hex, accent),
                      shape: BoxShape.circle,
                      border: _colorHex.toLowerCase() == hex
                          ? Border.all(
                              color: theme.colors.textPrimary,
                              width: 1.5,
                            )
                          : null,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        KitTextField(
          controller: _nameCtrl,
          hintText: zh ? '日历名称 (例如 工作日程)' : 'Calendar name (e.g. Work)',
        ),
        const SizedBox(height: 6),
        KitTextField(
          controller: _urlCtrl,
          hintText: _kind == 'caldav'
              ? 'https://caldav.example.com/calendars/user/'
              : 'https://example.com/calendar.ics',
        ),
        if (_kind == 'caldav') ...<Widget>[
          const SizedBox(height: 6),
          KitTextField(
            controller: _userCtrl,
            hintText: zh ? '用户名 (可选)' : 'Username (optional)',
          ),
          const SizedBox(height: 6),
          KitTextField(
            controller: _envCtrl,
            hintText: zh
                ? '密码环境变量名 (推荐，如 CALDAV_PASS)'
                : 'Password env var (recommended, e.g. CALDAV_PASS)',
          ),
          const SizedBox(height: 6),
          KitTextField(
            controller: _tokenCtrl,
            obscureText: true,
            hintText: zh ? '或直接输入密码 / Token' : 'Or password / token',
          ),
        ],
        if (_errorText != null) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            _errorText!,
            style: KitTypography.caption.copyWith(
              fontSize: 11,
              color: const Color(0xffff453a),
            ),
          ),
        ],
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            Pressable(
              onTap: () => setState(() => _editing = false),
              scale: Pressable.small,
              wash: true,
              shape: BorderRadius.circular(style.corner(6)),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                child: Text(
                  zh ? '取消' : 'Cancel',
                  style: KitTypography.caption.copyWith(
                    color: theme.colors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Pressable(
              onTap: _saveForm,
              scale: Pressable.small,
              shape: BorderRadius.circular(style.corner(6)),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(style.corner(6)),
                ),
                child: Text(
                  zh ? '保存并同步' : 'Save & Sync',
                  style: KitTypography.caption.copyWith(
                    color: style.onAccent(theme),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _kindChip(
    String value,
    String label,
    Color accent,
    ShellThemeData theme,
    KitStyle style,
  ) {
    final selected = _kind == value;
    return Pressable(
      onTap: () => setState(() => _kind = value),
      scale: Pressable.small,
      shape: BorderRadius.circular(style.corner(6)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.18)
              : theme.colors.textPrimary.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(style.corner(6)),
        ),
        child: Text(
          label,
          style: KitTypography.caption.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: selected ? accent : theme.colors.textSecondary,
          ),
        ),
      ),
    );
  }
}
