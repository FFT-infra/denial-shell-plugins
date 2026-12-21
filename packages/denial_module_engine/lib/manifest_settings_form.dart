import 'dart:async';

import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';

import 'desktop_pack_loader.dart' show desktopPackRuntime, desktopSlotOverrides;
import 'kit_module_schema.dart';
import 'kit_options.dart';
import 'kit_presets.dart' show kitPreset, kitPresets;
import 'shell_preset.dart';
import 'src/manifest_settings_rows.dart';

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
    this.embedded = false,
  });

  final String? manifestId;
  final List<KitPartOption>? schema;
  final String? titleOverride;

  /// When true, renders directly inside an inline pack card drawer without
  /// outer section chrome or extra bottom margin.
  final bool embedded;

  @override
  State<ManifestSettingsForm> createState() => _ManifestSettingsFormState();
}

/// Renders isolated [ManifestSettingsForm] sections for every loaded extension
/// or background service pack that defines `settingsSchema`, each bound to its
/// own `extId` namespace instead of polluting the active shell manifest.
class ExtensionSettingsFormsList extends StatefulWidget {
  const ExtensionSettingsFormsList({super.key});

  @override
  State<ExtensionSettingsFormsList> createState() =>
      _ExtensionSettingsFormsListState();
}

class _ExtensionSettingsFormsListState
    extends State<ExtensionSettingsFormsList> {
  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    shellManifestRegistry.addListener(_onChanged);
  }

  @override
  void dispose() {
    shellManifestRegistry.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final schemas = shellManifestRegistry.extensionSettingsSchemas;
    if (schemas.isEmpty) return const SizedBox.shrink();
    final ids = schemas.keys.toList()..sort();
    final discovered = <String, ScriptPackMeta>{
      for (final p in shellScriptManager.discoveredPacks()) p.id: p,
    };
    final zh = kitIsChinese(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final extId in ids)
          if (schemas[extId]!.isNotEmpty)
            Builder(
              builder: (_) {
                final pack = discovered[extId];
                final title = pack == null
                    ? extId
                    : (zh && pack.zhName.isNotEmpty ? pack.zhName : pack.name);
                return ManifestSettingsForm(
                  key: ValueKey<String>('ext_form_$extId'),
                  manifestId: extId,
                  schema: schemas[extId],
                  titleOverride: title,
                );
              },
            ),
      ],
    );
  }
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
    final resolvedValues = resolveKitOptions(effectiveSchema, values);
    final visibleSchema = <KitPartOption>[
      for (final opt in effectiveSchema)
        if (opt.isVisibleWith(resolvedValues)) opt,
    ];
    if (visibleSchema.isEmpty) return const SizedBox.shrink();
    final label = widget.titleOverride ?? kitTr(context, active?.name ?? targetId);

    final rows = <Widget>[
      for (final opt in visibleSchema)
        _buildOptionRow(context, targetId, opt, values[opt.key]),
    ];

    if (widget.embedded) {
      return KitSettingsSection(
        title: '$label ${kitTr(context, 'Options')}',
        bottomGap: 0,
        children: rows,
      );
    }

    return KitSettingsSection(
      title: '$label ${kitTr(context, 'Options')}',
      children: rows,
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
          label: kitTr(context, opt.label),
          note: opt.description.isEmpty ? null : kitTr(context, opt.description),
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
          label: kitTr(context, opt.label),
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
          label: kitTr(context, opt.label),
          value: cur,
          options: <KitSegmentOption<String>>[
            for (final c in opt.choices)
              KitSegmentOption<String>(
                value: c.value,
                label: kitTr(context, c.label),
              ),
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
                      kitTr(context, c.label),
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
        return _ManifestTextOptionRow(
          key: ValueKey<String>('$manifestId:${opt.key}'),
          label: kitTr(context, opt.label),
          note: opt.description.isEmpty ? null : kitTr(context, opt.description),
          placeholder: opt.placeholder.isNotEmpty
              ? kitTr(context, opt.placeholder)
              : kitTr(context, opt.label),
          value: cur,
          maxLength: opt.maxLength,
          onCommit: (next) => _update(manifestId, opt.key, next),
        );

      case KitPartOptionKind.color:
        final cur =
            currentValue?.toString() ?? opt.defaultValue?.toString() ?? '#4DA3FF';
        return ManifestColorOptionRow(
          key: ValueKey<String>('$manifestId:${opt.key}'),
          label: kitTr(context, opt.label),
          note: opt.description.isEmpty ? null : kitTr(context, opt.description),
          value: cur,
          onCommit: (next) => _update(manifestId, opt.key, next),
        );

      case KitPartOptionKind.icon:
        final cur =
            currentValue?.toString() ?? opt.defaultValue?.toString() ?? 'sparkles';
        return ManifestIconOptionRow(
          key: ValueKey<String>('$manifestId:${opt.key}'),
          label: kitTr(context, opt.label),
          note: opt.description.isEmpty ? null : kitTr(context, opt.description),
          value: cur,
          onCommit: (next) => _update(manifestId, opt.key, next),
        );

      case KitPartOptionKind.stringList:
        final cur = currentValue is Iterable
            ? <String>[for (final v in currentValue) '$v']
            : (opt.defaultValue is List<String>
                  ? List<String>.of(opt.defaultValue as List<String>)
                  : const <String>[]);
        return ManifestStringListOptionRow(
          key: ValueKey<String>('$manifestId:${opt.key}'),
          label: kitTr(context, opt.label),
          note: opt.description.isEmpty ? null : kitTr(context, opt.description),
          placeholder: opt.placeholder.isEmpty
              ? null
              : kitTr(context, opt.placeholder),
          values: cur,
          onCommit: (next) => _update(manifestId, opt.key, next),
        );

      case KitPartOptionKind.secret:
        final cur = currentValue?.toString() ?? opt.defaultValue?.toString() ?? '';
        return ManifestSecretOptionRow(
          key: ValueKey<String>('$manifestId:${opt.key}'),
          label: kitTr(context, opt.label),
          note: opt.description.isEmpty ? null : kitTr(context, opt.description),
          placeholder: opt.placeholder.isNotEmpty
              ? kitTr(context, opt.placeholder)
              : kitTr(context, opt.label),
          value: cur,
          maxLength: opt.maxLength,
          onCommit: (next) => _update(manifestId, opt.key, next),
        );
    }
  }
}

