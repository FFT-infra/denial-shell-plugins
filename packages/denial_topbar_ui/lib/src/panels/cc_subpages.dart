import 'dart:async';

import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/mac_kit.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../island/island_timer.dart';
import '../l10n.dart';

/// Rebuilds once a second while the timer runs, and whenever it changes.
class TimerWatch extends StatefulWidget {
  const TimerWatch({required this.builder, super.key});

  final Widget Function(BuildContext context, DateTime now) builder;

  @override
  State<TimerWatch> createState() => _TimerWatchState();
}

class _TimerWatchState extends State<TimerWatch> {
  Timer? _tick;

  void _syncTick() {
    final running = islandTimer.active && !islandTimer.paused;
    if (running && _tick == null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!running && _tick != null) {
      _tick?.cancel();
      _tick = null;
    }
  }

  void _changed() {
    _syncTick();
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _syncTick();
    islandTimer.addListener(_changed);
  }

  @override
  void dispose() {
    _tick?.cancel();
    islandTimer.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, DateTime.now());
}

class TimerPopoverPage extends StatelessWidget {
  const TimerPopoverPage({this.onBack, this.embedded = false, super.key});

  final VoidCallback? onBack;
  final bool embedded;

  static const List<int> _minutes = <int>[1, 3, 5, 10, 15, 20, 25, 30, 45, 60];

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final ink = theme.colors.textPrimary;
    final style = KitStyle.of(context);
    Widget chip(String label, VoidCallback onTap, {Color? fill, Color? text}) =>
        Pressable(
          onTap: onTap,
          scale: Pressable.large,
          wash: true,
          shape: BorderRadius.circular(style.pill(34)),
          child: Container(
            constraints: const BoxConstraints(minWidth: 50),
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fill ?? ink.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(style.pill(34)),
              border: style.controlLine(theme),
            ),
            child: Text(
              label,
              maxLines: 1,
              style: BarType.caption.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: text ?? ink,
              ),
            ),
          ),
        );
    final watch = TimerWatch(
      builder: (context, now) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            MacHeader(title: context.tr('Timer'), onBack: onBack),
            const MacDivider(),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: Text(
                  islandTimer.active
                      ? clockSpan(islandTimer.remaining(now))
                      : '0:00',
                  style: BarType.display.copyWith(
                    fontSize: 40,
                    color: islandTimer.active && !islandTimer.paused
                        ? KitStyle.of(context).plate(theme, macOrange)
                        : theme.colors.textSecondary,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
            ),
            if (islandTimer.active)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  children: <Widget>[
                    chip(
                      '+1',
                      () => islandTimer.add(const Duration(minutes: 1), now),
                    ),
                    chip(
                      context.tr(islandTimer.paused ? 'Resume' : 'Pause'),
                      () => islandTimer.toggle(now),
                      fill: style.plate(theme, macOrange),
                      text: style.onPlate(theme),
                    ),
                    chip(context.tr('Cancel'), islandTimer.cancel),
                  ],
                ),
              ),
            MacSection(context.tr('Start a Timer')),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final minutes in _minutes)
                    chip(
                      context.tr('{}m', minutes),
                      () => islandTimer.start(Duration(minutes: minutes), now),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    if (embedded) return watch;
    return Padding(padding: const EdgeInsets.all(8), child: watch);
  }
}

class InputTouchpadPopoverPage extends ConsumerWidget {
  const InputTouchpadPopoverPage({
    this.onBack,
    this.embedded = false,
    super.key,
  });

  final VoidCallback? onBack;
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final state = ref.watch(inputDeviceCapabilitiesProvider);
    final controller = ref.read(inputDeviceCapabilitiesProvider.notifier);
    final caps = state.capabilities;

    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        MacHeader(title: context.tr('Touchpad'), onBack: onBack),
          const MacDivider(),
          if (!caps.hasTouchpad)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                context.tr('No touchpad detected'),
                style: BarType.caption.copyWith(
                  color: theme.colors.textSecondary,
                ),
              ),
            )
          else ...<Widget>[
            MacRow(
              title: context.tr('Tap to Click'),
              trailing: ExcludeFocus(
                child: MacSwitch(
                  value: caps.tapToClickEnabled,
                  busy: state.busy,
                  onChanged: controller.setTapToClick,
                ),
              ),
              onTap: state.busy
                  ? null
                  : () => controller.setTapToClick(!caps.tapToClickEnabled),
            ),
            MacRow(
              title: context.tr('Natural Scrolling'),
              trailing: ExcludeFocus(
                child: MacSwitch(
                  value: caps.naturalScrollEnabled,
                  busy: state.busy,
                  onChanged: controller.setNaturalScroll,
                ),
              ),
              onTap: state.busy
                  ? null
                  : () =>
                        controller.setNaturalScroll(!caps.naturalScrollEnabled),
            ),
          ],
      ],
    );
    if (embedded) return column;
    return Padding(padding: const EdgeInsets.all(8), child: column);
  }
}
