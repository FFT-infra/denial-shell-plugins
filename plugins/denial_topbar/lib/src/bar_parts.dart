import 'package:denial_shell_kit/kit_custom_modules.dart';
import 'package:denial_shell_kit/kit_part.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';

import 'bar_zones.dart';

typedef BarPartBuilder = Widget Function(KitPartContext part);

/// The bar a part is being drawn in. The parts are registered once for the
/// whole program, while their content belongs to one bar on one output, so a
/// part finds its bar here and draws what that bar gives it.
class BarHost extends InheritedWidget {
  const BarHost({required this.builders, required super.child, super.key});

  final Map<String, BarPartBuilder> builders;

  static BarHost? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BarHost>();

  // The builders close over the bar's state of this frame.
  @override
  bool updateShouldNotify(BarHost oldWidget) => true;
}

/// What draws a part where there is no bar, set by the bar's own library:
/// the content needs its panels and anchors, which live there.
Widget Function(String id, KitPartContext part)? _outside;

/// The parts another plugin's host may place too. The rest only make sense
/// in a bar: the application's name, the island, and the bar's own spacing.
const Set<String> _anywhere = <String>{
  BarPart.system,
  BarPart.workspaces,
  BarPart.clock,
  BarPart.privacy,
  BarPart.caffeine,
  BarPart.vitals,
  BarPart.media,
  BarPart.spectrum,
  BarPart.clipboard,
  BarPart.status,
};

bool _placedAnywhere(String id) =>
    _anywhere.contains(id) || BarPart.statusItemOf(id) != null;

class _PartMeta {
  const _PartMeta({
    required this.label,
    required this.iconName,
    required this.description,
    required this.category,
    this.defaultOptions = const <String, Object?>{},
    this.optionsSchema = const <KitPartOption>[],
  });

  final String label;
  final String iconName;
  final String description;
  final String category;
  final Map<String, Object?> defaultOptions;
  final List<KitPartOption> optionsSchema;
}

const List<KitOptionChoice> _trayFoldChoices = <KitOptionChoice>[
  KitOptionChoice(value: 'inline', label: 'Inline'),
  KitOptionChoice(value: 'hover', label: 'Hover Pill'),
  KitOptionChoice(value: 'floatingBar', label: 'Floating Shelf'),
  KitOptionChoice(value: 'popover', label: 'Grid Popover'),
  KitOptionChoice(value: 'labeledDrawer', label: 'Labeled List'),
  KitOptionChoice(value: 'controlCenter', label: 'Control Centre'),
];

const List<KitPartOption> _trayFoldSchemaOptions = <KitPartOption>[
  KitPartOption.choice(
    key: 'trayFold',
    label: 'Collapse Style',
    defaultValue: 'inline',
    choices: _trayFoldChoices,
  ),
  KitPartOption.toggle(
    key: 'showDivider',
    label: 'Show Divider',
    defaultValue: true,
  ),
  KitPartOption.toggle(
    key: 'highlightHidden',
    label: 'Highlight Hidden Zone',
    defaultValue: true,
  ),
];

