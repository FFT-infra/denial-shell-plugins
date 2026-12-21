import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/models.dart' show UPowerBatteryState;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/detached_run.dart';
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellDragPayloadKind, ShellDropAction;
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:material_ui/material_ui.dart'
    show InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_typography.dart';
import '../l10n.dart';
import 'package:denial_services/productivity_widgets_data.dart';
import 'package:denial_services/vpn_service.dart' as vpn_svc;
import 'package:denial_design/mac_kit.dart';
import 'desktop_widget_drop.dart';

enum _TodoFilter { all, active, done }

/// Interactive inline Todo List widget (`todo`) persisted in `options['items']`.
class TodoWidgetCard extends StatefulWidget {
  const TodoWidgetCard({
    required this.size,
    this.options = const <String, Object?>{},
    this.onOptionsChanged,
    super.key,
  });

  final KitWidgetSize size;
  final Map<String, Object?> options;
  final ValueChanged<Map<String, Object?>>? onOptionsChanged;

  @override
  State<TodoWidgetCard> createState() => _TodoWidgetCardState();
}

class _TodoWidgetCardState extends State<TodoWidgetCard> {
  final TextEditingController _input = TextEditingController();
  _TodoFilter _filter = _TodoFilter.all;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  List<TodoItem> get _items => TodoItem.listFromJson(widget.options['items']);

  void _save(List<TodoItem> next) {
    widget.onOptionsChanged?.call(<String, Object?>{
      ...widget.options,
      'items': TodoItem.listToJson(next),
    });
  }

  void _addTodo() {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _input.clear();
    final next = <TodoItem>[
      TodoItem(
        id: '${DateTime.now().microsecondsSinceEpoch}',
        text: text,
      ),
      ..._items,
    ];
    _save(next);
  }

  void _addDroppedText(String? raw) {
    if (raw == null || raw.trim().isEmpty) return;
    final titles = extractTodoTitlesFromDroppedText(raw);
    if (titles.isEmpty) return;
    final baseTs = DateTime.now().microsecondsSinceEpoch;
    final added = <TodoItem>[
      for (var i = 0; i < titles.length; i++)
        TodoItem(id: '${baseTs + i}', text: titles[i]),
    ];
    _save(<TodoItem>[...added, ..._items]);
  }

