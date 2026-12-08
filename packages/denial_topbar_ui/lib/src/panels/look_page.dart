import 'dart:convert';

import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/detached_run.dart';
import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_glass.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_look.dart' show KitMaterialJson;
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_palette.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_module_engine/manifest_settings_form.dart';
import '../l10n.dart';
import 'dialogs.dart';

/// The look studio: pick a look to start from, customize it live with an
/// interactive desktop preview, and save as a custom look. Embedded directly
part 'look_page_sections.dart';
part 'look_page_preview.dart';

/// inside `shell.appearance#material`.
class LookPage extends StatefulWidget {
  const LookPage({super.key});

  @override
  State<LookPage> createState() => _LookPageState();
}

class _LookPageState extends State<LookPage> {
  late KitLook _draft = KitStyle.byId(kitStyle.chosen).look;
  late KitLook _origin = _draft;

  final TextEditingController _name = TextEditingController();
  final TextEditingController _hex = TextEditingController();
  final TextEditingController _family = TextEditingController();
  final TextEditingController _fill = TextEditingController();
  bool _naming = false;
  bool _geometryExpanded = false;
  KitTier _tier = KitTier.popover;
  String? _message;
  bool _failed = false;
  int _replay = 0;

  @override
  void initState() {
    super.initState();
    kitLooks.addListener(_changed);
  }

