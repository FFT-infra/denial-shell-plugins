import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n.dart';

/// Tracks optional timed Focus / Do Not Disturb countdowns so the Control
/// Centre Focus tile, detail subpage, and Menu Bar Focus popover stay in sync.
class FocusTimerController extends ChangeNotifier {
  DateTime? _endsAt;
  String? _presetId;
  Timer? _expireTimer;
  VoidCallback? _onExpire;

  DateTime? get endsAt => _endsAt;
  String? get presetId => _presetId;

  bool get active {
    final end = _endsAt;
    return end != null && end.isAfter(DateTime.now());
  }

  Duration remaining([DateTime? now]) {
    final end = _endsAt;
    if (end == null) return Duration.zero;
    final diff = end.difference(now ?? DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  String formattedRemaining([DateTime? now]) {
    final rem = remaining(now);
    final totalMin = rem.inMinutes;
    if (totalMin >= 60) {
      final h = totalMin ~/ 60;
      final m = totalMin % 60;
      return m == 0 ? '${h}h' : '${h}h ${m}m';
    }
    if (totalMin >= 1) return '${totalMin}m';
    final secs = rem.inSeconds.clamp(0, 59);
    return '0:${secs.toString().padLeft(2, '0')}';
  }

  /// Computes the duration from [now] until 22:00 today (or tomorrow if
  /// already at/past 22:00).
  static Duration durationUntilTonight(DateTime now) {
    var target = DateTime(now.year, now.month, now.day, 22, 0);
    if (!target.isAfter(now)) {
      target = target.add(const Duration(days: 1));
    }
    return target.difference(now);
  }

  void start({
    required String presetId,
    required Duration duration,
    required VoidCallback onExpire,
  }) {
    _expireTimer?.cancel();
    _presetId = presetId;
    _endsAt = DateTime.now().add(duration);
    _onExpire = onExpire;
    _expireTimer = Timer(duration, () {
      final cb = _onExpire;
      _endsAt = null;
      _presetId = null;
      _onExpire = null;
      _expireTimer = null;
      cb?.call();
      notifyListeners();
    });
    notifyListeners();
  }

  void cancel() {
    if (_endsAt == null && _presetId == null && _expireTimer == null) return;
    _expireTimer?.cancel();
    _expireTimer = null;
    _endsAt = null;
    _presetId = null;
    _onExpire = null;
    notifyListeners();
  }
}

final FocusTimerController focusTimer = FocusTimerController();

/// Native macOS Focus / Do Not Disturb detail page used both as the Control
/// Centre `focus` subpage and the Menu Bar Focus popover.
class FocusDetailPage extends ConsumerStatefulWidget {
  const FocusDetailPage({this.onBack, this.embedded = false, super.key});

  final VoidCallback? onBack;
  final bool embedded;

  @override
  ConsumerState<FocusDetailPage> createState() => _FocusDetailPageState();
}

class _FocusDetailPageState extends ConsumerState<FocusDetailPage> {
  Timer? _tick;

  void _syncTick() {
    final running = focusTimer.active;
    if (running && _tick == null) {
      _tick = Timer.periodic(const Duration(seconds: 15), (_) {
        if (mounted) setState(() {});
      });
    } else if (!running && _tick != null) {
      _tick?.cancel();
      _tick = null;
    }
  }

  void _onTimerChanged() {
    _syncTick();
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _syncTick();
    focusTimer.addListener(_onTimerChanged);
  }

  @override
  void dispose() {
    _tick?.cancel();
    focusTimer.removeListener(_onTimerChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );
    if (!dnd && focusTimer.active) {
      scheduleMicrotask(focusTimer.cancel);
    }
    final notifier = ref.read(desktopNotificationsProvider.notifier);

    void setDnd(bool value) {
      if (!value) focusTimer.cancel();
      notifier.setDoNotDisturb(value);
    }

    void activatePreset(String presetId, Duration duration) {
      if (dnd && focusTimer.active && focusTimer.presetId == presetId) {
        setDnd(false);
        return;
      }
      notifier.setDoNotDisturb(true);
      focusTimer.start(
        presetId: presetId,
        duration: duration,
        onExpire: () => notifier.setDoNotDisturb(false),
      );
    }

    final statusDetail = !dnd
        ? context.tr('Off')
        : (focusTimer.active
              ? context.tr('{} remaining', focusTimer.formattedRemaining())
              : context.tr('On'));

    Widget presetRow(String id, String label, Duration duration) {
      final selected = dnd && focusTimer.active && focusTimer.presetId == id;
      return MacRow(
        onTap: () => activatePreset(id, duration),
        leading: BarGlyph(
          BarIcons.clock,
          size: 14,
          color: selected
              ? style.plate(theme, macPurple)
              : theme.colors.textSecondary,
        ),
        title: label,
        trailing: selected
            ? BarGlyph(
                BarIcons.checkmark,
                size: 13,
                color: style.plate(theme, macPurple),
              )
            : null,
      );
    }

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        MacHeader(
          title: context.tr('Focus'),
          onBack: widget.onBack,
          trailing: MacSwitch(
            value: dnd,
            onChanged: setDnd,
          ),
        ),
        const MacDivider(),
        MacRow(
          onTap: () => setDnd(!dnd),
          leading: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: dnd
                  ? style.plate(theme, macPurple)
                  : theme.colors.textPrimary.withValues(alpha: 0.10),
              borderRadius: style.disc(28),
            ),
            child: BarGlyph(
              BarIcons.moonFill,
              size: 14,
              color: dnd ? style.onPlate(theme) : theme.colors.textPrimary,
            ),
          ),
          title: context.tr('Do Not Disturb'),
          detail: statusDetail,
          trailing: dnd
              ? BarGlyph(
                  BarIcons.checkmark,
                  size: 13,
                  color: theme.colors.textPrimary,
                )
              : null,
        ),
        const MacDivider(),
        MacSection(context.tr('Turn off automatically')),
        presetRow(
          '30m',
          context.tr('30 Minutes'),
          const Duration(minutes: 30),
        ),
        presetRow(
          '1h',
          context.tr('1 Hour'),
          const Duration(hours: 1),
        ),
        presetRow(
          'tonight',
          context.tr('Until Tonight'),
          FocusTimerController.durationUntilTonight(DateTime.now()),
        ),
      ],
    );

    if (widget.embedded) return content;
    return Padding(padding: const EdgeInsets.all(8), child: content);
  }
}
