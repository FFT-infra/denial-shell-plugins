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

  /// Flagship Default: macOS Liquid Glass top menu bar, Dynamic Island,
  /// floating magnifying Dock, and Liquid Glass Control Centre.
  static final ShellPreset mac = ShellPreset(
    id: 'mac',
    label: 'macOS Liquid Glass',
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
      'systemMenuIcon': 'auto',
      'start': <String>['system', 'workspaces', 'app'],
      'center': <String>['island'],
      'end': <String>['status', 'clock'],
    }),
    dockVisible: true,
  );

  /// Curated Profile 2: Minimal Floating Capsule.
  static final ShellPreset capsule = kPresetCapsule;

  /// Curated Profile 3: Dynamic Material (Wallpaper HCT).
  static final ShellPreset material = kPresetMaterial;

  /// Curated Profile 5: Omarchy (keyboard-first monochrome tiling bar).
  static final ShellPreset omarchy = kPresetOmarchy;

  /// Curated Profile 6: GNOME Shell Adwaita.
  static final ShellPreset gnome = kPresetGnome;

  /// Curated Profile 7: KDE Plasma 6 Breeze.
  static final ShellPreset plasma = kPresetPlasma;

  /// Curated Profile 8: Pop!_OS COSMIC Desktop.
  static final ShellPreset cosmic = kPresetCosmic;

  /// Curated Profile 4: Compact 48px bottom taskbar with centered Start,
  /// Search pill, Task View, apps, overflow tray chevron, quick settings pill,
  /// and 2-line stacked clock.
  static final ShellPreset taskbar = ShellPreset(
    id: 'taskbar',
    label: 'Compact Taskbar',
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

  /// Retired reference shelf kept empty (all profiles are first-class curated
  /// presets in [all]).
  static final List<ShellPreset> references = const <ShellPreset>[];

  /// The 8 curated flagship profiles shipped by Denial Shell.
  static final List<ShellPreset> all = <ShellPreset>[
    mac,
    taskbar,
    gnome,
    plasma,
    cosmic,
    omarchy,
    capsule,
    material,
  ];

  /// Legacy preset IDs retired from [all] mapped cleanly to their closest
  /// curated flagship successor so saved configurations keep resolving.
  static const Map<String, String> legacyAliases = <String, String>{
    'macos': 'mac',
    'denial': 'mac',
    'segments': 'mac',
    'compact': 'mac',
    'unified': 'mac',
    'tablet': 'mac',
    'blank': 'mac',
    'cutefish': 'mac',
    'noctalia': 'capsule',
    'caelestia': 'capsule',
    'hyprpanel': 'capsule',
    'axshell': 'capsule',
    'clavis': 'capsule',
    'dms': 'material',
    'windows': 'taskbar',
  };

  /// Built-in presets registered at boot by compiled native extensions.
  static final List<ShellPreset> _registeredBuiltins = <ShellPreset>[];
  static final List<void Function(String id)> _builtinChangedListeners =
      <void Function(String id)>[];

  static void addBuiltinChangedListener(void Function(String id) listener) {
    if (!_builtinChangedListeners.contains(listener)) {
      _builtinChangedListeners.add(listener);
    }
  }

  static void removeBuiltinChangedListener(void Function(String id) listener) {
    _builtinChangedListeners.remove(listener);
  }

  static void _notifyBuiltinChanged(String id) {
    for (final fn in List<void Function(String)>.of(_builtinChangedListeners)) {
      fn(id);
    }
  }

  /// Registers a compiled native preset so it resolves through [everything]
  /// and [byId] alongside shipped presets.
  static void registerBuiltin(ShellPreset preset, {bool replace = true}) {
    final idx = _registeredBuiltins.indexWhere((p) => p.id == preset.id);
    if (idx >= 0) {
      if (!replace) return;
      _registeredBuiltins[idx] = preset;
      _notifyBuiltinChanged(preset.id);
      return;
    }
    _registeredBuiltins.add(preset);
    _notifyBuiltinChanged(preset.id);
  }

  /// Removes a dynamically registered native preset by [id].
  static bool unregisterBuiltin(String id) {
    final before = _registeredBuiltins.length;
    _registeredBuiltins.removeWhere((p) => p.id == id);
    final removed = _registeredBuiltins.length != before;
    if (removed) _notifyBuiltinChanged(id);
    return removed;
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
      orElse: () => mac,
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

    if (dock != null &&
        (!_forbidsTaskbarPollution || !_dockMapContainsTaskbarParts(dock))) {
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

  bool get _shipsTaskbarParts => _dockMapContainsTaskbarParts(dock);

  bool get _forbidsTaskbarPollution =>
      group != ShellPresetGroup.user && !_shipsTaskbarParts;

  static bool _dockMapContainsTaskbarParts(Object? raw) {
    if (raw is! Map) return false;
    for (final key in const <String>['leading', 'trailing']) {
      final zone = raw[key];
      if (zone is List) {
        for (final item in zone) {
          if (item is String && item.startsWith('taskbar.')) return true;
        }
      }
    }
    return false;
  }

  Map<String, Object?> migrateMemory(Object? memory) {
    if (memory is! Map) return const <String, Object?>{};
    if (memory['diff'] == true) {
      final cleaned = <String, Object?>{
        for (final e in memory.entries)
          if (e.key is String) e.key as String: e.value,
      };
      if (_forbidsTaskbarPollution &&
          _dockMapContainsTaskbarParts(cleaned['dock'])) {
        cleaned.remove('dock');
      }
      if (cleaned.length <= 1) return const <String, Object?>{};
      return cleaned;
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
