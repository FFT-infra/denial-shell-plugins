/// Extensible widget catalog, sizing math, and custom widget definitions.
///
/// Desktop notification-centre and grid widget registry with snap-to-grid
/// registry (`DeskCenterConfigService` + `WidgetResizeHandle`): supports built-in
/// S/M/L widgets as well as user-defined custom command, shortcut, and note
/// widgets persisted as JSON.
///
/// Pure Dart (no Flutter import) so unit tests run directly under `dart`.
library;

import 'dart:math' as math;

import 'kit_options.dart';

export 'kit_options.dart';

/// Standard widget grid footprints on the 2-column Notification Centre grid.
enum KitWidgetSize {
  small(1, 1, 'Small', '1×1'),
  medium(2, 1, 'Medium', '2×1'),
  large(2, 2, 'Large', '2×2');

  const KitWidgetSize(this.w, this.h, this.label, this.gridLabel);

  final int w;
  final int h;
  final String label;
  final String gridLabel;

  String get code => '${w}x$h';

  static KitWidgetSize? fromDims(int w, int h) {
    if (w <= 1 && h <= 1) return KitWidgetSize.small;
    if (w >= 2 && h <= 1) return KitWidgetSize.medium;
    if (w >= 2 && h >= 2) return KitWidgetSize.large;
    return null;
  }

  static KitWidgetSize? tryParse(Object? value) {
    if (value is! String) return null;
    return switch (value) {
      'small' || '1x1' => KitWidgetSize.small,
      'medium' || '2x1' => KitWidgetSize.medium,
      'large' || '2x2' => KitWidgetSize.large,
      _ => null,
    };
  }
}

/// Gallery categories for organizing built-in and custom widgets.
enum KitWidgetCategory {
  essentials('Essentials'),
  system('System'),
  media('Media'),
  productivity('Productivity'),
  custom('Custom');

  const KitWidgetCategory(this.label);
  final String label;
}

/// Kind of user-created custom widget.
enum KitCustomWidgetKind {
  /// Runs a shell command periodically (or on tap) and displays its output.
  command,

  /// Launches a command or app on tap.
  shortcut,

  /// Editable sticky note card.
  note;

  static KitCustomWidgetKind parse(Object? value) => switch (value) {
    'command' => KitCustomWidgetKind.command,
    'shortcut' => KitCustomWidgetKind.shortcut,
    'note' => KitCustomWidgetKind.note,
    _ => KitCustomWidgetKind.note,
  };
}

/// Visual output format for custom command/metric widgets.
enum KitCustomWidgetFormat {
  text,
  gauge,
  badge,
  progress;

  static KitCustomWidgetFormat parse(Object? value) => switch (value) {
    'gauge' => KitCustomWidgetFormat.gauge,
    'badge' => KitCustomWidgetFormat.badge,
    'progress' => KitCustomWidgetFormat.progress,
    _ => KitCustomWidgetFormat.text,
  };
}

/// A user-defined custom widget persisted in shell config JSON.
class KitCustomWidgetDef {
  const KitCustomWidgetDef({
    required this.id,
    required this.title,
    required this.kind,
    this.subtitle = '',
    this.iconName,
    this.command = '',
    this.noteText = '',
    this.refreshSeconds = 30,
    this.accentRgb,
    this.format = KitCustomWidgetFormat.text,
    this.showHeader = true,
    this.unit = '',
    this.maxValue,
    this.supportedSizes = const <KitWidgetSize>[
      KitWidgetSize.small,
      KitWidgetSize.medium,
      KitWidgetSize.large,
    ],
    this.defaultSize = KitWidgetSize.medium,
  });

  final String id;
  final String title;
  final KitCustomWidgetKind kind;
  final String subtitle;
  final String? iconName;
  final String command;
  final String noteText;
  final int refreshSeconds;
  final int? accentRgb;
  final KitCustomWidgetFormat format;
  final bool showHeader;
  final String unit;
  final double? maxValue;
  final List<KitWidgetSize> supportedSizes;
  final KitWidgetSize defaultSize;