  Widget _buildSmallView(
    BuildContext context, {
    required ShellThemeData theme,
    required Color accent,
    required List<TodoItem> allItems,
    required List<TodoItem> visible,
    required int pendingCount,
  }) {
    final preview = visible.take(3).toList(growable: false);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(BarIcons.checkmark, size: 13, color: accent),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  context.tr('Todo List'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.value.copyWith(color: theme.colors.textPrimary),
                ),
              ),
              Text(
                '$pendingCount',
                style: BarType.caption.copyWith(color: accent),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (preview.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  context.tr('All clear'),
                  style: BarType.caption.copyWith(
                    color: theme.colors.textSecondary,
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (final item in preview)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: GestureDetector(
                        onTap: () => _save(<TodoItem>[
                          for (final x in allItems)
                            x.id == item.id ? x.copyWith(done: !x.done) : x,
                        ]),
                        child: Row(
                          children: <Widget>[
                            BarGlyph(
                              item.done
                                  ? BarIcons.checkmark
                                  : BarIcons.circleFill,
                              size: item.done ? 11 : 7,
                              color: item.done
                                  ? accent
                                  : theme.colors.textSecondary,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                item.text,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: BarType.caption.copyWith(
                                  color: item.done
                                      ? theme.colors.textSecondary
                                      : theme.colors.textPrimary,
                                  decoration: item.done
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final zh = kitIsChinese(context);
    final showCompleted = widget.options['showCompleted'] != false;
    final allItems = _items;
    final visible = allItems.where((item) {
      if (!showCompleted && item.done) return false;
      return switch (_filter) {
        _TodoFilter.all => true,
        _TodoFilter.active => !item.done,
        _TodoFilter.done => item.done,
      };
    }).toList(growable: false);

    final pendingCount = allItems.where((e) => !e.done).length;
    final doneCount = allItems.length - pendingCount;

    Widget wrapDrop(Widget child) => DesktopWidgetDropRegion(
      zoneId: 'todo',
      mimeTypes: const <String>['text/plain', 'text/plain;charset=utf-8'],
      action: ShellDropAction.copy,
      actionLabel: zh ? '添加待办事项' : 'Add to Todo',
      radius: style.corner(18),
      acceptsInternal: (payload) =>
          payload.kind == ShellDragPayloadKind.text &&
          (payload.textPayload?.trim().isNotEmpty ?? false),
      onExternalDrop: (drop) => _addDroppedText(drop.text),
      onInternalDrop: (payload) => _addDroppedText(payload.textPayload),
      child: child,
    );

    if (widget.size == KitWidgetSize.small) {
      return wrapDrop(
        _buildSmallView(
          context,
          theme: theme,
          accent: accent,
          allItems: allItems,
          visible: visible,
          pendingCount: pendingCount,
        ),
      );
    }

    return wrapDrop(
      Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(BarIcons.checkmark, size: 14, color: accent),
              const SizedBox(width: 6),
              Text(
                context.tr('Todo List'),
                style: BarType.title.copyWith(color: theme.colors.textPrimary),
              ),
              const Spacer(),
              for (final f in _TodoFilter.values) ...<Widget>[
                Pressable(
                  onTap: () => setState(() => _filter = f),
                  scale: Pressable.small,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _filter == f
                          ? accent.withValues(alpha: 0.2)
                          : null,
                      borderRadius: BorderRadius.circular(style.pill(12)),
                    ),
                    child: Text(
                      switch (f) {
                        _TodoFilter.all => context.tr('All'),
                        _TodoFilter.active => context.tr('Pending'),
                        _TodoFilter.done => context.tr('Completed'),
                      },
                      style: BarType.caption.copyWith(
                        color: _filter == f
                            ? accent
                            : theme.colors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
              if (doneCount > 0) ...<Widget>[
                const SizedBox(width: 4),
                Pressable(
                  onTap: () => _save(<TodoItem>[
                    for (final item in allItems)
                      if (!item.done) item,
                  ]),
                  scale: Pressable.small,
                  child: Text(
                    context.tr('Clear Done'),
                    style: BarType.caption.copyWith(
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: KitTextField(
                  controller: _input,
                  height: 28,
                  hintText: context.tr('Add Todo'),
                  onSubmitted: (_) => _addTodo(),
                ),
              ),
              const SizedBox(width: 6),
              Pressable(
                onTap: _addTodo,
                scale: Pressable.small,
                child: Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(style.corner(7)),
                  ),
                  child: BarGlyph(BarIcons.plus, size: 13, color: accent),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: visible.isEmpty
                ? Center(
                    child: Text(
                      context.tr('No matching items'),
                      style: BarType.caption.copyWith(
                        color: theme.colors.textSecondary,
                      ),
                    ),
                  )
                : ListView.separated(
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 4),
                    itemBuilder: (context, index) {
                      final item = visible[index];
                      return Row(
                        children: <Widget>[
                          Pressable(
                            onTap: () => _save(<TodoItem>[
                              for (final x in allItems)
                                x.id == item.id
                                    ? x.copyWith(done: !x.done)
                                    : x,
                            ]),
                            scale: Pressable.small,
                            child: Container(
                              width: 18,
                              height: 18,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: item.done
                                    ? accent
                                    : theme.colors.textPrimary.withValues(
                                        alpha: 0.08,
                                      ),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: item.done
                                  ? BarGlyph(
                                      BarIcons.checkmark,
                                      size: 11,
                                      color: style.onAccent(theme),
                                    )
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              item.text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BarType.caption.copyWith(
                                color: item.done
                                    ? theme.colors.textSecondary
                                    : theme.colors.textPrimary,
                                decoration: item.done
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                          ),
                          Pressable(
                            onTap: () => _save(<TodoItem>[
                              for (final x in allItems)
                                if (x.id != item.id) x,
                            ]),
                            scale: Pressable.small,
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: BarGlyph(
                                BarIcons.xmark,
                                size: 11,
                                color: theme.colors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
      ),
    );
  }
}

/// Event countdown widget (`countdown`) persisted in `options['events']`.
class CountdownWidgetCard extends StatefulWidget {
  const CountdownWidgetCard({
    required this.size,
    this.options = const <String, Object?>{},
    this.onOptionsChanged,
    super.key,
  });

  final KitWidgetSize size;
  final Map<String, Object?> options;
  final ValueChanged<Map<String, Object?>>? onOptionsChanged;

  @override
  State<CountdownWidgetCard> createState() => _CountdownWidgetCardState();
}

class _CountdownWidgetCardState extends State<CountdownWidgetCard> {
  final TextEditingController _title = TextEditingController();
  int _daysAhead = 7;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  List<CountdownItem> get _events {
    final stored = CountdownItem.listFromJson(widget.options['events']);
    if (stored.isNotEmpty) return stored;
    final now = DateTime.now();
    return <CountdownItem>[
      CountdownItem(
        id: 'weekend',
        title: 'Weekend',
        targetEpochMs: now
            .add(Duration(days: (DateTime.saturday - now.weekday + 7) % 7 + 1))
            .millisecondsSinceEpoch,
      ),
    ];
  }

  void _save(List<CountdownItem> next) {
    widget.onOptionsChanged?.call(<String, Object?>{
      ...widget.options,
      'events': CountdownItem.listToJson(next),
    });
  }

  void _addEvent() {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    _title.clear();
    final target = DateTime.now().add(Duration(days: _daysAhead));
    _save(<CountdownItem>[
      CountdownItem(
        id: '${target.millisecondsSinceEpoch}',
        title: title,
        targetEpochMs: target.millisecondsSinceEpoch,
      ),
      ...CountdownItem.listFromJson(widget.options['events']),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final showHours = widget.options['showHours'] != false;
    final events = _events;
    final now = DateTime.now();

    if (widget.size == KitWidgetSize.small) {
      final first = events.first;
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                BarGlyph(BarIcons.calendar, size: 13, color: accent),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    first.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BarType.value.copyWith(color: theme.colors.textPrimary),
                  ),
                ),
              ],
            ),
            const Spacer(),
            Text(
              formatCountdownRemaining(now, first.target, showHours: showHours),
              style: BarType.display.copyWith(
                fontSize: 20,
                color: accent,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
            Text(
              context.tr('Countdown'),
              style: BarType.caption.copyWith(color: theme.colors.textSecondary),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(BarIcons.calendar, size: 14, color: accent),
              const SizedBox(width: 6),
              Text(
                context.tr('Countdown'),
                style: BarType.title.copyWith(color: theme.colors.textPrimary),
              ),
              const Spacer(),
              for (final d in const <int>[1, 7, 30])
                Pressable(
                  onTap: () => setState(() => _daysAhead = d),
                  scale: Pressable.small,
                  child: Container(
                    margin: const EdgeInsets.only(left: 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _daysAhead == d
                          ? accent.withValues(alpha: 0.2)
                          : theme.colors.textPrimary.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(style.pill(12)),
                    ),
                    child: Text(
                      '+${d}d',
                      style: BarType.caption.copyWith(
                        color: _daysAhead == d
                            ? accent
                            : theme.colors.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: KitTextField(
                  controller: _title,
                  height: 26,
                  hintText: context.tr('Event title…'),
                  onSubmitted: (_) => _addEvent(),
                ),
              ),
              const SizedBox(width: 6),
              Pressable(
                onTap: _addEvent,
                scale: Pressable.small,
                child: Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(style.corner(7)),
                  ),
                  child: BarGlyph(BarIcons.plus, size: 12, color: accent),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: ListView.separated(
              itemCount: events.length,
              separatorBuilder: (_, _) => const SizedBox(height: 4),
              itemBuilder: (context, index) {
                final item = events[index];
                final label = formatCountdownRemaining(
                  now,
                  item.target,
                  showHours: showHours,
                );
                return Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BarType.caption.copyWith(
                          color: theme.colors.textPrimary,
                        ),
                      ),
                    ),
                    Text(
                      label,
                      style: BarType.value.copyWith(
                        color: accent,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                    if (widget.options['events'] is List &&
                        (widget.options['events'] as List).isNotEmpty) ...<Widget>[
                      const SizedBox(width: 4),
                      Pressable(
                        onTap: () => _save(<CountdownItem>[
                          for (final x in events)
                            if (x.id != item.id) x,
                        ]),
                        scale: Pressable.small,
                        child: BarGlyph(
                          BarIcons.xmark,
                          size: 11,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// VPN & Tailscale tunnel status widget (`vpn`) with copyable IP and optional
/// connect/disconnect commands (`options['connectCommand']`/`'disconnectCommand'`).
class VpnStatusWidgetCard extends StatefulWidget {
  const VpnStatusWidgetCard({
    required this.size,
    this.options = const <String, Object?>{},
    super.key,
  });

  final KitWidgetSize size;
  final Map<String, Object?> options;

  @override
  State<VpnStatusWidgetCard> createState() => _VpnStatusWidgetCardState();
}

class _VpnStatusWidgetCardState extends State<VpnStatusWidgetCard> {
  vpn_svc.VpnSnapshot _snap = const vpn_svc.VpnSnapshot();
  bool _loading = false;
  final Set<String> _busyKeys = <String>{};
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
    _timer = Timer.periodic(const Duration(seconds: 12), (_) {
      unawaited(_refresh());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_loading) return;
    _loading = true;
    try {
      final snap = await vpn_svc.probeVpnStatus();
      if (!mounted) return;
      setState(() => _snap = snap);
    } on Object {
      // Ignore probe errors outside Linux.
    } finally {
      _loading = false;
    }
  }

  Future<void> _toggleTunnel(vpn_svc.VpnConnectionInfo conn) async {
    final key = '${conn.kind}:${conn.name}';
    if (_busyKeys.contains(key)) return;
    setState(() => _busyKeys.add(key));
    try {
      if (conn.active) {
        await vpn_svc.disconnectVpnProfile(
          name: conn.name,
          kind: conn.kind,
          managedByNm: conn.managedByNm,
        );
      } else {
        await vpn_svc.connectVpnProfile(
          name: conn.name,
          kind: conn.kind,
          managedByNm: conn.managedByNm,
        );
      }
      final next = await vpn_svc.probeVpnStatus();
      if (!mounted) return;
      setState(() => _snap = next);
    } finally {
      if (mounted) setState(() => _busyKeys.remove(key));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final all = _snap.connections;
    final activeCount = all.where((t) => t.active).length;
    final connectCmd = widget.options['connectCommand'] is String
        ? (widget.options['connectCommand'] as String).trim()
        : '';
    final disconnectCmd = widget.options['disconnectCommand'] is String
        ? (widget.options['disconnectCommand'] as String).trim()
        : '';

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(
                BarIcons.lockShieldFill,
                size: 14,
                color: activeCount > 0 ? macGreen : theme.colors.textSecondary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.tr('VPN & Tailscale'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.title.copyWith(color: theme.colors.textPrimary),
                ),
              ),
              Pressable(
                onTap: () => unawaited(_refresh()),
                scale: Pressable.small,
                child: BarGlyph(
                  BarIcons.arrowClockwise,
                  size: 12,
                  color: theme.colors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (all.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  context.tr('Disconnected'),
                  style: BarType.caption.copyWith(
                    color: theme.colors.textSecondary,
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: ListView.separated(
                itemCount: all.length,
                separatorBuilder: (_, _) => const SizedBox(height: 4),
                itemBuilder: (context, index) {
                  final t = all[index];
                  final key = '${t.kind}:${t.name}';
                  final busy = _busyKeys.contains(key);
                  return Pressable(
                    onTap: busy ? null : () => unawaited(_toggleTunnel(t)),
                    onSecondaryTap: t.detail.isEmpty
                        ? null
                        : () => unawaited(
                            Clipboard.setData(ClipboardData(text: t.detail)),
                          ),
                    scale: Pressable.small,
                    child: Row(
                      children: <Widget>[
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: t.active
                                ? macGreen
                                : theme.colors.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            t.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BarType.caption.copyWith(
                              color: theme.colors.textPrimary,
                            ),
                          ),
                        ),
                        if (busy)
                          Text(
                            '…',
                            style: BarType.caption.copyWith(color: accent),
                          )
                        else if (t.detail.isNotEmpty)
                          Text(
                            t.detail,
                            style: BarType.caption.copyWith(
                              color: t.active ? macGreen : accent,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          if (widget.size != KitWidgetSize.small &&
              (connectCmd.isNotEmpty || disconnectCmd.isNotEmpty))
            Row(
              children: <Widget>[
                if (connectCmd.isNotEmpty)
                  Expanded(
                    child: Pressable(
                      onTap: () => unawaited(
                        spawnDetachedFireAndForget('sh', <String>['-c', connectCmd]),
                      ),
                      scale: Pressable.small,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: macGreen.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(style.corner(6)),
                        ),
                        child: Text(
                          context.tr('Connect'),
                          style: BarType.caption.copyWith(color: macGreen),
                        ),
                      ),
                    ),
                  ),
                if (connectCmd.isNotEmpty && disconnectCmd.isNotEmpty)
                  const SizedBox(width: 6),
                if (disconnectCmd.isNotEmpty)
                  Expanded(
                    child: Pressable(
                      onTap: () => unawaited(
                        spawnDetachedFireAndForget(
                          'sh',
                          <String>['-c', disconnectCmd],
                        ),
                      ),
                      scale: Pressable.small,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: theme.colors.textPrimary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(style.corner(6)),
                        ),
                        child: Text(
                          context.tr('Disconnect'),
                          style: BarType.caption.copyWith(
                            color: theme.colors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Named habit/work tally counter widget (`tally`) persisted in `options['counters']`.
class TallyWidgetCard extends StatefulWidget {
  const TallyWidgetCard({
    required this.size,
    this.options = const <String, Object?>{},
    this.onOptionsChanged,
    super.key,
  });

  final KitWidgetSize size;
  final Map<String, Object?> options;
  final ValueChanged<Map<String, Object?>>? onOptionsChanged;

  @override
  State<TallyWidgetCard> createState() => _TallyWidgetCardState();
}

class _TallyWidgetCardState extends State<TallyWidgetCard> {
  final TextEditingController _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  int get _defaultGoal {
    final g = widget.options['defaultGoal'];
    return g is int ? g.clamp(1, 100) : 8;
  }

  List<TallyCounter> get _counters {
    final stored = TallyCounter.listFromJson(widget.options['counters']);
    if (stored.isNotEmpty) return stored;
    return <TallyCounter>[
      TallyCounter(id: 'default', label: 'Focus', count: 0, goal: _defaultGoal),
    ];
  }

  void _save(List<TallyCounter> next) {
    widget.onOptionsChanged?.call(<String, Object?>{
      ...widget.options,
      'counters': TallyCounter.listToJson(next),
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final list = _counters;

    if (widget.size == KitWidgetSize.small) {
      final c = list.first;
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              c.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BarType.value.copyWith(color: theme.colors.textPrimary),
            ),
            const Spacer(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Pressable(
                  onTap: () => _save(<TallyCounter>[
                    c.copyWith(count: c.count - 1),
                    ...list.skip(1),
                  ]),
                  scale: Pressable.small,
                  child: Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: theme.colors.textPrimary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(style.corner(7)),
                    ),
                    child: BarGlyph(
                      BarIcons.minus,
                      size: 12,
                      color: theme.colors.textPrimary,
                    ),
                  ),
                ),
                Text(
                  '${c.count}/${c.goal}',
                  style: BarType.title.copyWith(
                    color: accent,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
                Pressable(
                  onTap: () => _save(<TallyCounter>[
                    c.copyWith(count: c.count + 1),
                    ...list.skip(1),
                  ]),
                  scale: Pressable.small,
                  child: Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(style.corner(7)),
                    ),
                    child: BarGlyph(BarIcons.plus, size: 12, color: accent),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicatorFallback(
                value: c.progress,
                accent: accent,
                track: theme.colors.textPrimary.withValues(alpha: 0.1),
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(BarIcons.plus, size: 13, color: accent),
              const SizedBox(width: 6),
              Text(
                context.tr('Counters'),
                style: BarType.title.copyWith(color: theme.colors.textPrimary),
              ),
              const Spacer(),
              SizedBox(
                width: 96,
                height: 24,
                child: Material(
                  type: MaterialType.transparency,
                  child: TextField(
                    controller: _name,
                    style: BarType.caption.copyWith(
                      color: theme.colors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: context.tr('New counter…'),
                      hintStyle: BarType.caption.copyWith(
                        color: theme.colors.textSecondary,
                      ),
                    ),
                    onSubmitted: (val) {
                      final trimmed = val.trim();
                      if (trimmed.isEmpty) return;
                      _name.clear();
                      _save(<TallyCounter>[
                        ...list,
                        TallyCounter(
                          id: '${DateTime.now().microsecondsSinceEpoch}',
                          label: trimmed,
                          goal: _defaultGoal,
                        ),
                      ]);
                    },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: ListView.separated(
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (context, index) {
                final c = list[index];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            c.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BarType.caption.copyWith(
                              color: theme.colors.textPrimary,
                            ),
                          ),
                        ),
                        Pressable(
                          onTap: () => _save(<TallyCounter>[
                            for (final x in list)
                              x.id == c.id ? x.copyWith(count: x.count - 1) : x,
                          ]),
                          scale: Pressable.small,
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: BarGlyph(
                              BarIcons.minus,
                              size: 11,
                              color: theme.colors.textSecondary,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            '${c.count}/${c.goal}',
                            style: BarType.caption.copyWith(
                              color: accent,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        Pressable(
                          onTap: () => _save(<TallyCounter>[
                            for (final x in list)
                              x.id == c.id ? x.copyWith(count: x.count + 1) : x,
                          ]),
                          scale: Pressable.small,
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: BarGlyph(
                              BarIcons.plus,
                              size: 11,
                              color: accent,
                            ),
                          ),
                        ),
                        Pressable(
                          onTap: () => _save(<TallyCounter>[
                            for (final x in list)
                              x.id == c.id ? x.copyWith(count: 0) : x,
                          ]),
                          scale: Pressable.small,
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: BarGlyph(
                              BarIcons.arrowClockwise,
                              size: 10,
                              color: theme.colors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicatorFallback(
                        value: c.progress,
                        accent: accent,
                        track: theme.colors.textPrimary.withValues(alpha: 0.1),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class LinearProgressIndicatorFallback extends StatelessWidget {
  const LinearProgressIndicatorFallback({
    required this.value,
    required this.accent,
    required this.track,
    super.key,
  });

  final double value;
  final Color accent;
  final Color track;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 5,
      color: track,
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: value.clamp(0.0, 1.0),
        child: Container(color: accent),
      ),
    );
  }
}

/// macOS Batteries-style circular multi-device battery rings widget (`batteries`)
/// powered by `upowerProvider` & `powerStatusProvider`.
class DeviceBatteriesWidgetCard extends ConsumerWidget {
  const DeviceBatteriesWidgetCard({
    required this.services,
    required this.size,
    this.options = const <String, Object?>{},
    super.key,
  });

  final ShellServices services;
  final KitWidgetSize size;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final showWatts = options['showWatts'] != false;
    final upower = ref.watch(upowerProvider);
    final power = ref.watch(powerStatusProvider);
    final hostBattery = ref.watch(services.battery);

    final devices = upower.snapshot?.batteries ?? const [];
    final rows = <(String name, int pct, bool charging, double? watts)>[
      for (final d in devices)
        (
          d.displayName,
          (d.percentage ?? (hostBattery.capacity ?? 0).toDouble())
              .round()
              .clamp(0, 100),
          d.state == UPowerBatteryState.charging ||
              d.state == UPowerBatteryState.fullyCharged,
          d.energyRate,
        ),
      if (devices.isEmpty)
        (
          context.tr('This Device'),
          (hostBattery.capacity ?? 0).clamp(0, 100),
          hostBattery.charging,
          power.chargeProtocolWatts?.toDouble(),
        ),
    ];

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(BarIcons.batteryFull, size: 14, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.tr('Device Batteries'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.title.copyWith(color: theme.colors.textPrimary),
                ),
              ),
              if (showWatts && power.chargeProtocolWatts != null)
                Text(
                  '${power.chargeProtocolWatts!.toStringAsFixed(1)}W',
                  style: BarType.caption.copyWith(color: macGreen),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              children: <Widget>[
                for (final entry in rows.take(size == KitWidgetSize.small ? 2 : 6))
                  SizedBox(
                    width: size == KitWidgetSize.small ? 54 : 68,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        SizedBox.square(
                          dimension: size == KitWidgetSize.small ? 40 : 46,
                          child: CustomPaint(
                            painter: _BatteryRingPainter(
                              fraction: entry.$2 / 100.0,
                              color: entry.$3
                                  ? macGreen
                                  : (entry.$2 <= 20 ? macRed : accent),
                              track: theme.colors.textPrimary.withValues(
                                alpha: 0.12,
                              ),
                            ),
                            child: Center(
                              child: entry.$3
                                  ? BarGlyph(
                                      BarIcons.boltFill,
                                      size: 13,
                                      color: macGreen,
                                    )
                                  : Text(
                                      '${entry.$2}%',
                                      style: BarType.caption.copyWith(
                                        color: theme.colors.textPrimary,
                                        fontFeatures: const <FontFeature>[
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          entry.$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: BarType.caption.copyWith(
                            color: theme.colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BatteryRingPainter extends CustomPainter {
  const _BatteryRingPainter({
    required this.fraction,
    required this.color,
    required this.track,
  });

  final double fraction;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 3;
    final bgPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    final fgPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4;
    canvas.drawCircle(center, radius, bgPaint);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.pi * 2 * fraction.clamp(0.0, 1.0),
      false,
      fgPaint,
    );
  }

  @override
  bool shouldRepaint(_BatteryRingPainter old) =>
      old.fraction != fraction || old.color != color || old.track != track;
}
