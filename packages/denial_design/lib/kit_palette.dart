/// A look's own colours, as data: one set of tones for the dark appearance
/// and one for the light. A look that names a palette draws its panels, its
/// text and its lines in these in place of the shell's.
///
/// No Flutter import, so the tables and their JSON run as an ordinary Dart
/// test. Colours are 0xRRGGBB and are written `#rrggbb` in JSON.
library;

export 'src/kit_palette_seed.dart';

/// `#rrggbb` (the `#` may be left out) as 0xRRGGBB, or null.
int? kitParseRgb(Object? value) {
  if (value is! String) return null;
  final text = value.startsWith('#') ? value.substring(1) : value;
  if (text.length != 6) return null;
  return int.tryParse(text, radix: 16);
}

String kitRgbText(int rgb) =>
    '#${(rgb & 0xffffff).toRadixString(16).padLeft(6, '0')}';

/// The tones of one appearance.
class KitTones {
  const KitTones({
    required this.background,
    required this.surface,
    required this.raised,
    required this.text,
    required this.subtext,
    required this.faint,
    required this.outline,
    required this.accent,
    required this.onAccent,
  });

  /// What lies under everything, and what a panel is filled with.
  final int background;
  final int surface;

  /// A control or a tile standing on a panel.
  final int raised;

  /// Ink in three strengths.
  final int text;
  final int subtext;
  final int faint;

  /// Lines.
  final int outline;

  final int accent;
  final int onAccent;

  static const List<String> keys = <String>[
    'background',
    'surface',
    'raised',
    'text',
    'subtext',
    'faint',
    'outline',
    'accent',
    'onAccent',
  ];

  List<int> get _values => <int>[
    background,
    surface,
    raised,
    text,
    subtext,
    faint,
    outline,
    accent,
    onAccent,
  ];

  Map<String, Object?> toJson() => <String, Object?>{
    for (var index = 0; index < keys.length; index++)
      keys[index]: kitRgbText(_values[index]),
  };

  /// [json] over [base], tone by tone: a missing or malformed tone keeps
  /// the one of [base].
  static KitTones fromJson(Object? json, KitTones base) {
    final map = json is Map ? json : const <Object?, Object?>{};
    final from = base._values;
    int at(int index) => kitParseRgb(map[keys[index]]) ?? from[index];
    return KitTones(
      background: at(0),
      surface: at(1),
      raised: at(2),
      text: at(3),
      subtext: at(4),
      faint: at(5),
      outline: at(6),
      accent: at(7),
      onAccent: at(8),
    );
  }
}

class KitPalette {
  const KitPalette({
    required this.id,
    required this.label,
    required this.dark,
    required this.light,
  });

  final String id;
  final String label;
  final KitTones dark;
  final KitTones light;

  KitTones of({required bool dark}) => dark ? this.dark : light;

  /// A palette that ships is written by its id alone; any other in full.
  Object toJson() => identical(byId(id), this)
      ? id
      : <String, Object?>{
          'id': id,
          'label': label,
          'dark': dark.toJson(),
          'light': light.toJson(),
        };

  /// An id of [all], or a palette written in full over [base] (the graphite
  /// one when the look had none). Anything else is no palette.
  static KitPalette? fromJson(Object? json, {KitPalette? base}) {
    if (json is String) return byId(json);
    if (json is! Map) return null;
    final under = base ?? graphite;
    final id = json['id'];
    final label = json['label'];
    return KitPalette(
      id: id is String && id.isNotEmpty ? id : 'custom',
      label: label is String ? label : 'Custom',
      dark: KitTones.fromJson(json['dark'], under.dark),
      light: KitTones.fromJson(json['light'], under.light),
    );
  }

  static KitPalette? byId(String? id) {
    for (final palette in all) {
      if (palette.id == id) return palette;
    }
    return null;
  }