  KitCustomWidgetDef copyWith({
    String? title,
    KitCustomWidgetKind? kind,
    String? subtitle,
    String? iconName,
    bool clearIconName = false,
    String? command,
    String? noteText,
    int? refreshSeconds,
    int? accentRgb,
    bool clearAccentRgb = false,
    KitCustomWidgetFormat? format,
    bool? showHeader,
    String? unit,
    double? maxValue,
    bool clearMaxValue = false,
    List<KitWidgetSize>? supportedSizes,
    KitWidgetSize? defaultSize,
  }) => KitCustomWidgetDef(
    id: id,
    title: title ?? this.title,
    kind: kind ?? this.kind,
    subtitle: subtitle ?? this.subtitle,
    iconName: clearIconName ? null : (iconName ?? this.iconName),
    command: command ?? this.command,
    noteText: noteText ?? this.noteText,
    refreshSeconds: refreshSeconds ?? this.refreshSeconds,
    accentRgb: clearAccentRgb ? null : (accentRgb ?? this.accentRgb),
    format: format ?? this.format,
    showHeader: showHeader ?? this.showHeader,
    unit: unit ?? this.unit,
    maxValue: clearMaxValue ? null : (maxValue ?? this.maxValue),
    supportedSizes: supportedSizes ?? this.supportedSizes,
    defaultSize: defaultSize ?? this.defaultSize,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    'kind': kind.name,
    if (subtitle.isNotEmpty) 'subtitle': subtitle,
    if (iconName != null && iconName!.isNotEmpty) 'iconName': iconName,
    if (command.isNotEmpty) 'command': command,
    if (noteText.isNotEmpty) 'noteText': noteText,
    'refreshSeconds': refreshSeconds,
    if (accentRgb != null) 'accentRgb': accentRgb,
    'format': format.name,
    'showHeader': showHeader,
    if (unit.isNotEmpty) 'unit': unit,
    if (maxValue != null) 'maxValue': maxValue,
    'defaultSize': defaultSize.name,
  };

  static KitCustomWidgetDef? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final title = raw['title'];
    if (id is! String || id.isEmpty || title is! String || title.isEmpty) {
      return null;
    }
    final refresh = raw['refreshSeconds'];
    final rgb = raw['accentRgb'];
    final iconName = raw['iconName'];
    final maxVal = raw['maxValue'];
    return KitCustomWidgetDef(
      id: id.startsWith('custom.') ? id : 'custom.$id',
      title: title,
      kind: KitCustomWidgetKind.parse(raw['kind']),
      subtitle: raw['subtitle'] is String ? raw['subtitle'] as String : '',
      iconName: iconName is String && iconName.isNotEmpty ? iconName : null,
      command: raw['command'] is String ? raw['command'] as String : '',
      noteText: raw['noteText'] is String ? raw['noteText'] as String : '',
      refreshSeconds: refresh is num
          ? refresh.round().clamp(0, 3600)
          : 30,
      accentRgb: rgb is int ? rgb : null,
      format: KitCustomWidgetFormat.parse(raw['format']),
      showHeader: raw['showHeader'] is bool ? raw['showHeader'] as bool : true,
      unit: raw['unit'] is String ? raw['unit'] as String : '',
      maxValue: maxVal is num && maxVal.isFinite && maxVal > 0
          ? maxVal.toDouble()
          : null,
      defaultSize:
          KitWidgetSize.tryParse(raw['defaultSize']) ?? KitWidgetSize.medium,
    );
  }
}

/// Metadata for a registered widget (built-in or custom).
class KitWidgetSpec {
  const KitWidgetSpec({
    required this.id,
    required this.title,
    required this.category,
    required this.supportedSizes,
    required this.defaultSize,
    this.description = '',
    this.iconName,
    this.defaultOptions = const <String, Object?>{},
    this.optionsSchema = const <KitPartOption>[],
    this.custom,
  });

  final String id;
  final String title;
  final KitWidgetCategory category;
  final List<KitWidgetSize> supportedSizes;
  final KitWidgetSize defaultSize;
  final String description;
  final String? iconName;
  final Map<String, Object?> defaultOptions;
  final List<KitPartOption> optionsSchema;
  final KitCustomWidgetDef? custom;

  bool get isCustom => custom != null;
  bool get resizable => supportedSizes.length > 1;
  bool get hasOptions => optionsSchema.isNotEmpty;

  /// Resolves effective widget options from [optionsSchema], [defaultOptions],
  /// and stored [overrides].
  Map<String, Object?> resolveOptions([Map<String, Object?>? overrides]) =>
      resolveKitOptions(optionsSchema, defaultOptions, overrides);

  /// Resolves a stored `(w, h)` to the nearest supported size for this widget.
  KitWidgetSize clampSize(int w, int h) {
    final exact = KitWidgetSize.fromDims(w, h);
    if (exact != null && supportedSizes.contains(exact)) return exact;
    return defaultSize;
  }

