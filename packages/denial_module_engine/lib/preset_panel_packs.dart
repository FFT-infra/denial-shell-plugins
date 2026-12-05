/// Pure-Dart declarative Preset Panel Packs for Control Centre and
/// Notification Centre across every [KitShellArchetype].
///
/// Replaces thousands of lines of hardcoded per-desktop shell forks with clean,
/// skin-aware declarative [KitModSpec] trees backed by first-class native atoms
/// (`system.header`, `wifi.toggle`, `bluetooth.toggle`, `audio.slider`,
/// `display.slider`, `media.player`, `vitals.strip`, `calendar.month`,
/// `notifications.feed`, `power.bar`, etc.).
///
/// Users can clone and customize any archetype's panel in Module Studio; saved
/// modules with ID `panel.cc.<archetype>` or `panel.nc.<archetype>` take
/// precedence automatically over the shipped pack.
library;

import 'package:denial_design/kit_panel_style.dart';

import 'mod_registry.dart';
import 'mod_schema.dart';

export 'preset_popover_packs.dart';

/// Placement metadata for a declarative Notification Centre panel.
enum PresetNcPlacement {
  /// Centered beneath the bar (e.g. GNOME dual-pane, Omarchy, Material).
  centred,

  /// Anchored to the clock/trigger edge (e.g. Windows 11, Plasma, HyprPanel).
  clock,

  /// Full-height trailing edge drawer (e.g. Caelestia).
  sideDrawer,
}

/// Complete declarative specification for a preset's Notification Centre view.
class PresetNcPack {
  const PresetNcPack({
    required this.spec,
    required this.width,
    required this.placement,
    this.frameless = false,
  });

  final KitModSpec spec;
  final double width;
  final PresetNcPlacement placement;
  final bool frameless;
}

/// Pure-Dart catalog of declarative Control Centre and Notification Centre
/// panel trees for every [KitShellArchetype].
abstract final class PresetPanelPacks {
  static String controlCenterModuleId(KitShellArchetype arch) =>
      'panel.cc.${arch.name}';

  static String notificationCenterModuleId(KitShellArchetype arch) =>
      'panel.nc.${arch.name}';

  /// Returns the active Control Centre [KitModSpec] for [arch], preferring any
  /// user-customized module saved under `panel.cc.<arch>`.
  static KitModSpec resolveControlCenter(KitShellArchetype arch) {
    final override = kitModules.byId(controlCenterModuleId(arch));
    if (override != null) return override;
    return builtinControlCenter(arch);
  }

  /// Returns true when the user has explicitly saved an editable override for
  /// [arch]'s Control Centre (including `macos` / `denial`).
  static bool hasUserControlCenterOverride(KitShellArchetype arch) =>
      kitModules.byId(controlCenterModuleId(arch)) != null;

  /// Returns the active Notification Centre pack for [arch], preferring any
  /// user-customized module saved under `panel.nc.<arch>`.
  static PresetNcPack resolveNotificationCenter(KitShellArchetype arch) {
    final builtin = builtinNotificationCenter(arch);
    final override = kitModules.byId(notificationCenterModuleId(arch));
    if (override != null) {
      return PresetNcPack(
        spec: override,
        width: builtin.width,
        placement: builtin.placement,
        frameless: builtin.frameless,
      );
    }
    return builtin;
  }

  /// Returns true when the user has explicitly saved an editable override for
  /// [arch]'s Notification Centre (including `macos` / `denial`).
  static bool hasUserNotificationCenterOverride(KitShellArchetype arch) =>
      kitModules.byId(notificationCenterModuleId(arch)) != null;

  /// Clones the built-in Control Centre pack for [arch] into [kitModules] (if
  /// not already customized) so the user can edit it live in Module Studio.
  static KitModSpec cloneControlCenterToUser(KitShellArchetype arch) {
    final id = controlCenterModuleId(arch);
    final existing = kitModules.byId(id);
    if (existing != null) return existing;
    final copy = builtinControlCenter(arch);
    kitModules.upsert(copy);
    return copy;
  }

  /// Clones the built-in Notification Centre pack for [arch] into [kitModules]
  /// so the user can edit it live in Module Studio.
  static KitModSpec cloneNotificationCenterToUser(KitShellArchetype arch) {
    final id = notificationCenterModuleId(arch);
    final existing = kitModules.byId(id);
    if (existing != null) return existing;
    final copy = builtinNotificationCenter(arch).spec;
    kitModules.upsert(copy);
    return copy;
  }

  /// Built-in declarative Control Centre tree for [arch].
  static KitModSpec builtinControlCenter(KitShellArchetype arch) {
    final id = controlCenterModuleId(arch);
    final root = switch (arch) {
      KitShellArchetype.windows => _windowsCc(),
      KitShellArchetype.gnome => _gnomeCc(),
      KitShellArchetype.plasma => _plasmaCc(),
      KitShellArchetype.hyprpanel => _hyprpanelCc(),
      KitShellArchetype.omarchy => _omarchyCc(),
      KitShellArchetype.caelestia => _caelestiaCc(),
      KitShellArchetype.axshell => _axshellCc(),
      KitShellArchetype.clavis => _clavisCc(),
      KitShellArchetype.dms => _dmsCc(),
      KitShellArchetype.material || KitShellArchetype.noctalia => _materialCc(
        showWeather: arch == KitShellArchetype.noctalia,
      ),
      KitShellArchetype.cosmic || KitShellArchetype.cutefish => _desktopCc(),
      KitShellArchetype.macos || KitShellArchetype.denial => _macTileGridCc(),
    };
    return KitModSpec(
      id: id,
      name: '${arch.label} Control Centre',
      description: 'Declarative Control Centre layout for ${arch.label}',
      icon: 'slider.horizontal.3',
      hosts: const <KitModHost>{KitModHost.controlCenter},
      root: root,
    );
  }

