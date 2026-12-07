import 'dart:async';
import 'dart:io' show Platform;

import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'surface/shell_cc_tile_atom.dart' show pushShellSubpageFromTile;

void _dispatchAction(ShellActionEnvelope env) =>
    unawaited(shellActions.dispatch(env));

void _openSettingsAction([String? page, String? tab, String? focusId]) {
  _dispatchAction(const ShellActionEnvelope(id: 'surface.close'));
  _dispatchAction(
    ShellActionEnvelope(
      id: 'dialog.open',
      params: <String, Object?>{
        'kind': 'settings',
        if (page != null && page.isNotEmpty) 'page': page,
        if (tab != null && tab.isNotEmpty) 'tab': tab,
        if (focusId != null && focusId.isNotEmpty) 'focusId': focusId,
      },
    ),
  );
}

void _customizePanelAction(BuildContext context) {
  final cb = KitModPanelScope.of(context);
  final sid = cb.surfaceId ?? '';
  String? clonedId;
  if (sid.isNotEmpty) {
    final activeManifest = shellManifestRegistry.resolveActive(kitPreset.value);
    final slot = activeManifest?.surfaceById(sid)?.slot;
    if (slot != null && activeManifest != null) {
      clonedId = shellManifestRegistry
          .cloneSurfaceToUser(activeManifest.id, slot)
          ?.id;
    }
  }
  _openSettingsAction('shell.extensions', 'studio', clonedId);
}

VoidCallback? _detailOpener(BuildContext context, String subpageId) {
  final sid = KitModPanelScope.of(context).surfaceId ?? '';
  if (sid.isEmpty) return null;
  return () => pushShellSubpageFromTile(context, subpageId);
}

/// Compact skin-aware icon button used in declarative panel header/footer bars.
class ShellAtomIconButton extends StatelessWidget {
  const ShellAtomIconButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.active = false,
    super.key,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final rad = style.corner(style.square ? 4 : 15);
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      shape: BorderRadius.circular(rad),
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: active
              ? accent.withValues(alpha: 0.22)
              : theme.colors.textPrimary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(rad),
          border: active
              ? Border.all(color: accent, width: 1.0)
              : style.borderWidth > 0
              ? Border.all(
                  color: theme.colors.textPrimary.withValues(alpha: 0.10),
                  width: 0.75,
                )
              : null,
        ),
        alignment: Alignment.center,
        child: Icon(
          icon,
          size: 14.5,
          color: active ? accent : theme.colors.textPrimary,
          semanticLabel: tooltip,
        ),
      ),
    );
  }
}