  /// Next supported size in cycle order (used when clicking the resize handle).
  KitWidgetSize nextSize(KitWidgetSize current) {
    if (supportedSizes.length <= 1) return current;
    final idx = supportedSizes.indexOf(current);
    return supportedSizes[(idx + 1) % supportedSizes.length];
  }
}

/// Magnetic corner-resize snapping math:
/// given the starting size, pointer drag delta `(dx, dy)`, cell side, and gap,
/// snaps cleanly to the closest supported [KitWidgetSize].
KitWidgetSize snapWidgetResize({
  required KitWidgetSize current,
  required List<KitWidgetSize> supported,
  required double dx,
  required double dy,
  required double cell,
  required double gap,
}) {
  if (supported.length <= 1) return current;
  final step = math.max(1.0, cell + gap);
  final startW = current.w * cell + (current.w - 1) * gap;
  final startH = current.h * cell + (current.h - 1) * gap;
  final targetW = startW + dx;
  final targetH = startH + dy;
  // Bias slightly past 40% of a cell stride so resizing feels crisp & magnetic.
  final wantCols = targetW >= cell + step * 0.42 ? 2 : 1;
  final wantRows = targetH >= cell + step * 0.42 ? 2 : 1;
  final desired = KitWidgetSize.fromDims(wantCols, wantRows) ?? current;
  if (supported.contains(desired)) return desired;
  // Pick closest supported size in Manhattan distance (w, h).
  var best = current;
  var bestDist = 999;
  for (final candidate in supported) {
    final dist = (candidate.w - wantCols).abs() + (candidate.h - wantRows).abs();
    if (dist < bestDist) {
      bestDist = dist;
      best = candidate;
    }
  }
  return best;
}

/// Shared widget registry supporting built-ins, plugin-registered widgets, and
/// user-created custom widgets.
class KitWidgetRegistry {
  KitWidgetRegistry() {
    for (final spec in builtins) {
      _specs[spec.id] = spec;
    }
  }

