/// Pure-Dart 16-color harmonized ANSI palette synthesizer, template variable/
/// pipe renderer (`{{colors.<role>.hex|strip|upper|lower|alpha(a)}}`), and
/// built-in theme templates for 24 external Linux applications.
library;

import 'dart:math' as math;

import 'wallpaper_hct.dart';

/// App metadata + filename + target `~/.config/...` path + template source for
/// one palette export target.
class PaletteTemplateEntry {
  const PaletteTemplateEntry({
    required this.appId,
    required this.label,
    required this.fileName,
    required this.deployRelativePath,
    required this.template,
  });

  final String appId;
  final String label;
  final String fileName;

  /// Relative path beneath `$XDG_CONFIG_HOME` (default `~/.config/`).
  final String deployRelativePath;
  final String template;
}

double _hueDistance(double a, double b) {
  final d = (a - b).abs() % 360.0;
  return d > 180.0 ? 360.0 - d : d;
}

int _hslToArgb(double hDeg, double s, double l) {
  final h = ((hDeg % 360.0) + 360.0) % 360.0 / 360.0;
  final sat = s.clamp(0.0, 1.0);
  final lit = l.clamp(0.0, 1.0);
  double hue2rgb(double p, double q, double t) {
    var tt = t;
    if (tt < 0) tt += 1;
    if (tt > 1) tt -= 1;
    if (tt < 1 / 6) return p + (q - p) * 6 * tt;
    if (tt < 1 / 2) return q;
    if (tt < 2 / 3) return p + (q - p) * (2 / 3 - tt) * 6;
    return p;
  }

  double r, g, b;
  if (sat == 0) {
    r = g = b = lit;
  } else {
    final q = lit < 0.5 ? lit * (1 + sat) : lit + sat - lit * sat;
    final p = 2 * lit - q;
    r = hue2rgb(p, q, h + 1 / 3);
    g = hue2rgb(p, q, h);
    b = hue2rgb(p, q, h - 1 / 3);
  }
  final ri = (r * 255).round().clamp(0, 255);
  final gi = (g * 255).round().clamp(0, 255);
  final bi = (b * 255).round().clamp(0, 255);
  return 0xff000000 | (ri << 16) | (gi << 8) | bi;
}

double _harmonizeHue(double baseHue, double accentHue, {double pull = 0.28}) {
  var diff = ((accentHue - baseHue + 540.0) % 360.0) - 180.0;
  if (diff.abs() > 140.0) diff *= 0.4;
  return (baseHue + diff * pull + 360.0) % 360.0;
}

/// Generates 16 distinct, wallpaper-harmonized ANSI colors (`color0`..`color15`)
/// from [scheme].
List<int> buildHarmonizedAnsiPalette(WallpaperHctScheme scheme) {
  final dark = scheme.dark;
  final accentHue = scheme.hue;
  // Base ANSI target hues: red, green, yellow, blue, magenta, cyan.
  const baseHues = <double>[8.0, 138.0, 46.0, 218.0, 298.0, 184.0];
  final normalSat = dark ? 0.68 : 0.72;
  final brightSat = dark ? 0.78 : 0.76;
  final normalLit = dark ? 0.62 : 0.42;
  final brightLit = dark ? 0.74 : 0.34;

  final norm = <int>[
    for (final h in baseHues)
      _hslToArgb(
        _harmonizeHue(h, accentHue, pull: _hueDistance(h, accentHue) < 30 ? 0.45 : 0.25),
        normalSat,
        normalLit,
      ),
  ];
  final bright = <int>[
    for (final h in baseHues)
      _hslToArgb(
        _harmonizeHue(h, accentHue, pull: 0.32),
        brightSat,
        brightLit,
      ),
  ];

  // Ensure color0, color8, color7, color15 follow dark/light contrast polarity.
  final c0 = dark ? scheme.surfaceContainerLowest : scheme.onSurfaceVariant;
  final c8 = dark ? scheme.outline : scheme.outlineVariant;
  final c7 = dark ? scheme.onSurfaceVariant : scheme.surfaceContainerHigh;
  final c15 = dark ? scheme.onSurface : scheme.surface;

  return List<int>.unmodifiable(<int>[
    c0, // 0 black
    norm[0], // 1 red
    norm[1], // 2 green
    norm[2], // 3 yellow
    norm[3], // 4 blue
    norm[4], // 5 magenta
    norm[5], // 6 cyan
    c7, // 7 white
    c8, // 8 bright black
    bright[0], // 9 bright red
    bright[1], // 10 bright green
    bright[2], // 11 bright yellow
    bright[3], // 12 bright blue
    bright[4], // 13 bright magenta
    bright[5], // 14 bright cyan
    c15, // 15 bright white
  ]);
}

