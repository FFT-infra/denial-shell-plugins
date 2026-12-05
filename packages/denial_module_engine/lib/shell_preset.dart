/// A whole arrangement of the shell under one name: the look every panel
/// takes, how the top bar is laid out, how much of itself the bar draws and
/// what the dock holds at its two ends. Plain data, so a new preset is one
/// more constant here.
///
/// [bar] holds the top bar's layout settings under the keys its own
/// preferences file uses, and [dock] the dock's layout under its keys.
/// Applying a preset writes those keys and leaves every other setting alone,
/// such as which status items show or which applications are pinned. Each
/// built-in preset also declares whether the dock shows via [dockVisible],
/// while user edits to the dock switch are remembered per preset.
///
/// A preset the user made is the same data, kept in the kit's store and
/// written out as one JSON file to pass around; see [ShellPresetFile].
library;

import 'dart:convert';

import 'package:denial_design/kit_look.dart' show kitJsonSame;

/// Which shelf a preset stands on in the settings.
enum ShellPresetGroup {
  /// The shell's own arrangements.
  builtin,

  /// Made after another desktop shell.
  reference,

  /// Saved by the user.
  user,
}

class ShellPreset {
  const ShellPreset({
    required this.id,
    required this.label,
    required this.look,
    required this.bar,
    this.dock = _dock,
    this.barMode = 'shown',
    this.dockVisible,
    this.group = ShellPresetGroup.builtin,
  });

  final String id;
  final String label;
  final ShellPresetGroup group;

  /// The id of a look of the kit.
  final String look;
  final Map<String, Object?> bar;

  /// The dock's layout: what its leading and trailing ends hold, its shape
  /// and how its applications are aligned. Whether icons grow under the
  /// pointer is the look's to say, so no preset names it.
  final Map<String, Object?> dock;

  /// How much of itself the bar draws: `shown`, `islandOnly` or `hidden`.
  final String barMode;

  /// Whether applying this preset enables (`true`) or hides (`false`) the
  /// dock, or leaves the user's dock switch untouched (`null`).
  final bool? dockVisible;

  /// The dock as it has always been: a floating capsule with the launcher
  /// before the applications and the stacks and the trash after them.
  static const Map<String, Object?> _dock = <String, Object?>{
    'leading': <String>['dock.launcher'],
    'trailing': <String>['dock.stacks', 'dock.trash'],
    'shape': 'floating',
    'align': 'packed',
    'visibility': 'always',
    'showMinimizedWindows': true,
  };

  /// The bar as it has always been: a strip with no plate, the island in
  /// its centre with the workspace switcher inside.
  static const Map<String, Object?> _bar = <String, Object?>{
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
    'concaveEdge': false,
    'islandNotch': false,
    'workspaceStyle': 'dots',
    'workspacePlacement': 'island',
    'collapseItems': false,
    'trayFold': 'inline',
    'trayShowDivider': false,
    'trayHighlightHidden': false,
    'trayCollapseBuiltinStatus': false,
    'volumeVisibility': 'always',
    'mediaVisibility': 'always',
    'start': <String>['system', 'app'],
    'center': <String>['island'],
    'end': <String>['status', 'clock'],
  };

  /// The usual bar with [changes] laid over it, so every preset names every
  /// key and going from one to another leaves nothing of the first behind.
  static Map<String, Object?> _barWith(Map<String, Object?> changes) =>
      Map<String, Object?>.unmodifiable(<String, Object?>{..._bar, ...changes});

  static const ShellPreset denial = ShellPreset(
    id: 'denial',
    label: 'Denial',
    look: 'denial',
    bar: _bar,
    dockVisible: true,
  );

  /// macOS 26 Tahoe arrangement: Dynamic Island active in the centre, numbered
  /// workspaces at the leading edge, inline tray folding, and Show-When-Active
  /// behaviour for Sound and Now Playing.
  static final ShellPreset mac = ShellPreset(
    id: 'mac',
    label: 'macOS',
    look: 'mac',
    bar: _barWith(const <String, Object?>{
      'workspaceStyle': 'numbers',
      'workspacePlacement': 'leading',
      'collapseItems': true,
      'trayFold': 'inline',
      'trayShowDivider': false,
      'trayHighlightHidden': false,
      'trayCollapseBuiltinStatus': true,
      'volumeVisibility': 'whenActive',
      'mediaVisibility': 'whenActive',
      'start': <String>['system', 'workspaces', 'app'],
      'center': <String>['island'],
      'end': <String>['status', 'clock'],
    }),
    dockVisible: true,
  );