  /// A neutral grey with a blue accent; what a palette written in part
  /// falls back on.
  static const KitPalette graphite = KitPalette(
    id: 'graphite',
    label: 'Graphite',
    dark: KitTones(
      background: 0x16171a,
      surface: 0x1f2125,
      raised: 0x2b2e34,
      text: 0xf2f2f4,
      subtext: 0xc3c5cb,
      faint: 0x8e9199,
      outline: 0x3d4047,
      accent: 0x6aa5ff,
      onAccent: 0x0b1e3a,
    ),
    light: KitTones(
      background: 0xf4f4f6,
      surface: 0xffffff,
      raised: 0xe9eaee,
      text: 0x1b1c1f,
      subtext: 0x4c4f57,
      faint: 0x7d8089,
      outline: 0xd3d5db,
      accent: 0x2f6fe4,
      onAccent: 0xffffff,
    ),
  );

  /// Catppuccin: Mocha in the dark, Latte in the light.
  static const KitPalette catppuccin = KitPalette(
    id: 'catppuccin',
    label: 'Catppuccin',
    dark: KitTones(
      background: 0x11111b,
      surface: 0x1e1e2e,
      raised: 0x313244,
      text: 0xcdd6f4,
      subtext: 0xa6adc8,
      faint: 0x6c7086,
      outline: 0x45475a,
      accent: 0xcba6f7,
      onAccent: 0x1e1e2e,
    ),
    light: KitTones(
      background: 0xdce0e8,
      surface: 0xeff1f5,
      raised: 0xccd0da,
      text: 0x4c4f69,
      subtext: 0x6c6f85,
      faint: 0x9ca0b0,
      outline: 0xbcc0cc,
      accent: 0x8839ef,
      onAccent: 0xeff1f5,
    ),
  );

  static const KitPalette gruvbox = KitPalette(
    id: 'gruvbox',
    label: 'Gruvbox',
    dark: KitTones(
      background: 0x1d2021,
      surface: 0x282828,
      raised: 0x3c3836,
      text: 0xebdbb2,
      subtext: 0xbdae93,
      faint: 0x928374,
      outline: 0x504945,
      accent: 0xfabd2f,
      onAccent: 0x282828,
    ),
    light: KitTones(
      background: 0xf2e5bc,
      surface: 0xfbf1c7,
      raised: 0xebdbb2,
      text: 0x3c3836,
      subtext: 0x665c54,
      faint: 0x928374,
      outline: 0xd5c4a1,
      accent: 0xb57614,
      onAccent: 0x1d2021,
    ),
  );

  /// Tokyo Night palette (dark night & matching day light counterpart).
  static const KitPalette tokyoNight = KitPalette(
    id: 'tokyo-night',
    label: 'Tokyo Night',
    dark: KitTones(
      background: 0x101218,
      surface: 0x161720,
      raised: 0x1f2230,
      text: 0xc0caf5,
      subtext: 0x9aa5ce,
      faint: 0x565f89,
      outline: 0x3b4057,
      accent: 0x7aa2f7,
      onAccent: 0x101218,
    ),
    light: KitTones(
      background: 0xd0d5e3,
      surface: 0xe1e2e7,
      raised: 0xc4c8da,
      text: 0x3760bf,
      subtext: 0x6172b0,
      faint: 0x848cb5,
      outline: 0xa8aecb,
      accent: 0x2e7de9,
      onAccent: 0xffffff,
    ),
  );

  /// Omarchy monochrome palette: dark neutral charcoal/slate surfaces
  /// paired with a pure neutral light counterpart (zero blue cast).
  static const KitPalette solitude = KitPalette(
    id: 'solitude',
    label: 'Solitude',
    dark: KitTones(
      background: 0x0c0e10,
      surface: 0x101315,
      raised: 0x22272c,
      text: 0xcacccc,
      subtext: 0x9ea4aa,
      faint: 0x6c737a,
      outline: 0x4b4e55,
      accent: 0x9fa5a9,
      onAccent: 0x0c0e10,
    ),
    light: KitTones(
      background: 0xf5f5f5,
      surface: 0xffffff,
      raised: 0xe8e8e8,
      text: 0x000000,
      subtext: 0x3a3a3a,
      faint: 0x6e6e6e,
      outline: 0xc0c0c0,
      accent: 0x6e6e6e,
      onAccent: 0xffffff,
    ),
  );