  static const List<KitWidgetSpec> builtins = <KitWidgetSpec>[
    KitWidgetSpec(
      id: 'calendar',
      title: 'Calendar',
      description: 'Today and monthly calendar grid',
      iconName: 'calendar',
      category: KitWidgetCategory.essentials,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
      optionsSchema: <KitPartOption>[
        KitPartOption.toggle(
          key: 'mondayFirst',
          label: 'Start week on Monday',
          defaultValue: true,
        ),
        KitPartOption.toggle(
          key: 'showWeekNumbers',
          label: 'Show week numbers',
          defaultValue: false,
        ),
      ],
    ),
    KitWidgetSpec(
      id: 'clock',
      title: 'Clock',
      description: 'Analog or digital local clock',
      iconName: 'clock',
      category: KitWidgetCategory.essentials,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.small,
      optionsSchema: <KitPartOption>[
        KitPartOption.toggle(
          key: 'digital',
          label: 'Digital face',
          defaultValue: false,
        ),
        KitPartOption.toggle(
          key: 'format24h',
          label: '24-hour time',
          defaultValue: true,
        ),
        KitPartOption.toggle(
          key: 'showSeconds',
          label: 'Show seconds',
          defaultValue: false,
        ),
      ],
    ),
    KitWidgetSpec(
      id: 'worldclock',
      title: 'World Clock',
      description: 'Multiple city dials with day/night faces',
      iconName: 'globe',
      category: KitWidgetCategory.essentials,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
    ),
    KitWidgetSpec(
      id: 'weather',
      title: 'Weather',
      description: 'Current conditions and forecast for your city',
      iconName: 'sun.max.fill',
      category: KitWidgetCategory.essentials,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
      optionsSchema: <KitPartOption>[
        KitPartOption.text(
          key: 'city',
          label: 'City',
          defaultValue: 'Beijing',
          placeholder: 'Beijing',
        ),
        KitPartOption.choice(
          key: 'unit',
          label: 'Temperature unit',
          defaultValue: 'c',
          choices: <KitOptionChoice>[
            KitOptionChoice(value: 'c', label: '°C'),
            KitOptionChoice(value: 'f', label: '°F'),
          ],
        ),
      ],
    ),
    KitWidgetSpec(
      id: 'battery',
      title: 'Battery',
      description: 'Host and peripheral charge levels',
      iconName: 'battery.full',
      category: KitWidgetCategory.system,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
    ),
    KitWidgetSpec(
      id: 'cpu',
      title: 'System Monitor',
      description: 'CPU, GPU, memory, swap, temperature and load',
      iconName: 'cpu',
      category: KitWidgetCategory.system,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
      optionsSchema: <KitPartOption>[
        KitPartOption.intRange(
          key: 'pollMs',
          label: 'Refresh interval',
          defaultValue: 2000,
          min: 500,
          max: 10000,
          step: 500,
          unit: 'ms',
        ),
      ],
    ),
    KitWidgetSpec(
      id: 'storage',
      title: 'Storage',
      description: 'Mounted filesystems, disk usage and free capacity',
      iconName: 'internaldrive',
      category: KitWidgetCategory.system,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
    ),
    KitWidgetSpec(
      id: 'network',
      title: 'Network',
      description: 'Active interface, SSID and live throughput sparkline',
      iconName: 'network',
      category: KitWidgetCategory.system,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
    ),
    KitWidgetSpec(
      id: 'media',
      title: 'Now Playing',
      description: 'Playback artwork, controls and output switch',
      iconName: 'play.fill',
      category: KitWidgetCategory.media,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
    ),
    KitWidgetSpec(
      id: 'audio',
      title: 'Audio Mixer',
      description: 'Per-app volume sliders and output device switcher',
      iconName: 'speaker.wave.3',
      category: KitWidgetCategory.media,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
    ),
    KitWidgetSpec(
      id: 'timer',
      title: 'Timer',
      description: 'Quick countdown synced with Dynamic Island',
      iconName: 'timer',
      category: KitWidgetCategory.productivity,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
      ],
      defaultSize: KitWidgetSize.medium,
    ),
    KitWidgetSpec(
      id: 'pomodoro',
      title: 'Pomodoro',
      description: 'Focus and break cycles synced with Dynamic Island & DND',
      iconName: 'timer',
      category: KitWidgetCategory.productivity,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
      optionsSchema: <KitPartOption>[
        KitPartOption.intRange(
          key: 'focusMinutes',
          label: 'Focus duration',
          defaultValue: 25,
          min: 5,
          max: 90,
          step: 5,
          unit: 'm',
        ),
        KitPartOption.intRange(
          key: 'breakMinutes',
          label: 'Break duration',
          defaultValue: 5,
          min: 1,
          max: 30,
          step: 1,
          unit: 'm',
        ),
        KitPartOption.toggle(
          key: 'autoDnd',
          label: 'Enable Do Not Disturb while focusing',
          defaultValue: false,
        ),
      ],
    ),
    KitWidgetSpec(
      id: 'reminders',
      title: 'Reminders',
      description: 'Checkable local tasks and quick notes',
      iconName: 'checkmark',
      category: KitWidgetCategory.productivity,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
    ),
    KitWidgetSpec(
      id: 'notes',
      title: 'Notes',
      description: 'Inline editable scratchpad saved automatically',
      iconName: 'note.text',
      category: KitWidgetCategory.productivity,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
    ),
    KitWidgetSpec(
      id: 'quickactions',
      title: 'Quick Actions',
      description: 'Fast toggles for theme, night light and capture',
      iconName: 'square.grid',
      category: KitWidgetCategory.productivity,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
      ],
      defaultSize: KitWidgetSize.medium,
    ),
    KitWidgetSpec(
      id: 'shortcuts',
      title: 'Shortcuts',
      description: 'Searchable compositor keybindings cheat-sheet',
      iconName: 'keyboard',
      category: KitWidgetCategory.productivity,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.large,
    ),
    KitWidgetSpec(
      id: 'wallpaper',
      title: 'Wallpaper',
      description: 'Quick wallpaper picker and theme toggle',
      iconName: 'photo',
      category: KitWidgetCategory.essentials,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
    ),
    KitWidgetSpec(
      id: 'launcher',
      title: 'App Launcher',
      description: 'Pinned favorite applications and quick commands',
      iconName: 'square.grid.2x2',
      category: KitWidgetCategory.productivity,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
    ),
    KitWidgetSpec(
      id: 'calculator',
      title: 'Calculator',
      description: 'Quick math expression evaluator and keypad',
      iconName: 'calculate',
      category: KitWidgetCategory.productivity,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
      optionsSchema: <KitPartOption>[
        KitPartOption.toggle(
          key: 'showHistory',
          label: 'Show History',
          defaultValue: true,
        ),
      ],
    ),
    KitWidgetSpec(
      id: 'colorpicker',
      title: 'Color Picker',
      description: 'Sample screen pixel colors and copy HEX/RGB/HSL',
      iconName: 'colorize',
      category: KitWidgetCategory.productivity,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.small,
      optionsSchema: <KitPartOption>[
        KitPartOption.choice(
          key: 'defaultFormat',
          label: 'Default Format',
          defaultValue: 'hex',
          choices: <KitOptionChoice>[
            KitOptionChoice(value: 'hex', label: 'HEX'),
            KitOptionChoice(value: 'rgb', label: 'RGB'),
            KitOptionChoice(value: 'hsl', label: 'HSL'),
          ],
        ),
      ],
    ),
    KitWidgetSpec(
      id: 'updates',
      title: 'System Updates',
      description: 'Pending DNF and Flatpak package updates',
      iconName: 'system_update',
      category: KitWidgetCategory.system,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
      optionsSchema: <KitPartOption>[
        KitPartOption.toggle(
          key: 'includeFlatpak',
          label: 'Include Flatpak',
          defaultValue: true,
        ),
      ],
    ),
    KitWidgetSpec(
      id: 'processes',
      title: 'Top Processes',
      description: 'Live CPU and memory consumers with quick terminate',
      iconName: 'memory',
      category: KitWidgetCategory.system,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.large,
      optionsSchema: <KitPartOption>[
        KitPartOption.choice(
          key: 'sortBy',
          label: 'Sort By',
          defaultValue: 'cpu',
          choices: <KitOptionChoice>[
            KitOptionChoice(value: 'cpu', label: 'CPU'),
            KitOptionChoice(value: 'memory', label: 'Memory'),
          ],
        ),
        KitPartOption.intRange(
          key: 'maxRows',
          label: 'Max Rows',
          defaultValue: 6,
          min: 3,
          max: 12,
        ),
      ],
    ),
    KitWidgetSpec(
      id: 'sysinfo',
      title: 'System Info',
      description: 'OS, kernel, uptime, CPU, GPU and memory summary',
      iconName: 'info',
      category: KitWidgetCategory.system,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
      optionsSchema: <KitPartOption>[
        KitPartOption.toggle(
          key: 'showKernel',
          label: 'Show Kernel',
          defaultValue: true,
        ),
      ],
    ),
    KitWidgetSpec(
      id: 'stopwatch',
      title: 'Stopwatch',
      description: 'Precision timer with split laps',
      iconName: 'timer',
      category: KitWidgetCategory.productivity,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
      optionsSchema: <KitPartOption>[
        KitPartOption.toggle(
          key: 'showLaps',
          label: 'Show Laps',
          defaultValue: true,
        ),
      ],
    ),
    KitWidgetSpec(
      id: 'wifi',
      title: 'Wi-Fi',
      description: 'Quick wireless toggle and network switcher',
      iconName: 'wifi',
      category: KitWidgetCategory.system,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
      ],
      defaultSize: KitWidgetSize.medium,
      optionsSchema: <KitPartOption>[
        KitPartOption.toggle(
          key: 'showIp',
          label: 'Show IP Address',
          defaultValue: true,
        ),
      ],
    ),
    KitWidgetSpec(
      id: 'bluetooth',
      title: 'Bluetooth',
      description: 'Quick Bluetooth toggle and paired devices',
      iconName: 'bluetooth',
      category: KitWidgetCategory.system,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
      ],
      defaultSize: KitWidgetSize.medium,
      optionsSchema: <KitPartOption>[
        KitPartOption.toggle(
          key: 'showBattery',
          label: 'Show Battery',
          defaultValue: true,
        ),
      ],
    ),
    KitWidgetSpec(
      id: 'todo',
      title: 'Todo List',
      description: 'Quick tasks with check-off, filters, and persisted items',
      iconName: 'checklist',
      category: KitWidgetCategory.productivity,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
      optionsSchema: <KitPartOption>[
        KitPartOption.toggle(
          key: 'showCompleted',
          label: 'Show Completed',
          defaultValue: true,
        ),
      ],
    ),
    KitWidgetSpec(
      id: 'countdown',
      title: 'Countdown',
      description: 'Days and hours remaining until upcoming milestones',
      iconName: 'event',
      category: KitWidgetCategory.productivity,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
      optionsSchema: <KitPartOption>[
        KitPartOption.toggle(
          key: 'showHours',
          label: 'Show Hours',
          defaultValue: true,
        ),
      ],
    ),
    KitWidgetSpec(
      id: 'vpn',
      title: 'VPN & Tailscale',
      description: 'Active WireGuard/OpenVPN/Tailscale tunnels and quick controls',
      iconName: 'vpn_lock',
      category: KitWidgetCategory.system,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
      optionsSchema: <KitPartOption>[
        KitPartOption.text(
          key: 'connectCommand',
          label: 'Connect Command',
          defaultValue: '',
          placeholder: 'tailscale up',
        ),
        KitPartOption.text(
          key: 'disconnectCommand',
          label: 'Disconnect Command',
          defaultValue: '',
          placeholder: 'tailscale down',
        ),
      ],
    ),
    KitWidgetSpec(
      id: 'tally',
      title: 'Counters',
      description: 'Named habit or work counters with goal progress',
      iconName: 'exposure_plus_1',
      category: KitWidgetCategory.productivity,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.small,
      optionsSchema: <KitPartOption>[
        KitPartOption.intRange(
          key: 'defaultGoal',
          label: 'Default Goal',
          defaultValue: 8,
          min: 1,
          max: 100,
          step: 1,
        ),
      ],
    ),
    KitWidgetSpec(
      id: 'batteries',
      title: 'Device Batteries',
      description: 'Multi-device charge rings and live watt draw via UPower',
      iconName: 'battery_charging_full',
      category: KitWidgetCategory.system,
      supportedSizes: <KitWidgetSize>[
        KitWidgetSize.small,
        KitWidgetSize.medium,
        KitWidgetSize.large,
      ],
      defaultSize: KitWidgetSize.medium,
      optionsSchema: <KitPartOption>[
        KitPartOption.toggle(
          key: 'showWatts',
          label: 'Show Watts',
          defaultValue: true,
        ),
      ],
    ),
  ];

  final Map<String, KitWidgetSpec> _specs = <String, KitWidgetSpec>{};
  final List<void Function()> _listeners = <void Function()>[];

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  List<KitWidgetSpec> get all => List<KitWidgetSpec>.unmodifiable(_specs.values);

  List<KitCustomWidgetDef> get customDefs => <KitCustomWidgetDef>[
    for (final spec in _specs.values)
      if (spec.custom != null) spec.custom!,
  ];

  KitWidgetSpec? byId(String id) => _specs[id];

  /// Registers a third-party/plugin widget spec.
  void register(KitWidgetSpec spec) {
    _specs[spec.id] = spec;
    _notify();
  }

  /// Removes a registered non-builtin (or previously registered) widget spec.
  void unregister(String id) {
    if (_specs.remove(id) != null) {
      _notify();
    }
  }

  /// Registers or updates a user custom widget.
  void registerCustom(KitCustomWidgetDef def, {bool notify = true}) {
    _specs[def.id] = KitWidgetSpec(
      id: def.id,
      title: def.title,
      description: def.subtitle.isNotEmpty
          ? def.subtitle
          : switch (def.kind) {
              KitCustomWidgetKind.command => 'Command output card',
              KitCustomWidgetKind.shortcut => 'Quick launch shortcut',
              KitCustomWidgetKind.note => 'Sticky note card',
            },
      iconName: def.iconName,
      category: KitWidgetCategory.custom,
      supportedSizes: def.supportedSizes,
      defaultSize: def.defaultSize,
      custom: def,
    );
    if (notify) _notify();
  }

  void removeCustom(String id) {
    final existing = _specs[id];
    if (existing == null || !existing.isCustom) return;
    _specs.remove(id);
    _notify();
  }

  /// Loads persisted custom widget definitions from a JSON list.
  ///
  /// Pass `notify: false` during lazy startup hydration so listeners are not
  /// triggered synchronously inside a widget `build()`.
  void loadCustomJson(Object? raw, {bool notify = true}) {
    _specs.removeWhere((_, spec) => spec.isCustom);
    if (raw is List) {
      for (final item in raw) {
        final def = KitCustomWidgetDef.fromJson(item);
        if (def != null) registerCustom(def, notify: false);
      }
    }
    if (notify) _notify();
  }

  List<Map<String, Object?>> exportCustomJson() => <Map<String, Object?>>[
    for (final def in customDefs) def.toJson(),
  ];

  /// Generates a unique `custom.<slug>` id.
  String freshCustomId(String title) {
    final slug = title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final base = slug.isEmpty ? 'widget' : slug;
    var candidate = 'custom.$base';
    var n = 2;
    while (_specs.containsKey(candidate)) {
      candidate = 'custom.${base}_$n';
      n++;
    }
    return candidate;
  }
}

/// Process-wide widget registry shared across Denial shell plugins.
final KitWidgetRegistry kitWidgetRegistry = KitWidgetRegistry();
