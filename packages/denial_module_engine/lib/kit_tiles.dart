/// Extensible Control Center / Quick Settings tile catalog and custom tile
/// serialization model.
///
/// Pure Dart (no Flutter import) so unit tests run directly under `dart`.
library;

import 'kit_options.dart';

export 'kit_options.dart';

/// Supported grid footprints on the 4-column Control Center tile grid.
enum KitTileSize {
  s1x1(1, 1, '1x1', '1×1'),
  s2x1(2, 1, '2x1', '2×1'),
  s2x2(2, 2, '2x2', '2×2'),
  s4x1(4, 1, '4x1', '4×1'),
  s4x2(4, 2, '4x2', '4×2');

  const KitTileSize(this.w, this.h, this.code, this.gridLabel);

  final int w;
  final int h;
  final String code;
  final String gridLabel;

  static KitTileSize? fromDims(int w, int h) {
    if (w == 1 && h == 1) return KitTileSize.s1x1;
    if (w == 2 && h == 1) return KitTileSize.s2x1;
    if (w == 2 && h == 2) return KitTileSize.s2x2;
    if (w == 4 && h == 1) return KitTileSize.s4x1;
    if (w == 4 && h == 2) return KitTileSize.s4x2;
    return null;
  }

  static KitTileSize? tryParse(Object? value) {
    if (value is! String) return null;
    return switch (value) {
      '1x1' || '1×1' || 's1x1' => KitTileSize.s1x1,
      '2x1' || '2×1' || 's2x1' => KitTileSize.s2x1,
      '2x2' || '2×2' || 's2x2' => KitTileSize.s2x2,
      '4x1' || '4×1' || 's4x1' => KitTileSize.s4x1,
      '4x2' || '4×2' || 's4x2' => KitTileSize.s4x2,
      _ => null,
    };
  }
}

/// Categories for organizing Control Center / Quick Settings tiles.
enum KitTileCategory {
  connectivity('Connectivity'),
  system('System'),
  media('Media'),
  utilities('Utilities'),
  power('Power'),
  custom('Custom');

  const KitTileCategory(this.label);
  final String label;
}

/// Metadata for a registered Control Center / Quick Settings tile.
class KitTileSpec {
  const KitTileSpec({
    required this.id,
    required this.title,
    required this.category,
    required this.supportedSizes,
    required this.defaultSize,
    this.iconName,
    this.description = '',
    this.hasDetailPage = false,
    this.defaultOptions = const <String, Object?>{},
    this.optionsSchema = const <KitPartOption>[],
  });

  final String id;
  final String title;
  final KitTileCategory category;
  final List<KitTileSize> supportedSizes;
  final KitTileSize defaultSize;
  final String? iconName;
  final String description;
  final bool hasDetailPage;
  final Map<String, Object?> defaultOptions;
  final List<KitPartOption> optionsSchema;

  bool get isCustom => category == KitTileCategory.custom;
  bool get resizable => supportedSizes.length > 1;
  bool get hasOptions => optionsSchema.isNotEmpty;

  /// Resolves effective tile options from [optionsSchema], [defaultOptions],
  /// and stored [overrides].
  Map<String, Object?> resolveOptions([Map<String, Object?>? overrides]) =>
      resolveKitOptions(optionsSchema, defaultOptions, overrides);

  /// Resolves a stored `(w, h)` to a supported size for this tile.
  KitTileSize clampSize(int w, int h) {
    final exact = KitTileSize.fromDims(w, h);
    if (exact != null && supportedSizes.contains(exact)) return exact;
    return defaultSize;
  }

  /// Next supported size in cycle order.
  KitTileSize nextSize(KitTileSize current) {
    if (supportedSizes.length <= 1) return current;
    final idx = supportedSizes.indexOf(current);
    return supportedSizes[(idx + 1) % supportedSizes.length];
  }
}

/// Shared Control Center tile registry supporting built-ins, plugin-registered
/// tiles, and user-created custom command/shortcut tiles.
class KitTileRegistry {
  KitTileRegistry() {
    for (final spec in builtins) {
      _specs[spec.id] = spec;
    }
  }