  /// Official Nord Polar Night (`nord0..3`) & Snow Storm (`nord4..6`) + Frost.
  static const KitPalette nord = KitPalette(
    id: 'nord',
    label: 'Nord',
    dark: KitTones(
      background: 0x2e3440,
      surface: 0x3b4252,
      raised: 0x434c5e,
      text: 0xeceff4,
      subtext: 0xd8dee9,
      faint: 0x7b88a1,
      outline: 0x4c566a,
      accent: 0x88c0d0,
      onAccent: 0x2e3440,
    ),
    light: KitTones(
      background: 0xe5e9f0,
      surface: 0xeceff4,
      raised: 0xd8dee9,
      text: 0x2e3440,
      subtext: 0x434c5e,
      faint: 0x6b7890,
      outline: 0xc2c9d6,
      accent: 0x5e81ac,
      onAccent: 0xffffff,
    ),
  );

  static const KitPalette everforest = KitPalette(
    id: 'everforest',
    label: 'Everforest',
    dark: KitTones(
      background: 0x232a2e,
      surface: 0x2d353b,
      raised: 0x3d484d,
      text: 0xd3c6aa,
      subtext: 0x9da9a0,
      faint: 0x7a8478,
      outline: 0x475258,
      accent: 0xa7c080,
      onAccent: 0x2d353b,
    ),
    light: KitTones(
      background: 0xf4f0d9,
      surface: 0xfdf6e3,
      raised: 0xefebd4,
      text: 0x5c6a72,
      subtext: 0x829181,
      faint: 0xa6b0a0,
      outline: 0xe0dcc7,
      accent: 0x8da101,
      onAccent: 0x1e2326,
    ),
  );

  /// Rosé Pine: the main variant in the dark, Dawn in the light.
  static const KitPalette rosePine = KitPalette(
    id: 'rose-pine',
    label: 'Rosé Pine',
    dark: KitTones(
      background: 0x191724,
      surface: 0x1f1d2e,
      raised: 0x26233a,
      text: 0xe0def4,
      subtext: 0x908caa,
      faint: 0x6e6a86,
      outline: 0x403d52,
      accent: 0xc4a7e7,
      onAccent: 0x191724,
    ),
    light: KitTones(
      background: 0xf2e9e1,
      surface: 0xfaf4ed,
      raised: 0xfffaf3,
      text: 0x575279,
      subtext: 0x797593,
      faint: 0x9893a5,
      outline: 0xdfdad9,
      accent: 0x907aa9,
      onAccent: 0x191724,
    ),
  );

  /// The Material 3 baseline scheme.
  static const KitPalette material = KitPalette(
    id: 'material',
    label: 'Material',
    dark: KitTones(
      background: 0x141218,
      surface: 0x211f26,
      raised: 0x2b2930,
      text: 0xe6e0e9,
      subtext: 0xcac4d0,
      faint: 0x938f99,
      outline: 0x49454f,
      accent: 0xd0bcff,
      onAccent: 0x381e72,
    ),
    light: KitTones(
      background: 0xfef7ff,
      surface: 0xf3edf7,
      raised: 0xe6e0e9,
      text: 0x1d1b20,
      subtext: 0x49454f,
      faint: 0x79747e,
      outline: 0xcac4d0,
      accent: 0x6750a4,
      onAccent: 0xffffff,
    ),
  );

