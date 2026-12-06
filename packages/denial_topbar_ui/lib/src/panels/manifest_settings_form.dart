import 'dart:async';

import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_options.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../l10n.dart';

/// Auto-rendered declarative configuration section built from a
/// `ShellManifest.settingsSchema` or script pack `settings.define(schema)`,
/// exposing user-editable toggles, sliders, choices, and text options without
/// custom Flutter UI.
class ManifestSettingsForm extends StatefulWidget {
  const ManifestSettingsForm({
    super.key,
    this.manifestId,
    this.schema,
    this.titleOverride,
  });

  final String? manifestId;
  final List<KitPartOption>? schema;
  final String? titleOverride;

  @override
  State<ManifestSettingsForm> createState() => _ManifestSettingsFormState();
}

class _ManifestSettingsFormState extends State<ManifestSettingsForm> {
  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    shellManifestRegistry.addListener(_onChanged);
    kitPreset.addListener(_onChanged);
  }

  @override
  void dispose() {
    shellManifestRegistry.removeListener(_onChanged);
    kitPreset.removeListener(_onChanged);
    super.dispose();
  }

  void _update(String manifestId, String key, Object? value) {
    unawaited(
      shellActions.dispatch(
        ShellActionEnvelope(
          id: 'manifest.set_setting',
          params: <String, Object?>{
            'manifestId': manifestId,
            'key': key,
            'value': value,
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final active = shellManifestRegistry.resolveActive(kitPreset.value);
    final targetId = widget.manifestId ?? active?.id;
    final effectiveSchema =
        widget.schema ?? active?.settingsSchema ?? const <KitPartOption>[];
    if (targetId == null || targetId.isEmpty || effectiveSchema.isEmpty) {
      return const SizedBox.shrink();
    }
    final values = shellManifestRegistry.settingsFor(targetId);
    final label = widget.titleOverride ?? context.tr(active?.name ?? targetId);

    return KitSettingsSection(
      title: '$label ${context.tr('Options')}',
      children: <Widget>[
        for (final opt in effectiveSchema)
          _buildOptionRow(context, targetId, opt, values[opt.key]),
      ],
    );
  }

  Widget _buildOptionRow(
    BuildContext context,
    String manifestId,
    KitPartOption opt,
    Object? currentValue,
  ) {
    final style = KitStyle.of(context);
    final theme = context.shellTheme;
    switch (opt.kind) {
      case KitPartOptionKind.toggle:
        final val = currentValue is bool
            ? currentValue
            : (opt.defaultValue is bool ? opt.defaultValue as bool : false);
        return KitSettingsToggle(
          label: context.tr(opt.label),
          note: opt.description.isEmpty ? null : context.tr(opt.description),
          value: val,
          onChanged: (next) => _update(manifestId, opt.key, next),
        );

      case KitPartOptionKind.intRange:
      case KitPartOptionKind.doubleRange:
        final minVal = opt.min?.toDouble() ?? 0.0;
        final maxVal = opt.max?.toDouble() ?? 100.0;
        final isInt = opt.kind == KitPartOptionKind.intRange;
        final cur = currentValue is num
            ? currentValue.toDouble()
            : (opt.defaultValue is num
                  ? (opt.defaultValue as num).toDouble()
                  : minVal);
        final suffix = opt.unit.isEmpty ? '' : ' ${opt.unit}';
        return KitSettingsSlider(
          label: context.tr(opt.label),
          value: cur.clamp(minVal, maxVal).toDouble(),
          min: minVal,
          max: maxVal,
          step: opt.step?.toDouble() ?? (isInt ? 1.0 : 0.05),
          text: (v) =>
              isInt ? '${v.round()}$suffix' : '${v.toStringAsFixed(2)}$suffix',
          onChanged: (next) =>
              _update(manifestId, opt.key, isInt ? next.round() : next),
        );

      case KitPartOptionKind.choice:
        if (opt.choices.isEmpty) return const SizedBox.shrink();
        final cur = currentValue?.toString() ??
            opt.defaultValue?.toString() ??
            opt.choices.first.value;
        return KitSettingsSegmentedRow<String>(
          label: context.tr(opt.label),
          value: cur,
          options: <KitSegmentOption<String>>[
            for (final c in opt.choices)
              KitSegmentOption<String>(value: c.value, label: context.tr(c.label)),
          ],
          onChanged: (next) => _update(manifestId, opt.key, next),
        );

      case KitPartOptionKind.multiChoice:
        if (opt.choices.isEmpty) return const SizedBox.shrink();
        final active = currentValue is Iterable
            ? <String>{for (final v in currentValue) v.toString()}
            : const <String>{};
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final c in opt.choices)
                Pressable(
                  onTap: () {
                    final next = Set<String>.of(active);
                    if (!next.remove(c.value)) next.add(c.value);
                    _update(manifestId, opt.key, next.toList(growable: false));
                  },
                  shape: BorderRadius.circular(style.corner(8)),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: active.contains(c.value)
                          ? style.accent(theme).withValues(alpha: 0.20)
                          : theme.colors.textPrimary.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(style.corner(8)),
                    ),
                    child: Text(
                      context.tr(c.label),
                      style: TextStyle(
                        fontSize: 12,
                        color: active.contains(c.value)
                            ? style.accent(theme)
                            : theme.colors.textPrimary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );

      case KitPartOptionKind.text:
        final cur = currentValue?.toString() ?? opt.defaultValue?.toString() ?? '';
        return KitSettingsActionRow(
          icon: Icons.edit_outlined,
          label: context.tr(opt.label),
          note: opt.description.isEmpty ? null : context.tr(opt.description),
          trailingText: cur.isEmpty ? context.tr('Empty') : cur,
          onTap: () {},
        );
    }
  }
}