String _hexRgb(int argb) {
  final rgb = argb & 0x00ffffff;
  return '#${rgb.toRadixString(16).padLeft(6, '0')}';
}

/// Builds the full flat token map consumed by `{{colors.<role>.*}}` templates,
/// covering semantic theme tokens, all 26 HCT roles (camel + snake_case), and
/// all 16 harmonized ANSI slots (`color0..color15`, `ansi0..ansi15`).
Map<String, String> buildPaletteTemplateColors({
  required bool dark,
  required String accentHex,
  required String accentTextHex,
  required String surfaceHex,
  required String panelHex,
  required String inkHex,
  required String mutedHex,
  required String borderHex,
  required WallpaperHctScheme scheme,
}) {
  final out = <String, String>{
    'brightness': dark ? 'dark' : 'light',
    'accent': accentHex,
    'accentText': accentTextHex,
    'accent_text': accentTextHex,
    'surface': surfaceHex,
    'panel': panelHex,
    'ink': inkHex,
    'muted': mutedHex,
    'border': borderHex,
  };
  for (final e in scheme.roles.entries) {
    final hex = _hexRgb(e.value);
    out[e.key] = hex;
    final snake = e.key.replaceAllMapped(
      RegExp(r'([A-Z])'),
      (m) => '_${m.group(1)!.toLowerCase()}',
    );
    out[snake] = hex;
  }
  final ansi = buildHarmonizedAnsiPalette(scheme);
  for (var i = 0; i < ansi.length; i++) {
    final hex = _hexRgb(ansi[i]);
    out['color$i'] = hex;
    out['ansi$i'] = hex;
  }
  return Map<String, String>.unmodifiable(out);
}

int? _parseHexRgb(String raw) {
  final clean = raw.trim().replaceFirst('#', '');
  if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(clean)) return null;
  return int.tryParse(clean, radix: 16);
}

