/// Unified Flutter widgets rendering [KitSettingEntry] records from
/// [KitSettingSchemaRegistry] with consistent `kit_material` + `kit_style`
/// chrome, live modified indicators, and 1-click single-item / section reset.
library;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'kit_controls.dart';
import 'kit_l10n.dart';
import 'kit_setting_schema.dart';
import 'kit_settings_ui.dart';
import 'kit_style.dart';

/// Renders all visible [KitSettingEntry] groups registered for [sectionId].
class KitSchemaSectionView extends StatefulWidget {
  const KitSchemaSectionView({
    required this.sectionId,
    this.registry,
    this.showModifiedResetHeader = true,
    super.key,
  });

  final String sectionId;
  final KitSettingSchemaRegistry? registry;
  final bool showModifiedResetHeader;

  @override
  State<KitSchemaSectionView> createState() => _KitSchemaSectionViewState();
}

class _KitSchemaSectionViewState extends State<KitSchemaSectionView> {
  KitSettingSchemaRegistry get _reg => widget.registry ?? kitSettingSchema;

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _reg.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(covariant KitSchemaSectionView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.registry != widget.registry) {
      (oldWidget.registry ?? kitSettingSchema).removeListener(_onChanged);
      _reg.addListener(_onChanged);
    }
  }

  @override
  void dispose() {
    _reg.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final groups = _reg.groupsForSection(widget.sectionId);
    if (groups.isEmpty) return const SizedBox.shrink();
    final modifiedCount = _reg.modifiedCountForSection(widget.sectionId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (widget.showModifiedResetHeader && modifiedCount > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _KitSchemaModifiedStrip(
              modifiedCount: modifiedCount,
              zh: zh,
              onResetSection: () => _reg.resetSection(widget.sectionId),
            ),
          ),
        for (final g in groups)
          KitSettingsSection(
            title: zh && g.zhGroup.isNotEmpty ? g.zhGroup : g.group,
            children: <Widget>[
              for (final entry in g.entries)
                KitSchemaEntryRow(
                  entry: entry,
                  registry: _reg,
                ),
            ],
          ),
      ],
    );
  }
}

class _KitSchemaModifiedStrip extends StatelessWidget {
  const _KitSchemaModifiedStrip({
    required this.modifiedCount,
    required this.zh,
    required this.onResetSection,
  });

  final int modifiedCount;
  final bool zh;
  final VoidCallback onResetSection;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(style.corner(10)),
        border: Border.all(color: accent.withValues(alpha: 0.22), width: 0.75),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              zh
                  ? '本页有 $modifiedCount 项已自定义修改'
                  : '$modifiedCount customized setting${modifiedCount == 1 ? '' : 's'} in this section',
              style: KitSettingsType.caption(
                context,
                color: theme.colors.textPrimary,
              ),
            ),
          ),
          KitSettingsButton(
            label: zh ? '恢复本页默认' : 'Reset Section',
            icon: Icons.restart_alt_rounded,
            onTap: onResetSection,
          ),
        ],
      ),
    );
  }
}

/// Renders one [KitSettingEntry] with its native control, modified accent dot,
/// and 1-click single-item reset button.
class KitSchemaEntryRow extends StatelessWidget {
  const KitSchemaEntryRow({
    required this.entry,
    required this.registry,
    super.key,
  });

  final KitSettingEntry entry;
  final KitSettingSchemaRegistry registry;