  /// A deep indigo with a pale gold accent.
  static const KitPalette midnight = KitPalette(
    id: 'midnight',
    label: 'Midnight',
    dark: KitTones(
      background: 0x12132a,
      surface: 0x191a34,
      raised: 0x23254a,
      text: 0xebe8f4,
      subtext: 0xc4c1d6,
      faint: 0x8d8aa8,
      outline: 0x3d4064,
      accent: 0xf3e3a0,
      onAccent: 0x2a2510,
    ),
    light: KitTones(
      background: 0xeceaf5,
      surface: 0xf7f5fc,
      raised: 0xe0deee,
      text: 0x1c1d36,
      subtext: 0x4a4b68,
      faint: 0x7c7d98,
      outline: 0xc9c8dc,
      accent: 0x5a57c8,
      onAccent: 0xffffff,
    ),
  );

  /// The greys and the blue of KDE's Breeze.
  static const KitPalette breeze = KitPalette(
    id: 'breeze',
    label: 'Breeze',
    dark: KitTones(
      background: 0x1b1e20,
      surface: 0x2a2e32,
      raised: 0x31363b,
      text: 0xfcfcfc,
      subtext: 0xbdc3c7,
      faint: 0x8b9398,
      outline: 0x4d5257,
      accent: 0x3daee9,
      onAccent: 0x0b1d2b,
    ),
    light: KitTones(
      background: 0xdee0e2,
      surface: 0xeff0f1,
      raised: 0xfcfcfc,
      text: 0x232629,
      subtext: 0x4f5458,
      faint: 0x7f8c8d,
      outline: 0xc4c7ca,
      accent: 0x3daee9,
      onAccent: 0x0b1d2b,
    ),
  );

  /// The greys and the blue of GNOME's libadwaita (`@window_bg_color` / `@card_bg_color`).
  static const KitPalette adwaita = KitPalette(
    id: 'adwaita',
    label: 'Adwaita',
    dark: KitTones(
      background: 0x242424,
      surface: 0x303030,
      raised: 0x3d3d3d,
      text: 0xffffff,
      subtext: 0xc0bfbc,
      faint: 0x9a9996,
      outline: 0x4f4f4f,
      accent: 0x3584e4,
      onAccent: 0xffffff,
    ),
    light: KitTones(
      background: 0xfafafa,
      surface: 0xffffff,
      raised: 0xebebeb,
      text: 0x1f1f23,
      subtext: 0x5e5c64,
      faint: 0x77767b,
      outline: 0xcfced4,
      accent: 0x3584e4,
      onAccent: 0xffffff,
    ),
  );

  /// The greys and the blues of Windows 11's Fluent.
  static const KitPalette fluent = KitPalette(
    id: 'fluent',
    label: 'Fluent',
    dark: KitTones(
      background: 0x202020,
      surface: 0x2c2c2c,
      raised: 0x383838,
      text: 0xffffff,
      subtext: 0xc5c5c5,
      faint: 0x9a9a9a,
      outline: 0x454545,
      accent: 0x60cdff,
      onAccent: 0x003a57,
    ),
    light: KitTones(
      background: 0xf3f3f3,
      surface: 0xfbfbfb,
      raised: 0xeaeaea,
      text: 0x1a1a1a,
      subtext: 0x5f5f5f,
      faint: 0x8a8a8a,
      outline: 0xd9d9d9,
      accent: 0x005fb8,
      onAccent: 0xffffff,
    ),
  );

  /// A flat charcoal with a teal accent, after COSMIC's default theme.
  static const KitPalette slate = KitPalette(
    id: 'slate',
    label: 'Slate',
    dark: KitTones(
      background: 0x1b1b1b,
      surface: 0x272727,
      raised: 0x343434,
      text: 0xe6e6e6,
      subtext: 0xbebebe,
      faint: 0x8c8c8c,
      outline: 0x454545,
      accent: 0x63d0df,
      onAccent: 0x00252b,
    ),
    light: KitTones(
      background: 0xd9d9d9,
      surface: 0xeeeeee,
      raised: 0xe2e2e2,
      text: 0x1b1b1b,
      subtext: 0x4a4a4a,
      faint: 0x767676,
      outline: 0xc2c2c2,
      accent: 0x00525a,
      onAccent: 0xffffff,
    ),
  );

