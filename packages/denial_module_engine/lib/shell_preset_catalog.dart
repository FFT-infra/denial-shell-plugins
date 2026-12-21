/// Built-in flagship profile definitions and legacy migration tables for
/// [ShellPreset].
library;

import 'shell_preset.dart';

/// Default floating dock layout shared by presets that do not customize dock zones.
const Map<String, Object?> kShellPresetDefaultDock = <String, Object?>{
  'leading': <String>['dock.launcher'],
  'trailing': <String>['dock.stacks', 'dock.trash'],
  'shape': 'floating',
  'align': 'packed',
  'visibility': 'always',
  'showMinimizedWindows': true,
};

/// Default bar layout keys ensuring every preset defines an identical key set.
const Map<String, Object?> kShellPresetDefaultBar = <String, Object?>{
  'shape': 'strip',
  'barSide': 'auto',
  'cap': 'round',
  'ground': 'none',
  'groundOpacity': 0.55,
  'groundTint': 'wallpaper',
  'borderWidth': 0,
  'borderColour': 'ink',
  'textScale': 1,
  'partGap': 6,
  'edgeMargin': 6,
  'endInset': null,
  'contentPadding': 0,
  'cornerRadius': 14,
  'partPill': 'none',
  'barHeight': null,
  'clockCustomFormat': null,
  'concaveEdge': false,
  'islandNotch': false,
  'workspaceStyle': 'dots',
  'workspacePlacement': 'island',
  'collapseItems': false,
  'trayFold': 'inline',
  'trayChevronStyle': 'followPreset',
  'trayPopoutOnAttention': false,
  'trayShowDivider': false,
  'trayHighlightHidden': false,
  'trayCollapseBuiltinStatus': false,
  'volumeVisibility': 'always',
  'mediaVisibility': 'always',
  'systemMenuIcon': 'auto',
  'start': <String>['system', 'app'],
  'center': <String>['island'],
  'end': <String>['status', 'clock'],
};

/// Shared solid strip bar overlay used by floating capsule / pill profiles.
const Map<String, Object?> kShellPresetSolidStrip = <String, Object?>{
  'ground': 'plate',
  'groundOpacity': 1,
  'groundTint': 'panel',
  'endInset': 0,
  'contentPadding': 8,
  'workspacePlacement': 'leading',
};

Map<String, Object?> shellPresetBarWith(Map<String, Object?> changes) =>
    Map<String, Object?>.unmodifiable(<String, Object?>{
      ...kShellPresetDefaultBar,
      ...changes,
    });