  static const List<KitTileSpec> builtins = <KitTileSpec>[
    KitTileSpec(
      id: 'wifi',
      title: 'Wi-Fi',
      description: 'Wireless toggle and known network picker',
      iconName: 'wifi',
      category: KitTileCategory.connectivity,
      supportedSizes: <KitTileSize>[
        KitTileSize.s1x1,
        KitTileSize.s2x1,
        KitTileSize.s2x2,
      ],
      defaultSize: KitTileSize.s2x1,
      hasDetailPage: true,
    ),
    KitTileSpec(
      id: 'bluetooth',
      title: 'Bluetooth',
      description: 'Bluetooth radio and paired device switcher',
      iconName: 'bluetooth',
      category: KitTileCategory.connectivity,
      supportedSizes: <KitTileSize>[
        KitTileSize.s1x1,
        KitTileSize.s2x1,
        KitTileSize.s2x2,
      ],
      defaultSize: KitTileSize.s2x1,
      hasDetailPage: true,
    ),
    KitTileSpec(
      id: 'airplane',
      title: 'Airplane Mode',
      description: 'Disable Wi-Fi, Bluetooth, and cellular radios together',
      iconName: 'airplane',
      category: KitTileCategory.connectivity,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s1x1,
    ),
    KitTileSpec(
      id: 'media',
      title: 'Now Playing',
      description: 'Media transport and playback controls',
      iconName: 'play.fill',
      category: KitTileCategory.media,
      supportedSizes: <KitTileSize>[
        KitTileSize.s2x1,
        KitTileSize.s2x2,
        KitTileSize.s4x1,
      ],
      defaultSize: KitTileSize.s2x2,
    ),
    KitTileSpec(
      id: 'focus',
      title: 'Focus',
      description: 'Do Not Disturb notification filter',
      iconName: 'moon.fill',
      category: KitTileCategory.utilities,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s2x1,
    ),
    KitTileSpec(
      id: 'caffeine',
      title: 'Caffeine',
      description: 'Keep screen and system awake',
      iconName: 'cup.and.saucer',
      category: KitTileCategory.power,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s2x1,
      hasDetailPage: true,
    ),
    KitTileSpec(
      id: 'dark',
      title: 'Dark Mode',
      description: 'Switch shell and system dark appearance',
      iconName: 'circle.lefthalf.filled',
      category: KitTileCategory.system,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s1x1,
    ),
    KitTileSpec(
      id: 'night',
      title: 'Night Light',
      description: 'Warm color temperature filter',
      iconName: 'sun.max',
      category: KitTileCategory.system,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s1x1,
      hasDetailPage: true,
    ),
    KitTileSpec(
      id: 'screenshot',
      title: 'Screenshot',
      description: 'Capture screen or region',
      iconName: 'camera',
      category: KitTileCategory.utilities,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s1x1,
    ),
    KitTileSpec(
      id: 'colorpicker',
      title: 'Color Picker',
      description: 'Sample a screen pixel color to clipboard',
      iconName: 'eyedropper',
      category: KitTileCategory.utilities,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s1x1,
    ),
    KitTileSpec(
      id: 'clipboard',
      title: 'Clipboard',
      description: 'Open clipboard history',
      iconName: 'doc.on.clipboard',
      category: KitTileCategory.utilities,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s1x1,
    ),
    KitTileSpec(
      id: 'wallpaper',
      title: 'Wallpaper',
      description: 'Open wallpaper selector',
      iconName: 'photo',
      category: KitTileCategory.system,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s1x1,
    ),
    KitTileSpec(
      id: 'power',
      title: 'Power Mode',
      description: 'Cycle power-save, balanced and performance profiles',
      iconName: 'bolt',
      category: KitTileCategory.power,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s1x1,
    ),
    KitTileSpec(
      id: 'powermode',
      title: 'Power Profile',
      description: 'System & GPU power profile selector',
      iconName: 'bolt.circle',
      category: KitTileCategory.power,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s2x1,
      hasDetailPage: true,
    ),
    KitTileSpec(
      id: 'recording',
      title: 'Screen Recording',
      description: 'Start or stop screen capture',
      iconName: 'record.circle',
      category: KitTileCategory.utilities,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s1x1,
    ),
    KitTileSpec(
      id: 'rotateLock',
      title: 'Rotation Lock',
      description: 'Lock or unlock automatic display orientation',
      iconName: 'lock.rotation',
      category: KitTileCategory.system,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s1x1,
    ),
    KitTileSpec(
      id: 'input',
      title: 'Touchpad',
      description: 'Tap-to-click and natural scrolling quick toggles',
      iconName: 'rectangle.and.hand.point.up.left',
      category: KitTileCategory.system,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s2x1,
      hasDetailPage: true,
    ),
    KitTileSpec(
      id: 'display',
      title: 'Display',
      description: 'Brightness slider and per-output display controls',
      iconName: 'sun.max.fill',
      category: KitTileCategory.system,
      supportedSizes: <KitTileSize>[KitTileSize.s2x1, KitTileSize.s4x1],
      defaultSize: KitTileSize.s4x1,
      hasDetailPage: true,
    ),
    KitTileSpec(
      id: 'sound',
      title: 'Sound',
      description: 'Volume slider and output device picker',
      iconName: 'speaker.wave.3.fill',
      category: KitTileCategory.media,
      supportedSizes: <KitTileSize>[KitTileSize.s2x1, KitTileSize.s4x1],
      defaultSize: KitTileSize.s4x1,
      hasDetailPage: true,
    ),
    KitTileSpec(
      id: 'battery',
      title: 'Battery',
      description: 'Charge status, health and power telemetry',
      iconName: 'battery.full',
      category: KitTileCategory.power,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s2x1,
      hasDetailPage: true,
    ),
    KitTileSpec(
      id: 'lock',
      title: 'Lock Screen',
      description: 'Lock the current session immediately',
      iconName: 'lock.fill',
      category: KitTileCategory.power,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s1x1,
    ),
    KitTileSpec(
      id: 'desktop',
      title: 'Show Desktop',
      description: 'Minimize or restore active windows',
      iconName: 'desktopcomputer',
      category: KitTileCategory.utilities,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s1x1,
    ),
    KitTileSpec(
      id: 'search',
      title: 'Search',
      description: 'Open shell launcher search',
      iconName: 'magnifyingglass',
      category: KitTileCategory.utilities,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s1x1,
    ),
    KitTileSpec(
      id: 'settings',
      title: 'Settings',
      description: 'Open Shell Settings',
      iconName: 'gearshape',
      category: KitTileCategory.system,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s1x1,
    ),
    KitTileSpec(
      id: 'timer',
      title: 'Timer',
      description: 'Quick countdown timer',
      iconName: 'timer',
      category: KitTileCategory.utilities,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s2x1,
    ),
    KitTileSpec(
      id: 'session',
      title: 'Power Row',
      description: 'Sleep, restart, power off and log out actions',
      iconName: 'power',
      category: KitTileCategory.power,
      supportedSizes: <KitTileSize>[KitTileSize.s4x1],
      defaultSize: KitTileSize.s4x1,
    ),
    KitTileSpec(
      id: 'stageManager',
      title: 'Stage Manager',
      description: 'Toggle macOS-style Stage Manager window piles',
      iconName: 'rectangle.stack',
      category: KitTileCategory.system,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s2x1,
    ),
    KitTileSpec(
      id: 'airdrop',
      title: 'AirDrop',
      description: 'Share files on LAN via LocalSend',
      iconName: 'wifi',
      category: KitTileCategory.connectivity,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s2x1,
    ),
    KitTileSpec(
      id: 'kbdBacklight',
      title: 'Keyboard Brightness',
      description: 'Hardware keyboard backlight brightness slider',
      iconName: 'keyboard',
      category: KitTileCategory.system,
      supportedSizes: <KitTileSize>[KitTileSize.s2x1, KitTileSize.s4x1],
      defaultSize: KitTileSize.s4x1,
    ),
    KitTileSpec(
      id: 'vpn',
      title: 'VPN',
      description: 'Connect or disconnect active VPN tunnel',
      iconName: 'lock.shield.fill',
      category: KitTileCategory.connectivity,
      supportedSizes: <KitTileSize>[KitTileSize.s1x1, KitTileSize.s2x1],
      defaultSize: KitTileSize.s1x1,
    ),
    KitTileSpec(
      id: 'weather',
      title: 'Weather',
      description: 'Live weather conditions and temperature badge',
      iconName: 'cloud.sun.fill',
      category: KitTileCategory.utilities,
      supportedSizes: <KitTileSize>[
        KitTileSize.s1x1,
        KitTileSize.s2x1,
        KitTileSize.s2x2,
      ],
      defaultSize: KitTileSize.s2x1,
    ),
    KitTileSpec(
      id: 'vitals',
      title: 'System Vitals',
      description: 'Live CPU, memory, and thermal monitor tile',
      iconName: 'cpu',
      category: KitTileCategory.system,
      supportedSizes: <KitTileSize>[
        KitTileSize.s1x1,
        KitTileSize.s2x1,
        KitTileSize.s2x2,
        KitTileSize.s4x2,
      ],
      defaultSize: KitTileSize.s2x1,
      hasDetailPage: true,
    ),
    KitTileSpec(
      id: 'vitals_graph',
      title: 'Telemetry Graph',
      description: 'Live CPU history curve with GPU, RAM, and temperature',
      iconName: 'cpu',
      category: KitTileCategory.system,
      supportedSizes: <KitTileSize>[KitTileSize.s2x2, KitTileSize.s4x2],
      defaultSize: KitTileSize.s4x2,
      hasDetailPage: true,
    ),
    KitTileSpec(
      id: 'vitals_bars',
      title: 'Telemetry Bars',
      description: 'Horizontal CPU, memory, and GPU load meters',
      iconName: 'cpu',
      category: KitTileCategory.system,
      supportedSizes: <KitTileSize>[
        KitTileSize.s2x1,
        KitTileSize.s2x2,
        KitTileSize.s4x1,
      ],
      defaultSize: KitTileSize.s2x2,
      hasDetailPage: true,
    ),
    KitTileSpec(
      id: 'vitals_rings',
      title: 'Telemetry Rings',
      description: 'Circular CPU, memory, and GPU load gauges',
      iconName: 'cpu',
      category: KitTileCategory.system,
      supportedSizes: <KitTileSize>[KitTileSize.s2x2, KitTileSize.s4x2],
      defaultSize: KitTileSize.s2x2,
      hasDetailPage: true,
    ),
    KitTileSpec(
      id: 'media_waveform',
      title: 'Media Waveform',
      description: 'Now Playing card with artwork progress ring and waveform scrub strip',
      iconName: 'speaker.wave.3.fill',
      category: KitTileCategory.media,
      supportedSizes: <KitTileSize>[
        KitTileSize.s2x2,
        KitTileSize.s4x1,
        KitTileSize.s4x2,
      ],
      defaultSize: KitTileSize.s4x2,
      hasDetailPage: true,
    ),
  ];

  final Map<String, KitTileSpec> _specs = <String, KitTileSpec>{};
  final List<void Function()> _listeners = <void Function()>[];

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  List<KitTileSpec> get all => List<KitTileSpec>.unmodifiable(_specs.values);

  KitTileSpec? byId(String id) => _specs[id];

  List<KitTileSpec> byCategory(KitTileCategory category) => <KitTileSpec>[
    for (final spec in _specs.values)
      if (spec.category == category) spec,
  ];

  /// Registers or replaces a plugin/declarative tile spec.
  void register(KitTileSpec spec) {
    _specs[spec.id] = spec;
    _notify();
  }

  /// Removes a registered tile spec by [id].
  void unregister(String id) {
    if (_specs.remove(id) != null) {
      _notify();
    }
  }
}

/// Process-wide Control Center tile registry shared across Denial shell plugins.
final KitTileRegistry kitTileRegistry = KitTileRegistry();