/// Renders [template] against [colors], supporting:
/// - `{{colors.<role>}}`, `{{colors.<role>.hex}}`, `{{colors.<role>.strip}}`,
///   `{{colors.<role>.rgb}}`, `{{colors.<role>.rgba(0.85)}}`
/// - Pipes: `| strip`, `| upper`, `| lower`, `| alpha(0.8)`.
String renderPaletteTemplate(String template, Map<String, String> colors) {
  return template.replaceAllMapped(RegExp(r'\{\{\s*([^}]+?)\s*\}\}'), (match) {
    final expr = match.group(1)!.trim();
    final segments = expr.split('|').map((s) => s.trim()).toList();
    final ref = segments.first;
    final pipes = segments.skip(1).toList();

    if (!ref.startsWith('colors.')) return match.group(0)!;
    final rest = ref.substring('colors.'.length);

    String role = rest;
    String? fmt;
    double? inlineAlpha;
    final rgbaMatch = RegExp(r'^([a-zA-Z0-9_]+)\.rgba\(([^)]+)\)$').firstMatch(rest);
    if (rgbaMatch != null) {
      role = rgbaMatch.group(1)!;
      fmt = 'rgba';
      inlineAlpha = double.tryParse(rgbaMatch.group(2)!.trim());
    } else if (rest.endsWith('.hex')) {
      role = rest.substring(0, rest.length - 4);
      fmt = 'hex';
    } else if (rest.endsWith('.strip')) {
      role = rest.substring(0, rest.length - 6);
      fmt = 'strip';
    } else if (rest.endsWith('.rgb')) {
      role = rest.substring(0, rest.length - 4);
      fmt = 'rgb';
    } else if (rest.endsWith('.upper')) {
      role = rest.substring(0, rest.length - 6);
      fmt = 'upper';
    } else if (rest.endsWith('.lower')) {
      role = rest.substring(0, rest.length - 6);
      fmt = 'lower';
    }

    var value = colors[role];
    if (value == null) return match.group(0)!;
    final rgb = _parseHexRgb(value);

    if (fmt == 'strip') {
      value = value.replaceFirst('#', '');
    } else if (fmt == 'upper') {
      value = value.toUpperCase();
    } else if (fmt == 'lower') {
      value = value.toLowerCase();
    } else if (fmt == 'rgb' && rgb != null) {
      value = '${(rgb >> 16) & 0xff}, ${(rgb >> 8) & 0xff}, ${rgb & 0xff}';
    } else if (fmt == 'rgba' && rgb != null) {
      final a = (inlineAlpha ?? 1.0).clamp(0.0, 1.0);
      value =
          'rgba(${(rgb >> 16) & 0xff}, ${(rgb >> 8) & 0xff}, ${rgb & 0xff}, ${a.toStringAsFixed(2)})';
    }

    for (final pipe in pipes) {
      if (pipe == 'strip') {
        value = value!.replaceFirst('#', '');
      } else if (pipe == 'upper') {
        value = value!.toUpperCase();
      } else if (pipe == 'lower') {
        value = value!.toLowerCase();
      } else {
        final alphaM = RegExp(r'^alpha\(([^)]+)\)$').firstMatch(pipe);
        if (alphaM != null && rgb != null) {
          final a = (double.tryParse(alphaM.group(1)!.trim()) ?? 1.0).clamp(
            0.0,
            1.0,
          );
          final aa = math.min(255, math.max(0, (a * 255).round()));
          value =
              '${value!.replaceFirst('#', '')}${aa.toRadixString(16).padLeft(2, '0')}';
          if (colors[role]!.startsWith('#') &&
              !pipes.contains('strip') &&
              fmt != 'strip') {
            value = '#$value';
          }
        }
      }
    }
    return value!;
  });
}