/// Curated Profile 2: Floating Capsule (Noctalia frosted floating pill bar
/// with app title, telemetry vitals, subtle rounded corners, and Dock off).
final ShellPreset kPresetCapsule = ShellPreset(
  id: 'capsule',
  label: 'Floating Capsule',
  look: 'noctalia',
  dockVisible: false,
  bar: shellPresetBarWith(const <String, Object?>{
    'shape': 'floating',
    'ground': 'glass',
    'groundOpacity': 0.72,
    'groundTint': 'panel',
    'barHeight': 34,
    'edgeMargin': 6,
    'endInset': 24,
    'contentPadding': 10,
    'partGap': 6,
    'partPill': 'uniform',
    'concaveEdge': false,
    'cornerRadius': 16,
    'workspaceStyle': 'dots',
    'workspacePlacement': 'leading',
    'trayFold': 'hover',
    'systemMenuIcon': 'spark',
    'start': <String>['system', 'workspaces', 'app'],
    'center': <String>['clock'],
    'end': <String>['vitals', 'status'],
  }),
  dock: const <String, Object?>{
    'leading': <String>[],
    'trailing': <String>['dock.stacks', 'dock.trash'],
    'shape': 'floating',
    'align': 'packed',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

/// Curated Profile 3: Dux Shell (1:1 source translation of dux-shell / DMS
/// `DBar` independent dark frosted pills, `ControlCenter`, `DDash`, `PowerMenu`,
/// `Notepad`, `ProcessList`, and yellow-to-cyan gradient focus border).
final ShellPreset kPresetMaterial = ShellPreset(
  id: 'material',
  label: 'Dux Shell',
  look: 'dms',
  dockVisible: false,
  bar: shellPresetBarWith(const <String, Object?>{
    'shape': 'islands',
    'ground': 'glass',
    'groundOpacity': 0.80,
    'groundTint': 'panel',
    'barHeight': 34,
    'edgeMargin': 6,
    'endInset': 10,
    'contentPadding': 8,
    'partGap': 6,
    'partPill': 'uniform',
    'concaveEdge': false,
    'cornerRadius': 18,
    'clockCustomFormat': 'HH:mm:ss  EEEE dd MM月 yyyy',
    'workspaceStyle': 'dots',
    'workspacePlacement': 'leading',
    'trayFold': 'hover',
    'systemMenuIcon': 'power',
    'start': <String>['system', 'workspaces', 'app'],
    'center': <String>['clock', 'media'],
    'end': <String>['vitals', 'status'],
  }),
  dock: const <String, Object?>{
    'leading': <String>['dock.launcher'],
    'trailing': <String>['dock.stacks', 'dock.trash'],
    'shape': 'floating',
    'align': 'packed',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

/// Curated Profile 5: Omarchy (sharp 26px monochrome tiling bar with centered
/// clock + indicators, CPU/RAM + status modules, zero-radius Control Centre,
/// and Dock off).
final ShellPreset kPresetOmarchy = ShellPreset(
  id: 'omarchy',
  label: 'Omarchy',
  look: 'omarchy',
  dockVisible: false,
  bar: shellPresetBarWith(const <String, Object?>{
    'ground': 'plate',
    'groundOpacity': 1,
    'groundTint': 'panel',
    'endInset': 8,
    'contentPadding': 8,
    'barHeight': 26,
    'cornerRadius': 0,
    'clockCustomFormat': 'EEEE HH:mm',
    'workspaceStyle': 'numbers',
    'workspacePlacement': 'leading',
    'trayFold': 'hover',
    'systemMenuIcon': 'terminal',
    'start': <String>['system', 'workspaces'],
    'center': <String>['clock', 'indicators'],
    'end': <String>['vitals', 'status'],
  }),
  dock: const <String, Object?>{
    'leading': <String>[],
    'trailing': <String>['dock.stacks', 'dock.trash'],
    'shape': 'floating',
    'align': 'packed',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

/// Curated Profile: GNOME Shell Adwaita (pure black top bar, pill Activities
/// workspace indicator, centered clock with dual-pane notifications/calendar,
/// clean floating bottom Dash).
final ShellPreset kPresetGnome = ShellPreset(
  id: 'gnome',
  label: 'GNOME Adwaita',
  look: 'gnome',
  dockVisible: true,
  bar: shellPresetBarWith(<String, Object?>{
    ...kShellPresetSolidStrip,
    'barHeight': 32,
    'cornerRadius': 0,
    'workspaceStyle': 'dots',
    'trayFold': 'labeledDrawer',
    'start': <String>['workspaces'],
    'center': <String>['clock'],
    'end': <String>['status'],
  }),
  dock: const <String, Object?>{
    'leading': <String>[],
    'trailing': <String>['dock.divider', 'dock.launcher'],
    'shape': 'floating',
    'align': 'packed',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

/// Curated Profile: KDE Plasma 6 Breeze (authentic 48px floating bottom Breeze
/// panel with left-aligned launcher, workspaces, task icons, tray chevron, and
/// clock, paired with Breeze circular-button window frame).
final ShellPreset kPresetPlasma = ShellPreset(
  id: 'plasma',
  label: 'KDE Plasma Breeze',
  look: 'plasma',
  barMode: 'hidden',
  dockVisible: true,
  bar: shellPresetBarWith(const <String, Object?>{
    'collapseItems': true,
    'trayFold': 'labeledDrawer',
  }),
  dock: const <String, Object?>{
    'leading': <String>['dock.launcher', 'workspaces'],
    'trailing': <String>['status.tray', 'status', 'clock'],
    'shape': 'floating',
    'align': 'start',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

/// Curated Profile: Pop!_OS COSMIC (frosted charcoal top panel with signature
/// teal Active Hint borders, Workspaces/App pills, centered clock, and floating
/// bottom COSMIC dock).
final ShellPreset kPresetCosmic = ShellPreset(
  id: 'cosmic',
  label: 'COSMIC Desktop',
  look: 'cosmic',
  dockVisible: true,
  bar: shellPresetBarWith(const <String, Object?>{
    'shape': 'strip',
    'ground': 'glass',
    'groundOpacity': 0.80,
    'groundTint': 'panel',
    'barHeight': 30,
    'cornerRadius': 0,
    'workspaceStyle': 'numbers',
    'workspacePlacement': 'leading',
    'trayFold': 'labeledDrawer',
    'start': <String>['workspaces', 'app'],
    'center': <String>['clock'],
    'end': <String>['status'],
  }),
  dock: const <String, Object?>{
    'leading': <String>['dock.launcher'],
    'trailing': <String>['dock.trash'],
    'shape': 'floating',
    'align': 'packed',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

/// Legacy shipped values from earlier builds used when migrating pre-diff full
/// snapshots so genuine user edits survive while obsolete defaults upgrade.
const Map<String, Map<String, Object?>> kShellPresetLegacyDefaults =
    <String, Map<String, Object?>>{
      'taskbar': <String, Object?>{
        'dock': <String, Object?>{
          'leading': <String>['dock.launcher'],
          'trailing': <String>['status.tray', 'status', 'clock'],
        },
      },
      'capsule': <String, Object?>{
        'bar': <String, Object?>{
          'shape': 'strip',
          'barHeight': null,
          'edgeMargin': 0,
          'endInset': 0,
          'contentPadding': 8,
          'partGap': 6,
          'partPill': 'none',
          'concaveEdge': false,
          'cornerRadius': 14,
          'workspaceStyle': 'dots',
        },
        'dock': <String, Object?>{
          'leading': <String>['dock.launcher'],
        },
      },
      'material': <String, Object?>{
        'bar': <String, Object?>{
          'barHeight': null,
          'contentPadding': 6,
          'partGap': 6,
          'partPill': 'none',
        },
      },
    };