_PartMeta _metaForBarPart(String id) {
  final statusItem = BarPart.statusItemOf(id);
  if (statusItem != null) {
    return switch (statusItem) {
      'tray' => const _PartMeta(
        label: 'System tray',
        iconName: 'tray.full',
        description: 'System tray application status icons',
        category: KitPartCategory.status,
        defaultOptions: <String, Object?>{
          'colour': false,
          'collapse': false,
          'trayFold': 'inline',
          'showDivider': true,
          'highlightHidden': true,
          'maxWidth': 240,
        },
        optionsSchema: <KitPartOption>[
          KitPartOption.toggle(
            key: 'colour',
            label: 'Preserve Original Colors',
            defaultValue: false,
          ),
          KitPartOption.toggle(
            key: 'collapse',
            label: 'Collapse Items',
            defaultValue: false,
          ),
          ..._trayFoldSchemaOptions,
          KitPartOption.intRange(
            key: 'maxWidth',
            label: 'Max Width',
            defaultValue: 240,
            min: 80,
            max: 480,
            step: 10,
            unit: 'px',
          ),
        ],
      ),
      'wifi' => const _PartMeta(
        label: 'Wi-Fi',
        iconName: 'wifi',
        description: 'Wireless network status and quick switcher',
        category: KitPartCategory.status,
      ),
      'bluetooth' => const _PartMeta(
        label: 'Bluetooth',
        iconName: 'bluetooth',
        description: 'Bluetooth radio and paired device quick menu',
        category: KitPartCategory.status,
      ),
      'volume' => const _PartMeta(
        label: 'Sound',
        iconName: 'speaker.wave.3.fill',
        description: 'Audio output volume and device switcher',
        category: KitPartCategory.status,
      ),
      'battery' => const _PartMeta(
        label: 'Battery',
        iconName: 'battery.full',
        description: 'Battery level, charging state, and power profile',
        category: KitPartCategory.status,
      ),
      'keyboard' => const _PartMeta(
        label: 'Input source',
        iconName: 'keyboard',
        description: 'Active keyboard layout and input method switcher',
        category: KitPartCategory.status,
      ),
      'search' => const _PartMeta(
        label: 'Search',
        iconName: 'magnifyingglass',
        description: 'Open application launcher or Spotlight search',
        category: KitPartCategory.utility,
      ),
      'clipboard' => const _PartMeta(
        label: 'Clipboard (Status)',
        iconName: 'doc.on.clipboard',
        description: 'Clipboard history quick trigger in the Status cluster',
        category: KitPartCategory.utility,
      ),
      'notifications' => const _PartMeta(
        label: 'Notifications',
        iconName: 'bell.fill',
        description: 'Unread notifications and Do Not Disturb toggle',
        category: KitPartCategory.status,
      ),
      'controlcenter' => const _PartMeta(
        label: 'Control Centre',
        iconName: 'slider.horizontal.3',
        description: 'Quick toggles, connectivity, audio, and display panel',
        category: KitPartCategory.status,
        defaultOptions: <String, Object?>{
          'scrollBrightness': true,
          'showLabel': false,
        },
        optionsSchema: <KitPartOption>[
          KitPartOption.toggle(
            key: 'scrollBrightness',
            label: 'Scroll Adjusts Brightness',
            defaultValue: true,
          ),
          KitPartOption.toggle(
            key: 'showLabel',
            label: 'Show Label',
            defaultValue: false,
          ),
        ],
      ),
      'settings' => const _PartMeta(
        label: 'Shell Settings',
        iconName: 'gearshape',
        description: 'Shortcut button to Shell Settings',
        category: KitPartCategory.utility,
      ),
      _ => _PartMeta(
        label: statusItem,
        iconName: 'circle.fill',
        description: '',
        category: KitPartCategory.status,
      ),
    };
  }
  return switch (id) {
    BarPart.system => const _PartMeta(
      label: 'System menu',
      iconName: 'desktopcomputer',
      description: 'Distribution menu, system settings, recents, and power actions',
      category: KitPartCategory.navigation,
    ),
    BarPart.workspaces => const _PartMeta(
      label: 'Workspaces',
      iconName: 'square.grid.2x2',
      description: 'Workspace switcher dots, labels, and overview trigger',
      category: KitPartCategory.navigation,
      defaultOptions: <String, Object?>{
        'style': 'inherit',
        'showEmpty': true,
        'showWindowDots': true,
        'scrollSwitch': true,
      },
      optionsSchema: <KitPartOption>[
        KitPartOption.choice(
          key: 'style',
          label: 'Indicator Style',
          defaultValue: 'inherit',
          choices: <KitOptionChoice>[
            KitOptionChoice(value: 'inherit', label: 'Global'),
            KitOptionChoice(value: 'dots', label: 'Dots'),
            KitOptionChoice(value: 'numbers', label: 'Numbers'),
            KitOptionChoice(value: 'roman', label: 'Roman'),
            KitOptionChoice(value: 'kanji', label: 'Kanji'),
            KitOptionChoice(value: 'pills', label: 'Pills'),
          ],
        ),
        KitPartOption.toggle(
          key: 'showEmpty',
          label: 'Show Empty Workspaces',
          defaultValue: true,
        ),
        KitPartOption.toggle(
          key: 'showWindowDots',
          label: 'Show Window Dots',
          defaultValue: true,
        ),
        KitPartOption.toggle(
          key: 'scrollSwitch',
          label: 'Scroll to Switch',
          defaultValue: true,
        ),
      ],
    ),
    BarPart.app => const _PartMeta(
      label: 'Application name',
      iconName: 'app.badge',
      description: 'Focused application title and window menu',
      category: KitPartCategory.navigation,
      defaultOptions: <String, Object?>{
        'showIcon': true,
        'bold': true,
        'maxWidth': 220,
      },
      optionsSchema: <KitPartOption>[
        KitPartOption.toggle(
          key: 'showIcon',
          label: 'Show Icon',
          defaultValue: true,
        ),
        KitPartOption.toggle(
          key: 'bold',
          label: 'Bold Title',
          defaultValue: true,
        ),
        KitPartOption.intRange(
          key: 'maxWidth',
          label: 'Max Width',
          defaultValue: 220,
          min: 80,
          max: 420,
          step: 10,
          unit: 'px',
        ),
      ],
    ),
    BarPart.windowTitle => const _PartMeta(
      label: 'Window Title',
      iconName: 'macwindow',
      description: 'Focused window title and optional application icon',
      category: KitPartCategory.navigation,
      defaultOptions: <String, Object?>{
        'maxWidth': 220,
        'showIcon': true,
        'clickAction': 'menu',
      },
      optionsSchema: <KitPartOption>[
        KitPartOption.intRange(
          key: 'maxWidth',
          label: 'Max Width',
          defaultValue: 220,
          min: 80,
          max: 500,
          step: 10,
          unit: 'px',
        ),
        KitPartOption.toggle(
          key: 'showIcon',
          label: 'Show Icon',
          defaultValue: true,
        ),
        KitPartOption.choice(
          key: 'clickAction',
          label: 'Click Action',
          defaultValue: 'menu',
          choices: <KitOptionChoice>[
            KitOptionChoice(value: 'menu', label: 'Window Menu'),
            KitOptionChoice(value: 'minimize', label: 'Minimize'),
            KitOptionChoice(value: 'close', label: 'Close'),
            KitOptionChoice(value: 'none', label: 'None'),
          ],
        ),
      ],
    ),
    BarPart.taskbar => const _PartMeta(
      label: 'Taskbar',
      iconName: 'rectangle.stack',
      description: 'Compact running window chips on the active monitor or workspace',
      category: KitPartCategory.navigation,
      defaultOptions: <String, Object?>{
        'currentWorkspaceOnly': true,
        'showTitle': true,
        'maxItems': 8,
      },
      optionsSchema: <KitPartOption>[
        KitPartOption.toggle(
          key: 'currentWorkspaceOnly',
          label: 'Current Workspace Only',
          defaultValue: true,
        ),
        KitPartOption.toggle(
          key: 'showTitle',
          label: 'Show Window Title',
          defaultValue: true,
        ),
        KitPartOption.intRange(
          key: 'maxItems',
          label: 'Max Items',
          defaultValue: 8,
          min: 2,
          max: 16,
          step: 1,
        ),
      ],
    ),
    BarPart.island => const _PartMeta(
      label: 'Dynamic Island',
      iconName: 'capsule.fill',
      description: 'Adaptive centre pill for live activities, HUD, and controls',
      category: KitPartCategory.media,
      defaultOptions: <String, Object?>{
        'hoverPeek': true,
        'hoverFade': false,
        'split': true,
        'widthPercent': 100,
      },
      optionsSchema: <KitPartOption>[
        KitPartOption.toggle(
          key: 'hoverPeek',
          label: 'Hover Peek',
          defaultValue: true,
        ),
        KitPartOption.toggle(
          key: 'hoverFade',
          label: 'Hover Fade',
          defaultValue: false,
        ),
        KitPartOption.toggle(
          key: 'split',
          label: 'Split Bubbles',
          defaultValue: true,
        ),
        KitPartOption.intRange(
          key: 'widthPercent',
          label: 'Resting Width',
          defaultValue: 100,
          min: 60,
          max: 220,
          step: 5,
          unit: '%',
        ),
      ],
    ),
    BarPart.clock => const _PartMeta(
      label: 'Clock',
      iconName: 'clock',
      description: 'Date, time, and Notification Centre trigger',
      category: KitPartCategory.status,
      defaultOptions: <String, Object?>{
        'format24h': true,
        'showSeconds': false,
        'showWeekday': true,
        'showDate': true,
        'customFormat': '',
      },
      optionsSchema: <KitPartOption>[
        KitPartOption.toggle(
          key: 'format24h',
          label: '24-Hour Format',
          defaultValue: true,
        ),
        KitPartOption.toggle(
          key: 'showSeconds',
          label: 'Show Seconds',
          defaultValue: false,
        ),
        KitPartOption.toggle(
          key: 'showWeekday',
          label: 'Show Weekday',
          defaultValue: true,
        ),
        KitPartOption.toggle(
          key: 'showDate',
          label: 'Show Date',
          defaultValue: true,
        ),
        KitPartOption.text(
          key: 'customFormat',
          label: 'Custom Format',
          defaultValue: '',
          placeholder: 'EEE d MMM HH:mm',
          maxLength: 48,
        ),
      ],
    ),
    BarPart.privacy => const _PartMeta(
      label: 'Privacy',
      iconName: 'hand.raised.fill',
      description: 'Microphone and screen recording privacy indicators',
      category: KitPartCategory.status,
      defaultOptions: <String, Object?>{'alwaysShowDot': false},
      optionsSchema: <KitPartOption>[
        KitPartOption.toggle(
          key: 'alwaysShowDot',
          label: 'Always Show Indicator',
          defaultValue: false,
        ),
      ],
    ),
    BarPart.caffeine => const _PartMeta(
      label: 'Caffeine',
      iconName: 'cup.and.saucer',
      description: 'Keep screen and system awake with optional countdown timer',
      category: KitPartCategory.utility,
      defaultOptions: <String, Object?>{'showCountdown': true},
      optionsSchema: <KitPartOption>[
        KitPartOption.toggle(
          key: 'showCountdown',
          label: 'Show Countdown',
          defaultValue: true,
        ),
      ],
    ),
    BarPart.vitals => const _PartMeta(
      label: 'System Vitals',
      iconName: 'cpu',
      description: 'Live CPU, memory, GPU, thermal, and network metrics',
      category: KitPartCategory.status,
      defaultOptions: <String, Object?>{
        'metrics': <String>['cpu', 'ram', 'temp'],
        'showIcons': true,
      },
      optionsSchema: <KitPartOption>[
        KitPartOption.multiChoice(
          key: 'metrics',
          label: 'Metrics',
          defaultValue: <String>['cpu', 'ram', 'temp'],
          choices: <KitOptionChoice>[
            KitOptionChoice(value: 'cpu', label: 'CPU'),
            KitOptionChoice(value: 'ram', label: 'RAM'),
            KitOptionChoice(value: 'gpu', label: 'GPU'),
            KitOptionChoice(value: 'temp', label: 'Temp'),
            KitOptionChoice(value: 'net', label: 'Network'),
          ],
        ),
        KitPartOption.toggle(
          key: 'showIcons',
          label: 'Show Icons',
          defaultValue: true,
        ),
      ],
    ),
    BarPart.media => const _PartMeta(
      label: 'Media',
      iconName: 'play.fill',
      description: 'Compact media playback status and transport controls',
      category: KitPartCategory.media,
      defaultOptions: <String, Object?>{
        'maxWidth': 180,
        'showArtist': true,
        'scrollSeek': true,
      },
      optionsSchema: <KitPartOption>[
        KitPartOption.intRange(
          key: 'maxWidth',
          label: 'Max Width',
          defaultValue: 180,
          min: 90,
          max: 360,
          step: 10,
          unit: 'px',
        ),
        KitPartOption.toggle(
          key: 'showArtist',
          label: 'Show Artist',
          defaultValue: true,
        ),
        KitPartOption.toggle(
          key: 'scrollSeek',
          label: 'Scroll Changes Track',
          defaultValue: true,
        ),
      ],
    ),
    BarPart.spectrum => const _PartMeta(
      label: 'Audio Spectrum',
      iconName: 'waveform',
      description: 'Zero-idle real-time PipeWire audio frequency visualizer',
      category: KitPartCategory.media,
      defaultOptions: <String, Object?>{
        'bands': 12,
        'width': 56,
        'style': 'bars',
        'hideWhenIdle': true,
        'captureAllAudio': false,
        'useAccent': false,
      },
      optionsSchema: <KitPartOption>[
        KitPartOption.intRange(
          key: 'bands',
          label: 'Band Count',
          defaultValue: 12,
          min: 6,
          max: 20,
          step: 2,
        ),
        KitPartOption.intRange(
          key: 'width',
          label: 'Width',
          defaultValue: 56,
          min: 36,
          max: 120,
          step: 8,
          unit: 'px',
        ),
        KitPartOption.choice(
          key: 'style',
          label: 'Style',
          defaultValue: 'bars',
          choices: <KitOptionChoice>[
            KitOptionChoice(value: 'bars', label: 'Bars'),
            KitOptionChoice(value: 'mirror', label: 'Mirror'),
            KitOptionChoice(value: 'dots', label: 'Dots'),
          ],
        ),
        KitPartOption.toggle(
          key: 'hideWhenIdle',
          label: 'Hide When Idle',
          defaultValue: true,
        ),
        KitPartOption.toggle(
          key: 'captureAllAudio',
          label: 'Capture All System Audio',
          defaultValue: false,
        ),
        KitPartOption.toggle(
          key: 'useAccent',
          label: 'Use Accent Color',
          defaultValue: false,
        ),
      ],
    ),
    BarPart.clipboard => const _PartMeta(
      label: 'Clipboard',
      iconName: 'doc.on.clipboard',
      description: 'Quick access to recent clipboard history',
      category: KitPartCategory.utility,
      defaultOptions: <String, Object?>{'showCount': true},
      optionsSchema: <KitPartOption>[
        KitPartOption.toggle(
          key: 'showCount',
          label: 'Show Entry Count',
          defaultValue: true,
        ),
      ],
    ),
    BarPart.status => const _PartMeta(
      label: 'Status items',
      iconName: 'rectangle.3.group',
      description: 'Combined system status icons and tray cluster',
      category: KitPartCategory.status,
      defaultOptions: <String, Object?>{
        'spacing': 6,
        'compact': false,
        'trayFold': 'inline',
        'showDivider': true,
        'highlightHidden': true,
      },
      optionsSchema: <KitPartOption>[
        KitPartOption.intRange(
          key: 'spacing',
          label: 'Item Spacing',
          defaultValue: 6,
          min: 0,
          max: 16,
          step: 1,
          unit: 'px',
        ),
        KitPartOption.toggle(
          key: 'compact',
          label: 'Compact Spacing',
          defaultValue: false,
        ),
        ..._trayFoldSchemaOptions,
      ],
    ),
    BarPart.spacer => const _PartMeta(
      label: 'Flexible space',
      iconName: 'arrow.left.and.right',
      description: 'Expands to push neighbouring parts apart',
      category: KitPartCategory.layout,
    ),
    BarPart.separator => const _PartMeta(
      label: 'Separator',
      iconName: 'minus',
      description: 'Thin divider line or pointed segment boundary',
      category: KitPartCategory.layout,
    ),
    BarPart.gap => const _PartMeta(
      label: 'Gap',
      iconName: 'ellipsis',
      description: 'Fixed single-step spacer between adjacent parts',
      category: KitPartCategory.layout,
    ),
    _ => _PartMeta(
      label: id,
      iconName: 'square.grid.2x2',
      description: '',
      category: KitPartCategory.utility,
    ),
  };
}

