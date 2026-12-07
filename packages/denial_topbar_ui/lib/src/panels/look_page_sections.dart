part of 'look_page.dart';

extension _LookPageSections on _LookPageState {
  List<Widget> _buildAdvancedLookSections(
    BuildContext context, {
    required Widget Function<T>(
      String label,
      T value,
      List<(T, String)> options,
      ValueChanged<T> set,
    ) segments,
    required Widget Function(List<Widget> children) chips,
  }) {
    final theme = context.shellTheme;
    final draft = _draft;
    final material = _material;
    final custom =
        draft.fontFamily != null &&
        draft.fontFamily != 'Inter' &&
        draft.fontFamily != 'JetBrainsMono';
    final fontChoice = custom ? 'custom' : draft.fontFamily ?? '';
    final dock = draft.dock;
    final dockKin = KitLook.builtin(draft.dockKin) ?? KitLook.denial;
    return <Widget>[
              if (kitSurfaceMode.value != null)
                KitSettingsBanner(
                  message: context.tr(
                    'Appearance currently overrides Surface material.',
                  ),
                  accentTone: true,
                  actionLabel: context.tr('As look'),
                  onAction: () => _refresh(() {
                    kitSurfaceMode.value = null;
                  }),
                ),
              KitSettingsSection(
                title: context.tr('Material'),
                note: kitSurfaceMode.value != null
                    ? context.tr(
                        'Surface material override is active in Appearance; clear it to see per-look material edits live.',
                      )
                    : context.tr(
                        'Each kind of surface has its own material. A change here is made to its light and its dark form alike.',
                      ),
                children: <Widget>[
                  chips(<Widget>[
                    for (final (mode, label) in const <(KitSurfaceMode, String)>[
                      (KitSurfaceMode.system, 'Follow system'),
                      (KitSurfaceMode.liquidGlass, 'Liquid Glass'),
                      (KitSurfaceMode.glass, 'Glass'),
                      (KitSurfaceMode.blur, 'Blur'),
                      (KitSurfaceMode.solid, 'Solid'),
                    ])
                      KitSettingsChip(
                        label: context.tr(label),
                        selected: draft.effectiveSurfaceMode == mode,
                        onTap: () => _set(<String, Object?>{
                          'surfaceMode': mode.name,
                          'opaque': mode == KitSurfaceMode.solid,
                        }),
                      ),
                  ]),
                  KitSettingsSlider(
                    label: context.tr('Shadow strength'),
                    value: draft.shadow,
                    min: 0,
                    max: 1,
                    step: 0.05,
                    commitOnRelease: false,
                    text: _LookPageState._percent,
                    onChanged: (value) => _set(<String, Object?>{
                      'shadow': value,
                    }),
                  ),
                  segments<KitTier>(
                    'Surface',
                    _tier,
                    const <(KitTier, String)>[
                      (KitTier.popover, 'Panel'),
                      (KitTier.menu, 'Menu'),
                      (KitTier.card, 'Card'),
                      (KitTier.dock, 'Dock'),
                    ],
                    (value) => _refresh(() {
                      _tier = value;
                      _fields();
                    }),
                  ),
                  KitSettingsRow(
                    label: context.tr('Fill colour'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        KitSettingsButton(
                          label: context.tr('From the theme'),
                          primary: !material.fill.fixed,
                          onTap: () {
                            _fill.text = '';
                            _setFill(theme: true);
                          },
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 96,
                          child: KitSettingsTextField(
                            controller: _fill,
                            hint: '#rrggbb',
                            autofocus: false,
                            onSubmitted: () {
                              final rgb = kitParseRgb(_fill.text.trim());
                              if (rgb != null) _setFill(rgb: rgb);
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  KitSettingsSlider(
                    label: context.tr('Fill opacity'),
                    value: material.fill.alpha ?? theme.panelOpacity,
                    min: 0,
                    max: 1,
                    step: 0.05,
                    commitOnRelease: false,
                    text: (value) => material.fill.alpha == null
                        ? context.tr('Shell')
                        : _LookPageState._percent(value),
                    onChanged: (value) => _setFill(alpha: value),
                  ),
                  KitSettingsToggle(
                    label: context.tr('Blur as the shell is set'),
                    value: material.sigma == null,
                    onChanged: (value) => _setMaterial(<String, Object?>{
                      'sigma': value ? null : 10.0,
                    }),
                  ),
                  if (material.sigma == null)
                    KitSettingsSlider(
                      label: context.tr('Share of the shell\'s blur'),
                      value: material.strength,
                      min: 0,
                      max: 1,
                      step: 0.05,
                      commitOnRelease: false,
                      text: _LookPageState._percent,
                      onChanged: (value) => _setMaterial(<String, Object?>{
                        'strength': value,
                      }),
                    )
                  else
                    KitSettingsSlider(
                      label: context.tr('Blur radius'),
                      value: material.sigma!,
                      min: 0,
                      max: 30,
                      step: 0.5,
                      commitOnRelease: false,
                      onChanged: (value) => _setMaterial(<String, Object?>{
                        'sigma': value,
                      }),
                    ),
                  KitSettingsSlider(
                    label: context.tr('Saturation behind'),
                    value: material.saturation,
                    min: 0,
                    max: 3,
                    step: 0.1,
                    commitOnRelease: false,
                    text: _LookPageState._times,
                    onChanged: (value) => _setMaterial(<String, Object?>{
                      'saturation': value,
                    }),
                  ),
                  KitSettingsToggle(
                    label: context.tr('Own corner radius'),
                    value: material.radius != null,
                    onChanged: (value) => _setMaterial(<String, Object?>{
                      'radius': value ? 16.0 : null,
                    }),
                  ),
                  if (material.radius != null)
                    KitSettingsSlider(
                      label: context.tr('Corner radius'),
                      value: material.radius!,
                      min: 0,
                      max: 40,
                      commitOnRelease: false,
                      onChanged: (value) => _setMaterial(<String, Object?>{
                        'radius': value,
                      }),
                    ),
                  KitSettingsToggle(
                    label: context.tr('Smooth corners'),
                    value: material.continuous,
                    onChanged: (value) => _setMaterial(<String, Object?>{
                      'continuous': value,
                    }),
                  ),
                  KitSettingsToggle(
                    label: context.tr('Line inside the edge'),
                    value: material.inner != null,
                    onChanged: (value) => _setMaterial(<String, Object?>{
                      'inner': value
                          ? <String, Object?>{'tone': 'border'}
                          : null,
                    }),
                  ),
                  KitSettingsToggle(
                    label: context.tr('Shadow under it'),
                    value: material.shadow != null,
                    onChanged: (value) => _setMaterial(<String, Object?>{
                      'shadow': value ? <String, Object?>{'byLook': true} : null,
                    }),
                  ),
                  if (material.shadow != null)
                    KitSettingsSlider(
                      label: context.tr('Shadow spread'),
                      value: material.shadow!.blur,
                      min: 0,
                      max: 60,
                      commitOnRelease: false,
                      onChanged: (value) => _setMaterial(<String, Object?>{
                        'shadow': <String, Object?>{
                          'blur': value,
                          'dy': (value * 0.35).roundToDouble(),
                        },
                      }),
                    ),
                ],
              ),
              KitSettingsSection(
                title: context.tr('Text'),
                note: context.tr(
                  'A family of your own is one installed on the system; a name the system does not know falls back to the shell\'s font.',
                ),
                children: <Widget>[
                  segments<String>(
                    'Font',
                    fontChoice,
                    const <(String, String)>[
                      ('', 'Shell'),
                      ('Inter', 'Inter'),
                      ('JetBrainsMono', 'JetBrains Mono'),
                      ('custom', 'Other'),
                    ],
                    (value) {
                      final family = switch (value) {
                        '' => null,
                        'custom' =>
                          _family.text.trim().isEmpty ||
                                  _family.text == 'Inter' ||
                                  _family.text == 'JetBrainsMono'
                              ? 'Noto Sans'
                              : _family.text.trim(),
                        _ => value,
                      };
                      _family.text = family ?? '';
                      _set(<String, Object?>{
                        'font': <String, Object?>{
                          'family': family,
                          'package': switch (value) {
                            'Inter' => 'denial_design',
                            'JetBrainsMono' => 'denial_flutter_sdk',
                            _ => null,
                          },
                        },
                      });
                    },
                  ),
                  if (custom)
                    KitSettingsRow(
                      label: context.tr('Family name'),
                      trailing: SizedBox(
                        width: 200,
                        child: KitSettingsTextField(
                          controller: _family,
                          hint: 'Noto Sans',
                          autofocus: false,
                          onSubmitted: () {
                            final family = _family.text.trim();
                            if (family.isEmpty) return;
                            _set(<String, Object?>{
                              'font': <String, Object?>{
                                'family': family,
                                'package': null,
                              },
                            });
                          },
                        ),
                      ),
                    ),
                  KitSettingsSlider(
                    label: context.tr('Text size'),
                    value: draft.fontScale,
                    min: 0.8,
                    max: 1.3,
                    step: 0.01,
                    commitOnRelease: false,
                    text: _LookPageState._percent,
                    onChanged: (value) => _set(<String, Object?>{
                      'font': <String, Object?>{'scale': value},
                    }),
                  ),
                  KitSettingsSlider(
                    label: context.tr('Text weight'),
                    value: draft.weightShift.toDouble(),
                    min: -2,
                    max: 2,
                    commitOnRelease: false,
                    text: (value) => value == 0
                        ? context.tr('As designed')
                        : '${value > 0 ? '+' : ''}${(value * 100).round()}',
                    onChanged: (value) => _set(<String, Object?>{
                      'font': <String, Object?>{'weight': value.round()},
                    }),
                  ),
                ],
              ),
              if (kitPanelStyle.value != null)
                KitSettingsBanner(
                  message: context.tr(
                    'Appearance currently overrides Control Center style.',
                  ),
                  accentTone: true,
                  actionLabel: context.tr('As look'),
                  onAction: () => _refresh(() {
                    kitPanelStyle.value = null;
                  }),
                ),
              KitSettingsSection(
                title: context.tr('Panels & UX'),
                note: kitPanelStyle.value != null
                    ? context.tr(
                        'Control Center style override is active in Appearance; clear it to see per-look layout edits live.',
                      )
                    : context.tr(
                        'Pick how Control Center and Notification Center are structured and framed for this look.',
                      ),
                children: <Widget>[
                  segments<KitPanelStyle>(
                    'Control Center style',
                    draft.effectivePanelStyle,
                    const <(KitPanelStyle, String)>[
                      (KitPanelStyle.floating, 'Floating'),
                      (KitPanelStyle.framed, 'Framed'),
                      (KitPanelStyle.anchored, 'Anchored'),
                      (KitPanelStyle.attached, 'Attached'),
                    ],
                    (value) => _set(<String, Object?>{
                      'panelStyle': value.name,
                    }),
                  ),
                  chips(<Widget>[
                    for (final arch in KitShellArchetype.values)
                      KitSettingsChip(
                        label: arch.label,
                        selected: draft.archetype == arch,
                        onTap: () => _set(<String, Object?>{
                          'archetype': arch.name,
                        }),
                      ),
                  ]),
                  segments<KitSwitchVariant?>(
                    'Switch style',
                    draft.switchVariant,
                    const <(KitSwitchVariant?, String)>[
                      (null, 'Auto'),
                      (KitSwitchVariant.capsule, 'Capsule'),
                      (KitSwitchVariant.fluent, 'Fluent'),
                      (KitSwitchVariant.cosmic, 'COSMIC'),
                      (KitSwitchVariant.material3, 'Material 3'),
                      (KitSwitchVariant.omarchy, 'Omarchy'),
                    ],
                    (value) => _set(<String, Object?>{
                      'switchVariant': value?.name,
                    }),
                  ),
                  segments<KitSliderVariant?>(
                    'Slider style',
                    draft.sliderVariant,
                    const <(KitSliderVariant?, String)>[
                      (null, 'Auto'),
                      (KitSliderVariant.capsuleGlass, 'Liquid Capsule'),
                      (KitSliderVariant.thinTrack, 'Thin Track'),
                      (KitSliderVariant.fluent, 'Fluent'),
                      (KitSliderVariant.m3Expressive, 'M3'),
                      (KitSliderVariant.axExpressive, 'Ax'),
                      (KitSliderVariant.omarchy, 'Omarchy'),
                    ],
                    (value) => _set(<String, Object?>{
                      'sliderVariant': value?.name,
                    }),
                  ),
                  KitSettingsActionRow(
                    icon: Icons.tune,
                    label: context.tr('Controls & panel geometry'),
                    note: context.tr(
                      'Fine-tune panel widths, anchors, island skin, and Dock chrome.',
                    ),
                    trailingText:
                        draft.ccWidth != null ||
                            draft.ccPlacement != null ||
                            draft.ncLayout != null ||
                            draft.ncPlacement != null ||
                            draft.islandSkinMode != null ||
                            draft.dockLauncherIcon != null ||
                            draft.widgetStyleDefault != null ||
                            draft.flatDockMenu != null
                        ? context.tr('Customized')
                        : context.tr('Default'),
                    onTap: () => _refresh(
                      () => _geometryExpanded = !_geometryExpanded,
                    ),
                  ),
                  if (_geometryExpanded) ...<Widget>[
                    KitSettingsSlider(
                      label: context.tr('Control Center width'),
                      value: draft.ccWidth ?? draft.archetype.controlCenterWidth,
                      min: 280,
                      max: 520,
                      step: 4,
                      commitOnRelease: false,
                      text: (v) => draft.ccWidth == null
                          ? '${context.tr('Auto')} (${v.round()} px)'
                          : '${v.round()} px',
                      resetLabel: context.tr('Auto'),
                      onReset: draft.ccWidth != null
                          ? () => _set(const <String, Object?>{'ccWidth': null})
                          : null,
                      onChanged: (v) => _set(<String, Object?>{'ccWidth': v}),
                    ),
                    segments<KitCcPlacement?>(
                      'Control Center placement',
                      draft.ccPlacement,
                      const <(KitCcPlacement?, String)>[
                        (null, 'Auto'),
                        (KitCcPlacement.trailing, 'Trailing'),
                        (KitCcPlacement.trigger, 'Under trigger'),
                        (KitCcPlacement.centered, 'Centered'),
                      ],
                      (value) => _set(<String, Object?>{
                        'ccPlacement': value?.name,
                      }),
                    ),
                    segments<KitNcLayout?>(
                      'Notification Centre layout',
                      draft.ncLayout,
                      const <(KitNcLayout?, String)>[
                        (null, 'Auto'),
                        (KitNcLayout.floatingColumn, 'Floating column'),
                        (KitNcLayout.framedPanel, 'Framed panel'),
                        (KitNcLayout.dualPane, 'Dual pane'),
                        (KitNcLayout.bottomCard, 'Bottom card'),
                        (KitNcLayout.sideDrawer, 'Side drawer'),
                      ],
                      (value) => _set(<String, Object?>{
                        'ncLayout': value?.name,
                      }),
                    ),
                    segments<KitNcPlacement?>(
                      'Notification Centre placement',
                      draft.ncPlacement,
                      const <(KitNcPlacement?, String)>[
                        (null, 'Auto'),
                        (KitNcPlacement.trailing, 'Trailing'),
                        (KitNcPlacement.clock, 'Under clock'),
                        (KitNcPlacement.centered, 'Centered'),
                        (KitNcPlacement.sideDrawer, 'Side drawer'),
                      ],
                      (value) => _set(<String, Object?>{
                        'ncPlacement': value?.name,
                      }),
                    ),
                    segments<KitIslandSkinMode?>(
                      'Dynamic Island skin',
                      draft.islandSkinMode,
                      const <(KitIslandSkinMode?, String)>[
                        (null, 'Auto'),
                        (KitIslandSkinMode.obsidian, 'Obsidian'),
                        (KitIslandSkinMode.surface, 'Surface'),
                        (KitIslandSkinMode.tinted, 'Tinted'),
                      ],
                      (value) => _set(<String, Object?>{
                        'islandSkinMode': value?.name,
                      }),
                    ),
                    segments<KitDockLauncherIcon?>(
                      'Dock launcher icon',
                      draft.dockLauncherIcon,
                      const <(KitDockLauncherIcon?, String)>[
                        (null, 'Auto'),
                        (KitDockLauncherIcon.denial, 'Denial'),
                        (KitDockLauncherIcon.windows, 'Windows'),
                        (KitDockLauncherIcon.plasma, 'Plasma'),
                        (KitDockLauncherIcon.gnome, 'GNOME'),
                        (KitDockLauncherIcon.cutefish, 'Cutefish'),
                        (KitDockLauncherIcon.cosmic, 'COSMIC'),
                      ],
                      (value) => _set(<String, Object?>{
                        'dockLauncherIcon': value?.name,
                      }),
                    ),
                    segments<KitWidgetStyle?>(
                      'Default widget card style',
                      draft.widgetStyleDefault,
                      const <(KitWidgetStyle?, String)>[
                        (null, 'Auto'),
                        (KitWidgetStyle.glass, 'Glass'),
                        (KitWidgetStyle.color, 'Color'),
                      ],
                      (value) => _set(<String, Object?>{
                        'widgetStyleDefault': value?.name,
                      }),
                    ),
                    segments<bool?>(
                      'Dock context menu chrome',
                      draft.flatDockMenu,
                      const <(bool?, String)>[
                        (null, 'Auto'),
                        (false, 'Bubble tail'),
                        (true, 'Flat card'),
                      ],
                      (value) => _set(<String, Object?>{
                        'flatDockMenu': value,
                      }),
                    ),
                    KitSettingsToggle(
                      label: context.tr('Show power actions in Control Center'),
                      value: draft.ccShowPowerRow,
                      onChanged: (v) => _set(<String, Object?>{
                        'ccShowPowerRow': v,
                      }),
                    ),
                  ],
                ],
              ),
              KitSettingsSection(
                title: context.tr('Motion'),
                children: <Widget>[
                  chips(<Widget>[
                    for (final (label, grow, shrink, pace, liquid) in const <(
                      String,
                      List<double>,
                      List<double>,
                      double,
                      bool,
                    )>[
                      ('Bouncy', <double>[230, 0.6], <double>[420, 1.0], 1.0, true),
                      ('Crisp', <double>[620, 1.0], <double>[900, 1.0], 1.0, false),
                      ('Snappy', <double>[700, 0.92], <double>[1050, 1.0], 0.85, false),
                      ('Instant', <double>[1100, 1.0], <double>[1400, 1.0], 1.5, false),
                    ])
                      KitSettingsChip(
                        label: context.tr(label),
                        selected:
                            (draft.panelGrow.stiffness - grow[0]).abs() < 25 &&
                            draft.liquid == liquid,
                        onTap: () {
                          _set(<String, Object?>{
                            'motion': <String, Object?>{
                              'panelGrow': grow,
                              'panelShrink': shrink,
                              'pace': pace,
                              'liquid': liquid,
                            },
                          });
                          _refresh(() => _replay++);
                        },
                      ),
                  ]),
                  segments<KitPanelEntry>(
                    'A panel appears by',
                    draft.entry,
                    const <(KitPanelEntry, String)>[
                      (KitPanelEntry.grow, 'Growing'),
                      (KitPanelEntry.slide, 'Sliding'),
                      (KitPanelEntry.fade, 'Fading'),
                      (KitPanelEntry.zoom, 'Zooming'),
                    ],
                    (value) {
                      _set(<String, Object?>{
                        'motion': <String, Object?>{'entry': value.name},
                      });
                      _refresh(() => _replay++);
                    },
                  ),
                  KitSettingsSlider(
                    label: context.tr('Bounce'),
                    value: _bounce,
                    min: 0,
                    max: 1,
                    step: 0.05,
                    commitOnRelease: false,
                    text: _LookPageState._percent,
                    onChanged: _setBounce,
                  ),
                  KitSettingsSlider(
                    label: context.tr('Spring stiffness'),
                    value: draft.panelGrow.stiffness,
                    min: 150,
                    max: 1200,
                    step: 10,
                    commitOnRelease: false,
                    onChanged: (value) => _set(<String, Object?>{
                      'motion': <String, Object?>{
                        'panelGrow': <double>[
                          value,
                          draft.panelGrow.dampingRatio,
                        ],
                        'panelShrink': <double>[
                          value * 1.6,
                          draft.panelShrink.dampingRatio,
                        ],
                      },
                    }),
                  ),
                  KitSettingsSlider(
                    label: context.tr('Size a panel starts from'),
                    value: draft.beadWidth,
                    min: 0.5,
                    max: 1,
                    step: 0.02,
                    commitOnRelease: false,
                    text: _LookPageState._percent,
                    onChanged: (value) => _set(<String, Object?>{
                      'motion': <String, Object?>{
                        'bead': <double>[
                          value,
                          (value * draft.beadHeight / draft.beadWidth).clamp(
                            0.3,
                            1.0,
                          ),
                        ],
                      },
                    }),
                  ),
                  KitSettingsSlider(
                    label: context.tr('Pace of timed transitions'),
                    value: draft.pace,
                    min: 0.5,
                    max: 2,
                    step: 0.05,
                    commitOnRelease: false,
                    text: _LookPageState._times,
                    onChanged: (value) => _set(<String, Object?>{
                      'motion': <String, Object?>{'pace': value},
                    }),
                  ),
                  KitSettingsToggle(
                    label: context.tr('Liquid fills and stretch'),
                    value: draft.liquid,
                    onChanged: (value) => _set(<String, Object?>{
                      'motion': <String, Object?>{'liquid': value},
                    }),
                  ),
                ],
              ),
              KitSettingsSection(
                title: context.tr('Icons and Dock'),
                note: context.tr(
                  'The Dock\'s own settings still win over what a look sets here.',
                ),
                children: <Widget>[
                  segments<KitIconTint>(
                    'Application icons',
                    draft.iconTint,
                    const <(KitIconTint, String)>[
                      (KitIconTint.original, 'Full colour'),
                      (KitIconTint.mono, 'Monochrome'),
                      (KitIconTint.accent, 'Tinted'),
                    ],
                    (value) => _set(<String, Object?>{
                      'icons': <String, Object?>{'tint': value.name},
                    }),
                  ),
                  segments<String>(
                    'Dock takes after',
                    draft.dockKin,
                    <(String, String)>[
                      for (final kin in KitLook.dockKins)
                        (kin, KitLook.builtin(kin)?.label ?? kin),
                    ],
                    (value) => _set(<String, Object?>{
                      'dock': <String, Object?>{'kin': value},
                    }),
                  ),
                  segments<String>(
                    'Running marker',
                    dock['indicator'] is String
                        ? dock['indicator'] as String
                        : '',
                    const <(String, String)>[
                      ('', 'As the Dock'),
                      ('dot', 'Dots'),
                      ('line', 'Line'),
                      ('pill', 'Pill'),
                      ('segments', 'Segments'),
                      ('none', 'None'),
                    ],
                    (value) => _set(<String, Object?>{
                      'dock': <String, Object?>{
                        'indicator': value.isEmpty ? null : value,
                      },
                    }),
                  ),
                  KitSettingsSlider(
                    label: context.tr('Dock icon size'),
                    value: dock['iconSize'] is num
                        ? (dock['iconSize'] as num).toDouble()
                        : 30,
                    min: 30,
                    max: 72,
                    step: 2,
                    commitOnRelease: false,
                    text: (value) => value < 32
                        ? context.tr('As “{}”', kitTr(context, dockKin.label))
                        : '${KitSettingsSlider.number(value)} px',
                    onChanged: (value) => _set(<String, Object?>{
                      'dock': <String, Object?>{
                        'iconSize': value < 32 ? null : value,
                      },
                    }),
                  ),
                  KitSettingsSlider(
                    label: context.tr('Dock corner radius'),
                    value: dock['radius'] is num
                        ? (dock['radius'] as num).toDouble()
                        : -1,
                    min: -1,
                    max: 40,
                    commitOnRelease: false,
                    text: (value) => value < 0
                        ? context.tr('As “{}”', kitTr(context, dockKin.label))
                        : '${KitSettingsSlider.number(value)} px',
                    onChanged: (value) => _set(<String, Object?>{
                      'dock': <String, Object?>{
                        'radius': value < 0 ? null : value,
                      },
                    }),
                  ),
                ],
              ),
              const ManifestSettingsForm(),
              const ExtensionSettingsFormsList(),
    ];
  }
}