class _ManifestTextOptionRow extends StatefulWidget {
  const _ManifestTextOptionRow({
    super.key,
    required this.label,
    required this.value,
    required this.onCommit,
    this.note,
    this.placeholder,
    this.maxLength,
  });

  final String label;
  final String? note;
  final String? placeholder;
  final String value;
  final int? maxLength;
  final ValueChanged<String> onCommit;

  @override
  State<_ManifestTextOptionRow> createState() => _ManifestTextOptionRowState();
}

class _ManifestTextOptionRowState extends State<_ManifestTextOptionRow> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );
  late final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(_ManifestTextOptionRow old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value &&
        !_focus.hasFocus &&
        widget.value != _controller.text) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChange);
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (!_focus.hasFocus) _commit();
  }

  void _commit() {
    var next = _controller.text;
    final cap = widget.maxLength;
    if (cap != null && cap > 0 && next.length > cap) {
      next = next.substring(0, cap);
      _controller.text = next;
    }
    if (next != widget.value) widget.onCommit(next);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                flex: 4,
                child: Text(
                  widget.label,
                  style: KitSettingsType.rowLabel(context),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 5,
                child: KitTextField(
                  controller: _controller,
                  focusNode: _focus,
                  hintText: widget.placeholder,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _commit(),
                ),
              ),
            ],
          ),
          if (widget.note != null && widget.note!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Text(widget.note!, style: KitSettingsType.note(context)),
          ],
        ],
      ),
    );
  }
}

bool _blueprintSyncBound = false;