final List<KitPart> _barParts = <KitPart>[
  for (final id in BarPart.all)
    () {
      final meta = _metaForBarPart(id);
      return KitPart(
        id: id,
        single: !BarPart.repeats(id),
        hosts: _placedAnywhere(id)
            ? const <KitHostKind>{KitHostKind.bar, KitHostKind.dock}
            : const <KitHostKind>{KitHostKind.bar},
        densities: id == BarPart.clock
            ? const <KitDensity>{KitDensity.bar, KitDensity.tile}
            : const <KitDensity>{KitDensity.bar},
        label: meta.label,
        iconName: meta.iconName,
        description: meta.description,
        category: meta.category,
        defaultOptions: meta.defaultOptions,
        optionsSchema: meta.optionsSchema,
        // In a bar the content comes from that bar's state of this frame;
        // anywhere else the part hosts itself.
        build: (context, part) =>
            BarHost.maybeOf(context)?.builders[id]?.call(part) ??
            (_placedAnywhere(id) ? _outside?.call(id, part) : null) ??
            const SizedBox.shrink(),
      );
    }(),
];

final Set<String> _registeredCustomIds = <String>{};
List<Map<String, Object?>> _lastSyncedCustomJson = const <Map<String, Object?>>[];
bool _customRegistryHooked = false;