  /// Crisp frosted neutrals with sky blue accents (Cutefish palette).
  static const KitPalette cutefish = KitPalette(
    id: 'cutefish',
    label: 'Cutefish',
    dark: KitTones(
      background: 0x1c1c1d,
      surface: 0x2c2c2d,
      raised: 0x3c3c3d,
      text: 0xffffff,
      subtext: 0xc2c2c6,
      faint: 0x888888,
      outline: 0x46464a,
      accent: 0x3385ff,
      onAccent: 0xffffff,
    ),
    light: KitTones(
      background: 0xf5f6fa,
      surface: 0xffffff,
      raised: 0xf2f4f5,
      text: 0x323238,
      subtext: 0x64646e,
      faint: 0x8e8e98,
      outline: 0xd8dce4,
      accent: 0x3385ff,
      onAccent: 0xffffff,
    ),
  );

  /// Caelestia: Material 3 plum-rose dark
  /// palette with matching rose-mist light counterpart.
  static const KitPalette caelestia = KitPalette(
    id: 'caelestia',
    label: 'Caelestia',
    dark: KitTones(
      background: 0x130c0e,
      surface: 0x191114,
      raised: 0x261d20,
      text: 0xefdfe2,
      subtext: 0xd5c2c6,
      faint: 0x9e8c91,
      outline: 0x514347,
      accent: 0xffb0ca,
      onAccent: 0x541d34,
    ),
    light: KitTones(
      background: 0xfff8f9,
      surface: 0xf6ecef,
      raised: 0xebe0e3,
      text: 0x22191c,
      subtext: 0x514347,
      faint: 0x837377,
      outline: 0xd5c2c6,
      accent: 0x90445e,
      onAccent: 0xffffff,
    ),
  );

  /// Jade Horse palette:
  /// deep jade dark surface with mint-jade accent and soft celadon light mode.
  static const KitPalette jadeHorse = KitPalette(
    id: 'jade-horse',
    label: 'Jade Horse',
    dark: KitTones(
      background: 0x0f1e19,
      surface: 0x142620,
      raised: 0x203b31,
      text: 0xdfede5,
      subtext: 0xbed6c9,
      faint: 0x91ad9f,
      outline: 0x64887b,
      accent: 0x8bcbb1,
      onAccent: 0x0f1e19,
    ),
    light: KitTones(
      background: 0xe6f0eb,
      surface: 0xf4faf7,
      raised: 0xd9e8e1,
      text: 0x142620,
      subtext: 0x355348,
      faint: 0x5c7c70,
      outline: 0xaec6bc,
      accent: 0x2b7a62,
      onAccent: 0xffffff,
    ),
  );

  /// Clavis: twilight slate-indigo tonal spot with crisp silver-blue accent.
  static const KitPalette clavis = KitPalette(
    id: 'clavis',
    label: 'Clavis',
    dark: KitTones(
      background: 0x11131a,
      surface: 0x1a1d26,
      raised: 0x252a36,
      text: 0xe6e8f2,
      subtext: 0xbac0d4,
      faint: 0x8a91a8,
      outline: 0x3b4254,
      accent: 0x8fb4ff,
      onAccent: 0x0b1f44,
    ),
    light: KitTones(
      background: 0xf4f6fc,
      surface: 0xffffff,
      raised: 0xe9eef8,
      text: 0x171a24,
      subtext: 0x4b5368,
      faint: 0x7b8399,
      outline: 0xcbd2e3,
      accent: 0x2d5fd6,
      onAccent: 0xffffff,
    ),
  );