/// All 24 built-in external application theme templates.
const List<PaletteTemplateEntry> kBuiltinPaletteTemplates =
    <PaletteTemplateEntry>[
      PaletteTemplateEntry(
        appId: 'gtk3',
        label: 'GTK 3',
        fileName: 'gtk3.css',
        deployRelativePath: 'gtk-3.0/denial-palette.css',
        template: '''/* Generated by Denial Shell */
@define-color theme_fg_color {{colors.onSurface}};
@define-color theme_bg_color {{colors.surface}};
@define-color theme_base_color {{colors.surfaceContainerLowest}};
@define-color theme_selected_bg_color {{colors.primary}};
@define-color theme_selected_fg_color {{colors.onPrimary}};
@define-color borders {{colors.outlineVariant}};
''',
      ),
      PaletteTemplateEntry(
        appId: 'gtk4',
        label: 'GTK 4',
        fileName: 'gtk4.css',
        deployRelativePath: 'gtk-4.0/denial-palette.css',
        template: '''/* Generated by Denial Shell (opt-in palette export) */
@define-color accent_bg_color {{colors.primary}};
@define-color accent_fg_color {{colors.onPrimary}};
@define-color window_bg_color {{colors.surface}};
@define-color window_fg_color {{colors.onSurface}};
@define-color view_bg_color {{colors.surfaceContainerLow}};
@define-color view_fg_color {{colors.onSurface}};
@define-color headerbar_bg_color {{colors.surfaceContainer}};
@define-color headerbar_fg_color {{colors.onSurface}};
@define-color card_bg_color {{colors.surfaceContainerHigh}};
@define-color card_fg_color {{colors.onSurface}};
@define-color destructive_bg_color {{colors.error}};
@define-color destructive_fg_color {{colors.onError}};
''',
      ),
      PaletteTemplateEntry(
        appId: 'qt',
        label: 'Qt6ct',
        fileName: 'qt6ct.conf',
        deployRelativePath: 'qt6ct/colors/denial.conf',
        template: '''# Generated by Denial Shell
[ColorScheme]
active_colors={{colors.onSurface}}, {{colors.surfaceContainer}}, {{colors.surfaceBright}}, {{colors.surfaceContainerHigh}}, {{colors.surfaceContainerLow}}, {{colors.surfaceDim}}, {{colors.onSurface}}, {{colors.onSurface}}, {{colors.onSurface}}, {{colors.surfaceContainerLowest}}, {{colors.surface}}, {{colors.outline}}, {{colors.primary}}, {{colors.onPrimary}}, {{colors.tertiary}}, {{colors.secondary}}, {{colors.surfaceContainer}}, {{colors.onSurface}}, {{colors.surfaceContainer}}, {{colors.onSurface}}, {{colors.primary}}
inactive_colors={{colors.onSurfaceVariant}}, {{colors.surfaceContainer}}, {{colors.surfaceBright}}, {{colors.surfaceContainerHigh}}, {{colors.surfaceContainerLow}}, {{colors.surfaceDim}}, {{colors.onSurfaceVariant}}, {{colors.onSurfaceVariant}}, {{colors.onSurfaceVariant}}, {{colors.surfaceContainerLowest}}, {{colors.surface}}, {{colors.outlineVariant}}, {{colors.secondaryContainer}}, {{colors.onSecondaryContainer}}, {{colors.tertiary}}, {{colors.secondary}}, {{colors.surfaceContainer}}, {{colors.onSurfaceVariant}}, {{colors.surfaceContainer}}, {{colors.onSurfaceVariant}}, {{colors.secondary}}
disabled_colors={{colors.outline}}, {{colors.surfaceContainerLow}}, {{colors.surfaceContainer}}, {{colors.surfaceContainer}}, {{colors.surfaceDim}}, {{colors.surfaceDim}}, {{colors.outline}}, {{colors.outline}}, {{colors.outline}}, {{colors.surfaceContainerLowest}}, {{colors.surface}}, {{colors.outlineVariant}}, {{colors.surfaceContainerHigh}}, {{colors.outline}}, {{colors.outline}}, {{colors.outline}}, {{colors.surfaceContainerLow}}, {{colors.outline}}, {{colors.surfaceContainerLow}}, {{colors.outline}}, {{colors.outline}}
''',
      ),
      PaletteTemplateEntry(
        appId: 'kitty',
        label: 'Kitty',
        fileName: 'kitty.conf',
        deployRelativePath: 'kitty/denial-palette.conf',
        template: '''# Generated by Denial Shell (16 harmonized ANSI colors)
foreground {{colors.onSurface}}
background {{colors.surfaceContainerLowest}}
selection_foreground {{colors.onPrimary}}
selection_background {{colors.primary}}
cursor {{colors.primary}}
active_tab_foreground {{colors.onPrimaryContainer}}
active_tab_background {{colors.primaryContainer}}
inactive_tab_foreground {{colors.onSurfaceVariant}}
inactive_tab_background {{colors.surfaceContainer}}
active_border_color {{colors.primary}}
inactive_border_color {{colors.outlineVariant}}
color0 {{colors.color0}}
color1 {{colors.color1}}
color2 {{colors.color2}}
color3 {{colors.color3}}
color4 {{colors.color4}}
color5 {{colors.color5}}
color6 {{colors.color6}}
color7 {{colors.color7}}
color8 {{colors.color8}}
color9 {{colors.color9}}
color10 {{colors.color10}}
color11 {{colors.color11}}
color12 {{colors.color12}}
color13 {{colors.color13}}
color14 {{colors.color14}}
color15 {{colors.color15}}
''',
      ),
      PaletteTemplateEntry(
        appId: 'alacritty',
        label: 'Alacritty',
        fileName: 'alacritty.toml',
        deployRelativePath: 'alacritty/denial-palette.toml',
        template: '''# Generated by Denial Shell
[colors.primary]
background = "{{colors.surfaceContainerLowest}}"
foreground = "{{colors.onSurface}}"

[colors.selection]
text = "{{colors.onPrimary}}"
background = "{{colors.primary}}"

[colors.normal]
black = "{{colors.color0}}"
red = "{{colors.color1}}"
green = "{{colors.color2}}"
yellow = "{{colors.color3}}"
blue = "{{colors.color4}}"
magenta = "{{colors.color5}}"
cyan = "{{colors.color6}}"
white = "{{colors.color7}}"

[colors.bright]
black = "{{colors.color8}}"
red = "{{colors.color9}}"
green = "{{colors.color10}}"
yellow = "{{colors.color11}}"
blue = "{{colors.color12}}"
magenta = "{{colors.color13}}"
cyan = "{{colors.color14}}"
white = "{{colors.color15}}"
''',
      ),
      PaletteTemplateEntry(
        appId: 'foot',
        label: 'Foot',
        fileName: 'foot.ini',
        deployRelativePath: 'foot/denial-palette.ini',
        template: '''# Generated by Denial Shell (16 harmonized ANSI colors)
[colors]
foreground={{colors.onSurface.strip}}
background={{colors.surfaceContainerLowest.strip}}
selection-foreground={{colors.onPrimary.strip}}
selection-background={{colors.primary.strip}}
regular0={{colors.color0.strip}}
regular1={{colors.color1.strip}}
regular2={{colors.color2.strip}}
regular3={{colors.color3.strip}}
regular4={{colors.color4.strip}}
regular5={{colors.color5.strip}}
regular6={{colors.color6.strip}}
regular7={{colors.color7.strip}}
bright0={{colors.color8.strip}}
bright1={{colors.color9.strip}}
bright2={{colors.color10.strip}}
bright3={{colors.color11.strip}}
bright4={{colors.color12.strip}}
bright5={{colors.color13.strip}}
bright6={{colors.color14.strip}}
bright7={{colors.color15.strip}}
''',
      ),
      PaletteTemplateEntry(
        appId: 'ghostty',
        label: 'Ghostty',
        fileName: 'ghostty.conf',
        deployRelativePath: 'ghostty/denial-palette',
        template: '''# Generated by Denial Shell
background = {{colors.surfaceContainerLowest}}
foreground = {{colors.onSurface}}
cursor-color = {{colors.primary}}
selection-background = {{colors.primaryContainer}}
selection-foreground = {{colors.onPrimaryContainer}}
palette = 0={{colors.color0}}
palette = 1={{colors.color1}}
palette = 2={{colors.color2}}
palette = 3={{colors.color3}}
palette = 4={{colors.color4}}
palette = 5={{colors.color5}}
palette = 6={{colors.color6}}
palette = 7={{colors.color7}}
palette = 8={{colors.color8}}
palette = 9={{colors.color9}}
palette = 10={{colors.color10}}
palette = 11={{colors.color11}}
palette = 12={{colors.color12}}
palette = 13={{colors.color13}}
palette = 14={{colors.color14}}
palette = 15={{colors.color15}}
''',
      ),
      PaletteTemplateEntry(
        appId: 'wezterm',
        label: 'WezTerm',
        fileName: 'wezterm.lua',
        deployRelativePath: 'wezterm/denial-palette.lua',
        template: '''-- Generated by Denial Shell
return {
  foreground = "{{colors.onSurface}}",
  background = "{{colors.surfaceContainerLowest}}",
  cursor_bg = "{{colors.primary}}",
  selection_fg = "{{colors.onPrimary}}",
  selection_bg = "{{colors.primary}}",
  ansi = {
    "{{colors.color0}}", "{{colors.color1}}", "{{colors.color2}}", "{{colors.color3}}",
    "{{colors.color4}}", "{{colors.color5}}", "{{colors.color6}}", "{{colors.color7}}"
  },
  brights = {
    "{{colors.color8}}", "{{colors.color9}}", "{{colors.color10}}", "{{colors.color11}}",
    "{{colors.color12}}", "{{colors.color13}}", "{{colors.color14}}", "{{colors.color15}}"
  },
}
''',
      ),
      PaletteTemplateEntry(
        appId: 'rofi',
        label: 'Rofi',
        fileName: 'rofi.rasi',
        deployRelativePath: 'rofi/denial-palette.rasi',
        template: '''/* Generated by Denial Shell */
* {
  background: {{colors.surfaceContainer | alpha(0.92)}};
  foreground: {{colors.onSurface}};
  selected-normal-background: {{colors.primaryContainer}};
  selected-normal-foreground: {{colors.onPrimaryContainer}};
  border-color: {{colors.outlineVariant}};
  urgent-background: {{colors.error}};
}
''',
      ),
      PaletteTemplateEntry(
        appId: 'fuzzel',
        label: 'Fuzzel',
        fileName: 'fuzzel.ini',
        deployRelativePath: 'fuzzel/denial-palette.ini',
        template: '''# Generated by Denial Shell (opt-in palette export)
[colors]
background={{colors.surfaceContainer.strip | alpha(0.91)}}
text={{colors.onSurface.strip}}ff
prompt={{colors.primary.strip}}ff
input={{colors.onSurface.strip}}ff
match={{colors.primary.strip}}ff
selection={{colors.primaryContainer.strip}}ff
selection-text={{colors.onPrimaryContainer.strip}}ff
selection-match={{colors.primary.strip}}ff
border={{colors.outlineVariant.strip}}ff
''',
      ),
      PaletteTemplateEntry(
        appId: 'hyprland',
        label: 'Hyprland',
        fileName: 'hyprland.conf',
        deployRelativePath: 'hypr/denial-palette.conf',
        template: '''# Generated by Denial Shell
\$denial_accent = rgb({{colors.primary.strip}})
\$denial_surface = rgb({{colors.surface.strip}})
\$denial_border = rgb({{colors.outlineVariant.strip}})
''',
      ),
      PaletteTemplateEntry(
        appId: 'btop',
        label: 'btop',
        fileName: 'btop.theme',
        deployRelativePath: 'btop/themes/denial.theme',
        template: '''# Generated by Denial Shell
theme[main_bg]="{{colors.surfaceContainerLowest}}"
theme[main_fg]="{{colors.onSurface}}"
theme[title]="{{colors.primary}}"
theme[hi_fg]="{{colors.primary}}"
theme[selected_bg]="{{colors.primaryContainer}}"
theme[selected_fg]="{{colors.onPrimaryContainer}}"
theme[inactive_fg]="{{colors.outline}}"
theme[cpu_box]="{{colors.outlineVariant}}"
theme[mem_box]="{{colors.outlineVariant}}"
theme[net_box]="{{colors.outlineVariant}}"
theme[proc_box]="{{colors.outlineVariant}}"
theme[cpu_start]="{{colors.color2}}"
theme[cpu_mid]="{{colors.color3}}"
theme[cpu_end]="{{colors.color1}}"
''',
      ),
      PaletteTemplateEntry(
        appId: 'niri',
        label: 'Niri',
        fileName: 'niri.kdl',
        deployRelativePath: 'niri/denial-palette.kdl',
        template: '''// Generated by Denial Shell
layout {
    focus-ring {
        active-color "{{colors.primary}}"
        inactive-color "{{colors.outlineVariant}}"
    }
    border {
        active-color "{{colors.primary}}"
        inactive-color "{{colors.outline}}"
    }
}
''',
      ),
      PaletteTemplateEntry(
        appId: 'vscode',
        label: 'VS Code',
        fileName: 'vscode.json',
        deployRelativePath: 'Code/User/denial-palette.json',
        template: '''{
  "workbench.colorCustomizations": {
    "focusBorder": "{{colors.primary}}",
    "editor.background": "{{colors.surfaceContainerLowest}}",
    "editor.foreground": "{{colors.onSurface}}",
    "sideBar.background": "{{colors.surfaceContainerLow}}",
    "sideBar.foreground": "{{colors.onSurface}}",
    "activityBar.background": "{{colors.surfaceContainer}}",
    "statusBar.background": "{{colors.surfaceContainerHigh}}",
    "statusBar.foreground": "{{colors.onSurface}}",
    "titleBar.activeBackground": "{{colors.surfaceContainer}}",
    "list.activeSelectionBackground": "{{colors.primaryContainer}}",
    "list.activeSelectionForeground": "{{colors.onPrimaryContainer}}"
  }
}
''',
      ),
      PaletteTemplateEntry(
        appId: 'neovim',
        label: 'Neovim',
        fileName: 'neovim.lua',
        deployRelativePath: 'nvim/lua/denial_palette.lua',
        template: '''-- Generated by Denial Shell
return {
  bg = "{{colors.surfaceContainerLowest}}",
  fg = "{{colors.onSurface}}",
  surface = "{{colors.surfaceContainer}}",
  muted = "{{colors.onSurfaceVariant}}",
  border = "{{colors.outlineVariant}}",
  primary = "{{colors.primary}}",
  secondary = "{{colors.secondary}}",
  tertiary = "{{colors.tertiary}}",
  error = "{{colors.error}}",
  selection = "{{colors.primaryContainer}}",
}
''',
      ),
      PaletteTemplateEntry(
        appId: 'zed',
        label: 'Zed',
        fileName: 'zed.json',
        deployRelativePath: 'zed/themes/denial.json',
        template: '''{
  "name": "Denial Shell",
  "author": "Denial Shell",
  "themes": [
    {
      "name": "Denial Shell Dynamic",
      "appearance": "{{colors.brightness}}",
      "style": {
        "background": "{{colors.surface}}",
        "editor.background": "{{colors.surfaceContainerLowest}}",
        "editor.foreground": "{{colors.onSurface}}",
        "surface.background": "{{colors.surfaceContainer}}",
        "border": "{{colors.outlineVariant}}",
        "text": "{{colors.onSurface}}",
        "text.muted": "{{colors.onSurfaceVariant}}",
        "text.accent": "{{colors.primary}}",
        "element.selected": "{{colors.primaryContainer}}"
      }
    }
  ]
}
''',
      ),
      PaletteTemplateEntry(
        appId: 'emacs',
        label: 'Emacs',
        fileName: 'emacs.el',
        deployRelativePath: 'emacs/denial-palette.el',
        template: ''';;; denial-palette.el --- Generated by Denial Shell
(defconst denial-palette-bg "{{colors.surfaceContainerLowest}}")
(defconst denial-palette-fg "{{colors.onSurface}}")
(defconst denial-palette-surface "{{colors.surfaceContainer}}")
(defconst denial-palette-primary "{{colors.primary}}")
(defconst denial-palette-secondary "{{colors.secondary}}")
(defconst denial-palette-tertiary "{{colors.tertiary}}")
(defconst denial-palette-border "{{colors.outlineVariant}}")
(defconst denial-palette-error "{{colors.error}}")
(provide 'denial-palette)
''',
      ),
      PaletteTemplateEntry(
        appId: 'helix',
        label: 'Helix',
        fileName: 'helix.toml',
        deployRelativePath: 'helix/themes/denial.toml',
        template: '''# Generated by Denial Shell
"ui.background" = { bg = "{{colors.surfaceContainerLowest}}" }
"ui.text" = "{{colors.onSurface}}"
"ui.text.focus" = "{{colors.primary}}"
"ui.cursor" = { bg = "{{colors.primary}}", fg = "{{colors.onPrimary}}" }
"ui.selection" = { bg = "{{colors.primaryContainer}}" }
"ui.statusline" = { fg = "{{colors.onSurface}}", bg = "{{colors.surfaceContainer}}" }
"ui.popup" = { fg = "{{colors.onSurface}}", bg = "{{colors.surfaceContainerHigh}}" }
"keyword" = "{{colors.primary}}"
"function" = "{{colors.secondary}}"
"string" = "{{colors.color2}}"
"comment" = "{{colors.onSurfaceVariant}}"
"diagnostic.error" = "{{colors.error}}"
''',
      ),
      PaletteTemplateEntry(
        appId: 'fcitx5',
        label: 'Fcitx5',
        fileName: 'fcitx5.conf',
        deployRelativePath: 'fcitx5/themes/denial/theme.conf',
        template: '''# Generated by Denial Shell
[Metadata]
Name=Denial Shell
Version=1.0

[InputPanel]
Font=Sans 11
NormalColor={{colors.onSurface}}
HighlightCandidateColor={{colors.onPrimaryContainer}}
HighlightColor={{colors.primary}}
HighlightBackgroundColor={{colors.primaryContainer}}

[InputPanel/Background]
Color={{colors.surfaceContainer}}
BorderColor={{colors.outlineVariant}}
BorderWidth=1
''',
      ),
      PaletteTemplateEntry(
        appId: 'firefox',
        label: 'Firefox',
        fileName: 'firefox.css',
        deployRelativePath: 'denial/firefox-palette.css',
        template: '''/* Generated by Denial Shell */
:root {
  --denial-ff-bg: {{colors.surface}};
  --denial-ff-surface: {{colors.surfaceContainer}};
  --denial-ff-fg: {{colors.onSurface}};
  --denial-ff-muted: {{colors.onSurfaceVariant}};
  --denial-ff-accent: {{colors.primary}};
  --denial-ff-on-accent: {{colors.onPrimary}};
  --denial-ff-border: {{colors.outlineVariant}};
}
''',
      ),
      PaletteTemplateEntry(
        appId: 'cava',
        label: 'Cava',
        fileName: 'cava.ini',
        deployRelativePath: 'cava/themes/denial',
        template: '''# Generated by Denial Shell
[color]
background = '{{colors.surfaceContainerLowest}}'
foreground = '{{colors.primary}}'
gradient = 1
gradient_color_1 = '{{colors.primary}}'
gradient_color_2 = '{{colors.secondary}}'
gradient_color_3 = '{{colors.tertiary}}'
gradient_color_4 = '{{colors.color6}}'
''',
      ),
      PaletteTemplateEntry(
        appId: 'sway',
        label: 'Sway',
        fileName: 'sway.conf',
        deployRelativePath: 'sway/denial-palette',
        template: '''# Generated by Denial Shell
set \$denial_bg {{colors.surface}}
set \$denial_surface {{colors.surfaceContainer}}
set \$denial_fg {{colors.onSurface}}
set \$denial_accent {{colors.primary}}
set \$denial_on_accent {{colors.onPrimary}}
set \$denial_border {{colors.outlineVariant}}
set \$denial_error {{colors.error}}

client.focused \$denial_accent \$denial_surface \$denial_fg \$denial_accent \$denial_accent
client.unfocused \$denial_border \$denial_bg \$denial_fg \$denial_border \$denial_border
''',
      ),
      PaletteTemplateEntry(
        appId: 'starship',
        label: 'Starship',
        fileName: 'starship.toml',
        deployRelativePath: 'starship-denial-palette.toml',
        template: '''# Generated by Denial Shell
palette = "denial"

[palettes.denial]
primary = "{{colors.primary}}"
secondary = "{{colors.secondary}}"
tertiary = "{{colors.tertiary}}"
surface = "{{colors.surfaceContainer}}"
foreground = "{{colors.onSurface}}"
muted = "{{colors.onSurfaceVariant}}"
error = "{{colors.error}}"
green = "{{colors.color2}}"
yellow = "{{colors.color3}}"
blue = "{{colors.color4}}"
''',
      ),
      PaletteTemplateEntry(
        appId: 'mango',
        label: 'MangoWC',
        fileName: 'mango.conf',
        deployRelativePath: 'mango/denial-palette.conf',
        template: '''# Generated by Denial Shell
rootcolor=0x{{colors.surface.strip}}ff
bordercolor=0x{{colors.outlineVariant.strip}}ff
focuscolor=0x{{colors.primary.strip}}ff
urgentcolor=0x{{colors.error.strip}}ff
''',
      ),
    ];