class ShellSystemHeaderAtom extends ConsumerWidget {
  const ShellSystemHeaderAtom({
    required this.services,
    required this.options,
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final battery = ref.watch(services.battery);
    final user = Platform.environment['USER'] ?? 'user';
    final pct = battery.capacity;
    final showBattery = options['showBattery'] == true || pct != null;

    return Row(
      children: <Widget>[
        if (showBattery && pct != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: theme.colors.textPrimary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(
                KitStyle.of(context).corner(14),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  battery.charging ? KitIcons.boltFill : KitIcons.batteryFull,
                  size: 13,
                  color: battery.charging
                      ? const Color(0xff30d158)
                      : theme.colors.textPrimary,
                ),
                const SizedBox(width: 4),
                Text(
                  '$pct%',
                  style: KitTypography.caption.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ],
            ),
          )
        else
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                KitIcons.person,
                size: 15,
                color: theme.colors.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                user,
                style: KitTypography.title.copyWith(
                  fontSize: 13,
                  color: theme.colors.textPrimary,
                ),
              ),
            ],
          ),
        const Spacer(),
        if ((KitModPanelScope.of(context).surfaceId ?? '').isNotEmpty) ...<Widget>[
          () {
            final cb = KitModPanelScope.of(context);
            final sid = cb.surfaceId ?? '';
            final out = cb.output?.name ?? '';
            final editing = shellSurfaceRuntime.isEditing(out, sid);
            return ShellAtomIconButton(
              icon: editing ? Icons.check_rounded : Icons.edit_outlined,
              tooltip: kitTr(context, editing ? 'Done' : 'Edit Controls'),
              active: editing,
              onTap: () => _dispatchAction(
                ShellActionEnvelope(
                  id: 'surface.set_editing',
                  params: <String, Object?>{'editing': !editing},
                  target: ShellActionTarget(
                    surfaceId: sid,
                    outputName: out.isEmpty ? null : out,
                  ),
                ),
              ),
            );
          }(),
          const SizedBox(width: 6),
        ],
        ShellAtomIconButton(
          icon: KitIcons.paintbrushFill,
          tooltip: kitTr(context, 'Customize Panel'),
          onTap: () => _customizePanelAction(context),
        ),
        const SizedBox(width: 6),
        ShellAtomIconButton(
          icon: KitIcons.gear,
          tooltip: kitTr(context, 'Settings'),
          onTap: _openSettingsAction,
        ),
        const SizedBox(width: 6),
        ShellAtomIconButton(
          icon: KitIcons.lockFill,
          tooltip: kitTr(context, 'Lock'),
          onTap: () {
            _dispatchAction(const ShellActionEnvelope(id: 'surface.close'));
            _dispatchAction(const ShellActionEnvelope(id: 'power.lock'));
          },
        ),
        const SizedBox(width: 6),
        ShellAtomIconButton(
          icon: KitIcons.power,
          tooltip: kitTr(context, 'Power'),
          onTap: () {
            _dispatchAction(const ShellActionEnvelope(id: 'surface.close'));
            _dispatchAction(
              const ShellActionEnvelope(
                id: 'power.confirm_action',
                params: <String, Object?>{'action': 'poweroff'},
              ),
            );
          },
        ),
      ],
    );
  }
}

class ShellPowerBarAtom extends ConsumerWidget {
  const ShellPowerBarAtom({required this.services, super.key});

  final ShellServices services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final battery = ref.watch(services.battery);
    final pct = battery.capacity;
    return Row(
      children: <Widget>[
        if (pct != null) ...<Widget>[
          Icon(
            battery.charging ? KitIcons.boltFill : KitIcons.batteryFull,
            size: 13.5,
            color: battery.charging
                ? const Color(0xff30d158)
                : theme.colors.textSecondary,
          ),
          const SizedBox(width: 4),
          Text(
            '$pct%',
            style: KitTypography.caption.copyWith(
              fontSize: 11.5,
              color: theme.colors.textSecondary,
            ),
          ),
        ],
        const Spacer(),
        if ((KitModPanelScope.of(context).surfaceId ?? '').isNotEmpty) ...<Widget>[
          () {
            final cb = KitModPanelScope.of(context);
            final sid = cb.surfaceId ?? '';
            final out = cb.output?.name ?? '';
            final editing = shellSurfaceRuntime.isEditing(out, sid);
            return ShellAtomIconButton(
              icon: editing ? Icons.check_rounded : Icons.edit_outlined,
              tooltip: kitTr(context, editing ? 'Done' : 'Edit Controls'),
              active: editing,
              onTap: () => _dispatchAction(
                ShellActionEnvelope(
                  id: 'surface.set_editing',
                  params: <String, Object?>{'editing': !editing},
                  target: ShellActionTarget(
                    surfaceId: sid,
                    outputName: out.isEmpty ? null : out,
                  ),
                ),
              ),
            );
          }(),
          const SizedBox(width: 6),
        ],
        ShellAtomIconButton(
          icon: KitIcons.paintbrushFill,
          tooltip: kitTr(context, 'Customize Panel'),
          onTap: () => _customizePanelAction(context),
        ),
        const SizedBox(width: 6),
        ShellAtomIconButton(
          icon: KitIcons.gear,
          tooltip: kitTr(context, 'Settings'),
          onTap: _openSettingsAction,
        ),
        const SizedBox(width: 6),
        ShellAtomIconButton(
          icon: KitIcons.power,
          tooltip: kitTr(context, 'Power'),
          onTap: () {
            _dispatchAction(const ShellActionEnvelope(id: 'surface.close'));
            _dispatchAction(
              const ShellActionEnvelope(
                id: 'power.confirm_action',
                params: <String, Object?>{'action': 'poweroff'},
              ),
            );
          },
        ),
      ],
    );
  }
}