/// Recomputes and publishes the active [ShellSettingsBlueprint] from the
/// active manifest (built-in, directory pack, or JS pack) merged with the
/// active user preset and auto-derived slot adaptations.
void syncShellSettingsBlueprint() {
  final activeId = kitPreset.value;
  final activePack = desktopPackRuntime.activePack;
  final activePreset = activePack != null ? null : ShellPreset.byId(activeId);
  final activeManifest = shellManifestRegistry.resolveActive(activeId);
  final activeLook =
      activePack?.look ??
      (activeManifest?.look != null
          ? KitLook.builtin(activeManifest!.look!)
          : null) ??
      kitStyle.value.look;
  final bp = resolveEffectiveSettingsBlueprint(
    manifest: activeManifest,
    preset: activePreset,
    look: activeLook,
  );
  kitSettingsBlueprint.setBlueprint(bp);
}

/// Idempotently binds listeners so preset switches, external desktop pack
/// activations, slot overrides, and custom preset edits immediately update the
/// adaptive Settings window layout.
void bindShellSettingsBlueprintSync() {
  if (!_blueprintSyncBound) {
    _blueprintSyncBound = true;
    kitPreset.addListener(syncShellSettingsBlueprint);
    kitPresets.addListener(syncShellSettingsBlueprint);
    shellManifestRegistry.addListener(syncShellSettingsBlueprint);
    desktopPackRuntime.addListener(syncShellSettingsBlueprint);
    desktopSlotOverrides.addListener(syncShellSettingsBlueprint);
    shellScriptManager.addListener(syncShellSettingsBlueprint);
  }
  syncShellSettingsBlueprint();
}

/// Renders custom [ShellSettingsSectionSpec] entries declared in the active
/// [ShellSettingsBlueprint] for [hubId] / [tabId], evaluating `visibleWhen`
/// predicates against the active manifest's live option values.
class ShellBlueprintCustomSections extends StatefulWidget {
  const ShellBlueprintCustomSections({
    required this.hubId,
    this.tabId,
    super.key,
  });

  final String hubId;
  final String? tabId;

  @override
  State<ShellBlueprintCustomSections> createState() =>
      _ShellBlueprintCustomSectionsState();
}

class _ShellBlueprintCustomSectionsState
    extends State<ShellBlueprintCustomSections> {
  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    kitSettingsBlueprint.addListener(_onChanged);
    shellManifestRegistry.addListener(_onChanged);
    kitPreset.addListener(_onChanged);
  }

  @override
  void dispose() {
    kitSettingsBlueprint.removeListener(_onChanged);
    shellManifestRegistry.removeListener(_onChanged);
    kitPreset.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bp = kitSettingsBlueprint.blueprint;
    final active = shellManifestRegistry.resolveActive(kitPreset.value);
    final values = active == null
        ? const <String, Object?>{}
        : shellManifestRegistry.settingsFor(active.id);
    final sections = bp.sectionsFor(
      widget.hubId,
      tabId: widget.tabId,
      values: values,
      showAllUnderlying: kitSettingsBlueprint.showAllUnderlying,
    );
    if (sections.isEmpty) return const SizedBox.shrink();
    final zh = kitIsChinese(context);
    final schema = active?.settingsSchema ?? const <KitPartOption>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (final sec in sections)
          Builder(
            builder: (context) {
              final opts = sec.optionKeys.isEmpty
                  ? const <KitPartOption>[]
                  : <KitPartOption>[
                      for (final opt in schema)
                        if (sec.optionKeys.contains(opt.key)) opt,
                    ];
              if (opts.isNotEmpty && active != null) {
                return ManifestSettingsForm(
                  manifestId: active.id,
                  schema: opts,
                  titleOverride: sec.displayTitle(chinese: zh),
                );
              }
              final desc = sec.displayDescription(chinese: zh);
              return KitSettingsSection(
                title: sec.displayTitle(chinese: zh),
                note: desc.isEmpty ? null : desc,
                children: <Widget>[
                  KitSettingsRow(
                    leading: Icon(
                      kitIconForName('slider.horizontal.3'),
                      size: 16,
                      color: KitStyle.of(context).accent(context.shellTheme),
                    ),
                    label: sec.displayTitle(chinese: zh),
                    note: desc.isEmpty ? sec.id : desc,
                    trailing: const SizedBox.shrink(),
                  ),
                ],
              );
            },
          ),
      ],
    );
  }
}