  /// Built-in declarative Notification Centre pack for [arch].
  static PresetNcPack builtinNotificationCenter(KitShellArchetype arch) {
    final id = notificationCenterModuleId(arch);
    return switch (arch) {
      KitShellArchetype.gnome => PresetNcPack(
        width: 640,
        placement: PresetNcPlacement.centred,
        spec: _ncSpec(
          id: id,
          label: arch.label,
          root: const KitModNode(
            id: 'nc_gnome_row',
            kind: KitModNodeKind.row,
            gap: 12,
            align: 'start',
            children: <KitModNode>[
              KitModNode(
                id: 'nc_gnome_left',
                kind: KitModNodeKind.column,
                flex: 6,
                gap: 8,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'nc_gnome_feed',
                    kind: KitModNodeKind.atom,
                    atomId: 'notifications.feed',
                    atomOptions: <String, Object?>{
                      'showDnd': true,
                      'maxHeight': 420,
                    },
                  ),
                ],
              ),
              KitModNode(
                id: 'nc_gnome_right',
                kind: KitModNodeKind.column,
                flex: 5,
                gap: 10,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'nc_gnome_clock',
                    kind: KitModNodeKind.atom,
                    atomId: 'clock.digital',
                    atomOptions: <String, Object?>{'compact': true},
                  ),
                  KitModNode(
                    id: 'nc_gnome_cal',
                    kind: KitModNodeKind.atom,
                    atomId: 'calendar.month',
                  ),
                  KitModNode(
                    id: 'nc_gnome_weather',
                    kind: KitModNodeKind.atom,
                    atomId: 'weather.summary',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      KitShellArchetype.windows => PresetNcPack(
        width: 368,
        placement: PresetNcPlacement.clock,
        frameless: true,
        spec: _ncSpec(
          id: id,
          label: arch.label,
          root: const KitModNode(
            id: 'nc_win_col',
            kind: KitModNodeKind.column,
            gap: 10,
            align: 'stretch',
            children: <KitModNode>[
              KitModNode(
                id: 'nc_win_notifs',
                kind: KitModNodeKind.card,
                bgRole: 'glass',
                padding: 12,
                radius: 12,
                children: <KitModNode>[
                  KitModNode(
                    id: 'nc_win_feed',
                    kind: KitModNodeKind.atom,
                    atomId: 'notifications.feed',
                    atomOptions: <String, Object?>{
                      'showDnd': true,
                      'maxHeight': 260,
                    },
                  ),
                ],
              ),
              KitModNode(
                id: 'nc_win_cal_card',
                kind: KitModNodeKind.card,
                bgRole: 'glass',
                padding: 12,
                radius: 12,
                children: <KitModNode>[
                  KitModNode(
                    id: 'nc_win_cal_exp',
                    kind: KitModNodeKind.expandable,
                    text: '{{date.weekday}}, {{date.month}} {{date.day}}',
                    icon: 'calendar',
                    valueExpr: 'calendarOpen',
                    children: <KitModNode>[
                      KitModNode(
                        id: 'nc_win_cal',
                        kind: KitModNodeKind.atom,
                        atomId: 'calendar.month',
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          initialState: const <String, Object?>{'calendarOpen': true},
        ),
      ),
      KitShellArchetype.caelestia => PresetNcPack(
        width: 392,
        placement: PresetNcPlacement.sideDrawer,
        spec: _ncSpec(
          id: id,
          label: arch.label,
          hosts: const <KitModHost>{
            KitModHost.controlCenter,
            KitModHost.drawer,
          },
          root: const KitModNode(
            id: 'nc_caelestia_col',
            kind: KitModNodeKind.column,
            gap: 12,
            align: 'stretch',
            children: <KitModNode>[
              KitModNode(
                id: 'nc_caelestia_clock',
                kind: KitModNodeKind.atom,
                atomId: 'clock.digital',
              ),
              KitModNode(
                id: 'nc_caelestia_vitals',
                kind: KitModNodeKind.atom,
                atomId: 'vitals.strip',
              ),
              KitModNode(
                id: 'nc_caelestia_feed',
                kind: KitModNodeKind.atom,
                atomId: 'notifications.feed',
                atomOptions: <String, Object?>{
                  'showDnd': true,
                  'maxHeight': 460,
                },
              ),
            ],
          ),
        ),
      ),
      KitShellArchetype.plasma => PresetNcPack(
        width: 540,
        placement: PresetNcPlacement.clock,
        spec: _ncSpec(
          id: id,
          label: arch.label,
          root: const KitModNode(
            id: 'nc_plasma_row',
            kind: KitModNodeKind.row,
            gap: 12,
            align: 'start',
            children: <KitModNode>[
              KitModNode(
                id: 'nc_plasma_left',
                kind: KitModNodeKind.column,
                flex: 5,
                gap: 8,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'nc_plasma_clock',
                    kind: KitModNodeKind.atom,
                    atomId: 'clock.digital',
                  ),
                  KitModNode(
                    id: 'nc_plasma_feed',
                    kind: KitModNodeKind.atom,
                    atomId: 'notifications.feed',
                    atomOptions: <String, Object?>{
                      'showDnd': true,
                      'maxHeight': 320,
                    },
                  ),
                ],
              ),
              KitModNode(
                id: 'nc_plasma_right',
                kind: KitModNodeKind.column,
                flex: 5,
                gap: 8,
                align: 'stretch',
                children: <KitModNode>[
                  KitModNode(
                    id: 'nc_plasma_cal',
                    kind: KitModNodeKind.atom,
                    atomId: 'calendar.month',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      KitShellArchetype.hyprpanel => PresetNcPack(
        width: 352,
        placement: PresetNcPlacement.clock,
        spec: _ncSpec(
          id: id,
          label: arch.label,
          root: const KitModNode(
            id: 'nc_hypr_col',
            kind: KitModNodeKind.column,
            gap: 10,
            align: 'stretch',
            children: <KitModNode>[
              KitModNode(
                id: 'nc_hypr_clock',
                kind: KitModNodeKind.atom,
                atomId: 'clock.digital',
              ),
              KitModNode(
                id: 'nc_hypr_weather',
                kind: KitModNodeKind.atom,
                atomId: 'weather.summary',
              ),
              KitModNode(
                id: 'nc_hypr_cal',
                kind: KitModNodeKind.atom,
                atomId: 'calendar.month',
              ),
              KitModNode(
                id: 'nc_hypr_feed',
                kind: KitModNodeKind.atom,
                atomId: 'notifications.feed',
                atomOptions: <String, Object?>{
                  'showDnd': true,
                  'maxHeight': 240,
                },
              ),
            ],
          ),
        ),
      ),
      KitShellArchetype.omarchy => PresetNcPack(
        width: 336,
        placement: PresetNcPlacement.centred,
        spec: _ncSpec(
          id: id,
          label: arch.label,
          root: const KitModNode(
            id: 'nc_omarchy_col',
            kind: KitModNodeKind.column,
            gap: 8,
            align: 'stretch',
            children: <KitModNode>[
              KitModNode(
                id: 'nc_omarchy_clock',
                kind: KitModNodeKind.atom,
                atomId: 'clock.digital',
              ),
              KitModNode(id: 'nc_omarchy_div', kind: KitModNodeKind.divider),
              KitModNode(
                id: 'nc_omarchy_cal',
                kind: KitModNodeKind.atom,
                atomId: 'calendar.month',
              ),
              KitModNode(
                id: 'nc_omarchy_feed',
                kind: KitModNodeKind.atom,
                atomId: 'notifications.feed',
                atomOptions: <String, Object?>{
                  'showDnd': false,
                  'maxHeight': 220,
                },
              ),
            ],
          ),
        ),
      ),
      KitShellArchetype.clavis => PresetNcPack(
        width: 384,
        placement: PresetNcPlacement.sideDrawer,
        spec: _ncSpec(
          id: id,
          label: arch.label,
          hosts: const <KitModHost>{
            KitModHost.controlCenter,
            KitModHost.drawer,
          },
          root: const KitModNode(
            id: 'nc_clavis_col',
            kind: KitModNodeKind.column,
            gap: 10,
            align: 'stretch',
            children: <KitModNode>[
              KitModNode(
                id: 'nc_clavis_clock',
                kind: KitModNodeKind.atom,
                atomId: 'clock.digital',
              ),
              KitModNode(
                id: 'nc_clavis_weather',
                kind: KitModNodeKind.atom,
                atomId: 'weather.summary',
              ),
              KitModNode(
                id: 'nc_clavis_vitals',
                kind: KitModNodeKind.atom,
                atomId: 'vitals.strip',
              ),
              KitModNode(
                id: 'nc_clavis_feed',
                kind: KitModNodeKind.atom,
                atomId: 'notifications.feed',
                atomOptions: <String, Object?>{
                  'showDnd': true,
                  'maxHeight': 400,
                },
              ),
            ],
          ),
        ),
      ),
      KitShellArchetype.dms => PresetNcPack(
        width: 400,
        placement: PresetNcPlacement.centred,
        spec: _ncSpec(
          id: id,
          label: arch.label,
          root: const KitModNode(
            id: 'nc_dms_col',
            kind: KitModNodeKind.column,
            gap: 10,
            align: 'stretch',
            children: <KitModNode>[
              KitModNode(
                id: 'nc_dms_clock',
                kind: KitModNodeKind.atom,
                atomId: 'clock.digital',
                atomOptions: <String, Object?>{'compact': true},
              ),
              KitModNode(
                id: 'nc_dms_weather',
                kind: KitModNodeKind.atom,
                atomId: 'weather.summary',
              ),
              KitModNode(
                id: 'nc_dms_cal',
                kind: KitModNodeKind.atom,
                atomId: 'calendar.month',
              ),
              KitModNode(
                id: 'nc_dms_feed',
                kind: KitModNodeKind.atom,
                atomId: 'notifications.feed',
                atomOptions: <String, Object?>{
                  'showDnd': true,
                  'maxHeight': 320,
                },
              ),
            ],
          ),
        ),
      ),
      KitShellArchetype.macos || KitShellArchetype.denial => PresetNcPack(
        width: 368,
        placement: PresetNcPlacement.clock,
        frameless: true,
        spec: _ncSpec(
          id: id,
          label: arch.label,
          root: const KitModNode(
            id: 'nc_mac_col',
            kind: KitModNodeKind.column,
            gap: 0,
            align: 'stretch',
            children: <KitModNode>[
              KitModNode(
                id: 'nc_mac_feed',
                kind: KitModNodeKind.atom,
                atomId: 'nc.notifications_stack',
              ),
              KitModNode(
                id: 'nc_mac_widgets',
                kind: KitModNodeKind.atom,
                atomId: 'nc.widget_grid',
              ),
            ],
          ),
        ),
      ),
      _ => PresetNcPack(
        width: 368,
        placement:
            arch == KitShellArchetype.cutefish ||
                arch == KitShellArchetype.denial
            ? PresetNcPlacement.clock
            : PresetNcPlacement.centred,
        spec: _ncSpec(
          id: id,
          label: arch.label,
          root: KitModNode(
            id: 'nc_${arch.name}_col',
            kind: KitModNodeKind.column,
            gap: 10,
            align: 'stretch',
            children: <KitModNode>[
              KitModNode(
                id: 'nc_${arch.name}_clock',
                kind: KitModNodeKind.atom,
                atomId: 'clock.digital',
                atomOptions: const <String, Object?>{'compact': true},
              ),
              KitModNode(
                id: 'nc_${arch.name}_cal',
                kind: KitModNodeKind.atom,
                atomId: 'calendar.month',
              ),
              KitModNode(
                id: 'nc_${arch.name}_feed',
                kind: KitModNodeKind.atom,
                atomId: 'notifications.feed',
                atomOptions: <String, Object?>{
                  'showDnd': arch.notificationCenterShowsDnd,
                  'maxHeight': 260,
                },
              ),
            ],
          ),
        ),
      ),
    };
  }

  static KitModSpec _ncSpec({
    required String id,
    required String label,
    required KitModNode root,
    Set<KitModHost> hosts = const <KitModHost>{KitModHost.controlCenter},
    Map<String, Object?> initialState = const <String, Object?>{},
  }) => KitModSpec(
    id: id,
    name: '$label Notification Centre',
    description: 'Declarative Notification Centre layout for $label',
    icon: 'bell.fill',
    hosts: hosts,
    root: root,
    initialState: initialState,
  );

  // ── Declarative Control Centre layout builders ────────────────────────────

  static KitModNode _windowsCc() => const KitModNode(
    id: 'cc_win_root',
    kind: KitModNodeKind.column,
    gap: 12,
    align: 'stretch',
    children: <KitModNode>[
      KitModNode(
        id: 'cc_win_grid',
        kind: KitModNodeKind.grid,
        columns: 3,
        gap: 8,
        children: <KitModNode>[
          KitModNode(
            id: 'win_wifi',
            kind: KitModNodeKind.atom,
            atomId: 'wifi.toggle',
            atomOptions: <String, Object?>{'style': 'tile'},
          ),
          KitModNode(
            id: 'win_bt',
            kind: KitModNodeKind.atom,
            atomId: 'bluetooth.toggle',
            atomOptions: <String, Object?>{'style': 'tile'},
          ),
          KitModNode(
            id: 'win_focus',
            kind: KitModNodeKind.atom,
            atomId: 'focus.toggle',
            atomOptions: <String, Object?>{'style': 'tile'},
          ),
          KitModNode(
            id: 'win_night',
            kind: KitModNodeKind.atom,
            atomId: 'nightlight.toggle',
            atomOptions: <String, Object?>{'style': 'tile'},
          ),
          KitModNode(
            id: 'win_power',
            kind: KitModNodeKind.atom,
            atomId: 'powermode.toggle',
            atomOptions: <String, Object?>{'style': 'tile'},
          ),
          KitModNode(
            id: 'win_caffeine',
            kind: KitModNodeKind.atom,
            atomId: 'caffeine.toggle',
            atomOptions: <String, Object?>{'style': 'tile'},
          ),
        ],
      ),
      KitModNode(
        id: 'cc_win_sliders',
        kind: KitModNodeKind.column,
        gap: 8,
        align: 'stretch',
        children: <KitModNode>[
          KitModNode(
            id: 'win_bright',
            kind: KitModNodeKind.atom,
            atomId: 'display.slider',
          ),
          KitModNode(
            id: 'win_vol',
            kind: KitModNodeKind.atom,
            atomId: 'audio.slider',
          ),
        ],
      ),
      KitModNode(
        id: 'cc_win_media',
        kind: KitModNodeKind.card,
        bgRole: 'glass',
        padding: 10,
        radius: 10,
        align: 'stretch',
        children: <KitModNode>[
          KitModNode(
            id: 'win_media',
            kind: KitModNodeKind.atom,
            atomId: 'media.player',
          ),
        ],
      ),
      KitModNode(id: 'cc_win_div', kind: KitModNodeKind.divider),
      KitModNode(
        id: 'cc_win_footer',
        kind: KitModNodeKind.atom,
        atomId: 'power.bar',
      ),
    ],
  );

  static KitModNode _gnomeCc() => const KitModNode(
    id: 'cc_gnome_root',
    kind: KitModNodeKind.column,
    gap: 10,
    align: 'stretch',
    children: <KitModNode>[
      KitModNode(
        id: 'cc_gnome_header',
        kind: KitModNodeKind.atom,
        atomId: 'system.header',
        atomOptions: <String, Object?>{'showBattery': true, 'compact': true},
      ),
      KitModNode(
        id: 'cc_gnome_sliders',
        kind: KitModNodeKind.column,
        gap: 6,
        align: 'stretch',
        children: <KitModNode>[
          KitModNode(
            id: 'gnome_vol',
            kind: KitModNodeKind.atom,
            atomId: 'audio.slider',
          ),
          KitModNode(
            id: 'gnome_bright',
            kind: KitModNodeKind.atom,
            atomId: 'display.slider',
          ),
        ],
      ),
      KitModNode(
        id: 'cc_gnome_grid',
        kind: KitModNodeKind.grid,
        columns: 2,
        gap: 8,
        children: <KitModNode>[
          KitModNode(
            id: 'gnome_wifi',
            kind: KitModNodeKind.atom,
            atomId: 'wifi.toggle',
            atomOptions: <String, Object?>{'style': 'pill'},
          ),
          KitModNode(
            id: 'gnome_bt',
            kind: KitModNodeKind.atom,
            atomId: 'bluetooth.toggle',
            atomOptions: <String, Object?>{'style': 'pill'},
          ),
          KitModNode(
            id: 'gnome_power',
            kind: KitModNodeKind.atom,
            atomId: 'powermode.toggle',
            atomOptions: <String, Object?>{'style': 'pill'},
          ),
          KitModNode(
            id: 'gnome_night',
            kind: KitModNodeKind.atom,
            atomId: 'nightlight.toggle',
            atomOptions: <String, Object?>{'style': 'pill'},
          ),
          KitModNode(
            id: 'gnome_focus',
            kind: KitModNodeKind.atom,
            atomId: 'focus.toggle',
            atomOptions: <String, Object?>{'style': 'pill'},
          ),
          KitModNode(
            id: 'gnome_caffeine',
            kind: KitModNodeKind.atom,
            atomId: 'caffeine.toggle',
            atomOptions: <String, Object?>{'style': 'pill'},
          ),
        ],
      ),
      KitModNode(
        id: 'cc_gnome_media',
        kind: KitModNodeKind.atom,
        atomId: 'media.player',
      ),
    ],
  );

  static KitModNode _plasmaCc() => const KitModNode(
    id: 'cc_plasma_root',
    kind: KitModNodeKind.column,
    gap: 10,
    align: 'stretch',
    children: <KitModNode>[
      KitModNode(
        id: 'cc_plasma_header',
        kind: KitModNodeKind.atom,
        atomId: 'system.header',
      ),
      KitModNode(
        id: 'cc_plasma_tabs',
        kind: KitModNodeKind.tabs,
        gap: 10,
        children: <KitModNode>[
          KitModNode(
            id: 'plasma_tab_controls',
            kind: KitModNodeKind.column,
            text: 'Controls',
            gap: 10,
            align: 'stretch',
            children: <KitModNode>[
              KitModNode(
                id: 'plasma_grid',
                kind: KitModNodeKind.grid,
                columns: 2,
                gap: 8,
                children: <KitModNode>[
                  KitModNode(
                    id: 'plasma_wifi',
                    kind: KitModNodeKind.atom,
                    atomId: 'wifi.toggle',
                  ),
                  KitModNode(
                    id: 'plasma_bt',
                    kind: KitModNodeKind.atom,
                    atomId: 'bluetooth.toggle',
                  ),
                  KitModNode(
                    id: 'plasma_focus',
                    kind: KitModNodeKind.atom,
                    atomId: 'focus.toggle',
                  ),
                  KitModNode(
                    id: 'plasma_night',
                    kind: KitModNodeKind.atom,
                    atomId: 'nightlight.toggle',
                  ),
                ],
              ),
              KitModNode(
                id: 'plasma_vol',
                kind: KitModNodeKind.atom,
                atomId: 'audio.slider',
              ),
              KitModNode(
                id: 'plasma_bright',
                kind: KitModNodeKind.atom,
                atomId: 'display.slider',
              ),
              KitModNode(
                id: 'plasma_media',
                kind: KitModNodeKind.atom,
                atomId: 'media.player',
              ),
            ],
          ),
          KitModNode(
            id: 'plasma_tab_vitals',
            kind: KitModNodeKind.column,
            text: 'System',
            gap: 10,
            align: 'stretch',
            children: <KitModNode>[
              KitModNode(
                id: 'plasma_vitals',
                kind: KitModNodeKind.atom,
                atomId: 'vitals.strip',
                atomOptions: <String, Object?>{'detailed': true},
              ),
              KitModNode(
                id: 'plasma_powermode',
                kind: KitModNodeKind.atom,
                atomId: 'powermode.toggle',
              ),
              KitModNode(
                id: 'plasma_caffeine',
                kind: KitModNodeKind.atom,
                atomId: 'caffeine.toggle',
              ),
            ],
          ),
        ],
      ),
      KitModNode(
        id: 'cc_plasma_footer',
        kind: KitModNodeKind.atom,
        atomId: 'power.bar',
      ),
    ],
  );

  static KitModNode _hyprpanelCc() => const KitModNode(
    id: 'cc_hypr_root',
    kind: KitModNodeKind.column,
    gap: 10,
    align: 'stretch',
    children: <KitModNode>[
      KitModNode(
        id: 'cc_hypr_header',
        kind: KitModNodeKind.atom,
        atomId: 'system.header',
      ),
      KitModNode(
        id: 'cc_hypr_grid',
        kind: KitModNodeKind.grid,
        columns: 2,
        gap: 8,
        children: <KitModNode>[
          KitModNode(
            id: 'hypr_wifi',
            kind: KitModNodeKind.atom,
            atomId: 'wifi.toggle',
          ),
          KitModNode(
            id: 'hypr_bt',
            kind: KitModNodeKind.atom,
            atomId: 'bluetooth.toggle',
          ),
          KitModNode(
            id: 'hypr_focus',
            kind: KitModNodeKind.atom,
            atomId: 'focus.toggle',
          ),
          KitModNode(
            id: 'hypr_caffeine',
            kind: KitModNodeKind.atom,
            atomId: 'caffeine.toggle',
          ),
        ],
      ),
      KitModNode(
        id: 'cc_hypr_sliders',
        kind: KitModNodeKind.card,
        bgRole: 'glass',
        padding: 10,
        gap: 8,
        align: 'stretch',
        children: <KitModNode>[
          KitModNode(
            id: 'hypr_vol',
            kind: KitModNodeKind.atom,
            atomId: 'audio.slider',
          ),
          KitModNode(
            id: 'hypr_bright',
            kind: KitModNodeKind.atom,
            atomId: 'display.slider',
          ),
        ],
      ),
      KitModNode(
        id: 'cc_hypr_media',
        kind: KitModNodeKind.atom,
        atomId: 'media.player',
      ),
      KitModNode(
        id: 'cc_hypr_vitals',
        kind: KitModNodeKind.atom,
        atomId: 'vitals.strip',
      ),
      KitModNode(
        id: 'cc_hypr_footer',
        kind: KitModNodeKind.atom,
        atomId: 'power.bar',
      ),
    ],
  );

  static KitModNode _omarchyCc() => const KitModNode(
    id: 'cc_omarchy_root',
    kind: KitModNodeKind.column,
    gap: 8,
    align: 'stretch',
    children: <KitModNode>[
      KitModNode(
        id: 'cc_omarchy_header',
        kind: KitModNodeKind.atom,
        atomId: 'system.header',
        atomOptions: <String, Object?>{'compact': true},
      ),
      KitModNode(id: 'cc_omarchy_div1', kind: KitModNodeKind.divider),
      KitModNode(
        id: 'cc_omarchy_vitals',
        kind: KitModNodeKind.atom,
        atomId: 'vitals.strip',
      ),
      KitModNode(
        id: 'cc_omarchy_grid',
        kind: KitModNodeKind.grid,
        columns: 2,
        gap: 6,
        children: <KitModNode>[
          KitModNode(
            id: 'omarchy_wifi',
            kind: KitModNodeKind.atom,
            atomId: 'wifi.toggle',
          ),
          KitModNode(
            id: 'omarchy_bt',
            kind: KitModNodeKind.atom,
            atomId: 'bluetooth.toggle',
          ),
          KitModNode(
            id: 'omarchy_focus',
            kind: KitModNodeKind.atom,
            atomId: 'focus.toggle',
          ),
          KitModNode(
            id: 'omarchy_caffeine',
            kind: KitModNodeKind.atom,
            atomId: 'caffeine.toggle',
          ),
        ],
      ),
      KitModNode(
        id: 'omarchy_vol',
        kind: KitModNodeKind.atom,
        atomId: 'audio.slider',
      ),
      KitModNode(
        id: 'omarchy_bright',
        kind: KitModNodeKind.atom,
        atomId: 'display.slider',
      ),
      KitModNode(
        id: 'omarchy_media',
        kind: KitModNodeKind.atom,
        atomId: 'media.player',
      ),
      KitModNode(id: 'cc_omarchy_div2', kind: KitModNodeKind.divider),
      KitModNode(
        id: 'cc_omarchy_footer',
        kind: KitModNodeKind.atom,
        atomId: 'power.bar',
      ),
    ],
  );

  static KitModNode _materialCc({required bool showWeather}) => KitModNode(
    id: 'cc_material_root',
    kind: KitModNodeKind.column,
    gap: 10,
    align: 'stretch',
    children: <KitModNode>[
      const KitModNode(
        id: 'cc_m3_header',
        kind: KitModNodeKind.atom,
        atomId: 'system.header',
      ),
      const KitModNode(
        id: 'cc_m3_grid',
        kind: KitModNodeKind.grid,
        columns: 2,
        gap: 8,
        children: <KitModNode>[
          KitModNode(
            id: 'm3_wifi',
            kind: KitModNodeKind.atom,
            atomId: 'wifi.toggle',
            atomOptions: <String, Object?>{'style': 'pill'},
          ),
          KitModNode(
            id: 'm3_bt',
            kind: KitModNodeKind.atom,
            atomId: 'bluetooth.toggle',
            atomOptions: <String, Object?>{'style': 'pill'},
          ),
          KitModNode(
            id: 'm3_focus',
            kind: KitModNodeKind.atom,
            atomId: 'focus.toggle',
            atomOptions: <String, Object?>{'style': 'pill'},
          ),
          KitModNode(
            id: 'm3_night',
            kind: KitModNodeKind.atom,
            atomId: 'nightlight.toggle',
            atomOptions: <String, Object?>{'style': 'pill'},
          ),
          KitModNode(
            id: 'm3_caffeine',
            kind: KitModNodeKind.atom,
            atomId: 'caffeine.toggle',
            atomOptions: <String, Object?>{'style': 'pill'},
          ),
          KitModNode(
            id: 'm3_power',
            kind: KitModNodeKind.atom,
            atomId: 'powermode.toggle',
            atomOptions: <String, Object?>{'style': 'pill'},
          ),
        ],
      ),
      const KitModNode(
        id: 'm3_vol',
        kind: KitModNodeKind.atom,
        atomId: 'audio.slider',
      ),
      const KitModNode(
        id: 'm3_bright',
        kind: KitModNodeKind.atom,
        atomId: 'display.slider',
      ),
      const KitModNode(
        id: 'm3_media',
        kind: KitModNodeKind.atom,
        atomId: 'media.player',
      ),
      if (showWeather)
        const KitModNode(
          id: 'm3_weather',
          kind: KitModNodeKind.atom,
          atomId: 'weather.summary',
        ),
      const KitModNode(
        id: 'm3_vitals',
        kind: KitModNodeKind.atom,
        atomId: 'vitals.strip',
      ),
      const KitModNode(
        id: 'm3_footer',
        kind: KitModNodeKind.atom,
        atomId: 'power.bar',
      ),
    ],
  );

  static KitModNode _caelestiaCc() => const KitModNode(
    id: 'cc_caelestia_root',
    kind: KitModNodeKind.column,
    gap: 10,
    align: 'stretch',
    children: <KitModNode>[
      KitModNode(
        id: 'cc_caelestia_header',
        kind: KitModNodeKind.atom,
        atomId: 'system.header',
      ),
      KitModNode(
        id: 'cc_caelestia_cols',
        kind: KitModNodeKind.row,
        gap: 10,
        align: 'start',
        children: <KitModNode>[
          KitModNode(
            id: 'caelestia_left',
            kind: KitModNodeKind.column,
            flex: 6,
            gap: 8,
            align: 'stretch',
            children: <KitModNode>[
              KitModNode(
                id: 'caelestia_grid',
                kind: KitModNodeKind.grid,
                columns: 2,
                gap: 6,
                children: <KitModNode>[
                  KitModNode(
                    id: 'cael_wifi',
                    kind: KitModNodeKind.atom,
                    atomId: 'wifi.toggle',
                  ),
                  KitModNode(
                    id: 'cael_bt',
                    kind: KitModNodeKind.atom,
                    atomId: 'bluetooth.toggle',
                  ),
                  KitModNode(
                    id: 'cael_focus',
                    kind: KitModNodeKind.atom,
                    atomId: 'focus.toggle',
                  ),
                  KitModNode(
                    id: 'cael_caffeine',
                    kind: KitModNodeKind.atom,
                    atomId: 'caffeine.toggle',
                  ),
                ],
              ),
              KitModNode(
                id: 'cael_vol',
                kind: KitModNodeKind.atom,
                atomId: 'audio.slider',
              ),
              KitModNode(
                id: 'cael_bright',
                kind: KitModNodeKind.atom,
                atomId: 'display.slider',
              ),
              KitModNode(
                id: 'cael_media',
                kind: KitModNodeKind.atom,
                atomId: 'media.player',
              ),
            ],
          ),
          KitModNode(
            id: 'caelestia_right',
            kind: KitModNodeKind.column,
            flex: 5,
            gap: 8,
            align: 'stretch',
            children: <KitModNode>[
              KitModNode(
                id: 'cael_vitals',
                kind: KitModNodeKind.atom,
                atomId: 'vitals.strip',
                atomOptions: <String, Object?>{'detailed': true},
              ),
              KitModNode(
                id: 'cael_weather',
                kind: KitModNodeKind.atom,
                atomId: 'weather.summary',
              ),
              KitModNode(
                id: 'cael_cal',
                kind: KitModNodeKind.atom,
                atomId: 'calendar.month',
              ),
            ],
          ),
        ],
      ),
      KitModNode(
        id: 'cc_caelestia_footer',
        kind: KitModNodeKind.atom,
        atomId: 'power.bar',
      ),
    ],
  );

  static KitModNode _axshellCc() => const KitModNode(
    id: 'cc_ax_root',
    kind: KitModNodeKind.column,
    gap: 10,
    align: 'stretch',
    children: <KitModNode>[
      KitModNode(
        id: 'cc_ax_header',
        kind: KitModNodeKind.atom,
        atomId: 'system.header',
      ),
      KitModNode(
        id: 'cc_ax_tabs',
        kind: KitModNodeKind.tabs,
        gap: 10,
        children: <KitModNode>[
          KitModNode(
            id: 'ax_tab_quick',
            kind: KitModNodeKind.column,
            text: 'Controls',
            gap: 8,
            align: 'stretch',
            children: <KitModNode>[
              KitModNode(
                id: 'ax_grid',
                kind: KitModNodeKind.grid,
                columns: 2,
                gap: 8,
                children: <KitModNode>[
                  KitModNode(
                    id: 'ax_wifi',
                    kind: KitModNodeKind.atom,
                    atomId: 'wifi.toggle',
                  ),
                  KitModNode(
                    id: 'ax_bt',
                    kind: KitModNodeKind.atom,
                    atomId: 'bluetooth.toggle',
                  ),
                  KitModNode(
                    id: 'ax_focus',
                    kind: KitModNodeKind.atom,
                    atomId: 'focus.toggle',
                  ),
                  KitModNode(
                    id: 'ax_caffeine',
                    kind: KitModNodeKind.atom,
                    atomId: 'caffeine.toggle',
                  ),
                ],
              ),
              KitModNode(
                id: 'ax_vol',
                kind: KitModNodeKind.atom,
                atomId: 'audio.slider',
              ),
              KitModNode(
                id: 'ax_bright',
                kind: KitModNodeKind.atom,
                atomId: 'display.slider',
              ),
            ],
          ),
          KitModNode(
            id: 'ax_tab_media',
            kind: KitModNodeKind.column,
            text: 'Media & Stats',
            gap: 8,
            align: 'stretch',
            children: <KitModNode>[
              KitModNode(
                id: 'ax_media',
                kind: KitModNodeKind.atom,
                atomId: 'media.player',
              ),
              KitModNode(
                id: 'ax_vitals',
                kind: KitModNodeKind.atom,
                atomId: 'vitals.strip',
                atomOptions: <String, Object?>{'detailed': true},
              ),
              KitModNode(
                id: 'ax_weather',
                kind: KitModNodeKind.atom,
                atomId: 'weather.summary',
              ),
            ],
          ),
          KitModNode(
            id: 'ax_tab_cal',
            kind: KitModNodeKind.column,
            text: 'Calendar',
            gap: 8,
            align: 'stretch',
            children: <KitModNode>[
              KitModNode(
                id: 'ax_cal',
                kind: KitModNodeKind.atom,
                atomId: 'calendar.month',
              ),
            ],
          ),
        ],
      ),
      KitModNode(
        id: 'cc_ax_footer',
        kind: KitModNodeKind.atom,
        atomId: 'power.bar',
      ),
    ],
  );

  static KitModNode _clavisCc() => const KitModNode(
    id: 'cc_clavis_root',
    kind: KitModNodeKind.column,
    gap: 10,
    align: 'stretch',
    children: <KitModNode>[
      KitModNode(
        id: 'cc_clavis_header',
        kind: KitModNodeKind.atom,
        atomId: 'system.header',
      ),
      KitModNode(
        id: 'cc_clavis_grid',
        kind: KitModNodeKind.grid,
        columns: 2,
        gap: 8,
        children: <KitModNode>[
          KitModNode(
            id: 'clavis_wifi',
            kind: KitModNodeKind.atom,
            atomId: 'wifi.toggle',
            atomOptions: <String, Object?>{'style': 'pill'},
          ),
          KitModNode(
            id: 'clavis_bt',
            kind: KitModNodeKind.atom,
            atomId: 'bluetooth.toggle',
            atomOptions: <String, Object?>{'style': 'pill'},
          ),
          KitModNode(
            id: 'clavis_focus',
            kind: KitModNodeKind.atom,
            atomId: 'focus.toggle',
            atomOptions: <String, Object?>{'style': 'pill'},
          ),
          KitModNode(
            id: 'clavis_night',
            kind: KitModNodeKind.atom,
            atomId: 'nightlight.toggle',
            atomOptions: <String, Object?>{'style': 'pill'},
          ),
          KitModNode(
            id: 'clavis_caffeine',
            kind: KitModNodeKind.atom,
            atomId: 'caffeine.toggle',
            atomOptions: <String, Object?>{'style': 'pill'},
          ),
          KitModNode(
            id: 'clavis_power',
            kind: KitModNodeKind.atom,
            atomId: 'powermode.toggle',
            atomOptions: <String, Object?>{'style': 'pill'},
          ),
        ],
      ),
      KitModNode(
        id: 'cc_clavis_sliders',
        kind: KitModNodeKind.card,
        bgRole: 'glass',
        padding: 10,
        gap: 8,
        radius: 12,
        align: 'stretch',
        children: <KitModNode>[
          KitModNode(
            id: 'clavis_vol',
            kind: KitModNodeKind.atom,
            atomId: 'audio.slider',
          ),
          KitModNode(
            id: 'clavis_bright',
            kind: KitModNodeKind.atom,
            atomId: 'display.slider',
          ),
        ],
      ),
      KitModNode(
        id: 'clavis_media',
        kind: KitModNodeKind.atom,
        atomId: 'media.player',
      ),
      KitModNode(
        id: 'clavis_vitals',
        kind: KitModNodeKind.atom,
        atomId: 'vitals.strip',
      ),
      KitModNode(
        id: 'cc_clavis_footer',
        kind: KitModNodeKind.atom,
        atomId: 'power.bar',
      ),
    ],
  );

  static KitModNode _dmsCc() => const KitModNode(
    id: 'cc_dms_root',
    kind: KitModNodeKind.column,
    gap: 10,
    align: 'stretch',
    children: <KitModNode>[
      KitModNode(
        id: 'cc_dms_header',
        kind: KitModNodeKind.atom,
        atomId: 'system.header',
      ),
      KitModNode(
        id: 'cc_dms_cols',
        kind: KitModNodeKind.row,
        gap: 10,
        align: 'start',
        children: <KitModNode>[
          KitModNode(
            id: 'dms_left',
            kind: KitModNodeKind.column,
            flex: 6,
            gap: 8,
            align: 'stretch',
            children: <KitModNode>[
              KitModNode(
                id: 'dms_grid',
                kind: KitModNodeKind.grid,
                columns: 2,
                gap: 6,
                children: <KitModNode>[
                  KitModNode(
                    id: 'dms_wifi',
                    kind: KitModNodeKind.atom,
                    atomId: 'wifi.toggle',
                  ),
                  KitModNode(
                    id: 'dms_bt',
                    kind: KitModNodeKind.atom,
                    atomId: 'bluetooth.toggle',
                  ),
                  KitModNode(
                    id: 'dms_focus',
                    kind: KitModNodeKind.atom,
                    atomId: 'focus.toggle',
                  ),
                  KitModNode(
                    id: 'dms_caffeine',
                    kind: KitModNodeKind.atom,
                    atomId: 'caffeine.toggle',
                  ),
                ],
              ),
              KitModNode(
                id: 'dms_vol',
                kind: KitModNodeKind.atom,
                atomId: 'audio.slider',
              ),
              KitModNode(
                id: 'dms_bright',
                kind: KitModNodeKind.atom,
                atomId: 'display.slider',
              ),
            ],
          ),
          KitModNode(
            id: 'dms_right',
            kind: KitModNodeKind.column,
            flex: 5,
            gap: 8,
            align: 'stretch',
            children: <KitModNode>[
              KitModNode(
                id: 'dms_weather',
                kind: KitModNodeKind.atom,
                atomId: 'weather.summary',
              ),
              KitModNode(
                id: 'dms_powermode',
                kind: KitModNodeKind.atom,
                atomId: 'powermode.toggle',
              ),
              KitModNode(
                id: 'dms_night',
                kind: KitModNodeKind.atom,
                atomId: 'nightlight.toggle',
              ),
            ],
          ),
        ],
      ),
      KitModNode(
        id: 'dms_vitals',
        kind: KitModNodeKind.atom,
        atomId: 'vitals.strip',
        atomOptions: <String, Object?>{'detailed': true},
      ),
      KitModNode(
        id: 'dms_media',
        kind: KitModNodeKind.atom,
        atomId: 'media.player',
      ),
      KitModNode(
        id: 'cc_dms_footer',
        kind: KitModNodeKind.atom,
        atomId: 'power.bar',
      ),
    ],
  );

  static KitModNode _desktopCc() => const KitModNode(
    id: 'cc_desktop_root',
    kind: KitModNodeKind.column,
    gap: 10,
    align: 'stretch',
    children: <KitModNode>[
      KitModNode(
        id: 'cc_desk_header',
        kind: KitModNodeKind.atom,
        atomId: 'system.header',
      ),
      KitModNode(
        id: 'cc_desk_grid',
        kind: KitModNodeKind.grid,
        columns: 2,
        gap: 8,
        children: <KitModNode>[
          KitModNode(
            id: 'desk_wifi',
            kind: KitModNodeKind.atom,
            atomId: 'wifi.toggle',
          ),
          KitModNode(
            id: 'desk_bt',
            kind: KitModNodeKind.atom,
            atomId: 'bluetooth.toggle',
          ),
          KitModNode(
            id: 'desk_focus',
            kind: KitModNodeKind.atom,
            atomId: 'focus.toggle',
          ),
          KitModNode(
            id: 'desk_night',
            kind: KitModNodeKind.atom,
            atomId: 'nightlight.toggle',
          ),
          KitModNode(
            id: 'desk_caffeine',
            kind: KitModNodeKind.atom,
            atomId: 'caffeine.toggle',
          ),
          KitModNode(
            id: 'desk_power',
            kind: KitModNodeKind.atom,
            atomId: 'powermode.toggle',
          ),
        ],
      ),
      KitModNode(
        id: 'desk_vol',
        kind: KitModNodeKind.atom,
        atomId: 'audio.slider',
      ),
      KitModNode(
        id: 'desk_bright',
        kind: KitModNodeKind.atom,
        atomId: 'display.slider',
      ),
      KitModNode(
        id: 'desk_media',
        kind: KitModNodeKind.atom,
        atomId: 'media.player',
      ),
      KitModNode(
        id: 'desk_footer',
        kind: KitModNodeKind.atom,
        atomId: 'power.bar',
      ),
    ],
  );

  /// Default frameless macOS / Denial Control Centre backed by the first-class
  /// interactive `cc.tile_grid` container atom (preserving exact Tahoe glass
  /// capsules, wiggle edit mode, Control Gallery, and in-place subpage morphs,
  /// while letting users compose custom modules above/below or unpack tiles).
  static KitModNode _macTileGridCc() => const KitModNode(
    id: 'cc_mac_root',
    kind: KitModNodeKind.column,
    gap: 8,
    align: 'stretch',
    children: <KitModNode>[
      KitModNode(
        id: 'cc_mac_tile_grid',
        kind: KitModNodeKind.atom,
        atomId: 'cc.tile_grid',
      ),
    ],
  );

  /// Fully unpacked atomic macOS Control Centre blueprint for users who prefer
  /// to edit individual connectivity, slider, and media nodes directly.
  static KitModSpec macAtomicControlCenter() => KitModSpec(
    id: controlCenterModuleId(KitShellArchetype.macos),
    name: 'macOS Atomic Control Centre',
    description: 'Unpacked declarative macOS Control Centre tiles',
    icon: 'slider.horizontal.3',
    hosts: const <KitModHost>{KitModHost.controlCenter},
    root: _macCloneCc(),
  );

  static KitModNode _macCloneCc() => const KitModNode(
    id: 'cc_mac_root',
    kind: KitModNodeKind.column,
    gap: 10,
    align: 'stretch',
    children: <KitModNode>[
      KitModNode(
        id: 'mac_top_row',
        kind: KitModNodeKind.grid,
        columns: 2,
        gap: 10,
        children: <KitModNode>[
          KitModNode(
            id: 'mac_conn_card',
            kind: KitModNodeKind.card,
            bgRole: 'glass',
            padding: 10,
            gap: 8,
            align: 'stretch',
            children: <KitModNode>[
              KitModNode(
                id: 'mac_wifi',
                kind: KitModNodeKind.atom,
                atomId: 'wifi.toggle',
              ),
              KitModNode(
                id: 'mac_bt',
                kind: KitModNodeKind.atom,
                atomId: 'bluetooth.toggle',
              ),
            ],
          ),
          KitModNode(
            id: 'mac_right_col',
            kind: KitModNodeKind.column,
            gap: 8,
            align: 'stretch',
            children: <KitModNode>[
              KitModNode(
                id: 'mac_focus',
                kind: KitModNodeKind.atom,
                atomId: 'focus.toggle',
              ),
              KitModNode(
                id: 'mac_caffeine',
                kind: KitModNodeKind.atom,
                atomId: 'caffeine.toggle',
              ),
            ],
          ),
        ],
      ),
      KitModNode(
        id: 'mac_display',
        kind: KitModNodeKind.card,
        bgRole: 'glass',
        padding: 10,
        children: <KitModNode>[
          KitModNode(
            id: 'mac_bright',
            kind: KitModNodeKind.atom,
            atomId: 'display.slider',
          ),
        ],
      ),
      KitModNode(
        id: 'mac_sound',
        kind: KitModNodeKind.card,
        bgRole: 'glass',
        padding: 10,
        children: <KitModNode>[
          KitModNode(
            id: 'mac_vol',
            kind: KitModNodeKind.atom,
            atomId: 'audio.slider',
          ),
        ],
      ),
      KitModNode(
        id: 'mac_media',
        kind: KitModNodeKind.atom,
        atomId: 'media.player',
      ),
    ],
  );
}