/// Synchronizes `kitCustomBarModules`, `BarPart`, and `kitParts` with the
/// user-defined custom bar modules from [rawModules]. Safe to call repeatedly.
void syncCustomBarParts(List<Map<String, Object?>> rawModules) {
  final currentExport = kitCustomBarModules.exportJson();
  final parsed = <KitCustomBarModuleDef>[
    for (final raw in rawModules) ?KitCustomBarModuleDef.fromJson(raw),
  ];
  final nextJson = <Map<String, Object?>>[for (final d in parsed) d.toJson()];
  final changed = !_customJsonListEquals(currentExport, nextJson);
  _lastSyncedCustomJson = nextJson;
  if (changed) {
    kitCustomBarModules.loadJson(nextJson);
  }
  if (!changed || !_customRegistryHooked) {
    _syncCustomKitPartsFromRegistry();
  }
}

void _syncCustomKitPartsFromRegistry() {
  final defs = kitCustomBarModules.all;
  final nextIds = <String>{for (final d in defs) d.id};
  for (final oldId in _registeredCustomIds.difference(nextIds)) {
    kitParts.unregister(oldId);
    BarPart.unregisterPart(oldId);
  }
  _registeredCustomIds
    ..clear()
    ..addAll(nextIds);
  if (defs.isEmpty) return;
  final customParts = <KitPart>[
    for (final def in defs)
      () {
        BarPart.registerPart(def.id);
        return KitPart(
          id: def.id,
          single: true,
          hosts: const <KitHostKind>{KitHostKind.bar},
          densities: const <KitDensity>{KitDensity.bar},
          label: def.label,
          iconName: def.iconName,
          description: def.command,
          category: KitPartCategory.custom,
          build: (context, part) =>
              BarHost.maybeOf(context)?.builders[def.id]?.call(part) ??
              const SizedBox.shrink(),
        );
      }(),
  ];
  kitParts.register(customParts);
}

bool _customJsonListEquals(
  List<Map<String, Object?>> a,
  List<Map<String, Object?>> b,
) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    final ma = a[i];
    final mb = b[i];
    if (ma.length != mb.length) return false;
    for (final key in ma.keys) {
      if (!mb.containsKey(key) || ma[key] != mb[key]) return false;
    }
  }
  return true;
}

/// Whether [rawModules] differs from the last synced custom bar module list.
bool customBarPartsNeedSync(List<Map<String, Object?>> rawModules) =>
    !listEquals(rawModules, _lastSyncedCustomJson) &&
    !_customJsonListEquals(rawModules, _lastSyncedCustomJson);

/// Offers the bar's content as parts. Safe to call from every bar.
/// [outside] draws a part in a host that is not a bar.
void registerBarParts({
  Widget Function(String id, KitPartContext part)? outside,
}) {
  _outside = outside ?? _outside;
  kitParts.register(_barParts);
  if (!_customRegistryHooked) {
    _customRegistryHooked = true;
    kitCustomBarModules.addListener(_syncCustomKitPartsFromRegistry);
  }
  _syncCustomKitPartsFromRegistry();
}
