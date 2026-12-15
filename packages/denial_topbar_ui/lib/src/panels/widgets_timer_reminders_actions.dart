import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/system_services.dart'
    show systemActionsServiceProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:denial_services/night_light.dart';
import 'package:denial_services/screen_tools.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../island/island_timer.dart';
import '../l10n.dart';
import '../surface/desktop_visibility_gate.dart' show DesktopVisibilityScope;
import 'widgets_shared_primitives.dart';

// ── Timer Widget (S / M — synced with Dynamic Island islandTimer) ──

class TimerWidget extends StatefulWidget {
  const TimerWidget({
    required this.size,
    this.options = const <String, Object?>{},
  });

  final KitWidgetSize size;
  final Map<String, Object?> options;

  @override
  State<TimerWidget> createState() => _TimerWidgetState();
}

class _TimerWidgetState extends State<TimerWidget> {
  Timer? _tick;
  bool _occluded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextOcc = DesktopVisibilityScope.maybeOf(context)?.occluded ?? false;
    if (nextOcc != _occluded) {
      final was = _occluded;
      _occluded = nextOcc;
      if (was && !_occluded && mounted) setState(() {});
    }
  }

  int get _defaultMinutes {
    final raw = widget.options['defaultMinutes'];
    return raw is num && raw.isFinite ? raw.round().clamp(1, 180) : 5;
  }

  List<int> get _presets {
    final raw = widget.options['presets'];
    final parsed = <int>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is num && item.isFinite && item > 0) {
          parsed.add(item.round().clamp(1, 180));
        }
      }
    } else if (raw is String && raw.trim().isNotEmpty) {
      for (final part in raw.split(',')) {
        final v = int.tryParse(part.trim());
        if (v != null && v > 0) parsed.add(v.clamp(1, 180));
      }
    }
    if (parsed.isEmpty) return const <int>[1, 5, 10, 15];
    return parsed.take(4).toList(growable: false);
  }

  void _syncTimer() {
    final running = islandTimer.active && !islandTimer.paused;
    if (running && _tick == null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted && !_occluded) setState(() {});
      });
    } else if (!running && _tick != null) {
      _tick?.cancel();
      _tick = null;
    }
  }

  void _changed() {
    _syncTimer();
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _syncTimer();
    islandTimer.addListener(_changed);
  }

  @override
  void dispose() {
    _tick?.cancel();
    islandTimer.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final now = DateTime.now();
    final active = islandTimer.active;
    final paused = islandTimer.paused;
    final rem = islandTimer.remaining(now);
    final total = islandTimer.total.inSeconds;
    final progress = active && total > 0
        ? (rem.inSeconds / total).clamp(0.0, 1.0)
        : 0.0;
    final defMins = _defaultMinutes;
    final presets = _presets;

    if (widget.size == KitWidgetSize.small) {
      return Pressable(
        onTap: () => active
            ? islandTimer.toggle(now)
            : islandTimer.start(Duration(minutes: defMins), now),
        scale: Pressable.large,
        wash: true,
        child: WidgetGauge(
          level: progress,
          colour: macOrange,
          icon: active && !paused ? BarIcons.pauseFill : BarIcons.timer,
          value: active ? clockSpan(rem) : '$defMins:00',
          caption: active
              ? context.tr(paused ? 'Paused' : 'Running')
              : context.tr('Tap for {}m', defMins),
        ),
      );
    }

    Widget pill(String label, VoidCallback onTap, {bool primary = false}) =>
        Pressable(
          onTap: onTap,
          scale: Pressable.small,
          wash: true,
          shape: BorderRadius.circular(style.pill(28)),
          child: Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(style.pill(28)),
              color: primary
                  ? style.plate(theme, macOrange)
                  : theme.colors.textPrimary.withValues(alpha: 0.09),
            ),
            child: Text(
              label,
              style: BarType.caption.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: primary
                    ? style.onPlate(theme)
                    : theme.colors.textPrimary,
              ),
            ),
          ),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(BarIcons.timer, size: 15, color: macOrange),
              const SizedBox(width: 6),
              Text(
                context.tr('Timer'),
                style: BarType.section.copyWith(
                  color: theme.colors.textSecondary,
                ),
              ),
              const Spacer(),
              if (active)
                pill(
                  context.tr(paused ? 'Resume' : 'Pause'),
                  () => islandTimer.toggle(now),
                  primary: true,
                ),
              if (active) ...<Widget>[
                const SizedBox(width: 6),
                pill(context.tr('Cancel'), islandTimer.cancel),
              ],
            ],
          ),
          const Spacer(),
          Text(
            active ? clockSpan(rem) : '0:00',
            style: BarType.display.copyWith(
              fontSize: 34,
              height: 1.05,
              fontWeight: FontWeight.w400,
              color: active ? macOrange : theme.colors.textPrimary,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              for (var i = 0; i < presets.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: pill(
                    context.tr('{}m', presets[i]),
                    () => islandTimer.start(Duration(minutes: presets[i]), now),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}


// ── Reminders / Todo Widget (M / L — persisted in kitStore) ──

class _TodoItem {
  const _TodoItem({required this.text, this.done = false});

  final String text;
  final bool done;

  Map<String, Object?> toJson() => <String, Object?>{'t': text, 'd': done};
}

class RemindersWidget extends StatefulWidget {
  const RemindersWidget({required this.size});

  final KitWidgetSize size;

  @override
  State<RemindersWidget> createState() => _RemindersWidgetState();
}

class _RemindersWidgetState extends State<RemindersWidget> {
  List<_TodoItem> _items = const <_TodoItem>[];
  bool _adding = false;
  int? _editingIndex;
  final TextEditingController _input = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _load() {
    final raw = kitStore.read()['widgetReminders'];
    if (raw is List) {
      _items = <_TodoItem>[
        for (final entry in raw)
          if (entry is Map && entry['t'] is String)
            _TodoItem(text: entry['t'] as String, done: entry['d'] == true),
      ];
    }
  }

  void _save(List<_TodoItem> next) {
    setState(() => _items = next);
    kitStore.put('widgetReminders', <Map<String, Object?>>[
      for (final item in next) item.toJson(),
    ]);
  }

  void _commitInput() {
    final text = _input.text.trim();
    final editIdx = _editingIndex;
    _input.clear();
    setState(() {
      _adding = false;
      _editingIndex = null;
    });
    if (text.isEmpty) return;
    if (editIdx != null && editIdx >= 0 && editIdx < _items.length) {
      final copy = List<_TodoItem>.of(_items);
      copy[editIdx] = _TodoItem(text: text, done: copy[editIdx].done);
      _save(copy);
    } else {
      _save(<_TodoItem>[_TodoItem(text: text), ..._items]);
    }
  }

  void _startEdit(int index) {
    _input.text = _items[index].text;
    setState(() {
      _editingIndex = index;
      _adding = true;
    });
  }

  void _deleteAt(int index) {
    final copy = List<_TodoItem>.of(_items)..removeAt(index);
    if (_editingIndex == index) {
      _editingIndex = null;
      _adding = false;
      _input.clear();
    }
    _save(copy);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final pendingCount = _items.where((e) => !e.done).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              BarGlyph(BarIcons.checkmark, size: 14, color: accent),
              const SizedBox(width: 6),
              Text(
                context.tr('Reminders'),
                style: BarType.title.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: theme.colors.textPrimary,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$pendingCount',
                style: BarType.caption.copyWith(
                  fontSize: 12,
                  color: theme.colors.textSecondary,
                ),
              ),
              const Spacer(),
              if (_items.any((e) => e.done))
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Pressable(
                    onTap: () => _save(
                      <_TodoItem>[
                        for (final item in _items)
                          if (!item.done) item,
                      ],
                    ),
                    scale: Pressable.small,
                    wash: true,
                    child: Text(
                      context.tr('Clear'),
                      style: BarType.caption.copyWith(
                        fontSize: 11,
                        color: theme.colors.textSecondary,
                      ),
                    ),
                  ),
                ),
              Pressable(
                onTap: () {
                  setState(() {
                    _adding = !_adding;
                    _editingIndex = null;
                    if (!_adding) _input.clear();
                  });
                },
                scale: Pressable.small,
                wash: true,
                shape: style.disc(22),
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    borderRadius: style.disc(22),
                    color: accent.withValues(alpha: 0.18),
                  ),
                  child: BarGlyph(
                    _adding ? BarIcons.xmark : BarIcons.plus,
                    size: 11,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          if (_adding)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: KitTextField(
                controller: _input,
                autofocus: true,
                height: 30,
                hintText: context.tr('New reminder…'),
                onSubmitted: (_) => _commitInput(),
              ),
            ),
          const SizedBox(height: 8),
          Expanded(
            child: _items.isEmpty
                ? Center(
                    child: Text(
                      context.tr('No reminders'),
                      style: BarType.caption.copyWith(
                        color: theme.colors.textTertiary,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: _items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final item = _items[index];
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          final copy = List<_TodoItem>.of(_items);
                          copy[index] = _TodoItem(
                            text: item.text,
                            done: !item.done,
                          );
                          _save(copy);
                        },
                        child: Row(
                          children: <Widget>[
                            Container(
                              width: 16,
                              height: 16,
                              decoration: BoxDecoration(
                                borderRadius: style.disc(16),
                                color: item.done ? accent : null,
                                border: Border.all(
                                  color: item.done
                                      ? accent
                                      : theme.colors.textSecondary,
                                  width: 1.5,
                                ),
                              ),
                              child: item.done
                                  ? BarGlyph(
                                      BarIcons.checkmark,
                                      size: 10,
                                      color: style.onAccent(theme),
                                    )
                                  : null,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: GestureDetector(
                                onDoubleTap: () => _startEdit(index),
                                child: Text(
                                  item.text,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: BarType.caption.copyWith(
                                    fontSize: 12.5,
                                    decoration: item.done
                                        ? TextDecoration.lineThrough
                                        : null,
                                    color: item.done
                                        ? theme.colors.textTertiary
                                        : theme.colors.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                            Pressable(
                              onTap: () => _startEdit(index),
                              scale: Pressable.small,
                              wash: true,
                              shape: BorderRadius.circular(6),
                              child: Padding(
                                padding: const EdgeInsets.all(3),
                                child: BarGlyph(
                                  BarIcons.gear,
                                  size: 11,
                                  color: theme.colors.textTertiary,
                                ),
                              ),
                            ),
                            Pressable(
                              onTap: () => _deleteAt(index),
                              scale: Pressable.small,
                              wash: true,
                              shape: BorderRadius.circular(6),
                              child: Padding(
                                padding: const EdgeInsets.all(3),
                                child: BarGlyph(
                                  BarIcons.xmark,
                                  size: 10,
                                  color: theme.colors.textTertiary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}


// ── Quick Actions Widget (S / M) ──

class QuickActionsWidget extends ConsumerWidget {
  const QuickActionsWidget({required this.size, this.onClosePanel});

  final KitWidgetSize size;
  final VoidCallback? onClosePanel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = ref.watch(shellSettingsProvider.select(kitSystemIsDark));

    Widget btn(
      IconData icon,
      String label,
      bool on,
      Color colour,
      VoidCallback onTap,
    ) => Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      shape: BorderRadius.circular(style.corner(12)),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(style.corner(12)),
          color: on
              ? style.plate(theme, colour)
              : theme.colors.textPrimary.withValues(alpha: 0.08),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            BarGlyph(
              icon,
              size: size == KitWidgetSize.small ? 18 : 16,
              color: on ? style.onPlate(theme) : theme.colors.textPrimary,
            ),
            if (size != KitWidgetSize.small) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BarType.caption.copyWith(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: on ? style.onPlate(theme) : theme.colors.textPrimary,
                ),
              ),
            ],
          ],
        ),
      ),
    );

    return ValueListenableBuilder<bool>(
      valueListenable: NightLight.enabled,
      builder: (context, night, _) {
        final actions = <Widget>[
          btn(
            BarIcons.circleHalf,
            context.tr('Dark Mode'),
            dark,
            const Color(0xff636366),
            () => setKitSystemDarkMode(ref, !dark),
          ),
          btn(
            night ? BarIcons.sunMaxFill : BarIcons.sunMax,
            context.tr('Night Light'),
            night,
            macOrange,
            NightLight.toggle,
          ),
          btn(
            BarIcons.camera,
            context.tr('Screenshot'),
            false,
            macBlue,
            () {
              onClosePanel?.call();
              ScreenTools.watchCompositorScreenshot();
              ref.read(systemActionsServiceProvider).takeScreenshot();
            },
          ),
          btn(
            BarIcons.gear,
            context.tr('Settings'),
            false,
            macBlue,
            () {
              onClosePanel?.call();
              showKitSettings(ref: ref, page: 'desktop');
            },
          ),
        ];

        Widget buildRow(List<Widget> rowItems, double gap) => Row(
          children: <Widget>[
            for (var i = 0; i < rowItems.length; i++) ...<Widget>[
              if (i > 0) SizedBox(width: gap),
              Expanded(child: rowItems[i]),
            ],
          ],
        );

        final slots = actions.take(8).toList(growable: false);
        return Padding(
          padding: const EdgeInsets.all(10),
          child: size == KitWidgetSize.small
              ? Column(
                  children: <Widget>[
                    Expanded(child: buildRow(slots.sublist(0, 2), 6)),
                    const SizedBox(height: 6),
                    Expanded(child: buildRow(slots.sublist(2, 4), 6)),
                  ],
                )
              : slots.length <= 4
              ? buildRow(slots, 8)
              : Column(
                  children: <Widget>[
                    Expanded(
                      child: buildRow(
                        slots.sublist(0, (slots.length + 1) ~/ 2),
                        8,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: buildRow(
                        slots.sublist((slots.length + 1) ~/ 2),
                        8,
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

