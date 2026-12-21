import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/settings.dart' show rotationLockProvider;
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/caffeine.dart' show caffeineProvider;
import 'package:denial_services/night_light.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_status_cell.dart' show barMicUsersProvider;

/// Broadcasts whether the center zone hosting a [BarIndicatorsPill] is hovered.
class BarIndicatorsHoverScope extends InheritedNotifier<ValueNotifier<bool>> {
  const BarIndicatorsHoverScope({
    required ValueNotifier<bool> hovered,
    required super.child,
    super.key,
  }) : super(notifier: hovered);

  static bool hoveredOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<BarIndicatorsHoverScope>()
          ?.notifier
          ?.value ??
      false;
}

/// Locks [anchor] (for example, the bar clock) to the exact mathematical
/// center of the bar while hosting trailing [companions] (such as
/// [BarIndicatorsPill]) beside it without shifting [anchor] on expand.
class BarCenterAnchorRow extends StatefulWidget {
  const BarCenterAnchorRow({
    required this.horizontal,
    required this.anchor,
    required this.companions,
    required this.gap,
    super.key,
  });

  final bool horizontal;
  final Widget anchor;
  final List<Widget> companions;
  final double gap;

  @override
  State<BarCenterAnchorRow> createState() => _BarCenterAnchorRowState();
}

class _BarCenterAnchorRowState extends State<BarCenterAnchorRow> {
  final ValueNotifier<bool> _hovered = ValueNotifier<bool>(false);
  double _companionExtent = 0;

  @override
  void dispose() {
    _hovered.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final companionCluster = _MeasuredCompanion(
      horizontal: widget.horizontal,
      onMeasured: (extent) {
        if ((extent - _companionExtent).abs() > 0.5 && mounted) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _companionExtent = extent);
          });
        }
      },
      child: Flex(
        direction: widget.horizontal ? Axis.horizontal : Axis.vertical,
        mainAxisSize: MainAxisSize.min,
        children: widget.companions,
      ),
    );

    // Symmetrical phantom counterweight on the opposite side of [anchor] keeps
    // [anchor] mathematically dead-center regardless of companion expansion.
    final counterweight = widget.horizontal
        ? SizedBox(width: _companionExtent)
        : SizedBox(height: _companionExtent);

    return MouseRegion(
      onEnter: (_) => _hovered.value = true,
      onExit: (_) => _hovered.value = false,
      child: BarIndicatorsHoverScope(
        hovered: _hovered,
        child: Flex(
          direction: widget.horizontal ? Axis.horizontal : Axis.vertical,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            counterweight,
            widget.anchor,
            companionCluster,
          ],
        ),
      ),
    );
  }
}

class _MeasuredCompanion extends StatefulWidget {
  const _MeasuredCompanion({
    required this.horizontal,
    required this.onMeasured,
    required this.child,
  });

  final bool horizontal;
  final ValueChanged<double> onMeasured;
  final Widget child;

  @override
  State<_MeasuredCompanion> createState() => _MeasuredCompanionState();
}

class _MeasuredCompanionState extends State<_MeasuredCompanion> {
  final GlobalKey _key = GlobalKey();

  void _report() {
    final ro = _key.currentContext?.findRenderObject();
    if (ro is RenderBox && ro.hasSize) {
      widget.onMeasured(widget.horizontal ? ro.size.width : ro.size.height);
    }
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _report());
    return KeyedSubtree(key: _key, child: widget.child);
  }
}

/// Compact data-driven 6-indicator status strip (Recording, Do Not Disturb,
/// Caffeine, Night Light, Microphone Privacy, Rotation Lock).
///
/// Active indicators remain visible at rest; hovering the center anchor zone
/// smoothly reveals all 6 quick-toggle icons.
class BarIndicatorsPill extends ConsumerWidget {
  const BarIndicatorsPill({
    required this.ink,
    this.horizontal = true,
    super.key,
  });

  final Color ink;
  final bool horizontal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hovered = BarIndicatorsHoverScope.hoveredOf(context);
    final recording = ref.watch(
      screenRecordingProvider.select((s) => s.recording),
    );
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );
    final caffeine = ref.watch(caffeineProvider.select((s) => s.active));
    final micUsers = ref.watch(barMicUsersProvider);
    final micActive = micUsers.isNotEmpty;
    final rotLocked = ref.watch(
      rotationLockProvider.select((s) => s.locked),
    );
    final style = KitStyle.of(context);
    final accent = style.accent(context.shellTheme);

    return ValueListenableBuilder<bool>(
      valueListenable: NightLight.enabled,
      builder: (context, nightLight, _) {
        final items = <({
          String id,
          IconData icon,
          String label,
          bool active,
          Color activeColor,
          VoidCallback? onTap,
        })>[
          (
            id: 'rec',
            icon: Icons.fiber_manual_record_rounded,
            label: kitTr(context, 'Screen Recording'),
            active: recording,
            activeColor: const Color(0xffff453a),
            onTap: () => ref.read(screenRecordingProvider.notifier).toggle(),
          ),
          (
            id: 'dnd',
            icon: KitIcons.moonFill,
            label: kitTr(context, 'Do Not Disturb'),
            active: dnd,
            activeColor: const Color(0xffbf5af2),
            onTap: () => ref
                .read(desktopNotificationsProvider.notifier)
                .toggleDoNotDisturb(),
          ),
          (
            id: 'caffeine',
            icon: KitIcons.flameFill,
            label: kitTr(context, 'Caffeine'),
            active: caffeine,
            activeColor: const Color(0xffff9f0a),
            onTap: () => unawaited(ref.read(caffeineProvider.notifier).toggle()),
          ),
          (
            id: 'night',
            icon: KitIcons.sunMaxFill,
            label: kitTr(context, 'Night Light'),
            active: nightLight,
            activeColor: const Color(0xffffd60a),
            onTap: () => unawaited(NightLight.toggle()),
          ),
          (
            id: 'mic',
            icon: Icons.mic_rounded,
            label: kitTr(context, 'Microphone'),
            active: micActive,
            activeColor: const Color(0xffff9f0a),
            onTap: null,
          ),
          (
            id: 'rot',
            icon: Icons.screen_lock_rotation_rounded,
            label: kitTr(context, 'Rotation Lock'),
            active: rotLocked,
            activeColor: accent,
            onTap: () =>
                unawaited(ref.read(rotationLockProvider.notifier).toggle()),
          ),
        ];

        final visible = hovered
            ? items
            : <({
                String id,
                IconData icon,
                String label,
                bool active,
                Color activeColor,
                VoidCallback? onTap,
              })>[
                for (final item in items)
                  if (item.active) item,
              ];

        return AnimatedSize(
          duration: KitMotion.duration(
            context,
            const Duration(milliseconds: 160),
          ),
          curve: Curves.easeOutCubic,
          alignment: horizontal ? Alignment.centerLeft : Alignment.topCenter,
          child: visible.isEmpty
              ? const SizedBox.shrink()
              : Flex(
                  direction: horizontal ? Axis.horizontal : Axis.vertical,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (final item in visible)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Pressable(
                          onTap: item.onTap,
                          scale: Pressable.small,
                          wash: item.onTap != null,
                          semanticLabel: item.label,
                          semanticSelected: item.active,
                          shape: BorderRadius.circular(style.corner(6)),
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: Center(
                              child: Icon(
                                item.icon,
                                size: 12.5,
                                color: item.active
                                    ? item.activeColor
                                    : ink.withValues(alpha: 0.45),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
        );
      },
    );
  }
}
