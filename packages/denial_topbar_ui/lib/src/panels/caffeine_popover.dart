import 'dart:async';

import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_design/kit_style.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_services/caffeine.dart';
import '../l10n.dart';
import 'package:denial_design/mac_kit.dart';

/// Popover for Caffeine idle/sleep inhibition: toggle, duration presets
/// (15m / 30m / 1h / Indefinite), live countdown, and active system
/// inhibitors from [logindServiceProvider].
class CaffeinePopover extends ConsumerWidget {
  const CaffeinePopover({
    this.onBack,
    this.onClose,
    this.embedded = false,
    super.key,
  });

  final VoidCallback? onBack;
  final VoidCallback? onClose;
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final state = ref.watch(caffeineProvider);
    final controller = ref.read(caffeineProvider.notifier);

    final body = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            MacHeader(
              title: context.tr('Keep Awake'),
              onBack: onBack,
              trailing: MacSwitch(
                value: state.active,
                busy: state.busy,
                onChanged: (_) => unawaited(controller.toggle()),
              ),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                children: <Widget>[
                  for (final preset in CaffeineDuration.presets) ...<Widget>[
                    if (preset != CaffeineDuration.presets.first)
                      const SizedBox(width: 6),
                    Expanded(
                      child: _QuickChip(
                        label: context.tr(preset.label),
                        selected: state.selectedPreset == preset,
                        color: state.active ? macOrange : accent,
                        onTap: () => unawaited(
                          state.active
                              ? controller.setDuration(preset)
                              : controller.enable(preset: preset),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: <Widget>[
                  BarGlyph(
                    BarIcons.boltFill,
                    size: 13,
                    color: state.active ? macOrange : theme.colors.textTertiary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      state.active
                          ? (state.isTimed
                                ? context.tr(
                                    'Remaining: {}',
                                    state.formattedRemaining,
                                  )
                                : context.tr('Screen & sleep inhibited'))
                          : context.tr('Idle & sleep timers follow system policy'),
                      style: BarType.caption.copyWith(
                        fontSize: 11.5,
                        color: state.active
                            ? theme.colors.textPrimary
                            : theme.colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (state.error != null) ...<Widget>[
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  state.error!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: BarType.caption.copyWith(color: macRed),
                ),
              ),
            ],
            const MacDivider(),
            MacSection(
              context.tr('Active System Inhibitors'),
              trailing: Pressable(
                onTap: () => unawaited(controller.refreshInhibitors()),
                scale: Pressable.small,
                wash: true,
                shape: style.disc(22),
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: Center(
                    child: BarGlyph(
                      BarIcons.arrowClockwise,
                      size: 12,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
            if (!state.logindAvailable)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  context.tr('systemd-logind unavailable'),
                  style: BarType.caption.copyWith(
                    color: theme.colors.textTertiary,
                  ),
                ),
              )
            else if (state.systemInhibitors.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  context.tr('No active sleep inhibitors'),
                  style: BarType.caption.copyWith(
                    color: theme.colors.textTertiary,
                  ),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 190),
                child: ListView(
                  shrinkWrap: true,
                  children: <Widget>[
                    for (final inhibitor in state.systemInhibitors)
                      MacRow(
                        height: 36,
                        leading: MacDisc(
                          icon: inhibitor.mode == 'block'
                              ? BarIcons.lockFill
                              : BarIcons.clock,
                          on: inhibitor.who == CaffeineController.inhibitorWho,
                          colour: macOrange,
                          size: 24,
                        ),
                        title: inhibitor.who.isEmpty
                            ? context.tr('System')
                            : inhibitor.who,
                        detail:
                            '${inhibitor.why.isEmpty ? inhibitor.what.join(':') : inhibitor.why} · ${inhibitor.mode}',
                      ),
                  ],
                ),
              ),
          ],
        );
    if (embedded) {
      return Padding(padding: const EdgeInsets.only(bottom: 2), child: body);
    }
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
        child: body,
      ),
    );
  }
}

/// Embeddable quick display output & touchpad controls using
/// [outputConfigurationProvider], [rotationLockProvider], and
/// [inputDeviceCapabilitiesProvider].
class DisplayOutputsQuickSection extends ConsumerWidget {
  const DisplayOutputsQuickSection({this.compact = false, super.key});

  final bool compact;

  static const List<double> _scales = <double>[1.0, 1.25, 1.5, 2.0];
  static const List<(DenialOutputTransform, String)> _rotations =
      <(DenialOutputTransform, String)>[
        (DenialOutputTransform.normal, '0°'),
        (DenialOutputTransform.rotate90, '90°'),
        (DenialOutputTransform.rotate180, '180°'),
        (DenialOutputTransform.rotate270, '270°'),
      ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final outputState = ref.watch(outputConfigurationProvider);
    final outputController = ref.read(outputConfigurationProvider.notifier);
    final rotationLock = ref.watch(rotationLockProvider);
    final inputState = ref.watch(inputDeviceCapabilitiesProvider);
    final inputController = ref.read(inputDeviceCapabilitiesProvider.notifier);

    final outputs = outputState.draftOutputs
        .where((o) => o.connected && o.enabled)
        .toList(growable: false);
    final selected = outputState.selectedOutput;
    final pendingConfirm = outputState.configuration?.pendingConfirmation;
    final caps = outputState.configuration?.capabilities;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (outputs.isNotEmpty && selected != null) ...<Widget>[
          MacSection(
            context.tr('Display Output'),
            trailing: outputs.length > 1
                ? Text(
                    '${outputs.length}',
                    style: BarType.caption.copyWith(
                      color: theme.colors.textSecondary,
                    ),
                  )
                : null,
          ),
          if (outputs.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (final output in outputs) ...<Widget>[
                      _QuickChip(
                        label: output.name,
                        selected: output.name == selected.name,
                        color: accent,
                        onTap: () => outputController.select(output.name),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
            ),
          if (caps?.scale ?? true) ...<Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 4),
              child: Text(
                context.tr('Scale'),
                style: BarType.caption.copyWith(
                  fontSize: 11,
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                children: <Widget>[
                  for (final scale in _scales) ...<Widget>[
                    if (scale != _scales.first) const SizedBox(width: 6),
                    Expanded(
                      child: _QuickChip(
                        label: '${scale == scale.roundToDouble() ? scale.toInt() : scale}×',
                        selected: (selected.scale - scale).abs() < 0.03,
                        color: accent,
                        onTap: () => outputController.setScale(
                          selected.name,
                          canonicalizeOutputScale(scale),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (!compact &&
              (caps?.mode ?? true) &&
              selected.modes.length > 1) ...<Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
              child: Text(
                context.tr('Refresh Rate'),
                style: BarType.caption.copyWith(
                  fontSize: 11,
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (final mode in _modesForResolution(selected)) ...<Widget>[
                      _QuickChip(
                        label: '${mode.refreshHz.round()} Hz',
                        selected: mode == selected.currentMode,
                        color: accent,
                        onTap: () =>
                            outputController.setMode(selected.name, mode),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
            ),
          ],
          if (!compact && (caps?.transform ?? true)) ...<Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
              child: Text(
                context.tr('Orientation'),
                style: BarType.caption.copyWith(
                  fontSize: 11,
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                children: <Widget>[
                  for (final (transform, label) in _rotations) ...<Widget>[
                    if (transform != _rotations.first.$1)
                      const SizedBox(width: 6),
                    Expanded(
                      child: _QuickChip(
                        label: label,
                        selected: selected.transform == transform,
                        color: accent,
                        onTap: () => outputController.setTransform(
                          selected.name,
                          transform,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (outputState.dirty) ...<Widget>[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: _QuickChip(
                      label: context.tr('Discard'),
                      selected: false,
                      color: theme.colors.textSecondary,
                      onTap: outputController.discard,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _QuickChip(
                      label: outputState.applying
                          ? context.tr('Applying…')
                          : context.tr('Apply'),
                      selected: true,
                      color: accent,
                      onTap: outputState.applying
                          ? null
                          : () => unawaited(outputController.apply()),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (pendingConfirm != null) ...<Widget>[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: _QuickChip(
                      label: context.tr('Revert'),
                      selected: false,
                      color: macRed,
                      onTap: () => unawaited(outputController.rollbackChanges()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _QuickChip(
                      label: context.tr('Keep Changes'),
                      selected: true,
                      color: macGreen,
                      onTap: () => unawaited(outputController.keepChanges()),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
        if (rotationLock.supported) ...<Widget>[
          const SizedBox(height: 4),
          MacRow(
            title: context.tr('Rotation Lock'),
            trailing: MacSwitch(
              value: rotationLock.locked,
              busy: rotationLock.busy,
              onChanged: (_) =>
                  unawaited(ref.read(rotationLockProvider.notifier).toggle()),
            ),
          ),
        ],
        if (inputState.capabilities.hasTouchpad) ...<Widget>[
          const MacDivider(),
          MacSection(context.tr('Touchpad')),
          MacRow(
            height: 34,
            title: context.tr('Tap to Click'),
            trailing: MacSwitch(
              value: inputState.capabilities.tapToClickEnabled,
              busy: inputState.busy,
              onChanged: inputController.setTapToClick,
            ),
          ),
          MacRow(
            height: 34,
            title: context.tr('Natural Scrolling'),
            trailing: MacSwitch(
              value: inputState.capabilities.naturalScrollEnabled,
              busy: inputState.busy,
              onChanged: inputController.setNaturalScroll,
            ),
          ),
        ],
      ],
    );
  }

  static List<DenialOutputMode> _modesForResolution(DenialOutput output) {
    final current = output.currentMode;
    if (current == null) return output.modes.take(5).toList(growable: false);
    final sameRes = output.modes
        .where((m) => m.width == current.width && m.height == current.height)
        .toList(growable: false);
    return (sameRes.length > 1 ? sameRes : output.modes)
        .take(5)
        .toList(growable: false);
  }
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      shape: BorderRadius.circular(style.corner(8)),
      child: Container(
        height: 26,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(style.corner(8)),
          color: selected
              ? color
              : theme.colors.textPrimary.withValues(alpha: 0.08),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: BarType.caption.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: selected ? style.onAccent(theme) : theme.colors.textPrimary,
          ),
        ),
      ),
    );
  }
}