  /// DMS: DankMaterialShell & Materia-wal warm charcoal-terracotta glass tones.
  static const KitPalette dms = KitPalette(
    id: 'dms',
    label: 'DMS',
    dark: KitTones(
      background: 0x121010,
      surface: 0x1c1816,
      raised: 0x292320,
      text: 0xf2eae4,
      subtext: 0xc9bdb4,
      faint: 0x94877e,
      outline: 0x453b35,
      accent: 0xebb088,
      onAccent: 0x2b170b,
    ),
    light: KitTones(
      background: 0xf9f5f2,
      surface: 0xffffff,
      raised: 0xefe7e1,
      text: 0x211a16,
      subtext: 0x574b44,
      faint: 0x877970,
      outline: 0xd9cdc5,
      accent: 0x9c4d24,
      onAccent: 0xffffff,
    ),
  );

  /// Kanagawa: Wave dark ink paired with Lotus warm parchment light counterpart.
  static const KitPalette kanagawa = KitPalette(
    id: 'kanagawa',
    label: 'Kanagawa',
    dark: KitTones(
      background: 0x17171e,
      surface: 0x1f1f28,
      raised: 0x2a2a37,
      text: 0xdcd7ba,
      subtext: 0xc8c093,
      faint: 0x727169,
      outline: 0x54546d,
      accent: 0x7e9cd8,
      onAccent: 0x111116,
    ),
    light: KitTones(
      background: 0xe7dba0,
      surface: 0xf2ecbc,
      raised: 0xe5ddb0,
      text: 0x1f1f28,
      subtext: 0x545464,
      faint: 0x766b90,
      outline: 0xb5cbd2,
      accent: 0x4d699b,
      onAccent: 0xffffff,
    ),
  );

  /// Matte Black: pure OLED obsidian with amber-gold accent and matte paper light.
  static const KitPalette matteBlack = KitPalette(
    id: 'matte-black',
    label: 'Matte Black',
    dark: KitTones(
      background: 0x0d0d0d,
      surface: 0x121212,
      raised: 0x1e1e1e,
      text: 0xeaeaea,
      subtext: 0xbebebe,
      faint: 0x757575,
      outline: 0x333333,
      accent: 0xe68e0d,
      onAccent: 0x0d0d0d,
    ),
    light: KitTones(
      background: 0xeaeaea,
      surface: 0xf7f7f7,
      raised: 0xe0e0e0,
      text: 0x121212,
      subtext: 0x4a4a4a,
      faint: 0x757575,
      outline: 0xc8c8c8,
      accent: 0xb45309,
      onAccent: 0xffffff,
    ),
  );

  /// Curated Omarchy official color themes for instant hot-switching.
  static const List<KitPalette> omarchyOfficial = <KitPalette>[
    tokyoNight,
    catppuccin,
    gruvbox,
    everforest,
    nord,
    kanagawa,
    rosePine,
    matteBlack,
    jadeHorse,
    solitude,
  ];

  static const List<KitPalette> all = <KitPalette>[
    graphite,
    catppuccin,
    gruvbox,
    tokyoNight,
    solitude,
    jadeHorse,
    kanagawa,
    matteBlack,
    nord,
    everforest,
    rosePine,
    material,
    midnight,
    breeze,
    adwaita,
    fluent,
    slate,
    cutefish,
    caelestia,
    clavis,
    dms,
  ];
}

/// Pure-Dart reactive holder for the live Material 3 HCT palette extracted from
/// the active wallpaper. Looks with `KitAccentSource.wallpaper` read this slot
/// at theme-build time and fall back to their static [KitPalette] before the
/// first wallpaper sample arrives.
class KitWallpaperPaletteSlot {
  KitPalette? _current;
  String? _sourceKey;
  final List<void Function()> _listeners = <void Function()>[];

  KitPalette? get current => _current;
  String? get sourceKey => _sourceKey;

  void update(KitPalette? palette, {String? sourceKey}) {
    if (palette == null && _current == null) return;
    if (sourceKey != null && sourceKey == _sourceKey && _current != null) {
      return;
    }
    _current = palette;
    _sourceKey = sourceKey;
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  void clear() => update(null);

  void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }
}

/// Process-wide reactive wallpaper HCT palette slot shared by all shell surfaces.
final KitWallpaperPaletteSlot kitWallpaperPalette = KitWallpaperPaletteSlot();
