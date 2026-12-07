import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';

const List<String> _kPresetColors = <String>[
  '#4DA3FF',
  '#FF6B6B',
  '#30D158',
  '#FF9F0A',
  '#BF5AF2',
  '#64D2FF',
  '#FFFFFF',
  '#1C1C1E',
];

const List<String> _kPresetIcons = <String>[
  'sparkles',
  'terminal',
  'globe',
  'cpu',
  'music',
  'bell',
  'shield',
  'palette',
  'folder',
  'bolt',
];

/// Color swatch + hex input row for `KitPartOptionKind.color`.
class ManifestColorOptionRow extends StatefulWidget {
  const ManifestColorOptionRow({
    super.key,
    required this.label,
    required this.value,
    required this.onCommit,
    this.note,
  });

  final String label;
  final String? note;
  final String value;
  final ValueChanged<String> onCommit;

  @override
  State<ManifestColorOptionRow> createState() => _ManifestColorOptionRowState();
}

class _ManifestColorOptionRowState extends State<ManifestColorOptionRow> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.value,
  );
  late final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit(_ctrl.text);
    });
  }

  @override
  void didUpdateWidget(ManifestColorOptionRow old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value && !_focus.hasFocus) {
      _ctrl.text = widget.value;
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  Color _parseColor(String raw) {
    final clean = raw.trim().replaceFirst('#', '');
    final v = int.tryParse(clean, radix: 16);
    if (v == null) return const Color(0xFF4DA3FF);
    return Color(clean.length <= 6 ? (0xFF000000 | v) : v);
  }

  void _commit(String raw) {
    final clean = raw.trim();
    if (RegExp(r'^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$').hasMatch(clean) &&
        clean != widget.value) {
      widget.onCommit(clean);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final preview = _parseColor(widget.value);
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
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: preview,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: theme.colors.textPrimary.withValues(alpha: 0.25),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 112,
                child: KitTextField(
                  controller: _ctrl,
                  focusNode: _focus,
                  hintText: '#4DA3FF',
                  textInputAction: TextInputAction.done,
                  onSubmitted: _commit,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 7,
            runSpacing: 6,
            children: <Widget>[
              for (final hex in _kPresetColors)
                Pressable(
                  onTap: () {
                    _ctrl.text = hex;
                    widget.onCommit(hex);
                  },
                  shape: BorderRadius.circular(10),
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: _parseColor(hex),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: hex.toUpperCase() == widget.value.toUpperCase()
                            ? theme.colors.textPrimary
                            : theme.colors.textPrimary.withValues(alpha: 0.18),
                        width: hex.toUpperCase() == widget.value.toUpperCase()
                            ? 2
                            : 1,
                      ),
                    ),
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

/// Icon picker chips + custom glyph name input for `KitPartOptionKind.icon`.
class ManifestIconOptionRow extends StatefulWidget {
  const ManifestIconOptionRow({
    super.key,
    required this.label,
    required this.value,
    required this.onCommit,
    this.note,
  });

  final String label;
  final String? note;
  final String value;
  final ValueChanged<String> onCommit;

  @override
  State<ManifestIconOptionRow> createState() => _ManifestIconOptionRowState();
}

class _ManifestIconOptionRowState extends State<ManifestIconOptionRow> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.value,
  );
  late final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && _ctrl.text.trim() != widget.value) {
        widget.onCommit(_ctrl.text.trim());
      }
    });
  }

  @override
  void didUpdateWidget(ManifestIconOptionRow old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value && !_focus.hasFocus) {
      _ctrl.text = widget.value;
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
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
              Icon(
                kitIconForName(widget.value, fallback: KitIcons.sparkles),
                size: 18,
                color: accent,
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 140,
                child: KitTextField(
                  controller: _ctrl,
                  focusNode: _focus,
                  hintText: 'sparkles',
                  textInputAction: TextInputAction.done,
                  onSubmitted: (v) => widget.onCommit(v.trim()),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final name in _kPresetIcons)
                Pressable(
                  onTap: () {
                    _ctrl.text = name;
                    widget.onCommit(name);
                  },
                  shape: BorderRadius.circular(style.corner(8)),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: name == widget.value
                          ? accent.withValues(alpha: 0.22)
                          : theme.colors.textPrimary.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(style.corner(8)),
                    ),
                    child: Icon(
                      kitIconForName(name),
                      size: 14,
                      color: name == widget.value
                          ? accent
                          : theme.colors.textPrimary,
                    ),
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

/// Tag-chip list editor for `KitPartOptionKind.stringList`.
class ManifestStringListOptionRow extends StatefulWidget {
  const ManifestStringListOptionRow({
    super.key,
    required this.label,
    required this.values,
    required this.onCommit,
    this.placeholder,
    this.note,
  });

  final String label;
  final String? note;
  final String? placeholder;
  final List<String> values;
  final ValueChanged<List<String>> onCommit;

  @override
  State<ManifestStringListOptionRow> createState() =>
      _ManifestStringListOptionRowState();
}

class _ManifestStringListOptionRowState
    extends State<ManifestStringListOptionRow> {
  final TextEditingController _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _addCurrent() {
    final text = _ctrl.text.trim();
    if (text.isEmpty || widget.values.contains(text)) return;
    _ctrl.clear();
    widget.onCommit(<String>[...widget.values, text]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(widget.label, style: KitSettingsType.rowLabel(context)),
          if (widget.values.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (var i = 0; i < widget.values.length; i++)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colors.textPrimary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(style.corner(8)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          widget.values[i],
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colors.textPrimary,
                            decoration: TextDecoration.none,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Pressable(
                          onTap: () {
                            final next = List<String>.of(widget.values)
                              ..removeAt(i);
                            widget.onCommit(next);
                          },
                          child: Icon(
                            KitIcons.xmark,
                            size: 11,
                            color: theme.colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: KitTextField(
                  controller: _ctrl,
                  hintText: widget.placeholder ?? kitTr(context, 'Add item'),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _addCurrent(),
                ),
              ),
              const SizedBox(width: 8),
              Pressable(
                onTap: _addCurrent,
                shape: BorderRadius.circular(style.corner(8)),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: style.accent(theme).withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(style.corner(8)),
                  ),
                  child: Text(
                    kitTr(context, 'Add'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: style.accent(theme),
                      decoration: TextDecoration.none,
                    ),
                  ),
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

/// Masked text input with visibility toggle for `KitPartOptionKind.secret`.
class ManifestSecretOptionRow extends StatefulWidget {
  const ManifestSecretOptionRow({
    super.key,
    required this.label,
    required this.value,
    required this.onCommit,
    this.placeholder,
    this.maxLength,
    this.note,
  });

  final String label;
  final String? note;
  final String? placeholder;
  final String value;
  final int? maxLength;
  final ValueChanged<String> onCommit;

  @override
  State<ManifestSecretOptionRow> createState() =>
      _ManifestSecretOptionRowState();
}

class _ManifestSecretOptionRowState extends State<ManifestSecretOptionRow> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.value,
  );
  late final FocusNode _focus = FocusNode();
  bool _hidden = true;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(ManifestSecretOptionRow old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value && !_focus.hasFocus) {
      _ctrl.text = widget.value;
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  void _commit() {
    var next = _ctrl.text;
    final cap = widget.maxLength;
    if (cap != null && cap > 0 && next.length > cap) {
      next = next.substring(0, cap);
      _ctrl.text = next;
    }
    if (next != widget.value) widget.onCommit(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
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
                  controller: _ctrl,
                  focusNode: _focus,
                  obscureText: _hidden,
                  hintText: widget.placeholder,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _commit(),
                  trailing: Pressable(
                    onTap: () => setState(() => _hidden = !_hidden),
                    child: Icon(
                      _hidden ? KitIcons.eyeSlash : KitIcons.lock,
                      size: 14,
                      color: theme.colors.textSecondary,
                    ),
                  ),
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