  /// A solid strip from edge to edge in fixed-width type: numbered
  /// workspaces, the clock in the middle, status at the end, no island and
  /// no bottom dock by default.
  static final ShellPreset omarchy = ShellPreset(
    id: 'omarchy',
    label: 'Omarchy',
    look: 'omarchy',
    dockVisible: false,
    bar: _barWith(const <String, Object?>{
      'ground': 'plate',
      'groundOpacity': 1,
      'groundTint': 'panel',
      'endInset': 8,
      'contentPadding': 8,
      'barHeight': 26,
      'workspaceStyle': 'numbers',
      'workspacePlacement': 'leading',
      'trayFold': 'hover',
      'start': <String>['system', 'workspaces'],
      'center': <String>['clock'],
      'end': <String>['status'],
    }),
  );

  /// Three floating runs of pointed segments with the wallpaper between
  /// them.
  static final ShellPreset segments = ShellPreset(
    id: 'segments',
    label: 'Segments',
    look: 'soft',
    dockVisible: true,
    bar: _barWith(const <String, Object?>{
      'shape': 'islands',
      'cap': 'arrow',
      'ground': 'plate',
      'groundOpacity': 0.92,
      'groundTint': 'accent',
      'edgeMargin': 4,
      'endInset': 6,
      'contentPadding': 4,
      'workspaceStyle': 'numbers',
      'workspacePlacement': 'leading',
      'trayFold': 'floatingBar',
      'start': <String>['workspaces'],
      'center': <String>['system', 'separator', 'app', 'separator', 'clock'],
      'end': <String>[
        'status.tray',
        'separator',
        'status.wifi',
        'status.bluetooth',
        'separator',
        'status.volume',
        'status.battery',
        'separator',
        'status.controlcenter',
        'status',
      ],
    }),
  );

  /// One solid rounded bar: launcher mark, workspaces and the application
  /// at the start, the clock in the middle, status at the end.
  static final ShellPreset compact = ShellPreset(
    id: 'compact',
    label: 'Compact',
    look: 'soft',
    dockVisible: true,
    bar: _barWith(const <String, Object?>{
      'shape': 'floating',
      'ground': 'plate',
      'groundOpacity': 1,
      'groundTint': 'panel',
      'endInset': 8,
      'contentPadding': 6,
      'cornerRadius': 10,
      'workspacePlacement': 'leading',
      'trayFold': 'popover',
      'start': <String>['system', 'workspaces', 'app'],
      'center': <String>['clock'],
      'end': <String>['status'],
    }),
  );

  /// One bar along the bottom edge and nothing at the top: the launcher and
  /// the workspaces at its start, the applications after them, the tray, the
  /// status items and the clock at its end. It stays on screen, so windows
  /// keep clear of it.
  static final ShellPreset taskbar = ShellPreset(
    id: 'taskbar',
    label: 'Taskbar',
    look: 'soft',
    bar: _barWith(const <String, Object?>{'trayFold': 'popover'}),
    barMode: 'hidden',
    dockVisible: true,
    dock: const <String, Object?>{
      'leading': <String>['dock.launcher', 'workspaces'],
      'trailing': <String>['status.tray', 'status', 'clock'],
      'shape': 'bar',
      'align': 'start',
      'visibility': 'always',
      'showMinimizedWindows': false,
    },
  );

  /// A floating dock that also carries the clock and the status items, with
  /// only the island left at the top of the screen.
  static final ShellPreset unified = ShellPreset(
    id: 'unified',
    label: 'Unified',
    look: 'mac',
    bar: _barWith(const <String, Object?>{'trayFold': 'floatingBar'}),
    barMode: 'islandOnly',
    dockVisible: true,
    dock: const <String, Object?>{
      'leading': <String>['clock', 'dock.divider', 'dock.launcher'],
      'trailing': <String>[
        'dock.stacks',
        'dock.trash',
        'dock.divider',
        'status',
      ],
      'shape': 'floating',
      'align': 'packed',
      'visibility': 'always',
      'showMinimizedWindows': true,
    },
  );

  static ShellPreset _reference(
    String id,
    String label, {
    Map<String, Object?> bar = const <String, Object?>{},
    Map<String, Object?> dock = _dock,
    String barMode = 'shown',
    bool? dockVisible = true,
  }) => ShellPreset(
    id: id,
    label: label,
    look: id,
    bar: _barWith(bar),
    dock: dock,
    barMode: barMode,
    dockVisible: dockVisible,
    group: ShellPresetGroup.reference,
  );