class ShellAudioSliderAtom extends ConsumerWidget {
  const ShellAudioSliderAtom({
    required this.services,
    required this.compact,
    super.key,
  });

  final ShellServices services;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final volume = ref.watch(services.volume);
    final available = ref.watch(services.volumeAvailable);
    final detail = _detailOpener(context, 'sound');
    final icon = volume <= 0.01 ? KitIcons.volumeMute : KitIcons.volumeUp;
    final pct = '${(volume * 100).round()}%';

    if (compact) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 14, color: theme.colors.textPrimary),
          const SizedBox(width: 5),
          Text(
            pct,
            style: KitTypography.menuRow.copyWith(
              fontSize: 12,
              color: theme.colors.textPrimary,
            ),
          ),
        ],
      );
    }

    return Row(
      children: <Widget>[
        Pressable(
          onTap: available
              ? () => services.setVolume(volume <= 0.01 ? 0.5 : 0.0)
              : null,
          scale: Pressable.small,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Icon(icon, size: 16, color: theme.colors.textPrimary),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: KitSlider(
            value: volume.clamp(0.0, 1.0),
            enabled: available,
            inList: true,
            onChangeStart: services.beginVolumeInteraction,
            onChanged: services.setVolume,
            onChangeEnd: services.commitVolume,
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 34,
          child: Text(
            pct,
            textAlign: TextAlign.right,
            style: KitTypography.caption.copyWith(
              fontSize: 11.5,
              color: theme.colors.textSecondary,
            ),
          ),
        ),
        if (detail != null) ...<Widget>[
          const SizedBox(width: 4),
          Pressable(
            onTap: detail,
            scale: Pressable.small,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                KitIcons.chevronRight,
                size: 12.5,
                color: theme.colors.textSecondary,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class ShellDisplaySliderAtom extends ConsumerWidget {
  const ShellDisplaySliderAtom({required this.compact, super.key});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final detail = _detailOpener(context, 'display');
    final output = ref.watch(displayLayoutProvider)?.mainOutput;
    final level = output == null
        ? null
        : ref.watch(
            displayBrightnessProvider.select((s) => s.levels[output.monitorId]),
          );
    final val = (level ?? 1.0).clamp(0.0, 1.0);
    final pct = '${(val * 100).round()}%';

    if (compact) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(KitIcons.sunMax, size: 14, color: theme.colors.textPrimary),
          const SizedBox(width: 5),
          Text(
            pct,
            style: KitTypography.menuRow.copyWith(
              fontSize: 12,
              color: theme.colors.textPrimary,
            ),
          ),
        ],
      );
    }

    final brightness = ref.read(displayBrightnessProvider.notifier);
    return Row(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(
            KitIcons.sunMax,
            size: 16,
            color: theme.colors.textPrimary,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: KitSlider(
            value: val,
            enabled: output != null && level != null,
            inList: true,
            onChanged: (v) {
              if (output != null) brightness.setLevel(output, v);
            },
            onChangeEnd: (v) {
              if (output != null) brightness.commitLevel(output, v);
            },
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 34,
          child: Text(
            pct,
            textAlign: TextAlign.right,
            style: KitTypography.caption.copyWith(
              fontSize: 11.5,
              color: theme.colors.textSecondary,
            ),
          ),
        ),
        if (detail != null) ...<Widget>[
          const SizedBox(width: 4),
          Pressable(
            onTap: detail,
            scale: Pressable.small,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                KitIcons.chevronRight,
                size: 12.5,
                color: theme.colors.textSecondary,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
