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

import 'package:denial_design/kit_look.dart' show kitJsonSame;
import 'package:denial_design/kit_settings_blueprint.dart';

import 'shell_preset_catalog.dart';

export 'shell_preset_file.dart';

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
    this.dock = kShellPresetDefaultDock,
    this.barMode = 'shown',
    this.dockVisible,
    this.group = ShellPresetGroup.builtin,
    this.settingsBlueprint,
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

  /// Optional settings layout blueprint customized for this preset.
  final ShellSettingsBlueprint? settingsBlueprint;

  static const ShellPreset denial = ShellPreset(
    id: 'denial',
    label: 'Denial',
    look: 'denial',
    bar: kShellPresetDefaultBar,
    dockVisible: true,
  );

  /// macOS 26 Tahoe arrangement: Dynamic Island active in the centre, numbered
  /// workspaces at the leading edge, inline tray folding, and Show-When-Active
  /// behaviour for Sound and Now Playing.
  static final ShellPreset mac = ShellPreset(
    id: 'mac',
    label: 'macOS',
    look: 'mac',
    bar: shellPresetBarWith(const <String, Object?>{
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

  /// Authentic Windows 11 48px bottom taskbar: far-left Weather/Widgets button,
  /// centered Start + Search pill + Task View + apps via generic `dock.flex`,
  /// and far-right tray chevron + IME + merged Quick Settings pill + 2-line
  /// stacked clock + Show Desktop sliver.
  static final ShellPreset windows = ShellPreset(
    id: 'windows',
    label: 'Windows 11',
    look: 'windows',
    barMode: 'hidden',
    dockVisible: true,
    bar: shellPresetBarWith(const <String, Object?>{
      'collapseItems': true,
      'trayFold': 'popover',
      'trayChevronStyle': 'autoEdge',
      'trayPopoutOnAttention': true,
    }),
    dock: const <String, Object?>{
      'leading': <String>[
        'taskbar.widgets_button',
        'dock.flex',
        'dock.launcher',
        'taskbar.search_pill',
        'taskbar.task_view',
      ],
      'trailing': <String>[
        'status.tray',
        'taskbar.ime',
        'taskbar.quick_pill',
        'taskbar.clock_stacked',
        'taskbar.show_desktop',
      ],
      'shape': 'bar',
      'align': 'center',
      'visibility': 'always',
      'showMinimizedWindows': false,
    },
  );

  /// A solid strip from edge to edge in fixed-width type: numbered
  /// workspaces, the clock in the middle, status at the end, no island and
  /// no bottom dock by default.
  static final ShellPreset omarchy = ShellPreset(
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
      'clockCustomFormat': 'EEEE HH:mm',
      'workspaceStyle': 'numbers',
      'workspacePlacement': 'leading',
      'trayFold': 'hover',
      'start': <String>['system', 'workspaces'],
      'center': <String>['clock', 'indicators'],
      'end': <String>['status'],
    }),
  );

  static final ShellPreset segments = ShellPreset(
    id: 'segments',
    label: 'Segments',
    look: 'soft',
    dockVisible: true,
    bar: shellPresetBarWith(const <String, Object?>{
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

  static final ShellPreset compact = ShellPreset(
    id: 'compact',
    label: 'Compact',
    look: 'soft',
    dockVisible: true,
    bar: shellPresetBarWith(const <String, Object?>{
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

  static final ShellPreset taskbar = ShellPreset(
    id: 'taskbar',
    label: 'Taskbar',
    look: 'soft',
    bar: shellPresetBarWith(const <String, Object?>{
      'collapseItems': true,
      'trayFold': 'popover',
      'trayChevronStyle': 'autoEdge',
      'trayPopoutOnAttention': true,
    }),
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

  static final ShellPreset unified = ShellPreset(
    id: 'unified',
    label: 'Unified',
    look: 'mac',
    bar: shellPresetBarWith(const <String, Object?>{'trayFold': 'floatingBar'}),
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

  static final ShellPreset noctalia = kPresetNoctalia;
  static final ShellPreset material = kPresetMaterial;
  static final ShellPreset hyprpanel = kPresetHyprpanel;
  static final ShellPreset caelestia = kPresetCaelestia;
  static final ShellPreset axShell = kPresetAxShell;
  static final ShellPreset clavis = kPresetClavis;
  static final ShellPreset dms = kPresetDms;
  static final ShellPreset plasma = kPresetPlasma;
  static final ShellPreset gnome = kPresetGnome;
  static final ShellPreset cosmic = kPresetCosmic;
  static final ShellPreset cutefish = kPresetCutefish;

  /// Touch-friendly tablet layout: taller 38px top bar with popover tray fold,
  /// Dynamic Island workspace switcher, and an always-visible floating bottom
  /// dock.
  static final ShellPreset tablet = ShellPreset(
    id: 'tablet',
    label: 'Tablet',
    look: 'denial',
    dockVisible: true,
    bar: shellPresetBarWith(const <String, Object?>{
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

  /// Clean minimal starting canvas for manual assembly inside the modular editor.
  static final ShellPreset blank = ShellPreset(
    id: 'blank',
    label: 'Blank',
    look: 'denial',
    dockVisible: true,
    bar: shellPresetBarWith(const <String, Object?>{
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

  /// The presets made after other desktop shells; see `kit_look_refs.dart`.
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

  /// Built-in presets registered at boot by compiled native extensions.
  static final List<ShellPreset> _registeredBuiltins = <ShellPreset>[];

  /// Registers a compiled native preset so it resolves through [everything]
  /// and [byId] alongside shipped presets.
  static void registerBuiltin(ShellPreset preset, {bool replace = true}) {
    final idx = _registeredBuiltins.indexWhere((p) => p.id == preset.id);
    if (idx >= 0) {
      if (replace) _registeredBuiltins[idx] = preset;
      return;
    }
    _registeredBuiltins.add(preset);
  }

  /// Removes a dynamically registered native preset by [id].
  static bool unregisterBuiltin(String id) {
    final before = _registeredBuiltins.length;
    _registeredBuiltins.removeWhere((p) => p.id == id);
    return _registeredBuiltins.length != before;
  }

  static List<ShellPreset> get registeredBuiltins =>
      List<ShellPreset>.unmodifiable(_registeredBuiltins);

  /// The presets the user saved, as the kit's store holds them.
  static List<ShellPreset> user = const <ShellPreset>[];

  /// Every preset there is to choose from.
  static List<ShellPreset> get everything {
    if (_registeredBuiltins.isEmpty) {
      return <ShellPreset>[...all, ...user];
    }
    final byIdMap = <String, ShellPreset>{
      for (final p in all) p.id: p,
      for (final p in _registeredBuiltins) p.id: p,
    };
    return <ShellPreset>[...byIdMap.values, ...user];
  }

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

  static const Map<String, List<String>> _barNames = <String, List<String>>{
    'barSide': <String>['auto', 'top', 'bottom', 'left', 'right'],
    'volumeVisibility': <String>['always', 'whenActive', 'never'],
    'mediaVisibility': <String>['always', 'whenActive', 'never'],
    'trayFold': <String>[
      'inline',
      'floatingBar',
      'popover',
      'gridPopover',
      'labeledDrawer',
      'hover',
      'controlCenter',
    ],
    'trayChevronStyle': <String>[
      'followPreset',
      'autoEdge',
      'doubleChevron',
      'dots',
      'autoHide',
    ],
  };

  static const Map<String, List<String>> _dockNames = <String, List<String>>{
    'shape': <String>['floating', 'bar'],
    'align': <String>['packed', 'center', 'start'],
    'visibility': <String>['always', 'smart', 'persistent'],
  };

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

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'label': label,
    'look': look,
    'barMode': barMode,
    'dockVisible': ?dockVisible,
    'bar': bar,
    'dock': dock,
    if (settingsBlueprint != null && !settingsBlueprint!.isEmpty)
      'settingsBlueprint': settingsBlueprint!.toJson(),
  };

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
        _sound(
          kShellPresetDefaultBar,
          json['bar'],
          ranges: _barRanges,
          names: _barNames,
        ),
      ),
      dock: Map<String, Object?>.unmodifiable(
        _sound(kShellPresetDefaultDock, json['dock'], names: _dockNames),
      ),
      group: ShellPresetGroup.user,
      settingsBlueprint: ShellSettingsBlueprint.fromJson(
        json['settingsBlueprint'],
      ),
    );
  }

  static List<ShellPreset> stored(Object? list) {
    final taken = <String>{for (final preset in all) preset.id};
    return List<ShellPreset>.unmodifiable(<ShellPreset>[
      if (list is List)
        for (final entry in list)
          if (fromJson(entry) case final preset?)
            if (taken.add(preset.id)) preset,
    ]);
  }

  ShellPreset renamed({
    String? id,
    String? label,
    String? look,
    ShellSettingsBlueprint? settingsBlueprint,
  }) => ShellPreset(
    id: id ?? this.id,
    label: label ?? this.label,
    look: look ?? this.look,
    bar: bar,
    dock: dock,
    barMode: barMode,
    dockVisible: dockVisible,
    group: group,
    settingsBlueprint: settingsBlueprint ?? this.settingsBlueprint,
  );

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
        : (kShellPresetLegacyDefaults[id] ?? const <String, Object?>{});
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

  static bool _kin(Object? shipped, Object? saved) => switch (shipped) {
    null => saved == null || saved is num || saved is String,
    num() => saved is num,
    String() => saved is String,
    bool() => saved is bool,
    List() => saved is List && saved.every((item) => item is String),
    _ => false,
  };
}
