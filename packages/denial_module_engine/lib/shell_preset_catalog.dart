/// Built-in reference preset definitions and legacy migration tables for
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
  'start': <String>['system', 'app'],
  'center': <String>['island'],
  'end': <String>['status', 'clock'],
};

/// Shared solid strip bar overlay used by GNOME, COSMIC, Noctalia, and HyprPanel.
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

ShellPreset _refPreset(
  String id,
  String label, {
  Map<String, Object?> bar = const <String, Object?>{},
  Map<String, Object?> dock = kShellPresetDefaultDock,
  String barMode = 'shown',
  bool? dockVisible = true,
}) => ShellPreset(
  id: id,
  label: label,
  look: id,
  bar: shellPresetBarWith(bar),
  dock: dock,
  barMode: barMode,
  dockVisible: dockVisible,
  group: ShellPresetGroup.reference,
);

final ShellPreset kPresetNoctalia = _refPreset(
  'noctalia',
  'Noctalia style',
  dockVisible: false,
  bar: <String, Object?>{
    ...kShellPresetSolidStrip,
    'shape': 'floating',
    'barHeight': 34,
    'edgeMargin': 6,
    'endInset': 48,
    'contentPadding': 10,
    'partGap': 6,
    'partPill': 'none',
    'concaveEdge': false,
    'cornerRadius': 12,
    'workspaceStyle': 'numbers',
    'trayFold': 'hover',
    'start': <String>['system', 'workspaces'],
    'center': <String>['clock'],
    'end': <String>['status'],
  },
  dock: const <String, Object?>{
    'leading': <String>[],
    'trailing': <String>['dock.stacks', 'dock.trash'],
    'shape': 'floating',
    'align': 'packed',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

final ShellPreset kPresetMaterial = _refPreset(
  'material',
  'Material style',
  dockVisible: false,
  bar: const <String, Object?>{
    'shape': 'floating',
    'ground': 'plate',
    'groundOpacity': 1,
    'groundTint': 'panel',
    'barHeight': 38,
    'edgeMargin': 4,
    'endInset': 6,
    'contentPadding': 8,
    'partGap': 4,
    'partPill': 'uniform',
    'cornerRadius': 16,
    'workspacePlacement': 'leading',
    'trayFold': 'hover',
    'start': <String>['system', 'workspaces', 'app'],
    'center': <String>['clock'],
    'end': <String>['status'],
  },
);

final ShellPreset kPresetHyprpanel = _refPreset(
  'hyprpanel',
  'HyprPanel style',
  dockVisible: false,
  bar: <String, Object?>{
    ...kShellPresetSolidStrip,
    'endInset': 4,
    'contentPadding': 6,
    'partGap': 5,
    'partPill': 'split',
    'workspaceStyle': 'numbers',
    'trayFold': 'hover',
    'start': <String>['system', 'workspaces', 'app'],
    'center': <String>[],
    'end': <String>['status', 'clock'],
  },
);

final ShellPreset kPresetCaelestia = _refPreset(
  'caelestia',
  'Caelestia style',
  dockVisible: false,
  bar: <String, Object?>{
    ...kShellPresetSolidStrip,
    'barSide': 'left',
    'barHeight': 38,
    'endInset': 0,
    'contentPadding': 6,
    'partGap': 6,
    'partPill': 'uniform',
    'concaveEdge': true,
    'cornerRadius': 0,
    'workspaceStyle': 'dots',
    'trayFold': 'hover',
    'start': <String>['system', 'workspaces'],
    'center': <String>['clock'],
    'end': <String>['status'],
  },
);

final ShellPreset kPresetAxShell = _refPreset(
  'axshell',
  'Ambxst style',
  dockVisible: false,
  bar: const <String, Object?>{
    'shape': 'islands',
    'ground': 'plate',
    'groundOpacity': 1,
    'groundTint': 'panel',
    'edgeMargin': 8,
    'endInset': 8,
    'contentPadding': 6,
    'partGap': 4,
    'cornerRadius': 16,
    'islandNotch': true,
    'workspacePlacement': 'leading',
    'trayFold': 'floatingBar',
    'start': <String>['system', 'separator', 'workspaces'],
    'center': <String>['island'],
    'end': <String>['status', 'separator', 'clock'],
  },
);

final ShellPreset kPresetClavis = _refPreset(
  'clavis',
  'Clavis style',
  dockVisible: true,
  bar: const <String, Object?>{
    'shape': 'strip',
    'ground': 'none',
    'groundTint': 'wallpaper',
    'barHeight': 36,
    'edgeMargin': 6,
    'endInset': 6,
    'contentPadding': 6,
    'partGap': 6,
    'cornerRadius': 10,
    'partPill': 'none',
    'workspaceStyle': 'numbers',
    'workspacePlacement': 'leading',
    'trayFold': 'hover',
    'start': <String>['system', 'workspaces', 'app'],
    'center': <String>['clock'],
    'end': <String>['media', 'status'],
  },
  dock: const <String, Object?>{
    'leading': <String>['dock.launcher'],
    'trailing': <String>['dock.stacks', 'dock.trash'],
    'shape': 'floating',
    'align': 'packed',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

final ShellPreset kPresetDms = _refPreset(
  'dms',
  'DMS style',
  dockVisible: true,
  bar: const <String, Object?>{
    'shape': 'floating',
    'ground': 'plate',
    'groundOpacity': 0.82,
    'groundTint': 'panel',
    'barHeight': 34,
    'edgeMargin': 6,
    'endInset': 10,
    'contentPadding': 8,
    'partGap': 6,
    'partPill': 'uniform',
    'concaveEdge': false,
    'cornerRadius': 16,
    'workspaceStyle': 'dots',
    'workspacePlacement': 'leading',
    'trayFold': 'hover',
    'start': <String>['system', 'workspaces'],
    'center': <String>['clock', 'media'],
    'end': <String>['vitals', 'status'],
  },
  dock: const <String, Object?>{
    'leading': <String>['dock.launcher'],
    'trailing': <String>['dock.stacks', 'dock.trash'],
    'shape': 'floating',
    'align': 'packed',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

final ShellPreset kPresetPlasma = _refPreset(
  'plasma',
  'Plasma style',
  barMode: 'hidden',
  bar: const <String, Object?>{'trayFold': 'labeledDrawer'},
  dock: const <String, Object?>{
    'leading': <String>['dock.launcher', 'workspaces'],
    'trailing': <String>['status.tray', 'status', 'clock'],
    'shape': 'bar',
    'align': 'start',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

final ShellPreset kPresetGnome = _refPreset(
  'gnome',
  'GNOME style',
  bar: <String, Object?>{
    ...kShellPresetSolidStrip,
    'trayFold': 'labeledDrawer',
    'start': <String>['workspaces'],
    'center': <String>['clock'],
    'end': <String>['status'],
  },
  dock: const <String, Object?>{
    'leading': <String>[],
    'trailing': <String>['dock.divider', 'dock.launcher'],
    'shape': 'floating',
    'align': 'packed',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

final ShellPreset kPresetCosmic = _refPreset(
  'cosmic',
  'COSMIC style',
  bar: <String, Object?>{
    ...kShellPresetSolidStrip,
    'barHeight': 32,
    'cornerRadius': 0,
    'trayFold': 'labeledDrawer',
    'start': <String>['workspaces', 'app'],
    'center': <String>['clock'],
    'end': <String>['status'],
  },
  dock: const <String, Object?>{
    'leading': <String>['dock.launcher'],
    'trailing': <String>['dock.trash'],
    'shape': 'floating',
    'align': 'packed',
    'visibility': 'always',
    'showMinimizedWindows': false,
  },
);

final ShellPreset kPresetCutefish = _refPreset(
  'cutefish',
  'Cutefish style',
  bar: const <String, Object?>{
    'shape': 'strip',
    'ground': 'none',
    'groundTint': 'wallpaper',
    'endInset': 4,
    'contentPadding': 6,
    'cornerRadius': 14,
    'workspacePlacement': 'hidden',
    'trayFold': 'inline',
    'start': <String>['app'],
    'center': <String>[],
    'end': <String>['status', 'clock'],
  },
  dock: const <String, Object?>{
    'leading': <String>['dock.launcher'],
    'trailing': <String>['dock.trash'],
    'shape': 'floating',
    'align': 'packed',
    'visibility': 'always',
    'showMinimizedWindows': true,
  },
);

/// Legacy shipped values from earlier builds used when migrating pre-diff full
/// snapshots so genuine user edits survive while obsolete defaults upgrade.
const Map<String, Map<String, Object?>> kShellPresetLegacyDefaults =
    <String, Map<String, Object?>>{
      'omarchy': <String, Object?>{
        'look': 'terminal',
        'bar': <String, Object?>{
          'endInset': 0,
          'barHeight': null,
          'center': <String>['clock'],
        },
      },
      'windows': <String, Object?>{
        'dock': <String, Object?>{
          'leading': <String>['dock.launcher'],
          'trailing': <String>['status.tray', 'status', 'clock'],
        },
      },
      'noctalia': <String, Object?>{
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
      'hyprpanel': <String, Object?>{
        'bar': <String, Object?>{
          'endInset': 0,
          'contentPadding': 8,
          'partGap': 6,
          'partPill': 'none',
          'center': <String>['clock'],
          'end': <String>['status'],
        },
      },
      'caelestia': <String, Object?>{
        'bar': <String, Object?>{
          'barSide': 'auto',
          'barHeight': 34,
          'endInset': 8,
          'partGap': 5,
          'cornerRadius': 16,
        },
      },
      'cutefish': <String, Object?>{
        'bar': <String, Object?>{
          'start': <String>['system', 'app'],
        },
      },
      'axshell': <String, Object?>{
        'bar': <String, Object?>{
          'partGap': 6,
          'islandNotch': false,
          'start': <String>['system', 'workspaces'],
          'end': <String>['status', 'clock'],
        },
      },
      'cosmic': <String, Object?>{
        'bar': <String, Object?>{'barHeight': null, 'cornerRadius': 14},
      },
    };
