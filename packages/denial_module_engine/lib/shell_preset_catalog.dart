/// Shared default layout maps and helpers for [ShellPreset] and standalone
/// native desktop pack plugins.
library;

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

/// Returns an unmodifiable bar layout map formed by applying [changes] over
/// [kShellPresetDefaultBar].
Map<String, Object?> shellPresetBarWith(Map<String, Object?> changes) =>
    Map<String, Object?>.unmodifiable(<String, Object?>{
      ...kShellPresetDefaultBar,
      ...changes,
    });