  void _apply(Object? next) {
    entry.setValue(next);
    registry.notifyValuesChanged();
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final modified = entry.isModified;
    final label = entry.displayTitle(chinese: zh);
    final subtitle = entry.displaySubtitle(chinese: zh);
    final VoidCallback? onReset = modified
        ? () => registry.resetEntry(entry.id)
        : null;

    final titlePrefix = modified
        ? Container(
            width: 6,
            height: 6,
            margin: const EdgeInsets.only(right: 6),
            decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
          )
        : null;

    Widget row;
    switch (entry.kind) {
      case KitSettingKind.toggle:
        final current = entry.getValue() == true;
        row = KitSettingsRow(
          label: label,
          note: subtitle.isEmpty ? null : subtitle,
          leading: titlePrefix,
          onReset: onReset,
          trailing: KitSwitch(value: current, onChanged: _apply),
        );
      case KitSettingKind.slider:
        final min = entry.min ?? 0;
        final max = entry.max ?? 100;
        final span = (max - min).abs() < 1e-9 ? 1.0 : (max - min);
        final raw = entry.getValue();
        final current = (raw is num ? raw.toDouble() : min).clamp(min, max);
        final normalized = ((current - min) / span).clamp(0.0, 1.0);
        final formatted = entry.valueFormatter != null
            ? entry.valueFormatter!(current)
            : '${entry.defaultValue is int ? current.round() : current.toStringAsFixed(1)}${entry.unit}';
        row = KitSettingsRow(
          label: label,
          note: subtitle.isEmpty ? null : subtitle,
          leading: titlePrefix,
          onReset: onReset,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SizedBox(
                width: 148,
                child: KitSlider(
                  value: normalized,
                  onChanged: (t) {
                    var snapped = min + t.clamp(0.0, 1.0) * span;
                    final step = entry.step;
                    if (step != null && step > 0) {
                      snapped = (snapped / step).round() * step;
                    }
                    snapped = snapped.clamp(min, max);
                    _apply(
                      entry.defaultValue is int ? snapped.round() : snapped,
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 48,
                child: Text(
                  formatted,
                  textAlign: TextAlign.right,
                  style: KitSettingsType.caption(
                    context,
                    color: theme.colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        );
      case KitSettingKind.choice:
        final current = entry.getValue();
        row = KitSettingsRow(
          label: label,
          note: subtitle.isEmpty ? null : subtitle,
          leading: titlePrefix,
          onReset: onReset,
          trailing: KitSegmentedControl<Object>(
            value: entry.choices.any((c) => c.value == current)
                ? current as Object
                : entry.choices.first.value,
            options: <KitSegmentOption<Object>>[
              for (final c in entry.choices)
                KitSegmentOption<Object>(
                  value: c.value,
                  label: c.displayLabel(chinese: zh),
                ),
            ],
            onChanged: _apply,
          ),
        );
      case KitSettingKind.text:
        final current = '${entry.getValue() ?? ''}';
        row = KitSettingsRow(
          label: label,
          note: subtitle.isEmpty ? null : subtitle,
          leading: titlePrefix,
          onReset: onReset,
          trailing: SizedBox(
            width: 180,
            child: _KitSchemaTextEditor(
              value: current,
              onSubmitted: _apply,
            ),
          ),
        );
      case KitSettingKind.action:
        row = KitSettingsRow(
          label: label,
          note: subtitle.isEmpty ? null : subtitle,
          trailing: KitSettingsButton(
            label: zh && (entry.zhActionLabel?.isNotEmpty ?? false)
                ? entry.zhActionLabel!
                : (entry.actionLabel ?? label),
            onTap: () => entry.setValue(null),
          ),
        );
    }

    return KitSettingsAnchor(anchorId: entry.id, child: row);
  }
}

class _KitSchemaTextEditor extends StatefulWidget {
  const _KitSchemaTextEditor({
    required this.value,
    required this.onSubmitted,
  });

  final String value;
  final ValueChanged<String> onSubmitted;

  @override
  State<_KitSchemaTextEditor> createState() => _KitSchemaTextEditorState();
}

class _KitSchemaTextEditorState extends State<_KitSchemaTextEditor> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.value,
  );

  @override
  void didUpdateWidget(covariant _KitSchemaTextEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && _ctrl.text != widget.value) {
      _ctrl.text = widget.value;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => KitTextField(
    controller: _ctrl,
    onSubmitted: widget.onSubmitted,
  );
}