  Brightness? _seen;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final now = context.shellTheme.brightness;
    if (_seen == now) return;
    _seen = now;
    _fields();
  }

  @override
  void dispose() {
    kitLooks.removeListener(_changed);
    _name.dispose();
    _hex.dispose();
    _family.dispose();
    _fill.dispose();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (kitStyle.activePreview != null) kitStyle.preview(null);
    });
    super.dispose();
  }

  void _refresh(VoidCallback fn) => setState(fn);

  void _changed() {
    if (mounted) setState(() {});
  }

  bool get _dirty => _draft != _origin;

  void _fields() {
    _hex.text = kitRgbText(_draft.accentRgb);
    _family.text = _draft.fontFamily ?? '';
    final fill = _material.fill;
    _fill.text = fill.fixed ? kitRgbText(fill.rgb) : '';
  }

  KitMaterial get _material => _draft.materials
      .tier(_tier)
      .of(dark: context.shellTheme.brightness == Brightness.dark);

  void _set(Map<String, Object?> changes) {
    setState(() {
      _draft = _draft.change(changes);
      _message = null;
    });
    kitStyle.preview(KitStyle(_draft));
  }

  void _pick(KitStyle style) {
    kitStyle.choose(style);
    setState(() {
      _draft = style.look;
      _origin = style.look;
      _naming = false;
      _message = null;
      _fields();
    });
  }

  void _revert() {
    kitStyle.preview(null);
    setState(() {
      _draft = _origin;
      _message = null;
      _fields();
    });
  }

  void _say(String message, {bool failed = false}) {
    if (!mounted) return;
    setState(() {
      _message = message;
      _failed = failed;
    });
  }

  void _saveAs() {
    final label = _name.text.trim();
    if (label.isEmpty) return;
    final saved = kitLooks.save(
      _draft.change(<String, Object?>{
        'id': kitLooks.freshId(),
        'label': label,
        'base': _draft.base ?? _draft.id,
      }),
    );
    if (saved == null) return;
    _pick(saved);
    _say(context.tr('Saved as “{}”.', saved.label));
  }

  void _saveChanges() {
    final saved = kitLooks.save(_draft);
    if (saved == null) return;
    _pick(saved);
    _say(context.tr('Saved “{}”.', saved.label));
  }

  void _delete() {
    final gone = _origin;
    kitLooks.remove(gone.id);
    _pick(KitStyle.byId(kitStyle.chosen));
    _say(context.tr('Deleted “{}”.', gone.label));
  }

  Future<void> _copy() async {
    final copied = await runDetached(
      'wl-copy',
      const <String>[],
      input: const JsonEncoder.withIndent('  ').convert(_draft.toJson()),
    );
    if (!mounted) return;
    copied.exitCode == 0
        ? _say(context.tr('Copied the look as JSON.'))
        : _say(context.tr('Could not reach the clipboard.'), failed: true);
  }

  Future<void> _paste() async {
    final pasted = await runDetached('wl-paste', const <String>[
      '-n',
      '-t',
      'text',
    ]);
    if (!mounted) return;
    Object? json;
    try {
      json = pasted.exitCode == 0 && pasted.stdout.length < 400000
          ? jsonDecode(pasted.stdout)
          : null;
    } on FormatException {
      json = null;
    }
    final Map<Object?, Object?> found = json is Map
        ? json
        : const <Object?, Object?>{};
    if (found.isEmpty) {
      _say(context.tr('The clipboard holds no look.'), failed: true);
      return;
    }
    setState(() {
      _draft = KitLook.fromJson(<String, Object?>{
        for (final entry in found.entries)
          if (entry.key is String) entry.key as String: entry.value,
        'id': _draft.id,
        'label': _draft.label,
        'base': _draft.base,
      }, base: _draft);
      _fields();
    });
    kitStyle.preview(KitStyle(_draft));
    _say(context.tr('Pasted. Save it to keep it.'));
  }

  void _setMaterial(Map<String, Object?> changes) => _set(<String, Object?>{
    'materials': <String, Object?>{
      _tier.name: <String, Object?>{'dark': changes, 'light': changes},
    },
  });

  void _setFill({double? alpha, int? rgb, bool theme = false}) {
    String tone(KitMaterial material) {
      final old = material.fill;
      final KitTone next;
      if (theme) {
        next = KitTone.of(
          _tier == KitTier.dock ? KitRole.surface : KitRole.panel,
        );
      } else if (rgb != null) {
        next = KitTone(rgb, old.alpha ?? 0.8);
      } else if (old.fixed) {
        next = KitTone(old.rgb, alpha ?? old.alpha ?? 1);
      } else {
        next = KitTone.of(old.role!, alpha: alpha);
      }
      return KitMaterialJson.tone(next);
    }

    final pair = _draft.materials.tier(_tier);
    _set(<String, Object?>{
      'materials': <String, Object?>{
        _tier.name: <String, Object?>{
          'dark': <String, Object?>{'fill': tone(pair.dark)},
          'light': <String, Object?>{'fill': tone(pair.light)},
        },
      },
    });
  }

  double get _bounce =>
      ((1 - _draft.panelGrow.dampingRatio) / 0.55).clamp(0.0, 1.0);

  void _setBounce(double bounce) {
    final toggle = KitStyle(_draft).toggle;
    _set(<String, Object?>{
      'motion': <String, Object?>{
        'panelGrow': <double>[_draft.panelGrow.stiffness, 1 - 0.55 * bounce],
        'press': <double>[_draft.pressTuning.stiffness, 1 - 0.6 * bounce],
        'switch': <double>[toggle.stiffness, 1 - 0.45 * bounce],
      },
    });
  }

  static const List<int> _swatches = <int>[
    0x0a84ff,
    0x30a46c,
    0xf5a524,
    0xff6b35,
    0xff453a,
    0xff4f9a,
    0xbf5af2,
    0x5e5ce6,
    0x63d0df,
    0x8e8e93,
  ];

  static String _times(double value) => '${KitSettingsSlider.number(value)}×';
  static String _percent(double value) => '${(value * 100).round()}%';

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final draft = _draft;
    final mine = _origin.base != null;

    Widget segments<T>(
      String label,
      T value,
      List<(T, String)> options,
      ValueChanged<T> set,
    ) => KitSettingsSegmentedRow<T>(
      label: context.tr(label),
      value: value,
      options: <KitSegmentOption<T>>[
        for (final (option, name) in options)
          KitSegmentOption<T>(value: option, label: context.tr(name)),
      ],
      onChanged: set,
    );

    Widget chips(List<Widget> children) => Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Wrap(spacing: 6, runSpacing: 6, children: children),
    );

    Widget shelf(String title, Iterable<KitStyle> looks) => Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 86,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                context.tr(title),
                style: KitSettingsType.caption(context),
              ),
            ),
          ),
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final look in looks)
                  KitSettingsChip(
                    label: look.custom
                        ? look.label
                        : kitTr(context, look.label),
                    selected: look.id == _origin.id,
                    swatches: look.look.palette == null
                        ? null
                        : <Color>[
                            Color(
                              0xff000000 |
                                  look.look.palette!.of(dark: dark).accent,
                            ),
                          ],
                    onTap: () => _pick(look),
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 10),
          child: _Scene(
            replay: _replay,
            onReplay: () => setState(() => _replay++),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  KitSettingsButton(
                    label: context.tr('Save as a new look…'),
                    icon: Icons.add_rounded,
                    primary: _dirty && !mine,
                    onTap: () => setState(() {
                      _naming = !_naming;
                      _name.text = '';
                    }),
                  ),
                  if (mine)
                    KitSettingsButton(
                      label: context.tr('Save changes'),
                      icon: Icons.check_rounded,
                      primary: _dirty,
                      onTap: _dirty ? _saveChanges : null,
                    ),
                  KitSettingsButton(
                    label: context.tr('Revert'),
                    icon: Icons.undo_rounded,
                    onTap: _dirty ? _revert : null,
                  ),
                  KitSettingsButton(
                    label: context.tr('Copy JSON'),
                    icon: Icons.content_copy_rounded,
                    onTap: _copy,
                  ),
                  KitSettingsButton(
                    label: context.tr('Paste JSON'),
                    icon: Icons.content_paste_rounded,
                    onTap: _paste,
                  ),
                  if (mine)
                    KitSettingsButton(
                      label: context.tr('Delete look'),
                      danger: true,
                      onTap: _delete,
                    ),
                ],
              ),
              if (_naming) ...<Widget>[
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: KitSettingsTextField(
                        controller: _name,
                        hint: context.tr('Name of the new look'),
                        onSubmitted: _saveAs,
                      ),
                    ),
                    const SizedBox(width: 8),
                    KitSettingsButton(
                      label: context.tr('Save look'),
                      primary: true,
                      onTap: _saveAs,
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 6),
              Text(
                _message ??
                    (_dirty
                        ? context.tr(
                            'Not saved yet: leaving this page puts “{}” back.',
                            kitTr(context, _origin.label),
                          )
                        : context.tr(
                            'Editing “{}”.',
                            kitTr(context, _origin.label),
                          )),
                style: KitSettingsType.note(
                  context,
                  color: _message != null && _failed
                      ? const Color(0xffff453a)
                      : null,
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: 1, child: ColoredBox(color: theme.colors.hairline)),
        Expanded(
          child: KitSettingsScrollView(
            children: <Widget>[
              KitSettingsSection(
                title: context.tr('Start from'),
                note: context.tr(
                  'Picking a look makes it the look of the shell. A look of your own is kept as the changes it makes to the look it started from.',
                ),
                children: <Widget>[
                  shelf('Built-in', KitStyle.presets),
                  if (KitStyle.allBuiltins.length > KitStyle.presets.length)
                    shelf(
                      'Reference styles',
                      KitStyle.allBuiltins.skip(KitStyle.presets.length),
                    ),
                  if (KitStyle.user.isNotEmpty) shelf('Mine', KitStyle.user),
                ],
              ),
              KitSettingsSection(
                title: context.tr('Colour'),
                children: <Widget>[
                  chips(<Widget>[
                    KitSettingsChip(
                      label: context.tr('Shell colours'),
                      selected: draft.palette == null,
                      onTap: () => _set(<String, Object?>{
                        'palette': null,
                        if (draft.accentSource == KitAccentSource.palette)
                          'accent': 'wallpaper',
                      }),
                    ),
                    for (final palette in KitPalette.all)
                      () {
                        final tones = palette.of(dark: dark);
                        return KitSettingsChip(
                          label: kitTr(context, palette.label),
                          selected: draft.palette?.id == palette.id,
                          swatches: <Color>[
                            Color(0xff000000 | tones.background),
                            Color(0xff000000 | tones.raised),
                            Color(0xff000000 | tones.accent),
                          ],
                          onTap: () => _set(<String, Object?>{
                            'palette': palette.id,
                            if (draft.accentSource != KitAccentSource.fixed)
                              'accent': 'palette',
                          }),
                        );
                      }(),
                  ]),
                  segments<KitAppearance>(
                    'Light or dark',
                    draft.appearance,
                    const <(KitAppearance, String)>[
                      (KitAppearance.system, 'Follow the shell'),
                      (KitAppearance.dark, 'Always dark'),
                      (KitAppearance.light, 'Always light'),
                    ],
                    (value) => _set(<String, Object?>{
                      'appearance': value.name,
                    }),
                  ),
                  segments<KitAccentSource>(
                    'Accent colour',
                    draft.accentSource,
                    <(KitAccentSource, String)>[
                      (KitAccentSource.wallpaper, 'From the wallpaper'),
                      if (draft.palette != null)
                        (KitAccentSource.palette, 'From the palette'),
                      (KitAccentSource.fixed, 'Fixed'),
                    ],
                    (value) => _set(<String, Object?>{
                      'accent': value == KitAccentSource.fixed
                          ? kitRgbText(draft.accentRgb)
                          : value.name,
                    }),
                  ),
                  if (draft.accentSource == KitAccentSource.fixed)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: <Widget>[
                                for (final rgb in _swatches)
                                  KitSettingsSwatch(
                                    color: Color(0xff000000 | rgb),
                                    selected: draft.accentRgb == rgb,
                                    onTap: () {
                                      _hex.text = kitRgbText(rgb);
                                      _set(<String, Object?>{
                                        'accent': kitRgbText(rgb),
                                      });
                                    },
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          SizedBox(
                            width: 98,
                            child: KitSettingsTextField(
                              controller: _hex,
                              hint: '#rrggbb',
                              autofocus: false,
                              onSubmitted: () {
                                if (kitParseRgb(_hex.text.trim()) != null) {
                                  _set(<String, Object?>{
                                    'accent': _hex.text.trim(),
                                  });
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  KitSettingsToggle(
                    label: context.tr('Fill the menu row under the pointer'),
                    value: draft.accentMenuRows,
                    onChanged: (value) => _set(<String, Object?>{
                      'accentMenuRows': value,
                    }),
                  ),
                ],
              ),
              KitSettingsSection(
                title: context.tr('Shape'),
                children: <Widget>[
                  KitSettingsSlider(
                    label: context.tr('Corner roundness'),
                    value: draft.cornerScale,
                    min: 0,
                    max: 2,
                    step: 0.05,
                    commitOnRelease: false,
                    text: _times,
                    onChanged: (value) => _set(<String, Object?>{
                      'corners': <String, Object?>{'scale': value},
                    }),
                  ),
                  KitSettingsToggle(
                    label: context.tr('Follow the shell\'s roundness'),
                    value: draft.scaleCorners,
                    onChanged: (value) => _set(<String, Object?>{
                      'corners': <String, Object?>{'followShell': value},
                    }),
                  ),
                  KitSettingsSlider(
                    label: context.tr('Outline width'),
                    value: draft.borderWidth,
                    min: 0,
                    max: 4,
                    step: 0.5,
                    commitOnRelease: false,
                    onChanged: (value) => _set(<String, Object?>{
                      'border': <String, Object?>{'width': value},
                    }),
                  ),
                  segments<KitBorderTone>(
                    'Outline colour',
                    draft.borderTone,
                    const <(KitBorderTone, String)>[
                      (KitBorderTone.hairline, 'Hairline'),
                      (KitBorderTone.accent, 'Accent'),
                      (KitBorderTone.ink, 'Ink'),
                    ],
                    (value) => _set(<String, Object?>{
                      'border': <String, Object?>{'tone': value.name},
                    }),
                  ),
                  KitSettingsSlider(
                    label: context.tr('Spacing'),
                    value: draft.density,
                    min: 0.8,
                    max: 1.4,
                    step: 0.05,
                    commitOnRelease: false,
                    text: _times,
                    onChanged: (value) => _set(<String, Object?>{
                      'density': value,
                    }),
                  ),
                ],
              ),
              ..._buildAdvancedLookSections(
                context,
                segments: segments,
                chips: chips,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