  /// One solid plate from edge to edge with every part of the bar on it:
  /// what GNOME, COSMIC, Noctalia and HyprPanel all start from.
  static const Map<String, Object?> _solidStrip = <String, Object?>{
    'ground': 'plate',
    'groundOpacity': 1,
    'groundTint': 'panel',
    'endInset': 0,
    'contentPadding': 8,
    'workspacePlacement': 'leading',
  };

  /// After Noctalia's default bar: launcher mark and workspaces at the
  /// start, the clock in the middle, status at the end, on a solid bar.
  /// Its bar hangs its panels from itself; ours open as popovers.
  static final ShellPreset noctalia = _reference(
    'noctalia',
    'Noctalia style',
    dockVisible: false,
    bar: <String, Object?>{
      ..._solidStrip,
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

  /// Material 3 desktop bar: one
  /// floating rounded bar with launcher, workspaces and application at its
  /// start, clock in the middle and status at its end.
  /// Not reproduced: weather, media and system-monitor bar widgets.
  static final ShellPreset material = _reference(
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

  /// HyprPanel bar: a flat solid strip with
  /// numbered workspaces and the window title at the start, and status +
  /// two-tone split pastel clock badge at the end.
  static final ShellPreset hyprpanel = _reference(
    'hyprpanel',
    'HyprPanel style',
    dockVisible: false,
    bar: <String, Object?>{
      ..._solidStrip,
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

  /// After Caelestia Shell: minimal left-edge vertical fused bar with concave
  /// corners, pill modules, and attached drawer panels.
  static final ShellPreset caelestia = _reference(
    'caelestia',
    'Caelestia style',
    dockVisible: false,
    bar: <String, Object?>{
      ..._solidStrip,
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

  /// After Ambxst (Ax-Shell): floating pills at the two ends and the
  /// flared top-edge notch between them.
  /// Not reproduced: vertical bar layout.
  static final ShellPreset axShell = _reference(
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

  /// After Clavis Quickshell: transparent top bar sitting directly over the
  /// wallpaper with clean slate-indigo tonal surfaces and floating dock.
  static final ShellPreset clavis = _reference(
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

  /// After DankMaterialShell (DMS) & Materia-wal: translucent frosted bar pods
  /// with compact telemetry readouts and a floating pill dock.
  static final ShellPreset dms = _reference(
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

  /// After KDE Plasma's default panel: one bar along the bottom with the
  /// launcher first, the applications after it, and the tray, status and
  /// clock at the end. Plasma 6 floats that panel off the edge until a
  /// window touches it; this one sits on the edge.
  static final ShellPreset plasma = _reference(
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

  /// After GNOME Shell: a solid top bar with the workspace dots at the
  /// start, the clock in the middle and status at the end, and a rounded
  /// dash with the application grid at its far end. GNOME shows the dash
  /// in the overview only; here it is the dock.
  static final ShellPreset gnome = _reference(
    'gnome',
    'GNOME style',
    bar: const <String, Object?>{
      ..._solidStrip,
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

  /// After the Windows 11 taskbar: one bar along the bottom with the
  /// launcher and the applications in its centre and the tray, status and
  /// clock at the end.
  static final ShellPreset windows = ShellPreset(
    id: 'windows',
    label: 'Windows 11',
    look: 'windows',
    barMode: 'hidden',
    dockVisible: true,
    bar: _barWith(const <String, Object?>{'trayFold': 'popover'}),
    dock: const <String, Object?>{
      'leading': <String>['dock.launcher'],
      'trailing': <String>['status.tray', 'status', 'clock'],
      'shape': 'bar',
      'align': 'center',
      'visibility': 'always',
      'showMinimizedWindows': false,
    },
  );

  /// After COSMIC's default: a solid panel along the top with workspaces
  /// and the application at the start, the clock in the middle and status
  /// at the end, over a floating dock.
  static final ShellPreset cosmic = _reference(
    'cosmic',
    'COSMIC style',
    bar: const <String, Object?>{
      ..._solidStrip,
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

  /// Cutefish desktop bar: transparent
  /// top menu bar sitting directly on the wallpaper with adaptive ink, over a
  /// translucent floating rounded dock.
  static final ShellPreset cutefish = _reference(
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

  /// Touch-friendly tablet layout: taller 38px top bar with popover tray fold,
  /// Dynamic Island workspace switcher, and an always-visible floating bottom
  /// dock that cleanly reserves its own edge via Denial 0.6.11 multi-edge
  /// work-area reservations.
  static final ShellPreset tablet = ShellPreset(
    id: 'tablet',
    label: 'Tablet',
    look: 'denial',
    dockVisible: true,
    bar: _barWith(const <String, Object?>{
      'barHeight': 38,
      'textScale': 1.08,
      'partGap': 10,
      'edgeMargin': 8,
      'contentPadding': 6,
      'cornerRadius': 18,
      'workspaceStyle': 'dots',
      'workspacePlacement': 'island',
      'trayFold': 'popover',
      'start': <String>['system', 'app'],
      'center': <String>['island'],
      'end': <String>['status', 'clock'],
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

  /// A clean, minimal starting canvas so users can manually assemble any
  /// layout or look from scratch inside the modular editor.
  static final ShellPreset blank = ShellPreset(
    id: 'blank',
    label: 'Blank',
    look: 'denial',
    dockVisible: true,
    bar: _barWith(const <String, Object?>{
      'start': <String>['system'],
      'center': <String>[],
      'end': <String>['status', 'clock'],
    }),
    dock: const <String, Object?>{
      'leading': <String>['dock.launcher'],
      'trailing': <String>['dock.trash'],
      'shape': 'floating',
      'align': 'packed',
      'visibility': 'always',
      'showMinimizedWindows': true,
    },
  );

  /// The presets made after other desktop shells; see `kit_look_refs.dart`
  /// for the look each one takes.
  static final List<ShellPreset> references = <ShellPreset>[
    clavis,
    dms,
    axShell,
    caelestia,
    noctalia,
    hyprpanel,
    plasma,
    gnome,
  ];

  static final List<ShellPreset> all = <ShellPreset>[
    denial,
    mac,
    windows,
    omarchy,
    tablet,
    blank,
    ...references,
  ];

  /// Legacy preset IDs retired from [all] / [references] mapped cleanly to
  /// their closest curated successor so saved configurations keep resolving.
  static const Map<String, String> legacyAliases = <String, String>{
    'taskbar': 'windows',
    'cutefish': 'mac',
    'cosmic': 'gnome',
    'material': 'caelestia',
    'segments': 'denial',
    'compact': 'denial',
    'unified': 'denial',
  };

  /// The presets the user saved, as the kit's store holds them. The kit
  /// sets this when it reads the store and whenever one is saved or dropped.
  static List<ShellPreset> user = const <ShellPreset>[];

  /// Every preset there is to choose from.
  static List<ShellPreset> get everything => <ShellPreset>[...all, ...user];

  static Iterable<ShellPreset> inGroup(ShellPresetGroup group) =>
      everything.where((preset) => preset.group == group);

  static ShellPreset byId(String? id) {
    final resolved = legacyAliases[id] ?? id;
    return everything.firstWhere(
      (preset) => preset.id == resolved,
      orElse: () => denial,
    );
  }

  static const List<String> barModes = <String>[
    'shown',
    'islandOnly',
    'hidden',
  ];

  /// The values the bar's named layout keys take.
  static const Map<String, List<String>> _barNames = <String, List<String>>{
    'barSide': <String>['auto', 'top', 'bottom', 'left', 'right'],
    'volumeVisibility': <String>['always', 'whenActive', 'never'],
    'mediaVisibility': <String>['always', 'whenActive', 'never'],
    'trayFold': <String>[
      'inline',
      'floatingBar',
      'popover',
      'labeledDrawer',
      'hover',
      'controlCenter',
    ],
  };

  /// The values the dock's named layout keys take.
  static const Map<String, List<String>> _dockNames = <String, List<String>>{
    'shape': <String>['floating', 'bar'],
    'align': <String>['packed', 'center', 'start'],
    'visibility': <String>['always', 'smart', 'persistent'],
  };

  /// The widest range each of the bar's measures may take from a file. The
  /// bar's own settings clamp them further; this only keeps nonsense out.
  static const Map<String, (double, double)> _barRanges =
      <String, (double, double)>{
        'groundOpacity': (0, 1),
        'borderWidth': (0, 8),
        'textScale': (0.5, 2),
        'partGap': (0, 40),
        'edgeMargin': (0, 60),
        'endInset': (0, 400),
        'contentPadding': (0, 40),
        'cornerRadius': (0, 60),
        'barHeight': (24, 48),
      };

  static const int _longestList = 40;
  static const int _longestName = 60;

  /// [saved] laid over [base] as a file may give it: only the keys of
  /// [base], each of the kind it ships as, numbers inside [ranges], names
  /// among [names], and lists of short strings.
  static Map<String, Object?> _sound(
    Map<String, Object?> base,
    Object? saved, {
    Map<String, (double, double)> ranges = const <String, (double, double)>{},
    Map<String, List<String>> names = const <String, List<String>>{},
  }) => <String, Object?>{
    for (final entry in base.entries)
      entry.key: () {
        if (saved is! Map || !saved.containsKey(entry.key)) return entry.value;
        final value = saved[entry.key];
        if (!_kin(entry.value, value)) return entry.value;
        if (value is num) {
          if (!value.isFinite) return entry.value;
          final range = ranges[entry.key];
          return range == null ? value : value.clamp(range.$1, range.$2);
        }
        if (value is String) {
          final allowed = names[entry.key];
          if (value.length > _longestName) return entry.value;
          return allowed == null || allowed.contains(value)
              ? value
              : entry.value;
        }
        if (value is List) {
          return <String>[
            for (final item in value.take(_longestList))
              if (item is String && item.isNotEmpty && item.length <= 40) item,
          ];
        }
        return value;
      }(),
  };

  /// This preset as JSON: the form the store and a preset file hold.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'label': label,
    'look': look,
    'barMode': barMode,
    'dockVisible': ?dockVisible,
    'bar': bar,
    'dock': dock,
  };

  /// A preset of the user's from [json], which may come from anywhere:
  /// every key the bar and the dock lay out is present afterwards, of the
  /// right kind and inside its range, and nothing here throws. Null when
  /// [json] is no map at all.
  static ShellPreset? fromJson(Object? json, {String? id}) {
    if (json is! Map) return null;
    final ownId = json['id'];
    final label = json['label'];
    final look = json['look'];
    final mode = json['barMode'];
    final dockShown = json['dockVisible'];
    final name = label is String ? label.trim() : '';
    return ShellPreset(
      id: id ?? (ownId is String && ownId.isNotEmpty ? ownId : 'preset'),
      label: name.isEmpty
          ? 'Preset'
          : name.length > _longestName
          ? name.substring(0, _longestName)
          : name,
      look: look is String && look.isNotEmpty ? look : 'denial',
      barMode: barModes.contains(mode) ? mode as String : 'shown',
      dockVisible: dockShown is bool ? dockShown : null,
      bar: Map<String, Object?>.unmodifiable(
        _sound(_bar, json['bar'], ranges: _barRanges, names: _barNames),
      ),
      dock: Map<String, Object?>.unmodifiable(
        _sound(_dock, json['dock'], names: _dockNames),
      ),
      group: ShellPresetGroup.user,
    );
  }

  /// The user's presets as the store holds them, a list of [toJson] maps.
  /// One that shares an id with a preset that ships, or with one before it,
  /// is left out.
  static List<ShellPreset> stored(Object? list) {
    final taken = <String>{for (final preset in all) preset.id};
    return List<ShellPreset>.unmodifiable(<ShellPreset>[
      if (list is List)
        for (final entry in list)
          if (fromJson(entry) case final preset?)
            if (taken.add(preset.id)) preset,
    ]);
  }

  /// This preset with another id, name, or look.
  ShellPreset renamed({String? id, String? label, String? look}) =>
      ShellPreset(
        id: id ?? this.id,
        label: label ?? this.label,
        look: look ?? this.look,
        bar: bar,
        dock: dock,
        barMode: barMode,
        dockVisible: dockVisible,
        group: group,
      );

  /// Whether the shell is still as this preset set it: the same look, and
  /// every layout key of the preset unchanged in [bar]. Keys the preset does
  /// not name are the user's own and never count.
  ///
  /// [dock] and [barMode] are compared when given. A shell with no dock
  /// running has no dock layout to have changed, so it passes null.
  bool matches({
    required String look,
    required Map<String, Object?> bar,
    Map<String, Object?>? dock,
    String? barMode,
    bool? dockVisible,
  }) =>
      look == this.look &&
      this.bar.entries.every(
        (entry) => kitJsonSame(entry.value, bar[entry.key]),
      ) &&
      (barMode == null || barMode == this.barMode) &&
      (dockVisible == null ||
          this.dockVisible == null ||
          dockVisible == this.dockVisible) &&
      (dock == null ||
          this.dock.entries.every(
            (entry) => kitJsonSame(entry.value, dock[entry.key]),
          ));

  /// Legacy shipped values from `668cd0d` that changed in subsequent builds.
  /// Used once when migrating pre-diff full snapshots so genuine user edits
  /// survive while obsolete defaults yield to the updated shipped values.
  static const Map<String, Map<String, Object?>> _legacyDefaults =
      <String, Map<String, Object?>>{
        'omarchy': <String, Object?>{
          'look': 'terminal',
          'bar': <String, Object?>{'endInset': 0, 'barHeight': null},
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

  /// The diff of the shell relative to this preset's shipped defaults: only
  /// keys the user actually changed are stored, so future updates to shipped
  /// defaults flow through to untouched keys automatically.
  ///
  /// Returns an empty map when nothing differs from the shipped defaults.
  /// While no dock runs (`dock == null`), any earlier dock overrides in
  /// [before] are preserved.
  Map<String, Object?> remember({
    required String look,
    required String barMode,
    required Map<String, Object?> bar,
    Map<String, Object?>? dock,
    bool? dockVisible,
    Object? before,
  }) {
    final out = <String, Object?>{};
    if (look != this.look) out['look'] = look;
    if (barMode != this.barMode) out['barMode'] = barMode;
    if (dockVisible != null && dockVisible != (this.dockVisible ?? true)) {
      out['dockVisible'] = dockVisible;
    }
    final barDiff = <String, Object?>{};
    for (final entry in this.bar.entries) {
      if (!bar.containsKey(entry.key)) continue;
      final value = bar[entry.key];
      if (!kitJsonSame(entry.value, value) && _kin(entry.value, value)) {
        barDiff[entry.key] = value;
      }
    }
    if (barDiff.isNotEmpty) out['bar'] = barDiff;

    if (dock != null) {
      final dockDiff = <String, Object?>{};
      for (final entry in this.dock.entries) {
        if (!dock.containsKey(entry.key)) continue;
        final value = dock[entry.key];
        if (!kitJsonSame(entry.value, value) && _kin(entry.value, value)) {
          dockDiff[entry.key] = value;
        }
      }
      if (dockDiff.isNotEmpty) out['dock'] = dockDiff;
    } else if (before != null) {
      final prev = migrateMemory(before);
      if (prev['dock'] is Map && (prev['dock']! as Map).isNotEmpty) {
        out['dock'] = prev['dock'];
      }
    }
    if (out.isEmpty) return const <String, Object?>{};
    return <String, Object?>{'diff': true, ...out};
  }

  /// Converts a legacy full snapshot (without `'diff': true`) into a diff map,
  /// keeping genuine user customizations and discarding values that merely
  /// matched current or pre-update (`668cd0d`) shipped defaults.
  Map<String, Object?> migrateMemory(Object? memory) {
    if (memory is! Map) return const <String, Object?>{};
    if (memory['diff'] == true) {
      return <String, Object?>{
        for (final e in memory.entries)
          if (e.key is String) e.key as String: e.value,
      };
    }
    final legacy = group == ShellPresetGroup.user
        ? const <String, Object?>{}
        : (_legacyDefaults[id] ?? const <String, Object?>{});
    final legacyBar = legacy['bar'] is Map
        ? legacy['bar']! as Map
        : const <Object?, Object?>{};
    final legacyDock = legacy['dock'] is Map
        ? legacy['dock']! as Map
        : const <Object?, Object?>{};

    bool isLegacyScalar(String key, Object? value) =>
        legacy.containsKey(key) && kitJsonSame(legacy[key], value);

    final out = <String, Object?>{};
    final savedLook = memory['look'];
    if (savedLook is String &&
        savedLook != look &&
        !isLegacyScalar('look', savedLook)) {
      out['look'] = savedLook;
    }
    final savedMode = memory['barMode'];
    if (savedMode is String &&
        savedMode != barMode &&
        !isLegacyScalar('barMode', savedMode)) {
      out['barMode'] = savedMode;
    }
    final savedDockShown = memory['dockVisible'];
    if (savedDockShown is bool && savedDockShown != (dockVisible ?? true)) {
      out['dockVisible'] = savedDockShown;
    }
    final savedBar = memory['bar'];
    if (savedBar is Map) {
      final barDiff = <String, Object?>{};
      for (final entry in bar.entries) {
        if (!savedBar.containsKey(entry.key)) continue;
        final value = savedBar[entry.key];
        if (!_kin(entry.value, value)) continue;
        if (kitJsonSame(entry.value, value)) continue;
        if (legacyBar.containsKey(entry.key) &&
            kitJsonSame(legacyBar[entry.key], value)) {
          continue;
        }
        barDiff[entry.key] = value;
      }
      if (barDiff.isNotEmpty) out['bar'] = barDiff;
    }
    final savedDock = memory['dock'];
    if (savedDock is Map) {
      final dockDiff = <String, Object?>{};
      for (final entry in dock.entries) {
        if (!savedDock.containsKey(entry.key)) continue;
        final value = savedDock[entry.key];
        if (!_kin(entry.value, value)) continue;
        if (kitJsonSame(entry.value, value)) continue;
        if (legacyDock.containsKey(entry.key) &&
            kitJsonSame(legacyDock[entry.key], value)) {
          continue;
        }
        dockDiff[entry.key] = value;
      }
      if (dockDiff.isNotEmpty) out['dock'] = dockDiff;
    }
    if (out.isEmpty) return const <String, Object?>{};
    return <String, Object?>{'diff': true, ...out};
  }

  /// This preset as the user left it: diff overrides from [memory] laid over
  /// what the preset ships with, key by key. Legacy full snapshots are
  /// migrated transparently via [migrateMemory].
  ({
    String look,
    String barMode,
    bool? dockVisible,
    Map<String, Object?> bar,
    Map<String, Object?> dock,
  })
  recall(Object? memory) {
    final map = migrateMemory(memory);
    Map<String, Object?> over(Map<String, Object?> base, Object? saved) =>
        <String, Object?>{
          for (final entry in base.entries)
            entry.key:
                saved is Map &&
                    saved.containsKey(entry.key) &&
                    _kin(entry.value, saved[entry.key])
                ? saved[entry.key]
                : entry.value,
        };
    final rememberedLook = map['look'];
    final mode = map['barMode'];
    final dockShown = map['dockVisible'];
    return (
      look: rememberedLook is String ? rememberedLook : look,
      barMode: mode is String ? mode : barMode,
      dockVisible: dockShown is bool ? dockShown : dockVisible,
      bar: over(bar, map['bar']),
      dock: over(dock, map['dock']),
    );
  }

  /// Whether [saved] may stand in for [shipped]: the same kind of value.
  /// A key that ships as null (no value set) takes a number or null.
  static bool _kin(Object? shipped, Object? saved) => switch (shipped) {
    null => saved == null || saved is num,
    num() => saved is num,
    String() => saved is String,
    bool() => saved is bool,
    List() => saved is List && saved.every((item) => item is String),
    _ => false,
  };
}

/// Why a preset file could not be read.
enum ShellPresetFault {
  /// The text is not JSON.
  notJson,

  /// It is JSON, but not a preset of this shell.
  notPreset,

  /// It was written by a newer build than this one.
  newer,
}

class ShellPresetException implements Exception {
  const ShellPresetException(this.fault);

  final ShellPresetFault fault;

  @override
  String toString() => 'ShellPresetException(${fault.name})';
}

/// Known top-level keys for portable shell extension payloads bundled with a
/// preset export. Arbitrary additional keys are also preserved cleanly.
const List<String> kitPresetExtensionKeys = <String>[
  'declarativeModules',
  'declarativeModuleState',
  'partOptions',
  'widgetOptions',
  'workspaceNames',
  'controls',
  'widgets',
  'tileSizes',
  'dockCustomShortcuts',
];

/// A preset as one JSON document, to keep as a file or pass through the
/// clipboard:
///
///     {"format": "denial-shell-preset", "version": 1,
///      "preset": {"id", "label", "look", "barMode", "bar", "dock"},
///      "look": { a whole look, when the preset's look is the user's own },
///      "extras": { optional shell extension payloads }}
///
/// The look is opaque here; the kit reads it with `KitLook.fromJson`.
class ShellPresetFile {
  const ShellPresetFile(
    this.preset, {
    this.look,
    this.extras = const <String, Object?>{},
  });

  static const String format = 'denial-shell-preset';
  static const int version = 1;

  /// The most text a preset is read from, so that a clipboard holding
  /// something else entirely is turned away before it is parsed.
  static const int longest = 400000;

  final ShellPreset preset;

  /// The preset's look in full, when it does not ship with the shell.
  final Map<String, Object?>? look;

  /// Optional portable extension payloads (`declarativeModules`,
  /// `declarativeModuleState`, `partOptions`, `widgetOptions`,
  /// `workspaceNames`, `controls`, `widgets`, `tileSizes`,
  /// `dockCustomShortcuts`, etc.).
  final Map<String, Object?> extras;

  static Map<String, Object?> sanitizeExtras(Object? raw) {
    if (raw is! Map) return const <String, Object?>{};
    final out = <String, Object?>{};
    for (final entry in raw.entries) {
      if (entry.key is! String) continue;
      final key = (entry.key as String).trim();
      if (key.isEmpty) continue;
      final value = _sanitizeJsonValue(entry.value, depth: 0);
      if (value != null || entry.value == null) {
        out[key] = value;
      }
    }
    return Map<String, Object?>.unmodifiable(out);
  }

  static Object? _sanitizeJsonValue(Object? value, {required int depth}) {
    if (depth > 8) return null;
    if (value == null || value is bool || value is String) return value;
    if (value is int) return value;
    if (value is num) return value.isFinite ? value.toDouble() : null;
    if (value is List) {
      return List<Object?>.unmodifiable(<Object?>[
        for (final item in value) _sanitizeJsonValue(item, depth: depth + 1),
      ]);
    }
    if (value is Map) {
      return Map<String, Object?>.unmodifiable(<String, Object?>{
        for (final entry in value.entries)
          if (entry.key is String)
            entry.key as String: _sanitizeJsonValue(
              entry.value,
              depth: depth + 1,
            ),
      });
    }
    return value.toString();
  }

  String encode() {
    final cleanExtras = sanitizeExtras(extras);
    return const JsonEncoder.withIndent('  ').convert(
      <String, Object?>{
        'format': format,
        'version': version,
        'preset': preset.toJson(),
        if (look != null) 'look': look,
        if (cleanExtras.isNotEmpty) 'extras': cleanExtras,
      },
    );
  }

  /// Reads [text]. What is wrong with a preset inside a sound document is
  /// put right (see [ShellPreset.fromJson]); a document that is no preset
  /// throws a [ShellPresetException] that says why.
  static ShellPresetFile decode(String text) {
    if (text.length > longest) {
      throw const ShellPresetException(ShellPresetFault.notPreset);
    }
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw const ShellPresetException(ShellPresetFault.notJson);
    }
    if (json is! Map || json['format'] != format) {
      throw const ShellPresetException(ShellPresetFault.notPreset);
    }
    final found = json['version'];
    if (found is! int || found < 1) {
      throw const ShellPresetException(ShellPresetFault.notPreset);
    }
    if (found > version) {
      throw const ShellPresetException(ShellPresetFault.newer);
    }
    final preset = ShellPreset.fromJson(json['preset']);
    if (preset == null) {
      throw const ShellPresetException(ShellPresetFault.notPreset);
    }
    final look = json['look'];
    final rootExtras = <String, Object?>{
      for (final key in kitPresetExtensionKeys)
        if (json.containsKey(key)) key: json[key],
    };
    final rawExtras = json['extras'];
    final mergedExtras = <String, Object?>{
      ...rootExtras,
      if (rawExtras is Map) ...sanitizeExtras(rawExtras),
    };
    return ShellPresetFile(
      preset,
      look: look is Map
          ? <String, Object?>{
              for (final entry in look.entries)
                if (entry.key is String) entry.key as String: entry.value,
            }
          : null,
      extras: sanitizeExtras(mergedExtras),
    );
  }

  /// A file name for [label]: its letters and digits, lower case, with
  /// everything else a dash; `preset` when nothing is left.
  static String fileName(String label) {
    final slug = label
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\u4e00-\u9fff]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final short = slug.length > 48 ? slug.substring(0, 48) : slug;
    return '${short.isEmpty ? 'preset' : short}.json';
  }
}

/// Portable rollback snapshot captured immediately before applying an imported
/// [ShellPresetFile] bundle so the user can try any community pack risk-free
/// and revert in one click.
class ShellPackSnapshot {
  const ShellPackSnapshot({
    required this.preset,
    required this.barLayout,
    required this.declarativeModules,
    required this.extras,
    this.look,
  });

  final ShellPreset preset;
  final Map<String, Object?>? look;
  final Map<String, Object?> barLayout;
  final List<Map<String, Object?>> declarativeModules;
  final Map<String, Object?> extras;

  String encode() => const JsonEncoder.withIndent('  ').convert(<String, Object?>{
    'preset': preset.toJson(),
    if (look != null) 'look': look,
    'barLayout': barLayout,
    'declarativeModules': declarativeModules,
    if (extras.isNotEmpty) 'extras': ShellPresetFile.sanitizeExtras(extras),
  });

  static ShellPackSnapshot? decode(String text) {
    try {
      final raw = jsonDecode(text);
      if (raw is! Map) return null;
      final preset = ShellPreset.fromJson(raw['preset']);
      if (preset == null) return null;
      final rawLook = raw['look'];
      final rawLayout = raw['barLayout'];
      final rawMods = raw['declarativeModules'];
      return ShellPackSnapshot(
        preset: preset,
        look: rawLook is Map
            ? <String, Object?>{
                for (final e in rawLook.entries)
                  if (e.key is String) e.key as String: e.value,
              }
            : null,
        barLayout: rawLayout is Map
            ? <String, Object?>{
                for (final e in rawLayout.entries)
                  if (e.key is String) e.key as String: e.value,
              }
            : const <String, Object?>{},
        declarativeModules: <Map<String, Object?>>[
          if (rawMods is List)
            for (final m in rawMods)
              if (m is Map)
                <String, Object?>{
                  for (final e in m.entries)
                    if (e.key is String) e.key as String: e.value,
                },
        ],
        extras: ShellPresetFile.sanitizeExtras(raw['extras']),
      );
    } on FormatException {
      return null;
    }
  }
}
